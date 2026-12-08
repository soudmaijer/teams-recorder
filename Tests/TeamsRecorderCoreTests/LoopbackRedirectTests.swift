import Foundation
import Network
import Testing
@testable import TeamsRecorderCore

struct LoopbackRedirectTests {
    private let config = GraphAuthConfig(tenant: "organizations", clientID: "14d82eec-204b-4c2f-b7e8-296a70dab67e")!

    // MARK: URLs

    @Test func loopbackRedirectIsLocalhostWithPort() {
        #expect(GraphAuthConfig.loopbackRedirectURI(port: 53123) == "http://localhost:53123")
    }

    @Test func authorizeURLAndRedemptionUseTheSameLoopbackRedirect() throws {
        let redirect = GraphAuthConfig.loopbackRedirectURI(port: 53123)
        let url = config.authorizeURL(pkce: PKCE(verifier: "v"), state: "s", redirectURI: redirect)
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(items.first { $0.name == "redirect_uri" }?.value == "http://localhost:53123")
        #expect(items.first { $0.name == "client_id" }?.value == "14d82eec-204b-4c2f-b7e8-296a70dab67e")
        let body = String(decoding: config.codeRedemptionBody(code: "c", verifier: "v", redirectURI: redirect), as: UTF8.self)
        #expect(body.contains("redirect_uri=http%3A%2F%2Flocalhost%3A53123"))
    }

    // MARK: Request parsing

    @Test func readsCodeFromRequest() throws {
        let head = "GET /?code=abc&state=s1&session_state=x HTTP/1.1\r\nHost: localhost:5000\r\n\r\n"
        #expect(try LoopbackRedirect.code(fromRequest: head, expectedState: "s1") == "abc")
    }

    @Test func ignoresRequestsThatAreNoRedirect() throws {
        for head in ["GET /favicon.ico HTTP/1.1\r\n\r\n", "GET / HTTP/1.1\r\n\r\n", "POST /?code=a&state=s1 HTTP/1.1\r\n\r\n", "", "garbage"] {
            #expect(try LoopbackRedirect.code(fromRequest: head, expectedState: "s1") == nil, "\(head)")
        }
    }

    @Test func ignoresRequestWithOtherOrMissingState() throws {
        // A wrong or missing state is not our redirect: keep waiting rather than fail a good sign-in.
        #expect(try LoopbackRedirect.code(fromRequest: "GET /?code=abc&state=other HTTP/1.1\r\n\r\n", expectedState: "s1") == nil)
        #expect(try LoopbackRedirect.code(fromRequest: "GET /?code=abc HTTP/1.1\r\n\r\n", expectedState: "s1") == nil)
        #expect(try LoopbackRedirect.code(fromRequest: "GET /?error=x&state=other HTTP/1.1\r\n\r\n", expectedState: "s1") == nil)
    }

    @Test func ignoresRequestWithNonLoopbackHost() throws {
        let head = "GET /?code=abc&state=s1 HTTP/1.1\r\nHost: evil.example.com\r\n\r\n"
        #expect(try LoopbackRedirect.code(fromRequest: head, expectedState: "s1", host: "evil.example.com") == nil)
    }

    @Test func parsesCodeWithRawCharactersURLComponentsWouldReject() throws {
        // A raw "|" or "+" in a value must not make the whole redirect unparseable.
        let head = "GET /?code=a|b&state=s1 HTTP/1.1\r\n\r\n"
        #expect(try LoopbackRedirect.code(fromRequest: head, expectedState: "s1") == "a|b")
    }

    @Test func rejectsRequestWithEmptyCode() {
        #expect(throws: GraphError(code: "missing_code", description: "")) {
            try LoopbackRedirect.code(fromRequest: "GET /?code=&state=s1 HTTP/1.1\r\n\r\n", expectedState: "s1")
        }
    }

    @Test func turnsErrorRequestIntoGraphError() throws {
        let head = "GET /?error=access_denied&error_description=AADSTS65004%3A%20User%20declined&state=s1 HTTP/1.1\r\n\r\n"
        let error = try #require(throws: GraphError.self) { try LoopbackRedirect.code(fromRequest: head, expectedState: "s1") }
        #expect(error.code == "access_denied")
        #expect(error.description == "AADSTS65004: User declined")
    }

    @Test func responsePageIsDutchAndClosesTheConnection() {
        let page = String(decoding: LoopbackRedirect.response(succeeded: true), as: UTF8.self)
        #expect(page.hasPrefix("HTTP/1.1 200 OK\r\n"))
        #expect(page.contains("Connection: close"))
        #expect(page.contains("Klaar, je kunt dit tabblad sluiten."))
    }

    // MARK: Listener

    @Test func listenerReturnsCodeFromBrowserRequest() async throws {
        let server = try LoopbackRedirectServer(expectedState: "s1")
        let port = try await server.start()
        #expect(port > 0)
        let code = Task { try await server.code(timeout: 10) }
        let page = try await Self.get("http://127.0.0.1:\(port)/?code=abc&state=s1")
        #expect(try await code.value == "abc")
        #expect(page.contains("Klaar"))
    }

    @Test func listenerAnswersOnIPv6LoopbackToo() async throws {
        let server = try LoopbackRedirectServer(expectedState: "s1")
        let port = try await server.start()
        let code = Task { try await server.code(timeout: 10) }
        _ = try await Self.get("http://[::1]:\(port)/?code=v6&state=s1")
        #expect(try await code.value == "v6")
    }

    @Test func listenerKeepsWaitingAfterFaviconRequest() async throws {
        let server = try LoopbackRedirectServer(expectedState: "s1")
        let port = try await server.start()
        let code = Task { try await server.code(timeout: 10) }
        _ = try? await Self.get("http://127.0.0.1:\(port)/favicon.ico")
        _ = try await Self.get("http://127.0.0.1:\(port)/?code=after&state=s1")
        #expect(try await code.value == "after")
    }

    @Test func listenerIgnoresStateMismatchAndKeepsWaiting() async throws {
        let server = try LoopbackRedirectServer(expectedState: "s1")
        let port = try await server.start()
        let code = Task { try await server.code(timeout: 10) }
        _ = try? await Self.get("http://127.0.0.1:\(port)/?code=abc&state=forged")
        _ = try await Self.get("http://127.0.0.1:\(port)/?code=real&state=s1")
        #expect(try await code.value == "real")
    }

    @Test func listenerTimesOut() async throws {
        let server = try LoopbackRedirectServer(expectedState: "s1")
        _ = try await server.start()
        await #expect(throws: GraphError(code: "timeout", description: "")) { try await server.code(timeout: 0.2) }
    }

    @Test func listenerCanBeCancelled() async throws {
        let server = try LoopbackRedirectServer(expectedState: "s1")
        _ = try await server.start()
        server.cancel()
        await #expect(throws: GraphError(code: "cancelled", description: "")) { try await server.code(timeout: 10) }
    }

    private static func get(_ url: String) async throws -> String {
        let session = URLSession(configuration: .ephemeral)
        return String(decoding: try await session.data(from: URL(string: url)!).0, as: UTF8.self)
    }
}
