"""The light bar part model (template vehicle MinidoracatTesla_Lightbar_<Car>, part lightbar; livery packs:
references/livery.md "警示燈"): a low, flat modern LED bar -- four rubber feet, a black housing with chamfered ends, a
smoked centre module, a lens either side -- built at its own origin (the feet's underside, the bar's middle) so a car
only says where it sits (MOUNTS: the part model's offset). One mesh for every car.

No texture of its own: a part model on a vehicle shader gets the car's skin, mask and lights (Model.java:534-546; its
own texture only on a non-vehicle shader, :591-593, which gets no TextureLightsEnables), so the bar's look must not
come from any skin (a livery pack's skin is made by scripts/livery/). Its faces carry a palette cell in UV1 u
(-LB_U - 0.5 - cell, MinidoracatTesla_vehicle.frag "light bar"): housing, feet, centre module, and the lenses whose
cell names their side (L: TextureLightsEnables2 slot 2, R: slot 13; BaseVehicle.java:5936-5958) and colour. UV0 is
one point (the frag never reads it there). Car's left = mesh -X (pzveh.py axes) = the engine's left light
(getWorldPos(+0.4) in script x, BaseVehicle.java:6042): the L lens on mesh -X.

    B="C:/Program Files/Blender Foundation/Blender 5.2/blender.exe"
    "$B" -b --factory-startup --python scripts/blender/skf/lightbar.py

Writes models_X/vehicles/MinidoracatTesla_Lightbar.fbx, checks each MOUNTS car against its shipped body, doors and
roof racks (no vertex inside the body, clearances; stops on a failure), prints the part model offset for
scripts/vehicles/MinidoracatTesla_Lightbar.txt and writes temp/lightbar/check.json.
"""
import json, os, sys
import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "common"))
os.environ.setdefault("CAR", "cybertruck")
import pzveh as pv  # noqa: E402  (export_fbx, read_fbx, VEH_DIR; axes and units: models.md 2)

NAME = "MinidoracatTesla_Lightbar"
SCALE = 1.82          # vehicle script scale (models.md 2): part model offset = centred mesh position / SCALE
LB_U = 64.0           # MinidoracatTesla_vehicle.frag LB_U: UV1 u = -LB_U - 0.5 - cell
# palette cells (the frag's LB_* cells): lens cell = LENS0 + 2 * colour + side (side 0 = L, 1 = R)
HOUSING, FOOT, CENTRE, LENS0 = 0, 1, 2, 8
COLOUR = {"red": 0, "blue": 1, "amber": 2, "white": 3}
LENS = {"L": "red", "R": "blue"}      # this model's lenses (another pair: another model file, same code)

# ---- the bar (grid; 0.826 grid / m): about 1.11 m x 24 cm, 11.6 cm over its feet' underside
HALF = 0.46           # half length (x)
DEPTH = 0.20          # front to back (y)
FOOT_H, FOOT_WH = 0.022, (0.045, 0.05)   # feet: height, size x / y
FOOT_IN = (0.09, 0.035)               # feet centres in from the ends / the front and back edges
BASE = (FOOT_H, FOOT_H + 0.022)       # housing z
CHAMFER = 0.045       # the housing's ends cut at 45 deg in plan
LENS_Z = BASE[1] + 0.052              # lens top
LENS_IN, LENS_TOP_IN = 0.012, 0.024   # lens inset from the housing's edge at its foot / at its top (front, back)
CENTRE_X, CENTRE_Z = 0.065, BASE[1] + 0.042
LENS_X = (CENTRE_X + 0.006, HALF - 0.024)

# ---- where it sits: the centred mesh frame of the shipped body FBX (= the part model's frame x SCALE).
# Cybertruck: behind the windshield's apex, ahead of the roof racks. The rack fronts reach y 0.2995 (RoofRack) and
# 0.324 (RoofRackDeck, its fairing; temp/skf_ct/roofrack_check_*.json bbox); the RoofLight bar lies on the windshield
# from its top edge (prep_cybertruck.py FIELD lightbar: top (0.561, 1.42405), 8.5 cm down the glass, 3 cm thick, |x|
# 0.55, pre-centre; geometry.json centre_y -0.00696, zmid 0.8534): y 0.568-0.658, z 0.543-0.602. The roof's crest is at y 0.40
# (z 0.628 centred, flat across to |x| 0.54) and falls 4 cm by y 0.52 (the glass): bar y 0.34-0.54, level, its front feet
# over the falling glass (scratch roof profile, 2026-12-07).
MOUNTS = {"cybertruck": dict(body="MinidoracatTesla_Cybertruck", shell=("MinidoracatTesla_Cybertruck_Glass",), y=0.44,
                             others=("MinidoracatTesla_Cybertruck_Doors", "MinidoracatTesla_Cybertruck_RoofRack",
                                     "MinidoracatTesla_Cybertruck_RoofRackDeck", "MinidoracatTesla_Cybertruck_Glass"),
                             roofbar=dict(y=(0.568, 0.658), z=(0.543, 0.602), x=0.55))}
GAP = 0.003           # the highest roof point under the feet to the feet's underside


