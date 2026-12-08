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

// (e) the lens colours (LIGHTBAR_COLORS) and the pack's own parts (--part, architecture.md 13)
assert.equal(code(() => packgen.validateEntry("P", entry({ car: "model_3", lightbar: "purple" }))), "lightbarColor");
assert.equal(packgen.validateEntry("P", entry({ car: "model_3", lightbar: true })).lightbar, "redblue", "true is red / blue");
for (const bad of [["P_A/part/Engine"], ["Other_A/part/TeslaLiveryA"], ["P_A/part/TeslaLiveryA", "P_B/part/TeslaLiveryA"],
  ["P_A/part/TeslaLivery"], ["P_A/TeslaLiveryA"]]) {
  assert.equal(code(() => packgen.validateEntry("P", entry({ car: "model_3", parts: bad }))), "partBad", bad.join(" "));
}
const spec2 = {
  modId: "P22", modName: "P22", entries: [
    entry({ car: "model_3", suffix: "Fire", lightbar: "red", pushbar: true,
      parts: ["P22_Aero_Model3/part/TeslaLiveryAero", "P22_Dummy_Model3/part/TeslaLiveryDummy"] }),
    entry({ car: "model_x", suffix: "Ems", lightbar: "blue" }),
    entry({ car: "cybertruck", suffix: "Cop", lightbar: true }),
  ],
};
const files2 = packgen.buildPackFiles(spec2).files;
const text2 = (rel) => Buffer.from(files2.find((f) => f.path === rel).data).toString("utf8");
const script2 = text2("42/media/scripts/vehicles/P22.txt");
const lua2 = text2("42/media/lua/shared/P22/Liveries.lua");
const block2 = (vid) => script2.slice(script2.indexOf(`vehicle ${vid}\n`), script2.indexOf("\n    }\n", script2.indexOf(`vehicle ${vid}\n`)));
const fire = order(block2("P22_Model3_Fire"), ["template = MinidoracatTesla_LightbarRed_Model3/part/lightbar,",
  "leftCol = 1;0;0,", "rightCol = 1;0;0,", "template = MinidoracatTesla_PushBar_Model3/part/TeslaPushBar,",
  "template = P22_Aero_Model3/part/TeslaLiveryAero,", "template = P22_Dummy_Model3/part/TeslaLiveryDummy,", "skin"]);
assert(fire.every((v, i) => v >= 0 && (i === 0 || v > fire[i - 1])), `Model 3 Fire order ${fire}`);
assert(block2("P22_ModelX_Ems").includes("template = MinidoracatTesla_LightbarBlue_ModelX/part/lightbar,")
  && block2("P22_ModelX_Ems").includes("leftCol = 0;0;1,\n            rightCol = 0;0;1,"), block2("P22_ModelX_Ems"));
assert(block2("P22_Cybertruck_Cop").includes("template = MinidoracatTesla_Lightbar_Cybertruck/part/lightbar,")
  && block2("P22_Cybertruck_Cop").includes("leftCol = 1;0;0,\n            rightCol = 0;0;1,"), "true: the red / blue bar as before");
assert(/P22_Model3_Fire .*, lightbar \(red\), push bar, own part TeslaLiveryAero, own part TeslaLiveryDummy\)/.test(text2("README.txt"))
  && /P22_Cybertruck_Cop .*, lightbar\)/.test(text2("README.txt")), "README names the colour");
const parsed2 = packgen.parseExistingPackTexts(text2("42/mod.info"), lua2, script2);
assert.deepEqual(parsed2.entries.map((e) => [e.lightbar, e.parts]), [["red", ["P22_Aero_Model3/part/TeslaLiveryAero",
  "P22_Dummy_Model3/part/TeslaLiveryDummy"]], ["blue", []], ["redblue", []]]);
packgen.verifyLosslessExistingPack(parsed2, lua2, script2);
// a colour template swapped by hand (the lights left red / red) or a part line dropped from the rebuild is refused
const swapped = script2.replace("MinidoracatTesla_LightbarRed_Model3", "MinidoracatTesla_Lightbar_Model3");
assert.throws(() => packgen.verifyLosslessExistingPack(packgen.parseExistingPackTexts(text2("42/mod.info"), lua2, swapped),
  lua2, swapped), /edited by hand/);
// the main MOD never names a part TeslaLivery*: those ids are the packs' (vehicle_parts.py --extra lets them through)
const VEH = path.join(root, "MOD", "MinidoracatTeslaFor42", "Contents", "mods", "MinidoracatTeslaFor42", "42", "media", "scripts", "vehicles");
assert.deepEqual(fs.readdirSync(VEH).filter((f) => fs.readFileSync(path.join(VEH, f), "utf8").includes("TeslaLivery")), []);
console.log("(e) PASS: lens colours and own parts written, read back losslessly, bad ones refused; no TeslaLivery id in the MOD");

