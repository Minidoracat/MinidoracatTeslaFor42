// Zero-dependency 2D orthographic-to-UV0 livery projection core (Bun/Node and Browser UMD).
(function (root, factory) {
  if (typeof module === "object" && module.exports) {
    const pngMod = require("./png.js");
    module.exports = factory(pngMod);
  } else {
    root.TeslaLiveryCore = factory(root.TeslaLiveryPng);
  }
})(typeof globalThis !== "undefined" ? globalThis : this, function (pngLib) {
  "use strict";

  const INV_65535 = 1.0 / 65535.0;

  function readU32LE(b, o) {
    return (b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)) >>> 0;
  }

  async function parseLut(input) {
    const bytes = input instanceof Uint8Array ? input : new Uint8Array(input);
    if (
      bytes.length < 24 ||
      bytes[0] !== 0x54 || bytes[1] !== 0x4c || bytes[2] !== 0x55 || bytes[3] !== 0x54 // "TLUT"
    ) {
      throw new Error("Invalid TLUT header");
    }
    const version = readU32LE(bytes, 4);
    const width = readU32LE(bytes, 8);
    const height = readU32LE(bytes, 12);
    const count = readU32LE(bytes, 16);
    const flags = readU32LE(bytes, 20);
    if (version !== 1 || flags !== 1) {
      throw new Error(`Unsupported TLUT version=${version} flags=${flags}`);
    }

    const raw = await pngLib.inflateZlib(bytes.subarray(24));
    if (raw.length !== count * 10) {
      throw new Error(`TLUT payload size mismatch: got ${raw.length}, expected ${count * 10}`);
    }

    const v0 = new Uint8Array(count);
    const v1 = new Uint8Array(count);
    const w1 = new Uint8Array(count);
    const u0 = new Uint16Array(count);
    const v0uv = new Uint16Array(count);
    const u1 = new Uint16Array(count);
    const v1uv = new Uint16Array(count);

    const pV01 = 0;
    const pW1 = count;
    const pU0H = count * 2;
    const pU0L = count * 3;
    const pV0H = count * 4;
    const pV0L = count * 5;
    const pU1H = count * 6;
    const pU1L = count * 7;
    const pV1H = count * 8;
    const pV1L = count * 9;

    let accU0H = 0, accU0L = 0, accV0H = 0, accV0L = 0;
    let accU1H = 0, accU1L = 0, accV1H = 0, accV1L = 0;

    for (let i = 0; i < count; i++) {
      const code = raw[pV01 + i];
      v0[i] = code & 0x07;
      v1[i] = (code >> 4) & 0x07;
      w1[i] = raw[pW1 + i];

      accU0H = (accU0H + raw[pU0H + i]) & 0xff;
      accU0L = (accU0L + raw[pU0L + i]) & 0xff;
      accV0H = (accV0H + raw[pV0H + i]) & 0xff;
      accV0L = (accV0L + raw[pV0L + i]) & 0xff;
      accU1H = (accU1H + raw[pU1H + i]) & 0xff;
      accU1L = (accU1L + raw[pU1L + i]) & 0xff;
      accV1H = (accV1H + raw[pV1H + i]) & 0xff;
      accV1L = (accV1L + raw[pV1L + i]) & 0xff;

      u0[i] = (accU0H << 8) | accU0L;
      v0uv[i] = (accV0H << 8) | accV0L;
      u1[i] = (accU1H << 8) | accU1L;
      v1uv[i] = (accV1H << 8) | accV1L;
    }

    return { width, height, count, v0, v1, w1, u0, v0uv, u1, v1uv };
  }

  // Alpha-weighted bilinear interpolation avoids dark fringes along transparent edges.
  function sampleBilinear(img, u, v, out) {
    const w = img.width;
    const h = img.height;
    const data = img.data;
    const x = u * (w - 1);
    const y = v * (h - 1);

    let x0 = x | 0;
    let y0 = y | 0;
    if (x0 < 0) x0 = 0;
    else if (x0 >= w - 1) x0 = w - 2;
    if (y0 < 0) y0 = 0;
    else if (y0 >= h - 1) y0 = h - 2;
    const x1 = x0 + 1;
    const y1 = y0 + 1;

    const fx = x - x0;
    const fy = y - y0;
    const ifx = 1.0 - fx;
    const ify = 1.0 - fy;

    const i00 = (y0 * w + x0) * 4;
    const i10 = (y0 * w + x1) * 4;
    const i01 = (y1 * w + x0) * 4;
    const i11 = (y1 * w + x1) * 4;

    const a00 = data[i00 + 3] / 255.0;
    const a10 = data[i10 + 3] / 255.0;
    const a01 = data[i01 + 3] / 255.0;
    const a11 = data[i11 + 3] / 255.0;

    const b00 = ifx * ify;
    const b10 = fx * ify;
    const b01 = ifx * fy;
    const b11 = fx * fy;

    const w00 = b00 * a00;
    const w10 = b10 * a10;
    const w01 = b01 * a01;
    const w11 = b11 * a11;

    const wSum = w00 + w10 + w01 + w11;
    if (wSum <= 1e-6) {
      out[0] = 0;
      out[1] = 0;
      out[2] = 0;
      out[3] = 0;
      return;
    }
    const inv = 1.0 / wSum;
    out[0] = (w00 * data[i00] + w10 * data[i10] + w01 * data[i01] + w11 * data[i11]) * inv;
    out[1] = (w00 * data[i00 + 1] + w10 * data[i10 + 1] + w01 * data[i01 + 1] + w11 * data[i11 + 1]) * inv;
    out[2] = (w00 * data[i00 + 2] + w10 * data[i10 + 2] + w01 * data[i01 + 2] + w11 * data[i11 + 2]) * inv;
    out[3] = wSum;
  }

  function medianFromHist(hist, total) {
    if (total === 0) return 0;
    const mid1 = (total - 1) >> 1;
    const mid2 = total >> 1;
    let acc = 0;
    let v1 = -1;
    let v2 = -1;
    for (let i = 0; i < 256; i++) {
      acc += hist[i];
      if (v1 < 0 && acc > mid1) v1 = i;
      if (acc > mid2) {
        v2 = i;
        break;
      }
    }
    return 0.5 * (v1 + v2);
  }

  // Matches Python colorsys.rgb_to_hsv and convert.py:2205-2206 damage tint formula.
  function rgbToDamageHsv(r255, g255, b255) {
    const r = r255 / 255.0;
    const g = g255 / 255.0;
    const b = b255 / 255.0;
    const maxc = Math.max(r, g, b);
    const minc = Math.min(r, g, b);
    const v = maxc;
    let h = 0.0;
    let s = 0.0;
    if (minc !== maxc) {
      const diff = maxc - minc;
      s = diff / maxc;
      const rc = (maxc - r) / diff;
      const gc = (maxc - g) / diff;
      const bc = (maxc - b) / diff;
      if (r === maxc) h = bc - gc;
      else if (g === maxc) h = 2.0 + rc - bc;
      else h = 4.0 + gc - rc;
      h = (h / 6.0) % 1.0;
      if (h < 0) h += 1.0;
    }
    let hOut = Math.round(h * 1000) / 1000;
    if (hOut >= 1.0 || hOut <= 0.0) hOut = 0.0;
    return {
      h: hOut,
      s: Math.round(Math.min(1.0, s + 0.47) * 1000) / 1000,
      v: Math.round(Math.min(1.0, v + 0.05) * 1000) / 1000,
    };
  }

  function resolveBaseColor(meta, baseColorId, customRgb) {
    if (customRgb && Array.isArray(customRgb) && customRgb.length === 3) {
      return { useOriginal: false, rgb: customRgb };
    }
    const id = baseColorId || (meta.baseColors && meta.baseColors[0] && meta.baseColors[0].id) || "stainless";
    const found = (meta.baseColors || []).find((c) => c.id === id);
    if (!found || !found.rgb) {
      return { useOriginal: true, rgb: null };
    }
    return { useOriginal: false, rgb: found.rgb };
  }

  function resolveFinishAlpha(meta, finishId) {
    const id = finishId || meta.defaultFinish || "matte";
    const found = (meta.finishes || []).find((f) => f.id === id);
    if (found) return found.alpha;
    const fallback = { gloss: 254, stainless: 253, matte: 252, soft: 251 };
    return fallback[id] !== undefined ? fallback[id] : 252;
  }

  function clampByte(x) {
    if (x <= 0) return 0;
    if (x >= 255) return 255;
    return Math.round(x);
  }

  function bakeLivery(pack, views, opts) {
    const o = opts || {};
    const meta = pack.meta;
    const W = meta.skinSize || 2048;
    const H = meta.skinSize || 2048;
    const total = W * H;
    const shadeScale = meta.shadeScale || 1.5;
    const blendHard = o.blendMode === "hard";

    const baseCfg = resolveBaseColor(meta, o.baseColorId, o.customRgb);
    const finishAlpha = resolveFinishAlpha(meta, o.finishId);

    const baseRgba = pack.baseRgba;
    const paintMask = pack.paintMask;
    const shade = pack.shade;
    const lut = pack.lut;

    const out = new Uint8Array(baseRgba);
    const vList = [
      views && views[0] ? views[0] : null,
      views && views[1] ? views[1] : null,
      views && views[2] ? views[2] : null,
      views && views[3] ? views[3] : null,
      views && views[4] ? views[4] : null,
    ];

    const histR = new Uint32Array(256);
    const histG = new Uint32Array(256);
    const histB = new Uint32Array(256);
    let keepCount = 0;

    const s0 = new Float64Array(4);
    const s1 = new Float64Array(4);
    let p = 0;

    for (let idx = 0; idx < total; idx++) {
      const maskVal = paintMask[idx];
      if (maskVal === 0) continue;

      const off = idx * 4;
      const sh = (shade[idx] / 255.0) * shadeScale;

      let br, bg, bb;
      if (baseCfg.useOriginal) {
        br = baseRgba[off];
        bg = baseRgba[off + 1];
        bb = baseRgba[off + 2];
      } else {
        br = clampByte(baseCfg.rgb[0] * sh);
        bg = clampByte(baseCfg.rgb[1] * sh);
        bb = clampByte(baseCfg.rgb[2] * sh);
      }

      const v0 = lut.v0[p];
      const v1 = lut.v1[p];
      const w1 = (blendHard || v1 >= 5) ? 0.0 : (lut.w1[p] / 255.0);
      const img0 = vList[v0];
      const img1 = (v1 < 5 && w1 > 0.0) ? vList[v1] : null;

      let da = 0.0, dr = 0.0, dg = 0.0, db = 0.0;
      if (img0 && !img1) {
        sampleBilinear(img0, lut.u0[p] * INV_65535, lut.v0uv[p] * INV_65535, s0);
        dr = s0[0]; dg = s0[1]; db = s0[2]; da = (1.0 - w1) * s0[3];
      } else if (!img0 && img1) {
        sampleBilinear(img1, lut.u1[p] * INV_65535, lut.v1uv[p] * INV_65535, s1);
        dr = s1[0]; dg = s1[1]; db = s1[2]; da = w1 * s1[3];
      } else if (img0 && img1) {
        sampleBilinear(img0, lut.u0[p] * INV_65535, lut.v0uv[p] * INV_65535, s0);
        sampleBilinear(img1, lut.u1[p] * INV_65535, lut.v1uv[p] * INV_65535, s1);
        const wa0 = (1.0 - w1) * s0[3];
        const wa1 = w1 * s1[3];
        da = wa0 + wa1;
        if (da > 1e-6) {
          if (wa1 === 0.0) {
            dr = s0[0]; dg = s0[1]; db = s0[2];
          } else if (wa0 === 0.0) {
            dr = s1[0]; dg = s1[1]; db = s1[2];
          } else {
            const inv = 1.0 / da;
            dr = (wa0 * s0[0] + wa1 * s1[0]) * inv;
            dg = (wa0 * s0[1] + wa1 * s1[1]) * inv;
            db = (wa0 * s0[2] + wa1 * s1[2]) * inv;
          }
        }
      }

      let rOut, gOut, bOut;
      if (da <= 1e-6) {
        rOut = br;
        gOut = bg;
        bOut = bb;
      } else {
        const lr = Math.min(255.0, dr * sh);
        const lg = Math.min(255.0, dg * sh);
        const lb = Math.min(255.0, db * sh);
        const ida = 1.0 - da;
        rOut = clampByte(br * ida + lr * da);
        gOut = clampByte(bg * ida + lg * da);
        bOut = clampByte(bb * ida + lb * da);
      }

      out[off] = rOut;
      out[off + 1] = gOut;
      out[off + 2] = bOut;
      out[off + 3] = finishAlpha;

      if (maskVal === 255) {
        histR[rOut]++;
        histG[gOut]++;
        histB[bOut]++;
        keepCount++;
      }
      p++;
    }

    if (p !== lut.count) {
      throw new Error(`Paint pixel count mismatch: mask=${p}, lut=${lut.count}`);
    }

    const medR = medianFromHist(histR, keepCount);
    const medG = medianFromHist(histG, keepCount);
    const medB = medianFromHist(histB, keepCount);
    const hsv = rgbToDamageHsv(medR, medG, medB);

    return {
      width: W,
      height: H,
      rgba: out,
      hsv,
      paintPixels: p,
      keepPixels: keepCount,
      finishAlpha,
    };
  }

  return {
    parseLut,
    sampleBilinear,
    bakeLivery,
    rgbToDamageHsv,
  };
});
