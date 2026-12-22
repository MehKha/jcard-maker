// preparer.swift — skill léger (petits modèles) : prépare en UNE commande les albums d'une série.
// Pour chaque album (artiste + titre) :
//   1. MusicBrainz : l'album, ses éditions, le label et le numéro du vinyle d'origine (une seule recherche pour tous les albums) ;
//   2. Cover Art Archive : la pochette de l'édition la plus ancienne qui en a une (sinon l'image trouvée sur une autre édition) ;
//   3. couleurs automatiques mesurées sur la pochette (fond, texte, accent) ; Impulse! = couleurs fixes ;
//   4. Wikipedia anglais : seulement l'infobox, la liste des morceaux et les musiciens.
// Affiche, album par album, les valeurs à recopier dans le JSON, puis le texte utile de Wikipedia.
//
// Usage : preparer DOSSIER "Artiste" "Titre" ["Artiste" "Titre" …]
//         preparer --couleurs image.jpg […]      (essai : couleurs automatiques d'images)
// Rien à installer : les téléchargements passent par /usr/bin/curl, fourni avec macOS.
import Foundation
import ImageIO
import CoreGraphics

setvbuf(stdout, nil, _IOLBF, 0)
let UA = "jcard-cassette/1.0"   // nom de client générique, aucune donnée personnelle

// ============================================================ couleurs automatiques
struct Lab { var l, a, b: Double }
func versLineaire(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
func lab(_ r: Double, _ g: Double, _ b: Double) -> Lab {
    let R = versLineaire(r), G = versLineaire(g), B = versLineaire(b)
    func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116.0 }
    let x = f((0.4124564 * R + 0.3575761 * G + 0.1804375 * B) / 0.95047)
    let y = f(0.2126729 * R + 0.7151522 * G + 0.0721750 * B)
    let z = f((0.0193339 * R + 0.1191920 * G + 0.9503041 * B) / 1.08883)
    return Lab(l: 116 * y - 16, a: 500 * (x - y), b: 200 * (y - z))
}
func dE(_ p: Lab, _ q: Lab) -> Double { ((p.l - q.l) * (p.l - q.l) + (p.a - q.a) * (p.a - q.a) + (p.b - q.b) * (p.b - q.b)).squareRoot() }
func chroma(_ p: Lab) -> Double { (p.a * p.a + p.b * p.b).squareRoot() }
func hex(_ r: Double, _ g: Double, _ b: Double) -> String {
    String(format: "#%02x%02x%02x", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
}

// Pixels de l'image ramenée à W × W (sRGB, fond blanc sous la transparence).
func pixels(_ chemin: String, _ W: Int) -> [(Double, Double, Double)]? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: chemin) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil),
          let cs = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    var buf = [UInt8](repeating: 0, count: W * W * 4)
    let ok: Bool = buf.withUnsafeMutableBytes { p in
        guard let ctx = CGContext(data: p.baseAddress, width: W, height: W, bitsPerComponent: 8, bytesPerRow: W * 4,
                                  space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: W, height: W))
        ctx.interpolationQuality = .high
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: W, height: W))
        return true
    }
    if !ok { return nil }
    return (0..<(W * W)).map { i in (Double(buf[4 * i]) / 255, Double(buf[4 * i + 1]) / 255, Double(buf[4 * i + 2]) / 255) }
}

// k-moyennes dans l'espace Lab, départ déterministe (k-means++ avec un générateur fixe).
func kmoyennes(_ pts: [Lab], k: Int, tours: Int) -> (centres: [Lab], groupe: [Int]) {
    var graine: UInt64 = 0x9E3779B97F4A7C15
    func alea() -> Double { graine = graine &* 6364136223846793005 &+ 1442695040888963407; return Double(graine >> 11) / Double(1 << 53) }
    var centres = [pts[pts.count / 2]]
    var d2 = pts.map { pow(dE($0, centres[0]), 2) }
    while centres.count < k {
        let total = d2.reduce(0, +)
        if total <= 0 { break }
        var cible = alea() * total, i = 0
        while i < pts.count - 1 && cible > d2[i] { cible -= d2[i]; i += 1 }
        centres.append(pts[i])
        for j in 0..<pts.count { d2[j] = min(d2[j], pow(dE(pts[j], pts[i]), 2)) }
    }
    var groupe = [Int](repeating: 0, count: pts.count)
    for _ in 0..<tours {
        for j in 0..<pts.count {
            var meilleur = 0, dmin = Double.infinity
            for (c, ce) in centres.enumerated() { let d = dE(pts[j], ce); if d < dmin { dmin = d; meilleur = c } }
            groupe[j] = meilleur
        }
        var somme = [Lab](repeating: Lab(l: 0, a: 0, b: 0), count: centres.count), n = [Int](repeating: 0, count: centres.count)
        for j in 0..<pts.count { let g = groupe[j]; somme[g].l += pts[j].l; somme[g].a += pts[j].a; somme[g].b += pts[j].b; n[g] += 1 }
        for c in 0..<centres.count where n[c] > 0 {
            centres[c] = Lab(l: somme[c].l / Double(n[c]), a: somme[c].a / Double(n[c]), b: somme[c].b / Double(n[c]))
        }
    }
    return (centres, groupe)
}

struct Couleurs { let bg, fg, accent: String; let insideInk: String? }

// Contraste de lecture entre deux couleurs (1 = illisible, 21 = noir sur blanc).
func luminance(_ c: (Double, Double, Double)) -> Double { 0.2126 * versLineaire(c.0) + 0.7152 * versLineaire(c.1) + 0.0722 * versLineaire(c.2) }
func contraste(_ c: (Double, Double, Double), _ d: (Double, Double, Double)) -> Double {
    let (x, y) = (luminance(c), luminance(d))
    return (max(x, y) + 0.05) / (min(x, y) + 0.05)
}

// Fond et accent choisis ensemble : le fond est une grande zone unie, présente sur les bords, qui « porte » des lettres ;
// l'accent est une couleur franche (jamais blanc, noir ou gris) qui touche ce fond, en général les lettres du titre.
// Si aucune couleur franche ne touche le fond, l'accent est la couleur franche la plus marquée de la pochette.
func couleursAuto(_ chemin: String) -> Couleurs? {
    let W = 300
    guard let px = pixels(chemin, W) else { return nil }
    let pts = px.map { lab($0.0, $0.1, $0.2) }
    let (centres, groupe) = kmoyennes(pts, k: 12, tours: 14)
    let K = centres.count, N = pts.count
    // zone de passage : sa couleur est un mélange de deux autres zones (bords des formes, pas des lettres)
    func passage(_ d: Int) -> Bool {
        for c in 0..<K where c != d { for e in (c + 1)..<max(c + 1, K) where e != d {
            let (p, q, x) = (centres[c], centres[e], centres[d])
            let vx = q.l - p.l, vy = q.a - p.a, vz = q.b - p.b
            let long2 = vx * vx + vy * vy + vz * vz
            if long2 < 400 { continue }
            let t = ((x.l - p.l) * vx + (x.a - p.a) * vy + (x.b - p.b) * vz) / long2
            if t < 0.15 || t > 0.85 { continue }
            let proj = Lab(l: p.l + t * vx, a: p.a + t * vy, b: p.b + t * vz)
            if dE(x, proj) < max(6, 0.15 * long2.squareRoot()) { return true }
        } }
        return false
    }
    let estPassage = (0..<K).map(passage)
    // texture locale : écart moyen avec les voisins de droite et du dessous
    var grain = [Double](repeating: 0, count: N)
    for y in 0..<W { for x in 0..<W {
        let i = y * W + x
        let dx = x + 1 < W ? dE(pts[i], pts[i + 1]) : 0
        let dy = y + 1 < W ? dE(pts[i], pts[i + W]) : 0
        grain[i] = (dx + dy) / 2
    } }
    let marge = W * 8 / 100
    var n = [Int](repeating: 0, count: K), bord = [Int](repeating: 0, count: K), texture = [Double](repeating: 0, count: K)
    var nBord = 0
    // touche[d][c] : nombre de pixels de la zone d qui ont un voisin dans la zone c
    var touche = [[Int]](repeating: [Int](repeating: 0, count: K), count: K)
    for y in 0..<W { for x in 0..<W {
        let i = y * W + x, d = groupe[i]
        n[d] += 1; texture[d] += grain[i]
        if x < marge || x >= W - marge || y < marge || y >= W - marge { bord[d] += 1; nBord += 1 }
        var vus = [Bool](repeating: false, count: K)
        for (ddx, ddy) in [(-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)] {
            let xx = x + ddx, yy = y + ddy
            guard xx >= 0 && xx < W && yy >= 0 && yy < W else { continue }
            let c = groupe[yy * W + xx]
            if c != d && !vus[c] { vus[c] = true; touche[d][c] += 1 }
        }
    } }
    func part(_ c: Int) -> Double { Double(n[c]) / Double(N) }
    func franche(_ d: Int) -> Bool { n[d] > 0 && chroma(centres[d]) >= 10 && !estPassage[d] }
    func scoreAccent(_ d: Int, _ c: Int) -> Double {
        guard d != c, franche(d), part(d) >= 0.002, part(d) <= 0.45 else { return 0 }
        let contraste = dE(centres[d], centres[c])
        guard contraste >= 20 else { return 0 }
        let t = Double(touche[d][c]) / Double(n[d])
        return t * min(chroma(centres[d]), 50) / 50 * min(contraste, 60) / 60
    }
    var fond = 0, accentChoisi = -1, meilleurScore = -1.0, meilleurAccent = 0.0
    // le fond doit être présent sur les bords de la pochette (sinon, toutes les zones assez grandes)
    var candidats = (0..<K).filter { n[$0] > 0 && part($0) >= 0.05 && Double(bord[$0]) / Double(nBord) >= 0.1 }
    if candidats.isEmpty { candidats = (0..<K).filter { n[$0] > 0 && part($0) >= 0.05 } }
    for c in candidats {
        let base = part(c) * (1 / (1 + texture[c] / Double(n[c]) / 5)) * (0.4 + Double(bord[c]) / Double(nBord))
        var d0 = -1, s0 = 0.0
        for d in 0..<K { let s = scoreAccent(d, c); if s > s0 { s0 = s; d0 = d } }
        let total = base * (0.01 + s0)
        if total > meilleurScore { meilleurScore = total; fond = c; accentChoisi = d0; meilleurAccent = s0 }
    }
    // couleur du fond : moyenne de la partie la plus unie de la zone
    let idxFond = (0..<N).filter { groupe[$0] == fond }
    let grains = idxFond.map { grain[$0] }.sorted()
    let seuil = grains[grains.count / 2]
    var r = 0.0, g = 0.0, b = 0.0, m = 0.0
    for i in idxFond where grain[i] <= seuil { r += px[i].0; g += px[i].1; b += px[i].2; m += 1 }
    var fondRGB = (r / m, g / m, b / m)
    let fondLab = lab(fondRGB.0, fondRGB.1, fondRGB.2)
    // fond clair ou moyen sans couleur (gris, blanc) : crème, comme les jaquettes validées
    var bgHex = hex(fondRGB.0, fondRGB.1, fondRGB.2)
    if chroma(fondLab) < 8 && fondLab.l > 30 { bgHex = "#f4f2ec"; fondRGB = (0xf4 / 255.0, 0xf2 / 255.0, 0xec / 255.0) }
    let clair = lab(fondRGB.0, fondRGB.1, fondRGB.2).l > 50
    let fg = clair ? "#141414" : "#f2f2f2"
    // pas de lettres colorées sur le fond : la couleur franche la plus marquée de la pochette
    if meilleurAccent < 0.03 {
        accentChoisi = -1
        var s0 = 0.0
        for d in 0..<K where d != fond && n[d] > 0 && chroma(centres[d]) >= 10 && part(d) >= 0.01 {
            let contraste = dE(centres[d], fondLab)
            if contraste < 20 { continue }
            let s = min(chroma(centres[d]), 60) * min(contraste, 60) * pow(part(d), 0.2)
            if s > s0 { s0 = s; accentChoisi = d }
        }
    }
    var accent = fg
    if accentChoisi >= 0 {
        // le cœur des lettres : la moitié des pixels de la zone les plus éloignés du fond
        let idx = (0..<N).filter { groupe[$0] == accentChoisi }.sorted { dE(pts[$0], fondLab) > dE(pts[$1], fondLab) }
        let coeur = idx.prefix(max(1, idx.count / 2))
        var ar = 0.0, ag = 0.0, ab = 0.0
        for i in coeur { ar += px[i].0; ag += px[i].1; ab += px[i].2 }
        let q = Double(coeur.count)
        accent = hex(ar / q, ag / q, ab / q)
        // titre illisible sur ce fond (Maiden Voyage : vert sur vert, contraste 1,24) : couleur du texte ; les autres couleurs
        // ne changent pas. Seuil bas exprès : le rouge sur olive foncé de Moanin' (2,38) est validé et doit rester.
        if contraste((ar / q, ag / q, ab / q), fondRGB) < 1.6 { accent = fg }
    }
    return Couleurs(bg: bgHex, fg: fg, accent: accent, insideInk: clair ? nil : "#f2f2f2")
}

