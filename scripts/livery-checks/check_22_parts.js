#!/usr/bin/env bun
"use strict";
// The push bar and taxi sign options (packgen.js PUSHBAR_CARS / TAXISIGN_CARS): the lines a pack's vehicle gets, in
// order; read back from an existing pack and appended to without a byte changing; refused where the car has no
// template, and the taxi sign with the lightbar (one roof mount).

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");
const packgen = require("../livery/packgen.js");

const root = path.resolve(__dirname, "..", "..");
const work = path.join(root, "temp", "livery-checks", "_work_22");
fs.rmSync(work, { recursive: true, force: true });
fs.mkdirSync(work, { recursive: true });

const entry = (o) => Object.assign({ suffix: "X", name: "X", uv: 1, hsv: { h: 0.1, s: 0.2, v: 0.3 }, pngBytes: new Uint8Array(8) }, o);
const code = (fn) => { try { fn(); } catch (e) { return e.code; } return null; };

// (a) refusals
assert.equal(code(() => packgen.validateEntry("P", entry({ car: "model_s", pushbar: true }))), "pushbarUnsupported");
assert.equal(code(() => packgen.validateEntry("P", entry({ car: "model_y", taxiSign: true }))), "taxiSignUnsupported");
assert.equal(code(() => packgen.validateEntry("P", entry({ car: "model_3", taxiSign: true, lightbar: true }))), "taxiSignWithLightbar");
assert.equal(code(() => packgen.validateEntry("P", entry({ car: "model_3", taxiSign: true, pushbar: true }))), null);
console.log("(a) PASS: push bar / taxi sign refused where no template, taxi sign with the lightbar refused");

// (b) the lines and their order: template!, carModelName, light bar, push bar, taxi sign, skin
const spec = {
  modId: "P21", modName: "P21", entries: [
    entry({ car: "cybertruck", suffix: "Patrol", lightbar: true, pushbar: true }),
    entry({ car: "model_3", suffix: "Taxi", taxiSign: true }),
    entry({ car: "model_y", suffix: "Unit", pushbar: true }),
    entry({ car: "model_s", suffix: "Plain" }),
  ],
};
const files = packgen.buildPackFiles(spec).files;
const text = (rel) => Buffer.from(files.find((f) => f.path === rel).data).toString("utf8");
const script = text("42/media/scripts/vehicles/P21.txt");
const lua = text("42/media/lua/shared/P21/Liveries.lua");
const block = (vid) => script.slice(script.indexOf(`vehicle ${vid}\n`), script.indexOf("\n    }\n", script.indexOf(`vehicle ${vid}\n`)));
const order = (b, marks) => marks.map((m) => b.indexOf(m));
const ct = order(block("P21_Cybertruck_Patrol"), ["template! = MinidoracatTesla_Body_Cybertruck,", "carModelName",
  "template = MinidoracatTesla_Lightbar_Cybertruck/part/lightbar,", "rightCol = 0;0;1,",
  "template = MinidoracatTesla_PushBar_Cybertruck/part/TeslaPushBar,", "skin"]);
assert(ct.every((v, i) => v >= 0 && (i === 0 || v > ct[i - 1])), `Cybertruck order ${ct}`);
const m3 = block("P21_Model3_Taxi");
assert(m3.indexOf("template = MinidoracatTesla_TaxiSign_Model3/part/TeslaTaxiSign,") > m3.indexOf("carModelName")
  && m3.indexOf("TeslaTaxiSign") < m3.indexOf("skin") && !m3.includes("lightbar") && !m3.includes("PushBar"), m3);
assert(block("P21_ModelY_Unit").includes("template = MinidoracatTesla_PushBar_ModelY/part/TeslaPushBar,"));
assert(!/PushBar|TaxiSign|lightbar/.test(block("P21_ModelS_Plain")), "a plain livery gets none of the parts");
assert(/P21_Model3_Taxi .*, taxi sign\)/.test(text("README.txt")) && /P21_Cybertruck_Patrol .*, lightbar, push bar\)/.test(text("README.txt")),
  "README lists the parts");
console.log("(b) PASS: part lines in order, only where asked");

