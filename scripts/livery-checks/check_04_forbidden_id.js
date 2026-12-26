#!/usr/bin/env bun
"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..", "..");
const packgen = require(path.join(root, "scripts", "livery", "packgen.js"));

const work = path.join(root, "temp", "livery-checks", "_work_04");
fs.rmSync(work, { recursive: true, force: true });
fs.mkdirSync(work, { recursive: true });

// 1) Forbidden substrings (case-sensitive) in validateModId and validateSuffix
for (const bad of ["MyTrailerMod", "Trailer", "BurntCar", "SmashedFleet", "Foo_Trailer_Bar"]) {
  assert.throws(() => packgen.validateModId(bad), /Trailer|Burnt|Smashed/, `validateModId should reject ${bad}`);
  assert.throws(() => packgen.validateSuffix(bad), /Trailer|Burnt|Smashed/, `validateSuffix should reject ${bad}`);
}

// 2) "trailer" is case-sensitive; burnt / smashed are refused in any case (IsoChunk.java:1028, ScriptManager.java:861)
assert.equal(packgen.validateModId("mytrailer_mod"), "mytrailer_mod");
assert.throws(() => packgen.validateSuffix("burnt_look"), /Burnt/);
assert.throws(() => packgen.validateSuffix("SMASHED_art"), /Smashed/);
assert.throws(() => packgen.validateModId("myBURNTpack"), /Burnt/);

// 3) SemiTrailer middle segment from tool is allowed when suffix is clean
for (const [car, mid] of [["semi_trailer", "SemiTrailer"], ["semi_trailer_pup", "SemiTrailerPup"], ["semi_trailer_container", "SemiTrailerContainer"]]) {
  assert.equal(packgen.makeVehicleId("MyPack", car, "Cargo"), `MyPack_${mid}_Cargo`);
}

// 4) CLI rejects forbidden words before writing files
for (const [modId, suffix, label] of [
  ["BadTrailerPack", "Clean", "mod-id Trailer"],
  ["CleanPack", "MyBurnt", "suffix Burnt"],
  ["CleanPack", "Smashed01", "suffix Smashed"],
]) {
  const outDir = path.join(work, label.replace(/\s+/g, "_"));
  const r = spawnSync(
    "bun",
    [
      path.join(root, "scripts", "livery", "bake.js"),
      "--car", "cybertruck",
      "--pack", path.join(root, "temp", "livery-packs", "cybertruck"),
      "--mod", outDir,
      "--mod-id", modId,
      "--id", suffix,
      "--name", "Test",
    ],
    { cwd: root, encoding: "utf8" }
  );
  assert.notEqual(r.status, 0, `CLI should reject ${label}`);
  assert.equal(fs.existsSync(outDir), false, `CLI should not create ${outDir} on validation failure`);
}

console.log("PASS: forbidden substrings (Trailer/Burnt/Smashed) blocked in Mod ID & suffix, SemiTrailer intact");
