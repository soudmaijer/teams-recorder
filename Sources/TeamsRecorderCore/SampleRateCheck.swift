import Foundation

/// Checks how fast audio really arrives, because a device can label its audio with the wrong rate.
///
/// A Bluetooth headset in call mode delivers 16 or 24 kHz while the Teams tap says 48 kHz. Written
/// with the label's rate, the file plays 2 to 3 times too fast. Counting the frames that arrive per
/// second shows the real rate. The check keeps counting in windows of a few seconds, because the
/// rate can change during a call (a headset switching between call mode and music mode).
public struct SampleRateCheck {
    public static let standardRates: [Double] = [8_000, 11_025, 16_000, 22_050, 24_000, 32_000, 44_100, 48_000, 88_200, 96_000]
    /// How long to count before deciding.
    public static let measureSeconds: Double = 3

    /// The rate the audio is written with: the declared rate, or the last corrected one.
    public private(set) var currentRate: Double
    private var frames: Int64 = 0
    private var firstAt: Double?

    public init(declaredRate: Double) {
        currentRate = declaredRate
    }

    /// Call for every buffer, with the time it arrived in seconds. Returns the real rate when a
    /// measuring window shows it differs more than 10% from the current rate; nil otherwise.
    public mutating func record(frames count: Int, at time: Double) -> Double? {
        guard let firstAt else {
            // The first buffer only starts the clock: its frames arrived before it.
            self.firstAt = time
            return nil
        }
        frames += Int64(count)
        let elapsed = time - firstAt
        guard elapsed >= Self.measureSeconds else { return nil }
        let measured = Double(frames) / elapsed
        // The next window starts here.
        self.firstAt = time
        frames = 0
        guard let corrected = Self.correctedRate(measured: measured, declared: currentRate) else { return nil }
        currentRate = corrected
        return corrected
    }

    /// The standard rate the measurement lands on, when it differs from the declared rate.
    /// A window that spans a rate change measures a mix (32 kHz for half 16, half 48 kHz) that is
    /// not within 3% of a standard rate: that window says nothing and is skipped.
    static func correctedRate(measured: Double, declared: Double) -> Double? {
        guard declared > 0, abs(measured - declared) / declared > 0.1,
              let nearest = standardRates.min(by: { abs($0 - measured) < abs($1 - measured) }),
              abs(measured - nearest) / nearest < 0.03 else { return nil }
        return nearest
    }
}
