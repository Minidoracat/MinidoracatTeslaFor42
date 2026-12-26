#!/usr/bin/env bun
"use strict";
// S3b checks: existing .zip reload/merge/locking + 3D preview lazy load, race guard, finish/parts, invisible skip, credit, and fallbacks.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { bootPage, loadRawPack, metaOf, pngFile, zipFile, zipLib, packgen, collectNodes } = require("./_page.js");

// waits for what the page loads on its own; a fixed time is too short on a busy machine. Gives up after 5 s: the assert
// after it then reports what is missing
async function until(ok) {
  for (let i = 0; i < 250 && !ok(); i++) await new Promise((r) => setTimeout(r, 20));
}

function makeFake3dRuntime(opts = {}) {
  const calls = [];
  let createdCount = 0;
  let decodeGate = null; // { car, promise }: decodeModel for that car waits until released
  const state = { failSkin: false }; // true: the viewer throws while it applies a skin
  const fakeViewer = {
    setModel(m) {
      calls.push(["setModel", m ? m.car : null]);
    },
    setSkin(rgba, w, h) {
      if (state.failSkin) throw new Error("GL boom");
      calls.push(["setSkin", w, h, rgba ? rgba.length : 0]);
    },
    setFinish(alpha) {
      calls.push(["setFinish", alpha]);
    },
    setParts(parts) {
      calls.push(["setParts", { ...parts }]);
    },
    dispose() {
      calls.push(["dispose"]);
    },
  };
  const fakeThree = { FakeThree: true };
  const fake3d = {
    async decodeModel(bytes, inflateZlib) {
      const text = new TextDecoder().decode(bytes);
      const car = text.startsWith("FAKE:") ? text.split(":")[1] : "unknown";
      if (typeof inflateZlib !== "function") throw new Error("decodeModel needs inflateZlib");
      if (decodeGate && decodeGate.car === car) await decodeGate.promise;
      return { car, meshes: [] };
    },
    create() {
      createdCount++;
      if (opts.noWebGL2) {
        throw new Error("WebGL2 is required for 3D preview");
      }
      return fakeViewer;
    },
  };
  return {
    calls,
    getCreatedCount: () => createdCount,
    fakeThree,
    state,
    fake3d,
    holdDecode(car) {
      let release;
      decodeGate = { car, promise: new Promise((r) => (release = r)) };
      return () => {
        decodeGate = null;
        release();
      };
    },
  };
}

function makeFakeModelB64(car) {
  return Buffer.from(`FAKE:${car}`, "utf8").toString("base64");
}

