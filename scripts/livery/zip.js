// Zero-dependency deterministic STORE ZIP builder (UMD for Bun/Node and Browser).
// Uses compression method 0 (STORE) and a fixed DOS timestamp so CLI and Browser output byte-identical ZIPs.
(function (root, factory) {
  if (typeof module === "object" && module.exports) {
    module.exports = factory();
  } else {
    root.TeslaLiveryZip = factory();
  }
})(typeof globalThis !== "undefined" ? globalThis : this, function () {
  "use strict";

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

  // Deterministic DOS timestamp: 2026-01-01 00:00:00
  const FIXED_DOS_TIME = 0x0000;
  const FIXED_DOS_DATE = 0x5c21;
  const UTF8_FLAG = 0x0800;

  function normalizeZipPath(p) {
    return String(p || "")
      .replace(/\\/g, "/")
      .replace(/^\/+/, "");
  }

  function buildZip(entries) {
    const encoder = new TextEncoder();
    const prepared = [];
    let totalLocalSize = 0;
    let totalCentralSize = 0;

    for (let i = 0; i < entries.length; i++) {
      const e = entries[i];
      const nameStr = normalizeZipPath(e.path);
      if (!nameStr) {
        throw new Error(`ZIP entry at index ${i} has an empty path`);
      }
      const nameBytes = encoder.encode(nameStr);
      const data = e.data instanceof Uint8Array ? e.data : new Uint8Array(e.data);
      const crc = crc32(data);
      const localHeaderLen = 30 + nameBytes.length;
      const centralHeaderLen = 46 + nameBytes.length;

      prepared.push({
        nameBytes,
        data,
        crc,
        localOffset: totalLocalSize,
      });

      totalLocalSize += localHeaderLen + data.length;
      totalCentralSize += centralHeaderLen;
    }

    const eocdSize = 22;
    const out = new Uint8Array(totalLocalSize + totalCentralSize + eocdSize);
    let off = 0;

    // Local File Headers + File Data
    for (let i = 0; i < prepared.length; i++) {
      const p = prepared[i];
      writeU32LE(out, off, 0x04034b50); // Local file header signature
      writeU16LE(out, off + 4, 20); // Version needed to extract (2.0)
      writeU16LE(out, off + 6, UTF8_FLAG);
      writeU16LE(out, off + 8, 0); // Compression method: 0 = STORE
      writeU16LE(out, off + 10, FIXED_DOS_TIME);
      writeU16LE(out, off + 12, FIXED_DOS_DATE);
      writeU32LE(out, off + 14, p.crc);
      writeU32LE(out, off + 18, p.data.length);
      writeU32LE(out, off + 22, p.data.length);
      writeU16LE(out, off + 26, p.nameBytes.length);
      writeU16LE(out, off + 28, 0); // Extra field length
      out.set(p.nameBytes, off + 30);
      off += 30 + p.nameBytes.length;
      out.set(p.data, off);
      off += p.data.length;
    }

    const centralOffset = off;

    // Central Directory File Headers
    for (let i = 0; i < prepared.length; i++) {
      const p = prepared[i];
      writeU32LE(out, off, 0x02014b50); // Central directory header signature
      writeU16LE(out, off + 4, 20); // Version made by
      writeU16LE(out, off + 6, 20); // Version needed to extract
      writeU16LE(out, off + 8, UTF8_FLAG);
      writeU16LE(out, off + 10, 0); // Compression method: 0 = STORE
      writeU16LE(out, off + 12, FIXED_DOS_TIME);
      writeU16LE(out, off + 14, FIXED_DOS_DATE);
      writeU32LE(out, off + 16, p.crc);
      writeU32LE(out, off + 20, p.data.length);
      writeU32LE(out, off + 24, p.data.length);
      writeU16LE(out, off + 28, p.nameBytes.length);
      writeU16LE(out, off + 30, 0); // Extra field length
      writeU16LE(out, off + 32, 0); // File comment length
      writeU16LE(out, off + 34, 0); // Disk number start
      writeU16LE(out, off + 36, 0); // Internal file attributes
      writeU32LE(out, off + 38, 0); // External file attributes
      writeU32LE(out, off + 42, p.localOffset);
      out.set(p.nameBytes, off + 46);
      off += 46 + p.nameBytes.length;
    }

    // End of Central Directory Record
    writeU32LE(out, off, 0x06054b50);
    writeU16LE(out, off + 4, 0); // Number of this disk
    writeU16LE(out, off + 6, 0); // Disk where central directory starts
    writeU16LE(out, off + 8, prepared.length);
    writeU16LE(out, off + 10, prepared.length);
    writeU32LE(out, off + 12, totalCentralSize);
    writeU32LE(out, off + 16, centralOffset);
    writeU16LE(out, off + 20, 0); // Comment length

    return out;
  }

  return {
    crc32,
    buildZip,
  };
});
