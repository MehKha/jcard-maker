import AppKit
let a = CommandLine.arguments   // rogne entrée sortie marge
let cg = NSImage(contentsOfFile: a[1])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let m = Int(a[3])!
let c = cg.cropping(to: CGRect(x: m, y: m, width: cg.width - 2 * m, height: cg.height - 2 * m))!
let rep = NSBitmapImageRep(cgImage: c)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
print("\(c.width) x \(c.height)")
