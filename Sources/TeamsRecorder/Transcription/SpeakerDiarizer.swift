import FluidAudio
import Foundation
import TeamsRecorderCore

/// Tells the other participants apart in the Teams track, on this Mac, with FluidAudio (pyannote models on Core ML).
/// The models are downloaded the first time and stay loaded for the next transcription.
actor SpeakerDiarizer {
    static let shared = SpeakerDiarizer()
    private var manager: OfflineDiarizerManager?

    func turns(in audio: URL) async throws -> [SpeakerTurn] {
        let manager = try await preparedManager()
        let result = try await manager.process(audio)
        return result.segments.map {
            SpeakerTurn(start: TimeInterval($0.startTimeSeconds), end: TimeInterval($0.endTimeSeconds), speaker: $0.speakerId)
        }
    }

    private func preparedManager() async throws -> OfflineDiarizerManager {
        if let manager { return manager }
        let manager = OfflineDiarizerManager()
        try await manager.prepareModels()
        self.manager = manager
        return manager
    }
}
