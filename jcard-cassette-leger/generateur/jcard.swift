// jcard — générateur de jaquettes de cassettes (J-card) à partir d'un fichier JSON.
// Usage : jcard <serie.json> <sortie.pdf> <dossier « ressources » du skill>
// 4 jaquettes par feuille A4, recto verso (retournement bord long). Jaquette : rabat 21 + tranche 13 + face 64 = 98 × 102 mm.
// Construit le 2026-12-14 à partir des programmes validés des séries 1 à 7 (jaquettes-serie4.swift + .pb, cropX, noirEtBlanc).
// NE PAS MODIFIER LA MISE EN PAGE : tailles, marges, absence de débord et pochettes carrées sont des règles validées.

import AppKit
import CoreText

let mmPt: CGFloat = 72.0 / 25.4
func M(_ v: CGFloat) -> CGFloat { v * mmPt }

// Dimensions en mm
let cardW: CGFloat = 98, cardH: CGFloat = 102   // rabat allongé : 21 + 13 + 64
let flapW: CGFloat = 21, spineW: CGFloat = 13, frontW: CGFloat = 64
let pageW: CGFloat = 210, pageH: CGFloat = 297
let gapX: CGFloat = 3     // espace entre les deux colonnes : les débords de 1,5 mm s'y touchent ; bords des jaquettes à 5,5 mm de la feuille, hors de la zone non imprimable (~4,2 mm) (2026-12-12)
let gapY: CGFloat = 16    // espace entre les deux rangées
let marginX: CGFloat = (pageW - 2 * cardW - gapX) / 2   // marges gauche et droite identiques : indispensable pour le recto verso
let marginY: CGFloat = (pageH - 2 * cardH - gapY) / 2

func color(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}

func font(_ name: String, _ size: CGFloat) -> NSFont {
    guard let f = NSFont(name: name, size: size) else { return NSFont.systemFont(ofSize: size) }
    guard name.hasPrefix("EBGaramond") || name.hasPrefix("LibreCaslon") else { return f }
    // polices de verso de disque : pas de ligatures anciennes (« ſt ») ni de ligatures automatiques
    let off: [[NSFontDescriptor.FeatureKey: Int]] = [kCommonLigaturesOffSelector, kRareLigaturesOffSelector, kHistoricalLigaturesOffSelector]
        .map { [.typeIdentifier: kLigaturesType, .selectorIdentifier: $0] }
    return NSFont(descriptor: f.fontDescriptor.addingAttributes([.featureSettings: off]), size: size) ?? f
}

// Police du numéro des vinyles Impulse! (« STEREO A-49 » de la pastille) : linéale étroite.
// La vraie (type Trade Gothic Condensed) n'est pas sur le Mac : Arial Narrow resserrée et un peu épaissie.
func vinylAttrs(_ size: CGFloat, _ c: NSColor) -> [NSAttributedString.Key: Any] {
    [.font: font("ArialNarrow", size), .foregroundColor: c, .expansion: -0.25, .strokeWidth: -1.5, .paragraphStyle: paraStyle(.center)]
}

enum Block {
    case h(String)        // intertitre
    case hb(String)       // intertitre en haut de la colonne suivante
    case p(String)        // paragraphe
    case m(String)        // ligne « nom — rôle » (nom en gras)
    case t(String)        // morceau sous « Face A / Face B » : comme .m, avec un petit retrait
    case pb(String)       // paragraphe en haut de la colonne suivante (bloc Enregistré… quand il ne tient pas sous Production)
}

struct Album {
    var artist = "", title = "", year = "", image = ""
    var bg: NSColor = color(0xf4f2ec), fg: NSColor = color(0x141414), accent: NSColor = color(0x141414)
    var spine = ""
    var flap: [String] = []
    var flapBlocks = false             // vrai : chaque face dans son propre bloc sur le rabat (A Love Supreme)
    var inside: [Block] = []
    var insideAccent: NSColor? = nil
    var cropAnchor: CGFloat = 0.5      // recadrage vertical : 0 = garder le haut, 1 = garder le bas
    var cropX: CGFloat = 0.5           // recadrage horizontal : 0 = garder la gauche, 1 = garder la droite
    var topCut: CGFloat = 0            // part de la hauteur retirée en haut (logo, bandeau) avant le cadrage carré
    var naturalHeight = false          // ancien réglage, sans effet : la photo est toujours carrée (64 × 64 mm)
    var infoBottom = false
    var trim = true                    // retirer les bandes unies blanches ou noires au bord de l'image
    var titleColor: NSColor? = nil     // couleur du titre sur la face (style classique)
    var spineLogo: String? = nil       // logo en couleur en bas de la tranche (Blue Note de Somethin' Else)
    var impulse = true                 // vrai : style Impulse! (noir et orange) ; faux : style classique
    var spineBg: NSColor? = nil
    var spineFg: NSColor? = nil
    var insideInk: NSColor? = nil
    var spineMark: String? = nil       // logo du label sur la tranche, peint d'une couleur
    var markTurn = false
    var markScale: CGFloat = 1
    var markColor: NSColor? = nil
    var spineTexture: CGRect? = nil
    var catalog: String? = nil
    var noFrontText = false
    var policeRomain: String? = nil
    var policeItalique: String? = nil
    var spineTitleColor: NSColor? = nil
    var spineMaxSize: CGFloat = 7.2
    var flapMaxSize: CGFloat = 7.2
    var catalogSize: CGFloat = 7
    var noirEtBlanc = false            // extérieur blanc sur noir, intérieur noir sur blanc (A Love Supreme)
}

// ---------- Lecture du fichier JSON de la série ----------
let args = CommandLine.arguments
guard args.count == 4 else { print("usage : jcard <serie.json> <sortie.pdf> <dossier ressources du skill>"); exit(1) }
let cheminJSON = (args[1] as NSString).standardizingPath, outPath = args[2], ressources = args[3]
let dossierSerie = (cheminJSON as NSString).deletingLastPathComponent
let imgDir = ""   // les chemins des images sont rendus absolus au chargement

func erreur(_ m: String) -> Never { print("ERREUR : " + m); exit(1) }
func couleurHex(_ v: Any?, _ cle: String, _ n: Int) -> NSColor? {
    guard let v = v else { return nil }
    guard var t = v as? String else { erreur("album \(n) : « \(cle) » doit être une couleur \"#rrggbb\"") }
    if t.hasPrefix("#") { t.removeFirst() }
    guard t.count == 6, let x = UInt32(t, radix: 16) else { erreur("album \(n) : couleur illisible pour « \(cle) » : \(v) (attendu \"#rrggbb\")") }
    return color(x)
}
func cheminImage(_ v: Any?) -> String? {
    guard let t = v as? String, !t.isEmpty else { return nil }
    if t.hasPrefix("/") { return t }
    return ((dossierSerie as NSString).appendingPathComponent(t) as NSString).standardizingPath
}
func cheminLogo(_ v: Any?) -> String? {
    guard let t = v as? String, !t.isEmpty else { return nil }
    let r = ressources + "/logos/" + t
    if !t.hasPrefix("/") && FileManager.default.fileExists(atPath: r) { return r }
    return cheminImage(t)
}
func nombre(_ v: Any?, _ cle: String, _ n: Int) -> CGFloat? {
    guard let v = v else { return nil }
    guard let x = v as? NSNumber, CFGetTypeID(x) != CFBooleanGetTypeID() else { erreur("album \(n) : « \(cle) » doit être un nombre") }
    return CGFloat(x.doubleValue)
}
func booleen(_ v: Any?, _ cle: String, _ n: Int) -> Bool? {
    guard let v = v else { return nil }
    guard let x = v as? Bool else { erreur("album \(n) : « \(cle) » doit valoir true ou false") }
    return x
}
func texte(_ v: Any?, _ cle: String, _ n: Int) -> String? {
    guard let v = v else { return nil }
    guard let x = v as? String else { erreur("album \(n) : « \(cle) » doit être un texte entre guillemets") }
    return x
}

let clesConnues: Set<String> = ["artist", "title", "year", "image", "bg", "fg", "accent", "spine", "flap", "flapBlocks", "inside",
    "insideAccent", "cropAnchor", "cropX", "topCut", "naturalHeight", "infoBottom", "trim", "titleColor", "spineLogo", "impulse",
    "spineBg", "spineFg", "insideInk", "spineMark", "markTurn", "markScale", "markColor", "spineTexture", "catalog", "noFrontText",
    "policeRomain", "policeItalique", "spineTitleColor", "spineMaxSize", "flapMaxSize", "catalogSize", "noirEtBlanc", "note"]

