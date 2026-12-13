// Tutorial screenshots, part 1. Build the site first: bun scripts/livery/bundle_html.js --packs temp/livery-packs --out temp/livery-tool/site
// Then from the repo root, in an omp eval JS cell with timeout 3600:  %load scripts/livery/tutorial-shots/capture.eval.js
// Only some languages: run  env("TUT_LANGS", "en,zh-Hant")  in the JS kernel first (or set TUT_LANGS before starting omp).
// Drives the page only through its controls (light theme picked in the menu) and writes temp/livery-tutorial-shots/shots/
// <lang>-{s,a,b,c,d,e}.png (1280 wide, the whole page in one viewport) plus rects.json (merged, so a subset rerun keeps
// the other languages). Part 2: python scripts/livery/tutorial-shots/annotate.py
const ROOT = process.cwd().replace(/\\/g, "/"); // the checkout whose built site and docs/livery/tutorial/sample are used
const SHOTS = ROOT + "/temp/livery-tutorial-shots/shots";
const SAMPLE = ROOT + "/docs/livery/tutorial/sample/";
const ALL = ["en", "zh-Hant", "zh-Hans", "ja", "ko", "ru", "es", "pt", "tr", "fr", "pl", "de"];
const pick = (env("TUT_LANGS") || process.env.TUT_LANGS || "").split(",").map((s) => s.trim()).filter(Boolean);
await Bun.$`mkdir -p ${SHOTS}`;
const rectsFile = Bun.file(SHOTS + "/rects.json");
const out = (await rectsFile.exists()) ? await rectsFile.json() : {};
// managed Chromium, never the user's own browser
const tab = await browser.open({ name: "tut", app: "chromium", url: "about:blank" });
for (const lang of pick.length ? pick : ALL) {
  out[lang] = await tab.run(async ({ page }, url, SHOTS, SAMPLE, lang) => {
    await page.setViewport({ width: 1280, height: 900, deviceScaleFactor: 1 });
    const ready = (car) => page.waitForFunction((c) => window.__teslaLivery && window.__teslaLivery.isReady() && (!c || window.__teslaLivery.getActiveCar() === c), { timeout: 60000 }, car);
    const visible = (sel) => page.$eval(sel, (e) => e.offsetParent !== null).catch(() => false);
    // select the whole field, then type (IDs come prefilled)
    const put = async (sel, text) => {
      await page.focus(sel);
      await page.keyboard.down("Control");
      await page.keyboard.press("KeyA");
      await page.keyboard.up("Control");
      await page.keyboard.type(text);
      await page.keyboard.press("Tab");
    };
    const expand = async (id) => { if (!(await page.$eval(id, (e) => e.open))) await page.click(id + " > summary"); };
    const pickCar = async (car) => { await page.select("#select-car", car); await ready(car); };
    // page coordinates [x, y, w, h] of every match
    const all = (sel) => page.$$eval(sel, (es) => es.map((e) => { const r = e.getBoundingClientRect(); return [Math.round(r.left + scrollX), Math.round(r.top + scrollY), Math.round(r.width), Math.round(r.height)]; }));
    const one = async (sels) => Object.fromEntries(await Promise.all(sels.map(async (s) => [s, (await all(s))[0]])));
    // The 3D preview is WebGL and only redraws on a change: a full-page capture can come out blank. Make the viewport as
    // tall as the page instead, so a plain screenshot holds everything and page and viewport coordinates match.
    const shot = async (name, sels) => {
      await page.evaluate(() => scrollTo(0, 0));
      const h = await page.evaluate(() => document.documentElement.scrollHeight);
      await page.setViewport({ width: 1280, height: h, deviceScaleFactor: 1 });
      await new Promise((r) => setTimeout(r, 800));
      await page.screenshot({ path: `${SHOTS}/${lang}-${name}.png` });
      return one(sels);
    };
    const res = {};

    await page.goto(url);
    await ready();
    await page.select("#select-theme", "light");
    if (await visible("#btn-new")) await page.click("#btn-new"); // a previous run's "last download" hint
    await pickCar("cybertruck");

    // s: solid paint only (colour code, display name, automatic IDs)
    await put("#input-hex", "#ee91af");
    await put("#input-livery-name", "Pink");
    await page.waitForFunction(() => window.__teslaLivery.getPreviewState().viewerModelCarId === "cybertruck" && document.getElementById("preview-auto-status").classList.contains("is-ok"), { timeout: 60000 });
    res.s = await shot("s", ["#step-1", "#step-3", ".preview-card"]);

    // a: step 1 (car, swatches, finish) and the opened graphics section with the template download
    await put("#input-livery-name", "");
    await page.click("button[data-paint='black']");
    await page.select("#select-finish", "gloss");
    await expand("#art-section");
    res.a = await shot("a", ["#step-1", "#art-section > summary", "#btn-download-tpl-zip"]);

    // b: graphics (five views in one drop) and accessories (light bar), with the 3D preview
    await expand("#parts-section");
    await (await page.$("#input-multi-files")).uploadFile(...["left", "right", "top", "front", "rear"].map((v) => SAMPLE + v + ".png"));
    await page.waitForFunction(() => window.__teslaLivery.getLoadedViews().every(Boolean), { timeout: 30000 });
    await page.click("#checkbox-lightbar");
    await page.waitForFunction(() => window.__teslaLivery.getPreviewState().viewerModelCarId === "cybertruck", { timeout: 60000 });
    res.b = await shot("b", ["#step-2", ".preview-card"]);

    // c: name first, then the custom IDs; d: the done box after the download
    await put("#input-livery-name", "Louisville Police");
    await expand("#id-section");
    await put("#input-livery-suffix", "Patrol");
    await put("#input-mod-id", "MyPoliceTesla");
    await put("#input-mod-name", "My Police Tesla");
    res.c = await shot("c", ["#step-3"]);
    await page.click("#btn-download-zip");
    await page.waitForFunction(() => document.getElementById("download-done").offsetParent !== null, { timeout: 30000 });
    const zip = await page.evaluate(() => Array.from(window.__teslaLivery.getLastZipBytes()));
    res.d = await shot("d", ["#download-done"]);

    // e: a later visit; open the downloaded zip first, then add a Model 3 taxi
    const zipPath = `${SHOTS}/MyPoliceTesla.zip`;
    (await import("node:fs")).writeFileSync(zipPath, Buffer.from(zip));
    await page.setViewport({ width: 1280, height: 900, deviceScaleFactor: 1 });
    await page.reload();
    await ready();
    await page.select("#select-theme", "light");
    await (await page.$("#input-existing-zip")).uploadFile(zipPath);
    await page.waitForFunction(() => window.__teslaLivery.getPreviewState().hasExistingPack, { timeout: 30000 });
    await pickCar("model_3");
    await expand("#parts-section");
    await page.click("#checkbox-taxi-sign");
    await put("#input-livery-name", "City Taxi");
    await expand("#id-section");
    await put("#input-livery-suffix", "Taxi");
    await page.click("#step-3 h2");
    res.e = await shot("e", ["#zip-drop-status", "#step-3", "#pack-list-wrap"]);
    return res;
  }, { args: [`file:///${ROOT}/temp/livery-tool/site/index.html?lang=${lang}`, SHOTS, SAMPLE, lang], timeout: 300 });
}
await Bun.write(SHOTS + "/rects.json", JSON.stringify(out, null, 1));
await browser.close({ name: "tut" });
print("shots ->", SHOTS);
