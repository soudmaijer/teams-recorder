import AppKit

/// The app logo for the menu bar: the waveform bars with the dot in the top right corner.
/// Idle, it is a template image in the menu bar colour; while recording, the dot is red.
enum MenuBarIcon {
    /// Bar heights relative to the icon height, left to right, as in the app icon.
    private static let bars: [CGFloat] = [0.22, 0.42, 0.7, 0.9, 0.66, 0.8, 0.48, 0.34, 0.2]

    static func image(isRecording: Bool) -> NSImage {
        let size = NSSize(width: 20, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let barColor = isRecording ? NSColor.labelColor : NSColor.black
            barColor.setFill()
            let barWidth: CGFloat = 1.2, gap: CGFloat = 0.65
            let total = CGFloat(bars.count) * barWidth + CGFloat(bars.count - 1) * gap
            var x = max(0.5, (rect.width - total) / 2 - 1.5)
            let middle = rect.height / 2 - 0.5
            for relative in bars {
                let height = rect.height * relative * 0.85
                NSBezierPath(roundedRect: NSRect(x: x, y: middle - height / 2, width: barWidth, height: height),
                             xRadius: barWidth / 2, yRadius: barWidth / 2).fill()
                x += barWidth + gap
            }
            (isRecording ? NSColor.systemRed : NSColor.black).setFill()
            NSBezierPath(ovalIn: NSRect(x: rect.width - 6.5, y: rect.height - 6.5, width: 6, height: 6)).fill()
            return true
        }
        image.isTemplate = !isRecording
        image.accessibilityDescription = "Teams Recorder"
        return image
    }
}
