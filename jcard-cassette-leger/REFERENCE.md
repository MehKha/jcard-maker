# Référence du fichier JSON d'une série

Un fichier = une feuille = 4 albums. Squelette :

```json
{
  "serie": "ma-serie",
  "traductions": {
    "Enregistré le 26 juillet 1965 à Juan-les-Pins.": "Recorded on July 26, 1965 in Juan-les-Pins."
  },
  "albums": [ { …album 1… }, { …album 2… }, { …album 3… }, { …album 4… } ]
}
```

`"traductions"` est facultatif : phrases françaises → anglaises que le dictionnaire ne connaît pas
(le script les réclame avec `À TRADUIRE`). La phrase française doit être **exactement** celle du JSON.

## Clés obligatoires de chaque album

| Clé | Exemple | Rôle |
|---|---|---|
| `artist` | `"John Coltrane"` | Artiste (face avant). `\n` pour couper un nom long. |
| `title` | `"Blue Train"` | Titre de l'album (face avant). |
| `year` | `"1958"` | Année de sortie (face avant). |
| `impulse` | `true` / `false` | Style Impulse! ou classique. |
| `image` | `"pochettes/blue-train.jpg"` | Pochette, chemin relatif au fichier JSON (ou absolu). |
| `spine` | `"JOHN COLTRANE   ·   BLUE TRAIN"` | Texte de la tranche, en majuscules. |
| `flap` | `["Face A — … · …", "Face B — … · …"]` | Rabat extérieur : une ligne par face. |
| `inside` | liste de blocs (voir plus bas) | Texte intérieur. |

## Couleurs (style classique) — format `"#rrggbb"`

| Clé | Rôle |
|---|---|
| `bg` | Fond de toute la jaquette (extérieur et intérieur). Mesuré sur la pochette. **Le noir n'est pas de rigueur** : l'utilisateur peut demander une autre couleur (`corriger.sh … --fond`). Pochette sans couleur forte : `"#f4f2ec"` (crème). |
| `fg` | Texte (extérieur). Foncé sur fond clair, clair sur fond foncé. |
| `accent` | Intertitres et traits de pli. Mesuré sur les **lettres** de la pochette. |
| `titleColor` | Titre sur la face avant (en général = `accent`). |
| `insideInk` | Texte intérieur ; à mettre si le fond est foncé (ex. `"#f2f2f2"`). |
| `insideAccent` | Intertitres intérieurs, si différents de `accent`. |
| `spineBg`, `spineFg` | Fond et texte de la tranche, si différents de `bg` / `fg`. |
| `spineTitleColor` | Le titre, dans le texte de la tranche, dans cette couleur (ex. rouge du « olé »). |
| `markColor` | Couleur du logo du label (sinon celle du texte de la tranche). |

## Tranche et logo

