#!/bin/zsh
# preparer.sh — skill léger : prépare en UNE commande les albums d'une série.
#   Pochettes (Cover Art Archive), couleurs automatiques, label et numéro du vinyle d'origine (MusicBrainz),
#   texte utile de Wikipedia (infobox, morceaux, musiciens) ; affiche les valeurs à recopier dans le JSON.
# Usage : zsh /chemin/du/skill/preparer.sh DOSSIER "Artiste" "Titre" ["Artiste" "Titre" …]
# Rien à installer : le programme est déjà compilé dans bin/ (macOS 12 ou plus, Apple Silicon et Intel).
emulate -L zsh
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8
SKILL=${0:A:h}
B="$SKILL/bin"
if [[ ! -x $B/preparer ]]; then print "PROGRAMME MANQUANT : $B/preparer (recopier le dossier du skill en entier)"; exit 1; fi
if (( $# < 3 || ($# - 1) % 2 != 0 )); then
  print "usage : zsh $0 DOSSIER \"Artiste\" \"Titre\" [\"Artiste\" \"Titre\" …]"
  print "exemple : zsh $0 ma-serie \"John Coltrane\" \"Blue Train\" \"Miles Davis\" \"'Round About Midnight\""
  exit 1
fi
# messages techniques du système (sans rapport) écartés : le programme écrit tout ce qui compte sur la sortie normale
"$B/preparer" "$@" 2>/dev/null
