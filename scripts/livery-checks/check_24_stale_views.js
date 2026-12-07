#!/usr/bin/env bun
"use strict";
// The page never lets a skin or a view made for other settings reach the pack (index.html in a VM with a fake DOM,
// as check_23 does): changing the paint or a view drops the baked skin, a view of the wrong size is refused,
// switching car clears the views, a car with no light bar mount cannot keep the box ticked, an Add error shows next
// to the Add button, and the Generate button names the car's skin size.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const root = path.resolve(__dirname, "..", "..");
const html = fs.readFileSync(path.join(root, "scripts", "livery", "index.html"), "utf8");
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]);
const inlineScript = scripts[scripts.length - 1];

const made = []; // elements the page builds itself (view slots): found by the id it gives them
function makeElement(tag) {
  const el = {
    tagName: tag.toUpperCase(), id: "", className: "", value: "", checked: false, disabled: false, textContent: "",
    style: {}, dataset: {}, children: [], options: [], listeners: {}, classList: { add() {}, remove() {} },
    appendChild(child) { el.children.push(child); if (tag === "select") el.options.push(child); return child; },
    addEventListener(ev, fn) { el.listeners[ev] = fn; },
    removeAttribute() {}, remove() {}, setAttribute() {}, click() {},
    getContext() { return { clearRect() {}, createImageData: (w, h) => ({ data: new Uint8ClampedArray(w * h * 4) }), putImageData() {} }; },
    get innerHTML() { return ""; },
    set innerHTML(val) { if (val === "") { el.children = []; el.options = []; } },
  };
  made.push(el);
  return el;
}
// the page's own elements only (tag and `disabled` from the HTML): a control renamed or removed there is null here too
const inHtml = new Map([...html.matchAll(/<(\w+)\b([^>]*?)\bid="([^"]+)"([^>]*)>/g)]
  .map((m) => [m[3], { tag: m[1], disabled: /\sdisabled\b/.test(m[2] + m[4]) }]));
const byId = new Map();
const get = (id) => {
  const h = inHtml.get(id);
  if (!h) return made.find((e) => e.id === id) || null;
  if (!byId.has(id)) byId.set(id, Object.assign(makeElement(h.tag), { disabled: h.disabled }));
  return byId.get(id);
};
const fakeDoc = { getElementById: get, createElement: makeElement, head: makeElement("head"), body: makeElement("body") };

const packDir = (car) => path.join(root, "temp", "livery-packs", car);
const metaOf = (car) => JSON.parse(fs.readFileSync(path.join(packDir(car), "meta.json"), "utf8"));
function loadRawPack(car) {
  const meta = metaOf(car);
  const b64 = (f) => fs.readFileSync(path.join(packDir(car), f)).toString("base64");
  return { meta, basePngB64: b64(meta.files.base), maskPngB64: b64(meta.files.paintMask), shadePngB64: b64(meta.files.shade),
    lutB64: b64(meta.files.lut), templatesB64: {} };
}
const coreLib = require(path.join(root, "scripts", "livery", "core.js"));
const packgen = require(path.join(root, "scripts", "livery", "packgen.js"));
const i18n = require(path.join(root, "scripts", "livery", "i18n.js"));
const sandbox = {
  document: fakeDoc,
  TeslaLiveryPng: require(path.join(root, "scripts", "livery", "png.js")),
  TeslaLiveryCore: { parseLut: coreLib.parseLut, bakeLivery: coreLib.bakeLivery },
  TeslaLiveryZip: require(path.join(root, "scripts", "livery", "zip.js")),
  TeslaLiveryPackGen: packgen,
  TeslaLiveryI18n: i18n,
  TESLA_LIVERY_PACK_INDEX: [],
  TESLA_LIVERY_EMBEDDED_PACKS: { cybertruck: loadRawPack("cybertruck"), roadster: loadRawPack("roadster"), semi_trailer: loadRawPack("semi_trailer") },
  atob: (s) => Buffer.from(s, "base64").toString("binary"),
  btoa: (s) => Buffer.from(s, "binary").toString("base64"),
  URL: { createObjectURL: () => "blob:1", revokeObjectURL() {} },
  Blob: class {},
  performance: { now: () => 0 },
  setTimeout, console,
  Uint8Array, Uint16Array, Uint32Array, Uint8ClampedArray, Float64Array, Map, Set, Array, Object, String, Number, Boolean,
  Error, Promise, Math, JSON,
};
sandbox.window = sandbox.globalThis = sandbox;
vm.runInNewContext(inlineScript, sandbox);

