import Foundation
import Testing
@testable import TeamsRecorderCore

struct ProviderCheckTests {
    @Test func openRouterChecksTheKeyEndpoint() throws {
        let request = try #require(ProviderCheck.request(for: Provider(id: "o", name: "O", baseURL: "https://openrouter.ai/api/v1/"), apiKey: "sk-demo"))
        #expect(request.url?.absoluteString == "https://openrouter.ai/api/v1/key")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer sk-demo")
    }

    @Test func otherServersListTheirModels() throws {
        let request = try #require(ProviderCheck.request(for: Provider(id: "l", name: "L", baseURL: "http://localhost:11434/v1"), apiKey: ""))
        #expect(request.url?.absoluteString == "http://localhost:11434/v1/models")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func rejectsAnInvalidURL() {
        #expect(ProviderCheck.request(for: Provider(id: "x", name: "X", baseURL: "https://"), apiKey: "") == nil)
        #expect(ProviderCheck.request(for: Provider(id: "y", name: "Y", baseURL: "localhost:1234"), apiKey: "") == nil)
    }

    @Test func countsModels() {
        let body = Data(#"{"data":[{"id":"a"},{"id":"b"}]}"#.utf8)
        #expect(ProviderCheck.outcome(status: 200, body: body) == .connected(models: 2))
        #expect(ProviderCheck.outcome(status: 200, body: Data(#"{"data":{"label":"x"}}"#.utf8)) == .connected(models: nil))
    }

    @Test func namesTheProblem() {
        #expect(ProviderCheck.outcome(status: 401, body: Data()) == .unauthorized(status: 401))
        #expect(ProviderCheck.outcome(status: 403, body: Data()) == .unauthorized(status: 403))
        #expect(ProviderCheck.outcome(status: 404, body: Data()) == .notFound)
        #expect(ProviderCheck.outcome(status: 500, body: Data("secret detail".utf8)) == .failed(status: 500))
        #expect(!ProviderCheck.Outcome.failed(status: 500).message.contains("secret"))
    }
}

struct ProviderInputTests {
    @Test func removesSpacesAndLineBreaksFromAPastedKey() {
        #expect(ProviderInput.cleaned(" sk-or-v1-abc\n") == "sk-or-v1-abc")
        #expect(ProviderInput.cleaned("https://openrouter.ai/api/v1 \r\n") == "https://openrouter.ai/api/v1")
        #expect(ProviderInput.cleaned("\tsk-abc\u{00A0}") == "sk-abc")
    }

    @Test func summaryShowsStartEndAndLength() {
        #expect(ProviderInput.keySummary("sk-or-v1-0123456789abcdef") == "sk-or-…cdef · 25 tekens")
        #expect(ProviderInput.keySummary("short") == "5 tekens")
        #expect(ProviderInput.keySummary("") == nil)
    }
}
