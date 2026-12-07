"""Tutorial screenshots, part 2: crop the full-page shots of capture.eval.js and draw the numbered markers.

    python scripts/livery/tutorial-shots/annotate.py [output dir]

Reads temp/livery-tutorial-shots/shots/{<lang>-a|b|c.png, rects.json}; writes <output dir>/{en,zh}/step{1,3,4}.png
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


def boxed(d, rc, n=0):
    """Red frame; n > 0 also puts its number on the frame's top-right corner."""
    box(d, rc)
    if n:
        mark(d, n, rc[0] + rc[2] - 2, rc[1] - 2)


def union(*rs):
    x0, y0 = min(r[0] for r in rs), min(r[1] for r in rs)
    x1, y1 = max(r[0] + r[2] for r in rs), max(r[1] + r[3] for r in rs)
    return [x0, y0, x1 - x0, y1 - y0]


def crop(im, rc, pad):
    x, y, w, h = rc
    return im.crop((max(0, x - pad), max(0, y - pad), min(im.width, x + w + pad), min(im.height, y + h + pad)))


rects = json.load(open(os.path.join(SHOTS, "rects.json"), encoding="utf8"))
for lang, dst in (("en", "en"), ("zh-Hant", "zh")):
    R = rects[lang]
    os.makedirs(os.path.join(OUT, dst), exist_ok=True)

    def load(name):
        im = Image.open(os.path.join(SHOTS, f"{lang}-{name}.png")).convert("RGB")
        return im, ImageDraw.Draw(im)

    def save(im, step):
        im.save(os.path.join(OUT, dst, f"step{step}.png"), optimize=True)

    # step 1: the header and card 1, full width; 1 car, 2 base paint, 3 finish, 4 template buttons
    im, d = load("a")
    for n, k in enumerate(["#select-car", "#select-base", "#select-finish", "#template-downloads"], 1):
        boxed(d, R["a"]["r"][k], n)
    c0 = R["a"]["cards"][0]
    save(im.crop((0, 0, im.width, c0[1] + c0[3])), 1)

    # step 3: card 2 (the views) and the preview canvas; 1 the five slots, 2 generate, 3 the preview (dot inside it)
    im, d = load("b")
    b = R["b"]
    boxed(d, union(*b["slots"]), 1)
    boxed(d, b["r"]["#btn-generate"], 2)
    cv = b["r"]["#preview-canvas"]
    mark(d, 3, cv[0] + 24, cv[1] + 24)
    save(crop(im, union(b["cards"][1], cv), 16), 3)

    # step 4: from the suffix row to the end of card 4, the right column's width
    # 1 Mod ID, 2 mod name, 3 suffix + display name, 4 light bar, 5 add (and the list), 7 download; 6 is "repeat", no marker
    im, d = load("c")
    r = R["c"]["r"]
    cb, lt = r["#checkbox-lightbar"], r['[data-i18n="lightbar.include"]']
    boxed(d, r["#input-mod-id"], 1)
    boxed(d, r["#input-mod-name"], 2)
    boxed(d, r["#input-livery-suffix"], 3)
    boxed(d, r["#input-livery-name"])
    boxed(d, [cb[0] - 2, cb[1] - 4, lt[0] + lt[2] - cb[0] + 22, 22], 4)  # past the text: the marker (r 15) sits on the corner
    boxed(d, r["#btn-add-to-pack"], 5)
    boxed(d, r["#pack-list"])
    boxed(d, r["#btn-download-zip"], 7)
    cards = R["c"]["cards"]
    top = r["#input-livery-suffix"][1] - 40
    save(crop(im, [cards[2][0], top, cards[2][2], cards[3][1] + cards[3][3] - top], 16), 4)

print("tutorial pictures ->", OUT)
