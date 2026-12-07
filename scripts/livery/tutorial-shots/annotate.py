"""Tutorial screenshots, part 2: crop the page shots of capture.eval.js and draw the numbered markers.

    python scripts/livery/tutorial-shots/annotate.py [output dir]

Reads temp/livery-tutorial-shots/shots/{<lang>-a|b|c|d.png, rects.json}; writes <output dir>/{en,zh}/step{1,3,4,7}.png
(default output dir: docs/livery/tutorial). The marker numbers are the list numbers of the tutorial's steps.
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
SHOTS = os.path.join(ROOT, "temp", "livery-tutorial-shots", "shots")
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "docs", "livery", "tutorial")
FONT = ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", 20)
RED = (220, 38, 38)


def box(d, rc):
    x, y, w, h = rc
    d.rectangle([x - 3, y - 3, x + w + 3, y + h + 3], outline=RED, width=3)


def mark(d, n, x, y):
    d.ellipse([x - 15, y - 15, x + 15, y + 15], fill=RED, outline=(255, 255, 255), width=2)
    t = str(n)
    d.text((x - d.textlength(t, font=FONT) / 2, y - 12), t, fill=(255, 255, 255), font=FONT)


def boxed(d, rc, n=0, mid=False):
    """Red frame; n > 0 also puts its number on the frame's top-right corner (mid: on the right edge's middle, for
    fields whose top-right corner sits under a "Looks good" hint)."""
    box(d, rc)
    if n:
        mark(d, n, rc[0] + rc[2] - 2, rc[1] + rc[3] // 2 if mid else rc[1] - 2)


def union(*rs):
    x0, y0 = min(r[0] for r in rs), min(r[1] for r in rs)
    x1, y1 = max(r[0] + r[2] for r in rs), max(r[1] + r[3] for r in rs)
    return [x0, y0, x1 - x0, y1 - y0]


def crop(im, rc, pad):
    x, y, w, h = rc
    return im.crop((max(0, x - pad), max(0, y - pad), min(im.width, x + w + pad), min(im.height, y + h + pad)))


rects = json.load(open(os.path.join(SHOTS, "rects.json"), encoding="utf8"))
for lang, dst in (
    ("en", "en"),
    ("zh-Hant", "zh"),
    ("zh-Hans", "zh-hans"),
    ("ja", "ja"),
    ("ko", "ko"),
    ("ru", "ru"),
    ("es", "es"),
    ("pt", "pt"),
    ("tr", "tr"),
    ("fr", "fr"),
    ("pl", "pl"),
    ("de", "de"),
):
    R = rects[lang]
    os.makedirs(os.path.join(OUT, dst), exist_ok=True)

    def load(name):
        im = Image.open(os.path.join(SHOTS, f"{lang}-{name}.png")).convert("RGB")
        return im, ImageDraw.Draw(im)

    def save(im, step):
        im.save(os.path.join(OUT, dst, f"step{step}.png"), optimize=True)

    # step 1: the header and step 1, full width; 1 car, 2 base paint, 3 finish, 4 template zip
    im, d = load("a")
    r = R["a"]["r"]
    for n, k in enumerate(["#select-car", "#select-base", "#select-finish", "#btn-download-tpl-zip"], 1):
        boxed(d, r[k], n)
    s1 = r["#step-1"]
    save(im.crop((0, 0, im.width, s1[1] + s1[3] + 16)), 1)

    # step 3: step 2 and the preview; 1 the drop box, 2 the five slots, 3 light bar, 4 the 3D preview, 5 the flat tab
    im, d = load("b")
    b, r = R["b"], R["b"]["r"]
    boxed(d, r["#multi-drop-zone"], 1)
    boxed(d, union(*b["slots"]), 2)
    cb, lt = r["#checkbox-lightbar"], r['[data-i18n="lightbar.include"]']
    boxed(d, [cb[0] - 2, cb[1] - 4, lt[0] + lt[2] - cb[0] + 22, 22], 3)  # past the text: the marker (r 15) sits on the corner
    pv = r["#preview-3d-wrap"]
    mark(d, 4, pv[0] + 24, pv[1] + 24)
    boxed(d, r["#tab-flat"], 5)
    save(crop(im, union(r["#step-2"], r[".preview-card"]), 16), 3)

    # step 4: step 3 after the download; 1 display name, 2 suffix, 3 Mod ID, 4 mod name, 5 vehicle ID, 6 download,
    # 7 what to do next, 8 add another livery
    im, d = load("c")
    r = R["c"]["r"]
    keys = ["#input-livery-name", "#input-livery-suffix", "#input-mod-id", "#input-mod-name", ".id-box",
            "#btn-download-zip", "#download-done", "#btn-add-to-pack"]
    for n, k in enumerate(keys, 1):
        boxed(d, r[k], n, mid=k.startswith("#input"))
    save(crop(im, union(r["#step-3"]), 16), 4)

    # step 7: a later visit with the zip dropped back in; 1 the zip box, 2 the locked Mod ID, 3 the list, 4 download
    im, d = load("d")
    r = R["d"]["r"]
    for n, k in enumerate(["#zip-drop-zone", "#input-mod-id", "#pack-list", "#btn-download-zip"], 1):
        boxed(d, r[k], n, mid=k.startswith("#input"))
    save(crop(im, union(r["#step-3"]), 16), 7)

print("tutorial pictures ->", OUT)
