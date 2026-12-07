#!/usr/bin/env bun
// 3D model format (TLM1), real car models (when present), bundle_html integration, and vendored Three.js checks.
"use strict";

const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const zlib = require("node:zlib");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..", "..");
const liveryDir = path.join(root, "scripts", "livery");
const viewer3d = require(path.join(liveryDir, "viewer3d.js"));
const packsConfig = JSON.parse(fs.readFileSync(path.join(liveryDir, "packs.json"), "utf8"));
const work = path.join(root, "temp", "livery-checks", "_work_25");

function sha256(filePath) {
  return crypto.createHash("sha256").update(fs.readFileSync(filePath)).digest("hex");
}

function align4(n) {
  return (n + 3) & ~3;
}

function encodeModel({ car, vehicle, bbox, sources, meshes, textures }) {
  const chunks = [];
  let blobOffset = 0;

  function appendBlob(buf) {
    const start = blobOffset;
    chunks.push(buf);
    const pad = align4(buf.length) - buf.length;
    if (pad > 0) chunks.push(Buffer.alloc(pad));
    blobOffset += align4(buf.length);
    return start;
  }

  const bmin = bbox.min;
  const bmax = bbox.max;
  const span = [
    Math.max(1e-9, bmax[0] - bmin[0]),
    Math.max(1e-9, bmax[1] - bmin[1]),
    Math.max(1e-9, bmax[2] - bmin[2]),
  ];

  const texHeaders = {};
  if (textures) {
    for (const [key, t] of Object.entries(textures)) {
      const off = appendBlob(Buffer.from(t.rgba));
      texHeaders[key] = { width: t.width, height: t.height, rgba: off };
    }
  }

  const meshHeaders = [];
  for (const m of meshes) {
    const vc = m.pos.length / 3;
    const ic = m.idx.length;

    const posBuf = Buffer.alloc(vc * 6);
    for (let i = 0; i < vc; i++) {
      const qx = Math.max(0, Math.min(65535, Math.round(((m.pos[i * 3] - bmin[0]) / span[0]) * 65535)));
      const qy = Math.max(0, Math.min(65535, Math.round(((m.pos[i * 3 + 1] - bmin[1]) / span[1]) * 65535)));
      const qz = Math.max(0, Math.min(65535, Math.round(((m.pos[i * 3 + 2] - bmin[2]) / span[2]) * 65535)));
      posBuf.writeUInt16LE(qx, i * 6);
      posBuf.writeUInt16LE(qy, i * 6 + 2);
      posBuf.writeUInt16LE(qz, i * 6 + 4);
    }
    const posOff = appendBlob(posBuf);

    const nrmBuf = Buffer.alloc(vc * 3);
    for (let i = 0; i < vc * 3; i++) {
      nrmBuf.writeInt8(Math.max(-127, Math.min(127, Math.round(m.nrm[i] * 127))), i);
    }
    const nrmOff = appendBlob(nrmBuf);

    let uvOff = null;
    if (m.uv) {
      const uvBuf = Buffer.alloc(vc * 4);
      for (let i = 0; i < vc * 2; i++) {
        uvBuf.writeUInt16LE(Math.max(0, Math.min(65535, Math.round(m.uv[i] * 65535))), i * 2);
      }
      uvOff = appendBlob(uvBuf);
    }

    let colOff = null;
    if (m.col) {
      colOff = appendBlob(Buffer.from(m.col));
    }

    const idxBuf = Buffer.alloc(ic * 4);
    for (let i = 0; i < ic; i++) {
      idxBuf.writeUInt32LE(m.idx[i], i * 4);
    }
    const idxOff = appendBlob(idxBuf);

    const entry = {
      kind: m.kind,
      vertexCount: vc,
      indexCount: ic,
      pos: posOff,
      nrm: nrmOff,
      idx: idxOff,
    };
    if (uvOff !== null) entry.uv = uvOff;
    if (colOff !== null) entry.col = colOff;
    if (m.tex) entry.tex = m.tex;
    meshHeaders.push(entry);
  }

  const headerObj = {
    version: 1,
    car,
    vehicle,
    bbox,
    sources,
    meshes: meshHeaders,
  };
  if (Object.keys(texHeaders).length > 0) {
    headerObj.textures = texHeaders;
  }

  const jsonBuf = Buffer.from(JSON.stringify(headerObj), "utf8");
  const headerLenBuf = Buffer.alloc(4);
  headerLenBuf.writeUInt32LE(jsonBuf.length, 0);
  const headerPad = align4(4 + jsonBuf.length) - (4 + jsonBuf.length);
  const payload = Buffer.concat([headerLenBuf, jsonBuf, Buffer.alloc(headerPad), ...chunks]);
  const compressed = zlib.deflateSync(payload, { level: 9 });
  return Buffer.concat([Buffer.from("TLM1", "ascii"), compressed]);
}

