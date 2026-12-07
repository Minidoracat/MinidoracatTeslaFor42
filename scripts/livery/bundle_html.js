#!/usr/bin/env bun
"use strict";

const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const viewer3d = require("./viewer3d.js");

function parseArgs(argv) {
  const args = { packs: [], pack: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (!a.startsWith("--")) {
      throw new Error(`Unexpected positional argument: ${a}`);
    }
    const key = a.slice(2);
    if (key === "no-templates" || key === "help" || key === "require-models") {
      if (key === "no-templates") args.noTemplates = true;
      else if (key === "require-models") args.requireModels = true;
      else args.help = true;
    } else if (key === "packs" || key === "pack") {
      if (i + 1 >= argv.length) throw new Error(`Missing value for --${key}`);
      args[key].push(argv[++i]);
    } else if (key === "out" || key === "car") {
      if (i + 1 >= argv.length) throw new Error(`Missing value for --${key}`);
      args[key] = argv[++i];
    } else {
      throw new Error(`Unknown option: --${key}`);
    }
  }
  return args;
}

function toB64(filePath) {
  return fs.readFileSync(filePath).toString("base64");
}

function collectPackDirs(args) {
  const dirs = [];
  const seen = new Set();

  function addDir(d) {
    const abs = path.resolve(d);
    if (!fs.existsSync(path.join(abs, "meta.json"))) {
      throw new Error(`Pack directory missing meta.json: ${abs}`);
    }
    const key = abs.toLowerCase();
    if (!seen.has(key)) {
      seen.add(key);
      dirs.push(abs);
    }
  }

  function scanRoot(rootDir) {
    const abs = path.resolve(rootDir);
    if (!fs.existsSync(abs)) {
      throw new Error(`Packs directory does not exist: ${abs}`);
    }
    if (fs.existsSync(path.join(abs, "meta.json"))) {
      addDir(abs);
      return;
    }
    const entries = fs.readdirSync(abs, { withFileTypes: true });
    entries.sort((a, b) => a.name.localeCompare(b.name));
    for (const ent of entries) {
      if (!ent.isDirectory()) continue;
      const sub = path.join(abs, ent.name);
      if (fs.existsSync(path.join(sub, "meta.json"))) {
        addDir(sub);
      }
    }
  }

  for (const p of args.pack) addDir(p);
  for (const ps of args.packs) scanRoot(ps);

  if (dirs.length === 0) {
    const root = path.resolve(__dirname, "..", "..");
    if (args.car) {
      const candidates = [
        path.join(root, "temp", "livery-packs", args.car),
        path.join(root, "temp", "livery-tool", "packs", args.car),
        path.join(root, "scripts", "livery", "packs", args.car),
      ];
      const found = candidates.find((d) => fs.existsSync(path.join(d, "meta.json")));
      if (!found) {
        throw new Error(`Pack not found for --car ${args.car}`);
      }
      addDir(found);
    } else {
      const defaultCandidates = [
        path.join(root, "temp", "livery-packs"),
        path.join(root, "temp", "livery-tool", "packs"),
        path.join(root, "scripts", "livery", "packs"),
      ];
      for (const cand of defaultCandidates) {
        if (fs.existsSync(cand)) {
          scanRoot(cand);
          if (dirs.length > 0) break;
        }
      }
    }
  }

  if (dirs.length === 0) {
    throw new Error("No vehicle packs found. Pass --packs <dir> or --pack <dir>.");
  }
  return dirs;
}

function resolveSafePackFile(packDirReal, rawName, label, required) {
  if (typeof rawName !== "string" || !rawName) {
    throw new Error(`Invalid ${label} path in meta.json: expected non-empty filename`);
  }
  if (rawName === "." || rawName.includes("..") || rawName.includes("/") || rawName.includes("\\") || path.basename(rawName) !== rawName) {
    throw new Error(`Unsafe ${label} path "${rawName}" in meta.json: must be a plain filename inside the pack folder`);
  }
  const fullPath = path.join(packDirReal, rawName);
  let exists = false;
  try {
    fs.lstatSync(fullPath);
    exists = true;
  } catch {}
  if (!exists) {
    if (required) {
      throw new Error(`Missing ${label} file "${rawName}" in ${packDirReal}`);
    }
    return null;
  }
  const realFile = fs.realpathSync(fullPath);
  const rel = path.relative(packDirReal, realFile);
  if (!rel || rel.startsWith("..") || path.isAbsolute(rel)) {
    throw new Error(`Path escape for ${label} "${rawName}": realpath resolves outside ${packDirReal}`);
  }
  return realFile;
}

function sha256File(filePath) {
  return crypto.createHash("sha256").update(fs.readFileSync(filePath)).digest("hex");
}