let albums: [Album] = {
    guard let data = FileManager.default.contents(atPath: cheminJSON) else { erreur("fichier introuvable : \(cheminJSON)") }
    let brut: Any
    do { brut = try JSONSerialization.jsonObject(with: data) } catch {
        erreur("JSON mal écrit dans \(cheminJSON) : " + ((error as NSError).userInfo["NSDebugDescription"] as? String ?? error.localizedDescription) + " (vérifier virgules, guillemets, crochets)")
    }
    guard let racine = brut as? [String: Any], let liste = racine["albums"] as? [[String: Any]] else {
        erreur("le fichier doit contenir { \"albums\": [ … ] }")
    }
    var res: [Album] = []
    for (k, d) in liste.enumerated() {
        let n = k + 1
        for cle in d.keys where !clesConnues.contains(cle) { erreur("album \(n) : clé inconnue « \(cle) » (voir REFERENCE.md)") }
        for cle in ["artist", "title", "year", "image", "impulse", "spine", "flap", "inside"] where d[cle] == nil {
            erreur("album \(n) : clé obligatoire absente « \(cle) »")
        }
        var a = Album()
        a.artist = texte(d["artist"], "artist", n) ?? ""
        a.title = texte(d["title"], "title", n) ?? ""
        a.year = texte(d["year"], "year", n) ?? ""
        a.image = cheminImage(d["image"]) ?? ""
        guard FileManager.default.fileExists(atPath: a.image) else { erreur("album \(n) : pochette introuvable : \(a.image)") }
        a.impulse = booleen(d["impulse"], "impulse", n) ?? true
        if let c = couleurHex(d["bg"], "bg", n) { a.bg = c }
        if let c = couleurHex(d["fg"], "fg", n) { a.fg = c }
        if let c = couleurHex(d["accent"], "accent", n) { a.accent = c }
        a.spine = texte(d["spine"], "spine", n) ?? ""
        guard let fl = d["flap"] as? [String] else { erreur("album \(n) : « flap » doit être une liste de textes") }
        a.flap = fl
        guard let ins = d["inside"] as? [[String: String]] else { erreur("album \(n) : « inside » doit être une liste de blocs {\"p\": \"…\"}") }
        a.inside = try! ins.map { b -> Block in
            guard b.count == 1, let (cle, brut) = b.first else { erreur("album \(n) : chaque bloc de « inside » a une seule clé") }
            // facilités d'écriture : espace ordinaire avant une durée finale → espace demi-cadratin (durée en maigre) ;
            // retour à la ligne dans un paragraphe → saut de ligne sans espace (bloc Enregistré / Sorti / Durée)
            var val = brut
            if cle == "t" || cle == "m" { val = val.replacingOccurrences(of: "(\\S) (\\d{1,2}:\\d{2})$", with: "$1\u{2002}$2", options: .regularExpression) }
            if cle == "p" || cle == "pb" { val = val.replacingOccurrences(of: "\n", with: "\u{2028}") }
            switch cle {
            case "h": return .h(val); case "hb": return .hb(val); case "p": return .p(val); case "pb": return .pb(val)
            case "m": return .m(val); case "t": return .t(val)
            default: erreur("album \(n) : bloc inconnu « \(cle) » dans « inside » (h, hb, p, pb, m, t)")
            }
        }
        a.flapBlocks = booleen(d["flapBlocks"], "flapBlocks", n) ?? false
        a.insideAccent = couleurHex(d["insideAccent"], "insideAccent", n)
        a.cropAnchor = nombre(d["cropAnchor"], "cropAnchor", n) ?? 0.5
        a.cropX = nombre(d["cropX"], "cropX", n) ?? 0.5
        a.topCut = nombre(d["topCut"], "topCut", n) ?? 0
        a.naturalHeight = booleen(d["naturalHeight"], "naturalHeight", n) ?? false
        a.infoBottom = booleen(d["infoBottom"], "infoBottom", n) ?? false
        a.trim = booleen(d["trim"], "trim", n) ?? true
        a.titleColor = couleurHex(d["titleColor"], "titleColor", n)
        a.spineLogo = cheminLogo(d["spineLogo"])
        a.spineBg = couleurHex(d["spineBg"], "spineBg", n)
        a.spineFg = couleurHex(d["spineFg"], "spineFg", n)
        a.insideInk = couleurHex(d["insideInk"], "insideInk", n)
        a.spineMark = cheminLogo(d["spineMark"])
        for (cle, p) in [("spineMark", a.spineMark), ("spineLogo", a.spineLogo)] where p != nil && !FileManager.default.fileExists(atPath: p!) {
            erreur("album \(n) : logo introuvable pour « \(cle) » : \(p!)")
        }
        a.markTurn = booleen(d["markTurn"], "markTurn", n) ?? false
        a.markScale = nombre(d["markScale"], "markScale", n) ?? 1
        a.markColor = couleurHex(d["markColor"], "markColor", n)
        if let t = d["spineTexture"] {
            guard let r = t as? [NSNumber], r.count == 4 else { erreur("album \(n) : « spineTexture » = [x, y, largeur, hauteur]") }
            a.spineTexture = CGRect(x: r[0].doubleValue, y: r[1].doubleValue, width: r[2].doubleValue, height: r[3].doubleValue)
        }
        a.catalog = texte(d["catalog"], "catalog", n)
        a.noFrontText = booleen(d["noFrontText"], "noFrontText", n) ?? false
        a.policeRomain = texte(d["policeRomain"], "policeRomain", n)
        a.policeItalique = texte(d["policeItalique"], "policeItalique", n)
        a.spineTitleColor = couleurHex(d["spineTitleColor"], "spineTitleColor", n)
        a.spineMaxSize = nombre(d["spineMaxSize"], "spineMaxSize", n) ?? 7.2
        a.flapMaxSize = nombre(d["flapMaxSize"], "flapMaxSize", n) ?? 7.2
        a.catalogSize = nombre(d["catalogSize"], "catalogSize", n) ?? 7
        a.noirEtBlanc = booleen(d["noirEtBlanc"], "noirEtBlanc", n) ?? false
        res.append(a)
    }
    if res.isEmpty { erreur("aucun album dans le fichier") }
    if res.count > 4 { erreur("\(res.count) albums : une feuille en contient 4 au plus, faire plusieurs fichiers") }
    if res.count < 4 { print("ATTENTION : \(res.count) album(s) seulement ; une feuille incomplète échoue au contrôle d'impression (marges recto ≠ verso)") }
    return res
}()

// ---------- Texte ----------

// polices : changées album par album (Garamond pour Olé), voir le début des boucles recto et verso
var regular = "HelveticaNeue"
var bold = "HelveticaNeue-Bold"
var condBold = "HelveticaNeue-CondensedBold"

func paraStyle(_ align: NSTextAlignment = .left, before: CGFloat = 0, indent: CGFloat = 0) -> NSParagraphStyle {
    let p = NSMutableParagraphStyle()
    p.alignment = align
    p.paragraphSpacingBefore = before
    p.headIndent = indent
    p.lineBreakMode = .byWordWrapping
    return p
}

