import Foundation
import Testing
@testable import TeamsRecorderCore

struct GraphResponseTests {
    private func data(_ text: String) -> Data { Data(text.utf8) }

    // MARK: Tokens

    @Test func parsesTokenResponse() throws {
        let tokens = try GraphTokens.parse(data(#"{"token_type":"Bearer","expires_in":4000,"access_token":"at","refresh_token":"rt"}"#))
        #expect(tokens == GraphTokens(accessToken: "at", refreshToken: "rt", expiresIn: 4000))
    }

    @Test func tokenErrorBecomesGraphErrorWithExplanation() throws {
        let body = #"{"error":"invalid_grant","error_description":"AADSTS65001: The user or administrator has not consented to use the application.\r\nTrace ID: x","error_codes":[65001]}"#
        let error = try #require(throws: GraphError.self) { try GraphTokens.parse(data(body)) }
        #expect(error.code == "invalid_grant")
        #expect(error.aadstsCode == "AADSTS65001")
        #expect(error.message.hasPrefix("invalid_grant: AADSTS65001: The user or administrator has not consented"))
        #expect(!error.message.contains("Trace ID"))
        #expect(error.message.contains("beheerder"))
    }

    @Test func rejectsTokenResponseWithoutAccessToken() {
        #expect(throws: GraphError(code: "invalid_response", description: "no access_token")) {
            try GraphTokens.parse(Data(#"{"token_type":"Bearer"}"#.utf8))
        }
    }

    @Test func rejectsTokenResponseThatIsNoJson() {
        #expect(throws: GraphError.self) { try GraphTokens.parse(Data("<html>".utf8)) }
    }

    // MARK: Error mapping

    @Test func explainsKnownErrors() {
        let cases = [
            "AADSTS50011": "redirect-URI",
            "AADSTS700016": "client ID",
            "AADSTS90002": "tenant",
            "AADSTS7000218": "public client",
        ]
        for (code, phrase) in cases {
            let error = GraphError(code: "invalid_request", description: "\(code): something")
            #expect(error.explanation?.contains(phrase) == true, "\(code)")
        }
    }

    @Test func unknownErrorShowsOnlyTheExactText() {
        let error = GraphError(code: "server_error", description: "AADSTS12345: odd")
        #expect(error.explanation == nil)
        #expect(error.message == "server_error: AADSTS12345: odd")
    }

    // MARK: Graph

    @Test func parsesProfileFallingBackToUserPrincipalName() throws {
        #expect(try GraphProfile.parse(data(#"{"displayName":"Sanne de Boer","mail":"sanne@contoso.nl"}"#)) == GraphProfile(displayName: "Sanne de Boer", mail: "sanne@contoso.nl"))
        #expect(try GraphProfile.parse(data(#"{"displayName":"S","mail":null,"userPrincipalName":"s@contoso.nl"}"#)).mail == "s@contoso.nl")
    }

    @Test func graphErrorBodyBecomesGraphError() throws {
        let body = #"{"error":{"code":"ErrorAccessDenied","message":"Access is denied. Check credentials and try again."}}"#
        let error = try #require(throws: GraphError.self) { try GraphEvent.parseList(data(body)) }
        #expect(error.code == "ErrorAccessDenied")
        #expect(error.explanation?.contains("Calendars.Read") == true)
    }

}

struct GraphErrorExplanationTests {
    @Test func explainsThrottling() {
        #expect(GraphError(code: "TooManyRequests", description: "Too many requests").explanation?.contains("even te wachten") == true)
    }

    @Test func explainsSignInOptionErrors() {
        let cases = [
            "AADSTS53003": "geregistreerd apparaat",
            "AADSTS65001": "toestemming",
            "AADSTS65002": "Graph Command Line Tools",
            "AADSTS50020": "Organisatie Automatisch",
            "AADSTS90072": "Organisatie Automatisch",
            "AADSTS70020": "verlopen",
            "AADSTS50199": "Browser",
            "AADSTS50105": "Probeer Microsoft Office",
        ]
        for (code, phrase) in cases {
            let error = GraphError(code: "invalid_grant", description: "\(code): something")
            #expect(error.explanation?.contains(phrase) == true, "\(code)")
        }
    }

    @Test func plainCodeExplainedWhenDescriptionAddsAnUnknownAadsts() {
        // access_denied with an AADSTS number not in the list must still get the plain-code explanation.
        let error = GraphError(code: "access_denied", description: "AADSTS65004: user declined")
        #expect(error.explanation?.contains("afgebroken") == true)
    }

    @Test func explainsCodesWithoutAadsts() {
        #expect(GraphError(code: "access_denied", description: "").explanation?.contains("afgebroken") == true)
        #expect(GraphError(code: "cancelled", description: "").explanation?.contains("afgebroken") == true)
        #expect(GraphError(code: "timeout", description: "").explanation?.contains("5 minuten") == true)
        #expect(GraphError(code: "expired_token", description: "").explanation?.contains("verlopen") == true)
    }

    @Test func tokenResponseKeepsGrantedScopes() throws {
        let tokens = try GraphTokens.parse(Data(#"{"access_token":"at","scope":"User.Read Calendars.Read"}"#.utf8))
        #expect(tokens.scope == "User.Read Calendars.Read")
    }
}

@Suite struct GraphIDTokenTests {
    private func token(_ claims: String) -> String {
        let payload = Data(claims.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return "e30.\(payload).sig"
    }

    @Test func accountShowsNameAndUserName() {
        #expect(GraphTokens.account(fromIDToken: token(#"{"name":"Sanne de Boer","preferred_username":"sanne@example.com"}"#)) == "Sanne de Boer <sanne@example.com>")
    }

    @Test func accountWithOnlyUserName() {
        #expect(GraphTokens.account(fromIDToken: token(#"{"preferred_username":"sanne@example.com"}"#)) == "sanne@example.com")
    }

    @Test func malformedTokenGivesNoAccount() {
        #expect(GraphTokens.account(fromIDToken: "not-a-jwt") == nil)
        #expect(GraphTokens.account(fromIDToken: "a.!!!.c") == nil)
        #expect(GraphTokens.account(fromIDToken: token(#"{"sub":"x"}"#)) == nil)
    }

    @Test func tokenResponseCarriesTheAccount() throws {
        let body = #"{"access_token":"a","id_token":"\#(token(#"{"name":"Sanne de Boer","preferred_username":"sanne@example.com"}"#))"}"#
        #expect(try GraphTokens.parse(Data(body.utf8)).account == "Sanne de Boer <sanne@example.com>")
    }
}
