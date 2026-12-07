#!/usr/bin/env bun
"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..", "..");
const outPng = path.join(root, "temp", "livery-checks", "check11_modely.png");
fs.rmSync(outPng, { force: true });

// 1) Running bake.js without --pack for model_y should find temp/livery-packs/model_y
const r1 = spawnSync(
  "bun",
  [path.join(root, "scripts", "livery", "bake.js"), "--car", "model_y", "--out", outPng, "--json"],
  { cwd: root, encoding: "utf8" }
);
assert.equal(r1.status, 0, `bake.js without --pack failed: ${r1.stderr || r1.stdout}`);
assert(fs.existsSync(outPng), "Expected output PNG");

// 2) Running with nonexistent car should check temp/livery-packs/<car> first and not mention temp/livery-t0/pack
const r2 = spawnSync(
  "bun",
  [path.join(root, "scripts", "livery", "bake.js"), "--car", "no_such_car", "--out", path.join(root, "temp", "livery-checks", "nope.png")],
  { cwd: root, encoding: "utf8" }
);
assert.notEqual(r2.status, 0);
const errMsg = r2.stderr || r2.stdout;
assert(!errMsg.includes("livery-t0"), `Error should not check temp/livery-t0: ${errMsg}`);
const expectedFirst = path.join(root, "temp", "livery-packs", "no_such_car");
assert(errMsg.includes(`Checked: ${expectedFirst}`), `First checked dir should be ${expectedFirst}. Got: ${errMsg}`);

console.log("PASS: findPackDir checks temp/livery-packs/<car> first and omits temp/livery-t0/pack");