function makeQuadBox(cx, cy, cz, hx, hy, hz) {
  const pos = [
    cx - hx, cy - hy, cz + hz, cx + hx, cy - hy, cz + hz, cx + hx, cy + hy, cz + hz, cx - hx, cy + hy, cz + hz,
    cx + hx, cy - hy, cz - hz, cx - hx, cy - hy, cz - hz, cx - hx, cy + hy, cz - hz, cx + hx, cy + hy, cz - hz,
    cx - hx, cy + hy, cz + hz, cx + hx, cy + hy, cz + hz, cx + hx, cy + hy, cz - hz, cx - hx, cy + hy, cz - hz,
    cx - hx, cy - hy, cz - hz, cx + hx, cy - hy, cz - hz, cx + hx, cy - hy, cz + hz, cx - hx, cy - hy, cz + hz,
    cx + hx, cy - hy, cz + hz, cx + hx, cy - hy, cz - hz, cx + hx, cy + hy, cz - hz, cx + hx, cy + hy, cz + hz,
    cx - hx, cy - hy, cz - hz, cx - hx, cy - hy, cz + hz, cx - hx, cy + hy, cz + hz, cx - hx, cy + hy, cz - hz,
  ];
  const fn = [
    [0, 0, 1], [0, 0, -1], [0, 1, 0], [0, -1, 0], [1, 0, 0], [-1, 0, 0],
  ];
  const nrm = [];
  const uv = [];
  const idx = [];
  for (let f = 0; f < 6; f++) {
    for (let k = 0; k < 4; k++) nrm.push(...fn[f]);
    uv.push(0.1, 0.9, 0.9, 0.9, 0.9, 0.1, 0.1, 0.1);
    const b = f * 4;
    idx.push(b, b + 1, b + 2, b, b + 2, b + 3);
  }
  return { pos, nrm, uv, idx };
}

