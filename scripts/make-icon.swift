import AppKit

guard CommandLine.arguments.count == 2 else {
    fatalError("Usage: swift make-icon.swift output.png")
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let canvas = NSSize(width: 1024, height: 1024)
let image = NSImage(size: canvas)
image.lockFocus()

let inset: CGFloat = 34
let rect = NSRect(x: inset, y: inset, width: canvas.width - inset * 2, height: canvas.height - inset * 2)
let shape = NSBezierPath(roundedRect: rect, xRadius: 220, yRadius: 220)
let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.72, green: 0.34, blue: 0.23, alpha: 1),
    NSColor(calibratedRed: 0.43, green: 0.13, blue: 0.10, alpha: 1)
])!
gradient.draw(in: shape, angle: -42)

NSColor(calibratedWhite: 1, alpha: 0.16).setStroke()
shape.lineWidth = 8
shape.stroke()

let glyph = "妙" as NSString
let font = NSFont(name: "Songti SC", size: 590) ?? NSFont.systemFont(ofSize: 590, weight: .medium)
let paragraph = NSMutableParagraphStyle()
paragraph.alignment = .center
let shadow = NSShadow()
shadow.shadowColor = NSColor(calibratedWhite: 0, alpha: 0.18)
shadow.shadowBlurRadius = 14
shadow.shadowOffset = NSSize(width: 0, height: -8)
let attributes: [NSAttributedString.Key: Any] = [
    .font: font,
    .foregroundColor: NSColor(calibratedRed: 1, green: 0.97, blue: 0.90, alpha: 1),
    .paragraphStyle: paragraph,
    .shadow: shadow
]
let glyphSize = glyph.size(withAttributes: attributes)
let glyphRect = NSRect(
    x: (canvas.width - glyphSize.width) / 2,
    y: (canvas.height - glyphSize.height) / 2 - 8,
    width: glyphSize.width,
    height: glyphSize.height
)
glyph.draw(in: glyphRect, withAttributes: attributes)
image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Could not render icon")
}
try png.write(to: outputURL)
