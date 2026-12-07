#!/usr/bin/env bun
// Regression checks of the livery tool (scripts/livery/): `bun scripts/livery-checks/run.js`.
// They bake with the car packs in temp/livery-packs (scripts/livery/export_pack.py makes them): without them, SKIP.
const fs = require("fs");
const path = require("path");
const { spawnSync } = require("child_process");

const root = path.resolve(__dirname, "..", "..");
if (!fs.existsSync(path.join(root, "temp", "livery-packs", "cybertruck", "meta.json"))) {
  console.log("livery tool checks SKIP (no temp/livery-packs: run scripts/livery/export_pack.py first)");
  process.exit(0);
}
fs.mkdirSync(path.join(root, "temp", "livery-checks"), { recursive: true });
let failed = 0;
for (const f of fs.readdirSync(__dirname).filter((n) => /^check_.*\.js$/.test(n)).sort()) {
  const r = spawnSync(process.execPath, [path.join(__dirname, f)], { cwd: root, encoding: "utf8" });
  if (r.status !== 0) failed++;
  console.log(`${r.status === 0 ? "PASS" : "FAIL"}  ${f}`);
  if (r.status !== 0) console.log((r.stdout + r.stderr).trim().split("\n").slice(-12).join("\n"));
}
console.log(failed ? `${failed} failed` : "all passed");
process.exit(failed ? 1 : 0);
