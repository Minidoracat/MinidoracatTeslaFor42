"""The police push bar for livery packs (template MinidoracatTesla_PushBar_<Car>, part TeslaPushBar, model PushBar,
file <NAME>_PushBar; references/livery.md "推桿"): a look only, in the body's frame (part model offset 0, like model
Armor), on the TeslaArmor palette (armor.py: steel, mount, rubber cells, no texture of its own) and proved by
armor.check() (no triangle crosses the body, any door or lid at any frame of its clip, nor the tyres over full lock and
travel; lamps, plates (ARMOR keep) and the charge port lose nothing to it from the game's eight views).

style B (shipped): an American push bumper centred on the nose -- two upright posts with rubber pads on their fronts,
two crossbars between them (one under the front plate, one over it), a bracket from each post's foot back under the
nose to its underside. The car's PUSHBAR (cars/<car>.py) says where, heights over the ground (pre-centre grid, like
ARMOR): x |x| of the posts' centres (outside the plate's half width plus how far the posts stand off it, or the 45 deg
views lose the plate's edge), post (width x, depth y), z (posts' foot, top), bars (the crossbars' centres: the low one
under the plate, the high one over it by more than 0.82 x its stand-off), bar (depth, height), pad (width, thickness),
gap (posts' backs off the farthest nose over their span), mount (bracket centre height, how far back of the posts' backs
it runs before it rises to the underside).
style A (comparison only, not shipped): ARMOR["front"] (armor.guard) alone, to temp/pushbar/A/.

    B="C:/Program Files/Blender Foundation/Blender 5.2/blender.exe"
    "$B" -b --factory-startup --python scripts/blender/skf/pushbar.py -- --car model_3 --style B   # or A, or A,B

Writes models_X/vehicles/<NAME>_PushBar.fbx (B) or temp/pushbar/A/<NAME>_PushBar.fbx (A) only when its geometry or
cells changed (read back and compared), and temp/pushbar/<car>_<style>_check.json; stops on a failed check. Preview
(front 3/4 = heading S; a machine without a GPU renders with the Mesa build, models-pitfalls.md):
    CAR=model_3 RACK=PushBar ORTHO=3.2 CENTRE=0,1.5,-0.2 "$B" ... convert.py -- view temp/pushbar/pv S shut PearlWhite
    CAR=model_3 KIT=temp/pushbar/A/MinidoracatTesla_Model3_PushBar.fbx ... (style A)
"""
import argparse, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "common"))
sys.path.insert(0, HERE)
_ap = argparse.ArgumentParser()
_ap.add_argument("--car", required=True)
_ap.add_argument("--style", default="B")
ARGS = _ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
os.environ["CAR"] = ARGS.car
import numpy as np  # noqa: E402
import pzveh as pv  # noqa: E402
import armor as am  # noqa: E402

OUT = os.path.join(pv.REPO, "temp", "pushbar")


def push(kit, car, g, Z):
    """Style B on the kit (mesh frame; Z: heights over the ground -> mesh z)."""
    u, (pw, pd), (zb, zt) = g["x"], g["post"], (Z(g["z"][0]), Z(g["z"][1]))
    (bd, bh), (rw, rt), (mz, back) = g["bar"], g["pad"], (Z(g["mount"][0]), g["mount"][1])
    # posts and bars stand in one plane: their backs `gap` off the farthest nose over the posts' span and height
    lo = min(zb, mz - 0.0125) - 0.02
    y0 = max(f for x in np.linspace(-u - pw / 2, u + pw / 2, 15) for f in [car.front(x, lo, zt + 0.02, 1)]
             if f is not None) + g["gap"] + pd / 2
    for s in (1, -1):
        x = s * u
        kit.sweep([(x, y0, zb), (x, y0, zt)], am.rect(-pw / 2, pw / 2, -pd / 2, pd / 2), up=(0, 1, 0), smooth=False)
        kit.sweep([(x, y0, zb + 0.02), (x, y0, zt - 0.015)], am.rect(-rw / 2, rw / 2, pd / 2, pd / 2 + rt),
                  cell="rubber", up=(0, 1, 0), smooth=False)
        # bracket: back under the nose, then up to `STANDOFF` under the lowest underside over its foot
        yb = y0 - pd / 2 - back
        foot = [car.hit((x + dx, yb + dy, -4), (0, 0, 1)) for dx in (-0.015, 0, 0.015) for dy in (-0.0125, 0, 0.0125)]
        if any(h is None for h in foot):
            raise SystemExit(f"{pv.NAME} push bar: no underside over the bracket's foot at ({x:.3f}, {yb:.3f})")
        top = min(h[2] for h in foot) - am.STANDOFF
        if top < mz + 0.03:
            raise SystemExit(f"{pv.NAME} push bar: underside {top:.3f} too near the bracket ({mz:.3f}); lower mount")
        kit.sweep([(x, y0, mz), (x, yb, mz), (x, yb, top)], am.rect(-0.015, 0.015, -0.0125, 0.0125),
                  cell="mount", tag="mount", smooth=False)
    for zc in g["bars"]:
        kit.sweep([(-u, y0, Z(zc)), (u, y0, Z(zc))], am.rect(-bd / 2, bd / 2, -bh / 2, bh / 2), smooth=False)


def build(style, car, geo):
    zmid = geo["zmid"]
    Z = lambda z: z - zmid                 # noqa: E731
    kit = am.Kit()
    if style == "A":
        am.guard(kit, car, pv.CAR["ARMOR"]["front"], 1, Z)
    else:
        push(kit, car, pv.CAR["PUSHBAR"], Z)
    ob = am.mesh(kit)
    ob.name = ob.data.name = pv.NAME + "_PushBar"
    res, bad = am.check(car, ob, kit, zmid, geo["centre_y"], geo)
    V = np.concatenate(kit.V)
    res = {"style": style, "pass": not bad, "fails": bad, "tris": len(ob.data.polygons),
           "cells": sorted(set(kit.cell)), "bbox": [V.min(0).round(4).tolist(), V.max(0).round(4).tolist()], **res}
    json.dump(res, open(os.path.join(OUT, f"{ARGS.car}_{style}_check.json"), "w"), indent=1)
    print("PUSHBAR", ARGS.car, style, json.dumps(res))
    if bad:
        raise SystemExit(f"{pv.NAME} push bar {style}: fails {bad} (temp/pushbar/{ARGS.car}_{style}_check.json)")
    out = os.path.join(pv.VEH_DIR if style == "B" else os.path.join(OUT, "A"), pv.NAME + "_PushBar.fbx")
    tmp = os.path.join(OUT, f"{ARGS.car}_{style}.tmp.fbx")
    pv.export_fbx(ob, tmp)
    new = pv.read_fbx(tmp)[0]
    if os.path.isfile(out) and all(np.array_equal(a, b) for a, b in zip(new, pv.read_fbx(out)[0])):
        os.remove(tmp)                     # same geometry and cells: keep the file (an export differs in its bytes)
        print("PUSHBAR", ARGS.car, style, "unchanged", out)
    else:
        os.makedirs(os.path.dirname(out), exist_ok=True)
        os.replace(tmp, out)
        print("PUSHBAR", ARGS.car, style, "wrote", out)


def main():
    os.makedirs(OUT, exist_ok=True)
    geo = json.load(open(os.path.join(pv.TMP, "geometry.json")))
    car = am.Car()
    styles = ARGS.style.split(",")
    if any(s not in ("A", "B") for s in styles):
        raise SystemExit(f"--style {ARGS.style}: A, B or A,B")
    for style in styles:
        build(style, car, geo)


if __name__ == "__main__":
    main()
