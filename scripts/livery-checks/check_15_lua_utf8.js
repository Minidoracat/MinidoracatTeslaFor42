#!/usr/bin/env bun
"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..", "..");
const packgen = require(path.join(root, "scripts", "livery", "packgen.js"));
const work = path.join(root, "temp", "livery-checks", "_work_15");
fs.rmSync(work, { recursive: true, force: true });
fs.mkdirSync(work, { recursive: true });

// Simulate Kahlua LexState.readString:
// Reads raw chars from Lua literal source, drops high bits ((byte)c -> c & 0xff),
// interprets \ddd (up to 3 decimal digits), \r, \n, \t, \\, \", \', then decodes accumulated bytes as UTF-8.
function kahluaDecodeLuaLiteral(literalContent) {
  const bytes = [];
  for (let i = 0; i < literalContent.length; i++) {
    const ch = literalContent.charCodeAt(i) & 0xff;
    if (ch === 0x5c /* \ */ && i + 1 < literalContent.length) {
      const nxt = literalContent.charCodeAt(i + 1) & 0xff;
      if (nxt === 0x6e /* n */) { bytes.push(0x0a); i++; continue; }
      if (nxt === 0x72 /* r */) { bytes.push(0x0d); i++; continue; }
      if (nxt === 0x74 /* t */) { bytes.push(0x09); i++; continue; }
      if (nxt === 0x5c || nxt === 0x22 || nxt === 0x27) { bytes.push(nxt); i++; continue; }
      if (nxt >= 0x30 && nxt <= 0x39) {
        let j = i + 1;
        let val = 0;
        let digits = 0;
        while (j < literalContent.length && digits < 3) {
          const d = literalContent.charCodeAt(j) & 0xff;
          if (d < 0x30 || d > 0x39) break;
          val = val * 10 + (d - 0x30);
          j++;
          digits++;
        }
        bytes.push(val & 0xff);
        i = j - 1;
        continue;
      }
    }
    bytes.push(ch);
  }
  return new TextDecoder("utf-8", { fatal: true }).decode(new Uint8Array(bytes));
}

const dummyPng = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10, 0, 0]);
const cases = [
  { suffix: "Zh", name: "都市迷彩" },
  { suffix: "Ja", name: "パトカー" },
  { suffix: "Accent", name: 'Café "A"\\B' },
  { suffix: "Ascii", name: "Urban Camo 123" },
  { suffix: "Ctrl", name: "A\tB\x07C5" }, // also checks 3-digit padding so \007 followed by 5 stays 7 + '5', not \75
];

// 1) Check escapeLuaString / unescapeLuaString round-trip if exported, and always check buildPackFiles + parseExistingPackTexts
if (typeof packgen.escapeLuaString === "function" && typeof packgen.unescapeLuaString === "function") {
  for (const c of cases) {
    const esc = packgen.escapeLuaString(c.name);
    assert.equal(packgen.unescapeLuaString(esc), c.name, `round-trip mismatch for ${c.name}`);
  }
}

const built = packgen.buildPackFiles({
  modId: "Utf8Pack",
  modName: "都市外裝包",
  description: "日本語・中文説明",
  entries: cases.map((c) => ({
    car: "cybertruck",
    suffix: c.suffix,
    name: c.name,
    uv: 1,
    hsv: { h: 0.5, s: 0.5, v: 0.5 },
    pngBytes: dummyPng,
  })),
});

const dec = new TextDecoder("utf-8");
const luaText = dec.decode(built.files.find((f) => f.path.endsWith("/Liveries.lua")).data);
const readmeText = dec.decode(built.files.find((f) => f.path === "README.txt").data);
const modInfoText = dec.decode(built.files.find((f) => f.path === "42/mod.info").data);
const scriptText = dec.decode(built.files.find((f) => f.path.endsWith("/Utf8Pack.txt")).data);

// Liveries.lua must contain only ASCII bytes
for (let i = 0; i < luaText.length; i++) {
  const code = luaText.charCodeAt(i);
  assert(code <= 127, `Non-ASCII character (code=${code}) found in Liveries.lua at index ${i}`);
}

// Specific check: 「都」 -> \233\131\189
assert(luaText.includes("\\233\\131\\189"), 'Expected "都" to be escaped as \\233\\131\\189 in Liveries.lua');

// README.txt and mod.info keep UTF-8 directly
assert(readmeText.includes("都市迷彩") && readmeText.includes("パトカー"), "README.txt must keep raw UTF-8");
assert(modInfoText.includes("都市外裝包") && modInfoText.includes("日本語・中文説明"), "mod.info must keep raw UTF-8");

// Kahlua simulation on every name = "..." literal in Liveries.lua
const nameMatches = [...luaText.matchAll(/\bname\s*=\s*"((?:[^"\\]|\\.)*)"/g)].map((m) => m[1]);
assert.equal(nameMatches.length, cases.length);
for (let i = 0; i < cases.length; i++) {
  const kahluaDecoded = kahluaDecodeLuaLiteral(nameMatches[i]);
  assert.equal(kahluaDecoded, cases[i].name, `Kahlua simulation failed for ${cases[i].suffix}`);
}

// parseExistingPackTexts + verifyLosslessExistingPack must round-trip all entries
const parsed = packgen.parseExistingPackTexts(modInfoText, luaText, scriptText);
assert.deepEqual(
  parsed.entries.map((e) => e.name),
  cases.map((c) => c.name),
  "parseExistingPackTexts did not round-trip entry names"
);
packgen.verifyLosslessExistingPack(parsed, luaText, scriptText);

// CLI end-to-end: create with Chinese name, then append with Japanese name
const modDir = path.join(work, "mod");
function runBake(args) {
  return spawnSync("bun", [path.join(root, "scripts", "livery", "bake.js"), ...args], {
    cwd: root,
    encoding: "utf8",
  });
}

let r = runBake([
  "--car", "model_y",
  "--pack", path.join(root, "temp", "livery-packs", "model_y"),
  "--mod", modDir,
  "--mod-id", "Utf8CliPack",
  "--mod-name", "測試包",
  "--id", "Urban",
  "--name", "都市迷彩",
]);
assert.equal(r.status, 0, `First bake failed: ${r.stderr || r.stdout}`);

r = runBake([
  "--car", "cybertruck",
  "--pack", path.join(root, "temp", "livery-packs", "cybertruck"),
  "--mod", modDir,
  "--id", "Patrol",
  "--name", "パトカー",
]);
assert.equal(r.status, 0, `Append bake failed: ${r.stderr || r.stdout}`);

const cliLua = fs.readFileSync(path.join(modDir, "42", "media", "lua", "shared", "Utf8CliPack", "Liveries.lua"), "utf8");
const cliLiterals = [...cliLua.matchAll(/\bname\s*=\s*"((?:[^"\\]|\\.)*)"/g)].map((m) => m[1]);
assert.deepEqual(cliLiterals.map(kahluaDecodeLuaLiteral), ["都市迷彩", "パトカー"]);

console.log("PASS: Lua UTF-8 \\ddd escaping, control chars, Kahlua decoding, and lossless append verified");
