import AppKit
import PDFKit
let doc = PDFDocument(url: URL(fileURLWithPath: CommandLine.arguments[1]))!
let dpi: CGFloat = 150
for i in 0..<doc.pageCount {
    let p = doc.page(at: i)!
    let b = p.bounds(for: .mediaBox)
    let W = Int(b.width / 72 * dpi), H = Int(b.height / 72 * dpi)
    let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(.white); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    ctx.scaleBy(x: dpi / 72, y: dpi / 72)
    p.draw(with: .mediaBox, to: ctx)
    let px = ctx.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)
    var x0 = W, x1 = 0, y0 = H, y1 = 0
    for y in 0..<H { for x in 0..<W { let k = (y * W + x) * 4
        // seuil 250 : le fond crème #f4f2ec des jaquettes n'est pas du papier blanc (feuilles refusées à tort avec 235, 2026-12-17)
        if px[k] < 250 || px[k+1] < 250 || px[k+2] < 250 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } } }
    let mm = 25.4 / dpi
    print(String(format: "page %2d  boîte %.1f×%.1f mm  rot %d  | gauche %.1f  droite %.1f  haut %.1f  bas %.1f mm", i + 1, b.width / 72 * 25.4, b.height / 72 * 25.4, p.rotation, CGFloat(x0) * mm, CGFloat(W - 1 - x1) * mm, CGFloat(y0) * mm, CGFloat(H - 1 - y1) * mm))
}