function makeFixtureModel(sourcesOverride) {
  const ctSources = sourcesOverride || packsConfig.find((c) => c.car === "cybertruck").sources;

  const body = makeQuadBox(0, 0.9, 0, 0.95, 0.55, 2.3);
  const glass = makeQuadBox(0, 1.48, -0.1, 0.72, 0.14, 0.9);

  // Four symmetric wheels resting on y = 0 (center y = 0.35, radius = 0.35)
  const wheelPos = [];
  const wheelNrm = [];
  const wheelUv = [];
  const wheelIdx = [];
  const wheelOffsets = [
    [-0.95, 0.35, 1.5],
    [0.95, 0.35, 1.5],
    [-0.95, 0.35, -1.5],
    [0.95, 0.35, -1.5],
  ];
  for (const [wx, wy, wz] of wheelOffsets) {
    const q = makeQuadBox(wx, wy, wz, 0.16, 0.35, 0.35);
    const baseV = wheelPos.length / 3;
    wheelPos.push(...q.pos);
    wheelNrm.push(...q.nrm);
    wheelUv.push(...q.uv);
    for (const v of q.idx) wheelIdx.push(baseV + v);
  }

  // Vertex-colored accessory without UV
  const bar = makeQuadBox(0, 1.66, 0.2, 0.55, 0.06, 0.14);
  const barCol = [];
  for (let i = 0; i < bar.pos.length / 3; i++) {
    const isLeft = bar.pos[i * 3] < 0;
    barCol.push(isLeft ? 220 : 40, 60, isLeft ? 40 : 230);
  }

  const allY = [...body.pos, ...glass.pos, ...wheelPos, ...bar.pos];
  let minX = Infinity, minY = Infinity, minZ = Infinity;
  let maxX = -Infinity, maxY = -Infinity, maxZ = -Infinity;
  for (let i = 0; i < allY.length; i += 3) {
    if (allY[i] < minX) minX = allY[i];
    if (allY[i + 1] < minY) minY = allY[i + 1];
    if (allY[i + 2] < minZ) minZ = allY[i + 2];
    if (allY[i] > maxX) maxX = allY[i];
    if (allY[i + 1] > maxY) maxY = allY[i + 1];
    if (allY[i + 2] > maxZ) maxZ = allY[i + 2];
  }

  const wheelRgba = new Uint8Array([
    32, 34, 38, 255, 72, 76, 82, 255,
    72, 76, 82, 255, 32, 34, 38, 255,
  ]);

  return {
    spec: {
      car: "cybertruck",
      vehicle: "MinidoracatTesla_Cybertruck",
      bbox: { min: [minX, minY, minZ], max: [maxX, maxY, maxZ] },
      sources: ctSources,
      textures: {
        wheel: { width: 2, height: 2, rgba: wheelRgba },
      },
      meshes: [
        { kind: "body", ...body },
        { kind: "glass", ...glass },
        { kind: "wheel", pos: wheelPos, nrm: wheelNrm, uv: wheelUv, idx: wheelIdx, tex: "wheel" },
        { kind: "lightbar", pos: bar.pos, nrm: bar.nrm, idx: bar.idx, col: barCol },
      ],
    },
    bytes: null,
  };
}

function assertInvariants(decoded, label) {
  assert.equal(decoded.version, 1, `${label}: version must be 1`);
  assert(Array.isArray(decoded.meshes) && decoded.meshes.length > 0, `${label}: meshes must be non-empty`);
  const kinds = decoded.meshes.map((m) => m.kind);
  assert(kinds.includes("body"), `${label}: missing body mesh`);

  for (const m of decoded.meshes) {
    const vc = m.pos.length / 3;
    assert.equal(m.nrm.length, vc * 3, `${label} ${m.kind}: nrm length mismatch`);
    assert(m.idx.length > 0 && m.idx.length % 3 === 0, `${label} ${m.kind}: invalid indexCount`);
    for (let i = 0; i < m.idx.length; i++) {
      assert(m.idx[i] < vc, `${label} ${m.kind}: idx[${i}]=${m.idx[i]} >= ${vc}`);
    }
    if (m.uv) {
      assert.equal(m.uv.length, vc * 2, `${label} ${m.kind}: uv length mismatch`);
      if (m.kind === "body" || m.kind === "wheel" || m.kind === "wheelRear") {
        for (let i = 0; i < m.uv.length; i++) {
          assert(m.uv[i] >= -1e-5 && m.uv[i] <= 1 + 1e-5, `${label} ${m.kind}: UV out of [0,1] (${m.uv[i]})`);
        }
      }
    } else {
      assert(m.col, `${label} ${m.kind}: mesh without uv must have col`);
    }
    if (m.col) {
      assert.equal(m.col.length, vc * 3, `${label} ${m.kind}: col length mismatch`);
    }
    if (m.tex) {
      assert(decoded.textures && decoded.textures[m.tex], `${label} ${m.kind}: missing texture ${m.tex}`);
    }
    if (m.kind === "wheel" || m.kind === "wheelRear") {
      let minY = Infinity;
      let minX = Infinity;
      let maxX = -Infinity;
      for (let i = 0; i < vc; i++) {
        const x = m.pos[i * 3];
        const y = m.pos[i * 3 + 1];
        if (y < minY) minY = y;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
      }
      assert(Math.abs(minY) < 0.08, `${label} ${m.kind}: wheel bottom y=${minY} not near 0`);
      assert(Math.abs(minX + maxX) < 0.1, `${label} ${m.kind}: wheel x not symmetric (${minX}, ${maxX})`);
    }
  }
}

