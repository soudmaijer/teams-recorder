import AppKit
import AuthenticationServices
import Foundation
import OSLog
import TeamsRecorderCore

/// Microsoft Graph for the tab Outlook / Teams: the sign-in choices in UserDefaults, the sign-in flows,
/// and the list of signed-in accounts. Each account keeps its refresh token in the Keychain.
@MainActor
final class GraphAccount: NSObject, ObservableObject {
    private let persistent: Bool
    private let secrets: SecretStore = KeychainSecrets()

    // A changed choice applies to the next sign-in; accounts keep the client ID and tenant they signed in with.
    @Published var app: GraphApp {
        didSet {
            choiceChanged(app.rawValue, key: "graphApp")
            if !GraphSignInSetup.isAvailable(method, for: app) { method = GraphSignInSetup.defaultMethod(for: app) }
        }
    }
    @Published var customClientID: String { didSet { choiceChanged(customClientID, key: "graphClientID") } }
    @Published var tenantMode: GraphTenantMode { didSet { choiceChanged(tenantMode.rawValue, key: "graphTenantMode") } }
    @Published var customTenant: String { didSet { choiceChanged(customTenant, key: "graphTenant") } }
    @Published var method: GraphSignInMethod {
        didSet { if persistent { UserDefaults.standard.set(method.rawValue, forKey: "graphMethod") } }
    }
    @Published private(set) var officeTenant: String?
    @Published private(set) var sessions: [GraphSession] = []
    /// A sign-in is running.
    @Published private(set) var isBusy = false
    @Published private(set) var status: String?
    @Published private(set) var error: AppError?
    /// Shown while the device code flow waits for the user.
    @Published private(set) var deviceCode: GraphDeviceCode?

    private var list = GraphAccountList()
    private var session: ASWebAuthenticationSession?
    /// Identifies the sign-in the window is open for; an answer to an older one is ignored.
    private var embeddedState: String?
    private var loopback: LoopbackRedirectServer?
    private var signInTask: Task<Void, Never>?

    init(persistent: Bool = true) {
        self.persistent = persistent
        let defaults = UserDefaults.standard
        let read = { (key: String) in persistent ? defaults.string(forKey: key) : nil }
        let storedApp = read("graphApp").flatMap(GraphApp.init(rawValue:)) ?? .office
        app = storedApp
        customClientID = read("graphClientID") ?? ""
        tenantMode = read("graphTenantMode").flatMap(GraphTenantMode.init(rawValue:)) ?? .automatic
        let storedTenant = read("graphTenant") ?? ""
        customTenant = storedTenant == "organizations" ? "" : storedTenant
        method = read("graphMethod").flatMap(GraphSignInMethod.init(rawValue:)) ?? GraphSignInSetup.defaultMethod(for: storedApp)
        super.init()
        if persistent {
            loadAccounts()
            officeTenant = Self.detectOfficeTenant()
        }
    }

    var isSignedIn: Bool { !sessions.isEmpty }

    /// Reads the list from UserDefaults. The single sign-in of an older version becomes the first account.
    private func loadAccounts() {
        let defaults = UserDefaults.standard
        if defaults.data(forKey: GraphAccountList.defaultsKey) != nil {
            list = GraphAccountList.decode(defaults.data(forKey: GraphAccountList.defaultsKey))
        } else {
            list = GraphAccountList.migrated(clientID: defaults.string(forKey: GraphAccountList.legacyClientIDKey),
                                             tenant: defaults.string(forKey: GraphAccountList.legacyTenantKey),
                                             name: defaults.string(forKey: GraphAccountList.legacyNameKey))
            saveAccounts()
            for key in [GraphAccountList.legacyClientIDKey, GraphAccountList.legacyTenantKey, GraphAccountList.legacyNameKey] {
                defaults.removeObject(forKey: key)
            }
        }
        sessions = list.accounts.map(makeSession)
    }

    private func saveAccounts() {
        if persistent { UserDefaults.standard.set(list.encoded(), forKey: GraphAccountList.defaultsKey) }
    }

    private func makeSession(_ record: StoredGraphAccount) -> GraphSession {
        let session = GraphSession(record: record, secrets: secrets)
        session.nameChanged = { [weak self] in self?.named($0) }
        return session
    }

    /// Stores the name, and drops an older record of the same person.
    private func named(_ session: GraphSession) {
        guard let name = session.record.name else { return }
        let replaced = list.setName(name, of: session.id, secrets: secrets)
        if !replaced.isEmpty { sessions.removeAll { old in replaced.contains { $0.id == old.id } } }
        sessions.sort { a, b in
            (list.accounts.firstIndex { $0.id == a.id } ?? .max) < (list.accounts.firstIndex { $0.id == b.id } ?? .max)
        }
        saveAccounts()
    }

