#!/usr/bin/env bun
"use strict";

const assert = require("node:assert/strict");
const { bootPage, collectNodes } = require("./_page.js");

(async () => {
  const { api, get, fire } = await bootPage({ embedded: ["cybertruck"] });
  assert.equal(api.isReady(), true, "App did not finish initializing");

  get("input-mod-id").value = "CleanMod";
  get("input-livery-suffix").value = "Camo";
  get("input-livery-name").value = "Urban Camo";
  api.flushBake();
  api.addCurrentToPack();

  // Case 1: Clear Mod ID -> <ModId> must be shown literally in textContent, no non-empty innerHTML
  fire("input-mod-id", "input", "");
  let nodes = collectNodes(get("pack-list"));
  assert.equal(nodes.some((n) => n.assignedNonEmptyHtml), false, "renderPackList must not assign non-empty innerHTML");
  assert(
    nodes.some((n) => n.textContent === "<ModId>_Cybertruck_Camo"),
    `Expected literal "<ModId>_Cybertruck_Camo" in textContent, got: ${nodes.map((n) => n.textContent).join(" | ")}`
  );

  // Case 2: HTML injection string in Mod ID -> must stay literal textContent
  fire("input-mod-id", "input", "<img src=x onerror=1>");
  nodes = collectNodes(get("pack-list"));
  assert.equal(nodes.some((n) => n.assignedNonEmptyHtml), false, "renderPackList must not assign non-empty innerHTML");
  assert(
    nodes.some((n) => n.textContent === "<img src=x onerror=1>_Cybertruck_Camo"),
    "Expected raw string in textContent"
  );

  console.log("PASS: renderPackList uses textContent and preserves literal <ModId>");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
