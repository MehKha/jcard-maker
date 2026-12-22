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
| `bg` | Fond de toute la jaquette (extérieur et intérieur). Mesuré sur la pochette. Pochette sans couleur forte : `"#f4f2ec"` (crème). |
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
| `spineMark` | — | Logo du label, peint d'une couleur : `blue-note.png`, `atlantic-fan.png`, `columbia-line.png`, `prestige.png`, `riverside.png` (dans `SKILL/ressources/logos/`). |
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

## Outils (déjà compilés dans `SKILL/bin/`, à lancer directement)

    SKILL/bin/couleur-moyenne ma-serie/pochettes/blue-train.jpg 20 1000 300 1330

| Outil | Usage | Rôle |
|---|---|---|
| `pochette chercher` | `pochette chercher "Artiste" "Titre" "BLP 1577" dossier/nom` | Cherche la pochette dans Wikipedia / Commons, iTunes, Deezer et le Cover Art Archive → planche numérotée `nom-choix.png` et images dans `nom-choix/`. |
| `pochette choisir` | `pochette choisir dossier/nom 3` | Enregistre l'image n° 3 choisie par l'utilisateur → `nom.jpg`. |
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

Plusieurs séries en un seul fichier à imprimer : `zsh SKILL/assembler.sh tout.pdf s1.pdf s2.pdf …`
(contrôle d'impression lancé automatiquement).
