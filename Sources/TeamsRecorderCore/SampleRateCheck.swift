import Foundation

/// Checks how fast audio really arrives, because a device can label its audio with the wrong rate.
///
/// A Bluetooth headset in call mode delivers 16 or 24 kHz while the Teams tap says 48 kHz. Written
/// with the label's rate, the file plays 2 to 3 times too fast. Counting the frames that arrive per
/// second shows the real rate.
public struct SampleRateCheck {
    public static let standardRates: [Double] = [8_000, 11_025, 16_000, 22_050, 24_000, 32_000, 44_100, 48_000, 88_200, 96_000]
    /// How long to count before deciding.
    public static let measureSeconds: Double = 3

    public let declaredRate: Double
    private var frames: Int64 = 0
    private var firstAt: Double?
    private var decided = false

    public init(declaredRate: Double) {
        self.declaredRate = declaredRate
    }

    /// Call for every buffer, with the time it arrived in seconds. Returns the real rate once, when it
    /// differs more than 10% from the declared rate; nil otherwise.
    public mutating func record(frames count: Int, at time: Double) -> Double? {
        guard !decided else { return nil }
        guard let firstAt else {
            // The first buffer only starts the clock: its frames arrived before it.
            self.firstAt = time
            return nil
        }
        frames += Int64(count)
        let elapsed = time - firstAt
        guard elapsed >= Self.measureSeconds else { return nil }
        decided = true
        return Self.correctedRate(measured: Double(frames) / elapsed, declared: declaredRate)
    }

    static func correctedRate(measured: Double, declared: Double) -> Double? {
        guard declared > 0, abs(measured - declared) / declared > 0.1 else { return nil }
        return standardRates.min { abs($0 - measured) < abs($1 - measured) }
    }
}
