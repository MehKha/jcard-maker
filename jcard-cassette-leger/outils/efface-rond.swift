// Usage : efface-rond entrée sortie.png cx cy r [uni]
//   uni : fond vraiment uni (A Love Supreme) : couleur moyenne de l'anneau + grain, sans interpolation
// Efface un disque (pastille Impulse! imprimée sur une pochette) posé sur un fond sans motif
// (noir d'A Love Supreme, bleu-vert de Coltrane). Méthode (2026-12-14) :
//  - chaque pixel du disque reçoit la couleur interpolée entre les deux points du bord situés sur le même diamètre
//    (moyenne 15 × 15 juste à l'extérieur du disque) : les dégradés du fond se prolongent ;
//  - les échantillons trop clairs (lettres du titre juste au-dessus) sont remplacés par la moyenne de l'anneau ;
//  - on ajoute un grain de même force que celui de l'image autour (sinon la tache unie se voit).
// Essais écartés : couleur unie (tache visible), recopie d'une zone voisine (ombre et clarté différentes).
// Sortie PNG RVB sans couche alpha.
import AppKit
import ImageIO

let a = CommandLine.arguments
guard a.count == 6 || a.count == 7, let img = NSImage(contentsOfFile: a[1]),
      let src = img.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let cx = Double(a[3]), let cy = Double(a[4]), let r = Double(a[5]) else {
    print("usage : efface-rond entrée sortie.png cx cy r"); exit(1)
}
let W = src.width, H = src.height
let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
c.draw(src, in: CGRect(x: 0, y: 0, width: W, height: H))
let p = c.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)   // rangée 0 = haut de l'image
let orig = [UInt8](UnsafeBufferPointer(start: p, count: W * H * 4))
func px(_ x: Int, _ y: Int) -> (Double, Double, Double) {
    let i = (min(H - 1, max(0, y)) * W + min(W - 1, max(0, x))) * 4
    return (Double(orig[i]), Double(orig[i + 1]), Double(orig[i + 2]))
}
func lum(_ v: (Double, Double, Double)) -> Double { 0.299 * v.0 + 0.587 * v.1 + 0.114 * v.2 }
// anneau autour du disque : moyenne et force du grain (écart entre pixels voisins)
var ring: [(Double, Double, Double)] = [], diffs: [Double] = []
for y in Int(cy - r - 16)...Int(cy + r + 16) {
    for x in Int(cx - r - 16)...Int(cx + r + 16) {
        let d = ((Double(x) - cx) * (Double(x) - cx) + (Double(y) - cy) * (Double(y) - cy)).squareRoot()
        if d >= r + 3 && d <= r + 15 { ring.append(px(x, y)); diffs.append(lum(px(x, y)) - lum(px(x + 1, y))) }
    }
}
let mean = ring.reduce((0.0, 0.0, 0.0)) { ($0.0 + $1.0, $0.1 + $1.1, $0.2 + $1.2) }
let m = (mean.0 / Double(ring.count), mean.1 / Double(ring.count), mean.2 / Double(ring.count))
let sortedL = ring.map(lum).sorted(), medL = sortedL[sortedL.count / 2]
let grain = 1.6 * (diffs.map { $0 * $0 }.reduce(0, +) / Double(diffs.count)).squareRoot() / 2.squareRoot()
// échantillon du bord (moyenne 15 × 15, assez large pour ne pas faire d'étoile), remplacé par la moyenne s'il est nettement plus clair que le fond (lettres)
func edge(_ x: Double, _ y: Double) -> (Double, Double, Double) {
    var s = (0.0, 0.0, 0.0)
    for dy in -7...7 { for dx in -7...7 { let v = px(Int(x) + dx, Int(y) + dy); s = (s.0 + v.0, s.1 + v.1, s.2 + v.2) } }
    let v = (s.0 / 225, s.1 / 225, s.2 / 225)
    return lum(v) > medL + 15 ? m : v   // +15 : même un bout de lettre dans l'échantillon fait une traînée claire
}
var rng = SystemRandomNumberGenerator()
func gauss() -> Double { let u1 = Double.random(in: 1e-9..<1, using: &rng), u2 = Double.random(in: 0..<1, using: &rng); return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2) }
let R = r + 12   // rayon où l'on prend les échantillons du bord
for y in Int(cy - r - 1)...Int(cy + r + 1) {
    for x in Int(cx - r - 1)...Int(cx + r + 1) {
        let ddx = Double(x) - cx, ddy = Double(y) - cy, d = (ddx * ddx + ddy * ddy).squareRoot()
        guard d <= r, x >= 0, y >= 0, x < W, y < H else { continue }
        let ux = d > 0 ? ddx / d : 1, uy = d > 0 ? ddy / d : 0
        let uni = a.count == 7
        let b1 = uni ? m : edge(cx + R * ux, cy + R * uy), b2 = uni ? m : edge(cx - R * ux, cy - R * uy)
        let w1 = (R + d) / (2 * R)   // plus on est près du bord b1, plus il compte
        let g = gauss() * grain
        let t = d > r - 5 ? (r - d) / 5 : 1   // fondu de 5 px avec l'image d'origine au bord du disque
        let i = (y * W + x) * 4
        let nv = [b1.0 * w1 + b2.0 * (1 - w1) + g, b1.1 * w1 + b2.1 * (1 - w1) + g, b1.2 * w1 + b2.2 * (1 - w1) + g]
        for k in 0..<3 { p[i + k] = UInt8(max(0, min(255, nv[k] * t + Double(orig[i + k]) * (1 - t)))) }
    }
}
let out = c.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, out, nil)
CGImageDestinationFinalize(dest)
print(String(format: "écrit %@ : disque (%.0f, %.0f) r %.0f, grain %.1f", a[2], cx, cy, r, grain))
