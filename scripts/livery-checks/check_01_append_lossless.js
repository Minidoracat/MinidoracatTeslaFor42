#!/usr/bin/env bun
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const crypto = require("node:crypto");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..", "..");
const work = path.join(root, "temp", "livery-checks", "_work_01");
fs.rmSync(work, { recursive: true, force: true });
fs.mkdirSync(work, { recursive: true });

function runBake(args) {
  return spawnSync("bun", [path.join(root, "scripts", "livery", "bake.js"), ...args], {
    cwd: root,
    encoding: "utf8",
  });
}

function hashDir(dir) {
  const out = {};
  function walk(d) {
    const ents = fs.readdirSync(d, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name));
    for (const ent of ents) {
      const full = path.join(d, ent.name);
      if (ent.isDirectory()) walk(full);
      else {
        const rel = path.relative(dir, full).replace(/\\/g, "/");
        out[rel] = crypto.createHash("sha256").update(fs.readFileSync(full)).digest("hex");
      }
    }
  }
  walk(dir);
  return out;
}

const modDir = path.join(work, "mod");
// Setup initial pack with Cybertruck
let r = runBake([
  "--car", "cybertruck",
  "--pack", path.join(root, "temp", "livery-packs", "cybertruck"),
  "--mod", modDir,
  "--mod-id", "TestPack01",
  "--mod-name", "Test Pack 01",
  "--id", "Base1",
  "--name", "Cyber Base 1",
]);
if (r.status !== 0) {
  console.error("Initial creation failed:", r.stderr || r.stdout);
  process.exit(1);
}

const ctTexPath = path.join(modDir, "42", "media", "textures", "Vehicles", "TestPack01_Cybertruck_Base1.png");
const ctTexBefore = fs.readFileSync(ctTexPath);
const luaPath = path.join(modDir, "42", "media", "lua", "shared", "TestPack01", "Liveries.lua");
const scriptPath = path.join(modDir, "42", "media", "scripts", "vehicles", "TestPack01.txt");

// (a) Append Model Y via tool -> succeeds, Cybertruck entry & PNG bytes unchanged
r = runBake([
  "--car", "model_y",
  "--pack", path.join(root, "temp", "livery-packs", "model_y"),
  "--mod", modDir,
  "--id", "City",
  "--name", "Model Y City",
]);
if (r.status !== 0) {
  console.error("(a) Append failed:", r.stderr || r.stdout);
  process.exit(1);
}
const ctTexAfter = fs.readFileSync(ctTexPath);
if (!ctTexBefore.equals(ctTexAfter)) {
  console.error("(a) Existing texture bytes changed after append");
  process.exit(1);
}
const luaAfterA = fs.readFileSync(luaPath, "utf8");
if (!luaAfterA.includes('id = "TestPack01_Cybertruck_Base1"') || !luaAfterA.includes('id = "TestPack01_ModelY_City"')) {
  console.error("(a) Expected both entries in Liveries.lua");
  process.exit(1);
}
console.log("(a) PASS: clean append preserved existing entry and texture bytes");

// (b) Manually add `picture = "media/textures/X/app.png",` -> must fail with non-zero, zero files written
const modDirB = path.join(work, "mod_b");
fs.cpSync(modDir, modDirB, { recursive: true });
const luaPathB = path.join(modDirB, "42", "media", "lua", "shared", "TestPack01", "Liveries.lua");
let luaB = fs.readFileSync(luaPathB, "utf8");
luaB = luaB.replace(
  '    colors = { { h =',
  '    picture = "media/textures/X/app.png",\n    colors = { { h ='
);
fs.writeFileSync(luaPathB, luaB, "utf8");
const hashesBeforeB = hashDir(modDirB);
const outPngB = path.join(work, "should_not_exist_b.png");

r = runBake([
  "--car", "model_3",
  "--pack", path.join(root, "temp", "livery-packs", "model_3"),
  "--mod", modDirB,
  "--id", "Track",
  "--name", "Model 3 Track",
  "--out", outPngB,
]);
const hashesAfterB = hashDir(modDirB);
if (r.status === 0) {
  console.error("(b) FAIL: append succeeded on manually edited Liveries.lua (dropped picture)");
  process.exit(1);
}
if (JSON.stringify(hashesBeforeB) !== JSON.stringify(hashesAfterB)) {
  console.error("(b) FAIL: files in modDirB changed despite rejection");
  process.exit(1);
}
if (fs.existsSync(outPngB)) {
  console.error("(b) FAIL: --out PNG was written even though mod pack validation failed");
  process.exit(1);
}
console.log("(b) PASS: rejected manual picture field without touching any file:", (r.stderr || r.stdout).trim().split("\n")[0]);

// (c) Manually add trailer entry without `colors` + vehicle block -> must fail, zero files written
const modDirC = path.join(work, "mod_c");
fs.cpSync(modDir, modDirC, { recursive: true });
const luaPathC = path.join(modDirC, "42", "media", "lua", "shared", "TestPack01", "Liveries.lua");
const scriptPathC = path.join(modDirC, "42", "media", "scripts", "vehicles", "TestPack01.txt");
fs.appendFileSync(
  luaPathC,
  'MinidoracatTeslaLiveries[#MinidoracatTeslaLiveries + 1] = {\n' +
    '    api = 1,\n' +
    '    id = "TestPack01_SemiTrailer_ManualVan",\n' +
    '    base = "MinidoracatTesla_SemiTrailer",\n' +
    '    uv = 1,\n' +
    '    name = "Manual Van",\n' +
    '}\n',
  "utf8"
);
let scriptC = fs.readFileSync(scriptPathC, "utf8");
scriptC = scriptC.replace(
  /\}\s*$/,
  '    vehicle TestPack01_SemiTrailer_ManualVan\n' +
    '    {\n' +
    '        template! = MinidoracatTesla_Body_SemiTrailer,\n' +
    '        carModelName = MinidoracatTesla_SemiTrailer,\n' +
    '        skin\n' +
    '        {\n' +
    '            texture = Vehicles/TestPack01_SemiTrailer_ManualVan,\n' +
    '        }\n' +
    '    }\n' +
    '}\n'
);
fs.writeFileSync(scriptPathC, scriptC, "utf8");
const hashesBeforeC = hashDir(modDirC);
const outPngC = path.join(work, "should_not_exist_c.png");

r = runBake([
  "--car", "model_3",
  "--pack", path.join(root, "temp", "livery-packs", "model_3"),
  "--mod", modDirC,
  "--id", "Track",
  "--name", "Model 3 Track",
  "--out", outPngC,
]);
const hashesAfterC = hashDir(modDirC);
if (r.status === 0) {
  console.error("(c) FAIL: append succeeded on manually added no-colors trailer entry");
  process.exit(1);
}
if (JSON.stringify(hashesBeforeC) !== JSON.stringify(hashesAfterC)) {
  console.error("(c) FAIL: files in modDirC changed despite rejection");
  process.exit(1);
}
if (fs.existsSync(outPngC)) {
  console.error("(c) FAIL: --out PNG was written even though mod pack validation failed");
  process.exit(1);
}
console.log("(c) PASS: rejected manual no-colors trailer entry without touching any file:", (r.stderr || r.stdout).trim().split("\n")[0]);
