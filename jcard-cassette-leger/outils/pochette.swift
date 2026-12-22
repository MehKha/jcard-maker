// pochette.swift — télécharge la pochette d'un album depuis le Cover Art Archive (MusicBrainz).
// Seule source de pochette du skill (décision du 2026-12-16).
//
// Usage : pochette "NUMÉRO DU VINYLE D'ORIGINE" sortie.jpg [numéro dans la liste]
//   ex. : pochette "BLP 1577" ma-serie/pochettes/blue-train.jpg
//
// 1. Cherche dans MusicBrainz les éditions qui portent ce numéro de catalogue.
// 2. Garde celles qui ont une image de face au Cover Art Archive et les affiche, de la plus ancienne à la plus récente.
// 3. Prend la plus ancienne (à année égale : la plus grande image) et l'enregistre dans sortie.jpg.
//    Si aucune édition portant ce numéro n'a d'image : prend l'image qu'elle trouve sur les autres éditions du même album.
// 4. Avec un numéro de la liste en 3e argument : prend cette édition-là.
//
// Rien à installer : les téléchargements passent par /usr/bin/curl, fourni avec macOS.
import Foundation
import ImageIO

setvbuf(stdout, nil, _IOLBF, 0)

let UA = "jcard-cassette/1.0"   // nom de client générique, aucune donnée personnelle
let args = CommandLine.arguments
if args.count != 3 && args.count != 4 {
    print("usage : pochette \"NUMÉRO DU VINYLE D'ORIGINE\" sortie.jpg [numéro dans la liste]")
    print("exemple : pochette \"BLP 1577\" ma-serie/pochettes/blue-train.jpg")
    exit(1)
}
let catno = args[1].trimmingCharacters(in: .whitespaces)
let sortie = URL(fileURLWithPath: args[2])
var choix: Int? = nil
if args.count == 4 {
    guard let n = Int(args[3]), n >= 1 else {
        print("ERREUR : le dernier argument doit être un numéro de la liste (1, 2, 3…)"); exit(1)
    }
    choix = n
}

// Dossier de travail : celui de TMPDIR s'il est donné (comme construire.sh), sinon le dossier temporaire du Mac.
let baseTmp: URL = {
    if let t = ProcessInfo.processInfo.environment["TMPDIR"], !t.isEmpty { return URL(fileURLWithPath: t) }
    return FileManager.default.temporaryDirectory
}()
let tmp = baseTmp.appendingPathComponent("pochette-\(UUID().uuidString)")
do {
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
} catch {
    print("ERREUR : impossible de créer un dossier de travail dans \(baseTmp.path)"); exit(1)
}
func fin(_ code: Int32) -> Never {
    try? FileManager.default.removeItem(at: tmp)
    exit(code)
}

// Un téléchargement par curl, dans un fichier neuf.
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

// Réessaie si le serveur est saturé (MusicBrainz répond 503 au-delà d'une demande par seconde),
// si la connexion est coupée ou si la réponse est illisible : attentes de 2, 4, 6… secondes.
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

func litJSON(_ url: String) -> (Int, [String: Any]?) {
    let (c, d) = telecharge(url, json: true)
    guard c == 200, let d = d, let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return (c, nil) }
    return (c, o)
}