func blocEquilibre(_ s: String, depuis debut: String.Index) -> String {
    var i = debut, prof = 0
    while i < s.endIndex {
        let reste = s[i...]
        if reste.hasPrefix("{{") { prof += 1; i = s.index(i, offsetBy: 2); continue }
        if reste.hasPrefix("}}") { prof -= 1; i = s.index(i, offsetBy: 2); if prof == 0 { break }; continue }
        i = s.index(after: i)
    }
    return String(s[debut..<i])
}
// ============================================================ rédaction : de la page Wikipedia au texte français de la jaquette
// Rien n'est inventé : ce que la page ne dit pas est absent, et signalé dans « à vérifier ».
func trouve(_ s: String, _ motif: String, ci: Bool = true) -> [[String]] {
    guard let r = try? NSRegularExpression(pattern: motif, options: ci ? [.caseInsensitive, .anchorsMatchLines] : [.anchorsMatchLines]) else { return [] }
    let ns = s as NSString
    return r.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
        (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
    }
}
func contient(_ s: String, _ motif: String, ci: Bool = true) -> Bool { !trouve(s, motif, ci: ci).isEmpty }
func change(_ s: String, _ motif: String, _ par: String, ci: Bool = true) -> String {
    s.replacingOccurrences(of: motif, with: par, options: ci ? [.regularExpression, .caseInsensitive] : [.regularExpression])
}
func net(_ s: String) -> String { change(s, "[ \\t]+", " ").trimmingCharacters(in: .whitespacesAndNewlines) }

enum Usage { case titre, nom, lieu }
func liens(_ s: String, _ u: Usage) -> String {
    var t = s
    for _ in 0..<60 {
        guard let r = t.range(of: "\\[\\[[^\\[\\]]*\\]\\]", options: .regularExpression) else { break }
        let parties = t[r].dropFirst(2).dropLast(2).components(separatedBy: "|")
        var cible = parties[0].components(separatedBy: "#")[0]
        var vu = parties.count > 1 ? parties.last! : cible
        if contient(cible, "^(file|image):") { vu = "" }
        if u != .titre || parties.count > 1 { cible = change(cible, "\\s*\\([^()]*\\)$", "") }
        if u != .titre {
            vu = parties.count > 1 ? vu : cible
            if u == .nom, cible.hasSuffix(" " + vu) { vu = cible }                       // [[Johnny Hodges|Hodges]] → Johnny Hodges
            if u == .lieu, cible.hasPrefix(vu + ",") || (cible.hasPrefix(vu) && cible.contains("Studio")) { vu = cible }
        }
        t.replaceSubrange(r, with: vu)
    }
    return t
}
func entites(_ s: String) -> String {
    var t = s
    for (a, b) in [("&nbsp;", " "), ("&ndash;", "–"), ("&mdash;", "—"), ("&amp;", "&"), ("&#39;", "'"), ("&quot;", "\""), ("\u{00A0}", " "),
                   ("\u{2009}", " "), ("\u{2012}", "–"), ("\u{2019}", "'"), ("\u{2018}", "'"), ("\u{201C}", "\""), ("\u{201D}", "\"")] {
        t = t.replacingOccurrences(of: a, with: b)
    }
    t = t.replacingOccurrences(of: "{{'\"}}", with: "'\"")
    t = change(t, "\\{\\{('-?|'s|single\\+space|single space|single\\+double)\\}\\}", "'")
    t = change(t, "\\{\\{(snd|spaced ndash|ndash|endash)\\}\\}", " – ")
    return t
}
// « ¶ » = retour à la ligne (<br>) de la page
func propre(_ s: String, _ u: Usage) -> String {
    var t = liens(entites(s), u)
    t = change(t, "\\{\\{\\s*duration\\s*\\|\\s*m\\s*=\\s*(\\d+)\\s*\\|\\s*s\\s*=\\s*(\\d+)[^{}]*\\}\\}", "$1:$2")
    for m in trouve(t, "\\{\\{\\s*start date[^{}|]*\\|([^{}]*)\\}\\}") {
        let n = m[1].components(separatedBy: "|").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        var d = n.first.map(String.init) ?? ""
        if n.count >= 2, (1...12).contains(n[1]) { d = Dico.moisEN[n[1] - 1] + (n.count >= 3 ? " \(n[2])," : "") + " " + d }
        t = t.replacingOccurrences(of: m[0], with: d)
    }
    for m in trouve(t, "\\{\\{\\s*(?:hlist|ubl|unbulleted list|plainlist|flatlist)\\s*\\|([^{}]*)\\}\\}") {
        let l = m[1].components(separatedBy: CharacterSet(charactersIn: "|*\n")).map(net).filter { !$0.isEmpty && !$0.contains("=") }
        t = t.replacingOccurrences(of: m[0], with: l.joined(separator: ", "))
    }
    for _ in 0..<3 { t = change(t, "\\{\\{[^{}]*\\}\\}", "") }
    t = change(t, "<br\\s*/?>", "¶")
    t = change(t, "<[^<>]+>", "")
    t = change(t, "'{2,}", "")
    return net(t)
}

