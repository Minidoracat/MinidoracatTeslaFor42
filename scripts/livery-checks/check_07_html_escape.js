#!/usr/bin/env bun
"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const root = path.resolve(__dirname, "..", "..");
const html = fs.readFileSync(path.join(root, "scripts", "livery", "index.html"), "utf8");
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]);
const inlineScript = scripts[scripts.length - 1];
assert(inlineScript && inlineScript.includes("renderPackList"), "Could not locate main inline script");

// Syntax check
new Function(inlineScript);

function makeElement(tag) {
  let _innerHTML = "";
  const el = {
    tagName: tag.toUpperCase(),
    id: "",
    className: "",
    value: "",
    checked: false,
    disabled: false,
    textContent: "",
    style: {},
    dataset: {},
    children: [],
    options: [],
    listeners: {},
    classList: { add() {}, remove() {} },
    appendChild(child) {
      el.children.push(child);
      if (tag === "select") el.options.push(child);
      return child;
    },
    addEventListener(ev, fn) {
      el.listeners[ev] = fn;
    },
    removeAttribute() {},
    remove() {},
    getContext() {
      return {
        clearRect() {},
        createImageData: (w, h) => ({ data: new Uint8ClampedArray(w * h * 4) }),
        putImageData() {},
      };
    },
    get innerHTML() {
      return _innerHTML;
    },
    set innerHTML(val) {
      _innerHTML = String(val);
      if (val === "") {
        el.children = [];
        el.options = [];
      } else {
        el.assignedNonEmptyHtml = _innerHTML;
      }
    },
  };
  return el;
}

const byId = new Map();
for (const id of [
  "select-car", "select-base", "custom-color-wrap", "input-custom-color", "select-finish",
  "pack-info", "template-downloads", "view-slots", "btn-generate", "btn-clear-all",
  "btn-download", "btn-copy-hsv", "hsv-output", "bake-status", "preview-canvas",
  "input-livery-suffix", "input-livery-name", "checkbox-lightbar", "lightbar-hint",
  "preview-vehicle-id", "btn-add-to-pack", "input-mod-id", "input-mod-name",
  "input-mod-desc", "pack-list", "pack-ccnc-note", "btn-download-zip",
  "btn-clear-pack", "pack-status", "input-pack-dir", "btn-load-pack",
]) {
  byId.set(id, makeElement("div"));
}

const fakeDoc = {
  getElementById: (id) => byId.get(id) || makeElement("div"),
  createElement: (tag) => makeElement(tag),
  head: makeElement("head"),
  body: makeElement("body"),
};

const pngLib = require(path.join(root, "scripts", "livery", "png.js"));
const coreLib = require(path.join(root, "scripts", "livery", "core.js"));
const zipLib = require(path.join(root, "scripts", "livery", "zip.js"));
const packgen = require(path.join(root, "scripts", "livery", "packgen.js"));

const packDir = path.join(root, "temp", "livery-packs", "cybertruck");
const meta = JSON.parse(fs.readFileSync(path.join(packDir, "meta.json"), "utf8"));
const rawPack = {
  meta,
  basePngB64: fs.readFileSync(path.join(packDir, meta.files.base)).toString("base64"),
  maskPngB64: fs.readFileSync(path.join(packDir, meta.files.paintMask)).toString("base64"),
  shadePngB64: fs.readFileSync(path.join(packDir, meta.files.shade)).toString("base64"),
  lutB64: fs.readFileSync(path.join(packDir, meta.files.lut)).toString("base64"),
  templatesB64: {},
};

const sandbox = {
  window: null,
  document: fakeDoc,
  TeslaLiveryPng: pngLib,
  TeslaLiveryCore: coreLib,
  TeslaLiveryZip: zipLib,
  TeslaLiveryPackGen: packgen,
  TeslaLiveryI18n: require(path.join(root, "scripts", "livery", "i18n.js")),
  TESLA_LIVERY_PACK_INDEX: [],
  TESLA_LIVERY_EMBEDDED_PACKS: { cybertruck: rawPack },
  atob: (s) => Buffer.from(s, "base64").toString("binary"),
  btoa: (s) => Buffer.from(s, "binary").toString("base64"),
  URL: { createObjectURL: () => "blob:1", revokeObjectURL() {} },
  Blob: class {},
  performance: { now: () => 0 },
  setTimeout,
  console,
  Uint8Array, Uint16Array, Uint32Array, Float64Array, Map, Set, Array, Object, String, Number, Boolean, Error, Promise, Math, JSON,
};
sandbox.window = sandbox;
sandbox.globalThis = sandbox;

vm.runInNewContext(inlineScript, sandbox);

(async () => {
  await new Promise((r) => setTimeout(r, 80));
  const api = sandbox.__teslaLivery;
  assert.equal(api.isReady(), true, "App did not finish initializing");

  byId.get("input-mod-id").value = "CleanMod";
  byId.get("input-livery-suffix").value = "Camo";
  byId.get("input-livery-name").value = "Urban Camo";
  await api.generateSkin();
  api.addCurrentToPack();

  function collectNodes(el, acc = []) {
    acc.push(el);
    for (const c of el.children || []) collectNodes(c, acc);
    return acc;
  }

  // Case 1: Clear Mod ID -> <ModId> must be shown literally in textContent, no non-empty innerHTML
  const elModId = byId.get("input-mod-id");
  elModId.value = "";
  elModId.listeners.input();
  let nodes = collectNodes(byId.get("pack-list"));
  assert.equal(nodes.some((n) => n.assignedNonEmptyHtml), false, "renderPackList must not assign non-empty innerHTML");
  assert(
    nodes.some((n) => n.textContent === "<ModId>_Cybertruck_Camo"),
    `Expected literal "<ModId>_Cybertruck_Camo" in textContent, got: ${nodes.map((n) => n.textContent).join(" | ")}`
  );

  // Case 2: HTML injection string in Mod ID -> must stay literal textContent
  elModId.value = "<img src=x onerror=1>";
  elModId.listeners.input();
  nodes = collectNodes(byId.get("pack-list"));
  assert.equal(nodes.some((n) => n.assignedNonEmptyHtml), false, "renderPackList must not assign non-empty innerHTML");
  assert(
    nodes.some((n) => n.textContent === "<img src=x onerror=1>_Cybertruck_Camo"),
    "Expected raw string in textContent"
  );
  console.log("PASS: renderPackList uses textContent and preserves literal <ModId>");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
