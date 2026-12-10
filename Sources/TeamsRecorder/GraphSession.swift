import Foundation
import OSLog
import TeamsRecorderCore

/// The refresh tokens in the login Keychain.
struct KeychainSecrets: SecretStore {
    func read(_ key: String) -> String? { KeychainStore.read(key) }
    func write(_ value: String, for key: String) { KeychainStore.write(value, for: key) }
}

/// One signed-in Outlook account: its tokens, its calls to Graph and its own test result.
/// An error of one account never touches the others.
@MainActor
final class GraphSession: ObservableObject, Identifiable {
    private static let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "graph")

    @Published private(set) var record: StoredGraphAccount
    /// Microsoft wants this account to sign in again. It stays in the list until the user does or signs it out.
    @Published private(set) var needsSignIn = false
    @Published private(set) var isBusy = false
    @Published private(set) var status: String?
    @Published private(set) var error: String?
    /// Technical details of the last test, behind a Details button.
    @Published private(set) var details: String?

    nonisolated let id: String
    let config: GraphAuthConfig?
    /// Called when Graph has told the name of the account, so the list can store it.
    var nameChanged: ((GraphSession) -> Void)?

    private let secrets: SecretStore
    private var accessToken: String?
    /// When the access token stops being valid; nil when there is none.
    private var accessTokenExpiry: Date?
    private var grantedScopes: String?

    init(record: StoredGraphAccount, secrets: SecretStore) {
        self.record = record
        id = record.id
        self.secrets = secrets
        config = GraphAuthConfig(tenant: record.tenant, clientID: record.clientID)
    }

    var title: String {
        record.name ?? String(localized: "Account (naam nog onbekend)")
    }

    // MARK: Tokens

    /// Keeps the tokens of a sign-in that just finished.
    func store(_ tokens: GraphTokens) {
        accessToken = tokens.accessToken
        // Refresh a minute early, so a call started near the edge still uses a valid token.
        accessTokenExpiry = Date().addingTimeInterval(TimeInterval(max(tokens.expiresIn - 60, 0)))
        grantedScopes = tokens.scope ?? grantedScopes
        if let refresh = tokens.refreshToken { secrets.write(refresh, for: record.keychainKey) }
        needsSignIn = false
        if let account = tokens.account { rename(account) }
    }

    /// Makes sure there is an access token that has not expired, refreshing from the Keychain if needed.
    private func ensureFreshToken() async throws {
        if let token = accessToken, !token.isEmpty, let expiry = accessTokenExpiry, expiry > Date() { return }
        guard let config else { throw GraphError(code: "not_signed_in", description: String(localized: "Meld eerst aan.")) }
        // A read the Keychain refused (macOS asks for the password after an update) is tried again next time.
        guard let refresh = secrets.read(record.keychainKey), !refresh.isEmpty else {
            throw GraphError(code: "keychain", description: String(localized: "De sleutelhanger gaf het token niet vrij. Probeer het opnieuw."))
        }
        store(try GraphTokens.parse(await GraphHTTP.post(config.tokenURL, body: config.refreshBody(refreshToken: refresh))))
    }

    /// Runs a Graph request. On an expired access token it refreshes once and retries.
    private func withToken<T>(_ request: () async throws -> T) async throws -> T {
        try await ensureFreshToken()
        do {
            return try await request()
        } catch let error as GraphError where error.code == "InvalidAuthenticationToken" {
            accessToken = nil; accessTokenExpiry = nil
            try await ensureFreshToken()
            return try await request()
        }
    }

    private func get(_ url: URL) async throws -> Data {
        try await GraphHTTP.get(url, accessToken: accessToken ?? "")
    }

    /// Handles an error of this account. Only Microsoft saying the user must sign in again marks it; a network error never does.
    private func failed(_ error: Error) {
        if (error as? GraphError)?.requiresSignIn == true {
            needsSignIn = true
            accessToken = nil; accessTokenExpiry = nil
        }
    }

    // MARK: Calendar

    /// The events at a calendarView URL, or an empty list when Graph fails. Logs only the error code.
    func events(at url: URL) async -> [GraphEvent] {
        guard !needsSignIn else { return [] }
        do {
            return try await withToken { try await GraphCalendar.fetchAll(url, get: get) }
        } catch {
            Self.logger.warning("Outlook calendar not read: \((error as? GraphError)?.code ?? "network", privacy: .public)")
            failed(error)
            return []
        }
    }

    // MARK: Account name

    /// Microsoft Office with `.default` gets no ID token: ask Graph who signed in, so the tab can show the account.
    /// Failures are logged by code only and tried again the next time the tab opens.
    func fillNameIfMissing() async {
        guard record.name == nil, !needsSignIn else { return }
        do {
            rename(Self.name(of: try await withToken { try GraphProfile.parse(await get(GraphResponse.meURL)) }))
        } catch {
            Self.logger.warning("Account name not read: \((error as? GraphError)?.code ?? "network", privacy: .public)")
            failed(error)
        }
    }

    private func rename(_ name: String) {
        guard record.name != name else { return }
        record.name = name
        nameChanged?(self)
    }

    private static func name(of profile: GraphProfile) -> String {
        profile.mail.map { "\(profile.displayName) <\($0)>" } ?? profile.displayName
    }

    // MARK: Test

    /// GET /me and today's events, summarized in one line with details on request.
    func test() async {
        isBusy = true
        defer { isBusy = false }
        do {
            let (profile, events) = try await withToken {
                let profile = try GraphProfile.parse(await get(GraphResponse.meURL))
                return (profile, try await GraphCalendar.fetchAll(GraphCalendar.calendarViewURL(day: Date()), get: get))
            }
            rename(Self.name(of: profile))
            show(status: String(localized: "Gelukt: \(Self.name(of: profile)) · \(events.count) afspraken vandaag"))
            details = details(events: events)
        } catch {
            failed(error)
            show(error: (error as? GraphError)?.message ?? error.localizedDescription)
        }
    }

    /// The technical details behind a successful test, shown only on request.
    private func details(events: [GraphEvent]) -> String {
        var lines = [
            String(localized: "Combinatie: \(GraphAccount.appTitle(clientID: record.clientID)) · \(record.tenant)"),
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

    private func show(status: String? = nil, error: String? = nil) {
        self.status = status
        self.error = error
        details = nil
    }
}

/// The two HTTP calls to Microsoft, shared by sign-in and the accounts.
enum GraphHTTP {
    private static let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "graph")

    static func post(_ url: URL, body: Data) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        return try await URLSession.shared.data(for: request).0
    }

    static func get(_ url: URL, accessToken: String) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(GraphCalendar.preferHeader.value, forHTTPHeaderField: GraphCalendar.preferHeader.field)
        let (data, response) = try await URLSession.shared.data(for: request)
        // Throttled: wait as long as Graph asks (at most 10 s) and try once more.
        if let http = response as? HTTPURLResponse, http.statusCode == 429 {
            let wait = min(Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 3, 10)
            logger.warning("Graph throttled, retrying after \(wait, privacy: .public) s")
            try await Task.sleep(for: .seconds(wait))
            return try await URLSession.shared.data(for: request).0
        }
        return data
    }
}
