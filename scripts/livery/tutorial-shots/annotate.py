"""Tutorial screenshots, part 2: cut the page shots of capture.eval.js down to the parts each picture shows (no markers).

    python scripts/livery/tutorial-shots/annotate.py [output dir]
    TUT_LANGS=en,zh-Hant python scripts/livery/tutorial-shots/annotate.py   (only those languages)

Reads temp/livery-tutorial-shots/shots/{<lang>-s|a|b|c|d|e.png, rects.json}; writes
<output dir>/<lang dir>/{solid,step1,step3,step4,done,step7}.png (default output dir: docs/livery/tutorial).
"""
import json
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
SHOTS = os.path.join(ROOT, "temp", "livery-tutorial-shots", "shots")
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "docs", "livery", "tutorial")
DST = {"en": "en", "zh-Hant": "zh", "zh-Hans": "zh-hans", "ja": "ja", "ko": "ko", "ru": "ru", "es": "es", "pt": "pt",
       "tr": "tr", "fr": "fr", "pl": "pl", "de": "de"}
PAD = 16


def union(*rs):
    x0, y0 = min(r[0] for r in rs), min(r[1] for r in rs)
    x1, y1 = max(r[0] + r[2] for r in rs), max(r[1] + r[3] for r in rs)
    return [x0, y0, x1 - x0, y1 - y0]


def crop(im, rc):
    x, y, w, h = rc
    return im.crop((max(0, x - PAD), max(0, y - PAD), min(im.width, x + w + PAD), min(im.height, y + h + PAD)))


def picture(im, groups, across=False):
    """Crop each group's union (missing or hidden elements left out) and lay the crops in a column, or in a row with
    across. Column groups with no real gap between them stay one crop, so a picture is only split where the page is."""
    rs = [union(*g) for g in ([r for r in g if r and r[2] and r[3]] for g in groups) if g]
    if not across:
        merged = []
        for r in rs:
            if merged and r[1] - merged[-1][1] - merged[-1][3] <= 2 * PAD:
                merged[-1] = union(merged[-1], r)
            else:
                merged.append(r)
        rs = merged
    parts = [crop(im, r) for r in rs]
    if len(parts) == 1:
        return parts[0]
    size = (sum(p.width for p in parts), max(p.height for p in parts)) if across else \
        (max(p.width for p in parts), sum(p.height for p in parts))
    canvas = Image.new("RGB", size, im.getpixel((0, im.height - 1)))  # the page background
    at = 0
    for p in parts:
        canvas.paste(p, (at, 0) if across else (0, at))
        at += p.width if across else p.height
    return canvas


rects = json.load(open(os.path.join(SHOTS, "rects.json"), encoding="utf8"))
langs = [s.strip() for s in os.environ.get("TUT_LANGS", "").split(",") if s.strip()] or list(rects)
for lang in langs:
    dst = os.path.join(OUT, DST[lang])
    os.makedirs(dst, exist_ok=True)

    def make(shot, name, groups, across=False):
        im = Image.open(os.path.join(SHOTS, f"{lang}-{shot}.png")).convert("RGB")
        r = rects[lang][shot]
        picture(im, [[r.get(k) for k in g] for g in groups], across).save(os.path.join(dst, name + ".png"), optimize=True)

    # solid paint: steps 1-3 with the pink preview
    make("s", "solid", [["#step-1", "#step-3", ".preview-card"]])
    # step 1: car, swatches, finish, down to the template download in the opened graphics section
    make("a", "step1", [["#step-1", "#art-section > summary", "#btn-download-tpl-zip"]])
    # step 3: graphics and accessories beside the 3D preview
    make("b", "step3", [["#step-2"], [".preview-card"]], across=True)
    # step 4: names, custom IDs and the download button; done: the box shown after the download
    make("c", "step4", [["#step-3"]])
    make("d", "done", [["#download-done"]])
    # step 7: the reopened zip, its locked ID, the list and the new livery
    make("e", "step7", [["#zip-drop-status"], ["#step-3", "#pack-list-wrap"]])

print("tutorial pictures ->", OUT)