function resolveRepoRelativeFile(repoRootReal, relPath) {
  if (typeof relPath !== "string" || !relPath || path.isAbsolute(relPath) || relPath.includes("\\")) {
    throw new Error(`Unsafe source path "${relPath}" in model.bin`);
  }
  const segs = relPath.split("/");
  if (segs.some((s) => !s || s === "." || s === "..")) {
    throw new Error(`Unsafe source path "${relPath}" in model.bin`);
  }
  const candidate = path.join(repoRootReal, ...segs);
  if (!fs.existsSync(candidate)) {
    throw new Error(`Missing source file "${relPath}" referenced by model.bin`);
  }
  const realFile = fs.realpathSync(candidate);
  const rel = path.relative(repoRootReal, realFile);
  if (!rel || rel.startsWith("..") || path.isAbsolute(rel)) {
    throw new Error(`Path escape for model.bin source "${relPath}"`);
  }
  return realFile;
}

function verifyModelSources(repoRootReal, carId, sources) {
  const entries = sources ? Object.entries(sources) : [];
  if (entries.length === 0) {
    throw new Error(`model.bin for "${carId}" has empty sources map`);
  }
  const exportCmd =
    `"C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python scripts/livery/export_model.py -- --car ${carId} --out temp/livery-packs --verify`;
  for (const [relPath, expectedHash] of entries) {
    const abs = resolveRepoRelativeFile(repoRootReal, relPath);
    const actualHash = sha256File(abs);
    if (String(expectedHash).toLowerCase() !== actualHash) {
      throw new Error(
        `Stale model.bin for "${carId}": source "${relPath}" sha256 mismatch (header=${expectedHash}, disk=${actualHash}). Re-export with:\n  ${exportCmd}`
      );
    }
  }
}

function buildPackPayload(packDir, noTemplates) {
  const packDirReal = fs.realpathSync(packDir);
  const meta = JSON.parse(fs.readFileSync(resolveSafePackFile(packDirReal, "meta.json", "meta.json", true), "utf8"));
  if (!meta || !meta.files || typeof meta.files !== "object") {
    throw new Error(`Invalid meta.json in ${packDir}: missing files object`);
  }
  const basePath = resolveSafePackFile(packDirReal, meta.files.base, "files.base", true);
  const maskPath = resolveSafePackFile(packDirReal, meta.files.paintMask, "files.paintMask", true);
  const shadePath = resolveSafePackFile(packDirReal, meta.files.shade, "files.shade", true);
  const lutPath = resolveSafePackFile(packDirReal, meta.files.lut, "files.lut", true);

  const templatesB64 = {};
  if (meta.files.templates) {
    if (typeof meta.files.templates !== "object" || Array.isArray(meta.files.templates)) {
      throw new Error(`Invalid files.templates in ${packDir}/meta.json`);
    }
    for (const [vk, fn] of Object.entries(meta.files.templates)) {
      const fp = resolveSafePackFile(packDirReal, fn, `files.templates.${vk}`, false);
      if (!noTemplates && fp) {
        templatesB64[vk] = toB64(fp);
      }
    }
  }
  return {
    meta,
    basePngB64: toB64(basePath),
    maskPngB64: toB64(maskPath),
    shadePngB64: toB64(shadePath),
    lutB64: toB64(lutPath),
    templatesB64,
  };
}

const GUIDE_URL = "https://github.com/Minidoracat/MinidoracatTeslaFor42/blob/main/docs/livery/";
const TUTORIALS = [
  { lang: "en", md: "TUTORIAL.md", page: "tutorial.html" },
  { lang: "zh-Hant", md: "TUTORIAL_ZH.md", page: "tutorial-zh.html" },
  { lang: "zh-Hans", md: "TUTORIAL_ZH_HANS.md", page: "tutorial-zh-hans.html" },
  { lang: "ja", md: "TUTORIAL_JA.md", page: "tutorial-ja.html" },
  { lang: "ko", md: "TUTORIAL_KO.md", page: "tutorial-ko.html" },
  { lang: "ru", md: "TUTORIAL_RU.md", page: "tutorial-ru.html" },
  { lang: "es", md: "TUTORIAL_ES.md", page: "tutorial-es.html" },
  { lang: "pt", md: "TUTORIAL_PT.md", page: "tutorial-pt.html" },
  { lang: "tr", md: "TUTORIAL_TR.md", page: "tutorial-tr.html" },
  { lang: "fr", md: "TUTORIAL_FR.md", page: "tutorial-fr.html" },
  { lang: "pl", md: "TUTORIAL_PL.md", page: "tutorial-pl.html" },
  { lang: "de", md: "TUTORIAL_DE.md", page: "tutorial-de.html" },
];

