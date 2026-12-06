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
        case failed(String)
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
    @Published var automaticallyUpdate: Bool {
        didSet {
            preferences.automaticallyUpdate = automaticallyUpdate
            if automaticallyUpdate { Task { await check() } }
        }
    }

    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    private let preferences = UpdatePreferences()
    private let isRecording: () -> Bool
    private var timer: Timer?
    private var stagedApp: URL?
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "update")

    init(isRecording: @escaping () -> Bool) {
        self.isRecording = isRecording
        automaticallyUpdate = UpdatePreferences().automaticallyUpdate
    }

    func start() {
        if preferences.isFirstStartAfterUpdate(currentVersion: currentVersion) {
            Notifier.show(String(localized: "Teams Recorder bijgewerkt"), String(localized: "Je gebruikt nu versie \(currentVersion)."))
        }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.checkIfAutomatic() }
        }
        Task { await checkIfAutomatic() }
    }

    private func checkIfAutomatic() async {
        if automaticallyUpdate { await check() }
        if automaticallyUpdate { await install() }
    }

    func check() async {
        status = .checking
        let previous = available
        do {
            var request = URLRequest(url: UpdateCheck.latestReleaseURL)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, _) = try await URLSession.shared.data(for: request)
            available = try UpdateCheck.availableUpdate(in: data, currentVersion: currentVersion)
            status = available == nil ? .upToDate : .idle
            if let available, available != previous {
                logger.notice("Update \(available.version.description, privacy: .public) available")
                if !automaticallyUpdate {
                    Notifier.show(String(localized: "Update beschikbaar"), String(localized: "Versie \(available.version.description) staat klaar. Installeer hem via het menu of Instellingen."))
                }
            }
        } catch {
            fail(String(localized: "Controle op updates mislukt: \(error.localizedDescription)"))
        }
    }

    /// Downloads, verifies and installs the available update, then restarts. Waits while a call is recorded.
    func install() async {
        guard let update = available else { return }
        let version = update.version.description
        guard let installTarget = installTarget() else {
            fail(String(localized: "Zet Teams Recorder in de map Programma's om automatisch bij te werken."))
            return
        }
        do {
            if stagedApp == nil {
                status = .downloading(version)
                stagedApp = try await download(update)
            }
            while isRecording() {
                status = .waitingForCallToEnd(version)
                try await Task.sleep(for: .seconds(15))
            }
            try replace(installTarget, with: stagedApp!)
            logger.notice("Installed update \(version, privacy: .public), restarting")
            relaunch(installTarget)
        } catch {
            stagedApp = nil
            fail(String(localized: "Bijwerken naar \(version) mislukt: \(error.localizedDescription)"))
        }
    }

    private func fail(_ message: String) {
        logger.error("\(message, privacy: .public)")
        status = .failed(message)
    }

    /// The running app, when it lives in an Applications folder that we can write to.
    private func installTarget() -> URL? {
        let app = Bundle.main.bundleURL
        let folder = app.deletingLastPathComponent()
        guard folder.lastPathComponent == "Applications",
              FileManager.default.isWritableFile(atPath: folder.path) else { return nil }
        return app
    }

    private func download(_ update: AvailableUpdate) async throws -> URL {
        let work = FileManager.default.temporaryDirectory.appending(path: "TeamsRecorderUpdate-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let (downloaded, _) = try await URLSession.shared.download(from: update.dmgURL)
        let dmg = work.appending(path: "update.dmg")
        try FileManager.default.moveItem(at: downloaded, to: dmg)

        let mountPoint = work.appending(path: "mount")
        try run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-mountpoint", mountPoint.path])
        defer { try? run("/usr/bin/hdiutil", ["detach", mountPoint.path, "-force"]) }

        guard let appName = try FileManager.default.contentsOfDirectory(atPath: mountPoint.path).first(where: { $0.hasSuffix(".app") }) else {
            throw UpdateError(String(localized: "Geen app gevonden in de DMG"))
        }
        let staged = work.appending(path: appName)
        try run("/usr/bin/ditto", [mountPoint.appending(path: appName).path, staged.path])
        try verifySignature(of: staged)
        return staged
    }

    /// Refuses an app that does not meet the designated requirement of the running app (same certificate).
    private func verifySignature(of app: URL) throws {
        var selfCode: SecCode?
        var requirement: SecRequirement?
        var staticSelf: SecStaticCode?
        var candidate: SecStaticCode?
        guard SecCodeCopySelf([], &selfCode) == errSecSuccess, let selfCode,
              SecCodeCopyStaticCode(selfCode, [], &staticSelf) == errSecSuccess, let staticSelf,
              SecCodeCopyDesignatedRequirement(staticSelf, [], &requirement) == errSecSuccess, let requirement,
              SecStaticCodeCreateWithPath(app as CFURL, [], &candidate) == errSecSuccess, let candidate
        else { throw UpdateError(String(localized: "Handtekening kon niet worden gelezen")) }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        let result = SecStaticCodeCheckValidity(candidate, flags, requirement)
        guard result == errSecSuccess else {
            throw UpdateError(String(localized: "De update is niet ondertekend met hetzelfde certificaat (\(result))"))
        }
    }

    private func replace(_ target: URL, with staged: URL) throws {
        _ = try FileManager.default.replaceItemAt(target, withItemAt: staged)
    }

    private func relaunch(_ app: URL) {
        let pid = ProcessInfo.processInfo.processIdentifier
        let script = "while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"\(app.path)\""
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]
        try? process.run()
        NSApp.terminate(nil)
    }

    private func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw UpdateError(String(localized: "\(URL(fileURLWithPath: tool).lastPathComponent) gaf foutcode \(process.terminationStatus)"))
        }
    }
}

struct UpdateError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