// (f) the CLI: --lightbar red and two --part in order; a bad colour or part stops before anything is written; the
// pack's own part templates resolved by vehicle_parts.py --extra, a part that replaces one of the car's refused
const modDir2 = path.join(work, "mod2");
const base3 = ["--car", "model_3", "--pack", packOf("model_3"), "--mod", modDir2, "--mod-id", "P23"];
r = bake([...base3, "--id", "Fire", "--name", "Fire", "--lightbar", "purple"]);
assert(r.status !== 0 && /Unknown lightbar colour/.test(r.stderr + r.stdout) && !fs.existsSync(modDir2), "bad colour refused");
r = bake([...base3, "--id", "Fire", "--name", "Fire", "--part", "P23_A_Model3/part/Engine"]);
assert(r.status !== 0 && /Own part/.test(r.stderr + r.stdout) && !fs.existsSync(modDir2), "bad part refused");
r = bake([...base3, "--id", "Fire", "--name", "Fire", "--lightbar", "red", "--part", "P23_Aero_Model3/part/TeslaLiveryAero",
  "--part", "P23_Dummy_Model3/part/TeslaLiveryDummy"]);
assert.equal(r.status, 0, r.stderr || r.stdout);
const scripts3 = path.join(modDir2, "42", "media", "scripts");
const cli3 = fs.readFileSync(path.join(scripts3, "vehicles", "P23.txt"), "utf8");
assert(order(cli3, ["MinidoracatTesla_LightbarRed_Model3/part/lightbar,", "rightCol = 1;0;0,", "P23_Aero_Model3/part/TeslaLiveryAero,",
  "P23_Dummy_Model3/part/TeslaLiveryDummy,", "skin"]).every((v, i, a) => v >= 0 && (i === 0 || v > a[i - 1])), cli3);
const own = (id) => `    template vehicle P23_${id}_Model3\n    {\n        part TeslaLivery${id}\n        {\n`
  + `            category = nodisplay,\n            setAllModelsVisible = false,\n        }\n    }\n`;
fs.writeFileSync(path.join(scripts3, "vehicles", "P23_parts.txt"), `module Base\n{\n${own("Aero")}${own("Dummy")}}\n`);
const parts = (args) => spawnSync("python", [path.join(root, "scripts", "vehicle_parts.py"), "--extra", scripts3, ...args],
  { cwd: root, encoding: "utf8" }).stdout;
let out = parts([]);
assert(/extra P23_Model3_Fire: .*part order base \+ lightbar \+ TeslaLiveryAero \+ TeslaLiveryDummy\r?$/m.test(out), out);
// planted: the pack's template replaces the car's Engine part in place (same ids and order; only the content differs)
fs.writeFileSync(path.join(scripts3, "vehicles", "P23_parts.txt"), `module Base\n{\n${own("Aero")}${own("Dummy")}`
  + `    template vehicle P23_Bad_Model3\n    {\n        part Engine\n        {\n            category = nodisplay,\n        }\n    }\n}\n`);
fs.writeFileSync(path.join(scripts3, "vehicles", "P23.txt"), cli3.replace("        skin\n", "        template = P23_Bad_Model3/part/Engine,\n        skin\n"));
out = parts([]);
assert(/extra P23_Model3_Fire: .*part order DIFFERENT/.test(out), out);
console.log("(f) PASS: CLI colour and parts in order, bad ones stop early, vehicle_parts.py --extra passes own parts and refuses a replaced part");

// (g) a rebake keeps the vehicle's parts in order and may only add after them (--replace-parts lets one never
// published drop them); vehicle_parts.py --extra fails a pack's part id twice, a template outside module Base, and a
// car with more than 128 parts (MP's signed byte part index)
const modDir4 = path.join(work, "mod4");
const base4 = ["--car", "model_3", "--pack", packOf("model_3"), "--mod", modDir4, "--mod-id", "P24", "--id", "Fire", "--name", "Fire"];
const veh4 = path.join(modDir4, "42", "media", "scripts", "vehicles", "P24.txt");
r = bake([...base4, "--lightbar", "red", "--part", "P24_Aero_Model3/part/TeslaLiveryAero", "--part", "P24_Dummy_Model3/part/TeslaLiveryDummy"]);
assert.equal(r.status, 0, r.stderr || r.stdout);
const first4 = fs.readFileSync(veh4, "utf8");
for (const bad of [["--part", "P24_Dummy_Model3/part/TeslaLiveryDummy"], // Aero dropped, Dummy moved up
  ["--part", "P24_Aero_Model3/part/TeslaLiveryAero", "--part", "P24_Dummy_Model3/part/TeslaLiveryDummy"], // the bar dropped
  ["--lightbar", "red", "--part", "P24_Dummy_Model3/part/TeslaLiveryDummy", "--part", "P24_Aero_Model3/part/TeslaLiveryAero"]]) {
  r = bake([...base4, ...bad]);
  assert(r.status !== 0 && /already has the parts lightbar, TeslaLiveryAero, TeslaLiveryDummy/.test(r.stderr + r.stdout), bad.join(" "));
  assert.equal(fs.readFileSync(veh4, "utf8"), first4, "a refused rebake writes nothing");
}
r = bake([...base4, "--lightbar", "blue", "--part", "P24_Aero_Model3/part/TeslaLiveryAero", "--part", "P24_Dummy_Model3/part/TeslaLiveryDummy",
  "--part", "P24_Fin_Model3/part/TeslaLiveryFin"]);
