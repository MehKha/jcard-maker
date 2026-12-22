#!/bin/zsh
# corriger.sh — skill léger : fait UNE correction demandée par l'utilisateur dans le JSON d'une série.
# Usage : zsh /chemin/du/skill/corriger.sh serie.json "ancien texte" "nouveau texte"
#         zsh /chemin/du/skill/corriger.sh serie.json --fond N "#rrggbb"
#         zsh /chemin/du/skill/corriger.sh serie.json --source N "texte français" "texte anglais"
emulate -L zsh
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8
B="${0:A:h}/bin/corriger"
if [[ ! -x $B ]]; then print "PROGRAMME MANQUANT : $B (recopier le dossier du skill en entier)"; exit 1; fi
"$B" "$@" 2>/dev/null
