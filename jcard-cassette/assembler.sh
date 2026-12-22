#!/bin/zsh
# assembler.sh — réunit plusieurs PDF de séries en un seul fichier, puis lance le contrôle d'impression.
# Usage : zsh /chemin/du/skill/assembler.sh sortie.pdf serie1.pdf serie2.pdf …
emulate -L zsh
# langue fixée : sans elle, dans un environnement vide, la recherche des accents se trompe (octet par octet)
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8
SKILL=${0:A:h}
if (( $# < 3 )); then print "usage : zsh $0 sortie.pdf serie1.pdf serie2.pdf …"; exit 1; fi
B="$SKILL/bin"   # programme déjà compilé : rien à installer
SORTIE=${1:A}; shift
"$B/assemble" "$SORTIE" "${@:A}" 2>/dev/null || { print "ÉCHEC de l'assemblage"; exit 1; }
print "assemblé : $SORTIE ($(date '+%H:%M:%S'))"
zsh "$SKILL/outils/controle-impression.sh" "$SORTIE"