func insideText(_ blocks: [Block], size: CGFloat, accent: NSColor, ink: NSColor = .white, breakSource: Bool = true) -> NSAttributedString {
    let out = NSMutableAttributedString()
    for (i, b) in blocks.enumerated() {
        let nl = i == blocks.count - 1 ? "" : "\n"
        switch b {
        case .h(let s), .hb(let s):
            // la section « Source » commence en haut de la seconde colonne ; .hb aussi
            var brk = (breakSource && s == "Source") ? "\u{000C}" : ""
            if case .hb = b { brk = "\u{000C}" }
            out.append(NSAttributedString(string: brk + s + nl, attributes: [
                .font: font(bold, size + 0.6), .foregroundColor: accent,
                .paragraphStyle: paraStyle(before: i == 0 ? 0 : size * 0.7)]))
        case .p(let s), .pb(let s):
            // groupes de musiciens (« Plages … ») : un espace avant chacun, sauf juste sous l'intertitre
            var gap = size * 0.15
            if (s.hasPrefix("Plages ") || s.hasPrefix("Tracks ")), i > 0, case .p = blocks[i - 1] { gap = size * 0.9 }
            if (s.hasPrefix("Face B") || s.hasPrefix("Side B")) { gap = size * 0.9 }   // espace entre la face A et la face B
            let isFace = (s.hasPrefix("Face A") || s.hasPrefix("Side A")) || (s.hasPrefix("Face B") || s.hasPrefix("Side B"))
            if (s.hasPrefix("Face A") || s.hasPrefix("Side A")), i > 0 {
                if case .p(let prev) = blocks[i - 1], (prev.hasPrefix("Composition") || prev.hasPrefix("Composed by")) { gap = size * 0.3 } else { gap = size * 0.7 }
            }
            if (s.hasPrefix("Composition") || s.hasPrefix("Composed by")), i > 0 { gap = size * 0.7 }
            if (s.hasPrefix("Enregistré") || s.hasPrefix("Recorded")) || s.hasPrefix("Featuring"), i > 0, case .m = blocks[i - 1] { gap = size * 0.7 }
            let pbrk: String = { if case .pb = b { return "\u{000C}" } else { return "" } }()   // .pb : saut à la colonne suivante
            out.append(NSAttributedString(string: pbrk + s + nl, attributes: [
                .font: font(isFace ? bold : regular, size), .foregroundColor: isFace ? accent : ink,
                .paragraphStyle: paraStyle(before: gap)]))
        case .m(let s), .t(let s):
            // durée finale (après une espace demi-cadratin) : toujours en maigre
            var body = s, dur = ""
            if let r = s.range(of: "\u{2002}\\d{1,2}:\\d{2}$", options: .regularExpression) {
                dur = String(s[r]); body = String(s[..<r.lowerBound])
            }
            let parts = body.components(separatedBy: " — ")
            let line = NSMutableAttributedString(string: parts[0], attributes: [
                .font: font(bold, size), .foregroundColor: ink])
            if parts.count > 1 {
                line.append(NSAttributedString(string: "\u{00A0}— " + parts.dropFirst().joined(separator: " — "),
                                               attributes: [.font: font(regular, size), .foregroundColor: ink]))
            }
            if !dur.isEmpty {
                line.append(NSAttributedString(string: dur, attributes: [.font: font(regular, size), .foregroundColor: ink]))
            }
            line.append(NSAttributedString(string: nl))
            let isTrack: Bool = { if case .t = b { return true } else { return false } }()
            let afterTracks: Bool = { if !isTrack, i > 0, case .t = blocks[i - 1] { return true } else { return false } }()
            let ps = NSMutableParagraphStyle()
            ps.lineBreakMode = .byWordWrapping
            ps.firstLineHeadIndent = isTrack ? M(2) : 0
            ps.headIndent = isTrack ? M(4) : M(2)
            if afterTracks { ps.paragraphSpacingBefore = size * 0.9 }
            line.addAttribute(.paragraphStyle, value: ps,
                              range: NSRange(location: 0, length: line.length))
            out.append(line)
        }
    }
    return out
}

// Fait couler le texte dans plusieurs rectangles ; renvoie vrai si tout tient.
@discardableResult
func flow(_ s: NSAttributedString, into rects: [CGRect], draw: Bool) -> Bool {
    let storage = NSTextStorage(attributedString: s)
    let lm = NSLayoutManager()
    storage.addLayoutManager(lm)
    var end = 0
    for r in rects {
        let tc = NSTextContainer(size: r.size)
        tc.lineFragmentPadding = 0
        lm.addTextContainer(tc)
    }
    for (i, tc) in lm.textContainers.enumerated() {
        let gr = lm.glyphRange(for: tc)
        if draw { lm.drawGlyphs(forGlyphRange: gr, at: rects[i].origin) }
        end = NSMaxRange(gr)
    }
    return end >= lm.numberOfGlyphs
}

// Bas du texte dans la dernière colonne (rabat intérieur), en points depuis le haut de la colonne ; 0 si elle est vide.
func lastColumnBottom(_ s: NSAttributedString, into rects: [CGRect]) -> CGFloat {
    let storage = NSTextStorage(attributedString: s)
    let lm = NSLayoutManager()
    storage.addLayoutManager(lm)
    for r in rects {
        let tc = NSTextContainer(size: r.size)
        tc.lineFragmentPadding = 0
        lm.addTextContainer(tc)
    }
    let tc = lm.textContainers.last!
    return lm.glyphRange(for: tc).length == 0 ? 0 : lm.usedRect(for: tc).maxY
}

// Texte tourné de 90° (lecture de haut en bas) dans un panneau vertical.
func drawRotated(_ s: NSAttributedString, in r: CGRect, ctx: CGContext) {
    ctx.saveGState()
    ctx.translateBy(x: r.maxX, y: r.minY)
    ctx.rotate(by: .pi / 2)
    let local = CGRect(x: 0, y: 0, width: r.height, height: r.width)
    let h = s.boundingRect(with: CGSize(width: local.width, height: 1000),
                           options: [.usesLineFragmentOrigin]).height
    s.draw(with: CGRect(x: local.minX, y: (local.height - h) / 2, width: local.width, height: h),
           options: [.usesLineFragmentOrigin])
    ctx.restoreGState()
}

// ---------- Dessin ----------

// Ligne du rabat : « Face A » ou « Face B » en gras au début, le reste en maigre.
func flapLine(_ line: String, color c: NSColor, style: NSParagraphStyle) -> NSAttributedString {
    let out = NSMutableAttributedString()
    var rest = line
    for f in ["Face A", "Face B", "Side A", "Side B"] where line.hasPrefix(f) {
        out.append(NSAttributedString(string: f, attributes: [.font: font(bold, flapSize), .foregroundColor: c, .paragraphStyle: style]))
        rest = String(line.dropFirst(f.count))
    }
    out.append(NSAttributedString(string: rest, attributes: [.font: font(regular, flapSize), .foregroundColor: c, .paragraphStyle: style]))
    return out
}

// Vrai si une face du rabat finit par un mot tout seul sur sa dernière ligne (ex. « Dancers », « · Thermo »).
func hasOrphan(_ t: NSAttributedString, width: CGFloat) -> Bool {
    let storage = NSTextStorage(attributedString: t)
    let lm = NSLayoutManager()
    storage.addLayoutManager(lm)
    let tc = NSTextContainer(size: CGSize(width: width, height: 10000))
    tc.lineFragmentPadding = 0
    lm.addTextContainer(tc)
    let str = t.string as NSString
    var lines: [String] = []
    lm.enumerateLineFragments(forGlyphRange: lm.glyphRange(for: tc)) { _, _, _, gr, _ in
        lines.append(str.substring(with: lm.characterRange(forGlyphRange: gr, actualGlyphRange: nil)))
    }
    for (i, l) in lines.enumerated() {
        let lastOfFace = l.hasSuffix("\n") || i == lines.count - 1
        let firstOfFace = i == 0 || lines[i - 1].hasSuffix("\n")
        if lastOfFace && !firstOfFace {
            var w = l.replacingOccurrences(of: "\u{00A0}", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if w.hasPrefix("·") { w = String(w.dropFirst()).trimmingCharacters(in: .whitespaces) }
            if !w.contains(" ") { return true }
        }
    }
    return false
}

// Taille du texte du rabat extérieur : la plus grande (jusqu'à 7,2 pt) qui tient dans la largeur du rabat.
var flapSize: CGFloat = 5.6
func fitFlap(_ lines: [String], len: CGFloat, maxSize: CGFloat = 7.2) {
    var sz: CGFloat = maxSize
    var fallback: CGFloat? = nil
    while sz > 5.6 {
        flapSize = sz
        let t = NSMutableAttributedString()
        for (k, line) in lines.enumerated() {
            t.append(flapLine(line + (k == lines.count - 1 ? "" : "\n"), color: .black,
                              style: paraStyle(.center, before: k == 0 ? 0 : sz * 1.2)))
        }
        let h = t.boundingRect(with: CGSize(width: M(len), height: 1000), options: [.usesLineFragmentOrigin]).height
        if h <= M(flapW - 3.5) {
            if fallback == nil { fallback = sz }
            if !hasOrphan(t, width: M(len)) { return }   // pas de mot tout seul sur une ligne
        }
        sz -= 0.1
    }
    flapSize = fallback ?? 5.6
}

// Charge une image et retire les bandes unies blanches ou noires sur ses bords.
func loadTrimmed(_ path: String) -> NSImage? {
    guard let src = NSImage(contentsOfFile: path),
          let cg = src.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let W = cg.width, H = cg.height
    guard let bc = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return src }
    bc.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
    let px = bc.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)
    // ligne de pixels (rangée 0 = haut de l'image)
    func isPlain(_ i: Int) -> Int {   // 1 = blanc, 2 = noir, 0 = autre
        let r = Int(px[i]), g = Int(px[i + 1]), b = Int(px[i + 2])
        if r > 228 && g > 228 && b > 228 { return 1 }
        if r < 28 && g < 28 && b < 28 { return 2 }
        return 0
    }
    func rowPlain(_ y: Int) -> Bool {
        var w = 0, k = 0
        for x in 0..<W { let v = isPlain((y * W + x) * 4); if v == 1 { w += 1 } else if v == 2 { k += 1 } }
        return Double(max(w, k)) >= 0.985 * Double(W)
    }
    func colPlain(_ x: Int, _ y0: Int, _ y1: Int) -> Bool {
        var w = 0, k = 0
        for y in y0..<y1 { let v = isPlain((y * W + x) * 4); if v == 1 { w += 1 } else if v == 2 { k += 1 } }
        return Double(max(w, k)) >= 0.985 * Double(y1 - y0)
    }
    var top = 0, bot = H - 1
    while top < bot && rowPlain(top) { top += 1 }
    while bot > top && rowPlain(bot) { bot -= 1 }
    var left = 0, right = W - 1
    while left < right && colPlain(left, top, bot + 1) { left += 1 }
    while right > left && colPlain(right, top, bot + 1) { right -= 1 }
    let crop = CGRect(x: left, y: top, width: right - left + 1, height: bot - top + 1)
    guard let c = cg.cropping(to: crop) else { return src }
    return NSImage(cgImage: c, size: NSSize(width: c.width, height: c.height))
}

