#!/usr/bin/env bash
# Cut a Oma-Github-Repo-Installer release: bump the version, rebuild the zip, commit, tag,
# push, and publish a GitHub release.
#
# Workflow for a new release:
#   1. make your changes and commit them (leave the working tree clean);
#   2. run:  ./scripts/release.sh <next-version> [--notes-file notes.md]
#
# The version lives in exactly one place — the plugin manifest — so the
# package name, the panel's on-screen version, and the release all agree.
#
# Requirements: `zip`, and `gh` authenticated to the repo.
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$HERE"

MANIFEST="$HERE/files/.config/omarchy/plugins/oma-github-repo-installer/manifest.json"
REPO="DanielBeaudryGIThub/Oma-Github-Repo-Installer"

VERSION="${1:-}"
NOTES_FILE=""
if [ "${2:-}" = "--notes-file" ]; then
  NOTES_FILE="${3:-}"
  [ -f "$NOTES_FILE" ] || { echo "error: notes file not found: $NOTES_FILE" >&2; exit 1; }
fi
if [ -z "$VERSION" ]; then
  echo "usage: ./scripts/release.sh <version> [--notes-file notes.md]   (e.g. 2.0.0)" >&2
  exit 2
fi

python3 -c 'import sys,re; sys.exit(0 if re.fullmatch(r"\d+\.\d+\.\d+", sys.argv[1]) else 1)' \
  "$VERSION" || { echo "error: version must look like 1.2.0" >&2; exit 2; }

for bin in zip gh; do
  command -v "$bin" >/dev/null 2>&1 || { echo "error: $bin is required" >&2; exit 1; }
done

if ! git diff --quiet || ! git diff --cached --quiet; then
  echo "error: the working tree has uncommitted changes; commit them first" >&2
  exit 1
fi

# This machine may have no global git identity; reuse the last commit's author
# so an unattended release can still commit and tag.
GIT_ID=()
if [ -z "$(git config user.email 2>/dev/null)" ]; then
  ident_name="$(git log -1 --format=%an 2>/dev/null || true)"
  ident_email="$(git log -1 --format=%ae 2>/dev/null || true)"
  if [ -n "$ident_name" ] && [ -n "$ident_email" ]; then
    GIT_ID=(-c user.name="$ident_name" -c user.email="$ident_email")
  else
    echo "error: git has no user identity and there is no commit to copy one from" >&2
    exit 1
  fi
fi

OLD_VERSION="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$MANIFEST")"

# 1. bump the manifest version (only when it changed) -----------------------
if [ "$OLD_VERSION" != "$VERSION" ]; then
  python3 - "$MANIFEST" "$VERSION" <<'PY'
import json, sys
path, version = sys.argv[1], sys.argv[2]
with open(path) as fh:
    data = json.load(fh)
data["version"] = version
with open(path, "w") as fh:
    json.dump(data, fh, indent=2)
    fh.write("\n")
print(f"  manifest version -> {version}")
PY
  git add "$MANIFEST"
  git "${GIT_ID[@]}" commit -m "Oma-Github-Repo-Installer $VERSION"
else
  echo "  manifest already at $VERSION (assuming the release commit is in place)"
fi

# 2. build the package ------------------------------------------------------
./scripts/package.sh
ZIP="$HERE/dist/Oma-Github-Repo-Installer-$VERSION.zip"
SUMS="$HERE/dist/SHA256SUMS"
[ -f "$ZIP" ] || { echo "error: package.sh did not produce $ZIP" >&2; exit 1; }

# 3. commit (guarded), tag and push ------------------------------------------
git add -A
if ! git diff --cached --quiet; then
  git "${GIT_ID[@]}" commit -m "Oma-Github-Repo-Installer $VERSION"
fi

if git rev-parse "v$VERSION" >/dev/null 2>&1; then
  echo "  tag v$VERSION already exists; skipping tag"
else
  git "${GIT_ID[@]}" tag -a "v$VERSION" -m "Oma-Github-Repo-Installer $VERSION"
fi
git push origin HEAD
git push origin "v$VERSION"

# 4. publish (or refresh) the GitHub release ---------------------------------
NOTES="Oma-Github-Repo-Installer $VERSION — auto-built package ($ZIP and $SUMS)."
if [ -n "$NOTES_FILE" ]; then
  NOTE_ARGS=(--notes-file "$NOTES_FILE")
else
  NOTE_ARGS=(--notes "$NOTES")
fi
if gh release view "v$VERSION" --repo "$REPO" >/dev/null 2>&1; then
  echo "  release v$VERSION already exists; updating notes and assets"
  gh release edit "v$VERSION" --repo "$REPO" "${NOTE_ARGS[@]}"
  gh release upload "v$VERSION" "$ZIP" "$SUMS" --repo "$REPO" --clobber
else
  gh release create "v$VERSION" --repo "$REPO" --title "Oma-Github-Repo-Installer $VERSION" \
    "${NOTE_ARGS[@]}" "$ZIP" "$SUMS"
fi

echo
echo "published Oma-Github-Repo-Installer $VERSION"
