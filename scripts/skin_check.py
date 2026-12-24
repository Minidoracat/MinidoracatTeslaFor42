# /// script
# dependencies = ["pillow"]
# ///
# -*- coding: utf-8 -*-
"""車身 skin 的四個角要是 pzveh.CABIN_UV0_RGB（scripts/verify_local.py 會呼叫）。

車內的面 UV0 都在 (0, 0)，Viewpoint 用 skin 那一格的顏色畫整個車內（pzveh.cabin_corners）。convert.py 的 UV_FILL
曾把車內的面當成沒烘到的細三角形，用深色填掉 (0, 0) 那個角，cabin_corners 看到不是黑的就不塗：Model 3、Model Y L、
Model S、Cybertruck 的那一格變成 (10–27, …)，離線出圖與車外實機圖都看不出來（2026-11-13）。

另查防護件與架子的共用色盤 MinidoracatTesla_Armor.png：每個 fbx 記的是「第幾格」（blender/skf/armor.py cell_uv），
RGB 換順序或圖沒重產，沒重建的車就取錯色。改色要連這裡的 PALETTE 一起改；新色只能加在後面。
"""
import glob
import os
import sys

from PIL import Image

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WANT = (52, 52, 56)     # pzveh.CABIN_UV0_RGB
PALETTE = [(46, 47, 50), (30, 30, 32), (18, 18, 19), (112, 114, 118)]   # armor.py RGB, 16 px cells from the top left
SKIP = ("_mask.png", "_lights.png", "_wheel.png", "_wheelrear.png", "_Detail.png",    # the cabin detail textures
        "_Armor.png")                                                                # the TeslaArmor kit's palette
bad, n = [], 0
for p in sorted(glob.glob(os.path.join(REPO, "MOD", "**", "textures", "Vehicles", "MinidoracatTesla_*.png"), recursive=True)):
    if p.endswith(SKIP):
        continue
    im = Image.open(p).convert("RGB")
    w, h = im.size
    got = [im.getpixel(xy) for xy in ((1, 1), (w - 2, 1), (1, h - 2), (w - 2, h - 2))]
    n += 1
    if any(g != WANT for g in got):
        bad.append(f"{os.path.basename(p)}: 四角 {got}")
im = Image.open(glob.glob(os.path.join(REPO, "MOD", "**", "MinidoracatTesla_Armor.png"), recursive=True)[0]).convert("RGB")
got = [im.getpixel((8 + 16 * i, 8)) for i in range(len(PALETTE))]
if im.size != (64, 64) or got != PALETTE:
    bad.append(f"MinidoracatTesla_Armor.png 的色盤是 {got}（要 {PALETTE}）")
print(f"車身 skin 四角是 {WANT}（{n} 張）、防護件色盤 {len(PALETTE)} 格" if not bad else "車身 skin 的角或防護件色盤不對：" + "；".join(bad[:6])
      + (f"…共 {len(bad)} 張" if len(bad) > 6 else ""))
sys.exit(1 if bad else 0)
