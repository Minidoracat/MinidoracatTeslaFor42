#!/usr/bin/env bun
// Page language tables (scripts/livery/i18n.js) against index.html and the error codes of packgen.js / png.js / zip.js.
"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..", "..");
const dir = path.join(root, "scripts", "livery");
const read = (f) => fs.readFileSync(path.join(dir, f), "utf8");
const i18n = require(path.join(dir, "i18n.js"));
const packgen = require(path.join(dir, "packgen.js"));
const pngLib = require(path.join(dir, "png.js"));
const zipLib = require(path.join(dir, "zip.js"));
const html = read("index.html");
const i18nSrc = read("i18n.js");
const { DICT } = i18n;
const en = DICT.en;
const own = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
const holes = (s) => new Set([...s.matchAll(/\{(\w+)\}/g)].map((m) => m[1]));
const sameSet = (a, b) => a.size === b.size && [...a].every((x) => b.has(x));

// 1) the 12 page languages, each with a table
const CODES = ["en", "zh-Hant", "zh-Hans", "ja", "ko", "ru", "es", "pt", "tr", "fr", "pl", "de"];
assert.deepEqual(i18n.LANGS.map((l) => l[0]), CODES, "LANGS must be exactly the 12 page languages");
assert.deepEqual(Object.keys(DICT).sort(), [...CODES].sort(), "DICT languages must match LANGS");

// 2) same keys and placeholders as English, no empty text, and non-en must not copy English verbatim
const SAME_AS_EN_ALLOW = new Set([
  "step.s1Summary",     // "{car} · {base} · {finish}"
  "status.error",       // "{msg}"
  "footer.tutorialUrl", // localized only for languages with dedicated tutorial pages
]);
const enKeys = new Set(Object.keys(en));
for (const code of CODES) {
  const table = DICT[code];
  const keys = new Set(Object.keys(table));
  assert.deepEqual([...enKeys].filter((k) => !keys.has(k)), [], `${code}: keys missing`);
  assert.deepEqual([...keys].filter((k) => !enKeys.has(k)), [], `${code}: keys English does not have`);
  for (const k of keys) {
    assert(typeof table[k] === "string" && table[k].trim(), `${code} ${k}: empty`);
    assert(sameSet(holes(table[k]), holes(en[k])), `${code} ${k}: placeholders differ from English`);
    if (code !== "en" && !SAME_AS_EN_ALLOW.has(k)) {
      assert.notEqual(table[k], en[k], `${code} ${k}: copied English verbatim`);
    }
    // 3) text only: nothing that ends an inline <script> or reads as markup
    assert(!/<\/|<!--|<br/i.test(table[k]), `${code} ${k}: contains markup`);
  }
}
assert(!/<\/|<!--|<br/i.test(i18nSrc), "i18n.js source must not contain </, <!-- or <br (it is inlined into a <script>)");
const TUTORIAL = "https://minidoracat.github.io/MinidoracatTeslaFor42/livery/tutorial";
for (const code of CODES) {
  assert(DICT[code]["footer.tutorialUrl"].startsWith(TUTORIAL), `${code} footer.tutorialUrl must point into ${TUTORIAL}*`);
}

// 4) every key index.html names exists; 5) every English key is used
const literal = new Set();
const prefixes = new Set();
const note = (k) => (k.endsWith(".") ? prefixes : literal).add(k);
for (const src of [html, i18nSrc.slice(i18nSrc.indexOf("const own ="))]) {
  for (const re of [
    /data-i18n="([^"]+)"/g,
    /data-i18n-placeholder="([^"]+)"/g,
    /data-i18n-href="([^"]+)"/g,
    /\bt\(\s*"([^"]+)"/g,
    /\bsetText\([^,]+,\s*"([^"]+)"/g,
    /\bsetStatus\(\s*[\w.]+,\s*"([^"]+)"/g,
    /\bsetPreviewBadge\([^,]+,\s*"([^"]+)"/g,
    /(?<!\w|searchParams\.)has\(\s*"([^"]+)"/g,
  ]) {
    for (const m of src.matchAll(re)) note(m[1]);
  }
}
for (const v of ["left", "right", "top", "front", "rear"]) literal.add("view." + v);
// S3b throws packNotEmpty from index.html when dropping an existing zip onto a non-empty pack list.
const S3B_PENDING_CODES = new Set(["packNotEmpty"]);
for (const c of S3B_PENDING_CODES) literal.add("err." + c);
for (const k of literal) assert(enKeys.has(k), `index.html uses unknown key "${k}"`);
for (const p of prefixes) assert([...enKeys].some((k) => k.startsWith(p)), `no key under prefix "${p}"`);
for (const k of enKeys) {
  assert(literal.has(k) || [...prefixes].some((p) => k.startsWith(p)), `orphan key "${k}"`);
}

