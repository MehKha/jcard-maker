// Variante de couleur-lettres : moyenne des pixels d'une teinte donnée (bleu, violet, vert, blanc) dans une zone.
import AppKit
let a = CommandLine.arguments
let img = NSImage(contentsOfFile: a[1])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let W = img.width, H = img.height
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W*4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(img, in: CGRect(x: 0, y: 0, width: W, height: H))
let px = ctx.data!.bindMemory(to: UInt8.self, capacity: W*H*4)
let x0 = Int(a[2])!, y0 = Int(a[3])!, x1 = Int(a[4])!, y1 = Int(a[5])!, mode = a[6]
var r = 0, g = 0, b = 0, n = 0
for y in y0..<y1 { for x in x0..<x1 { let i = (y*W+x)*4; let R = Int(px[i]), G = Int(px[i+1]), B = Int(px[i+2])
  var ok = false
  switch mode {
  case "bleu": ok = B > 150 && B - R > 40
  case "violet": ok = B - G > 40 && R - G > 15
  case "vert": ok = G > 120 && G - B > 50
  case "jaune": ok = R > 180 && G > 150 && R - B > 100
  case "blanc": ok = R > 200 && G > 200 && B > 200
  default: ok = false }
  if ok { r += R; g += G; b += B; n += 1 } } }
if n == 0 { print("aucun pixel"); exit(0) }
print(String(format: "moyenne : %d %d %d  #%02x%02x%02x  (%d px)", r/n, g/n, b/n, r/n, g/n, b/n, n))
