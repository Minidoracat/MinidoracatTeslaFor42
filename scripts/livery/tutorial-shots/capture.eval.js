// Tutorial screenshots, part 1: paste into an omp `eval` JS cell started from the repo root (it needs the `browser`
// global; timeout 300). Build the site first: bun scripts/livery/bundle_html.js --packs temp/livery-packs --out temp/livery-tool/site
// Writes temp/livery-tutorial-shots/shots/<lang>-{a,b,c,d}.png (light theme, 1280 wide, the whole page in one viewport)
// and rects.json. Part 2: python scripts/livery/tutorial-shots/annotate.py
const ROOT = process.cwd().replace(/\\/g, "/"); // the checkout whose built site and docs/livery/tutorial/sample are used
const SHOTS = ROOT + "/temp/livery-tutorial-shots/shots";
const SAMPLE = ROOT + "/docs/livery/tutorial/sample/";
await Bun.$`mkdir -p ${SHOTS}`;
const out = {};
for (const lang of ["en", "zh-Hant", "zh-Hans", "ja", "ko", "ru", "es", "pt", "tr", "fr", "pl", "de"]) {
  const tab = await browser.open({ name: "tut", url: `file:///${ROOT}/temp/livery-tool/site/index.html?lang=${lang}` });
  out[lang] = await tab.run(async ({ page }, SHOTS, SAMPLE, lang) => {
    await page.emulateMediaFeatures([{ name: "prefers-color-scheme", value: "light" }]);
    await page.evaluate(() => { try { localStorage.removeItem("teslaLiveryTheme"); localStorage.removeItem("teslaLiveryLastMod"); } catch {} });
    await page.setViewport({ width: 1280, height: 900, deviceScaleFactor: 1 });
    await page.reload();
    await page.waitForFunction(() => window.__teslaLivery && window.__teslaLivery.isReady(), { timeout: 60000 });
    const api = (fn, ...a) => page.evaluate(fn, ...a);
    // page coordinates [x, y, w, h] of every match
    const all = (sel) => page.$$eval(sel, (es) => es.map((e) => { const r = e.getBoundingClientRect(); return [Math.round(r.left + scrollX), Math.round(r.top + scrollY), Math.round(r.width), Math.round(r.height)]; }));
    const one = async (sels) => Object.fromEntries(await Promise.all(sels.map(async (s) => [s, (await all(s))[0]])));
    // The 3D preview is WebGL and only redraws on a change: a full-page capture can come out blank. Make the viewport as
    // tall as the page instead, so a plain screenshot holds everything and page and viewport coordinates match.
    const shot = async (name) => {
      await page.evaluate(() => scrollTo(0, 0));
      const h = await page.evaluate(() => document.documentElement.scrollHeight);
      await page.setViewport({ width: 1280, height: h, deviceScaleFactor: 1 });
      await new Promise((r) => setTimeout(r, 600));
      await page.screenshot({ path: `${SHOTS}/${lang}-${name}.png` });
    };
    const res = {};

    // a: step 1 (car, base paint, finish, template zip)
    await page.select("#select-car", "cybertruck");
    await page.waitForFunction(() => window.__teslaLivery.getActiveCar() === "cybertruck" && window.__teslaLivery.isReady(), { timeout: 60000 });
    await page.select("#select-base", "black");
    await page.select("#select-finish", "gloss");
    await shot("a");
    res.a = { r: await one(["#step-1", "#select-car", "#select-base", "#select-finish", "#btn-download-tpl-zip"]) };

    // b: step 2 (five views in one drop, light bar) and the 3D preview
    await (await page.$("#input-multi-files")).uploadFile(...["left", "right", "top", "front", "rear"].map((v) => SAMPLE + v + ".png"));
    await page.waitForFunction(() => window.__teslaLivery.getLoadedViews().every(Boolean), { timeout: 30000 });
    await page.click("#checkbox-lightbar");
    await page.waitForFunction(() => window.__teslaLivery.getPreviewState().viewerModelCarId === "cybertruck", { timeout: 60000 });
    await new Promise((r) => setTimeout(r, 800));
    await shot("b");
    res.b = { slots: await all(".drop-slot"), r: await one(["#step-2", "#multi-drop-zone", "#checkbox-lightbar", '[data-i18n="lightbar.include"]', ".preview-card", "#preview-3d-wrap", "#tab-flat"]) };

    // c: step 3 (names, download, what to do next)
    await page.type("#input-livery-name", "Louisville Police");
    await page.type("#input-livery-suffix", "Patrol");
    await page.type("#input-mod-id", "MyPoliceTesla");
    await page.type("#input-mod-name", "My Police Tesla");
    await page.click("#btn-download-zip");
    await page.waitForFunction(() => document.getElementById("download-done").offsetParent !== null, { timeout: 30000 });
    const zip = await api(() => Array.from(window.__teslaLivery.getLastZipBytes()));
    await shot("c");
    res.c = { r: await one(["#step-3", "#input-livery-name", "#input-livery-suffix", "#input-mod-id", "#input-mod-name", ".id-box", "#btn-download-zip", "#btn-add-to-pack", "#download-done"]) };

    // d: later, the downloaded zip dropped back in (new page) to add a Model 3 taxi
    const fs = await import("node:fs");
    const zipPath = `${SHOTS}/MyPoliceTesla.zip`;
    fs.writeFileSync(zipPath, Buffer.from(zip));
    await page.setViewport({ width: 1280, height: 900, deviceScaleFactor: 1 });
    await page.reload();
    await page.waitForFunction(() => window.__teslaLivery && window.__teslaLivery.isReady(), { timeout: 60000 });
    await page.select("#select-car", "model_3");
    await page.waitForFunction(() => window.__teslaLivery.getActiveCar() === "model_3" && window.__teslaLivery.isReady(), { timeout: 60000 });
    await (await page.$("#input-existing-zip")).uploadFile(zipPath);
    await page.waitForFunction(() => window.__teslaLivery.getPackEntries().length === 1, { timeout: 30000 });
    await page.type("#input-livery-name", "City Taxi");
    await page.type("#input-livery-suffix", "Taxi");
    await shot("d");
    res.d = { r: await one(["#step-3", "#input-mod-id", "#zip-drop-zone", "#pack-list", "#btn-download-zip"]) };
    return res;
  }, { args: [SHOTS, SAMPLE, lang], timeout: 280 });
}
await Bun.write(SHOTS + "/rects.json", JSON.stringify(out, null, 1));
await browser.close({ name: "tut" });
print("shots ->", SHOTS);
