// pochette.swift — cherche la pochette d'un album dans plusieurs sources et laisse l'utilisateur choisir.
// Sources : Wikipedia / Wikimedia Commons, iTunes, Deezer, Cover Art Archive (décision du 2026-12-22).
//
// 1. pochette chercher "ARTISTE" "TITRE" "NUMÉRO DU VINYLE" ma-serie/pochettes/blue-train
//      → ma-serie/pochettes/blue-train-choix.png   planche numérotée, à montrer à l'utilisateur
//      → ma-serie/pochettes/blue-train-choix/      les images (1.jpg, 2.jpg…)
//      Numéro inconnu : écrire "".
// 2. pochette choisir ma-serie/pochettes/blue-train 3
//      → ma-serie/pochettes/blue-train.jpg         l'image n° 3, sans modification
//
// Rien à installer : les téléchargements passent par /usr/bin/curl, fourni avec macOS.
import AppKit
import ImageIO

setvbuf(stdout, nil, _IOLBF, 0)
let UA = "jcard-cassette/1.0"   // nom de client générique, aucune donnée personnelle
let fm = FileManager.default
let args = Array(CommandLine.arguments.dropFirst())

func usage() -> Never {
    print("usage : pochette chercher \"ARTISTE\" \"TITRE\" \"NUMÉRO DU VINYLE\" dossier/nom")
    print("        pochette choisir dossier/nom NUMÉRO")
    print("exemple : pochette chercher \"John Coltrane\" \"Blue Train\" \"BLP 1577\" ma-serie/pochettes/blue-train")
    print("          pochette choisir ma-serie/pochettes/blue-train 3")
    exit(1)
}
// « blue-train.jpg » est accepté comme « blue-train »
func base(_ s: String) -> String {
    for e in [".jpg", ".jpeg", ".png"] where s.lowercased().hasSuffix(e) { return String(s.dropLast(e.count)) }
    return s
}

// ---------- choisir ----------
if args.first == "choisir" {
    guard args.count == 3, let n = Int(args[2]) else { usage() }
    let b = base(args[1]), src = "\(b)-choix/\(n).jpg"
    guard let d = fm.contents(atPath: src) else {
        print("ERREUR : pas d'image n° \(n) (\(src) absent). Regarder les numéros de \(b)-choix.png."); exit(1)
    }
    do { try d.write(to: URL(fileURLWithPath: b + ".jpg")) } catch {
        print("ERREUR : impossible d'écrire \(b).jpg (\(error.localizedDescription))"); exit(1)
    }
    print("ENREGISTRÉE : \(b).jpg (image n° \(n))")
    exit(0)
}
guard args.first == "chercher", args.count == 5 else { usage() }
let artiste = args[1], titre = args[2], catno = args[3].trimmingCharacters(in: .whitespaces), sortie = base(args[4])

// ---------- téléchargement ----------
let tmpBase = ProcessInfo.processInfo.environment["TMPDIR"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) } ?? fm.temporaryDirectory
let tmp = tmpBase.appendingPathComponent("pochette-\(UUID().uuidString)")
do { try fm.createDirectory(at: tmp, withIntermediateDirectories: true) } catch {
    print("ERREUR : impossible de créer un dossier de travail dans \(tmpBase.path)"); exit(1)
}
func fin(_ c: Int32) -> Never { try? fm.removeItem(at: tmp); exit(c) }

