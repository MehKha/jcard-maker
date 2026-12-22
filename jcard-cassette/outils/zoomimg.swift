import AppKit
// zoomimg in.jpg out.png x y w h scale  (pixels, origine en haut à gauche)
let a = CommandLine.arguments
let img = NSImage(contentsOfFile: a[1])!
let rep = img.representations.first!
let W = CGFloat(rep.pixelsWide), H = CGFloat(rep.pixelsHigh)
let x = CGFloat(Double(a[3])!), y = CGFloat(Double(a[4])!), w = CGFloat(Double(a[5])!), h = CGFloat(Double(a[6])!), s = CGFloat(Double(a[7])!)
let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w*s), pixelsHigh: Int(h*s), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: out)
NSGraphicsContext.current!.imageInterpolation = .none
img.draw(in: NSRect(x: 0, y: 0, width: w*s, height: h*s), from: NSRect(x: x, y: H - y - h, width: w, height: h), operation: .copy, fraction: 1)
NSGraphicsContext.restoreGraphicsState()
try! out.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
_ = W
