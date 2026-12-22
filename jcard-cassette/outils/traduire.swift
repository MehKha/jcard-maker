// traduire — traduit une série de jaquettes (JSON) du français vers l'anglais. Remplace traduire-json.py
// (plus besoin de Python). Usage : traduire serie.json serie-en.json [dossier contenant traductions.json]
// - les phrases de « traductions » (fichier de la série) passent en premier, puis « exact » (outils/traductions.json),
//   puis les « regles » (vocabulaire), dans l'ordre ;
// - à la fin, « À TRADUIRE » pour chaque texte qui semble encore en français.
import Foundation

let a = CommandLine.arguments
guard a.count == 3 || a.count == 4 else { print("usage : traduire serie.json serie-en.json [dossier de traductions.json]"); exit(1) }
let dossierDico = a.count == 4 ? a[3] : ((a[0] as NSString).deletingLastPathComponent as NSString).appendingPathComponent("../outils")
func lireJSON(_ chemin: String) -> [String: Any] {
    guard let d = FileManager.default.contents(atPath: chemin) else { print("ERREUR : fichier introuvable : \(chemin)"); exit(1) }
    do {
        guard let o = try JSONSerialization.jsonObject(with: d) as? [String: Any] else { print("ERREUR : \(chemin) doit contenir { … }"); exit(1) }
        return o
    } catch {
        print("ERREUR : JSON mal écrit dans \(chemin) : " + ((error as NSError).userInfo["NSDebugDescription"] as? String ?? error.localizedDescription))
        print("(le plus souvent : virgule oubliée à la fin de la ligne précédente, ou guillemet manquant)")
        exit(1)
    }
}
let dico = lireJSON((dossierDico as NSString).appendingPathComponent("traductions.json"))
var serie = lireJSON(a[1])
let ls = "\u{2028}"   // saut de ligne du bloc des dates
var exact = dico["exact"] as? [String: String] ?? [:]
for (k, v) in serie["traductions"] as? [String: String] ?? [:] {
    exact[k.replacingOccurrences(of: "\n", with: ls)] = v.replacingOccurrences(of: "\n", with: ls)
}
let regles = (dico["regles"] as? [[String]] ?? []).filter { $0.count == 2 }
func tr(_ t: String) -> String {
    if let e = exact[t] { return e }
    var s = t
    for r in regles { s = s.replacingOccurrences(of: r[0], with: r[1]) }
    return s
}
guard var albums = serie["albums"] as? [[String: Any]] else { print("ERREUR : le fichier doit contenir \"albums\": [ … ]"); exit(1) }
let dep = ((a[1] as NSString).standardizingPath as NSString).deletingLastPathComponent
let arr = ((a[2] as NSString).standardizingPath as NSString).deletingLastPathComponent
for i in albums.indices {
    for cle in ["spine", "artist", "title", "year", "catalog"] {
        if let s = albums[i][cle] as? String { albums[i][cle] = tr(s) }
    }
    if let f = albums[i]["flap"] as? [String] { albums[i]["flap"] = f.map(tr) }
    if let ins = albums[i]["inside"] as? [[String: String]] {
        albums[i]["inside"] = ins.map { b in
            var nb: [String: String] = [:]
            for (k, x) in b { nb[k] = tr(k == "p" || k == "pb" ? x.replacingOccurrences(of: "\n", with: ls) : x) }
            return nb
        }
    }
    // images relatives au fichier d'origine : rendues absolues si le fichier anglais est ailleurs
    if dep != arr, let img = albums[i]["image"] as? String, !img.hasPrefix("/") {
        albums[i]["image"] = ((dep as NSString).appendingPathComponent(img) as NSString).standardizingPath
    }
}
serie["albums"] = albums
serie["langue"] = "en"
let sortie = try! JSONSerialization.data(withJSONObject: serie, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
// écriture directe (pas de fichier temporaire ailleurs : les bacs à sable comme sandvault l'interdisent)
do { try sortie.write(to: URL(fileURLWithPath: a[2])) } catch { print("ERREUR : impossible d'écrire \(a[2]) : \(error.localizedDescription)"); exit(1) }

// textes qui semblent encore en français ; mots entourés d'espaces (« Juan-les-Pins » est un nom de lieu)
let francais = try! NSRegularExpression(pattern: "[éèêàçôûîœ«»]|(?<![\\w-])(Enregistré|Sorti|Durée|Composition|Face [AB]|sauf|chez|batterie|contrebasse|trompette|saxophone (ténor|alto|baryton|soprano)|prise de son|plages?|paroles|chant|et|sur|le|la|les|du|des)(?![\\w-])")
let nomsPropres = ["Olé", "Prévert", "André", "Hélène", "Zürich", "Antibes", "À la Mode"]   // titres et noms propres : à compléter si besoin
var restes = 0
for (n, al) in albums.enumerated() {
    var textes = [al["spine"] as? String ?? ""] + (al["flap"] as? [String] ?? [])
    textes += (al["inside"] as? [[String: String]] ?? []).flatMap { Array($0.values) }
    for t in textes {
        var t2 = t
        for nom in nomsPropres { t2 = t2.replacingOccurrences(of: nom, with: "") }
        if francais.firstMatch(in: t2, range: NSRange(location: 0, length: (t2 as NSString).length)) != nil {
            print("À TRADUIRE (album \(n + 1)) : \(t)"); restes += 1
        }
    }
}
print("écrit \(a[2]) ; \(restes) texte(s) encore en français" + (restes > 0 ? " → ajouter leur traduction dans « traductions » du fichier de la série" : ""))