// Logo de label peint d'une seule couleur : les parties sombres du fichier deviennent la couleur voulue.
func inkMask(_ cg: CGImage) -> CGImage? {
    let W = cg.width, H = cg.height
    guard let g = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
    g.setFillColor(gray: 1, alpha: 1)
    g.fill(CGRect(x: 0, y: 0, width: W, height: H))
    g.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
    let bpr = g.bytesPerRow
    let p = g.data!.bindMemory(to: UInt8.self, capacity: bpr * H)
    for y in 0..<H { for x in 0..<W { p[y * bpr + x] = 255 &- p[y * bpr + x] } }
    return g.makeImage()
}

// Logo d'une seule couleur en tracé plein (masque 1 bit, « ImageMask » du PDF) : aucune transparence,
// car les photocopieurs impriment mal les masques de transparence (carrés noirs, tirage du 2026-12-11).
func stencil(_ cg: CGImage) -> CGImage? {
    guard let m = inkMask(cg), let d = m.dataProvider?.data, let p = CFDataGetBytePtr(d) else { return nil }
    let W = m.width, H = m.height, bpr = m.bytesPerRow, obpr = (W + 7) / 8
    var out = [UInt8](repeating: 0xff, count: obpr * H)   // 1 = rien, 0 = encre
    for y in 0..<H { for x in 0..<W where p[y * bpr + x] >= 128 { out[y * obpr + x / 8] &= ~(UInt8(0x80) >> UInt8(x % 8)) } }
    guard let prov = CGDataProvider(data: Data(out) as CFData) else { return nil }
    return CGImage(maskWidth: W, height: H, bitsPerComponent: 1, bitsPerPixel: 1, bytesPerRow: obpr,
                   provider: prov, decode: nil, shouldInterpolate: false)
}

// Logo en couleur (Blue Note) posé d'avance sur la couleur du fond, en image opaque : aucune transparence dans le PDF.
func flatLogo(_ logo: NSImage, bg: NSColor) -> NSImage {
    guard let cg = logo.cgImage(forProposedRect: nil, context: nil, hints: nil),
          let c = CGContext(data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { return logo }
    c.setFillColor(bg.cgColor)
    c.fill(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
    c.setBlendMode(.multiply)   // « produit » : le fond blanc du logo disparaît dans la couleur du fond
    c.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
    guard let out = c.makeImage() else { return logo }
    return NSImage(cgImage: out, size: logo.size)
}

// Couleur pleine équivalente à une couleur transparente posée sur un fond (au lieu d’une couleur à 35 % d’opacité).
func mix(_ c: NSColor, over bg: NSColor, _ t: CGFloat) -> NSColor {
    let a = c.usingColorSpace(.sRGB)!, b = bg.usingColorSpace(.sRGB)!
    return NSColor(srgbRed: b.redComponent + (a.redComponent - b.redComponent) * t,
                   green: b.greenComponent + (a.greenComponent - b.greenComponent) * t,
                   blue: b.blueComponent + (a.blueComponent - b.blueComponent) * t, alpha: 1)
}

// Logo Dolby (double D), d'après « Dolby B-C logo.svg » (Wikimedia Commons) :
// deux blocs pleins, chacun percé d'un D en creux ; le D de gauche est à l'endroit, celui de droite inversé.
// Proportions relevées pour une hauteur de bloc de 354 unités. Coordonnées en points, (x, y) = coin haut gauche.
func drawDolby(x: CGFloat, y: CGFloat, height H: CGFloat, color c: NSColor, ctx: CGContext) {
    let u = H / 354
    let bw = 270 * u, gap = 30 * u
    let top = y + 43 * u, bot = y + H - 44 * u, cy = (top + bot) / 2
    let rx = 113 * u, ry = (bot - top) / 2
    let p = CGMutablePath()
    for k in 0..<2 {
        let x0 = x + CGFloat(k) * (bw + gap)
        p.addRect(CGRect(x: x0, y: y, width: bw, height: H))
        if k == 0 {   // D à l'endroit : côté plat à gauche, panse vers la droite
            p.move(to: CGPoint(x: x0 + 56 * u, y: top))
            p.addLine(to: CGPoint(x: x0 + 112 * u, y: top))
            p.addRelativeArc(center: .zero, radius: 1, startAngle: -.pi / 2, delta: .pi,
                             transform: CGAffineTransform(translationX: x0 + 112 * u, y: cy).scaledBy(x: rx, y: ry))
            p.addLine(to: CGPoint(x: x0 + 56 * u, y: bot))
        } else {      // D inversé : côté plat à droite, panse vers la gauche
            p.move(to: CGPoint(x: x0 + 214 * u, y: top))
            p.addLine(to: CGPoint(x: x0 + 158 * u, y: top))
            p.addRelativeArc(center: .zero, radius: 1, startAngle: -.pi / 2, delta: -.pi,
                             transform: CGAffineTransform(translationX: x0 + 158 * u, y: cy).scaledBy(x: rx, y: ry))
            p.addLine(to: CGPoint(x: x0 + 214 * u, y: bot))
        }
        p.closeSubpath()
    }
    ctx.saveGState()
    ctx.setFillColor(c.cgColor)
    ctx.addPath(p)
    ctx.fillPath(using: .evenOdd)
    ctx.restoreGState()
}
func dolbyWidth(_ H: CGFloat) -> CGFloat { H / 354 * 570 }

// polices des versos de disques (Libre Caslon Text, EB Garamond : Google Fonts, licence OFL), chargées sans les installer
for f in (try? FileManager.default.contentsOfDirectory(atPath: ressources + "/polices")) ?? [] where f.hasSuffix(".ttf") {
    CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: ressources + "/polices/" + f) as CFURL, .process, nil)
}
for a in albums { for n in [a.policeRomain, a.policeItalique].compactMap({ $0 }) where NSFont(name: n, size: 10) == nil {
    print("POLICE INTROUVABLE : \(n) (polices disponibles : LibreCaslonText-Regular, LibreCaslonText-Italic, EBGaramond-Regular, EBGaramond-Italic)"); exit(1)
} }

var mediaBox = CGRect(x: 0, y: 0, width: M(pageW), height: M(pageH))
guard let ctx = CGContext(URL(fileURLWithPath: outPath) as CFURL, mediaBox: &mediaBox, nil) else {
    print("impossible de créer le PDF"); exit(1)
}

func beginPage() {
    ctx.beginPDFPage(nil)
    ctx.translateBy(x: 0, y: M(pageH))
    ctx.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
}

func cardOrigin(_ i: Int, verso: Bool) -> CGPoint {
    let col = CGFloat(i % 2), row = CGFloat(i / 2)
    var x = marginX + col * (cardW + gapX)
    if verso { x = pageW - x - cardW }
    return CGPoint(x: x, y: marginY + row * (cardH + gapY))
}

func mmRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: M(x), y: M(y), width: M(w), height: M(h))
}

func tick(_ x: CGFloat, _ y1: CGFloat, _ y2: CGFloat) {
    ctx.move(to: CGPoint(x: M(x), y: M(y1)))
    ctx.addLine(to: CGPoint(x: M(x), y: M(y2)))
}

