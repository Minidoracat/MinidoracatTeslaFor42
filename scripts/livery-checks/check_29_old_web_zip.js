#!/usr/bin/env bun
"use strict";
// A zip made by the web tool as deployed before the redesign (main c3b6d6dc) must read back without
// "edited by hand", rebuild byte for byte, and take a new livery without changing the old ones.
// fixtures/old-web-c3b6d6dc.zip was written by that version's packgen.js + zip.js (Cybertruck lightbar+pushbar
// with a non-ASCII name, Model 3 taxi sign with a quote and a backslash in its name, semi trailer, non-ASCII Mod name).
// Never regenerate it with the current code: it stands for zips players already have.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..", "..");
const zipLib = require(path.join(root, "scripts", "livery", "zip.js"));
const packgen = require(path.join(root, "scripts", "livery", "packgen.js"));

(async () => {
  const fixture = new Uint8Array(fs.readFileSync(path.join(__dirname, "fixtures", "old-web-c3b6d6dc.zip")));
  const items = await zipLib.readZip(fixture);
  const opened = packgen.openPackFiles(items);
  const loaded = packgen.loadExistingPack(opened.read, opened.list);

  assert.equal(loaded.modId, "OldWebPack");
  assert.equal(loaded.modName, "我的舊外觀包");
  assert.equal(loaded.keep.length, 0, "Nothing in an untouched old zip counts as edited by hand");
  assert.equal(loaded.extraFiles.length, 0);
  assert.deepEqual(
    loaded.entries.map((e) => [e.car, e.suffix, e.name, Boolean(e.lightbar), Boolean(e.pushbar), Boolean(e.taxiSign)]),
    [
      ["cybertruck", "Patrol", "Louisville Police 警車", true, true, false],
      ["model_3", "Cab_B", 'Cab "Beta" \\ test', false, false, true],
      ["semi_trailer", "Haul", "Haul Trailer", false, false, false],
    ]
  );

  const oldFiles = new Map(items.map((it) => [it.name.replace(/^OldWebPack\//, ""), Buffer.from(it.bytes)]));
  const spec = { modId: loaded.modId, modName: loaded.modName, description: loaded.description, entries: loaded.entries };
  const rebuilt = packgen.mergeWithExisting(packgen.buildPackFiles(spec).files, loaded).files;
  assert.deepEqual(rebuilt.map((f) => f.path).sort(), [...oldFiles.keys()].sort());
  for (const f of rebuilt) {
    assert(Buffer.from(f.data).equals(oldFiles.get(f.path)), `${f.path} changed on a rebuild with nothing added`);
  }
  console.log("(1) PASS: old web zip reads back and rebuilds byte for byte");

  const png = packgen.encodeDeterministicPng(2, 2, new Uint8Array(16).fill(128));
  const added = packgen.buildPackFiles({
    ...spec,
    entries: [
      ...loaded.entries,
      { car: "model_y", suffix: "NewY", name: "New Y", uv: 1, hsv: { h: 0, s: 0, v: 0.5 }, pngBytes: png, lightbar: false, pushbar: false, taxiSign: false },
    ],
  });
  const merged = new Map(packgen.mergeWithExisting(added.files, loaded).files.map((f) => [f.path, Buffer.from(f.data)]));
  for (const p of [...oldFiles.keys()].filter((k) => k.endsWith(".png"))) {
    assert(merged.get(p).equals(oldFiles.get(p)), `${p} must keep its old bytes`);
  }
  assert(merged.has("42/media/textures/Vehicles/OldWebPack_ModelY_NewY.png"));
  const script = merged.get("42/media/scripts/vehicles/OldWebPack.txt").toString("utf8");
  for (const id of ["OldWebPack_Cybertruck_Patrol", "OldWebPack_Model3_Cab_B", "OldWebPack_SemiTrailer_Haul", "OldWebPack_ModelY_NewY"]) {
    assert(script.includes(`vehicle ${id}`), `${id} missing from the vehicle script`);
  }
  console.log("(2) PASS: adding a livery to the old zip keeps the old ids and texture bytes");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
