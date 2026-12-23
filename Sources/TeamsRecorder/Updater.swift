import AppKit
import OSLog
import Security
import TeamsRecorderCore

/// Checks GitHub Releases for a newer version, installs it and restarts the app.
/// An update is only installed when it is signed with the same certificate as the running app.
@MainActor
final class Updater: ObservableObject {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case downloading(String)
        case waitingForCallToEnd(String)
        case failed(AppError)
    }

    /// True while an update downloads or waits for the call to end.
    var isInstalling: Bool {
        switch status {
        case .downloading, .waitingForCallToEnd: true
        default: false
        }
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var available: AvailableUpdate?
    /// When GitHub last answered a check, kept across launches.
    @Published private(set) var lastChecked: Date? = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date
    @Published var automaticallyUpdate: Bool {
        didSet {
            preferences.automaticallyUpdate = automaticallyUpdate
            if automaticallyUpdate { Task { await check() } }
        }
    }

    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    private let preferences = UpdatePreferences()
    private let isBusy: () -> Bool
    private var timer: Timer?
    /// From the click or the check until the restart: one install at a time.
    private var installRuns = false
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "update")

    init(isBusy: @escaping () -> Bool) {
        self.isBusy = isBusy
        automaticallyUpdate = UpdatePreferences().automaticallyUpdate
    }

    func start() {
        if preferences.versionBeforeUpdate(currentVersion: currentVersion) != nil {
            Notifier.show(String(localized: "Teams Recorder bijgewerkt"), String(localized: "Je gebruikt nu versie \(currentVersion). Wat er nieuw is, staat in Instellingen › Algemeen."))
        }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.checkIfAutomatic() }
        }
        Task { await checkIfAutomatic() }
    }

    private func checkIfAutomatic() async {
        // A background check that fails (often just offline) is shown in the update row, not logged every 6 hours.
        if automaticallyUpdate {
            quietFailures = true
            await check()
            quietFailures = false
        }
        if automaticallyUpdate { await install() }
    }

    func check() async {
        // An install shows its own status and already knows its version.
        guard !installRuns else { return }
        status = .checking
        let previous = available
        do {
            var request = URLRequest(url: UpdateCheck.latestReleaseURL)
            request.httpMethod = "HEAD"
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, let url = http.url else {
                throw Self.updateError(String(localized: "GitHub gaf geen geldig antwoord"), fix: String(localized: "Probeer het later opnieuw."))
            }
            available = UpdateCheck.availableUpdate(redirectedURL: url, currentVersion: currentVersion)
            if var update = available, let current = AppVersion(currentVersion) {
                update.notes = await Self.remoteNotes(after: current, upTo: update.version)
                available = update
            }
            if !installRuns { status = available == nil ? .upToDate : .idle }
            lastChecked = Date()
            UserDefaults.standard.set(lastChecked, forKey: "lastUpdateCheck")
            if let available, available != previous {
                logger.notice("Update \(available.version.description, privacy: .public) available")
                if !automaticallyUpdate {
                    Notifier.show(String(localized: "Update beschikbaar"), String(localized: "Versie \(available.version.description) staat klaar. Installeer hem via het menu of Instellingen."))
                }
            }
        } catch {
            fail(error, title: String(localized: "Controle op updates mislukt"))
        }
    }

    /// What the update brings, from CHANGELOG.md on GitHub. Empty when it cannot be read: the update still works.
    private static func remoteNotes(after current: AppVersion, upTo latest: AppVersion) async -> [Changelog.Entry] {
        guard let (data, response) = try? await URLSession.shared.data(from: Changelog.rawURL),
              (response as? HTTPURLResponse)?.statusCode == 200, let text = String(data: data, encoding: .utf8)
        else { return [] }
        return Changelog.entries(Changelog.parse(text), after: current, upTo: latest)
    }

    /// What the last update brought, from the changelog in the app itself.
    var notesOfLastUpdate: [Changelog.Entry] {
        guard let from = preferences.updatedFromVersion.flatMap(AppVersion.init), let current = AppVersion(currentVersion),
              let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else { return [] }
        return Changelog.entries(Changelog.parse(text), after: from, upTo: current)
    }

    /// Downloads, verifies and installs the available update, then restarts. Waits while a call runs or a recording is processed.
    func install() async {
        guard !installRuns, let update = available else { return }
        installRuns = true
        defer { installRuns = false }
        let version = update.version.description
        guard let installTarget = installTarget() else {
            fail(Self.updateError(String(localized: "Automatisch bijwerken kan hier niet"),
                                   fix: String(localized: "Zet Teams Recorder in de map Programma's om automatisch bij te werken.")))
            return
        }
        do {
            status = .downloading(version)
            let staged = try await Self.download(update)
            while isBusy() {
                status = .waitingForCallToEnd(version)
                try await Task.sleep(for: .seconds(15))
            }
            try replace(installTarget, with: staged)
            logger.notice("Installed update \(version, privacy: .public), restarting")
            AppRelaunch.relaunch(installTarget, inBackground: true)
        } catch {
            fail(error, title: String(localized: "Bijwerken naar \(version) mislukt"))
        }
    }

    private var quietFailures = false

    private func fail(_ error: Error, title: String? = nil) {
        status = .failed(ErrorLog.shared.record(error, area: .update, fallbackTitle: title, log: !quietFailures))
    }

    private nonisolated static func updateError(_ title: String, fix: String? = nil, detail: String = "") -> AppError {
        AppError(area: .update, title: title, fix: fix, detail: detail)
    }

    /// The running app, when it lives in an Applications folder that we can write to.
    private func installTarget() -> URL? {
        let app = Bundle.main.bundleURL
        let folder = app.deletingLastPathComponent()
        guard folder.lastPathComponent == "Applications",
              FileManager.default.isWritableFile(atPath: folder.path) else { return nil }
        return app
    }

    /// Not on the main thread: unpacking takes seconds, and a call may be running.
    private nonisolated static func download(_ update: AvailableUpdate) async throws -> URL {
        let work = FileManager.default.temporaryDirectory.appending(path: "TeamsRecorderUpdate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let (downloaded, _) = try await URLSession.shared.download(from: update.dmgURL)
        let dmg = work.appending(path: "update.dmg")
        try FileManager.default.moveItem(at: downloaded, to: dmg)

        let mountPoint = work.appending(path: "mount")
        try run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-mountpoint", mountPoint.path])
        defer { try? run("/usr/bin/hdiutil", ["detach", mountPoint.path, "-force"]) }

        guard let appName = try FileManager.default.contentsOfDirectory(atPath: mountPoint.path).first(where: { $0.hasSuffix(".app") }) else {
            throw Self.updateError(String(localized: "De update bevat geen app"), detail: "no .app in the DMG")
        }
        let staged = work.appending(path: appName)
        try run("/usr/bin/ditto", [mountPoint.appending(path: appName).path, staged.path])
        try verifySignature(of: staged)
        return staged
    }

    /// Refuses an app that does not meet the designated requirement of the running app (same certificate).
    private nonisolated static func verifySignature(of app: URL) throws {
        var selfCode: SecCode?
        var requirement: SecRequirement?
        var staticSelf: SecStaticCode?
        var candidate: SecStaticCode?
        guard SecCodeCopySelf([], &selfCode) == errSecSuccess, let selfCode,
              SecCodeCopyStaticCode(selfCode, [], &staticSelf) == errSecSuccess, let staticSelf,
              SecCodeCopyDesignatedRequirement(staticSelf, [], &requirement) == errSecSuccess, let requirement,
              SecStaticCodeCreateWithPath(app as CFURL, [], &candidate) == errSecSuccess, let candidate
        else { throw Self.updateError(String(localized: "De handtekening van de update kon niet worden gelezen"), detail: "signature unreadable") }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        let result = SecStaticCodeCheckValidity(candidate, flags, requirement)
        guard result == errSecSuccess else {
            throw Self.updateError(String(localized: "De update is niet ondertekend met hetzelfde certificaat"),
                                   fix: String(localized: "Installeer de update niet. Download de app opnieuw van de officiële release."), detail: "OSStatus \(result)")
        }
    }

    private func replace(_ target: URL, with staged: URL) throws {
        _ = try FileManager.default.replaceItemAt(target, withItemAt: staged)
    }

    private nonisolated static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let name = URL(fileURLWithPath: tool).lastPathComponent
            throw Self.updateError(String(localized: "De update kon niet worden uitgepakt"), detail: "\(name) exit \(process.terminationStatus)")
        }
    }
}
