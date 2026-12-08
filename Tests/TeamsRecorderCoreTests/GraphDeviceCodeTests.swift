import Foundation
import Testing
@testable import TeamsRecorderCore

struct GraphDeviceCodeTests {
    private func data(_ text: String) -> Data { Data(text.utf8) }
    private let config = GraphAuthConfig(tenant: "organizations", clientID: "14d82eec-204b-4c2f-b7e8-296a70dab67e")!

    @Test func deviceCodeRequestHasClientAndScopes() {
        #expect(config.deviceCodeURL.absoluteString == "https://login.microsoftonline.com/organizations/oauth2/v2.0/devicecode")
        let body = String(decoding: config.deviceCodeBody(), as: UTF8.self)
        #expect(body == "client_id=14d82eec-204b-4c2f-b7e8-296a70dab67e&scope=offline_access%20User.Read%20Calendars.Read")
    }

    @Test func pollBodyHasDeviceCodeGrant() {
        let body = String(decoding: config.deviceTokenBody(deviceCode: "DC+1"), as: UTF8.self)
        #expect(body.contains("grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Adevice_code"))
        #expect(body.contains("device_code=DC%2B1"))
        #expect(!body.contains("client_secret"))
    }

    @Test func parsesDeviceCodeResponse() throws {
        let code = try GraphDeviceCode.parse(data(#"{"user_code":"ABCD1234","device_code":"dc","verification_uri":"https://microsoft.com/devicelogin","expires_in":900,"interval":5,"message":"To sign in..."}"#))
        #expect(code == GraphDeviceCode(deviceCode: "dc", userCode: "ABCD1234", verificationURI: URL(string: "https://microsoft.com/devicelogin")!, interval: 5, expiresIn: 900))
    }

    @Test func deviceCodeDefaultsIntervalAndExpiry() throws {
        let code = try GraphDeviceCode.parse(data(#"{"user_code":"A","device_code":"d","verification_uri":"https://microsoft.com/devicelogin"}"#))
        #expect(code.interval == 5)
        #expect(code.expiresIn == 900)
    }

    @Test func deviceCodeErrorBecomesGraphError() throws {
        let error = try #require(throws: GraphError.self) {
            try GraphDeviceCode.parse(data(#"{"error":"invalid_request","error_description":"AADSTS53003: Access has been blocked by Conditional Access policies."}"#))
        }
        #expect(error.aadstsCode == "AADSTS53003")
        #expect(error.explanation?.contains("Browser") == true)
    }

    @Test func rejectsIncompleteDeviceCodeResponse() {
        for body in [#"{"device_code":"d","verification_uri":"https://microsoft.com/devicelogin"}"#,
                     #"{"user_code":"A","device_code":"d"}"#,
                     #"{"user_code":"A","device_code":"d","verification_uri":"http://evil.example/x"}"#,
                     "<html>"] {
            #expect(throws: GraphError.self, "\(body)") { try GraphDeviceCode.parse(data(body)) }
        }
    }

    // MARK: Polling

    @Test func pollMapsPendingAndSlowDown() {
        #expect(GraphDevicePoll.parse(data(#"{"error":"authorization_pending","error_description":"AADSTS70016: pending"}"#)) == .pending)
        #expect(GraphDevicePoll.parse(data(#"{"error":"slow_down"}"#)) == .slowDown)
    }

    @Test func slowDownAddsFiveSeconds() {
        #expect(GraphDevicePoll.slowDown.nextInterval(after: 5) == 10)
        #expect(GraphDevicePoll.pending.nextInterval(after: 5) == 5)
    }

    @Test func pollReturnsTokens() {
        let poll = GraphDevicePoll.parse(data(#"{"access_token":"at","refresh_token":"rt","expires_in":3600,"scope":"User.Read Calendars.Read"}"#))
        #expect(poll == .signedIn(GraphTokens(accessToken: "at", refreshToken: "rt", expiresIn: 3600, scope: "User.Read Calendars.Read")))
    }

    @Test func pollFailsOnExpiredDeclinedAndBadCode() {
        for code in ["expired_token", "authorization_declined", "bad_verification_code"] {
            guard case .failed(let error) = GraphDevicePoll.parse(data(#"{"error":"\#(code)"}"#)) else {
                Issue.record("\(code) should fail")
                continue
            }
            #expect(error.code == code)
        }
        #expect(GraphDevicePoll.parse(data("oops")) == .failed(GraphError(code: "invalid_response", description: "oops")))
    }

    @Test func expiredTokenIsExplained() {
        #expect(GraphError(code: "expired_token", description: "").explanation?.contains("verlopen") == true)
        #expect(GraphError(code: "authorization_declined", description: "").explanation?.contains("geweigerd") == true)
    }
}
