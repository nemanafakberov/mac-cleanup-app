// Draws the background of the installer window: Resources/dmg/background.tiff (1x and 2x).
// Run from the repository root: swift scripts/make-dmg-background.swift
import AppKit

let width: CGFloat = 660, height: CGFloat = 400
// Icon centers in window points; build-app.sh places the icons at the same spots
let appCenter = CGPoint(x: 165, y: 175), applicationsCenter = CGPoint(x: 495, y: 175)

func render(scale: CGFloat) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height)
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // AppKit counts y from the bottom
    func flip(_ y: CGFloat) -> CGFloat { height - y }

    // Light, because Finder draws icon labels in dark text on a background picture
NSGradient(starting: NSColor(calibratedRed: 0.97, green: 0.97, blue: 0.98, alpha: 1),
               ending: NSColor(calibratedRed: 0.90, green: 0.90, blue: 0.92, alpha: 1))!
        .draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -90)

    // Arrow between the two icons
    let y = flip(appCenter.y)
    let start = appCenter.x + 85, end = applicationsCenter.x - 85
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: start, y: y))
    arrow.line(to: NSPoint(x: end - 4, y: y))
    arrow.lineWidth = 3
    arrow.lineCapStyle = .round
    let color = NSColor(white: 0, alpha: 0.30)
    color.setStroke()
    arrow.stroke()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: end - 16, y: y + 12))
    head.line(to: NSPoint(x: end, y: y))
    head.line(to: NSPoint(x: end - 16, y: y - 12))
    head.lineWidth = 3
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    head.stroke()

    let style = NSMutableParagraphStyle()
    style.alignment = .center
    NSAttributedString(string: "Drag MacCleanup to Applications to install it", attributes: [
        .font: NSFont.systemFont(ofSize: 14, weight: .medium),
        .foregroundColor: NSColor(white: 0, alpha: 0.55),
        .paragraphStyle: style,
    ]).draw(in: NSRect(x: 0, y: flip(330), width: width, height: 22))

    NSGraphicsContext.current = nil
    return rep.representation(using: .png, properties: [:])!
}

let dir = URL(fileURLWithPath: "Resources/dmg")
let tmp = FileManager.default.temporaryDirectory
let one = tmp.appendingPathComponent("background.png"), two = tmp.appendingPathComponent("background@2x.png")
try! render(scale: 1).write(to: one)
try! render(scale: 2).write(to: two)
// One TIFF with both sizes, so the background stays sharp on Retina screens
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
task.arguments = ["-cathidpicheck", one.path, two.path, "-out", tmp.appendingPathComponent("joined.tiff").path]
try! task.run()
task.waitUntilExit()
let compress = Process()
compress.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
compress.arguments = ["-lzw", tmp.appendingPathComponent("joined.tiff").path, "-out", dir.appendingPathComponent("background.tiff").path]
try! compress.run()
compress.waitUntilExit()
