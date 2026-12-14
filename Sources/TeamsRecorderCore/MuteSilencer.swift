/// Replaces microphone samples with silence while the user is muted in Teams.
/// The sample count stays the same, so the microphone track stays aligned with the Teams track.
public enum MuteSilencer {
    public static func apply(muted: Bool, to samples: UnsafeMutableBufferPointer<Float>) {
        guard muted else { return }
        samples.update(repeating: 0)
    }
}
