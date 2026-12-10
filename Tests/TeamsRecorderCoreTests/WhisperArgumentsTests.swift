import Foundation
import Testing
@testable import TeamsRecorderCore

struct WhisperArgumentsTests {
    private let model = URL(fileURLWithPath: "/m/ggml-large-v3.bin")
    private let wav = URL(fileURLWithPath: "/w/input.wav")
    private let output = URL(fileURLWithPath: "/w/output")

    @Test func neverFeedsPreviousTextBackAsContext() {
        let arguments = WhisperArguments.transcribe(model: model, wav: wav, language: "nl", outputBase: output, vadModel: nil)
        let index = try? #require(arguments.firstIndex(of: "-mc"))
        #expect(index.map { arguments[$0 + 1] } == "0")
        #expect(!arguments.contains("--vad"))
    }

    @Test func usesVADWhenItsModelIsThere() {
        let vad = URL(fileURLWithPath: "/m/\(WhisperArguments.vadModelFileName)")
        let arguments = WhisperArguments.transcribe(model: model, wav: wav, language: "nl", outputBase: output, vadModel: vad)
        #expect(arguments.suffix(3) == ["--vad", "-vm", vad.path])
        #expect(arguments.contains("-mc"))
    }
}