    var setup: GraphSignInSetup {
        GraphSignInSetup(app: app, customClientID: customClientID, tenantMode: tenantMode,
                         officeTenant: officeTenant, customTenant: customTenant, method: method)
    }

    var configurationProblem: String? { setup.problem }

    /// For the screenshot: a tenant as if found in the Office preferences.
    func useOfficeTenant(_ tenant: String?) { officeTenant = tenant }

    private static func detectOfficeTenant() -> String? {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences")
        let plists = MicrosoftTenantDetection.preferenceFiles.compactMap { try? Data(contentsOf: folder.appendingPathComponent($0)) }
        return MicrosoftTenantDetection.tenantID(in: plists)
    }

    private func choiceChanged(_ value: String, key: String) {
        if persistent { UserDefaults.standard.set(value, forKey: key) }
        cancelSignIn()
    }

    // MARK: Sign-in

    func signIn() {
        guard !isBusy else { return }
        cancelSignIn()
        guard let config = setup.config else { return show(error: configurationProblem.map { AppError(area: .calendar, title: $0) }) }
        isBusy = true
        show(status: nil)
        switch method {
        case .browser: signInTask = Task { await signInWithBrowser(config: config) }
        case .embedded: signInEmbedded(config: config)
        case .deviceCode: signInTask = Task { await signInWithDeviceCode(config: config) }
        }
    }

    func cancelSignIn() {
        loopback?.cancel()
        signInTask?.cancel()
        // Cancelling the window here does not always call its completion handler, so stop waiting for it.
        if let session {
            self.session = nil
            embeddedState = nil
            isBusy = false
            session.cancel()
        }
    }

    /// Authorization code with PKCE in the default browser, redirected to a listener on this Mac.
    private func signInWithBrowser(config: GraphAuthConfig) async {
        defer { isBusy = false; loopback = nil; signInTask = nil }
        let pkce = PKCE.random(), state = PKCE.randomString()
        do {
            let server = try LoopbackRedirectServer(expectedState: state)
            loopback = server
            let redirectURI = GraphAuthConfig.loopbackRedirectURI(port: try await server.start())
            NSWorkspace.shared.open(config.authorizeURL(pkce: pkce, state: state, redirectURI: redirectURI))
            show(status: String(localized: "Meld je aan in de browser. Dit wacht maximaal 5 minuten."))
            let code = try await server.code()
            try await redeem(config: config, body: config.codeRedemptionBody(code: code, verifier: pkce.verifier, redirectURI: redirectURI))
            show(status: String(localized: "Account toegevoegd."))
        } catch {
            show(error: ErrorLog.shared.record(error, area: .calendar))
        }
    }

    private func signInEmbedded(config: GraphAuthConfig) {
        let pkce = PKCE.random(), state = PKCE.randomString()
        let session = ASWebAuthenticationSession(
            url: config.authorizeURL(pkce: pkce, state: state),
            callback: .customScheme(GraphAuthConfig.callbackScheme)
        ) { [weak self] url, error in
            Task { @MainActor in await self?.finishEmbedded(config: config, pkce: pkce, state: state, url: url, error: error) }
        }
        session.presentationContextProvider = self
        self.session = session
        embeddedState = state
        if !session.start() {
            isBusy = false
            self.session = nil
            embeddedState = nil
            show(error: ErrorLog.shared.record(AppError(area: .calendar, title: String(localized: "Het aanmeldvenster kon niet worden geopend."))))
        }
    }

