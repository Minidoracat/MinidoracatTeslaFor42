#!/usr/bin/env bun
// Tutorial pages (scripts/livery/tutorial.html + docs/livery/TUTORIAL*.md) as bundle_html.js builds them.
"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..", "..");
const dir = path.join(root, "scripts", "livery");
const { writeTutorialPages, TUTORIALS } = require(path.join(dir, "bundle_html.js"));
const { DICT } = require(path.join(dir, "i18n.js"));
const tool = fs.readFileSync(path.join(dir, "index.html"), "utf8");
const template = fs.readFileSync(path.join(dir, "tutorial.html"), "utf8");

// 1) the template takes its colors from the tool's variables only
assert(!/#[0-9a-f]{3,8}\b|rgba?\(|hsla?\(/i.test(template), "tutorial.html must use the tool's variables, not color literals");
for (const m of template.matchAll(/var\((--[\w-]+)\)/g)) {
  assert(tool.includes(`${m[1]}:`), `tutorial.html uses ${m[1]}, which index.html does not define`);
}
assert(template.includes('"teslaLiveryTheme"'), "tutorial.html must read the theme the tool saved");

// 2) the built pages
const out = path.join(root, "temp", "livery-checks", "tutorial-site");
fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });
writeTutorialPages(out, tool);
const pages = TUTORIALS.map((t) => t.page);
for (const tut of TUTORIALS) {
  const html = fs.readFileSync(path.join(out, tut.page), "utf8");
  assert(!/@@\w+@@/.test(html), `${tut.page}: unfilled field`);
  assert(html.includes(`<html lang="${tut.lang}">`), `${tut.page}: lang`);
  assert(html.includes("--bg:") && html.includes('[data-theme="light"]'), `${tut.page}: the tool's stylesheet is missing`);
  assert(/<h2>/.test(html) && /<img /.test(html), `${tut.page}: the guide was not rendered`);
  const refs = [...html.matchAll(/(?:href|src|value)="([^"]+)"/g)].map((m) => m[1]);
  for (const ref of refs) {
    if (/^https?:/.test(ref)) continue;
    assert(!/\.md(#|$)/.test(ref), `${tut.page}: ${ref} is a link into the repository, not the site`);
    if (ref === "index.html" || !/[./]/.test(ref)) continue; // the tool page (not built here); option values of the theme menu
    assert(fs.existsSync(path.join(out, ref.split("#")[0])), `${tut.page}: ${ref} is not in the site`);
  }
  for (const p of pages) assert(refs.includes(p), `${tut.page}: no way to ${p}`);
}

// 3) the tool links to pages that exist
for (const [code, table] of Object.entries(DICT)) {
  assert(pages.includes(table["footer.tutorialUrl"].split("/").pop()), `${code} footer.tutorialUrl is not a tutorial page`);
}

console.log(`PASS: ${pages.length} tutorial pages`);
