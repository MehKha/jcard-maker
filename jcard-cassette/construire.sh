#!/bin/zsh
# construire.sh — POUR LA MAINTENANCE SEULEMENT : recompile les programmes du dossier bin/ à partir des sources.
# L'utilisation normale du skill n'en a PAS besoin (bin/ est fourni tout compilé).
# Nécessite swiftc (outils en ligne de commande Xcode). Programmes « universels » : Apple Silicon + Intel, macOS 12 ou plus.
emulate -L zsh
SKILL=${0:A:h}
T="${TMPDIR:-/tmp}/jcard-construire"; mkdir -p "$T/mc" "$SKILL/bin"
sources=("$SKILL/generateur/jcard.swift" "$SKILL"/outils/*.swift)
ko=0
for src in $sources; do
  nom=${src:t:r}
  for arch in arm64 x86_64; do
    swiftc -O -target $arch-apple-macos12.0 -module-cache-path "$T/mc" -o "$T/$nom-$arch" "$src" 2>"$T/$nom-$arch.log"
    if [[ ! -x $T/$nom-$arch ]]; then print "ÉCHEC $nom ($arch)"; grep "error:" "$T/$nom-$arch.log" | grep -v xcrun_db; ko=1; fi
  done
  if [[ -x $T/$nom-arm64 && -x $T/$nom-x86_64 ]]; then
    lipo -create -output "$SKILL/bin/$nom" "$T/$nom-arm64" "$T/$nom-x86_64" && print "ok $nom"
  fi
  rm -f "$T/$nom-arm64" "$T/$nom-x86_64"
done
exit $ko
