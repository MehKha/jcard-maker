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
// Bloc « Enregistré… / Sorti… / Durée » : traduit par règles, quelle que soit la date (2026-12-17)
let moisFR = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
let moisEN = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
func groupes(_ s: String, _ motif: String) -> [(NSRange, [String])] {
    let ns = s as NSString
    return try! NSRegularExpression(pattern: motif).matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
        (m.range, (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) })
    }
}
func liste(_ l: [String]) -> String { l.count < 2 ? (l.first ?? "") : l.dropLast().joined(separator: ", ") + " and " + l.last! }
func trDates(_ t: String) -> String {
    var s = t
    let M = "(?:" + moisFR.joined(separator: "|") + ")"
    func en(_ m: String) -> String { moisEN[moisFR.firstIndex(of: m)!] }
    for (r, g) in groupes(s, "du (\\d{1,2})(?:er)? au (\\d{1,2}) (\(M)) (\\d{4})").reversed() {
        s = (s as NSString).replacingCharacters(in: r, with: "on \(en(g[3])) \(g[1])–\(g[2]), \(g[4])")
    }
    for (r, g) in groupes(s, "( ?: )?\\b(?:les?) ((?:\\d{1,2}(?:er)?|\(M)|, | à | et les? | et | )+) (\\d{4})").reversed() {
        var blocs: [String] = [], jours: [String] = []
        for (_, m) in groupes(g[2], "(\\d{1,2})(?:er)?(?: à (\\d{1,2}))?|(\(M))") {
            if m[3].isEmpty { jours.append(m[1] + (m[2].isEmpty ? "" : "–" + m[2])) } else { blocs.append(net(en(m[3]) + " " + liste(jours))); jours = [] }
        }
        s = (s as NSString).replacingCharacters(in: r, with: (g[1].isEmpty ? "on " : ": ") + liste(blocs) + ", " + g[3])
    }
    for (r, g) in groupes(s, "\\ben (\(M)(?:(?: et | ou |, )\(M))*) (\\d{4})").reversed() {
        var m = g[1].replacingOccurrences(of: " et ", with: " and ").replacingOccurrences(of: " ou ", with: " or ")
        for (f, e) in zip(moisFR, moisEN) { m = m.replacingOccurrences(of: "\\b\(f)\\b", with: e, options: .regularExpression) }
        s = (s as NSString).replacingCharacters(in: r, with: "in \(m) \(g[2])")
    }
    for (a, b) in [("\\ben (\\d{4})", "in $1"), ("\\bfin (\\d{4})", "in late $1"), ("\\bdébut (\\d{4})", "in early $1"), ("\\bmi-(\\d{4})", "in mid-$1"),
                   ("au printemps (\\d{4})", "in spring $1"), ("à l'été (\\d{4})", "in summer $1"), ("à l'automne (\\d{4})", "in fall $1"), ("à l'hiver (\\d{4})", "in winter $1"),
                   ("Enregistré en public", "Recorded live"), ("Enregistré", "Recorded"), ("Sorti", "Released"), ("Durée : ", "Length: "), (", puis ", ", then "),
                   (", sans public", ", without an audience"), (" chez ", " by "),
                   ("(?:au|dans le) studio de la maison (?:de |d')([^,.]+)", "in $1's home studio"), ("aux studios ([^,.(]+?)(?=[,.]| \\()", "at $1 Studios"),
                   ("au studio ([A-Z]) de (\\w+)", "at $2 Studio $1"), ("au studio ", "at "), ("à l'", "at the "), ("au Village Vanguard", "at the Village Vanguard"),
                   ("\\baux? ", "at "), ("Californie", "California"), ("Pennsylvanie", "Pennsylvania"), (" et ", " and ")] {
        s = s.replacingOccurrences(of: a, with: b, options: .regularExpression)
    }
    return s.replacingOccurrences(of: " and at ", with: " and ")
}
func net(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
func tr(_ t: String) -> String {
    if let e = exact[t] { return e }
    if t.hasPrefix("Enregistré ") || t.hasPrefix("Sorti ") || t.hasPrefix("Durée : ") || t.hasPrefix("Featuring ") { return trDates(t) }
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
    // morceaux : seulement ce qui suit le titre (compositeur), un titre peut être en français ou dans une autre langue
    textes += (al["inside"] as? [[String: String]] ?? []).flatMap { b in b.map { k, v in k == "t" ? v.components(separatedBy: " — ").dropFirst().joined(separator: " ") : v } }
    textes = textes.enumerated().map { $0.offset == 0 || $0.offset > (al["flap"] as? [String] ?? []).count ? $0.element : String($0.element.prefix(8)) }
    textes[0] = ""   // tranche : noms propres
    for t in textes {
        // noms propres accentués (« Antônio Carlos Jobim ») : admis
        var t2 = t.replacingOccurrences(of: "(?<![\\p{L}])(?!Enregistré|Durée|Édition|Première)\\p{Lu}[\\p{L}'’-]*[éèêàçôûîœ][\\p{L}'’-]*", with: "", options: .regularExpression)
        for nom in nomsPropres { t2 = t2.replacingOccurrences(of: nom, with: "") }
        if francais.firstMatch(in: t2, range: NSRange(location: 0, length: (t2 as NSString).length)) != nil {
            print("À TRADUIRE (album \(n + 1)) : \(t)"); restes += 1
        }
    }
}
print("écrit \(a[2]) ; \(restes) texte(s) encore en français" + (restes > 0 ? " → ajouter leur traduction dans « traductions » du fichier de la série" : ""))
