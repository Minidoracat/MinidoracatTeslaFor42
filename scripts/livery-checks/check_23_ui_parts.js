#!/usr/bin/env bun
"use strict";
// The page's push bar / taxi sign controls (index.html, run in a VM with a fake DOM as check_08 does): the rows show
// only for the cars that have the part and untick when hidden, the light bar and the taxi sign untick each other,
// and an added livery carries the ticked parts into the pack (flags and badges).

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const root = path.resolve(__dirname, "..", "..");
const html = fs.readFileSync(path.join(root, "scripts", "livery", "index.html"), "utf8");
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]);
const inlineScript = scripts[scripts.length - 1];

function makeElement(tag) {
  const el = {
    tagName: tag.toUpperCase(), className: "", value: "", checked: false, disabled: false, textContent: "",
    style: {}, dataset: {}, children: [], options: [], listeners: {}, classList: { add() {}, remove() {} },
    appendChild(child) { el.children.push(child); if (tag === "select") el.options.push(child); return child; },
    addEventListener(ev, fn) { el.listeners[ev] = fn; },
    removeAttribute() {}, remove() {}, setAttribute() {},
    getContext() { return { clearRect() {}, createImageData: (w, h) => ({ data: new Uint8ClampedArray(w * h * 4) }), putImageData() {} }; },
    get innerHTML() { return ""; },
    set innerHTML(val) { if (val === "") { el.children = []; el.options = []; } },
  };
  return el;
}
// the page's own elements only (tag and `disabled` from the HTML): a control renamed or removed there is null here too
const inHtml = new Map([...html.matchAll(/<(\w+)\b([^>]*?)\bid="([^"]+)"([^>]*)>/g)]
  .map((m) => [m[3], { tag: m[1], disabled: /\sdisabled\b/.test(m[2] + m[4]) }]));
const byId = new Map();
const get = (id) => {
  const h = inHtml.get(id);
  if (!h) return null;
  if (!byId.has(id)) byId.set(id, Object.assign(makeElement(h.tag), { disabled: h.disabled }));
  return byId.get(id);
};
const fakeDoc = { getElementById: get, createElement: makeElement, head: makeElement("head"), body: makeElement("body") };

const packDir = (car) => path.join(root, "temp", "livery-packs", car);
function loadRawPack(car) {
  const meta = JSON.parse(fs.readFileSync(path.join(packDir(car), "meta.json"), "utf8"));
  const b64 = (f) => fs.readFileSync(path.join(packDir(car), f)).toString("base64");
  return { meta, basePngB64: b64(meta.files.base), maskPngB64: b64(meta.files.paintMask), shadePngB64: b64(meta.files.shade),
    lutB64: b64(meta.files.lut), templatesB64: {} };
}
const coreLib = require(path.join(root, "scripts", "livery", "core.js"));
const sandbox = {
  document: fakeDoc,
  TeslaLiveryPng: require(path.join(root, "scripts", "livery", "png.js")),
  TeslaLiveryCore: { parseLut: coreLib.parseLut, bakeLivery: coreLib.bakeLivery },
  TeslaLiveryZip: require(path.join(root, "scripts", "livery", "zip.js")),
  TeslaLiveryPackGen: require(path.join(root, "scripts", "livery", "packgen.js")),
  TeslaLiveryI18n: require(path.join(root, "scripts", "livery", "i18n.js")),
  TESLA_LIVERY_PACK_INDEX: [],
  TESLA_LIVERY_EMBEDDED_PACKS: { cybertruck: loadRawPack("cybertruck"), model_3: loadRawPack("model_3"), model_s: loadRawPack("model_s") },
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

(async () => {
  await new Promise((r) => setTimeout(r, 80));
  const api = sandbox.__teslaLivery;
  const lb = get("checkbox-lightbar"), pb = get("checkbox-pushbar"), tx = get("checkbox-taxi-sign");
  const shown = (id) => get(id).style.display !== "none";
  const tick = (box, on) => { box.checked = on; box.listeners.change && box.listeners.change(); };

  await api.loadCarPack("model_3");
  assert(shown("row-pushbar") && shown("row-taxi-sign"), "Model 3: push bar and taxi sign rows shown");
  tick(lb, true);
  tick(tx, true);
  assert(tx.checked && !lb.checked, "ticking the taxi sign unticks the light bar");
  tick(lb, true);
  assert(lb.checked && !tx.checked, "ticking the light bar unticks the taxi sign");
  tick(pb, true);
  tick(tx, true);
  await api.loadCarPack("model_s");
  assert(!shown("row-pushbar") && !shown("row-taxi-sign") && !pb.checked && !tx.checked,
    "Model S: both rows hidden and unticked");
  await api.loadCarPack("cybertruck");
  assert(shown("row-pushbar") && !shown("row-taxi-sign") && !pb.checked, "Cybertruck: push bar row only, unticked");
  console.log("PASS: rows per car, unticked when hidden, light bar and taxi sign exclusive");

  // one livery with only the taxi sign, one with only the push bar (each box to its own flag), added with the button
  await api.loadCarPack("model_3");
  await api.generateSkin();
  get("input-mod-id").value = "P23";
  const add = (suffix, parts) => {
    get("input-livery-suffix").value = suffix;
    get("input-livery-name").value = suffix;
    tick(lb, false);
    tick(pb, parts.pb);
    tick(tx, parts.tx);
    const btn = get("btn-add-to-pack");
    assert(!btn.disabled, "the Add button is enabled after baking");
    btn.listeners.click();
  };
  add("Tx", { pb: false, tx: true });
  add("Pb", { pb: true, tx: false });
  const flags = Array.from(api.getPackEntries(), (e) => `${e.suffix}:${e.lightbar ? "L" : ""}${e.pushbar ? "P" : ""}${e.taxiSign ? "T" : ""}`);
  assert.deepEqual(flags, ["Tx:T", "Pb:P"], "the entries' flags");
  const i18n = sandbox.TeslaLiveryI18n;
  const badges = get("pack-list").children.map((item) => item.children[0].children[0].children
    .filter((c) => c.className === "badge").map((c) => c.textContent));
  assert.deepEqual(badges, [[i18n.t("pack.badgeTaxiSign")], [i18n.t("pack.badgePushbar")]], "the pack list: one badge each");
  console.log("PASS: the taxi sign and the push bar boxes each reach their own flag and badge");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