async function main() {
  // ---- Group 1: Fixture round-trip + negative decoder checks ----
  const fix = makeFixtureModel();
  fix.bytes = encodeModel(fix.spec);
  const decoded = await viewer3d.decodeModel(fix.bytes);
  assert.equal(decoded.car, "cybertruck");
  assert.equal(decoded.vehicle, "MinidoracatTesla_Cybertruck");
  assert.equal(decoded.meshes.length, 4);
  assertInvariants(decoded, "fixture");

  const bodyMesh = decoded.meshes.find((m) => m.kind === "body");
  for (let i = 0; i < fix.spec.meshes[0].pos.length; i++) {
    assert(Math.abs(bodyMesh.pos[i] - fix.spec.meshes[0].pos[i]) < 0.001, `fixture pos[${i}] drift`);
  }
  const barMesh = decoded.meshes.find((m) => m.kind === "lightbar");
  assert.equal(barMesh.uv, null, "fixture lightbar without uv must decode uv as null");
  assert.deepEqual(Array.from(barMesh.col), fix.spec.meshes[3].col, "fixture lightbar vertex colors round-trip");
  assert.deepEqual(Array.from(decoded.textures.wheel.rgba), Array.from(fix.spec.textures.wheel.rgba), "fixture wheel texture round-trip");

  // Negative 1: magic != TLM1
  const badMagic = Buffer.from(fix.bytes);
  badMagic.write("TLM2", 0, "ascii");
  await assert.rejects(() => viewer3d.decodeModel(badMagic), /Invalid TLM1 magic/);

  // Negative 2: index >= vertexCount
  const badIdxSpec = makeFixtureModel().spec;
  badIdxSpec.meshes[0].idx[0] = badIdxSpec.meshes[0].pos.length / 3;
  const badIdxBytes = encodeModel(badIdxSpec);
  await assert.rejects(() => viewer3d.decodeModel(badIdxBytes), /index\[0\]=.*>= vertexCount/);

  // Negative 3: truncated compressed stream
  await assert.rejects(() => viewer3d.decodeModel(fix.bytes.subarray(0, fix.bytes.length - 10)));
  console.log("(1) PASS: fixture round-trip & decoder negative guards");

  // ---- Group 2: Real models in temp/livery-packs/*/model.bin ----
  const realPacksRoot = path.join(root, "temp", "livery-packs");
  const realModelFiles = [];
  if (fs.existsSync(realPacksRoot)) {
    for (const ent of fs.readdirSync(realPacksRoot, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
      if (!ent.isDirectory()) continue;
      const mp = path.join(realPacksRoot, ent.name, "model.bin");
      if (fs.existsSync(mp)) realModelFiles.push({ car: ent.name, path: mp });
    }
  }
  if (realModelFiles.length === 0) {
    console.log("(2) PASS: 0 real model.bin files in temp/livery-packs yet (pending S1 export_model.py)");
  } else {
    for (const rm of realModelFiles) {
      const mBytes = fs.readFileSync(rm.path);
      const dec = await viewer3d.decodeModel(mBytes);
      assert.equal(dec.car, rm.car, `real model car mismatch for ${rm.car}`);
      assertInvariants(dec, `real:${rm.car}`);
      const srcEntries = Object.entries(dec.sources || {});
      assert(srcEntries.length > 0, `real:${rm.car} missing sources`);
      for (const [rel, expected] of srcEntries) {
        const fp = path.join(root, rel);
        assert(fs.existsSync(fp), `real:${rm.car} missing source ${rel}`);
        assert.equal(sha256(fp), expected, `real:${rm.car} source hash mismatch for ${rel}`);
      }
      // the viewer's lens recolour (red / blue bars) finds the light bar's lens colours in the real model
      const bar = dec.meshes.find((m) => m.kind === "lightbar");
      if (bar) {
        const rgb = new Set();
        for (let i = 0; i < bar.col.length; i += 3) rgb.add(`${bar.col[i]},${bar.col[i + 1]},${bar.col[i + 2]}`);
        assert(rgb.has(viewer3d.LENS_RGB.red.join(",")) && rgb.has(viewer3d.LENS_RGB.blue.join(",")),
          `real:${rm.car} light bar lens colours ${[...rgb]} vs viewer3d LENS_RGB`);
        const red = viewer3d.lightbarColors(bar.col, "red");
        let blueLeft = 0;
        for (let i = 0; i < red.length; i += 3) blueLeft += red[i] === 31 && red[i + 1] === 82 && red[i + 2] === 255;
        assert(blueLeft === 0 && red.length === bar.col.length, `real:${rm.car} red / red recolour leaves no blue`);
      }
    }
    console.log(`(2) PASS: verified ${realModelFiles.length} real model.bin file(s)`);
  }

  // ---- Group 3: bundle_html.js site packaging ----
  fs.rmSync(work, { recursive: true, force: true });
  fs.mkdirSync(work, { recursive: true });
  const packsDir = path.join(work, "packs");
  const ctDir = path.join(packsDir, "cybertruck");
  const myDir = path.join(packsDir, "model_y");
  fs.mkdirSync(ctDir, { recursive: true });
  fs.mkdirSync(myDir, { recursive: true });
  fs.cpSync(path.join(root, "temp", "livery-packs", "cybertruck"), ctDir, { recursive: true });
  fs.cpSync(path.join(root, "temp", "livery-packs", "model_y"), myDir, { recursive: true });
  fs.rmSync(path.join(myDir, "model.bin"), { force: true });
  fs.writeFileSync(path.join(ctDir, "model.bin"), fix.bytes);

  const bundleJs = path.join(liveryDir, "bundle_html.js");
  const siteOut = path.join(work, "site_partial");
  let res = spawnSync("bun", [bundleJs, "--packs", packsDir, "--out", siteOut, "--no-templates"], { cwd: root, encoding: "utf8" });
  assert.equal(res.status, 0, `bundle_html failed: ${res.stderr}`);
  assert(res.stderr.includes("model_y"), `expected stderr warning for missing model_y model.bin, got: ${res.stderr}`);

  for (const rel of ["viewer3d.js", "vendor/three.min.js", "vendor/THREE_LICENSE.txt", "packs/cybertruck.model.js", "packs/index.js"]) {
    assert(fs.existsSync(path.join(siteOut, rel)), `missing bundled asset ${rel}`);
  }
  assert.equal(fs.existsSync(path.join(siteOut, "packs", "model_y.model.js")), false, "model_y without model.bin must not emit .model.js");

  const idxCtx = { window: {} };
  vm.runInNewContext(fs.readFileSync(path.join(siteOut, "packs", "index.js"), "utf8"), idxCtx);
  const idxMap = Object.fromEntries(idxCtx.window.TESLA_LIVERY_PACK_INDEX.map((e) => [e.car, e]));
  assert.equal(idxMap.cybertruck.model, "packs/cybertruck.model.js");
  assert.equal(idxMap.model_y.model, null);

  let callbackCar = null;
  let callbackB64 = null;
  const modelCtx = {
    window: {
      __teslaLiveryOnModelLoaded(c, b64) {
        callbackCar = c;
        callbackB64 = b64;
      },
    },
  };
  vm.runInNewContext(fs.readFileSync(path.join(siteOut, "packs", "cybertruck.model.js"), "utf8"), modelCtx);
  assert.equal(callbackCar, "cybertruck");
  assert.equal(modelCtx.window.TESLA_LIVERY_MODELS.cybertruck, callbackB64);
  assert.deepEqual(Buffer.from(callbackB64, "base64"), fix.bytes, "bundled .model.js base64 must match model.bin");

  // --require-models must fail when model_y lacks model.bin and leave no dir
  const siteReqFail = path.join(work, "site_req_fail");
  res = spawnSync("bun", [bundleJs, "--packs", packsDir, "--out", siteReqFail, "--no-templates", "--require-models"], { cwd: root, encoding: "utf8" });
  assert.notEqual(res.status, 0, "--require-models should fail when any pack lacks model.bin");
  assert.equal(fs.existsSync(siteReqFail), false, "failed --require-models must not leave output directory");

  // --require-models succeeds when all selected packs have model.bin
  const siteReqOk = path.join(work, "site_req_ok");
  res = spawnSync("bun", [bundleJs, "--pack", ctDir, "--out", siteReqOk, "--no-templates", "--require-models"], { cwd: root, encoding: "utf8" });
  assert.equal(res.status, 0, `--require-models failed even though cybertruck has model.bin: ${res.stderr}`);

  // Tampered sources hash must fail and point to export_model.py
  const ctSources = { ...fix.spec.sources };
  const firstKey = Object.keys(ctSources)[0];
  ctSources[firstKey] = "0".repeat(64);
  const staleSpec = makeFixtureModel(ctSources).spec;
  fs.writeFileSync(path.join(ctDir, "model.bin"), encodeModel(staleSpec));
  const siteStaleFail = path.join(work, "site_stale_fail");
  res = spawnSync("bun", [bundleJs, "--pack", ctDir, "--out", siteStaleFail, "--no-templates"], { cwd: root, encoding: "utf8" });
  assert.notEqual(res.status, 0, "stale sources hash must fail bundle_html.js");
  assert(res.stderr.includes("export_model.py"), `expected export_model.py hint in stderr, got: ${res.stderr}`);
  assert.equal(fs.existsSync(siteStaleFail), false, "stale model failure must not leave output directory");

  console.log("(3) PASS: bundle_html.js model packaging, --require-models, and stale source guard");

  // ---- Group 4: Vendored Three.js checks ----
  const vendorDir = path.join(liveryDir, "vendor");
  for (const fn of ["three.min.js", "three.entry.js", "build.sh", "THREE_LICENSE.txt"]) {
    assert(fs.existsSync(path.join(vendorDir, fn)), `missing vendor/${fn}`);
  }
  const threePath = path.join(vendorDir, "three.min.js");
  const threeSize = fs.statSync(threePath).size;
  assert(threeSize < 700 * 1024, `vendor/three.min.js too large: ${threeSize} bytes`);
  const threeSrc = fs.readFileSync(threePath, "utf8");
  assert(threeSrc.includes("MIT License"), "vendor/three.min.js missing MIT copyright header");
  assert(threeSrc.includes("TeslaLiveryThree"), "vendor/three.min.js missing TeslaLiveryThree export");
  assert(!/<\/script/i.test(threeSrc), "vendor/three.min.js must not contain </script");
  assert(!threeSrc.includes("<!--"), "vendor/three.min.js must not contain <!--");
  assert(!new RegExp("\\{" + "\\{[A-Z_]+\\}\\}").test(threeSrc), "vendor/three.min.js must not contain double-brace placeholders");

  const vendorCtx = { globalThis: {}, self: {}, window: {} };
  vendorCtx.globalThis = vendorCtx;
  vm.runInNewContext(threeSrc, vendorCtx);
  for (const sym of ["WebGLRenderer", "Scene", "PerspectiveCamera", "MeshStandardMaterial", "DataTexture", "OrbitControls"]) {
    assert(typeof vendorCtx.TeslaLiveryThree[sym] === "function", `TeslaLiveryThree.${sym} missing`);
  }
  console.log(`(4) PASS: vendor/three.min.js (${threeSize} bytes) verified`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
