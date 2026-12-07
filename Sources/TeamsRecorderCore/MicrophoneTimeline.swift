/// Keeps the microphone file in step with the call when the input device changes.
///
/// The audio engine stops for a moment when the device changes (for example when a headset
/// is plugged in). The time that was missed is filled with silence, so the microphone file
/// keeps the same timeline as the Teams audio.
public enum MicrophoneTimeline {
    /// The number of silent frames to write before recording continues.
    public static func missingFrames(elapsedSeconds: Double, writtenFrames: Int64, sampleRate: Double) -> Int64 {
        let expected = Int64((elapsedSeconds * sampleRate).rounded())
        return max(0, expected - writtenFrames)
    }
}