enum Dico {
    static let moisEN = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    static let moisFR = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
    static let instruments: [String: String] = [
        "trumpet": "trompette", "cornet": "cornet", "flugelhorn": "bugle", "fluegelhorn": "bugle", "trombone": "trombone", "valve trombone": "trombone à pistons",
        "bass trombone": "trombone basse", "contrabass trombone": "trombone contrebasse", "tuba": "tuba", "french horn": "cor d'harmonie", "horn": "cor d'harmonie",
        "euphonium": "euphonium", "saxophone": "saxophone", "alto saxophone": "saxophone alto", "tenor saxophone": "saxophone ténor", "alto sax": "saxophone alto",
        "tenor sax": "saxophone ténor", "soprano sax": "saxophone soprano", "baritone sax": "saxophone baryton",
        "soprano saxophone": "saxophone soprano", "baritone saxophone": "saxophone baryton", "bass saxophone": "saxophone basse", "alto": "saxophone alto",
        "tenor": "saxophone ténor", "soprano": "saxophone soprano", "baritone": "saxophone baryton", "clarinet": "clarinette", "bass clarinet": "clarinette basse",
        "flute": "flûte", "concert flute": "flûte", "alto flute": "flûte alto", "bamboo flute": "flûte de bambou", "piccolo": "piccolo", "oboe": "hautbois",
        "bassoon": "basson", "english horn": "cor anglais", "piano": "piano", "electric piano": "piano électrique", "fender rhodes": "piano électrique",
        "organ": "orgue", "hammond organ": "orgue Hammond", "celesta": "célesta", "celeste": "célesta", "harpsichord": "clavecin", "synthesizer": "synthétiseur",
        "keyboard": "claviers", "guitar": "guitare", "electric guitar": "guitare électrique", "acoustic guitar": "guitare acoustique",
        "classical guitar": "guitare classique", "banjo": "banjo", "bass": "contrebasse", "double bass": "contrebasse", "acoustic bass": "contrebasse",
        "string bass": "contrebasse", "upright bass": "contrebasse", "electric bass": "basse électrique", "bass guitar": "basse électrique",
        "fender bass": "basse électrique", "cello": "violoncelle", "violin": "violon", "viola": "violon alto", "string": "cordes", "harp": "harpe",
        "vibraphone": "vibraphone", "vibe": "vibraphone", "marimba": "marimba", "xylophone": "xylophone", "drum": "batterie", "drum kit": "batterie",
        "drum set": "batterie", "percussion": "percussions", "percussion instrument": "percussions", "conga": "congas", "bongo": "bongos", "timbale": "timbales",
        "timpani": "timbales", "gong": "gong", "bell": "cloches", "tambourine": "tambourin", "maracas": "maracas", "batá drum": "batá", "cowbell": "cloche",
        "vocal": "chant", "voice": "chant", "singing": "chant", "backing vocal": "chœurs", "background vocal": "chœurs", "narrator": "récitant",
        "narration": "récitant", "harmonica": "harmonica", "accordion": "accordéon", "tambura": "tambura", "pandeiro": "pandeiro", "guiro": "güiro", "claves": "claves", "shaker": "shaker", "tabla": "tabla", "sitar": "sitar", "recorder": "flûte à bec", "oud": "oud", "composer": "composition",
        "arranger": "arrangements", "arrangement": "arrangements", "conductor": "direction", "conducting": "direction", "co-arranger": "co-arrangement"]
    static let production: [String: String] = [
        "producer": "production", "production": "production", "record producer": "production", "supervision": "production", "original producer": "production",
        "recording engineer": "prise de son", "engineer": "prise de son", "engineering": "prise de son", "audio engineer": "prise de son",
        "audio engineering": "prise de son", "recording": "prise de son", "recording engineering": "prise de son", "sound engineer": "prise de son",
        "design": "conception de la pochette", "cover design": "conception de la pochette", "album design": "conception de la pochette",
        "album cover design": "conception de la pochette", "sleeve design": "conception de la pochette", "cover": "conception de la pochette",
        "photography": "photographie", "photographer": "photographie", "photograph": "photographie", "photo": "photographie",
        "cover photography": "photo de couverture", "cover photograph": "photo de couverture", "cover photo": "photo de couverture",
        "album cover photograph": "photo de couverture", "cover painting": "peinture de la pochette", "painting": "peinture de la pochette",
        "cover art": "illustration de la pochette", "cover illustration": "illustration de la pochette", "artwork": "illustration de la pochette", "cover artwork": "illustration de la pochette",
        "gatefold illustration": "illustration intérieure"]
    static let ordreProduction = ["production", "prise de son", "conception de la pochette", "peinture de la pochette", "illustration de la pochette",
                                  "photo de couverture", "photographie", "illustration intérieure"]
    // rôles sans place sur la jaquette : notes de pochette, rééditions, mastering…
    static let ignores = "liner|notes|master|reissue|remaster|supervis|coordinat|assist|editing|digital|leader|executive|deluxe|alternate take|art direct|transfer|research|cutter|project|director|\\bcd\\b|sacd"
    // compositeurs cités par leur seul nom de famille (sans ambiguïté en jazz)
    static let familles: [String: String] = [
        "Miley": "Bubber Miley", "Bigard": "Barney Bigard", "Tizol": "Juan Tizol", "Strayhorn": "Billy Strayhorn", "Ellington": "Duke Ellington", "Porter": "Cole Porter",
        "Kern": "Jerome Kern", "Mercer": "Johnny Mercer", "Arlen": "Harold Arlen", "Carmichael": "Hoagy Carmichael", "Rodgers": "Richard Rodgers", "Hart": "Lorenz Hart",
        "Hammerstein": "Oscar Hammerstein II", "Berlin": "Irving Berlin", "Monk": "Thelonious Monk", "Gillespie": "Dizzy Gillespie", "Dameron": "Tadd Dameron",
        "Golson": "Benny Golson", "Shorter": "Wayne Shorter", "Timmons": "Bobby Timmons", "Brubeck": "Dave Brubeck", "Mingus": "Charles Mingus", "Rollins": "Sonny Rollins",
        "Hefti": "Neal Hefti", "Basie": "Count Basie", "Youmans": "Vincent Youmans", "Weill": "Kurt Weill", "Van Heusen": "Jimmy Van Heusen", "Cahn": "Sammy Cahn"]
    static let etats: [String: String] = ["NJ": "New Jersey", "N.J.": "New Jersey", "NY": "New York", "N.Y.": "New York", "CA": "Californie", "California": "Californie",
        "New Jersey": "New Jersey", "New York": "New York", "Illinois": "Illinois", "Massachusetts": "Massachusetts", "Connecticut": "Connecticut", "Pennsylvania": "Pennsylvanie"]
    static let etatDeLaVille: [String: String] = ["Hackensack": "New Jersey", "Englewood Cliffs": "New Jersey"]
}

struct Morceau { var titre: String; var auteurs: [String]; var duree: String; var face: Int? }

func sections(_ texte: String, _ nom: String) -> [String] {
    let re = try! NSRegularExpression(pattern: "^(==+)\\s*(.+?)\\s*\\1\\s*$", options: .anchorsMatchLines), ns = texte as NSString
    let tous = re.matches(in: texte, range: NSRange(location: 0, length: ns.length))
    var res: [String] = [], jusque = 0
    for (k, m) in tous.enumerated() where m.range.location >= jusque && contient(ns.substring(with: m.range(at: 2)), nom) {
        let niveau = m.range(at: 1).length, debut = m.range.location + m.range.length
        let fin = tous[(k + 1)...].first { $0.range(at: 1).length <= niveau }?.range.location ?? ns.length
        res.append(ns.substring(with: NSRange(location: debut, length: fin - debut))); jusque = fin
    }
    return res
}
// découpe au premier niveau : les séparateurs dans ( ), [[ ]], {{ }} et " " ne comptent pas
func decoupe(_ s: String, _ separateurs: [String], guillemets: Bool = true) -> [String] {
    var res: [String] = [], cour = "", prof = 0, entre = false
    let c = Array(s); var i = 0
    while i < c.count {
        if "([{".contains(c[i]) { prof += 1 } else if ")]}".contains(c[i]) { prof = max(0, prof - 1) } else if guillemets && c[i] == "\"" { entre.toggle() }
        if prof == 0 && !entre, let sep = separateurs.first(where: { i + $0.count <= c.count && String(c[i..<(i + $0.count)]) == $0 }) {
            res.append(cour); cour = ""; i += sep.count; continue
        }
        cour.append(c[i]); i += 1
    }
    res.append(cour)
    return res.map(net).filter { !$0.isEmpty }
}
func faceDe(_ s: String) -> Int? {
    guard let m = trouve(s, "\\b(?:side|face)\\s*(one|two|three|four|[1-4]|[a-d])\\b").first else { return nil }
    return ["one": 0, "1": 0, "a": 0, "two": 1, "2": 1, "b": 1, "three": 2, "3": 2, "c": 2, "four": 3, "4": 3, "d": 3][m[1].lowercased()]
}
extension Dico { static let reedition = "bonus|reissue|re-issue|\\bcd\\b|deluxe|\\bdisc\\b|anniversary|additional|complete|outtake|alternate|expanded|remaster|legacy|sacd" }

func auteurs(_ s: String) -> [String] {
    var t = net(s), paroles = false
    if contient(t, "^lyrics by ") { t = change(t, "^lyrics by ", ""); paroles = true }
    t = change(t, "^(music|composed|written|words and music) by ", "")
    return decoupe(t, [",", ";", " / ", " and ", " & ", "¶"]).compactMap { a in
        var n = a
        if contient(n, "^trad") { return "traditionnel" }
        if contient(n, "\\(?\\barr\\b\\.?\\)?") { n = "arrangement " + net(change(n, "\\(?\\barr(anged by)?\\b\\.?:?\\)?", "")) }
        n = net(change(n, "\\s*\\([^()]*\\)$", ""))
        return n.isEmpty ? nil : (paroles ? "paroles de " + n : n)
    }
}
func prise(_ s: String) -> String? {
    if let m = trouve(s, "\\b(?:re-?)?take\\s*#?\\s*(\\d+[a-z]?)\\b").first { return "(prise\u{00A0}\(m[1]))" }
    return nil
}
// un morceau de liste : « "Titre" (take 2) (auteurs) – 6:09 »
func morceauDeLigne(_ brut: String) -> Morceau? {
    let l = change(entites(brut), "(?<!\\[)\\[([^\\[\\]]+)\\](?!\\])", "($1)")   // « [Take 2] » → « (Take 2) »
    guard let d = l.range(of: "\\d{1,2}:\\d{2}(?!.*\\d{1,2}:\\d{2})", options: .regularExpression) else { return nil }
    var avant = change(String(l[..<d.lowerBound]), "<li[^>]*>", "")
    avant = change(avant, "[\\s–—\\-:(]+$", "").trimmingCharacters(in: .whitespaces)
    var titre = avant, reste = ""
    if let m = trouve(avant, "^([^\"]*)\"(.+)\"\\s*(\\(.*)?$").first { titre = m[1] + m[2]; reste = m[3] }
    else if avant.hasPrefix("[["), let f = avant.range(of: "]]") { titre = String(avant[..<f.upperBound]); reste = String(avant[f.upperBound...]) }
    else if let m = trouve(avant, "^(.*?)\\s*(\\([^()]*\\))$").first, contient(m[2], "^\\(\\p{Lu}", ci: false) { titre = m[1]; reste = m[2] }
    var t = propre(titre, .titre).trimmingCharacters(in: CharacterSet(charactersIn: "\" ")), aut: [String] = []
    for g in trouve(propre(reste, .nom), "\\(((?:[^()]|\\([^()]*\\))*)\\)") {
        if let p = prise(g[1]) { t += " " + p } else if contient(g[1], "^(alternate|live|a\\.?k\\.?a|part |instrumental|\\d)") { continue } else { aut += auteurs(g[1]) }
    }
    return t.isEmpty ? nil : Morceau(titre: t, auteurs: aut, duree: String(l[d]), face: nil)
}

