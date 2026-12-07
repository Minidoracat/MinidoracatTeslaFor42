#!/usr/bin/env bun
"use strict";

const assert = require("node:assert/strict");
const path = require("node:path");
const zlib = require("node:zlib");

const root = path.resolve(__dirname, "..", "..");
const png = require(path.join(root, "scripts", "livery", "png.js"));

const PNG_SIG = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function makeChunk(tag, data) {
  const b = Buffer.alloc(12 + data.length);
  b.writeUInt32BE(data.length, 0);
  b.write(tag, 4, 4, "ascii");
  data.copy(b, 8);
  b.writeUInt32BE(crc32(b.subarray(4, 8 + data.length)), 8 + data.length);
  return b;
}

function build16BitPng(width, height, colorType, pixels16, trns16) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 16; // bitDepth = 16
  ihdr[9] = colorType;

  const ch = colorType === 2 ? 3 : 1;
  const rowBytes = width * ch * 2;
  const raw = Buffer.alloc(height * (1 + rowBytes));
  for (let y = 0; y < height; y++) {
    const rOff = y * (1 + rowBytes);
    raw[rOff] = 0;
    for (let x = 0; x < width; x++) {
      for (let c = 0; c < ch; c++) {
        const v = pixels16[(y * width + x) * ch + c];
        raw.writeUInt16BE(v, rOff + 1 + (x * ch + c) * 2);
      }
    }
  }

  const trnsBuf = Buffer.alloc(trns16.length * 2);
  for (let i = 0; i < trns16.length; i++) {
    trnsBuf.writeUInt16BE(trns16[i], i * 2);
  }

  return Buffer.concat([
    PNG_SIG,
    makeChunk("IHDR", ihdr),
    makeChunk("tRNS", trnsBuf),
    makeChunk("IDAT", zlib.deflateSync(raw)),
    makeChunk("IEND", Buffer.alloc(0)),
  ]);
}

(async () => {
  // 1) 16-bit RGB (colorType=2) + tRNS:
  // Pixel 0: exact tRNS match -> alpha must be 0
  // Pixel 1: differs ONLY in low byte of R -> alpha must be 255
  // Pixel 2: completely different -> alpha must be 255
  const rgbBuf = build16BitPng(
    3, 1, 2,
    [
      0x1234, 0x5678, 0x9abc,
      0x1235, 0x5678, 0x9abc,
      0xaa00, 0xbb00, 0xcc00,
    ],
    [0x1234, 0x5678, 0x9abc]
  );
  const decRgb = await png.decodePng(rgbBuf);
  assert.equal(decRgb.data[0 * 4 + 3], 0, "16-bit RGB exact tRNS match must have alpha=0");
  assert.equal(decRgb.data[1 * 4 + 3], 255, "16-bit RGB differing only in low byte must have alpha=255");
  assert.equal(decRgb.data[2 * 4 + 3], 255, "16-bit RGB non-matching pixel must have alpha=255");

  // 2) 16-bit Grayscale (colorType=0) + tRNS:
  const grayBuf = build16BitPng(2, 1, 0, [0x4210, 0x4211], [0x4210]);
  const decGray = await png.decodePng(grayBuf);
  assert.equal(decGray.data[0 * 4 + 3], 0, "16-bit Gray exact tRNS match must have alpha=0");
  assert.equal(decGray.data[1 * 4 + 3], 255, "16-bit Gray differing only in low byte must have alpha=255");

  console.log("PASS: 16-bit RGB and Grayscale tRNS key matching verified");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
