import AppKit
// Profil des couleurs : rangées et colonnes à mi-hauteur / mi-largeur, pour repérer les bords du cadre
let a = CommandLine.arguments
let img = NSImage(contentsOfFile: a[1])!
let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let W = cg.width, H = cg.height
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
let p = ctx.data!.bindMemory(to: UInt8.self, capacity: W*H*4)
func px(_ x: Int, _ y: Int) -> (Int, Int, Int) { let i = (y*W+x)*4; return (Int(p[i]), Int(p[i+1]), Int(p[i+2])) }
print("W=\(W) H=\(H) coin=\(px(5,5))")
let xs = Int(a[2])!, ys = Int(a[3])!
print("colonne x=\(xs) :"); for y in stride(from: 0, to: H, by: Int(a[4])!) { print(" y=\(y) \(px(xs,y))") }
print("rangée y=\(ys) :"); for x in stride(from: 0, to: W, by: Int(a[4])!) { print(" x=\(x) \(px(x,ys))") }