// Les morceaux de l'édition d'origine (les rééditions et les morceaux bonus sont laissés de côté), et le compositeur annoncé pour tous.
func litMorceaux(_ section: String) -> (morceaux: [Morceau], pour: [String]) {
    var blocs: [String] = [], texte = section
    while let r = texte.range(of: "\\{\\{\\s*track ?list(ing)?\\s*[|\\n]", options: [.regularExpression, .caseInsensitive]) {
        let b = blocEquilibre(texte, depuis: r.lowerBound)
        texte = texte.replacingCharacters(in: r.lowerBound..<texte.index(r.lowerBound, offsetBy: b.count), with: "\n\u{1}\(blocs.count)\n")
        blocs.append(b)
    }
    var res: [Morceau] = [], pour: [String] = [], face: Int? = nil, faceNeuve = false, entetes: [String] = []
    let mot = "(?:(?:\\p{Lu}\\.)+|[JS]r\\.|\\p{Lu}[\\p{L}'\\-]+)", nomPropre = mot + "(?: " + mot + ")*"
    func annonce(_ s: String, _ debut: String) {
        if pour.isEmpty, let m = trouve(propre(s, .nom), debut + "(" + nomPropre + "(?:(?:,| and| &) " + nomPropre + ")*)", ci: false).first {
            pour = auteurs(change(m[1], "\\.$", ""))
        }
    }
    annonce(texte, "\\b[Aa]ll(?: [\\w\\-]+){1,5}? by ")
    lignes: for ligne in texte.components(separatedBy: "\n") {
        let l = ligne.trimmingCharacters(in: .whitespaces)
        if l.isEmpty { continue }
        if l.hasPrefix("\u{1}"), let k = Int(l.dropFirst()) {
            var p: [String: String] = [:]
            for champ in decoupe(String(blocs[k].dropFirst(2).dropLast(2)), ["|"], guillemets: false).dropFirst() {
                if let e = champ.firstIndex(of: "=") { p[net(String(champ[..<e])).lowercased()] = net(String(champ[champ.index(after: e)...])) }
            }
            let titre = propre(p["headline"] ?? "", .titre)
            if let f = faceDe(titre) { face = f }
            else if !res.isEmpty && (contient(titre, Dico.reedition) || (res.last?.face != nil && !faceNeuve)) { break lignes }
            faceNeuve = false
            annonce(p["all_writing"] ?? "", "^")
            for n in 1...60 {
                guard let t = p["title\(n)"], !t.isEmpty else { continue }
                var nom = propre(t, .titre).components(separatedBy: "¶").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\" ")) }.filter { !$0.isEmpty && !contient($0, "^(first|second|third|fourth) (theme|movement)") }.joined(separator: " / ")
                if let pr = prise(propre(p["note\(n)"] ?? "", .titre)) { nom += " " + pr }
                let note = propre(p["note\(n)"] ?? "", .nom), sansAuteur = !p.keys.contains { $0.hasPrefix("writer") || $0.hasPrefix("all_") || $0.hasPrefix("music") }
                let aut = sansAuteur && contient(note, "^" + nomPropre + "(?:(?:,| and| &) " + nomPropre + ")*$", ci: false) ? note : propre(p["writer\(n)"] ?? [p["music\(n)"], p["lyrics\(n)"]].compactMap { $0 }.joined(separator: ", "), .nom)
                res.append(Morceau(titre: nom, auteurs: auteurs(aut), duree: trouve(p["length\(n)"] ?? "", "\\d{1,2}:\\d{2}").last?[0] ?? "", face: face))
            }
            continue
        }
        let titreSeul = trouve(l, "^={2,}\\s*(.+?)\\s*={2,}$").first?[1] ?? trouve(l, "^;\\s*(.+)$").first?[1] ?? trouve(l, "^'''([^']+(?:'[^']+)*)'''\\s*:?$").first?[1]
        if let t = titreSeul {
            if let f = faceDe(t) { face = f; faceNeuve = true } else if !res.isEmpty && contient(t, Dico.reedition) { break }
            continue
        }
        if l.hasPrefix("#") {
            if contient(l, "^#+[:*]") || contient(l, "bonus|reissue|alternate take") { continue }
            if var m = morceauDeLigne(String(l.drop { $0 == "#" })) { m.face = face; res.append(m) }
        } else if l.hasPrefix("!") {
            entetes = l.dropFirst().replacingOccurrences(of: "!!", with: "||").components(separatedBy: "||").map { propre($0, .titre).lowercased() }
        } else if l.hasPrefix("|"), !l.hasPrefix("|-"), !l.hasPrefix("|}"), let it = entetes.firstIndex(of: "title"), let il = entetes.firstIndex(of: "length") {
            let c = l.dropFirst().components(separatedBy: "||")
            if c.count > max(it, il), let d = trouve(c[il], "\\d{1,2}:\\d{2}").last {
                res.append(Morceau(titre: propre(c[it], .titre).replacingOccurrences(of: "\"", with: ""), auteurs: [], duree: d[0], face: face))
            }
        } else if !res.isEmpty && contient(l, Dico.reedition) && contient(l, "track|includ") { break }
    }
    if (res.compactMap { $0.face }.max() ?? 0) > 1 { for k in res.indices { res[k].face = res[k].face.map { $0 / 2 } } }   // double album : faces 1-2 et 3-4
    return (res, pour)
}

// ---- musiciens et production
// « tracks 1–3 & 6 » → « plages 1 à 3, 6 » ; nil si ce n'est pas une liste de numéros ; "" si aucun morceau de l'album n'est concerné (bonus)
func plages(_ s: String, _ nb: Int) -> String? {
    let t = change(change(s, "\\b(on|tracks?|and|nos?\\.?)\\b|#", ","), "&", ",")
    guard !contient(t, "\\p{L}"), contient(t, "\\d") else { return nil }
    var n = Set<Int>()
    for e in t.components(separatedBy: ",").map(net) where !e.isEmpty {
        let b = trouve(e, "\\d+").compactMap { Int($0[0]) }
        if b.count == 2, b[1] > b[0], b[1] < 100 { n.formUnion(b[0]...b[1]) } else { n.formUnion(b) }
    }
    let l = n.filter { $0 >= 1 && (nb == 0 || $0 <= nb) }.sorted()
    if l.isEmpty { return "" }
    var res: [String] = [], i = 0
    while i < l.count {
        var f = i; while f + 1 < l.count && l[f + 1] == l[f] + 1 { f += 1 }
        if f >= i + 2 { res.append("\(l[i]) à \(l[f])") } else { res += l[i...f].map(String.init) }
        i = f + 1
    }
    return (l.count > 1 ? "plages " : "plage ") + res.joined(separator: ", ")
}
func liste(_ l: [String]) -> String { l.count < 2 ? (l.first ?? "") : l.dropLast().joined(separator: ", ") + " et " + l.last! }

struct Role {
    var nom: String, rang: Int            // rang : -1 = musicien, sinon ordre dans Production
    var titres: [String] = [], sauf = false, plages: String? = nil, peutEtre = false
    var texte: String {
        (peutEtre ? "peut-être " : "") + nom + (titres.isEmpty ? (plages.map { sauf ? " (sauf \($0))" : " (\($0))" } ?? "") : (sauf ? ", sauf sur " : " sur ") + liste(titres))
    }
}
// titres : les morceaux retenus ; un rôle tenu seulement sur un morceau bonus n'est pas repris
func roles(_ s: String, _ titres: [String], _ inconnus: inout [String]) -> [Role] {
    var res: [Role] = []
    let texte = change(propre(s, .nom), "\\((not|un)[ -]?credited[^()]*\\)", "").replacingOccurrences(of: "\" \"", with: "\", \"")
    func condition(_ r: inout Role, _ cond: String) -> Bool {   // faux : le rôle ne concerne pas l'album d'origine
        r.sauf = r.sauf || contient(cond, "except|all but")
        let cites = trouve(contient(cond, "and live") ? change(cond, "and live.*$", "") : cond, "\"([^\"]+)\"").map { net($0[1]) }
        if !cites.isEmpty {
            let gardes = cites.compactMap { c in titres.first { norm(change($0, "\\(prise.*\\)", "")) == norm(c) || norm(c).hasPrefix(norm($0)) } }
            for g in gardes where !r.titres.contains(g) { r.titres.append(g) }
            if gardes.isEmpty && !r.sauf && !titres.isEmpty { return false }
            if Set(r.titres).count == titres.count { r.titres = [] }
        } else if let p = plages(change(cond, "^(except|all but)", ""), titres.count) { if p.isEmpty { return r.sauf }; r.plages = p }
        return true
    }
    for morceau in decoupe(texte, [",", ";", " and ", "¶", " & ", " / "]) {
        if contient(morceau, "^(live|second part|first part) ") || contient(morceau, "^as ") && !contient(morceau, " on ") { continue }
        if !res.isEmpty, contient(morceau, "^(\"|except|all but|on )") { _ = condition(&res[res.count - 1], morceau); continue }
        if contient(morceau, Dico.ignores) { continue }
        var nom = change(morceau, "^as .+? on ", ""), cond = ""
        if let m = trouve(nom, "^(.*?)\\s*\\((.*)\\)$").first { nom = m[1]; cond = m[2] }
        if cond.isEmpty, let m = trouve(nom, "^(.*?)\\s+((?:except|on|all but|track)\\b.*)$").first { nom = m[1]; cond = m[2] }
        let doute = contient(nom, "^possibly ")
        nom = net(change(nom, "^(possibly|the|original|a)\\s+", "")).lowercased()
        if nom.isEmpty { continue }
        func cherche(_ d: [String: String]) -> String? { d[nom] ?? d[change(nom, "s$", "")] ?? d[change(nom, "^(recorded|acoustic) ", "")] }
        if let p = cherche(Dico.production) { res.append(Role(nom: p, rang: Dico.ordreProduction.firstIndex(of: p) ?? 9)) }
        else if let i = cherche(Dico.instruments) { var r = Role(nom: i, rang: -1, peutEtre: doute); if condition(&r, cond) { res.append(r) } }
        else if !contient(nom, "\\d|record|\"|disc|vinyl") { inconnus.append(nom) }
    }
    var vus = Set<String>()
    return res.filter { vus.insert($0.texte).inserted }
}
struct Credits { var musiciens: [[String: String]] = []; var production: [(nom: String, role: String, rang: Int)] = []; var inconnus: [String] = [] }
func litCredits(_ secs: [String], titres: [String]) -> Credits {
    var c = Credits()
    for sec in secs {
        var passe = false, groupe: String? = nil, dansGroupe: [String] = [], plagesParent: String? = nil
        func fermeGroupe() {
            if let g = groupe, !dansGroupe.isEmpty { c.musiciens.append(["p": g.prefix(1).uppercased() + g.dropFirst() + " : " + dansGroupe.joined(separator: " ; ")]) }
            groupe = nil; dansGroupe = []
        }
        for ligne in sec.components(separatedBy: "\n") {
            let l = entites(ligne).trimmingCharacters(in: .whitespaces)
            let sansSmall = change(l, "<small>.*?</small>", "").trimmingCharacters(in: .whitespaces)
            if let t = trouve(l, "^={2,}\\s*(.+?)\\s*={2,}$").first?[1] ?? trouve(l, "^;\\s*(.+)$").first?[1] ?? trouve(sansSmall, "^'''(.+?)'''\\s*:?$").first?[1] {
                fermeGroupe(); plagesParent = nil
                passe = contient(l, "reissue|bonus|deluxe|disc\\b|newport|alternate|edition")
                if let p = plages(t, titres.count) { if p.isEmpty { passe = true } else { groupe = p } }
                else { let n = trouve(t, "tracks? ([\\d,–\\- &]+)").map { $0[1] }; if !n.isEmpty, let p = plages(n.joined(separator: ","), titres.count) { if p.isEmpty { passe = true } else { groupe = p } } }
                continue
            }
            guard l.hasPrefix("*") || l.hasPrefix("#"), !passe else { continue }
            let imbrique = l.hasPrefix("**"), corps = String(l.drop { $0 == "*" || $0 == "#" })
            if !imbrique { plagesParent = nil }
            // séparateur entre noms et rôles : tiret entouré d'espaces, hors des liens
            let masque = liens(corps, .nom)
            guard let s = masque.range(of: "\\s+[–—-]+\\s+", options: .regularExpression) ?? masque.range(of: "\\s*[–—]\\s*", options: .regularExpression) else {
                if let m = trouve(propre(corps, .nom), "tracks? ([\\d,–\\- &and]+)").first { plagesParent = plages(m[1], titres.count) }
                continue
            }
            let nomsBruts = change(propre(String(masque[..<s.lowerBound]), .nom), ", (Jr|Sr)\\.", " $1.")
            let rs = roles(String(masque[s.upperBound...]), titres, &c.inconnus)
            // noms regroupés par plages : « Thad Jones, Danny Moore (tracks 1 & 5) »
            var parPlages: [(String, [String])] = []
            for n in decoupe(nomsBruts, contient(nomsBruts, "^\\S+ & ") ? [","] : [",", " and ", " & "], guillemets: false) {
                var nom = n, p = ""
                if let m = trouve(n, "^(.*?)\\s*\\((.*)\\)$").first, let x = plages(m[2], titres.count) { if x.isEmpty { continue }; nom = m[1]; p = x }
                if nom.hasPrefix("possibly ") { nom = String(nom.dropFirst(9)); p = "présence incertaine" }
                nom = change(nom, "\"([^\"]+)\"", "« $1 »")
                if let k = parPlages.firstIndex(where: { $0.0 == p }) { parPlages[k].1.append(nom) } else { parPlages.append((p, [nom])) }
            }
            let instruments = rs.filter { $0.rang < 0 }.map { $0.texte }
            for (p, noms) in parPlages {
                for r in rs where r.rang >= 0 { c.production.append((noms.joined(separator: ", "), r.texte, r.rang)) }
                if instruments.isEmpty || (p.isEmpty && plagesParent == "" ) { continue }
                let quand = p.isEmpty ? (instruments.contains { $0.contains("plage") } ? nil : plagesParent) : p
                if groupe != nil { dansGroupe.append(noms.joined(separator: ", ") + " (" + instruments.joined(separator: ", ") + ")") }
                else { c.musiciens.append(["m": noms.joined(separator: ", ") + " — " + instruments.joined(separator: ", ") + (quand.map { " (\($0))" } ?? "")]) }
            }
        }
        fermeGroupe()
    }
    return c
}

