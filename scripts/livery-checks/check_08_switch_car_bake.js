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
    get innerHTML() { return _innerHTML; },
    set innerHTML(val) {
      _innerHTML = String(val);
      if (val === "") { el.children = []; el.options = []; }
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
for (const id of ["btn-generate", "btn-download", "btn-copy-hsv", "btn-add-to-pack", "btn-download-zip", "btn-clear-pack"]) {
  byId.get(id).disabled = true;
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

function loadRawPack(car) {
  const packDir = path.join(root, "temp", "livery-packs", car);
  const meta = JSON.parse(fs.readFileSync(path.join(packDir, "meta.json"), "utf8"));
  return {
    meta,
    basePngB64: fs.readFileSync(path.join(packDir, meta.files.base)).toString("base64"),
    maskPngB64: fs.readFileSync(path.join(packDir, meta.files.paintMask)).toString("base64"),
    shadePngB64: fs.readFileSync(path.join(packDir, meta.files.shade)).toString("base64"),
    lutB64: fs.readFileSync(path.join(packDir, meta.files.lut)).toString("base64"),
    templatesB64: {},
  };
}

const rawCt = loadRawPack("cybertruck");
const rawMy = loadRawPack("model_y");

// Wrap bakeLivery so we can switch cars right inside bakeLivery (simulating async car switch during bake)
let switched = false;
let switchPromise = null;
const sandbox = {
  window: null,
  document: fakeDoc,
  TeslaLiveryPng: pngLib,
  TeslaLiveryCore: null,
  TeslaLiveryZip: zipLib,
  TeslaLiveryPackGen: packgen,
  TeslaLiveryI18n: require(path.join(root, "scripts", "livery", "i18n.js")),
  TESLA_LIVERY_PACK_INDEX: [],
  TESLA_LIVERY_EMBEDDED_PACKS: { cybertruck: rawCt, model_y: rawMy },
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
sandbox.TeslaLiveryCore = {
  parseLut: coreLib.parseLut,
  bakeLivery: (pack, views, opts) => coreLib.bakeLivery(pack, views, opts),
};

vm.runInNewContext(inlineScript, sandbox);

(async () => {
  await new Promise((r) => setTimeout(r, 80));
  const api = sandbox.__teslaLivery;
  assert.equal(api.getActiveCar(), "cybertruck");

  // Start baking cybertruck, and immediately switch car during the initial await yield
  const genPromise = api.generateSkin();
  await api.loadCarPack("model_y");
  assert.equal(api.getActiveCar(), "model_y");
  await genPromise;

  assert.equal(api.getLastResult(), null, "Stale cybertruck bake must be discarded after switching to model_y");
  assert.equal(api.getLastPngBytes(), null, "lastPngBytes must stay null");
  assert.equal(byId.get("btn-add-to-pack").disabled, true, "Add button must remain disabled");
  assert.equal(byId.get("btn-download").disabled, true, "Download button must remain disabled");
  assert.equal(byId.get("btn-copy-hsv").disabled, true, "Copy HSV button must remain disabled");
  console.log("PASS: stale bake discarded when car switched during bake");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