assert.equal(r.status, 0, "another lens colour and a part added at the end: " + (r.stderr || r.stdout));
assert(fs.readFileSync(veh4, "utf8").includes("template = P24_Fin_Model3/part/TeslaLiveryFin,"));
r = bake([...base4, "--replace-parts"]);
assert.equal(r.status, 0, r.stderr || r.stdout);
assert(!fs.readFileSync(veh4, "utf8").includes("TeslaLivery"), "--replace-parts: the parts gone");
// vehicle_parts.py --extra on hand-written scripts
const scripts4 = path.join(work, "extra4");
fs.mkdirSync(path.join(scripts4, "vehicles"), { recursive: true });
const tpl4 = (name, part) => `    template vehicle P24_${name}_Model3\n    {\n        part TeslaLivery${part}\n        {\n`
  + `            category = nodisplay,\n            setAllModelsVisible = false,\n        }\n    }\n`;
const car4 = (lines) => `module Base\n{\n    vehicle P24_Model3_Fire\n    {\n        template! = MinidoracatTesla_Body_Model3,\n`
  + `        carModelName = MinidoracatTesla_Model3,\n${lines.map((l) => `        template = ${l},\n`).join("")}`
  + `        skin\n        {\n            texture = Vehicles/MinidoracatTesla_Model3_StealthGrey,\n        }\n    }\n}\n`;
const check4 = (parts4, car) => {
  fs.writeFileSync(path.join(scripts4, "vehicles", "P24_parts.txt"), parts4);
  fs.writeFileSync(path.join(scripts4, "vehicles", "P24.txt"), car);
  const p = spawnSync("python", [path.join(root, "scripts", "vehicle_parts.py"), "--extra", scripts4], { cwd: root, encoding: "utf8" });
  return { status: p.status, out: p.stdout + p.stderr };
};
let g = check4(`module Base\n{\n${tpl4("Aero", "Aero")}${tpl4("Twin", "Twin")}}\n`,
  car4(["P24_Aero_Model3/part/TeslaLiveryAero", "P24_Twin_Model3/part/TeslaLiveryTwin"]));
assert(g.status === 0 && /extra P24_Model3_Fire: .*base \+ TeslaLiveryAero \+ TeslaLiveryTwin\r?$/m.test(g.out), g.out);
g = check4(`module Base\n{\n${tpl4("Aero", "Aero")}${tpl4("Twin", "Aero")}}\n`,
  car4(["P24_Aero_Model3/part/TeslaLiveryAero", "P24_Twin_Model3/part/TeslaLiveryAero"]));
assert(g.status !== 0 && /own part id twice: TeslaLiveryAero \(P24_Twin_Model3\/part\/TeslaLiveryAero\)/.test(g.out), g.out);
g = check4(`module P24\n{\n${tpl4("Aero", "Aero")}}\n`, car4(["P24_Aero_Model3/part/TeslaLiveryAero"]));
assert(g.status !== 0 && /template P24_Aero_Model3: not found in module Base/.test(g.out), g.out);
// the Model 3 body has 46 parts: 82 more is 128 (indices 0-127, the last a signed byte holds), 83 more is 129
const many = (k) => Array.from({ length: k }, (_, i) => `P${i}`);
const manyCheck = (k) => check4(`module Base\n{\n${many(k).map((n) => tpl4(n, n)).join("")}}\n`,
  car4(many(k).map((n) => `P24_${n}_Model3/part/TeslaLivery${n}`)));
g = manyCheck(82);
assert(g.status === 0 && /extra P24_Model3_Fire: 128 parts/.test(g.out), g.out);
g = manyCheck(83);
assert(g.status !== 0 && /129 parts: MP sends a part's index as a signed byte/.test(g.out), g.out);
console.log("(g) PASS: a rebake keeps the parts' order (only adds), --replace-parts drops them; --extra fails a part id twice, a template outside Base, 129 parts (128 pass)");
