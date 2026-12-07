#!/usr/bin/env bun
"use strict";
// Review round 2: name that reads like HSV, meta.json naming two cars, hand-edited mod.info / README kept on append.
const fs = require("node:fs");
const path = require("node:path");
const assert = require("node:assert/strict");
const { spawnSync } = require("node:child_process");
const root = path.resolve(__dirname, "..", "..");
const packgen = require(path.join(root, "scripts", "livery", "packgen.js"));
const work = path.join(root, "temp", "livery-checks", "_work_19");
fs.rmSync(work, { recursive: true, force: true });
fs.mkdirSync(work, { recursive: true });
const bake = (args) => spawnSync("bun", [path.join(root, "scripts", "livery", "bake.js"), ...args], { cwd: root, encoding: "utf8" });
const ct = ["--car", "cybertruck", "--pack", path.join(root, "temp", "livery-packs", "cybertruck")];
const modDir = path.join(work, "mod");
const mk = (id, name, extra = []) => bake([...ct, "--mod", modDir, "--mod-id", "R2Pack", "--id", id, "--name", name, ...extra]);

// 1) a name that reads like the colors line: the pack is still the tool's own, and the real colour survives
let r = mk("A", "paint h = 0, s = 0, v = 0", ["--base", "#C81E1E"]);
assert.equal(r.status, 0, r.stderr);
const luaPath = path.join(modDir, "42/media/lua/shared/R2Pack/Liveries.lua");
const lua1 = fs.readFileSync(luaPath, "utf8");
r = mk("B", "second");
assert.equal(r.status, 0, "append after an HSV-like name: " + r.stderr);
const lua2 = fs.readFileSync(luaPath, "utf8");
assert.ok(lua2.startsWith(lua1.slice(0, lua1.lastIndexOf("}") )) || lua2.includes(lua1.match(/colors = .*/)[0]), "first entry's colors kept");
assert.ok(!/colors = \{ \{ h = 0, s = 0, v = 0/.test(lua2.split("R2Pack_Cybertruck_B")[0]), "the name's numbers did not become the colour");

// 2) hand-edited mod.info and README.txt are kept; the Lua and script still get the new livery
const infoPath = path.join(modDir, "42/mod.info");
const readmePath = path.join(modDir, "README.txt");
fs.appendFileSync(infoPath, "poster=poster.png\n");
fs.writeFileSync(readmePath, "my own notes\n");
r = mk("C", "third");
assert.equal(r.status, 0, r.stderr);
assert.ok(fs.readFileSync(infoPath, "utf8").endsWith("poster=poster.png\n"), "mod.info kept");
assert.equal(fs.readFileSync(readmePath, "utf8"), "my own notes\n", "README.txt kept");
assert.ok(/Kept 42\/mod\.info/.test(r.stderr) && /Kept README\.txt/.test(r.stderr), "told which files were kept: " + r.stderr);
assert.ok(/^  - Base\.R2Pack_Cybertruck_C /m.test(r.stderr), "the kept README's missing livery line is printed: " + r.stderr);
assert.ok(fs.readFileSync(luaPath, "utf8").includes("R2Pack_Cybertruck_C"), "new livery written");

// 3) untouched pack: mod.info / README are rewritten (the README lists the new livery)
const mod2 = path.join(work, "mod2");
const mk2 = (id) => bake([...ct, "--mod", mod2, "--mod-id", "R2Clean", "--id", id, "--name", id]);
assert.equal(mk2("A").status, 0);
r = mk2("B");
assert.equal(r.status, 0, r.stderr);
assert.ok(!/Kept /.test(r.stderr), "nothing kept in a pack nobody edited: " + r.stderr);
assert.ok(fs.readFileSync(path.join(mod2, "README.txt"), "utf8").includes("R2Clean_Cybertruck_B"), "README lists the new livery");

// 4) meta.json naming two cars, or no known car
assert.throws(() => packgen.resolveCarInfo("cybertruck", { car: "cybertruck", scriptName: "Base.MinidoracatTesla_ModelY" }), /names two cars/);
assert.throws(() => packgen.resolveCarInfo("cybertruck", { car: "cybertuck" }), /does not name a known car/);
assert.equal(packgen.resolveCarInfo("cybertruck", { car: "cybertruck", scriptName: "Base.MinidoracatTesla_Cybertruck" }).car, "cybertruck");
assert.equal(packgen.resolveCarInfo("cybertruck", undefined).car, "cybertruck");
// 5) (round 3) the name changed in mod.info alone: the README is still the tool's own and gets the new livery
const mod3 = path.join(work, "mod3");
const mk3 = (id) => bake([...ct, "--mod", mod3, "--mod-id", "R3Pack", "--id", id, "--name", id]);
assert.equal(mk3("A").status, 0);
const info3 = path.join(mod3, "42/mod.info");
fs.writeFileSync(info3, fs.readFileSync(info3, "utf8").replace(/^name=.*$/m, "name=Renamed Pack"));
r = mk3("B");
assert.equal(r.status, 0, r.stderr);
const readme3 = fs.readFileSync(path.join(mod3, "README.txt"), "utf8");
assert.ok(!/Kept README/.test(r.stderr) && readme3.includes("R3Pack_Cybertruck_B") && readme3.startsWith("Renamed Pack (R3Pack)"), "README rewritten under the new name: " + r.stderr);
assert.ok(fs.readFileSync(info3, "utf8").includes("name=Renamed Pack"), "mod.info keeps the new name");

// 6) (round 3) the pack builder takes the game's hue limit and only the cars it knows
const png = new Uint8Array(fs.readFileSync(path.join(mod3, "42/media/textures/Vehicles/R3Pack_Cybertruck_A.png")));
const entry = (o) => Object.assign({ car: "cybertruck", suffix: "X", name: "x", uv: 1, hsv: { h: 0.5, s: 0.5, v: 0.5 }, pngBytes: png }, o);
const build = (o) => packgen.buildPackFiles({ modId: "R3Api", entries: [entry(o)] });
assert.ok(build({ hsv: { h: 0.999, s: 1, v: 1 } }));
assert.throws(() => build({ hsv: { h: 0.9995, s: 1, v: 1 } }), /0 <= h <= 0\.999/);
assert.throws(() => build({ car: undefined, meta: { car: "model_z", scriptName: "Base.MinidoracatTesla_ModelZ" } }), /not a Tesla Collection car/);
console.log("PASS: round 2 (HSV-like name, kept mod.info/README, meta car consistency)");
