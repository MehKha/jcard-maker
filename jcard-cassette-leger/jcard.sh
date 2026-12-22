#!/bin/zsh
# jcard.sh — skill léger : fabrique les jaquettes d'une série de 4 albums :
#   contrôle du texte français, PDF français + PDF anglais, contrôle d'impression.
# Usage : zsh /chemin/du/skill/jcard.sh /chemin/serie.json
# Sorties, à côté du fichier JSON : serie.pdf et serie-en.pdf, rien d'autre.
# N'affiche que les problèmes et le compte rendu (peu de jetons pour un petit modèle) ; tout afficher : JCARD_DETAIL=1.
# Rien à installer : les programmes sont déjà compilés dans bin/ (il faut seulement macOS 12 ou plus et zsh).
emulate -L zsh
# langue fixée : sans elle, dans un environnement vide, la recherche des accents se trompe (octet par octet)
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8
SKILL=${0:A:h}
if (( $# != 1 )) || [[ ! -f $1 || $1 != *.json ]]; then
  print "usage : zsh $0 /chemin/serie.json"; exit 1
fi
J=${1:A}; BASE=${J:r}
B="$SKILL/bin"
for t in jcard verifier traduire marges tailles texte transparence; do
  if [[ ! -x $B/$t ]]; then print "PROGRAMME MANQUANT : $B/$t (recopier le dossier du skill en entier)"; exit 1; fi
done
# fichiers de travail, effacés quoi qu'il arrive : les PDF ne prennent leur nom définitif que si tout est OK
T="$BASE-provisoire"
trap 'rm -f -- "$BASE-en.json" "$T.pdf" "$T-en.pdf"' EXIT
detail() { [[ -n $JCARD_DETAIL ]] && print -r -- "$1"; return 0; }
echec() {
  print "\nÉCHEC : aucun nouveau PDF (un PDF plus ancien n'est pas à jour). Recopier les lignes ci-dessus à l'utilisateur et s'arrêter là : ne pas modifier le fichier JSON soi-même."
  exit 1
}

out=$("$B/verifier" "$J" 2>/dev/null) || { print -r -- "$out"; echec; }
detail "$out"
out=$("$B/traduire" "$J" "$BASE-en.json" "$SKILL/outils" 2>/dev/null); r=$?
detail "$out"
if (( r )) || print -r -- "$out" | grep -q "À TRADUIRE"; then print -r -- "$out" | grep -E "ERREUR|À TRADUIRE|mal écrit"; echec; fi

for L in "" "-en"; do
  out=$("$B/jcard" "$BASE$L.json" "$T$L.pdf" "$SKILL/ressources" 2>/dev/null)
  detail "$out"
  if [[ $out == *ERREUR* || ! -f $T$L.pdf ]]; then print -r -- "$out" | grep -E "ERREUR|introuvable|INTROUVABLE"; echec; fi
  if [[ $out == *DÉBORDE* ]]; then print -r -- "$out" | grep "DÉBORDE"; print "KO : ce texte intérieur est trop long pour la jaquette"; echec; fi
  if print -r -- "$out" | grep "^PHOTO" | grep -qv "64.0 × 64.0 mm, proportions 1.000 / 1.000"; then print "KO : une photo n'est pas carrée 64 × 64 mm ou est déformée"; echec; fi
done
out=$(zsh "$SKILL/outils/controle-impression.sh" "$T.pdf" "$T-en.pdf"); r=$?
detail "$out"
if (( r )); then print -r -- "$out" | grep -A3 "KO"; echec; fi
mv -f -- "$T.pdf" "$BASE.pdf" && mv -f -- "$T-en.pdf" "$BASE-en.pdf" || { print "KO : impossible d'écrire les PDF"; echec; }

print "TOUT EST OK. Compte rendu à donner à l'utilisateur :"
print -- "- PDF français : $BASE.pdf"
print -- "- PDF anglais : $BASE-en.pdf"
print -- "- Vérifié par le programme : textes français complets, marges, taille 98 × 102 mm, aucune transparence, pas de français dans le PDF anglais."
print -- "- Pas vérifié : le résultat imprimé."
notes=$("$B/verifier" --notes "$J" 2>/dev/null)
# couleurs : dans la liste À VÉRIFIER, que le petit modèle recopie en entier (essai du 2026-12-17 : ailleurs, il les oubliait)
grep -q '"impulse": *false' "$J" && notes="- Couleurs : choisies par le programme d'après les pochettes, personne ne les a regardées. Pour en changer une : dire l'album et la couleur de fond voulue.${notes:+
$notes}"
[[ -n $notes ]] && print -- "- À VÉRIFIER par l'utilisateur (recopier toutes les lignes) :\n$(print -r -- "$notes" | sed 's/^/  /')"
print -- "- Avant d'imprimer : une feuille d'essai d'abord, taille réelle 100 %, sans ajustement, recto verso retournement bord long."
grep -q '"Source"' "$J" || print -- "- Finir par cette question : « Quelle est la source de chaque album (CD, SACD ou fichier écouté) ? Sans réponse, la jaquette n'en parle pas. »"
