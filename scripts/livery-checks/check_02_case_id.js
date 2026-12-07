#!/usr/bin/env bun
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const crypto = require("node:crypto");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..", "..");
const packgen = require(path.join(root, "scripts", "livery", "packgen.js"));

const work = path.join(root, "temp", "livery-checks", "_work_02");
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
    for (const ent of fs.readdirSync(d, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      const full = path.join(d, ent.name);
      if (ent.isDirectory()) walk(full);
      else out[path.relative(dir, full).replace(/\\/g, "/")] = crypto.createHash("sha256").update(fs.readFileSync(full)).digest("hex");
    }
  }
  walk(dir);
  return out;
}

const modDir = path.join(work, "mod");
let r = runBake([
  "--car", "cybertruck",
  "--pack", path.join(root, "temp", "livery-packs", "cybertruck"),
  "--mod", modDir,
  "--mod-id", "CaseMod",
  "--mod-name", "Case Mod",
  "--id", "Camo",
  "--name", "Camo One",
]);
if (r.status !== 0) {
  console.error("Initial creation failed:", r.stderr || r.stdout);
  process.exit(1);
}

const hashesBefore = hashDir(modDir);
// 1) Appending --id camo (differs only by case) must FAIL and mention existing spelling "CaseMod_Cybertruck_Camo"
r = runBake([
  "--car", "cybertruck",
  "--pack", path.join(root, "temp", "livery-packs", "cybertruck"),
  "--mod", modDir,
  "--id", "camo",
  "--name", "Camo Lower",
]);
const hashesAfter = hashDir(modDir);
if (r.status === 0) {
  console.error("FAIL: appending --id camo replaced CaseMod_Cybertruck_Camo instead of failing");
  process.exit(1);
}
const msg = (r.stderr || r.stdout);
if (!msg.includes("CaseMod_Cybertruck_Camo")) {
  console.error("FAIL: error message did not include existing ID spelling CaseMod_Cybertruck_Camo. Got:", msg);
  process.exit(1);
}
if (JSON.stringify(hashesBefore) !== JSON.stringify(hashesAfter)) {
  console.error("FAIL: modDir was modified on case-conflict error");
  process.exit(1);
}
console.log("PASS 1: case-only conflict rejected with existing spelling:", msg.trim().split("\n")[0]);

// 2) Exact same ID "Camo" replaces in-place
r = runBake([
  "--car", "cybertruck",
  "--pack", path.join(root, "temp", "livery-packs", "cybertruck"),
  "--mod", modDir,
  "--id", "Camo",
  "--name", "Camo Replaced",
]);
if (r.status !== 0) {
  console.error("FAIL: exact ID replacement failed:", r.stderr || r.stdout);
  process.exit(1);
}
const lua = fs.readFileSync(path.join(modDir, "42", "media", "lua", "shared", "CaseMod", "Liveries.lua"), "utf8");
if (!lua.includes('id = "CaseMod_Cybertruck_Camo"') || !lua.includes('name = "Camo Replaced"')) {
  console.error("FAIL: exact ID replacement did not preserve ID or update name");
  process.exit(1);
}
console.log("PASS 2: exact ID replacement preserved CaseMod_Cybertruck_Camo");

// 3) packgen.buildPackFiles with Camo and camo should mention existing spelling
let caught = "";
try {
  packgen.buildPackFiles({
    modId: "CaseMod",
    modName: "Case Mod",
    entries: [
      { car: "cybertruck", suffix: "Camo", name: "A", uv: 1, hsv: { h: 0, s: 0.5, v: 0.5 }, pngBytes: new Uint8Array(16) },
      { car: "cybertruck", suffix: "camo", name: "B", uv: 1, hsv: { h: 0, s: 0.5, v: 0.5 }, pngBytes: new Uint8Array(16) },
    ],
  });
} catch (err) {
  caught = err.message;
}
if (!caught || !caught.includes("CaseMod_Cybertruck_Camo")) {
  console.error("FAIL: packgen.buildPackFiles did not report existing spelling. Got:", caught);
  process.exit(1);
}
console.log("PASS 3: buildPackFiles reported existing spelling:", caught);
