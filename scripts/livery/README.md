# Tesla Collection Livery Baker (`scripts/livery`)

Offline 2D orthographic-view to 2048x2048 UV0 vehicle skin and B42 livery mod pack generator for `MinidoracatTeslaFor42`.

## Files

- `export_pack.py`: Blender Python script that exports a vehicle's non-mesh livery pack (`meta.json`, `base.png`, `paint_mask.png`, `shade.png`, `lut.bin`, and 5 orthographic line-art `template_*.png` files) without modifying `MOD/` or `convert.py`.
- `export_model.py`: Blender Python script that exports the 3D preview model of each car (`model.bin` next to the pack's `meta.json`: body with the doors closed, glass, wheels placed from the vehicle script, and the light bar, taxi sign and push bar). The binary format is in the file's docstring. It reads only `MOD/` and does not touch `meta.json` or `packs.json`.
- `viewer3d.js`: The web tool's 3D preview (`TeslaLivery3D`: decodes `model.bin`, puts the baked skin on the body, the finish and the accessories). Loaded by `index.html` only when the preview is opened.
- `vendor/`: `three.min.js` (three.js 0.187.0 with `OrbitControls` and `RoomEnvironment`, one prebuilt IIFE that sets `globalThis.TeslaLiveryThree`), its `THREE_LICENSE.txt` (MIT), and `build.sh` / `three.entry.js` that rebuild it.
- `i18n.js`: Interface strings for the web tool in 12 languages (`DICT`), language pick (`?lang=` > saved choice > browser languages > English) and `setText`/`apply` helpers. Never used by the CLI or the generated mod files.
- `png.js`: Zero-dependency lossless PNG/zlib decoder/encoder shared by Bun CLI and Browser (bypasses HTML5 Canvas premultiplied alpha).
- `core.js`: Zero-dependency projection core (`parseLut`, `sampleBilinear`, `bakeLivery`, `rgbToDamageHsv`).
- `zip.js`: Zero-dependency deterministic STORE ZIP builder and reader (`crc32`, `buildZip`, `readZip`: STORE and DEFLATE, CRC, path and size limits; the browser inflates with `DecompressionStream`).
- `packgen.js`: Shared B42 livery mod pack template generator, validation rules, and deterministic pure-JS PNG encoder (ensuring CLI and Browser produce byte-identical mod files).
- `bake.js`: Bun CLI entrypoint (single PNG output and/or B42 mod pack folder output with multi-livery accumulation).
- `index.html`: Standalone UI in 12 languages (`file://` and `https://` compatible): three steps on one page with the preview on the right (car and paint swatches; optional graphics and accessories; naming with automatic IDs, `Paint_` plus six random letters or digits and suffixes `L01`, `L02`..., editable until the livery is first added or downloaded), lazy per-car pack and 3D model loading, automatic baking, multi-livery pack builder, reading an existing pack `.zip` back to add liveries to it (a returning visit only shows the last zip's name), `.zip` download, and the install and spawn steps after it.
- `bundle_html.js`: Builds a static site directory (`index.html` + `packs/index.js` + `packs/<car>.js` + `packs/<car>.model.js` + `viewer3d.js` + `vendor/`) for dynamic per-car loading, plus the tutorial pages. A `model.bin` whose `sources` hashes no longer match the files in `MOD/` stops the build (re-export it); `--require-models` also stops it when a car has no `model.bin`.
- `tutorial.html`: Template of the tutorial pages. `bundle_html.js` renders the 12 `docs/livery/TUTORIAL*.md` (`TUTORIALS` in `bundle_html.js`) into `tutorial.html`, `tutorial-zh.html` and the other `tutorial-<lang>.html` with the stylesheet of `index.html`, and copies `docs/livery/tutorial/` (the pictures: `<lang>/step1.png`, `step3.png`, `step4.png`, `step7.png`, `solid.png` and `done.png` per language) next to them. Edit the Markdown, not the built pages.

## Export a Vehicle Pack

Supported `--car` names: `model_y`, `model_yl`, `model_3`, `model_s`, `model_x`, `cybertruck`, `roadster`, `roadster2`, `cybercab`, `semi`, `semi_trailer`, `semi_trailer_pup`, `semi_trailer_container`.

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python scripts/livery/export_pack.py -- --car cybertruck --out temp/livery-packs/cybertruck
```

- Exporting updates `scripts/livery/packs.json` (`car`, `vehicle`, `uv`, `uvhash`, `sources` sha256). If `uvhash` changed without bumping `uv` (`--uv <n+1>`), the exporter aborts (use `--reset-uvhash` only for pre-release UV fixes).

## Export the 3D Preview Models

```powershell
& "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python scripts/livery/export_model.py -- --car all --out temp/livery-packs --verify
```

- Writes `temp/livery-packs/<car>/model.bin` for every car (`--car <name>` for one). `--verify` decodes each file again and checks its bounds, indices and UV range; `--verify-only` checks without exporting; `--render <dir> --render-acc lightbar,pushbar` renders a picture of the decoded file.
- Re-export after changing a car's FBX, door animation, wheel offsets or accessory templates: the site build refuses a `model.bin` whose sources changed.

### Rebuild three.js

```bash
bash scripts/livery/vendor/build.sh   # needs the network once: installs three@0.187.0 in a temp folder and bundles it
```

To change the three.js version, edit the version in `build.sh` and the header line it writes, then run `check_25_model.js`.

## CLI Usage

### 1. Single 2048x2048 Skin PNG

```bash
bun scripts/livery/bake.js --car cybertruck \
  --left L.png --right R.png --top T.png --front F.png --rear B.png \
  --finish matte --out skin.png
```

### 2. B42 Livery Mod Pack (`--mod`)

Creates a ready-to-play B42 mod folder under `<outDir>`. Running again against the same `--mod <outDir>` appends additional liveries (or overwrites an existing entry with the same vehicle ID unless `--no-overwrite` is passed):

```bash
# First livery
bun scripts/livery/bake.js --car cybertruck \
  --left L.png --right R.png --top T.png --front F.png --rear B.png \
  --base stainless --finish matte \
  --mod temp/livery-tool/MyTeslaPack --mod-id MyTeslaPack --mod-name "My Tesla Pack" \
  --id Camo --name "Urban Camo"

# Second livery appended to the same mod folder (with police lightbar)
bun scripts/livery/bake.js --car cybertruck \
  --base black --finish gloss \
  --mod temp/livery-tool/MyTeslaPack \
  --id Patrol --name "Cyber Patrol" --lightbar
```

Options:
- `--base <id|#RRGGBB|R,G,B>`: Base paint under transparent pixels (defaults to the car's first base color).
- `--finish <id>`: Shader alpha finish flag (`gloss`=254, `stainless`=253, `matte`=252, `soft`=251).
- `--blend <smooth|hard>`: Normal-based dual-view blending (`smooth`, default) or single-view hard cut (`hard`).
- `--pack <dir>`: Explicit pack directory (defaults to searching `temp/livery-packs/<car>`, `temp/livery-tool/packs/<car>`, `scripts/livery/packs/<car>`).
- `--mod <dir>`: Output B42 mod pack folder (creates or updates existing `42/mod.info`, scripts, Lua, textures, and `README.txt`).
- `--mod-id <ModId>`: Mod ID (ASCII letters, digits, underscores `[A-Za-z0-9_]+`). Required when creating a new `--mod` folder.
- `--mod-name <Name>`: Single-line mod display name for `mod.info` (defaults to `--mod-id`).
- `--mod-desc <Desc>`: Single-line mod description for `mod.info`.
- `--id <Suffix>`: Livery ID suffix (`[A-Za-z0-9_]+`). Resulting vehicle ID is `<ModId>_<Car>_<Suffix>`.
- `--name <DisplayName>`: Single-line in-game livery display name.
- `--lightbar [red|blue]`: Attach the main MOD's light bar template and vanilla `lightbar` block. Bare `--lightbar` is the red / blue bar (`MinidoracatTesla_Lightbar_<Car>/part/lightbar`, `leftCol = 1;0;0`, `rightCol = 0;0;1`); `red` and `blue` use `MinidoracatTesla_LightbarRed_<Car>` / `MinidoracatTesla_LightbarBlue_<Car>` with both lights that colour (`LIGHTBAR_COLORS` in `packgen.js`; another word is refused before anything is baked). The cars with a mount are `LIGHTBAR_CARS` in `scripts/livery/packgen.js` (every car but the two Roadsters and the trailers; `smoke_harness` checks the list against the main MOD's templates).
- `--pushbar`: Attach the main MOD's `MinidoracatTesla_PushBar_<Car>/part/TeslaPushBar` template (a police push bar for looks, hidden while the Bull Bar Kit is fitted). Cars: `PUSHBAR_CARS` in `packgen.js`.
- `--taxi-sign`: Attach the main MOD's `MinidoracatTesla_TaxiSign_<Car>/part/TeslaTaxiSign` template (a roof `TAXI` sign lit with the headlights). Cars: `TAXISIGN_CARS` in `packgen.js`. Refused together with `--lightbar` (same roof mount).
- `--part <Template>/part/<PartId>`: Attach a part of the pack's own (repeatable, written in the order given, after the main MOD's parts and before the skins). The template must start with `<ModId>_` and the part id with `TeslaLivery` (once per vehicle); the pack writes the template itself (`docs/livery/README.md` section 3). Check the pack with `python scripts/vehicle_parts.py --extra <mod>/42/media/scripts`.
- `--no-overwrite`: Fail if `<ModId>_<Car>_<Suffix>` already exists in `--mod` instead of overwriting it.
- `--replace-parts`: Let a rebake of an existing vehicle drop or reorder its parts. Without it, a rebake must keep the vehicle's parts (light bar, push bar, taxi sign, `--part`) in the same order and may only add parts after them: a published vehicle's parts are part of every save that has it. Use it only for a vehicle you have not published.