// « BLP 1577 », « BLP-1577 », « blp1577 » → « BLP1577 »
func norm(_ s: String) -> String {
    String(s.uppercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
}

struct Edition {
    let id, titre, date, pays, labels, format, groupe: String
    let catnos: [String]
}

func edition(_ r: [String: Any]) -> Edition {
    let li = r["label-info"] as? [[String: Any]] ?? []
    let catnos = li.compactMap { $0["catalog-number"] as? String }
    let labels = li.map { l -> String in
        let nom = (l["label"] as? [String: Any])?["name"] as? String ?? ""
        let c = l["catalog-number"] as? String ?? ""
        return [nom, c].filter { !$0.isEmpty }.joined(separator: " ")
    }.filter { !$0.isEmpty }.joined(separator: ", ")
    let fmt = (r["media"] as? [[String: Any]] ?? []).compactMap { $0["format"] as? String }.joined(separator: ", ")
    let groupe = (r["release-group"] as? [String: Any])?["id"] as? String ?? ""
    return Edition(id: r["id"] as? String ?? "", titre: r["title"] as? String ?? "", date: r["date"] as? String ?? "",
                   pays: r["country"] as? String ?? "", labels: labels, format: fmt, groupe: groupe, catnos: catnos)
}

func cle(_ e: Edition) -> String { e.date.isEmpty ? "9999" : e.date }

// ---- 1. Les éditions qui portent ce numéro (MusicBrainz) ----
var comp = URLComponents(string: "https://musicbrainz.org/ws/2/release/")!
comp.queryItems = [URLQueryItem(name: "query", value: "catno:\"\(catno)\""),
                   URLQueryItem(name: "fmt", value: "json"), URLQueryItem(name: "limit", value: "100")]
print("Recherche de « \(catno) » dans MusicBrainz…")
let (c1, r1) = litJSON(comp.url!.absoluteString)
guard let rep = r1 else {
    print("ERREUR : MusicBrainz ne répond pas (code \(c1)). Réessayer dans une minute."); fin(1)
}
let toutes = (rep["releases"] as? [[String: Any]] ?? []).map(edition)
if toutes.isEmpty {
    print("AUCUNE ÉDITION trouvée dans MusicBrainz pour « \(catno) » : vérifier le numéro du vinyle d'origine (ex. \"BLP 1577\").")
    fin(1)
}
var exactes = toutes.filter { $0.catnos.contains { norm($0) == norm(catno) } }
if exactes.isEmpty {
    print("ATTENTION : aucune édition ne porte exactement « \(catno) » ; éditions approchantes utilisées (vérifier le titre).")
    exactes = toutes
}
exactes.sort { cle($0) < cle($1) }
let titres = Array(Set(exactes.map { $0.titre }))
if Set(exactes.map { $0.groupe }).count > 1 {
    print("ATTENTION : ce numéro correspond à plusieurs albums (\(titres.joined(separator: " / "))) : vérifier le titre dans la liste.")
}

// ---- 2. Lesquelles ont une image de face (Cover Art Archive) ----
struct Candidat { let e: Edition; let image: String }
var sansReponse = 0
func faceCAA(_ e: Edition) -> String? {
    Thread.sleep(forTimeInterval: 0.3)
    let (c, o) = litJSON("https://coverartarchive.org/release/\(e.id)")
    if c != 200 && c != 404 { sansReponse += 1 }
    guard c == 200, let images = o?["images"] as? [[String: Any]] else { return nil }
    let face = images.first { ($0["front"] as? Bool) == true }
        ?? images.first { (($0["types"] as? [String]) ?? []).contains("Front") }
    guard var u = face?["image"] as? String else { return nil }
    if u.hasPrefix("http://") { u = "https://" + u.dropFirst(7) }
    return u
}

print("Recherche des images au Cover Art Archive…")
var vus = Set<String>()
var candidats: [Candidat] = []
for e in exactes.prefix(30) {
    vus.insert(e.id)
    if let u = faceCAA(e) { candidats.append(Candidat(e: e, image: u)) }
}
var autreEdition = false
if candidats.isEmpty {
    // Aucune édition portant ce numéro n'a d'image : on prend l'image qu'on trouve sur les autres éditions du même album.
    var groupes: [String] = []
    for e in exactes where !e.groupe.isEmpty && !groupes.contains(e.groupe) { groupes.append(e.groupe) }
    for g in groupes {
        Thread.sleep(forTimeInterval: 1.1)   // MusicBrainz : une demande par seconde au plus
        let (_, o) = litJSON("https://musicbrainz.org/ws/2/release?release-group=\(g)&inc=labels+media&fmt=json&limit=100")
        var autres = (o?["releases"] as? [[String: Any]] ?? []).map(edition).filter { !vus.contains($0.id) }
        autres.sort { cle($0) < cle($1) }
        for e in autres.prefix(30) {
            vus.insert(e.id)
            if let u = faceCAA(e) { candidats.append(Candidat(e: e, image: u)) }
        }
    }
    autreEdition = !candidats.isEmpty
}
if sansReponse > 0 {
    print("ATTENTION : le Cover Art Archive n'a pas répondu pour \(sansReponse) édition(s) : relancer plus tard peut en trouver d'autres.")
}
if candidats.isEmpty {
    print("AUCUNE POCHETTE au Cover Art Archive pour « \(catno) » (aucune édition de cet album n'a d'image de face).")
    fin(1)
}
candidats.sort { cle($0.e) < cle($1.e) }

print("\nÉditions qui ont une image de face (de la plus ancienne à la plus récente) :")
for (i, c) in candidats.enumerated() {
    let e = c.e
    print("  \(i + 1). \(e.date.isEmpty ? "date ?" : e.date)  \(e.pays.isEmpty ? "--" : e.pays)  \(e.titre) — "
          + "\(e.labels.isEmpty ? "label ?" : e.labels) — \(e.format.isEmpty ? "format ?" : e.format)")
}

// ---- 3. Choisir, télécharger, enregistrer ----
func image(_ c: Candidat) -> (data: Data, w: Int, h: Int)? {
    let (code, d) = telecharge(c.image, json: false)
    guard code == 200, let d = d, let src = CGImageSourceCreateWithData(d as CFData, nil),
          let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
          let w = p[kCGImagePropertyPixelWidth] as? Int, let h = p[kCGImagePropertyPixelHeight] as? Int else { return nil }
    return (d, w, h)
}

var retenu: (n: Int, data: Data, w: Int, h: Int)? = nil
if let n = choix {
    guard n <= candidats.count else {
        print("ERREUR : il n'y a que \(candidats.count) édition(s) dans la liste."); fin(1)
    }
    guard let r = image(candidats[n - 1]) else {
        print("ERREUR : impossible de télécharger l'image \(n). Réessayer dans une minute."); fin(1)
    }
    retenu = (n, r.data, r.w, r.h)
} else {
    // la plus ancienne ; à année égale, la plus grande image
    let annee = String(cle(candidats[0].e).prefix(4))
    for (i, c) in candidats.enumerated() where String(cle(c.e).prefix(4)) == annee {
        if let r = image(c), retenu == nil || r.w * r.h > retenu!.w * retenu!.h { retenu = (i + 1, r.data, r.w, r.h) }
    }
    if retenu == nil {   // images de l'année la plus ancienne introuvables : prendre la suivante qui se télécharge
        for (i, c) in candidats.enumerated() {
            if let r = image(c) { retenu = (i + 1, r.data, r.w, r.h); break }
        }
    }
}
guard let choisi = retenu else {
    print("ERREUR : aucune image n'a pu être téléchargée. Réessayer dans une minute."); fin(1)
}

// Enregistrer au format demandé par l'extension (.jpg ou .png), sans toucher aux pixels.
func reencode(_ data: Data, _ type: String) -> Data? {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    let m = NSMutableData()
    guard let dst = CGImageDestinationCreateWithData(m as CFMutableData, type as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(dst, img, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
    guard CGImageDestinationFinalize(dst) else { return nil }
    return m as Data
}
let ext = sortie.pathExtension.lowercased()
var aEcrire = choisi.data
if (ext == "jpg" || ext == "jpeg") && !choisi.data.starts(with: [0xFF, 0xD8]) {
    aEcrire = reencode(choisi.data, "public.jpeg") ?? choisi.data
} else if ext == "png" && !choisi.data.starts(with: [0x89, 0x50, 0x4E, 0x47]) {
    aEcrire = reencode(choisi.data, "public.png") ?? choisi.data
}
do {
    try FileManager.default.createDirectory(at: sortie.deletingLastPathComponent(), withIntermediateDirectories: true)
    try aEcrire.write(to: sortie)   // Data.write : FileManager.createFile échoue dans certains bacs à sable
} catch {
    print("ERREUR : impossible d'écrire \(sortie.path) (\(error.localizedDescription))"); fin(1)
}

let e = candidats[choisi.n - 1].e
print("\nCHOISIE : \(choisi.n). \(e.date.isEmpty ? "date ?" : e.date) \(e.pays) — \(e.labels)"
      + (choix == nil ? " (la plus ancienne ; à année égale, la plus grande image)" : ""))
if autreEdition {
    print("NOTE : l'édition « \(catno) » n'a pas d'image au Cover Art Archive ; image prise sur une autre édition du même album.")
}
print("Image : \(choisi.w) × \(choisi.h) px")
if choisi.w != choisi.h {
    print("NOTE : image pas carrée : le générateur la recadre au carré (réglages cropAnchor / cropX dans REFERENCE.md).")
}
if min(choisi.w, choisi.h) < 1000 {
    print("NOTE : image de moins de 1000 px : moins nette à l'impression. Le signaler à l'utilisateur.")
}
if candidats.count > 1 {
    print("Pour prendre une autre édition de la liste, seulement si l'utilisateur le demande : relancer avec son numéro à la fin,"
          + " par exemple : pochette \"\(catno)\" \(args[2]) 2")
}
print("ENREGISTRÉE : \(sortie.path)")
fin(0)
