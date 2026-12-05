import Foundation

/// Turns the output of the transcription engines into raw segments.
public enum TranscriptionResponseParser {
    /// Output of `whisper-cli -oj`: `{"transcription": [{"offsets": {"from": ms, "to": ms}, "text": "..."}]}`.
    public static func parseWhisperCpp(_ data: Data) throws -> [RawSegment] {
        struct Output: Decodable {
            struct Item: Decodable {
                struct Offsets: Decodable { let from: Int; let to: Int }
                let offsets: Offsets
                let text: String
            }
            let transcription: [Item]
        }
        return try JSONDecoder().decode(Output.self, from: data).transcription.map {
            RawSegment(start: Double($0.offsets.from) / 1000, end: Double($0.offsets.to) / 1000, text: $0.text)
        }
    }

    /// OpenAI-compatible `verbose_json`: `{"text": "...", "duration": s, "segments": [{"start": s, "end": s, "text": "..."}]}`.
    /// Providers that return no segments yield one segment covering the whole chunk.
    public static func parseOpenAI(_ data: Data, chunkDuration: TimeInterval) throws -> [RawSegment] {
        struct Output: Decodable {
            struct Segment: Decodable { let start: Double; let end: Double; let text: String }
            let text: String
            let segments: [Segment]?
        }
        let output = try JSONDecoder().decode(Output.self, from: data)
        if let segments = output.segments, !segments.isEmpty {
            return segments.map { RawSegment(start: $0.start, end: $0.end, text: $0.text) }
        }
        return output.text.isEmpty ? [] : [RawSegment(start: 0, end: chunkDuration, text: output.text)]
    }
}