// a transparent PNG of the given size, dropped on a view slot
function pngFile(w, h) {
  const bytes = packgen.encodeDeterministicPng(w, h, new Uint8Array(w * h * 4));
  return { name: `${w}x${h}.png`, arrayBuffer: async () => bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) };
}
const drop = (view, file) => get(`slot-${view}`).listeners.drop({ preventDefault() {}, dataTransfer: { files: [file] } });

(async () => {
  await new Promise((r) => setTimeout(r, 80));
  const api = sandbox.__teslaLivery;
  const bake = get("bake-status");
  const addBtn = get("btn-add-to-pack");
  const fire = (id, ev, value) => { const el = get(id); if (value !== undefined) el.value = value; el.listeners[ev](); };
  const stale = (what) => {
    assert.equal(api.getLastResult(), null, `${what}: the baked skin is dropped`);
    assert(addBtn.disabled, `${what}: the Add button is disabled`);
    assert.equal(bake.textContent, i18n.t("status.stale"), `${what}: the status says to bake again`);
  };

  await api.loadCarPack("cybertruck");
  const views = metaOf("cybertruck").views;
  const front = views.find((v) => v.name === "front");
  assert.equal(get("btn-generate").textContent, i18n.t("btn.generate", { size: "2048" }), "Cybertruck: Generate names 2048x2048");

  await api.generateSkin();
  assert(!addBtn.disabled, "baked: Add enabled");
  fire("select-base", "change", get("select-base").options[1].value);
  stale("base paint changed");
  await api.generateSkin();
  fire("select-finish", "change");
  stale("finish changed");
  await api.generateSkin();
  fire("input-custom-color", "input", "#112233");
  stale("custom colour changed");
  console.log("PASS: a paint change drops the baked skin");

  await drop("front", pngFile(front.width * 2, front.height));
  assert.equal(api.getLoadedViews()[3], false, "a front view of the wrong size is refused");
  assert.equal(bake.className, "status err", "the refused view shows an error");
  assert(bake.textContent.includes(`${front.width * 2}x${front.height}`), "the error names the size it got");
  await api.generateSkin();
  await drop("front", pngFile(front.width, front.height));
  assert.equal(api.getLoadedViews()[3], true, "a front view of the template size loads");
  stale("view loaded");
  await api.generateSkin();
  get("btn-clear-all").listeners.click();
  assert.deepEqual(Array.from(api.getLoadedViews()), [false, false, false, false, false], "Clear All empties the views");
  stale("views cleared");
  console.log("PASS: a view of the wrong size is refused; loading or clearing a view drops the baked skin");

  await drop("front", pngFile(front.width, front.height));
  get("checkbox-lightbar").checked = true;
  await api.loadCarPack("roadster");
  assert.deepEqual(Array.from(api.getLoadedViews()), [false, false, false, false, false], "switching car clears the views");
  assert.equal(bake.textContent, i18n.t("status.viewsCleared"), "the status says the views were cleared");
  const lb = get("checkbox-lightbar");
  assert(lb.disabled && !lb.checked, "Roadster: the light bar box is unticked and disabled");
  await api.loadCarPack("cybertruck");
  assert(!lb.disabled, "Cybertruck: the light bar box is enabled again");
  assert.equal(bake.textContent, "", "a switch with no views clears the last switch's message");
  console.log("PASS: switching car clears the views; no light bar box on a car without the mount");

  await api.generateSkin();
  get("input-mod-id").value = "";
  get("input-livery-suffix").value = "Patrol";
  get("input-livery-name").value = "Patrol";
  get("pack-status").textContent = "";
  addBtn.listeners.click();
  assert.equal(get("add-status").className, "status err", "an Add error shows next to the Add button");
  assert.equal(get("add-status").textContent, i18n.t("err.modIdRequired"), "the error is the Mod ID one");
  assert.equal(get("pack-status").textContent, "", "the pack card's status line stays as it was");
  console.log("PASS: an Add error shows next to the Add button");

  await api.loadCarPack("semi_trailer");
  assert.equal(get("btn-generate").textContent, i18n.t("btn.generate", { size: "1024" }), "trailer: Generate names 1024x1024");
  assert.equal(get("add-status").textContent, "", "switching car clears the last Add result");
  console.log("PASS: the Generate button names the car's skin size");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
