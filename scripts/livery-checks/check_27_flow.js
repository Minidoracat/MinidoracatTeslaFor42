#!/usr/bin/env bun
"use strict";
// End-to-end flow checks for Layout A + auto-bake + draft+pack semantics + multi-drop + localStorage + template zip.

const assert = require("node:assert/strict");
const { bootPage, metaOf, pngFile, zipLib, packgen } = require("./_page.js");

(async () => {
  // 1) Immediate bake on load + paint change within 150ms debounce flushed by addCurrentToPack
  const p1 = await bootPage({ embedded: ["cybertruck", "model_y"] });
  assert.equal(p1.api.isReady(), true);
  assert(p1.api.getLastResult(), "Initial car load auto-bakes immediately");
  const basePngBefore = Buffer.from(
    packgen.encodeDeterministicPng(
      p1.api.getLastResult().width,
      p1.api.getLastResult().height,
      p1.api.getLastResult().rgba
    )
  );

  // Change base color to red and immediately call addCurrentToPack without waiting 150ms
  p1.get("paint-swatches").children.find((b) => b.dataset.paint === "red").click();
  assert.equal(p1.api.getLastResult(), null, "Changing paint clears lastResult before debounce fires");
  p1.fire("input-mod-id", "input", "FlowPack");
  p1.fire("input-livery-suffix", "input", "Unit1");
  p1.fire("input-livery-name", "input", "Unit One");
  const addedId = p1.api.addCurrentToPack();
  assert.equal(addedId, "FlowPack_Cybertruck_Unit1");
  const entries1 = p1.api.getPackEntries();
  assert.equal(entries1.length, 1);
  assert.notEqual(
    Buffer.compare(Buffer.from(entries1[0].pngBytes), basePngBefore),
    0,
    "addCurrentToPack within 150ms must flush and bake the newly selected red base color"
  );
  assert.equal(p1.get("input-livery-suffix").value, "", "addCurrentToPack clears suffix for the next livery");
  assert.equal(p1.get("input-livery-name").value, "", "addCurrentToPack clears display name for the next livery");

  // 2) Pack has 1 entry + draft has 1 entry -> downloadPackZip builds 2 liveries without mutating packEntries
  p1.fire("select-finish", "change", "matte");
  p1.fire("input-livery-suffix", "input", "Unit2");
  p1.fire("input-livery-name", "input", "Unit Two");
  const zip2Bytes = p1.api.downloadPackZip();
  const zip2Items = await zipLib.readZip(zip2Bytes);
  const paths2 = zip2Items.map((x) => x.name);
  assert(paths2.includes("FlowPack/42/media/textures/Vehicles/FlowPack_Cybertruck_Unit1.png"), "zip includes entry 1 PNG");
  assert(paths2.includes("FlowPack/42/media/textures/Vehicles/FlowPack_Cybertruck_Unit2.png"), "zip includes draft entry 2 PNG");
  const luaItem = zip2Items.find((x) => x.name === "FlowPack/42/media/lua/shared/FlowPack/Liveries.lua");
  const luaText = new TextDecoder().decode(luaItem.bytes);
  assert(luaText.includes("FlowPack_Cybertruck_Unit1") && luaText.includes("FlowPack_Cybertruck_Unit2"), "Lua defines both entries");
  assert.equal(p1.api.getPackEntries().length, 1, "downloadPackZip must not mutate packEntries");
  assert.notEqual(p1.get("download-done").style.display, "none", "Post-download box shown");
  assert.equal(p1.get("done-id-list").children.length, 2, "Post-download box lists both vehicle IDs");

  // 3) Clear pack -> download single draft -> change view image -> download again produces new PNG in zip
  p1.get("btn-clear-pack").listeners.click();
  assert.equal(p1.api.getPackEntries().length, 0);
  assert.notEqual(p1.get("input-mod-id").value, "FlowPack");
  p1.fire("input-mod-id", "input", "FlowPack");
  const ctLeft = metaOf("cybertruck").views.find((v) => v.name === "left");
  await p1.dropSlot("left", pngFile(ctLeft.width, ctLeft.height, [255, 0, 0, 255], "red_left.png"));
  p1.fire("input-livery-suffix", "input", "Solo");
  p1.fire("input-livery-name", "input", "Solo Skin");
  const soloZip1 = await zipLib.readZip(p1.api.downloadPackZip());
  const soloPng1 = Buffer.from(soloZip1.find((x) => x.name.endsWith("FlowPack_Cybertruck_Solo.png")).bytes);
  assert.equal(p1.api.getPackEntries().length, 0, "Solo download keeps packEntries empty");

  await p1.dropSlot("left", pngFile(ctLeft.width, ctLeft.height, [0, 60, 255, 255], "blue_left.png"));
  const soloZip2 = await zipLib.readZip(p1.api.downloadPackZip());
  const soloPng2 = Buffer.from(soloZip2.find((x) => x.name.endsWith("FlowPack_Cybertruck_Solo.png")).bytes);
  assert.notEqual(Buffer.compare(soloPng1, soloPng2), 0, "Changing view after download and downloading again must export the new texture");

  // 4) Multi-file drop matching (case-insensitive) and unmatched reporting
  p1.get("btn-clear-all").listeners.click();
  const views = Object.fromEntries(metaOf("cybertruck").views.map((v) => [v.name, v]));
  const dropRes = await p1.dropMulti([
    pngFile(views.left.width, views.left.height, [200, 0, 0, 255], "left.png"),
    pngFile(views.right.width, views.right.height, [0, 200, 0, 255], "Right.PNG"),
    pngFile(views.top.width, views.top.height, [0, 0, 200, 255], "left_front.png"),
    pngFile(views.front.width, views.front.height, [80, 80, 80, 255], "misc.png"),
  ]);
  assert.deepEqual(Array.from(p1.api.getLoadedViews()), [true, true, false, false, false], "Only left and right auto-matched");
  assert.deepEqual(Array.from(dropRes.unmatched), ["left_front.png", "misc.png"]);
  assert(p1.get("unmatched-files").textContent.includes("left_front.png") && p1.get("unmatched-files").textContent.includes("misc.png"));

  // 5) Real-time validation + Vehicle ID copy + localStorage ZIP hint
  await p1.get("btn-copy-vehicle-id").listeners.click();
  assert.equal(p1.clipboardTexts[p1.clipboardTexts.length - 1], "Base.FlowPack_Cybertruck_Solo");

  p1.fire("input-mod-id", "input", "AttemptedRename");
  assert.equal(p1.get("input-mod-id").value, "FlowPack");
  p1.get("btn-clear-pack").click();
  p1.fire("input-livery-name", "input", "New");
  p1.fire("input-mod-id", "input", "MyTrailer");
  assert.throws(() => p1.api.downloadPackZip(), /Trailer/);
  assert.equal(p1.localStorage.getItem("teslaLiveryLastMod"), JSON.stringify({ file: "FlowPack.zip" }),
    "Failed download must not overwrite the ZIP hint");

  p1.fire("input-mod-id", "input", "SavedMod99");
  p1.fire("input-mod-name", "input", "Saved Name");
  p1.api.downloadPackZip();
  const savedRaw = p1.localStorage.getItem("teslaLiveryLastMod");
  assert.equal(savedRaw, JSON.stringify({ file: "SavedMod99.zip" }));

  const pReloadValid = await bootPage({
    embedded: ["cybertruck"],
    initialStorage: { teslaLiveryLastMod: savedRaw },
  });
  assert.notEqual(pReloadValid.get("input-mod-id").value, "SavedMod99");
  assert.equal(pReloadValid.get("input-mod-name").value, "");
  assert(pReloadValid.get("recent-file").textContent.includes("SavedMod99.zip"));
  const pReloadBad = await bootPage({
    embedded: ["cybertruck"],
    initialStorage: { teslaLiveryLastMod: JSON.stringify({ modId: "MyTrailer", modName: "Bad" }) },
  });
  assert(pReloadBad.get("recent-pack").hidden);
  assert.match(pReloadBad.get("input-mod-id").value, /^Paint_[A-Z0-9]{6}$/);
  p1.get("btn-clear-pack").click();

  // 6) loadViewFile car-switch guard
  const slowLeft = pngFile(views.left.width, views.left.height, [255, 10, 10, 255], "late.png", 70);
  const lateDrop = p1.dropSlot("left", slowLeft);
  await p1.api.loadCarPack("model_y");
  await lateDrop;
  assert.equal(p1.api.getLoadedViews()[0], false, "Late decoded cybertruck view must be ignored after switching to model_y");

  // 7) Template zip download + localized README + translated original paint & numberless finishes
  const pTpl = await bootPage({ embedded: ["cybertruck"], withTemplates: true, lang: "zh-Hant" });
  const baseOpts = pTpl.get("paint-swatches").children.map((o) => o.title);
  assert(baseOpts[0].includes(pTpl.i18n.t("paint.stainless")), "Original base paint uses translated paint.* name");
  const finishOpts = pTpl.get("select-finish").options.map((o) => o.textContent);
  assert(!finishOpts.some((s) => /\(\d+\)/.test(s)), "Finish options must not show raw alpha numbers");

  const tplZip = pTpl.api.downloadTemplateZip();
  const tplItems = await zipLib.readZip(tplZip);
  assert.equal(tplItems.filter((x) => x.name.endsWith(".png")).length, 5, "Template zip contains 5 PNGs");
  const tplReadme = tplItems.find((x) => x.name === "cybertruck_templates/README.txt");
  assert(tplReadme, "Template zip contains README.txt");
  const readmeStr = new TextDecoder().decode(tplReadme.bytes);
  assert(readmeStr.includes("2048x768") && readmeStr.includes("繪製步驟"), "Template README uses active page language and car sizes");

  console.log("PASS: layout A flow, flushBake, draft+pack zip, multi-drop, localStorage, view guard, template zip, and i18n options verified");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
