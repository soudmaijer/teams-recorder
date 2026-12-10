import CryptoKit
import Foundation

/// Microsoft Graph access on behalf of the user: a public client (a Microsoft first-party app or the
/// user's own app registration, no secret), a tenant, and the delegated permissions the app asks for.
public struct GraphAuthConfig: Equatable, Sendable {
    public static let explicitScopes = ["offline_access", "User.Read", "Calendars.Read"]
    /// Microsoft Office is preauthorized for Graph only with `.default`; asking for named scopes gives AADSTS65002.
    public static let defaultScopes = ["https://graph.microsoft.com/.default", "offline_access"]
    /// The MSAL convention for iOS and macOS apps. ASWebAuthenticationSession catches it without a URL handler.
    public static let redirectURI = "msauth.nl.sourcelabs.teamsrecorder://auth"
    public static let callbackScheme = "msauth.nl.sourcelabs.teamsrecorder"

    public let tenant: String
    public let clientID: String

    /// Nil when the tenant or client ID is not usable; see `problem(tenant:clientID:)` for the reason.
    public init?(tenant: String, clientID: String) {
        guard Self.problem(tenant: tenant, clientID: clientID) == nil else { return nil }
        self.tenant = tenant.trimmingCharacters(in: .whitespaces)
        self.clientID = clientID.trimmingCharacters(in: .whitespaces).lowercased()
    }

    public static func problem(tenant: String, clientID: String) -> String? {
        if !isValidTenant(tenant.trimmingCharacters(in: .whitespaces)) {
            return String(localized: "Tenant ID moet een GUID, een domein (contoso.onmicrosoft.com), organizations of common zijn.")
        }
        if !isGUID(clientID.trimmingCharacters(in: .whitespaces)) {
            return String(localized: "Client ID moet een GUID zijn (Application (client) ID van de app-registratie).")
        }
        return nil
    }

    static func isValidTenant(_ tenant: String) -> Bool {
        if ["organizations", "common"].contains(tenant.lowercased()) { return true }
        if isGUID(tenant) { return true }
        return tenant.range(of: #"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"#, options: .regularExpression) != nil
    }

    static func isGUID(_ text: String) -> Bool { UUID(uuidString: text) != nil }

    /// The scopes this client asks for: `.default` for Microsoft Office, named scopes for the others.
    public var scopes: [String] {
        clientID == GraphApp.office.presetClientID ? Self.defaultScopes : Self.explicitScopes
    }

    var baseURL: String { "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0" }
    public var tokenURL: URL { URL(string: "\(baseURL)/token")! }

    public var deviceCodeURL: URL { URL(string: "\(baseURL)/devicecode")! }

    /// The redirect of the browser sign-in: Microsoft's first-party public clients accept
    /// `http://localhost` on any port.
    public static func loopbackRedirectURI(port: UInt16) -> String { "http://localhost:\(port)" }

    public func authorizeURL(pkce: PKCE, state: String, redirectURI: String = Self.redirectURI) -> URL {
        var components = URLComponents(string: "\(baseURL)/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_mode", value: "query"),
            URLQueryItem(name: "scope", value: scopes.joined(separator: " ")),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "prompt", value: "select_account"),
        ]
        return components.url!
    }

    /// Form body that redeems the authorization code. No client secret: this is a public client.
    /// `redirectURI` must be identical to the one in the authorize URL.
    public func codeRedemptionBody(code: String, verifier: String, redirectURI: String = Self.redirectURI) -> Data {
        Self.formBody([
            ("client_id", clientID), ("grant_type", "authorization_code"), ("code", code),
            ("redirect_uri", redirectURI), ("code_verifier", verifier),
            ("scope", scopes.joined(separator: " ")),
        ])
    }

    public func refreshBody(refreshToken: String) -> Data {
        Self.formBody([
            ("client_id", clientID), ("grant_type", "refresh_token"), ("refresh_token", refreshToken),
            ("scope", scopes.joined(separator: " ")),
        ])
    }

    /// Starts the device code flow (RFC 8628).
    public func deviceCodeBody() -> Data {
        Self.formBody([("client_id", clientID), ("scope", scopes.joined(separator: " "))])
    }

    /// One poll of the token endpoint during the device code flow.
    public func deviceTokenBody(deviceCode: String) -> Data {
        Self.formBody([
            ("client_id", clientID), ("grant_type", "urn:ietf:params:oauth:grant-type:device_code"),
            ("device_code", deviceCode),
        ])
    }

    static func formBody(_ fields: [(String, String)]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let text = fields
            .map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: allowed)!)" }
            .joined(separator: "&")
        return Data(text.utf8)
    }
}

/// Proof Key for Code Exchange (RFC 7636) with the S256 method.
public struct PKCE: Sendable {
    public let verifier: String
    public let challenge: String

    public init(verifier: String) {
        self.verifier = verifier
        challenge = Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    /// 32 random bytes give a 43-character verifier, the RFC minimum.
    public static func random() -> PKCE {
        PKCE(verifier: randomString())
    }

    public static func randomString() -> String {
        var generator = SystemRandomNumberGenerator()
        return base64URL(Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Reads the authorization code from the redirect, or the error Microsoft sent instead.
public enum GraphCallback {
    public static func code(from url: URL, expectedState: String) throws -> String {
        guard url.absoluteString.hasPrefix(GraphAuthConfig.redirectURI) else {
            throw GraphError(code: "unexpected_redirect", description: url.absoluteString)
        }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let value = { (name: String) in items.first { $0.name == name }?.value }
        if let error = value("error") {
            throw GraphError(code: error, description: value("error_description") ?? "")
        }
        guard value("state") == expectedState else {
            throw GraphError(code: "state_mismatch", description: "")
        }
        guard let code = value("code"), !code.isEmpty else {
            throw GraphError(code: "missing_code", description: "")
        }
        return code
    }
}
