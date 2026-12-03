"""TeslaRoofRack's models (the Cybertruck's roof rack, card #146; one per item, model <id>, file <NAME>_<id>): two
crossbars on four feet on the roof behind the apex, the load frame on them, all along the roof's slope (or level), on
the TeslaArmor palette (armor.py: same cells, same check). The car's ROOF_RACK (cars/<car>.py) holds one entry per
model id and says where: |x|, y pre-centre like ARMOR. style "basket": armor.roof()'s tube basket (rails, posts,
slats); "deck": a flat platform (flat bar edge, deck slats, a wind fairing at the front). check() is armor.check(): no
triangle crosses the body or any door, the gate, the tonneau at any frame of its clip, nor hides a lamp from the
game's eight views.

    "$B" -b --factory-startup --python scripts/blender/skf/convert.py -- roofrack     # these only, from the built car
"""
import json, os
import numpy as np
import armor as am
import pzveh as pv


def load_floor(car, g, Ysh):
    """The rack's load floor (the crossbars' top): z = a + b y over its footprint, b the roof's slope there (0 when
    level), lifted so the crossbars' underside is `gap` over the highest roof under every station."""
    xe = max(g["x"], g["feet_x"] + 0.03)
    (yr, yf), half = (g["y"][0] + Ysh, g["y"][1] + Ysh), g["bar"][0] / 2
    ys = np.linspace(yr - half, yf + half, 31)
    zmax = np.array([max(z for x in np.linspace(-xe, xe, 17) for z in [car.roof(x, y)] if z is not None) for y in ys])
    b = 0.0 if g.get("level") else float(np.polyfit(ys, zmax, 1)[0])
    a = float((zmax + g["gap"] + g["bar"][1] - b * ys).max())
    return lambda y: a + b * y      # noqa: E731


def bars(kit, car, g, P, Ysh):
    """Crossbars across at `bars` (y), each on two rubber feet at +-feet_x standing on the roof."""
    xf, (w, h) = g["feet_x"], g["bar"]
    for y in [y + Ysh for y in g["bars"]]:
        z = P(y) - h / 2
        kit.sweep([(-xf - 0.03, y, z), (xf + 0.03, y, z)], am.rect(-w / 2, w / 2, -h / 2, h / 2), smooth=False)
        for x in (-xf, xf):
            zr = max(car.roof(x + dx, y + dy) for dx in (-0.03, 0, 0.03) for dy in (-0.03, 0, 0.03))
            kit.sweep([(x, y, zr + am.STANDOFF), (x, y, P(y) - h)], am.rect(-0.022, 0.022, -0.03, 0.03),
                      cell="rubber", tag="mount", up=(0, 1, 0), smooth=False)


def basket(kit, g, P, Ysh):
    """armor.roof()'s basket on the load floor: two rail loops, posts between them, slats along."""
    xb, (yr, yf) = g["x"], (g["y"][0] + Ysh, g["y"][1] + Ysh)
    r, c = g["r"], am.circle(g["r"], g["sides"])
    z0 = lambda y: P(y) + r                 # noqa: E731
    frame = [(-xb, yr), (xb, yr), (xb, yf), (-xb, yf)]
    for lift in (0, g["rail"]):
        kit.sweep(am.fillet([(x, y, z0(y) + lift) for x, y in frame], g["corner"], closed=True), c, closed=True)
    for x, y in [(sx * xb, y) for sx in (1, -1) for y in (yr + g["corner"], (yr + yf) / 2, yf - g["corner"])] + \
            [(0, yr), (0, yf)]:
        kit.sweep([(x, y, z0(y)), (x, y, z0(y) + g["rail"])], c, up=(0, 1, 0))
    for x in g["slats"]:
        kit.sweep([(x, yr, z0(yr)), (x, yf, z0(yf))], am.circle(g["slat_r"], g["sides"]))


def deck(kit, g, P, Ysh):
    """A flat platform on the load floor: a flat bar edge round it, deck slats along, a wind fairing at the front."""
    xb, (yr, yf) = g["x"], (g["y"][0] + Ysh, g["y"][1] + Ysh)
    ew, eh = g["edge"]                      # edge bar: width, height
    frame = [(-xb, yr), (xb, yr), (xb, yf), (-xb, yf)]
    kit.sweep(am.fillet([(x, y, P(y) + eh / 2) for x, y in frame], g["corner"], closed=True),
              am.rect(-ew / 2, ew / 2, -eh / 2, eh / 2), closed=True, smooth=False)
    sw, st = g["slat"]                      # deck slat: width, thickness
    inner, y0, y1 = xb - ew / 2 - sw / 2 - 0.01, yr + ew / 2, yf - ew / 2
    for x in np.linspace(-inner, inner, g["slats"]):
        kit.sweep([(x, y0, P(y0) + st / 2), (x, y1, P(y1) + st / 2)], am.rect(-sw / 2, sw / 2, -st / 2, st / 2),
                  smooth=False)
    fh, tilt = g["fairing"]                 # fairing: height, lean back from vertical (deg)
    t = np.radians(tilt)
    up = (0.0, -np.sin(t), np.cos(t))       # leaning back over the deck
    kit.sweep([(-xb + g["corner"], yf, P(yf)), (xb - g["corner"], yf, P(yf))], am.rect(-0.004, 0.004, 0, fh),
              up=up, smooth=False)


def build_kit(car, cy, g):
    Ysh = -cy
    kit = am.Kit()
    P = load_floor(car, g, Ysh)
    bars(kit, car, g, P, Ysh)
    {"basket": basket, "deck": deck}[g["style"]](kit, g, P, Ysh)
    return kit


def build(zmid=None, cy=None):
    """Build each of the car's racks (ROOF_RACK, one per model id), check it (armor.check), write <NAME>_<id>.fbx.
    zmid, cy: the body's centring (stage_build's), else TMP/geometry.json's. -> {model id: its triangles}."""
    geo = json.load(open(os.path.join(pv.TMP, "geometry.json")))
    zmid = geo["zmid"] if zmid is None else zmid
    cy = geo["centre_y"] if cy is None else cy
    car = am.Car()
    tris = {}
    for mid, g in pv.CAR["ROOF_RACK"].items():
        kit = build_kit(car, cy, g)
        ob = am.mesh(kit)
        ob.name = ob.data.name = f"{pv.NAME}_{mid}"
        res, bad = am.check(car, ob, kit, zmid, cy, geo)
        V = np.concatenate(kit.V)
        res = {"tris": len(ob.data.polygons), "bbox": [V.min(0).round(4).tolist(), V.max(0).round(4).tolist()], **res}
        json.dump(res, open(os.path.join(pv.TMP, f"roofrack_check_{mid}.json"), "w"), indent=1)
        print("ROOFRACK", mid, json.dumps(res))
        if bad:
            raise SystemExit(f"{pv.NAME} {mid}: fails {bad} (TMP/roofrack_check_{mid}.json)")
        pv.export_fbx(ob, os.path.join(pv.VEH_DIR, f"{pv.NAME}_{mid}.fbx"))
        tris[mid] = len(ob.data.polygons)
    return tris
