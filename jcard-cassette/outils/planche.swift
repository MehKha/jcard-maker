import AppKit
let files = Array(CommandLine.arguments.dropFirst(2)); let cell = 320, cols = 4
let rows = (files.count + cols - 1) / cols
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cols*cell, pixelsHigh: rows*(cell+24), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor.white.setFill(); NSRect(x: 0, y: 0, width: cols*cell, height: rows*(cell+24)).fill()
for (i, f) in files.enumerated() {
    let x = (i % cols) * cell, y = (rows - 1 - i / cols) * (cell + 24)
    NSImage(contentsOfFile: f)?.draw(in: NSRect(x: x + 5, y: y + 24, width: cell - 10, height: cell - 10))
    NSAttributedString(string: (f as NSString).lastPathComponent, attributes: [.font: NSFont.systemFont(ofSize: 16)]).draw(at: NSPoint(x: x + 8, y: y + 3))
}
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
