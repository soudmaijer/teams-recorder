import Foundation
import Testing
@testable import TeamsRecorderCore

struct AudioEchoDetectorTests {
    private static let rate = Int(AudioEnvelope.sampleRate)

    /// A repeatable random generator, so the synthetic audio is the same on every run.
    private struct Random {
        var state: UInt64
        mutating func next() -> Float {
            // SplitMix64: neighbouring seeds give independent sequences.
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z = z ^ (z >> 31)
            return Float(z >> 40) / Float(1 << 24) * 2 - 1
        }
    }

    /// Speech-like audio: noise in syllables of 100 to 300 ms with changing loudness, some of them silent.
    private func speech(seconds: Double, seed: UInt64) -> [Float] {
        var random = Random(state: seed)
        var samples: [Float] = []
        let count = Int(seconds * Double(Self.rate))
        while samples.count < count {
            let length = Int((0.1 + 0.1 * Double(random.next() + 1)) * Double(Self.rate))
            let loudness = max(0, random.next()) * 0.5
            for _ in 0..<length { samples.append(random.next() * loudness) }
        }
        return Array(samples.prefix(count))
    }

    private func noise(seconds: Double, level: Float, seed: UInt64) -> [Float] {
        var random = Random(state: seed)
        return (0..<Int(seconds * Double(Self.rate))).map { _ in random.next() * level }
    }

    /// `signal` later by `delay` seconds and multiplied by `gain`, same length.
    private func delayed(_ signal: [Float], by delay: Double, gain: Float) -> [Float] {
        let shift = Int(delay * Double(Self.rate))
        return Array(repeating: 0, count: shift) + signal.dropLast(shift).map { $0 * gain }
    }

    private func mix(_ tracks: [Float]...) -> [Float] {
        (0..<tracks[0].count).map { index in tracks.reduce(0) { $0 + $1[index] } }
    }

    private func me(_ text: String, _ start: TimeInterval, _ end: TimeInterval) -> TranscriptSegment {
        TranscriptSegment(speaker: .me, start: start, end: end, text: text)
    }

    private func others(_ text: String, _ start: TimeInterval, _ end: TimeInterval) -> TranscriptSegment {
        TranscriptSegment(speaker: .others, start: start, end: end, text: text)
    }

    private let theirLine = "Mark Jansen stuurt de planning morgen naar het hele team"
    private let otherWords = "Prima, dan kijk ik vanmiddag zelf naar de begroting"

    @Test(arguments: [0.3, 1.5])
    func dropsAnEchoOfTheTeamsAudio(delay: Double) {
        let teams = speech(seconds: 20, seed: 1)
        let microphone = mix(delayed(teams, by: delay, gain: 0.3), noise(seconds: 20, level: 0.01, seed: 2))
        let segments = [others(theirLine, 2, 12), me("Iets heel anders gehoord", 2 + delay, 12 + delay)]
        let mic = AudioEnvelope(samples: microphone), tms = AudioEnvelope(samples: teams)
        #expect((AudioEchoDetector.correlation(of: segments[1], microphone: mic, teams: tms) ?? 0) >= 0.7)
        #expect(AudioEchoDetector.withoutEcho(segments, microphone: mic, teams: tms).map(\.speaker) == [.others])
    }

    @Test func keepsYourOwnSpeechWhileTeamsIsSilent() {
        let teams = noise(seconds: 20, level: 0.001, seed: 3)
        let microphone = speech(seconds: 20, seed: 4)
        let segments = [others(theirLine, 0, 1), me(otherWords, 2, 12)]
        let result = AudioEchoDetector.withoutEcho(segments, microphone: AudioEnvelope(samples: microphone), teams: AudioEnvelope(samples: teams))
        #expect(result.count == 2)
    }