(async () => {
  // =========================================================================
  // Part A: Create 2-car zip -> reload page -> loadExistingZip -> add 3rd -> verify bytes & locks
  // =========================================================================
  const p1 = await bootPage({ embedded: ["cybertruck", "model_3", "model_y"] });
  p1.fire("input-mod-id", "input", "ReloadMod28");
  p1.fire("input-mod-name", "input", "Reload Mod 28");
  p1.fire("input-mod-desc", "input", "Original description line");
  p1.get("paint-swatches").children.find((b) => b.dataset.paint === "red").click();
  p1.fire("input-livery-suffix", "input", "UnitA");
  p1.fire("input-livery-name", "input", "Unit Alpha");
  p1.tick("checkbox-lightbar", true);
  p1.fire("select-lightbar-color", "change", "red");
  p1.api.addCurrentToPack();

  await p1.api.loadCarPack("model_3");
  p1.get("paint-swatches").children.find((b) => b.dataset.paint === "blue").click();
  p1.fire("input-livery-suffix", "input", "CabB");
  p1.fire("input-livery-name", "input", "Cab Beta");
  p1.tick("checkbox-taxi-sign", true);
  p1.api.addCurrentToPack();

  const initialZipBytes = p1.api.downloadPackZip();
  const initialZipItems = await zipLib.readZip(initialZipBytes);
  const oldPngA = Buffer.from(initialZipItems.find((x) => x.name.endsWith("ReloadMod28_Cybertruck_UnitA.png")).bytes);
  const oldPngB = Buffer.from(initialZipItems.find((x) => x.name.endsWith("ReloadMod28_Model3_CabB.png")).bytes);

  // Page 2: pre-populated with different localStorage values that loadExistingZip must override
  const p2 = await bootPage({
    embedded: ["cybertruck", "model_3", "model_y"],
    lang: "zh-Hant",
    initialStorage: {
      teslaLiveryLastMod: JSON.stringify({ modId: "OtherSavedMod", modName: "Other Saved Name" }),
    },
  });
  assert.notEqual(p2.get("input-mod-id").value, "OtherSavedMod");
  assert.equal(p2.get("input-mod-name").value, "");
  assert(p2.get("recent-file").textContent.includes("OtherSavedMod.zip"));

  await p2.api.loadExistingZip(initialZipBytes, "ReloadMod28.zip");
  assert.equal(p2.get("input-mod-id").value, "ReloadMod28", "Existing zip overrides localStorage Mod ID");
  assert.equal(p2.get("input-mod-name").value, "Reload Mod 28", "Existing zip overrides localStorage Mod Name");
  assert.equal(p2.get("input-mod-desc").value, "Original description line", "Existing zip fills description");
  assert.equal(p2.get("input-mod-id").readOnly, true, "Mod ID must be locked readonly after loading existing zip");
  assert.equal(p2.get("input-mod-id").getAttribute("readonly"), "readonly");
  assert.notEqual(p2.get("mod-id-lock-hint").style.display, "none", "Lock hint explains why Mod ID is locked");
  assert.equal(p2.api.getPackEntries().length, 2, "Loaded 2 existing entries");

  // Existing entries are labeled "從 ReloadMod28.zip 讀回" and have NO Remove button
  const listItems = p2.get("pack-list").children;
  assert.equal(listItems.length, 2);
  for (const item of listItems) {
    const texts = collectNodes(item).map((n) => n.textContent);
    assert(texts.some((s) => s.includes("從 ReloadMod28.zip 讀回")), `Expected existing source label, got ${texts.join(" | ")}`);
    const buttons = collectNodes(item).filter((n) => n.tagName === "BUTTON");
    assert.equal(buttons.length, 0, "Existing pack entries must not have individual Remove buttons");
  }

  // Cancelling a switch leaves the original list, its source and its IDs untouched.
  assert.equal(await p2.api.loadExistingZip(initialZipBytes, "Another.zip"), null);
  assert.equal(p2.api.getPackEntries()[0].sourceFile, "ReloadMod28.zip");
  assert.equal(p2.api.getPackEntries().length, 2);

  // Add a 3rd livery (Model Y) and verify newly added entry label & Remove button + merged 3-car zip
  await p2.api.loadCarPack("model_y");
  p2.get("paint-swatches").children.find((b) => b.dataset.paint === "olive").click();
  p2.fire("input-livery-suffix", "input", "NewY");
  p2.fire("input-livery-name", "input", "New Y Livery");
  p2.api.addCurrentToPack();
  assert.equal(p2.api.getPackEntries().length, 3);
  const newItemNodes = collectNodes(p2.get("pack-list").children[2]);
  assert(newItemNodes.some((n) => n.textContent === p2.i18n.t("pack.addedNew")), "New entry shows '這次新做'");
  assert.equal(newItemNodes.filter((n) => n.tagName === "BUTTON").length, 1, "New entry keeps its Remove button");

  const mergedZipBytes = p2.api.downloadPackZip();
  const mergedItems = await zipLib.readZip(mergedZipBytes);
  const mergedPngA = Buffer.from(mergedItems.find((x) => x.name.endsWith("ReloadMod28_Cybertruck_UnitA.png")).bytes);
  const mergedPngB = Buffer.from(mergedItems.find((x) => x.name.endsWith("ReloadMod28_Model3_CabB.png")).bytes);
  const mergedPngC = mergedItems.find((x) => x.name.endsWith("ReloadMod28_ModelY_NewY.png"));
  assert(mergedPngC, "3rd livery PNG exists in merged zip");
  assert(oldPngA.equals(mergedPngA), "Existing Cybertruck PNG bytes preserved identically");
  assert(oldPngB.equals(mergedPngB), "Existing Model 3 PNG bytes preserved identically");
  // the lens colour choice: written as the red template with red / red lights, read back and written again unchanged
  const scriptText = (items, mod) =>
    new TextDecoder().decode(items.find((x) => x.name === `${mod}/42/media/scripts/vehicles/${mod}.txt`).bytes);
  const blockOf = (s, vid) => s.slice(s.indexOf(`    vehicle ${vid}\n`), s.indexOf("\n    }\n", s.indexOf(`    vehicle ${vid}\n`)));
  const unitA = blockOf(scriptText(initialZipItems, "ReloadMod28"), "ReloadMod28_Cybertruck_UnitA");
  assert(unitA.includes("template = MinidoracatTesla_LightbarRed_Cybertruck/part/lightbar,\n        lightbar\n        {\n"
    + "            soundSiren = VehicleSiren,\n            leftCol = 1;0;0,\n            rightCol = 1;0;0,\n"), unitA);
  assert.equal(blockOf(scriptText(mergedItems, "ReloadMod28"), "ReloadMod28_Cybertruck_UnitA"), unitA,
    "a red / red livery read back by the page and written again unchanged");

  // Clear Pack unlocks Mod ID, and Step 2 multi-drop also routes PK\x03\x04 .zip files
  p2.get("btn-clear-pack").listeners.click();
  assert.equal(p2.get("input-mod-id").readOnly, false, "Clear Pack unlocks Mod ID");
  assert.equal(p2.get("input-mod-id").getAttribute("readonly"), null);
  assert.equal(p2.api.getPackEntries().length, 0);

  await p2.dropMulti([zipFile(initialZipBytes, "ViaStep2.zip")]);
  assert.equal(p2.api.getPackEntries().length, 2, "Step 2 multi-drop routes PK\\x03\\x04 zip to loadExistingZip");
  assert.equal(p2.get("input-mod-id").readOnly, true);

  // The lock holds even when the field's value changes behind its readonly attribute
  p2.get("input-mod-id").value = "Hacked";
  p2.fire("input-livery-suffix", "input", "Tamper");
  p2.fire("input-livery-name", "input", "Tamper");
  const tamperItems = await zipLib.readZip(p2.api.downloadPackZip());
  assert(tamperItems.every((x) => x.name.startsWith("ReloadMod28/")), "A changed Mod ID field must not rename a read-back pack");
  p2.get("input-mod-id").value = "ReloadMod28";
  // a pack's own parts (bake.js --part; the page has no control for them) survive the page unchanged
  const ownBuilt = packgen.buildPackFiles({ modId: "OwnParts28", modName: "Own Parts 28", entries: [{
    car: "cybertruck", suffix: "Aero", name: "Aero", uv: 1, hsv: { h: 0.1, s: 0.2, v: 0.3 }, pngBytes: new Uint8Array(oldPngA),
    lightbar: "blue", parts: ["OwnParts28_Aero_Cybertruck/part/TeslaLiveryAero", "OwnParts28_Led_Cybertruck/part/TeslaLiveryLedBar"],
  }] });
  const ownZip = zipLib.buildZip(ownBuilt.files.map((f) => ({ path: `OwnParts28/${f.path}`, data: f.data })));
  const ownAero = blockOf(scriptText(await zipLib.readZip(ownZip), "OwnParts28"), "OwnParts28_Cybertruck_Aero");
  assert(ownAero.includes("        template = OwnParts28_Aero_Cybertruck/part/TeslaLiveryAero,\n"
    + "        template = OwnParts28_Led_Cybertruck/part/TeslaLiveryLedBar,\n        skin\n"), ownAero);
  const p4 = await bootPage({ embedded: ["cybertruck"] });
  await p4.api.loadExistingZip(ownZip, "OwnParts28.zip");
  await p4.api.loadCarPack("cybertruck");
  p4.fire("input-livery-suffix", "input", "Next");
  p4.fire("input-livery-name", "input", "Next");
  const ownOut = await zipLib.readZip(p4.api.downloadPackZip());
  assert.equal(blockOf(scriptText(ownOut, "OwnParts28"), "OwnParts28_Cybertruck_Aero"), ownAero,
    "own parts and a blue / blue bar read back and written again unchanged");
  // an entry baked for an older UV layout of its car (the index's uv, packs.json) gets a "bake again" badge
  const bootUv = (uv) => bootPage({
    indexList: [{ car: "cybertruck", displayName: "Cybertruck", uv, file: "packs/cybertruck.js", model: null }],
    onScriptAppended(scriptEl, sandbox) {
      const m = String(scriptEl.src).match(/^packs\/([A-Za-z0-9_]+)\.js$/);
      if (!m) return;
      setTimeout(() => {
        const raw = loadRawPack(m[1]);
        sandbox.TESLA_LIVERY_PACKS = sandbox.TESLA_LIVERY_PACKS || {};
        sandbox.TESLA_LIVERY_PACKS[m[1]] = raw;
        sandbox.__teslaLiveryOnPackLoaded(m[1], raw);
        if (scriptEl.onload) scriptEl.onload();
      }, 2);
    },
  });
  const oldUvBadges = async (uv) => {
    const p = await bootUv(uv);
    await new Promise((r) => setTimeout(r, 20));
    await p.api.loadExistingZip(ownZip, "OwnParts28.zip");
    return collectNodes(p.get("pack-list")).filter((n) => n.dataset && n.dataset.i18n === "pack.badgeOldUv");
  };
  const stale = await oldUvBadges(2);
  assert(stale.length === 1 && /uv 1\b.*\b2\b/.test(stale[0].textContent), "uv 1 entry, car now uv 2: one badge naming both");
  assert.equal((await oldUvBadges(1)).length, 0, "an entry at the car's uv: no badge");
  console.log("PASS (A): 2-car -> reload -> 3-car merge, byte preservation, Mod ID lock/unlock, cancel switch, and Step 2 zip routing");

  // =========================================================================
  // Part B: Hand-edited 42/mod.info + extraFiles (42/poster.png) preserved & missing lines shown
  // =========================================================================
  const enc = new TextEncoder();
  const posterBytes = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10, 9, 8, 7, 6]);
  const handEditedEntries = initialZipItems.map((it) => {
    if (it.name === "ReloadMod28/42/mod.info") {
      const txt = new TextDecoder().decode(it.bytes) + "poster=poster.png\n";
      return { path: it.name, data: enc.encode(txt) };
    }
    return { path: it.name, data: it.bytes };
  });
  handEditedEntries.push({ path: "ReloadMod28/42/poster.png", data: posterBytes });
  const handEditedZip = zipLib.buildZip(handEditedEntries);
  const expectedModInfo = Buffer.from(handEditedEntries.find((e) => e.path === "ReloadMod28/42/mod.info").data);

  const p3 = await bootPage({ embedded: ["cybertruck", "model_y"] });
  await p3.dropZip(zipFile(handEditedZip, "HandEdited.zip"));
  assert.equal(p3.api.getPackEntries().length, 2);

  await p3.api.loadCarPack("model_y");
  p3.fire("input-livery-suffix", "input", "ExtraTest");
  p3.fire("input-livery-name", "input", "Extra Test");
  const outWithExtra = await zipLib.readZip(p3.api.downloadPackZip());

  const outModInfo = Buffer.from(outWithExtra.find((x) => x.name === "ReloadMod28/42/mod.info").bytes);
  const outPoster = outWithExtra.find((x) => x.name === "ReloadMod28/42/poster.png");
  assert(outModInfo.equals(expectedModInfo), "Hand-edited 42/mod.info keeps exact old bytes");
  assert(outPoster && Buffer.from(outPoster.bytes).equals(Buffer.from(posterBytes)), "Extra file 42/poster.png is carried over intact");
  assert.notEqual(p3.get("kept-notes").style.display, "none", "kept-notes is displayed when hand-edited files were kept");
  assert(
    collectNodes(p3.get("kept-notes")).some((n) => n.textContent.includes("42/mod.info")),
    "kept-notes lists 42/mod.info"
  );
  console.log("PASS (B): hand-edited mod.info, extra 42/poster.png, and kept-notes verified");

  // =========================================================================
  // Part C: 3D preview lazy load, race guard on car switch, finish/parts, invisible skip, credit, & 4 fallbacks
  // =========================================================================
  const rawPacks = {
    cybertruck: loadRawPack("cybertruck"),
    model_y: loadRawPack("model_y"),
    roadster2: loadRawPack("roadster2"),
  };
  const rt = makeFake3dRuntime();
  let holdCyberModel = false;
  let releaseCyberModel = null;
  const loadedScriptSrcs = [];

  const p3d = await bootPage({
    indexList: [
      { car: "cybertruck", displayName: "Cybertruck", file: "packs/cybertruck.js", model: "packs/cybertruck.model.js" },
      { car: "model_y", displayName: "Model Y", file: "packs/model_y.js", model: "packs/model_y.model.js" },
      { car: "roadster2", displayName: "Roadster Rocket", file: "packs/roadster2.js", model: null },
    ],
    onScriptAppended(scriptEl, sandbox) {
      const src = String(scriptEl.src);
      loadedScriptSrcs.push(src);

      if (src === "vendor/three.min.js") {
        setTimeout(() => {
          sandbox.TeslaLiveryThree = rt.fakeThree;
          if (scriptEl.onload) scriptEl.onload();
        }, 2);
        return;
      }
      if (src === "viewer3d.js") {
        setTimeout(() => {
          sandbox.TeslaLivery3D = rt.fake3d;
          if (scriptEl.onload) scriptEl.onload();
        }, 2);
        return;
      }
      const packMatch = src.match(/^packs\/([A-Za-z0-9_]+)\.js$/);
      if (packMatch) {
        const car = packMatch[1];
        setTimeout(() => {
          sandbox.TESLA_LIVERY_PACKS = sandbox.TESLA_LIVERY_PACKS || {};
          sandbox.TESLA_LIVERY_PACKS[car] = rawPacks[car];
          sandbox.__teslaLiveryOnPackLoaded(car, rawPacks[car]);
          if (scriptEl.onload) scriptEl.onload();
        }, 2);
        return;
      }
      const modelMatch = src.match(/^packs\/([A-Za-z0-9_]+)\.model\.js$/);
      if (modelMatch) {
        const car = modelMatch[1];
        const finish = () => {
          const b64 = makeFakeModelB64(car);
          sandbox.TESLA_LIVERY_MODELS = sandbox.TESLA_LIVERY_MODELS || {};
          sandbox.TESLA_LIVERY_MODELS[car] = b64;
          sandbox.__teslaLiveryOnModelLoaded(car, b64);
          if (scriptEl.onload) scriptEl.onload();
        };
        if (car === "cybertruck" && holdCyberModel) {
          releaseCyberModel = finish;
        } else {
          setTimeout(finish, 2);
        }
      }
    },
  });

  // Wait for initial cybertruck 3D model load
  await until(() => rt.calls.some((c) => c[0] === "setSkin"));
  await new Promise((r) => setTimeout(r, 35));
  assert.equal(rt.getCreatedCount(), 1, "3D viewer created lazily on initial 3D tab");
  assert(rt.calls.some((c) => c[0] === "setModel" && c[1] === "cybertruck"), "cybertruck 3D model applied");
  assert(rt.calls.some((c) => c[0] === "setSkin"), "initial skin applied to 3D viewer");
  assert.equal(p3d.sandbox.TESLA_LIVERY_MODELS && p3d.sandbox.TESLA_LIVERY_MODELS.cybertruck, undefined, "Global model payload cleaned up");
  assert.equal(p3d.sandbox.document.head.children.length, 0, "Loaded script nodes removed from head");
  assert(
    p3d.get("preview-credit").textContent.includes(packgen.CAR_INFO.cybertruck.credit),
    "Credit displays CAR_INFO[car].credit verbatim"
  );

  // Finish & parts sync
  rt.calls.length = 0;
  p3d.fire("select-finish", "change", "gloss");
  assert(rt.calls.some((c) => c[0] === "setFinish" && c[1] === 254), "Finish menu calls setFinish");
  p3d.tick("checkbox-lightbar", true);
  assert(rt.calls.some((c) => c[0] === "setParts" && c[1].lightbar === "redblue"), "Accessory checkbox calls setParts");
  p3d.fire("select-lightbar-color", "change", "blue");
  assert(rt.calls.some((c) => c[0] === "setParts" && c[1].lightbar === "blue"), "The lens colour menu calls setParts with it");

  // Invisible 3D tab skips setSkin on bake, then flushes on tab switch back
  rt.calls.length = 0;
  p3d.api.setPreviewTab("flat");
  p3d.get("paint-swatches").children.find((b) => b.dataset.paint === "red").click();
  p3d.api.flushBake();
  assert.equal(rt.calls.filter((c) => c[0] === "setSkin").length, 0, "setSkin must not be called while 3D tab is hidden");
  p3d.api.setPreviewTab("3d");
  assert.equal(rt.calls.filter((c) => c[0] === "setSkin").length, 1, "Switching back to 3D tab flushes setSkin");

  // Race guard: switch back to cybertruck while holding its model, then switch to model_y before cybertruck model returns
  holdCyberModel = true;
  await p3d.api.loadCarPack("cybertruck");
  assert(rt.calls.some((c) => c[0] === "setModel" && c[1] === null), "Switching car immediately calls setModel(null)");
  rt.calls.length = 0;
  await p3d.api.loadCarPack("model_y");
  await until(() => releaseCyberModel && rt.calls.some((c) => c[0] === "setModel" && c[1] === "model_y"));
  assert(rt.calls.some((c) => c[0] === "setModel" && c[1] === "model_y"), "model_y model applied");
  rt.calls.length = 0;
  assert(typeof releaseCyberModel === "function", "Delayed cybertruck model callback captured");
  releaseCyberModel();
  await new Promise((r) => setTimeout(r, 20));
  assert.equal(
    rt.calls.some((c) => c[0] === "setModel" && c[1] === "cybertruck"),
    false,
    "Late cybertruck model returning after switching to model_y must NOT mount on viewer"
  );
  assert.equal(p3d.api.getPreviewState().viewerModelCarId, "model_y");

  // Race guard after decode: the car switches while the model is still decoding
  holdCyberModel = false;
  const releaseDecode = rt.holdDecode("cybertruck");
  await p3d.api.loadCarPack("cybertruck");
  await new Promise((r) => setTimeout(r, 30));
  await p3d.api.loadCarPack("model_y");
  await until(() => p3d.api.getPreviewState().viewerModelCarId === "model_y");
  assert.equal(p3d.api.getPreviewState().viewerModelCarId, "model_y", "model_y mounted while cybertruck still decodes");
  rt.calls.length = 0;
  releaseDecode();
  await new Promise((r) => setTimeout(r, 20));
  assert.equal(
    rt.calls.some((c) => c[0] === "setModel" && c[1] === "cybertruck"),
    false,
    "A cybertruck model that finishes decoding after switching to model_y must NOT mount on viewer"
  );
  assert.equal(p3d.api.getPreviewState().viewerModelCarId, "model_y");

  // Fallback 1: model: null (roadster2) disables 3D tab, hides credit (credit is null), and baking/downloading still works
  await p3d.api.loadCarPack("roadster2");
  const r2State = p3d.api.getPreviewState();
  assert.equal(r2State.disabled, true);
  assert.equal(r2State.mode, "flat");
  assert.equal(r2State.fallbackKey, "preview.fallbackNoModel");
  assert.equal(p3d.get("tab-3d").disabled, true);
  assert.equal(p3d.get("preview-credit").style.display, "none", "Car with credit=null hides credit line");
  p3d.fire("input-mod-id", "input", "R2Test");
  p3d.fire("input-livery-suffix", "input", "R2One");
  p3d.fire("input-livery-name", "input", "R2 One");
  const r2Zip = p3d.api.downloadPackZip();
  assert(r2Zip instanceof Uint8Array && r2Zip.length > 100, "Downloading still works when model is null");

  p3d.api.addCurrentToPack();
  // Switching back to model_y re-enables 3D preview because userPreferredPreview remained "3d"
  await p3d.api.loadCarPack("model_y");
  await until(() => !p3d.api.getPreviewState().disabled);
  assert.equal(p3d.api.getPreviewState().disabled, false);
  assert.equal(p3d.api.getPreviewState().mode, "3d");

  // Fallback 2: external pack disables 3D tab and download still works
  const packDir = path.join(path.resolve(__dirname, "..", ".."), "temp", "livery-packs", "cybertruck");
  const extMeta = metaOf("cybertruck");
  const mkExtFile = (name, bytes) => ({
    name,
    async text() { return new TextDecoder().decode(bytes); },
    async arrayBuffer() { return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength); },
  });
  const extFiles = [
    mkExtFile("meta.json", fs.readFileSync(path.join(packDir, "meta.json"))),
    mkExtFile(extMeta.files.base, fs.readFileSync(path.join(packDir, extMeta.files.base))),
    mkExtFile(extMeta.files.paintMask, fs.readFileSync(path.join(packDir, extMeta.files.paintMask))),
    mkExtFile(extMeta.files.shade, fs.readFileSync(path.join(packDir, extMeta.files.shade))),
    mkExtFile(extMeta.files.lut, fs.readFileSync(path.join(packDir, extMeta.files.lut))),
  ];
  p3d.get("input-pack-dir").files = extFiles;
  await p3d.get("input-pack-dir").listeners.change();
  const extState = p3d.api.getPreviewState();
  assert.equal(extState.disabled, true);
  assert.equal(extState.mode, "flat");
  assert.equal(extState.fallbackKey, "preview.fallbackExternal");
  assert(p3d.api.downloadPackZip() instanceof Uint8Array, "Downloading works with external pack");

  // Fallback 3: missing WebGL2
  const rtNoGl = makeFake3dRuntime({ noWebGL2: true });
  const pNoGl = await bootPage({
    indexList: [{ car: "cybertruck", displayName: "Cybertruck", file: "packs/cybertruck.js", model: "packs/cybertruck.model.js" }],
    onScriptAppended(scriptEl, sandbox) {
      const src = String(scriptEl.src);
      setTimeout(() => {
        if (src === "vendor/three.min.js") sandbox.TeslaLiveryThree = rtNoGl.fakeThree;
        else if (src === "viewer3d.js") sandbox.TeslaLivery3D = rtNoGl.fake3d;
        else if (src === "packs/cybertruck.js") {
          sandbox.TESLA_LIVERY_PACKS = { cybertruck: rawPacks.cybertruck };
          sandbox.__teslaLiveryOnPackLoaded("cybertruck", rawPacks.cybertruck);
        }
        if (scriptEl.onload) scriptEl.onload();
      }, 2);
    },
  });
  await until(() => pNoGl.api.getPreviewState().fallbackKey === "preview.fallbackWebGL2");
  assert.equal(pNoGl.api.getPreviewState().disabled, true);
  assert.equal(pNoGl.api.getPreviewState().fallbackKey, "preview.fallbackWebGL2");

  // Fallback 4: three.min.js / model script load failure does not block baking or download
  const pFail = await bootPage({
    indexList: [{ car: "cybertruck", displayName: "Cybertruck", file: "packs/cybertruck.js", model: "packs/cybertruck.model.js" }],
    onScriptAppended(scriptEl, sandbox) {
      const src = String(scriptEl.src);
      setTimeout(() => {
        if (src === "vendor/three.min.js") {
          if (scriptEl.onerror) scriptEl.onerror();
          return;
        }
        if (src === "packs/cybertruck.js") {
          sandbox.TESLA_LIVERY_PACKS = { cybertruck: rawPacks.cybertruck };
          sandbox.__teslaLiveryOnPackLoaded("cybertruck", rawPacks.cybertruck);
          if (scriptEl.onload) scriptEl.onload();
        }
      }, 2);
    },
  });
  await until(() => pFail.api.getPreviewState().fallbackKey === "preview.fallbackLoadFailed");
  assert.equal(pFail.api.getPreviewState().disabled, true);
  assert.equal(pFail.api.getPreviewState().fallbackKey, "preview.fallbackLoadFailed");
  pFail.fire("input-mod-id", "input", "Fail3dOk");
  pFail.fire("input-livery-suffix", "input", "StillOk");
  pFail.fire("input-livery-name", "input", "Still Ok");
  assert(pFail.api.downloadPackZip() instanceof Uint8Array, "3D script failure does not block download");

  // Fallback 5: the viewer throwing while it applies a new skin drops to the flat texture; baking and download go on
  const rtBoom = makeFake3dRuntime();
  const pBoom = await bootPage({
    indexList: [{ car: "cybertruck", displayName: "Cybertruck", file: "packs/cybertruck.js", model: "packs/cybertruck.model.js" }],
    onScriptAppended(scriptEl, sandbox) {
      const src = String(scriptEl.src);
      setTimeout(() => {
        if (src === "vendor/three.min.js") sandbox.TeslaLiveryThree = rtBoom.fakeThree;
        else if (src === "viewer3d.js") sandbox.TeslaLivery3D = rtBoom.fake3d;
        else if (src === "packs/cybertruck.js") {
          sandbox.TESLA_LIVERY_PACKS = { cybertruck: rawPacks.cybertruck };
          sandbox.__teslaLiveryOnPackLoaded("cybertruck", rawPacks.cybertruck);
        } else if (src === "packs/cybertruck.model.js") {
          const b64 = makeFakeModelB64("cybertruck");
          sandbox.TESLA_LIVERY_MODELS = { cybertruck: b64 };
          sandbox.__teslaLiveryOnModelLoaded("cybertruck", b64);
        }
        if (scriptEl.onload) scriptEl.onload();
      }, 2);
    },
  });
  await until(() => pBoom.api.getPreviewState().viewerModelCarId === "cybertruck");
  assert.equal(pBoom.api.getPreviewState().viewerModelCarId, "cybertruck");
  rtBoom.state.failSkin = true;
  pBoom.get("paint-swatches").children.find((b) => b.dataset.paint === "red").click();
  pBoom.fire("input-mod-id", "input", "BoomMod");
  pBoom.fire("input-livery-suffix", "input", "Boom");
  pBoom.fire("input-livery-name", "input", "Boom");
  assert(pBoom.api.downloadPackZip() instanceof Uint8Array, "A viewer error while applying the skin must not block download");
  assert(pBoom.api.downloadPackZip() instanceof Uint8Array, "...nor the next download");
  assert.equal(pBoom.api.getPreviewState().disabled, true);
  assert.equal(pBoom.api.getPreviewState().fallbackKey, "preview.fallbackLoadFailed");

  console.log("PASS (C): 3D lazy load, race guard, finish/parts, invisible skip, credit, and all 5 fallbacks verified");

  // =========================================================================
  // Part D: dropped files and the done box
  // =========================================================================
  const viewSize = (car, v) => {
    const o = rawPacks[car].meta.views.find((x) => x.name === v);
    return [o.width, o.height];
  };
  const pD = await bootPage({
    indexList: [
      { car: "cybertruck", displayName: "Cybertruck", file: "packs/cybertruck.js", model: null },
      { car: "model_y", displayName: "Model Y", file: "packs/model_y.js", model: null },
    ],
    onScriptAppended(scriptEl, sandbox) {
      const m = String(scriptEl.src).match(/^packs\/([A-Za-z0-9_]+)\.js$/);
      if (!m) return;
      setTimeout(() => {
        sandbox.TESLA_LIVERY_PACKS = sandbox.TESLA_LIVERY_PACKS || {};
        sandbox.TESLA_LIVERY_PACKS[m[1]] = rawPacks[m[1]];
        sandbox.__teslaLiveryOnPackLoaded(m[1], rawPacks[m[1]]);
        if (scriptEl.onload) scriptEl.onload();
      }, 40);
    },
  });
  await until(() => pD.api.getActiveCar() === "cybertruck");
  assert.equal(pD.api.getActiveCar(), "cybertruck");
  const [lw, lh] = viewSize("cybertruck", "left");
  const [rw, rh] = viewSize("cybertruck", "right");
  const dropRes = await pD.api.loadDroppedFiles([
    pngFile(lw, lh, [255, 0, 0, 255], "left.png"),
    zipFile(new Uint8Array([0x50, 0x4b, 0x03, 0x04, 1, 2, 3, 4]), "broken.zip"),
    pngFile(rw, rh, [0, 0, 255, 255], "right.png"),
    pngFile(lw, lh, [0, 255, 0, 255], "my left (1).png"),
  ]);
  const dropViews = pD.api.getLoadedViews();
  assert.equal(dropViews[0] && dropViews[1], true, "PNGs dropped after a broken zip still reach their slots");
  assert.equal(pD.get("zip-drop-status").className, "status err", "The broken zip reports on the zip status line");
  assert.deepEqual([...dropRes.unmatched], ["my left (1).png"], "A second picture for the same view is listed as unplaced");

  const switching = pD.api.loadCarPack("model_y"); // its pack arrives 40 ms later
  const [yw, yh] = viewSize("model_y", "left");
  const earlyRes = await pD.api.loadDroppedFiles([pngFile(yw, yh, [255, 0, 0, 255], "left.png")]);
  assert.deepEqual([...earlyRes.matched], []);
  assert.equal(pD.get("bake-status").textContent, pD.i18n.t("status.dropWhileLoading"), "A drop while the car pack loads says so");
  await switching;
  await new Promise((r) => setTimeout(r, 60));

  pD.fire("input-mod-id", "input", "DraftNote");
  pD.fire("input-livery-suffix", "input", "First");
  pD.fire("input-livery-name", "input", "First");
  pD.api.downloadPackZip();
  assert.notEqual(pD.get("done-draft-note").style.display, "none", "The done box warns that the livery on screen is not in the list");
  assert.equal(pD.get("done-draft-note").textContent, pD.i18n.t("done.draftNotInList"));
  assert(!pD.get("done-actions").hidden);
  pD.api.addCurrentToPack();
  pD.api.downloadPackZip();
  assert.equal(pD.get("done-draft-note").style.display, "none", "No warning when everything downloaded is in the list");
  console.log("PASS (D): broken zip in a drop, duplicate view, drop while loading, draft warning");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
