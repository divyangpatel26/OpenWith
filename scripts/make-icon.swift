// Draws the app icon (1024px master) and writes the AppIcon asset catalog.
// Usage: swift scripts/make-icon.swift
import AppKit

let size: CGFloat = 1024
let img = NSImage(size: NSSize(width: size, height: size))
img.lockFocus()
let inset: CGFloat = 100
let rect = NSRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
let path = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
NSGradient(colors: [NSColor(calibratedRed: 0.16, green: 0.18, blue: 0.24, alpha: 1),
                    NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.10, alpha: 1)])!
    .draw(in: path, angle: -90)
// Folder tab outline
NSColor(calibratedRed: 0.35, green: 0.62, blue: 1.0, alpha: 1).setStroke()
let folder = NSBezierPath()
folder.lineWidth = 34
folder.lineJoinStyle = .round
folder.move(to: NSPoint(x: 250, y: 300))
folder.line(to: NSPoint(x: 250, y: 700))
folder.line(to: NSPoint(x: 430, y: 700))
folder.line(to: NSPoint(x: 480, y: 640))
folder.line(to: NSPoint(x: 774, y: 640))
folder.line(to: NSPoint(x: 774, y: 300))
folder.close()
folder.stroke()
// Prompt ">_"
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.monospacedSystemFont(ofSize: 250, weight: .bold),
    .foregroundColor: NSColor.white,
]
NSAttributedString(string: ">_", attributes: attrs).draw(at: NSPoint(x: 330, y: 320))
img.unlockFocus()

let dir = URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset", isDirectory: true)
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
var images: [[String: String]] = []
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = pt * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        img.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
        try rep.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(name))
        images.append(["size": "\(pt)x\(pt)", "idiom": "mac", "filename": name, "scale": "\(scale)x"])
    }
}
let contents: [String: Any] = ["images": images, "info": ["version": 1, "author": "xcode"]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted])
    .write(to: dir.appendingPathComponent("Contents.json"))
try #"{"info":{"version":1,"author":"xcode"}}"#.data(using: .utf8)!
    .write(to: URL(fileURLWithPath: "App/Assets.xcassets/Contents.json"))
print("Wrote \(dir.path)")
