#!/usr/bin/env bash
# Publishes the web tool to GitHub Pages: rebuilds the site and force-pushes it as the single commit of gh-pages
# (no history: the per-car packs are ~44 MB and every re-export would add that again). Run from the repo root.
# The tool ends up at <pages root>/livery/ (the address the livery guides give).
set -euo pipefail
packs=${1:-temp/livery-packs}
out=temp/livery-tool/pages
rm -rf "$out"
mkdir -p "$out"
# every pack must be the export of the current packs.json: a stale folder hands authors the old layout and uv
python - "$packs" <<'EOF'
import json, os, sys
d = sys.argv[1]
bad = []
for p in json.load(open("scripts/livery/packs.json", encoding="utf-8")):
    m = json.load(open(os.path.join(d, p["car"], "meta.json"), encoding="utf-8"))
    if (m.get("uv"), m.get("uvhash")) != (p["uv"], p["uvhash"]):
        bad.append(f"{p['car']}: pack uv {m.get('uv')} {m.get('uvhash')}, packs.json uv {p['uv']} {p['uvhash']}")
if bad:
    sys.exit("stale livery packs (re-run export_pack.py for these cars):\n  " + "\n  ".join(bad))
EOF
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
