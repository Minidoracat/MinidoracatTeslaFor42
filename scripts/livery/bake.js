#!/usr/bin/env bun
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const png = require("./png.js");
const core = require("./core.js");
const packgen = require("./packgen.js");

const VIEW_NAMES = ["left", "right", "top", "front", "rear"];
const BOOL_FLAGS = new Set(["json", "help", "pushbar", "taxi-sign", "no-overwrite", "replace-parts"]);
const VALUE_FLAGS = new Set([
  "car", "pack", "left", "right", "top", "front", "rear",
  "base", "finish", "blend", "out",
  "mod", "mod-id", "mod-name", "mod-desc", "id", "name",
]);

function parseArgs(argv) {
  const args = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (!a.startsWith("--")) {
      throw new Error(`Unexpected positional argument: ${a}`);
    }
    const key = a.slice(2);
    if (key === "lightbar") {
      // --lightbar [red|blue]: bare is the red / blue bar
      args.lightbar = i + 1 < argv.length && !argv[i + 1].startsWith("--") ? argv[++i] : true;
    } else if (key === "part") {
      // --part <Template>/part/<PartId>, repeatable: the pack's own parts, in this order
      if (i + 1 >= argv.length || argv[i + 1].startsWith("--")) {
        throw new Error(`Missing value for --${key}`);
      }
      (args.part = args.part || []).push(argv[++i]);
    } else if (BOOL_FLAGS.has(key)) {
      args[key] = true;
    } else if (VALUE_FLAGS.has(key)) {
      if (i + 1 >= argv.length || argv[i + 1].startsWith("--")) {
        throw new Error(`Missing value for --${key}`);
      }
      args[key] = argv[++i];
    } else {
      throw new Error(`Unknown option: --${key}`);
    }
  }
  return args;
}

