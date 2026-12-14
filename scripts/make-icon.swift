// Draws the app icon (1024 px PNG): a macOS-style rounded square with a waveform and a record dot.
// Usage: swift scripts/make-icon.swift out.png [variant]   (variants: indigo, graphite, ocean, light, bubble)
import AppKit

let variant = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "graphite"
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(red: r, green: g, blue: b, alpha: 1) }
let palette: (top: NSColor, bottom: NSColor, bars: NSColor, ring: NSColor) = switch variant {
case "graphite": (rgb(0.24, 0.25, 0.29), rgb(0.08, 0.08, 0.10), .white, rgb(0.08, 0.08, 0.10))
case "ocean": (rgb(0.10, 0.62, 0.85), rgb(0.12, 0.30, 0.72), .white, .white)
case "light": (rgb(0.99, 0.99, 1.0), rgb(0.88, 0.89, 0.94), rgb(0.33, 0.33, 0.85), .white)
default: (rgb(0.29, 0.33, 0.86), rgb(0.47, 0.24, 0.80), .white, .white)
}

let size: CGFloat = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()
let context = NSGraphicsContext.current!.cgContext

// Apple's icon grid: an 824 px tile centered in 1024, corner radius about 185.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

// Soft shadow under the tile.
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
context.addPath(shape)
context.setFillColor(NSColor.black.cgColor)
context.fillPath()
context.restoreGState()

// Background: indigo to violet.
context.saveGState()
context.addPath(shape)
context.clip()
let colors = [palette.top.cgColor, palette.bottom.cgColor] as CFArray
let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 100, y: 924), end: CGPoint(x: 924, y: 100), options: [])
context.restoreGState()

// Bubble variant (uses the indigo background): a white speech bubble, the waveform inside it.
if variant == "bubble" {
    let bubble = CGRect(x: 230, y: 330, width: 564, height: 420)
    NSColor.white.setFill()
    NSBezierPath(roundedRect: bubble, xRadius: 150, yRadius: 150).fill()
    let tail = NSBezierPath()
    tail.move(to: CGPoint(x: 330, y: 360)); tail.line(to: CGPoint(x: 290, y: 250)); tail.line(to: CGPoint(x: 440, y: 340)); tail.close()
    tail.fill()
}

// Waveform: rounded bars, symmetric around the middle line.
let inBubble = variant == "bubble"
let heights: [CGFloat] = inBubble ? [90, 170, 260, 200, 120, 180] : [120, 230, 360, 470, 330, 210, 300, 160]
let barWidth: CGFloat = inBubble ? 40 : 46
let gap: CGFloat = inBubble ? 28 : 30
let totalWidth = CGFloat(heights.count) * barWidth + CGFloat(heights.count - 1) * gap
var x = 512 - totalWidth / 2 - (inBubble ? 0 : 60)
let middle: CGFloat = inBubble ? 540 : 512
(inBubble ? rgb(0.33, 0.33, 0.85) : palette.bars).setFill()
for height in heights {
    let bar = CGRect(x: x, y: middle - height / 2, width: barWidth, height: height)
    NSBezierPath(roundedRect: bar, xRadius: barWidth / 2, yRadius: barWidth / 2).fill()
    x += barWidth + gap
}

// Record dot, top right, with a thin white ring so it stands out on the violet.
let dot = inBubble ? CGRect(x: 700, y: 660, width: 150, height: 150) : CGRect(x: 690, y: 640, width: 170, height: 170)
(inBubble ? NSColor.white : palette.ring).setFill()
NSBezierPath(ovalIn: dot.insetBy(dx: -14, dy: -14)).fill()
NSColor(red: 0.95, green: 0.23, blue: 0.27, alpha: 1).setFill()
NSBezierPath(ovalIn: dot).fill()

image.unlockFocus()
let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
