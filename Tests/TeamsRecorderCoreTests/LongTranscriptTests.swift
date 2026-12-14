import Foundation
import Testing
@testable import TeamsRecorderCore

struct LongTranscriptTests {
    func segment(_ speaker: Speaker, _ start: TimeInterval, _ text: String) -> TranscriptSegment {
        TranscriptSegment(speaker: speaker, start: start, end: start + 1, text: text)
    }

    @Test func compactMergesOneSpeakerWithOneTimestamp() {
        let transcript = Transcript(segments: [
            segment(.others, 0, "Zullen we beginnen?"),
            segment(.others, 3, "Eerst de demo."),
            segment(.me, 6, "Goed."),
            segment(.others, 9, "Dan de planning."),
        ], engine: "", language: "nl", createdAt: Date())

        #expect(transcript.compactLines() == [
            "[00:00] Anderen: Zullen we beginnen? Eerst de demo.",
            "[00:06] Ik: Goed.",
            "[00:09] Anderen: Dan de planning.",
        ])
    }

    @Test func compactStartsANewBlockAfterTwoMinutes() {
        let transcript = Transcript(segments: [
            segment(.others, 0, "Een."), segment(.others, 119, "Twee."), segment(.others, 120, "Drie."),
        ], engine: "", language: "nl", createdAt: Date())

        #expect(transcript.compactLines() == ["[00:00] Anderen: Een. Twee.", "[02:00] Anderen: Drie."])
    }

    let mac48 = MacHardware(memoryGB: 48, isAppleSilicon: true)
    let mac24 = MacHardware(memoryGB: 24, isAppleSilicon: true)

    @Test func shortTranscriptUsesTheDefaultContext() {
        #expect(ContextPlanner.localPlan(transcriptTokens: 20_000, meetingMinutes: 30, hardware: mac48) == .whole(contextSize: 32_768))
    }

    @Test func longTranscriptGetsALargerContextWhenTheMacHasTheMemory() {
        #expect(ContextPlanner.localPlan(transcriptTokens: 34_000, meetingMinutes: 40, hardware: mac48) == .whole(contextSize: 65_536))
        #expect(ContextPlanner.localPlan(transcriptTokens: 100_000, meetingMinutes: 40, hardware: mac48) == .whole(contextSize: 131_072))
    }

    @Test func tooLongForThisMacIsSummarizedInParts() {
        #expect(ContextPlanner.localPlan(transcriptTokens: 100_000, meetingMinutes: 40, hardware: mac24) == .inParts(contextSize: 65_536, partTokens: 59_536))
        #expect(ContextPlanner.localPlan(transcriptTokens: 200_000, meetingMinutes: 40, hardware: mac48) == .inParts(contextSize: 131_072, partTokens: 125_072))
    }

    @Test func longMeetingIsReadInHalfHourParts() {
        // 140 minutes, 36k tokens: five parts of about 7.7k tokens in the default context.
        #expect(ContextPlanner.localPlan(transcriptTokens: 36_000, meetingMinutes: 140, hardware: mac48)
            == .inParts(contextSize: 32_768, partTokens: 7_700))
        #expect(ContextPlanner.localPlan(transcriptTokens: 10_000, meetingMinutes: 44, hardware: mac48) == .whole(contextSize: 32_768))
    }

    @Test func partsKeepLinesWholeAndStayWithinTheLimit() {
        let line = String(repeating: "a", count: 100) // 40 tokens + 1 for the newline
        let parts = TranscriptParts.split(Array(repeating: line, count: 10), maxTokens: 100)

        #expect(parts.count == 5)
        #expect(parts.allSatisfy { ContextPlanner.estimatedTokens($0) <= 100 })
        #expect(parts.joined(separator: "\n") == Array(repeating: line, count: 10).joined(separator: "\n"))
    }

    @Test func llamaServerContextErrorIsRecognized() {
        let body = #"{"error":{"code":400,"message":"request (49548 tokens) exceeds the available context size (32768 tokens), try increasing it","type":"exceed_context_size_error"}}"#
        #expect(ChatRequestError(status: 400, body: body) == .contextTooLong)
    }

    @Test func openAIContextErrorIsRecognized() {
        let body = #"{"error":{"message":"This model's maximum context length is 128000 tokens.","code":"context_length_exceeded"}}"#
        #expect(ChatRequestError(status: 400, body: body) == .contextTooLong)
    }

    @Test func statusCodesBecomeReadableErrors() {
        #expect(ChatRequestError(status: 401, body: "{}") == .unauthorized)
        #expect(ChatRequestError(status: 404, body: "{}") == .modelNotFound)
        #expect(ChatRequestError(status: 429, body: "{}") == .rateLimited)
        #expect(ChatRequestError(status: 503, body: "{}") == .serverError)
        #expect(ChatRequestError(status: 400, body: "{}") == .failed(status: 400))
        #expect(ChatRequestError.unauthorized.localizedDescription.contains("API-sleutel"))
        #expect(!ChatRequestError.contextTooLong.localizedDescription.contains("HTTP"))
    }

    @Test func combineMessagesKeepTheInstructionsAndNumberTheNotes() {
        let messages = SummaryPrompt.combineMessages(
            instructions: "Vat samen.", metadata: RecordingMetadata(startedAt: Date()), notes: ["Eerste.", "Tweede."], language: "en"
        )
        #expect(messages[0].content == "Vat samen.")
        #expect(messages[1].content.contains("Notes on part 1 of 2:\n\nEerste."))
        #expect(messages[1].content.contains("Notes on part 2 of 2:\n\nTweede."))
        #expect(messages[1].content.hasSuffix(SummaryLanguage.sentence(for: "en")))
    }

    @Test func partNotesAreWrittenInTheSummaryLanguage() {
        let messages = SummaryPrompt.partMessages(metadata: RecordingMetadata(startedAt: Date()), part: "x", number: 1, of: 2, language: "en")
        #expect(messages[0].content.contains("Write the notes, topic titles included, in English."))
        #expect(messages[0].content.hasSuffix(SummaryLanguage.onlyWhatWasSaid))
        #expect(!messages[0].content.contains("taal van het transcript"))
    }
}

