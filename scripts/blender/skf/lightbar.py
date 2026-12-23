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
    SHAPE=taxi "$B" -b --factory-startup --python scripts/blender/skf/lightbar.py      # the taxi sign
    SHAPE=taxi TAXI_FACE=bar "$B" ...    # the sign lit as a light bar instead (cells 12 / 13; temp/taxisign only)
    SHAPE=taxi TAXI_FACE=lamp "$B" ...   # the sign face as the white lamp cell 17 (temp/taxisign/lamp only)
    LENS=red "$B" ...    # both lenses red (MinidoracatTesla_LightbarRed.fbx); LENS=blue: both blue (...Blue.fbx)

Writes models_X/vehicles/MinidoracatTesla_Lightbar.fbx, checks each MOUNTS car against its shipped body, doors and
roof racks (no vertex inside the body, clearances; stops on a failure), prints the part model offset for
scripts/vehicles/MinidoracatTesla_Lightbar.txt and writes temp/lightbar/check.json. LENS=red / blue: the same bar and
mounts with both lenses that colour (cells 8 / 9, 10 / 11) for the templates MinidoracatTesla_LightbarRed_<Car> /
LightbarBlue_<Car> (scripts/vehicles/MinidoracatTesla_LightbarColors.txt, which take the mounts from the red / blue
templates), its report in temp/lightbar/<red|blue>/.

Raised (model Raised, the same file, shown while the car wears TeslaArmor): for a MOUNTS car whose "armor" has a roof
basket under the model, the same x and y lifted until the model's lowest point is RAISE_GAP over the basket's highest
point under its plan rectangle (rays every 0.004), proved to cross no triangle of the basket, the body or any door at
any frame of its clip (stops on a failure); printed as "<LIGHTBAR|TAXISIGN> <car> raised offset = x y z" with its
numbers, and kept under "raised" in check.json. A car without a basket gets no line. The Cybercab's "armor" is its
roof rack (its kit has no basket): Raised shows while that is fitted (Upgrades.lua).

