// Zero-dependency livery mod pack generator + deterministic pure-JS PNG encoder (UMD for Bun/Node and Browser).
// Ensures CLI (bake.js) and Browser (index.html) produce byte-identical mod pack files including PNGs.
(function (root, factory) {
  if (typeof module === "object" && module.exports) {
    module.exports = factory();
  } else {
    root.TeslaLiveryPackGen = factory();
  }
})(typeof globalThis !== "undefined" ? globalThis : this, function () {
  "use strict";

  // Cars that have `template vehicle MinidoracatTesla_Lightbar_<Car>` in the main MOD
  // (MOD/.../media/scripts/vehicles/MinidoracatTesla_Lightbar.txt); scripts/harness/test_livery.lua keeps the two alike.
  const LIGHTBAR_CARS = ["cybertruck", "model_3", "model_y", "model_yl", "model_s", "model_x", "cybercab", "semi"];
  // ... `MinidoracatTesla_PushBar_<Car>` (MinidoracatTesla_PushBar.txt) and `MinidoracatTesla_TaxiSign_<Car>`
  // (MinidoracatTesla_TaxiSign.txt), the same harness check. The taxi sign sits on the light bar's mount: one or the other.
  const PUSHBAR_CARS = ["cybertruck", "model_3", "model_y", "model_x"];
  const TAXISIGN_CARS = ["model_3"];
  // The light bar's lens colours: each a template per LIGHTBAR_CARS car (MinidoracatTesla_Lightbar.txt and
  // MinidoracatTesla_LightbarColors.txt) and vanilla's lightbar block colours for the flashing world lights.
  // An entry's lightbar is false or one of these keys (true reads as "redblue").
  const LIGHTBAR_COLORS = {
    redblue: { template: "MinidoracatTesla_Lightbar", leftCol: "1;0;0", rightCol: "0;0;1" },
    red: { template: "MinidoracatTesla_LightbarRed", leftCol: "1;0;0", rightCol: "1;0;0" },
    blue: { template: "MinidoracatTesla_LightbarBlue", leftCol: "0;0;1", rightCol: "0;0;1" },
  };
  // The main MOD's parts a pack may add (the lines above); any other `template = <T>/part/<P>,` is the pack's own part
  // (architecture.md 13): P starts with TeslaLivery (never a main MOD part id), T with the pack's mod id and _.
  const SHARED_PART_IDS = ["lightbar", "TeslaPushBar", "TeslaTaxiSign"];
  const OWN_PART_RE = /^([A-Za-z0-9_]+)\/part\/(TeslaLivery[A-Za-z0-9_]+)$/;

  const CAR_INFO = {
    model_y: {
      car: "model_y",
      pascal: "ModelY",
      base: "MinidoracatTesla_ModelY",
      displayName: "Tesla Model Y (Performance)",
      nonCommercial: true,
      credit:
        '"2026 Tesla Model Y Performance" by BloxBloger (https://sketchfab.com/3d-models/2026-tesla-model-y-performance-8a0bc252f9da4015a02a7bd99efd4847) — CC BY-NC 4.0 (http://creativecommons.org/licenses/by-nc/4.0/)',
    },
    model_yl: {
      car: "model_yl",
      pascal: "ModelYL",
      base: "MinidoracatTesla_ModelYL",
      displayName: "Tesla Model Y L",
      nonCommercial: true,
      credit:
        '"2025 Tesla Model Y" by BloxBloger (https://sketchfab.com/3d-models/2025-tesla-model-y-619601e7800d418da5922c4fa7833f74) — CC BY-NC 4.0 (http://creativecommons.org/licenses/by-nc/4.0/)',
    },
    model_3: {
      car: "model_3",
      pascal: "Model3",
      base: "MinidoracatTesla_Model3",
      displayName: "Tesla Model 3 (Performance)",
      nonCommercial: false,
      credit:
        '"2024 Tesla Model 3" by RBLXSupercars (https://sketchfab.com/3d-models/2024-tesla-model-3-fd22be415215453693d67e33aa7812d0), re-posted by brandonleong28 — CC BY 4.0 (http://creativecommons.org/licenses/by/4.0/)',
    },
    model_s: {
      car: "model_s",
      pascal: "ModelS",
      base: "MinidoracatTesla_ModelS",
      displayName: "Tesla Model S (Plaid)",
      nonCommercial: false,
      credit:
        '"Tesla Model S Plaid" by ValentunW (Lals) (https://sketchfab.com/3d-models/tesla-model-s-plaid-9de8855fae324e6cbbb83c9b5288c961) — CC BY 4.0 (http://creativecommons.org/licenses/by/4.0/)',
    },
    model_x: {
      car: "model_x",
      pascal: "ModelX",
      base: "MinidoracatTesla_ModelX",
      displayName: "Tesla Model X (Plaid)",
      nonCommercial: false,
      credit:
        '"Tesla Model X" by Abdul.Hannan (https://sketchfab.com/3d-models/tesla-model-x-6a5469a1b776431cb1e1e17a72a2c4f5) — CC BY 4.0 (http://creativecommons.org/licenses/by/4.0/)',
    },
    cybertruck: {
      car: "cybertruck",
      pascal: "Cybertruck",
      base: "MinidoracatTesla_Cybertruck",
      displayName: "Tesla Cybertruck (Cyberbeast)",
      nonCommercial: false,
      credit:
        '"Tesla CyberTruck" by adamsochi2010 (Mr3DDD) (https://sketchfab.com/3d-models/tesla-cybertruck-e95c44b87b57467098c82ba9f316f36d) — CC BY 4.0 (http://creativecommons.org/licenses/by/4.0/)',
    },
    roadster: {
      car: "roadster",
      pascal: "Roadster",
      base: "MinidoracatTesla_Roadster",
      displayName: "Tesla Roadster (2.5 Sport)",
      nonCommercial: false,
      credit:
        '"2008 Tesla Roadster" by the 86 guy (https://sketchfab.com/3d-models/2008-tesla-roadster-317dabbe5e824948a92091f7bd39c2de) — CC BY 4.0 (http://creativecommons.org/licenses/by/4.0/)',
    },
    roadster2: {
      car: "roadster2",
      pascal: "Roadster2",
      base: "MinidoracatTesla_Roadster2",
      displayName: "Tesla Roadster Rocket",
      nonCommercial: false,
      credit: null,
    },
    cybercab: {
      car: "cybercab",
      pascal: "Cybercab",
      base: "MinidoracatTesla_Cybercab",
      displayName: "Tesla Cybercab",
      nonCommercial: false,
      credit: null,
    },
    semi: {
      car: "semi",
      pascal: "Semi",
      base: "MinidoracatTesla_Semi",
      displayName: "Tesla Semi (Long Range)",
      nonCommercial: false,
      credit: null,
    },
    semi_trailer: {
      car: "semi_trailer",
      pascal: "SemiTrailer",
      base: "MinidoracatTesla_SemiTrailer",
      displayName: "Tesla Semi 53ft Trailer",
      nonCommercial: false,
      credit: null,
    },
    semi_trailer_pup: {
      car: "semi_trailer_pup",
      pascal: "SemiTrailerPup",
      base: "MinidoracatTesla_SemiTrailerPup",
      displayName: "Tesla Semi 28ft Trailer",
      nonCommercial: false,
      credit: null,
    },
    semi_trailer_container: {
      car: "semi_trailer_container",
      pascal: "SemiTrailerContainer",
      base: "MinidoracatTesla_SemiTrailerContainer",
      displayName: "Tesla Semi 40ft Container Trailer",
      nonCommercial: false,
      credit: null,
    },
  };

  const ALIAS_TO_CAR = {};
  for (const [k, info] of Object.entries(CAR_INFO)) {
    ALIAS_TO_CAR[k.toLowerCase()] = k;
    ALIAS_TO_CAR[info.pascal.toLowerCase()] = k;
    ALIAS_TO_CAR[info.base.toLowerCase()] = k;
    ALIAS_TO_CAR[("Base." + info.base).toLowerCase()] = k;
  }

  function resolveFromMeta(meta) {
    if (!meta || typeof meta !== "object") return null;
    const sm = meta.scriptName ? String(meta.scriptName).match(/^(?:Base\.)?MinidoracatTesla_([A-Za-z0-9_]+)$/) : null;
    if (meta.car) {
      const key = ALIAS_TO_CAR[String(meta.car).trim().toLowerCase()];
      const byScript = sm ? ALIAS_TO_CAR[sm[1].toLowerCase()] : null;
      if (key && byScript && key !== byScript) {
        throw new Error(`Pack meta.json names two cars: car "${meta.car}" and scriptName "${meta.scriptName}"`);
      }
      if (key) return CAR_INFO[key];
    }
    if (meta.scriptName) {
      const m = String(meta.scriptName).match(/^(?:Base\.)?MinidoracatTesla_([A-Za-z0-9_]+)$/);
      if (m) {
        const pascal = m[1];
        const aliasKey = ALIAS_TO_CAR[pascal.toLowerCase()];
        if (aliasKey) return CAR_INFO[aliasKey];
        const normCar = String(meta.car || pascal).trim().toLowerCase();
        return {
          car: normCar,
          pascal,
          base: "MinidoracatTesla_" + pascal,
          displayName: meta.displayName || "Tesla " + pascal,
          nonCommercial: false,
          credit: meta.license && meta.license.sourceModel
            ? `${meta.license.sourceModel}${meta.license.sourceLicense ? " — " + meta.license.sourceLicense : ""}`
            : null,
        };
      }
    }
    return null;
  }

  function resolveCarInfo(car, meta) {
    const fromMeta = resolveFromMeta(meta);
    if (meta && typeof meta === "object" && (meta.car || meta.scriptName) && !fromMeta) {
      throw new Error(`Pack meta.json does not name a known car (car "${meta.car}", scriptName "${meta.scriptName}")`);
    }
    if (car) {
      const norm = String(car).trim().toLowerCase();
      const key = ALIAS_TO_CAR[norm];
      if (key) {
        const fromCar = CAR_INFO[key];
        if (fromMeta && fromCar.car !== fromMeta.car) {
          throw new Error(
            `Pack meta car "${fromMeta.car}" does not match --car "${fromCar.car}"`
          );
        }
        return fromCar;
      }
      if (fromMeta) {
        if (fromMeta.car !== norm && fromMeta.pascal.toLowerCase() !== norm) {
          throw new Error(
            `Pack meta car "${fromMeta.car}" does not match car "${car}"`
          );
        }
        return fromMeta;
      }
      throw new Error(`Unknown Tesla car model: "${car}"`);
    }
    if (fromMeta) return fromMeta;
    throw new Error(`Unknown Tesla car model: "${car}"`);
  }

  function carIn(list, car) {
    if (!car) return false;
    const norm = ALIAS_TO_CAR[String(car).trim().toLowerCase()] || String(car).trim().toLowerCase();
    return list.includes(norm);
  }
  const hasLightbarTemplate = (car) => carIn(LIGHTBAR_CARS, car);
  const hasPushBarTemplate = (car) => carIn(PUSHBAR_CARS, car);
  const hasTaxiSignTemplate = (car) => carIn(TAXISIGN_CARS, car);

  function normalizeLightbar(v) {
    if (v === undefined || v === null || v === false || v === "") return false;
    if (v === true) return "redblue";
    if (typeof v === "string" && Object.prototype.hasOwnProperty.call(LIGHTBAR_COLORS, v)) return v;
    const colors = Object.keys(LIGHTBAR_COLORS).join(", ");
    throw Object.assign(new Error(`Unknown lightbar colour "${v}" (one of: ${colors})`),
      { code: "lightbarColor", params: { value: String(v), colors } });
  }

  // a pack's own parts: ["<ModId>_<Name>/part/TeslaLivery<Name>", ...], in the order they go on the car
  function validateParts(modId, parts) {
    if (parts === undefined || parts === null) return [];
    if (!Array.isArray(parts)) throw new Error("parts must be a list of <Template>/part/<PartId>");
    const seen = new Set();
    return parts.map((raw) => {
      const part = String(raw).trim();
      const m = part.match(OWN_PART_RE);
      if (!m || !m[1].startsWith(`${modId}_`) || seen.has(m[2])) {
        throw Object.assign(new Error(
          `Own part "${part}": write ${modId}_<Name>/part/TeslaLivery<Name> (the template starts with the mod id, the part id with TeslaLivery), each part id once`
        ), { code: "partBad", params: { part, modId } });
      }
      seen.add(m[2]);
      return part;
    });
  }
  const supportedCars = (list) => list.map((c) => (CAR_INFO[c] ? CAR_INFO[c].pascal : c)).join(", ");

  // --- Deterministic pure-JS PNG encoder (Sub filter + fixed-Huffman LZ77 deflate + Adler-32 + CRC32) ---
  const PNG_SIG = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10]);

  const CRC_TABLE = (() => {
    const t = new Uint32Array(256);
    for (let n = 0; n < 256; n++) {
      let c = n;
      for (let k = 0; k < 8; k++) {
        c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
      }
      t[n] = c >>> 0;
    }
    return t;
  })();

  function crc32(bytes) {
    let c = 0xffffffff;
    for (let i = 0; i < bytes.length; i++) {
      c = CRC_TABLE[(c ^ bytes[i]) & 0xff] ^ (c >>> 8);
    }
    return (c ^ 0xffffffff) >>> 0;
  }

  function writeU32BE(b, o, v) {
    b[o] = (v >>> 24) & 0xff;
    b[o + 1] = (v >>> 16) & 0xff;
    b[o + 2] = (v >>> 8) & 0xff;
    b[o + 3] = v & 0xff;
  }

  function makePngChunk(tag, data) {
    const out = new Uint8Array(12 + data.length);
    writeU32BE(out, 0, data.length);
    out[4] = tag.charCodeAt(0);
    out[5] = tag.charCodeAt(1);
    out[6] = tag.charCodeAt(2);
    out[7] = tag.charCodeAt(3);
    out.set(data, 8);
    const c = crc32(out.subarray(4, 8 + data.length));
    writeU32BE(out, 8 + data.length, c);
    return out;
  }

  function reverseBits(v, len) {
    let r = 0;
    for (let i = 0; i < len; i++) {
      r = (r << 1) | ((v >>> i) & 1);
    }
    return r;
  }

  // RFC 1951 Section 3.2.6 fixed Huffman tables (pre-reversed for LSB-first bit writer)
  const FIXED_LIT_CODES = new Uint16Array(288);
  const FIXED_LIT_LENS = new Uint8Array(288);
  for (let i = 0; i <= 143; i++) {
    FIXED_LIT_CODES[i] = reverseBits(0x30 + i, 8);
    FIXED_LIT_LENS[i] = 8;
  }
  for (let i = 144; i <= 255; i++) {
    FIXED_LIT_CODES[i] = reverseBits(0x190 + (i - 144), 9);
    FIXED_LIT_LENS[i] = 9;
  }
  for (let i = 256; i <= 279; i++) {
    FIXED_LIT_CODES[i] = reverseBits(i - 256, 7);
    FIXED_LIT_LENS[i] = 7;
  }
  for (let i = 280; i <= 287; i++) {
    FIXED_LIT_CODES[i] = reverseBits(0xc0 + (i - 280), 8);
    FIXED_LIT_LENS[i] = 8;
  }

  const FIXED_DIST_CODES = new Uint16Array(30);
  for (let i = 0; i < 30; i++) {
    FIXED_DIST_CODES[i] = reverseBits(i, 5);
  }

  const LEN_BASE = [
    3, 4, 5, 6, 7, 8, 9, 10, 11, 13,
    15, 17, 19, 23, 27, 31, 35, 43, 51, 59,
    67, 83, 99, 115, 131, 163, 195, 227, 258,
  ];
  const LEN_EXTRA = [
    0, 0, 0, 0, 0, 0, 0, 0, 1, 1,
    1, 1, 2, 2, 2, 2, 3, 3, 3, 3,
    4, 4, 4, 4, 5, 5, 5, 5, 0,
  ];

  // Lookup table for match length 3..258 -> symbol index (0..28 representing codes 257..285)
  const LEN_TO_IDX = new Uint8Array(259);
  for (let i = 0; i < 29; i++) {
    const start = LEN_BASE[i];
    const end = i === 28 ? 258 : LEN_BASE[i + 1] - 1;
    for (let l = start; l <= end; l++) {
      LEN_TO_IDX[l] = i;
    }
  }

  const DIST_BASE = [
    1, 2, 3, 4, 5, 7, 9, 13, 17, 25,
    33, 49, 65, 97, 129, 193, 257, 385, 513, 769,
    1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577,
  ];
  const DIST_EXTRA = [
    0, 0, 0, 0, 1, 1, 2, 2, 3, 3,
    4, 4, 5, 5, 6, 6, 7, 7, 8, 8,
    9, 9, 10, 10, 11, 11, 12, 12, 13, 13,
  ];

  function distToCode(d) {
    if (d <= 256) {
      let lo = 0;
      let hi = 16;
      while (lo + 1 < hi) {
        const mid = (lo + hi) >> 1;
        if (DIST_BASE[mid] <= d) lo = mid;
        else hi = mid;
      }
      return lo;
    }
    let lo = 16;
    let hi = 30;
    while (lo + 1 < hi) {
      const mid = (lo + hi) >> 1;
      if (DIST_BASE[mid] <= d) lo = mid;
      else hi = mid;
    }
    return lo;
  }

  function adler32(bytes) {
    let s1 = 1;
    let s2 = 0;
    const len = bytes.length;
    let i = 0;
    while (i < len) {
      const end = Math.min(i + 5552, len);
      while (i < end) {
        s1 += bytes[i++];
        s2 += s1;
      }
      s1 %= 65521;
      s2 %= 65521;
    }
    return ((s2 << 16) | s1) >>> 0;
  }

  function deflateZlibDeterministic(raw) {
    const n = raw.length;
    let buf = new Uint8Array(Math.max(1024, (n >> 2) + 1024));
    let bytePos = 0;
    let bitBuf = 0;
    let bitCount = 0;

    function ensureCap(extraBytes) {
      if (bytePos + extraBytes <= buf.length) return;
      let newLen = buf.length * 2;
      while (newLen < bytePos + extraBytes) newLen *= 2;
      const next = new Uint8Array(newLen);
      next.set(buf.subarray(0, bytePos));
      buf = next;
    }

    function writeBits(val, len) {
      bitBuf |= (val << bitCount);
      bitCount += len;
      if (bitCount >= 8) {
        ensureCap(8);
        while (bitCount >= 8) {
          buf[bytePos++] = bitBuf & 0xff;
          bitBuf >>>= 8;
          bitCount -= 8;
        }
      }
    }

    // Zlib header (CM=8, CINFO=7, FCHECK so 0x7801 % 31 === 0)
    buf[bytePos++] = 0x78;
    buf[bytePos++] = 0x01;

    // Single final fixed-Huffman deflate block: BFINAL=1, BTYPE=01 (LSB-first: 0b011 = 3)
    writeBits(1, 1);
    writeBits(1, 2);

    // Deterministic 3-byte hash LZ77 encoder with 32 KiB window and 4-deep hash chain
    const HASH_BITS = 15;
    const HASH_SIZE = 1 << HASH_BITS;
    const HASH_MASK = HASH_SIZE - 1;
    const head = new Int32Array(HASH_SIZE).fill(-1);
    const prev = new Int32Array(n).fill(-1);
    const MAX_CHAIN = 4;

    let pos = 0;
    while (pos < n) {
      let bestLen = 0;
      let bestDist = 0;

      if (pos + 2 < n) {
        const h = ((raw[pos] << 10) ^ (raw[pos + 1] << 5) ^ raw[pos + 2]) & HASH_MASK;
        let cand = head[h];
        prev[pos] = cand;
        head[h] = pos;

        const maxLen = Math.min(258, n - pos);
        let chain = 0;
        while (cand >= 0 && chain < MAX_CHAIN) {
          const dist = pos - cand;
          if (dist > 32768) break;
          if (
            raw[cand] === raw[pos] &&
            raw[cand + 1] === raw[pos + 1] &&
            raw[cand + 2] === raw[pos + 2]
          ) {
            let l = 3;
            while (l < maxLen && raw[cand + l] === raw[pos + l]) l++;
            if (l > bestLen) {
              bestLen = l;
              bestDist = dist;
              if (bestLen === maxLen) break;
            }
          }
          cand = prev[cand];
          chain++;
        }
      }

      if (bestLen >= 3) {
        const lIdx = LEN_TO_IDX[bestLen];
        const lSym = 257 + lIdx;
        writeBits(FIXED_LIT_CODES[lSym], FIXED_LIT_LENS[lSym]);
        const lExtra = LEN_EXTRA[lIdx];
        if (lExtra > 0) {
          writeBits(bestLen - LEN_BASE[lIdx], lExtra);
        }

        const dSym = distToCode(bestDist);
        writeBits(FIXED_DIST_CODES[dSym], 5);
        const dExtra = DIST_EXTRA[dSym];
        if (dExtra > 0) {
          writeBits(bestDist - DIST_BASE[dSym], dExtra);
        }

        const endMatch = Math.min(pos + bestLen, n - 2);
        for (let k = pos + 1; k < endMatch; k++) {
          const hk = ((raw[k] << 10) ^ (raw[k + 1] << 5) ^ raw[k + 2]) & HASH_MASK;
          prev[k] = head[hk];
          head[hk] = k;
        }
        pos += bestLen;
      } else {
        const lit = raw[pos];
        writeBits(FIXED_LIT_CODES[lit], FIXED_LIT_LENS[lit]);
        pos++;
      }
    }

    // End of block (256)
    writeBits(FIXED_LIT_CODES[256], FIXED_LIT_LENS[256]);
    if (bitCount > 0) {
      ensureCap(2);
      buf[bytePos++] = bitBuf & 0xff;
      bitBuf = 0;
      bitCount = 0;
    }

    // Adler-32 trailer (Big Endian)
    ensureCap(4);
    const ad = adler32(raw);
    writeU32BE(buf, bytePos, ad);
    bytePos += 4;

    return buf.subarray(0, bytePos);
  }

  function encodeDeterministicPng(width, height, rgba) {
    const rowBytes = width * 4;
    const raw = new Uint8Array(height * (1 + rowBytes));
    // Sub filter (type 1) matches png.js for high compression on 2048x2048 skins.
    for (let y = 0; y < height; y++) {
      const dstRow = y * (1 + rowBytes);
      const srcRow = y * rowBytes;
      raw[dstRow] = 1;
      for (let i = 0; i < 4; i++) {
        raw[dstRow + 1 + i] = rgba[srcRow + i];
      }
      for (let i = 4; i < rowBytes; i++) {
        raw[dstRow + 1 + i] = (rgba[srcRow + i] - rgba[srcRow + i - 4]) & 0xff;
      }
    }

    const idatData = deflateZlibDeterministic(raw);
    const ihdr = new Uint8Array(13);
    writeU32BE(ihdr, 0, width);
    writeU32BE(ihdr, 4, height);
    ihdr[8] = 8; // bit depth
    ihdr[9] = 6; // RGBA
    ihdr[10] = 0;
    ihdr[11] = 0;
    ihdr[12] = 0;

    const cIHDR = makePngChunk("IHDR", ihdr);
    const cIDAT = makePngChunk("IDAT", idatData);
    const cIEND = makePngChunk("IEND", new Uint8Array(0));

    const out = new Uint8Array(PNG_SIG.length + cIHDR.length + cIDAT.length + cIEND.length);
    let off = 0;
    out.set(PNG_SIG, off); off += PNG_SIG.length;
    out.set(cIHDR, off); off += cIHDR.length;
    out.set(cIDAT, off); off += cIDAT.length;
    out.set(cIEND, off);
    return out;
  }

  // --- Validation & Generators ---
  // The engine tells a trailer by "Trailer" in the vehicle script name (case-sensitive) and a wreck by
  // "burnt" / "smashed" in any case (IsoChunk.java:1028, ScriptManager.java:861).
  function checkForbiddenIdSubstrings(val, label, code) {
    const low = val.toLowerCase();
    const word = val.includes("Trailer") ? "Trailer" : low.includes("burnt") ? "Burnt" : low.includes("smashed") ? "Smashed" : null;
    if (word) {
      throw Object.assign(new Error(
        `${label} "${val}" cannot contain "${word}" (PZ engine treats vehicle script names containing Trailer, Burnt, or Smashed as special vehicle states)`
      ), { code, params: { value: val, word } });
    }
  }

  function validateModId(modId) {
    if (typeof modId !== "string" || !modId.trim()) {
      throw Object.assign(new Error("Mod ID is required"), { code: "modIdRequired" });
    }
    const id = modId.trim();
    if (!/^[A-Za-z0-9_]+$/.test(id)) {
      throw Object.assign(new Error(`Invalid Mod ID "${modId}": only ASCII letters, digits, and underscores ([A-Za-z0-9_]+) are allowed`), { code: "modIdChars", params: { value: modId } });
    }
    checkForbiddenIdSubstrings(id, "Mod ID", "modIdForbidden");
    const lower = id.toLowerCase();
    if (lower === "minidoracatteslafor42" || lower === "minidoracattesla") {
      throw Object.assign(new Error(`Invalid Mod ID "${id}": cannot collide with the main MOD ID`), { code: "modIdReserved", params: { value: id } });
    }
    return id;
  }

  function validateSuffix(suffix) {
    if (typeof suffix !== "string" || !suffix.trim()) {
      throw Object.assign(new Error("Livery ID suffix is required"), { code: "suffixRequired" });
    }
    const s = suffix.trim();
    if (!/^[A-Za-z0-9_]+$/.test(s)) {
      throw Object.assign(new Error(`Invalid livery ID suffix "${suffix}": only ASCII letters, digits, and underscores ([A-Za-z0-9_]+) are allowed`), { code: "suffixChars", params: { value: suffix } });
    }
    checkForbiddenIdSubstrings(s, "Livery ID suffix", "suffixForbidden");
    return s;
  }

  function validateSingleLine(val, label, code) {
    if (typeof val !== "string" || !val.trim()) {
      throw Object.assign(new Error(`${label} is required`), code && { code });
    }
    if (/[\r\n]/.test(val)) {
      throw new Error(`${label} must be a single line (no line breaks)`);
    }
    return val.trim();
  }

  function makeVehicleId(modId, car, suffix, meta) {
    const cleanModId = validateModId(modId);
    const cleanSuffix = validateSuffix(suffix);
    const info = resolveCarInfo(car, meta);
    return `${cleanModId}_${info.pascal}_${cleanSuffix}`;
  }

  function validateEntry(modId, entry) {
    if (!entry || typeof entry !== "object") {
      throw new Error("Invalid livery entry object");
    }
    const info = resolveCarInfo(entry.car, entry.meta);
    // a pack names the body template of its car: only the cars this version knows (the game refuses the rest)
    if (CAR_INFO[info.car] !== info) {
      throw new Error(`Cannot build a livery pack for "${info.car}": not a Tesla Collection car this tool knows`);
    }
    const suffix = validateSuffix(entry.suffix);
    const name = validateSingleLine(entry.name, "Livery display name", "nameRequired");
    const uv = Number(entry.uv);
    if (!Number.isInteger(uv) || uv < 1) {
      throw new Error(`Invalid uv revision for "${suffix}": ${entry.uv}`);
    }
    const hsv = entry.hsv;
    if (
      !hsv ||
      !Number.isFinite(hsv.h) || hsv.h < 0 || hsv.h > 0.999 ||
      !Number.isFinite(hsv.s) || hsv.s < 0 || hsv.s > 1 ||
      !Number.isFinite(hsv.v) || hsv.v < 0 || hsv.v > 1
    ) {
      throw new Error(`Invalid damage HSV for "${suffix}": expected 0 <= h <= 0.999 and 0 <= s, v <= 1`);
    }
    const pngBytes = entry.pngBytes;
    if (!(pngBytes instanceof Uint8Array) || pngBytes.length < 8) {
      throw new Error(`Missing baked PNG bytes for "${suffix}"`);
    }
    const lightbar = normalizeLightbar(entry.lightbar);
    if (lightbar && !hasLightbarTemplate(info.car)) {
      const supported = supportedCars(LIGHTBAR_CARS);
      throw Object.assign(new Error(
        `Lightbar is not supported for ${info.displayName} yet (no MinidoracatTesla_Lightbar_${info.pascal} template in the main MOD; currently supported: ${supported})`
      ), { code: "lightbarUnsupported", params: { car: info.displayName, supported } });
    }
    const pushbar = Boolean(entry.pushbar);
    if (pushbar && !hasPushBarTemplate(info.car)) {
      const supported = supportedCars(PUSHBAR_CARS);
      throw Object.assign(new Error(
        `Push bar is not supported for ${info.displayName} (no MinidoracatTesla_PushBar_${info.pascal} template in the main MOD; supported: ${supported})`
      ), { code: "pushbarUnsupported", params: { car: info.displayName, supported } });
    }
    const taxiSign = Boolean(entry.taxiSign);
    if (taxiSign && !hasTaxiSignTemplate(info.car)) {
      const supported = supportedCars(TAXISIGN_CARS);
      throw Object.assign(new Error(
        `Taxi sign is not supported for ${info.displayName} (no MinidoracatTesla_TaxiSign_${info.pascal} template in the main MOD; supported: ${supported})`
      ), { code: "taxiSignUnsupported", params: { car: info.displayName, supported } });
    }
    if (taxiSign && lightbar) {
      throw Object.assign(new Error(
        "The taxi sign and the police lightbar sit on the same roof mount: choose one"
      ), { code: "taxiSignWithLightbar" });
    }
    const parts = validateParts(validateModId(modId), entry.parts);
    const vehicleId = `${validateModId(modId)}_${info.pascal}_${suffix}`;
    return {
      info,
      suffix,
      vehicleId,
      name,
      uv,
      hsv: { h: hsv.h, s: hsv.s, v: hsv.v },
      pngBytes,
      lightbar,
      pushbar,
      taxiSign,
      parts,
    };
  }

  const _utf8Enc = new TextEncoder();
  const _utf8Dec = new TextDecoder("utf-8");
  const _utf8DecKeepBom = new TextDecoder("utf-8", { ignoreBOM: true });
  function decodeUtf8(bytes) {
    return _utf8DecKeepBom.decode(bytes);
  }

  function escapeLuaString(s) {
    const bytes = _utf8Enc.encode(String(s));
    let out = "";
    for (let i = 0; i < bytes.length; i++) {
      const b = bytes[i];
      if (b === 0x5c) out += "\\\\";
      else if (b === 0x22) out += '\\"';
      else if (b === 0x0d) out += "\\r";
      else if (b === 0x0a) out += "\\n";
      else if (b < 32 || b > 127) out += "\\" + String(b).padStart(3, "0");
      else out += String.fromCharCode(b);
    }
    return out;
  }

  function unescapeLuaString(s) {
    const bytes = [];
    for (let i = 0; i < s.length; i++) {
      if (s[i] === "\\" && i + 1 < s.length) {
        const nxt = s[i + 1];
        if (nxt === "n") { bytes.push(0x0a); i++; continue; }
        if (nxt === "r") { bytes.push(0x0d); i++; continue; }
        if (nxt === "t") { bytes.push(0x09); i++; continue; }
        if (nxt === "\\" || nxt === '"' || nxt === "'") {
          bytes.push(nxt.charCodeAt(0));
          i++;
          continue;
        }
        if (nxt >= "0" && nxt <= "9") {
          let j = i + 1;
          let val = 0;
          let digits = 0;
          while (j < s.length && digits < 3 && s[j] >= "0" && s[j] <= "9") {
            val = val * 10 + (s.charCodeAt(j) - 0x30);
            j++;
            digits++;
          }
          bytes.push(val & 0xff);
          i = j - 1;
          continue;
        }
      }
      const code = s.charCodeAt(i);
      if (code < 128) {
        bytes.push(code);
      } else {
        const cp = s.codePointAt(i);
        const ch = String.fromCodePoint(cp);
        const encoded = _utf8Enc.encode(ch);
        for (let k = 0; k < encoded.length; k++) bytes.push(encoded[k]);
        if (cp > 0xffff) i++;
      }
    }
    return _utf8Dec.decode(new Uint8Array(bytes));
  }

  function buildModInfoText(modId, modName, description) {
    const lines = [
      `name=${modName}`,
      `id=${modId}`,
      `require=\\MinidoracatTeslaFor42`,
      `versionMin=42.21.0`,
      `description=${description}`,
    ];
    return lines.join("\n") + "\n";
  }

  function buildVehicleScriptText(validatedEntries) {
    const blocks = validatedEntries.map((e) => {
      const lines = [
        `    vehicle ${e.vehicleId}`,
        `    {`,
        `        template! = MinidoracatTesla_Body_${e.info.pascal},`,
        `        carModelName = ${e.info.base},`,
      ];
      if (e.lightbar) {
        const lb = LIGHTBAR_COLORS[e.lightbar === true ? "redblue" : e.lightbar];
        lines.push(
          `        template = ${lb.template}_${e.info.pascal}/part/lightbar,`,
          `        lightbar`,
          `        {`,
          `            soundSiren = VehicleSiren,`,
          `            leftCol = ${lb.leftCol},`,
          `            rightCol = ${lb.rightCol},`,
          `        }`
        );
      }
      if (e.pushbar) lines.push(`        template = MinidoracatTesla_PushBar_${e.info.pascal}/part/TeslaPushBar,`);
      if (e.taxiSign) lines.push(`        template = MinidoracatTesla_TaxiSign_${e.info.pascal}/part/TeslaTaxiSign,`);
      for (const p of e.parts || []) lines.push(`        template = ${p},`);
      lines.push(
        `        skin`,
        `        {`,
        `            texture = Vehicles/${e.vehicleId},`,
        `        }`,
        `    }`
      );
      return lines.join("\n");
    });
    return `module Base\n{\n${blocks.join("\n")}\n}\n`;
  }

  function buildLiveriesLuaText(validatedEntries) {
    const lines = [
      "-- Generated by Tesla Collection Livery Tool.",
      "-- Do not rename or delete vehicle IDs after publishing: existing saves reference them by ID.",
      "MinidoracatTeslaLiveries = MinidoracatTeslaLiveries or {}",
    ];
    for (const e of validatedEntries) {
      lines.push(
        "MinidoracatTeslaLiveries[#MinidoracatTeslaLiveries + 1] = {",
        "    api = 1,",
        `    id = "${e.vehicleId}",`,
        `    base = "${e.info.base}",`,
        `    uv = ${e.uv},`,
        `    name = "${escapeLuaString(e.name)}",`,
        `    colors = { { h = ${e.hsv.h}, s = ${e.hsv.s}, v = ${e.hsv.v} } },`,
        "}"
      );
    }
    return lines.join("\n") + "\n";
  }

  // legacy: the README as written before the enable / spawn / keep-the-ZIP notes, still recognised as the tool's own
  function buildReadmeText(modId, modName, validatedEntries, legacy) {
    const hasNonCommercial = validatedEntries.some((e) => e.info.nonCommercial);
    const uniqueCars = [];
    const seenCar = new Set();
    for (const e of validatedEntries) {
      if (!seenCar.has(e.info.car)) {
        seenCar.add(e.info.car);
        uniqueCars.push(e.info);
      }
    }

    const lines = [
      `${modName} (${modId})`,
      "=".repeat(modName.length + modId.length + 3),
      "",
      "Custom livery pack for Project Zomboid Build 42 (requires Minidoracat Tesla Collection: MinidoracatTeslaFor42).",
      "",
      "Included Liveries:",
      ...validatedEntries.map((e) => {
        const extras = [
          e.lightbar && (e.lightbar === "red" || e.lightbar === "blue" ? `lightbar (${e.lightbar})` : "lightbar"),
          e.pushbar && "push bar",
          e.taxiSign && "taxi sign",
          ...(e.parts || []).map((p) => `own part ${p.split("/part/")[1]}`),
        ].filter(Boolean);
        return `- Base.${e.vehicleId} — ${e.name} (${[e.info.displayName, `uv=${e.uv}`, ...extras].join(", ")})`;
      }),
      "",
      "Installation",
      "------------",
      "1. Subscribe to / install MinidoracatTeslaFor42 (Tesla Collection for B42).",
      `2. Local install (Singleplayer): place the "${modId}" folder inside:`,
      "   %USERPROFILE%\\Zomboid\\mods\\",
      `   (Ensure "${modId}/42/mod.info" exists.)`,
      "3. Multiplayer server: upload this mod to Steam Workshop (or copy it to the server's mods folder) and add both mods in server .ini:",
      `   Mods=\\MinidoracatTeslaFor42;\\${modId}`,
      ...(legacy ? [] : [
        `4. In the Mods menu, enable BOTH Tesla Collection (MinidoracatTeslaFor42) and ${modName} (${modId}).`,
        "",
        "Spawning Your Vehicles",
        "----------------------",
        "- Vehicles from this pack do NOT appear in the world automatically. Spawn each one by its full vehicle ID (the Base. IDs under Included Liveries above).",
        `- Singleplayer: start the game in debug mode and use the vehicle spawner with the full ID, e.g. Base.${validatedEntries[0].vehicleId}`,
        "- Multiplayer: ask a server admin to enable both mods on the server and spawn the vehicle by its full ID.",
        "",
        "Adding More Liveries Later",
        "--------------------------",
        "- Keep the original ZIP of this pack. Open it in the livery tool again to add liveries; the vehicles already in it keep their IDs.",
        "- Extract the new ZIP over the old folder. Never replace this pack with one that is missing its earlier liveries.",
      ]),
      "",
      "WARNING: Removing This Mod From an Existing Save",
      "-----------------------------------------------",
      "- NEVER remove this livery pack from a save while any of its vehicles still exist in the world.",
      "- If removed, Project Zomboid cannot find the vehicle script and permanently converts each affected vehicle into another random vehicle; items stored in the front trunk (frunk) will be lost, and re-adding the mod later will NOT restore them.",
      "- Before uninstalling, salvage, destroy, or otherwise remove all vehicles added by this pack from your save.",
      "- Once published, never rename or delete vehicle IDs in this pack.",
      "",
      "License & Attribution",
      "---------------------",
      "- The Tesla Model Y and Model Y L body models in MinidoracatTeslaFor42 are derived from CC BY-NC 4.0 works by BloxBloger.",
      "- Therefore, any livery pack that includes Model Y or Model Y L liveries MUST remain non-commercial and keep proper attribution.",
    ];

    if (hasNonCommercial) {
      lines.push("- THIS PACK INCLUDES MODEL Y / MODEL Y L: NON-COMMERCIAL USE ONLY (CC BY-NC 4.0).");
    }

    const creditedCars = uniqueCars.filter((c) => c.credit);
    if (creditedCars.length > 0) {
      lines.push("", "Source 3D model attributions (for the underlying vehicle body meshes):");
      for (const c of creditedCars) {
        lines.push(`- ${c.displayName}: ${c.credit}`);
      }
    }

    return lines.join("\n") + "\n";
  }

  function buildPackFiles(spec) {
    if (!spec || typeof spec !== "object") {
      throw new Error("Missing pack specification");
    }
    const modId = validateModId(spec.modId);
    const modName = validateSingleLine(spec.modName || modId, "Mod name");
    const rawDesc = spec.description !== undefined && spec.description !== null && String(spec.description).trim() !== ""
      ? spec.description
      : `Custom Tesla liveries for MinidoracatTeslaFor42 (${modId}).`;
    const description = validateSingleLine(rawDesc, "Mod description");

    if (!Array.isArray(spec.entries) || spec.entries.length === 0) {
      throw new Error("At least one livery entry is required to build a mod pack");
    }

    const validated = [];
    const seenIds = new Map();
    for (const rawEntry of spec.entries) {
      const v = validateEntry(modId, rawEntry);
      const lowerId = v.vehicleId.toLowerCase();
      if (seenIds.has(lowerId)) {
        const prev = seenIds.get(lowerId);
        if (prev === v.vehicleId) {
          throw new Error(`Duplicate vehicle ID in pack: "${v.vehicleId}"`);
        }
        throw new Error(
          `Vehicle ID "${v.vehicleId}" conflicts with existing "${prev}" (differs only by letter case)`
        );
      }
      seenIds.set(lowerId, v.vehicleId);
      validated.push(v);
    }

    const enc = new TextEncoder();
    const noAnimText =
      `Placeholder so the B42 animation media scan (AdvancedAnimator, also on MP/dedicated servers) can enter this folder without logging a missing-directory error. ${modId} does not add any animation sets.\n`;
    const noActText =
      `Placeholder so the B42 animation media scan (AdvancedAnimator, also on MP/dedicated servers) can enter this folder without logging a missing-directory error. ${modId} does not add any animation groups.\n`;

    const files = [
      { path: "42/mod.info", data: enc.encode(buildModInfoText(modId, modName, description)) },
      { path: `42/media/scripts/vehicles/${modId}.txt`, data: enc.encode(buildVehicleScriptText(validated)) },
      { path: `42/media/lua/shared/${modId}/Liveries.lua`, data: enc.encode(buildLiveriesLuaText(validated)) },
      { path: `42/media/AnimSets/${modId}_no_animsets.txt`, data: enc.encode(noAnimText) },
      { path: `42/media/actiongroups/${modId}_no_actiongroups.txt`, data: enc.encode(noActText) },
      { path: `common/media/AnimSets/${modId}_no_animsets.txt`, data: enc.encode(noAnimText) },
      { path: `common/media/actiongroups/${modId}_no_actiongroups.txt`, data: enc.encode(noActText) },
      { path: "README.txt", data: enc.encode(buildReadmeText(modId, modName, validated)) },
    ];

    for (const e of validated) {
      files.push({
        path: `42/media/textures/Vehicles/${e.vehicleId}.png`,
        data: e.pngBytes,
      });
    }

    files.sort((a, b) => (a.path < b.path ? -1 : a.path > b.path ? 1 : 0));

    return {
      modId,
      modName,
      description,
      vehicleIds: validated.map((e) => e.vehicleId),
      files,
    };
  }

  function parseExistingPackTexts(modInfoText, luaText, scriptText) {
    const infoMap = {};
    for (const rawLine of String(modInfoText || "").split(/\r?\n/)) {
      const line = rawLine.trim();
      if (!line) continue;
      const eq = line.indexOf("=");
      if (eq > 0) {
        infoMap[line.slice(0, eq).trim()] = line.slice(eq + 1).trim();
      }
    }
    const modId = infoMap.id ? validateModId(infoMap.id) : null;
    const modName = infoMap.name || modId;
    const description = infoMap.description || "";

    const lightbarMap = {};
    const pushbarMap = {};
    const taxiSignMap = {};
    const partsMap = {};
    const scriptVehicleIds = [];
    const scriptBlocks = {};
    if (scriptText) {
      const normScript = String(scriptText).replace(/\r\n/g, "\n");
      const vehRe = /\bvehicle\s+([A-Za-z0-9_]+)\s*\{/g;
      let m;
      while ((m = vehRe.exec(normScript)) !== null) {
        const vid = m[1];
        let depth = 1;
        let idx = m.index + m[0].length;
        while (idx < normScript.length && depth > 0) {
          if (normScript[idx] === "{") depth++;
          else if (normScript[idx] === "}") depth--;
          idx++;
        }
        const block = normScript.slice(m.index + m[0].length, idx - 1);
        scriptVehicleIds.push(vid);
        scriptBlocks[vid] = normScript.slice(m.index, idx);
        // the colour by the template's name; a hand-edited block reads as red / blue and fails the lossless rebuild
        const lbM = block.match(/\bMinidoracatTesla_Lightbar(Red|Blue)?_[A-Za-z0-9]+\/part\/lightbar\b/);
        lightbarMap[vid] = lbM ? (lbM[1] ? lbM[1].toLowerCase() : "redblue")
          : /\/part\/lightbar\b/.test(block) || /\blightbar\s*\{/.test(block) ? "redblue" : false;
        pushbarMap[vid] = /\/part\/TeslaPushBar\b/.test(block);
        taxiSignMap[vid] = /\/part\/TeslaTaxiSign\b/.test(block);
        partsMap[vid] = [...block.matchAll(/^\s*template\s*=\s*([A-Za-z0-9_]+\/part\/([A-Za-z0-9_]+))\s*,/gm)]
          .filter((p) => !SHARED_PART_IDS.includes(p[2])).map((p) => p[1]);
      }
    }

    const entries = [];
    const luaEntryIds = [];
    const luaBlocks = [];
    if (luaText) {
      const normLua = String(luaText).replace(/\r\n/g, "\n");
      const entryRe = /MinidoracatTeslaLiveries\[#MinidoracatTeslaLiveries\s*\+\s*1\]\s*=\s*\{([\s\S]*?)\n\}/g;
      let m;
      while ((m = entryRe.exec(normLua)) !== null) {
        const blk = m[1];
        const idM = blk.match(/\bid\s*=\s*"([^"]+)"/);
        if (idM) {
          luaEntryIds.push(idM[1]);
          luaBlocks.push({ id: idM[1], raw: m[0] });
        }
        const baseM = blk.match(/\bbase\s*=\s*"([^"]+)"/);
        const uvM = blk.match(/\buv\s*=\s*(\d+)/);
        const nameM = blk.match(/\bname\s*=\s*"((?:[^"\\]|\\.)*)"/);
        // the colors line only: a livery's name may read like "h = 0, s = 0, v = 0"
        const hsvM = blk.match(/^\s*colors\s*=\s*\{\s*\{\s*h\s*=\s*([-0-9.e]+)\s*,\s*s\s*=\s*([-0-9.e]+)\s*,\s*v\s*=\s*([-0-9.e]+)/m);
        if (!idM || !baseM || !uvM || !nameM || !hsvM) continue;

        const vehicleId = idM[1];
        const base = baseM[1];
        const carInfo = resolveCarInfo(base);
        const prefix = `${modId}_${carInfo.pascal}_`;
        const suffix = vehicleId.startsWith(prefix)
          ? vehicleId.slice(prefix.length)
          : vehicleId.replace(new RegExp(`^.*?_${carInfo.pascal}_`), "");

        entries.push({
          vehicleId,
          car: carInfo.car,
          suffix,
          name: unescapeLuaString(nameM[1]),
          uv: parseInt(uvM[1], 10),
          hsv: {
            h: parseFloat(hsvM[1]),
            s: parseFloat(hsvM[2]),
            v: parseFloat(hsvM[3]),
          },
          lightbar: lightbarMap[vehicleId] || false,
          pushbar: Boolean(pushbarMap[vehicleId]),
          taxiSign: Boolean(taxiSignMap[vehicleId]),
          parts: partsMap[vehicleId] || [],
        });
      }
    }

    return { modId, modName, description, entries, scriptVehicleIds, scriptBlocks, luaEntryIds, luaBlocks };
  }

  function throwPackEdited(target, message) {
    throw Object.assign(
      new Error(
        message ||
          `This livery pack was edited by hand (${target} is not what the tool writes): the tool cannot add to it without losing your edits. Add the new livery by hand.`
      ),
      { code: "packEdited", params: { target } }
    );
  }

  function verifyLosslessExistingPack(parsed, luaText, scriptText) {
    const modId = validateModId(parsed.modId);
    const luaFileName = `42/media/lua/shared/${modId}/Liveries.lua`;
    const scriptFileName = `42/media/scripts/vehicles/${modId}.txt`;

    const entryIdSet = new Set(parsed.entries.map((e) => e.vehicleId));
    for (const vid of parsed.scriptVehicleIds || []) {
      if (!entryIdSet.has(vid)) {
        throwPackEdited(`vehicle "${vid}" in ${scriptFileName}`);
      }
    }
    for (const lid of parsed.luaEntryIds || []) {
      if (!entryIdSet.has(lid)) {
        throwPackEdited(`entry "${lid}" in ${luaFileName}`);
      }
    }

    const validated = [];
    for (const e of parsed.entries) {
      const info = resolveCarInfo(e.car);
      const suffix = validateSuffix(e.suffix);
      const name = validateSingleLine(e.name, "Livery display name");
      const vehicleId = `${modId}_${info.pascal}_${suffix}`;
      if (vehicleId !== e.vehicleId) {
        throwPackEdited(`entry "${e.vehicleId}" in ${luaFileName}`);
      }
      validated.push({
        info,
        suffix,
        vehicleId,
        name,
        uv: e.uv,
        hsv: e.hsv,
        lightbar: e.lightbar === true ? "redblue" : e.lightbar || false,
        pushbar: Boolean(e.pushbar),
        taxiSign: Boolean(e.taxiSign),
        parts: e.parts || [],
      });
    }

    const normLua = String(luaText || "").replace(/\r\n/g, "\n");
    const rebuiltLua = buildLiveriesLuaText(validated);
    if (normLua !== rebuiltLua) {
      let firstMismatch = luaFileName;
      const diskBlocks = parsed.luaBlocks || [];
      for (let i = 0; i < Math.max(diskBlocks.length, validated.length); i++) {
        const db = diskBlocks[i];
        const ve = validated[i];
        if (!db || !ve) {
          firstMismatch = (db && db.id) || (ve && ve.vehicleId) || luaFileName;
          break;
        }
        const expectedBlock = buildLiveriesLuaText([ve]).split("\n").slice(3).join("\n").trimEnd();
        if (db.id !== ve.vehicleId || db.raw !== expectedBlock) {
          firstMismatch = db.id || ve.vehicleId;
          break;
        }
      }
      throwPackEdited(`${firstMismatch} (${luaFileName})`);
    }

    const normScript = String(scriptText || "").replace(/\r\n/g, "\n");
    const rebuiltScript = buildVehicleScriptText(validated);
    if (normScript !== rebuiltScript) {
      let firstMismatch = scriptFileName;
      const diskVehIds = parsed.scriptVehicleIds || [];
      for (let i = 0; i < Math.max(diskVehIds.length, validated.length); i++) {
        const vid = diskVehIds[i];
        const ve = validated[i];
        if (!vid || !ve || vid !== ve.vehicleId) {
          firstMismatch = vid || (ve && ve.vehicleId) || scriptFileName;
          break;
        }
        const expectedVeh = buildVehicleScriptText([ve]).replace(/^module Base\n\{\n|\n\}\n$/g, "").trim();
        if ((parsed.scriptBlocks[vid] || "").trim() !== expectedVeh) {
          firstMismatch = vid;
          break;
        }
      }
      throwPackEdited(`${firstMismatch} (${scriptFileName})`);
    }
  }

  function normalizeRelPath(p) {
    return String(p || "").replace(/\\/g, "/").replace(/^(?:\.\/|\/)+/, "");
  }

  function openPackFiles(files) {
    const entries = [];
    for (const f of files || []) {
      if (!f || typeof f !== "object") continue;
      const rawName = f.name !== undefined ? f.name : f.path;
      const rawData = f.bytes !== undefined ? f.bytes : f.data;
      const norm = normalizeRelPath(rawName);
      if (!norm || norm.endsWith("/")) continue;
      const u8 = rawData instanceof Uint8Array ? rawData : new Uint8Array(rawData);
      entries.push({ path: norm, bytes: u8 });
    }

    const modInfoHits = entries.filter((e) => e.path === "42/mod.info" || e.path.endsWith("/42/mod.info"));
    if (modInfoHits.length === 0) {
      throw Object.assign(new Error("No 42/mod.info found in zip"), { code: "packNotFound" });
    }
    if (modInfoHits.length > 1) {
      throw Object.assign(new Error("Multiple 42/mod.info files found in zip"), { code: "packAmbiguous" });
    }

    const hitPath = modInfoHits[0].path;
    const prefix = hitPath.slice(0, hitPath.length - "42/mod.info".length);
    const fileMap = new Map();
    for (const e of entries) {
      if (!e.path.startsWith(prefix)) continue;
      const rel = e.path.slice(prefix.length);
      if (rel) {
        fileMap.set(rel, e.bytes);
      }
    }

    return {
      read(rel) {
        const key = normalizeRelPath(rel);
        return fileMap.get(key) || null;
      },
      list() {
        return Array.from(fileMap.keys());
      },
    };
  }

  function loadExistingPack(read, list) {
    const modInfoBytes = read("42/mod.info");
    if (!modInfoBytes) {
      throw Object.assign(new Error("No 42/mod.info found in pack"), { code: "packNotFound" });
    }
    const modInfoText = decodeUtf8(modInfoBytes);
    const prelim = parseExistingPackTexts(modInfoText, "", "");
    if (!prelim.modId) {
      throwPackEdited("42/mod.info", "Existing mod.info at 42/mod.info is missing id=");
    }
    const luaRel = `42/media/lua/shared/${prelim.modId}/Liveries.lua`;
    const scriptRel = `42/media/scripts/vehicles/${prelim.modId}.txt`;
    const luaBytes = read(luaRel);
    if (!luaBytes) {
      throwPackEdited(luaRel, `This livery pack was edited by hand (${luaRel} is missing): the tool cannot add to it. Add the new livery by hand.`);
    }
    const scriptBytes = read(scriptRel);
    if (!scriptBytes) {
      throwPackEdited(scriptRel, `This livery pack was edited by hand (${scriptRel} is missing): the tool cannot add to it. Add the new livery by hand.`);
    }
    const luaText = decodeUtf8(luaBytes);
    const scriptText = decodeUtf8(scriptBytes);
    const parsed = parseExistingPackTexts(modInfoText, luaText, scriptText);
    verifyLosslessExistingPack(parsed, luaText, scriptText);

    for (const entry of parsed.entries) {
      const texRel = `42/media/textures/Vehicles/${entry.vehicleId}.png`;
      const texBytes = read(texRel);
      if (!texBytes) {
        throw Object.assign(new Error(`Existing texture missing for ${entry.vehicleId}: ${texRel}`), {
          code: "packTextureMissing",
          params: { file: texRel },
        });
      }
      entry.pngBytes = texBytes instanceof Uint8Array ? texBytes : new Uint8Array(texBytes);
    }

    // mod.info and README.txt are written again on every build: one the author changed is kept as it is
    const built = (name) => buildPackFiles({
      modId: parsed.modId, modName: name, description: parsed.description, entries: parsed.entries,
    }).files;
    const textOf = (files, rel) => decodeUtf8(files.find((f) => f.path === rel).data);
    const now = built(parsed.modName);

    parsed.keep = [];
    parsed.keepBytes = {};
    const normInfo = modInfoText.replace(/\r\n/g, "\n");
    if (normInfo !== textOf(now, "42/mod.info")) {
      parsed.keep.push("42/mod.info");
      parsed.keepBytes["42/mod.info"] = modInfoBytes instanceof Uint8Array ? modInfoBytes : new Uint8Array(modInfoBytes);
    }
    const readmeBytes = read("README.txt");
    if (readmeBytes) {
      const readme = decodeUtf8(readmeBytes).replace(/\r\n/g, "\n");
      // the tool's own README, current or legacy, is written again. It carries the name it was written with:
      // a name changed in mod.info alone leaves the tool's own README
      const title = readme.split("\n", 1)[0];
      const tail = ` (${parsed.modId})`;
      const names = title.endsWith(tail) ? [parsed.modName, title.slice(0, -tail.length)] : [parsed.modName];
      const validated = parsed.entries.map((e) => validateEntry(parsed.modId, e));
      const own = names.some((name) => {
        try {
          const clean = validateSingleLine(name, "Mod name");
          return [false, true].some((legacy) => readme === buildReadmeText(parsed.modId, clean, validated, legacy));
        } catch {
          return false;
        }
      });
      if (!own) {
        parsed.keep.push("README.txt");
        parsed.keepBytes["README.txt"] = readmeBytes instanceof Uint8Array ? readmeBytes : new Uint8Array(readmeBytes);
      }
    }

    const extraFiles = [];
    if (typeof list === "function") {
      const knownPaths = new Set(now.map((f) => f.path));
      const allPaths = list().slice().sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
      for (const rel of allPaths) {
        if (knownPaths.has(rel)) continue;
        const raw = read(rel);
        if (!raw) continue;
        extraFiles.push({ path: rel, bytes: raw instanceof Uint8Array ? raw : new Uint8Array(raw) });
      }
    }
    parsed.extraFiles = extraFiles;
    return parsed;
  }

  function mergeWithExisting(builtFiles, existing) {
    if (!existing) {
      return { files: builtFiles.slice(), keptNotes: [] };
    }
    const keepSet = new Set(existing.keep || []);
    const keepBytes = existing.keepBytes || {};
    const outFiles = [];
    const keptNotes = [];

    for (const f of builtFiles) {
      if (keepSet.has(f.path) && keepBytes[f.path]) {
        const oldBytes = keepBytes[f.path] instanceof Uint8Array ? keepBytes[f.path] : new Uint8Array(keepBytes[f.path]);
        const have = new Set(decodeUtf8(oldBytes).split(/\r?\n/));
        const missingLines = decodeUtf8(f.data).split("\n").filter((l) => l.trim() && !have.has(l));
        keptNotes.push({ path: f.path, missingLines });
        outFiles.push({ path: f.path, data: oldBytes });
      } else {
        outFiles.push(f);
      }
    }

    const seenPaths = new Set(outFiles.map((f) => f.path));
    for (const ef of existing.extraFiles || []) {
      if (!ef || !ef.path || seenPaths.has(ef.path)) continue;
      const bytes = ef.bytes instanceof Uint8Array ? ef.bytes : new Uint8Array(ef.bytes);
      outFiles.push({ path: ef.path, data: bytes });
      seenPaths.add(ef.path);
    }

    outFiles.sort((a, b) => (a.path < b.path ? -1 : a.path > b.path ? 1 : 0));
    return { files: outFiles, keptNotes };
  }

  return {
    LIGHTBAR_CARS,
    LIGHTBAR_COLORS,
    PUSHBAR_CARS,
    TAXISIGN_CARS,
    CAR_INFO,
    resolveCarInfo,
    hasLightbarTemplate,
    hasPushBarTemplate,
    hasTaxiSignTemplate,
    encodeDeterministicPng,
    validateModId,
    validateSuffix,
    validateSingleLine,
    escapeLuaString,
    unescapeLuaString,
    makeVehicleId,
    validateEntry,
    normalizeLightbar,
    validateParts,
    buildPackFiles,
    parseExistingPackTexts,
    verifyLosslessExistingPack,
    openPackFiles,
    loadExistingPack,
    mergeWithExisting,
  };
});
