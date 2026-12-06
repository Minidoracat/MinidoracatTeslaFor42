#!/usr/bin/env bun
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const png = require("./png.js");
const core = require("./core.js");

const VIEW_NAMES = ["left", "right", "top", "front", "rear"];

function parseArgs(argv) {
  const args = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (!a.startsWith("--")) continue;
    const key = a.slice(2);
    if (key === "json" || key === "help") {
      args[key] = true;
    } else if (i + 1 < argv.length) {
      args[key] = argv[++i];
    }
  }
  return args;
}

function findPackDir(car, explicitPack) {
  if (explicitPack) return path.resolve(explicitPack);
  const root = path.resolve(__dirname, "..", "..");
  const candidates = [
    path.join(root, "scripts", "livery", "packs", car),
    path.join(root, "temp", "livery-t0", "pack", car),
  ];
  for (const dir of candidates) {
    if (fs.existsSync(path.join(dir, "meta.json"))) return dir;
  }
  throw new Error(`Pack not found for car="${car}". Checked: ${candidates.join(", ")}`);
}

function parseCustomRgb(baseArg) {
  if (!baseArg) return null;
  if (baseArg.startsWith("#") && (baseArg.length === 7 || baseArg.length === 4)) {
    const hex = baseArg.slice(1);
    const full = hex.length === 3 ? hex.split("").map((c) => c + c).join("") : hex;
    return [
      parseInt(full.slice(0, 2), 16),
      parseInt(full.slice(2, 4), 16),
      parseInt(full.slice(4, 6), 16),
    ];
  }
  if (baseArg.includes(",")) {
    const parts = baseArg.split(",").map((s) => Number(s.trim()));
    if (parts.length === 3 && parts.every((n) => Number.isFinite(n))) {
      return parts;
    }
  }
  return null;
}

function extractGrayChannel(img) {
  const n = img.width * img.height;
  const out = new Uint8Array(n);
  for (let i = 0; i < n; i++) {
    out[i] = img.data[i * 4];
  }
  return out;
}

async function loadPack(packDir) {
  const meta = JSON.parse(fs.readFileSync(path.join(packDir, "meta.json"), "utf8"));
  const basePng = await png.decodePng(fs.readFileSync(path.join(packDir, meta.files.base)));
  const maskPng = await png.decodePng(fs.readFileSync(path.join(packDir, meta.files.paintMask)));
  const shadePng = await png.decodePng(fs.readFileSync(path.join(packDir, meta.files.shade)));
  const lut = await core.parseLut(fs.readFileSync(path.join(packDir, meta.files.lut)));

  return {
    meta,
    baseRgba: basePng.data,
    paintMask: extractGrayChannel(maskPng),
    shade: extractGrayChannel(shadePng),
    lut,
  };
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.help || (!args.out && !args.car)) {
    console.log(
      "Usage: bun scripts/livery/bake.js --car cybertruck [--pack dir] [--left L.png] [--right R.png] " +
        "[--top T.png] [--front F.png] [--rear B.png] [--base stainless|white|grey|black|red|blue|olive|#RRGGBB] " +
        "[--finish gloss|stainless|matte|soft] [--blend smooth|hard] --out skin.png"
    );
    process.exit(args.help ? 0 : 1);
  }
  if (!args.out) {
    throw new Error("Missing required --out <output.png>");
  }

  const car = args.car || "cybertruck";
  const packDir = findPackDir(car, args.pack);
  const pack = await loadPack(packDir);

  const views = new Array(5).fill(null);
  for (let i = 0; i < VIEW_NAMES.length; i++) {
    const vp = args[VIEW_NAMES[i]];
    if (vp) {
      views[i] = await png.decodePng(fs.readFileSync(path.resolve(vp)));
    }
  }

  const customRgb = parseCustomRgb(args.base);
  const result = core.bakeLivery(pack, views, {
    baseColorId: customRgb ? null : (args.base || "stainless"),
    customRgb,
    finishId: args.finish || pack.meta.defaultFinish || "matte",
    blendMode: args.blend || "smooth",
  });

  const outBytes = await png.encodePng(result.width, result.height, result.rgba);
  const outPath = path.resolve(args.out);
  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  fs.writeFileSync(outPath, outBytes);

  if (args.json) {
    console.log(
      JSON.stringify({
        car,
        uv: pack.meta.uv,
        out: outPath,
        bytes: outBytes.length,
        finishAlpha: result.finishAlpha,
        paintPixels: result.paintPixels,
        keepPixels: result.keepPixels,
        hsv: result.hsv,
      })
    );
  } else {
    console.log(
      `Baked ${car} (uv=${pack.meta.uv}) -> ${outPath} (${outBytes.length} bytes, alpha=${result.finishAlpha})`
    );
    console.log(`Damage HSV: h = ${result.hsv.h}, s = ${result.hsv.s}, v = ${result.hsv.v}`);
  }
}

main().catch((err) => {
  console.error(err && err.stack ? err.stack : String(err));
  process.exit(1);
});