    @Test func keepsYourOwnSpeechWhileTheOthersTalk() {
        // A long line: over a few seconds two unrelated voices can line up by chance.
        let teams = speech(seconds: 40, seed: 5)
        let microphone = speech(seconds: 40, seed: 6)
        let segment = me(otherWords, 2, 32)
        let mic = AudioEnvelope(samples: microphone), tms = AudioEnvelope(samples: teams)
        #expect((AudioEchoDetector.correlation(of: segment, microphone: mic, teams: tms) ?? 0) < 0.3)
        #expect(AudioEchoDetector.withoutEcho([others(theirLine, 2, 32), segment], microphone: mic, teams: tms).count == 2)
    }

    @Test func keepsDoubleTalkWithAWeakEcho() {
        let teams = speech(seconds: 20, seed: 7)
        let microphone = mix(speech(seconds: 20, seed: 8), delayed(teams, by: 0.3, gain: 0.05))
        let segments = [others(theirLine, 2, 12), me(otherWords, 2.3, 12.3)]
        let result = AudioEchoDetector.withoutEcho(segments, microphone: AudioEnvelope(samples: microphone), teams: AudioEnvelope(samples: teams))
        #expect(result.count == 2)
    }

    /// Echo mixed with own speech, so the correlation lands between the two thresholds.
    private func mediumCorrelation() -> (microphone: AudioEnvelope, teams: AudioEnvelope) {
        let teams = speech(seconds: 20, seed: 9)
        let microphone = mix(speech(seconds: 20, seed: 10), delayed(teams, by: 0.3, gain: 0.6))
        return (AudioEnvelope(samples: microphone), AudioEnvelope(samples: teams))
    }

    @Test func dropsAMediumCorrelationWithMatchingText() {
        let audio = mediumCorrelation()
        let segment = me("Jansen stuurt planning morgen naar team", 2.3, 12.3)
        let correlation = AudioEchoDetector.correlation(of: segment, microphone: audio.microphone, teams: audio.teams) ?? 0
        #expect(correlation >= 0.3 && correlation < 0.7)
        let result = AudioEchoDetector.withoutEcho([others(theirLine, 2, 12), segment], microphone: audio.microphone, teams: audio.teams)
        #expect(result.map(\.speaker) == [.others])
    }

    @Test func keepsAMediumCorrelationWithOtherText() {
        let audio = mediumCorrelation()
        let segments = [others(theirLine, 2, 12), me(otherWords, 2.3, 12.3)]
        #expect(AudioEchoDetector.withoutEcho(segments, microphone: audio.microphone, teams: audio.teams).count == 2)
    }

    @Test func skipsFlatSignals() {
        let flat = AudioEnvelope(samples: Array(repeating: 0, count: 20 * Self.rate))
        let loud = AudioEnvelope(samples: speech(seconds: 20, seed: 11))
        let segment = me(otherWords, 2, 12)
        #expect(AudioEchoDetector.correlation(of: segment, microphone: flat, teams: loud) == nil)
        #expect(AudioEchoDetector.correlation(of: segment, microphone: loud, teams: flat) == nil)
        #expect(AudioEchoDetector.withoutEcho([others(otherWords, 2, 12), segment], microphone: flat, teams: flat).count == 2)
    }

    @Test func skipsShortLinesAndLinesBeyondTheAudio() {
        let teams = speech(seconds: 20, seed: 12)
        let mic = AudioEnvelope(samples: delayed(teams, by: 0.3, gain: 0.3)), tms = AudioEnvelope(samples: teams)
        #expect(AudioEchoDetector.correlation(of: me("Ja", 5, 5.4), microphone: mic, teams: tms) == nil)
        #expect(AudioEchoDetector.correlation(of: me("Later", 30, 35), microphone: mic, teams: tms) == nil)
    }

    @Test func buildsTheSameEnvelopeInChunks() {
        let samples = speech(seconds: 3, seed: 13)
        var chunked = AudioEnvelope()
        stride(from: 0, to: samples.count, by: 333).forEach { chunked.append(Array(samples[$0..<min($0 + 333, samples.count)])) }
        let whole = AudioEnvelope(samples: samples)
        #expect(whole.values.count == 300)
        #expect(chunked == whole)
        #expect(AudioEnvelope(samples: Array(repeating: 0.5, count: 80)).values == [log1p(Float(0.5))])
    }
}
