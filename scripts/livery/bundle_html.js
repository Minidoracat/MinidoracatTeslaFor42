#!/usr/bin/env bun
"use strict";

const fs = require("node:fs");
const path = require("node:path");

function parseArgs(argv) {
  const args = {};
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (!a.startsWith("--")) continue;
    const key = a.slice(2);
    if (key === "no-templates") {
      args.noTemplates = true;
    } else if (i + 1 < argv.length) {
      args[key] = argv[++i];
    }
  }
  return args;
}

function toB64(filePath) {
  return fs.readFileSync(filePath).toString("base64");
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  const car = args.car || "cybertruck";
  const packDir = path.resolve(args.pack || path.join(__dirname, "..", "..", "temp", "livery-t0", "pack", car));
  const outHtml = path.resolve(args.out || path.join(__dirname, "..", "..", "temp", "livery-t0", "tesla-livery-tool.html"));

  const meta = JSON.parse(fs.readFileSync(path.join(packDir, "meta.json"), "utf8"));
  const templatesB64 = {};
  if (!args.noTemplates && meta.files.templates) {
    for (const [vk, fn] of Object.entries(meta.files.templates)) {
      const fp = path.join(packDir, fn);
      if (fs.existsSync(fp)) templatesB64[vk] = toB64(fp);
    }
  }

  const embeddedObj = {
    [meta.car]: {
      meta,
      basePngB64: toB64(path.join(packDir, meta.files.base)),
      maskPngB64: toB64(path.join(packDir, meta.files.paintMask)),
      shadePngB64: toB64(path.join(packDir, meta.files.shade)),
      lutB64: toB64(path.join(packDir, meta.files.lut)),
      templatesB64,
    },
  };

  let html = fs.readFileSync(path.join(__dirname, "index.html"), "utf8");
  const pngJs = fs.readFileSync(path.join(__dirname, "png.js"), "utf8");
  const coreJs = fs.readFileSync(path.join(__dirname, "core.js"), "utf8");

  const scriptsBlock = `<script>\n${pngJs}\n</script>\n  <script>\n${coreJs}\n</script>`;
  html = html.replace(/<!-- BUNDLE_SCRIPTS_START -->[\s\S]*?<!-- BUNDLE_SCRIPTS_END -->/, () => scriptsBlock);

  const packsBlock = `<script>\nwindow.TESLA_LIVERY_EMBEDDED_PACKS = ${JSON.stringify(embeddedObj)};\n</script>`;
  html = html.replace(/<!-- BUNDLE_PACKS_START -->[\s\S]*?<!-- BUNDLE_PACKS_END -->/, () => packsBlock);

  fs.mkdirSync(path.dirname(outHtml), { recursive: true });
  fs.writeFileSync(outHtml, html, "utf8");
  console.log(`Bundled standalone HTML -> ${outHtml} (${(Buffer.byteLength(html, "utf8") / 1024 / 1024).toFixed(2)} MB)`);
}

main();
