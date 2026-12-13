"use strict";

const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const root = path.resolve(__dirname, "..", "..");
const liveryDir = path.join(root, "scripts", "livery");
const html = fs.readFileSync(path.join(liveryDir, "index.html"), "utf8");
const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]);
const inlineScript = scripts[scripts.length - 1];

// Parse static element IDs and initial disabled flags from index.html so missing/renamed IDs fail loudly; a <select>
// with static options starts on its first one, as in a browser.
const inHtml = new Map(
  [...html.matchAll(/<(\w+)\b([^>]*?)\bid="([^"]+)"([^>]*)>/g)].map((m) => {
    const opts = m[1] === "select" ? html.slice(m.index, html.indexOf("</select>", m.index)) : "";
    const first = opts.match(/<option\b[^>]*\bvalue="([^"]*)"/);
    const attrs = m[2] + m[4];
    return [m[3], {
      tag: m[1], disabled: /\sdisabled\b/.test(attrs), hidden: /\shidden(?:\s|$)/.test(attrs),
      radio: attrs.match(/type="radio" name="([^"]+)"/)?.[1],
      value: first ? first[1] : attrs.match(/\svalue="([^"]*)"/)?.[1] || "",
    }];
  })
);

const pngLib = require(path.join(liveryDir, "png.js"));
const coreLib = require(path.join(liveryDir, "core.js"));
const zipLib = require(path.join(liveryDir, "zip.js"));
const packgen = require(path.join(liveryDir, "packgen.js"));

function packDir(car) {
  return path.join(root, "temp", "livery-packs", car);
}

function metaOf(car) {
  return JSON.parse(fs.readFileSync(path.join(packDir(car), "meta.json"), "utf8"));
}

function loadRawPack(car, opts) {
  const withTemplates = Boolean(opts && opts.withTemplates);
  const meta = metaOf(car);
  const b64 = (f) => fs.readFileSync(path.join(packDir(car), f)).toString("base64");
  const templatesB64 = {};
  if (withTemplates && meta.files && meta.files.templates) {
    for (const [vk, fn] of Object.entries(meta.files.templates)) {
      const fp = path.join(packDir(car), fn);
      if (fs.existsSync(fp)) {
        templatesB64[vk] = fs.readFileSync(fp).toString("base64");
      }
    }
  }
  return {
    meta,
    basePngB64: b64(meta.files.base),
    maskPngB64: b64(meta.files.paintMask),
    shadePngB64: b64(meta.files.shade),
    lutB64: b64(meta.files.lut),
    templatesB64,
  };
}

function pngFile(w, h, fill, name, delayMs) {
  const rgba = new Uint8Array(w * h * 4);
  if (fill instanceof Uint8Array) {
    rgba.set(fill.subarray(0, rgba.length));
  } else if (Array.isArray(fill) && fill.length === 4) {
    for (let i = 0; i < rgba.length; i += 4) {
      rgba[i] = fill[0];
      rgba[i + 1] = fill[1];
      rgba[i + 2] = fill[2];
      rgba[i + 3] = fill[3];
    }
  }
  const bytes = packgen.encodeDeterministicPng(w, h, rgba);
  return {
    name: name || `${w}x${h}.png`,
    async arrayBuffer() {
      if (delayMs > 0) {
        await new Promise((r) => setTimeout(r, delayMs));
      }
      return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
    },
    slice(start, end) {
      return { arrayBuffer: async () => bytes.slice(start, end).buffer };
    },
  };
}

function zipFile(bytes, name, delayMs) {
  const u8 = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes);
  return {
    name: name || "pack.zip",
    async arrayBuffer() {
      if (delayMs > 0) {
        await new Promise((r) => setTimeout(r, delayMs));
      }
      return u8.buffer.slice(u8.byteOffset, u8.byteOffset + u8.byteLength);
    },
    slice(start, end) {
      return { arrayBuffer: async () => u8.slice(start, end).buffer };
    },
  };
}

function collectNodes(el, acc = []) {
  if (!el) return acc;
  acc.push(el);
  for (const c of el.children || []) collectNodes(c, acc);
  return acc;
}

