import Foundation
import Testing
@testable import TeamsRecorderCore

struct SpeechBlocksTests {
    private let vadOutput = """
    whisper_vad_segments_from_probs: Final speech segments after filtering: 3
    whisper_vad_segments_from_probs: VAD segment 0: start = 31.71, end = 32.22 (duration: 0.51)
    whisper_vad_segments_from_probs: VAD segment 1: start = 745.67, end = 746.30 (duration: 0.63)
    whisper_vad_segments_from_probs: VAD segment 2: start = 747.04, end = 750.11 (duration: 3.07)
    some other line
    """

    @Test func readsTheSpeechFromTheVADOutput() {
        #expect(SpeechBlocks.speech(inVADOutput: vadOutput) == [31.71...32.22, 745.67...746.30, 747.04...750.11])
    }

    @Test func aMumbleLongBeforeASentenceIsItsOwnBlock() {
        let blocks = SpeechBlocks.blocks(from: SpeechBlocks.speech(inVADOutput: vadOutput), duration: 3000)
        #expect(blocks.count == 2)
        #expect(abs(blocks[1].start - 745.47) < 0.001)
        #expect(abs(blocks[1].end - 750.31) < 0.001)
    }

    @Test func staysWithinTheRecording() {
        let blocks = SpeechBlocks.blocks(from: [0.1...9.95], duration: 10)
        #expect(blocks == [SpeechBlocks.Block(start: 0, end: 10)])
        #expect(SpeechBlocks.blocks(from: [], duration: 10).isEmpty)
    }

    @Test func placesSegmentsAtTheirRealTime() {
        let block = SpeechBlocks.Block(start: 745.47, end: 750.31)
        let placed = SpeechBlocks.placed([RawSegment(start: 0, end: 4.5, text: "I think")], in: block)
        #expect(abs(placed[0].start - 745.47) < 0.001 && abs(placed[0].end - 749.97) < 0.001)
    }

    @Test func passesAllBlocksToOneRunWithoutWhispersOwnVAD() {
        let arguments = WhisperArguments.transcribe(model: URL(fileURLWithPath: "/m.bin"),
                                                    blocks: [URL(fileURLWithPath: "/a.wav"), URL(fileURLWithPath: "/b.wav")], language: "en")
        #expect(arguments == ["-m", "/m.bin", "-f", "/a.wav", "-f", "/b.wav", "-l", "en", "-oj", "-np", "-pp", "-mc", "0"])
        #expect(!arguments.contains("--vad"))
    }

    @Test func progressRunsOverAllBlocks() {
        var progress = BlockProgress(blocks: [SpeechBlocks.Block(start: 0, end: 10), SpeechBlocks.Block(start: 20, end: 50)])
        #expect(progress.update(blockFraction: 0.5) == 0.125)
        #expect(progress.update(blockFraction: 1) == 0.25)
        #expect(progress.update(blockFraction: 0) == 0.25)
        #expect(progress.update(blockFraction: 1) == 1)
    }

    @Test func shortBlocksThatOnlyReportFullProgressStillAdvance() {
        var progress = BlockProgress(blocks: [SpeechBlocks.Block(start: 0, end: 10), SpeechBlocks.Block(start: 20, end: 30),
                                              SpeechBlocks.Block(start: 40, end: 60)])
        #expect(progress.fileStarted() == 0)
        #expect(progress.update(blockFraction: 1) == 0.25)
        #expect(progress.fileStarted() == 0.25)
        #expect(progress.update(blockFraction: 1) == 0.5)
        #expect(progress.fileStarted() == 0.5)
        #expect(progress.update(blockFraction: 0) == 0.5)
        #expect(progress.update(blockFraction: 1) == 1)
    }

    @Test func recognisesTheLineThatStartsAFile() {
        #expect(WhisperProgress.startsFile(line: "main: processing '/tmp/block-0001.wav' (32000 samples, 2.0 sec)"))
        #expect(!WhisperProgress.startsFile(line: "whisper_print_progress_callback: progress = 100%"))
    }
}