// The tutorial pages: docs/livery/TUTORIAL*.md rendered into tutorial.html with the tool's stylesheet and interface strings.
function writeTutorialPages(outSiteDir, toolHtml) {
  const docsDir = path.join(__dirname, "..", "..", "docs", "livery");
  const { DICT, LANGS } = require("./i18n.js");
  const template = fs.readFileSync(path.join(__dirname, "tutorial.html"), "utf8");
  const style = toolHtml.match(/<style>([\s\S]*?)<\/style>/)[1];
  const langName = (code) => LANGS.find((l) => l[0] === code)[1];
  for (const tut of TUTORIALS) {
    // the page's language menu replaces the guide's link to the other language
    const md = fs.readFileSync(path.join(docsDir, tut.md), "utf8").replace(/^\[[^\]]+\]\(TUTORIAL[A-Za-z0-9_]*\.md\)\s*$/m, "");
    const body = Bun.markdown
      .html(md, { autolinks: true })
      .replace(/href="(README(?:_ZH)?\.md[^"]*)"/g, (_, p) => `href="${GUIDE_URL}${p}"`);
    const t = DICT[tut.lang];
    const fill = {
      LANG: tut.lang,
      TITLE: body.match(/<h1>([^<]*)<\/h1>/)[1],
      STYLE: style,
      TOOL_TITLE: t.title,
      LANG_LABEL: t["lang.label"],
      LANG_NAME: langName(tut.lang),
      LANG_OPTIONS: TUTORIALS.map(
        (o) => `<option value="${o.page}"${o === tut ? " selected" : ""}>${langName(o.lang)}</option>`
      ).join(""),
      THEME_LABEL: t["theme.label"],
      THEME_SYSTEM: t["theme.system"],
      THEME_LIGHT: t["theme.light"],
      THEME_DARK: t["theme.dark"],
      BODY: body,
    };
    // @@FIELD@@, not double braces: verify_mod.py takes those for scaffold placeholders nobody filled in
    const html = template.replace(/@@(\w+)@@/g, (_, k) => {
      if (!(k in fill)) throw new Error(`tutorial.html: unknown field @@${k}@@`);
      return fill[k];
    });
    fs.writeFileSync(path.join(outSiteDir, tut.page), html, "utf8");
  }
  fs.cpSync(path.join(docsDir, "tutorial"), path.join(outSiteDir, "tutorial"), { recursive: true });
}

