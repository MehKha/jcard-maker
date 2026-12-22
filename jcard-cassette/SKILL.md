---
name: jcard-cassette
description: Fabrique des jaquettes de cassettes audio (J-card) pour des albums (jazz surtout) à partir d'un fichier JSON — 4 jaquettes par feuille A4 recto verso, PDF français et anglais et contrôle d'impression automatique. À utiliser quand on demande des jaquettes, des J-cards ou des pochettes de cassettes pour des disques.
---

# Jaquettes de cassettes (J-card)

Dans ce document, **SKILL** = le dossier qui contient ce fichier `SKILL.md`.
Il faut seulement un Mac sous **macOS 12 ou plus**. **Rien à installer** : tous les programmes sont déjà
compilés dans `SKILL/bin/` (Apple Silicon et Intel) ; ni Xcode, ni Python, ni Homebrew. `zsh` et `curl` sont fournis avec macOS.

## Le principe : tu n'écris jamais de code

1. Tu écris **un fichier JSON** qui décrit 4 albums (modèle : `SKILL/exemple/serie-exemple.json`).
2. Tu lances **une seule commande** :

       zsh SKILL/jcard.sh /chemin/ma-serie.json

3. Tu lis ce qu'elle affiche, tu corriges le JSON si besoin, tu relances la même commande.

Ne modifie JAMAIS `SKILL/generateur/jcard.swift`, `SKILL/bin/` ni les outils : la mise en page est validée et contrôlée.
N'essaie pas de compiler quoi que ce soit.

## Format (fixe, ne jamais le changer)

- Jaquette : rabat 21 mm + tranche 13 mm + face 64 mm = **98 × 102 mm**, sans débord ni traits de coupe.
- 4 jaquettes par feuille A4 (2 × 2). **Toujours 4 albums par fichier** : avec moins, le contrôle échoue.
- La pochette est **toujours carrée, 64 × 64 mm** (le générateur s'en charge).
- Impression recto verso, retournement sur le bord long, taille réelle 100 %.

## Marche à suivre

1. **Dossier de travail** : `ma-serie/` avec un sous-dossier `pochettes/`. Le fichier JSON va dans `ma-serie/`.
2. **Informations de chaque album** — Wikipedia anglais, en texte brut :

       curl -sL "https://en.wikipedia.org/w/index.php?title=Blue_Train_(album)&action=raw"

   Relever : faces A et B, durées, compositeurs, musiciens (Personnel), production, dates et lieu
   d'enregistrement, date de sortie, label et **numéro du vinyle d'origine**. Ne jamais inventer :
   ce qui est incertain n'est pas écrit.
3. **Pochettes : plusieurs sources, et c'est l'utilisateur qui choisit.** Pour chacun des 4 albums
   (artiste, titre, **numéro du vinyle d'origine** ; `""` si le numéro est inconnu) :

       SKILL/bin/pochette chercher "John Coltrane" "Blue Train" "BLP 1577" ma-serie/pochettes/blue-train

   La commande cherche dans Wikipedia / Wikimedia Commons, iTunes, Deezer et le Cover Art Archive (moins d'une minute
   par album), puis fait une planche numérotée : `ma-serie/pochettes/blue-train-choix.png`.
   - Regarder chaque planche si tu peux lire les images.
   - **Donner à l'utilisateur le chemin complet des 4 planches, puis S'ARRÊTER et lui demander un numéro par album.**
     Tu peux en conseiller un, avec la raison en quelques mots (fidèle à la pochette d'origine, nette, sans cadre ni
     texte ajouté par une réédition), mais ne jamais choisir à sa place, sauf s'il le demande.
   - Recopier les lignes `ATTENTION` (une source n'a pas répondu).
   - Enregistrer son choix, album par album :

         SKILL/bin/pochette choisir ma-serie/pochettes/blue-train 3

     → `ma-serie/pochettes/blue-train.jpg`, à mettre dans `"image"`. Pour changer d'avis : relancer avec un autre numéro.
   - Si aucune ne lui plaît, il peut donner sa propre image : mettre son chemin dans `"image"`.
4. **Couleurs** (style classique) : les mesurer sur la pochette choisie (voir REFERENCE.md, « Outils »).
5. **Écrire le JSON** en copiant l'exemple. Chaque clé est expliquée dans `SKILL/REFERENCE.md`.
6. **Lancer** `zsh SKILL/jcard.sh ma-serie/ma-serie.json` et traiter chaque message (tableau ci-dessous).
7. **Livrer** `ma-serie.pdf` (français) et `ma-serie-en.pdf` (anglais), avec deux listes courtes
   « Vérifié » / « Pas vérifié », et rappeler : **une feuille d'essai d'abord** (100 %, sans ajustement,
   recto verso bord long).

## Ce que dit jcard.sh, et quoi faire

| Message | Action |
|---|---|
| `ERREUR : …` | Le JSON est mal écrit ou une clé manque : corriger exactement ce qui est indiqué. |
| `ATTENTION : 3 album(s) seulement` | Ajouter des albums jusqu'à 4. |
| `À TRADUIRE (album N) : …` | Ajouter la phrase et sa traduction dans `"traductions"` du JSON (voir REFERENCE.md). Si c'est un titre ou un nom propre, ignorer. |
| `… : corps 5.0 pt` | Texte intérieur très petit : raccourcir, ou passer un bloc sur le rabat avec `hb` / `pb`. |
| `DÉBORDE` | Le texte intérieur ne tient pas : raccourcir ou utiliser `hb` / `pb`. |
| `KO : une photo n'est pas carrée` | Ne devrait pas arriver : vérifier l'image. |
| `KO marges` / `KO taille` | Il manque des albums (4 obligatoires). Ne jamais toucher au générateur. |
| `KO français restant` | Comme `À TRADUIRE`. |
| `TOUT EST OK` puis `TERMINÉ` | Livrer. |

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

Tout le détail (chaque clé, outils d'image, assemblage de plusieurs séries) : `SKILL/REFERENCE.md`.
