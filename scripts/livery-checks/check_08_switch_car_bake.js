#!/usr/bin/env bun
"use strict";

const assert = require("node:assert/strict");
const { bootPage, loadRawPack, pngFile } = require("./_page.js");

(async () => {
  const rawCt = loadRawPack("cybertruck");
  const rawMy = loadRawPack("model_y");

  const { api, get, dropSlot } = await bootPage({
    indexList: [
      { car: "cybertruck", displayName: "Cybertruck", file: "packs/cybertruck.js" },
      { car: "model_y", displayName: "Model Y", file: "packs/model_y.js" },
    ],
    onScriptAppended(scriptEl, sandbox) {
      const m = String(scriptEl.src).match(/packs\/([A-Za-z0-9_]+)\.js$/);
      if (!m) return;
      const car = m[1];
      const delay = car === "model_y" ? 200 : 5;
      setTimeout(() => {
        const raw = car === "cybertruck" ? rawCt : rawMy;
        sandbox.TESLA_LIVERY_PACKS = sandbox.TESLA_LIVERY_PACKS || {};
        sandbox.TESLA_LIVERY_PACKS[car] = raw;
        sandbox.__teslaLiveryOnPackLoaded(car, raw);
        if (typeof scriptEl.onload === "function") scriptEl.onload();
      }, delay);
    },
  });

  assert.equal(api.getActiveCar(), "cybertruck");
  assert.equal(api.getLastResult().carId, "cybertruck");

  // 1) Pending debounced bake on cybertruck must be cancelled when switching to model_y
  api.scheduleBake();
  assert.equal(api.getLastResult(), null, "scheduleBake clears stale result immediately");
  const switchPromise = api.loadCarPack("model_y");
  await new Promise((r) => setTimeout(r, 170));
  assert.equal(api.getLastResult(), null, "Cancelled cybertruck timer must not produce a result while model_y is loading");
  await switchPromise;
  assert.equal(api.getActiveCar(), "model_y");
  assert.equal(api.getLastResult().carId, "model_y", "Finished switch bakes model_y");

  // 2) Switching car while loadViewFile is still decoding must discard the late view even if dimensions match
  await api.loadCarPack("cybertruck");
  const slowLeft = pngFile(2048, 768, [220, 20, 20, 255], "slow_left.png", 320);
  const dropPromise = dropSlot("left", slowLeft);
  await api.loadCarPack("model_y");
  await dropPromise;
  assert.equal(api.getActiveCar(), "model_y");
  assert.equal(api.getLoadedViews()[0], false, "Late decoded cybertruck view must not land in model_y");
  assert.equal(get("slot-left").classList.contains("loaded"), false, "model_y left slot must remain unloaded");

  console.log("PASS: pending bake cancelled and late view decode discarded on car switch");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