// 6) static keyed elements hold text only (a child element would be wiped by a switch), and it is the English text
const markup = html.slice(0, html.indexOf("<!-- BUNDLE_SCRIPTS_START -->"));
const decode = (s) => s.replace(/\s+/g, " ").trim().replace(/&amp;/g, "&");
let keyedCount = 0;
for (const m of markup.matchAll(/<(\w+)\b([^>]*?)\sdata-i18n="([^"]+)"[^>]*>/g)) {
  const close = markup.indexOf(`</${m[1]}>`, m.index + m[0].length);
  const inner = markup.slice(m.index + m[0].length, close);
  assert(!inner.includes("<"), `<${m[1]} data-i18n="${m[3]}"> must have no child elements`);
  assert.equal(decode(inner), en[m[3]], `<${m[1]} data-i18n="${m[3]}"> text differs from DICT.en`);
  keyedCount++;
}
assert(keyedCount > 20, "found too few data-i18n elements");
for (const m of markup.matchAll(/<input\b[^>]*>/g)) {
  const ph = m[0].match(/\splaceholder="([^"]*)"/);
  const key = m[0].match(/\sdata-i18n-placeholder="([^"]+)"/);
  if (key) assert.equal(decode(ph[1]), en[key[1]], `placeholder of ${key[1]} differs from DICT.en`);
}
for (const m of markup.matchAll(/<a\b[^>]*\sdata-i18n-href="([^"]+)"[^>]*>/g)) {
  assert.equal(m[0].match(/\shref="([^"]*)"/)[1], en[m[1]], `href of ${m[1]} differs from DICT.en`);
}

// 6b) static text outside keyed elements stays untranslated on purpose: only these technical strings
const UNKEYED = ["h = -, s = -, v = -", "Vehicle ID: -", "CC BY-NC 4.0:", "CREDITS.md", "1", "2", "3"];
const unkeyed = markup
  .replace(/<!--[\s\S]*?-->|<(style|script|title)\b[\s\S]*?<\/\1>/g, "")
  .replace(/<(\w+)\b[^>]*\sdata-i18n="[^"]+"[^>]*>[^<]*<\/\1>/g, "")
  .split(/<[^>]*>/)
  .map(decode)
  .filter(Boolean);
assert.deepEqual(unkeyed.filter((s) => !UNKEYED.includes(s)), [], "index.html: visible text outside data-i18n elements");

// 7) no HTML insertion anywhere the page writes text
for (const [name, src] of [["index.html", html], ["i18n.js", i18nSrc]]) {
  assert(!/innerHTML\s*(?:\+=|=(?!\s*(?:""|'')))/.test(src), `${name}: non-empty innerHTML assignment`);
  assert(!/insertAdjacentHTML|outerHTML|document\.write/.test(src), `${name}: HTML insertion`);
}

