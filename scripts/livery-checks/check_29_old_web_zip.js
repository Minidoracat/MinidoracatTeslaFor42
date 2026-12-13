#!/usr/bin/env bun
"use strict";
// A zip made by the web tool as deployed before the redesign (main c3b6d6dc) must read back without
// "edited by hand", rebuild byte for byte (its untouched README gets the current notes), and take a new livery
// without changing the old ones. A README changed by hand stays as it is.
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
    if (f.path === "README.txt") continue;
    assert(Buffer.from(f.data).equals(oldFiles.get(f.path)), `${f.path} changed on a rebuild with nothing added`);
  }
  const NOTES = ["4. In the Mods menu, enable BOTH Tesla Collection", "do NOT appear in the world automatically",
    "debug mode and use the vehicle spawner with the full ID, e.g. Base.OldWebPack_Cybertruck_Patrol", "ask a server admin",
    "Keep the original ZIP of this pack"];
  const oldReadme = oldFiles.get("README.txt").toString("utf8");
  const newReadme = Buffer.from(rebuilt.find((f) => f.path === "README.txt").data).toString("utf8");
  for (const n of NOTES) assert(!oldReadme.includes(n) && newReadme.includes(n), `rebuilt README must add: ${n}`);
  // every old line stays, in order: only the notes are inserted
  let at = 0;
  const newLines = newReadme.split("\n");
  for (const l of oldReadme.split("\n")) {
    at = newLines.indexOf(l, at);
    assert(at >= 0, `old README line lost: ${l}`);
    at++;
  }
  console.log("(1) PASS: old web zip reads back, rebuilds byte for byte, its untouched README gains the notes");

  const withFile = (rel, text) => items.map((it) => (it.name === `OldWebPack/${rel}` ? { ...it, bytes: new TextEncoder().encode(text) } : it));
  const reload = (its) => {
    const o = packgen.openPackFiles(its);
    return packgen.loadExistingPack(o.read, o.list);
  };

  // hand-edited old README: kept byte for byte, the notes it lacks are listed
  const editedReadme = oldReadme + "My own server notes\n";
  const editedLoaded = reload(withFile("README.txt", editedReadme));
  assert.deepEqual(editedLoaded.keep, ["README.txt"]);
  const editedMerge = packgen.mergeWithExisting(packgen.buildPackFiles(spec).files, editedLoaded);
  assert.equal(Buffer.from(editedMerge.files.find((f) => f.path === "README.txt").data).toString("utf8"), editedReadme);
  const note = editedMerge.keptNotes.find((n) => n.path === "README.txt");
  for (const n of NOTES) assert(note.missingLines.some((l) => l.includes(n)), `kept README hint must list: ${n}`);
  // one changed character is enough to count as edited
  assert.deepEqual(reload(withFile("README.txt", oldReadme.replace("Included Liveries:", "Included liveries:"))).keep, ["README.txt"]);
  console.log("(1b) PASS: a hand-edited old README is kept and the missing notes are listed");

  // the Mod name changed in mod.info alone: the old README is still the tool's own and is written under the new name
  const oldInfo = oldFiles.get("42/mod.info").toString("utf8");
  assert(oldInfo.includes("name=我的舊外觀包"));
  const renamed = reload(withFile("42/mod.info", oldInfo.replace("name=我的舊外觀包", "name=Renamed Old Pack")));
  assert.equal(renamed.modName, "Renamed Old Pack");
  assert.deepEqual(renamed.keep, []);
  const renamedSpec = { ...spec, modName: renamed.modName };
  const renamedReadme = Buffer.from(packgen.mergeWithExisting(packgen.buildPackFiles(renamedSpec).files, renamed).files
    .find((f) => f.path === "README.txt").data).toString("utf8");
  assert(renamedReadme.startsWith("Renamed Old Pack (OldWebPack)\n") && renamedReadme.includes(NOTES[1]));
  console.log("(1c) PASS: a Mod name changed in mod.info alone still rewrites the old README");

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
  assert(merged.get("README.txt").toString("utf8").includes("Base.OldWebPack_ModelY_NewY"), "README lists the new livery");
  const script = merged.get("42/media/scripts/vehicles/OldWebPack.txt").toString("utf8");
  for (const id of ["OldWebPack_Cybertruck_Patrol", "OldWebPack_Model3_Cab_B", "OldWebPack_SemiTrailer_Haul", "OldWebPack_ModelY_NewY"]) {
    assert(script.includes(`vehicle ${id}`), `${id} missing from the vehicle script`);
  }
  console.log("(2) PASS: adding a livery to the old zip keeps the old ids and texture bytes");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