// (c) read back and rebuilt byte for byte (an existing pack is appended to only when this holds)
const parsed = packgen.parseExistingPackTexts(text("42/mod.info"), lua, script);
const flags = parsed.entries.map((e) => `${e.vehicleId}:${e.lightbar ? "L" : ""}${e.pushbar ? "P" : ""}${e.taxiSign ? "T" : ""}`);
assert.deepEqual(flags, ["P21_Cybertruck_Patrol:LP", "P21_Model3_Taxi:T", "P21_ModelY_Unit:P", "P21_ModelS_Plain:"]);
packgen.verifyLosslessExistingPack(parsed, lua, script);
// a pack written before these options (no part lines) still reads back without them
const old = packgen.buildPackFiles({ modId: "P21", modName: "P21", entries: [entry({ car: "model_3", suffix: "Old", lightbar: true })] }).files;
const oldText = (rel) => Buffer.from(old.find((f) => f.path === rel).data).toString("utf8");
const oldParsed = packgen.parseExistingPackTexts(oldText("42/mod.info"), oldText("42/media/lua/shared/P21/Liveries.lua"),
  oldText("42/media/scripts/vehicles/P21.txt"));
assert(!oldParsed.entries[0].pushbar && !oldParsed.entries[0].taxiSign && oldParsed.entries[0].lightbar);
packgen.verifyLosslessExistingPack(oldParsed, oldText("42/media/lua/shared/P21/Liveries.lua"), oldText("42/media/scripts/vehicles/P21.txt"));
// a hand-removed part line reads back as a livery without it: the rebuild matches, nothing to refuse
const removed = script.replace("        template = MinidoracatTesla_PushBar_ModelY/part/TeslaPushBar,\n", "");
const reParsed = packgen.parseExistingPackTexts(text("42/mod.info"), lua, removed);
assert(!reParsed.entries.find((e) => e.vehicleId === "P21_ModelY_Unit").pushbar);
packgen.verifyLosslessExistingPack(reParsed, lua, removed);
// a part line edited by hand (another car's template) is refused
const edited = script.replace("MinidoracatTesla_PushBar_ModelY/part/TeslaPushBar", "MinidoracatTesla_PushBar_Model3/part/TeslaPushBar");
assert.throws(() => packgen.verifyLosslessExistingPack(packgen.parseExistingPackTexts(text("42/mod.info"), lua, edited), lua, edited),
  /edited by hand/);
console.log("(c) PASS: flags read back, lossless rebuild, an old pack unchanged, a removed line read as off, an edited one refused");

// (d) the CLI: --taxi-sign with --lightbar stops before baking; a pack with the push bar takes a taxi sign livery
const bake = (args) => spawnSync("bun", [path.join(root, "scripts", "livery", "bake.js"), ...args], { cwd: root, encoding: "utf8" });
const packOf = (car) => path.join(root, "temp", "livery-packs", car);
const modDir = path.join(work, "mod");
let r = bake(["--car", "model_3", "--pack", packOf("model_3"), "--mod", modDir, "--mod-id", "P21", "--id", "Both", "--name", "Both",
  "--taxi-sign", "--lightbar"]);
assert(r.status !== 0 && /same roof mount/.test(r.stderr + r.stdout) && !fs.existsSync(modDir), "taxi sign + lightbar refused, nothing written");
r = bake(["--car", "cybertruck", "--pack", packOf("cybertruck"), "--mod", modDir, "--mod-id", "P21", "--id", "Unit", "--name", "Unit", "--pushbar"]);
assert.equal(r.status, 0, r.stderr || r.stdout);
r = bake(["--car", "model_3", "--pack", packOf("model_3"), "--mod", modDir, "--id", "Taxi", "--name", "Taxi", "--taxi-sign"]);
assert.equal(r.status, 0, r.stderr || r.stdout);
const cliScript = fs.readFileSync(path.join(modDir, "42", "media", "scripts", "vehicles", "P21.txt"), "utf8");
assert(cliScript.includes("template = MinidoracatTesla_PushBar_Cybertruck/part/TeslaPushBar,")
  && cliScript.includes("template = MinidoracatTesla_TaxiSign_Model3/part/TeslaTaxiSign,"), cliScript);
r = bake(["--car", "model_s", "--pack", packOf("model_s"), "--mod", modDir, "--id", "S", "--name", "S", "--pushbar"]);
assert(r.status !== 0 && /--pushbar is not supported/.test(r.stderr + r.stdout), "push bar on a Model S refused");
console.log("(d) PASS: CLI flags written, appended without loss, unsupported refused");
