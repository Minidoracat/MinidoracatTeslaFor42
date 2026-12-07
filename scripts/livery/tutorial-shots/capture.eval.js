// Tutorial screenshots, part 1: paste into an omp `eval` JS cell started from the repo root (it needs the `browser`
// global; timeout 300). Build the site first: bun scripts/livery/bundle_html.js --packs temp/livery-packs --out temp/livery-tool/site
// Writes temp/livery-tutorial-shots/shots/<lang>-{a,b,c}.png (full page, light theme, 1280 wide) and rects.json.
// Part 2: python scripts/livery/tutorial-shots/annotate.py
const ROOT = process.cwd().replace(/\\/g, "/"); // the checkout whose built site and docs/livery/tutorial/sample are used
const SHOTS = ROOT + "/temp/livery-tutorial-shots/shots";
const SAMPLE = ROOT + "/docs/livery/tutorial/sample/";
await Bun.$`mkdir -p ${SHOTS}`;
const out = {};
for (const lang of ["en", "zh-Hant"]) {
  const tab = await browser.open({ name: "tut", url: `file:///${ROOT}/temp/livery-tool/site/index.html?lang=${lang}` });
  out[lang] = await tab.run(async ({ page }, SHOTS, SAMPLE, lang) => {
    await page.emulateMediaFeatures([{ name: "prefers-color-scheme", value: "light" }]);
    await page.evaluate(() => { try { localStorage.removeItem("teslaLiveryTheme"); } catch {} });
    await page.setViewport({ width: 1280, height: 900, deviceScaleFactor: 1 });
    await page.reload();
    // page coordinates [x, y, w, h] of every match
    const all = (sel) => page.$$eval(sel, (es) => es.map((e) => { const r = e.getBoundingClientRect(); return [Math.round(r.left + scrollX), Math.round(r.top + scrollY), Math.round(r.width), Math.round(r.height)]; }));
    const one = async (sels) => Object.fromEntries(await Promise.all(sels.map(async (s) => [s, (await all(s))[0]])));
    const shot = async (name) => { await page.evaluate(() => scrollTo(0, 0)); await page.screenshot({ path: `${SHOTS}/${lang}-${name}.png`, fullPage: true }); };
    const res = {};

    // a: step 1 (car, base paint, finish, template buttons)
    const cars = await page.$$eval("#select-car option", (os) => os.map((o) => [o.value, o.textContent]));
    await page.select("#select-car", cars.find((o) => /Cybertruck/.test(o[1]))[0]);
    await page.waitForFunction(() => /Cybertruck/.test(document.querySelector("#pack-info").textContent), { timeout: 60000 });
    // the pack's own load resets base and finish to the car's default (a Cybertruck starts on stainless), sometimes after
    // #pack-info already names it: pick again until both stick
    for (let i = 0; i < 20; i++) {
      await page.select("#select-base", "black");
      await page.select("#select-finish", "gloss");
      await new Promise((r) => setTimeout(r, 500));
      const ok = await page.evaluate(() => document.querySelector("#select-base").value === "black" && document.querySelector("#select-finish").value === "gloss");
      if (ok && i >= 2) break;
    }
    await shot("a");
    res.a = { cards: await all(".card"), r: await one(["#select-car", "#select-base", "#select-finish", "#template-downloads"]) };

    // b: step 3 (five views dropped in, skin generated)
    for (const v of ["left", "right", "top", "front", "rear"]) await (await page.$("#file-" + v)).uploadFile(SAMPLE + v + ".png");
    await page.waitForFunction(() => !document.querySelector("#btn-generate").disabled, { timeout: 30000 });
    await new Promise((r) => setTimeout(r, 800)); // thumbnails
    await page.click("#btn-generate");
    await page.waitForFunction(() => !document.querySelector("#btn-add-to-pack").disabled, { timeout: 60000 });
    await new Promise((r) => setTimeout(r, 500));
    await shot("b");
    res.b = { cards: await all(".card"), slots: await all(".drop-slot"), r: await one(["#btn-generate", "#preview-canvas"]) };

    // c: step 4 (names, light bar, added to the pack). Mod ID first: adding without it is refused.
    await page.type("#input-mod-id", "MyPoliceTesla");
    await page.type("#input-mod-name", "My Police Tesla");
    await page.type("#input-livery-suffix", "Patrol");
    await page.type("#input-livery-name", "Louisville Police");
    await page.click("#checkbox-lightbar");
    await page.click("#btn-add-to-pack");
    await page.waitForFunction(() => !document.querySelector("#btn-download-zip").disabled, { timeout: 10000 });
    await new Promise((r) => setTimeout(r, 400));
    await shot("c");
    res.c = { cards: await all(".card"), r: await one(["#input-mod-id", "#input-mod-name", "#input-livery-suffix", "#input-livery-name", "#checkbox-lightbar", '[data-i18n="lightbar.include"]', "#btn-add-to-pack", "#pack-list", "#btn-download-zip"]) };
    return res;
  }, { args: [SHOTS, SAMPLE, lang], timeout: 240 });
}
await Bun.write(SHOTS + "/rects.json", JSON.stringify(out, null, 1));
await browser.close({ name: "tut" });
print("shots ->", SHOTS);