SHAPE=taxi: the Model 3 taxi roof sign (template MinidoracatTesla_TaxiSign_Model3, part TeslaTaxiSign) on the same
palette and checks: a plate on four feet carrying a trapezoid sign with TAXI raised on its front and back faces; the
face is cell LB_SIGN (16: lights with the headlights, the frag's "taxi sign"), the letters and feet cell 1, the plate
cell 0. Writes models_X/vehicles/MinidoracatTesla_TaxiSign.fbx (TAXI_FACE=bar: the face as the amber L / R lenses,
cells 12 / 13, to temp/taxisign/MinidoracatTesla_TaxiSignBar.fbx, a comparison only; TAXI_FACE=lamp: cell LB_LAMP 17
to temp/taxisign/lamp/MinidoracatTesla_TaxiSignLamp.fbx, a fixture / author example) and temp/taxisign/check.json.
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
LENS_PAIR = os.environ.get("LENS", "redblue")
LENS = {"redblue": {"L": "red", "R": "blue"}, "red": {"L": "red", "R": "red"}, "blue": {"L": "blue", "R": "blue"}}[LENS_PAIR]
if LENS_PAIR != "redblue":       # another pair: another model file, same code
    NAME += LENS_PAIR.capitalize()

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
MOUNTS = {
    "cybertruck": dict(body="MinidoracatTesla_Cybertruck", shell=("MinidoracatTesla_Cybertruck_Glass",), y=0.44,
                       others=("MinidoracatTesla_Cybertruck_Doors", "MinidoracatTesla_Cybertruck_RoofRack",
                               "MinidoracatTesla_Cybertruck_RoofRackDeck", "MinidoracatTesla_Cybertruck_RoofRackBed",
                               "MinidoracatTesla_Cybertruck_Glass"),
                       roofbar=dict(y=(0.568, 0.658), z=(0.543, 0.602), x=0.55)),
    "model_3":    dict(body="MinidoracatTesla_Model3", shell=("MinidoracatTesla_Model3_Glass",), y=-0.25,
                       others=("MinidoracatTesla_Model3_Doors",), armor="MinidoracatTesla_Model3_Armor"),
    "model_y":    dict(body="MinidoracatTesla_ModelY", shell=("MinidoracatTesla_ModelY_Glass",), y=-0.25,
                       others=("MinidoracatTesla_ModelY_Doors",), armor="MinidoracatTesla_ModelY_Armor"),
    "model_yl":   dict(body="MinidoracatTesla_ModelYL", shell=("MinidoracatTesla_ModelYL_Glass",), y=-0.20,
                       others=("MinidoracatTesla_ModelYL_Doors",), armor="MinidoracatTesla_ModelYL_Armor"),
    "model_s":    dict(body="MinidoracatTesla_ModelS", shell=("MinidoracatTesla_ModelS_Glass",), y=-0.25,
                       others=("MinidoracatTesla_ModelS_Doors",), armor="MinidoracatTesla_ModelS_Armor"),
    "model_x":    dict(body="MinidoracatTesla_ModelX", shell=("MinidoracatTesla_ModelX_Glass",), y=-0.10,
                       others=("MinidoracatTesla_ModelX_Doors",)),
    "cybercab":   dict(body="MinidoracatTesla_Cybercab", shell=("MinidoracatTesla_Cybercab_Glass",), y=0.00,
                       others=("MinidoracatTesla_Cybercab_Doors",), armor="MinidoracatTesla_Cybercab_RoofRackDeck"),
    "semi":       dict(body="MinidoracatTesla_Semi", shell=("MinidoracatTesla_Semi_Glass",), y=0.85,
                       others=("MinidoracatTesla_Semi_Doors", "MinidoracatTesla_Semi_RoofRackDeck")),
}

# ---- the taxi sign (SHAPE=taxi): about 60 x 23 cm on its plate, the sign 17.6 cm over the feet' underside; letters
# 11.4 cm high on the sloped faces, raised 6 mm
SHAPE = os.environ.get("SHAPE", "bar")
BAR_FACE = SHAPE == "taxi" and os.environ.get("TAXI_FACE") == "bar"
LAMP_FACE = SHAPE == "taxi" and os.environ.get("TAXI_FACE") == "lamp"
SIGN, LAMP = 16, 17   # the frag's LB_SIGN, LB_LAMP
SIGN_X, SIGN_Z = 0.225, 0.115         # the sign's half length; its height over the plate
SIGN_D = (0.17, 0.07)                 # its depth at the plate / at its top
LETTER_H, LETTER_S, LETTER_T = 0.094, 0.019, 0.005   # letter height, stroke, how far they stand off the face
if SHAPE == "taxi":
    NAME = "MinidoracatTesla_TaxiSign" + ("Bar" if BAR_FACE else "Lamp" if LAMP_FACE else "")
    HALF, DEPTH, CHAMFER = 0.248, 0.19, 0.015
    FOOT_H, FOOT_WH, FOOT_IN = 0.012, (0.05, 0.05), (0.05, 0.035)
    BASE = (FOOT_H, FOOT_H + 0.018)
    # over the front seats, ahead of the roof's crest; the armor roof basket (y -0.80..0.16) is another livery's
    MOUNTS = {"model_3": dict(MOUNTS["model_3"], y=-0.20)}
GAP = 0.003           # the highest roof point under the feet to the feet's underside
RAISE_GAP = 0.005     # raised: the armor roof basket's highest point under the model to the model's lowest point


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
    if SHAPE == "taxi":
        return out + taxi_pieces()
    d = DEPTH / 2 - LENS_IN
    out.append((box(-CENTRE_X, CENTRE_X, -d, d, BASE[1], CENTRE_Z, top_in=LENS_TOP_IN - LENS_IN), CENTRE))
    for side, sx in (("L", -1), ("R", 1)):           # mesh -X = the car's left = the engine's L
        x0, x1 = sorted((sx * LENS_X[0], sx * LENS_X[1]))
        cell = LENS0 + 2 * COLOUR[LENS[side]] + (0 if side == "L" else 1)
        out.append((box(x0, x1, -d, d, BASE[1], LENS_Z, top_in=LENS_TOP_IN - LENS_IN), cell))
    return out


def letters():
    """TAXI as convex strokes [(u, v) counter-clockwise], centred on (0, 0), u to the reader's right, v up."""
    h, s, gap = LETTER_H / 2, LETTER_S, 0.02
    wt, wa, wx = 0.07, 0.082, 0.072   # T, A, X widths (A wide enough for an open counter over its crossbar)
    rect = lambda u0, u1, v0, v1: [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]  # noqa: E731
    sw = s * 1.1                      # a slanted stroke's width across u
    out, u = [], -(wt + wa + wx + s + 3 * gap) / 2
    out += [rect(u, u + wt, h - s, h), rect(u + (wt - s) / 2, u + (wt + s) / 2, -h, h - s)]           # T
    u += wt + gap
    c = u + wa / 2
    out += [[(u, -h), (u + sw, -h), (c + sw / 2, h), (c - sw / 2, h)],                              # A
            [(u + wa - sw, -h), (u + wa, -h), (c + sw / 2, h), (c - sw / 2, h)],
            rect(u + 0.016, u + wa - 0.016, -0.032, -0.016)]
    u += wa + gap
    out += [[(u, -h), (u + sw, -h), (u + wx, h), (u + wx - sw, h)],                                  # X
            [(u + wx - sw, -h), (u + wx, -h), (u + sw, h), (u, h)]]
    u += wx + gap
    return out + [rect(u, u + s, -h, h)]                                                              # I


def taxi_pieces():
    """The sign (two halves, x < 0 and x > 0: TAXI_FACE=bar lights them as the L / R lenses) and its letters raised
    on the sloped front and back faces, read from in front of each (front: u along -x; mesh +Y = the car's front)."""
    (b, t), z0, z1 = (d / 2 for d in SIGN_D), BASE[1], BASE[1] + SIGN_Z
    out = []
    for sx in (-1, 1):
        x0, x1 = sorted((0.0, sx * SIGN_X))
        bot = [(x0, -b, z0), (x1, -b, z0), (x1, b, z0), (x0, b, z0)]
        top = [(x0, -t, z1), (x1, -t, z1), (x1, t, z1), (x0, t, z1)]
        q = [top, bot[::-1], [bot[0], bot[1], top[1], top[0]], [bot[2], bot[3], top[3], top[2]]]
        e = 1 if sx > 0 else 3            # the outer end: corners 1, 2 (x1) or 3, 0 (x0)
        q.append([bot[e], bot[(e + 1) % 4], top[(e + 1) % 4], top[e]])
        out.append((q, (LENS0 + 2 * COLOUR["amber"] + (sx > 0)) if BAR_FACE else LAMP if LAMP_FACE else SIGN))
    L = np.hypot(b - t, SIGN_Z)
    for sy in (1, -1):                     # front, back
        ex = np.array([-sy, 0.0, 0.0])
        ev = np.array([0.0, -sy * (b - t), SIGN_Z]) / L
        en = np.cross(ex, ev)
        o = np.array([0.0, sy * (b + t) / 2, (z0 + z1) / 2])
        for poly in letters():
            base = [o + u * ex + v * ev for u, v in poly]
            top = [p + LETTER_T * en for p in base]
            n = len(poly)
            out.append(([[tuple(p) for p in top]] + [[tuple(base[i]), tuple(base[(i + 1) % n]), tuple(top[(i + 1) % n]),
                                                       tuple(top[i])] for i in range(n)], FOOT))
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


def read_fbx_named(path):
    """-> [(name, verts, tris)] in mesh coords (same axis transform as pv.read_fbx)."""
    from io_scene_fbx import parse_fbx
    kids = lambda e, name: [c for c in e.elems if c.id == name.encode()]  # noqa: E731
    root = parse_fbx.parse(path)[0]
    out = []
    for g in kids(kids(root, "Objects")[0], "Geometry"):
        nm = g.props[1].decode(errors="ignore").split("\x00")[0] if len(g.props) > 1 and isinstance(
            g.props[1], (bytes, bytearray)) else ""
        V = np.array(kids(g, "Vertices")[0].props[0]).reshape(-1, 3)[:, [0, 2, 1]] * [1, -1, 1]
        pvi = np.array(kids(g, "PolygonVertexIndex")[0].props[0])
        T = np.where(pvi < 0, -pvi - 1, pvi).reshape(-1, 3)
        out.append((nm, V, T))
    return out


def check_doors_sweep(doors_name, P, lb_tris):
    """Evaluate all closing animations in *_Doors.fbx and return (min_dist, any_overlap, per_door_min)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path = os.path.join(pv.VEH_DIR, doors_name + ".fbx")
    bpy.ops.import_scene.fbx(filepath=path)
    scene = bpy.context.scene
    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    actions = list(bpy.data.actions)
    lb_bvh = BVHTree.FromPolygons([Vector(p) for p in P], lb_tris.tolist())
    min_d, any_ov, per_door = 9.999, False, {}
    if not arms or not actions:
        return min_d, any_ov, per_door
    aobj = arms[0]
    if not aobj.animation_data:
        aobj.animation_data_create()
    for act in actions:
        aobj.animation_data.action = act
        r0, r1 = int(act.frame_range[0]), int(act.frame_range[1])
        step = 2 if (r1 - r0) >= 40 else max(1, (r1 - r0) // 8)
        frames = sorted(set(list(range(r0, r1 + 1, step)) + [r1]))
        targets = [m for m in meshes if m.name in act.name] or meshes
        for f in frames:
            scene.frame_set(f)
            deps = bpy.context.evaluated_depsgraph_get()
            for m in targets:
                ev = m.evaluated_get(deps)
                me = ev.to_mesh()
                co = np.empty(len(me.vertices) * 3)
                me.vertices.foreach_get("co", co)
                co = co.reshape(-1, 3)
                M = np.array(ev.matrix_world)
                co = (co @ M[:3, :3].T) + M[:3, 3]
                co = co[:, [0, 2, 1]] * [1.0, -1.0, 1.0]
                tris = [list(p.vertices) for p in me.polygons]
                ev.to_mesh_clear()
                db = BVHTree.FromPolygons([Vector(p) for p in co], tris)
                ov = bool(db.overlap(lb_bvh))
                d = float(min(db.find_nearest(Vector(p))[3] for p in P))
                any_ov = any_ov or ov
                if d < min_d:
                    min_d = d
                prev = per_door.get(m.name, 9.999)
                if d < prev:
                    per_door[m.name] = round(d, 4)
    return round(min_d, 4), bool(any_ov), per_door


def _draw_segments(buf, x0, y0, x1, y1, color, thick=1):
    """Vectorized Bresenham/sampled line drawing on HxWx3 uint8 buffer (y down)."""
    if len(x0) == 0:
        return
    h, w, _ = buf.shape
    dx = np.abs(x1 - x0)
    dy = np.abs(y1 - y0)
    steps = int(max(dx.max(initial=1), dy.max(initial=1)))
    steps = max(1, min(steps, max(h, w)))
    t = np.linspace(0.0, 1.0, steps + 1, dtype=np.float32)[None, :]
    xs = np.rint(x0[:, None] + (x1 - x0)[:, None] * t).astype(np.int32).ravel()
    ys = np.rint(y0[:, None] + (y1 - y0)[:, None] * t).astype(np.int32).ravel()
    ok = (xs >= 0) & (xs < w) & (ys >= 0) & (ys < h)
    xs, ys = xs[ok], ys[ok]
    if thick <= 1:
        buf[ys, xs] = color
    else:
        for oy in range(-(thick // 2), (thick + 1) // 2):
            for ox in range(-(thick // 2), (thick + 1) // 2):
                xx = np.clip(xs + ox, 0, w - 1)
                yy = np.clip(ys + oy, 0, h - 1)
                buf[yy, xx] = color


def _unique_edges(tris, max_edges=18000):
    e = np.vstack([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])
    e = np.sort(e, axis=1)
    e = np.unique(e, axis=0)
    if len(e) > max_edges:
        idx = np.linspace(0, len(e) - 1, max_edges, dtype=np.int32)
        e = e[idx]
    return e


def _draw_lightbar(buf, P, tris, cells, map_fn):
    """Draw lightbar faces/edges in black housing + the lenses' colours + dark centre."""
    palette = {HOUSING: (35, 38, 42), FOOT: (20, 20, 24), CENTRE: (85, 90, 98),
               LENS0 + 2 * COLOUR["red"]: (225, 45, 45), LENS0 + 2 * COLOUR["red"] + 1: (225, 45, 45),
               LENS0 + 2 * COLOUR["blue"]: (45, 110, 235), LENS0 + 2 * COLOUR["blue"] + 1: (45, 110, 235),
               LENS0 + 2 * COLOUR["amber"]: (240, 150, 30), LENS0 + 2 * COLOUR["amber"] + 1: (240, 150, 30),
               SIGN: (250, 200, 30), LAMP: (238, 238, 230)}
    for t, c in zip(tris, cells):
        pts = P[t]
        px, py = map_fn(pts)
        col = palette.get(int(c), (60, 60, 60))
        x0, x1 = int(max(0, np.floor(px.min()))), int(min(buf.shape[1] - 1, np.ceil(px.max())))
        y0, y1 = int(max(0, np.floor(py.min()))), int(min(buf.shape[0] - 1, np.ceil(py.max())))
        if x1 > x0 and y1 > y0:
            gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
            d0 = (px[1] - px[0]) * (gy - py[0]) - (py[1] - py[0]) * (gx - px[0])
            d1 = (px[2] - px[1]) * (gy - py[1]) - (py[2] - py[1]) * (gx - px[1])
            d2 = (px[0] - px[2]) * (gy - py[2]) - (py[0] - py[2]) * (gx - px[2])
            inside = ((d0 >= -1e-4) & (d1 >= -1e-4) & (d2 >= -1e-4)) | (
                (d0 <= 1e-4) & (d1 <= 1e-4) & (d2 <= 1e-4))
            buf[gy[inside], gx[inside]] = col
    e = _unique_edges(tris, max_edges=5000)
    px, py = map_fn(P)
    _draw_segments(buf, px[e[:, 0]], py[e[:, 0]], px[e[:, 1]], py[e[:, 1]], (10, 10, 12), thick=1)


def render_preview(car, m, bv_body, bt_body, bv_glass, bt_glass, bvh_roof, P, lb_tris, lb_cells, y0, z0, out_png):
    """Orthographic side (full + zoom) and top preview PNG via numpy + bpy.data.images."""
    W, H = 1600, 900
    buf = np.full((H, W, 3), 245, np.uint8)
    dv, dt = surface(m["body"] + "_Doors")
    # Extra optional meshes (Cybertruck roof racks)
    extra = []
    for name in m["others"]:
        if name.endswith("_Doors") or name.endswith("_Glass"):
            continue
        p = os.path.join(pv.VEH_DIR, name + ".fbx")
        if os.path.isfile(p):
            extra.append(surface(name))

    # Panel boxes: left-top side full, left-bottom side zoom, right top-view full
    panels = [
        (20, 20, 840, 420),     # side full
        (20, 460, 840, 880),    # side zoom around lightbar
        (880, 20, 1580, 880),   # top full
    ]
    for x0, y0p, x1, y1p in panels:
        buf[y0p:y1p, x0:x1] = (252, 252, 254)
        buf[y0p:y0p + 2, x0:x1] = (180, 185, 192)
        buf[y1p - 2:y1p, x0:x1] = (180, 185, 192)
        buf[y0p:y1p, x0:x0 + 2] = (180, 185, 192)
        buf[y0p:y1p, x1 - 2:x1] = (180, 185, 192)

    all_v = np.concatenate([bv_body, bv_glass, P])
    ymin, ymax = float(all_v[:, 1].min()), float(all_v[:, 1].max())
    zmin, zmax = float(all_v[:, 2].min()), float(all_v[:, 2].max())
    xmin, xmax = float(all_v[:, 0].min()), float(all_v[:, 0].max())

    def fit_map(px0, py0, px1, py1, umin, umax, vmin, vmax, flip_v=True):
        uw, vh = max(1e-4, umax - umin), max(1e-4, vmax - vmin)
        pw, ph = (px1 - px0 - 24), (py1 - py0 - 24)
        sc = min(pw / uw, ph / vh)
        cx, cy = (px0 + px1) * 0.5, (py0 + py1) * 0.5
        cu, cv = (umin + umax) * 0.5, (vmin + vmax) * 0.5
        def _fn(u, v):
            su = cx + (u - cu) * sc
            sv = cy - (v - cv) * sc if flip_v else cy + (v - cv) * sc
            return su, sv
        return _fn, sc

    # 1. Side full (Y -> x, Z -> y)
    m_sf, _ = fit_map(*panels[0], ymin - 0.15, ymax + 0.15, zmin - 0.08, zmax + 0.14)
    for verts, tris, col, th in [
        (bv_body, np.array(bt_body), (175, 180, 188), 1),
        (dv, np.array(dt), (225, 145, 50), 1),
        (bv_glass, np.array(bt_glass), (95, 165, 205), 1),
    ]:
        e = _unique_edges(tris, 14000)
        sx, sy = m_sf(verts[:, 1], verts[:, 2])
        _draw_segments(buf, sx[e[:, 0]], sy[e[:, 0]], sx[e[:, 1]], sy[e[:, 1]], col, th)
    for ev, et in extra:
        e = _unique_edges(np.array(et), 4000)
        sx, sy = m_sf(ev[:, 1], ev[:, 2])
        _draw_segments(buf, sx[e[:, 0]], sy[e[:, 0]], sx[e[:, 1]], sy[e[:, 1]], (110, 80, 180), 2)
    _draw_lightbar(buf, P, lb_tris, lb_cells, lambda pts: m_sf(pts[:, 1], pts[:, 2]))

    # 2. Side zoom (Y in [y0 - 0.55, y0 + 0.55], Z in [z0 - 0.14, z0 + 0.18])
    zy0, zy1 = y0 - 0.55, y0 + 0.55
    zz0, zz1 = z0 - 0.14, z0 + 0.18
    m_sz, _ = fit_map(*panels[1], zy0, zy1, zz0, zz1)
    # Clip body/doors/glass edges near zoom box
    for verts, tris, col, th in [
        (bv_body, np.array(bt_body), (185, 190, 198), 1),
        (dv, np.array(dt), (225, 145, 50), 2),
        (bv_glass, np.array(bt_glass), (95, 165, 205), 1),
    ]:
        e = _unique_edges(tris, 20000)
        v0, v1 = verts[e[:, 0]], verts[e[:, 1]]
        ok = (np.maximum(v0[:, 1], v1[:, 1]) >= zy0) & (np.minimum(v0[:, 1], v1[:, 1]) <= zy1) & (
            np.maximum(v0[:, 2], v1[:, 2]) >= zz0) & (np.minimum(v0[:, 2], v1[:, 2]) <= zz1)
        e = e[ok]
        if len(e):
            sx, sy = m_sz(verts[:, 1], verts[:, 2])
            _draw_segments(buf, sx[e[:, 0]], sy[e[:, 0]], sx[e[:, 1]], sy[e[:, 1]], col, th)
    for ev, et in extra:
        e = _unique_edges(np.array(et), 8000)
        sx, sy = m_sz(ev[:, 1], ev[:, 2])
        _draw_segments(buf, sx[e[:, 0]], sy[e[:, 0]], sx[e[:, 1]], sy[e[:, 1]], (110, 80, 180), 2)
    # Roof centerline (x=0) and foot-line (x=0.37) exact profiles in zoom view
    ys_prof = np.linspace(zy0, zy1, 220)
    for x_prof, col, th in [(0.0, (25, 25, 30), 2), (HALF - FOOT_IN[0], (40, 140, 85), 2)]:
        pts_p = []
        for yp in ys_prof:
            h = bvh_roof.ray_cast(Vector((x_prof, float(yp), 5.0)), Vector((0, 0, -1)))
            if h[0] is not None and zz0 - 0.05 <= h[0].z <= zz1 + 0.05:
                pts_p.append((float(yp), h[0].z))
        if len(pts_p) >= 2:
            pa = np.array(pts_p)
            px, py = m_sz(pa[:, 0], pa[:, 1])
            _draw_segments(buf, px[:-1], py[:-1], px[1:], py[1:], col, th)
    _draw_lightbar(buf, P, lb_tris, lb_cells, lambda pts: m_sz(pts[:, 1], pts[:, 2]))

    # 3. Top full (X -> x, Y -> y, +Y up)
    m_tf, _ = fit_map(*panels[2], xmin - 0.15, xmax + 0.15, ymin - 0.15, ymax + 0.15)
    for verts, tris, col, th in [
        (bv_body, np.array(bt_body), (185, 190, 198), 1),
        (bv_glass, np.array(bt_glass), (105, 175, 215), 1),
        (dv, np.array(dt), (225, 145, 50), 1),
    ]:
        e = _unique_edges(tris, 14000)
        sx, sy = m_tf(verts[:, 0], verts[:, 1])
        _draw_segments(buf, sx[e[:, 0]], sy[e[:, 0]], sx[e[:, 1]], sy[e[:, 1]], col, th)
    # Highlight roof-height door edges (falcon / butterfly / upper door frames)
    z_roof_cut = float(np.concatenate([bv_body, bv_glass])[:, 2].max()) - 0.25
    ed = _unique_edges(np.array(dt), 24000)
    hi = (dv[ed[:, 0], 2] >= z_roof_cut) | (dv[ed[:, 1], 2] >= z_roof_cut)
    ed_hi = ed[hi]
    if len(ed_hi):
        sx, sy = m_tf(dv[:, 0], dv[:, 1])
        _draw_segments(buf, sx[ed_hi[:, 0]], sy[ed_hi[:, 0]], sx[ed_hi[:, 1]], sy[ed_hi[:, 1]], (225, 70, 20), 2)
    for ev, et in extra:
        e = _unique_edges(np.array(et), 4000)
        sx, sy = m_tf(ev[:, 0], ev[:, 1])
        _draw_segments(buf, sx[e[:, 0]], sy[e[:, 0]], sx[e[:, 1]], sy[e[:, 1]], (110, 80, 180), 2)
    _draw_lightbar(buf, P, lb_tris, lb_cells, lambda pts: m_tf(pts[:, 0], pts[:, 1]))

    # Write PNG via bpy.data.images (RGBA bottom-up)
    rgba = np.empty((H, W, 4), dtype=np.float32)
    rgba[:, :, :3] = buf[::-1].astype(np.float32) / 255.0
    rgba[:, :, 3] = 1.0
    img = bpy.data.images.new(f"preview_{car}", width=W, height=H, alpha=False)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = out_png
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def check_mount(car, m, V, lb_tris, lb_cells, preview_dir):
    """Where the bar sits on this car: the feet's underside GAP over the highest roof point under the four feet;
    then no vertex inside the body (a ray up from it meets nothing of the body) and its clearances."""
    bv_body, bt_body = surface(m["body"])
    bv, bt = bv_body, list(bt_body)
    bv_glass_list, bt_glass_list, goff = [], [], 0
    for name in m.get("shell", ()):   # the body's own glass in another model (roof, windows): part of the roof
        gv, gt = surface(name)
        bt_glass_list.extend((np.array(gt) + goff).tolist())
        bv_glass_list.append(gv)
        goff += len(gv)
        bt = bt + (np.array(gt) + len(bv)).tolist()
        bv = np.concatenate([bv, gv])
    bv_glass = np.concatenate(bv_glass_list) if bv_glass_list else np.zeros((0, 3))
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
    # Dense grid under the housing underside (z = BASE[0]) so curved roof peaks at x=0 cannot clip between corners
    hs_clrs = []
    for hx in np.linspace(-HALF, HALF, 37):
        for hy in np.linspace(-DEPTH / 2, DEPTH / 2, 9):
            if abs(hx) + abs(hy) <= HALF + DEPTH / 2 - CHAMFER + 1e-6:
                hit = bvh.ray_cast(Vector((float(hx), y0 + float(hy), 5.0)), Vector((0, 0, -1)))
                if hit[0] is not None:
                    hs_clrs.append((z0 + BASE[0]) - hit[0].z)
    res = dict(offset_mesh=[0.0, round(y0, 4), round(z0, 4)],
               offset_script=[0.0, round(z0 / SCALE, 4), round(y0 / SCALE, 4)],
               bbox=[P.min(0).round(4).tolist(), P.max(0).round(4).tolist()],
               roof_under_feet=[round(min(roof), 4), round(max(roof), 4)], roof_per_foot=feet, vertices_inside_body=int(inside),
               lowest_vertex_over_body=round(min(h[3] for h in under if h[0] is not None), 4),
               housing_over_roof=round(min(h[3] for p, h in zip(P, under)
                                           if h[0] is not None and p[2] - z0 >= BASE[0] - 1e-6), 4),
               housing_underside_min_clearance=round(min(hs_clrs), 4) if hs_clrs else None)
    if m.get("roofbar"):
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
    # Door opening bounds near roof height and full animation sweep check
    doors_name = m["body"] + "_Doors"
    z_roof_cut = float(bv[:, 2].max()) - 0.25
    door_roof = {}
    for dnm, dv, _ in read_fbx_named(os.path.join(pv.VEH_DIR, doors_name + ".fbx")):
        hi = dv[dv[:, 2] >= z_roof_cut]
        if len(hi):
            door_roof[dnm] = dict(x=[round(float(hi[:, 0].min()), 4), round(float(hi[:, 0].max()), 4)],
                                  y=[round(float(hi[:, 1].min()), 4), round(float(hi[:, 1].max()), 4)],
                                  z=[round(float(hi[:, 2].min()), 4), round(float(hi[:, 2].max()), 4)])
    res["doors_roof_opening"] = door_roof
    sweep_min, sweep_ov, sweep_per_door = check_doors_sweep(doors_name, P, lb_tris)
    closed_min = others[doors_name]["min_distance"] if doors_name in others else sweep_min
    res["door_open_sweep_min_distance"] = sweep_min
    res["door_open_sweep_overlap"] = sweep_ov
    res["door_open_sweep_per_door"] = sweep_per_door
    res["door_opening_min_distance"] = round(min(closed_min, sweep_min), 4)
    if m.get("armor") and os.path.isfile(os.path.join(pv.VEH_DIR, m["armor"] + ".fbx")):
        av, at = surface(m["armor"])
        ab = BVHTree.FromPolygons([Vector(p) for p in av], at)
        alo, ahi = av.min(0), av.max(0)
        res["armor_roof"] = dict(min_distance=round(min(ab.find_nearest(Vector(p))[3] for p in P), 4),
                                 bbox_overlap=bool(np.all(P.max(0) >= alo) and np.all(P.min(0) <= ahi)))
        # raised (the Raised model, worn over the TeslaArmor roof basket): same x, y; lowest point RAISE_GAP over the
        # basket's highest point under the model's plan rectangle
        lo, hi = np.min(V, 0), np.max(V, 0)
        tops = [h[0].z for x in np.arange(lo[0], hi[0] + 1e-9, 0.004) for y in np.arange(lo[1], hi[1] + 1e-9, 0.004)
                for h in (ab.ray_cast(Vector((x, y0 + y, 5.0)), Vector((0, 0, -1))),) if h[0] is not None]
        if tops:
            zr = round(max(tops) + RAISE_GAP, 4)
            Q = np.array(V) + [0.0, y0, zr]
            qb = BVHTree.FromPolygons([Vector(p) for p in Q], lb_tris.tolist())
            d_min, d_ov, _ = check_doors_sweep(doors_name, Q, lb_tris)
            res["raised"] = dict(offset_mesh=[0.0, round(y0, 4), zr], offset_script=[0.0, round(zr / SCALE, 4),
                                                                                         round(y0 / SCALE, 4)],
                                 basket_top_under=round(max(tops), 4),
                                 armor_min=round(min(min(ab.find_nearest(Vector(p))[3] for p in Q),
                                                     min(qb.find_nearest(Vector(p))[3] for p in av)), 4),
                                 armor_pairs=len(ab.overlap(qb)), body_pairs=len(bvh.overlap(qb)),
                                 body_min=round(min(bvh.find_nearest(Vector(p))[3] for p in Q), 4),
                                 over_roof_at_x0=round(zr - probe[0].z, 4) if probe[0] else None,
                                 doors_min=d_min, doors_overlap=d_ov)
    rb = m.get("roofbar")
    if rb:
        res["roofbar"] = dict(y=rb["y"], z=rb["z"], half_x=rb["x"], y_gap=round(rb["y"][0] - float(P[:, 1].max()), 4))
    render_preview(car, m, bv_body, bt_body, bv_glass, bt_glass_list, bvh, P, lb_tris, lb_cells, y0, z0,
                   os.path.join(preview_dir, f"preview_{car}.png"))
    return res


def main():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    V, F, C = build()
    ob = make_object(V, F, C)
    taxi = os.path.join(pv.REPO, "temp", "taxisign")
    tmp = (os.path.join(pv.REPO, "temp", "lightbar") if SHAPE != "taxi"
           else os.path.join(taxi, "bar") if BAR_FACE
           else os.path.join(taxi, "lamp") if LAMP_FACE else taxi)
    if SHAPE != "taxi" and LENS_PAIR != "redblue":
        tmp = os.path.join(tmp, LENS_PAIR)
    os.makedirs(tmp, exist_ok=True)
    out = os.path.join(taxi if BAR_FACE else tmp if LAMP_FACE else pv.VEH_DIR, NAME + ".fbx")
    tmp_out = os.path.join(tmp, NAME + ".tmp.fbx")
    pv.export_fbx(ob, tmp_out)
    rv, rt, ru1 = pv.read_fbx(tmp_out)[0]
    lb_cells = [int(round(-u - LB_U - 0.5)) for u in ru1.reshape(-1, 3)[:, 0]]
    cells = sorted({int(round(-u - LB_U - 0.5)) for u in ru1})
    report = dict(file=os.path.relpath(out, pv.REPO).replace("\\", "/"), tris=int(len(rt)), verts=int(len(rv)),
                  cells=cells, bbox=[rv.min(0).round(4).tolist(), rv.max(0).round(4).tolist()], mounts={})
    if SHAPE != "taxi":
        report["lens_mesh_x"] = {s: [round(x, 4) for x in sorted((sx * LENS_X[0], sx * LENS_X[1]))]
                                 for s, sx in (("L", -1), ("R", 1))}
    if abs(float(rv.min(0)[2])) > 1e-5 or cells != sorted(set(C)):
        raise SystemExit(f"readback: origin z {rv.min(0)[2]}, cells {cells} (want {sorted(set(C))})")
    for car, m in MOUNTS.items():
        r = check_mount(car, m, rv, rt, lb_cells, tmp)
        report["mounts"][car] = r
        if r["vertices_inside_body"]:
            raise SystemExit(f"{car}: {r['vertices_inside_body']} vertices inside the body")
        if r["housing_underside_min_clearance"] is None or r["housing_underside_min_clearance"] <= 0:
            raise SystemExit(f"{car}: housing underside clearance <= 0 ({r['housing_underside_min_clearance']})")
        if r["door_open_sweep_overlap"] or r["door_opening_min_distance"] < 0.005:
            raise SystemExit(f"{car}: door sweep collision ({r['door_opening_min_distance']}, overlap={r['door_open_sweep_overlap']})")
        q = r.get("raised")
        if q and (q["armor_pairs"] or q["body_pairs"] or q["doors_overlap"] or q["doors_min"] < 0.005):
            raise SystemExit(f"{car}: raised model crosses the basket, body or a door ({q})")
        for name, o in r["others"].items():
            if o["min_distance"] < 0.005:
                raise SystemExit(f"{car}: touches {name} ({o['min_distance']})")
        if r.get("roofbar") and r["roofbar"]["y_gap"] <= 0:
            raise SystemExit(f"{car}: overlaps the RoofLight bar in y")
    # into the MOD (or temp/taxisign) only once every mount passed: a failed check leaves the shipped file as it was
    if os.path.isfile(out):
        ov, ot, ou1 = pv.read_fbx(out)[0]
        if np.array_equal(rv, ov) and np.array_equal(rt, ot) and np.array_equal(ru1, ou1):
            os.remove(tmp_out)
        else:
            os.replace(tmp_out, out)
    else:
        os.replace(tmp_out, out)
    json.dump(report, open(os.path.join(tmp, "check.json"), "w"), indent=1)
    tag = "TAXISIGN" if SHAPE == "taxi" else "LIGHTBAR"
    print(tag, json.dumps(report))
    for car, r in report["mounts"].items():
        o = r["offset_script"]
        print(f"{tag} {car} part model offset = {o[0]:.4f} {o[1]:.4f} {o[2]:.4f}")
        q = r.get("raised")
        if q:
            o = q["offset_script"]
            print(f"{tag} {car} raised offset = {o[0]:.4f} {o[1]:.4f} {o[2]:.4f}", json.dumps(q))


main()
