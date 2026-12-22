import AppKit
import PDFKit
// Taille de chaque jaquette (zone imprimée, débord compris) sur chaque page : on mesure le bloc non blanc
// (fond de rendu magenta : « non peint » = magenta exact, le blanc imprimé compte) le long d'une ligne horizontale et d'une colonne verticale passant par le milieu de la jaquette.
let doc = PDFDocument(url: URL(fileURLWithPath: CommandLine.arguments[1]))!
let dpi: CGFloat = 600
for i in 0..<doc.pageCount {
    let p = doc.page(at: i)!, b = p.bounds(for: .mediaBox)
    let W = Int(b.width / 72 * dpi), H = Int(b.height / 72 * dpi)
    let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 1, green: 0, blue: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    ctx.scaleBy(x: dpi / 72, y: dpi / 72); ctx.drawPDFPage(p.pageRef!)   // sans fond blanc ajouté
    let px = ctx.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)
    func white(_ x: Int, _ y: Int) -> Bool { let k = (y * W + x) * 4; return px[k] > 230 && px[k+1] > 50 && px[k+1] < 80 && px[k+2] > 230 }
    let mm = { (v: Int) in CGFloat(v) * 25.4 / dpi }, pix = { (v: CGFloat) in Int(v / 25.4 * dpi) }
    var line = "page \(String(format: "%2d", i + 1)) :"
    for (cx, cy) in [(53.0, 89.5), (157.0, 89.5), (53.0, 207.5), (157.0, 207.5)] as [(CGFloat, CGFloat)] {
        let x0 = pix(cx), y0 = pix(cy)
        var l = x0, r = x0, t = y0, d = y0
        while l > 0 && !(white(l - 1, y0) && white(l - 2, y0)) { l -= 1 }
        while r < W - 2 && !(white(r + 1, y0) && white(r + 2, y0)) { r += 1 }
        while t > 0 && !(white(x0, t - 1) && white(x0, t - 2)) { t -= 1 }
        while d < H - 2 && !(white(x0, d + 1) && white(x0, d + 2)) { d += 1 }
        line += String(format: "  %.1f × %.1f (x %.1f–%.1f, y %.1f–%.1f)", mm(r - l + 1), mm(d - t + 1), mm(l), mm(r + 1), mm(t), mm(d + 1))
    }
    print(line)
}
