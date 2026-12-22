// Usage : efface-rect entrée sortie.png x y largeur hauteur [vertical]
// Efface un petit texte posé sur un fond uni (crédit « William Claxton — Paul Bacon » sur Thelonious Alone
// in San Francisco, sa demande du 2026-12-14) : le rectangle est rempli avec la couleur moyenne des pixels
// clairs de la bande qui l'entoure (12 px), plus un grain de même force, avec un fondu de 3 px sur les bords.
// Sortie PNG RVB sans couche alpha.
import AppKit
import ImageIO

let a = CommandLine.arguments
guard a.count == 7 || a.count == 8, let img = NSImage(contentsOfFile: a[1]),
      let src = img.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let x0 = Int(a[3]), let y0 = Int(a[4]), let w = Int(a[5]), let h = Int(a[6]) else {
    print("usage : efface-rect entrée sortie.png x y largeur hauteur"); exit(1)
}
let W = src.width, H = src.height
let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
c.draw(src, in: CGRect(x: 0, y: 0, width: W, height: H))
let p = c.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)   // rangée 0 = haut de l'image
let orig = [UInt8](UnsafeBufferPointer(start: p, count: W * H * 4))
func lum(_ i: Int) -> Double { 0.299 * Double(orig[i]) + 0.587 * Double(orig[i + 1]) + 0.114 * Double(orig[i + 2]) }
// bande autour du rectangle : on ne garde que les pixels du fond (pas le texte, pas les objets sombres)
var band: [Int] = []
for y in max(0, y0 - 12)..<min(H, y0 + h + 12) {
    for x in max(0, x0 - 12)..<min(W, x0 + w + 12) where !(x >= x0 && x < x0 + w && y >= y0 && y < y0 + h) {
        band.append((y * W + x) * 4)
    }
}
let lums = band.map(lum).sorted(), med = lums[lums.count / 2]
let fond = band.filter { abs(lum($0) - med) < 20 }
var m = [0.0, 0.0, 0.0]
for i in fond { for k in 0..<3 { m[k] += Double(orig[i + k]) } }
m = m.map { $0 / Double(fond.count) }
var d2 = 0.0, nd = 0
for i in fond where i + 4 < orig.count { let d = lum(i) - lum(i + 4); if abs(d) < 20 { d2 += d * d; nd += 1 } }
let grain = 1.6 * (d2 / Double(max(1, nd))).squareRoot() / 2.squareRoot()
var rng = SystemRandomNumberGenerator()
func gauss() -> Double { let u1 = Double.random(in: 1e-9..<1, using: &rng), u2 = Double.random(in: 0..<1, using: &rng); return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2) }
// option « vertical » (7e argument) : chaque colonne passe de la couleur juste au-dessus à celle juste en dessous
// (logo de Ptah entre les griffes, sur un orange en dégradé, 2026-12-14)
let vertical = a.count > 7 && a[7] == "vertical"
func moyenneRangs(_ x: Int, _ ys: [Int]) -> [Double] {
    var s = [0.0, 0.0, 0.0], n = 0.0
    for y in ys where y >= 0 && y < H { for dx in -2...2 where x + dx >= 0 && x + dx < W { let i = (y * W + x + dx) * 4; for k in 0..<3 { s[k] += Double(orig[i + k]) }; n += 1 } }
    return s.map { $0 / max(1, n) }
}
for x in x0..<min(W, x0 + w) {
    let haut = vertical ? moyenneRangs(x, [y0 - 3, y0 - 2, y0 - 1]) : m
    let bas = vertical ? moyenneRangs(x, [y0 + h, y0 + h + 1, y0 + h + 2]) : m
    for y in y0..<min(H, y0 + h) {
        let f = Double(y - y0) / Double(max(1, h - 1))
        let bord = Double(min(x - x0, x0 + w - 1 - x, y - y0, y0 + h - 1 - y))
        let t = bord < 3 ? (bord + 1) / 4 : 1   // fondu de 3 px avec l'image autour
        let g = gauss() * grain, i = (y * W + x) * 4
        for k in 0..<3 { p[i + k] = UInt8(max(0, min(255, (haut[k] * (1 - f) + bas[k] * f + g) * t + Double(orig[i + k]) * (1 - t)))) }
    }
}
let out = c.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, out, nil)
CGImageDestinationFinalize(dest)
print(String(format: "écrit %@ : rectangle %d,%d %d×%d rempli en %.0f %.0f %.0f, grain %.1f", a[2], x0, y0, w, h, m[0], m[1], m[2], grain))
