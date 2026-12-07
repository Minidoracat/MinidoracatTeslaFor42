#!/usr/bin/env bun
"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..", "..");
const bundleJs = path.join(root, "scripts", "livery", "bundle_html.js");
const work = path.join(root, "temp", "livery-checks", "_work_06");
fs.rmSync(work, { recursive: true, force: true });
fs.mkdirSync(work, { recursive: true });

// Secret file outside pack dir
const secretFile = path.join(work, "secret.txt");
fs.writeFileSync(secretFile, "SECRET_DO_NOT_BUNDLE", "utf8");

// (a) Single bad pack with ../secret.txt in files.base
const packsA = path.join(work, "packs_a");
const badPackA = path.join(packsA, "badcar");
fs.mkdirSync(badPackA, { recursive: true });
fs.cpSync(path.join(root, "temp", "livery-packs", "cybertruck"), badPackA, { recursive: true });
const metaA = JSON.parse(fs.readFileSync(path.join(badPackA, "meta.json"), "utf8"));
metaA.car = "badcar";
metaA.files.base = "../../secret.txt";
fs.writeFileSync(path.join(badPackA, "meta.json"), JSON.stringify(metaA, null, 2));

const outA = path.join(work, "site_a");
let r = spawnSync("bun", [bundleJs, "--packs", packsA, "--out", outA], { cwd: root, encoding: "utf8" });
assert.notEqual(r.status, 0, "(a) bundle_html.js should fail on ../ path in files.base");
assert.equal(fs.existsSync(outA), false, "(a) output directory must not exist on failure");
console.log("(a) PASS: rejected ../ path in files.base with no output left behind");

// (b) Valid first pack + second pack with subdir/escape in files.templates.left
const packsB = path.join(work, "packs_b");
const goodPack = path.join(packsB, "aaa_cybertruck");
const badPackB = path.join(packsB, "zzz_bad");
fs.mkdirSync(goodPack, { recursive: true });
fs.mkdirSync(badPackB, { recursive: true });
fs.cpSync(path.join(root, "temp", "livery-packs", "cybertruck"), goodPack, { recursive: true });
fs.cpSync(path.join(root, "temp", "livery-packs", "model_y"), badPackB, { recursive: true });
const metaB = JSON.parse(fs.readFileSync(path.join(badPackB, "meta.json"), "utf8"));
metaB.files.templates.left = "sub/template_left.png";
fs.mkdirSync(path.join(badPackB, "sub"), { recursive: true });
fs.copyFileSync(path.join(badPackB, "template_left.png"), path.join(badPackB, "sub", "template_left.png"));
fs.writeFileSync(path.join(badPackB, "meta.json"), JSON.stringify(metaB, null, 2));

const outB = path.join(work, "site_b");
r = spawnSync("bun", [bundleJs, "--packs", packsB, "--out", outB], { cwd: root, encoding: "utf8" });
assert.notEqual(r.status, 0, "(b) bundle_html.js should fail on path with '/' in templates");
assert.equal(fs.existsSync(outB), false, "(b) output directory must not contain partial files from first pack");
console.log("(b) PASS: rejected slash in templates and left zero partial files");
