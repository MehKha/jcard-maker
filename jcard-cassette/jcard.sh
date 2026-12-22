#!/bin/zsh
# jcard.sh — fabrique les jaquettes d'une série de 4 albums :
#   PDF français + PDF anglais, contrôle d'impression.
# Usage : zsh /chemin/du/skill/jcard.sh /chemin/serie.json
# Sorties, à côté du fichier JSON : serie.pdf et serie-en.pdf, rien d'autre
# (le fichier de travail serie-en.json est effacé à la fin ; pas d'images PNG : décision du 2026-12-16).
# Rien à installer : les programmes sont déjà compilés dans bin/ (il faut seulement macOS 12 ou plus et zsh).
emulate -L zsh
# langue fixée : sans elle, dans un environnement vide, la recherche des accents se trompe (octet par octet)
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8
SKILL=${0:A:h}
if (( $# != 1 )) || [[ ! -f $1 || $1 != *.json ]]; then
  print "usage : zsh $0 /chemin/serie.json"; exit 1
fi
J=${1:A}; BASE=${J:r}
B="$SKILL/bin"   # programmes déjà compilés (macOS 12 ou plus, Apple Silicon et Intel) : rien à installer
for t in jcard traduire marges tailles texte transparence; do
  if [[ ! -x $B/$t ]]; then print "PROGRAMME MANQUANT : $B/$t (recopier le dossier du skill en entier)"; exit 1; fi
done
# le fichier de travail anglais est effacé à la fin, quoi qu'il arrive : seuls les deux PDF restent
trap 'rm -f -- "$BASE-en.json"' EXIT

print "== 1. Traduction anglaise"
"$B/traduire" "$J" "$BASE-en.json" "$SKILL/outils" || exit 1

ko=0
for L in "" "-en"; do
  print "\n== 2. PDF ${BASE:t}$L.pdf"
  out=$("$B/jcard" "$BASE$L.json" "$BASE$L.pdf" "$SKILL/ressources" 2>/dev/null)
  print -r -- "$out"
  if [[ $out == *ERREUR* || ! -f $BASE$L.pdf ]]; then print "ÉCHEC : corriger le fichier JSON (message ci-dessus) puis relancer"; exit 1; fi
  if [[ $out == *DÉBORDE* ]]; then print "KO : un texte intérieur ne tient pas (voir « DÉBORDE ») → raccourcir ou utiliser hb/pb"; ko=1; fi
  if print -r -- "$out" | grep "^PHOTO" | grep -qv "64.0 × 64.0 mm, proportions 1.000 / 1.000"; then
    print "KO : une photo n'est pas carrée 64 × 64 mm ou est déformée"; ko=1
  fi
done

print "\n== 3. Contrôle d'impression"
zsh "$SKILL/outils/controle-impression.sh" "$BASE.pdf" "$BASE-en.pdf" || ko=1

if (( ko )); then
  print "\nÉCHEC — ne pas livrer : corriger ce qui est marqué KO ou À TRADUIRE, puis relancer la même commande."
else
  print "\nTERMINÉ — à livrer : ${BASE:t}.pdf (français) et ${BASE:t}-en.pdf (anglais)."
  print "Rappeler : feuille d'essai d'abord, taille réelle 100 %, sans ajustement, recto verso retournement bord long."
fi
exit $ko
