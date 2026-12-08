import Foundation
import Testing
@testable import TeamsRecorderCore

struct GraphAuthTests {
    private let clientID = "11111111-2222-3333-4444-555555555555"

    private func config(tenant: String = "organizations") -> GraphAuthConfig {
        GraphAuthConfig(tenant: tenant, clientID: clientID)!
    }

    // MARK: Configuration

    @Test func acceptsGuidDomainAndCommonTenants() {
        for tenant in ["organizations", "common", "Organizations", "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", "contoso.onmicrosoft.com", " contoso.nl "] {
            #expect(GraphAuthConfig(tenant: tenant, clientID: clientID) != nil, "\(tenant)")
        }
    }

    @Test func rejectsUnusableTenant() {
        for tenant in ["", "contoso", "https://login.microsoftonline.com/x", "a/b.com", "../evil.com"] {
            #expect(GraphAuthConfig(tenant: tenant, clientID: clientID) == nil, "\(tenant)")
            #expect(GraphAuthConfig.problem(tenant: tenant, clientID: clientID)?.contains("Tenant ID") == true)
        }
    }

    @Test func rejectsClientIDThatIsNoGuid() {
        for id in ["", "my-app", "11111111-2222-3333-4444"] {
            #expect(GraphAuthConfig(tenant: "common", clientID: id) == nil)
            #expect(GraphAuthConfig.problem(tenant: "common", clientID: id)?.contains("Client ID") == true)
        }
    }

    // MARK: PKCE

    @Test func pkceChallengeIsBase64URLOfSha256() {
        // Expected value from: printf '<verifier>' | openssl dgst -sha256 -binary | base64, made URL-safe.
        let pkce = PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r7wW1gFWFOEjXk")
        #expect(pkce.challenge == "bwWFMyPfdG9qreDhH2lmftFx_dFeLDalzcT1gb_j68g")
    }

    @Test func randomVerifierIsUrlSafeAndUnique() {
        let a = PKCE.random(), b = PKCE.random()
        #expect(a.verifier.count == 43)
        #expect(a.verifier != b.verifier)
        #expect(a.verifier.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
    }

    // MARK: URLs and bodies

    @Test func authorizeURLHasPkceScopesAndRedirect() throws {
        let url = config(tenant: "contoso.onmicrosoft.com").authorizeURL(pkce: PKCE(verifier: "v"), state: "s1")
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(components.host == "login.microsoftonline.com")
        #expect(components.path == "/contoso.onmicrosoft.com/oauth2/v2.0/authorize")
        #expect(items["client_id"] == clientID)
        #expect(items["response_type"] == "code")
        #expect(items["redirect_uri"] == "msauth.nl.sourcelabs.teamsrecorder://auth")
        #expect(items["scope"] == "offline_access User.Read Calendars.Read")
        #expect(items["state"] == "s1")
        #expect(items["code_challenge"] == PKCE(verifier: "v").challenge)
        #expect(items["code_challenge_method"] == "S256")
    }

    @Test func tokenURLUsesTheTenant() {
        #expect(config().tokenURL.absoluteString == "https://login.microsoftonline.com/organizations/oauth2/v2.0/token")
    }

    @Test func codeRedemptionBodyHasVerifierAndNoSecret() {
        let body = String(decoding: config().codeRedemptionBody(code: "a/b+c", verifier: "ver"), as: UTF8.self)
        #expect(body.contains("grant_type=authorization_code"))
        #expect(body.contains("code=a%2Fb%2Bc"))
        #expect(body.contains("code_verifier=ver"))
        #expect(body.contains("redirect_uri=msauth.nl.sourcelabs.teamsrecorder%3A%2F%2Fauth"))
        #expect(body.contains("scope=offline_access%20User.Read%20Calendars.Read"))
        #expect(!body.contains("client_secret"))
    }

    @Test func refreshBodyHasTheRefreshToken() {
        let body = String(decoding: config().refreshBody(refreshToken: "r&t"), as: UTF8.self)
        #expect(body.contains("grant_type=refresh_token"))
        #expect(body.contains("refresh_token=r%26t"))
    }

    // MARK: Callback

    @Test func readsCodeFromTheRedirect() throws {
        let url = URL(string: "msauth.nl.sourcelabs.teamsrecorder://auth?code=abc&state=s1&session_state=x")!
        #expect(try GraphCallback.code(from: url, expectedState: "s1") == "abc")
    }

    @Test func rejectsRedirectWithOtherState() {
        let url = URL(string: "msauth.nl.sourcelabs.teamsrecorder://auth?code=abc&state=other")!
        #expect(throws: GraphError(code: "state_mismatch", description: "")) {
            try GraphCallback.code(from: url, expectedState: "s1")
        }
    }

    @Test func rejectsRedirectWithoutCode() {
        let url = URL(string: "msauth.nl.sourcelabs.teamsrecorder://auth?state=s1")!
        #expect(throws: GraphError(code: "missing_code", description: "")) {
            try GraphCallback.code(from: url, expectedState: "s1")
        }
    }

    @Test func rejectsRedirectToAnotherScheme() {
        #expect(throws: GraphError.self) {
            try GraphCallback.code(from: URL(string: "evil://auth?code=a&state=s1")!, expectedState: "s1")
        }
    }

    @Test func turnsErrorRedirectIntoGraphError() throws {
        let url = URL(string: "msauth.nl.sourcelabs.teamsrecorder://auth?error=consent_required&error_description=AADSTS65001%3A%20The%20user%20or%20administrator%20has%20not%20consented&state=s1")!
        let error = try #require(throws: GraphError.self) { try GraphCallback.code(from: url, expectedState: "s1") }
        #expect(error.aadstsCode == "AADSTS65001")
        #expect(error.message.contains("admin consent"))
    }
}
