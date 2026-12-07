#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/package.json" <<'EOF'
{
  "name": "tesla-livery-vendor-build",
  "private": true
}
EOF

(
  cd "$TMP"
  bun add --exact three@0.187.0
)

cp "$DIR/three.entry.js" "$TMP/three.entry.js"
bun build "$TMP/three.entry.js" --minify --format=iife --target=browser --outfile="$TMP/three.raw.js"

{
  printf '%s\n' '/* three.js 0.187.0 + OrbitControls + RoomEnvironment | MIT License | Copyright (c) 2010-2026 three.js authors | See THREE_LICENSE.txt */'
  cat "$TMP/three.raw.js"
} > "$DIR/three.min.js"

cp "$TMP/node_modules/three/LICENSE" "$DIR/THREE_LICENSE.txt"

raw_bytes=$(wc -c < "$DIR/three.min.js" | tr -d ' ')
gzip_bytes=$(gzip -c "$DIR/three.min.js" | wc -c | tr -d ' ')
echo "Built $DIR/three.min.js ($raw_bytes bytes, gzip $gzip_bytes bytes)"
