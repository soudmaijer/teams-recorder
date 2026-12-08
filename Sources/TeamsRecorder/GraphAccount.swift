import AppKit
import AuthenticationServices
import Foundation
import TeamsRecorderCore

/// Microsoft Graph sign-in for the tab Outlook / Teams: the configuration in UserDefaults,
/// the refresh token in the Keychain, the access token only in memory.
@MainActor
final class GraphAccount: NSObject, ObservableObject {
    static let refreshTokenAccount = "graph-refresh-token"

    private let persistent: Bool

    @Published var tenant: String {
        didSet { if persistent { UserDefaults.standard.set(tenant, forKey: "graphTenant") } }
    }
    @Published var clientID: String {
        didSet { if persistent { UserDefaults.standard.set(clientID, forKey: "graphClientID") } }
    }
    @Published private(set) var isSignedIn: Bool
    @Published private(set) var isBusy = false
    @Published private(set) var status: String?
    @Published private(set) var error: String?

    private var accessToken: String?
    private var session: ASWebAuthenticationSession?

    init(persistent: Bool = true) {
        self.persistent = persistent
        tenant = persistent ? UserDefaults.standard.string(forKey: "graphTenant") ?? "organizations" : "organizations"
        clientID = persistent ? UserDefaults.standard.string(forKey: "graphClientID") ?? "" : ""
        isSignedIn = persistent && KeychainStore.read(Self.refreshTokenAccount) != nil
    }

    var configurationProblem: String? {
        GraphAuthConfig.problem(tenant: tenant, clientID: clientID)
    }

    func detectTenant() {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences")
        let plists = MicrosoftTenantDetection.preferenceFiles.compactMap { try? Data(contentsOf: folder.appendingPathComponent($0)) }
        if let found = MicrosoftTenantDetection.tenantID(in: plists) {
            tenant = found
            show(status: String(localized: "Tenant ID gevonden in de instellingen van Microsoft Office."))
        } else {
            show(error: String(localized: "Geen tenant ID gevonden. Outlook of een andere Office-app moet met je werkaccount zijn aangemeld. Vul hem anders zelf in (Entra ID → Overzicht)."))
        }
    }

    func signIn() {
        guard let config = GraphAuthConfig(tenant: tenant, clientID: clientID) else { return show(error: configurationProblem) }
        let pkce = PKCE.random(), state = PKCE.randomString()
        let session = ASWebAuthenticationSession(
            url: config.authorizeURL(pkce: pkce, state: state),
            callback: .customScheme(GraphAuthConfig.callbackScheme)
        ) { [weak self] url, error in
            Task { @MainActor in await self?.finishSignIn(config: config, pkce: pkce, state: state, url: url, error: error) }
        }
        session.presentationContextProvider = self
        self.session = session
        isBusy = true
        show(status: nil)
        if !session.start() {
            isBusy = false
            show(error: String(localized: "Het aanmeldvenster kon niet worden geopend."))
        }
    }

    private func finishSignIn(config: GraphAuthConfig, pkce: PKCE, state: String, url: URL?, error: Error?) async {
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

    func signOut() {
        KeychainStore.write("", for: Self.refreshTokenAccount)
        accessToken = nil
        isSignedIn = false
        show(status: String(localized: "Afgemeld. Het token is uit de sleutelhanger verwijderd."))
    }

    /// GET /me and today's events, summarized in a few lines.
    func test() async {
        guard let config = GraphAuthConfig(tenant: tenant, clientID: clientID) else { return show(error: configurationProblem) }
        isBusy = true
        defer { isBusy = false }
        do {
            if accessToken == nil {
                guard let refresh = KeychainStore.read(Self.refreshTokenAccount) else {
                    throw GraphError(code: "not_signed_in", description: String(localized: "Meld eerst aan."))
                }
                try await requestTokens(config: config, body: config.refreshBody(refreshToken: refresh))
            }
            let profile = try GraphProfile.parse(await get(GraphResponse.meURL))
            let events = try GraphEvent.parseList(await get(GraphResponse.calendarViewURL(day: Date())))
            show(status: Self.summary(profile: profile, events: events))
        } catch {
            if (error as? GraphError)?.code == "InvalidAuthenticationToken" { accessToken = nil }
            show(error: Self.message(for: error))
        }
    }

    private func requestTokens(config: GraphAuthConfig, body: Data) async throws {
        var request = URLRequest(url: config.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, _) = try await URLSession.shared.data(for: request)
        let tokens = try GraphTokens.parse(data)
        accessToken = tokens.accessToken
        if let refresh = tokens.refreshToken { KeychainStore.write(refresh, for: Self.refreshTokenAccount) }
        isSignedIn = true
    }

    private func get(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken ?? "")", forHTTPHeaderField: "Authorization")
        return try await URLSession.shared.data(for: request).0
    }

    private static func summary(profile: GraphProfile, events: [GraphEvent]) -> String {
        var lines = ["\(profile.displayName)\(profile.mail.map { " <\($0)>" } ?? "")"]
        lines.append(String(localized: "Vandaag: \(events.count) afspraken"))
        let time = Date.FormatStyle(date: .omitted, time: .shortened)
        for event in events.prefix(8) {
            let start = event.start.map { $0.formatted(time) } ?? "?"
            let online = event.isOnlineMeeting ? " · Teams" : ""
            lines.append("\(start)  \(event.subject) · \(String(localized: "\(event.attendeeCount) deelnemers"))\(online)")
        }
        return lines.joined(separator: "\n")
    }

    private static func message(for error: Error) -> String {
        (error as? GraphError)?.message ?? error.localizedDescription
    }

    private func show(status: String? = nil, error: String? = nil) {
        self.status = status
        self.error = error
    }
}

extension GraphAccount: ASWebAuthenticationPresentationContextProviding {
    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated { NSApp.keyWindow ?? NSApp.windows.first ?? ASPresentationAnchor() }
    }
}
