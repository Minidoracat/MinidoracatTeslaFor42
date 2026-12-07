#!/usr/bin/env bun
"use strict";
// S4 readZip + openPackFiles + loadExistingPack + mergeWithExisting regression checks.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const zlib = require("node:zlib");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..", "..");
const zipLib = require(path.join(root, "scripts", "livery", "zip.js"));
const packgen = require(path.join(root, "scripts", "livery", "packgen.js"));

const work = path.join(root, "temp", "livery-checks", "_work_26");
fs.rmSync(work, { recursive: true, force: true });
fs.mkdirSync(work, { recursive: true });

function writeU16LE(buf, off, v) {
  buf[off] = v & 0xff;
  buf[off + 1] = (v >>> 8) & 0xff;
}

function writeU32LE(buf, off, v) {
  buf[off] = v & 0xff;
  buf[off + 1] = (v >>> 8) & 0xff;
  buf[off + 2] = (v >>> 16) & 0xff;
  buf[off + 3] = (v >>> 24) & 0xff;
}

// Custom deflate ZIP builder supporting method 8, data descriptor (flag bit 3), directory entries, and custom flags/methods.
function buildCustomZip(entries, opts = {}) {
  const enc = new TextEncoder();
  const parts = [];
  const centrals = [];
  let offset = 0;

  for (const raw of entries) {
    const nameBytes = enc.encode(raw.path);
    const data = raw.data instanceof Uint8Array ? raw.data : new Uint8Array(raw.data || 0);
    const isDir = raw.isDir || raw.path.endsWith("/");
    const method = raw.method !== undefined ? raw.method : (isDir ? 0 : 8);
    const useDD = Boolean(raw.dataDescriptor) && !isDir;
    const flags = (raw.flags !== undefined ? raw.flags : 0x0800) | (useDD ? 0x0008 : 0);
    const crc = raw.crc !== undefined ? raw.crc : zipLib.crc32(data);
    const comp = raw.compressed !== undefined
      ? raw.compressed
      : (method === 8 ? new Uint8Array(zlib.deflateRawSync(data)) : data);
    const uncompSize = raw.uncompSize !== undefined ? raw.uncompSize : data.length;
    const compSize = raw.compSize !== undefined ? raw.compSize : comp.length;

    const lfh = new Uint8Array(30 + nameBytes.length);
    writeU32LE(lfh, 0, 0x04034b50);
    writeU16LE(lfh, 4, 20);
    writeU16LE(lfh, 6, flags);
    writeU16LE(lfh, 8, method);
    writeU16LE(lfh, 10, 0x0000);
    writeU16LE(lfh, 12, 0x5c21);
    writeU32LE(lfh, 14, useDD ? 0 : crc);
    writeU32LE(lfh, 18, useDD ? 0 : compSize);
    writeU32LE(lfh, 22, useDD ? 0 : uncompSize);
    writeU16LE(lfh, 26, nameBytes.length);
    writeU16LE(lfh, 28, 0);
    lfh.set(nameBytes, 30);

    const localOffset = offset;
    parts.push(lfh, comp);
    offset += lfh.length + comp.length;

    if (useDD) {
      const dd = new Uint8Array(16);
      writeU32LE(dd, 0, 0x08074b50);
      writeU32LE(dd, 4, crc);
      writeU32LE(dd, 8, compSize);
      writeU32LE(dd, 12, uncompSize);
      parts.push(dd);
      offset += dd.length;
    }

    const cdh = new Uint8Array(46 + nameBytes.length);
    writeU32LE(cdh, 0, 0x02014b50);
    writeU16LE(cdh, 4, 20);
    writeU16LE(cdh, 6, 20);
    writeU16LE(cdh, 8, flags);
    writeU16LE(cdh, 10, method);
    writeU16LE(cdh, 12, 0x0000);
    writeU16LE(cdh, 14, 0x5c21);
    writeU32LE(cdh, 16, crc);
    writeU32LE(cdh, 20, compSize);
    writeU32LE(cdh, 24, uncompSize);
    writeU16LE(cdh, 28, nameBytes.length);
    writeU16LE(cdh, 30, 0);
    writeU16LE(cdh, 32, 0);
    writeU16LE(cdh, 34, raw.diskStart || 0);
    writeU16LE(cdh, 36, 0);
    writeU32LE(cdh, 38, 0);
    writeU32LE(cdh, 42, localOffset);
    cdh.set(nameBytes, 46);
    centrals.push(cdh);
  }

  const cdOffset = offset;
  let cdSize = 0;
  for (const c of centrals) {
    parts.push(c);
    cdSize += c.length;
  }

  const eocd = new Uint8Array(22);
  writeU32LE(eocd, 0, 0x06054b50);
  writeU16LE(eocd, 4, opts.diskNum || 0);
  writeU16LE(eocd, 6, opts.cdDisk || 0);
  writeU16LE(eocd, 8, opts.totalEntries !== undefined ? opts.totalEntries : entries.length);
  writeU16LE(eocd, 10, opts.totalEntries !== undefined ? opts.totalEntries : entries.length);
  writeU32LE(eocd, 12, cdSize);
  writeU32LE(eocd, 16, cdOffset);
  writeU16LE(eocd, 20, 0);
  parts.push(eocd);

  const totalLen = parts.reduce((s, p) => s + p.length, 0);
  const out = new Uint8Array(totalLen);
  let pos = 0;
  for (const p of parts) {
    out.set(p, pos);
    pos += p.length;
  }
  return out;
}

