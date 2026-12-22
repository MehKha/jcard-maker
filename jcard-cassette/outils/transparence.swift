// transparence — compte, dans un PDF, ce qui peut mal sortir sur un photocopieur (tirage raté du 2026-12-11) :
// masques de transparence, opacités partielles, modes de fusion. Remplace transparence.py (plus besoin de Python).
// Usage : transparence fichier.pdf [fichier2.pdf …]
import Foundation

for chemin in CommandLine.arguments.dropFirst() {
    guard let data = FileManager.default.contents(atPath: chemin) else { print("introuvable : \(chemin)"); continue }
    let texte = String(decoding: data.map { $0 < 128 ? $0 : 32 }, as: UTF8.self)   // les flux binaires deviennent des espaces
    let objets = try! NSRegularExpression(pattern: "(\\d+) 0 obj\\s*(.*?)endobj", options: [.dotMatchesLineSeparators])
    let ns = texte as NSString
    var tetes: [String] = []
    for m in objets.matches(in: texte, range: NSRange(location: 0, length: ns.length)) {
        var corps = ns.substring(with: m.range(at: 2))
        if let r = corps.range(of: "stream") { corps = String(corps[..<r.lowerBound]) }
        tetes.append(corps.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression))
    }
    func compte(_ motif: String) -> Int {
        let re = try! NSRegularExpression(pattern: motif)
        return tetes.filter { re.firstMatch(in: $0, range: NSRange(location: 0, length: ($0 as NSString).length)) != nil }.count
    }
    print((chemin as NSString).lastPathComponent)
    print("  masques de transparence (SMask) :", compte("/SMask"))
    print("  groupes de transparence         :", compte("/S /Transparency"))
    print("  opacité partielle (/CA /ca < 1) :", compte("/(CA|ca) 0\\."))
    print("  modes de fusion (/BM)           :", compte("/BM /(?!Normal)"))
    print("  logos en tracé plein (ImageMask):", compte("/ImageMask true"))
}