struct WholeMeetingModelTests {
    private let mac48 = MacHardware(memoryGB: 48, isAppleSilicon: true)

    @Test func modelThatReadsLongMeetingsSkipsTheHalfHourParts() {
        #expect(ContextPlanner.localPlan(transcriptTokens: 60_000, meetingMinutes: 163, hardware: mac48, readsLongMeetingsWhole: true)
                == .whole(contextSize: 131_072))
    }

    @Test func otherModelsStillReadLongMeetingsInParts() {
        if case .inParts = ContextPlanner.localPlan(transcriptTokens: 60_000, meetingMinutes: 163, hardware: mac48) {} else {
            Issue.record("expected parts")
        }
    }

    @Test func tooLongForTheLargestContextStillGoesInParts() {
        if case .inParts = ContextPlanner.localPlan(transcriptTokens: 200_000, meetingMinutes: 400, hardware: mac48, readsLongMeetingsWhole: true) {} else {
            Issue.record("expected parts")
        }
    }

    @Test func splitModelLivesInItsOwnFolder() throws {
        let model = try #require(LocalChatModel.named("qwen4-35b-a3b"))
        #expect(model.localPaths == ["qwen4-35b-a3b/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf",
                                     "qwen4-35b-a3b/Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf"])
        #expect(model.downloadURLs[1].absoluteString.hasSuffix("/resolve/main/UD-IQ4_XS/Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf"))
    }

    @Test func singleFileModelStaysAtTheTop() throws {
        #expect(try #require(LocalChatModel.named("gemma-4-12b")).localPath == "gemma-4-12b-it-Q4_K_M.gguf")
    }

    @Test func onlyOfferedWithEnoughMemory() {
        #expect(!LocalChatModelAdvisor.supported(on: MacHardware(memoryGB: 32, isAppleSilicon: true)).contains { $0.id == "qwen4-35b-a3b" })
        #expect(LocalChatModelAdvisor.supported(on: mac48).contains { $0.id == "qwen4-35b-a3b" })
        #expect(LocalChatModelAdvisor.supported(on: mac48).contains { $0.id == "luceqwen4-35b-fast" })
        #expect(!LocalChatModelAdvisor.supported(on: MacHardware(memoryGB: 32, isAppleSilicon: true)).contains { $0.id == "luceqwen4-35b-fast" })
    }
}
