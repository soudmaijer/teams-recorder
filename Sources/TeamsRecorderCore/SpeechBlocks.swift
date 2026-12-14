import Foundation

/// Local Whisper transcribes each stretch of speech on its own, at its real place in the recording.
///
/// whisper.cpp's own `--vad` glues the speech together and maps times back afterwards. A line that spans
/// several glued pieces then starts at the first piece: one sentence said at 12:24 got "0:31", where
/// someone mumbled. Measured on a 58-minute call: 29 such lines with `--vad`, none with blocks.
public enum SpeechBlocks {
    /// Speech with less silence between it belongs to one block.
    public static let maxGap: TimeInterval = 2
    /// Sound kept around a block, so the first and last word are not clipped.
    public static let padding: TimeInterval = 0.2

    public struct Block: Equatable, Sendable {
        public let start: TimeInterval
        public let end: TimeInterval
        public var duration: TimeInterval { end - start }
    }

    /// The speech that `whisper-vad-speech-segments` reports on stderr:
    /// "whisper_vad_segments_from_probs: VAD segment 3: start = 745.67, end = 746.30 (duration: 0.63)".
    public static func speech(inVADOutput output: String) -> [ClosedRange<TimeInterval>] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            guard let match = line.firstMatch(of: #/VAD segment \d+: start = ([\d.]+), end = ([\d.]+)/#),
                  let start = Double(match.1), let end = Double(match.2), start <= end else { return nil }
            return start...end
        }
    }

    /// The blocks to transcribe: speech joined across short silences, padded, within the recording.
    public static func blocks(from speech: [ClosedRange<TimeInterval>], duration: TimeInterval) -> [Block] {
        var joined: [ClosedRange<TimeInterval>] = []
        for range in speech.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if let last = joined.last, range.lowerBound - last.upperBound < maxGap {
                joined[joined.count - 1] = last.lowerBound...max(last.upperBound, range.upperBound)
            } else {
                joined.append(range)
            }
        }
        return joined.map { Block(start: max(0, $0.lowerBound - padding), end: min(duration, $0.upperBound + padding)) }
    }

    /// The segments of one block, moved to their place in the recording.
    public static func placed(_ segments: [RawSegment], in block: Block) -> [RawSegment] {
        segments.map { $0.shifted(by: block.start) }
    }
}

/// Progress over all blocks of one whisper-cli run. whisper-cli reports 0–100% per file, starting again for each block.
/// A short block reports only "100%", so the start of each file moves to the next block as well.
public struct BlockProgress: Sendable {
    private let durations: [TimeInterval]
    private let total: TimeInterval
    private var block = 0
    private var last = 0.0
    private var filesStarted = 0

    public init(blocks: [SpeechBlocks.Block]) {
        durations = blocks.map(\.duration)
        total = max(durations.reduce(0, +), 0.001)
    }

    /// whisper-cli started the next file: from the second file on, that is the next block.
    public mutating func fileStarted() -> Double {
        filesStarted += 1
        if filesStarted > 1, block < durations.count - 1 { block += 1 }
        last = 0
        return min(1, durations.prefix(block).reduce(0, +) / total)
    }

    /// The fraction of all blocks done, from the fraction of the current block.
    public mutating func update(blockFraction: Double) -> Double {
        if blockFraction < last, block < durations.count - 1 { block += 1 }
        last = blockFraction
        let done = durations.prefix(block).reduce(0, +)
        return min(1, (done + durations[min(block, durations.count - 1)] * blockFraction) / total)
    }
}

extension WhisperArguments {
    public static func speechSegments(vadModel: URL, wav: URL) -> [String] {
        ["-vm", vadModel.path, "-f", wav.path]
    }

    /// One run over all blocks, so the model loads once. whisper-cli writes "<file>.json" next to each block.
    public static func transcribe(model: URL, blocks: [URL], language: String) -> [String] {
        var arguments = ["-m", model.path]
        for block in blocks { arguments += ["-f", block.path] }
        return arguments + ["-l", language, "-oj", "-np", "-pp", "-mc", "0"]
    }
}