| Clé | Défaut | Rôle |
|---|---|---|
| `spineMark` | — | Logo du label, peint d'une couleur : `blue-note.png`, `atlantic-fan.png`, `columbia-line.png`, `prestige.png`, `riverside.png` (dans `ressources/logos/`). |
| `markTurn` | `false` | `true` pour Atlantic et Prestige (logo couché d'un quart de tour). |
| `markScale` | `1` | `0.93` pour Atlantic, Columbia, Blue Note (7 % plus petit). |
| `spineLogo` | — | Logo **en couleur** au lieu de `spineMark` (seulement Blue Note bleu : `blue-note.png`). |
| `catalog` | — | Numéro du vinyle d'origine : `"BLP 1577"`, `"SD 1373"`, `"CL 949"`, `"RLP 12-201"`, `"PRLP 7166"`, Impulse! `"AS-77"`. |
| `spineTexture` | — | `[x, y, largeur, hauteur]` : zone de la pochette (pixels) répétée sur la tranche (trame d'Olé). |
| `spineMaxSize` | `7.2` | Taille maximale du texte de la tranche (pt). |
| `catalogSize` | `7` | Taille du numéro (pt). |
| `flapMaxSize` | `7.2` | Taille maximale du texte du rabat (pt). |

## Recadrage de la pochette (toujours carrée sur la jaquette)

| Clé | Défaut | Rôle |
|---|---|---|
| `topCut` | `0` | Part de la hauteur retirée en haut (ex. `0.11` = 11 %) pour enlever un logo ou un bandeau de réédition. |
| `cropAnchor` | `0.5` | Si l'image est plus haute que large : `0` garde le haut, `1` garde le bas. |
| `cropX` | `0.5` | Si l'image est plus large que haute : `0` garde la gauche, `1` garde la droite (texte à droite). |
| `trim` | `true` | Retire les bandes unies blanches ou noires du bord. `false` si la pochette a un bord voulu. |

## Autres réglages

| Clé | Défaut | Rôle |
|---|---|---|
| `noFrontText` | `false` | `true` : pas de titre/artiste/année sous la photo (mettre l'année au bout de `spine`). Seulement si l'utilisateur le demande. |
| `flapBlocks` | `false` | Rabat en blocs séparés (A Love Supreme : `"Face A\nPart I — …"`). |
| `policeRomain`, `policeItalique` | Helvetica | Polices du verso du disque : `"LibreCaslonText-Regular"` / `"LibreCaslonText-Italic"` (Caslon, Atlantic) ou `"EBGaramond-Regular"` / `"EBGaramond-Italic"` (Garamond). Romain : extérieur + intertitres, titres, noms ; italique : le reste de l'intérieur. |
| `noirEtBlanc` | `false` | Extérieur blanc sur noir, intérieur noir sur blanc, sans couleur (A Love Supreme). |
| `note` | — | Remarque libre, ignorée par le générateur. |

## Blocs de `inside` (une seule clé par bloc)

| Bloc | Exemple | Rôle |
|---|---|---|
| `p` | `{"p": "Face A"}` | Paragraphe. `"Face A"` / `"Face B"` deviennent des intertitres de face. `"Composition John Coltrane, sauf indication"` va en bas de page. |
| `t` | `{"t": "1. Blue Train 10:43"}` | Morceau : `numéro. Titre — compositeur durée` (le compositeur est facultatif). |
| `h` | `{"h": "Personnel"}` | Intertitre : `Personnel`, `Production`, `Source`. |
| `m` | `{"m": "Lee Morgan — trompette"}` | Ligne « nom — rôle ». |
| `hb` | `{"hb": "Production"}` | Intertitre en haut de la colonne suivante (rabat intérieur). À éviter pour Production. |
| `pb` | `{"pb": "Enregistré le …\nSorti …\nDurée : 42:05"}` | Paragraphe en haut du rabat intérieur, en entier (bloc des dates qui ne tient pas). |

Ordre type : `{"p": "Composition …"}`, `{"p": "Face A"}`, morceaux `t`, `{"p": "Face B"}`, morceaux `t`,
`{"h": "Personnel"}`, musiciens `m`, `{"h": "Production"}`, lignes `m`, bloc des dates `p` (ou `pb`),
`{"h": "Source"}`, `{"p": "…"}`.

Long personnel en groupes : `{"p": "Plages 1, 4, 5 — septette, 2 mai 1963 : Freddie Hubbard (trompette), …"}`.
Espace insécable : ` ` (ex. `"(prise 7)"`).

## Outils (déjà compilés dans le dossier `bin/` du skill, à lancer avec leur chemin complet)

    bin/couleur-moyenne ma-serie/pochettes/blue-train.jpg 20 1000 300 1330

| Outil | Usage | Rôle |
|---|---|---|
| `preparer` | `preparer DOSSIER "Artiste" "Titre" …` (par `preparer.sh`) | Les 4 albums en une fois : pochettes, couleurs, label, numéro, Wikipedia utile. `preparer --couleurs image` : couleurs seules. |
| `verifier` | `verifier serie.json` (par `jcard.sh`) | Contrôle du texte français : pas d'anglais, rabat complet, dates et durée présentes. |
| `corriger` | `corriger.sh serie.json "ancien" "nouveau"` | Une correction demandée par l'utilisateur ; `--fond N "#rrggbb"` change le fond de l'album N ; `--source N "français" "anglais"` ajoute une Source. |
| `pochette` | `pochette "BLP 1577" sortie.jpg [n]` | Pochette du Cover Art Archive : édition la plus ancienne qui a une image (ou la n-ième de la liste affichée). |
| `couleur-moyenne` | `couleur-moyenne image x0 y0 x1 y1` | Couleur moyenne d'une zone (pixels) → `bg`. |
| `lettres-teinte` | `lettres-teinte image x0 y0 x1 y1 bleu` | Couleur des lettres (`bleu`, `violet`, `vert`, `jaune`, `blanc`) → `accent`. |
| `planche` | `planche sortie.png img1 img2 …` | Planche pour comparer des pochettes. |
| `zoomimg` | `zoomimg image sortie.png x y l h échelle` | Agrandir une zone d'image. |
| `recadre` | `recadre entrée sortie x y largeur hauteur` | Découper (retirer un cadre de réédition). |
| `rogne` | `rogne entrée sortie 3` | Retirer N pixels sur chaque bord. |
| `noir-et-blanc` | `noir-et-blanc entrée sortie.png [seuil]` | Image en gris (ou noir/blanc pur). |
| `efface-rond` | `efface-rond entrée sortie.png cx cy r [uni]` | Effacer une pastille ronde sur fond uni. |
| `efface-rect` | `efface-rect entrée sortie.png x y l h [vertical]` | Effacer un petit texte sur fond uni ou dégradé. |
| `rendpage`, `crop` | `rendpage f.pdf 1 sortie.png 2` | Voir une page du PDF en image. |

Plusieurs séries en un seul fichier à imprimer : `zsh assembler.sh tout.pdf s1.pdf s2.pdf …`
(contrôle d'impression lancé automatiquement).

---

# Règles et modèle (appliqués par `preparer.sh` ; à lire seulement pour une correction à la main)

## Format (fixe, ne jamais le changer)

- Jaquette : rabat 21 mm + tranche 13 mm + face 64 mm = **98 × 102 mm**, sans débord ni traits de coupe.
- 4 jaquettes par feuille A4 (2 × 2). **Toujours 4 albums par fichier** : avec moins, le contrôle échoue.
- La pochette est **toujours carrée, 64 × 64 mm** (le générateur s'en charge).
- Impression recto verso, retournement sur le bord long, taille réelle 100 %.

## Règles de contenu (validées une par une, ne pas les changer)

- Textes de la jaquette **en français** (le PDF anglais est fait automatiquement) ; titres des morceaux tels quels.
- **Face avant** : titre de l'album, puis artiste, puis année (le générateur les place).
- **Tranche** : `"ARTISTE   ·   TITRE"` en majuscules (3 espaces de chaque côté du point).
- **Rabat** : deux lignes, `"Face A — titre · titre"` et `"Face B — titre · titre"`.
- **Intérieur**, dans cet ordre : `Face A` et ses morceaux, `Face B` et ses morceaux, `Personnel`,
  **`Production` juste sous le Personnel**, puis le bloc « Enregistré… / Sorti… / Durée », puis `Source`.
  Si le bloc des dates ne tient pas, l'écrire en `pb` (il passe en entier en haut du rabat intérieur).
- Une ligne « Composition X » (avec « , sauf indication » si besoin) quand un seul compositeur domine :
  elle va en bas automatiquement.
- **Durée** à la fin de la ligne du morceau, après une espace : `"1. Blue Train 10:43"`.
- Compositeur après un tiret cadratin : `"4. I'm Old Fashioned — Jerome Kern, Johnny Mercer 7:58"`.
- Musicien : `"Lee Morgan — trompette"`. Rôles en français : saxophone ténor, contrebasse, batterie…
- Bloc des dates, avec `\n` entre les phrases :
  `"Enregistré le 15 septembre 1957 au Van Gelder Studio, Hackensack (New Jersey).\nSorti en janvier 1958 chez Blue Note (BLP 1577).\nDurée : 42:05"`
- **Impulse!** : numéro toujours **stéréo `AS-xx`**, jamais `A-xx` (le contrôle refuse `(A-xx)`).
- Numéro du vinyle d'origine dans `"catalog"` (sous le logo de la tranche) ET dans « Sorti … (numéro) ».
- Ne pas écrire : genres, « album studio », « Morceaux », guillemets autour des titres, auteurs des notes de pochette, mention de Wikipedia.
- **Source** : seulement si l'utilisateur la donne (sinon pas de rubrique, et la lui demander). Formules :
  « Fichier DSD de l'édition Analogue Productions : SACD hybride CAPA 001 SA (2023), mastérisé par Kevin Gray. »,
  « Première édition en CD : Riverside / Original Jazz Classics OJCCD-231-2 (1987). »
- Si la durée totale de Wikipedia ≠ somme des morceaux : écrire la somme et le signaler à l'utilisateur.
- Ne jamais rien modifier de ce que l'utilisateur a validé sans son accord.

## Deux styles

- **Impulse!** (`"impulse": true`) : noir et orange, logo i! dessiné, pastille « impulse! STEREO AS-xx » au milieu
  de l'intérieur, logo Dolby sous la Source. Couleurs fixes : ne pas mettre `bg`, `fg`, `accent` (ils sont ignorés).
- **Classique** (`"impulse": false`) : couleurs **tirées de la pochette** (fond, texte, accent mesurés),
  logo du label sur la tranche seulement (`spineMark`) : `blue-note.png`, `atlantic-fan.png` (avec `"markTurn": true`),
  `columbia-line.png`, `prestige.png` (avec `"markTurn": true`), `riverside.png`.
  Au milieu de l'intérieur : le logo Dolby (le générateur le place).
  Dans ce skill, `preparer.sh` mesure ces couleurs et choisit le logo : recopier ses valeurs.
  **Le noir n'est pas de rigueur** (il est la règle pour Impulse! seulement) : l'utilisateur peut demander une autre
  couleur de fond (`corriger.sh … --fond`).

## Modèle : un album (le fichier en contient toujours 4)

```json
{"serie": "ma-serie", "albums": [
 {"artist": "Thelonious Monk", "title": "Thelonious Monk Plays Duke Ellington", "year": "1955", "impulse": false,
  "image": "pochettes/thelonious-monk-plays-duke-ellington.jpg",
  "bg": "#e6bc20", "fg": "#141414", "accent": "#5d225f", "titleColor": "#5d225f",
  "spine": "THELONIOUS MONK   ·   THELONIOUS MONK PLAYS DUKE ELLINGTON", "spineMark": "riverside.png", "catalog": "RLP 12-201",
  "flap": ["Face A — It Don't Mean a Thing (If It Ain't Got That Swing) · Sophisticated Lady · I Got It Bad and That Ain't Good · Black and Tan Fantasy",
           "Face B — Mood Indigo · I Let a Song Go Out of My Heart · Solitude · Caravan"],
  "inside": [
   {"p": "Composition Duke Ellington, sauf indication"},
   {"p": "Face A"},
   {"t": "1. It Don't Mean a Thing (If It Ain't Got That Swing) 4:38"}, {"t": "2. Sophisticated Lady 4:27"},
   {"t": "3. I Got It Bad and That Ain't Good 5:52"}, {"t": "4. Black and Tan Fantasy — Bubber Miley, Duke Ellington 3:24"},
   {"p": "Face B"},
   {"t": "5. Mood Indigo — Duke Ellington, Barney Bigard 3:13"}, {"t": "6. I Let a Song Go Out of My Heart 5:40"},
   {"t": "7. Solitude 3:42"}, {"t": "8. Caravan — Juan Tizol, Duke Ellington 5:55"},
   {"h": "Personnel"},
   {"m": "Thelonious Monk — piano"}, {"m": "Oscar Pettiford — contrebasse"}, {"m": "Kenny Clarke — batterie"},
   {"h": "Production"},
   {"m": "Orrin Keepnews — production"}, {"m": "Rudy Van Gelder — prise de son"},
   {"m": "Henri Rousseau — peinture de la pochette (Le Repas du lion)"},
   {"pb": "Enregistré les 21 et 27 juillet 1955 au Van Gelder Studio, Hackensack (New Jersey).\nSorti en décembre 1955 chez Riverside (RLP 12-201).\nDurée : 36:51"}
  ]},
 {…album 2…}, {…album 3…}, {…album 4…}
]}
```

Blocs de `inside` (une seule clé par bloc) : `p` paragraphe (`"Face A"`, `"Face B"` = intertitres de face),
`t` morceau, `h` intertitre (`Personnel`, `Production`, `Source`), `m` ligne « nom — rôle »,
`pb` paragraphe en haut du rabat intérieur (bloc des dates qui ne tient pas), `hb` intertitre en haut du rabat.