function assertPackFilesEqual(actualFiles, expectedFiles, label) {
  const norm = (arr) =>
    arr
      .map((f) => ({ path: f.path, data: Buffer.from(f.data) }))
      .sort((a, b) => (a.path < b.path ? -1 : a.path > b.path ? 1 : 0));
  const a = norm(actualFiles);
  const b = norm(expectedFiles);
  assert.deepEqual(a.map((x) => x.path), b.map((x) => x.path), `${label}: file list mismatch`);
  for (let i = 0; i < a.length; i++) {
    assert.ok(a[i].data.equals(b[i].data), `${label}: byte mismatch at ${a[i].path}`);
  }
}

async function assertRejectCode(promiseOrFn, expectedCode, label) {
  let caught = null;
  try {
    await (typeof promiseOrFn === "function" ? promiseOrFn() : promiseOrFn);
  } catch (e) {
    caught = e;
  }
  assert.ok(caught, `${label}: expected throw with code "${expectedCode}", got success`);
  assert.equal(caught.code, expectedCode, `${label}: expected code "${expectedCode}", got "${caught.code}" (${caught.message})`);
  return caught;
}

(async () => {
  const pngA = packgen.encodeDeterministicPng(2, 2, new Uint8Array(16).fill(180));
  const pngB = packgen.encodeDeterministicPng(2, 2, new Uint8Array(16).fill(90));
  const pngC = packgen.encodeDeterministicPng(2, 2, new Uint8Array(16).fill(45));

  const spec = {
    modId: "ZipTest26",
    modName: "Zip Test 26",
    entries: [
      {
        car: "cybertruck",
        suffix: "Unit1",
        name: "警用塗裝 \"Alpha\"",
        uv: 1,
        hsv: { h: 0.12, s: 0.34, v: 0.56 },
        pngBytes: pngA,
        lightbar: true,
        pushbar: true,
      },
      {
        car: "model_3",
        suffix: "Cab1",
        name: "計程車 Beta",
        uv: 1,
        hsv: { h: 0.25, s: 0.5, v: 0.75 },
        pngBytes: pngB,
        taxiSign: true,
      },
    ],
  };
  const built = packgen.buildPackFiles(spec);

  // 1) Round-trip via buildZip (STORE)
  const storeZip = zipLib.buildZip(
    built.files.map((f) => ({ path: `${spec.modId}/${f.path}`, data: f.data }))
  );
  const storeEntries = await zipLib.readZip(storeZip);
  const storePack = packgen.openPackFiles(storeEntries);
  const storeLoaded = packgen.loadExistingPack(storePack.read, storePack.list);
  assert.equal(storeLoaded.keep.length, 0);
  assert.equal(storeLoaded.extraFiles.length, 0);
  const storeRebuilt = packgen.buildPackFiles({
    modId: storeLoaded.modId,
    modName: storeLoaded.modName,
    description: storeLoaded.description,
    entries: storeLoaded.entries,
  });
  assertPackFilesEqual(storeRebuilt.files, built.files, "STORE buildZip round-trip");
  console.log("(1) PASS: buildZip STORE round-trip produced byte-identical pack");

  // 2) Round-trip via custom DEFLATE ZIP (data descriptor bit 3, directory entries, extra nesting folder, backslashes)
  const customEntries = [
    { path: "outer\\", isDir: true },
    { path: "outer/ZipTest26/", isDir: true },
    { path: "outer/ZipTest26/42/", isDir: true },
    ...built.files.map((f) => ({
      path: `outer\\ZipTest26\\${f.path.replace(/\//g, "\\")}`,
      data: f.data,
      dataDescriptor: true,
      method: 8,
    })),
  ];
  const deflateZip = buildCustomZip(customEntries);
  const deflateRead = await zipLib.readZip(deflateZip);
  assert.ok(!deflateRead.some((e) => e.name.endsWith("/")), "directory entries must be skipped");
  const deflatePack = packgen.openPackFiles(deflateRead);
  const deflateLoaded = packgen.loadExistingPack(deflatePack.read, deflatePack.list);
  const deflateRebuilt = packgen.buildPackFiles({
    modId: deflateLoaded.modId,
    modName: deflateLoaded.modName,
    description: deflateLoaded.description,
    entries: deflateLoaded.entries,
  });
  assertPackFilesEqual(deflateRebuilt.files, built.files, "DEFLATE + data descriptor + nested folder round-trip");
  console.log("(2) PASS: custom DEFLATE zip (data descriptor + dir entries + nested folder) round-trip byte-identical");

  // 2b) extraFiles + hand-edited mod.info/README kept + mergeWithExisting
  const enc = new TextEncoder();
  const posterBytes = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10, 1, 2, 3, 4]);
  const extraLuaBytes = enc.encode("-- custom helper\nreturn 1\n");
  const modInfoWithPoster = enc.encode(
    Buffer.from(built.files.find((f) => f.path === "42/mod.info").data).toString("utf8") + "poster=poster.png\n"
  );
  const customReadme = enc.encode("Custom Author Readme\nLine 2\n");
  const extraZip = buildCustomZip([
    ...built.files.map((f) => {
      if (f.path === "42/mod.info") return { path: `wrap/${f.path}`, data: modInfoWithPoster, dataDescriptor: true };
      if (f.path === "README.txt") return { path: `wrap/${f.path}`, data: customReadme, dataDescriptor: true };
      return { path: `wrap/${f.path}`, data: f.data, dataDescriptor: true };
    }),
    { path: "wrap/42/poster.png", data: posterBytes, dataDescriptor: true },
    { path: "wrap/42/media/lua/shared/ZipTest26/Extra.lua", data: extraLuaBytes, dataDescriptor: true },
  ]);
  const extraOpen = packgen.openPackFiles(await zipLib.readZip(extraZip));
  const extraLoaded = packgen.loadExistingPack(extraOpen.read, extraOpen.list);
  assert.deepEqual(extraLoaded.keep.sort(), ["42/mod.info", "README.txt"]);
  assert.deepEqual(extraLoaded.extraFiles.map((x) => x.path), [
    "42/media/lua/shared/ZipTest26/Extra.lua",
    "42/poster.png",
  ]);
  const appendedBuilt = packgen.buildPackFiles({
    modId: extraLoaded.modId,
    modName: extraLoaded.modName,
    description: extraLoaded.description,
    entries: [
      ...extraLoaded.entries,
      { car: "model_y", suffix: "Added", name: "Model Y Added", uv: 1, hsv: { h: 0.4, s: 0.4, v: 0.8 }, pngBytes: pngC },
    ],
  });
  const merged = packgen.mergeWithExisting(appendedBuilt.files, extraLoaded);
  assert.deepEqual(
    Buffer.from(merged.files.find((f) => f.path === "42/mod.info").data),
    Buffer.from(modInfoWithPoster)
  );
  assert.deepEqual(
    Buffer.from(merged.files.find((f) => f.path === "README.txt").data),
    Buffer.from(customReadme)
  );
  assert.deepEqual(
    Buffer.from(merged.files.find((f) => f.path === "42/poster.png").data),
    Buffer.from(posterBytes)
  );
  assert.deepEqual(
    Buffer.from(merged.files.find((f) => f.path === "42/media/lua/shared/ZipTest26/Extra.lua").data),
    Buffer.from(extraLuaBytes)
  );
  const readmeNote = merged.keptNotes.find((n) => n.path === "README.txt");
  assert.ok(readmeNote && readmeNote.missingLines.some((l) => l.includes("ZipTest26_ModelY_Added")));
  console.log("(2b) PASS: extraFiles and kept mod.info/README preserved across mergeWithExisting");

  // 3) Real mod folder via bake.js --mod + PowerShell Compress-Archive
  const psModDir = path.join(work, "RealPack26");
  const psZipPath = path.join(work, "RealPack26.zip");
  let r = spawnSync("bun", [
    path.join(root, "scripts", "livery", "bake.js"),
    "--car", "cybertruck",
    "--pack", path.join(root, "temp", "livery-packs", "cybertruck"),
    "--mod", psModDir,
    "--mod-id", "RealPack26",
    "--mod-name", "Real Pack 26",
    "--id", "Patrol",
    "--name", "Cyber Patrol",
    "--lightbar",
  ], { cwd: root, encoding: "utf8" });
  assert.equal(r.status, 0, r.stderr || r.stdout);
  r = spawnSync("bun", [
    path.join(root, "scripts", "livery", "bake.js"),
    "--car", "model_3",
    "--pack", path.join(root, "temp", "livery-packs", "model_3"),
    "--mod", psModDir,
    "--id", "Taxi",
    "--name", "Model 3 Taxi",
    "--taxi-sign",
  ], { cwd: root, encoding: "utf8" });
  assert.equal(r.status, 0, r.stderr || r.stdout);
  fs.writeFileSync(path.join(psModDir, "42", "poster.png"), posterBytes);

  const psCmd = `Compress-Archive -Path '${psModDir.replace(/'/g, "''")}' -DestinationPath '${psZipPath.replace(/'/g, "''")}' -Force`;
  r = spawnSync("pwsh", ["-NoProfile", "-Command", psCmd], { cwd: root, encoding: "utf8" });
  assert.equal(r.status, 0, `Compress-Archive failed: ${r.stderr || r.stdout}`);

  const psZipBytes = new Uint8Array(fs.readFileSync(psZipPath));
  const psEntries = await zipLib.readZip(psZipBytes);
  const psOpen = packgen.openPackFiles(psEntries);
  const psLoaded = packgen.loadExistingPack(psOpen.read, psOpen.list);
  const psRebuilt = packgen.buildPackFiles({
    modId: psLoaded.modId,
    modName: psLoaded.modName,
    description: psLoaded.description,
    entries: psLoaded.entries,
  });
  const psMerged = packgen.mergeWithExisting(psRebuilt.files, psLoaded);

  const diskFiles = [];
  function walkDisk(dir) {
    for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, ent.name);
      if (ent.isDirectory()) walkDisk(full);
      else diskFiles.push({ path: path.relative(psModDir, full).replace(/\\/g, "/"), data: fs.readFileSync(full) });
    }
  }
  walkDisk(psModDir);
  assertPackFilesEqual(psMerged.files, diskFiles, "PowerShell Compress-Archive real mod pack round-trip");
  console.log(`(3) PASS: PowerShell Compress-Archive round-trip matched all ${diskFiles.length} disk files byte-for-byte (${psZipBytes.length} zip bytes)`);

  // 4) Browser classic-script environment (no Node process/require/module) + DecompressionStream vs missing DecompressionStream
  const zipSrc = fs.readFileSync(path.join(root, "scripts", "livery", "zip.js"), "utf8");
  const packgenSrc = fs.readFileSync(path.join(root, "scripts", "livery", "packgen.js"), "utf8");
  const browserCtx = {
    Uint8Array, ArrayBuffer, Int32Array, Uint16Array, Uint32Array,
    TextEncoder, TextDecoder, Map, Set, Math, Number, String, Array, Object, Error, RegExp, JSON,
    DecompressionStream,
  };
  browserCtx.globalThis = browserCtx;
  vm.runInNewContext(zipSrc, browserCtx);
  vm.runInNewContext(packgenSrc, browserCtx);
  assert.equal(typeof browserCtx.TeslaLiveryZip.readZip, "function");
  assert.equal(typeof browserCtx.TeslaLiveryPackGen.openPackFiles, "function");
  const browserRead = await browserCtx.TeslaLiveryZip.readZip(deflateZip);
  const browserOpen = browserCtx.TeslaLiveryPackGen.openPackFiles(browserRead);
  const browserLoaded = browserCtx.TeslaLiveryPackGen.loadExistingPack(browserOpen.read, browserOpen.list);
  assert.equal(browserLoaded.entries.length, 2);

  const oldCtx = {
    Uint8Array, ArrayBuffer, Int32Array, Uint16Array, Uint32Array,
    TextEncoder, TextDecoder, Map, Set, Math, Number, String, Array, Object, Error, RegExp, JSON,
  };
  oldCtx.globalThis = oldCtx;
  vm.runInNewContext(zipSrc, oldCtx);
  await assertRejectCode(() => oldCtx.TeslaLiveryZip.readZip(deflateZip), "browserTooOld", "missing DecompressionStream");
  console.log("(4) PASS: browser UMD global + DecompressionStream('deflate-raw') + browserTooOld verified");

  // 5) Injected violations (6 plan items + remaining contract error codes)
  // 5.1) Flip 1 bit of CRC in central directory -> zipCorrupt
  const badCrcZip = new Uint8Array(storeZip);
  const firstCdhIdx = (() => {
    for (let i = 0; i <= badCrcZip.length - 4; i++) {
      if (badCrcZip[i] === 0x50 && badCrcZip[i + 1] === 0x4b && badCrcZip[i + 2] === 0x01 && badCrcZip[i + 3] === 0x02) return i;
    }
    return -1;
  })();
  assert.ok(firstCdhIdx >= 0);
  badCrcZip[firstCdhIdx + 16] ^= 0x01;
  const e1 = await assertRejectCode(() => zipLib.readZip(badCrcZip), "zipCorrupt", "5.1 CRC 1-bit flip");
  assert.ok(e1.params && typeof e1.params.name === "string" && e1.params.name.length > 0);

  // 5.2) Two 42/mod.info entries -> packAmbiguous
  const twoModInfo = buildCustomZip([
    { path: "PackA/42/mod.info", data: enc.encode("id=PackA\nname=PackA\n") },
    { path: "PackB/42/mod.info", data: enc.encode("id=PackB\nname=PackB\n") },
  ]);
  const twoEntries = await zipLib.readZip(twoModInfo);
  await assertRejectCode(() => packgen.openPackFiles(twoEntries), "packAmbiguous", "5.2 two 42/mod.info");

  // 5.3) Hand-edited Liveries.lua -> packEdited
  const editedEntries = built.files.map((f) => {
    if (f.path === "42/media/lua/shared/ZipTest26/Liveries.lua") {
      const txt = Buffer.from(f.data).toString("utf8").replace("    api = 1,", '    picture = "x.png",\n    api = 1,');
      return { path: `${spec.modId}/${f.path}`, data: enc.encode(txt) };
    }
    return { path: `${spec.modId}/${f.path}`, data: f.data };
  });
  const editedZip = zipLib.buildZip(editedEntries);
  const editedOpen = packgen.openPackFiles(await zipLib.readZip(editedZip));
  const e3 = await assertRejectCode(() => packgen.loadExistingPack(editedOpen.read, editedOpen.list), "packEdited", "5.3 edited Liveries.lua");
  assert.ok(e3.params && typeof e3.params.target === "string" && e3.params.target.includes("Liveries.lua"));

  // 5.4) Compression method = 9 -> zipUnsupported
  const badMethodZip = buildCustomZip([{ path: "a.txt", data: enc.encode("hello"), method: 9, compressed: enc.encode("hello") }]);
  await assertRejectCode(() => zipLib.readZip(badMethodZip), "zipUnsupported", "5.4 method 9");

  // 5.5) Encrypted flag bit 0 set -> zipUnsupported
  const encFlagZip = buildCustomZip([{ path: "a.txt", data: enc.encode("hello"), flags: 0x0801 }]);
  await assertRejectCode(() => zipLib.readZip(encFlagZip), "zipUnsupported", "5.5 encrypted flag");

  // 5.6) Entry name with ../ -> zipCorrupt
  const dotdotZip = buildCustomZip([{ path: "foo/../bar.txt", data: enc.encode("evil") }]);
  const e6 = await assertRejectCode(() => zipLib.readZip(dotdotZip), "zipCorrupt", "5.6 ../ path");
  assert.ok(e6.params && e6.params.name.includes(".."));

  // Additional contract codes: zipNotZip, zipTooBig, absolute path zipCorrupt, ZIP64/multi-disk zipUnsupported,
  // packNotFound, mod.info missing id= packEdited, packTextureMissing
  await assertRejectCode(() => zipLib.readZip(enc.encode("NOT A ZIP FILE AT ALL")), "zipNotZip", "not a zip");
  const absPathZip = buildCustomZip([{ path: "/abs/file.txt", data: enc.encode("x") }]);
  await assertRejectCode(() => zipLib.readZip(absPathZip), "zipCorrupt", "absolute path");
  const multiDiskZip = buildCustomZip([{ path: "a.txt", data: enc.encode("x") }], { diskNum: 1 });
  await assertRejectCode(() => zipLib.readZip(multiDiskZip), "zipUnsupported", "multi-disk");
  const zip64Sentinel = buildCustomZip([{ path: "a.txt", data: enc.encode("x") }], { totalEntries: 0xffff });
  await assertRejectCode(() => zipLib.readZip(zip64Sentinel), "zipUnsupported", "ZIP64 sentinel");
  const tooManyZip = buildCustomZip(Array.from({ length: 2001 }, (_, i) => ({ path: `d/${i}.txt`, data: enc.encode("a"), method: 0 })));
  await assertRejectCode(() => zipLib.readZip(tooManyZip), "zipTooBig", ">2000 entries");

  const noModInfoZip = zipLib.buildZip([{ path: "foo/readme.txt", data: enc.encode("hi") }]);
  const noModEntries = await zipLib.readZip(noModInfoZip);
  await assertRejectCode(() => packgen.openPackFiles(noModEntries), "packNotFound", "missing 42/mod.info");

  const noIdZip = zipLib.buildZip([{ path: "42/mod.info", data: enc.encode("name=NoId\n") }]);
  const noIdOpen = packgen.openPackFiles(await zipLib.readZip(noIdZip));
  await assertRejectCode(() => packgen.loadExistingPack(noIdOpen.read, noIdOpen.list), "packEdited", "mod.info missing id=");

  const missingTexZip = zipLib.buildZip(
    built.files
      .filter((f) => !f.path.endsWith("ZipTest26_Model3_Cab1.png"))
      .map((f) => ({ path: `${spec.modId}/${f.path}`, data: f.data }))
  );
  const missingTexOpen = packgen.openPackFiles(await zipLib.readZip(missingTexZip));
  const eTex = await assertRejectCode(
    () => packgen.loadExistingPack(missingTexOpen.read, missingTexOpen.list),
    "packTextureMissing",
    "missing texture png"
  );
  assert.equal(eTex.params.file, "42/media/textures/Vehicles/ZipTest26_Model3_Cab1.png");

  // BOM preservation check (matches fs.readFileSync('utf8'))
  const bom = new Uint8Array([0xef, 0xbb, 0xbf]);
  const withBom = (u8) => {
    const out = new Uint8Array(bom.length + u8.length);
    out.set(bom, 0);
    out.set(u8, bom.length);
    return out;
  };
  const bomZip = zipLib.buildZip(
    built.files.map((f) => ({
      path: `${spec.modId}/${f.path}`,
      data: f.path === "42/mod.info" ? withBom(f.data) : f.data,
    }))
  );
  const bomOpen = packgen.openPackFiles(await zipLib.readZip(bomZip));
  const bomLoaded = packgen.loadExistingPack(bomOpen.read, bomOpen.list);
  assert.ok(bomLoaded.keep.includes("42/mod.info"), "BOM in mod.info must be preserved so keep detects it");

  console.log("(5) PASS: all 6 injected violations + contract codes threw expected error codes");
  console.log("PASS: S4 readZip & existing pack round-trip + violations verified");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
