import PDFKit
// assemble sortie.pdf entrée1.pdf entrée2.pdf … : met toutes les pages bout à bout
let a = CommandLine.arguments
let out = PDFDocument()
for f in a.dropFirst(2) {
    guard let d = PDFDocument(url: URL(fileURLWithPath: f)) else { print("illisible : \(f)"); exit(1) }
    for i in 0..<d.pageCount { out.insert(d.page(at: i)!, at: out.pageCount) }
}
// écrit d'abord à côté, puis remplace l'ancien fichier (PDFKit refuse parfois d'écraser)
let dest = URL(fileURLWithPath: a[1])
let tmp = URL(fileURLWithPath: a[1] + ".tmp.pdf")
try? FileManager.default.removeItem(at: tmp)
guard out.write(to: tmp) else { print("ÉCHEC de l'écriture : \(a[1])"); exit(1) }
_ = try? FileManager.default.removeItem(at: dest)
do { try FileManager.default.moveItem(at: tmp, to: dest) } catch { print("ÉCHEC du remplacement : \(error)"); exit(1) }
print("\(a[1]) : \(out.pageCount) pages")
