"""Where a centre screen hangs in front of the dash (cars/<car>.py DASH screen, stand, stand_size; cabin.py tilts it
12 deg back on a level stand): its top `top` mm over the dash's top, its back GAP off the dash (and the trim strip and
light line, a car without DASH parts), the stand a level arm 8 cm under the dash top from 5 mm into the screen's back
to 1 cm into the dash's rear face. Plain numpy (no Blender):
    python scripts/blender/skf/screen_place.py <car> <width mm> <height mm> <top mm>
prints the DASH values (Model S: after its _cabin_down; take its dz back off the z's before writing them); no
arguments: the check on Model 3 / Y / Y L, whose screens this rule placed (2026-12-06)."""
import math
import os
import runpy
import sys

import numpy as np

CARS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cars")
MM, T, GAP, TILT = 0.000826, 0.022, 0.015, 12     # grid per mm; the screen's thickness (cabin.py box), gap; degrees


def rbox_sdf(p, c, size, r):
    """signed distance of the points p to a rounded box (centre c, full size, edge radius r)"""
    q = np.abs(np.asarray(p) - c) - (np.array(size) / 2 - r)
    return np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - r


def rot_x(deg):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def gap(D, sw, sh, at):
    """the screen's back face (a grid of points) off the dash and its strips: the least distance"""
    x, z = np.meshgrid(np.linspace(-sw / 2, sw / 2, 41), np.linspace(-sh / 2, sh / 2, 41))
    P = np.c_[x.ravel(), np.full(x.size, T / 2), z.ravel()] @ rot_x(-TILT).T + at
    d = rbox_sdf(P, np.array(D["dash"]), D.get("size", (1.24, 0.34, 0.16)), 0.06)
    if "parts" not in D:        # cabin.py furniture: the trim strip and the light line under it
        d = np.minimum(d, rbox_sdf(P, np.array(D["trim"]), (1.16, 0.02, 0.035), 0.008))
        d = np.minimum(d, rbox_sdf(P, np.array(D["light"]), (1.10, 0.012, 0.006), 0.002))
    return d.min()


def dash_top(D):
    return D["dash"][2] + D.get("size", (0, 0, 0.16))[2] / 2


def top_over(D, sh, at):
    """mm the screen's top edge stands over the dash's top"""
    th = math.radians(TILT)
    return (at[2] + math.cos(th) * sh / 2 + math.sin(th) * T / 2 - dash_top(D)) / MM


def solve(D, sw, sh, top_mm):
    """-> screen (y, z), stand (y, z), the stand's length along y, its bottom edge's mm under the dash's top"""
    th, top = math.radians(TILT), dash_top(D)
    cz = top + top_mm * MM - math.cos(th) * sh / 2 - math.sin(th) * T / 2
    lo, hi = D["dash"][1] - 0.6, D["dash"][1]
    for _ in range(60):                     # the gap grows toward the seat: bisect y for GAP
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if gap(D, sw, sh, np.array([0, mid, cz])) > GAP else (lo, mid)
    cy, zs = lo, top - 0.08
    back = cy + T / 2 / math.cos(th) + (zs - cz) * math.tan(th)
    y0, y1 = back - 0.005, D["dash"][1] - D.get("size", (0, 0.34, 0))[1] / 2 + 0.01
    bottom = (cz - math.cos(th) * sh / 2 - math.sin(th) * T / 2 - top) / MM
    return (round(cy, 4), round(cz, 4)), (round((y0 + y1) / 2, 4), round(zs, 4)), round(y1 - y0, 4), bottom


def dash(car):
    return runpy.run_path(os.path.join(CARS, f"{car}.py"))["CAR"]["DASH"]


if len(sys.argv) == 5:
    D, (sw, sh) = dash(sys.argv[1]), (round(float(a) * MM, 4) for a in sys.argv[2:4])
    (cy, cz), (sy, sz), sl, bot = solve(D, sw, sh, float(sys.argv[4]))
    print(f"screen_size=({sw}, {sh}), screen=(0, {cy}, {cz}), stand=(0, {sy}, {sz}), stand_size=(0.08, {sl}, 0.03)"
          f"  # top {float(sys.argv[4]):+.1f} / bottom {bot:+.1f} mm vs the dash top, gap "
          f"{gap(D, sw, sh, np.array([0, cy, cz])):.4f}")
else:
    bad = []
    for car, top in (("model_3", 36), ("model_y", 42), ("model_yl", 40)):
        D = dash(car)
        g, t = gap(D, 0.30, 0.19, np.array(D["screen"])), top_over(D, 0.19, np.array(D["screen"]))
        ok = abs(g - GAP) <= 0.002 and abs(t - top) <= 1
        print(f"{car:9s} gap {g:.4f} top {t:+.1f} mm (want {GAP} / {top}) {'ok' if ok else 'OFF'}")
        bad += [] if ok else [car]
    sys.exit(f"screen_place: the rule no longer gives {bad}" if bad else 0)
