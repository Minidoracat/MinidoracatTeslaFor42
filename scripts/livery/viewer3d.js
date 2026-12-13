// Zero-dependency TLM1 model decoder and Three.js 3D livery preview viewer (UMD).
// Must work over file:// without ES modules, fetch, or Web Workers.
(function (root, factory) {
  if (typeof module === "object" && module.exports) {
    module.exports = factory();
  } else {
    root.TeslaLivery3D = factory();
  }
})(typeof globalThis !== "undefined" ? globalThis : this, function () {
  "use strict";

  const MAGIC = [0x54, 0x4c, 0x4d, 0x31]; // "TLM1"
  const ACCESSORY_KINDS = ["lightbar", "taxiSign", "pushbar"];
  const DEFAULT_VIEW_DIR = [1.1, 0.45, -1.2]; // proto.js "34f"
  const NEUTRAL_PAINT_COLOR = 0x888c92;
  const FINISH_MATERIAL_IBL = {
    254: { roughness: 0.14, metalness: 0.12, envMapIntensity: 1.15 }, // gloss
    253: { roughness: 0.26, metalness: 0.78, envMapIntensity: 1.25 }, // stainless
    252: { roughness: 0.88, metalness: 0.04, envMapIntensity: 0.45 }, // matte
    251: { roughness: 0.42, metalness: 0.10, envMapIntensity: 0.85 }, // soft
    250: { roughness: 0.65, metalness: 0.06, envMapIntensity: 0.60 }, // soft2
  };
  const FINISH_MATERIAL = {
    254: { roughness: 0.16, metalness: 0.12 }, // gloss
    253: { roughness: 0.25, metalness: 0.10 }, // stainless (fallback without IBL)
    252: { roughness: 0.88, metalness: 0.04 }, // matte
    251: { roughness: 0.45, metalness: 0.08 }, // soft
    250: { roughness: 0.68, metalness: 0.06 }, // soft2
  };
  const ACCESSORY_MATERIAL = {
    lightbar: { roughness: 0.20, metalness: 0.15 },
    pushbar: { roughness: 0.50, metalness: 0.40 },
    taxiSign: { roughness: 0.30, metalness: 0.10 },
  };
  // the lens colours of model.bin's light bar (scripts/livery/export_model.py LB_PALETTE cells 8-11): the file is the
  // red L / blue R bar; "red" / "blue" (packgen.js LIGHTBAR_COLORS) paint both lenses that colour
  const LENS_RGB = { red: [255, 26, 15], blue: [31, 82, 255] };
  function lightbarColors(col, colour) {
    const want = LENS_RGB[colour];
    if (!want) return col;
    const out = new Uint8Array(col);
    for (let i = 0; i + 2 < out.length; i += 3) {
      for (const rgb of Object.values(LENS_RGB)) {
        if (out[i] === rgb[0] && out[i + 1] === rgb[1] && out[i + 2] === rgb[2]) {
          out.set(want, i);
          break;
        }
      }
    }
    return out;
  }
  const SRGB_TO_LINEAR = (() => {
    const lut = new Float32Array(256);
    for (let i = 0; i < 256; i++) {
      const c = i / 255;
      lut[i] = c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    }
    return lut;
  })();

  let _nodeZlib = null;
  function getNodeZlib() {
    if (_nodeZlib !== null) return _nodeZlib;
    if (typeof process !== "undefined" && process.versions && (process.versions.node || process.versions.bun)) {
      if (typeof require === "function") {
        _nodeZlib = require("node:zlib");
        return _nodeZlib;
      }
    }
    _nodeZlib = false;
    return false;
  }

  function toUint8Array(input) {
    if (input instanceof Uint8Array) return input;
    if (input instanceof ArrayBuffer) return new Uint8Array(input);
    if (ArrayBuffer.isView(input)) {
      return new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
    }
    throw new TypeError("Expected Uint8Array, ArrayBuffer, or ArrayBufferView");
  }

  function readU32LE(b, o) {
    return (b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)) >>> 0;
  }

  async function runDecompressStream(data) {
    const stream = new DecompressionStream("deflate");
    const writer = stream.writable.getWriter();
    const writePromise = writer.write(data).then(() => writer.close());
    writePromise.catch(() => {}); // a bad stream also fails reader.read(), which reports it; this one would go unhandled
    const reader = stream.readable.getReader();
    const chunks = [];
    let total = 0;
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      chunks.push(value);
      total += value.byteLength;
    }
    await writePromise;
    const out = new Uint8Array(total);
    let off = 0;
    for (let i = 0; i < chunks.length; i++) {
      out.set(chunks[i], off);
      off += chunks[i].byteLength;
    }
    return out;
  }

  async function defaultInflateAsync(compressed) {
    if (typeof globalThis !== "undefined" && globalThis.TeslaLiveryPng && typeof globalThis.TeslaLiveryPng.inflateZlib === "function") {
      return toUint8Array(await globalThis.TeslaLiveryPng.inflateZlib(compressed));
    }
    const nz = getNodeZlib();
    if (nz) {
      return new Uint8Array(nz.inflateSync(compressed));
    }
    if (typeof DecompressionStream !== "undefined") {
      return runDecompressStream(compressed);
    }
    throw Object.assign(new Error("No zlib inflate support available"), { code: "browserTooOld" });
  }

  function defaultInflateSync(compressed) {
    const nz = getNodeZlib();
    if (nz) {
      return new Uint8Array(nz.inflateSync(compressed));
    }
    throw new Error("Synchronous zlib inflate requires Node/Bun or inflateZlibSync");
  }

  function checkHeaderMagic(bytes) {
    if (bytes.length < 5) {
      throw new Error("TLM1 model buffer too short");
    }
    for (let i = 0; i < 4; i++) {
      if (bytes[i] !== MAGIC[i]) {
        const got = String.fromCharCode(bytes[0], bytes[1], bytes[2], bytes[3]);
        throw new Error(`Invalid TLM1 magic "${got}"`);
      }
    }
  }

  function assertAlignedSlice(offset, byteLength, blobLen, label) {
    if (typeof offset !== "number" || !Number.isInteger(offset) || offset < 0 || (offset & 3) !== 0) {
      throw new Error(`Invalid blob offset for ${label}: ${offset}`);
    }
    if (offset + byteLength > blobLen) {
      throw new Error(`Blob out of bounds for ${label}: ${offset} + ${byteLength} > ${blobLen}`);
    }
  }

  function assertVec3(arr, label) {
    if (!Array.isArray(arr) || arr.length !== 3) {
      throw new Error(`Invalid ${label}: expected 3-element array`);
    }
    for (let i = 0; i < 3; i++) {
      if (typeof arr[i] !== "number" || !Number.isFinite(arr[i])) {
        throw new Error(`Invalid ${label}[${i}]: ${arr[i]}`);
      }
    }
  }

  function parseModelPayload(payloadBytes) {
    const payload = toUint8Array(payloadBytes);
    if (payload.length < 4) {
      throw new Error("TLM1 payload shorter than 4-byte jsonLen");
    }
    const jsonLen = readU32LE(payload, 0);
    if (jsonLen === 0 || 4 + jsonLen > payload.length) {
      throw new Error(`Invalid TLM1 jsonLen ${jsonLen} (payload ${payload.length})`);
    }
    const blobStart = (4 + jsonLen + 3) & ~3;
    if (blobStart > payload.length) {
      throw new Error(`Invalid TLM1 blobStart ${blobStart} > payload ${payload.length}`);
    }

    const headerText = new TextDecoder("utf-8").decode(payload.subarray(4, 4 + jsonLen));
    const header = JSON.parse(headerText);
    if (!header || typeof header !== "object" || header.version !== 1) {
      throw new Error(`Unsupported TLM1 version: ${header && header.version}`);
    }
    if (!header.bbox || typeof header.bbox !== "object") {
      throw new Error("TLM1 missing bbox");
    }
    assertVec3(header.bbox.min, "bbox.min");
    assertVec3(header.bbox.max, "bbox.max");
    const bmin = header.bbox.min;
    const bmax = header.bbox.max;
    const span = [bmax[0] - bmin[0], bmax[1] - bmin[1], bmax[2] - bmin[2]];
    for (let i = 0; i < 3; i++) {
      if (span[i] < 0) throw new Error(`TLM1 bbox max < min on axis ${i}`);
    }
    if (!Array.isArray(header.meshes)) {
      throw new Error("TLM1 missing meshes array");
    }

    const blobLen = payload.length - blobStart;
    const dv = new DataView(payload.buffer, payload.byteOffset + blobStart, blobLen);

    const textures = {};
    if (header.textures !== undefined) {
      if (!header.textures || typeof header.textures !== "object" || Array.isArray(header.textures)) {
        throw new Error("TLM1 textures must be an object");
      }
      for (const [key, tex] of Object.entries(header.textures)) {
        if (!tex || typeof tex !== "object") {
          throw new Error(`Invalid texture descriptor "${key}"`);
        }
        const w = tex.width;
        const h = tex.height;
        if (!Number.isInteger(w) || w <= 0 || !Number.isInteger(h) || h <= 0) {
          throw new Error(`Invalid dimensions for texture "${key}": ${w}x${h}`);
        }
        const byteLen = w * h * 4;
        assertAlignedSlice(tex.rgba, byteLen, blobLen, `textures.${key}.rgba`);
        const rgba = new Uint8Array(byteLen);
        rgba.set(payload.subarray(blobStart + tex.rgba, blobStart + tex.rgba + byteLen));
        textures[key] = { width: w, height: h, rgba };
      }
    }

    const meshes = [];
    for (let mi = 0; mi < header.meshes.length; mi++) {
      const m = header.meshes[mi];
      if (!m || typeof m.kind !== "string" || !m.kind) {
        throw new Error(`Mesh[${mi}] missing kind`);
      }
      const vc = m.vertexCount;
      const ic = m.indexCount;
      if (!Number.isInteger(vc) || vc <= 0) {
        throw new Error(`Mesh[${mi}] (${m.kind}) invalid vertexCount: ${vc}`);
      }
      if (!Number.isInteger(ic) || ic <= 0 || ic % 3 !== 0) {
        throw new Error(`Mesh[${mi}] (${m.kind}) invalid indexCount: ${ic}`);
      }

      assertAlignedSlice(m.pos, vc * 6, blobLen, `meshes[${mi}].pos`);
      assertAlignedSlice(m.nrm, vc * 3, blobLen, `meshes[${mi}].nrm`);
      assertAlignedSlice(m.idx, ic * 4, blobLen, `meshes[${mi}].idx`);

      let texKey = null;
      if (m.tex !== undefined && m.tex !== null) {
        if (typeof m.tex !== "string" || !Object.prototype.hasOwnProperty.call(textures, m.tex)) {
          throw new Error(`Mesh[${mi}] (${m.kind}) references missing texture "${m.tex}"`);
        }
        texKey = m.tex;
      }

      const pos = new Float32Array(vc * 3);
      const sx = span[0] / 65535;
      const sy = span[1] / 65535;
      const sz = span[2] / 65535;
      let po = m.pos;
      for (let i = 0; i < vc; i++) {
        const j = i * 3;
        pos[j] = bmin[0] + dv.getUint16(po, true) * sx;
        pos[j + 1] = bmin[1] + dv.getUint16(po + 2, true) * sy;
        pos[j + 2] = bmin[2] + dv.getUint16(po + 4, true) * sz;
        po += 6;
      }

      const nrm = new Float32Array(vc * 3);
      let no = m.nrm;
      for (let i = 0; i < vc; i++) {
        let nx = Math.max(-1, dv.getInt8(no) / 127);
        let ny = Math.max(-1, dv.getInt8(no + 1) / 127);
        let nz = Math.max(-1, dv.getInt8(no + 2) / 127);
        const len = Math.hypot(nx, ny, nz);
        if (len > 1e-6) {
          const inv = 1 / len;
          nx *= inv;
          ny *= inv;
          nz *= inv;
        }
        const j = i * 3;
        nrm[j] = nx;
        nrm[j + 1] = ny;
        nrm[j + 2] = nz;
        no += 3;
      }

      let uv = null;
      if (m.uv !== undefined && m.uv !== null) {
        assertAlignedSlice(m.uv, vc * 4, blobLen, `meshes[${mi}].uv`);
        uv = new Float32Array(vc * 2);
        let uo = m.uv;
        for (let i = 0; i < vc; i++) {
          const j = i * 2;
          uv[j] = dv.getUint16(uo, true) / 65535;
          uv[j + 1] = dv.getUint16(uo + 2, true) / 65535;
          uo += 4;
        }
      }

      let col = null;
      if (m.col !== undefined && m.col !== null) {
        assertAlignedSlice(m.col, vc * 3, blobLen, `meshes[${mi}].col`);
        col = new Uint8Array(vc * 3);
        col.set(payload.subarray(blobStart + m.col, blobStart + m.col + vc * 3));
      }

      const idx = new Uint32Array(ic);
      let io = m.idx;
      for (let i = 0; i < ic; i++) {
        const v = dv.getUint32(io, true);
        if (v >= vc) {
          throw new Error(`Mesh[${mi}] (${m.kind}) index[${i}]=${v} >= vertexCount=${vc}`);
        }
        idx[i] = v;
        io += 4;
      }

      const entry = { kind: m.kind, pos, nrm, uv, idx };
      if (col) entry.col = col;
      if (texKey) entry.tex = texKey;
      meshes.push(entry);
    }

    return {
      version: header.version,
      car: header.car || null,
      vehicle: header.vehicle || null,
      bbox: { min: [bmin[0], bmin[1], bmin[2]], max: [bmax[0], bmax[1], bmax[2]] },
      sources: header.sources && typeof header.sources === "object" ? header.sources : {},
      meshes,
      textures,
    };
  }

  async function decodeModel(bytes, inflateZlib) {
    const raw = toUint8Array(bytes);
    checkHeaderMagic(raw);
    const compressed = raw.subarray(4);
    const payload = typeof inflateZlib === "function"
      ? toUint8Array(await inflateZlib(compressed))
      : await defaultInflateAsync(compressed);
    return parseModelPayload(payload);
  }

  function decodeModelSync(bytes, inflateZlibSync) {
    const raw = toUint8Array(bytes);
    checkHeaderMagic(raw);
    const compressed = raw.subarray(4);
    const payload = typeof inflateZlibSync === "function"
      ? toUint8Array(inflateZlibSync(compressed))
      : defaultInflateSync(compressed);
    return parseModelPayload(payload);
  }

  function makeDataTexture(THREE, rgba, w, h, maxAniso) {
    const view = rgba instanceof Uint8Array
      ? rgba
      : new Uint8Array(rgba.buffer, rgba.byteOffset, rgba.byteLength);
    const tex = new THREE.DataTexture(view, w, h, THREE.RGBAFormat, THREE.UnsignedByteType);
    tex.flipY = false;
    tex.colorSpace = THREE.SRGBColorSpace;
    tex.generateMipmaps = true;
    tex.minFilter = THREE.LinearMipmapLinearFilter;
    tex.magFilter = THREE.LinearFilter;
    tex.wrapS = THREE.ClampToEdgeWrapping;
    tex.wrapT = THREE.ClampToEdgeWrapping;
    if (maxAniso && maxAniso > 1) {
      tex.anisotropy = Math.min(4, maxAniso);
    }
    tex.needsUpdate = true;
    return tex;
  }

  function create(container, THREEArg) {
    const THREE = THREEArg || (typeof globalThis !== "undefined" ? globalThis.TeslaLiveryThree : null);
    if (!THREE) {
      throw new Error("Three.js runtime (TeslaLiveryThree) is not loaded");
    }
    if (!container || typeof container.appendChild !== "function") {
      throw new Error("Invalid container element");
    }

    const doc = container.ownerDocument || document;
    const canvas = doc.createElement("canvas");
    canvas.style.display = "block";
    canvas.style.width = "100%";
    canvas.style.height = "100%";

    const gl = canvas.getContext("webgl2", { alpha: true, antialias: true, powerPreference: "high-performance" });
    if (!gl) {
      throw new Error("WebGL2 is required for 3D preview");
    }

    const renderer = new THREE.WebGLRenderer({ canvas, context: gl, antialias: true, alpha: true });
    const dpr = typeof window !== "undefined" && window.devicePixelRatio ? Math.min(window.devicePixelRatio, 2) : 1;
    renderer.setPixelRatio(dpr);
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.setClearColor(0x000000, 0);

    const maxAniso = renderer.capabilities && typeof renderer.capabilities.getMaxAnisotropy === "function"
      ? renderer.capabilities.getMaxAnisotropy()
      : 1;

    const scene = new THREE.Scene();
    const hasIBL = typeof THREE.PMREMGenerator === "function" && typeof THREE.RoomEnvironment === "function";
    let envRT = null;
    // The PMREM environment map is a render target: a lost WebGL context leaves it black, so it is rebuilt on restore.
    function buildEnvironment() {
      const pmrem = new THREE.PMREMGenerator(renderer);
      const roomEnv = new THREE.RoomEnvironment();
      if (envRT) envRT.dispose();
      envRT = pmrem.fromScene(roomEnv, 0.04);
      scene.environment = envRT.texture;
      roomEnv.dispose();
      pmrem.dispose();
    }
    if (hasIBL) {
      buildEnvironment();
      scene.add(new THREE.HemisphereLight(0xffffff, 0x48505a, 0.95));
      const sun = new THREE.DirectionalLight(0xffffff, 1.25);
      sun.position.set(3, 5, 4);
      scene.add(sun);
      const fill = new THREE.DirectionalLight(0xdce6f2, 0.75);
      fill.position.set(-2.5, 4, -4);
      scene.add(fill);
    } else {
      scene.add(new THREE.HemisphereLight(0xffffff, 0x404850, 1.6));
      const sun = new THREE.DirectionalLight(0xffffff, 1.8);
      sun.position.set(3, 5, 4);
      scene.add(sun);
      const fill = new THREE.DirectionalLight(0xdce6f2, 1.1);
      fill.position.set(-2.5, 4, -4);
      scene.add(fill);
    }

    const w0 = Math.max(1, container.clientWidth || 640);
    const h0 = Math.max(1, container.clientHeight || 420);
    const camera = new THREE.PerspectiveCamera(30, w0 / h0, 0.1, 100);
    renderer.setSize(w0, h0, false);

    const controls = new THREE.OrbitControls(camera, canvas);
    controls.enableDamping = false;
    controls.enablePan = false;

    const modelGroup = new THREE.Group();
    scene.add(modelGroup);

    const finishTable = hasIBL ? FINISH_MATERIAL_IBL : FINISH_MATERIAL;
    const initSpec = finishTable[252];
    const paintMaterialOpts = {
      color: NEUTRAL_PAINT_COLOR,
      roughness: initSpec.roughness,
      metalness: initSpec.metalness,
      transparent: false,
    };
    if (initSpec.envMapIntensity !== undefined) {
      paintMaterialOpts.envMapIntensity = initSpec.envMapIntensity;
    }
    const paintMaterial = new THREE.MeshStandardMaterial(paintMaterialOpts);
    const glassMaterial = new THREE.MeshStandardMaterial({
      color: 0x0b0f14,
      roughness: 0.05,
      metalness: 0.3,
      transparent: true,
      opacity: 0.85,
      depthWrite: false,
    });

    let disposed = false;
    let skinTexture = null;
    let modelTextures = [];
    let modelMaterials = [];
    let modelGeometries = [];
    const partMeshes = new Map();
    const partVisibility = { lightbar: false, taxiSign: false, pushbar: false };
    let lightbarColour = "redblue";
    let lightbarSrc = null; // the lightbar mesh's sRGB vertex colours as decoded

    function applyLightbarColour() {
      const mesh = partMeshes.get("lightbar");
      if (!mesh || !lightbarSrc) return;
      const col = lightbarColors(lightbarSrc, lightbarColour);
      const attr = mesh.geometry.getAttribute("color");
      for (let i = 0; i < col.length; i++) attr.array[i] = SRGB_TO_LINEAR[col[i]];
      attr.needsUpdate = true;
    }

    function render() {
      if (disposed) return;
      renderer.render(scene, camera);
    }

    function onControlsChange() {
      render();
    }
    controls.addEventListener("change", onControlsChange);

    // three re-uploads geometry and textures by itself after a context restore (its own listener runs first);
    // nothing redraws until the next change, and the environment map has to be rebuilt.
    function onContextRestored() {
      if (disposed) return;
      if (hasIBL) buildEnvironment();
      render();
    }
    canvas.addEventListener("webglcontextrestored", onContextRestored);

    function syncSize() {
      if (disposed) return;
      const w = container.clientWidth;
      const h = container.clientHeight;
      if (w > 0 && h > 0) {
        camera.aspect = w / h;
        camera.updateProjectionMatrix();
        renderer.setSize(w, h, false);
        render();
      }
    }

    let resizeObserver = null;
    let usingWindowResize = false;
    if (typeof ResizeObserver === "function") {
      resizeObserver = new ResizeObserver(syncSize);
      resizeObserver.observe(container);
    } else if (typeof window !== "undefined" && typeof window.addEventListener === "function") {
      usingWindowResize = true;
      window.addEventListener("resize", syncSize);
    }

    function disposeSkinTexture() {
      if (skinTexture) {
        paintMaterial.map = null;
        skinTexture.dispose();
        skinTexture = null;
      }
      paintMaterial.color.setHex(NEUTRAL_PAINT_COLOR);
      paintMaterial.needsUpdate = true;
    }

    function clearModel() {
      disposeSkinTexture();
      partMeshes.clear();
      while (modelGroup.children.length > 0) {
        modelGroup.remove(modelGroup.children[0]);
      }
      for (const g of modelGeometries) g.dispose();
      for (const m of modelMaterials) m.dispose();
      for (const t of modelTextures) t.dispose();
      modelGeometries = [];
      modelMaterials = [];
      modelTextures = [];
    }

    function buildGeometry(m) {
      const geo = new THREE.BufferGeometry();
      geo.setAttribute("position", new THREE.BufferAttribute(m.pos, 3));
      geo.setAttribute("normal", new THREE.BufferAttribute(m.nrm, 3));
      if (m.uv) {
        geo.setAttribute("uv", new THREE.BufferAttribute(m.uv, 2));
      }
      if (m.col) {
        const vc = m.col.length;
        const colors = new Float32Array(vc);
        for (let i = 0; i < vc; i++) {
          colors[i] = SRGB_TO_LINEAR[m.col[i]];
        }
        geo.setAttribute("color", new THREE.BufferAttribute(colors, 3));
      }
      geo.setIndex(new THREE.BufferAttribute(m.idx, 1));
      geo.computeBoundingSphere();
      return geo;
    }

    function applyPartVisibility() {
      for (const kind of ACCESSORY_KINDS) {
        const mesh = partMeshes.get(kind);
        if (mesh) mesh.visible = Boolean(partVisibility[kind]);
      }
    }

    function setModel(model) {
      if (disposed) return;
      clearModel();
      if (!model) {
        render();
        return;
      }

      const staticTextures = {};
      if (model.textures && typeof model.textures === "object") {
        for (const [key, texDesc] of Object.entries(model.textures)) {
          if (texDesc && texDesc.rgba && texDesc.width > 0 && texDesc.height > 0) {
            const tex = makeDataTexture(THREE, texDesc.rgba, texDesc.width, texDesc.height, maxAniso);
            staticTextures[key] = tex;
            modelTextures.push(tex);
          }
        }
      }

      const staticTexMaterials = {};
      for (const m of model.meshes || []) {
        const geo = buildGeometry(m);
        modelGeometries.push(geo);

        let mat;
        if (m.kind === "glass") {
          mat = glassMaterial;
        } else if (m.tex && staticTextures[m.tex]) {
          if (!staticTexMaterials[m.tex]) {
            const roughness = m.tex === "armor" ? 0.55 : 0.8;
            const metalness = m.tex === "armor" ? 0.35 : 0.05;
            const sm = new THREE.MeshStandardMaterial({
              map: staticTextures[m.tex],
              roughness,
              metalness,
              transparent: false,
            });
            staticTexMaterials[m.tex] = sm;
            modelMaterials.push(sm);
          }
          mat = staticTexMaterials[m.tex];
        } else if (m.col) {
          const spec = ACCESSORY_MATERIAL[m.kind] || { roughness: 0.35, metalness: 0.2 };
          mat = new THREE.MeshStandardMaterial({
            vertexColors: true,
            roughness: spec.roughness,
            metalness: spec.metalness,
            transparent: false,
          });
          modelMaterials.push(mat);
        } else if ((m.kind === "wheel" || m.kind === "wheelRear") && staticTextures[m.kind]) {
          if (!staticTexMaterials[m.kind]) {
            const wm = new THREE.MeshStandardMaterial({
              map: staticTextures[m.kind],
              roughness: 0.8,
              metalness: 0.05,
              transparent: false,
            });
            staticTexMaterials[m.kind] = wm;
            modelMaterials.push(wm);
          }
          mat = staticTexMaterials[m.kind];
        } else {
          mat = paintMaterial;
        }

        const mesh = new THREE.Mesh(geo, mat);
        mesh.name = m.kind;
        if (m.kind === "glass") {
          mesh.renderOrder = 10;
        }
        if (ACCESSORY_KINDS.includes(m.kind)) {
          mesh.visible = Boolean(partVisibility[m.kind]);
          partMeshes.set(m.kind, mesh);
        }
        if (m.kind === "lightbar") {
          lightbarSrc = m.col || null;
          applyLightbarColour();
        }
        modelGroup.add(mesh);
      }

      const box =
        model.bbox && Array.isArray(model.bbox.min) && Array.isArray(model.bbox.max)
          ? new THREE.Box3(new THREE.Vector3(...model.bbox.min), new THREE.Vector3(...model.bbox.max))
          : new THREE.Box3().setFromObject(modelGroup);
      const ctr = box.getCenter(new THREE.Vector3());
      let size = box.getSize(new THREE.Vector3()).length();
      const dir = new THREE.Vector3(DEFAULT_VIEW_DIR[0], DEFAULT_VIEW_DIR[1], DEFAULT_VIEW_DIR[2]).normalize();
      let dist;
      if (!Number.isFinite(size) || size <= 0.01) {
        size = 4;
        dist = size * 1.35;
      } else {
        // size * 1.35 frames most cars at 92-96 % of the frame width; long or low bodies (the 13 m trailer, Roadster Rocket)
        // overflow it, so pull back until every body/glass/wheel vertex sits inside 97 % of the frame
        const right = new THREE.Vector3().crossVectors(dir, camera.up).normalize();
        const up = new THREE.Vector3().crossVectors(right, dir).normalize();
        const tanV = Math.tan((camera.fov * Math.PI) / 360) * 0.97;
        const tanH = tanV * camera.aspect;
        dist = size * 1.35;
        for (const m of model.meshes || []) {
          if (ACCESSORY_KINDS.includes(m.kind)) continue;
          const pos = m.pos;
          for (let i = 0; i < pos.length; i += 3) {
            const x = pos[i] - ctr.x;
            const y = pos[i + 1] - ctr.y;
            const z = pos[i + 2] - ctr.z;
            const toward = x * dir.x + y * dir.y + z * dir.z;
            const across = Math.abs(x * right.x + y * right.y + z * right.z) / tanH;
            const along = Math.abs(x * up.x + y * up.y + z * up.z) / tanV;
            dist = Math.max(dist, toward + Math.max(across, along));
          }
        }
      }

      controls.target.copy(ctr);
      camera.position.copy(ctr).add(dir.multiplyScalar(dist));
      camera.near = Math.max(0.05, size * 0.01);
      camera.far = Math.max(100, size * 20);
      camera.updateProjectionMatrix();
      controls.minDistance = size * 0.35;
      controls.maxDistance = size * 4.5;
      controls.update();
      controls.saveState();
      render();
    }

    function adjustView(action) {
      const step = Math.PI / 12;
      switch (action) {
        case "left": controls.rotateLeft(step); break;
        case "right": controls.rotateLeft(-step); break;
        case "up": controls.rotateUp(step); break;
        case "down": controls.rotateUp(-step); break;
        case "in": controls.dollyIn(0.8); break;
        case "out": controls.dollyOut(0.8); break;
        case "reset": controls.reset(); break;
      }
    }

    function setSkin(rgba, w, h) {
      if (disposed || !rgba) return;
      if (!(w > 0 && h > 0)) throw new Error(`Invalid skin dimensions: ${w}x${h}`);
      const view = rgba instanceof Uint8Array
        ? rgba
        : new Uint8Array(rgba.buffer, rgba.byteOffset, rgba.byteLength);
      if (view.byteLength < w * h * 4) {
        throw new Error(`Skin buffer too small: ${view.byteLength} < ${w * h * 4}`);
      }

      if (skinTexture && skinTexture.image && skinTexture.image.width === w && skinTexture.image.height === h) {
        skinTexture.image.data = view;
        skinTexture.needsUpdate = true;
      } else {
        if (skinTexture) skinTexture.dispose();
        skinTexture = makeDataTexture(THREE, view, w, h, maxAniso);
        paintMaterial.map = skinTexture;
      }
      paintMaterial.color.setHex(0xffffff);
      paintMaterial.needsUpdate = true;
      render();
    }

    function setFinish(alpha) {
      if (disposed) return;
      const spec = finishTable[alpha] || finishTable[252];
      paintMaterial.roughness = spec.roughness;
      paintMaterial.metalness = spec.metalness;
      if (spec.envMapIntensity !== undefined) {
        paintMaterial.envMapIntensity = spec.envMapIntensity;
      }
      render();
    }

    function setParts(parts) {
      if (disposed) return;
      if (parts && typeof parts === "object") {
        for (const kind of ACCESSORY_KINDS) {
          if (Object.prototype.hasOwnProperty.call(parts, kind)) {
            partVisibility[kind] = Boolean(parts[kind]);
            if (kind === "lightbar" && parts.lightbar) {
              lightbarColour = typeof parts.lightbar === "string" ? parts.lightbar : "redblue";
              applyLightbarColour();
            }
          }
        }
      }
      applyPartVisibility();
      render();
    }

    function dispose() {
      if (disposed) return;
      disposed = true;
      if (resizeObserver) {
        resizeObserver.disconnect();
        resizeObserver = null;
      }
      if (usingWindowResize && typeof window !== "undefined") {
        window.removeEventListener("resize", syncSize);
      }
      controls.removeEventListener("change", onControlsChange);
      canvas.removeEventListener("webglcontextrestored", onContextRestored);
      controls.dispose();
      clearModel();
      paintMaterial.dispose();
      glassMaterial.dispose();
      if (envRT) {
        scene.environment = null;
        envRT.dispose();
        envRT = null;
      }
      renderer.dispose();
      if (canvas.parentNode) {
        canvas.parentNode.removeChild(canvas);
      }
    }

    container.appendChild(canvas); // last, so a failure above leaves no orphan canvas behind
    render();

    return {
      setModel,
      setSkin,
      setFinish,
      setParts,
      adjustView,
      dispose,
    };
  }

  return {
    decodeModel,
    decodeModelSync,
    create,
    lightbarColors,
    LENS_RGB,
  };
});