async function bootPage(opts = {}) {
  const i18n = require(path.join(liveryDir, "i18n.js"));
  if (typeof i18n.setLang === "function") i18n.setLang(opts.lang || "en");

  const made = [];
  const byId = new Map();
  const docListeners = new Map();
  const downloads = [];
  const clipboardTexts = [];
  const blobStore = new Map();
  let blobSeq = 0;

  class FakeBlob {
    constructor(parts, blobOpts) {
      const chunks = (parts || []).map((p) => (p instanceof Uint8Array ? p : new Uint8Array(p)));
      const total = chunks.reduce((s, c) => s + c.length, 0);
      const out = new Uint8Array(total);
      let off = 0;
      for (const c of chunks) {
        out.set(c, off);
        off += c.length;
      }
      this.bytes = out;
      this.type = (blobOpts && blobOpts.type) || "";
    }
  }

  function makeElement(tag) {
    let _innerHTML = "";
    let _className = "";
    const listenerLists = new Map();
    const attrs = new Map();
    const classSet = new Set();
    const syncClass = () => {
      _className = Array.from(classSet).join(" ");
    };
    const el = {
      tagName: String(tag || "div").toUpperCase(),
      id: "",
      value: "",
      checked: false,
      disabled: false,
      readOnly: false,
      files: [],
      parentNode: null,
      textContent: "",
      src: "",
      href: "",
      download: "",
      style: { setProperty(k, v) { this[k] = v; } },
      focus() { fakeDoc.activeElement = el; },
      showModal() {
        el.returnValue = opts.onDialog?.(el) || "cancel";
        el.onclose();
      },
      dataset: {},
      children: [],
      options: [],
      listeners: {},
      classList: {
        add(...names) {
          for (const n of names) if (n) classSet.add(n);
          syncClass();
        },
        remove(...names) {
          for (const n of names) classSet.delete(n);
          syncClass();
        },
        toggle(n, force) {
          const on = force !== undefined ? Boolean(force) : !classSet.has(n);
          if (on) classSet.add(n);
          else classSet.delete(n);
          syncClass();
          return on;
        },
        contains(n) {
          return classSet.has(n);
        },
      },
      get className() {
        return _className;
      },
      set className(val) {
        classSet.clear();
        for (const part of String(val || "").split(/\s+/)) {
          if (part) classSet.add(part);
        }
        syncClass();
      },
      appendChild(child) {
        el.children.push(child);
        if (child && typeof child === "object") child.parentNode = el;
        if (el.tagName === "SELECT") el.options.push(child);
        if (el.tagName === "HEAD" && child.tagName === "SCRIPT" && typeof opts.onScriptAppended === "function") {
          opts.onScriptAppended(child, sandbox);
        }
        return child;
      },
      addEventListener(ev, fn) {
        if (!listenerLists.has(ev)) listenerLists.set(ev, []);
        listenerLists.get(ev).push(fn);
        el.listeners[ev] = (...args) => {
          let last;
          for (const h of listenerLists.get(ev) || []) {
            last = h.apply(el, args);
          }
          return last;
        };
      },
      setAttribute(k, v) {
        attrs.set(k, String(v));
      },
      getAttribute(k) {
        return attrs.has(k) ? attrs.get(k) : null;
      },
      removeAttribute(k) {
        attrs.delete(k);
      },
      remove() {
        el.removed = true;
        if (el.parentNode && Array.isArray(el.parentNode.children)) {
          const i = el.parentNode.children.indexOf(el);
          if (i >= 0) el.parentNode.children.splice(i, 1);
          el.parentNode = null;
        }
      },
      contains(target) {
        if (target === el) return true;
        return el.children.some((c) => typeof c.contains === "function" && c.contains(target));
      },
      click() {
        if (el.tagName === "A" && el.download && el.href && blobStore.has(el.href)) {
          const b = blobStore.get(el.href);
          downloads.push({ filename: el.download, bytes: b.bytes, type: b.type });
        }
        if (el.listeners.click) return el.listeners.click({ preventDefault() {}, target: el });
      },
      getContext() {
        return {
          clearRect() {},
          createImageData: (w, h) => ({ data: new Uint8ClampedArray(w * h * 4) }),
          putImageData() {},
        };
      },
      get innerHTML() {
        return _innerHTML;
      },
      set innerHTML(val) {
        _innerHTML = String(val);
        if (val === "") {
          el.children = [];
          el.options = [];
        } else {
          el.assignedNonEmptyHtml = _innerHTML;
        }
      },
    };
    made.push(el);
    return el;
  }

  const get = (id) => {
    const h = inHtml.get(id);
    if (!h) return made.find((e) => e.id === id) || null;
    if (!byId.has(id)) {
      byId.set(id, Object.assign(makeElement(h.tag), { id, disabled: h.disabled, hidden: h.hidden, value: h.value }));
    }
    return byId.get(id);
  };

  const fakeDoc = {
    getElementById: get,
    createElement: makeElement,
    head: makeElement("head"),
    body: makeElement("body"),
    addEventListener(ev, fn) {
      if (!docListeners.has(ev)) docListeners.set(ev, []);
      docListeners.get(ev).push(fn);
    },
    querySelectorAll() {
      return [];
    },
  };

  const storageMap = new Map();
  if (opts.initialStorage) {
    for (const [k, v] of Object.entries(opts.initialStorage)) {
      storageMap.set(k, String(v));
    }
  }
  const fakeLocalStorage = {
    getItem: (k) => (storageMap.has(k) ? storageMap.get(k) : null),
    setItem: (k, v) => { storageMap.set(k, String(v)); },
    removeItem: (k) => { storageMap.delete(k); },
  };

  let embedded = {};
  if (Array.isArray(opts.embedded)) {
    for (const car of opts.embedded) {
      embedded[car] = loadRawPack(car, { withTemplates: opts.withTemplates });
    }
  } else if (opts.embedded && typeof opts.embedded === "object") {
    embedded = opts.embedded;
  }

  const sandbox = {
    window: null,
    crypto,
    confirm: opts.confirm || (() => true),
    document: fakeDoc,
    localStorage: fakeLocalStorage,
    navigator: {
      clipboard: {
        async writeText(text) {
          clipboardTexts.push(String(text));
        },
      },
    },
    TeslaLiveryPng: pngLib,
    TeslaLiveryCore: opts.coreLib || { parseLut: coreLib.parseLut, bakeLivery: coreLib.bakeLivery },
    TeslaLiveryZip: zipLib,
    TeslaLiveryPackGen: packgen,
    TeslaLiveryI18n: i18n,
    TESLA_LIVERY_PACK_INDEX: opts.indexList || [],
    TESLA_LIVERY_EMBEDDED_PACKS: embedded,
    atob: (s) => Buffer.from(s, "base64").toString("binary"),
    btoa: (s) => Buffer.from(s, "binary").toString("base64"),
    URL: {
      createObjectURL: (blob) => {
        const url = `blob:${++blobSeq}`;
        if (blob && blob.bytes) blobStore.set(url, blob);
        return url;
      },
      revokeObjectURL(url) {
        blobStore.delete(url);
      },
    },
    Blob: FakeBlob,
    performance: { now: () => 0 },
    setTimeout,
    clearTimeout,
    DecompressionStream: opts.DecompressionStream !== undefined
      ? opts.DecompressionStream
      : (typeof DecompressionStream !== "undefined" ? DecompressionStream : undefined),
    TextEncoder,
    TextDecoder,
    RegExp,
    console,
    Uint8Array, Uint16Array, Uint32Array, Uint8ClampedArray, Float64Array,
    Map, Set, Array, Object, String, Number, Boolean, Error, Promise, Math, JSON,
    ...(opts.sandboxExtras || {}),
  };
  sandbox.window = sandbox;
  sandbox.globalThis = sandbox;

  // Syntax check before running
  new Function(inlineScript);
  vm.runInNewContext(inlineScript, sandbox);

  const deadline = Date.now() + (opts.initTimeoutMs || 3000);
  while (Date.now() < deadline) {
    if (sandbox.__teslaLivery && sandbox.__teslaLivery.isReady()) break;
    if ((opts.indexList || []).length === 0 && Object.keys(embedded).length === 0) break;
    await new Promise((r) => setTimeout(r, 15));
  }

  const fire = (id, ev, value) => {
    const el = get(id);
    if (!el) throw new Error(`Missing element #${id}`);
    if (value !== undefined) el.value = value;
    if (el.listeners[ev]) return el.listeners[ev]({ preventDefault() {}, target: el });
  };
  const tick = (boxOrId, on) => {
    const el = typeof boxOrId === "string" ? get(boxOrId) : boxOrId;
    const group = inHtml.get(el.id)?.radio;
    if (on && group) {
      for (const [id, attr] of inHtml) if (attr.radio === group) get(id).checked = false;
    }
    el.checked = Boolean(on);
    if (el.listeners.change) el.listeners.change({ target: el });
  };
  const dropSlot = (view, file) =>
    get(`slot-${view}`).listeners.drop({ preventDefault() {}, dataTransfer: { files: [file] } });
  const dropMulti = (files) =>
    get("multi-drop-zone").listeners.drop({ preventDefault() {}, dataTransfer: { files } });
  const dropZip = (file) =>
    get("zip-drop-zone").listeners.drop({ preventDefault() {}, dataTransfer: { files: [file] } });

  return {
    api: sandbox.__teslaLivery,
    get,
    byId,
    sandbox,
    i18n,
    localStorage: fakeLocalStorage,
    storageMap,
    clipboardTexts,
    downloads,
    fire,
    tick,
    dropSlot,
    dropMulti,
    dropZip,
  };
}

module.exports = {
  root,
  liveryDir,
  html,
  inlineScript,
  inHtml,
  pngLib,
  coreLib,
  zipLib,
  packgen,
  packDir,
  metaOf,
  loadRawPack,
  pngFile,
  zipFile,
  collectNodes,
  bootPage,
};
