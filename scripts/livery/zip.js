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

  function readU16LE(buf, off) {
    return buf[off] | (buf[off + 1] << 8);
  }

  function readU32LE(buf, off) {
    return (buf[off] | (buf[off + 1] << 8) | (buf[off + 2] << 16) | (buf[off + 3] << 24)) >>> 0;
  }

  const MAX_ENTRIES = 2000;
  const MAX_ENTRY_BYTES = 64 * 1024 * 1024;
  const MAX_TOTAL_BYTES = 256 * 1024 * 1024;
  const _utf8Strict = new TextDecoder("utf-8", { fatal: true });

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

  function corrupt(name, detail) {
    throw Object.assign(new Error(`Corrupt ZIP entry "${name}": ${detail}`), { code: "zipCorrupt", params: { name } });
  }

  async function inflateRaw(compBytes, maxBytes) {
    const nz = getNodeZlib();
    if (nz) {
      try {
        return new Uint8Array(nz.inflateRawSync(compBytes, { maxOutputLength: maxBytes }));
      } catch (err) {
        if (err && (err.code === "ERR_BUFFER_TOO_LARGE" || /maxOutputLength|larger than/i.test(err.message || ""))) {
          throw Object.assign(new Error("ZIP entry exceeds size limit"), { code: "zipTooBig" });
        }
        throw err;
      }
    }
    if (typeof DecompressionStream === "undefined") {
      throw Object.assign(new Error("No raw deflate support available"), { code: "browserTooOld" });
    }
    let ds;
    try {
      ds = new DecompressionStream("deflate-raw");
    } catch (_) {
      throw Object.assign(new Error("Browser lacks DecompressionStream(deflate-raw) support"), { code: "browserTooOld" });
    }
    const writer = ds.writable.getWriter();
    const writePromise = writer.write(compBytes).then(() => writer.close());
    writePromise.catch(() => {});
    const reader = ds.readable.getReader();
    const chunks = [];
    let total = 0;
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > maxBytes) {
        await reader.cancel().catch(() => {});
        throw Object.assign(new Error("ZIP entry exceeds size limit"), { code: "zipTooBig" });
      }
      chunks.push(value);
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

  function toUint8Array(bytes) {
    if (bytes instanceof Uint8Array) return bytes;
    if (bytes instanceof ArrayBuffer) return new Uint8Array(bytes);
    if (ArrayBuffer.isView(bytes)) return new Uint8Array(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    if (bytes && typeof bytes.length === "number") return new Uint8Array(bytes);
    throw Object.assign(new Error("Not a ZIP archive"), { code: "zipNotZip" });
  }

  async function readZip(bytes) {
    const u8 = toUint8Array(bytes);
    if (u8.length < 22) {
      throw Object.assign(new Error("Not a ZIP archive (too short for EOCD)"), { code: "zipNotZip" });
    }
    const minOff = Math.max(0, u8.length - 22 - 65535);
    let eocdOff = -1;
    for (let i = u8.length - 22; i >= minOff; i--) {
      if (readU32LE(u8, i) === 0x06054b50 && readU16LE(u8, i + 20) === u8.length - i - 22) {
        eocdOff = i;
        break;
      }
    }
    if (eocdOff < 0) {
      throw Object.assign(new Error("Not a ZIP archive (EOCD not found)"), { code: "zipNotZip" });
    }

    const diskNum = readU16LE(u8, eocdOff + 4);
    const cdDisk = readU16LE(u8, eocdOff + 6);
    const diskEntries = readU16LE(u8, eocdOff + 8);
    const totalEntries = readU16LE(u8, eocdOff + 10);
    const cdSize = readU32LE(u8, eocdOff + 12);
    const cdOffset = readU32LE(u8, eocdOff + 16);

    if (
      diskEntries === 0xffff ||
      totalEntries === 0xffff ||
      cdSize === 0xffffffff ||
      cdOffset === 0xffffffff ||
      (eocdOff >= 20 && readU32LE(u8, eocdOff - 20) === 0x07064b50)
    ) {
      throw Object.assign(new Error("ZIP64 archives are not supported"), { code: "zipUnsupported" });
    }
    if (diskNum !== 0 || cdDisk !== 0 || diskEntries !== totalEntries) {
      throw Object.assign(new Error("Multi-disk ZIP archives are not supported"), { code: "zipUnsupported" });
    }
    if (totalEntries > MAX_ENTRIES) {
      throw Object.assign(new Error(`ZIP has too many entries (${totalEntries} > ${MAX_ENTRIES})`), { code: "zipTooBig" });
    }
    if (cdOffset + cdSize > eocdOff) {
      corrupt("", "central directory out of bounds");
    }

    const out = [];
    const cdEnd = cdOffset + cdSize;
    let pos = cdOffset;
    let totalBytes = 0;

    for (let i = 0; i < totalEntries; i++) {
      if (pos + 46 > cdEnd || readU32LE(u8, pos) !== 0x02014b50) {
        corrupt("", "bad central directory entry");
      }
      const flags = readU16LE(u8, pos + 8);
      const method = readU16LE(u8, pos + 10);
      const crc = readU32LE(u8, pos + 16);
      const compSize = readU32LE(u8, pos + 20);
      const uncompSize = readU32LE(u8, pos + 24);
      const nameLen = readU16LE(u8, pos + 28);
      const extraLen = readU16LE(u8, pos + 30);
      const commentLen = readU16LE(u8, pos + 32);
      const diskStart = readU16LE(u8, pos + 34);
      const localOff = readU32LE(u8, pos + 42);

      if (pos + 46 + nameLen + extraLen + commentLen > cdEnd) {
        corrupt("", "central directory entry truncated");
      }

      let name;
      try {
        // strict: a name in a legacy code page (Big5, CP437) would come back as mojibake and be written back that way
        name = _utf8Strict.decode(u8.subarray(pos + 46, pos + 46 + nameLen)).replace(/\\/g, "/");
      } catch {
        throw Object.assign(new Error("ZIP file names must be UTF-8"), { code: "zipUnsupported" });
      }
      pos += 46 + nameLen + extraLen + commentLen;

      if ((flags & 0x0001) !== 0 || (flags & 0x0040) !== 0) {
        throw Object.assign(new Error("Encrypted ZIP entries are not supported"), { code: "zipUnsupported" });
      }
      if (diskStart !== 0) {
        throw Object.assign(new Error("Multi-disk ZIP entries are not supported"), { code: "zipUnsupported" });
      }
      if (compSize === 0xffffffff || uncompSize === 0xffffffff || localOff === 0xffffffff) {
        throw Object.assign(new Error("ZIP64 entries are not supported"), { code: "zipUnsupported" });
      }
      if (method !== 0 && method !== 8) {
        throw Object.assign(new Error(`Unsupported ZIP compression method: ${method}`), { code: "zipUnsupported" });
      }

      if (!name || name.includes("\0") || name.startsWith("/") || /^[A-Za-z]:/.test(name) || name.split("/").includes("..")) {
        corrupt(name, "unsafe path");
      }
      if (name.endsWith("/")) {
        continue;
      }

      if (uncompSize > MAX_ENTRY_BYTES || totalBytes + uncompSize > MAX_TOTAL_BYTES) {
        throw Object.assign(new Error("ZIP contents exceed size limit"), { code: "zipTooBig" });
      }

      if (localOff + 30 > cdOffset || readU32LE(u8, localOff) !== 0x04034b50) {
        corrupt(name, "bad local header");
      }
      const localFlags = readU16LE(u8, localOff + 6);
      if ((localFlags & 0x0001) !== 0 || (localFlags & 0x0040) !== 0) {
        throw Object.assign(new Error("Encrypted ZIP entries are not supported"), { code: "zipUnsupported" });
      }
      const localNameLen = readU16LE(u8, localOff + 26);
      const localExtraLen = readU16LE(u8, localOff + 28);
      const dataStart = localOff + 30 + localNameLen + localExtraLen;
      const dataEnd = dataStart + compSize;
      if (dataStart > cdOffset || dataEnd > cdOffset) {
        corrupt(name, "data out of bounds");
      }

      let data;
      if (method === 0) {
        if (compSize !== uncompSize) {
          corrupt(name, "stored size mismatch");
        }
        data = u8.slice(dataStart, dataEnd);
      } else {
        try {
          data = await inflateRaw(u8.subarray(dataStart, dataEnd), MAX_ENTRY_BYTES);
        } catch (err) {
          if (err && (err.code === "browserTooOld" || err.code === "zipTooBig")) {
            throw err;
          }
          corrupt(name, err && err.message ? err.message : "deflate error");
        }
      }

      if (data.length > MAX_ENTRY_BYTES || totalBytes + data.length > MAX_TOTAL_BYTES) {
        throw Object.assign(new Error("ZIP contents exceed size limit"), { code: "zipTooBig" });
      }
      if (data.length !== uncompSize) {
        corrupt(name, "uncompressed size mismatch");
      }
      if (crc32(data) !== crc) {
        corrupt(name, "CRC32 mismatch");
      }

      totalBytes += data.length;
      out.push({ name, bytes: data });
    }

    return out;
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
    readZip,
  };
});