// ---- dates et lieux
func joursFR(_ jours: [Int]) -> [String] { jours.map { $0 == 1 ? "1er" : "\($0)" } }
func dateFR(_ s: String, verbe: Bool = true) -> String? {
    let re = "(" + Dico.moisEN.joined(separator: "|") + ")|\\b(1[89]\\d\\d|20\\d\\d)\\b|\\b(\\d{1,2})(?:\\s*[–-]\\s*(\\d{1,2})\\b)?|\\b(early|mid|late|spring|summer|fall|autumn|winter)\\b"
    var annees: [(Int, [(Int, [Int], Bool)], String)] = [], attente: [(Int, [Int], Bool)] = [], avantMois: [Int] = [], qualif = ""
    for m in trouve(s, re) {
        if !m[1].isEmpty, let k = Dico.moisEN.firstIndex(where: { $0.lowercased() == m[1].lowercased() }) { attente.append((k, avantMois, false)); avantMois = [] }
        else if let a = Int(m[2]) { annees.append((a, attente, qualif)); attente = []; qualif = "" }
        else if let j = Int(m[3]) {
            var js = [j], suite = false
            if let f = Int(m[4]), f > j { if f == j + 1 { js.append(f) } else { js = [j, f]; suite = true } }
            if attente.isEmpty { avantMois += js } else { attente[attente.count - 1].1 += js; if suite { attente[attente.count - 1].2 = true } }
        } else if !m[5].isEmpty { qualif = m[5].lowercased() }
    }
    if annees.isEmpty || !attente.isEmpty { return nil }
    var parAn: [(Int, [(Int, [Int], Bool)], String)] = []
    for a in annees {   // même année citée deux fois : réunie
        if let k = parAn.firstIndex(where: { $0.0 == a.0 }) { parAn[k].1 += a.1 } else { parAn.append(a) }
    }
    parAn.sort { $0.0 < $1.0 }
    let textes: [String] = parAn.map { (an, mois, q) in
        if mois.isEmpty {
            let saison = ["early": "début", "late": "fin", "mid": "mi-", "spring": "au printemps", "summer": "à l'été", "fall": "à l'automne", "autumn": "à l'automne", "winter": "à l'hiver"]
            return q.isEmpty ? "en \(an)" : (saison[q]! + (q == "mid" ? "" : " ") + "\(an)")
        }
        var fusion: [(Int, [Int], Bool)] = []
        for m in mois { if let k = fusion.firstIndex(where: { $0.0 == m.0 }) { fusion[k].1 += m.1; fusion[k].2 = fusion[k].2 || m.2 } else { fusion.append(m) } }
        fusion.sort { $0.0 < $1.0 }
        if fusion.allSatisfy({ $0.1.isEmpty }) { return "en " + liste(fusion.map { Dico.moisFR[$0.0] }) + " \(an)" }
        if fusion.count == 1, fusion[0].2, fusion[0].1.count == 2 {
            let j = joursFR(fusion[0].1); return "du \(j[0]) au \(j[1]) \(Dico.moisFR[fusion[0].0]) \(an)"
        }
        let textesMois = fusion.map { f -> (String, Int) in
            let j = joursFR(Array(Set(f.1)).sorted())
            return ((f.2 && f.1.count == 2 ? j.joined(separator: " à ") : liste(j)) + " " + Dico.moisFR[f.0], f.1.count)
        }
        if textesMois.allSatisfy({ $0.1 == 1 }) { return (textesMois.count == 1 ? "le " : "les ") + liste(textesMois.map { $0.0 }) + " \(an)" }
        return liste(textesMois.map { ($0.1 == 1 ? "le " : "les ") + $0.0 }) + " \(an)"
    }
    return textes.joined(separator: ", puis ")
}
func lieuFR(_ brut: String) -> String? {
    var t = propre(brut, .lieu)
    if t.isEmpty { return nil }
    t = t.replacingOccurrences(of: "¶", with: ", ").replacingOccurrences(of: "(", with: ", ").replacingOccurrences(of: ")", with: "")
    var lieux: [[String]] = []
    for e in t.components(separatedBy: CharacterSet(charactersIn: ",;")).map(net) where !e.isEmpty {
        if contient(e, "studio|recording|hall|vanguard|theat|center|club|ballroom|church|auditorium") || lieux.isEmpty { lieux.append([e]) } else { lieux[lieux.count - 1].append(e) }
    }
    let textes: [String] = lieux.map { l in
        let nom = l[0]
        var suite = l.dropFirst().filter { !contient($0, "^(united states|usa|u\\.s\\.)") }.map { $0 == "New York City" || $0 == "NYC" ? "New York" : $0 }
        var fin = ""
        if suite.count > 1, let e = Dico.etats[suite.last!] { while suite.count > 1, let d = suite.last, Dico.etats[d] == e { suite.removeLast() }; if suite.last != e { fin = " (\(e))" } }
        else if suite.count == 1, let e = Dico.etatDeLaVille[suite[0]] { fin = " (\(e))" }
        var ou: String
        if contient(nom, "studios$") { ou = "aux " + nom }
        else if contient(nom, "home studio$") { ou = "au studio de la maison " + change(nom, "^(.*)'s home studio$", "de $1").replacingOccurrences(of: "de A", with: "d'A") }
        else if contient(nom, "studio|hall|vanguard|center|club|ballroom|auditorium|theat") { ou = (contient(nom, "^[aeiouy]") ? "à l'" : "au ") + nom }
        else { ou = "au studio " + nom }
        if !suite.isEmpty { ou += ", " + suite.joined(separator: ", ") + fin }
        return ou
    }
    return liste(textes)
}
func secondes(_ d: String) -> Int { d.components(separatedBy: ":").compactMap { Int($0) }.reduce(0) { $0 * 60 + $1 } }
func minutes(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }

struct Texte { var flap: [String] = []; var inside: [[String: String]] = []; var aVerifier: [String] = []; var sansDate = false; var sansFaces = false; var label = ""; var annee: String? = nil; var nbMorceaux = 0 }

