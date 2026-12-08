import FluidAudio
import Foundation
import TeamsRecorderCore

/// Tells the other participants apart in the Teams track, on this Mac, with FluidAudio (pyannote models on Core ML).
/// The models are downloaded the first time and stay loaded for the next transcription.
actor SpeakerDiarizer {
    static let shared = SpeakerDiarizer()
    private var manager: OfflineDiarizerManager?
    private var managerThreshold: Double?

    /// - Parameter threshold: how easily two voices count as one speaker, see `SpeakerSeparation`.
    func turns(in audio: URL, threshold: Double) async throws -> [SpeakerTurn] {
        let manager = try await preparedManager(threshold: SpeakerSeparation.clamped(threshold))
        let result = try await manager.process(audio)
        return result.segments.map {
            SpeakerTurn(start: TimeInterval($0.startTimeSeconds), end: TimeInterval($0.endTimeSeconds), speaker: $0.speakerId)
        }
    }

    private func preparedManager(threshold: Double) async throws -> OfflineDiarizerManager {
        if let manager, managerThreshold == threshold { return manager }
        var config = OfflineDiarizerConfig.default
        config.clustering.threshold = threshold
        let manager = OfflineDiarizerManager(config: config)
        try await manager.prepareModels()
        self.manager = manager
        managerThreshold = threshold
        return manager
    }
}
