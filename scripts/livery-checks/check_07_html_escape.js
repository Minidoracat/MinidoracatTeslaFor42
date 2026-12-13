#!/usr/bin/env bun
"use strict";

const assert = require("node:assert/strict");
const { bootPage, collectNodes } = require("./_page.js");

(async () => {
  const { api, get, fire } = await bootPage({ embedded: ["cybertruck"] });
  assert.equal(api.isReady(), true, "App did not finish initializing");

  const unsafe = "<img src=x onerror=1>";
  fire("input-mod-id", "input", unsafe);
  fire("input-livery-suffix", "input", "Camo");
  fire("input-livery-name", "input", unsafe);
  assert(get("preview-vehicle-id").textContent.includes(unsafe));
  assert.throws(() => api.addCurrentToPack(), /Invalid Mod ID/);
  fire("input-mod-id", "input", "CleanMod");
  api.addCurrentToPack();
  fire("input-mod-id", "input", "");
  assert.equal(get("input-mod-id").value, "CleanMod");
  api.downloadPackZip();
  for (const target of ["pack-list", "done-id-list"]) {
    const nodes = collectNodes(get(target));
    assert(!nodes.some((n) => n.assignedNonEmptyHtml), target + " must not assign non-empty innerHTML");
    assert(nodes.some((n) => n.textContent.includes(unsafe)), target + " preserves the raw name as text");
    assert(nodes.some((n) => n.textContent.includes("CleanMod_Cybertruck_Camo")));
  }
  console.log("PASS: untrusted names stay literal in the list and the receipt");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
