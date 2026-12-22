#!/bin/zsh
# Contrôle OBLIGATOIRE avant de livrer un PDF de jaquettes à imprimer (leçons du tirage raté du 2026-12-11).
# Usage : zsh outils/controle-impression.sh <fichier.pdf> [<fichier.pdf> …]
# Tout doit être « OK ». Sinon, ne pas livrer.
cd "${0:A:h}/.." || exit 1
# langue fixée : sans elle, dans un environnement vide, la recherche des accents se trompe (octet par octet)
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8
B="bin"   # programmes déjà compilés (macOS 12 ou plus, Apple Silicon et Intel) : rien à installer
for t in marges tailles texte transparence; do [ -x "$B/$t" ] || { echo "programme manquant : $B/$t"; exit 1; }; done
ko=0
for pdf in "$@"; do
  echo "=== $pdf ($(stat -f '%Sm' -t '%d/%m %H:%M:%S' "$pdf"))"
  # 1. marges : toutes les pages identiques (à 0,2 mm près), rien à moins de 3,5 mm des bords gauche/droit
  m=$("$B/marges" "$pdf" 2>/dev/null)
  echo "$m" | awk '{g=$10; d=$12; h=$14; b=$16; if (NR==1) {g0=g; d0=d; h0=h; b0=b}
      if (g-g0>0.2||g0-g>0.2||d-d0>0.2||d0-d>0.2||h-h0>0.2||h0-h>0.2||b-b0>0.2||b0-b>0.2) bad=1
      if (g<3.5||d<3.5) near=1} END {
      if (bad) print "  KO marges : pages différentes (recto ≠ verso ?)"; else print "  OK marges identiques sur " NR " pages : " g0 " / " d0 " / " h0 " / " b0 " mm";
      if (near) print "  KO : contenu à moins de 3,5 mm du bord de la feuille (zone non imprimable)"; exit (bad||near)}' || ko=1
  # 2. taille de chaque jaquette imprimée : 98 × 102 mm exactement, SANS débord (2026-12-14 : avec le débord de 1,5 mm,
  #    la couleur faisait 101 × 105 mm, il a coupé au bord de la couleur et les jaquettes n'entraient plus dans les boîtiers, 13 € perdus)
  n=$("$B/tailles" "$pdf" 2>/dev/null | grep -o "[0-9.]* × [0-9.]*" | sort | uniq -c)
  if [ -n "$n" ] && ! echo "$n" | grep -v -q -E "^ *[0-9]+ 98\.0 × 102\.[01]$"; then echo "  OK taille : toutes les jaquettes font 98 × 102 mm"; echo "$n"; else echo "  KO taille (attendu 98 × 102 mm) :"; echo "$n"; ko=1; fi
  # 3. aucune transparence
  tr=$("$B/transparence" "$pdf")
  if echo "$tr" | grep -E "SMask|opacité|fusion" | grep -qv ": 0$"; then echo "  KO transparence :"; echo "$tr"; ko=1; else echo "  OK aucune transparence"; fi
  # 4. version anglaise : pas de français restant (hors noms propres connus)
  case "$pdf" in *-en.pdf)
    fr=$("$B/texte" "$pdf" 2>/dev/null | grep -E "(^|[^[:alpha:]'’-])[a-zà-ÿ'’-]*[éèêàçôûîœ]|[«»]|\b(Édition|Première|Enregistré|Sorti|Durée|Composition|Face [AB]|sauf|chez|batterie|contrebasse)\b" | grep -v -E "Prévert|Olé")
    if [ -z "$fr" ]; then echo "  OK pas de français"; else echo "  KO français restant :"; echo "$fr"; ko=1; fi;;
  esac
  # 5. numéros Impulse! mono (A-xx) interdits : toujours le numéro stéréo AS-xx
  if "$B/texte" "$pdf" 2>/dev/null | grep -q -E "\(A-[0-9]+\)"; then echo "  KO numéro mono (A-xx) trouvé"; ko=1; else echo "  OK numéros stéréo"; fi
done
[ $ko = 0 ] && echo "TOUT EST OK — rappeler quand même la feuille d'essai (100 %, sans ajustement, bord long)" || echo "ÉCHEC — ne pas livrer"
exit $ko