// Bloc de la face : TITRE d'abord (Superclarendon Light, majuscules, un peu resserré), puis ARTISTE
// (Helvetica Neue Condensed Bold, majuscules), aligné à droite contre un trait vertical fin,
// d'après le livret du CD de Mingus (photo WhatsApp du 2026-12-10). Année en petit dessous.
// Seulement pour les jaquettes Impulse! (sa décision du 2026-12-10).
func drawFrontTitle(_ a: Album, x: CGFloat, y: CGFloat, w: CGFloat, titleColor tc: NSColor, artistColor ac: NSColor, yearColor yc: NSColor) {
    let ps = NSMutableParagraphStyle()
    ps.alignment = .right
    ps.lineBreakMode = .byWordWrapping
    ps.lineHeightMultiple = 0.92
    let block = NSMutableAttributedString()
    if !a.title.isEmpty {
        block.append(NSAttributedString(string: a.title.uppercased() + "\n", attributes: [
            .font: font("Superclarendon-Light", 9.5), .foregroundColor: tc, .expansion: -0.12, .paragraphStyle: ps]))
    }
    let ps2 = ps.mutableCopy() as! NSMutableParagraphStyle
    ps2.paragraphSpacingBefore = 0.6
    block.append(NSAttributedString(string: a.artist.uppercased(), attributes: [
        .font: font(condBold, 11), .foregroundColor: ac, .paragraphStyle: ps2]))
    let textW = w - 2.2   // place pour le trait vertical
    let bh = block.boundingRect(with: CGSize(width: M(textW), height: 1000), options: [.usesLineFragmentOrigin]).height
    block.draw(with: CGRect(x: M(x), y: M(y), width: M(textW), height: bh + 2), options: [.usesLineFragmentOrigin])
    ctx.saveGState()
    ctx.setStrokeColor(tc.cgColor)
    ctx.setLineWidth(0.5)
    ctx.move(to: CGPoint(x: M(x + w), y: M(y) + 1))
    ctx.addLine(to: CGPoint(x: M(x + w), y: M(y) + bh - 1))
    ctx.strokePath()
    ctx.restoreGState()
    let yr = NSAttributedString(string: a.year, attributes: [.font: font(bold, 7), .foregroundColor: yc, .paragraphStyle: ps])
    yr.draw(with: CGRect(x: M(x), y: M(y) + bh + M(1.8), width: M(textW), height: 20), options: [.usesLineFragmentOrigin])
}

// Pastille Impulse! stéréo (photo impulse-stereo-label.jpg, fournie) : on garde le rond crème, le i! et « impulse! »,
// on remplace « STEREO A-49 » par le numéro du disque. Cercle de la photo : centre (958, 954), rayon 812 px sur 1896.
func drawStereoLabel(cx: CGFloat, cy: CGFloat, d: CGFloat, number: String?, dir: String, nb: Bool = false) {
    guard let img = NSImage(contentsOfFile: ressources + (nb ? "/impulse-stereo-label-nb.png" : "/impulse-stereo-label.jpg")),
          let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("pastille introuvable"); return }
    let s = d / (2 * 812)                    // mm par pixel de la photo
    let ox = cx - 958 * s, oy = cy - 954 * s // coin haut gauche de la photo (mm)
    ctx.saveGState()
    ctx.addEllipse(in: mmRect(cx - d / 2, cy - d / 2, d, d))
    ctx.clip()
    // un quart de tour : la pastille se lit dans le sens de la tranche (de haut en bas)
    ctx.translateBy(x: M(cx), y: M(cy))
    ctx.rotate(by: .pi / 2)
    ctx.translateBy(x: -M(cx), y: -M(cy))
    ctx.saveGState()
    ctx.translateBy(x: M(ox), y: M(oy + 1896 * s))
    ctx.scaleBy(x: 1, y: -1)
    ctx.interpolationQuality = .high
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: M(1896 * s), height: M(1896 * s)))
    ctx.restoreGState()
    (nb ? NSColor.white : color(0xebe5ca)).setFill()                // crème de la pastille, sur l'ancien numéro
    ctx.fill(mmRect(ox + 400 * s, oy + 1262 * s, 1100 * s, 215 * s))
    // nouveau texte, même hauteur de capitales que l'original (141 px), réduit s'il est plus large (990 px)
    guard let number = number else { ctx.restoreGState(); return }   // disque sans numéro (Olatunji) : pastille sans texte
    let text = "STEREO " + number
    let f0 = font("ArialNarrow", 10)
    var size = 141 * s * mmPt / f0.capHeight * 10
    var str = NSAttributedString(string: text, attributes: vinylAttrs(size, color(0x141414)))
    if str.size().width > M(990 * s) { size *= M(990 * s) / str.size().width; str = NSAttributedString(string: text, attributes: vinylAttrs(size, color(0x141414))) }
    let capH = font("ArialNarrow", size).capHeight / mmPt
    let asc = font("ArialNarrow", size).ascender / mmPt
    let top = oy + 1367 * s - capH / 2 - (asc - capH)   // capitales centrées sur l'ancien texte
    str.draw(with: mmRect(cx - 6, top, 12, asc + 2), options: [.usesLineFragmentOrigin])
    ctx.restoreGState()
}

// Traits de coupe aux quatre coins, seulement au-dessus et au-dessous de la jaquette (rien vers les bords de la feuille),
// hors du débord de 1,5 mm ; les mêmes au recto et au verso pour que les deux faces aient exactement les mêmes marges (2026-12-11)
func cutMarks(_ o: CGPoint) {
    ctx.saveGState()
    ctx.setStrokeColor(NSColor.black.cgColor)
    ctx.setLineWidth(0.3)
    for cx in [o.x, o.x + cardW] {
        for (cy, dy) in [(o.y, CGFloat(-1)), (o.y + cardH, CGFloat(1))] {
            ctx.move(to: CGPoint(x: M(cx), y: M(cy + dy * 2)))
            ctx.addLine(to: CGPoint(x: M(cx), y: M(cy + dy * 4.5)))
        }
    }
    ctx.strokePath()
    ctx.restoreGState()
}

