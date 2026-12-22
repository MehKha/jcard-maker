import AppKit
let a = CommandLine.arguments   // recadre entrée sortie x y largeur hauteur (pixels, origine en haut à gauche)
let cg = NSImage(contentsOfFile: a[1])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let c = cg.cropping(to: CGRect(x: Int(a[3])!, y: Int(a[4])!, width: Int(a[5])!, height: Int(a[6])!))!
try! NSBitmapImageRep(cgImage: c).representation(using: .jpeg, properties: [.compressionFactor: 0.95])!.write(to: URL(fileURLWithPath: a[2]))
print("\(c.width) x \(c.height)")