function findPackDir(car, explicitPack) {
  if (explicitPack) return path.resolve(explicitPack);
  const root = path.resolve(__dirname, "..", "..");
  const candidates = [
    path.join(root, "temp", "livery-packs", car),
    path.join(root, "temp", "livery-tool", "packs", car),
    path.join(root, "scripts", "livery", "packs", car),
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

function loadExistingModDir(modDir) {
  const modInfoPath = path.join(modDir, "42", "mod.info");
  if (!fs.existsSync(modInfoPath)) {
    return null;
  }
  const read = (rel) => {
    const p = path.join(modDir, rel);
    return fs.existsSync(p) ? new Uint8Array(fs.readFileSync(p)) : null;
  };
  return packgen.loadExistingPack(read);
}

function printUsage() {
  console.log(
    "Usage:\n" +
      "  Single skin PNG:\n" +
      "    bun scripts/livery/bake.js --car cybertruck [--pack dir] [--left L.png] [--right R.png] " +
      "[--top T.png] [--front F.png] [--rear B.png] [--base id|#RRGGBB|R,G,B] " +
      "[--finish gloss|stainless|matte|soft] [--blend smooth|hard] --out skin.png\n\n" +
      "  Livery mod pack (creates or appends to a B42 mod folder):\n" +
      "    bun scripts/livery/bake.js --car cybertruck [--left ...] [--base ...] [--finish ...] " +
      "--mod <outDir> --mod-id <ModId> [--mod-name <Name>] [--mod-desc <Desc>] " +
      "--id <Suffix> --name <LiveryName> [--lightbar [red|blue]] [--pushbar] [--taxi-sign] " +
      "[--part <ModId>_<Name>/part/TeslaLivery<Name> ...] [--replace-parts] [--no-overwrite]"
  );
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.help || (!args.out && !args.mod && !args.car)) {
    printUsage();
    process.exit(args.help ? 0 : 1);
  }
  if (!args.out && !args.mod) {
    throw new Error("Missing output target: specify --out <skin.png> and/or --mod <modDir>");
  }

  const packDir = findPackDir(args.car || "cybertruck", args.pack);
  const rawMeta = JSON.parse(fs.readFileSync(path.join(packDir, "meta.json"), "utf8"));
  const carInfo = packgen.resolveCarInfo(args.pack ? (args.car || null) : (args.car || "cybertruck"), rawMeta);
  const car = carInfo.car;

  // Validate mod-pack inputs up front before decoding/baking large images.
  let modDir = null;
  let existingMod = null;
  let modId = null;
  let modName = null;
  let modDesc = null;
  let newEntryMeta = null;

  if (args.mod) {
    modDir = path.resolve(args.mod);
    existingMod = loadExistingModDir(modDir);

    if (args["mod-id"]) {
      modId = packgen.validateModId(args["mod-id"]);
      if (existingMod && existingMod.modId !== modId) {
        throw new Error(
          `Existing mod folder has id="${existingMod.modId}", which differs from --mod-id "${modId}"`
        );
      }
    } else if (existingMod) {
      modId = existingMod.modId;
    } else {
      throw new Error("Missing required --mod-id <ModId> when creating a new mod pack folder");
    }

    modName = args["mod-name"]
      ? packgen.validateSingleLine(args["mod-name"], "Mod name")
      : (existingMod ? existingMod.modName : modId);

    modDesc = args["mod-desc"]
      ? packgen.validateSingleLine(args["mod-desc"], "Mod description")
      : (existingMod ? existingMod.description : undefined);

    const suffix = packgen.validateSuffix(args.id);
    const displayName = packgen.validateSingleLine(args.name, "Livery display name (--name)");

    const lightbar = packgen.normalizeLightbar(args.lightbar);
    const parts = packgen.validateParts(modId, args.part);
    if (lightbar && !packgen.hasLightbarTemplate(carInfo.car)) {
      const supported = packgen.LIGHTBAR_CARS.map((c) => (packgen.CAR_INFO[c] ? packgen.CAR_INFO[c].pascal : c)).join(", ");
      throw new Error(
        `--lightbar is not supported for ${carInfo.displayName} yet (no MinidoracatTesla_Lightbar_${carInfo.pascal} template in main MOD; supported: ${supported})`
      );
    }
    if (args.pushbar && !packgen.hasPushBarTemplate(carInfo.car)) {
      const supported = packgen.PUSHBAR_CARS.map((c) => (packgen.CAR_INFO[c] ? packgen.CAR_INFO[c].pascal : c)).join(", ");
      throw new Error(
        `--pushbar is not supported for ${carInfo.displayName} (no MinidoracatTesla_PushBar_${carInfo.pascal} template in main MOD; supported: ${supported})`
      );
    }
    if (args["taxi-sign"] && !packgen.hasTaxiSignTemplate(carInfo.car)) {
      const supported = packgen.TAXISIGN_CARS.map((c) => (packgen.CAR_INFO[c] ? packgen.CAR_INFO[c].pascal : c)).join(", ");
      throw new Error(
        `--taxi-sign is not supported for ${carInfo.displayName} (no MinidoracatTesla_TaxiSign_${carInfo.pascal} template in main MOD; supported: ${supported})`
      );
    }
    if (args["taxi-sign"] && lightbar) {
      throw new Error("--taxi-sign and --lightbar sit on the same roof mount: choose one");
    }

    const vehicleId = packgen.makeVehicleId(modId, carInfo.car, suffix, rawMeta);
    if (existingMod) {
      const ciMatch = existingMod.entries.find((e) => e.vehicleId.toLowerCase() === vehicleId.toLowerCase());
      if (ciMatch) {
        if (ciMatch.vehicleId !== vehicleId) {
          throw new Error(
            `Vehicle ID "${vehicleId}" conflicts with existing "${ciMatch.vehicleId}" (differs only by letter case)`
          );
        }
        if (args["no-overwrite"]) {
          throw new Error(`Duplicate vehicle ID "${vehicleId}" in existing mod pack`);
        }
        // a published vehicle keeps its parts in the same order (docs/livery/README.md section 3): a rebake may only
        // add parts after them; --replace-parts for one never published
        const tail = (e) => [e.lightbar && "lightbar", e.pushbar && "TeslaPushBar", e.taxiSign && "TeslaTaxiSign",
          ...(e.parts || []).map((p) => p.split("/part/")[1])].filter(Boolean);
        const was = tail(ciMatch);
        const now = tail({ lightbar, pushbar: args.pushbar, taxiSign: args["taxi-sign"], parts });
        if (!args["replace-parts"] && was.some((id, i) => now[i] !== id)) {
          throw new Error(
            `"${vehicleId}" already has the parts ${was.join(", ")}: a published vehicle keeps them in this order, so ` +
              "pass the same --lightbar / --pushbar / --taxi-sign / --part again (new parts go after them), or " +
              "--replace-parts if it was never published"
          );
        }
      }
    }

    newEntryMeta = {
      car: carInfo.car,
      suffix,
      vehicleId,
      name: displayName,
      lightbar,
      pushbar: Boolean(args.pushbar),
      taxiSign: Boolean(args["taxi-sign"]),
      parts,
      meta: rawMeta,
    };
  }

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
    baseColorId: customRgb ? null : (args.base || null),
    customRgb,
    finishId: args.finish || pack.meta.defaultFinish || "matte",
    blendMode: args.blend || "smooth",
  });

  const outBytes = packgen.encodeDeterministicPng(result.width, result.height, result.rgba);

  let outPath = null;
  if (args.out) {
    outPath = path.resolve(args.out);
    fs.mkdirSync(path.dirname(outPath), { recursive: true });
    fs.writeFileSync(outPath, outBytes);
  }

  let builtPack = null;
  if (modDir) {
    const entries = existingMod ? existingMod.entries.slice() : [];
    const newEntry = {
      car: newEntryMeta.car,
      suffix: newEntryMeta.suffix,
      name: newEntryMeta.name,
      uv: pack.meta.uv,
      hsv: result.hsv,
      pngBytes: outBytes,
      lightbar: newEntryMeta.lightbar,
      pushbar: newEntryMeta.pushbar,
      taxiSign: newEntryMeta.taxiSign,
      parts: newEntryMeta.parts,
      meta: pack.meta,
    };

    const existIdx = entries.findIndex(
      (e) => e.vehicleId === newEntryMeta.vehicleId
    );
    if (existIdx >= 0) {
      entries[existIdx] = newEntry;
    } else {
      entries.push(newEntry);
    }

    builtPack = packgen.buildPackFiles({
      modId,
      modName,
      description: modDesc,
      entries,
    });

    const merged = packgen.mergeWithExisting(builtPack.files, existingMod);
    const keptMap = new Map(merged.keptNotes.map((n) => [n.path, n.missingLines]));
    for (const f of builtPack.files) {
      if (keptMap.has(f.path)) {
        // what the tool would have written and the kept file lacks: the new livery's line, a new car's credit lines
        console.error(`Kept ${f.path} as it is (edited by hand). Lines this build would have written that it lacks:`);
        for (const l of keptMap.get(f.path)) console.error(`  ${l}`);
        continue;
      }
      const dest = path.join(modDir, f.path);
      fs.mkdirSync(path.dirname(dest), { recursive: true });
      fs.writeFileSync(dest, f.data);
    }
  }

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
        mod: builtPack
          ? {
              dir: modDir,
              modId: builtPack.modId,
              modName: builtPack.modName,
              vehicleId: newEntryMeta.vehicleId,
              vehicleIds: builtPack.vehicleIds,
              fileCount: builtPack.files.length,
            }
          : null,
      })
    );
  } else {
    if (outPath) {
      console.log(
        `Baked ${car} (uv=${pack.meta.uv}) -> ${outPath} (${outBytes.length} bytes, alpha=${result.finishAlpha})`
      );
    }
    if (builtPack) {
      console.log(
        `Mod pack ${builtPack.modId} (${builtPack.vehicleIds.length} vehicle(s): ${builtPack.vehicleIds.join(", ")}) -> ${modDir}`
      );
    }
    console.log(`Damage HSV: h = ${result.hsv.h}, s = ${result.hsv.s}, v = ${result.hsv.v}`);
  }
}

main().catch((err) => {
  console.error(err && err.stack ? err.stack : String(err));
  process.exit(1);
});
