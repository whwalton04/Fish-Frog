#!/usr/bin/env bash
# Exports the "Web" preset and force-pushes it to the gh-pages branch for GitHub Pages.
# Needs the standard (non-.NET) Godot editor, since .NET builds can't export to web.
set -euo pipefail
cd "$(dirname "$0")/.."

GODOT="${GODOT:-$HOME/.local/opt/godot-4.7.2/godot}"
OUT=build/web
# Defaults to origin, or the fishfrog remote in clones that call Fish-Frog that.
REMOTE="${REMOTE:-$(git remote get-url origin 2>/dev/null || git remote get-url fishfrog)}"

rm -rf "$OUT"
mkdir -p "$OUT"
# Keep Godot from importing exports and screenshots into the next pck.
touch build/.gdignore
"$GODOT" --headless --import
"$GODOT" --headless --export-release "Web" "$OUT/index.html"
touch "$OUT/.nojekyll"

cd "$OUT"
git init -q -b gh-pages
git add -A
git commit -q -m "Web build $(date -u +%F)"
git -c credential.helper= -c credential.helper='!gh auth git-credential' push -f "$REMOTE" gh-pages
rm -rf .git
