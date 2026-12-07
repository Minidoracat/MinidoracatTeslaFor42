#!/usr/bin/env bun
"use strict";

const assert = require("node:assert/strict");
const { bootPage, loadRawPack } = require("./_page.js");

(async () => {
  const rawPacks = {
    cybertruck: loadRawPack("cybertruck"),
    model_y: loadRawPack("model_y"),
  };
  const loadCount = { cybertruck: 0, model_y: 0 };

  const { api, get } = await bootPage({
    indexList: [
      { car: "cybertruck", displayName: "Cybertruck", file: "packs/cybertruck.js" },
      { car: "model_y", displayName: "Model Y", file: "packs/model_y.js" },
    ],
    onScriptAppended(scriptEl, sandbox) {
      setTimeout(() => {
        const m = String(scriptEl.src).match(/packs\/([A-Za-z0-9_]+)\.js$/);
        if (!m) return;
        const car = m[1];
        loadCount[car]++;
        sandbox.TESLA_LIVERY_PACKS = sandbox.TESLA_LIVERY_PACKS || {};
        sandbox.TESLA_LIVERY_PACKS[car] = rawPacks[car];
        if (typeof sandbox.__teslaLiveryOnPackLoaded === "function") {
          sandbox.__teslaLiveryOnPackLoaded(car, rawPacks[car]);
        }
        if (typeof scriptEl.onload === "function") scriptEl.onload();
      }, 5);
    },
  });

  assert.equal(api.getActiveCar(), "cybertruck");
  let cache = api.getDebugCacheState();
  assert.deepEqual(cache.cachedPacks, ["cybertruck"], "Only active car should be cached");
  assert.equal(
    globalThis.TESLA_LIVERY_PACKS && globalThis.TESLA_LIVERY_PACKS.cybertruck,
    undefined,
    "Raw global payload for cybertruck should be released after decode"
  );

  // Add cybertruck livery to pack list
  get("input-mod-id").value = "MemTest";
  get("input-livery-suffix").value = "CT1";
  get("input-livery-name").value = "CT One";
  api.flushBake();
  api.addCurrentToPack();

  // Switch to model_y -> cybertruck must be evicted from packs & loadingPromises
  await api.loadCarPack("model_y");
  assert.equal(api.getActiveCar(), "model_y");
  cache = api.getDebugCacheState();
  assert.deepEqual(cache.cachedPacks, ["model_y"], `Expected only model_y in memory, got ${cache.cachedPacks.join(",")}`);
  assert.equal(cache.loadingPacks.includes("cybertruck"), false, "cybertruck must not stay in loadingPromises");

  // Pack entry added from cybertruck must still build zip cleanly without cybertruck pack in memory
  const zipBytes = api.downloadPackZip();
  assert(zipBytes instanceof Uint8Array && zipBytes.length > 100);

  // Switching back to cybertruck must reload its script cleanly and evict model_y
  await api.loadCarPack("cybertruck");
  assert.equal(api.getActiveCar(), "cybertruck");
  assert.equal(loadCount.cybertruck, 2, "Switching back to cybertruck must reload its pack");
  cache = api.getDebugCacheState();
  assert.deepEqual(cache.cachedPacks, ["cybertruck"]);

  console.log("PASS: active-only pack cache, global payload cleanup, zip independence, and reload verified");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
