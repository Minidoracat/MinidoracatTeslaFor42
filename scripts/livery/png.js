// Zero-dependency lossless PNG & zlib module for both Bun/Node and Browser (UMD).
// Avoids HTML5 Canvas premultiplied-alpha loss so CLI and Browser produce byte-identical RGBA pixels.
(function (root, factory) {
  if (typeof module === "object" && module.exports) {
    module.exports = factory();
  } else {
    root.TeslaLiveryPng = factory();
  }
})(typeof globalThis !== "undefined" ? globalThis : this, function () {
  "use strict";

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

  async function runWebStream(stream, data) {
    const writer = stream.writable.getWriter();
    const writePromise = writer.write(data).then(() => writer.close());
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

  async function inflateZlib(u8) {
    const data = u8 instanceof Uint8Array ? u8 : new Uint8Array(u8);
    const nz = getNodeZlib();
    if (nz) {
      return new Uint8Array(nz.inflateSync(data));
    }
    if (typeof DecompressionStream !== "undefined") {
      return runWebStream(new DecompressionStream("deflate"), data);
    }
    throw Object.assign(new Error("No zlib inflate support available"), { code: "browserTooOld" });
  }

  async function deflateZlib(u8) {
    const data = u8 instanceof Uint8Array ? u8 : new Uint8Array(u8);
    const nz = getNodeZlib();
    if (nz) {
      return new Uint8Array(nz.deflateSync(data, { level: 6 }));
    }
    if (typeof CompressionStream !== "undefined") {
      return runWebStream(new CompressionStream("deflate"), data);
    }
    throw Object.assign(new Error("No zlib deflate support available"), { code: "browserTooOld" });
  }

  function readU32BE(b, o) {
    return ((b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3]) >>> 0;
  }

  function writeU32BE(b, o, v) {
    b[o] = (v >>> 24) & 0xff;
    b[o + 1] = (v >>> 16) & 0xff;
    b[o + 2] = (v >>> 8) & 0xff;
    b[o + 3] = v & 0xff;
  }

  function paeth(a, b, c) {
    const p = a + b - c;
    const pa = Math.abs(p - a);
    const pb = Math.abs(p - b);
    const pc = Math.abs(p - c);
    if (pa <= pb && pa <= pc) return a;
    if (pb <= pc) return b;
    return c;
  }

  async function decodePng(input) {
    const bytes = input instanceof Uint8Array ? input : new Uint8Array(input);
    for (let i = 0; i < 8; i++) {
      if (bytes[i] !== PNG_SIG[i]) {
        throw Object.assign(new Error("Invalid PNG signature"), { code: "pngNotPng" });
      }
    }

    let pos = 8;
    let width = 0;
    let height = 0;
    let bitDepth = 0;
    let colorType = 0;
    let interlace = 0;
    let palette = null;
    let trns = null;
    const idatChunks = [];
    let idatTotal = 0;

    while (pos + 8 <= bytes.length) {
      const len = readU32BE(bytes, pos);
      const type = String.fromCharCode(bytes[pos + 4], bytes[pos + 5], bytes[pos + 6], bytes[pos + 7]);
      const dataStart = pos + 8;
      const dataEnd = dataStart + len;
      if (dataEnd + 4 > bytes.length) break;
      const chunk = bytes.subarray(dataStart, dataEnd);

      if (type === "IHDR") {
        width = readU32BE(chunk, 0);
        height = readU32BE(chunk, 4);
        bitDepth = chunk[8];
        colorType = chunk[9];
        interlace = chunk[12];
        if (interlace !== 0) {
          throw Object.assign(new Error("Interlaced PNG is not supported"), { code: "pngInterlaced" });
        }
      } else if (type === "PLTE") {
        palette = chunk;
      } else if (type === "tRNS") {
        trns = chunk;
      } else if (type === "IDAT") {
        idatChunks.push(chunk);
        idatTotal += chunk.length;
      } else if (type === "IEND") {
        break;
      }
      pos = dataEnd + 4;
    }

    const compressed = new Uint8Array(idatTotal);
    let coff = 0;
    for (let i = 0; i < idatChunks.length; i++) {
      compressed.set(idatChunks[i], coff);
      coff += idatChunks[i].length;
    }

    const raw = await inflateZlib(compressed);

    const channelsByType = { 0: 1, 2: 3, 3: 1, 4: 2, 6: 4 };
    const ch = channelsByType[colorType];
    if (!ch) throw new Error(`Unsupported PNG colorType: ${colorType}`);

    const bitsPerPixel = ch * bitDepth;
    const bpp = Math.max(1, Math.ceil(bitsPerPixel / 8));
    const stride = Math.ceil((width * bitsPerPixel) / 8);

    const recon = new Uint8Array(height * stride);
    let inOff = 0;
    for (let y = 0; y < height; y++) {
      const ftype = raw[inOff++];
      const rowOff = y * stride;
      const prevOff = (y - 1) * stride;
      for (let i = 0; i < stride; i++) {
        const x = raw[inOff++];
        const a = i >= bpp ? recon[rowOff + i - bpp] : 0;
        const b = y > 0 ? recon[prevOff + i] : 0;
        const c = (y > 0 && i >= bpp) ? recon[prevOff + i - bpp] : 0;
        let v = x;
        if (ftype === 1) v = (x + a) & 0xff;
        else if (ftype === 2) v = (x + b) & 0xff;
        else if (ftype === 3) v = (x + ((a + b) >> 1)) & 0xff;
        else if (ftype === 4) v = (x + paeth(a, b, c)) & 0xff;
        else if (ftype !== 0) throw new Error(`Unsupported PNG filter: ${ftype}`);
        recon[rowOff + i] = v;
      }
    }

    const rgba = new Uint8Array(width * height * 4);
    const trnsGray = (colorType === 0 && trns && trns.length >= 2) ? ((trns[0] << 8) | trns[1]) : -1;
    const trnsRgb = (colorType === 2 && trns && trns.length >= 6)
      ? [((trns[0] << 8) | trns[1]), ((trns[2] << 8) | trns[3]), ((trns[4] << 8) | trns[5])]
      : null;

    if (colorType === 6 && bitDepth === 8) {
      rgba.set(recon);
      return { width, height, data: rgba };
    }

    if (colorType === 0 && bitDepth === 8) {
      for (let i = 0, o = 0; i < width * height; i++, o += 4) {
        const g = recon[i];
        rgba[o] = g;
        rgba[o + 1] = g;
        rgba[o + 2] = g;
        rgba[o + 3] = (trnsGray === g) ? 0 : 255;
      }
      return { width, height, data: rgba };
    }

    if (colorType === 2 && bitDepth === 8) {
      for (let y = 0; y < height; y++) {
        const rBase = y * stride;
        for (let x = 0; x < width; x++) {
          const si = rBase + x * 3;
          const di = (y * width + x) * 4;
          const r = recon[si], g = recon[si + 1], b = recon[si + 2];
          rgba[di] = r;
          rgba[di + 1] = g;
          rgba[di + 2] = b;
          rgba[di + 3] = (trnsRgb && trnsRgb[0] === r && trnsRgb[1] === g && trnsRgb[2] === b) ? 0 : 255;
        }
      }
      return { width, height, data: rgba };
    }

    if (colorType === 4 && bitDepth === 8) {
      for (let i = 0, o = 0; i < width * height; i++, o += 4) {
        const g = recon[i * 2];
        rgba[o] = g;
        rgba[o + 1] = g;
        rgba[o + 2] = g;
        rgba[o + 3] = recon[i * 2 + 1];
      }
      return { width, height, data: rgba };
    }

    if (colorType === 3) {
      if (!palette) throw new Error("Indexed PNG missing PLTE");
      const mask = (1 << bitDepth) - 1;
      for (let y = 0; y < height; y++) {
        const rBase = y * stride;
        for (let x = 0; x < width; x++) {
          const bitIdx = x * bitDepth;
          const byteVal = recon[rBase + (bitIdx >> 3)];
          const shift = 8 - bitDepth - (bitIdx & 7);
          const idx = (byteVal >> shift) & mask;
          const pi = idx * 3;
          const di = (y * width + x) * 4;
          rgba[di] = palette[pi] || 0;
          rgba[di + 1] = palette[pi + 1] || 0;
          rgba[di + 2] = palette[pi + 2] || 0;
          rgba[di + 3] = (trns && idx < trns.length) ? trns[idx] : 255;
        }
      }
      return { width, height, data: rgba };
    }

    if (bitDepth === 16) {
      for (let y = 0; y < height; y++) {
        const rBase = y * stride;
        for (let x = 0; x < width; x++) {
          const si = rBase + x * ch * 2;
          const di = (y * width + x) * 4;
          if (colorType === 6) {
            rgba[di] = recon[si];
            rgba[di + 1] = recon[si + 2];
            rgba[di + 2] = recon[si + 4];
            rgba[di + 3] = recon[si + 6];
          } else if (colorType === 2) {
            const r16 = (recon[si] << 8) | recon[si + 1];
            const g16 = (recon[si + 2] << 8) | recon[si + 3];
            const b16 = (recon[si + 4] << 8) | recon[si + 5];
            rgba[di] = recon[si];
            rgba[di + 1] = recon[si + 2];
            rgba[di + 2] = recon[si + 4];
            rgba[di + 3] = (trnsRgb && trnsRgb[0] === r16 && trnsRgb[1] === g16 && trnsRgb[2] === b16) ? 0 : 255;
          } else if (colorType === 4) {
            rgba[di] = rgba[di + 1] = rgba[di + 2] = recon[si];
            rgba[di + 3] = recon[si + 2];
          } else if (colorType === 0) {
            const g16 = (recon[si] << 8) | recon[si + 1];
            rgba[di] = rgba[di + 1] = rgba[di + 2] = recon[si];
            rgba[di + 3] = (trnsGray === g16) ? 0 : 255;
          }
        }
      }
      return { width, height, data: rgba };
    }

    throw new Error(`Unsupported PNG bitDepth=${bitDepth}, colorType=${colorType}`);
  }

  function makeChunk(tag, data) {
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

  async function encodePng(width, height, rgba) {
    const rowBytes = width * 4;
    const raw = new Uint8Array(height * (1 + rowBytes));
    // Sub filter (type 1) gives good compression on 2048x2048 car skins while staying fast and lossless.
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
    const idatData = await deflateZlib(raw);
    const ihdr = new Uint8Array(13);
    writeU32BE(ihdr, 0, width);
    writeU32BE(ihdr, 4, height);
    ihdr[8] = 8; // bit depth
    ihdr[9] = 6; // RGBA
    ihdr[10] = 0;
    ihdr[11] = 0;
    ihdr[12] = 0;

    const cIHDR = makeChunk("IHDR", ihdr);
    const cIDAT = makeChunk("IDAT", idatData);
    const cIEND = makeChunk("IEND", new Uint8Array(0));

    const out = new Uint8Array(PNG_SIG.length + cIHDR.length + cIDAT.length + cIEND.length);
    let off = 0;
    out.set(PNG_SIG, off); off += PNG_SIG.length;
    out.set(cIHDR, off); off += cIHDR.length;
    out.set(cIDAT, off); off += cIDAT.length;
    out.set(cIEND, off);
    return out;
  }

  return {
    decodePng,
    encodePng,
    inflateZlib,
    deflateZlib,
  };
});