func curl(_ url: String) -> (Int, Data?) {
    let f = tmp.appendingPathComponent(UUID().uuidString)
    let p = Process(), o = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
    p.arguments = ["-sS", "-L", "--connect-timeout", "15", "--max-time", "30", "-A", UA, "-o", f.path, "-w", "%{http_code}", url]
    p.standardOutput = o; p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return (0, nil) }
    let s = String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    p.waitUntilExit()
    defer { try? fm.removeItem(at: f) }
    return (Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, try? Data(contentsOf: f))
}
// Réessaie quand le serveur est saturé (MusicBrainz répond souvent 503), mais jamais après « limite » :
// une source muette ne doit pas empêcher la planche de sortir.
var cache: [String: Data] = [:]
func prend(_ url: String, essais: Int = 3, limite: Date = .distantFuture) -> Data? {
    if let d = cache[url] { return d }
    for i in 0..<essais {
        if i > 0 { Thread.sleep(forTimeInterval: 2) }
        if Date() > limite { return nil }
        let (c, d) = curl(url)
        if c == 200 { return d }
        if c != 0 && c != 429 && c < 500 { return nil }
    }
    return nil
}
// Télécharge plusieurs images en même temps ; ajoute() les retrouve ensuite dans le cache.
func precharge(_ urls: [String]) {
    let verrou = NSLock()
    var recu: [String: Data] = [:]
    DispatchQueue.concurrentPerform(iterations: urls.count) { i in
        if let d = prend(urls[i]) { verrou.lock(); recu[urls[i]] = d; verrou.unlock() }
    }
    cache.merge(recu) { $1 }
}
var limiteMB = Date.distantFuture
var muettes: [String] = []   // sources qui n'ont pas répondu
func json(_ hote: String, _ q: [String: String], _ source: String) -> [String: Any]? {
    var c = URLComponents(string: hote)!
    c.queryItems = q.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
    let u = c.url!.absoluteString.replacingOccurrences(of: "+", with: "%2B")
    guard let d = (source == "Cover Art Archive" ? prend(u, essais: 20, limite: limiteMB) : prend(u)), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else {
        if !muettes.contains(source) { muettes.append(source) }
        return nil
    }
    return o
}

// ---------- comparaison des noms ----------
func norm(_ s: String) -> String {
    let t = s.replacingOccurrences(of: "&", with: " and ").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    return String(String.UnicodeScalarView(t.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }))
}
let nTitre = norm(titre), nArtiste = norm(artiste)
func memeTitre(_ s: String) -> Bool { let n = norm(s); return !nTitre.isEmpty && n.contains(nTitre) }
func memeArtiste(_ s: String) -> Bool { let n = norm(s); return !n.isEmpty && (n.contains(nArtiste) || nArtiste.contains(n)) }
// titre exact d'abord, puis le plus court (moins d'ajouts du genre « Deluxe Edition »)
func proches<T>(_ l: [T], _ nom: (T) -> String) -> [T] {
    l.enumerated().sorted { a, b in
        let x = norm(nom(a.element)).count, y = norm(nom(b.element)).count
        return x != y ? x < y : a.offset < b.offset
    }.map { $0.element }
}

struct Image { var source, detail: String; var data: Data; var w, h: Int; var vignette: [UInt8] }
var images: [Image] = []

