import PDFKit
import AppKit
// usage: crop pdf page out.png scale x0 y0 x1 y1  (fractions, y from top)
let a = CommandLine.arguments
let doc = PDFDocument(url: URL(fileURLWithPath: a[1]))!
let page = doc.page(at: Int(a[2])! - 1)!
let r = page.bounds(for: .mediaBox)
let s = CGFloat(Double(a[4])!)
let f = a[5...8].map { CGFloat(Double($0)!) }
let cw = (f[2]-f[0])*r.width*s, ch = (f[3]-f[1])*r.height*s
let img = NSImage(size: NSSize(width: cw, height: ch))
img.lockFocus()
NSColor.white.set(); NSRect(x:0,y:0,width:cw,height:ch).fill()
let ctx = NSGraphicsContext.current!.cgContext
ctx.scaleBy(x: s, y: s)
ctx.translateBy(x: -f[0]*r.width, y: -(1-f[3])*r.height)
page.draw(with: .mediaBox, to: ctx)
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[3]))
