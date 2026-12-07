/// Keeps an audio file in step with the call when the audio device changes.
///
/// Recording stops for a moment when the device changes (for example when a headset is
/// connected). The time that was missed is filled with silence, so the Teams audio and the
/// microphone keep the same timeline.
public enum AudioTimeline {
    /// The number of silent frames to write before recording continues.
    public static func missingFrames(elapsedSeconds: Double, writtenFrames: Int64, sampleRate: Double) -> Int64 {
        let expected = Int64((elapsedSeconds * sampleRate).rounded())
        return max(0, expected - writtenFrames)
    }
}
