# Tesla Collection Livery Baker (`scripts/livery`)

Offline 2D orthographic-view to 2048x2048 UV0 vehicle skin converter for Project Zomboid B42 `MinidoracatTeslaFor42`.

## Files

- `export_pack.py`: Blender Python script that exports a vehicle's non-mesh livery pack (`meta.json`, `base.png`, `paint_mask.png`, `shade.png`, `lut.bin`, and 5 orthographic line-art `template_*.png` files) without modifying `MOD/` or `convert.py`.
- `png.js`: Zero-dependency lossless PNG/zlib codec shared by Bun CLI and Browser (bypasses HTML5 Canvas premultiplied alpha).
- `core.js`: Zero-dependency projection core (`parseLut`, `sampleBilinear`, `bakeLivery`, `rgbToDamageHsv`).
- `bake.js`: Bun CLI entrypoint.
- `index.html`: Standalone single-page English UI (`file://` compatible).
- `bundle_html.js`: Bundles `index.html` + `png.js` + `core.js` + embedded vehicle pack(s) into a single self-contained HTML file.

## Export a Pack

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python scripts/livery/export_pack.py -- --car cybertruck --out temp/livery-t0/pack/cybertruck
```

## CLI Usage

```bash
bun scripts/livery/bake.js --car cybertruck \
  --left L.png --right R.png --top T.png --front F.png --rear B.png \
  --finish matte --out skin.png
```

Options:
- `--base <id|#RRGGBB|R,G,B>`: Base paint under transparent pixels (`stainless`, `white`, `grey`, `black`, `red`, `blue`, `olive`, or custom color).
- `--finish <id>`: Shader alpha finish flag (`gloss`=254, `stainless`=253, `matte`=252, `soft`=251).
- `--blend <smooth|hard>`: Normal-based dual-view blending (`smooth`, default) or single-view hard cut (`hard`).
- `--pack <dir>`: Explicit pack directory.

## Build Standalone HTML

```bash
bun scripts/livery/bundle_html.js --car cybertruck --pack temp/livery-t0/pack/cybertruck --out temp/livery-t0/tesla-livery-tool.html
```
