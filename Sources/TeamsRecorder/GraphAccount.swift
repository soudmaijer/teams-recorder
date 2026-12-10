import AppKit
import AuthenticationServices
import Foundation
import OSLog
import TeamsRecorderCore

/// Microsoft Graph sign-in for the tab Outlook / Teams: the choices in UserDefaults,
/// the refresh token in the Keychain, the access token only in memory.
@MainActor
final class GraphAccount: NSObject, ObservableObject {
    static let refreshTokenAccount = "graph-refresh-token"
    private static let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "graph")
    /// The client ID and tenant that issued the refresh token: a refresh must use the same.
    private static let tokenClientIDKey = "graphTokenClientID"
    private static let tokenTenantKey = "graphTokenTenant"

    private let persistent: Bool

    @Published var app: GraphApp {
        didSet {
            choiceChanged(app.rawValue, key: "graphApp", signsOut: app != oldValue)
            if !GraphSignInSetup.isAvailable(method, for: app) { method = GraphSignInSetup.defaultMethod(for: app) }
        }
    }
    @Published var customClientID: String {
        didSet { choiceChanged(customClientID, key: "graphClientID", signsOut: app == .custom && customClientID != oldValue) }
    }
    @Published var tenantMode: GraphTenantMode {
        didSet { choiceChanged(tenantMode.rawValue, key: "graphTenantMode", signsOut: tenantMode != oldValue) }
    }
    @Published var customTenant: String {
        didSet { choiceChanged(customTenant, key: "graphTenant", signsOut: tenantMode == .custom && customTenant != oldValue) }
    }
    @Published var method: GraphSignInMethod {
        didSet { if persistent { UserDefaults.standard.set(method.rawValue, forKey: "graphMethod") } }
    }
    @Published private(set) var officeTenant: String?
    @Published private(set) var isSignedIn: Bool
    /// The account that signed in, for example "Sanne de Boer <sanne@example.com>".
    @Published private(set) var signedInAccount: String?
    @Published private(set) var isBusy = false
    @Published private(set) var status: String?
    @Published private(set) var error: String?
    /// Technical details of the last test, behind a Details button.
    @Published private(set) var details: String?
    /// Shown while the device code flow waits for the user.
    @Published private(set) var deviceCode: GraphDeviceCode?

    private var accessToken: String?
    /// When the access token stops being valid; nil when there is none.
    private var accessTokenExpiry: Date?
    private var grantedScopes: String?
    private var session: ASWebAuthenticationSession?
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
        isSignedIn = false
        super.init()
        reloadSignIn()
        if persistent { officeTenant = Self.detectOfficeTenant() }
    }

    /// Reads the sign-in from the Keychain again. After an update macOS asks for the Keychain password;
    /// a read while that question is open or after "Nee" fails, so a later look must try again.
    func reloadSignIn() {
        guard persistent, !isSignedIn, UserDefaults.standard.string(forKey: Self.tokenClientIDKey) != nil,
              KeychainStore.read(Self.refreshTokenAccount)?.isEmpty == false else { return }
        isSignedIn = true
        signedInAccount = UserDefaults.standard.string(forKey: "graphSignedInAccount")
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

    /// Saves a choice. Another app or tenant cannot use the stored refresh token, so it signs out.
    private func choiceChanged(_ value: String, key: String, signsOut: Bool) {
        if persistent { UserDefaults.standard.set(value, forKey: key) }
        if signsOut {
            cancelSignIn()
            if isSignedIn { signOut() }
        }
    }

    // MARK: Sign-in

    func signIn() {
        guard !isBusy else { return }
        cancelSignIn()
        guard let config = setup.config else { return show(error: configurationProblem) }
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
        session?.cancel()
        signInTask?.cancel()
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
            try await requestTokens(config: config, body: config.codeRedemptionBody(code: code, verifier: pkce.verifier, redirectURI: redirectURI))
            show(status: String(localized: "Aangemeld. Klik op Testen om de verbinding te controleren."))
        } catch {
            show(error: Self.message(for: error))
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
        if !session.start() {
            isBusy = false
            show(error: String(localized: "Het aanmeldvenster kon niet worden geopend."))
        }
    }

    private func finishEmbedded(config: GraphAuthConfig, pkce: PKCE, state: String, url: URL?, error: Error?) async {
        defer { isBusy = false; session = nil }
        if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
            return show(status: String(localized: "Aanmelden afgebroken."))
        }
        do {
            guard let url else { throw error ?? GraphError(code: "missing_code", description: "") }
            let code = try GraphCallback.code(from: url, expectedState: state)
            try await requestTokens(config: config, body: config.codeRedemptionBody(code: code, verifier: pkce.verifier))
            show(status: String(localized: "Aangemeld. Klik op Testen om de verbinding te controleren."))
        } catch {
            show(error: Self.message(for: error))
        }
    }

    /// RFC 8628: show a code, poll the token endpoint until the user has signed in elsewhere.
    private func signInWithDeviceCode(config: GraphAuthConfig) async {
        defer { isBusy = false; deviceCode = nil; signInTask = nil }
        do {
            let code = try GraphDeviceCode.parse(await post(config.deviceCodeURL, body: config.deviceCodeBody()))
            deviceCode = code
            let deadline = Date().addingTimeInterval(TimeInterval(code.expiresIn))
            var interval = code.interval
            while true {
                try await Task.sleep(for: .seconds(interval))
                if Date() > deadline { throw GraphError(code: "expired_token", description: "") }
                let poll = GraphDevicePoll.parse(try await post(config.tokenURL, body: config.deviceTokenBody(deviceCode: code.deviceCode)))
                switch poll {
                case .signedIn(let tokens):
                    store(tokens, config: config)
                    await fillAccountIfMissing()
                    return show(status: String(localized: "Aangemeld. Klik op Testen om de verbinding te controleren."))
                case .pending, .slowDown:
                    interval = poll.nextInterval(after: interval)
                case .failed(let error):
                    throw error
                }
            }
        } catch is CancellationError {
            show(status: String(localized: "Aanmelden afgebroken."))
        } catch {
            show(error: Self.message(for: error))
        }
    }

    func signOut() {
        cancelSignIn()
        KeychainStore.write("", for: Self.refreshTokenAccount)
        if persistent {
            UserDefaults.standard.removeObject(forKey: Self.tokenClientIDKey)
            UserDefaults.standard.removeObject(forKey: Self.tokenTenantKey)
            UserDefaults.standard.removeObject(forKey: "graphSignedInAccount")
        }
        signedInAccount = nil
        accessToken = nil
        accessTokenExpiry = nil
        grantedScopes = nil
        isSignedIn = false
        show(status: String(localized: "Afgemeld. Het token is uit de sleutelhanger verwijderd."))
    }

    // MARK: Test

    /// GET /me and today's events, summarized in a few lines.
    func test() async {
        isBusy = true
        defer { isBusy = false }
        do {
            let config = try tokenConfig()
            try await ensureFreshToken(config: config)
            let (profile, events) = try await fetchProfileAndEvents(config: config)
            remember(account: profile)
            let name = profile.mail.map { "\(profile.displayName) <\($0)>" } ?? profile.displayName
            show(status: String(localized: "Gelukt: \(name) · \(events.count) afspraken vandaag"))
            details = details(config: config, events: events)
        } catch {
            // A refresh token the server no longer accepts: the user must sign in again.
            if (error as? GraphError)?.requiresSignIn == true { signOut() }
            show(error: Self.message(for: error))
        }
    }

    /// Fetches the profile and today's events. On an expired access token it refreshes once and retries.
    private func fetchProfileAndEvents(config: GraphAuthConfig) async throws -> (GraphProfile, [GraphEvent]) {
        do {
            let profile = try GraphProfile.parse(await get(GraphResponse.meURL))
            let events = try await GraphCalendar.fetchAll(GraphCalendar.calendarViewURL(day: Date()), get: get)
            return (profile, events)
        } catch let error as GraphError where error.code == "InvalidAuthenticationToken" {
            accessToken = nil; accessTokenExpiry = nil
            try await ensureFreshToken(config: config)
            let profile = try GraphProfile.parse(await get(GraphResponse.meURL))
            let events = try await GraphCalendar.fetchAll(GraphCalendar.calendarViewURL(day: Date()), get: get)
            return (profile, events)
        }
    }

    // MARK: Meetings of a call

    /// The Outlook events around the start of a call, or an empty list when not signed in or Graph fails.
    /// Logs only the error code: Graph error texts can contain request details.
    func meetingEvents(aroundCallStart start: Date) async -> [GraphEvent] {
        await events(at: GraphCalendar.calendarViewURL(aroundCallStart: start))
    }

    /// Today's Outlook events, for the list of upcoming meetings.
    func todayEvents() async -> [GraphEvent] {
        await events(at: GraphCalendar.calendarViewURL(day: Date()))
    }

    private func events(at url: URL) async -> [GraphEvent] {
        reloadSignIn()
        guard isSignedIn else { return [] }
        do {
            let config = try tokenConfig()
            try await ensureFreshToken(config: config)
            do {
                return try await GraphCalendar.fetchAll(url, get: get)
            } catch let error as GraphError where error.code == "InvalidAuthenticationToken" {
                accessToken = nil; accessTokenExpiry = nil
                try await ensureFreshToken(config: config)
                return try await GraphCalendar.fetchAll(url, get: get)
            }
        } catch {
            let code = (error as? GraphError)?.code ?? "network"
            Self.logger.warning("Outlook calendar not read: \(code, privacy: .public)")
            // Only Microsoft saying the user must sign in again ends the session; a network error never does.
            if (error as? GraphError)?.requiresSignIn == true { signOut() }
            return []
        }
    }

    /// Makes sure there is an access token that has not expired, refreshing from the Keychain if needed.
    private func ensureFreshToken(config: GraphAuthConfig) async throws {
        if let token = accessToken, !token.isEmpty, let expiry = accessTokenExpiry, expiry > Date() { return }
        guard let refresh = KeychainStore.read(Self.refreshTokenAccount), !refresh.isEmpty else {
            throw GraphError(code: "not_signed_in", description: String(localized: "Meld eerst aan."))
        }
        try await requestTokens(config: config, body: config.refreshBody(refreshToken: refresh))
    }

    /// The client ID and tenant that issued the stored refresh token.
    private func tokenConfig() throws -> GraphAuthConfig {
        let defaults = UserDefaults.standard
        if persistent, let clientID = defaults.string(forKey: Self.tokenClientIDKey), let tenant = defaults.string(forKey: Self.tokenTenantKey),
           let config = GraphAuthConfig(tenant: tenant, clientID: clientID) {
            return config
        }
        throw GraphError(code: "not_signed_in", description: String(localized: "Meld eerst aan."))
    }

    private func requestTokens(config: GraphAuthConfig, body: Data) async throws {
        store(try GraphTokens.parse(await post(config.tokenURL, body: body)), config: config)
        await fillAccountIfMissing()
    }

    /// Microsoft Office with `.default` gets no ID token: ask Graph who signed in, so the tab can show the account.
    /// Failures are logged by code only and tried again the next time the tab opens.
    private func fillAccountIfMissing() async {
        guard signedInAccount == nil else { return }
        do {
            remember(account: try GraphProfile.parse(await get(GraphResponse.meURL)))
        } catch {
            Self.logger.warning("Account name not read: \((error as? GraphError)?.code ?? "network", privacy: .public)")
        }
    }

    /// When the tab opens: picks up a sign-in the Keychain refused at launch, and an account name that is still missing.
    func refreshOnAppear() async {
        reloadSignIn()
        guard isSignedIn, signedInAccount == nil, !isBusy, let config = try? tokenConfig() else { return }
        do {
            try await ensureFreshToken(config: config)
            await fillAccountIfMissing()
        } catch {
            Self.logger.warning("Token not refreshed: \((error as? GraphError)?.code ?? "network", privacy: .public)")
        }
    }

    private func remember(account profile: GraphProfile) {
        let account = profile.mail.map { "\(profile.displayName) <\($0)>" } ?? profile.displayName
        signedInAccount = account
        if persistent { UserDefaults.standard.set(account, forKey: "graphSignedInAccount") }
    }

    private func store(_ tokens: GraphTokens, config: GraphAuthConfig) {
        accessToken = tokens.accessToken
        // Refresh a minute early, so a call started near the edge still uses a valid token.
        accessTokenExpiry = Date().addingTimeInterval(TimeInterval(max(tokens.expiresIn - 60, 0)))
        grantedScopes = tokens.scope ?? grantedScopes
        if let refresh = tokens.refreshToken { KeychainStore.write(refresh, for: Self.refreshTokenAccount) }
        if persistent {
            UserDefaults.standard.set(config.clientID, forKey: Self.tokenClientIDKey)
            UserDefaults.standard.set(config.tenant, forKey: Self.tokenTenantKey)
        }
        if let account = tokens.account {
            signedInAccount = account
            if persistent { UserDefaults.standard.set(account, forKey: "graphSignedInAccount") }
        }
        isSignedIn = true
    }

    private func post(_ url: URL, body: Data) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        return try await URLSession.shared.data(for: request).0
    }

    private func get(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken ?? "")", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(GraphCalendar.preferHeader.value, forHTTPHeaderField: GraphCalendar.preferHeader.field)
        let (data, response) = try await URLSession.shared.data(for: request)
        // Throttled: wait as long as Graph asks (at most 10 s) and try once more.
        if let http = response as? HTTPURLResponse, http.statusCode == 429 {
            let wait = min(Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 3, 10)
            Self.logger.warning("Graph throttled, retrying after \(wait, privacy: .public) s")
            try await Task.sleep(for: .seconds(wait))
            return try await URLSession.shared.data(for: request).0
        }
        return data
    }

    /// The technical details behind a successful test, shown only on request.
    private func details(config: GraphAuthConfig, events: [GraphEvent]) -> String {
        var lines = [
            String(localized: "Combinatie: \(Self.title(app)) · \(config.tenant) · \(Self.title(method))"),
            String(localized: "Rechten: \(grantedScopes ?? "?")"),
        ]
        let time = Date.FormatStyle(date: .omitted, time: .shortened)
        for event in events.prefix(8) {
            let start = event.isAllDay ? String(localized: "Hele dag") : event.start.map { $0.formatted(time) } ?? "?"
            let online = event.isOnlineMeeting ? " · Teams" : ""
            lines.append("\(start)  \(event.subject) · \(String(localized: "\(event.attendeeCount) deelnemers"))\(online)")
        }
        return lines.joined(separator: "\n")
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

    private static func message(for error: Error) -> String {
        (error as? GraphError)?.message ?? error.localizedDescription
    }

    private func show(status: String? = nil, error: String? = nil) {
        self.status = status
        self.error = error
        details = nil
    }
}

extension GraphAccount: ASWebAuthenticationPresentationContextProviding {
    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated { NSApp.keyWindow ?? NSApp.windows.first ?? ASPresentationAnchor() }
    }
}
