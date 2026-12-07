#!/usr/bin/env bash
# Publishes the web tool to GitHub Pages: rebuilds the site and force-pushes it as the single commit of gh-pages
# (no history: the per-car packs are ~44 MB and every re-export would add that again). Run from the repo root.
# The tool ends up at <pages root>/livery/ (the address the livery guides give).
set -euo pipefail
packs=${1:-temp/livery-packs}
out=temp/livery-tool/pages
rm -rf "$out"
mkdir -p "$out"
bun scripts/livery/bundle_html.js --packs "$packs" --out "$out/livery" --require-models
touch "$out/.nojekyll"
printf '%s\n' '<!doctype html><meta charset="utf-8"><meta http-equiv="refresh" content="0; url=livery/"><a href="livery/">Tesla Collection livery tool</a>' > "$out/index.html"
url=$(git remote get-url origin)
src=$(git rev-parse --short HEAD)
cd "$out"
git init -q -b gh-pages
git add -A
git -c user.name="$(git -C ../../.. config user.name)" -c user.email="$(git -C ../../.. config user.email)" commit -q -m "livery tool from $src"
git push -f "$url" gh-pages
