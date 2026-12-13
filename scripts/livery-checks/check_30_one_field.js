#!/usr/bin/env bun
"use strict";
const assert = require("node:assert/strict");
const { bootPage, packgen, zipLib } = require("./_page.js");

async function open(bytes) {
  const files = packgen.openPackFiles(await zipLib.readZip(bytes));
  return packgen.loadExistingPack(files.read, files.list);
}

(async () => {
  let choice = "cancel", discard = false;
  const p = await bootPage({
    embedded: ["cybertruck", "model_3"],
    onDialog: () => choice,
    confirm: () => discard,
  });
  const { api, get, sandbox, downloads, fire } = p;
  const name = (s) => fire("input-livery-name", "input", s);
  const suffix = (s) => fire("input-livery-suffix", "input", s);
  const focused = () => sandbox.document.activeElement.id;
  const modId = get("input-mod-id").value;
  assert.match(modId, /^Paint_[A-Z0-9]{6}$/);
  assert.throws(api.downloadPackZip, (e) => e.code === "nameRequired");
  assert.equal(focused(), "input-livery-name");
  name("Pink");
  fire("input-hex", "input", "#Z00000");
  assert.throws(api.downloadPackZip, /hex colour/);
  assert.equal(focused(), "input-hex");
  assert.equal(downloads.length, 0);
  fire("input-hex", "input", "ee91af");
  const pink = api.downloadPackZip();
  const first = await open(pink);
  assert.equal(first.modId, modId);
  assert.equal(first.entries[0].suffix, "L01");
  assert.equal(first.entries[0].name, "Pink");
  assert.equal(focused(), "done-title");
  assert(get("done-enable").textContent.includes(modId));
  assert(get("input-livery-suffix").readOnly && get("select-car").disabled);
  suffix("Rename");
  assert.equal(get("input-livery-suffix").value, "L01");
  assert.deepEqual(api.downloadPackZip(), pink);
  name("Pink again");
  fire("input-hex", "input", "#009966");
  const revised = await open(api.downloadPackZip());
  assert.equal(revised.entries.length, 1);
  assert.equal(revised.entries[0].suffix, "L01");
  assert.notDeepEqual(revised.entries[0].pngBytes, first.entries[0].pngBytes);
  assert.equal(api.getPackEntries().length, 0);
  get("btn-continue").click();
  assert(!get("select-car").disabled);
  assert.equal(get("input-livery-suffix").value, "");
  assert.equal((await open(api.downloadPackZip())).entries.length, 1);
  assert.equal(get("done-actions").hidden, true);
  p.tick("checkbox-pushbar", true);
  assert.equal(get("btn-download-zip").textContent, p.i18n.t("ui.only"));
  assert.equal((await open(api.downloadPackZip())).entries[0].pushbar, false);
  name("Will clear");
  assert.equal(get("input-livery-suffix").value, "L02");
  name("  ");
  assert.equal(get("input-livery-suffix").value, "");
  suffix("l01");
  assert.throws(api.downloadPackZip, (e) => e.code === "nameRequired");
  name("Green");
  assert.throws(api.downloadPackZip, (e) => e.code === "idCaseConflict");
  assert.equal(focused(), "input-livery-suffix");
  assert.equal(get("input-livery-suffix").value, "l01");
  assert(get("id-section").open);
  suffix("l02");
  api.addCurrentToPack();
  assert(!get("reuse-art").hidden);
  get("reset-art").click();
  assert(!get("checkbox-pushbar").checked);
  name("Third");
  assert.equal(get("input-livery-suffix").value, "L03");
  await api.loadCarPack("model_3");
  assert.equal(get("input-livery-suffix").value, "L01");
  const three = api.downloadPackZip();
  assert.deepEqual(api.downloadPackZip(), three);
  assert.equal((await open(three)).entries.length, 3);
  name("");
  assert.throws(api.downloadPackZip, (e) => e.code === "nameRequired");
  name("Third");
  get("btn-clear-pack").click();
  assert.equal(api.getPackEntries().length, 2);
  await assert.rejects(api.loadExistingZip(new Uint8Array(8), "bad.zip"));
  await api.loadExistingZip(pink, "cancel.zip");
  choice = "discard";
  await api.loadExistingZip(pink, "dont-discard.zip");
  assert.equal(get("input-livery-name").value, "Third");
  assert.equal(api.getPackEntries().length, 2);
  choice = "download";
  await api.loadExistingZip(pink, "Pink.zip");
  assert.deepEqual(downloads.at(-1).bytes, three);
  assert.equal(api.getPackEntries().length, 1);
  assert.equal(get("input-livery-name").value, "");
  discard = true;
  choice = "discard";
  await api.loadExistingZip(three, "All.zip");
  await api.loadCarPack("cybertruck");
  name("Fourth");
  assert.equal(get("input-livery-suffix").value, "L03");
  const four = await open(api.downloadPackZip());
  assert.deepEqual(four.entries.map((e) => e.suffix), ["L01", "l02", "L01", "L03"]);
  assert.deepEqual(four.entries[0].pngBytes, revised.entries[0].pngBytes);
  console.log("PASS: one field, stable IDs, no phantom drafts, validation, ZIP replacement and append");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
