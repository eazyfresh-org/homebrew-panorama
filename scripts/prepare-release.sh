#!/bin/bash
# Prépare la version V : Info.plist, archive des sources et formule qui la télécharge.
# Crée deux commits (« Version V » puis « Formule V ») et écrit le chemin de l'archive : scripts/prepare-release.sh 1.3.0
# L'archive est jointe à la release : GitHub compte ses téléchargements, ce qui donne le nombre d'installations.
# PREBUILT=1 (sur un Mac, comme dans la CI) y ajoute l'app compilée, pour une installation sans compilation.
set -euo pipefail
cd "$(dirname "$0")/.."
V="${1:-}"
scripts/set-version.sh "$V" >&2
git diff --quiet -- Info.plist || git commit -q -m "Version $V" -- Info.plist
ARCHIVE="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/panorama-$V.tar.gz"
if [ "${PREBUILT:-}" = 1 ]; then
  # L'archive contient aussi l'app déjà compilée (universelle) : Homebrew l'installe sans rien compiler.
  ARCHS="arm64 x86_64" scripts/build.sh >&2
  WORK=$(mktemp -d)
  git archive --format=tar --prefix="panorama-$V/" HEAD | tar -x -C "$WORK"
  mkdir -p "$WORK/panorama-$V/prebuilt"
  cp -R "build/Panorama.app" "$WORK/panorama-$V/prebuilt/"
  COPYFILE_DISABLE=1 tar -czf "$ARCHIVE" -C "$WORK" "panorama-$V"
  rm -rf "$WORK"
else
  git archive --format=tar.gz --prefix="panorama-$V/" -o "$ARCHIVE" HEAD
fi
SHA=$(shasum -a 256 "$ARCHIVE" | cut -d' ' -f1)
scripts/set-version.sh "$V" "$SHA" >&2
# Au premier tag, la formule n'existe pas encore dans le dépôt : on l'ajoute avant le commit.
git add Formula/panorama.rb
git commit -q -m "Formule $V" -- Formula/panorama.rb
echo "$ARCHIVE"