## Build Multi-Car Web Tool (`temp/livery-tool/site/`)

`bundle_html.js` builds a static folder where each vehicle pack is emitted as `packs/<car>.js` and loaded on demand via `<script>` tags (so `file://` works without CORS/fetch restrictions):

```bash
bun scripts/livery/bundle_html.js --packs temp/livery-packs --out temp/livery-tool/site
```

To add more vehicles later, place their exported pack folders under the `--packs` root and re-run `bundle_html.js` (it scans subdirectories containing `meta.json` and regenerates `packs/index.js`). Export the car's `model.bin` as well; without it the car has no 3D preview.

### Publish to GitHub Pages

```bash
bash scripts/livery/deploy_pages.sh   # rebuilds the site (every car needs a current model.bin) and force-pushes it as the only commit of gh-pages
```

The guides link to `https://minidoracat.github.io/MinidoracatTeslaFor42/livery/`; run it after changing the tool or re-exporting a car pack.

## Important Notes for Generated Packs

- **Save compatibility**: Never remove a livery mod from an existing save while any of its vehicles remain in the world (Project Zomboid converts vehicles with missing scripts into another random vehicle, losing frunk contents permanently). Never rename or delete published vehicle IDs.
- **CC BY-NC 4.0**: The Model Y and Model Y L body models in `MinidoracatTeslaFor42` are derived from CC BY-NC 4.0 models by BloxBloger. Packs containing Model Y / Model Y L liveries must be non-commercial and include attribution (automatically written to `README.txt`).

## Translations

Every interface string lives in `DICT` in `i18n.js`; English (`en`) is the reference. To fix a translation, edit that language's entry; to add a string, add the key to every language with the same `{placeholders}` and mark the element with `data-i18n` (or call `setText`/`setStatus` in `index.html`). Values are inserted as plain text, never HTML. Error codes (`code` on errors thrown by `packgen.js`, `png.js`, `zip.js` and `index.html`) map to `err.<code>` keys; the English `Error` messages and the CLI output stay as they are. `check_20_i18n.js` checks key sets, placeholders, references, codes, and that no language copies the English text.

## Checks

After changing the tool, run its regression checks (they bake with the car packs under `temp/livery-packs`, and skip without them):

```bash
bun scripts/livery-checks/run.js
```