func vignette(_ i: CGImage) -> [UInt8] {
    var px = [UInt8](repeating: 0, count: 32 * 32 * 4)
    px.withUnsafeMutableBytes { b in
        let c = CGContext(data: b.baseAddress, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        c?.interpolationQuality = .high
        c?.draw(i, in: CGRect(x: 0, y: 0, width: 32, height: 32))
    }
    return px
}
func ecart(_ a: [UInt8], _ b: [UInt8]) -> Double {
    var s = 0
    for i in 0..<a.count where i % 4 != 3 { s += abs(Int(a[i]) - Int(b[i])) }
    return Double(s) / Double(32 * 32 * 3)
}
@discardableResult
func ajoute(_ url: String, _ source: String, _ detail: String) -> Bool {
    guard var d = prend(url, essais: 1), let s = CGImageSourceCreateWithData(d as CFData, nil),
          let i = CGImageSourceCreateImageAtIndex(s, 0, nil), i.width >= 200, i.height >= 200 else { return false }
    if !d.starts(with: [0xFF, 0xD8]) {   // PNG, WebP… → JPEG de haute qualité
        let m = NSMutableData()
        guard let o = CGImageDestinationCreateWithData(m, "public.jpeg" as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(o, i, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
        guard CGImageDestinationFinalize(o) else { return false }
        d = m as Data
    }
    let v = vignette(i)
    let n = Image(source: source, detail: detail, data: d, w: i.width, h: i.height, vignette: v)
    // Même image déjà trouvée ailleurs : une seule case, avec la plus grande des deux.
    if let k = images.firstIndex(where: { ecart($0.vignette, v) < 4 && abs(Double($0.w) / Double($0.h) - Double(n.w) / Double(n.h)) < 0.01 }) {
        if min(n.w, n.h) > min(images[k].w, images[k].h) { images[k] = n }
        return true
    }
    images.append(n)
    return true
}

// ---------- 1. Wikipedia et Wikimedia Commons ----------
print("Wikipedia et Wikimedia Commons…")
if let o = json("https://en.wikipedia.org/w/api.php", ["action": "query", "format": "json", "generator": "search",
        "gsrsearch": "\(titre) \(artiste) album", "gsrlimit": "5", "prop": "pageimages", "piprop": "original", "pilicense": "any"], "Wikipedia"),
   let pages = (o["query"] as? [String: Any])?["pages"] as? [String: [String: Any]] {
    let l = pages.values.filter { memeTitre(($0["title"] as? String ?? "")) && $0["original"] != nil }
        .sorted { ($0["index"] as? Int ?? 99) < ($1["index"] as? Int ?? 99) }
    if let p = l.first, let u = (p["original"] as? [String: Any])?["source"] as? String {
        ajoute(u, "Wikipedia", p["title"] as? String ?? "")
    }
}
if let o = json("https://commons.wikimedia.org/w/api.php", ["action": "query", "format": "json", "generator": "search",
        "gsrsearch": "\(titre) \(artiste) filetype:bitmap", "gsrnamespace": "6", "gsrlimit": "10",
        "prop": "imageinfo", "iiprop": "url|size"], "Wikimedia Commons"),
   let pages = (o["query"] as? [String: Any])?["pages"] as? [String: [String: Any]] {
    let l = pages.values.sorted { ($0["index"] as? Int ?? 99) < ($1["index"] as? Int ?? 99) }.filter { p in
        guard memeTitre(p["title"] as? String ?? ""), let i = (p["imageinfo"] as? [[String: Any]])?.first,
              let w = i["width"] as? Double, let h = i["height"] as? Double, h > 0 else { return false }
        return abs(w / h - 1) < 0.08   // à peu près carrée : une pochette, pas une photo ni une étiquette
    }
    for p in l.prefix(2) {
        if let u = (p["imageinfo"] as? [[String: Any]])?.first?["url"] as? String {
            ajoute(u, "Commons", (p["title"] as? String ?? "").replacingOccurrences(of: "File:", with: ""))
        }
    }
}

// ---------- 2. iTunes ----------
print("iTunes…")
if let o = json("https://itunes.apple.com/search", ["term": "\(artiste) \(titre)", "entity": "album", "limit": "25"], "iTunes") {
    let l = (o["results"] as? [[String: Any]] ?? []).filter {
        memeTitre($0["collectionName"] as? String ?? "") && memeArtiste($0["artistName"] as? String ?? "")
    }
    let choix = proches(l, { $0["collectionName"] as? String ?? "" }).prefix(4)
    func grande(_ a: [String: Any]) -> String? { (a["artworkUrl100"] as? String)?.replacingOccurrences(of: "100x100bb", with: "1400x1400bb") }
    precharge(choix.compactMap(grande))
    for a in choix {
        guard let u = grande(a) else { continue }
        ajoute(u, "iTunes", a["collectionName"] as? String ?? "")
    }
}

// ---------- 3. Deezer ----------
print("Deezer…")
if let o = json("https://api.deezer.com/search/album", ["q": "\(artiste) \(titre)", "limit": "25"], "Deezer") {
    let l = (o["data"] as? [[String: Any]] ?? []).filter {
        memeTitre($0["title"] as? String ?? "") && memeArtiste(($0["artist"] as? [String: Any])?["name"] as? String ?? "")
    }
    let choix = proches(l, { $0["title"] as? String ?? "" }).prefix(4)
    precharge(choix.compactMap { ($0["cover_xl"] as? String)?.replacingOccurrences(of: "1000x1000", with: "1400x1400") })
    for a in choix {
        guard let u = a["cover_xl"] as? String, !u.contains("/cover//") else { continue }
        let t = a["title"] as? String ?? ""
        if !ajoute(u.replacingOccurrences(of: "1000x1000", with: "1400x1400"), "Deezer", t) { ajoute(u, "Deezer", t) }
    }
}

// ---------- 4. Cover Art Archive (MusicBrainz) ----------
print("Cover Art Archive…")
limiteMB = Date().addingTimeInterval(35)
let mb = "https://musicbrainz.org/ws/2/release"
func groupes(_ requete: String) -> [String] {
    let r = (json(mb, ["query": requete, "fmt": "json", "limit": "50"], "Cover Art Archive")?["releases"] as? [[String: Any]] ?? [])
        .filter { memeTitre($0["title"] as? String ?? "") }
    // titre le plus proche, puis vrai album avant compilation, puis le plus ancien (piège : coffrets « Blue Train »)
    func compil(_ e: [String: Any]) -> Int {
        let g = e["release-group"] as? [String: Any]
        return (g?["primary-type"] as? String) == "Album" && (g?["secondary-types"] as? [String] ?? []).isEmpty ? 0 : 1
    }
    func quand(_ e: [String: Any]) -> String { let d = e["date"] as? String ?? ""; return d.isEmpty ? "9999" : d }
    func long(_ e: [String: Any]) -> Int { norm(e["title"] as? String ?? "").count }
    let tri = r.sorted { a, b in
        if long(a) != long(b) { return long(a) < long(b) }
        if compil(a) != compil(b) { return compil(a) < compil(b) }
        return quand(a) < quand(b)
    }
    var g: [String] = []
    for e in tri {
        if let i = (e["release-group"] as? [String: Any])?["id"] as? String, !g.contains(i) { g.append(i) }
    }
    return g
}
func lucene(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "\"", with: "") }
var g: [String] = catno.isEmpty ? [] : groupes("catno:\"\(lucene(catno))\"")
if g.isEmpty { Thread.sleep(forTimeInterval: 1.1); g = groupes("release:\"\(lucene(titre))\" AND artist:\"\(lucene(artiste))\"") }
if let groupe = g.first {
    Thread.sleep(forTimeInterval: 1.1)
    let r = json(mb, ["release-group": groupe, "inc": "labels", "fmt": "json", "limit": "100"], "Cover Art Archive")?["releases"] as? [[String: Any]] ?? []
    func numeros(_ e: [String: Any]) -> [String] { (e["label-info"] as? [[String: Any]] ?? []).compactMap { $0["catalog-number"] as? String } }
    func date(_ e: [String: Any]) -> String { let d = e["date"] as? String ?? ""; return d.isEmpty ? "9999" : d }
    func origine(_ e: [String: Any]) -> Bool { !catno.isEmpty && numeros(e).contains { norm($0) == norm(catno) } }
    let l = r.filter { (($0["cover-art-archive"] as? [String: Any])?["front"] as? Bool) == true }
        .sorted { origine($0) != origine($1) ? origine($0) : date($0) < date($1) }
    // front-1200 : 1200 px au plus, soit 476 points par pouce sur 64 mm ; les originaux sont très lents à venir
    func face(_ e: [String: Any]) -> String { "https://coverartarchive.org/release/\(e["id"] as? String ?? "")/front-1200" }
    precharge(l.prefix(5).map(face))
    for e in l.prefix(5) {
        let an = date(e) == "9999" ? "date ?" : String(date(e).prefix(4))
        ajoute(face(e), "Cover Art Archive", "\(an) \(numeros(e).first ?? "")")
    }
}

for s in muettes { print("ATTENTION : \(s) n'a pas répondu ; relancer plus tard peut donner d'autres images.") }
guard !images.isEmpty else {
    print("AUCUNE POCHETTE trouvée pour « \(artiste) — \(titre) » : vérifier l'orthographe, ou demander une image à l'utilisateur.")
    fin(1)
}

// ---------- enregistrer les images et la planche ----------
let dossier = sortie + "-choix"
do {
    try fm.createDirectory(atPath: dossier, withIntermediateDirectories: true)
    for f in try fm.contentsOfDirectory(atPath: dossier) where f.hasSuffix(".jpg") && Int(f.dropLast(4)) != nil {
        try fm.removeItem(atPath: dossier + "/" + f)   // images d'une recherche précédente
    }
    for (i, m) in images.enumerated() { try m.data.write(to: URL(fileURLWithPath: "\(dossier)/\(i + 1).jpg")) }
} catch { print("ERREUR : impossible d'écrire dans \(dossier) (\(error.localizedDescription))"); fin(1) }

let cote = 400, marge = 16, texte = 76, tete = 56
let cols = min(4, max(2, images.count)), rangs = (images.count + cols - 1) / cols
let L = cols * (cote + marge) + marge, H = tete + rangs * (cote + texte + marge) + marge
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: L, pixelsHigh: H, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGraphicsContext.current?.imageInterpolation = .high
NSColor(white: 0.82, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: L, height: H).fill()   // gris : les bords blancs se voient
let coupe = NSMutableParagraphStyle(); coupe.lineBreakMode = .byTruncatingTail
func ecrit(_ s: String, _ x: Int, _ y: Int, _ larg: Int, _ taille: CGFloat, gras: Bool = false) {
    let f = gras ? NSFont.boldSystemFont(ofSize: taille) : NSFont.systemFont(ofSize: taille)
    NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: NSColor.black, .paragraphStyle: coupe])
        .draw(in: NSRect(x: x, y: y, width: larg, height: Int(taille * 1.35)))
}
ecrit("\(artiste) — \(titre)", marge, H - 44, L - 2 * marge, 24, gras: true)
print("\nPochettes trouvées :")
for (i, m) in images.enumerated() {
    let x = marge + (i % cols) * (cote + marge), haut = H - tete - (i / cols) * (cote + texte + marge)
    let e = Double(cote) / Double(max(m.w, m.h)), w = Double(m.w) * e, h = Double(m.h) * e
    if let img = NSImage(data: m.data) {
        img.draw(in: NSRect(x: Double(x) + (Double(cote) - w) / 2, y: Double(haut) - h, width: w, height: h))
    }
    var n = "\(m.w) × \(m.h) px"
    if min(m.w, m.h) < 1000 { n += " — petite" }
    if abs(Double(m.w) / Double(m.h) - 1) > 0.02 { n += " — pas carrée" }
    ecrit("\(i + 1)", x, haut - cote - 50, 60, 36, gras: true)
    ecrit(m.source, x + 60, haut - cote - 24, cote - 60, 15, gras: true)
    ecrit(n, x + 60, haut - cote - 44, cote - 60, 15)
    ecrit(m.detail, x + 60, haut - cote - 64, cote - 60, 15)
    print("  \(i + 1). \(m.source) — \(m.detail) — \(n)")
}
do { try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: sortie + "-choix.png")) } catch {
    print("ERREUR : impossible d'écrire \(sortie)-choix.png"); fin(1)
}
print("\nPLANCHE : \(sortie)-choix.png")
print("Montrer cette planche à l'utilisateur et lui demander quel numéro il veut. Ensuite :")
print("  pochette choisir \"\(sortie)\" NUMÉRO")
fin(0)
