# jcard-cassette — skill de jaquettes de cassettes

Skill au format ouvert « Agent Skills » (fichier `SKILL.md`), utilisable par Claude Code, pi, OpenCode
et tout agent qui lit ce format, avec n'importe quel modèle (Claude, Gemma 4, Qwen 3…).
Le modèle n'écrit jamais de code : il cherche les pochettes avec `bin/pochette` (Wikipedia / Commons, iTunes,
Deezer, Cover Art Archive), l'utilisateur choisit sur une planche numérotée, puis le modèle
remplit un fichier JSON et lance `jcard.sh`, qui fait tout (traduction anglaise, PDF, contrôle d'impression)
et lui dit quoi corriger. Sortie : les deux PDF seulement (français et anglais).

## Prérequis

Un Mac sous macOS 12 ou plus. C'est tout.

## Installer (copier le dossier entier `jcard-cassette`)

| Agent | Dossier |
|---|---|
| Claude Code | `~/.claude/skills/jcard-cassette/` |
| pi et OpenCode | `~/.agents/skills/jcard-cassette/` (lu par les deux) |
| pi dans sandvault | le même chemin, mais dans le dossier personnel de l'utilisateur du bac à sable |

Après une modification du skill, recopier le dossier.

## Contenu

- `SKILL.md` : la marche à suivre et les règles (lu par l'agent).
- `REFERENCE.md` : chaque clé du fichier JSON, les outils d'image.
- `jcard.sh` : la commande unique. `assembler.sh` : plusieurs séries en un seul PDF.
- `bin/` : tous les programmes, **déjà compilés** (universels Apple Silicon + Intel, macOS 12 ou plus).
  Rien à installer : ni Xcode, ni Python, ni Homebrew.
- `generateur/jcard.swift`, `outils/*.swift` : les sources de ces programmes (ne pas modifier).
- `outils/` : aussi le contrôle d'impression et le dictionnaire de traduction `traductions.json`.
- `construire.sh` : **maintenance seulement**, recompile `bin/` si on change une source (demande swiftc).
- `ressources/` : logos des labels, pastille Impulse!, polices Libre Caslon Text et EB Garamond (licence OFL).
- `exemple/` : la série 6 complète (JSON + pochettes), qui sert de modèle.

## Vérifications faites à la création (2026-12-14)

- Les 7 séries validées, converties en JSON (`../series-json/`) et refaites avec ce générateur,
  donnent les mêmes pages que les programmes d'origine, en français et en anglais (identiques au pixel
  pour les séries 1 à 4 et 7 ; pour les séries 5 et 6, quelques centaines de pixels d'anticrénelage
  sur les logos des tranches, invisibles à l'œil).
- Testé dans un environnement vide (seulement /bin et /usr/bin, sans Homebrew ni langue réglée) : tout marche.
- Testé avec les erreurs typiques d'un modèle : JSON mal écrit, clé manquante, phrase non traduite,
  espaces ordinaires et `\n` au lieu des caractères spéciaux → message clair ou résultat identique.