// wiki : la page entière ; vinyle : face (0 ou 1) de chaque morceau du vinyle d'origine d'après MusicBrainz, ou vide.
func redige(artiste: String, wiki: String, label labelMB: String, catalog: String?, vinyle: [Int]) -> Texte {
    var r = Texte(), page = wiki
    for motif in ["<!--[\\s\\S]*?-->", "<ref[^>/]*/>", "<ref[^>]*>[\\s\\S]*?</ref>", "\\{\\{(refn|efn|sfn)[^{}]*\\}\\}"] { page = change(page, motif, "") }
    var info: [String: String] = [:]
    if let i = page.range(of: "{{Infobox album", options: .caseInsensitive) {
        for champ in decoupe(String(blocEquilibre(page, depuis: i.lowerBound).dropFirst(2).dropLast(2)), ["|"], guillemets: false) {
            if let e = champ.firstIndex(of: "=") { let k = net(String(champ[..<e])).lowercased(); if info[k] == nil { info[k] = net(String(champ[champ.index(after: e)...])) } }
        }
    }
    // --- morceaux
    var (m, pour) = litMorceaux(sections(page, "^track ?list|^tracks$").first ?? "")
    if m.isEmpty { r.aVerifier.append("la liste des morceaux n'a pas pu être lue sur Wikipedia") }
    if !m.isEmpty && m.contains(where: { $0.face == nil }) {
        if !vinyle.isEmpty && vinyle.count <= m.count && vinyle.contains(1) {
            if vinyle.count < m.count { r.aVerifier.append("morceaux laissés de côté, absents du vinyle d'origine : " + m[vinyle.count...].map { $0.titre }.joined(separator: ", ")) }
            m = Array(m.prefix(vinyle.count)); for k in m.indices { m[k].face = vinyle[k] }
        } else {
            r.sansFaces = true
            let total = m.reduce(0) { $0 + secondes($1.duree) }; var cumul = 0, coupe = m.count, ecart = Int.max
            for k in m.indices.dropLast() { cumul += secondes(m[k].duree); if abs(2 * cumul - total) < ecart { ecart = abs(2 * cumul - total); coupe = k + 1 } }
            for k in m.indices { m[k].face = k < coupe ? 0 : 1 }
            r.aVerifier.append("faces A et B non trouvées : partage proposé à peu près à la moitié de la durée")
        }
    }
    r.nbMorceaux = m.count
    // noms de famille seuls → nom complet, d'après les liens de la page, l'artiste et la liste des noms connus
    var connus: [String: Set<String>] = [:]
    for l in trouve(page, "\\[\\[([^\\[\\]|#]+)") {
        let n = net(change(l[1], "\\s*\\([^()]*\\)$", "")), mots = n.components(separatedBy: " ")
        if (2...4).contains(mots.count), mots.allSatisfy({ $0.first?.isUppercase ?? false }) { connus[mots.last!, default: []].insert(n) }
    }
    var c = litCredits(sections(page, "^personnel|^credits|^musicians|^line-?up"), titres: m.map { $0.titre })
    let gens = c.musiciens.compactMap { $0["m"]?.components(separatedBy: " — ")[0] }
    func complet(_ n: String) -> String {
        if n.contains(" ") || n == "traditionnel" { return n }
        for a in change(artiste, " (with|and|&|featuring) ", ",").components(separatedBy: ",").map(net) where a.hasSuffix(" " + n) && a.components(separatedBy: " ").count <= 4 { return a }
        if let p = pour.first(where: { $0.hasSuffix(" " + n) }) { return p }
        let proches = Set((m.flatMap { $0.auteurs } + gens).filter { $0.hasSuffix(" " + n) })
        if proches.count == 1 { return proches.first! }
        if let s = connus[n], s.count == 1 { return s.first! }
        if let s = Dico.familles[n] { return s }
        r.aVerifier.append("prénom du compositeur \(n)")
        return n
    }
    pour = pour.map(complet)
    for k in m.indices { m[k].auteurs = m[k].auteurs.map { a in
        for p in ["paroles de ", "arrangement "] where a.hasPrefix(p) { return p + complet(String(a.dropFirst(p.count))) }
        return complet(a)
    } }
    if pour.isEmpty {   // pas d'annonce : un compositeur domine s'il signe seul plus de la moitié des morceaux
        for a in Set(m.filter { $0.auteurs.count == 1 }.map { $0.auteurs[0] }) where 2 * m.filter({ $0.auteurs == [a] }).count > m.count { pour = [a] }
    }
    let autres = m.contains { !$0.auteurs.isEmpty && Set($0.auteurs) != Set(pour) }
    if !pour.isEmpty { r.inside.append(["p": "Composition " + liste(pour) + (autres ? ", sauf indication" : "")]) }
    else { let sans = m.filter { $0.auteurs.isEmpty }.map { $0.titre }; if !sans.isEmpty { r.aVerifier.append("compositeur non indiqué : " + sans.joined(separator: ", ")) } }
    for f in 0...1 {
        let lettre = f == 0 ? "A" : "B"
        r.flap.append("Face \(lettre) — " + m.filter { $0.face == f }.map { $0.titre }.joined(separator: " · "))
        r.inside.append(["p": "Face \(lettre)"])
        for (k, x) in m.enumerated() where x.face == f {
            let a = x.auteurs.isEmpty || Set(x.auteurs) == Set(pour) ? "" : " — " + x.auteurs.joined(separator: ", ")
            r.inside.append(["t": "\(k + 1). \(x.titre)\(a)\(x.duree.isEmpty ? "" : " " + x.duree)"])
        }
    }
    // --- musiciens, production
    if c.musiciens.isEmpty { r.aVerifier.append("les musiciens n'ont pas pu être lus sur Wikipedia") }
    r.inside.append(["h": "Personnel"]); r.inside += c.musiciens
    if !c.production.contains(where: { $0.role == "production" }), let p = info["producer"] {
        let noms = propre(p, .nom).replacingOccurrences(of: "¶", with: ", "); if !noms.isEmpty { c.production.append((noms, "production", 0)) }
    }
    r.inside.append(["h": "Production"])
    var ordre: [String] = [], rolesDe: [String: [String]] = [:]
    for p in c.production.sorted(by: { $0.rang < $1.rang }) {
        if rolesDe[p.nom] == nil { ordre.append(p.nom) }
        if !(rolesDe[p.nom] ?? []).contains(p.role) { rolesDe[p.nom, default: []].append(p.role) }
    }
    for n in ordre { r.inside.append(["m": n + " — " + rolesDe[n]!.joined(separator: ", ")]) }
    let inconnus = Array(Set(c.inconnus)).sorted()
    if !inconnus.isEmpty { r.aVerifier.append("rôles non repris, faute de traduction : " + inconnus.joined(separator: ", ")) }
    // --- dates
    var phrases: [String] = []
    let quand = info["recorded"].flatMap { dateFR(propre($0, .lieu)) }, ou = [info["studio"], info["venue"]].compactMap { $0.flatMap(lieuFR) }.first
    if let q = quand { phrases.append("Enregistré " + q + (ou.map { " " + $0 } ?? "") + ".") } else { r.sansDate = true; r.aVerifier.append("date d'enregistrement absente ou illisible sur Wikipedia") }
    var lab = propre(info["label"] ?? "", .titre).components(separatedBy: "¶")[0]
    lab = net(change(change(lab, "\\s*[A-Z]{1,4}[- ]?\\d[\\d\\- ]*$", ""), "\\s+(Records|Jazz)$", ""))
    if lab.isEmpty { lab = labelMB }
    r.label = lab
    let num = catalog.map { " (\($0))" } ?? ""
    if let s = info["released"].flatMap({ dateFR(propre($0, .lieu).components(separatedBy: "¶")[0]) }) {
        let s = contient(info["released"]!, "\\p{L}/\\p{L}| or ") ? s.replacingOccurrences(of: " et ", with: " ou ") : s
        r.annee = trouve(s, "\\d{4}").first?[0]
        phrases.append("Sorti " + s + " chez " + lab + num + (num.isEmpty && lab.hasSuffix("!") ? "" : "."))
    } else { r.sansDate = true; r.aVerifier.append("date de sortie absente ou illisible sur Wikipedia") }
    let total = m.reduce(0) { $0 + secondes($1.duree) }
    if !m.isEmpty && m.allSatisfy({ !$0.duree.isEmpty }) {
        phrases.append("Durée : " + minutes(total))
        if let w = trouve(propre(info["length"] ?? "", .titre), "\\d{1,3}:\\d{2}").first?[0], secondes(w) != total {
            r.aVerifier.append("durée : la somme des morceaux fait \(minutes(total)), Wikipedia indique \(w)")
        }
    } else if !m.isEmpty { r.aVerifier.append("durée de certains morceaux absente") }
    // place du bloc des dates : sous Production s'il tient dans la colonne (une trentaine de lignes), sinon en entier en haut du rabat
    func nbLignes(_ s: String) -> Double { s.components(separatedBy: "\n").reduce(0) { $0 + Double((($1.count - 1) / 46) + 1) } }
    let bloc = phrases.joined(separator: "\n")
    let lignes = r.inside.reduce(0.0) { $0 + nbLignes($1.values.first!) + ($1["h"] != nil ? 0.8 : 0) } + 1.5
    if !bloc.isEmpty { r.inside.append([lignes + nbLignes(bloc) > 29 && lignes <= 36 ? "pb" : "p": bloc]) }
    return r
}

// ---- mode essai : preparer --couleurs image […]
let args = CommandLine.arguments
if args.count >= 3 && args[1] == "--couleurs" {
    for chemin in args.dropFirst(2) {
        if let c = couleursAuto(chemin) {
            print("\(chemin)\tbg=\(c.bg)\tfg=\(c.fg)\taccent=\(c.accent)\tinsideInk=\(c.insideInk ?? "-")")
        } else { print("\(chemin)\tILLISIBLE") }
    }
    exit(0)
}

// ---- mode essai : preparer --rediger pages.json  ([{artiste, wiki, label, catalog, vinyle}] → textes rédigés, sans réseau)
if args.count == 3 && args[1] == "--rediger" {
    let l = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: args[2])))) as? [[String: Any]] ?? []
    let r: [[String: Any]] = l.map { a in
        let t = redige(artiste: a["artiste"] as? String ?? "", wiki: a["wiki"] as? String ?? "", label: a["label"] as? String ?? "",
                       catalog: a["catalog"] as? String, vinyle: a["vinyle"] as? [Int] ?? [])
        return ["flap": t.flap, "inside": t.inside, "aVerifier": t.aVerifier, "annee": t.annee ?? ""]
    }
    print(String(decoding: try! JSONSerialization.data(withJSONObject: r, options: [.prettyPrinted, .withoutEscapingSlashes]), as: UTF8.self))
    exit(0)
}

// ============================================================ téléchargements
if args.count < 4 || (args.count - 2) % 2 != 0 {
    print("usage : preparer DOSSIER \"Artiste\" \"Titre\" [\"Artiste\" \"Titre\" …]")
    print("exemple : preparer ma-serie \"John Coltrane\" \"Blue Train\" \"Miles Davis\" \"'Round About Midnight\"")
    exit(1)
}
let dossier = URL(fileURLWithPath: args[1])
struct Demande { let artiste, titre: String; let annee: String? }   // année : « Coltrane (1962) »
// Guillemets ou apostrophes autour du nom ou du titre entier : retirés (essai du 2026-12-18 : un petit modèle a écrit
// "'The Sidewinder'" en imitant 'Round About Midnight, et les apostrophes arrivaient sur la jaquette).
// L'apostrophe qui fait partie du titre reste : 'Round About Midnight ne finit pas par une apostrophe.
func sansGuillemets(_ s: String) -> String {
    var t = s.trimmingCharacters(in: .whitespaces)
    let paires: [(Character, Character)] = [("'", "'"), ("\u{2018}", "\u{2019}"), ("\u{2019}", "\u{2019}"), ("\"", "\""),
                                            ("\u{201C}", "\u{201D}"), ("\u{00AB}", "\u{00BB}")]
    var encore = true
    while encore && t.count > 2 {
        encore = false
        for (a, b) in paires where t.first == a && t.last == b {
            t = String(t.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces); encore = true; break
        }
    }
    return t
}
var demandes: [Demande] = []
var i0 = 2
while i0 + 1 < args.count {
    let brut = sansGuillemets(args[i0 + 1]), an = trouve(brut, "^(.+?)\\s*\\(((?:19|20)\\d\\d)\\)$").first
    demandes.append(Demande(artiste: sansGuillemets(args[i0]), titre: sansGuillemets(an?[1] ?? brut), annee: an?[2]))
    i0 += 2
}