def box(x0, x1, y0, y1, z0, z1, top_in=0.0, bottom=False):
    """A box, its top inset top_in front and back (a lens's sloped faces) -> quads wound counter-clockwise seen
    from outside."""
    b = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)]
    t = [(x0, y0 + top_in, z1), (x1, y0 + top_in, z1), (x1, y1 - top_in, z1), (x0, y1 - top_in, z1)]
    q = [t, [b[0], b[1], t[1], t[0]], [b[1], b[2], t[2], t[1]], [b[2], b[3], t[3], t[2]], [b[3], b[0], t[0], t[3]]]
    if bottom:
        q.append([b[3], b[2], b[1], b[0]])
    return q


def housing():
    """The base plate: an octagon in plan (ends chamfered): top, bottom, eight sides."""
    h, d, c = HALF, DEPTH / 2, CHAMFER
    ring = [(-h + c, -d), (h - c, -d), (h, -d + c), (h, d - c), (h - c, d), (-h + c, d), (-h, d - c), (-h, -d + c)]
    bot = [(x, y, BASE[0]) for x, y in ring]
    top = [(x, y, BASE[1]) for x, y in ring]
    return [top, bot[::-1]] + [[bot[i], bot[(i + 1) % 8], top[(i + 1) % 8], top[i]] for i in range(8)]


def pieces():
    """-> [(quads, cell)]"""
    out = [(housing(), HOUSING)]
    fx, fy = HALF - FOOT_IN[0], DEPTH / 2 - FOOT_IN[1]
    for sx in (-1, 1):
        for sy in (-1, 1):
            out.append((box(sx * fx - FOOT_WH[0] / 2, sx * fx + FOOT_WH[0] / 2, sy * fy - FOOT_WH[1] / 2, sy * fy + FOOT_WH[1] / 2,
                            0.0, FOOT_H, bottom=True), FOOT))
    d = DEPTH / 2 - LENS_IN
    out.append((box(-CENTRE_X, CENTRE_X, -d, d, BASE[1], CENTRE_Z, top_in=LENS_TOP_IN - LENS_IN), CENTRE))
    for side, sx in (("L", -1), ("R", 1)):           # mesh -X = the car's left = the engine's L
        x0, x1 = sorted((sx * LENS_X[0], sx * LENS_X[1]))
        cell = LENS0 + 2 * COLOUR[LENS[side]] + (0 if side == "L" else 1)
        out.append((box(x0, x1, -d, d, BASE[1], LENS_Z, top_in=LENS_TOP_IN - LENS_IN), cell))
    return out


def build():
    """-> verts, faces (every face its own corners: flat normals), cell per face; stops on a face wound inward
    (each piece is convex: a face's normal points away from its piece's centre)."""
    V, F, C, bad = [], [], [], 0
    for quads, cell in pieces():
        pc = np.array([p for q in quads for p in q]).mean(0)
        for q in quads:
            a = np.array(q)
            n = np.cross(a[1] - a[0], a[2] - a[0])
            bad += float(np.dot(n, a.mean(0) - pc)) <= 0
            F.append(list(range(len(V), len(V) + len(q))))
            V.extend(q)
            C.append(cell)
    if bad:
        raise SystemExit(f"{bad} faces wound inward")
    return V, F, C


