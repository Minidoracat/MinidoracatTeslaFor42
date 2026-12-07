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
    src: "",
    style: {},
    dataset: {},
    children: [],
    options: [],
    listeners: {},
    classList: { add() {}, remove() {} },
    appendChild(child) {
      el.children.push(child);
      if (tag === "select") el.options.push(child);
      if (tag === "head" && child.tagName === "SCRIPT") {
        onScriptAppended(child);
      }
      return child;
    },
    addEventListener(ev, fn) { el.listeners[ev] = fn; },
    click() {},
    removeAttribute() {},
    remove() { el.removed = true; },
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

const rawPacks = {
  cybertruck: loadRawPack("cybertruck"),
  model_y: loadRawPack("model_y"),
};
const loadCount = { cybertruck: 0, model_y: 0 };

function onScriptAppended(scriptEl) {
  setTimeout(() => {
    const m = String(scriptEl.src).match(/packs\/([A-Za-z0-9_]+)\.js$/);
    if (!m) return;
    const car = m[1];
    loadCount[car]++;
    sandbox.TESLA_LIVERY_PACKS = sandbox.TESLA_LIVERY_PACKS || {};
    sandbox.TESLA_LIVERY_PACKS[car] = rawPacks[car];
    if (typeof sandbox.__teslaLiveryOnPackLoaded === "function") {
      sandbox.__teslaLiveryOnPackLoaded(car, rawPacks[car]);
    }
    if (typeof scriptEl.onload === "function") scriptEl.onload();
  }, 5);
}

// Instrument Map inside the IIFE? Easier: spy on Map instances created by inline script or expose via instrumented sandbox
const createdMaps = [];
class TrackedMap extends Map {
  constructor() {
    super();
    createdMaps.push(this);
  }
}

const sandbox = {
  window: null,
  document: fakeDoc,
  TeslaLiveryPng: pngLib,
  TeslaLiveryCore: coreLib,
  TeslaLiveryZip: zipLib,
  TeslaLiveryPackGen: packgen,
  TeslaLiveryI18n: require(path.join(root, "scripts", "livery", "i18n.js")),
  TESLA_LIVERY_PACK_INDEX: [
    { car: "cybertruck", displayName: "Cybertruck", file: "packs/cybertruck.js" },
    { car: "model_y", displayName: "Model Y", file: "packs/model_y.js" },
  ],
  atob: (s) => Buffer.from(s, "base64").toString("binary"),
  btoa: (s) => Buffer.from(s, "binary").toString("base64"),
  URL: { createObjectURL: () => "blob:1", revokeObjectURL() {} },
  Blob: class {},
  performance: { now: () => 0 },
  setTimeout,
  console,
  Uint8Array, Uint16Array, Uint32Array, Float64Array, Map: TrackedMap, Set, Array, Object, String, Number, Boolean, Error, Promise, Math, JSON,
};
sandbox.window = sandbox;
sandbox.globalThis = sandbox;

vm.runInNewContext(inlineScript, sandbox);

(async () => {
  await new Promise((r) => setTimeout(r, 120));
  const api = sandbox.__teslaLivery;
  assert.equal(api.getActiveCar(), "cybertruck");

  // createdMaps[0] = packs, createdMaps[1] = indexMap, createdMaps[2] = loadingPromises
  const packsMap = createdMaps[0];
  const loadingPromisesMap = createdMaps[2];

  assert.equal(packsMap.size, 1, "Only active car should be in packsMap");
  assert(packsMap.has("cybertruck"));
  assert.equal(
    sandbox.TESLA_LIVERY_PACKS && sandbox.TESLA_LIVERY_PACKS.cybertruck,
    undefined,
    "Raw global payload for cybertruck should be released after decode"
  );

  // Bake cybertruck and add to pack list
  byId.get("input-mod-id").value = "MemTest";
  byId.get("input-livery-suffix").value = "CT1";
  byId.get("input-livery-name").value = "CT One";
  await api.generateSkin();
  api.addCurrentToPack();

  // Switch to model_y -> cybertruck must be evicted from packsMap & loadingPromisesMap
  await api.loadCarPack("model_y");
  assert.equal(api.getActiveCar(), "model_y");
  assert.equal(packsMap.size, 1, `Expected only 1 pack in memory, got ${[...packsMap.keys()].join(",")}`);
  assert(packsMap.has("model_y"));
  assert(!packsMap.has("cybertruck"), "cybertruck must be evicted from packs");
  assert(!loadingPromisesMap.has("cybertruck"), "cybertruck must be evicted from loadingPromises");
  assert.equal(
    sandbox.TESLA_LIVERY_PACKS && sandbox.TESLA_LIVERY_PACKS.model_y,
    undefined,
    "Raw global payload for model_y should be released after decode"
  );

  // Pack entry added from cybertruck must still build zip cleanly without cybertruck pack in memory
  const zipBytes = api.downloadPackZip();
  assert(zipBytes instanceof Uint8Array && zipBytes.length > 100);

  // Switching back to cybertruck must reload its script cleanly and evict model_y
  await api.loadCarPack("cybertruck");
  assert.equal(api.getActiveCar(), "cybertruck");
  assert.equal(loadCount.cybertruck, 2, "Switching back to cybertruck must reload its pack");
  assert.equal(packsMap.size, 1);
  assert(packsMap.has("cybertruck"));
  assert(!packsMap.has("model_y"));

  console.log("PASS: active-only pack cache, global payload cleanup, zip independence, and reload verified");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
