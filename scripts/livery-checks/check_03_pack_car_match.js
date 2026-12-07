#!/usr/bin/env bun
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..", "..");
const work = path.join(root, "temp", "livery-checks", "_work_03");
fs.rmSync(work, { recursive: true, force: true });
fs.mkdirSync(work, { recursive: true });

function runBake(args) {
  return spawnSync("bun", [path.join(root, "scripts", "livery", "bake.js"), ...args], {
    cwd: root,
    encoding: "utf8",
  });
}

// (a) --pack model_y without --car -> must infer model_y from meta.json
const modDirA = path.join(work, "mod_a");
const outPngA = path.join(work, "modely_inferred.png");
let r = runBake([
  "--pack", path.join(root, "temp", "livery-packs", "model_y"),
  "--mod", modDirA,
  "--mod-id", "InferPack",
  "--mod-name", "Infer Pack",
  "--id", "Blue",
  "--name", "Model Y Blue",
  "--out", outPngA,
  "--json",
]);
if (r.status !== 0) {
  console.error("(a) FAIL: bake with --pack model_y and no --car failed:", r.stderr || r.stdout);
  process.exit(1);
}
const info = JSON.parse(r.stdout);
if (info.car !== "model_y") {
  console.error(`(a) FAIL: expected car="model_y", got "${info.car}"`);
  process.exit(1);
}
if (!info.mod || info.mod.vehicleId !== "InferPack_ModelY_Blue") {
  console.error(`(a) FAIL: expected vehicleId="InferPack_ModelY_Blue", got ${JSON.stringify(info.mod)}`);
  process.exit(1);
}
const readmeA = fs.readFileSync(path.join(modDirA, "README.txt"), "utf8");
if (!readmeA.includes("CC BY-NC 4.0") || !readmeA.includes("Tesla Model Y (Performance)")) {
  console.error("(a) FAIL: README.txt missing Model Y CC BY-NC attribution");
  process.exit(1);
}
console.log("(a) PASS: inferred car=model_y and InferPack_ModelY_Blue from pack meta.json");

// (b) --pack model_y with mismatched --car cybertruck -> must fail before writing files
const outPngB = path.join(work, "mismatch.png");
r = runBake([
  "--pack", path.join(root, "temp", "livery-packs", "model_y"),
  "--car", "cybertruck",
  "--out", outPngB,
]);
if (r.status === 0) {
  console.error("(b) FAIL: mismatched --pack model_y and --car cybertruck succeeded");
  process.exit(1);
}
if (fs.existsSync(outPngB)) {
  console.error("(b) FAIL: output PNG was written despite pack/car mismatch");
  process.exit(1);
}
console.log("(b) PASS: rejected mismatched --pack and --car:", (r.stderr || r.stdout).trim().split("\n")[0]);
