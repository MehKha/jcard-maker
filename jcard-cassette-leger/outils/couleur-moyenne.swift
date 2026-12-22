import AppKit
let a = CommandLine.arguments
let img = NSImage(contentsOfFile: a[1])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let W = img.width, H = img.height
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W*4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(img, in: CGRect(x: 0, y: 0, width: W, height: H))
let px = ctx.data!.bindMemory(to: UInt8.self, capacity: W*H*4)
let x0 = Int(a[2])!, y0 = Int(a[3])!, x1 = Int(a[4])!, y1 = Int(a[5])!
var r = 0, g = 0, b = 0, n = 0
for y in y0..<y1 { for x in x0..<x1 { let i = (y*W+x)*4; r += Int(px[i]); g += Int(px[i+1]); b += Int(px[i+2]); n += 1 } }
print(String(format: "moyenne : %d %d %d  #%02x%02x%02x", r/n, g/n, b/n, r/n, g/n, b/n))