def make_object(V, F, C):
    me = bpy.data.meshes.new(NAME)
    me.from_pydata(V, [], F)
    me.update()
    uv0, uv1 = me.uv_layers.new(name="UV0"), me.uv_layers.new(name="UV1")
    u0 = np.full(len(me.loops) * 2, 0.5, np.float32)
    u1 = np.empty(len(me.loops) * 2, np.float32)
    for p in me.polygons:
        for li in p.loop_indices:
            u1[2 * li], u1[2 * li + 1] = -LB_U - 0.5 - C[p.index], 0.5
    uv0.data.foreach_set("uv", u0)
    uv1.data.foreach_set("uv", u1)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    me.update()
    ob = bpy.data.objects.new(NAME, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def surface(name):
    geos = pv.read_fbx(os.path.join(pv.VEH_DIR, name + ".fbx"))
    V = np.concatenate([g[0] for g in geos])
    T, off = [], 0
    for g in geos:
        T.extend((g[1] + off).tolist())
        off += len(g[0])
    return V, T


def check_mount(car, m, V):
    """Where the bar sits on this car: the feet's underside GAP over the highest roof point under the four feet;
    then no vertex inside the body (a ray up from it meets nothing of the body) and its clearances."""
    bv, bt = surface(m["body"])
    for name in m.get("shell", ()):   # the body's own glass in another model (roof, windows): part of the roof
        gv, gt = surface(name)
        bt = bt + (np.array(gt) + len(bv)).tolist()
        bv = np.concatenate([bv, gv])
    bvh = BVHTree.FromPolygons([Vector(p) for p in bv], bt)
    y0 = m["y"]
    fx, fy = HALF - FOOT_IN[0], DEPTH / 2 - FOOT_IN[1]
    roof, feet = [], {}
    for sx in (-1, 1):
        for sy in (-1, 1):
            for dx in (-FOOT_WH[0] / 2, FOOT_WH[0] / 2):
                for dy in (-FOOT_WH[1] / 2, FOOT_WH[1] / 2):
                    x, y = sx * fx + dx, y0 + sy * fy + dy
                    hit = bvh.ray_cast(Vector((x, y, 5.0)), Vector((0, 0, -1)))
                    if hit[0] is None:
                        raise SystemExit(f"{car}: no roof under ({x:.3f}, {y:.3f})")
                    roof.append(hit[0].z)
                    feet.setdefault(f"{'L' if sx < 0 else 'R'}{'rear' if sy < 0 else 'front'}", []).append(
                        round(hit[0].z, 4))
    z0 = max(roof) + GAP
    P = np.array(V) + [0.0, y0, z0]
    inside = sum(bvh.ray_cast(Vector(p) + Vector((0, 0, 1e-4)), Vector((0, 0, 1)))[0] is not None for p in P)
    under = [bvh.ray_cast(Vector(p), Vector((0, 0, -1))) for p in P]
    res = dict(offset_mesh=[0.0, round(y0, 4), round(z0, 4)],
               offset_script=[0.0, round(z0 / SCALE, 4), round(y0 / SCALE, 4)],
               bbox=[P.min(0).round(4).tolist(), P.max(0).round(4).tolist()],
               roof_under_feet=[round(min(roof), 4), round(max(roof), 4)], roof_per_foot=feet, vertices_inside_body=int(inside),
               lowest_vertex_over_body=round(min(h[3] for h in under if h[0] is not None), 4),
               housing_over_roof=round(min(h[3] for p, h in zip(P, under)
                                           if h[0] is not None and p[2] - z0 >= BASE[0] - 1e-6), 4))
    probe = bvh.ray_cast(Vector((0.3, 0.6, 5.0)), Vector((0, 0, -1)))
    res["body_z_at_x0.3_y0.6 (the RoofLight bar's top)"] = round(probe[0].z, 4) if probe[0] else None
    probe = bvh.ray_cast(Vector((0.0, y0, 5.0)), Vector((0, 0, -1)))
    res["roof_z_at_x0_y_mount"] = round(probe[0].z, 4) if probe[0] else None
    others = {}
    for name in m["others"]:
        if not os.path.isfile(os.path.join(pv.VEH_DIR, name + ".fbx")):
            continue
        ov, ot = surface(name)
        o = BVHTree.FromPolygons([Vector(p) for p in ov], ot)
        lo, hi = ov.min(0), ov.max(0)
        others[name] = dict(min_distance=round(min(o.find_nearest(Vector(p))[3] for p in P), 4),
                            bbox=[lo.round(4).tolist(), hi.round(4).tolist()],
                            bbox_overlap=bool(np.all(P.max(0) >= lo) and np.all(P.min(0) <= hi)))
    res["others"] = others
    rb = m.get("roofbar")
    if rb:
        res["roofbar"] = dict(y=rb["y"], z=rb["z"], half_x=rb["x"], y_gap=round(rb["y"][0] - float(P[:, 1].max()), 4))
    return res


def main():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    V, F, C = build()
    ob = make_object(V, F, C)
    out = os.path.join(pv.VEH_DIR, NAME + ".fbx")
    pv.export_fbx(ob, out)
    rv, rt, ru1 = pv.read_fbx(out)[0]
    cells = sorted({int(round(-u - LB_U - 0.5)) for u in ru1})
    lens_x = {s: [round(x, 4) for x in sorted((sx * LENS_X[0], sx * LENS_X[1]))] for s, sx in (("L", -1), ("R", 1))}
    report = dict(file=os.path.relpath(out, pv.REPO).replace("\\", "/"), tris=int(len(rt)), verts=int(len(rv)),
                  cells=cells, bbox=[rv.min(0).round(4).tolist(), rv.max(0).round(4).tolist()], lens_mesh_x=lens_x,
                  mounts={})
    if abs(float(rv.min(0)[2])) > 1e-5 or cells != sorted(set(C)):
        raise SystemExit(f"readback: origin z {rv.min(0)[2]}, cells {cells} (want {sorted(set(C))})")
    for car, m in MOUNTS.items():
        r = check_mount(car, m, rv)
        report["mounts"][car] = r
        if r["vertices_inside_body"]:
            raise SystemExit(f"{car}: {r['vertices_inside_body']} vertices inside the body")
        for name, o in r["others"].items():
            if o["min_distance"] < 0.005:
                raise SystemExit(f"{car}: touches {name} ({o['min_distance']})")
        if r.get("roofbar") and r["roofbar"]["y_gap"] <= 0:
            raise SystemExit(f"{car}: overlaps the RoofLight bar in y")
    tmp = os.path.join(pv.REPO, "temp", "lightbar")
    os.makedirs(tmp, exist_ok=True)
    json.dump(report, open(os.path.join(tmp, "check.json"), "w"), indent=1)
    print("LIGHTBAR", json.dumps(report))
    for car, r in report["mounts"].items():
        o = r["offset_script"]
        print(f"LIGHTBAR {car} part model offset = {o[0]:.4f} {o[1]:.4f} {o[2]:.4f}")


main()
