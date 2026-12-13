#!/usr/bin/env bun
"use strict";
// The page never lets a stale skin or a view made for other settings reach the pack (index.html in a VM):
// changing paint or a view drops the baked skin immediately before auto-rebaking, a view of the wrong size is
// refused with slot + status feedback, switching car clears the views, a car without a light bar mount cannot
// keep the box ticked, an Add error shows next to the Add button, and the skin size is never hardcoded.

const assert = require("node:assert/strict");
const { bootPage, metaOf, pngFile } = require("./_page.js");

(async () => {
  const { api, get, i18n, fire, dropSlot, downloads } = await bootPage({
    embedded: ["cybertruck", "roadster", "semi_trailer"],
  });
  const bake = get("bake-status");
  const addBtn = get("btn-add-to-pack");

  const checkInvalidated = (what) => {
    assert.equal(api.getLastResult(), null, `${what}: the stale baked skin is dropped immediately`);
    assert.equal(api.getLastPngBytes(), null, `${what}: PNG cache is cleared`);
  };

  await api.loadCarPack("cybertruck");
  const views = metaOf("cybertruck").views;
  const front = views.find((v) => v.name === "front");
  assert.equal(api.getLastResult().width, 2048, "Cybertruck bakes at 2048x2048");

  // 1) Paint changes immediately drop lastResult and flushBake produces the updated pixels
  const origRgba = Buffer.from(api.getLastResult().rgba);
  get("paint-swatches").children.find((b) => b.dataset.paint === "red").click();
  checkInvalidated("base paint changed");
  const redRes = api.flushBake();
  assert(redRes && !Buffer.from(redRes.rgba).equals(origRgba), "flushBake updated pixels for red");

  fire("select-finish", "change", "matte");
  checkInvalidated("finish changed");
  assert.equal(api.flushBake().finishAlpha, 252, "matte finish alpha applied");

  fire("input-custom-color", "input", "#112233");
  checkInvalidated("custom colour changed");
  assert(api.flushBake(), "custom colour re-baked");
  console.log("PASS: a paint change drops the stale baked skin and re-bakes cleanly");

  // 2) Wrong size view refused; right size view loads & invalidates old bake; Clear All clears views
  await dropSlot("front", pngFile(front.width * 2, front.height));
  assert.equal(api.getLoadedViews()[3], false, "a front view of the wrong size is refused");
  assert.equal(bake.className, "status err", "the refused view shows an error");
  assert(get("slot-front").classList.contains("bad"), "the refused view slot gets the bad class");
  assert(bake.textContent.includes(`${front.width * 2}x${front.height}`), "the error names the size it got");

  api.flushBake();
  fire("input-livery-name", "input", "Invalid front");
  assert.throws(() => api.downloadPackZip(), (e) => e.code === "viewSize");
  assert.equal(downloads.length, 0);
  await dropSlot("front", pngFile(front.width, front.height));
  assert.equal(api.getLoadedViews()[3], true, "a front view of the template size loads");
  assert.equal(get("slot-front").classList.contains("bad"), false, "loading valid view clears bad class");
  checkInvalidated("view loaded");

  api.flushBake();
  get("btn-clear-all").listeners.click();
  assert.deepEqual(Array.from(api.getLoadedViews()), [false, false, false, false, false], "Clear All empties the views");
  checkInvalidated("views cleared");
  console.log("PASS: a view of the wrong size is refused; loading or clearing a view drops the baked skin");

  // 3) Switching car clears views and disables lightbar when unsupported
  await dropSlot("front", pngFile(front.width, front.height));
  get("checkbox-lightbar").checked = true;
  await api.loadCarPack("roadster");
  assert.deepEqual(Array.from(api.getLoadedViews()), [false, false, false, false, false], "switching car clears the views");
  assert.equal(bake.textContent, i18n.t("status.viewsCleared"), "the status says the views were cleared");
  const lb = get("checkbox-lightbar");
  assert(lb.disabled && !lb.checked, "Roadster: the light bar box is unticked and disabled");
  await api.loadCarPack("cybertruck");
  assert(!lb.disabled, "Cybertruck: the light bar box is enabled again");
  assert.equal(bake.textContent, "", "a switch with no views clears the last switch's message");
  console.log("PASS: switching car clears the views; no light bar box on a car without the mount");

  // 4) Add error displays next to the Add button, not in pack-status
  api.flushBake();
  get("input-mod-id").value = "";
  get("input-livery-suffix").value = "Patrol";
  get("input-livery-name").value = "Patrol";
  get("pack-status").textContent = "";
  addBtn.listeners.click();
  assert.equal(get("add-status").className, "status err", "an Add error shows next to the Add button");
  assert.equal(get("add-status").textContent, i18n.t("err.modIdRequired"), "the error is the Mod ID one");
  assert.equal(get("pack-status").textContent, "", "the pack card's status line stays as it was");
  console.log("PASS: an Add error shows next to the Add button");

  // 5) Skin size is never hardcoded (semi_trailer is 2048x2048)
  await api.loadCarPack("semi_trailer");
  assert.equal(api.getLastResult().width, 2048, "trailer bakes at 2048x2048");
  assert.equal(get("add-status").textContent, "", "switching car clears the last Add result");
  get("btn-download").listeners.click();
  assert(downloads.some((d) => d.filename === "semi_trailer_livery_2048.png"), "downloaded skin PNG filename uses 2048");
  console.log("PASS: skin size follows the active car pack");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