// 8) error codes and err.* keys match one to one; codes keep the English message and read in every language
const codes = new Set(S3B_PENDING_CODES);
for (const f of ["packgen.js", "png.js", "zip.js", "index.html"]) {
  const src = read(f);
  for (const m of src.matchAll(/\bcode: "(\w+)"/g)) codes.add(m[1]);
  for (const m of src.matchAll(/checkForbiddenIdSubstrings\([^)]*,\s*"(\w+)"\)/g)) codes.add(m[1]);
  for (const m of src.matchAll(/validateSingleLine\([^,()]+,\s*"[^"]*",\s*"(\w+)"\)/g)) codes.add(m[1]);
}
const errKeys = new Set([...enKeys].filter((k) => k.startsWith("err.")).map((k) => k.slice(4)));
assert(sameSet(codes, errKeys), `error codes ${[...codes].sort()} vs err.* keys ${[...errKeys].sort()}`);

// 8b) each code's params are exactly the placeholders of its err.* text; a code thrown from a helper
// that receives it as an argument stands for every code its callers pass
const paramChecked = new Set(S3B_PENDING_CODES);
for (const f of ["packgen.js", "png.js", "zip.js", "index.html"]) {
  const src = read(f);
  for (const m of src.matchAll(/\{\s*code(?::\s*"(\w+)")?\s*(?:,\s*params:\s*\{([^{}]*)\})?,?\s*\}/g)) {
    let siteCodes = [m[1]];
    if (!m[1]) {
      const fn = [...src.slice(0, m.index).matchAll(/\bfunction (\w+)\(/g)].pop()[1];
      siteCodes = [...src.matchAll(new RegExp(`\\b${fn}\\([^()]*,\\s*"(\\w+)"\\)`, "g"))].map((c) => c[1]);
      assert(siteCodes.length, `${f}: no caller passes a code to ${fn}`);
    }
    const keys = new Set((m[2] || "").split(",").map((s) => s.trim().match(/^\w*/)[0]).filter(Boolean));
    for (const c of siteCodes) {
      assert(sameSet(keys, holes(en["err." + c])), `${f} ${c}: params {${[...keys]}} vs placeholders of err.${c}`);
      paramChecked.add(c);
    }
  }
}
assert(sameSet(paramChecked, codes), `codes without a checked throw site: ${[...codes].filter((c) => !paramChecked.has(c))}`);

// 8c) the built page loads the language tables, before the page script that uses them
const bundler = fs.readFileSync(path.join(dir, "bundle_html.js"), "utf8");
const scriptNames = JSON.parse(bundler.match(/const scriptNames = (\[[^\]]*\]);/)[1]);
const block = html.slice(html.indexOf("<!-- BUNDLE_SCRIPTS_START -->"), html.indexOf("<!-- BUNDLE_SCRIPTS_END -->"));
assert(scriptNames.includes("i18n.js"), "bundle_html.js scriptNames must include i18n.js");
assert.deepEqual(scriptNames, [...block.matchAll(/<script src="([^"]+)"><\/script>/g)].map((m) => m[1]), "bundle_html.js scriptNames must match the scripts index.html loads");
assert(html.indexOf("<!-- BUNDLE_SCRIPTS_END -->") < html.indexOf("const i18n = window.TeslaLiveryI18n"), "the page script must come after the bundled scripts");

// 8d) light and dark define the same variables, every variable the page reads is defined, and no other CSS
// (rules or style attributes) names a color: a literal there would look the same in both themes
const css = html.match(/<style>([\s\S]*?)<\/style>/)[1];
const themeBlock = (head) => {
  const at = css.indexOf(head);
  assert(at >= 0, `theme block missing: ${head}`);
  return css.slice(at, css.indexOf("}", at) + 1);
};
const darkBlock = themeBlock(':root, :root[data-theme="dark"] {');
const lightBlock = themeBlock(':root[data-theme="light"] {');
const defined = (b) => new Set([...b.matchAll(/(--[\w-]+)\s*:/g)].map((m) => m[1]));
const darkVars = defined(darkBlock);
const lightVars = defined(lightBlock);
assert.deepEqual([...darkVars].filter((v) => !lightVars.has(v)), [], "light theme lacks variables the dark theme defines");
assert.deepEqual([...lightVars].filter((v) => !darkVars.has(v)), [], "dark theme lacks variables the light theme defines");
const styleAttrs = [...html.matchAll(/\sstyle="([^"]*)"/g)].map((m) => m[1]);
const otherCss = [css.replace(darkBlock, "").replace(lightBlock, ""), ...styleAttrs].join("\n");
for (const m of otherCss.matchAll(/var\((--[\w-]+)\)/g)) assert(darkVars.has(m[1]), `CSS reads undefined variable ${m[1]}`);
const colorLiterals = otherCss.split("\n").filter((l) => /#[0-9a-fA-F]{3,8}(?![\w-])|\b(?:rgba?|hsla?)\(/.test(l));
assert.deepEqual(colorLiterals, [], "index.html CSS outside the two theme blocks must use variables, not color literals");

function caught(fn) {
  try { fn(); } catch (e) { return e; }
  assert.fail("expected a throw");
}
const entry = (o) => Object.assign({ car: "model_y", suffix: "Camo", name: "Urban Camo", uv: 1, hsv: { h: 0, s: 0, v: 0 }, pngBytes: new Uint8Array(8) }, o);
const triggered = [
  [caught(() => packgen.validateModId("")), "modIdRequired", "Mod ID is required"],
  [caught(() => packgen.validateModId("a b")), "modIdChars", 'Invalid Mod ID "a b": only ASCII letters, digits, and underscores ([A-Za-z0-9_]+) are allowed'],
  [caught(() => packgen.validateModId("MinidoracatTesla")), "modIdReserved", 'Invalid Mod ID "MinidoracatTesla": cannot collide with the main MOD ID'],
  [caught(() => packgen.validateModId("MyTrailer")), "modIdForbidden", 'Mod ID "MyTrailer" cannot contain "Trailer" (PZ engine treats vehicle script names containing Trailer, Burnt, or Smashed as special vehicle states)'],
  [caught(() => packgen.validateSuffix(" ")), "suffixRequired", "Livery ID suffix is required"],
  [caught(() => packgen.validateSuffix("a-b")), "suffixChars", 'Invalid livery ID suffix "a-b": only ASCII letters, digits, and underscores ([A-Za-z0-9_]+) are allowed'],
  [caught(() => packgen.validateSuffix("burntOne")), "suffixForbidden", 'Livery ID suffix "burntOne" cannot contain "Burnt" (PZ engine treats vehicle script names containing Trailer, Burnt, or Smashed as special vehicle states)'],
  [caught(() => packgen.validateEntry("MyPack", entry({ name: "" }))), "nameRequired", "Livery display name is required"],
  [caught(() => packgen.validateEntry("MyPack", entry({ car: "roadster", lightbar: true }))), "lightbarUnsupported",
    /^Lightbar is not supported for .+ yet \(no MinidoracatTesla_Lightbar_Roadster template in the main MOD; currently supported: .+\)$/],
  [caught(() => packgen.validateEntry("MyPack", entry({ car: "model_s", pushbar: true }))), "pushbarUnsupported",
    /^Push bar is not supported for .+ \(no MinidoracatTesla_PushBar_ModelS template in the main MOD; supported: .+\)$/],
  [caught(() => packgen.validateEntry("MyPack", entry({ taxiSign: true }))), "taxiSignUnsupported",
    /^Taxi sign is not supported for .+ \(no MinidoracatTesla_TaxiSign_ModelY template in the main MOD; supported: .+\)$/],
  [caught(() => packgen.validateEntry("MyPack", entry({ car: "model_3", taxiSign: true, lightbar: true }))), "taxiSignWithLightbar",
    "The taxi sign and the police lightbar sit on the same roof mount: choose one"],
  [caught(() => packgen.openPackFiles([])), "packNotFound", "No 42/mod.info found in zip"],
  [caught(() => packgen.openPackFiles([{ name: "a/42/mod.info", bytes: new Uint8Array(0) }, { name: "b/42/mod.info", bytes: new Uint8Array(0) }])), "packAmbiguous", "Multiple 42/mod.info files found in zip"],
  [caught(() => packgen.loadExistingPack((p) => p === "42/mod.info" ? new TextEncoder().encode("id=TestPack\n") : null)), "packEdited",
    /^This livery pack was edited by hand/],
];
// CLI-only messages stay codeless
assert.equal(caught(() => packgen.validateSingleLine("", "Mod name")).code, undefined, "validateSingleLine without a code must stay codeless");
for (const [err, code, message] of triggered) {
  assert.equal(err.code, code);
  if (typeof message === "string") assert.equal(err.message, message, `${code}: English message changed`);
  else assert.match(err.message, message, `${code}: English message changed`);
}

(async () => {
  const sig = [137, 80, 78, 71, 13, 10, 26, 10];
  const ihdr = new Uint8Array([...sig, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 1, 0, 0, 0, 0]);
  for (const [bytes, code, message] of [
    [new Uint8Array(16), "pngNotPng", "Invalid PNG signature"],
    [ihdr, "pngInterlaced", "Interlaced PNG is not supported"],
  ]) {
    const err = await pngLib.decodePng(bytes).then(() => null, (e) => e);
    assert(err, `${code}: expected a throw`);
    assert.equal(err.code, code);
    assert.equal(err.message, message);
    triggered.push([err, code, message]);
  }
  const zipErr = await zipLib.readZip(new Uint8Array(16)).then(() => null, (e) => e);
  assert.equal(zipErr.code, "zipNotZip");
  triggered.push([zipErr, "zipNotZip", zipErr.message]);
  for (const code of CODES) {
    i18n.setLang(code);
    for (const [err] of triggered) {
      const text = i18n.t("err." + err.code, err.params);
      assert(!text.includes("{"), `${code} err.${err.code}: placeholder left: ${text}`);
    }
    for (const k of enKeys) {
      const vars = {};
      for (const h of holes(en[k])) vars[h] = "X";
      assert(!i18n.t(k, vars).includes("{"), `${code} ${k}: placeholder left`);
    }
  }
  i18n.setLang("en");

  // 9) language choice: ?lang=, then the stored choice, then the browser's languages; nothing matching is English
  for (const [args, want] of [
    [[null, null, ["zh-TW"]], "zh-Hant"],
    [[null, null, ["zh-HK"]], "zh-Hant"],
    [[null, null, ["zh"]], "zh-Hans"],
    [[null, null, ["zh-CN"]], "zh-Hans"],
    [[null, null, ["zh-SG"]], "zh-Hans"],
    [[null, null, ["pt-BR"]], "pt"],
    [[null, null, ["es-419"]], "es"],
    [[null, null, ["xx", "ko-KR"]], "ko"],
    [[null, null, ["sv-SE"]], "en"],
    [["constructor", null, []], "en"],
    [["__proto__", "toString", []], "en"],
    [[null, null, []], "en"],
    [["ja", "de", ["fr"]], "ja"],
    [["constructor", "de", ["fr"]], "de"],
    [[null, "zh-Hant", ["fr"]], "zh-Hant"],
    [[null, null, ["fr-CA", "de"]], "fr"],
  ]) {
    assert.equal(i18n.pick(...args), want, `pick(${JSON.stringify(args)})`);
  }
  assert.equal(i18n.setLang("constructor"), "en", "setLang must refuse codes outside LANGS");

  // 10) a switch rewrites keyed text with its variables (functions computed again), and leaves raw text alone
  const makeEl = () => ({ dataset: {}, textContent: "", placeholder: "", href: "" });
  const status = makeEl();
  const fileName = makeEl();
  const input = makeEl();
  input.dataset.i18nPlaceholder = "ph.liveryName";
  let calls = 0;
  i18n.setText(status, "status.added", { id: "MyPack_ModelY_Camo", count: 2 });
  const errEl = makeEl();
  i18n.setText(errEl, "status.error", { msg: () => { calls++; return i18n.t("err.modIdRequired"); } });
  i18n.setText(fileName, "slot.empty");
  i18n.setRaw(fileName, "left.png (2048x768)");
  const link = makeEl();
  link.dataset.i18nHref = "footer.tutorialUrl";
  const els = [status, errEl, fileName, input, link];
  const byAttr = { "[data-i18n]": "i18n", "[data-i18n-placeholder]": "i18nPlaceholder", "[data-i18n-href]": "i18nHref" };
  const fakeRoot = {
    querySelectorAll: (sel) => els.filter((e) => own(e.dataset, byAttr[sel])),
  };
  assert.equal(status.textContent, "Added Base.MyPack_ModelY_Camo (2 total)");
  i18n.setLang("ja");
  i18n.apply(fakeRoot);
  assert.equal(status.textContent, DICT.ja["status.added"].replace("{id}", "MyPack_ModelY_Camo").replace("{count}", "2"));
  assert.equal(errEl.textContent, DICT.ja["err.modIdRequired"]);
  assert.equal(calls, 2, "a function variable must be computed again on a switch");
  assert.equal(fileName.textContent, "left.png (2048x768)", "setRaw text must survive a switch");
  assert.equal(input.placeholder, DICT.ja["ph.liveryName"]);
  assert.equal(link.href, DICT.ja["footer.tutorialUrl"]);
  i18n.setLang("zh-Hant");
  i18n.apply(fakeRoot);
  assert.equal(link.href, DICT["zh-Hant"]["footer.tutorialUrl"], "a switch must rewrite data-i18n-href links");
  i18n.setLang("en");

  // 11) the page language never reaches the files the tool writes
  for (const f of ["packgen.js", "core.js", "png.js", "zip.js", "bake.js"]) {
    assert(!read(f).includes("i18n"), `${f} must not depend on the page language`);
  }
  console.log(`PASS: ${CODES.length} languages x ${enKeys.size} keys, ${keyedCount} static keyed elements, ${codes.size} error codes`);
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
