// Usage : noir-et-blanc entrée sortie.png [seuil]
// Sans seuil : image en niveaux de gris (luminance), sans aucune teinte.
// Avec seuil (0-255) : noir pur sous le seuil, blanc pur au-dessus (pastille Impulse! en noir sur blanc).
// Sortie PNG en gris 8 bits SANS couche alpha : aucune transparence dans le PDF.
// Fait le 2026-12-14 pour A Love Supreme (extérieur blanc sur noir, intérieur noir sur blanc, sa demande).
import AppKit
import ImageIO

let a = CommandLine.arguments
guard a.count >= 3, let img = NSImage(contentsOfFile: a[1]),
      let src = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    print("usage : noir-et-blanc entrée sortie.png [seuil]"); exit(1)
}
let W = src.width, H = src.height
let rgb = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
rgb.draw(src, in: CGRect(x: 0, y: 0, width: W, height: H))
let p = rgb.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)
let gray = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                     space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
let bpr = gray.bytesPerRow
let q = gray.data!.bindMemory(to: UInt8.self, capacity: bpr * H)
let seuil: Int? = a.count > 3 ? Int(a[3]) : nil
for y in 0..<H {
    for x in 0..<W {
        let i = (y * W + x) * 4
        let l = (299 * Int(p[i]) + 587 * Int(p[i + 1]) + 114 * Int(p[i + 2])) / 1000
        q[y * bpr + x] = UInt8(seuil.map { l < $0 ? 0 : 255 } ?? l)
    }
}
let out = gray.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, out, nil)
CGImageDestinationFinalize(dest)
print("écrit \(a[2]) (\(W)×\(H), \(seuil == nil ? "niveaux de gris" : "noir et blanc, seuil \(seuil!)"))")
