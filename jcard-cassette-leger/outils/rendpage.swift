import PDFKit
import AppKit
let a = CommandLine.arguments
let doc = PDFDocument(url: URL(fileURLWithPath: a[1]))!
print("pages:", doc.pageCount)
let n = Int(a[2])! - 1
let page = doc.page(at: n)!
let r = page.bounds(for: .mediaBox)
let scale = CGFloat(Double(a[4]) ?? 2.0)
let img = NSImage(size: NSSize(width: r.width*scale, height: r.height*scale))
img.lockFocus()
NSColor.white.set(); NSRect(x:0,y:0,width:r.width*scale,height:r.height*scale).fill()
let ctx = NSGraphicsContext.current!.cgContext
ctx.scaleBy(x: scale, y: scale)
page.draw(with: .mediaBox, to: ctx)
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[3]))
print("size:", r.width, r.height)
