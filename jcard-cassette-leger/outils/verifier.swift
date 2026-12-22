// verifier — contrôle le texte FRANÇAIS d'une série (JSON) avant de fabriquer les PDF (skill léger, 2026-12-17).
// Usage : verifier serie.json            → « KO … » pour chaque défaut, code 1 s'il y en a
//         verifier --notes serie.json    → les points « À VÉRIFIER » écrits par preparer, à transmettre à l'utilisateur
// Raison : un petit modèle avait fait passer le contrôle en écrivant de l'anglais dans le texte français et en retirant les dates.
import Foundation

let a = CommandLine.arguments, notes = a.count == 3 && a[1] == "--notes"
guard a.count == 2 || notes else { print("usage : verifier [--notes] serie.json"); exit(1) }
guard let d = FileManager.default.contents(atPath: a.last!) else { print("ERREUR : fichier introuvable : \(a.last!)"); exit(1) }
let brut: Any
do { brut = try JSONSerialization.jsonObject(with: d) } catch {
    print("ERREUR : JSON mal écrit : " + ((error as NSError).userInfo["NSDebugDescription"] as? String ?? error.localizedDescription)); exit(1)
}
guard let albums = (brut as? [String: Any])?["albums"] as? [[String: Any]] else { print("ERREUR : le fichier doit contenir \"albums\": [ … ]"); exit(1) }

func contient(_ s: String, _ motif: String) -> Bool { s.range(of: motif, options: [.regularExpression, .caseInsensitive]) != nil }
func cle(_ s: String) -> String { String(s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init)) }
func secondes(_ t: String) -> Int { t.components(separatedBy: ":").compactMap { Int($0) }.reduce(0) { $0 * 60 + $1 } }
// mots anglais qui n'ont rien à faire dans le texte français (hors titres et noms)
let anglais = "\\b(recorded|released|tracks?|trumpet|drums|double bass|(tenor|alto|soprano|baritone) sax(ophone)?|flute|guitar|vocals|producer|engineer(ing)?|photography|design|arranger|conductor|except|unless|january|february|april|july|august|september|october|november|december)\\b|\\bside [ab12]\\b|, N\\.?J\\b"

var ko = 0
func defaut(_ n: Int, _ m: String) { print("KO (album \(n)) : \(m)"); ko += 1 }
if !notes && albums.count != 4 { print("KO : \(albums.count) album(s) dans le fichier ; il en faut exactement 4 par feuille"); ko += 1 }
for (i, al) in albums.enumerated() {
    let n = i + 1, titre = (al["title"] as? String ?? "").replacingOccurrences(of: "\n", with: " "), note = al["note"] as? String ?? ""
    if notes {
        if let r = note.range(of: "À VÉRIFIER : ") { for p in note[r.upperBound...].components(separatedBy: " | ") { print("- \(titre) : \(p)") } }
        continue
    }
    let inside = (al["inside"] as? [[String: String]] ?? []).compactMap { $0.first }, flap = al["flap"] as? [String] ?? []
    let tout = inside.map { $0.value } + flap + [al["year"], al["catalog"], al["image"]].compactMap { $0 as? String }
    if tout.contains(where: { $0.contains("À COMPLÉTER") }) { defaut(n, "il reste « À COMPLÉTER »") }
    for (k, v) in inside {
        let texte = k == "t" ? "" : v.components(separatedBy: " — ").dropFirst(k == "m" ? 1 : 0).joined(separator: " ")
        if contient(texte.replacingOccurrences(of: "\\b(Studios?|Hall) ?", with: "", options: .regularExpression), anglais) { defaut(n, "anglais dans le texte français : « \(v.prefix(80)) »") }
    }
    let morceaux = inside.filter { $0.key == "t" }.map { $0.value }
    if morceaux.isEmpty { defaut(n, "aucun morceau"); continue }
    let rabat = cle(flap.joined(separator: " "))
    for m in morceaux {
        let t = m.components(separatedBy: " — ")[0].replacingOccurrences(of: "\\s+\\d{1,3}:\\d{2}$|^\\d+\\. ", with: "", options: .regularExpression)
        if !rabat.contains(cle(t)) { defaut(n, "morceau absent du rabat : « \(t) »") }
    }
    for f in ["Face A", "Face B"] {
        if !inside.contains(where: { $0.value == f }) { defaut(n, "« \(f) » manque à l'intérieur") }
        if !flap.contains(where: { $0.hasPrefix(f + " — ") && $0.count > 10 }) { defaut(n, "« \(f) — … » manque sur le rabat") }
    }
    for h in ["Personnel", "Production"] where !inside.contains(where: { $0.key.hasPrefix("h") && $0.value == h }) { defaut(n, "intertitre « \(h) » absent (bloc \"h\")") }
    let dates = inside.first { contient($0.value, "Enregistré |Sorti ") }?.value ?? ""
    for (mot, cause) in [("Enregistré ", "date d'enregistrement"), ("Sorti ", "date de sortie")] where !dates.contains(mot) && !note.contains(cause) { defaut(n, "phrase « \(mot)… » absente") }
    let durees = morceaux.compactMap { m in m.range(of: "\\d{1,3}:\\d{2}$", options: .regularExpression).map { secondes(String(m[$0])) } }
    if durees.count == morceaux.count {
        if dates.range(of: "Durée : \\d{1,3}:\\d{2}$", options: .regularExpression) == nil { defaut(n, "« Durée : … » absente") }
    }
}
if !notes && ko == 0 { print("OK textes français") }
exit(ko == 0 ? 0 : 1)
