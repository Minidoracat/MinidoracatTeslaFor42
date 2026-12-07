#!/usr/bin/env bun
"use strict";
// The page's push bar / taxi sign controls (index.html, run in a VM with a fake DOM): the rows show
// only for the cars that have the part and untick when hidden, the light bar and the taxi sign untick each other,
// and an added livery carries the ticked parts into the pack (flags and badges).

const assert = require("node:assert/strict");
const { bootPage } = require("./_page.js");

(async () => {
  const { api, get, i18n, tick } = await bootPage({ embedded: ["cybertruck", "model_3", "model_s"] });
  const lb = get("checkbox-lightbar"), pb = get("checkbox-pushbar"), tx = get("checkbox-taxi-sign");
  const shown = (id) => get(id).style.display !== "none";

  await api.loadCarPack("model_3");
  assert(shown("row-pushbar") && shown("row-taxi-sign"), "Model 3: push bar and taxi sign rows shown");
  tick(lb, true);
  tick(tx, true);
  assert(tx.checked && !lb.checked, "ticking the taxi sign unticks the light bar");
  tick(lb, true);
  assert(lb.checked && !tx.checked, "ticking the light bar unticks the taxi sign");
  tick(pb, true);
  tick(tx, true);
  await api.loadCarPack("model_s");
  assert(!shown("row-pushbar") && !shown("row-taxi-sign") && !pb.checked && !tx.checked,
    "Model S: both rows hidden and unticked");
  await api.loadCarPack("cybertruck");
  assert(shown("row-pushbar") && !shown("row-taxi-sign") && !pb.checked, "Cybertruck: push bar row only, unticked");
  console.log("PASS: rows per car, unticked when hidden, light bar and taxi sign exclusive");

  // one livery with only the taxi sign, one with only the push bar (each box to its own flag), added with the button
  await api.loadCarPack("model_3");
  api.flushBake();
  get("input-mod-id").value = "P23";
  const add = (suffix, parts) => {
    get("input-livery-suffix").value = suffix;
    get("input-livery-name").value = suffix;
    tick(lb, false);
    tick(pb, parts.pb);
    tick(tx, parts.tx);
    const btn = get("btn-add-to-pack");
    assert(!btn.disabled, "the Add button is enabled when ready");
    btn.listeners.click();
  };
  add("Tx", { pb: false, tx: true });
  add("Pb", { pb: true, tx: false });
  const flags = Array.from(api.getPackEntries(), (e) => `${e.suffix}:${e.lightbar ? "L" : ""}${e.pushbar ? "P" : ""}${e.taxiSign ? "T" : ""}`);
  assert.deepEqual(flags, ["Tx:T", "Pb:P"], "the entries' flags");
  const badges = get("pack-list").children.map((item) => item.children[0].children[0].children
    .filter((c) => c.className === "badge").map((c) => c.textContent));
  assert.deepEqual(badges, [[i18n.t("pack.badgeTaxiSign")], [i18n.t("pack.badgePushbar")]], "the pack list: one badge each");
  console.log("PASS: the taxi sign and the push bar boxes each reach their own flag and badge");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