let baseTmp: URL = {
    if let t = ProcessInfo.processInfo.environment["TMPDIR"], !t.isEmpty { return URL(fileURLWithPath: t) }
    return FileManager.default.temporaryDirectory
}()
let tmp = baseTmp.appendingPathComponent("preparer-\(UUID().uuidString)")
do { try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true) }
catch { print("ERREUR : impossible de créer un dossier de travail dans \(baseTmp.path)"); exit(1) }
func fin(_ code: Int32) -> Never { try? FileManager.default.removeItem(at: tmp); exit(code) }

func curlUneFois(_ url: String, json: Bool) -> (Int, Data?) {
    let f = tmp.appendingPathComponent(UUID().uuidString)
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
    var a = ["-sS", "-L", "--connect-timeout", "20", "--max-time", "180", "-A", UA, "-o", f.path, "-w", "%{http_code}"]
    if json { a += ["-H", "Accept: application/json"] }
    a.append(url)
    p.arguments = a
    let sortieStd = Pipe()
    p.standardOutput = sortieStd
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return (0, nil) }
    let out = sortieStd.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    let code = Int(String(decoding: out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    return (code, try? Data(contentsOf: f))
}
// Réessaie si le serveur est saturé (MusicBrainz : 503 au-delà d'une demande par seconde), coupé ou illisible.
func telecharge(_ url: String, json: Bool) -> (Int, Data?) {
    var dernier = 0
    for essai in 0..<8 {
        if essai > 0 { Thread.sleep(forTimeInterval: Double(2 * essai)) }
        let (c, d) = curlUneFois(url, json: json)
        dernier = c
        if c == 200 {
            if json, (d.flatMap { try? JSONSerialization.jsonObject(with: $0) }) == nil { continue }
            return (c, d)
        }
        if c == 404 { return (c, nil) }
        if c == 0 || c == 429 || c >= 500 { continue }
        return (c, d)
    }
    return (dernier, nil)
}
func litJSON(_ url: String) -> [String: Any]? {
    let (_, d) = telecharge(url, json: true)
    return d.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
}
var derniereDemandeMB = Date.distantPast
func litMB(_ url: String) -> [String: Any]? {   // MusicBrainz : une demande par seconde au plus
    let attente = 1.1 - Date().timeIntervalSince(derniereDemandeMB)
    if attente > 0 { Thread.sleep(forTimeInterval: attente) }
    defer { derniereDemandeMB = Date() }
    return litJSON(url)
}
func encode(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s }
func norm(_ s: String) -> String {
    String(s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
}
func lucene(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
func cle(_ date: String) -> String { date.isEmpty ? "9999" : date }
// tri des éditions : par année, puis la date la plus précise d'abord (« 1957-03-18 » avant « 1957 »)
func cleTri(_ date: String) -> String {
    let c = cle(date)
    return String(c.prefix(4)) + String(3 - c.split(separator: "-").count) + c
}

// ============================================================ 1. MusicBrainz : les albums (une seule recherche)
struct Groupe { let id, titre, type, date, artistes: String; let secondaires: [String]; var homonymes: [String] = [] }
func groupes(_ o: [String: Any]?) -> [Groupe] {
    (o?["release-groups"] as? [[String: Any]] ?? []).map { g in
        let ac = (g["artist-credit"] as? [[String: Any]] ?? []).map { ($0["name"] as? String ?? "") + " " + ((($0["artist"] as? [String: Any])?["name"] as? String) ?? "") }.joined(separator: " ")
        return Groupe(id: g["id"] as? String ?? "", titre: g["title"] as? String ?? "", type: g["primary-type"] as? String ?? "",
                      date: g["first-release-date"] as? String ?? "", artistes: ac, secondaires: g["secondary-types"] as? [String] ?? [])
    }
}
func choisitGroupe(_ d: Demande, _ gs: [Groupe]) -> Groupe? {
    let nt = norm(d.titre), na = norm(d.artiste)
    let memeArtiste = gs.filter { norm($0.artistes).contains(na) || na.contains(norm($0.artistes)) }
    // titre exact, album, première sortie la plus ancienne (écarte les compilations plus récentes au même titre)
    for filtre in [{ (g: Groupe) in norm(g.titre) == nt && g.type == "Album" },
                   { (g: Groupe) in norm(g.titre) == nt },
                   { (g: Groupe) in norm(g.titre).contains(nt) && g.type == "Album" }] {
        let r = memeArtiste.filter(filtre).sorted { cle($0.date) < cle($1.date) }
        if let a = d.annee, let g = r.first(where: { $0.date.hasPrefix(a) }) { return g }
        if d.annee == nil, var premier = r.first {
            premier.homonymes = r.dropFirst().filter { $0.secondaires.isEmpty && norm($0.titre) == nt && $0.type == "Album" && !$0.date.isEmpty }.map { String($0.date.prefix(4)) }
            return premier
        }
    }
    return nil
}
func urlGroupes(_ ds: [Demande]) -> String {
    let q = ds.map { "(releasegroup:\"\(lucene($0.titre))\" AND artist:\"\(lucene($0.artiste))\")" }.joined(separator: " OR ")
    return "https://musicbrainz.org/ws/2/release-group/?query=\(encode(q))&fmt=json&limit=100"
}
print("Recherche des \(demandes.count) album(s) dans MusicBrainz…")
let tousGroupes = groupes(litMB(urlGroupes(demandes)))
var groupeDe: [Int: Groupe] = [:]
for (k, d) in demandes.enumerated() {
    if let g = choisitGroupe(d, tousGroupes) { groupeDe[k] = g; continue }
    if let g = choisitGroupe(d, groupes(litMB(urlGroupes([d])))) { groupeDe[k] = g }   // recherche seule si besoin
}

// ============================================================ 2. éditions, pochette, label, numéro
struct Edition { let id, date: String; let labels: [String]; let catnos: [String]; let face: Bool; let vinyle: Bool; let pays: String }
func editions(_ rg: String) -> [Edition] {
    var toutes: [Edition] = [], offset = 0, total = 1
    while offset < total && offset < 500 {
        guard let o = litMB("https://musicbrainz.org/ws/2/release?release-group=\(rg)&inc=labels+media&fmt=json&limit=100&offset=\(offset)") else { break }
        total = o["release-count"] as? Int ?? 0
        let rel = o["releases"] as? [[String: Any]] ?? []
        if rel.isEmpty { break }
        for r in rel {
            let li = r["label-info"] as? [[String: Any]] ?? []
            toutes.append(Edition(id: r["id"] as? String ?? "", date: r["date"] as? String ?? "",
                                  labels: li.compactMap { ($0["label"] as? [String: Any])?["name"] as? String },
                                  catnos: li.compactMap { $0["catalog-number"] as? String },
                                  face: ((r["cover-art-archive"] as? [String: Any])?["front"] as? Bool) ?? false,
                                  vinyle: (r["media"] as? [[String: Any]] ?? []).contains { ($0["format"] as? String ?? "").contains("Vinyl") },
                                  pays: r["country"] as? String ?? ""))
        }
        offset += rel.count
    }
    return toutes.sorted { cleTri($0.date) < cleTri($1.date) }
}
func dimensions(_ d: Data) -> (Int, Int)? {
    guard let src = CGImageSourceCreateWithData(d as CFData, nil),
          let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
          let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else { return nil }
    return (w, h)
}
func image(_ e: Edition) -> (Data, Int, Int)? {   // version 1200 px (largement assez pour 64 mm), sinon l'originale
    for suffixe in ["front-1200", "front"] {
        let (c, d) = telecharge("https://coverartarchive.org/release/\(e.id)/\(suffixe)", json: false)
        if c == 200, let d = d, let (w, h) = dimensions(d) { return (d, w, h) }
    }
    return nil
}
func enJPEG(_ d: Data) -> Data {
    if d.starts(with: [0xFF, 0xD8]) { return d }
    guard let src = CGImageSourceCreateWithData(d as CFData, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return d }
    let m = NSMutableData()
    guard let dst = CGImageDestinationCreateWithData(m as CFMutableData, "public.jpeg" as CFString, 1, nil) else { return d }
    CGImageDestinationAddImage(dst, img, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
    return CGImageDestinationFinalize(dst) ? m as Data : d
}
func nomFichier(_ titre: String, _ pris: Set<String>) -> String {
    var s = titre.folding(options: [.diacriticInsensitive], locale: nil).lowercased()
    s = String(s.map { $0.isLetter || $0.isNumber ? $0 : "-" })
    while s.contains("--") { s = s.replacingOccurrences(of: "--", with: "-") }
    s = s.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    if s.isEmpty { s = "pochette" }
    var nom = s, k = 2
    while pris.contains(nom) { nom = "\(s)-\(k)"; k += 1 }
    return nom
}

// logos de tranche connus (SKILL/ressources/logos) : réglages validés
func logoDuLabel(_ label: String) -> String? {
    let l = norm(label)
    if l.contains("bluenote") { return "\"spineMark\": \"blue-note.png\", \"markScale\": 0.93" }
    if l.contains("atlantic") { return "\"spineMark\": \"atlantic-fan.png\", \"markTurn\": true, \"markScale\": 0.93" }
    if l.contains("columbia") { return "\"spineMark\": \"columbia-line.png\", \"markScale\": 0.93" }
    if l.contains("prestige") { return "\"spineMark\": \"prestige.png\", \"markTurn\": true" }
    if l.contains("riverside") { return "\"spineMark\": \"riverside.png\"" }
    return nil
}

// ============================================================ 4. Wikipedia : la page de l'album
func wikipedia(_ d: Demande, annee: String?) -> (page: String, texte: String)? {
    func contenu(_ p: [String: Any]) -> String {
        (((p["revisions"] as? [[String: Any]])?.first?["slots"] as? [String: Any])?["main"] as? [String: Any])?["content"] as? String ?? ""
    }
    let nt = norm(d.titre), na = norm(d.artiste)
    func bonne(_ p: [String: Any]) -> Bool { contient(contenu(p), "\\{\\{\\s*infobox album") && norm(p["title"] as? String ?? "").hasPrefix(nt) }
    // à titre égal, la page dont l'infobox cite l'année de sortie attendue
    func choisit(_ l: [[String: Any]]) -> (String, String)? {
        let b = l.filter(bonne)
        let p = b.first { p in annee.map { a in trouve(contenu(p), "\\|\\s*released\\s*=.*").first.map { $0[0].contains(a) } ?? false } ?? false } ?? b.first
        return p.map { ($0["title"] as? String ?? "?", contenu($0)) }
    }
    let base = "https://en.wikipedia.org/w/api.php?action=query&format=json&formatversion=2&prop=revisions&rvprop=content&rvslots=main"
    func pages(_ suite: String) -> [[String: Any]] {
        ((litJSON(base + suite)?["query"] as? [String: Any])?["pages"] as? [[String: Any]] ?? []).sorted { ($0["index"] as? Int ?? 99) < ($1["index"] as? Int ?? 99) }
    }
    _ = na
    let titres = ["\(d.titre) (\(d.artiste) album)"] + (annee.map { ["\(d.titre) (\($0) album)"] } ?? []) + ["\(d.titre) (album)", d.titre]
    return choisit(pages("&redirects=1&titles=" + encode(titres.joined(separator: "|"))))
        ?? choisit(pages("&generator=search&gsrlimit=5&gsrsearch=" + encode("\(d.titre) \(d.artiste) \(annee ?? "") album")))
}
// Faces du vinyle d'origine d'après MusicBrainz (« A1, A2, B1… ») : seulement si Wikipedia ne les donne pas.
func facesDuVinyle(_ eds: [Edition]) -> [Int] {
    for e in eds.filter({ $0.vinyle }).prefix(3) {
        let media = litMB("https://musicbrainz.org/ws/2/release/\(e.id)?inc=recordings&fmt=json")?["media"] as? [[String: Any]] ?? []
        let n = media.flatMap { $0["tracks"] as? [[String: Any]] ?? [] }.compactMap { $0["number"] as? String }
        if !n.isEmpty, n.allSatisfy({ contient($0, "^[AB]\\d*$") }) { return n.map { $0.uppercased().hasPrefix("A") ? 0 : 1 } }
    }
    return []
}

// ============================================================ boucle sur les albums : écrit le fichier JSON complet
func q(_ s: String) -> String {
    let d = try! JSONSerialization.data(withJSONObject: [s], options: [.withoutEscapingSlashes])
    return String(String(decoding: d, as: UTF8.self).dropFirst().dropLast())
}
try? FileManager.default.createDirectory(at: dossier.appendingPathComponent("pochettes"), withIntermediateDirectories: true)
var pris = Set<String>(), manques: [String] = [], albumsJSON: [String] = [], aDire: [String] = [], aVerifier: [String] = []
for (k, d) in demandes.enumerated() {
    var verif: [String] = [], lignes: [String] = []
    var impulse = false, catalog: String? = nil, logo: String? = nil, cheminImage: String? = nil, label = "", eds: [Edition] = [], annee: String? = d.annee, resume = ""
    if let g = groupeDe[k] {
        if annee == nil, !g.date.isEmpty { annee = String(g.date.prefix(4)) }
        if !g.homonymes.isEmpty { verif.append("autre album du même titre : \(g.homonymes.joined(separator: ", ")) (choisi : \(g.date.prefix(4))) ; pour l'autre, écrire l'année après le titre, par exemple \"\(d.titre) (\(g.homonymes[0]))\"") }
        eds = editions(g.id)
        if let premiere = eds.first {
            var memeAnnee = eds.filter { String(cle($0.date).prefix(4)) == String(cle(premiere.date).prefix(4)) }
            if memeAnnee.contains(where: { $0.vinyle }) { memeAnnee.removeAll { !$0.vinyle } }   // le numéro du vinyle, pas celui de la bande
            let labels = memeAnnee.flatMap { $0.labels }
            impulse = labels.contains { norm($0).contains("impulse") }
            let catnos = memeAnnee.flatMap { $0.catnos }.filter { !$0.isEmpty && $0 != "[none]" }
            if impulse, let s = catnos.first(where: { contient($0, "^AS[- ]?\\d") }) ?? catnos.first(where: { contient($0, "^A[- ]?\\d") }) {
                catalog = "AS-" + trouve(s, "\\d+")[0][0]   // Impulse! : toujours le numéro stéréo
                if !contient(s, "^AS") { verif.append("numéro stéréo \(catalog!), déduit du numéro mono \(s)") }
            } else if !impulse { catalog = catnos.first; logo = labels.lazy.compactMap(logoDuLabel).first }
            label = labels.first ?? ""
            if catalog == nil { verif.append("numéro du vinyle d'origine non trouvé") }
            if !impulse && logo == nil { verif.append("pas de logo de tranche pour le label \(label.isEmpty ? "(inconnu)" : label)") }
        }
        let avecImage = eds.filter { $0.face }
        if let p = avecImage.first {
            let an = String(cle(p.date).prefix(4))
            var meilleure: (Data, Int, Int, Edition)? = nil
            for e in avecImage where String(cle(e.date).prefix(4)) == an {
                if let (data, w, h) = image(e), meilleure == nil || w * h > meilleure!.1 * meilleure!.2 { meilleure = (data, w, h, e) }
            }
            if meilleure == nil { for e in avecImage { if let (data, w, h) = image(e) { meilleure = (data, w, h, e); break } } }
            if let (data, w, h, e) = meilleure {
                let nom = nomFichier(d.titre, pris); pris.insert(nom)
                let rel = "pochettes/\(nom).jpg"
                do {
                    try enJPEG(data).write(to: dossier.appendingPathComponent(rel)); cheminImage = rel
                    resume = "pochette \(w) × \(h) px"
                    if String(cle(e.date).prefix(4)) != String(cle(eds[0].date).prefix(4)) { verif.append("pochette : prise sur l'édition \(e.date.isEmpty ? "sans date" : e.date), celle d'origine n'a pas d'image") }
                    if min(w, h) < 1000 { verif.append("pochette : petite image (\(w) × \(h) px), moins nette à l'impression") }
                } catch { verif.append("pochette : impossible d'écrire \(rel)") }
            }
        }
    } else { manques.append("album \(k + 1) introuvable dans MusicBrainz (vérifier l'artiste et le titre)") }
    if cheminImage == nil { manques.append("pochette de l'album \(k + 1)") }

    var t = Texte()
    if let w = wikipedia(d, annee: annee) {
        t = redige(artiste: d.artiste, wiki: w.texte, label: label, catalog: catalog, vinyle: [])
        if t.sansFaces {
            let v = facesDuVinyle(eds)
            if !v.isEmpty { t = redige(artiste: d.artiste, wiki: w.texte, label: label, catalog: catalog, vinyle: v) }
        }
        if let a = t.annee { annee = a }
        verif += t.aVerifier
        resume = "page « \(w.page) », \(t.nbMorceaux) morceaux" + (resume.isEmpty ? "" : ", " + resume)
    } else { manques.append("page Wikipedia de l'album \(k + 1)"); t.flap = ["Face A — À COMPLÉTER", "Face B — À COMPLÉTER"] }

    lignes.append("\"artist\": \(q(d.artiste)), \"title\": \(q(d.titre)), \"year\": \(q(annee ?? "À COMPLÉTER")), \"impulse\": \(impulse),")
    lignes.append("\"image\": \(q(cheminImage ?? "À COMPLÉTER")),")
    if !impulse, let chemin = cheminImage, let c = couleursAuto(dossier.appendingPathComponent(chemin).path) {
        lignes.append("\"bg\": \(q(c.bg)), \"fg\": \(q(c.fg)), \"accent\": \(q(c.accent)), \"titleColor\": \(q(c.accent)),"
                      + (c.insideInk.map { " \"insideInk\": \(q($0))," } ?? ""))
    }
    lignes.append("\"spine\": \(q(d.artiste.uppercased() + "   ·   " + d.titre.uppercased())),")
    if let l = logo { lignes.append(l + ",") }
    if let c = catalog { lignes.append("\"catalog\": \(q(c)),") }
    if !verif.isEmpty { lignes.append("\"note\": \(q("À VÉRIFIER : " + verif.joined(separator: " | "))),") }
    lignes.append("\"flap\": [" + t.flap.map(q).joined(separator: ",\n            ") + "],")
    lignes.append("\"inside\": [\n" + t.inside.map { b in "     {\(q(b.keys.first!)): \(q(b.values.first!))}" }.joined(separator: ",\n") + "\n   ]")
    albumsJSON.append("  {" + lignes.joined(separator: "\n   ") + "}")
    print("ALBUM \(k + 1) : \(d.artiste) — \(d.titre) (\(annee ?? "?"), \(t.label.isEmpty ? label : t.label)\(catalog.map { " \($0)" } ?? "")) : \(resume.isEmpty ? "rien trouvé" : resume)")
    // les points à vérifier ne sont affichés ici que si la préparation échoue : sinon, le compte rendu de jcard.sh les donne
    // (essai du 2026-12-18 : affichés ici, ils faisaient croire au petit modèle que c'était déjà le compte rendu)
    for v in verif { aVerifier.append("   À VÉRIFIER (\(d.titre)) : \(v)") }
}
let nomSerie = dossier.standardizedFileURL.lastPathComponent
let fichier = dossier.appendingPathComponent(nomSerie + ".json")
if FileManager.default.fileExists(atPath: fichier.path) {   // ne jamais écraser un fichier déjà corrigé
    let garde = dossier.appendingPathComponent(nomSerie + "-ancien-\(Int(Date().timeIntervalSince1970)).json")
    try? FileManager.default.moveItem(at: fichier, to: garde)
    print("L'ancien \(nomSerie).json est gardé sous le nom \(garde.lastPathComponent).")
}
let json = "{\n \"serie\": \(q(nomSerie)),\n \"albums\": [\n" + albumsJSON.joined(separator: ",\n") + "\n ]\n}\n"
do { try Data(json.utf8).write(to: fichier) } catch { print("ERREUR : impossible d'écrire \(fichier.path)"); fin(1) }
print("")
if demandes.count != 4 { print("ATTENTION : \(demandes.count) album(s) ; il en faut exactement 4 par feuille.") }
let skill = URL(fileURLWithPath: args[0]).standardizedFileURL.deletingLastPathComponent().deletingLastPathComponent().path
if manques.isEmpty {
    print("PRÊT : \(fichier.path) est écrit en entier. Ne pas le modifier.")
    print("Ce n'est pas fini. Ne rien écrire à l'utilisateur maintenant : lance toi-même, tout de suite, l'étape 2 (les points à vérifier seront dans son compte rendu) :")
    print("zsh \"\(skill)/jcard.sh\" \"\(fichier.path)\"")
    fin(0)
}
for v in aVerifier { print(v) }
print("INCOMPLET : il manque \(manques.joined(separator: " ; ")). Le dire à l'utilisateur et s'arrêter là : ne rien inventer.")
fin(1)
