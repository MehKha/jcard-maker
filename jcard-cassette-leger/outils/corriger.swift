// corriger — une correction demandée par l'utilisateur dans le JSON d'une série (skill léger, 2026-12-17).
// Un petit modèle n'arrive pas à modifier le fichier lui-même : il donne le texte, le programme fait le remplacement.
// Usage : corriger serie.json "ancien texte" "nouveau texte"              (l'ancien texte doit s'y trouver une seule fois)
//         corriger serie.json --fond N "#rrggbb"                         (couleur du fond de l'album N ; le texte devient clair ou foncé tout seul)
//         corriger serie.json --source N "texte français" "texte anglais"  (rubrique Source de l'album N, 1 à 4)
import Foundation

let a = CommandLine.arguments
func fin(_ m: String, _ code: Int32) -> Never { print(m); exit(code) }
guard a.count == 4 || (a.count == 5 && a[2] == "--fond") || (a.count == 6 && a[2] == "--source"), a.count != 4 || !a[2].hasPrefix("--") else {
    fin("usage : corriger serie.json \"ancien texte\" \"nouveau texte\"\n   ou : corriger serie.json --fond N \"#rrggbb\"\n   ou : corriger serie.json --source N \"texte français\" \"texte anglais\"", 1)
}
guard let d = FileManager.default.contents(atPath: a[1]) else { fin("ERREUR : fichier introuvable : \(a[1])", 1) }
var s = String(decoding: d, as: UTF8.self)
// texte tel qu'il est écrit dans le JSON (guillemets et retours à la ligne protégés)
func code(_ t: String) -> String {
    let j = try! JSONSerialization.data(withJSONObject: [t.replacingOccurrences(of: "\\n", with: "\n")], options: [.withoutEscapingSlashes])
    return String(String(decoding: j, as: UTF8.self).dropFirst(2).dropLast(2))
}
var fait = ""
// la fin de chaque album dans le fichier (écrit par preparer)
var fins: [Range<String.Index>] = [], pos = s.startIndex
while let r = s.range(of: "\n   ]}", range: pos..<s.endIndex) { fins.append(r); pos = r.upperBound }
// luminance d'une couleur « #rrggbb » ; nil si elle est mal écrite
func luminance(_ h: String) -> Double? {
    guard h.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil, let v = Int(h.dropFirst(), radix: 16) else { return nil }
    let c = [v >> 16 & 255, v >> 8 & 255, v & 255].map { x -> Double in let y = Double(x) / 255; return y <= 0.04045 ? y / 12.92 : pow((y + 0.055) / 1.055, 2.4) }
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
}
func contraste(_ x: Double, _ y: Double) -> Double { (max(x, y) + 0.05) / (min(x, y) + 0.05) }
if a[2] == "--fond" {
    guard let n = Int(a[3]), n >= 1, n <= fins.count else { fin("ERREUR : le numéro de l'album doit être 1, 2, 3 ou 4", 1) }
    guard let l = luminance(a[4]) else { fin("ERREUR : couleur mal écrite : \(a[4]) ; il faut # puis 6 chiffres ou lettres de a à f, par exemple \"#1f4e79\" (bleu foncé)", 1) }
    let debut = n == 1 ? s.startIndex : fins[n - 2].upperBound
    var bloc = String(s[debut..<fins[n - 1].lowerBound])
    if bloc.contains("\"impulse\": true") { fin("ERREUR : l'album \(n) est un Impulse! : ses couleurs sont fixes (noir et orange)", 1) }
    func valeur(_ cle: String) -> String? {
        bloc.range(of: "\"\(cle)\": \"#[0-9a-fA-F]{6}\"", options: .regularExpression).map { String(bloc[$0].suffix(8).dropLast()) }
    }
    func ecrit(_ cle: String, _ v: String) {
        if let r = bloc.range(of: "\"\(cle)\": \"#[0-9a-fA-F]{6}\"", options: .regularExpression) { bloc.replaceSubrange(r, with: "\"\(cle)\": \"\(v)\"") }
    }
    guard valeur("bg") != nil, valeur("fg") != nil else { fin("ERREUR : pas de couleurs écrites pour l'album \(n)", 1) }
    let encre = contraste(l, luminance("#141414")!) >= contraste(l, luminance("#f2f2f2")!) ? "#141414" : "#f2f2f2"
    ecrit("bg", a[4].lowercased()); ecrit("fg", encre)
    // une couleur de titre ou d'intertitre qui ne se lit plus sur ce fond prend celle du texte
    for cle in ["accent", "titleColor"] { if let v = valeur(cle), contraste(l, luminance(v)!) < 3 { ecrit(cle, encre) } }
    if valeur("insideInk") != nil { ecrit("insideInk", encre) }
    else { bloc = bloc.replacingOccurrences(of: "\"fg\": \"\(encre)\"", with: "\"fg\": \"\(encre)\", \"insideInk\": \"\(encre)\"") }
    s.replaceSubrange(debut..<fins[n - 1].lowerBound, with: bloc)
    fait = "Fond de l'album \(n) : \(a[4].lowercased()), texte \(encre == "#141414" ? "foncé" : "clair")."
} else if a[2] == "--source" {
    guard let n = Int(a[3]), n >= 1, !a[4].isEmpty, !a[5].isEmpty else { fin("ERREUR : le numéro de l'album doit être 1, 2, 3 ou 4, avec les deux textes", 1) }
    guard n <= fins.count else { fin("ERREUR : album \(n) introuvable dans le fichier", 1) }
    let debut = n == 1 ? s.startIndex : fins[n - 2].upperBound
    if s[debut..<fins[n - 1].lowerBound].contains("{\"h\": \"Source\"}") { fin("ERREUR : l'album \(n) a déjà une Source ; la remplacer avec : corriger serie.json \"ancien texte\" \"nouveau texte\"", 1) }
    s.replaceSubrange(fins[n - 1], with: ",\n     {\"h\": \"Source\"},\n     {\"p\": \"\(code(a[4]))\"}\n   ]}")
    let paire = "\"\(code(a[4]))\": \"\(code(a[5]))\""
    if let t = s.range(of: "\"traductions\": {") { s.insert(contentsOf: "\n  \(paire),", at: t.upperBound) }
    else if let t = s.range(of: " \"albums\": [") { s.insert(contentsOf: " \"traductions\": {\n  \(paire)\n },\n", at: t.lowerBound) }
    fait = "Source ajoutée à l'album \(n)."
} else {
    let vieux = code(a[2]), n = vieux.isEmpty ? 0 : s.components(separatedBy: vieux).count - 1
    if n == 0 { fin("ERREUR : « \(a[2]) » n'est pas dans le fichier : recopier exactement le texte à remplacer", 1) }
    if n > 1 { fin("ERREUR : « \(a[2]) » s'y trouve \(n) fois : donner un texte plus long, qui ne s'y trouve qu'une fois", 1) }
    s = s.replacingOccurrences(of: vieux, with: code(a[3]))
    fait = "Remplacé : « \(a[2]) » → « \(a[3]) »."
}
guard (try? JSONSerialization.jsonObject(with: Data(s.utf8))) != nil else { fin("ERREUR : cette correction casserait le fichier ; rien n'a été changé", 1) }
do { try Data(s.utf8).write(to: URL(fileURLWithPath: a[1])) } catch { fin("ERREUR : impossible d'écrire \(a[1])", 1) }
print(fait + " Relancer jcard.sh.")