function printUsage() {
  console.log(
    "Usage: bun scripts/livery/bundle_html.js [--packs <dir>] [--pack <dir> ...] " +
      "[--out <siteDir>] [--no-templates] [--require-models]\n" +
      "Default output directory: temp/livery-tool/site"
  );
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.help) {
    printUsage();
    process.exit(0);
  }

  const repoRootReal = fs.realpathSync(path.resolve(__dirname, "..", ".."));
  const runtimeAssets = [
    { src: path.join(__dirname, "viewer3d.js"), rel: "viewer3d.js" },
    { src: path.join(__dirname, "vendor", "three.min.js"), rel: path.join("vendor", "three.min.js") },
    { src: path.join(__dirname, "vendor", "THREE_LICENSE.txt"), rel: path.join("vendor", "THREE_LICENSE.txt") },
  ];
  for (const asset of runtimeAssets) {
    if (!fs.existsSync(asset.src)) {
      throw new Error(`Missing 3D runtime asset: ${asset.src}`);
    }
  }

  const packDirs = collectPackDirs(args);
  const outArg = args.out || path.join(__dirname, "..", "..", "temp", "livery-tool", "site");
  const outSiteDir = path.resolve(outArg.endsWith(".html") ? path.dirname(outArg) : outArg);
  const outPacksDir = path.join(outSiteDir, "packs");

  const indexEntries = [];
  const seenCars = new Set();
  const stagedPackFiles = [];
  const stagedModelFiles = [];

  for (const packDir of packDirs) {
    const packDirReal = fs.realpathSync(packDir);
    const payload = buildPackPayload(packDir, Boolean(args.noTemplates));
    const carId = String(payload.meta.car || path.basename(packDir));
    if (!/^[A-Za-z0-9_]+$/.test(carId)) {
      throw new Error(`Invalid car id "${carId}" in ${packDir}/meta.json`);
    }
    if (seenCars.has(carId)) {
      throw new Error(`Duplicate car pack "${carId}"`);
    }
    seenCars.add(carId);

    const packJsName = `${carId}.js`;
    const packJsPath = path.join(outPacksDir, packJsName);
    const packJsContent =
      `(function () {\n` +
      `  var p = ${JSON.stringify(payload)};\n` +
      `  window.TESLA_LIVERY_PACKS = window.TESLA_LIVERY_PACKS || {};\n` +
      `  window.TESLA_LIVERY_PACKS[${JSON.stringify(carId)}] = p;\n` +
      `  if (typeof window.__teslaLiveryOnPackLoaded === "function") {\n` +
      `    window.__teslaLiveryOnPackLoaded(${JSON.stringify(carId)}, p);\n` +
      `  }\n` +
      `})();\n`;
    const sizeMb = (Buffer.byteLength(packJsContent, "utf8") / 1024 / 1024).toFixed(2);
    stagedPackFiles.push({ carId, packJsName, packJsPath, packJsContent, sizeMb });

    let modelRel = null;
    const modelPath = resolveSafePackFile(packDirReal, "model.bin", "model.bin", Boolean(args.requireModels));
    if (modelPath) {
      const modelBytes = fs.readFileSync(modelPath);
      const decodedModel = viewer3d.decodeModelSync(modelBytes);
      verifyModelSources(repoRootReal, carId, decodedModel.sources);

      const modelJsName = `${carId}.model.js`;
      const modelJsPath = path.join(outPacksDir, modelJsName);
      const modelB64 = modelBytes.toString("base64");
      const modelJsContent =
        `(function () {\n` +
        `  var m = ${JSON.stringify(modelB64)};\n` +
        `  window.TESLA_LIVERY_MODELS = window.TESLA_LIVERY_MODELS || {};\n` +
        `  window.TESLA_LIVERY_MODELS[${JSON.stringify(carId)}] = m;\n` +
        `  if (typeof window.__teslaLiveryOnModelLoaded === "function") {\n` +
        `    window.__teslaLiveryOnModelLoaded(${JSON.stringify(carId)}, m);\n` +
        `  }\n` +
        `})();\n`;
      const modelSizeKb = (Buffer.byteLength(modelJsContent, "utf8") / 1024).toFixed(1);
      stagedModelFiles.push({ carId, modelJsName, modelJsPath, modelJsContent, modelSizeKb });
      modelRel = `packs/${modelJsName}`;
    } else {
      console.warn(`[warn] ${carId}: missing model.bin (3D preview disabled for this car)`);
    }

    indexEntries.push({
      car: carId,
      displayName: payload.meta.displayName || carId,
      scriptName: payload.meta.scriptName || null,
      uv: payload.meta.uv,
      paintPixelCount: payload.meta.paintPixelCount || 0,
      file: `packs/${packJsName}`,
      model: modelRel,
    });
  }

  const indexJsContent = `window.TESLA_LIVERY_PACK_INDEX = ${JSON.stringify(indexEntries, null, 2)};\n`;

  let html = fs.readFileSync(path.join(__dirname, "index.html"), "utf8");
  const scriptNames = ["i18n.js", "png.js", "core.js", "zip.js", "packgen.js"];
  const scriptsBlock = scriptNames
    .map((fn) => `<script>\n${fs.readFileSync(path.join(__dirname, fn), "utf8")}\n</script>`)
    .join("\n  ");

  html = html.replace(/<!-- BUNDLE_SCRIPTS_START -->[\s\S]*?<!-- BUNDLE_SCRIPTS_END -->/, () => scriptsBlock);

  const packsBlock = `<script src="packs/index.js"></script>`;
  html = html.replace(/<!-- BUNDLE_PACKS_START -->[\s\S]*?<!-- BUNDLE_PACKS_END -->/, () => packsBlock);

  const outHtml = path.join(outSiteDir, "index.html");

  fs.mkdirSync(outPacksDir, { recursive: true });
  fs.mkdirSync(path.join(outSiteDir, "vendor"), { recursive: true });
  for (const asset of runtimeAssets) {
    fs.copyFileSync(asset.src, path.join(outSiteDir, asset.rel));
  }
  for (const item of stagedPackFiles) {
    fs.writeFileSync(item.packJsPath, item.packJsContent, "utf8");
    console.log(`  pack ${item.carId} -> packs/${item.packJsName} (${item.sizeMb} MB)`);
  }
  for (const item of stagedModelFiles) {
    fs.writeFileSync(item.modelJsPath, item.modelJsContent, "utf8");
    console.log(`  model ${item.carId} -> packs/${item.modelJsName} (${item.modelSizeKb} KB)`);
  }
  fs.writeFileSync(path.join(outPacksDir, "index.js"), indexJsContent, "utf8");
  fs.writeFileSync(outHtml, html, "utf8");
  writeTutorialPages(outSiteDir, html);
  console.log(
    `Bundled livery site -> ${outSiteDir} (index.html ${(Buffer.byteLength(html, "utf8") / 1024).toFixed(1)} KB, ${indexEntries.length} car pack(s), ${stagedModelFiles.length} 3D model(s), ${TUTORIALS.length} tutorial page(s))`
  );
}

if (require.main === module) main();
module.exports = { writeTutorialPages, TUTORIALS };