// Débord de 1,5 mm de la photo en haut et à droite (recto) : un petit décalage du copieur ne laisse pas de blanc.
// Dessinée sous la photo ; si l'image n'a pas assez de marge, le débord est très légèrement étiré.
func bleedPhoto(_ img: NSImage, r: CGRect, src: NSRect, maxH: CGFloat) {
    let b = M(1.5)
    var s = src
    s.size.width = min(src.width * (1 + b / r.width), img.size.width - src.minX)
    s.size.height = min(src.height * (1 + b / r.height), maxH - src.minY)
    img.draw(in: CGRect(x: r.minX, y: r.minY - b, width: r.width + b, height: r.height + b), from: s, operation: .sourceOver,
             fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
}

// Logo du label au milieu de l'intérieur (rectangle entre les plis), pour les albums qui ne sont pas Impulse! :
// trois quarts de la taille de la tranche, tourné dans le sens de la bande comme la pastille Impulse!.
// PLUS UTILISÉ depuis le 2026-12-16 (remplacé par drawInsideDolby) ; gardé pour pouvoir revenir en arrière.
func drawInsideLogo(_ a: Album, cx: CGFloat, cy: CGFloat, ink: NSColor, dir: String) {
    ctx.saveGState()
    ctx.translateBy(x: M(cx), y: M(cy))
    ctx.rotate(by: .pi / 2)
    if let f = a.spineMark, let img = NSImage(contentsOfFile: f),
       let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil), let mask = stencil(cg) {
        // logo peint de la couleur du texte intérieur
        let ratio = CGFloat(cg.width) / CGFloat(cg.height)
        let len = min(22, (spineW - 3.5) * ratio) * a.markScale * 0.75, thick = len / ratio
        ctx.translateBy(x: -M(len) / 2, y: M(thick) / 2)
        ctx.scaleBy(x: 1, y: -1)
        let r = CGRect(x: 0, y: 0, width: M(len), height: M(thick))
                (a.markColor ?? ink).setFill(); ctx.draw(mask, in: r)   // tracé plein, sans transparence
    } else if let f = a.spineLogo, let logo = NSImage(contentsOfFile: f) {
        // logo en couleur (Blue Note), « produit » pour effacer son fond blanc
        let len: CGFloat = 22 * 0.93 * 0.75, thick = len * logo.size.height / logo.size.width
        flatLogo(logo, bg: a.bg).draw(in: NSRect(x: -M(len) / 2, y: -M(thick) / 2, width: M(len), height: M(thick)), from: .zero, operation: .sourceOver,
                  fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }
    ctx.restoreGState()
}

// Logo Dolby au milieu de l'intérieur (rectangle entre les plis), pour les albums qui ne sont pas Impulse!
// (sa demande du 2026-12-16 : le logo du label, déjà sur la tranche, est retiré de l'intérieur et le Dolby prend sa place).
// Tourné dans le sens de la bande comme la pastille Impulse!, couleur du texte intérieur.
// Même taille que le Dolby des jaquettes Impulse! : 2,6 mm de haut, 4,2 mm de long (sa demande du 2026-12-17 : « trop grand » ; avant : 10,7 mm de long).
func drawInsideDolby(cx: CGFloat, cy: CGFloat, ink: NSColor) {
    let h: CGFloat = 2.6                     // hauteur du logo (mm), comme sous la Source des jaquettes Impulse!
    let len = dolbyWidth(h)                  // longueur correspondante (proportions de drawDolby)
    ctx.saveGState()
    ctx.translateBy(x: M(cx), y: M(cy))
    ctx.rotate(by: .pi / 2)
    drawDolby(x: -M(len) / 2, y: -M(h) / 2, height: M(h), color: ink, ctx: ctx)
    ctx.restoreGState()
}

var photos: [String] = []
// ----- Recto -----
beginPage()
for (i, a) in albums.enumerated() {
    let o = cardOrigin(i, verso: false)
    // extérieur : police romaine du disque partout (Olé : Garamond)
    regular = a.policeRomain ?? "HelveticaNeue"; bold = a.policeRomain ?? "HelveticaNeue-Bold"; condBold = a.policeRomain ?? "HelveticaNeue-CondensedBold"
    // pas de traits de coupe (sa décision du 2026-12-12)
    if !a.impulse {
    // fond, avec un débord de 1,5 mm tout autour, comme au verso
    a.bg.setFill()
    ctx.fill(mmRect(o.x, o.y, cardW, cardH))   // pas de débord (2026-12-14)
    if let sb = a.spineBg {   // tranche de couleur (esprit de la pochette)
        sb.setFill()
        ctx.fill(mmRect(o.x + flapW, o.y, spineW, cardH))
    }
    if let tz = a.spineTexture, let src = NSImage(contentsOfFile: a.image),
       let scg = src.cgImage(forProposedRect: nil, context: nil, hints: nil), let tile = scg.cropping(to: tz) {
        // trame de la pochette (grain du papier) répétée sur la tranche, même échelle que la photo de la face
        let pxPerMM = CGFloat(scg.width) / frontW
        let tw = CGFloat(tile.width) / pxPerMM, th = CGFloat(tile.height) / pxPerMM
        ctx.saveGState()
        ctx.clip(to: mmRect(o.x + flapW, o.y, spineW, cardH))
        var ty: CGFloat = 0
        var row = 0
        while ty < cardH {
            var tx: CGFloat = 0
            while tx < spineW {
                // une tuile sur deux retournée, pour que les raccords ne se voient pas
                ctx.saveGState()
                let r = mmRect(o.x + flapW + tx, o.y + ty, tw, th)
                ctx.translateBy(x: r.midX, y: r.midY)
                ctx.scaleBy(x: 1, y: row % 2 == 0 ? 1 : -1)
                ctx.draw(tile, in: CGRect(x: -r.width / 2, y: -r.height / 2, width: r.width, height: r.height))
                ctx.restoreGState()
                tx += tw
            }
            ty += th
            row += 1
        }
        ctx.restoreGState()
    }
    // pas de contour de coupe sur la jaquette (sa décision du 2026-12-12)
    // repères de pliage (hors de la jaquette, en haut et en bas)
    ctx.setStrokeColor(color(0x606060).cgColor)
    ctx.setLineWidth(0.4)
    for fx in [flapW, flapW + spineW] {
        tick(o.x + fx, o.y - 4.5, o.y - 2)
        tick(o.x + fx, o.y + cardH + 2, o.y + cardH + 4.5)
    }
    ctx.strokePath()
    // filets de pliage discrets sur la jaquette (traits fins continus)
    ctx.setStrokeColor(mix(a.accent, over: a.bg, 0.35).cgColor)   // couleur pleine, sans transparence
    ctx.setLineWidth(0.25)
    for fx in [flapW, flapW + spineW] { tick(o.x + fx, o.y, o.y + cardH) }
    ctx.strokePath()

    // face avant
    let fx = o.x + flapW + spineW
    if let img = a.trim ? loadTrimmed(a.image) : NSImage(contentsOfFile: a.image) {
        // photo pleine largeur, du haut jusqu'au bas de la partie orange de la tranche (56 %), sans cadre
        let w: CGFloat = frontW
        let h: CGFloat = frontW   // pochette TOUJOURS carrée, 64 × 64 mm (sa règle du 2026-12-14 : « toutes les images issues des vinyles doivent être carrées »)
        let r = mmRect(fx, o.y, w, h)
        let iw = img.size.width
        let ih = img.size.height * (1 - a.topCut)        // on retire d'abord le haut demandé
        var src = NSRect(x: 0, y: 0, width: iw, height: ih)   // origine en bas à gauche de l'image
        if ih / iw > h / w {           // trop haute : on coupe le surplus (haut ou bas selon cropAnchor)
            src.size.height = iw * h / w
            src.origin.y = (ih - src.height) * (1 - a.cropAnchor)
        } else {                       // trop large : on coupe à gauche et à droite
            src.size.width = ih * w / h
            src.origin.x = (iw - src.width) * a.cropX
        }
        // pas de débord de la photo : retiré le 2026-12-14 (jaquettes 3 mm trop grandes, morceaux de pochette en double au bord)
        img.draw(in: r, from: src, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        photos.append(String(format: "PHOTO %@ : %.1f × %.1f mm, proportions %.3f / %.3f", a.title.isEmpty ? a.artist : a.title, w, h, w / h, src.width / src.height))
        if !a.noFrontText {
        let ty = o.y + h + 3.5
        let front = NSMutableAttributedString()
        // titre de l'album d'abord (sa demande du 2026-12-10), puis l'artiste
        if !a.title.isEmpty {
            front.append(NSAttributedString(string: a.title + "\n", attributes: [
                .font: font(bold, 10.5), .foregroundColor: a.titleColor ?? a.fg, .paragraphStyle: paraStyle()]))
        }
        front.append(NSAttributedString(string: a.artist + "\n", attributes: [
            .font: font(regular, 8.5), .foregroundColor: a.fg, .paragraphStyle: paraStyle(before: a.title.isEmpty ? 0 : 1)]))
        front.append(NSAttributedString(string: a.year, attributes: [
            .font: font(bold, 7), .foregroundColor: a.accent, .paragraphStyle: paraStyle(before: 2)]))
        front.draw(with: mmRect(fx + 3, ty, frontW - 6, o.y + cardH - ty - 2), options: [.usesLineFragmentOrigin])
        }
    } else {
        print("image introuvable : \(a.image)")
    }

    // dos (tranche)
    let spine = NSAttributedString(string: a.spine, attributes: [
        .font: font(condBold, 7.2), .foregroundColor: a.spineFg ?? a.fg, .paragraphStyle: paraStyle(.center)])
    if let markFile = a.spineMark, let mark = NSImage(contentsOfFile: markFile),
       let mcg = mark.cgImage(forProposedRect: nil, context: nil, hints: nil), let mask = stencil(mcg) {
        // logo du label en bas de la tranche, de la couleur du texte de la tranche
        let ink = a.spineFg ?? a.fg
        let ratio = CGFloat(mcg.width) / CGFloat(mcg.height)
        var markLen: CGFloat
        let catRoom: CGFloat = a.catalog.map { NSAttributedString(string: $0, attributes: [.font: font(condBold, a.catalogSize)]).size().width / mmPt + 4 } ?? 0   // place du numéro sous le logo, selon sa longueur
        ctx.saveGState()
        if ratio > 2 || a.markTurn {   // logo couché le long de la tranche, lu de haut en bas comme le texte
            let lw: CGFloat = min(22, (spineW - 3.5) * ratio) * a.markScale, lh = lw / ratio
            markLen = lw
            ctx.translateBy(x: M(o.x + flapW + spineW), y: M(o.y + cardH - 4 - catRoom - lw))
            ctx.rotate(by: .pi / 2)
            ctx.translateBy(x: 0, y: M((spineW - lh) / 2 + lh))
            ctx.scaleBy(x: 1, y: -1)
            let r = CGRect(x: 0, y: 0, width: M(lw), height: M(lh))
                        (a.markColor ?? ink).setFill(); ctx.draw(mask, in: r)   // tracé plein, sans transparence
        } else {         // logo presque carré : debout en bas de la tranche, comme le i! d'Impulse
            let w = (spineW - 3) * a.markScale, h = w / ratio
            markLen = h
            ctx.translateBy(x: M(o.x + flapW + 1.5), y: M(o.y + cardH - 4 - catRoom))
            ctx.scaleBy(x: 1, y: -1)
            let r = CGRect(x: 0, y: 0, width: M(w), height: M(h))
                        (a.markColor ?? ink).setFill(); ctx.draw(mask, in: r)   // tracé plein, sans transparence
        }
        ctx.restoreGState()
        // texte de la tranche sur une ligne si possible (taille réduite jusqu'à 5 pt), comme pour Impulse!
        if let cat = a.catalog {   // numéro sous le logo, lu dans le même sens
            let c = NSAttributedString(string: cat, attributes: [.font: font(condBold, a.catalogSize), .foregroundColor: ink, .paragraphStyle: paraStyle(.center)])
            drawRotated(c, in: mmRect(o.x + flapW, o.y + cardH - 4 - catRoom + 1.5, spineW, catRoom - 1.5), ctx: ctx)
        }
        let room = cardH - markLen - 10 - catRoom
        var spSize: CGFloat = a.spineMaxSize
        while spSize > 5.0 && NSAttributedString(string: a.spine, attributes: [.font: font(condBold, spSize)]).size().width > M(room) { spSize -= 0.1 }
        let spineFit = NSMutableAttributedString(string: a.spine, attributes: [
            .font: font(condBold, spSize), .foregroundColor: a.spineFg ?? a.fg, .paragraphStyle: paraStyle(.center)])
        if let tc = a.spineTitleColor, let rg = a.spine.range(of: a.title.uppercased()) {   // titre en couleur sur la tranche
            spineFit.addAttribute(.foregroundColor, value: tc, range: NSRange(rg, in: a.spine))
        }
        drawRotated(spineFit, in: mmRect(o.x + flapW, o.y + 4, spineW, room), ctx: ctx)
    } else if let logoFile = a.spineLogo, let logo = NSImage(contentsOfFile: logoFile) {
        // logo en couleur (Blue Note de Somethin' Else) : version validée de la série 2, 7 % plus petit, numéro dessous
        let lw: CGFloat = 22 * 0.93, lh = lw * logo.size.height / logo.size.width   // longueur sur la tranche, épaisseur
        let catRoom: CGFloat = a.catalog.map { NSAttributedString(string: $0, attributes: [.font: font(condBold, a.catalogSize)]).size().width / mmPt + 4 } ?? 0
        drawRotated(spine, in: mmRect(o.x + flapW, o.y + 4, spineW, cardH - lw - 10 - catRoom), ctx: ctx)
        if let cat = a.catalog {   // numéro du disque sous le logo, lu dans le même sens
            let c = NSAttributedString(string: cat, attributes: [.font: font(condBold, a.catalogSize), .foregroundColor: a.fg, .paragraphStyle: paraStyle(.center)])
            drawRotated(c, in: mmRect(o.x + flapW, o.y + cardH - 4 - catRoom + 1.5, spineW, catRoom - 1.5), ctx: ctx)
        }
        // logo tourné comme le texte (lecture de haut en bas), en bas de la tranche
        ctx.saveGState()
        ctx.translateBy(x: M(o.x + flapW + spineW), y: M(o.y + cardH - 4 - catRoom - lw))
        ctx.rotate(by: .pi / 2)
        // « produit » : le fond blanc du fichier disparaît dans la couleur de la tranche
        flatLogo(logo, bg: a.spineBg ?? a.bg).draw(in: NSRect(x: 0, y: M((spineW - lh) / 2), width: M(lw), height: M(lh)), from: .zero, operation: .sourceOver,
                  fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        ctx.restoreGState()
    } else {
        drawRotated(spine, in: mmRect(o.x + flapW, o.y + 2, spineW, cardH - 4), ctx: ctx)
    }

    // rabat : liste des morceaux
    fitFlap(a.flap, len: cardH - 6, maxSize: a.flapMaxSize)
    let flapText = NSMutableAttributedString()
    for (k, line) in a.flap.enumerated() {
        flapText.append(flapLine(line + (k == a.flap.count - 1 ? "" : "\n"), color: a.fg,
                                 style: paraStyle(.center, before: k == 0 ? 0 : flapSize * 1.2)))   // une ligne sautée entre les faces
    }
    drawRotated(flapText, in: mmRect(o.x + 1.5, o.y + 3, flapW - 3, cardH - 6), ctx: ctx)
        continue
    }
    let orange = color(0xF26522), noir = color(0x111111)
    // fond : un tiers orange (rabat + dos), deux tiers noirs (face avant)
    noir.setFill()
    ctx.fill(mmRect(o.x, o.y, cardW, cardH))   // pas de débord : la couleur s'arrête au bord de la jaquette (2026-12-14)
    let blackH = cardH - frontW   // orange de la tranche aligné sur le bas de la photo carrée (2026-12-14)
    (a.noirEtBlanc ? noir : orange).setFill()
    ctx.fill(mmRect(o.x + flapW, o.y, spineW, cardH - blackH))
    // pas de contour de coupe sur la jaquette (sa décision du 2026-12-12)
    // repères de pliage (hors de la jaquette, en haut et en bas)
    ctx.setStrokeColor(color(0x606060).cgColor)
    ctx.setLineWidth(0.4)
    for fx in [flapW, flapW + spineW] {
        tick(o.x + fx, o.y - 4.5, o.y - 2)
        tick(o.x + fx, o.y + cardH + 2, o.y + cardH + 4.5)
    }
    ctx.strokePath()

    // logo Impulse! « i! », d'après Impulse!_Logo : un i (rond en haut, barre) et un ! (barre, rond en bas)
    // proportions relevées sur le fichier (hauteur totale 1353 unités, largeur 697)
    func drawMark(centerX cx: CGFloat, centerY cy: CGFloat, height H: CGFloat) {
        let u = H / 1353, W = 697 * u
        let x0 = cx - W / 2, y0 = cy - H / 2
        NSColor.white.setFill()
        ctx.fillEllipse(in: mmRect(x0, y0, 340 * u, 340 * u))                       // rond du i
        ctx.fill(mmRect(x0 + 14 * u, y0 + 366 * u, 313 * u, 986 * u))               // barre du i
        ctx.fill(mmRect(x0 + 370 * u, y0, 314 * u, 986 * u))                        // barre du !
        ctx.fillEllipse(in: mmRect(x0 + 357 * u, y0 + 1013 * u, 340 * u, 340 * u))  // rond du !
    }

    // face avant (fond noir)
    let fx = o.x + flapW + spineW
    if let img = a.trim ? loadTrimmed(a.image) : NSImage(contentsOfFile: a.image) {
        // photo pleine largeur, du haut jusqu'au bas de la partie orange de la tranche (56 %), sans cadre
        let w: CGFloat = frontW
        let h: CGFloat = frontW   // pochette TOUJOURS carrée, 64 × 64 mm (sa règle du 2026-12-14 : « toutes les images issues des vinyles doivent être carrées »)
        let r = mmRect(fx, o.y, w, h)
        let iw = img.size.width
        let ih = img.size.height * (1 - a.topCut)        // on retire d'abord le haut demandé
        var src = NSRect(x: 0, y: 0, width: iw, height: ih)   // origine en bas à gauche de l'image
        if ih / iw > h / w {           // trop haute : on coupe le surplus (haut ou bas selon cropAnchor)
            src.size.height = iw * h / w
            src.origin.y = (ih - src.height) * (1 - a.cropAnchor)
        } else {                       // trop large : on coupe à gauche et à droite
            src.size.width = ih * w / h
            src.origin.x = (iw - src.width) * a.cropX
        }
        // pas de débord de la photo : retiré le 2026-12-14 (jaquettes 3 mm trop grandes, morceaux de pochette en double au bord)
        img.draw(in: r, from: src, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        photos.append(String(format: "PHOTO %@ : %.1f × %.1f mm, proportions %.3f / %.3f", a.title.isEmpty ? a.artist : a.title, w, h, w / h, src.width / src.height))
        if !a.noFrontText {
        drawFrontTitle(a, x: fx + 3, y: o.y + h + 4, w: frontW - 7,
                       titleColor: .white, artistColor: a.noirEtBlanc ? .white : orange, yearColor: a.noirEtBlanc ? .white : color(0xbdbdbd))
        }
    } else {
        print("image introuvable : \(a.image)")
    }

    // dos (tranche) : texte noir sur orange, partie noire en bas avec le logo i! en blanc
    // logo i! juste sous la partie orange (4 mm d'écart)
    drawMark(centerX: o.x + flapW + spineW / 2, centerY: o.y + cardH - blackH + 4 + 6, height: 12)
    if let cat = a.catalog {   // numéro du disque sous le logo, comme sur le vinyle
        // tourné d'un quart de tour : se lit dans le sens de la tranche
        drawRotated(NSAttributedString(string: cat, attributes: vinylAttrs(10, .white)),
                    in: mmRect(o.x + flapW, o.y + cardH - blackH + 4 + 12 + 2, spineW, 16), ctx: ctx)
    }
    // texte de la tranche : sur une ligne si possible (taille réduite jusqu’à 5 pt), sinon sur deux
    let spineLen = M(cardH - blackH - 4)
    var spSize: CGFloat = a.spineMaxSize
    while spSize > 5.0 && NSAttributedString(string: a.spine, attributes: [.font: font(condBold, spSize)]).size().width > spineLen { spSize -= 0.1 }
    let spine = NSAttributedString(string: a.spine, attributes: [
        .font: font(condBold, spSize), .foregroundColor: a.noirEtBlanc ? NSColor.white : noir, .paragraphStyle: paraStyle(.center)])
    drawRotated(spine, in: mmRect(o.x + flapW, o.y + 2, spineW, cardH - blackH - 4), ctx: ctx)

    // rabat : liste des morceaux, en noir sur orange
    if a.flapBlocks {
        // les blocs se suivent, tous à la hauteur de la partie orange de la tranche
        flapSize = 6.6
        var pos = o.y + 4
        for block in a.flap {
            // « Face A » puis les titres en dessous, avec un petit alinéa
            let t = NSMutableAttributedString()
            let lines = block.components(separatedBy: "\n")
            for (j, l) in lines.enumerated() {
                let ps = NSMutableParagraphStyle()
                ps.firstLineHeadIndent = j == 0 ? 0 : M(0.9)
                ps.headIndent = j == 0 ? 0 : M(0.9)
                t.append(flapLine(l + (j == lines.count - 1 ? "" : "\n"), color: .white, style: ps))
            }
            let len = t.boundingRect(with: CGSize(width: 1000, height: 1000), options: [.usesLineFragmentOrigin]).width / mmPt
            drawRotated(t, in: mmRect(o.x + 1.5, pos, flapW - 3, len + 1), ctx: ctx)
            pos += len + 6
        }
    } else {
    fitFlap(a.flap, len: cardH - 6, maxSize: a.flapMaxSize)
    let flapText = NSMutableAttributedString()
    for (k, line) in a.flap.enumerated() {
        flapText.append(flapLine(line + (k == a.flap.count - 1 ? "" : "\n"), color: .white,
                                 style: paraStyle(.center, before: k == 0 ? 0 : flapSize * 1.2)))   // une ligne sautée entre les faces
    }
    drawRotated(flapText, in: mmRect(o.x + 1.5, o.y + 3, flapW - 3, cardH - 6), ctx: ctx)
    }
}
ctx.endPDFPage()

// ----- Verso -----
beginPage()
var report: [String] = []
for (i, a) in albums.enumerated() {
    let o = cardOrigin(i, verso: true)
    // intérieur : romain pour intertitres, titres et noms ; italique pour le reste (comme le verso du disque)
    regular = a.policeItalique ?? "HelveticaNeue"; bold = a.policeRomain ?? "HelveticaNeue-Bold"; condBold = a.policeRomain ?? "HelveticaNeue-CondensedBold"
    let ink: NSColor = a.noirEtBlanc ? .black : (a.insideInk ?? (a.impulse ? .white : color(0x1a1a1a)))
    let acc: NSColor = a.noirEtBlanc ? .black : (a.impulse ? color(0xF26522) : (a.insideAccent ?? a.accent))
    if a.impulse {
        (a.noirEtBlanc ? NSColor.white : color(0x111111)).setFill()
        ctx.fill(mmRect(o.x, o.y, cardW, cardH))   // pas de débord (2026-12-14)
    } else {
        // fond de la couleur de l'extérieur (débord de 1,5 mm, comme pour Impulse!)
        a.bg.setFill()
        ctx.fill(mmRect(o.x, o.y, cardW, cardH))   // pas de débord (2026-12-14)
        // pas de cadre de découpe (sa décision du 2026-12-12)
    }
    // traits fins des plis, à l'intérieur (orange pour Impulse!, couleur du titre pour les autres)
    ctx.setStrokeColor((a.noirEtBlanc ? NSColor.black : (a.impulse ? color(0xF26522) : a.accent)).cgColor)
    ctx.setLineWidth(0.25)
    for fx in [frontW, frontW + spineW] { tick(o.x + fx, o.y, o.y + cardH) }
    ctx.strokePath()
    // repères de pliage hors de la jaquette, aux mêmes endroits qu'au recto : les deux faces gardent les mêmes marges
    ctx.setStrokeColor(color(0x606060).cgColor)
    ctx.setLineWidth(0.4)
    for fx in [frontW, frontW + spineW] {
        tick(o.x + fx, o.y - 4.5, o.y - 2)
        tick(o.x + fx, o.y + cardH + 2, o.y + cardH + 4.5)
    }
    ctx.strokePath()
    if a.impulse {   // pastille Impulse! stéréo au milieu, dans le rectangle vide entre les plis (7 % plus petite)
        drawStereoLabel(cx: o.x + frontW + spineW / 2, cy: o.y + cardH / 2, d: (spineW - 1.5) * 0.93, number: a.catalog, dir: imgDir, nb: a.noirEtBlanc)
        if a.noirEtBlanc {   // fin contour noir : le disque blanc reste visible sur le fond blanc
            let d = (spineW - 1.5) * 0.93
            ctx.setStrokeColor(NSColor.black.cgColor); ctx.setLineWidth(0.3)
            ctx.strokeEllipse(in: mmRect(o.x + frontW + spineW / 2 - d / 2, o.y + cardH / 2 - d / 2, d, d))
        }
    } else {   // logo Dolby au même endroit (albums qui ne sont pas Impulse!) ; le logo du label n'est plus que sur la tranche (2026-12-16)
        drawInsideDolby(cx: o.x + frontW + spineW / 2, cy: o.y + cardH / 2, ink: ink)
    }
    // intérieur de la face avant (gauche) puis du dos et du rabat (droite)
    // ligne « Composition … » : sortie du texte et placée en bas de la page intérieure
    var composer: String? = nil
    var blocks = a.inside
    if let k = blocks.firstIndex(where: { if case .p(let t) = $0 { return (t.hasPrefix("Composition") || t.hasPrefix("Composed by")) }; return false }) {
        if case .p(let t) = blocks[k] { composer = t }
        blocks.remove(at: k)
    }
    // infos d'enregistrement en bas de page (sans l'intitulé artiste — titre), avant « Composition »
    var bottomInfo: String? = nil
    if a.infoBottom, blocks.count > 1, case .h = blocks[0], case .p(let t) = blocks[1] {
        bottomInfo = t
        blocks.removeFirst(2)
    }
    let bottomText = NSMutableAttributedString()
    if let t = bottomInfo {
        bottomText.append(NSAttributedString(string: t, attributes: [.font: font(regular, 6.2), .foregroundColor: ink, .paragraphStyle: paraStyle()]))
    }
    if let c = composer {
        bottomText.append(NSAttributedString(string: (bottomText.length > 0 ? "\n" : "") + c, attributes: [
            .font: font(regular, 6.2), .foregroundColor: ink, .paragraphStyle: paraStyle(before: bottomText.length > 0 ? 3 : 0)]))
    }
    let bottomH = bottomText.length == 0 ? 0 : bottomText.boundingRect(with: CGSize(width: M(frontW - 5), height: 1000), options: [.usesLineFragmentOrigin]).height / mmPt
    let col1 = mmRect(o.x + 3, o.y + 3, frontW - 5, cardH - 6 - (bottomH == 0 ? 0 : bottomH + 2))
    let col2 = mmRect(o.x + frontW + spineW + 1.5, o.y + 3, flapW - 3, cardH - 10)
    // taille la plus grande qui tient ; on essaie avec et sans saut de colonne avant « Source du son »
    func best(_ brk: Bool) -> CGFloat? {
        var sz: CGFloat = 7.0
        while sz >= 4.6 {
            if flow(insideText(blocks, size: sz, accent: acc, ink: ink, breakSource: brk), into: [col1, col2], draw: false) { return sz }
            sz -= 0.1
        }
        return nil
    }
    let withBreak = best(true), noBreak = best(false)
    let useBreak = (withBreak ?? 0) >= (noBreak ?? 0)
    let fits = (useBreak ? withBreak : noBreak) != nil
    let size = (useBreak ? withBreak : noBreak) ?? 4.6
    flow(insideText(blocks, size: size, accent: acc, ink: ink, breakSource: useBreak), into: [col1, col2], draw: true)
    // logo Dolby sur le rabat intérieur, juste sous la Source (sa demande du 2026-12-11) : Impulse! seulement ;
    // pour les autres labels, il est au milieu de l'intérieur, à la place du logo du label (sa demande du 2026-12-16)
    if a.impulse {
        let col2Bottom = lastColumnBottom(insideText(blocks, size: size, accent: acc, ink: ink, breakSource: useBreak), into: [col1, col2])
        drawDolby(x: col2.minX, y: col2.minY + col2Bottom + (col2Bottom > 0 ? M(2.2) : 0), height: M(2.6), color: ink, ctx: ctx)
    }
    if bottomH > 0 {
        bottomText.draw(with: mmRect(o.x + 3, o.y + cardH - 3 - bottomH, frontW - 5, bottomH + 1), options: [.usesLineFragmentOrigin])
    }
    let dH: CGFloat = 2.6
    // logo Dolby : déplacé sur le rabat extérieur (sa demande du 2026-12-10)
    report.append("\(a.title) : corps \(String(format: "%.1f", size)) pt\(fits ? "" : " — DÉBORDE")")
}
ctx.endPDFPage()
ctx.closePDF()
report.forEach { print($0) }
photos.forEach { print($0.replacingOccurrences(of: "\n", with: " ")) }
print("PDF écrit : \(outPath)")
