#!/usr/bin/env bash
# Build the release package for Oma-Github-Repo-Installer.
#
#   ./scripts/package.sh            -> dist/Oma-Github-Repo-Installer-<version>.zip
#
# The zip contains one top-level folder (Oma-Github-Repo-Installer-<version>) so it unpacks
# the same way the published releases do:
#
#   unzip Oma-Github-Repo-Installer-<version>.zip && cd Oma-Github-Repo-Installer-<version> && ./install.sh
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' \
  "$HERE/files/.config/omarchy/plugins/oma-github-repo-installer/manifest.json")"
NAME="Oma-Github-Repo-Installer-$VERSION"
DIST="$HERE/dist"
STAGE="$DIST/$NAME"

cd "$HERE"

rm -rf "$DIST"
mkdir -p "$STAGE"

# Everything the installer and docs need, and nothing else.
cp -a install.sh uninstall.sh README.md LICENSE "$STAGE/"
cp -a files "$STAGE/"
[ -d docs ] && cp -a docs "$STAGE/"

( cd "$DIST" && zip -qr "$NAME.zip" "$NAME" )
( cd "$DIST" && sha256sum "$NAME.zip" >SHA256SUMS )

echo "built $DIST/$NAME.zip"
( cd "$DIST" && sha256sum -c SHA256SUMS )