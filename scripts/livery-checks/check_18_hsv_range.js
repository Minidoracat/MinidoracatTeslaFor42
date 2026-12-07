#!/usr/bin/env bun
"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..", "..");
const core = require(path.join(root, "scripts", "livery", "core.js"));
const packgen = require(path.join(root, "scripts", "livery", "packgen.js"));

// 1) RGB where raw h rounds to 1.000: (255, 0, 0.5) -> h = 1 - (0.5/255)/6 = 0.999673... -> rounds to 1 -> must wrap to 0
const edgeHsv = core.rgbToDamageHsv(255, 0, 0.5);
assert.equal(edgeHsv.h, 0, `Expected wrapped h=0 for (255, 0, 0.5), got ${JSON.stringify(edgeHsv)}`);
// Also check integer RGB near red boundary where medianFromHist produces .5 when two values bracket: (255, 0, 0.5)
// Check integer RGB (255, 0, 1) too -> h = 1 - (1/255)/6 = 0.999346 -> 0.999 (stays < 1)
const nearEdge = core.rgbToDamageHsv(255, 0, 1);
assert.equal(nearEdge.h, 0.999);

// 2) validateEntry range checks: 0 <= h < 1, 0 <= s <= 1, 0 <= v <= 1
const dummyPng = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10, 0, 0]);
function makeEntry(hsv) {
  return { car: "cybertruck", suffix: "HsvTest", name: "HSV Test", uv: 1, hsv, pngBytes: dummyPng };
}

for (const badHsv of [
  { h: 1, s: 0.5, v: 0.5 },
  { h: -0.001, s: 0.5, v: 0.5 },
  { h: 1.5, s: 0.5, v: 0.5 },
  { h: 0.5, s: -0.01, v: 0.5 },
  { h: 0.5, s: 1.01, v: 0.5 },
  { h: 0.5, s: 0.5, v: -0.01 },
  { h: 0.5, s: 0.5, v: 1.01 },
]) {
  assert.throws(
    () => packgen.validateEntry("HsvPack", makeEntry(badHsv)),
    /HSV/i,
    `validateEntry should reject ${JSON.stringify(badHsv)}`
  );
}

for (const okHsv of [
  { h: 0, s: 0, v: 0 },
  { h: 0.999, s: 1, v: 1 },
]) {
  const v = packgen.validateEntry("HsvPack", makeEntry(okHsv));
  assert.deepEqual(v.hsv, okHsv);
}

// 3) All 11 car packs produce identical HSV to before baseline and stay in valid range
const before11 = JSON.parse(fs.readFileSync(path.join(__dirname, "hsv_11cars.json"), "utf8"));
const packs = JSON.parse(fs.readFileSync(path.join(root, "scripts", "livery", "packs.json"), "utf8"));
const workOut = path.join(root, "temp", "livery-checks", "_work_18.png");
for (const p of packs) {
  const r = spawnSync(
    "bun",
    [
      path.join(root, "scripts", "livery", "bake.js"),
      "--car", p.car,
      "--pack", path.join(root, "temp", "livery-packs", p.car),
      "--out", workOut,
      "--json",
    ],
    { cwd: root, encoding: "utf8" }
  );
  assert.equal(r.status, 0, `bake failed for ${p.car}: ${r.stderr || r.stdout}`);
  const got = JSON.parse(r.stdout).hsv;
  assert.deepEqual(got, before11[p.car], `HSV changed for ${p.car}`);
  assert(got.h >= 0 && got.h < 1 && got.s >= 0 && got.s <= 1 && got.v >= 0 && got.v <= 1, `Out of range HSV for ${p.car}: ${JSON.stringify(got)}`);
}
fs.rmSync(workOut, { force: true });

console.log(`PASS: rgbToDamageHsv(255,0,0.5)=${JSON.stringify(edgeHsv)}, validateEntry rejects out-of-range HSV, all 11 packs unchanged`);