    private func finishEmbedded(config: GraphAuthConfig, pkce: PKCE, state: String, url: URL?, error: Error?) async {
        guard embeddedState == state else { return }
        defer { isBusy = false; session = nil; embeddedState = nil }
        if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
            return show(status: String(localized: "Aanmelden afgebroken."))
        }
        do {
            guard let url else { throw error ?? GraphError(code: "missing_code", description: "") }
            let code = try GraphCallback.code(from: url, expectedState: state)
            try await redeem(config: config, body: config.codeRedemptionBody(code: code, verifier: pkce.verifier))
            show(status: String(localized: "Account toegevoegd."))
        } catch {
            show(error: ErrorLog.shared.record(error, area: .calendar))
        }
    }

    /// RFC 8628: show a code, poll the token endpoint until the user has signed in elsewhere.
    private func signInWithDeviceCode(config: GraphAuthConfig) async {
        defer { isBusy = false; deviceCode = nil; signInTask = nil }
        do {
            let code = try GraphDeviceCode.parse(await GraphHTTP.post(config.deviceCodeURL, body: config.deviceCodeBody()))
            deviceCode = code
            let deadline = Date().addingTimeInterval(TimeInterval(code.expiresIn))
            var interval = code.interval
            while true {
                try await Task.sleep(for: .seconds(interval))
                if Date() > deadline { throw GraphError(code: "expired_token", description: "") }
                let poll = GraphDevicePoll.parse(try await GraphHTTP.post(config.tokenURL, body: config.deviceTokenBody(deviceCode: code.deviceCode)))
                switch poll {
                case .signedIn(let tokens):
                    await added(tokens, config: config)
                    return show(status: String(localized: "Account toegevoegd."))
                case .pending, .slowDown:
                    interval = poll.nextInterval(after: interval)
                case .failed(let error):
                    throw error
                }
            }
        } catch is CancellationError {
            show(status: String(localized: "Aanmelden afgebroken."))
        } catch {
            show(error: ErrorLog.shared.record(error, area: .calendar))
        }
    }

    /// Redeems an authorization code and adds the account.
    private func redeem(config: GraphAuthConfig, body: Data) async throws {
        await added(try GraphTokens.parse(await GraphHTTP.post(config.tokenURL, body: body)), config: config)
    }

    /// A new account from a finished sign-in. When Graph names a person already in the list, the old record goes.
    private func added(_ tokens: GraphTokens, config: GraphAuthConfig) async {
        let record = StoredGraphAccount.new(clientID: config.clientID, tenant: config.tenant)
        list.add(record)
        saveAccounts()
        let session = makeSession(record)
        sessions.append(session)
        session.store(tokens)
        await session.fillNameIfMissing()
    }

    /// Signs one account out and removes its token from the Keychain.
    func signOut(_ session: GraphSession) {
        list.remove(session.id, secrets: secrets)
        saveAccounts()
        sessions.removeAll { $0.id == session.id }
        show(status: String(localized: "Afgemeld. Het token is uit de sleutelhanger verwijderd."))
    }

    // MARK: Calendars

    /// The Outlook events around the start of a call, from all accounts.
    func meetingEvents(aroundCallStart start: Date) async -> [GraphEvent] {
        await events(at: GraphCalendar.calendarViewURL(aroundCallStart: start))
    }

    /// The Outlook events of a time window, from all accounts: to link a recording afterwards.
    func meetingEvents(from start: Date, to end: Date) async -> [GraphEvent] {
        await events(at: GraphCalendar.calendarViewURL(from: start, to: end))
    }

    /// Today's Outlook events of all accounts, for the list of upcoming meetings.
    func todayEvents() async -> [GraphEvent] {
        await events(at: GraphCalendar.calendarViewURL(day: Date()))
    }

    /// Reads all accounts at the same time; a meeting in two calendars counts once.
    private func events(at url: URL) async -> [GraphEvent] {
        let current = sessions
        let calendars = await withTaskGroup(of: (Int, [GraphEvent]).self) { group in
            for (index, session) in current.enumerated() {
                group.addTask { await (index, session.events(at: url)) }
            }
            var calendars = [[GraphEvent]](repeating: [], count: current.count)
            for await (index, events) in group { calendars[index] = events }
            return calendars
        }
        return GraphCalendar.merged(calendars)
    }

    /// When the tab opens: names that are still missing.
    func refreshOnAppear() async {
        for session in sessions { await session.fillNameIfMissing() }
    }

    static func title(_ app: GraphApp) -> String {
        switch app {
        case .graphCommandLineTools: "Graph Command Line Tools"
        case .office: String(localized: "Microsoft Office")
        case .custom: String(localized: "Eigen app-registratie")
        }
    }

    static func title(_ method: GraphSignInMethod) -> String {
        switch method {
        case .browser: String(localized: "Browser")
        case .embedded: String(localized: "Venster in de app")
        case .deviceCode: String(localized: "Device code")
        }
    }

    /// The app that belongs to a stored client ID.
    static func appTitle(clientID: String) -> String {
        GraphApp.allCases.first { $0.presetClientID == clientID }.map(title) ?? title(.custom)
    }

    private func show(status: String? = nil, error: AppError? = nil) {
        self.status = status
        self.error = error
    }
}

extension GraphAccount: ASWebAuthenticationPresentationContextProviding {
    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated { NSApp.keyWindow ?? NSApp.windows.first ?? ASPresentationAnchor() }
    }
}
