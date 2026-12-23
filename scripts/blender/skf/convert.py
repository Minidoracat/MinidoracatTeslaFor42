"""A car's body from its Sketchfab source (scripts/blender/skf/cars/<CAR>.py, default model_y: BloxBloger's "2026
Tesla Model Y Performance", CC BY-NC 4.0, CREDITS.md): source OBJ -> PZ body FBX (the mod's cabin and the body glass
inside), doors FBX (VehicleSkeleton, "<Part>_closing" clips), wheel FBX, 8 skins, mask, lights, and the geometry block
of the vehicle script.

    B="C:/Program Files/Blender Foundation/Blender 5.2/blender.exe"
    "$B" -b --factory-startup --python scripts/blender/skf/convert.py -- official   # design-studio renders (once)
    "$B" -b --factory-startup --python scripts/blender/skf/convert.py -- build      # everything else, ~20 s
    "$B" -b --factory-startup --python scripts/blender/skf/convert.py -- view <out_prefix> <N,NE,..> <shut|all|gate|frunk|fl|..>
    "$B" -b --factory-startup --python scripts/blender/skf/convert.py -- appcar   # phone App car images, 8 paints
    "$B" -b --factory-startup --python scripts/blender/skf/convert.py -- inspect  # source objects -> TMP/inspect.json
    "$B" -b --factory-startup --python scripts/blender/skf/convert.py -- detail   # cabin detail FBX (Viewpoint) only,
                                                                                  # from the built body: no source needed
    "$B" -b --factory-startup --python scripts/blender/skf/convert.py -- armor    # TeslaArmor kit only (armor.py, after
                                                                                  # a build); view ARMOR=1 draws it,
                                                                                  # state `every` opens all
    CAR=<car> "$B" ...                                                            # another cars/<car>.py

Source (gitignored): TMP/<the car's SRC>; Model Y: temp/skf/src/source/Tesla Model Y Performance 2026.obj (+ .mtl),
the OBJ inside the Sketchfab download. Its materials are flat colours, its panels separate components (door skins,
hood, tailgate cut along the real panel lines), so parts and zones come from components and a few side-view lines,
colours from materials; AO and normals are baked for the paint's light. The cabin and trunk are the mod's own
(cabin.py), not the source's interior; shared code (door slab, skeleton export, damage UV1, wheel, script block) in
scripts/blender/common/pzveh.py.
Frame: +Y front, +Z up, -X car left, 1 unit = 1 grid (vanilla raw FBX coords), pre-centre ground z = 0.
"""
import bpy, bmesh, colorsys, json, math, os, re, sys
import numpy as np
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "common"))
sys.path.insert(0, HERE)
import pzveh as pv  # noqa: E402
import cabin as cab  # noqa: E402
TMP = pv.TMP
C = pv.CAR                                 # this car's values (cars/<car>.py; keys = the constants below)
SRC = os.path.join(TMP, *C["SRC"])
K = pv.K                                   # grid per metre; the source is in metres
SRC_C, BELT_Z, TIRE_OBJ = C["SRC_C"], C["BELT_Z"], C["TIRE_OBJ"]
SRC_SCALE, SRC_FLIP = C["SRC_SCALE"], C["SRC_FLIP"]
SKIN, MASK = 2048, 512

# ---- what each source object is (names from the OBJ; sizes in the build log or inspect) ----
DROP, DECIMATE, PAINT_MAT, GLASS_MATS, GLASS_OPAQUE, ROOF_PANE, MIRROR_CAP, LAMPS = (C[k] for k in (
    "DROP", "DECIMATE", "PAINT_MAT", "GLASS_MATS", "GLASS_OPAQUE", "ROOF_PANE", "MIRROR_CAP", "LAMPS"))
DROP_COMPS, CARBON, ARCH_LINER, PLATES, GLASS_BACKS, SEAL_CLIP, RAIL = (C[k] for k in (
    "DROP_COMPS", "CARBON", "ARCH_LINER", "PLATES", "GLASS_BACKS", "SEAL_CLIP", "RAIL"))
# skin colour (sRGB 0-255) per material: the source's (the car's MAT_RGB) and the mod's own; paint comes from the
# official renders (textures())
MAT_RGB = {**C["MAT_RGB"], "badge_chrome": (196, 200, 206), "badge_black": (8, 8, 10),
           "caliper_red": (180, 20, 28),             # Performance calipers (official RIMCLOSEUP, lit side)
           "badge_perf": (57, 61, 70),               # Performance badge plate (navy starburst, mean colour; models.md)
           "arch_liner": (16, 16, 18),               # arch_liners()
           "badge_etch": (150, 152, 156)}            # laser-etched badge (CERBERUS; textures(): a shade of the paint)
# chrome badges mirror the surroundings: bright on a dark paint, grey on a light one (median V >= 0.55: PearlWhite
# read 196 on ~210 paint, gone)
CHROME = ((200, 204, 210), (104, 108, 114))
INK = C.get("BADGE_INK")                   # a car's badge inked by the paint instead (textures(); Model Y L's MODEL Y)
# paint light (textures()): official-render paint quantile q = (base + up x upness(nz) + height x h) x AO term:
# (base, up, height); h = face centre height, 0 at the lowest face, 1 at the roof. Calibration knob. Only soft volume:
# the game lights a car by ambient alone in daylight (vehicle_multiuv.frag:72-96, no sun direction), so the skin keeps
# the shape (roof / hood over the sides, lower body darker where it reflects the ground, AO in the seams).
# The baked highlights that were here (B, b6f85cb: a shoulder band, a softbox lobe) sat on the same panels at every
# heading; on the rear haunch the band put the whole fender on the render's highlight quantiles (user 2026-10-27
# 「每台車這裡白白有點突兀」「反光效果不太自然」). A narrower set (0.12, 0.06, 0.3) / p10-p97 0.30-0.56 read as a flat
# sticker (tesla-sheen-1027e); a curvature term from the decimated mesh came out blotchy, smoothed it added nothing
PAINT_Q = (0.12, 0.25, 0.25)
# percentiles of all paint texels -> quantile of the official ramp (pv.official_ramp), plus the darkest / brightest
# texel's. Kept under the ramp's highlight end (Diamond Black's top 20 % of quantiles 47-192 sRGB): p50 where B had it
# (CAL's offsets stay valid), p10-p97 0.22-0.65 against B's 0.09-0.92
PAINT_TARGET = ((10, 0.22), (25, 0.31), (50, 0.415), (75, 0.51), (90, 0.59), (97, 0.65))
PAINT_ENDS = (0.03, 0.72)
PAINT_ALPHA = 254 / 255                    # skin alpha of the paint texels (textures(): the shader's paint flag)
LIGHT_RGB = {"head": (255, 250, 240), "tail": (255, 30, 30)}

# ---- part lines and panels, pre-centre grid (the car's; read off the source's panel edges, build log OUTLINE) ----
LINES, FRONT_Y, SILL_Z, ARCH, DOOR_Y, GATE_Z, REAR_ARCH, GATE_X, STOP_X = (C[k] for k in (
    "LINES", "FRONT_Y", "SILL_Z", "ARCH", "DOOR_Y", "GATE_Z", "REAR_ARCH", "GATE_X", "STOP_X"))
IN_DOOR, IN_GATE, PANELS, GUARDS, PANES = (C[k] for k in ("IN_DOOR", "IN_GATE", "PANELS", "GUARDS", "PANES"))
SEAL_DEFAULT = (0.008, 0.02)
SEAL = C.get("SEAL", SEAL_DEFAULT)        # grid: dark strip behind every panel edge (depth, reach past the edge):
#                                             the source's panel gaps are real gaps, the ground showed through them
DOOR_REACH = 0.10                          # grid: a whole component goes to a door within this of its paint skin
#                                             (classify; the slab is pv.DOOR_T 0.06 deep, the farthest door part 0.08)
CUT, CUT_X, DOOR_OBJS, GATE_OBJS, GATE_COMPS = (C[k] for k in ("CUT", "CUT_X", "DOOR_OBJS", "GATE_OBJS", "GATE_COMPS"))
PLANES, CUT_X_Y, GATE_CUT_COMPS, GATE_HINGE = (C[k] for k in ("PLANES", "CUT_X_Y", "GATE_CUT_COMPS", "GATE_HINGE"))
# badges (badges(); the car's places): T on the frunk lid, TESLA on the light blade, MODEL Y on the tailgate
BADGE_OFF = 0.003                          # grid off the surface (no depth fight)
T_BADGE, TESLA, LENS_X, MODELY, CALIPER = (C[k] for k in ("T_BADGE", "TESLA", "LENS_X", "MODELY", "CALIPER"))
BADGE_Y, BLADE, PERF_BADGE = C["BADGE_Y"], C["BLADE"], C["PERF_BADGE"]
SWATCH = ("Badge_T", "Badge_TESLA", "Badge_MODELY", "Caliper") + (("Badge_CERB",) if C.get("CERBERUS") else ()) \
    + (("Badge_CAM",) if C.get("CAMERA") else ()) + (("Badge_BLADE",) if LAMPS.get("blade_swatch") else ()) \
    + (("Badge_BLADE_R",) if LAMPS.get("blade_split") else ()) + (("Badge_WORD",) if C.get("WORDMARK") else ())
#                                            one flat-colour UV spot each (unwrap()); LAMPS blade_swatch (Model Y L,
#                                            a flat red bar): the blade too, so the lights texture lights it whole
#                                            (its own thin island came out dashed at 512); LAMPS blade_split (Model Y):
#                                            its right half (x > 0) on a spot of its own, so each half takes its own
#                                            side's tail zone (one spot baked the whole bar LightRT: a removed right
#                                            rear lamp put out all of it); WORDMARK (Cybercab): its three wordmarks
#                                            (Badge_WORD_<part>) on one spot
SWATCH_U = 0.03                            # UV0 strip kept for them at u > 1 - SWATCH_U
# SEAM_LINE tone: the lines' flat UV0 / UV1 spot, a 512 texel's centre in that strip between the first two spots
SEAM_SPOT = (504.5 / 512, (round(512 / len(SWATCH)) + 0.5) / 512)
SMOKE_RGB = (62, 58, 60)                   # the light blade by day: smoked lens, so the black letters read
# part index: 0 body, 1-6 these slots whether the car has them or not (classify's door numbers), then any other DOORS
# part (the tonneau); a two-seater's DOORS has no rear doors, nothing is numbered 3 / 4 (in_door, classify)
PARTS = ["Body", "DoorFrontLeft", "DoorFrontRight", "DoorRearLeft", "DoorRearRight", "TrunkDoor", "EngineDoor"]
PARTS += [p for p in pv.DOORS if p not in PARTS]
REAR_DOORS = "DoorRearLeft" in pv.DOORS
FRUNK_TUB = C["FRUNK_TUB"]                 # the bin under the frunk lid (frunk_tub())
ZN = list(pv.Z)                            # zone index -> name
CELL = {c: i for i, c in enumerate(pv.CABIN_CELLS)}
GLASS_ZONES = ("WinT", "WinH", "WinLH", "WinLT", "WinRH", "WinRT", "LightBarL")   # UV1 glass code order (the frag's
#                                                                                  GLASS_ZONE[], feat/edges-1025)
ROLL_N = 8                                 # a rolling tonneau's strips (tonneau_strips); strip 0 stays: the canister lid
BED_TUB, ROOF_BAR = C.get("BED_TUB"), C.get("ROOF_BAR")   # a pickup's bed and roof light bar (bed_tub, roof_bar)
# falcon wing doors (DOORS axis "falcon"; Model X): pre-centre (|x|, z) of the roof hinge, the elbow (the second
# hinge where the roof part meets the side glass) and a point down the side glass (sets the bone split at the elbow)
FALCON = C.get("FALCON")


def lin(name, z):
    if len(LINES[name]) > 2:               # a polyline (z ascending), held flat past its ends
        y, zz = np.array(LINES[name]).T
        return np.interp(z, zz, y)
    (y1, z1), (y2, z2) = LINES[name]
    return y1 + (y2 - y1) * (z - z1) / (z2 - z1)


def plane(name):
    """(co, no) of the bisect plane of a cut: side-view lines are planes along x."""
    (y1, z1), (y2, z2) = LINES[name]
    n = Vector((0, z2 - z1, -(y2 - y1))).normalized()
    return (0, y1, z1), tuple(n)


def in_door(p, t=0.0):
    """Door index 1-4 (DOORS order) of points p (N x 3) by the side-view lines, 0 outside; t widens every bound."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    up = z > IN_DOOR["up"]
    fd = (y < FRONT_Y + t) & (z > SILL_Z - t) & (y > np.where(up, lin("BF", z), lin("S", z)) - t)
    rd = (z > SILL_Z - t) & np.where(up, (y < lin("BR", z) + t) & (y > lin("D", z) - t),
                                     (y < lin("S", z) + t) & (y > lin("R1", z) - t) & ((z > ARCH[0] - t) | (y > ARCH[1] - t))) \
        if REAR_DOORS else np.zeros(len(p), bool)      # (a two-seater: no rear door, no BR / D / R1 lines)
    side = np.abs(x) > IN_DOOR["x"]
    left = x < 0
    return np.where(side & fd, np.where(left, 1, 2), np.where(side & rd, np.where(left, 3, 4), 0))


def in_gate(p, t=0.0):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    g = IN_GATE
    return (y < g["y"] + t) & (z > g["z"] - t) & (np.abs(x) < np.where(z > g["up"], g["x_up"], GATE_X) + t)


CARBON_EDGE = {}                           # CARBON zone index -> its band's inner border (x, coordinate), edit()


def lower_hull(p, depth):
    """Lower convex hull (monotone chain) of points p (N x 2: x, coordinate), moved depth up the coordinate: the
    border of a CARBON edge band along a convex outline (the trunk lid's trailing edge seen from above)."""
    h = []
    for q in p[np.lexsort((p[:, 1], p[:, 0]))]:
        while len(h) > 1 and (h[-1][0] - h[-2][0]) * (q[1] - h[-2][1]) <= (h[-1][1] - h[-2][1]) * (q[0] - h[-2][0]):
            h.pop()
        if not h or q[0] > h[-1][0]:
            h.append(q)
    h = np.array(h)
    return h[:, 0], h[:, 1] + depth


def src_frame():
    """Source as imported (import_source) -> pre-centre grid frame, SRC_C centred. OBJ (-Z forward, Y up): front -X,
    left -Y; SRC_FLIP: front +X, left +Y (the glTF importer's Z up). SRC_SCALE: metres per source unit. SRC_YFRONT
    (an FBX, Z up): front -Y, left +X, SRC_C the source's (x, y) centre, ground at source z SRC_YFRONT, and
    SRC_STRETCH (width, length, height) factors onto the official size."""
    if C.get("SRC_YFRONT") is not None:
        sx, sy, sz = (K * SRC_SCALE * f for f in C["SRC_STRETCH"])
        return Matrix(((-sx, 0, 0, sx * SRC_C[0]), (0, -sy, 0, sy * SRC_C[1]), (0, 0, sz, -sz * C["SRC_YFRONT"]),
                       (0, 0, 0, 1)))
    s = K * SRC_SCALE * (-1 if SRC_FLIP else 1)
    tz = -K * SRC_SCALE * C["SRC_Z"] if C.get("SRC_Z") else 0   # SRC_Z: the ground in source z (glTF Model S)
    return Matrix(((0, s, 0, -s * SRC_C[1]), (-s, 0, 0, s * SRC_C[0]), (0, 0, K * SRC_SCALE, tz), (0, 0, 0, 1)))


def import_source():
    """The source into an empty scene, OBJ, FBX, glTF or .blend (a prep's own scene, Cybercab: face attributes such as
    `panel` kept); glTF / FBX nest meshes under empties: unparented in place."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if SRC.lower().endswith(".blend"):
        with bpy.data.libraries.load(SRC) as (src, dst):
            dst.objects = list(src.objects)
        for o in dst.objects:
            bpy.context.scene.collection.objects.link(o)
    elif SRC.lower().endswith((".glb", ".gltf", ".fbx")):
        if SRC.lower().endswith(".fbx"):
            bpy.ops.import_scene.fbx(filepath=SRC)
        else:
            bpy.ops.import_scene.gltf(filepath=SRC)
        for o in [o for o in bpy.data.objects if o.type == "MESH"]:
            mw = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = mw
        for o in [o for o in bpy.data.objects if SRC.lower().endswith(".fbx") and o.type == "MESH"
                  and not len(o.data.polygons)]:
            bpy.data.objects.remove(o)              # the FBX's empty meshes
    else:
        bpy.ops.wm.obj_import(filepath=SRC, forward_axis="NEGATIVE_Z", up_axis="Y")


def tire_groups(co):
    """The tires in one tire object's points: a glTF source merges all four into one object (by material), so split
    at the centre line and at gaps over 0.3 along y."""
    for c in (co[co[:, 0] < 0], co[co[:, 0] >= 0]):
        if not len(c):
            continue
        ys = np.sort(c[:, 1])
        gap = np.argmax(np.diff(ys)) if len(ys) > 1 else 0
        if len(ys) > 1 and ys[gap + 1] - ys[gap] > 0.3:
            yield from (c[c[:, 1] <= ys[gap]], c[c[:, 1] > ys[gap]])
        else:
            yield c


def drop_comps(o, name):
    """Delete the components of o whose bbox centre lies in a DROP_COMPS box naming it: a glTF source merges objects
    by material, so its interior and lamp lenses share objects with exterior parts."""
    boxes = [(np.array(lo), np.array(hi)) for objs, lo, hi in DROP_COMPS if name in objs]
    if not boxes:
        return
    me = o.data
    comp = np.empty(len(me.polygons), np.int64)
    me.attributes["comp"].data.foreach_get("value", comp)
    lv = np.empty(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", lv)
    lc = np.repeat(comp, [p.loop_total for p in me.polygons])
    co = pv.mesh_co(o)[lv]
    lo, hi = np.full((comp.max() + 1, 3), np.inf), np.full((comp.max() + 1, 3), -np.inf)
    np.minimum.at(lo, lc, co)
    np.maximum.at(hi, lc, co)
    c = (lo + hi) / 2
    gone = np.zeros(len(c), bool)
    for blo, bhi in boxes:
        gone |= ((c > blo) & (c < bhi)).all(1)
    if gone[comp].any():
        pv.keep_faces(o, ~gone[comp])
        print("DROP_COMPS", name, int(gone[np.unique(comp)].sum()), "components", int(gone[comp].sum()), "faces")


# ---------------------------------------------------------------- source

def share_seams(a, b, tol, thin=None):
    """SEAM_SHARE (Cybercab): each of the two objects' open-edge vertices within tol of the other's open edge goes into
    that edge (split there, the face round it triangulated), so the shared outlines run through the same points: Paint
    and Trim collapsed and thinned their seams each on its own, and the two outlines along the belt band's lower edge
    parted by up to 0.36 mm, a crack; one beside an open vertex instead (not over its edges) moves it there. thin (the
    DECIMATE_THIN pair): then thin_shared, so the points put back do not stay (+10k triangles each side). -> (vertices
    added, moved, welded pairs, thinned)."""
    from mathutils.kdtree import KDTree
    added = nmoved = 0
    for dst, src in ((a, b), (b, a)):
        bm = bmesh.new()
        bm.from_mesh(src.data)
        pts = [v.co.copy() for v in bm.verts if any(e.is_boundary for e in v.link_edges)]
        bm.free()
        bm = bmesh.new()
        bm.from_mesh(dst.data)
        ov = [v for v in bm.verts if any(e.is_boundary for e in v.link_edges)]
        kd = KDTree(len(ov))
        for i, v in enumerate(ov):
            kd.insert(v.co, i)
        kd.balance()
        ins, moved = {}, {}                 # (start, end) open edge -> [(t, point)]; open vertex -> point
        for p in pts:
            near = kd.find_range(p, 0.03)
            if not near or min(d for _, _, d in near) < 1e-6:
                continue
            best = None
            for _, i, _ in near:
                for e in ov[i].link_edges:
                    if not e.is_boundary:
                        continue
                    s, f = e.verts
                    ab = f.co - s.co
                    t = (p - s.co).dot(ab) / ab.length_squared
                    d = (s.co + ab * t - p).length
                    if 0 < t < 1 and d < tol and (best is None or d < best[0]):
                        best = (d, (s, f), t)
            _, i, dq = min(near, key=lambda h: h[2])
            if dq < tol and (best is None or dq < best[0]) and ov[i] not in moved:   # beside a vertex: that one
                moved[ov[i]] = p
            elif best:
                ins.setdefault(best[1], []).append((best[2], p))
        for v, p in moved.items():
            v.co = p
        nmoved += len(moved)
        for (s, f), L in ins.items():
            for t, p in sorted(L, key=lambda x: x[0]):
                e = next(e for e in s.link_edges if e.other_vert(s) is f)
                k = (p - s.co).dot(f.co - s.co) / (f.co - s.co).length_squared
                nv = bmesh.utils.edge_split(e, s, min(max(k, 1e-4), 1 - 1e-4))[1]
                nv.co = p
                s = nv
                added += 1
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3], quad_method="BEAUTY",
                              ngon_method="BEAUTY")
        bm.to_mesh(dst.data)
        bm.free()
        dst.data.update()
    # where the two outlines then take the same points in another order (the prep's seam zigzags 0.3 mm: A-B-C-D in one,
    # A-C-B-D in the other), a short edge both have between two points of unmatched edges is welded to one point in both
    key = lambda v: tuple(np.round(v.co[:], 6))
    bms = []
    for o in (a, b):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bms.append((o, bm, {frozenset(map(key, e.verts)): e for e in bm.edges if e.is_boundary}))
    (_, _, ea), (_, _, eb) = bms[0], bms[1]
    bad = {p for k in ea.keys() ^ eb.keys() for p in k}
    pairs = [tuple(k) for k in ea.keys() & eb.keys() if k <= bad and len(k) == 2
             and np.linalg.norm(np.subtract(*k)) < tol]
    for o, bm, edges in bms:
        vs = {key(v): v for e in edges.values() for v in e.verts}
        # the point kept: the higher (y, z), so mirror pairs weld alike
        bmesh.ops.weld_verts(bm, targetmap={vs[min(k, key=lambda p: (p[1], p[2]))]: vs[max(k, key=lambda p: (p[1], p[2]))]
                                            for k in pairs})
    nthin = thin_shared([bm for _, bm, _ in bms], *thin) if thin else 0
    for o, bm, _ in bms:
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
    return added, nmoved, len(pairs), nthin


def thin_shared(bms, tol, max_len):
    """pzveh.thin_seams on the outline two bmeshes share (an open vertex in both, the same two open neighbours in both):
    a point merges into its nearer neighbour only where it can in both (SEAM_SHARE: the shared points put back are
    thinned again, alike on both sides). -> merged."""
    key = lambda v: tuple(np.round(v.co[:], 6))
    n = 0
    for _ in range(8):                      # rounds of non-touching merges, as thin_seams
        maps = []
        for bm in bms:
            bm.normal_update()
            maps.append({key(v): v for v in bm.verts if any(e.is_boundary for e in v.link_edges)})
        common = maps[0].keys() & maps[1].keys()
        weld, touched = [{}, {}], [set(), set()]
        for k in sorted(common, key=lambda k: (abs(k[0]), k[1], k[2], k[0])):   # mirror pairs
            vs = [m[k] for m in maps]
            ns = [sorted(key(e.other_vert(v)) for e in v.link_edges if e.is_boundary) for v in vs]
            if len(ns[0]) != 2 or ns[0] != ns[1] or not set(ns[0]) <= common:
                continue
            a, b, p = Vector(ns[0][0]), Vector(ns[0][1]), Vector(k)
            ab = b - a
            if ab.length > max_len or ab.length < 1e-9:
                continue
            t = (p - a).dot(ab) / ab.length_squared
            if not 0 < t < 1 or (a + ab * t - p).length > tol:
                continue
            tk = ns[0][0] if (p - a).length <= (p - b).length else ns[0][1]
            rings = [{w for f in v.link_faces for w in f.verts} for v in vs]
            ok = not any(r & tc for r, tc in zip(rings, touched))
            # thin_seams' test: no face round it turned over or left a sliver -- unless it was one (the fans the put
            # back points cut from the face across)
            for i, v in enumerate(vs):
                for f in v.link_faces if ok else ():
                    if maps[i][tk] in f.verts:
                        continue
                    q = [maps[i][tk].co if w is v else w.co for w in f.verts]
                    nn = (q[1] - q[0]).cross(q[2] - q[0])
                    long_ = max((q[j] - q[j - 1]).length for j in range(3))
                    o_ = [w.co for w in f.verts]
                    o_long = max((o_[j] - o_[j - 1]).length for j in range(3))
                    was = (o_[1] - o_[0]).cross(o_[2] - o_[0]).length / o_long < o_long / 12
                    if nn.length < 1e-12 or nn.normalized().dot(f.normal) < 0.7 or \
                            nn.length / long_ < long_ / 12 and not was:
                        ok = False
                        break
            if ok:
                for i, v in enumerate(vs):
                    weld[i][v] = maps[i][tk]
                    touched[i] |= rings[i]
        if not weld[0]:
            break
        for bm, w in zip(bms, weld):
            bmesh.ops.weld_verts(bm, targetmap=w)
        n += len(weld[0])
    return n


def drop_covered(o, over, gap):
    """DROP_COVERED (Model S): delete o's faces lying on a face of the objects `over` (within gap along the normal,
    either side, facing the same way, the face's corners pulled 15 % in and its centre all covered). The source's
    tail lamp housings lie on the paint at the liftgate opening's sides (0.3 mm apart): in game the two fought for
    the depth test, a ragged white ring at the opening's rear corners (TrunkShell 2026-11-01). Pre-centre frame:
    `over` must come before o in load_source's (sorted) order."""
    from mathutils.bvhtree import BVHTree
    off = np.cumsum([0] + [len(m.data.vertices) for m in over])
    fv = [[v + off[k] for v in f.vertices] for k, m in enumerate(over) for f in m.data.polygons]
    co = np.concatenate([pv.mesh_co(m) for m in over])
    on = np.concatenate([np.array([f.normal[:] for f in m.data.polygons]) for m in over])
    bvh = BVHTree.FromPolygons([Vector(c) for c in co], fv)
    me = o.data
    vc = pv.mesh_co(o)
    gone = np.zeros(len(me.polygons), bool)
    for f in me.polygons:
        c, n = np.array(f.center), Vector(f.normal)

        def covered(p):
            for s in (1, -1):
                h, _, j, _ = bvh.ray_cast(Vector(p) + n * s * 1e-6, n * s, gap)
                if h is not None and on[j] @ np.array(n) > 0.8:
                    return True
            return False
        gone[f.index] = all(covered(p) for p in [c + (vc[v] - c) * 0.85 for v in f.vertices] + [c])
    pv.keep_faces(o, ~gone)
    print("DROP_COVERED", o.name, int(gone.sum()), "faces")


def load_source():
    """Source -> one mesh 'car' in the pre-centre frame, free corner normals, face attributes src (object index) and
    comp (welded connected component within the object). Returns the object names (src index -> name)."""
    import_source()
    P = src_frame()
    tires = []
    names, obs = [], []
    for o in sorted((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: o.name):
        me = o.data
        if o.name.startswith(TIRE_OBJ):            # tires: wheel centres and outer faces for the script
            co = np.array([(P @ o.matrix_world @ v.co)[:] for v in me.vertices])
            tires += [(c.min(0), c.max(0)) for c in tire_groups(co)]
        if o.name.startswith(DROP):
            bpy.data.objects.remove(o)
            continue
        unk = C.get("SRC_UNKNOWN")   # (Semi) a material this config does not know is drawn as that one (logged)
        if unk and any(m and m.name not in {PAINT_MAT, *MAT_RGB, *GLASS_MATS} for m in me.materials):
            print("SRC_UNKNOWN", o.name, [m.name for m in me.materials if m], "->", unk)
            for i, m in enumerate(me.materials):
                if m and m.name not in {PAINT_MAT, *MAT_RGB, *GLASS_MATS}:
                    me.materials[i] = bpy.data.materials[unk]
        M = P @ o.matrix_world
        R = M.to_3x3().normalized()
        cn = np.empty(len(me.loops) * 3, np.float32)
        me.corner_normals.foreach_get("vector", cn)
        if C.get("SRC_STRETCH"):        # unequal axes: normals by the inverse transpose (row vectors: n M^-1)
            cn = cn.reshape(-1, 3) @ np.linalg.inv(np.array(M.to_3x3()))
            cn /= np.maximum(np.linalg.norm(cn, axis=1, keepdims=True), 1e-12)
        else:
            cn = cn.reshape(-1, 3) @ np.array(R).T
        me.transform(M)
        o.matrix_world = Matrix()
        if "custom_normal" in me.attributes:
            me.attributes.remove(me.attributes["custom_normal"])
        me.attributes.new("custom_normal", "FLOAT_VECTOR", "CORNER").data.foreach_set("vector", cn.ravel())
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        # coincident copies (the glTF's tail lamp lens layers) weld onto the same vertices; the FBX importer keeps one
        # of two faces on the same vertices (build's read-back)
        bm.verts.index_update()
        seen, twins = set(), []
        for f in bm.faces:
            k = frozenset(v.index for v in f.verts)
            if k in seen:
                twins.append(f)
            seen.add(k)
        if twins:
            bmesh.ops.delete(bm, geom=twins, context="FACES_ONLY")
            print("TWINS", o.name, len(twins), "faces")
        bm.to_mesh(me)
        bm.free()
        for objs, lo, hi, ax, (d0, d1) in C.get("DROP_FACES", ()):   # faces by centre and normal (a car's config)
            if o.name in objs:
                me.update()
                fc, fn = pv.face_centres(o), np.array([p.normal[:] for p in me.polygons])
                d = fn @ np.array(ax, float)
                gone = (fc > lo).all(1) & (fc < hi).all(1) & (d >= d0) & (d <= d1)
                pv.keep_faces(o, ~gone)
                print("DROP_FACES", o.name, int(gone.sum()), "faces")
        drop_mats = [i for i, m in enumerate(me.materials) if m and m.name in C.get("DROP_MATS", ())]
        if drop_mats:            # whole materials (Model X: the source's own door cards and trunk lining)
            mi = np.empty(len(me.polygons), np.int64)
            me.polygons.foreach_get("material_index", mi)
            pv.keep_faces(o, ~np.isin(mi, drop_mats))
            print("DROP_MATS", o.name, int(np.isin(mi, drop_mats).sum()), "faces")
        name = o.name.split("_Mesh")[0] if "_Mesh" in o.name else o.name
        target = next((t for p, t in DECIMATE.items() if o.name.startswith(p)), None)
        if any(name in objs for objs, _, _ in DROP_COMPS):   # drop first, decimate what is left
            _label(o, len(names))
            drop_comps(o, name)
        # DROP_FACES on whole components ((object, tris), lo, hi, axis, (dot min, dot max); Model S: a closed hood's
        # underside, so frunk_tub finds the lid's outline)
        for (on, ts), lo, hi, ax, (d0, d1) in C.get("DROP_FACES_COMPS", ()):
            if on == name:
                _label(o, len(names))
                me.update()
                comp = np.array([d.value for d in me.attributes["comp"].data])
                fc, fn = pv.face_centres(o), np.array([p.normal[:] for p in me.polygons])
                d = fn @ np.array(ax, float)
                gone = np.isin(np.bincount(comp)[comp], ts) & (fc > lo).all(1) & (fc < hi).all(1) & (d >= d0) & (d <= d1)
                pv.keep_faces(o, ~gone)
                print("DROP_FACES_COMPS", name, int(gone.sum()), "faces")
        if target:
            # DECIMATE_KEEP_BOUNDARY (Model S): the X-symmetric collapse moves each mirror edge to the mirrored target
            # without its own flip check (Blender bmesh_decimate_collapse.cc), so on an asymmetric source it can drag
            # an open edge's vertex across a panel and tear the skin; keep_boundary prices those collapses out.
            # DECIMATE_SNAP (Cybercab, grid): vertices the collapse left that far off the surface go back onto it;
            # DECIMATE_HOLD_UNDER (Cybercab): the flat underside's outline held too; DECIMATE_THIN (Cybercab): the held
            # seams' near-straight runs thinned (pzveh.thin_seams); DECIMATE_SMOOTH {object prefix: radius}
            # (Cybercab): the corner normals the fine faces' mean within that radius
            # DECIMATE_CREASE {object prefix: (side table npz, |x| min m)} (Cybercab): the table's knee crease C cut in
            # first, its vertices held and the smoothing kept to each side of it (pzveh.cut_crease)
            cr = next((v for p, v in C.get("DECIMATE_CREASE", {}).items() if o.name.startswith(p)), None)
            if cr:
                side = np.load(os.path.join(HERE, cr[0]))
                cr = (side["crease_y"] * K, side["crease_z"] * K, cr[1] * K)
            pv.decimate(o, target, C.get("DECIMATE_KEEP_BOUNDARY", False), C.get("DECIMATE_SNAP"),
                        C.get("DECIMATE_HOLD_UNDER", False), C.get("DECIMATE_THIN"),
                        next((r for p, r in C.get("DECIMATE_SMOOTH", {}).items() if o.name.startswith(p)), None), cr)
        for under, over, gap in C.get("DROP_COVERED", ()):
            if under == name:
                drop_covered(o, [obs[names.index(n)] for n in over], gap)
        if C.get("POST_FIELD"):    # (Model S) a car's displacement after the decimation: its collapse order stays put
            C["POST_FIELD"](o)
        _label(o, len(names))
        if name in C.get("LENS_FLAT", ()):   # (Cybercab) a lens lit as the upright face it reads as (_upright_normals)
            _upright_normals(me)
        if C.get("NORMALS_UNREVERSE"):   # (Semi) a corner normal against its own face takes the face's: the source's own
            me.update()                  # (the mirror arm's root) and the snap's, taken off a thin part's far side
            a = me.attributes["custom_normal"]
            cn = np.empty(len(me.loops) * 3, np.float32)
            a.data.foreach_get("vector", cn)
            cn = cn.reshape(-1, 3)
            fn = np.empty(len(me.polygons) * 3, np.float32)
            me.polygons.foreach_get("normal", fn)
            lf = np.repeat(np.arange(len(me.polygons)), [p.loop_total for p in me.polygons])
            bad = (cn * fn.reshape(-1, 3)[lf]).sum(1) < 0
            if bad.any():
                cn[bad] = fn.reshape(-1, 3)[lf[bad]]
                a.data.foreach_set("vector", cn.ravel())
                print("NORMALS_UNREVERSE", name, int(bad.sum()), "corners -> their face's normal")
        names.append(name)
        if target:          # the components' triangles now: CUT / GATE_CUT_COMPS / ROOF_PANE / MIRROR_CAP keys
            comp = np.array([d.value for d in me.attributes["comp"].data])
            fc, cnt = pv.face_centres(o), np.bincount(comp)
            big = [(int(cnt[k]), np.round(fc[comp == k].mean(0), 2).tolist()) for k in np.argsort(-cnt)[:12]]
            print("COMPS", name, "(tris, mean face centre)", big)
        obs.append(o)
    for a, b, tol in C.get("SEAM_SHARE", ()):   # (Cybercab) two objects' shared outlines through the same points
        print("SEAM_SHARE", a, b, "(vertices added, moved, welded pairs, thinned)",
              share_seams(obs[names.index(a)], obs[names.index(b)], tol, C.get("DECIMATE_THIN")))
    # wheels: (side, centre y, centre z, outer |x|) per tire, pre-centre frame, and the tire's radius and width (the
    # procedural wheel is built to them: the arches were modelled round these tires)
    if C.get("TIRE", {}).get("centres"):   # tyres merged into a trim object (Model S): axle (y, z) given, no tire object
        tires = [(np.array((s * 0.8 - 0.1, y - 0.3, z - 0.3)), np.array((s * 0.8 + 0.1, y + 0.3, z + 0.3)))
                 for y, z in C["TIRE"]["centres"] for s in (-1, 1)]
    wl = sorted(((-1 if hi[0] + lo[0] < 0 else 1, float((lo[1] + hi[1]) / 2), float((lo[2] + hi[2]) / 2),
                  float(max(-lo[0], hi[0]))) for lo, hi in tires), key=lambda w: (-w[1], w[0]))   # FL, FR, RL, RR
    size = np.array([(hi - lo) for lo, hi in tires])
    tire = (float(size[:, 1:].mean() / 2), float(size[:, 0].mean()))
    print("SOURCE tires: radius %.4f width %.4f centres" % tire, [np.round(w, 3).tolist() for w in wl])
    if C.get("TIRE"):   # the official tyre and track (metres) where the source's differ; the centres stay the source's
        t = C["TIRE"]
        tire = (t["r"] * K, t["w"] * K)
        wl = [(sd, yc, zc, t["track"] * K / 2 + tire[1] / 2 + pv.WHEEL_INSET) for sd, yc, zc, _ in wl]
        print("TIRE official: radius %.4f width %.4f outer |x| %.4f" % (*tire, wl[0][3]))
    rear = None
    if C.get("TIRE_AXLES"):   # official (radius, width) per axle, metres (models.md): each wheel centre its axle's
        # tyre bottom + r (standing where the source's tyre stood), the outer face kept (the width inward); the rear a
        # wheel model of its own when it differs, on the front's rim
        fr = np.array([lo[1] + hi[1] > 0 for lo, hi in tires])
        meas = {f: tire[0] if C.get("TIRE") else float(size[fr == f, 1:].mean() / 2) for f in (True, False)}
        tire, rear = (tuple(float(v) * K for v in C["TIRE_AXLES"][a]) for a in ("front", "rear"))
        wl = [(sd, yc, zc - meas[yc > 0] + (tire if yc > 0 else rear)[0], xo) for sd, yc, zc, xo in wl]
        if (C.get("TIRE") or {}).get("centre_track"):   # TIRE track at each axle's wheel centre (Model S manual), not its outer face
            wl = [(sd, yc, zc, (C["TIRE"]["track"] * K + (tire if yc > 0 else rear)[1]) / 2 + pv.WHEEL_INSET)
                  for sd, yc, zc, _ in wl]
        print("TIRE_AXLES: measured radius front %.4f rear %.4f -> front %.4f / %.4f, rear %.4f / %.4f, centres"
              % (meas[True], meas[False], *tire, *rear), [np.round(w, 4).tolist() for w in wl])
        rear = None if rear == tire else rear
    badges(obs, names)
    if CALIPER:
        calipers(obs, names, wl, tire, rear)
    if ARCH_LINER:
        arch_liners(obs, names, wl, tire, rear)
    for name, poly, want, mat in PLATES:   # flat backing polygons where a dropped part left a see-through gap
        _add(obs, names, name, poly, [tuple(range(len(poly)))], Vector(want), mat)
    pv.select_only(*obs)
    bpy.ops.object.join()
    car = bpy.context.view_layer.objects.active
    car.name = pv.NAME
    return car, names, wl, tire, rear


def stage_inspect():
    """Every source object as the build sees it, to fill a car's config: name (the short name CUT / DOOR_OBJS /
    GATE_OBJS use; DROP / DECIMATE / TIRE_OBJ match name prefixes), faces, triangles, materials, bbox in the
    pre-centre grid frame (with this config's SRC_C, SRC_SCALE, SRC_FLIP). Also the source's bbox centre in source
    units (SRC_C). Table on stdout, TMP/inspect.json with each object's welded components of 20+ triangles (tris =
    the CUT / GATE_COMPS key, bbox; a glTF source merges objects by material, so its parts are components). Size it
    first: size_m is in source units, SRC_SCALE = official length / size along the length."""
    import_source()
    P = np.array(src_frame())
    rows, raw = [], []
    for o in sorted((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: o.name):
        me = o.data
        co = np.empty(len(me.vertices) * 3)
        me.vertices.foreach_get("co", co)
        M = np.array(o.matrix_world)
        w = co.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]           # as imported, metres
        g = w @ P[:3, :3].T + P[:3, 3]
        raw.append((w.min(0), w.max(0)))
        mi = np.empty(len(me.polygons), np.int64)
        me.polygons.foreach_get("material_index", mi)
        mats = sorted({(me.materials[i].name if i < len(me.materials) and me.materials[i] else "-") for i in np.unique(mi)})
        ob = o.copy()
        ob.data = me.copy()
        ob.data.transform(src_frame() @ o.matrix_world)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        bm.to_mesh(ob.data)
        bm.free()
        _label(ob, 0)
        comp = np.array([d.value for d in ob.data.attributes["comp"].data])
        cc = pv.mesh_co(ob)
        fv = [p.vertices[:] for p in ob.data.polygons]
        comps = []
        for k in np.unique(comp):
            f = np.flatnonzero(comp == k)
            if len(f) >= 20:
                v = cc[np.unique(np.concatenate([fv[i] for i in f]))]
                comps.append(dict(tris=len(f), min=np.round(v.min(0), 3).tolist(), max=np.round(v.max(0), 3).tolist()))
        rows.append(dict(name=o.name.split("_Mesh")[0], faces=len(me.polygons), tris=sum(p.loop_total - 2 for p in me.polygons),
                         materials=mats, min=np.round(g.min(0), 4).tolist(), max=np.round(g.max(0), 4).tolist(),
                         comps=sorted(comps, key=lambda r: -r["tris"])))
    lo, hi = np.min([r[0] for r in raw], 0), np.max([r[1] for r in raw], 0)
    src_c = np.round((lo[:2] + hi[:2]) / 2, 4).tolist()
    print(f"{'object':<34}{'faces':>8}{'tris':>8}  {'min x y z':<26}{'max x y z':<26}materials")
    for r in rows:
        print(f"{r['name']:<34}{r['faces']:>8}{r['tris']:>8}  {' '.join('%.3f' % v for v in r['min']):<26}"
              f"{' '.join('%.3f' % v for v in r['max']):<26}{', '.join(r['materials'])}")
    total = dict(objects=len(rows), faces=sum(r["faces"] for r in rows), tris=sum(r["tris"] for r in rows),
                 size_m=np.round(hi - lo, 4).tolist(), src_c=src_c)
    print("INSPECT", SRC, json.dumps(total), "(SRC_C in config:", list(SRC_C), ")")
    os.makedirs(TMP, exist_ok=True)
    json.dump(dict(src=SRC, total=total, objects=rows), open(os.path.join(TMP, "inspect.json"), "w"), indent=1)


def _label(o, src):
    """Triangulate o and tag its faces: src (object index) and comp (connected component within the object)."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    si, ci = bm.faces.layers.int.new("src"), bm.faces.layers.int.new("comp")
    bm.faces.ensure_lookup_table()
    seen, k = np.full(len(bm.faces), -1), 0
    for f in bm.faces:
        if seen[f.index] >= 0:
            continue
        st = [f]
        seen[f.index] = k
        while st:
            g = st.pop()
            for e in g.edges:
                for h in e.link_faces:
                    if seen[h.index] < 0:
                        seen[h.index] = k
                        st.append(h)
        k += 1
    for f in bm.faces:
        f[si], f[ci] = src, int(seen[f.index])
    bm.to_mesh(o.data)
    bm.free()


def _flat_normals(me):
    """custom_normal = face normal on every corner (the badges are flat)."""
    me.update()
    lt = [p.loop_total for p in me.polygons]
    fn = np.array([p.normal[:] for p in me.polygons], np.float32)
    if "custom_normal" in me.attributes:
        me.attributes.remove(me.attributes["custom_normal"])
    me.attributes.new("custom_normal", "FLOAT_VECTOR", "CORNER").data.foreach_set("vector", np.repeat(fn, lt, 0).ravel())


def _upright_normals(me):
    """custom_normal = the face normal's horizontal part on every corner (LENS_FLAT: the tail lamp's grey runs, their
    lower half slanted 50-80 deg down, read dark under the top light; nearly level faces keep their own)."""
    me.update()
    lt = [p.loop_total for p in me.polygons]
    fn = np.array([p.normal[:] for p in me.polygons], np.float32)
    h = fn * np.array([1, 1, 0], np.float32)
    hl = np.linalg.norm(h, axis=1, keepdims=True)
    fn = np.where(hl > 0.2, h / np.maximum(hl, 1e-6), fn)
    if "custom_normal" in me.attributes:
        me.attributes.remove(me.attributes["custom_normal"])
    me.attributes.new("custom_normal", "FLOAT_VECTOR", "CORNER").data.foreach_set("vector", np.repeat(fn, lt, 0).ravel())


def _material(me, name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    me.materials.clear()
    me.materials.append(m)
    me.polygons.foreach_set("material_index", np.zeros(len(me.polygons), np.int64))


def t_logo():
    """The Tesla T as one outline (u right, v up; 1 wide, crossbar top at v 0.42, stem tip at -0.52): a crossbar arched
    up, its ends hooked down, a tapered stem."""
    top = [(u, 0.36 + 0.06 * (1 - (2 * u) ** 2)) for u in np.linspace(-0.5, 0.5, 9)]
    under = lambda a, b: [(u, 0.27 + 0.03 * (0.46 - abs(u)) / 0.37) for u in np.linspace(a, b, 5)]  # noqa: E731
    return [top + [(0.5, 0.30)] + under(0.46, 0.09) + [(0.05, -0.52), (-0.05, -0.52)] + under(-0.09, -0.46)
            + [(-0.5, 0.30)]]


def _ring(cx, cy, r, a0, a1, n):
    return [(cx + r * math.cos(a), cy + r * math.sin(a)) for a in np.linspace(a0, a1, n)]


# stroke fonts, cap height 1: char -> (advance, polylines). SANS: a thin geometric sans for MODEL Y. WORDMARK: Tesla's
# rear lettering, wide and squared (E three bars, S three bars joined left-top and right-bottom, A a squared arch)
SANS = {"M": (1.0, [[(0, 0), (0, 1), (0.5, 0.3), (1, 1), (1, 0)]]),
        "O": (1.0, [_ring(0.5, 0.5, 0.5, 0, 2 * math.pi, 21)]),
        "D": (0.9, [[(0, 0), (0, 1), (0.4, 1)] + _ring(0.4, 0.5, 0.5, math.pi / 2, -math.pi / 2, 9) + [(0, 0)]]),
        "E": (0.75, [[(0.75, 1), (0, 1), (0, 0), (0.75, 0)], [(0, 0.5), (0.65, 0.5)]]),
        "L": (0.7, [[(0, 1), (0, 0), (0.7, 0)]]),
        "Y": (0.9, [[(0, 1), (0.45, 0.5), (0.9, 1)], [(0.45, 0.5), (0.45, 0)]]),
        " ": (0.5, []),
        "/": (0.36, [[(0, 0), (0.36, 1)]])}     # Model Y L: MODEL Y and three slanted bars
WORDMARK = {"T": (1.3, [[(0, 1), (1.3, 1)], [(0.65, 1), (0.65, 0)]]),
            "E": (1.3, [[(0, 1), (1.3, 1)], [(0, 0.5), (1.3, 0.5)], [(0, 0), (1.3, 0)]]),
            "S": (1.3, [[(1.3, 1), (0, 1), (0, 0.5), (1.3, 0.5), (1.3, 0), (0, 0)]]),
            "L": (1.3, [[(0, 1), (0, 0), (1.3, 0)]]),
            "A": (1.3, [[(0, 0), (0, 1), (1.3, 1), (1.3, 0)], [(0, 0.5), (1.3, 0.5)]])}


def stroke_text(text, font, w, gap=0.28, pitch=None):
    """Strokes as square-capped quads, one list per letter (u right, v up, baseline 0); -> (letters, width)."""
    letters, x = [], 0.0
    for ch in text:
        adv, lines = font[ch]
        quads = []
        for line in lines:
            for a, b in zip(line, line[1:]):
                a, b = np.array(a) + (x, 0), np.array(b) + (x, 0)
                if np.allclose(a, b):
                    continue
                d = (b - a) / np.linalg.norm(b - a) * w / 2
                nrm = np.array((-d[1], d[0]))
                a, b = a - d, b + d
                quads.append([tuple(a - nrm), tuple(b - nrm), tuple(b + nrm), tuple(a + nrm)])
        letters.append(quads)
        x += pitch or adv + gap
    return letters, x - (pitch or gap) + (adv if pitch else 0)


def _add(obs, names, name, pts, faces, want, mat):
    """New source-like object from verts and faces, each face wound to face `want` (one vector or one per face), flat
    normals, src / comp tagged (_label)."""
    me = bpy.data.meshes.new(name)
    me.from_pydata(pts, [], faces)
    me.update()
    for k, f in enumerate(me.polygons):
        if f.normal.dot(want[k] if isinstance(want, list) else want) < 0:
            f.flip()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    _material(me, mat)
    _flat_normals(me)
    _label(ob, len(names))
    names.append(name)
    obs.append(ob)
    print("ADDED", name, len(me.polygons), "faces")


def calipers(obs, names, wl, tire, rear=None):
    """Red brake calipers (Performance), one per wheel, in the body: they stay put while the wheel spins and steers.
    An annular sector between the wheel's middle disc and its spokes (CALIPER), centred `angle` behind the top. The
    wheel model turns about the vertical through its centre, up to 0.9 rad standing still (VehicleScript.java:1678-1686,
    BaseVehicle.java:4480-4490): a front caliper must stay behind the spokes' front faces and inside the barrel at every
    angle, checked here (it may cut into the solid spokes and the disc: hidden there). rear: the rear axle's (radius,
    width) when it differs (TIRE_AXLES)."""
    r, width = tire
    rr, hw = pv.WHEEL_RIM * r, width / 2
    rb = rr - 0.004
    pts, faces, want = [], [], []
    for side, yc, zc, xo in wl:
        front = yc > 0
        ang, span = CALIPER["front" if front else "rear"]
        (r1, r2), (x1, x2) = CALIPER["r"], CALIPER["x"]
        cx = side * (xo - (width if front or not rear else rear[1]) / 2 - pv.WHEEL_INSET)
        psi = np.radians(np.linspace(ang - span, ang + span, 4))
        k = len(pts)
        for p in psi:
            for rad in (r1, r2):
                for xa in (x1, x2):
                    pts.append((cx + side * xa, yc - rad * math.sin(p), zc + rad * math.cos(p)))
        v = lambda i, j, q: k + 4 * i + 2 * j + q    # psi step, radius (0 in, 1 out), x (0 in, 1 out)  # noqa: E731
        radial = lambda p: Vector((0, -math.sin(p), math.cos(p)))                                  # noqa: E731
        for i in range(3):
            pm = (psi[i] + psi[i + 1]) / 2
            faces += [(v(i, 0, 1), v(i, 1, 1), v(i + 1, 1, 1), v(i + 1, 0, 1)),     # outboard face
                      (v(i, 1, 0), v(i, 1, 1), v(i + 1, 1, 1), v(i + 1, 1, 0)),     # outer rim
                      (v(i, 0, 0), v(i, 0, 1), v(i + 1, 0, 1), v(i + 1, 0, 0))]     # inner rim
            want += [Vector((side, 0, 0)), radial(pm), -radial(pm)]
        for i, sgn in ((0, -1), (3, 1)):                 # ends
            faces.append((v(i, 0, 0), v(i, 1, 0), v(i, 1, 1), v(i, 0, 1)))
            want.append(sgn * Vector((0, -math.cos(psi[i]), -math.sin(psi[i]))))
        if front:                                        # clearance to the spokes at full lock, both ways
            c = np.array(pts[k:]) - (cx, yc, zc)
            c[:, 0] *= side                              # outboard positive
            worst = 1.0
            for th in np.linspace(-0.9, 0.9, 37):
                xw = c[:, 0] * math.cos(th) + c[:, 1] * math.sin(th)
                yw = -c[:, 0] * math.sin(th) + c[:, 1] * math.cos(th)
                rad = np.hypot(yw, c[:, 2])
                worst = min(worst, float((pv.spoke_x(rad, rr, hw) - 0.004 - xw).min()), float((rb - rad).min()))
            print("CALIPER front clearance at full lock %.4f grid" % worst)
            if worst < 0.003:
                raise SystemExit(f"front caliper hits the spokes or the barrel when steering: clearance {worst:.4f}")
    # the body's bbox sets the model centre and the script's extents and wheel offsets: the calipers stay inside it
    floor = min(min(v.co.z for v in o.data.vertices) for o in obs)
    if min(p[2] for p in pts) < floor:
        raise SystemExit(f"calipers reach below the body ({min(p[2] for p in pts):.4f} < {floor:.4f}): smaller CALIPER r")
    _add(obs, names, "Caliper", pts, faces, want, "caliper_red")


def arch_liners(obs, names, wl, tire, rear=None):
    """Black wheel-arch liners (ARCH_LINER, for a source without them): per wheel an arc `gap` outside the tire from
    `arc` deg (0 = ahead of the axle, 90 = over it) round to behind it, across from the tire's outer face to `inner`
    inboard of its inner face, and a wall closing the arc inboard; all of it faces the wheel. Without them the cabin
    shell's rays left through the arches onto the wheel parts (black wedges over the wheels) and the arches showed
    the ground. rear: the rear axle's (radius, width) when it differs (TIRE_AXLES)."""
    g = ARCH_LINER
    th = np.radians(np.linspace(*g["arc"], g["n"]))
    pts, faces, want = [], [], []
    for side, yc, zc, xo in wl:
        r, width = rear if rear and yc < 0 else tire
        R = r + g["gap"]
        if "x" in g:                                 # the liner's outer |x| (inside the cladding)
            xo = g["x"] + pv.WHEEL_INSET
        xa, xb = side * (xo - pv.WHEEL_INSET), side * (xo - pv.WHEEL_INSET - width - g["inner"])   # outer, inner
        k = len(pts)
        pts += [(x, yc + R * math.cos(t), zc + R * math.sin(t)) for t in th for x in (xa, xb)]
        pts.append((xb, yc, zc))                     # the wall's centre (the axle)
        for i in range(len(th) - 1):
            a, b, tm = k + 2 * i, k + 2 * i + 2, (th[i] + th[i + 1]) / 2
            faces += [(a, b, b + 1, a + 1), (a + 1, b + 1, len(pts) - 1)]
            want += [Vector((0, -math.cos(tm), -math.sin(tm))), Vector((side, 0, 0))]
    _add(obs, names, "ArchLiner", pts, faces, want, "arch_liner")


def badges(obs, names):
    """T on the frunk lid, the blade lens with TESLA on it, MODEL Y on the tailgate (see BADGE_OFF): new objects, src
    and comp tagged like the source's."""
    from mathutils.bvhtree import BVHTree
    from mathutils.geometry import tessellate_polygon

    def tree():
        verts, polys = [], []
        for o in obs:
            k = len(verts)
            verts += [v.co.copy() for v in o.data.vertices]
            polys += [[k + i for i in p.vertices] for p in o.data.polygons]
        return BVHTree.FromPolygons(verts, polys)

    def flat(name, groups, frame, mat, ray=None, planar=False):
        """Polygons (u, v) in frame (origin, u, v, badge normal) laid on what a ray (default -normal) meets, BADGE_OFF
        out: vertex by vertex, or with planar each group flat, on its mean hit normal through its outermost hit (a
        stroke laid by its ends would sink into a curve or crease mid-stroke)."""
        p0, eu, ev, n = (Vector(a).normalized() if i else Vector(a) for i, a in enumerate(frame))
        r = Vector(ray) if ray else -n
        pts, tris = [], []
        for group in filter(None, groups):         # (a space is an empty group)
            qs = [p0 + float(u) * eu + float(v) * ev for poly in group for u, v in poly]
            hits = []
            for q in qs:
                hit, hn, _, _ = bvh.ray_cast(q - 0.3 * r, r)
                if hit is None:
                    raise SystemExit(f"badge {name}: no surface under {np.round(q[:], 3).tolist()}")
                hits.append((hit, hn if hn.dot(n) > 0 else -hn))
            if planar:
                nl = sum((hn for _, hn in hits), Vector()).normalized()
                d = max(hit.dot(nl) for hit, _ in hits) + BADGE_OFF
                lay = [q + (d - q.dot(nl)) / r.dot(nl) * r for q in qs]   # along the ray: the outline stays put
            else:
                lay = [hit + BADGE_OFF * hn for hit, hn in hits]
            k = len(pts)
            pts += lay
            for poly in group:
                tris += [[k + i for i in t] for t in tessellate_polygon([[Vector((u, v, 0)) for u, v in poly]])]
                k += len(poly)
        _add(obs, names, name, pts, tris, n, mat)

    bvh = tree()
    # T: read from ahead of the car (u = -x), its top up the surface. Model Y: on the lid's slope, rays straight down
    # (along the lid normal, the stem tip's ray would pass the lid's front edge onto the light bar), so the outline is
    # stretched by 1 / normal z; ray None: along -normal
    if T_BADGE:
        y, tw, th, z0, nrm, ray = T_BADGE
        n = Vector(nrm).normalized()
        flat("Badge_T", [[[(u * tw, (v + 0.05) * th / (nrm[2] if ray else 1)) for u, v in t_logo()[0]]]],
             ((0, y, z0), (-1, 0, 0), (0, -n.z, n.y), n), "badge_chrome", ray=ray)
    # the blade lens (BLADE, Model Y): the source's blade faces back on a 1.5 cm strip (z 0.922-0.937; the underside
    # and a sloped housing below it), the real blade is ~4.5 cm with the letters inside. A plate over the strip across
    # the tailgate, upright, following the bar's curve in plan; it is the blade (smoked, glows as a tail light)
    ray_y, face_y = BADGE_Y                # rear badges: ray start y (behind the car), letter frame y
    if TESLA:
        zc, ch, pitch, lh = TESLA
        if BLADE:
            xs = np.linspace(-LENS_X, LENS_X, LAMPS.get("blade_n", 21))   # blade_n: stations (Model Y: a closer
            #                                    step past the source's strip ends, its lamp housing's lip in between)
            hh = np.full(len(xs), lh / 2)
            if LAMPS.get("blade_round"):       # (Model Y L) round ends, radius r: closer stations over the last r,
                r = LAMPS["blade_round"]       # the plate's half height on a circle there (to 80 deg: no zero face)
                e = LENS_X - r + r * np.sin(np.linspace(0, 1.4, 6))
                xs = np.unique(np.concatenate([xs[np.abs(xs) < LENS_X - r], -e, e]))
                hh = lh / 2 * np.sqrt(1 - np.clip((np.abs(xs) - LENS_X + r) / r, 0, 1) ** 2)
            # LAMPS blade_flush (Model Y L): at the rearmost of the plate's top, middle and bottom rays, so a bar
            # recessed under the housing's shelf stands flush with it (the game's 30 deg camera looked over it);
            # blade_rays: more rays between (Model Y: its lamp housing's lip came through the bar's lower half)
            dz = np.linspace(-lh / 2, lh / 2, LAMPS.get("blade_rays", 3)) if LAMPS.get("blade_flush") else (0,)
            ys = [min(bvh.ray_cast(Vector((x, ray_y, zc + d)), Vector((0, 1, 0)))[0].y for d in dz) - BADGE_OFF / 2
                  for x in xs]
            q = [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) for i in range(len(xs) - 1)]
            if LAMPS.get("blade_swatch"):      # triangles: unwrap() puts a swatch's three corners per face
                q = [t for a, b, c, d in q for t in ((a, b, c), (a, c, d))]
            _add(obs, names, "Badge_BLADE",
                 [Vector((x, y, zc + s * h)) for x, y, h in zip(xs, ys, hh) for s in (-1, 1)], q, Vector((0, -1, 0)),
                 "badge_black")
            bvh = tree()
        # rear lettering, read from behind (u = +x)
        letters, wid = stroke_text("TESLA", WORDMARK, 0.22, pitch=pitch / ch)
        flat("Badge_TESLA", [[[(u * ch, v * ch) for u, v in q] for q in g] for g in letters],
             ((-wid * ch / 2, face_y, zc - ch / 2), (1, 0, 0), (0, 0, 1), (0, -1, 0)), C.get("TESLA_MAT", "badge_black"),
             planar=True)
    if MODELY:                             # (text, left x, baseline z, cap height)
        text, x0, z0, ch = MODELY
        font = {**SANS, **C.get("MODELY_GLYPHS", {})}   # a car's own glyphs over SANS
        letters, _ = stroke_text(text, font, 0.16)
        groups = [[[(u * ch, v * ch) for u, v in q] for q in g] for g in letters]
        # MODELY_LINES (Model Y L's 特斯拉 above): more lines, same object and ink: (text, left x, baseline z, cap
        # height, stroke width)
        for t, x, z, h, w in C.get("MODELY_LINES", ()):
            groups += [[[(x - x0 + u * h, z - z0 + v * h) for u, v in q] for q in g]
                       for g in stroke_text(t, font, w)[0]]
        flat("Badge_MODELY", groups,
             ((x0, face_y, z0), (1, 0, 0), (0, 0, 1), (0, -1, 0)), C.get("MODELY_MAT", "badge_chrome"), planar=True)
    if PERF_BADGE:                         # the Performance badge plate (centre x, z, width, height)
        x, z, w, h = PERF_BADGE
        flat("Badge_PERF", [[[(0, 0), (w, 0), (w, h), (0, h)]]],
             ((x - w / 2, face_y, z - h / 2), (1, 0, 0), (0, 0, 1), (0, -1, 0)), "badge_perf", planar=True)
    if C.get("CERBERUS"):                  # Cyberbeast's laser-etched Cerberus: bitmap rows (top first), runs as quads
        cb = C["CERBERUS"]
        rows = cb["bitmap"]
        px = cb["w"] / len(rows[0])
        quads = [[(i * px, (len(rows) - 1 - r) * px), ((j + 1) * px, (len(rows) - 1 - r) * px),
                  ((j + 1) * px, (len(rows) - r) * px), (i * px, (len(rows) - r) * px)]
                 for r, row in enumerate(rows) for i, j in _runs(row)]
        flat("Badge_CERB", [quads], ((cb["x"] - cb["w"] / 2, face_y, cb["z"] - len(rows) * px / 2), (1, 0, 0),
                                     (0, 0, 1), (0, -1, 0)), "badge_etch", planar=True)
    if C.get("HEADBAR"):                   # (z, height, half width): the front light bar (Cybertruck). The source's bar
        zc, lh, hx = C["HEADBAR"]          # is a strip under the hood's edge, lit only at its two ends from the game's
        xs = np.linspace(-hx, hx, 21)      # camera (tesla-ctbody-1030c night-S): an upright plate across the nose
        ys = [bvh.ray_cast(Vector((x, 4.0, zc)), Vector((0, -1, 0)))[0].y + BADGE_OFF / 2 for x in xs]
        _add(obs, names, "Badge_HEADBAR", [Vector((x, y, zc + s * lh / 2)) for x, y in zip(xs, ys) for s in (-1, 1)],
             [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) for i in range(len(xs) - 1)], Vector((0, 1, 0)),
             LAMPS["head"][0])
    if C.get("CAMERA"):                    # the front bumper camera (Model X 2025+): a grey ring round the dark lens
        cm = C["CAMERA"]                   # (the grille behind shows through), read from ahead (u = -x)
        a = np.linspace(0, 2 * math.pi, 17)
        ring = lambda r: [(r * math.cos(t), r * math.sin(t)) for t in a]   # noqa: E731
        ro, ri = ring(cm["r"]), ring(cm["r"] - cm["w"])
        flat("Badge_CAM", [[[ro[i], ro[i + 1], ri[i + 1], ri[i]] for i in range(16)]],
             ((0, cm["y"], cm["z"]), (-1, 0, 0), (0, 0, 1), (0, 1, 0)), "badge_cam", planar=True)
    if C.get("WORDMARK"):                  # (Cybercab) the Cybercab wordmark on each front door and the trunk lid:
        wm = C["WORDMARK"]                 # our strokes of the official artwork, laid point by point on the panel
        with open(os.path.join(HERE, wm["file"]), encoding="utf-8") as f:
            strokes = json.load(f)["strokes"]
        for part, o, eu, ev, n, width in wm.get("places", ()):
            flat("Badge_WORD_" + part, [stroke_quads(strokes, width, wm["seg"], wm.get("min_w", {}).get(part, 0))],
                 (o, eu, ev, n), "badge_black")
        for part, (o, a, b) in wm.get("affine", {}).items():   # laid as an official picture shows it: (u 0 v 0) point,
            a, b = np.array(a, float), np.array(b, float)       # grid per unit u, per unit v (any length, any angle)
            n = np.cross(a, b) / np.linalg.norm(np.cross(a, b))
            e1 = a / np.linalg.norm(a)
            e2 = np.cross(n, e1)
            m = np.array([[a @ e1, b @ e1], [a @ e2, b @ e2]])
            quads = [[tuple(m @ np.array(q)) for q in quad] for quad in
                     stroke_quads(strokes, 1.0, wm["seg"] / max(np.linalg.norm(a), np.linalg.norm(b)),
                                  wm.get("min_w", {}).get(part, 0), m)]
            flat("Badge_WORD_" + part, [quads], (o, tuple(e1), tuple(e2), tuple(n)), "badge_black")


def stroke_quads(strokes, s, seg, wmin=0.0, m=None):
    """Quads (u, v) of polylines with a width at each point ([{pts, w}], a unit wide) at s grid per unit: each segment
    a quad from its start's width to its end's, run on half a width past both ends (as stroke_text), cut into pieces at
    most seg long, so laid point by point (badges flat) they follow the panel's curve. wmin: no quad narrower than that
    (grid) across its segment, once mapped by m (2 x 2, the affine the caller lays them with; None: as they are)."""
    quads = []
    for st in strokes:
        p, w = np.array(st["pts"]) * s, np.array(st["w"]) * s
        for a, b, wa, wb in zip(p, p[1:], w, w[1:]):
            if np.allclose(a, b):
                continue
            d = (b - a) / np.linalg.norm(b - a)
            a, b = a - d * wa / 2, b + d * wb / 2
            t = np.linspace(0, 1, max(1, math.ceil(np.linalg.norm(b - a) / seg)) + 1)
            c, hw = a + t[:, None] * (b - a), (wa + t * (wb - wa)) / 2
            if wmin:        # m widens a stroke across d by |det m| / |m d|
                hw = np.maximum(hw, wmin / 2 / (abs(np.linalg.det(m)) / np.linalg.norm(m @ d) if m is not None else 1))
            nrm = np.array((-d[1], d[0]))
            quads += [[tuple(c[i] - hw[i] * nrm), tuple(c[i + 1] - hw[i + 1] * nrm), tuple(c[i + 1] + hw[i + 1] * nrm),
                       tuple(c[i] + hw[i] * nrm)] for i in range(len(t) - 1)]
    return quads


def _runs(row):
    """(first, last) column of each run of '#' in a bitmap row."""
    out, i = [], 0
    while i < len(row):
        if row[i] == "#":
            j = i
            while j + 1 < len(row) and row[j + 1] == "#":
                j += 1
            out.append((i, j))
            i = j
        i += 1
    return out


def edit(car, names):
    """Cut in bmesh: bisect the straddling components along LINES, the rear lamps at the gate edge."""
    bm = bmesh.new()
    bm.from_mesh(car.data)
    si, ci = bm.faces.layers.int["src"], bm.faces.layers.int["comp"]
    bm.faces.ensure_lookup_table()
    groups = {}
    for f in bm.faces:
        groups.setdefault((f[si], f[ci]), []).append(f)
    # (object, triangles) keys follow the decimation: a key that no longer matches would silently skip its cuts
    missing = set(CUT) - {(names[s], len(fs)) for (s, _), fs in groups.items()}
    if missing:
        raise SystemExit(f"CUT keys match no component (sizes: the build's COMPS lines): {sorted(missing)}")
    for (s, c), fs in groups.items():
        key = (names[s], len(fs))
        cuts = CUT.get(key, ())
        if names[s].startswith(CUT_X):     # (a CUT key of such an object adds its own: Model 3's diffuser)
            cuts = ("X+", "X-", *cuts)
        for cname in cuts:
            ymax = None                    # PLANES and X+- (CUT_X_Y): only the faces centred behind this y
            if cname in ("X+", "X-"):
                co, no, ymax = (GATE_X if cname == "X+" else -GATE_X, 0, 0), (1, 0, 0), CUT_X_Y
            elif cname in PLANES:
                co, no, ymax = PLANES[cname]
            else:
                co, no = plane(cname)
            fs = [f for f in bm.faces if f.is_valid and f[si] == s and f[ci] == c
                  and (ymax is None or f.calc_center_median().y < ymax)]
            geom = list({*fs, *[e for f in fs for e in f.edges], *[v for f in fs for v in f.verts]})
            bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-6, plane_co=co, plane_no=no)
    # CARBON zones with `edge`: cut the paint along the band's inner border, so the band runs along it instead of
    # along big triangles (their sawtooth showed on the trunk lid)
    pm = [m.name for m in car.data.materials].index(PAINT_MAT)
    for i, zn in enumerate(CARBON["zones"] if CARBON else ()):
        if "edge" not in zn:
            continue
        k, depth = zn["edge"]
        lo, hi = np.array(zn["lo"]), np.array(zn["hi"])
        fs = {f for f in bm.faces if f.material_index == pm and (lo < np.array(f.calc_center_median())).all()
              and (np.array(f.calc_center_median()) < hi).all()}
        bx, by = CARBON_EDGE[i] = lower_hull(np.array([(v.co.x, v.co[k]) for f in fs for v in f.verts]), depth)
        for x0, x1, y0, y1 in zip(bx[:-1], bx[1:], by[:-1], by[1:]):
            co, no = np.zeros(3), np.zeros(3)
            co[0], co[k], no[0], no[k] = x0, y0, y0 - y1, x1 - x0
            cut = [f for f in fs if f.is_valid and min(v.co.x for v in f.verts) < x1
                   and max(v.co.x for v in f.verts) > x0]
            geom = list({*cut, *[e for f in cut for e in f.edges], *[v for f in cut for v in f.verts]})
            res = bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-6, plane_co=co, plane_no=no)
            fs |= {g for g in res["geom"] if isinstance(g, bmesh.types.BMFace)}
    # CARBON zones with `cut` (Model S's Plaid bumpers): bisect the paint centred in the zone's box along each `below`
    # plane, so the black's border runs along the planes instead of the big triangles' sawtooth; LAMPS areas' zones
    # with `cut` the same on the lamp housing material
    zcuts = [(zn, pm) for zn in (CARBON["zones"] if CARBON else ()) if zn.get("cut")]
    if LAMPS.get("areas"):
        lm = [m.name for m in car.data.materials].index(LAMPS["head"][0])
        zcuts += [(zn, lm) for zn, _, _ in LAMPS["areas"] if zn.get("cut")]
    if LAMPS.get("brake_box", {}).get("cut"):   # (Cybercab) the brake lamps' run of a shared material, cut out
        zcuts.append((LAMPS["brake_box"], [m.name for m in car.data.materials].index(LAMPS["brake_box"]["mat"])))
    for zn, mi in zcuts:
        lo, hi = np.array(zn["lo"]), np.array(zn["hi"])
        for p, nrm in zn["below"]:
            fs = [f for f in bm.faces if f.is_valid and f.material_index == mi
                  and (lo < np.array(f.calc_center_median())).all() and (np.array(f.calc_center_median()) < hi).all()]
            # (ordered: a set's order follows memory addresses, and the bisect's new vertex order followed it)
            geom = list(dict.fromkeys([*fs, *[e for f in fs for e in f.edges], *[v for f in fs for v in f.verts]]))
            bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-6, plane_co=p, plane_no=nrm)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    sizes = {k: len(v) for k, v in groups.items()}
    bm.to_mesh(car.data)
    bm.free()
    bad = lost_normals(car.data)
    print("EDIT corners with lost normals", bad)
    return sizes


def lost_normals(me):
    """Custom normals of split corners: zero after the bisect interpolation fails -> face normal. -> how many."""
    cn = np.empty(len(me.loops) * 3, np.float32)
    me.attributes["custom_normal"].data.foreach_get("vector", cn)
    cn = cn.reshape(-1, 3)
    bad = np.linalg.norm(cn, axis=1) < 0.5
    if bad.any():
        fn = np.empty(len(me.polygons) * 3)
        me.polygons.foreach_get("normal", fn)
        lt = np.array([p.loop_total for p in me.polygons])
        cn[bad] = np.repeat(fn.reshape(-1, 3), lt, 0)[bad]
        me.attributes["custom_normal"].data.foreach_set("vector", cn.ravel())
    return int(bad.sum())


def head_cut(car):
    """LAMPS head_cut (Model Y L) {mats, lo, hi, x, y}: bisect those materials' faces centred in the box (|x|, y, z
    centred as head_boxes) at |x| = each x and at y = each y, so a head_boxes box ends on the cuts, not on the headlamp
    pocket's triangles that run out to its rim and its back wall. After unwrap: the pieces keep their triangle's UV0 /
    UV1 (interpolated), so the packing, the skins and the paint stay as without the cut (cut in edit(),
    smart_project packed every island anew)."""
    hc = LAMPS["head_cut"]
    bm = bmesh.new()
    bm.from_mesh(car.data)
    vco = np.array([v.co for v in bm.verts])
    off = np.r_[0.0, ((vco.min(0) + vco.max(0)) / 2)[1:]]
    hmi = {i for i, m in enumerate(car.data.materials) if m and m.name in hc["mats"]}
    lo, hi = np.array(hc["lo"], float), np.array(hc["hi"], float)

    def in_box(f):
        c = np.array(f.calc_center_median()) - off
        c[0] = abs(c[0])
        return (lo < c).all() and (c < hi).all()
    planes = [((sx, 0, 0), (1, 0, 0)) for x in hc["x"] for sx in (x, -x)]
    planes += [((0, y + off[1], 0), (0, 1, 0)) for y in hc.get("y", ())]
    for co, no in planes:
        fs = [f for f in bm.faces if f.is_valid and f.material_index in hmi and in_box(f)]
        # (ordered: a set's order follows memory addresses, and the bisect's new vertex order followed it)
        geom = list(dict.fromkeys([*fs, *[e for f in fs for e in f.edges], *[v for f in fs for v in f.verts]]))
        bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-6, plane_co=co, plane_no=no)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.to_mesh(car.data)
    bm.free()
    print("HEAD_CUT faces", len(car.data.polygons), "corners with lost normals", lost_normals(car.data))


def match(spec, obj, csize):
    """Faces of a source object (spec = name) or of its components of some sizes (spec = (name, triangles or a tuple
    of them; a decimated pair of mirror parts can differ by one)): a glTF source merges parts by material."""
    if isinstance(spec, str):
        return obj == spec
    m = (obj == spec[0]) & np.isin(csize, spec[1])
    if not m.any():                        # sizes follow the decimation: say so instead of matching nothing
        raise SystemExit(f"{spec} matches no component (sizes: the build's COMPS lines)")
    return m


def classify(car, names, sizes, heads=True):
    """Per face: part, zone (ZN index), skin colour, paint flag, lamp kind, glass flag and pane (GLASS_ZONES index).
    heads False: without LAMPS head_boxes (stage_build before head_cut)."""
    me = car.data
    n = len(me.polygons)
    src, comp = (np.empty(n, np.int64) for _ in range(2))
    me.attributes["src"].data.foreach_get("value", src)
    me.attributes["comp"].data.foreach_get("value", comp)
    mi = np.empty(n, np.int64)
    me.polygons.foreach_get("material_index", mi)
    mname = [m.name for m in me.materials]
    mat = np.array([mname[i] for i in mi], object)
    obj = np.array(names, object)[src]
    cen = pv.face_centres(car)
    co = pv.mesh_co(car)
    fv = np.array([p.vertices[:] for p in me.polygons])
    key = src * 100000 + comp
    ukey, inv = np.unique(key, return_inverse=True)
    csize = np.array([sizes[(int(k // 100000), int(k % 100000))] for k in ukey])[inv]   # comp size before cuts
    cc = np.stack([np.bincount(inv, cen[:, i]) for i in range(3)], 1) / np.bincount(inv)[:, None]
    ccen = cc[inv]
    paint = mat == PAINT_MAT
    fnorm = np.array([p.normal[:] for p in me.polygons])
    # PAINT_OVER (Model 3): faces of `of` (a match() spec) in the box (lo, hi) on the front side of any `above` plane
    # ((point, normal), ...; cut along them with CUT / PLANES), with `facing` as CARBON's, are paint: the source's
    # black diffuser reaches higher at its corners than the official's body colour. `tone` (0..1): their paint takes
    # that quantile of the paint's tones (textures(); the diffuser's corner ledge faces up, so the up-facing term made
    # it a 1-2 px bright edge over the black and a white point at the corner's foot)
    tone = np.zeros((n, 3))
    for zn in C.get("PAINT_OVER", ()):
        over = match(zn["of"], obj, csize) & (cen > zn["lo"]).all(1) & (cen < zn["hi"]).all(1)
        if "facing" in zn:
            d = fnorm @ np.array(zn["facing"][0], float)
            over &= (d >= zn["facing"][1][0]) & (d <= zn["facing"][1][1])
        over &= np.any([(cen - np.array(p, float)) @ np.array(nrm, float) > 0 for p, nrm in zn["above"]], 0)
        paint |= over
        if "tone" in zn:
            tone[over] = (1.0, zn["tone"], 0.0)
    # CARBON: paint the real car has in black (Model 3 Performance's carbon spoiler $SLR1, its black lower front
    # intake): paint faces in each zone's box (lo, hi); with `edge` (axis, depth) only those within depth of the
    # outline's lowest coordinate on that axis (CARBON_EDGE: the lid's trailing edge curves forward towards the sides,
    # and edit() cut the faces along that border); with `of` (a match() spec) only those components' faces, with
    # `facing` (axis, (dot min, dot max)) only faces so turned (Model S: the hinge corners under the liftgate), with
    # `below` ((point, normal), ...) only faces centred on every plane's back side (cut along it with CUT / PLANES)

    def in_zone(zn, edge=None):
        box = paint & (cen > zn["lo"]).all(1) & (cen < zn["hi"]).all(1)
        if "edge" in zn:
            box &= cen[:, zn["edge"][0]] < np.interp(cen[:, 0], *edge)
        if "of" in zn:
            box &= match(zn["of"], obj, csize)
        if "facing" in zn:
            d = fnorm @ np.array(zn["facing"][0], float)
            box &= (d >= zn["facing"][1][0]) & (d <= zn["facing"][1][1])
        for p, nrm in zn.get("below", ()):
            box &= (cen - np.array(p, float)) @ np.array(nrm, float) < 0
        return box
    carbon = np.zeros(n, bool)
    for i, zn in enumerate(CARBON["zones"] if CARBON else ()):
        carbon |= in_zone(zn, CARBON_EDGE.get(i))
    paint &= ~carbon
    # RECESS (a car's, optional; textures() recess()): the paint faces whose skin texels it shades
    recess = paint & match(C["RECESS"]["of"], obj, csize) if C.get("RECESS") else np.zeros(n, bool)
    glass = np.isin(mat, GLASS_MATS) & ~np.isin(obj, GLASS_OPAQUE)
    part = np.zeros(n, np.int64)
    ax, ay, az = np.abs(ccen[:, 0]), ccen[:, 1], ccen[:, 2]
    left = ccen[:, 0] < 0
    # body panels by component (PANELS)
    pn = PANELS
    fd = paint & (ax > pn["x"]) & (ay > pn["front"][0]) & (ay < pn["front"][1]) & (az < pn["z"])
    part[fd] = np.where(left, 1, 2)[fd]
    if REAR_DOORS:
        rd = paint & (ax > pn["x"]) & (ay > pn["rear"][0]) & (ay <= pn["rear"][1]) & (az < pn["z"])
        part[rd] = np.where(left, 3, 4)[rd]
    part[paint & (ax < 0.1) & (ay < pn["gate"][0]) & (az > pn["gate"][1])] = 5
    part[paint & (ax < 0.1) & (ay > pn["lid"][0]) & (az > pn["lid"][1])] = 6
    # a source whose doors are not separate (FACE_PARTS objects): their paint faces by face centre, along the panel gaps
    fp = paint & np.isin(obj, C.get("FACE_PARTS", ())) & (np.abs(cen[:, 0]) > pn["x"]) & (cen[:, 2] < pn["z"])
    part[fp] = in_door(cen[fp])
    for pname, objs in C.get("PART_OBJS", {}).items():   # whole objects that are a part (the tonneau)
        part[np.isin(obj, objs)] = PARTS.index(pname)
    for o, (lp, rp) in C.get("SIDE_PARTS", {}).items():  # one source object holding both doors of a pair (Model X)
        m = obj == o
        part[m] = np.where(cen[m, 0] < 0, PARTS.index(lp), PARTS.index(rp))
    panel_of = None
    if C.get("PANEL_PARTS"):   # a source whose faces carry their panel (prep_cybercab.py `panel`): {panel: part name},
        pa = np.empty(n, np.int64)  # panels not listed stay on the body (Cybercab: the hood, no lid; the port lid)
        me.attributes["panel"].data.foreach_get("value", pa)
        part = np.array([PARTS.index(C["PANEL_PARTS"][k]) if k in C["PANEL_PARTS"] else 0 for k in range(pa.max() + 1)])[pa]
        panel_of = pa
    # door hardware, frames and panes: whole components inside a door (2.5 cm slack), cut components face by face. A
    # strip that runs past its one door's edge (the belt mouldings end under the B-pillar and quarter trim) goes face
    # by face too: whole on the body it was a black bar across the far window, seen through the roof glass with the
    # far door hidden behind that glass's depth (user 2026-10-25 images 10, 11, 13). A whole component also has to lie
    # within DOOR_REACH of that door's paint skin: the side-view window and |x| > IN_DOOR x also take cabin bits off an
    # object that mixes interior and trim (Model 3's Object_13: an underbody block at the B-pillar foot, 15 cm inboard
    # of the front door, swung out with it and floated under the open door)
    cut = np.array([(o, s) in CUT for o, s in zip(obj, csize)])
    cand = np.isin(obj, DOOR_OBJS) & ~paint | match(MIRROR_CAP, obj, csize)   # (a paint mirror cap: on its door)
    whole = cand & ~cut
    skin = {k: bvh_of([(co, fv[paint & (part == k)])]) for k in range(1, 5)}
    for k in np.unique(key[whole]):
        f = np.flatnonzero(key == k)
        vs = co[np.unique(fv[f])]
        d = in_door(vs, 0.025)
        door = np.unique(d[d > 0])
        if len(door) != 1 or all(skin[door[0]].find_nearest(v, DOOR_REACH)[0] is None for v in vs):
            continue
        if (d == d[0]).all():
            part[f] = d[0]
        elif not glass[f[0]]:
            part[f] = in_door(cen[f])
    sel = cand & cut
    part[sel] = in_door(cen[sel])
    # the mirror cap is body colour (official FRONT34; the source paints it black_refl), its base and glass stay;
    # set after the door split, which takes door hardware by its non-paint material
    mirror = match(MIRROR_CAP, obj, csize) & (part > 0)
    paint = paint | mirror
    gate = np.isin(obj, GATE_OBJS)
    for o, s, sy in GATE_COMPS:
        if not ((obj == o) & (csize == s)).any():
            raise SystemExit(f"GATE_COMPS {(o, s)} matches no component (sizes: the build's COMPS lines)")
        gate |= (obj == o) & (csize == s) & (np.sign(ay) == sy) & (ax < 0.1)
    # GATE_BY_COMP (Model S): whole components by their centre (the tail lamps' gate and body halves overlap in x)
    gsel = gate & (np.isin(obj, [o for o, _, _ in GATE_COMPS]) | in_gate(ccen if C.get("GATE_BY_COMP") else cen))
    for o, s in GATE_CUT_COMPS:            # a lid cut out of a bigger panel (edit(): PLANES, X+-), by face centre
        if not ((obj == o) & (csize == s)).any():
            raise SystemExit(f"GATE_CUT_COMPS {(o, s)} matches no component (sizes: the build's COMPS lines)")
        gsel |= (obj == o) & (csize == s) & in_gate(cen)
    part[gsel | np.isin(obj, ("Badge_BLADE", "Badge_TESLA", "Badge_MODELY", "Badge_PERF"))] = 5
    part[obj == "Badge_T"] = 6
    wm = C.get("WORDMARK") or {}           # (Cybercab) each wordmark on its door / lid
    for pname in [p[0] for p in wm.get("places", ())] + list(wm.get("affine", {})):
        part[obj == "Badge_WORD_" + pname] = PARTS.index(pname)
    # lamps. Tail: the red light bar (a 1 cm strip on the spoiler's lower lip, about a pixel in game), the corner
    # lamps, and the rear face of the smoked light-bar cover across the tailgate (LAMPS blade), which glows red at
    # night like the real light blade (night-N showed one corner patch only)
    head = np.isin(mat, LAMPS["head"]) & (cen[:, 1] > LAMPS.get("head_y", -np.inf))   # head_y: a lamp material shared
    #                                                                                     front and rear (Model S)
    head |= np.isin(obj, LAMPS.get("head_objs", ()))   # whole objects lit as head lamps (Cybercab's lamp dots: their
    #                                                    material is the plate's)
    # LAMPS head_boxes ((materials, lo, hi), ...; lo / hi (|x|, y, z) in the built mesh's centred coordinates, as
    # END_ZONES' boxes): those materials' faces centred in a box are head lamps too, for a lamp in a material the car
    # uses elsewhere (Model Y / Y L: the main headlamps in the bumper's pockets under the light bar, dark at night
    # before, E2E armorY-night 2026-11-22)
    if LAMPS.get("head_boxes") and heads:
        co_ = pv.mesh_co(car)
        cc = cen - np.r_[0.0, ((co_.min(0) + co_.max(0)) / 2)[1:]]   # centred as stage_build centres the mesh
        cc[:, 0] = np.abs(cc[:, 0])
        for mats, lo, hi in LAMPS["head_boxes"]:
            head |= np.isin(mat, mats) & (cc > np.array(lo, float)).all(1) & (cc < np.array(hi, float)).all(1)
    tail = np.isin(mat, LAMPS["tail"]) & (cen[:, 2] > LAMPS["tail_z"]) & (cen[:, 1] < LAMPS["tail_y"])
    blade = (obj == LAMPS["blade"]) & (fnorm[:, 1] < -0.5) | (obj == "Badge_BLADE")
    # LAMPS blade_lit (Model Y): (object, |x|) whose rear faces outboard of |x| stay lit and smoked with the blade gone
    # to Badge_BLADE: the corner lamps' C on the old cover (Plane.034)
    lit = blade.copy()
    if LAMPS.get("blade_lit"):
        lit_obj, lit_x = LAMPS["blade_lit"]
        lit |= (obj == lit_obj) & (fnorm[:, 1] < -0.5) & (np.abs(cen[:, 0]) > lit_x)
    tail |= lit
    # LAMPS tail_objs / brake_objs (Cybercab): whole objects lit as tail / brake lamps, on the body or a part (the grey
    # runs are Glass, the spoiler's runs are on the lid); brake_box {mat, lo, hi, below}: that material's faces centred
    # in the box and below its planes (edit() bisected them along the planes with `cut`) are brake lamps
    tail |= np.isin(obj, LAMPS.get("tail_objs", ()))
    brake = np.isin(obj, LAMPS.get("brake_objs", ()))
    if LAMPS.get("brake_box"):
        bb = LAMPS["brake_box"]
        bm_ = (mat == bb["mat"]) & (cen > bb["lo"]).all(1) & (cen < bb["hi"]).all(1)
        for p, nrm in bb.get("below", ()):
            bm_ &= (cen - np.array(p, float)) @ np.array(nrm, float) < 0
        brake |= bm_
    tail |= brake
    # LAMPS areas (Model S: one housing material for the head and tail lamps): ((zone, rgb, lit), ...), its faces
    # centred in a zone's box and below its planes take rgb (a later area over an earlier one); lit False: no lamp
    # there (the front bumper's slots inside the Plaid's side intakes)
    areas = []
    for zn, col, on in LAMPS.get("areas", ()):
        m = np.isin(mat, (LAMPS["head"][0], LAMPS["tail"][0])) & (cen > zn["lo"]).all(1) & (cen < zn["hi"]).all(1)
        for p, nrm in zn.get("below", ()):
            m &= (cen - np.array(p, float)) @ np.array(nrm, float) < 0
        areas.append((m, col))
        if not on:
            head &= ~m
            tail &= ~m
    lamp = np.where(head, 1, np.where(tail, 2, 0))
    # zones
    zone = np.full(n, ZN.index("Roof"))
    L = cen[:, 0] < 0
    def put(m, l, r):
        zone[m & L] = ZN.index(l)
        zone[m & ~L] = ZN.index(r)
    (gy, gz, gx), (ry, rz, rx) = GUARDS["front"], GUARDS["rear"]
    put(paint & (part == 0) & (cen[:, 1] > gy) & (cen[:, 2] < gz) & (np.abs(cen[:, 0]) > gx), "GuardLH", "GuardRH")
    put(paint & (part == 0) & (cen[:, 1] < ry) & (cen[:, 2] < rz) & (np.abs(cen[:, 0]) > rx), "GuardLT", "GuardRT")
    # GUARD_REAR_MATS (Semi): those materials' faces behind the rear guards' y too (its grey fenders over the drive
    # axles: no paint there). Vanilla damages GuardLT / GuardRT with TruckBed's condition (checkDamage 7, 15)
    put(np.isin(mat, C.get("GUARD_REAR_MATS", ())) & (part == 0) & (cen[:, 1] < ry), "GuardLT", "GuardRT")
    # HEAD_TAIL (y front, y rear; Cybercab): the rest of the body ahead of / behind those, left in Roof, never damaged
    # (no part sets Roof's). Its paint in the guards' zones (EngineDoor / TruckBed: BaseVehicle.java
    # doOtherBodyWorkDamage checkDamage 3, 11 / 7, 15 = texen1 [3][0], [3][2] / [3][1], [3][3]), its bumper trim in
    # Head / Tail (the same parts, checkDamage 0 / 4): vanilla draws those two zones' damage shell untinted
    # (vehicle_multiuv.frag frontAlpha / tailAlpha -> noTintAlpha), on paint a raw green-grey (E2E 2026-11-15
    # damage-front-cc-vs-m3: the hood in Head)
    if C.get("HEAD_TAIL"):
        hy, ty = C["HEAD_TAIL"]
        free = (part == 0) & (zone == ZN.index("Roof"))
        put(free & paint & (cen[:, 1] > hy), "GuardLH", "GuardRH")
        put(free & paint & (cen[:, 1] < ty), "GuardLT", "GuardRT")
        put(free & ~paint & (cen[:, 1] > hy), "Head", "Head")
        put(free & ~paint & (cen[:, 1] < ty), "Tail", "Tail")
    for k, (l, r) in {1: ("DoorLH", "DoorLH"), 2: ("DoorRH", "DoorRH"), 3: ("DoorLT", "DoorLT"),
                      4: ("DoorRT", "DoorRT")}.items():
        put(part == k, l, r)
    put(part == 5, "Boot", "Boot")
    put(part == 6, "Hood", "Hood")
    # PANEL_ZONES {panel: (left zone, right zone)} (Cybercab: its hood on the body in the front guards' zones, damage
    # with EngineDoor; not Hood, whose uninstall flag (checkDamage2 EngineDoor 6, doBlack) would open a hole in the
    # body when the part comes off)
    for k, (l, r) in C.get("PANEL_ZONES", {}).items():
        put(paint & (panel_of == k), l, r)
    put(head, "LightLH", "LightRH")
    # tail lights (lit with the headlights, HeadlightRear* parts: BaseVehicle.java:5894-5919) on the bar, the blade and
    # the corner lamps' outboard ends; brake lights (Stop, :5920-5934) on their inboard part
    stop = tail & (part == 0) & ~lit & (np.abs(cen[:, 0]) < STOP_X)
    if LAMPS.get("brake"):     # (object, |x|): that object's tail faces outboard of |x| are brake lights (the real
        b_obj, b_x = LAMPS["brake"]   # corner lamps' inner C: unlit with the tail lights, lit when braking)
        stop |= tail & (obj == b_obj) & (np.abs(cen[:, 0]) > b_x)
    stop |= brake
    put(tail & ~stop, "LightLT", "LightRT")
    put(stop, "StopL", "StopR")
    # glass zones: the mask zone and the UV1 pane code (GLASS_ZONES)
    # (FIXED_GLASS_Y, a car's: body side glass ahead of it is fixed glass, the roof glass's zone: no part, no damage)
    fixed = match(ROOF_PANE, obj, csize) | (part == 0) & (ax >= 0.1) & (cen[:, 1] > C.get("FIXED_GLASS_Y", np.inf))
    gzn = np.where(fixed, "LightBarL",
                   np.where((ax < 0.1) & (ay > 0), "WinT", np.where(ax < 0.1, "WinH",
                   np.where(np.isin(part, (1, 2)), np.where(L, "WinLH", "WinRH"), np.where(L, "WinLT", "WinRT")))))
    zone[glass] = [ZN.index(z) for z in gzn[glass]]
    pane = np.full(n, -1)
    pane[glass] = [GLASS_ZONES.index(z) for z in gzn[glass]]
    rgb = np.array([MAT_RGB.get(m) or (0, 0, 0) for m in mat], float) / 255
    rgb[blade] = np.array(LAMPS.get("blade_rgb", SMOKE_RGB)) / 255   # blade_rgb: a car's own (Model Y L: a red bar)
    rgb[lit & ~blade] = np.array(SMOKE_RGB) / 255                    # blade_lit: smoked, as when they were the blade
    if CARBON:
        rgb[carbon] = np.array(CARBON["rgb"]) / 255
    if LAMPS.get("tail_rgb"):              # (Model S: one housing material front and rear) the tail half's own colour
        rgb[tail & (mat == LAMPS["tail"][0])] = np.array(LAMPS["tail_rgb"]) / 255
    if LAMPS.get("head_rgb"):              # (Model S) the head half's own colour (the official lens)
        rgb[head & (mat == LAMPS["head"][0])] = np.array(LAMPS["head_rgb"]) / 255
    area = np.zeros(n, np.int64)   # (stage_build cuts the islands where it changes: crisp at 512; flat like a badge:
    #                                the lens layers 3 cm apart took each other's AO, the DRL read grey)
    for i, (m, col) in enumerate(areas, 1):
        rgb[m] = np.array(col) / 255
        area[m] = i
    # a material's faces in a box take another colour (Model X T); with an object after the colour (Cybercab: the
    # reverse lens bar) lo / hi are offsets from that object's face centres' range, the box follows it round to round
    for m, lo, hi, col, *ob in C.get("RECOLOR", ()):
        if ob:
            o = cen[obj == ob[0]]
            lo, hi = o.min(0) + lo, o.max(0) + hi
        rgb[(mat == m) & (cen > lo).all(1) & (cen < hi).all(1)] = np.array(col) / 255
    print("CLASSIFY parts", {PARTS[k]: int((part == k).sum()) for k in range(len(PARTS))}, "glass", int(glass.sum()),
          "lamps head/tail", int(head.sum()), int(tail.sum()))
    # RAIL: 0..1 weight of the median paint tone (textures()), body panels only
    rail = paint * (part == 0) * pv.smoothstep(*RAIL, cen[:, 2]) if RAIL else np.zeros(n)
    return dict(part=part, zone=zone, rgb=rgb, paint=paint, lamp=lamp, glass=glass, pane=pane, obj=obj, csize=csize,
                badge=np.array([o.startswith(("Badge_", "Caliper")) or o in C.get("LENS_FLAT", ()) for o in obj]),
                mat=mat, mirror=mirror, carbon=carbon, rail=rail, recess=recess, area=area, tone=tone)


# ---------------------------------------------------------------- textures

def split_zone_edges(car, zone, every=False):
    """Cut the mesh where the mask zone changes, so no UV island straddles two zones (the mask is sampled bilinearly
    and an edge texel between zones reads as none). every: also the edges of three or more faces (Model X's tail lamp
    surrounds meet the paint on such edges, so its black and white stayed one island)."""
    bm = bmesh.new()
    bm.from_mesh(car.data)
    bm.faces.ensure_lookup_table()
    if every:
        es = [e for e in bm.edges if len({zone[f.index] for f in e.link_faces}) > 1]
    else:
        es = [e for e in bm.edges
              if len(e.link_faces) == 2 and zone[e.link_faces[0].index] != zone[e.link_faces[1].index]]
    bmesh.ops.split_edges(bm, edges=es)
    bm.to_mesh(car.data)
    bm.free()


def end_zones(car, c):
    """END_ZONES (True, or dict(keep=(material, ...))): the body's faces still in Roof ahead of the front guards' y /
    behind the rear guards' y (GUARDS) and under the belt (BELT_Z), which no part damages (vanilla gives Roof none),
    into the zones of the parts at that end (BaseVehicle.java doOtherBodyWorkDamage): paint into the guards' zones
    (EngineDoor checkDamage 3 / 11, TruckBed 7 / 15), the bumpers' dark trim into Head / Tail (EngineDoor 0, TruckBed
    4) as vanilla's bumpers. Paint never in Head / Tail: vehicle_multiuv.frag's frontAlpha / tailAlpha put them in
    noTintAlpha, their damage shell drawn in its own green-grey, not the paint's hue (Cybercab 8db3078, E2E
    damage-front-cc-vs-m3). The lamps there go to the light zones (lamp_zones), not Head / Tail. Applied after
    split_zone_edges: the UV islands, the skin and the lights stay as built, only the mask changes (an island cut by
    the new border reads one texel of no zone there)."""
    fy, ry, tz = GUARDS["front"][0], GUARDS["rear"][0], BELT_Z
    cen = pv.face_centres(car)
    zone = c["zone"]
    lamp = lamp_zones(car, c, C["END_ZONES"])
    free = (zone == ZN.index("Roof")) & (c["part"] == 0) & (cen[:, 2] < tz) & ~lamp
    left = cen[:, 0] < 0
    for at, l, r, trim in ((cen[:, 1] > fy, "GuardLH", "GuardRH", "Head"), (cen[:, 1] < ry, "GuardLT", "GuardRT", "Tail")):
        m = free & at
        zone[m & c["paint"] & left] = ZN.index(l)
        zone[m & c["paint"] & ~left] = ZN.index(r)
        zone[m & ~c["paint"]] = ZN.index(trim)
        print(f"END_ZONES {trim}: paint {int((m & c['paint']).sum())} faces to {l}/{r}, trim {int((m & ~c['paint']).sum())} to {trim}")


def lamp_zones(car, c, spec):
    """The lamps' faces outside the light zones (housings, rims, lenses, reflectors, markers: the LAMPS head / tail
    materials and objects, spec's `keep` materials, and spec's `boxes` ((materials, lo, hi[, object]), ...: faces of
    those materials centred in the box, lo / hi (|x|, y, z) in the built mesh's centred coordinates, for lamp parts in a
    material the bumper shares; with an object (Cybercab: the light bar) lo / hi's y and z are offsets from the y and z
    range of that object's face centres, so the box follows the lamp from one body round to the next); END_ZONES or
    LAMP_ZONES = True or dict(keep=..., boxes=..., trim=...))
    ahead of the front guards' y / behind the rear guards' y and under the belt, still in Roof or in Head / Tail (the
    Cybercab's HEAD_TAIL), into the light zones of their end and side (LightLH / RH, LightLT / RT), as vanilla's lamps:
    their damage never drawn (TextureDamage1/2Enables2, the second matrix's, are written only by checkDamage2, called for
    slots 6 Hood and 10 Boot: BaseVehicle.java:6184-6193, 6224-6240). In Head / Tail the EngineDoor / TruckBed's damage
    drew the untinted shell over a whole headlamp (E2E 85cfe12: Model 3 and Roadster, vanilla's five cars none).
    The hood's and the trunk lid's (tailgate's) own faces in Hood / Boot, whose damage shell takes the paint's hue over
    black as well (E2E f503acb: the Cybercab's duck lip gold): their lamps (as above) and spec's `trim` materials'
    faces that are not paint (the spoilers, the bars' black surrounds, the window surrounds) into the light zones of
    that end and side, kept black. Not into Head / Tail as the bumpers' trim: the lids' UV1 lies on the damage
    shell's opaque part, so Head / Tail's untinted shell drew those thin strips as one solid grey-green band, not
    scattered scratches (offline at f503acb: the Cybercab's duck lip, the Model X's band between its lamps). Those
    parts' only: the body's Hood / Boot texels are the ones drawn black with the part off (doBlack), they stay, and the
    body's mask does not change (the part off looks the same). Only the mask takes them (c["mask_zone"], read by
    textures()): c["zone"] stays, so damage_uv1's lamp groups, the UV1 and the FBX stay as built; the lights texture
    is the lamp texels' own. Returns the lamp faces (end_zones leaves them out)."""
    fy, ry, tz = GUARDS["front"][0], GUARDS["rear"][0], BELT_Z
    cen = pv.face_centres(car)
    zone = c["zone"]
    keep = spec.get("keep", ()) if isinstance(spec, dict) else ()
    lamp = np.isin(c["mat"], [*LAMPS["head"], *LAMPS["tail"], *keep]) | np.isin(c["obj"], LAMPS.get("head_objs", ()))
    co = pv.mesh_co(car)
    cc = cen - np.r_[0.0, ((co.min(0) + co.max(0)) / 2)[1:]]   # centred as stage_build centres the mesh
    cc[:, 0] = np.abs(cc[:, 0])
    for box in (spec.get("boxes", ()) if isinstance(spec, dict) else ()):
        mats, lo, hi = (np.array(b, float) if k else b for k, b in enumerate(box[:3]))
        if len(box) > 3:
            o = cc[c["obj"] == box[3]]
            lo, hi = np.r_[lo[0], o.min(0)[1:] + lo[1:]], np.r_[hi[0], o.max(0)[1:] + hi[1:]]
            print(f"LAMP_ZONES box on {box[3]}: lo {np.round(lo, 4).tolist()} hi {np.round(hi, 4).tolist()}")
        lamp |= np.isin(c["mat"], mats) & (cc > lo).all(1) & (cc < hi).all(1)
    m = lamp & (c["part"] == 0) & (cen[:, 2] < tz) & np.isin(zone, [ZN.index(z) for z in ("Roof", "Head", "Tail")])
    left = cen[:, 0] < 0
    mz = np.full(len(zone), -1)
    for at, l, r in ((cen[:, 1] > fy, "LightLH", "LightRH"), (cen[:, 1] < ry, "LightLT", "LightRT")):
        mz[m & at & left] = ZN.index(l)
        mz[m & at & ~left] = ZN.index(r)
        print(f"LAMP_ZONES {l}/{r}: {int((m & at).sum())} faces")
    trim = np.isin(c["mat"], spec.get("trim", ()) if isinstance(spec, dict) else ()) & ~c["paint"] & ~lamp
    for lid, l, r in (("Hood", "LightLH", "LightRH"), ("Boot", "LightLT", "LightRT")):
        k = (zone == ZN.index(lid)) & (c["part"] != 0) & (lamp | trim)
        mz[k & left] = ZN.index(l)
        mz[k & ~left] = ZN.index(r)
        print(f"LAMP_ZONES {lid}: {int((k & lamp).sum())} lamp faces, {int((k & trim).sum())} trim faces to {l}/{r}")
    c["mask_zone"] = mz
    return lamp


def _tri_closest(P, A, B, C):
    """Closest points of 2-D points P (n x 2) on triangle ABC: (barycentrics n x 3, distances n)."""
    e0, e1, d = B - A, C - A, P - A
    den = e0[0] * e1[1] - e0[1] * e1[0]
    if abs(den) > 1e-12:
        v = (d[:, 0] * e1[1] - d[:, 1] * e1[0]) / den
        w = (e0[0] * d[:, 1] - e0[1] * d[:, 0]) / den
        bary = np.c_[1 - v - w, v, w]
    else:
        bary = np.zeros((len(P), 3))
    dist = np.where((bary >= 0).all(1) & (abs(den) > 1e-12), 0.0, np.inf)
    V = (A, B, C)
    for i, j in ((0, 1), (1, 2), (2, 0)):           # outside (or a degenerate triangle): the nearest edge point
        s = V[j] - V[i]
        t = np.clip((P - V[i]) @ s / max(s @ s, 1e-12), 0, 1)
        dd = np.linalg.norm(P - (V[i] + t[:, None] * s), axis=1)
        better = dd < dist
        b = np.zeros((len(P), 3))
        b[:, i], b[:, j] = 1 - t, t
        bary = np.where(better[:, None], b, bary)
        dist = np.minimum(dist, dd)
    return bary, dist


def fill_slivers(me, res, layers, grow=8, reach=0.75):
    """UV_FILL (Model 3): the texels each triangle's UV0 touches (centre within `reach` px) that the bake left empty
    (its `cov` layer 0) take the triangle's own values at the nearest point: the attribute layers interpolated, the
    normal from the corners', AO the baked texels' mean within 4 px (else the median); then `grow` px of margin round
    them, so the game's 512 copy (4 x 4 means) never mixes in black. In place. Most triangles are under a texel thin in
    UV and ride on their island's texels, but a sliver island or a thin tail far from its island's texels has none:
    the bake writes nothing there and the game showed the skin's black (a 10 px dash at a rear door's sill, a line
    under the spoiler's ends, 2026-11-13)."""
    H, W = res["cov"].shape[:2]
    cov = res["cov"][..., 0] > 0.5
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    tl = np.empty(n * 3, np.int64)
    me.loop_triangles.foreach_get("loops", tl)
    tl = tl.reshape(-1, 3)
    tp = np.empty(n, np.int64)
    me.loop_triangles.foreach_get("polygon_index", tp)
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers["UV0"].data.foreach_get("uv", uv)
    T = uv.reshape(-1, 2)[tl] * (W, H) - 0.5        # texel-centre units: x column, y row (img_np: row 0 = v 0)
    lo = np.clip(np.floor(T.min(1) - reach).astype(int), 0, (W - 1, H - 1))
    hi = np.clip(np.ceil(T.max(1) + reach).astype(int), 0, (W - 1, H - 1))
    S = np.pad(np.cumsum(np.cumsum(~cov, 0), 1), ((1, 0), (1, 0)))   # empty texels in each triangle's box
    empty = S[hi[:, 1] + 1, hi[:, 0] + 1] - S[lo[:, 1], hi[:, 0] + 1] - S[hi[:, 1] + 1, lo[:, 0]] + S[lo[:, 1], lo[:, 0]]
    pix, dist, tri, bary = [], [], [], []
    for k in np.where(empty > 0)[0]:
        gx, gy = np.meshgrid(np.arange(lo[k, 0], hi[k, 0] + 1), np.arange(lo[k, 1], hi[k, 1] + 1))
        g = np.c_[gx.ravel(), gy.ravel()]
        g = g[~cov[g[:, 1], g[:, 0]]]
        if not len(g):
            continue
        b, d = _tri_closest(g.astype(float), *T[k])
        m = d <= reach
        pix.append(g[m, 1] * W + g[m, 0]); dist.append(d[m]); tri.append(np.full(m.sum(), k)); bary.append(b[m])
    if not pix:
        return
    pix, dist, tri, bary = (np.concatenate(a) for a in (pix, dist, tri, bary))
    o = np.lexsort((dist, pix))
    keep = o[np.r_[True, pix[o][1:] != pix[o][:-1]]]  # each texel: its nearest triangle
    pix, tri, bary = pix[keep], tri[keep], bary[keep]
    lt = np.array([p.loop_total for p in me.polygons])
    for name, v in layers.items():
        v = np.asarray(v, float)
        val = np.einsum("nk,nkc->nc", bary, v[tl[tri]]) if len(v) == lt.sum() else v[tp[tri]]
        res[name].reshape(-1, 4)[pix] = np.c_[val, np.ones(len(pix))]
    cn = np.empty(len(me.loops) * 3)
    me.corner_normals.foreach_get("vector", cn)
    nv = np.einsum("nk,nkc->nc", bary, cn.reshape(-1, 3)[tl[tri]])
    nv /= np.maximum(np.linalg.norm(nv, axis=1, keepdims=True), 1e-9)
    res["nrm"].reshape(-1, 4)[pix] = np.c_[nv * 0.5 + 0.5, np.ones(len(pix))]
    ao = res["ao"][..., 0]
    num, den = pv.box_blur(np.where(cov, ao, 0.0), 4), pv.box_blur(cov.astype(float), 4)
    a = np.where(den.ravel()[pix] > 1e-6, num.ravel()[pix] / np.maximum(den.ravel()[pix], 1e-6), np.median(ao[cov]))
    res["ao"].reshape(-1, 4)[pix] = np.c_[a, a, a, np.ones(len(pix))]
    src = np.full(H * W, -1, np.int64)              # the margin: each empty texel within `grow` copies its nearest
    src[pix] = pix                                  # filled one (8-neighbour steps)
    src = src.reshape(H, W)
    free = ~cov
    free.ravel()[pix] = False
    # the four corners stay empty for pzveh.cabin_corners (the cabin's colour under Viewpoint), which paints a corner
    # only up to its first texel that is not black: the margin (the steps of one pass add up, it runs up to 8 x grow
    # along a diagonal) had reached the UV (0, 0) corner, left (14, 14, 15) on Model 3, (27, 27, 29) on Model Y L
    # (2026-11-13)
    for cy in (slice(None, pv.CORNER_PX), slice(-pv.CORNER_PX, None)):
        for cx in (slice(None, pv.CORNER_PX), slice(-pv.CORNER_PX, None)):
            free[cy, cx] = False
    for _ in range(grow):
        for dy, dx in ((-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)):
            sh = np.full_like(src, -1)
            sh[max(dy, 0):H + min(dy, 0), max(dx, 0):W + min(dx, 0)] = src[max(-dy, 0):H + min(-dy, 0), max(-dx, 0):W + min(-dx, 0)]
            put = free & (src < 0) & (sh >= 0)
            src[put] = sh[put]
    g = np.where(free.ravel() & (src.ravel() >= 0))[0]
    for r in res.values():
        r.reshape(-1, 4)[g] = r.reshape(-1, 4)[src.ravel()[g]]
    print(f"UV_FILL {len(pix)} empty texels under {len(np.unique(tri))} triangles filled, {len(g)} margin texels")


def hold_move(car, shift):
    """UV_HOLD_MOVE (dict tol, pts: ((|x|, y, z) old, (|x|, y, z) new) pre-centre, mirrored to both sides): after the
    unwrap and the skins, every vertex within tol of an old point moves by that point's offset, so every skin texel
    stays as without the move (a changed shape repacks every UV island, and the bake's AO moves the paint's
    quantiles); the moved faces keep their texels, flat ones (a source flat face) get their new normal. The moves stay
    inside the body's bbox (its centre is already the model's)."""
    hm = C["UV_HOLD_MOVE"]
    co = pv.mesh_co(car) + shift
    d = np.zeros_like(co)
    hit = np.zeros(len(co), int)
    for old, new in hm["pts"]:
        for sx in (-1, 1) if old[0] else (1,):
            o = np.array([sx * old[0], *old[1:]])
            s = np.linalg.norm(co - o, axis=1) < hm["tol"]
            d[s] = np.array([sx * new[0], *new[1:]]) - o
            hit += s
    if (hit > 1).any():
        raise SystemExit("UV_HOLD_MOVE: a vertex within tol of two points")
    lo, hi = co.min(0), co.max(0)
    co += d
    if (co.min(0) < lo - 1e-9).any() or (co.max(0) > hi + 1e-9).any():
        raise SystemExit("UV_HOLD_MOVE: a move leaves the body's bbox")
    me = car.data
    cn = np.empty(len(me.loops) * 3, np.float32)
    me.attributes["custom_normal"].data.foreach_get("vector", cn)
    cn = cn.reshape(-1, 3)
    ls, lt = (np.empty(len(me.polygons), np.int64) for _ in range(2))
    me.polygons.foreach_get("loop_start", ls)
    me.polygons.foreach_get("loop_total", lt)
    lv = np.empty(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", lv)
    old_n = np.empty(len(me.polygons) * 3)
    me.polygons.foreach_get("normal", old_n)
    old_n = old_n.reshape(-1, 3)
    pv.set_co(car, co - shift)
    new_n = np.empty(len(me.polygons) * 3)
    me.polygons.foreach_get("normal", new_n)
    new_n = new_n.reshape(-1, 3)
    moved = np.add.reduceat(hit[lv] > 0, ls) > 0
    n = 0
    for f in np.flatnonzero(moved):
        lo_ = slice(ls[f], ls[f] + lt[f])
        if (cn[lo_] @ old_n[f]).min() > math.cos(math.radians(0.5)):
            cn[lo_] = new_n[f]
            n += 1
    me.attributes["custom_normal"].data.foreach_set("vector", cn.ravel())
    me.update()
    print(f"UV_HOLD_MOVE {int((hit > 0).sum())} vertices moved, {int(moved.sum())} faces ({n} flat re-normalled)")


def unwrap(car, obj, big=None, c=None):
    """UV0: smart projection of every face, packed; UV1 starts as a copy (damage_uv1 rewrites it). Badge faces (obj
    in SWATCH) all map onto one small triangle per badge in a strip kept free at the right edge: their strokes are
    narrower than a texel (5 mm; ~1 cm at 2048, 4 cm at 512), so on own islands they took the neighbours' colours.
    big (STOP_UV_SCALE, Model X): the islands made only of these faces that many times larger before the packing
    (the brake zones' few texels at 512 were mostly the bake's margin round them: 125-616 per side, build to build).
    UV_REPACK (optional dict, Model S uv=2): normal-cone chart unwrapping + exact-shape two-level packing; needs `c`
    (the classified faces) and replaces `big` (its own per-zone weights)."""
    if C.get("UV_REPACK"):
        import uv_repack
        uv_repack.unwrap_repack(car, c, C["UV_REPACK"], pv, ZN, SWATCH, SWATCH_U, SKIN, LAMPS, C.get("WORDMARK"))
        return
    me = car.data
    for nm in [u.name for u in me.uv_layers]:
        me.uv_layers.remove(me.uv_layers[nm])
    me.uv_layers.new(name="UV0")
    pv.select_only(car)
    word = np.flatnonzero([str(o).startswith("Badge_WORD_") for o in obj]) if C.get("WORDMARK") else ()

    def select_all():
        """Every face but WORDMARK's (Cybercab): its wordmarks go on the swatch below, no islands in the packing (the
        other islands' layout as without them)."""
        bpy.ops.mesh.select_all(action="SELECT")
        if len(word):
            bm = bmesh.from_edit_mesh(me)
            bm.faces.ensure_lookup_table()
            for i in word:
                bm.faces[i].select_set(False)
            bmesh.update_edit_mesh(me)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    select_all()
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.002, area_weight=0.0, scale_to_bounds=False)
    if big is not None and big.any():
        from bpy_extras import mesh_utils
        bpy.ops.object.mode_set(mode="OBJECT")
        uv = np.empty(len(me.loops) * 2)
        me.uv_layers["UV0"].data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2)
        lt = np.array([p.loop_total for p in me.polygons])
        ls = np.cumsum(lt) - lt
        for isl in mesh_utils.mesh_linked_uv_islands(me):
            if big[isl].all():
                lp = np.concatenate([np.arange(ls[f], ls[f] + lt[f]) for f in isl])
                c = uv[lp].mean(0)
                uv[lp] = c + (uv[lp] - c) * C["STOP_UV_SCALE"]
        me.uv_layers["UV0"].data.foreach_set("uv", uv.ravel())
        bpy.ops.object.mode_set(mode="EDIT")
        select_all()
    # 4 mask texels (512) between islands: the bake's margin meets halfway, and the shader samples the mask
    # bilinearly, so at 2 a zone's edge texels mixed in the neighbour island's zone colour
    bpy.ops.uv.pack_islands(rotate=True, margin=0.008)
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers["UV0"].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    uv[:, 0] *= 1 - SWATCH_U
    ls = np.empty(len(me.polygons), np.int64)
    me.polygons.foreach_get("loop_start", ls)
    sobj = obj
    if LAMPS.get("blade_split"):            # the blade's right half on the Badge_BLADE_R spot (SWATCH)
        fx = pv.face_centres(car)[:, 0]
        sobj = np.where((obj == "Badge_BLADE") & (fx > 0), "Badge_BLADE_R", obj.astype(object))
    if C.get("WORDMARK"):                   # the three wordmarks on the one Badge_WORD spot (SWATCH)
        sobj = np.where([str(o).startswith("Badge_WORD_") for o in sobj], "Badge_WORD", np.asarray(sobj, object))
    for k, name in enumerate(SWATCH):       # 4 texels (2048) a side: the bake's margin fills the rest of the strip
        cu, cv, h = 1 - SWATCH_U / 2, (k + 0.5) / len(SWATCH), 2 / SKIN
        for i, d in enumerate(((-h, -h), (h, -h), (0, h))):
            uv[ls[sobj == name] + i] = (cu + d[0], cv + d[1])
    uv = uv.ravel()
    me.uv_layers["UV0"].data.foreach_set("uv", uv)
    me.uv_layers.new(name="UV1").data.foreach_set("uv", uv)


def bake(car, layers, ao=True):
    """Bake colour layers (name -> N x 3 per face, or one row per corner, emission) and AO at SKIN size; -> {name:
    H x W x 4}."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.render.bake.margin = 16
    sc.render.bake.margin_type = "EXTEND"
    if sc.world is None:
        sc.world = bpy.data.worlds.new("bake")
    sc.world.light_settings.distance = 0.35
    me = car.data
    lt = np.array([p.loop_total for p in me.polygons])
    mat = bpy.data.materials.new("bake")
    mat.use_nodes = True
    nt = mat.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    at = nt.nodes.new("ShaderNodeAttribute")
    em = nt.nodes.new("ShaderNodeEmission")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(at.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs[0])
    tex = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = tex
    saved = [m for m in me.materials]
    mi = np.empty(len(me.polygons), np.int64)
    me.polygons.foreach_get("material_index", mi)
    me.materials.clear()
    me.materials.append(mat)
    me.polygons.foreach_set("material_index", np.zeros(len(mi), np.int64))
    pv.select_only(car)
    res = {}
    if C.get("UV_FILL") and ao:                     # coverage: 1 where the bake (or its margin) wrote, 0 elsewhere
        layers = {**layers, "cov": np.ones((len(lt), 3))}
    jobs = [(k, "EMIT") for k in layers] + ([("ao", "AO"), ("nrm", "NORMAL")] if ao else [])
    for name, kind in jobs:
        if kind == "EMIT":
            a = me.color_attributes.new("b_" + name, "FLOAT_COLOR", "CORNER")
            v = layers[name] if len(layers[name]) == lt.sum() else np.repeat(layers[name], lt, 0)
            c = np.concatenate([v, np.ones((lt.sum(), 1))], 1)
            a.data.foreach_set("color", c.astype(np.float32).ravel())
            at.attribute_name = "b_" + name
        img = bpy.data.images.new("bake_" + name, SKIN, SKIN, alpha=True, float_buffer=True)
        tex.image = img
        sc.cycles.samples = 1 if kind == "EMIT" else 32
        if kind == "NORMAL":
            bpy.ops.object.bake(type=kind, normal_space="OBJECT", use_clear=True)
        else:
            bpy.ops.object.bake(type=kind, use_clear=True)
        res[name] = pv.img_np(img)
        bpy.data.images.remove(img)
        print("BAKE", name, "done")
    if "cov" in res:
        baked = res["cov"].copy()                   # UV_FILL_TONE: the texels the bake itself wrote
        # UV_FILL_REACH (default 0.75): optional search radius (px @2048); 4.0 (= 1 texel @512) catches thin dark tips
        # sitting inside the outer edge of Cycles's 16 px margin so 512 bilinear never blends black (omitted = unchanged)
        fill_slivers(me, res, layers, reach=float(C.get("UV_FILL_REACH", 0.75)))
        res["baked"] = baked
    me.materials.clear()
    for m in saved:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", mi)
    return res


def paint_hsv(hsvs):
    """Splice the damage-tint HSV of each paint into Core.lua's colors table (MinidoracatTesla.Specs, one line per
    paint in skin order; Create.Motor sets it with the skin). Only inside this car's Specs entry: another car's
    colors may carry the same paint lines."""
    path = os.path.join(pv.MEDIA, "lua", "shared", "MinidoracatTesla", "Core.lua")
    text = open(path, encoding="utf-8").read()
    key = '["Base.%s"] = {' % pv.NAME
    start = text.find(key)
    if start < 0:
        raise SystemExit(f"Core.lua: no Specs entry {key}")
    end = text.index("\n    },", start)               # the entry's closing brace
    block = text[start:end]
    for p, code in pv.PAINTS:
        h, s, v = hsvs[p]
        # (code and weight, when the line has them, stay as they are)
        block, n = re.subn(r'(\{ name = "%s"(?:, code = "[^"]*")?(?:, weight = \d+)?), h = [0-9.]+, s = [0-9.]+, '
                           r'v = [0-9.]+ \}' % p, lambda m: f"{m.group(1)}, h = {h}, s = {s}, v = {v} }}", block)
        if n != 1:
            raise SystemExit(f"Core.lua {key}: {n} colour lines for {p}")
    open(path, "w", encoding="utf-8", newline="\n").write(text[:start] + block + text[end:])
    print("LUA colors", hsvs)


def lip_shade(car, c, pos, paint, nrm):
    """LIP_SHADE=dict(k=(top, bottom), soft, reach) (Cybercab): the shadow under the duck lip, H x W factor (1 = none)
    on the paint texels by their baked height alone, so its edges run level and it keeps one width across the car.
    From the shell: the top is the lowest corner of the trunk lid's black rear face (Trim on the TrunkDoor part facing
    back); the band's texels lie within `reach` in plan of the lip (that Trim up to 10 cm over the top and not facing
    up: round the corners into the end caps too), the bottom is the ledge under it (paint facing up within 10 cm under
    the top there: the notch's floor). Shaded k[0] at the top to k[1] at the ledge, back to 1 over `soft` under it.
    Faces coloured by a box (r13 CARBON on the ledge) followed the collapsed triangles: a brown line with a bump in
    the middle and a V spike each side (int-r13 rear.png row 455). Official 01 rear: under the lip 0.30 of the face,
    rising to 0.90 at the fold."""
    from mathutils.kdtree import KDTree
    ls = C["LIP_SHADE"]
    me = car.data
    co = pv.mesh_co(car)
    fn = np.array([p.normal[:] for p in me.polygons])
    fv = [p.vertices[:] for p in me.polygons]
    fc = pv.face_centres(car)
    lid = (c["obj"] == "Trim") & (c["part"] == PARTS.index("TrunkDoor"))
    top = np.percentile(co[np.concatenate([fv[i] for i in np.flatnonzero(lid & (fn[:, 1] < -0.95))])][:, 2], 2)
    rim = np.flatnonzero(lid & (fc[:, 2] > top) & (fc[:, 2] < top + 0.10 * pv.K) & (fn[:, 2] < 0.5))
    pts = np.concatenate([fc[rim], co[np.concatenate([fv[i] for i in rim])]])
    kd = KDTree(len(pts))
    for i, p in enumerate(pts):
        kd.insert((p[0], p[1], 0.0), i)
    kd.balance()

    def near(p):                            # within reach of the lip in plan
        return np.array([kd.find((x, y, 0.0))[2] < ls["reach"] for x, y in p[:, :2]], bool)
    band = (fc[:, 2] < top) & (fc[:, 2] > top - 0.10 * pv.K)
    up = np.flatnonzero(c["paint"] & (fn[:, 2] > 0.7) & band)
    up = up[near(fc[up])]
    floor = np.percentile(co[np.concatenate([fv[i] for i in up])][:, 2], 5)
    ys, xs = np.nonzero(paint & (pos[..., 2] < top) & (pos[..., 2] > floor - ls["soft"]))
    ok = near(pos[ys, xs])
    ys, xs = ys[ok], xs[ok]
    z = pos[ys, xs, 2]
    k = ls["k"][0] + (ls["k"][1] - ls["k"][0]) * np.clip((top - z) / (top - floor), 0, 1)
    f = np.ones(paint.shape, np.float32)
    # round the corners it fades as the paint turns to the side (the ledge kept): a reach cut alone left a dark
    # rectangle on the rear quarter by the end cap, ending square
    n_ = nrm[ys, xs]
    w = np.maximum(pv.smoothstep(0.2, 0.6, -n_[:, 1]), pv.smoothstep(0.5, 0.8, n_[:, 2]))
    f[ys, xs] = 1 + (k - 1) * w * pv.smoothstep(floor - ls["soft"], floor, z)
    print("LIP_SHADE lip faces", len(rim), "top z %.4f floor z %.4f" % (top, floor), "ledge faces", len(up),
          "texels", len(ys))
    return f


def recess(pos, sel):
    """RECESS (Model Y's rear bumper corners): a shadowed recess drawn in the skin, H x W factor (1 = none) for the
    texels sel at their baked positions pos (pre-centre; |x| mirrored onto the left side). In the plane (s, z), s =
    position . t: the polygon closed below and to the right of `outline` (points, z of the last ones rising with s
    from index `rim`: the recess's front edge up to there, then its top edge) is shaded from k[0] at the top edge to
    k[1] `depth` below it, its edge blended over +-`soft`; `line` (width, k): a darker line just inside the front
    edge (the official renders' dark rim)."""
    r = C["RECESS"]
    f = np.ones(sel.shape, np.float32)
    p = pos[sel].copy()
    p[:, 0] = -np.abs(p[:, 0])
    q = np.stack([p @ np.array(r["t"], float), p[:, 2]], 1)
    o = np.array(r["outline"], float)
    a, ab = o[:-1], o[1:] - o[:-1]
    w = np.clip(((q[:, None] - a) * ab).sum(2) / (ab ** 2).sum(1), 0, 1)
    d = np.linalg.norm(q[:, None] - (a + w[..., None] * ab), axis=2)
    seg = d.argmin(1)
    poly = np.concatenate([o, [(o[-1, 0] + 1, o[-1, 1]), (o[-1, 0] + 1, -9), (o[0, 0], -9)]])
    inside = np.zeros(len(q), bool)
    for (x1, y1), (x2, y2) in zip(poly, np.roll(poly, -1, 0)):
        cross = (y1 > q[:, 1]) != (y2 > q[:, 1])
        inside ^= cross & (q[:, 0] < x1 + (q[:, 1] - y1) * (x2 - x1) / np.where(y2 == y1, 1, y2 - y1))
    sd = np.where(inside, 1, -1) * d[np.arange(len(q)), seg]
    top = np.interp(q[:, 0], o[r["rim"]:, 0], o[r["rim"]:, 1])
    g = r["k"][0] + (r["k"][1] - r["k"][0]) * pv.smoothstep(0, r["depth"], top - q[:, 1])
    v = 1 + (g - 1) * pv.smoothstep(-r["soft"], r["soft"], sd)
    lw, lk = r["line"]
    v *= 1 - lk * (seg < r["rim"]) * np.clip(1 - np.abs(sd - lw / 2) / (lw / 2), 0, 1)
    f[sel] = v
    print("RECESS texels", int(sel.sum()), "shaded", int((v < 0.99).sum()), "min %.2f" % v.min())
    return f


def seam_shade(car, c, pos, paint):
    """SEAM_SHADE (Model X, S, Y, 3): a skin shade along the panel gaps, H x W (1 = none). The sources' doors and body
    meet 1-5 mm apart, so neither the baked AO nor the gap itself drew the seam: in game, under 1 px wide, it came out a
    row of dots (user 2026-11-01: Model X under the front door's handle, Model S up the hood from the headlamp;
    body-edges-sp: Model Y / 3 too, lighter). Paint texels within `width` of a gap edge darken to 1 - k at the edge
    (pos: each texel's baked position; k of the nearest gap point's part). A gap edge: a paint face's open edge,
    steeper than `steep` (|dz| / length: the doors' front and rear gaps; along the roof spine and the sills the shade
    darkened the REAR34 top band, paint_sheet.py) unless its part is in `any_slope` {part: k} (the hood's gaps run
    level, and at the doors' k they stayed dotted: the dots are nearly black on a level panel), with paint of another
    part within `reach`, one of the two in `parts` (the liftgate gaps show by themselves). `cracks` (optional,
    {"gap", "k"}): also every open paint edge, any part and slope, with another open paint edge (no shared corner)
    within `gap` of its middle: a panel gap the parts split left inside one part (Model Y L: the bumpers' seams to the
    fenders and quarters) came out dotted too. The Cybertruck's panels meet flush (0.3 mm): no
    line, no dots, none."""
    from mathutils.kdtree import KDTree
    sd = C["SEAM_SHADE"]
    me = car.data
    co = pv.mesh_co(car)
    fv = np.array([p.vertices[:] for p in me.polygons])
    pid = np.unique(np.round(co, 5), axis=0, return_inverse=True)[1].ravel()
    e = np.concatenate([fv[:, [0, 1]], fv[:, [1, 2]], fv[:, [2, 0]]])
    ef = np.tile(np.arange(len(fv)), 3)
    _, inv, cnt = np.unique(np.sort(pid[e], 1), axis=0, return_inverse=True, return_counts=True)
    d = co[e[:, 1]] - co[e[:, 0]]
    steep = np.abs(d[:, 2]) > sd["steep"] * np.linalg.norm(d, axis=1)
    ks = {PARTS.index(p): k for p, k in sd.get("any_slope", {}).items()}   # part -> its own k, any slope
    steep |= np.isin(c["part"][ef], list(ks))
    sel = np.flatnonzero((cnt[inv.ravel()] == 1) & c["paint"][ef] & steep)   # open edges (by position) of paint
    listed = np.isin(c["part"], [PARTS.index(p) for p in sd["parts"]])
    keep = []
    for k in np.unique(c["part"][ef[sel]]):
        other = bvh_of([(co, fv[c["paint"] & (c["part"] != k) & (listed | (PARTS[k] in sd["parts"]))])])
        keep += [i for i in sel[c["part"][ef[sel]] == k]
                 if other.find_nearest(Vector(co[e[i]].mean(0)), sd["reach"])[0] is not None]
    seg = [co[e[i, 0]] + (co[e[i, 1]] - co[e[i, 0]]) * np.linspace(0, 1, 2 + int(
        np.linalg.norm(co[e[i, 1]] - co[e[i, 0]]) / 0.002))[:, None] for i in keep]
    pts = np.concatenate(seg)
    kp = np.concatenate([np.full(len(s), ks.get(c["part"][ef[i]], sd["k"])) for s, i in zip(seg, keep)])
    if sd.get("cracks"):
        cr = sd["cracks"]
        op = np.flatnonzero((cnt[inv.ravel()] == 1) & c["paint"][ef])
        smp = [co[e[i, 0]] + (co[e[i, 1]] - co[e[i, 0]]) * np.linspace(0, 1, 2 + int(
            np.linalg.norm(co[e[i, 1]] - co[e[i, 0]]) / 0.002))[:, None] for i in op]
        own = np.repeat(op, [len(s) for s in smp])
        kc = KDTree(len(own))
        for i, p in enumerate(np.concatenate(smp)):
            kc.insert(p, i)
        kc.balance()
        got = set(keep)
        crack = [i for i in op if i not in got and any(
            not set(pid[e[own[j]]]) & set(pid[e[i]]) for _, j, _ in kc.find_range(Vector(co[e[i]].mean(0)), cr["gap"]))]
        seg += [smp[k] for k in np.searchsorted(op, crack)]
        pts = np.concatenate(seg)
        kp = np.concatenate([kp] + [np.full(len(smp[k]), cr["k"]) for k in np.searchsorted(op, crack)])
        print("SEAM_SHADE cracks", len(crack))
    kd = KDTree(len(pts))
    for i, p in enumerate(pts):
        kd.insert(p, i)
    kd.balance()
    w = sd["width"]
    # candidates: paint texels in a voxel (w) next to a seam point's
    vox = lambda x: np.floor(x / w).astype(np.int64) + 100000   # noqa: E731
    code = lambda v: (v[..., 0] * 200000 + v[..., 1]) * 200000 + v[..., 2]   # noqa: E731
    near = np.unique(np.concatenate([code(vox(pts) + d) for d in np.stack(np.meshgrid(*[(-1, 0, 1)] * 3), -1).reshape(-1, 3)]))
    ys, xs = np.nonzero(paint)
    m = np.isin(code(vox(pos[ys, xs])), near)
    f = np.ones(paint.shape, np.float32)
    for y, x in zip(ys[m], xs[m]):
        p, j, dist = kd.find(pos[y, x])
        f[y, x] = 1 - kp[j] * max(0.0, 1 - dist / w)
    print("SEAM_SHADE edges", len(keep), "points", len(pts), "texels", int((f < 1).sum()))
    return f


def groove_ink(pos, paint, col):
    """GROOVE_INK=dict(file, lines, w, k, reach, rgb) (Cybercab): a prep seam groove inside one part (the hood's:
    the hood stays on the body) drawn on the skin as an even line along the prep's own seam path (`file` in TMP,
    `lines` its polylines, metres, prep frame = pre-centre / K). The groove's faces are 5 mm wide, under a texel
    (5.8 mm), so their dark material and the groove's baked AO on the paint beside it drew a ragged line, 2-6 mm off
    the path and of uneven width. Texels within `reach` (grid) of the path, paint or the groove's material colour
    `rgb`, take the paint from beyond reach round them (fill), then every texel within `w` (grid) darkens to 1 - k at
    the path. pos: pre-centre texel positions. -> (factor H x W, fill H x W)."""
    from mathutils.kdtree import KDTree
    gi = C["GROOVE_INK"]
    src = json.load(open(os.path.join(TMP, gi["file"]), encoding="utf-8"))
    pts = []
    for name in gi["lines"]:
        p = np.array(src[name], float) * pv.K
        for a, b in zip(p[:-1], p[1:]):
            pts.append(a + (b - a) * np.linspace(0, 1, 2 + int(np.linalg.norm(b - a) / 0.001))[:, None])
    pts = np.concatenate(pts)
    kd = KDTree(len(pts))
    for i, p in enumerate(pts):
        kd.insert(p, i)
    kd.balance()
    lo, hi = pts.min(0) - gi["reach"], pts.max(0) + gi["reach"]
    ys, xs = np.nonzero((pos > lo).all(-1) & (pos < hi).all(-1))
    d = np.array([kd.find(pos[y, x])[2] for y, x in zip(ys, xs)])
    groove = np.abs(col[ys, xs] - np.array(gi["rgb"]) / 255).max(1) < 0.03
    f = np.ones(paint.shape, np.float32)
    fill = np.zeros(paint.shape, bool)
    g = (d < gi["reach"]) & (groove | paint[ys, xs])
    fill[ys[g], xs[g]] = True
    near = d < gi["w"]
    f[ys[near], xs[near]] = 1 - gi["k"] * (1 - d[near] / gi["w"])
    print("GROOVE_INK points", len(pts), "filled", int(fill.sum()), "inked", int(near.sum()))
    return f, fill


def chart_ramp(anchors, n=32):
    """official_ramp for a paint with no design-studio render (PAINT_CHART; Roadster: the 2013 colour chart's 120 px
    cars): its (dark, median, bright) sRGB, the chart's 5-15 %, 40-60 % and 85-95 % luminance bands, at quantiles 0.10,
    0.50, 0.90, linear between and on past them to the ends (clipped); 0..1 like official_ramp."""
    xp = (np.arange(n) + 0.5) / n
    d, m, b = (np.array(c, float) / 255 for c in anchors)
    lo, hi = m + (d - m) * (0.5 - xp[:, None]) / 0.4, m + (b - m) * (xp[:, None] - 0.5) / 0.4
    return np.clip(np.where(xp[:, None] < 0.5, lo, hi), 0, 1)


def mask_paint_guard(near, paint, f):
    """MASK_PAINT_GUARD (Cybercab): mask texels in Head / Tail whose f x f block of skin texels is paint anywhere (the
    skin's alpha flag: the paint, and GROOVE_INK's paint-filled grooves), into the nearest guard zone of the same end
    (Head: GuardLH / RH, Tail: GuardLT / RT; the same part's condition, BaseVehicle.java doOtherBodyWorkDamage
    EngineDoor 0, 3, 11 / TruckBed 4, 7, 15, so only the tint changes). The zones follow the faces' material, the skin
    does not everywhere: GROOVE_INK fills trim grooves and slivers along the paint with the paint (the nose lip under
    the bonnet, 66 cm2), whose Head texels drew the damage shell untinted there, green-grey on the gold
    (vehicle_multiuv.frag frontAlpha / tailAlpha -> noTintAlpha). Each texel takes its nearest guard texel by 4-way
    growth (ties: up, down, left, right), else the right-hand guard."""
    H, W = near.shape
    share = paint.reshape(H, f, W, f).any((1, 3))
    out = near.copy()
    for zone, guards in (("Head", ("GuardLH", "GuardRH")), ("Tail", ("GuardLT", "GuardRT"))):
        bad = (near == ZN.index(zone)) & share
        if not bad.any():
            continue
        gi = [ZN.index(g) for g in guards]
        lab = np.where(np.isin(near, gi), near, -1)
        todo = bad.copy()
        for _ in range(64):
            if not todo.any():
                break
            grown = lab.copy()
            for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                sh = np.full_like(lab, -1)
                sh[max(dy, 0):H + min(dy, 0), max(dx, 0):W + min(dx, 0)] = \
                    lab[max(-dy, 0):H + min(-dy, 0), max(-dx, 0):W + min(-dx, 0)]
                take = (grown < 0) & (sh >= 0)
                grown[take] = sh[take]
            hit = todo & (grown >= 0)
            out[hit] = grown[hit]
            todo &= ~hit
            lab = grown
        out[todo] = gi[1]
        print(f"MASK_PAINT_GUARD {zone}: {int(bad.sum())} texels over paint to {'/'.join(guards)}")
    return out


def textures(car, c, shift=0.0):
    zone_rgb = np.array([pv.Z[z] for z in ZN], float)
    aux = np.stack([c["paint"].astype(float), (c["lamp"] > 0).astype(float), (c["lamp"] == 2).astype(float)], 1)
    fz = pv.face_centres(car)
    hgt = np.repeat(((fz[:, 2] - fz[:, 2].min()) / np.ptp(fz[:, 2]))[:, None], 3, 1)    # 0 at the lowest face, 1 at the roof
    if C.get("HGT_CORNER"):      # per corner instead: one height per face drew a big flat panel's triangles as steps
        lv = np.empty(len(car.data.loops), np.int64)
        car.data.loops.foreach_get("vertex_index", lv)
        hgt = np.repeat(((pv.mesh_co(car)[lv, 2] - fz[:, 2].min()) / np.ptp(fz[:, 2]))[:, None], 3, 1)
    mzone = c["zone"] if "mask_zone" not in c else np.where(c["mask_zone"] >= 0, c["mask_zone"], c["zone"])
    layers = {"col": c["rgb"], "zone": zone_rgb[mzone], "aux": aux, "hgt": hgt,
              "badge": np.repeat(np.where(c["mat"] == "badge_chrome", 1.0, np.where(
                  c["mat"] == (INK or {}).get("mat"), 0.85, np.where(c["mat"] == "badge_etch", 0.62,
                                                                     0.5 * (c["badge"] | (c["area"] > 0)))))[:, None], 3, 1)}
    if c["rail"].any():
        layers["rail"] = np.repeat(c["rail"][:, None], 3, 1)
    if c["tone"][:, 0].any():
        layers["tone"] = c["tone"]
    if C.get("SEAM_SHADE") or C.get("RECESS") or C.get("GROOVE_INK") or C.get("LIP_SHADE"):   # each corner's position
        co = pv.mesh_co(car)
        lo_, span = co.min(0), np.ptp(co, 0)
        lv = np.empty(len(car.data.loops), np.int64)
        car.data.loops.foreach_get("vertex_index", lv)
        layers["pos"] = (co[lv] - lo_) / span
    if C.get("RECESS"):
        layers["recess"] = np.repeat(c["recess"][:, None].astype(float), 3, 1)
    if LAMPS.get("lit_rgb"):
        lc = np.where((c["lamp"] == 2)[:, None], np.array(LIGHT_RGB["tail"]), np.array(LIGHT_RGB["head"])).astype(float)
        for m_, rgb in LAMPS["lit_rgb"].items():
            lc[c["mat"] == m_] = rgb
        layers["lrgb"] = lc / 255
    b = bake(car, layers)
    col, zon, aux, ao = b["col"][..., :3], b["zone"][..., :3], b["aux"][..., :3], b["ao"][..., 0]
    nrm = b["nrm"][..., :3] * 2 - 1
    nz = nrm[..., 2]
    paint = aux[..., 0] > 0.5
    pos = b["pos"][..., :3] * span + lo_ if "pos" in b else None
    seam = seam_shade(car, c, pos, paint) if C.get("SEAM_SHADE") else None
    rec = recess(pos + shift, paint & (b["recess"][..., 0] > 0.5)) if "recess" in b else None
    gink, gfill = groove_ink(pos + shift, paint, col) if C.get("GROOVE_INK") else (None, None)
    lips = lip_shade(car, c, pos, paint, nrm) if C.get("LIP_SHADE") else None
    # badges flat: their strokes overlap at the joints, coplanar faces whose AO rays start on each other (dark specks)
    shade = np.where(b["badge"][..., 0] > 0.25, 1.0, 0.55 + 0.45 * ao)
    chrome = b["badge"][..., 0] > 0.75
    # paint: the source is one flat colour, so its shape comes from the baked normal (up-facing a little brighter)
    # and the height (the lower body reflects the ground) times AO (the seams); the quantile picks the official
    # render's paint colour there (official_ramp), then CAL / GAIN
    lit = 0.55 + 0.45 * ao
    q = (PAINT_Q[0] + PAINT_Q[1] * np.clip((nz + 0.3) / 1.2, 0, 1) + PAINT_Q[2] * b["hgt"][..., 0]) * lit
    # AO samples are noisy and the ramp is steep in places: blurred inside the paint (about 6 px of 2048), else flat
    # panels came out speckled
    # UV_FILL_TONE (with UV_FILL): the blur and the percentiles below read only the texels the bake itself wrote
    # (bake()'s "baked"), so UV_FILL's filled and grown texels leave every baked texel and the paint's quantiles as
    # they were (the grown margin had shifted the percentiles: Cybertruck p5 / p95 up to 34 levels); a filled texel
    # with no baked paint near keeps its own tone
    keep = paint & (b["baked"][..., 0] > 0.5) if C.get("UV_FILL_TONE") and "baked" in b else paint
    pm = keep.astype(np.float32)
    # PAINT_BLUR (default 3 -> +-6 px @2048): optional box_blur radius so a uv=2 repack at ~2x texel density keeps
    # uv=1's physical AO-denoising radius on narrow panels next to dark seams (cars that omit it stay bit-identical)
    br = int(C.get("PAINT_BLUR", 3))
    den = np.maximum(pv.box_blur(pv.box_blur(pm, br), br), 1e-6)
    qb = pv.box_blur(pv.box_blur(q * pm, br), br) / den
    if keep is not paint:
        qb = np.where(keep | (den > 0.05), qb, q)
    q, qk = qb[paint], qb[keep]
    # spread: a monotone remap of q's percentiles onto PAINT_TARGET; equal q stay equal (no texel-rank ties)
    # (a car may set its own: stainless reads dark on its flanks and bright on top in the official renders)
    pc, tg = zip(*C.get("PAINT_TARGET", PAINT_TARGET))
    ends = C.get("PAINT_ENDS", PAINT_ENDS)
    # the q values mapped onto them follow the UV layout (each texel weighs the same): a car whose UVs were re-laid
    # (uv 2) pins the old layout's in PAINT_ANCHORS so its tones stay; the build prints this layout's for that
    auto = [float(qk.min()), *map(float, np.percentile(qk, pc)), float(qk.max())]
    print("PAINT_ANCHORS (this layout)", tuple(round(v, 5) for v in auto))
    q = np.interp(q, C.get("PAINT_ANCHORS") or auto, [ends[0], *tg, ends[1]])
    if "rail" in b:                        # RAIL: the median tone
        q += (dict(PAINT_TARGET)[50] - q) * b["rail"][..., 0][paint]
    if "tone" in b:                        # PAINT_OVER tone: that quantile of the paint's tones
        q += (np.interp(b["tone"][..., 1][paint] * 100, pc, tg) - q) * b["tone"][..., 0][paint]
    # skin alpha 254 marks the paint for the shader's sheen (MinidoracatTesla_vehicle.frag): vanilla reads alpha only
    # as "1 - a of the paint tint" (vehicle_multiuv.frag:144), so the paint takes 1/255 of the tint, under a level
    badge = b["badge"][..., 0] > 0.25
    etch = (b["badge"][..., 0] > 0.56) & (b["badge"][..., 0] < 0.7) & bool(C.get("CERBERUS"))
    ink = (b["badge"][..., 0] > 0.8) & (b["badge"][..., 0] < 0.9) & bool(INK)
    hsvs = {}
    for p, code in pv.PAINTS:
        # the finish flag: per paint where the car sets one (PAINT_ALPHAS: 253 stainless, 252 satin film)
        pa = C["PAINT_ALPHAS"].get(p, C["PAINT_ALPHA_DEFAULT"]) / 255 if C.get("PAINT_ALPHAS") else PAINT_ALPHA
        alpha = np.where((paint if gfill is None else paint | gfill) & ~badge, pa, 1.0)[..., None]
        if lips is not None:               # LIP_SHADE: the lip hides the sky, so no paint flag (no sky sheen): the sheen,
            alpha[lips < 0.999] = 1.0      # added over the shade, lit the ledge's ragged up-facing faces (light specks)
        ramp = pv.official_ramp(code) if code else chart_ramp(C["PAINT_CHART"][p]) if C.get("PAINT_CHART") else \
            pv.film_ramp(C["FILMS"][p], mix=C.get("FILM_MIX", {}).get(p))
        xp = (np.arange(len(ramp)) + 0.5) / len(ramp)
        a_, b_ = (np.array(t, np.float32) for t in pv.CAL[p])
        s = col * shade[..., None]
        if C.get("RAMP_SPLIT"):
            # the official ramp's low bins are the lower doors reflecting the studio floor (greyed paint) and its top
            # bins the white highlights; a per-channel CAL tinted those grey parts (Ultra Red's lower doors grey-green,
            # Deep Blue's pink: user 2026-11-01). Each bin = c x the most saturated bin's colour at the bin's value +
            # (1 - c) x grey of that value (c = its saturation over that bin's); CAL `a` acts on the colour part, its
            # channel mean on the grey part, so the paint hue stays one hue from sill to roof
            v = ramp.max(1, keepdims=True)
            sat = (ramp.max(1) - ramp.min(1)) / np.maximum(ramp.max(1), 1e-6)
            k = int(np.argmax(sat))
            c = np.clip(sat / max(sat[k], 1e-6), 0, 1)[:, None]
            ramp = c * a_ * ramp[k] / v[k] * v + (1 - c) * a_.mean() * v
            a_ = np.ones(3, np.float32)
        s[paint] = np.clip(a_ * np.stack([np.interp(q, xp, ramp[:, i]) for i in range(3)], -1) / pv.GAIN + b_, 0, 1)
        if seam is not None:
            s[paint] *= seam[paint][:, None]
        if gink is not None:               # GROOVE_INK: its band takes the paint beyond it (a band in its own UV
            pm_ = (paint & ~gfill).astype(np.float32)   # island: the median paint), then the line
            den_ = pv.box_blur(pm_, 6)
            got = np.stack([pv.box_blur(s[..., i] * pm_, 6) for i in range(3)], -1) / np.maximum(den_, 1e-6)[..., None]
            s[gfill] = np.where((den_ > 0.05)[..., None], got, np.median(s[keep], 0))[gfill]
            s[paint | gfill] *= gink[paint | gfill][:, None]
        # (CHROME_RGB: one chrome on every paint, Model X's T on its black nose band; else light on dark paints)
        s[chrome] = np.array(C.get("CHROME_RGB") or CHROME[int(np.median(s[paint].max(-1)) >= 0.55)]) / 255
        if INK:                            # BADGE_INK (Model Y L): its badge light on a dark paint, dark on a light
            s[ink] = np.array(INK["rgb"][p in INK["dark_on"]]) / 255
        s[etch] = np.median(s[keep], 0) * 0.78     # etched into the steel (and seen through a film): a shade darker
        if (C.get("SEAM_LINE") or {}).get("tone"):  # the seam lines' spot (seam_lines): 3 x 3 texels of 512 round it
            r_, c_ = (int(v * SKIN) for v in SEAM_SPOT[::-1])
            h = 3 * SKIN // MASK // 2
            s[r_ - h:r_ + h, c_ - h:c_ + h] = np.median(s[keep], 0) * C["SEAM_LINE"]["tone"]
        skin = np.clip(s, 0, 1)
        if rec is not None:                # (after the medians above and the damage tint below: the paint's own)
            skin[paint] *= rec[paint][:, None]
        if lips is not None:               # LIP_SHADE: likewise
            skin[paint] *= lips[paint][:, None]
        skin = np.concatenate([skin, alpha], -1)
        pv.cabin_corners(skin)              # the cabin's colour under Viewpoint (pzveh CABIN_UV0_RGB)
        pv.save_png(skin, os.path.join(pv.TEX_DIR, f"{pv.NAME}_{p}.png"), p)
        # setColorHSV for the damage overlays: the shader gives Veh_Damage* texels the paint hue and S / V offsets
        # (vehicle_common.frag.glsl:6-15); their median S 0.03, V 0.45 should land on this skin's median paint
        h_, s_, v_ = colorsys.rgb_to_hsv(*map(float, np.median(s[keep], 0)))
        hsvs[p] = (round(h_, 3), round(min(1.0, s_ + 0.47), 3), round(min(1.0, v_ + 0.05), 3))
    paint_hsv(hsvs)
    f = SKIN // MASK
    zc = zon[f // 2::f, f // 2::f]
    near = np.argmin(((zc[:, :, None, :] - zone_rgb[None, None]) ** 2).sum(-1), -1)   # snap: exact zone colours
    if C.get("MASK_PAINT_GUARD"):       # the skin's paint flag: the paint and GROOVE_INK's paint-filled grooves
        near = mask_paint_guard(near, paint if gfill is None else paint | gfill, f)
    m = np.concatenate([zone_rgb[near], np.ones(near.shape + (1,))], -1)
    pv.save_png(m, os.path.join(pv.TEX_DIR, pv.NAME + "_mask.png"), "mask")
    lx = aux[f // 2::f, f // 2::f]
    lamp = lx[..., 1] > 0.5
    # LAMPS lit_rgb {material: rgb} (Semi): those lamps' own lit colour (the amber marker lights) over LIGHT_RGB's
    lrgb = b["lrgb"][f // 2::f, f // 2::f, :3] if "lrgb" in b else np.where(
        (lx[..., 2] > 0.5)[..., None], np.array(LIGHT_RGB["tail"]) / 255, np.array(LIGHT_RGB["head"]) / 255)
    pv.save_png(np.concatenate([lrgb * lamp[..., None], lamp[..., None].astype(float)], -1),
                os.path.join(pv.TEX_DIR, pv.NAME + "_lights.png"), "lights")
    print("TEX zones px", {ZN[k]: int((near == k).sum()) for k in np.unique(near)}, "AO median paint",
          float(np.median(ao[paint])))


# ---------------------------------------------------------------- build

def zones(car, names, sizes, shift=None, heads=True):
    """classify, the mesh split where the mask zone changes (split_zone_edges), classify again, END_ZONES /
    LAMP_ZONES / WORDMARK's zones. shift: the mesh is centred by it (stage_build's head_cut pass): classified in the
    source's coordinates, its vertices put back as they were. heads: classify's."""
    def in_source(fn):
        if shift is None:
            return fn()
        co = pv.mesh_co(car)
        pv.set_co(car, co + shift)
        try:
            return fn()
        finally:
            pv.set_co(car, co)
    c = in_source(lambda: classify(car, names, sizes, heads))
    # and the CARBON border: crisp, not texel steps; SPLIT_COLOURS (Model X: its body is one mesh in several materials,
    # so the paint / black trim borders ran through UV islands as texel steps, blurred at 512, user 2026-11-01) every
    # skin colour border too
    key = c["zone"] * 2 + c["carbon"]
    if LAMPS.get("areas"):                  # (Model S) the lamp areas' colour borders too
        key = key * (len(LAMPS["areas"]) + 1) + c["area"]
    if C.get("SPLIT_COLOURS"):
        key = key * len(c["rgb"]) + np.unique(np.c_[c["rgb"], c["paint"]], axis=0, return_inverse=True)[1].ravel()
    split_zone_edges(car, key, every=bool(C.get("SPLIT_COLOURS")))
    c = in_source(lambda: classify(car, names, sizes, heads))  # same faces, new vertex split
    if C.get("END_ZONES"):
        in_source(lambda: end_zones(car, c))
    elif C.get("LAMP_ZONES"):              # (Cybercab: HEAD_TAIL put its lamps' housings in Head / Tail)
        in_source(lambda: lamp_zones(car, c, C["LAMP_ZONES"]))
    if C.get("WORDMARK"):                  # (Cybercab) its wordmarks stay black when hit (user 2026-11-16, the lids'
        # black trim): in the mask only (lamp_zones' way), the WORDMARK zone; their faces and UV1 keep their part's
        mz = c.get("mask_zone", np.full(len(c["zone"]), -1))
        mz[[str(o).startswith("Badge_WORD_") for o in c["obj"]]] = ZN.index(C["WORDMARK"]["zone"])
        c["mask_zone"] = mz
    return c


def stage_build():
    os.makedirs(TMP, exist_ok=True)
    car, names, wheels, tire, rear = load_source()
    sizes = edit(car, names)
    # head_cut (Model Y L): its head_boxes after the cut, and not before: their faces' new zone borders would split
    # UV islands and the packing (the skins) would change with them
    c = zones(car, names, sizes, heads=not LAMPS.get("head_cut"))
    # centre the bbox (mesh centre == model offset == centerOfMassOffset, vanilla convention)
    co = pv.mesh_co(car)
    ctr = (co.min(0) + co.max(0)) / 2
    zmid = float(ctr[2])
    shift = np.array([0.0, ctr[1], zmid])
    pv.set_co(car, co - shift)
    # head_cut before_unwrap (Model Y L uv=2): run the cut and second zones() before unwrap() so head_boxes split into
    # own UV islands instead of sharing islands with Head across a 0 px border; without it, behaviour is unchanged
    hc_pre = bool(LAMPS.get("head_cut") and LAMPS["head_cut"].get("before_unwrap"))
    if hc_pre:
        head_cut(car)
        c = zones(car, names, sizes, shift)
    unwrap(car, c["obj"], np.isin(c["zone"], [ZN.index("StopL"), ZN.index("StopR")]) if C.get("STOP_UV_SCALE") else None,
           c=c)
    if LAMPS.get("head_cut") and not hc_pre:   # (Model Y L uv=1) after the packing: new faces, so classified anew
        head_cut(car)
        c = zones(car, names, sizes, shift)
    textures(car, c, shift)
    if C.get("UV_HOLD_MOVE"):
        hold_move(car, shift)
    # UV1: vanilla ModernCar's damage layout (damage_uv1); glass faces + 2 + 2 x pane (the frag's glass class and
    # GLASS_ZONE[])
    me = car.data
    me.attributes.new("liner", "BOOLEAN", "FACE")      # geometry() / soup() read it; nothing is liner here
    pv.damage_uv1(car, np.array(ZN, object)[c["zone"]])
    lt = np.array([p.loop_total for p in me.polygons])
    u1 = np.empty(len(me.loops) * 2)
    me.uv_layers["UV1"].data.foreach_get("uv", u1)
    u1 = u1.reshape(-1, 2)
    lp = np.repeat(c["pane"], lt)
    # the frag indexes GLASS_SHUT[3] with it: past 2 reads off the array, with no error anywhere
    assert 0 <= C.get("GLASS_SHADE", 0) <= 2, "GLASS_SHADE: 0-2 (MinidoracatTesla_vehicle.frag GLASS_SHUT[3])"
    u1[lp >= 0, 0] += pv.GLASS_UV1_SHIFT + 2 * lp[lp >= 0] + pv.GLASS_TINT_U * C.get("GLASS_SHADE", 0)
    me.uv_layers["UV1"].data.foreach_set("uv", u1.ravel())
    # vehicle script geometry block
    fc = pv.face_centres(car)
    corner = (c["lamp"] == 2) & (c["part"] == 0) & (fc[:, 0] < 0) \
        & ~np.isin(c["obj"], [LAMPS["blade"], *LAMPS.get("blade_lit", ())[:1]])   # blade_lit: as before it
    sc_ = fc[corner]
    o = sc_[np.argsort(sc_[:, 0])[: max(1, len(sc_) // 5)]].mean(0)      # outboard end of the left corner lamp
    wl = [(sx, yc - ctr[1], zc, xo) for sx, yc, zc, xo in wheels]
    port = (C["PORT"][0] - ctr[1], C["PORT"][1]) if C.get("PORT") else (float(o[1]), float(o[2] + zmid))
    areas, extra = [], []
    if BED_TUB:          # the bed's flanks (ContainerAccess.Vault: reached from the side with the tonneau open)
        (by0, by1) = BED_TUB["y"]
        areas.append(("BedSide", (by0 + by1) / 2 - ctr[1], by0 - by1))
    half_len = np.ptp(co[:, 1]) / 2
    for lp_, (lx, ly) in C.get("LIGHTS", {}).items():   # light spots in half extents (IsoGameCharacter.java:17302)
        if ly == "bed":
            ly = ((sum(BED_TUB["y"]) / 2) - ctr[1]) / half_len
        extra += [f"        part {lp_}", "        {", "            table light", "            {",
                  f"                xOffset = {lx:.4f},", f"                yOffset = {ly:.4f},", "            }", "        }"]
    g = pv.geometry(car, zmid, wl, tire[0], tire[1], BELT_Z, tuple(y - ctr[1] for y in DOOR_Y), port, areas, extra,
                    rear)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(TMP, "skf_whole.blend"))
    g |= {"centre_y": float(ctr[1]), "zmid": zmid, "tris": pieces(car, c, shift)}
    g["tris"]["Wheel"] = pv.stage_wheel(*tire)
    if rear:            # TIRE_AXLES: the rear tyre on the front's rim; WHEEL_RIM_REAR (Roadster's 16" / 17"): its own,
        # that fraction of the rear tyre's radius
        rim = C["WHEEL_RIM_REAR"] * rear[0] if C.get("WHEEL_RIM_REAR") else pv.WHEEL_RIM * tire[0]
        g["tris"]["WheelRear"] = pv.stage_wheel(*rear, rim=rim, tag="Rear")
    if C.get("PHYS"):   # (Semi) each drive axle one model: its tyres at PHYS axle (metres from the centre line)
        g["tris"]["WheelAxle"] = pv.stage_wheel(*tire, tag="Axle", axle=[x * K for x in C["PHYS"]["axle"]])
    g["tris"]["Detail"] = stage_detail(float(ctr[1]))
    json.dump(g, open(os.path.join(TMP, "geometry.json"), "w"), indent=1)
    if C.get("ARMOR"):    # last: it opens the doors blend (armor.Car)
        import armor
        g["tris"]["Armor"] = armor.build(zmid, float(ctr[1]))
        json.dump(g, open(os.path.join(TMP, "geometry.json"), "w"), indent=1)
    if C.get("ROOF_RACK"):    # after it: the doors blend again (roofrack.py, armor.Car)
        import roofrack
        g["tris"].update(roofrack.build(zmid, float(ctr[1])))
        json.dump(g, open(os.path.join(TMP, "geometry.json"), "w"), indent=1)
    print("GEOMETRY", json.dumps(g))


def script_cy():
    """The body's centring along y (stage_build's ctr[1]) read back from its vehicle script: pzveh.geometry writes the
    front passengers at z = ((front + B pillar) / 2 - SEAT back - cy) / S, 4 decimals (cy +-0.0002), plus SEAT at's
    y shift (Semi)."""
    text = open(os.path.join(pv.MEDIA, "scripts", "vehicles", pv.NAME + ".txt"), encoding="utf-8").read()
    m = re.search(r"passenger FrontLeft\s*\{.*?position inside\s*\{\s*offset = \S+ \S+ (\S+),", text, re.S)
    dy = pv.SEAT.get("at", {}).get("FrontLeft", (0, 0))[1]
    return (DOOR_Y[0] + DOOR_Y[1]) / 2 - pv.SEAT["back"][0] + dy - float(m.group(1)) * pv.S


def stage_detail(cy=None):
    """The cabin detail model and the shared detail texture (cabin.detail_mesh; drawn only under Viewpoint, models.md
    8), from the car's config and its built body: cy as stage_build has it, else script_cy (a car whose source is not
    on this machine). Checks the coarse furniture it rebuilds lies on the body FBX's cabin (that cy, the config
    unchanged since the body was built). -> its triangles."""
    from mathutils.kdtree import KDTree
    cy = script_cy() if cy is None else cy
    opening = dict(y=tuple(y - cy for y in DOOR_Y))
    (bv, bt, bu), = pv.read_fbx(os.path.join(pv.VEH_DIR, pv.NAME + ".fbx"))
    cabin_v = np.unique(bt[(bu.reshape(-1, 3) < pv.CABIN_UV1_U / 2).all(1)])
    kd = KDTree(len(cabin_v))
    for k, i in enumerate(cabin_v):
        kd.insert(bv[i], k)
    kd.balance()
    coarse = []
    cab.furniture(lambda v, f, c, **_: coarse.append(np.asarray(v, float)), opening)
    off = np.array([kd.find(p)[2] for p in np.concatenate(coarse)])
    print(f"DETAIL cy {cy:.5f}: coarse furniture off the body's cabin max {off.max() * 1000:.3f} mm")
    if off.max() > 2e-4:
        raise SystemExit(f"{pv.NAME}: the furniture rebuilt is {off.max() * 1000:.1f} mm off the body FBX's cabin: cy or "
                         "the cars/ config changed since the body was built (rebuild the car)")
    # the windscreen: the body glass (no door shell bit) of pane WinT (classify's name for the front pane; UV1 u =
    # GLASS_UV1_SHIFT + 2 x pane + damage u)
    (gv, gt, gu), = pv.read_fbx(os.path.join(pv.VEH_DIR, pv.NAME + "_Glass.fbx"))
    pane = np.mod(gu.reshape(-1, 3)[:, 0] - pv.GLASS_UV1_SHIFT, pv.GLASS_TINT_U) // 2
    ob = cab.detail_mesh(opening, (gv, gt[pane == GLASS_ZONES.index("WinT")]), (bv, bt))
    pv.detail_texture()
    pv.export_fbx(ob, os.path.join(pv.VEH_DIR, pv.NAME + "_Detail.fbx"))
    return len(ob.data.polygons)



def two_sided(P, attr_of):
    """Triangles (N x 3 x 3 points), both faces on their own vertices; attr_of(normals N x 3) -> N x 3 x 7."""
    n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    V = np.concatenate([P.reshape(-1, 3), P[:, [0, 2, 1]].reshape(-1, 3)])
    return V, np.arange(len(V)).reshape(-1, 3), np.concatenate([attr_of(n), attr_of(-n)])


def corners(attr, n):
    """Per-face attribute rows (N x 7 or 7) with normals n on all three corners."""
    a = np.broadcast_to(attr, (len(n), 7))[:, None].repeat(3, 1).copy()
    a[..., 4:] = n[:, None]
    return a


def slab_seam_dark(V, tri, others, a, dark, glass_bvh, tol, reach):
    """SLAB_SEAM_DARK (tol, reach; optional, Cybercab doors): pv.slab's edge strips (the last 2 x boundary-edge rows of
    a) on a seam, not the door's rim, and within reach of the glass take dark's colour. tri: slab's skin (the paint);
    others: the whole door outside (paint and trim, outer_extra). The trim has no inner panel, so slab gives every
    paint / trim seam a DOOR_T-deep strip; the one under the window's belt took the paint beside it and ran 2-3 cm in
    past the glass foot, a light line seen through the glass from the front three-quarters. A seam: a face of others,
    sharing no vertex with the edge, within tol of the edge's middle and out past it (or on it); a rim has only its
    own face's side behind it. The strips stay (dropped, the slab's hollow under the belt trim showed through from
    the cabin), and away from the glass keep the paint: along the door's edges the seam strip by the groove's trim
    half is the jamb face seen with the door open."""
    from mathutils.bvhtree import BVHTree
    ed = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
    third = np.concatenate([tri[:, 2], tri[:, 0], tri[:, 1]])
    _, inv, cnt = np.unique(np.sort(ed, 1), axis=0, return_inverse=True, return_counts=True)
    bnd = cnt[inv.ravel()] == 1                      # as pv.slab (by vertex index), same order
    e, th = ed[bnd], third[bnd]
    bvh = BVHTree.FromPolygons([Vector(p) for p in V], others.tolist())
    seam = np.zeros(len(e), bool)
    near = np.zeros(len(e), bool)
    for j, ((i0, i1), k) in enumerate(zip(e, th)):
        m = (V[i0] + V[i1]) / 2
        near[j] = glass_bvh.find_nearest(Vector(m), reach)[0] is not None
        d = V[i1] - V[i0]
        w = m - V[k]
        out = w - d * (w @ d) / max(d @ d, 1e-18)
        out /= max(np.linalg.norm(out), 1e-12)
        for co, _, f, dd in bvh.find_nearest_range(Vector(m), tol):
            if i0 in others[f] or i1 in others[f]:
                continue
            if dd < tol * 0.03 or (np.array(co) - m) @ out > 0.3 * dd:
                seam[j] = True
                break
    nb = len(e)
    pick = np.where(seam & near)[0]
    rows = len(a) - 2 * nb + np.concatenate([pick, nb + pick])
    a[rows, :, :4] = dark[:4]
    print(f"SLAB_SEAM_DARK {nb} edge strips: {int(seam.sum())} on seams, {int(near.sum())} by the glass, {len(pick)} dark")
    return a


def slab_skin_normals(V, tri, att, a, by_pos=False):
    """SLAB_SKIN_NORMALS (optional, Cybercab doors): pv.slab's edge strips (the last 2 x boundary-edge rows of a) that
    kept the paint take the skin's corner normals (each outer corner its own, the inner twin its outer's), not the
    strip's flat one. The game's depth across a door is coarse: on the open door's foot the strips just behind the
    skin won pixels from it, lit along their own normal as light gold dots (p09 P4: 23 of 38 a rim strip's, the rest
    the seam strips'; their colour is already the skin's, pv.slab pull_in). Edges as pv.slab (same order)."""
    ed = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
    en = np.concatenate([att[:, [0, 1], 4:], att[:, [1, 2], 4:], att[:, [2, 0], 4:]])
    und = np.sort(np.unique(np.round(V, 6), axis=0, return_inverse=True)[1].ravel()[ed] if by_pos else ed, 1)
    _, inv, cnt = np.unique(und, axis=0, return_inverse=True, return_counts=True)
    bnd = cnt[inv.ravel()] == 1
    na, nb_ = en[bnd, 0], en[bnd, 1]
    nb = len(na)
    s0 = len(a) - 2 * nb
    st = np.concatenate([np.stack([nb_, na, na], 1), np.stack([nb_, na, nb_], 1)])   # pv.slab's st: (b, a, a'), (b, a', b')
    paint = uv1_class(a[s0:]) == 0
    a[s0:][paint, :, 4:] = st[paint]
    print(f"SLAB_SKIN_NORMALS {int(paint.sum())} of {2 * nb} edge strip triangles")
    return a


def slab_shut_seen(V, T, two, P, t, own, a, nb, pub, top, n=32, amin=2.0, band=0.1, run_min=0.1):
    """SLAB_SHUT_SEEN (optional, p09 S1): pv.slab's edge strips (the last 2 x nb rows of t / a)
    keep their published colours, pub's rows (the slab with the centred belt, before the belt in V's frame: mostly the
    liner's), unless only an open door shows them: those the game's camera sees with every door shut (through the
    glass, paint strips put light bars under the rear window and on the far door's front edge), and those no camera
    sees at all, shut in the slab (a seam inside the skin: its strip's inner edge on the inner panel, a dashed light
    line along the open door card; Roadster). Seen shut: from one of n azimuths round the car, 30 degrees down, that
    the strip faces, at least amin px^2 of it at 182.8 px a unit (the eight shut views p09 S1 was checked on), by rays
    from a grid of points on it (about 1 cm apart, 4 across) that leave without meeting a face the camera sees: of T
    (the car's opaque faces, all doors shut; `two`: those with a reversed copy, the liner's or a door's inner panel,
    hide from both sides) or of the piece's own slab (P, t). Faces turned away are culled, the glass hides nothing. A
    strip seen only as a sliver through a panel gap (a few px of the gap's dotted line) still takes the paint: with
    any ray counted, few jambs were left to paint (the gaps show most of them). Shut in: no ray over the hemisphere
    the strip faces leaves `own` (the piece's opaque faces, over P) from 3 x 3 points on it. Also kept: strips reaching
    within `band` under the belt `top` (the window channel's notches: a dashed box on the Model X's open front door
    card), strips facing up (a step in the outline: a light slash over the Roadster's open door card), and paint runs
    (strips joined end to end) shorter than run_min (light blocks between liner strips; 0.2 drops the Cybertruck's
    rear door foot)."""
    bvh, ob = bvh_of([(V, T), (P, t)]), bvh_of([(P, own)])
    s = t[len(t) - 2 * nb:]
    b, a0, a1, b1 = P[s[:nb, 0]], P[s[:nb, 1]], P[s[:nb, 2]], P[s[nb:, 2]]    # (b, a, a') and (b, a', b')
    f = np.array([0.1, 0.5, 0.9])
    u, w = [x.ravel()[None, :, None] for x in np.meshgrid(f, f)]
    pts = (1 - w) * ((1 - u) * a0[:, None] + u * b[:, None]) + w * ((1 - u) * a1[:, None] + u * b1[:, None])
    nrm = np.cross(a0 - b, a1 - b)
    nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-12)
    el, az = math.radians(30), np.radians(np.arange(n) * 360 / n)
    D = np.column_stack([np.sin(az) * math.cos(el), np.cos(az) * math.cos(el), np.full(n, math.sin(el))])
    k = np.arange(64) + 0.5                          # 64 directions round the sphere (Fibonacci)
    z, ph = 1 - 2 * k / 64, math.pi * (1 + 5 ** 0.5) * k
    S = np.column_stack([np.sqrt(1 - z * z) * np.cos(ph), np.sqrt(1 - z * z) * np.sin(ph), z])

    def leaves(o, d):
        o, d = Vector(o + d * 1e-3), Vector(d)
        while True:
            hit, hn, f, _ = bvh.ray_cast(o, d)
            if hit is None:
                return True
            if hn.dot(d) > 0 or f < len(T) and two[f]:
                return False
            o = hit + d * 1e-4
    span, deep = np.linalg.norm(b - a0, axis=1), np.linalg.norm(a1 - a0, axis=1)
    seen = np.zeros(nb, bool)
    for j in range(nb):
        nu = int(np.clip(np.ceil(span[j] / 0.01), 2, 8))
        uu, ww = [x.ravel()[:, None] for x in np.meshgrid((np.arange(nu) + 0.5) / nu, (np.arange(4) + 0.5) / 4)]
        pj = (1 - ww) * ((1 - uu) * a0[j] + uu * b[j]) + ww * ((1 - uu) * a1[j] + uu * b1[j])
        cell = span[j] * deep[j] / (4 * nu) * 182.8 ** 2      # px^2 at the game's default zoom (182.8 px a unit)
        seen[j] = any(sum(leaves(p, d) for p in pj) * cell * (d @ nrm[j]) >= amin for d in D[D @ nrm[j] > 0])
    shut_in = np.array([not any(ob.ray_cast(Vector(p + d * 1e-3), Vector(d))[0] is None
                                for d in S[S @ nrm[j] > 0] for p in pts[j]) for j in range(nb)], bool)
    sill = (np.maximum(b[:, 2], a0[:, 2]) > top - band) | (nrm[:, 2] > 0.7)   # the window channel; a step facing up
    keep = seen | shut_in | sill
    root = {}                                         # runs of paint strips along the edge, joined at their ends

    def find(x):
        while root.setdefault(x, x) != x:
            x = root[x]
        return x
    for i, j in s[:nb, :2][~keep]:
        root[find(i)] = find(j)
    run = np.array([find(i) for i in s[:nb, 0]])
    short = ~keep & np.isin(run, [r for r in set(run[~keep]) if span[~keep & (run == r)].sum() < run_min])
    pick = np.nonzero(keep | short)[0]
    rows = len(a) - 2 * nb + np.concatenate([pick, nb + pick])
    a[rows] = pub[rows]
    print(f"SLAB_SHUT_SEEN {nb} edge strips: {int(seen.sum())} seen shut, {int(shut_in.sum())} shut in the slab, "
          f"{int(sill.sum())} at the sill or facing up, {int(short.sum())} in short runs")
    return a


def in_outline(bvh):
    """p -> inside the outline of bvh (the car) from all eight game cameras (30 degrees down, every 45): a line through
    p along each view meets it. Outside, a dark strip shows past the car's edge and blocks no gap."""
    el = math.radians(30)
    dirs = [Vector((math.sin(a) * math.cos(el), math.cos(a) * math.cos(el), math.sin(el)))
            for a in np.radians(np.arange(0, 360, 45))]

    def inside(p):
        q = Vector(p)
        return all(bvh.ray_cast(q, d, 50)[2] is not None or bvh.ray_cast(q, -d, 50)[2] is not None for d in dirs)
    return inside


def seals(V, T, sel, attr, glass_bvh, solid=None, seams=None, full=False, near_full=None):
    """Dark strips SEAL[0] behind every open edge of the faces sel (open by position: the zone split doubled the
    vertices there), reaching SEAL[1] past the edge, both sides: the source's panel gaps are real gaps, the ground
    showed through them. Not along a pane (glass_bvh within 1.2 cm of the strip's far edge): the pane closes that
    gap, and the strips lay on the glass as black spikes round the roof rails and A-pillars. solid (SEAL_CLIP: BVH
    of the whole car): not where the strip passes through a surface (it showed on the far side); with SEAL_COVER (a
    distance) also not where nothing lies over its far edge within it (Model S: it stood out of the outline past a
    fender's corner); full: SEAL_DEFAULT and no cover test (SEAL_FULL: Model S's liftgate, whose side strips close
    the gap to the pillar when it is open; near_full: the body's edges along them too). seams (SEAL_RIBBON: a KD tree of points along every panel's open edges, their parts, sel's
    part): along each edge whose nearest edge within SEAL_RIBBON gap is an earlier part's (or its own part's across
    the gap, in the face's plane, away from it), not within `glass` of a pane, in runs at least `chain` long, a strip
    w wide (at most its face's height) on the panel, lift over it, in the
    cabin cell `cell`: the gap read as a continuous thin line instead of the ground's dots through a sub-pixel slit."""
    tri = T[sel]
    ed = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
    owner = np.tile(np.arange(len(tri)), 3)
    pid = np.unique(np.round(V / 1e-5).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
    _, inv, cnt = np.unique(np.sort(pid[ed], 1), axis=0, return_inverse=True, return_counts=True)
    b = cnt[inv.ravel()] == 1
    a_, b_ = V[ed[b, 0]], V[ed[b, 1]]
    fn = np.cross(V[tri[:, 1]] - V[tri[:, 0]], V[tri[:, 2]] - V[tri[:, 0]])
    fn = (fn / np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12))[owner[b]]
    t = np.cross(b_ - a_, fn)                     # in the face's plane, away from it
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-12)
    rib = []
    if seams is not None:
        rb, (kd, sp, own) = C["SEAL_RIBBON"], seams
        c_ = V[np.concatenate([tri[:, 2], tri[:, 0], tri[:, 1]])[b]]     # each edge's third corner
        ok = np.zeros(len(a_), bool)
        for i, (p, q, d) in enumerate(zip(a_, b_, t)):
            m = (p + q) / 2
            near = [(np.linalg.norm(e), k) for e, k in ((np.array(e) - m, sp[j]) for e, j, _ in
                                                       kd.find_range(Vector(m), rb["gap"]))
                    if np.linalg.norm(e) > 1e-4 and (k != own or e @ d > 0.6 * np.linalg.norm(e))]
            # one strip per gap: on the side whose part comes later (a door over the body, the rear door over the
            # front one); two read twice the official line's width
            ok[i] = bool(near) and min(near)[1] <= own and glass_bvh.find_nearest(Vector(m), rb["glass"])[0] is None
        # only runs of such edges at least `chain` long: a short hole's rim by another panel read as a dark dash
        ends = pid[ed[b]]
        root = {v: v for v in ends[ok].ravel()}

        def find(v):
            while root[v] != v:
                root[v] = root[root[v]]
                v = root[v]
            return v
        for u, v in ends[ok]:
            root[find(u)] = find(v)
        run = {}
        for i in np.flatnonzero(ok):
            run[find(ends[i, 0])] = run.get(find(ends[i, 0]), 0.0) + float(np.linalg.norm(b_[i] - a_[i]))
        for i in np.flatnonzero(ok):
            if run[find(ends[i, 0])] < rb["chain"]:
                continue
            p, q, n, d, o = a_[i], b_[i], fn[i], t[i], c_[i]
            w = min(rb["w"], float((p - o) @ d))      # no wider than its face (else it stood off a curve)
            r1, r2 = p + n * rb["lift"], q + n * rb["lift"]
            r3, r4 = r2 - d * w, r1 - d * w
            for tr in ((r1, r2, r3), (r1, r3, r4)):   # wound to face out like the panel (n)
                rib.append(tr if np.cross(tr[1] - tr[0], tr[2] - tr[0]) @ n > 0 else (tr[0], tr[2], tr[1]))
    if C.get("SEAL_TILT"):                        # (Model X) into the body by that angle: in the face's plane the
        t = t * math.cos(C["SEAL_TILT"]) - fn * math.sin(C["SEAL_TILT"])   # strip stood past the outline at seams
    # full (SEAL_FULL parts, and with near_full, a BVH of them, the edges within 1.5 cm of one: the body's side of
    # their gaps): the default reach, no cover test
    fe = np.full(len(a_), bool(full))
    if near_full is not None:
        fe |= np.array([near_full.find_nearest(Vector(p), 0.015)[0] is not None for p in (a_ + b_) / 2], bool)
    s0, s1 = (np.where(fe, SEAL_DEFAULT[i], SEAL[i])[:, None] for i in (0, 1))
    far = (a_ + b_) / 2 + t * s1
    keep = np.array([glass_bvh.find_nearest(Vector(p), 0.012)[0] is None for p in far], bool)
    if solid is not None:
        def through(p, q):
            d = Vector(q - p)
            return solid.ray_cast(Vector(p), d.normalized(), d.length)[0] is not None
        m = (a_ + b_) / 2 - t * 0.001 - fn * 1e-4           # just inside the edge, behind its face
        back = m - fn * s0
        keep &= ~np.array([through(*s) for s in zip(m, back)], bool)
        keep &= ~np.array([through(*s) for s in zip(back, back + t * s1)], bool)
        if C.get("SEAL_COVER"):     # SEAL_COVER_EDGE: both far corners covered too, and none reaching down past a
            edge = C.get("SEAL_COVER_EDGE")   # bottom edge (Model S: one stood out below a sill; the game looks down)
            for fb in (back + t * s1,) + ((a_ - fn * s0 + t * s1, b_ - fn * s0 + t * s1) if edge else ()):
                keep &= fe | np.array([through(p, p + n * C["SEAL_COVER"]) for p, n in zip(fb, fn)], bool)
            if edge:
                keep &= fe | (t[:, 2] > -0.7)
    if C.get("SEAL_TRIM") and solid is not None:
        # SEAL_TRIM: the reach cut back (whole, 3/4, ... none: dropped) until both far corners lie inside the car's
        # outline from the game's eight 30-degree cameras: a line through them along each view meets the car
        # (Model S: strips at the sill's front corner and the A-pillar's foot stood 7-13 mm out; outside the outline
        # they block no gap, so cutting them opens none)
        inside = in_outline(solid)
        for i in np.flatnonzero(keep & ~fe):
            for f in (1.0, 0.75, 0.5, 0.25, 0.0):
                if f == 0.0 or all(inside(e - fn[i] * s0[i, 0] + t[i] * s1[i, 0] * f) for e in (a_[i], b_[i])):
                    break
            s1[i] *= f
            keep[i] = f > 0
    a_, b_, fn, t, s0, s1 = a_[keep], b_[keep], fn[keep], t[keep], s0[keep], s1[keep]
    p1, p2 = a_ - fn * s0, b_ - fn * s0
    p3, p4 = p2 + t * s1, p1 + t * s1
    P = np.concatenate([np.stack([p1, p3, p2], 1), np.stack([p1, p4, p3], 1)])
    Vs, Ts, As = two_sided(P, lambda n: corners(attr, n))
    if not rib:
        return Vs, Ts, As
    print("SEAL_RIBBON", len(rib) // 2, "edges of", len(t) + int((~keep).sum()))
    R = np.array(rib, float)
    rn = np.cross(R[:, 1] - R[:, 0], R[:, 2] - R[:, 0])
    rn /= np.maximum(np.linalg.norm(rn, axis=1, keepdims=True), 1e-12)
    ra = corners(np.array([0, 0, pv.CABIN_UV1_U - CELL[C["SEAL_RIBBON"]["cell"]], 0, 0, 0, 1], float), rn)
    rt = len(Vs) + np.arange(len(R) * 3).reshape(-1, 3)
    return np.concatenate([Vs, R.reshape(-1, 3)]), np.concatenate([Ts, rt]), np.concatenate([As, ra])


def seam_lines(V, T, part, panel, glass_bvh):
    """SEAM_LINE=dict(w, over, bridge, lift, gap, glass, step, chain, tone | cell[, skip, flat, wide, one_side]) (Model S): every gap between
    two parts (doors, lids, the body; not within `glass` of a pane, not the parts in `skip`) as one continuous dark
    line of even width, half on each side. Its colour: with `tone`, every corner on SEAM_SPOT, which textures()
    paints the skin's median paint x tone (a shade of each paint: a dark cabin cell was a black line on the white
    paint, twice the official renders' contrast); else the cabin cell `cell` (the shader's palette). A 3 x 3 texel
    flat square around a 512 texel's centre: every sample reads its own colour at 2048 and 512, whatever the phase
    (a strip's own island would be under a texel, the bake's gaps black). The gap's path: the outline of each part's outer skin (panel faces facing out of the car's
    ellipsoid with nothing over them within 15 cm; a door's return flange, its inner edge are not), where another
    part's outline lies within `gap`; runs of it at least `chain` long, sampled
    every `step`. At each sample, out = n, the mean skin normal 3 cm to either side of the gap; rays along -n across
    it find where each part's skin comes up to its own height (a line through its heights 1-2 cm from the gap: a
    tilted panel; a rolled edge seen into the gap is not it). The own half runs from `over` past the middle between
    that corner and the other part's (at most `bridge` of gap past the own corner when no other skin is across) to
    `w` in, `lift` over the skin, tapered to a point at the run's ends; with `flat` its gap end is at the own corner's
    height (half the gap plus `over` past it), not between the two corners: where one panel stands proud of the
    other, a strip sloping down to the middle passed under its own edge and the other's faced away (Model S's right
    B-pillar, 1.5 mm proud: the line there broke in the front 3/4 views). A sample without its skin under the rays
    splits the run. Why: the sources' 1-5 mm gaps are under a pixel at the game's nearest zoom (6.7 mm/px) and seen
    without antialiasing: the ground through them, a hairline on one panel (SEAL_RIBBON) broke into dots and dashes;
    halves meeting edge to edge fell between the pixel centres, and a rolled door bottom put a line in its own plane
    out of sight. `wide` {part: w} (Model X's frunk lid): that part's strips and the ones across from it `w` in
    instead (4 mm drew the lid's sides, seen obliquely, as dashes). `one_side` (parts): their outlines bound the
    others' strips, no strip of their own (Cybercab's doors: the door's half showed on its face, open, as dashes).
    Grid units. -> {part: (points, tris, attributes)}."""
    from mathutils.kdtree import KDTree
    from mathutils.bvhtree import BVHTree
    sl = C["SEAM_LINE"]
    w, lift, step = sl["w"], sl["lift"], sl["step"]
    wide = sl.get("wide", {})
    wmax = max([w, *wide.values()])
    skip = [PARTS.index(nm) for nm in pv.DOORS if nm in sl.get("skip", ())]
    one = [PARTS.index(nm) for nm in pv.DOORS if nm in sl.get("one_side", ())]
    pid = np.unique(np.round(V / 1e-5).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
    fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    fn = fn / np.maximum(np.linalg.norm(fn, axis=1), 1e-12)[:, None]
    bvh = BVHTree.FromPolygons(V.tolist(), T.tolist())       # the whole car: what lies over the skin hides it
    lo, hi = V[T[panel]].reshape(-1, 3).min(0), V[T[panel]].reshape(-1, 3).max(0)
    ctr, ext = (lo + hi) / 2, (hi - lo) / 2
    pbvh = BVHTree.FromPolygons(V.tolist(), T[panel].tolist())
    # the outer skin: panel faces facing out of the car's ellipsoid with nothing over them within 15 cm (not a
    # door's return flange in the gap, nor its inner edge); its outline per part is where the gaps show
    sel = panel & ~np.isin(part, skip)
    fc = V[T].mean(1)
    sel[sel] = np.array([fn[f] @ ((fc[f] - ctr) / ext ** 2) > 0 and
                         bvh.ray_cast(Vector(fc[f] + fn[f] * 1e-4), Vector(fn[f]), 0.15)[2] is None
                         for f in np.flatnonzero(sel)], bool)
    tri = T[sel]
    tp = part[sel]
    ed = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
    ep = np.tile(tp, 3)
    key = np.c_[np.sort(pid[ed], 1), ep]
    _, inv, cnt = np.unique(key, axis=0, return_inverse=True, return_counts=True)
    b = cnt[inv.ravel()] == 1
    oe, op = ed[b], ep[b]
    pts, pp = [], []
    for (i, j), k in zip(oe, op):
        p, q = V[i], V[j]
        for f in np.linspace(0, 1, max(2, int(np.linalg.norm(q - p) / 0.002) + 1)):
            pts.append(p + (q - p) * f)
            pp.append(k)
    kd = KDTree(len(pts))
    for i, p in enumerate(pts):
        kd.insert(Vector(p), i)
    kd.balance()
    pp = np.array(pp)

    def across(m, k):
        """Nearest other part's outline point within gap of m, or None."""
        best = None
        for co, j, d in kd.find_range(Vector(m), sl["gap"]):
            if pp[j] != k and (best is None or d < best[1]):
                best = (np.array(co), d)
        return best and best[0]
    mids = (V[oe[:, 0]] + V[oe[:, 1]]) / 2
    ok = np.array([across(m, k) is not None and glass_bvh.find_nearest(Vector(m), sl["glass"])[0] is None
                   for m, k in zip(mids, op)], bool)

    def outward(c, tg):
        """The skin's outward normal across the gap at c: the mean of the skin normals 3 cm to either side (the
        nearest panel faces to two probes 2 cm out), out = away from the car's ellipsoid centre; twice refined."""
        n = (c - ctr) / ext ** 2
        for _ in range(2):
            n = n - tg * (n @ tg)
            n /= max(np.linalg.norm(n), 1e-12)
            bx = np.cross(tg, n)
            acc = np.zeros(3)
            for sgn in (-1, 1):
                f = pbvh.find_nearest(Vector(c + n * 0.02 + bx * sgn * 0.03), 0.06)[1]
                if f is None:
                    return None
                f = np.array(f)
                acc += f if f @ n > 0 else -f
            n = acc
        n = n - tg * (n @ tg)
        return n / max(np.linalg.norm(n), 1e-12)

    def ray(o, d):
        """First surface along d from o: (its point, its part, -1 if not a panel), or None."""
        loc, _, f, _ = bvh.ray_cast(Vector(o), Vector(d), 0.3)
        return None if f is None else (np.array(loc), int(part[f]) if panel[f] else -1)
    # chains of the kept edges per part (by position)
    out = {}
    for k in np.setdiff1d(np.unique(op[ok]), one):
        es = np.flatnonzero(ok & (op == k))
        adj = {}
        for e in es:
            u, v = pid[oe[e]]
            adj.setdefault(u, []).append((v, e))
            adj.setdefault(v, []).append((u, e))
        pos = {pid[i]: V[i] for e in es for i in oe[e]}
        used, Tt = set(), []
        starts = [v for v in adj if len(adj[v]) != 2] + list(adj)      # open runs first, then loops
        for s in starts:
            if all(e in used for _, e in adj[s]):
                continue
            line, cur = [s], s
            while True:
                nxt = [(v, e) for v, e in adj[cur] if e not in used]
                if not nxt:
                    break
                v, e = nxt[0]
                used.add(e)
                line.append(v)
                cur = v
                if v == s:
                    break
            poly = np.array([pos[v] for v in line])
            seg = np.linalg.norm(np.diff(poly, axis=0), axis=1)
            L = seg.sum()
            if L < sl["chain"]:
                continue
            arc = np.r_[0, np.cumsum(seg)]
            ts = np.linspace(0, L, max(2, int(L / step) + 1))
            sp = np.stack([np.interp(ts, arc, poly[:, i]) for i in range(3)], 1)
            rows = []        # per sample: (start over the gap, inner point, n) or None
            for i, p in enumerate(sp):
                tg = sp[min(i + 1, len(sp) - 1)] - sp[max(i - 1, 0)]
                tg /= max(np.linalg.norm(tg), 1e-12)
                q = across(p, k)
                n = None if q is None else outward((p + q) / 2, tg)
                if n is None:
                    rows.append(None)
                    continue
                c = (p + q) / 2
                bx = np.cross(tg, n)
                bx *= 1 if bx @ (p - q) >= 0 else -1          # across the gap, into the own part
                # rays along -n from 15 cm out (an edge inside the car, a door's inner one, sees the outer skin
                # first: none), across the gap: h, the height over the gap of the panel each meets first; the line
                # starts where the own part's is up to its height 1-2 cm in (a rolled edge seen into the gap is not
                # it), and bridges to halfway to where the other part's does the same on the other side
                ss = np.arange(-0.022, 0.02 + wmax, 0.0005)
                for _ in range(2):
                    hs = [ray(c + bx * s + n * 0.15, -n) for s in ss]
                    h = np.array([np.nan if x is None else (x[0] - c) @ n for x in hs])
                    hp = np.array([-1 if x is None else x[1] for x in hs])
                    fo = (ss >= 0.01) & (ss <= 0.02) & (hp == k)
                    if fo.any():
                        break
                    bx = -bx        # no gap to tell the side by (the two edges coincide): the other side
                if fo.sum() < 2 or abs(np.median(h[fo])) > 0.025:
                    rows.append(None)
                    continue

                def skin(m_, k_):    # where part k_'s skin is up to the line through its heights at m_ (a tilt)
                    a_, b_ = np.polyfit(ss[m_], h[m_], 1)
                    return (hp == k_) & (h >= a_ * ss + b_ - 0.002)
                top = np.flatnonzero(skin(fo, k))
                fn_ = (ss >= -0.02) & (ss <= -0.01) & (hp >= 0) & (hp != k)
                nb = np.bincount(hp[fn_]).argmax() if fn_.any() else -1
                w_ = max(wide.get(int(k), w), wide.get(int(nb), w)) if wide else w
                j = np.searchsorted(ss, ss[top[0]] + w_)
                if j >= len(ss) or hp[j] != k:
                    rows.append(None)
                    continue
                corner, inner, s0 = hs[top[0]][0], hs[j][0], ss[top[0]]
                cand = [] if nb < 0 or (fn_ & (hp == nb)).sum() < 2 else np.flatnonzero(skin(fn_ & (hp == nb), nb)[:top[0]])
                if len(cand):     # `over` past the middle between the two corners: the halves overlap (edge to edge,
                    # each alone fell between the game's pixel centres)
                    other = hs[cand[-1]][0]
                    d_ = other - corner
                    start = (corner + other) / 2 + d_ / max(np.linalg.norm(d_), 1e-9) * sl["over"]
                    if sl.get("flat"):    # in the own skin's plane, at its corner's height (a panel standing proud
                        # of the other tilted the strip from it down under its own edge, the other's up: one half hid)
                        start = corner - bx * (abs(d_ @ bx) / 2 + sl["over"])
                else:             # no other skin across: over at most `bridge` of gap, at the corner's height
                    start = corner - bx * (min(max(s0, 0), sl["bridge"]) + sl["over"])
                rows.append((start + n * lift, inner + n * lift, n))
            # runs of good samples, tapered ends (the inner point on the edge one)
            runs, cur_ = [], []
            for r in rows + [None]:
                if r is None or cur_ and np.linalg.norm(r[0] - cur_[-1][0]) > 4 * step:
                    if len(cur_) * step >= sl["chain"]:
                        runs.append(cur_)
                    cur_ = [] if r is None else [r]
                else:
                    cur_.append(r)
            for run in runs:
                run = [list(r) for r in run]
                run[0][1], run[-1][1] = run[0][0], run[-1][0]
                for (a0, a1, na), (b0, b1, nb_) in zip(run[:-1], run[1:]):
                    for tr in ((a0, b0, b1), (a0, b1, a1)):
                        cr = np.cross(tr[1] - tr[0], tr[2] - tr[0])
                        if np.linalg.norm(cr) > 1e-12:
                            Tt.append(tr if cr @ (na + nb_) > 0 else (tr[0], tr[2], tr[1]))   # facing out (n)
        if Tt:
            R = np.array(Tt, float)
            rn = np.cross(R[:, 1] - R[:, 0], R[:, 2] - R[:, 0])
            rn /= np.maximum(np.linalg.norm(rn, axis=1, keepdims=True), 1e-12)
            out[int(k)] = (R.reshape(-1, 3), np.arange(len(R) * 3).reshape(-1, 3),
                           corners(np.array([*SEAM_SPOT, *SEAM_SPOT, 0, 0, 1] if sl.get("tone") else
                                            [0, 0, pv.CABIN_UV1_U - CELL[sl["cell"]], 0, 0, 0, 1], float), rn))
        print(f"SEAM_LINE part {k}: {len(Tt)} tris, {int((ok & (op == k)).sum())} outline edges")
    return out


def strip_tris(rows):
    """Triangles between consecutive stations (top, bottom, n, attribute row | None) of one run, facing n; each quad
    takes its first station's UVs (a source's UV islands change between stations: no texels between them). -> (P, A)."""
    P, At = [], []
    for (a0, a1, na, ra), (b0, b1, nb_, rb) in zip(rows[:-1], rows[1:]):
        rb = rb if ra is None else np.r_[ra[:4], rb[4:]]
        for tr, at in (((a0, b0, b1), (ra, rb, rb)), ((a0, b1, a1), (ra, rb, ra))):
            cr = np.cross(tr[1] - tr[0], tr[2] - tr[0])
            if np.linalg.norm(cr) > 1e-12:
                flip = cr @ (na + nb_) < 0
                P.append((tr[0], tr[2], tr[1]) if flip else tr)
                At.append((at[0], at[2], at[1]) if flip else at)
    return P, At


def runs_of(rows, taper=True):
    """Runs of consecutive non-None stations (3 or more), each run's end stations pinched to their middle."""
    out, cur = [], []
    for r in rows + [None]:
        if r is not None:
            cur.append(list(r))
            continue
        if len(cur) >= 3:
            if taper:
                for e in (cur[0], cur[-1]):
                    e[0] = e[1] = (e[0] + e[1]) / 2
            out.append(cur)
        cur = []
    return out


def groove_line(V, T, part, panel):
    """GROOVE_LINE=dict(w, lift, step, along[, front]) (Cybercab): GROOVE_INK's paths (the hood's seam) also as a strip
    `w` wide centred on the path, `lift` over the paint, every corner on SEAM_SPOT (SEAM_LINE's tone: the trunk lid's
    lines' colour): the 6 mm ink, under a texel and a pixel, read as dots seen at an angle (p09 R1, SE z1: the hood's
    two sides); SEAM_LINE's 2 x 8 mm read 93-100 % every heading (P5). Where the path runs within `along` (cos) of the
    car's length, its sides; across it only the front run (under the path's middle height) and only with `front`: a
    strip `front` wide from the path up the hood (the run lies 9 mm over the light bar); the rear one, by the
    windscreen, none. The edges: rays along -n (the paint's normal nearest the path) onto the paint; a sample without
    paint under both splits the run; runs taper to a point. Grid units. -> (points, tris, attrs)."""
    gl = C["GROOVE_LINE"]
    assert C["SEAM_LINE"].get("tone"), "GROOVE_LINE paints SEAM_SPOT: SEAM_LINE tone"
    src = json.load(open(os.path.join(TMP, C["GROOVE_INK"]["file"]), encoding="utf-8"))
    pb = bvh_of([(V, T[(part == 0) & panel])])
    ctr = V.mean(0)
    P = []
    for name in C["GROOVE_INK"]["lines"]:
        p = np.array(src[name], float) * K
        s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
        u = np.arange(0, s[-1], gl["step"])
        q = np.stack([np.interp(u, s, p[:, i]) for i in range(3)], 1)
        tg = np.gradient(q, axis=0)
        tg /= np.linalg.norm(tg, axis=1, keepdims=True)
        zmid = (q[:, 2].min() + q[:, 2].max()) / 2
        rows = []
        for x, t in zip(q, tg):
            n = np.array(pb.find_nearest(Vector(x))[1])
            n = n if n @ (x - ctr) > 0 else -n
            side = np.cross(t, n)
            side /= np.linalg.norm(side)
            if abs(t[1]) >= gl["along"]:
                off = (-gl["w"] / 2, gl["w"] / 2)
            elif gl.get("front") and x[2] < zmid:      # into the hood, off the bar: from the first paint past the
                sg = np.sign(side @ (q.mean(0) - x))      # ink's edge (the groove's own faces under the path are no paint)
                o0 = next((o for o in np.arange(C["GROOVE_INK"]["w"] / 2, gl["front"], 0.001 * K) if
                           pb.ray_cast(Vector(x + side * sg * o + n * 0.02), Vector(-n), 0.04)[0]), gl["front"])
                off = sorted((sg * o0, sg * (o0 + gl["front"])))
            else:
                rows.append(None)
                continue
            e = [pb.ray_cast(Vector(x + side * o + n * 0.02), Vector(-n), 0.04)[0] for o in off]
            rows.append((np.array(e[0]) + n * gl["lift"], np.array(e[1]) + n * gl["lift"], n, None)
                        if None not in e else None)
        for run in runs_of(rows):
            P += strip_tris(run)[0]
    R = np.array(P, float)
    rn = np.cross(R[:, 1] - R[:, 0], R[:, 2] - R[:, 0])
    rn /= np.maximum(np.linalg.norm(rn, axis=1, keepdims=True), 1e-12)
    print(f"GROOVE_LINE {len(R)} tris")
    return R.reshape(-1, 3), np.arange(len(R) * 3).reshape(-1, 3), corners(np.array([*SEAM_SPOT, *SEAM_SPOT, 0, 0, 1],
                                                                                    float), rn)


def bar_strip(V, T, A, part, obj):
    """BAR_WIDE=dict(obj, lamp, h, x, lift, step) (Cybercab): the light bar's corners drawn taller, from its top edge
    down over the dark lens, `lift` over it: h[0] (the bar's own height) at |x| x[0] to h[1] from x[1] out. Its 11 mm
    there, seen across the corner from S and E, was under a pixel and lit as dashes (p09 R1: 0.67 of the rows); the
    prep's bar stays (a prep re-run moves 13 % of the shell's faces). Every corner takes the bar's own attributes (UV0,
    UV1, normal) at the bar's middle under its station: its colour, lights texel and light zone. The top edge: the bar
    faces' outline points over the bar's middle round them, resampled every `step`; the bottom on the surface below,
    a ray in along the bar's level normal, held on the lamp's faces (`lamp` objects: the bar's outer end leans back
    with height, the paint past it), else less tall. Grid units. -> (points, tris, attributes)."""
    bw = C["BAR_WIDE"]
    bar = (part == 0) & (obj == bw["obj"])
    tb, ab = T[bar], A[bar]
    bb = bvh_of([(V, tb)])
    body = bvh_of([(V, T[part == 0])])
    bobj = obj[part == 0]
    pid = np.unique(np.round(V / 1e-5).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
    ed = np.concatenate([tb[:, [0, 1]], tb[:, [1, 2]], tb[:, [2, 0]]])
    _, inv, cnt = np.unique(np.sort(pid[ed], 1), axis=0, return_inverse=True, return_counts=True)
    ov = np.unique(ed[cnt[inv.ravel()] == 1])
    bv = V[np.unique(tb)]
    top = np.array([V[i][2] > (lambda z: (z.max() + z.min()) / 2)(
        bv[np.linalg.norm(bv[:, :2] - V[i][:2], axis=1) < 0.012, 2]) for i in ov])
    P, At = [], []
    for sg in (-1, 1):
        tp = V[ov[top & (V[ov, 0] * sg > bw["x"][0])]]
        tp = np.unique(np.round(tp, 5), axis=0)
        tp = tp[np.argsort(np.arctan2(tp[:, 1] - (bv[:, 1].min() - 0.05), tp[:, 0] * sg))]
        s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(tp, axis=0), axis=1))]
        u = np.arange(0, s[-1], bw["step"])
        rows = []
        for x in np.stack([np.interp(u, s, tp[:, i]) for i in range(3)], 1):
            hh = bw["h"][0] + (bw["h"][1] - bw["h"][0]) * np.clip((x[0] * sg - bw["x"][0]) / (bw["x"][1] - bw["x"][0]),
                                                                    0, 1)
            loc, _, f, _ = bb.find_nearest(Vector(x - (0, 0, bw["h"][0] / 2)))
            w = np.clip(np.linalg.lstsq(np.r_[V[tb[f]].T, np.ones((1, 3))], np.r_[np.array(loc), 1], rcond=None)[0], 0, 1)
            ra = (w / w.sum()) @ ab[f]
            n = ra[4:] / np.linalg.norm(ra[4:])
            ra[4:] = n
            lv = np.array([n[0], n[1], 0]) / np.linalg.norm(n[:2])
            bot = None
            for k in np.arange(hh, bw["h"][0] - 1e-9, -0.001):
                hit = body.ray_cast(Vector(x - (0, 0, k) + lv * 0.03), Vector(-lv), 0.06)
                if hit[0] is not None and bobj[hit[2]] in bw["lamp"]:
                    bot = np.array(hit[0])
                    break
            rows.append(None if bot is None else (x + n * bw["lift"], bot + n * bw["lift"], n, ra))
        for run in runs_of(rows, taper=False):
            p_, a_ = strip_tris(run)
            P += p_
            At += a_
    print(f"BAR_WIDE {len(P)} tris")
    return (np.array(P, float).reshape(-1, 3), np.arange(len(P) * 3).reshape(-1, 3), np.array(At, float))


def uv1_class(a):
    """0 paint, 1 cabin, 2 glass per triangle (attributes N x 3 x 7) by UV1 u at its first corner (pzveh face_classes)."""
    u = a[:, 0, 2]
    return np.where(u < pv.CABIN_UV1_U / 2, 1, np.where(u > pv.GLASS_UV1_SHIFT * 0.75, 2, 0))


def bvh_of(parts):
    """BVH of (points, tris) pairs, one frame."""
    from mathutils.bvhtree import BVHTree
    V, F, n = [], [], 0
    for P, t in parts:
        V += P.tolist()
        F += (t + n).tolist()
        n += len(P)
    return BVHTree.FromPolygons(V, F)


def rounded(pts, r, k=8):
    """Convex CCW polygon (M x 2) with its corners rounded to radius r: outline points, k per corner."""
    out = []
    for i in range(len(pts)):
        p0, p1, p2 = pts[i - 1], pts[i], pts[(i + 1) % len(pts)]
        n1, n2 = ((np.array([e[1], -e[0]]) / np.linalg.norm(e)) for e in (p1 - p0, p2 - p1))   # outward normals
        c = p1 - r * (n1 + n2) / (1 + n1 @ n2)                   # r inside both edges
        a1, a2 = math.atan2(n1[1], n1[0]), math.atan2(n2[1], n2[0])
        a2 += 2 * math.pi * (a2 < a1)
        out += [c + r * np.array([math.cos(a), math.sin(a)]) for a in np.linspace(a1, a2, k)]
    return np.array(out)


def frunk_cutout(V, T, A, tf, c, outline):
    """Subtract the convex CCW opening from the Cybertruck's painted Body skin after baking (keep UV 2)."""
    outline = np.array(outline)
    skin = (c["part"][tf] == 0) & (c["obj"][tf] == "Body") & c["paint"][tf]
    ix = np.flatnonzero(skin)
    p = V[T[ix]]
    # The fixed sheet slopes with the lid (z + 0.33 y = 1.578..1.607); the lamp recess runs below it.
    top = (np.abs(p[:, :, 2] + 0.33 * p[:, :, 1] - 1.60) < 0.025).all(1)
    edges = [(a, np.array([a[1] - b[1], b[0] - a[0]])) for a, b in zip(outline, np.roll(outline, -1, 0))]
    # Leave triangles beyond a jamb untouched; extending the other cuts through the bevel makes slivers.
    cut = ix[top]
    for a, normal in edges:
        cut = cut[((V[T[cut], :2] - a) @ normal).max(1) > 0]
    pieces, source = [], []
    for i in cut:
        # Each edge keeps the outside strip; only the inside polygon needs the next cut. Interpolate both
        # UV sets and the normal along the same edge as the position, independently on either side of a UV seam.
        poly = np.column_stack([V[T[i]], A[i]])
        for a, normal in edges:
            d = (poly[:, :2] - a) @ normal
            inside, outside = [], []
            for j, q in enumerate(poly):
                if d[j - 1] * d[j] < 0:
                    r = q + (poly[j - 1] - q) * (d[j] / (d[j] - d[j - 1]))
                    inside.append(r)
                    outside.append(r)
                if d[j] >= 0:
                    inside.append(q)
                if d[j] <= 0:
                    outside.append(q)
            for k in range(1, len(outside) - 1):
                pieces.append((outside[0], outside[k], outside[k + 1]))
                source.append(tf[i])
            if len(inside) < 3:
                break
            poly = np.array(inside)
    if not pieces:
        raise SystemExit("frunk: cutout did not leave a frame in the painted body")
    keep = np.ones(len(T), bool)
    keep[cut] = False
    faces = np.array(pieces)
    faces[:, :, -3:] /= np.linalg.norm(faces[:, :, -3:], axis=2, keepdims=True)
    tris = len(V) + np.arange(3 * len(faces)).reshape(-1, 3)
    return (np.concatenate([V, faces[:, :, :3].reshape(-1, 3)]), np.concatenate([T[keep], tris]),
            np.concatenate([A[keep], faces[:, :, 3:]]), np.concatenate([tf[keep], source]))


def frunk_tub(V, T, lid, body_tris, attr):
    """The front trunk under the lid (FRUNK_TUB), in the body: jamb, black trim shelf, the bin's rim, tapered walls and
    floor, every face towards the opening (back-face culled from outside). Rings are sampled on rays from the bin's
    plan centre (the opening and the bin are star-shaped about it). attr(cell) -> 7 attributes. -> (points, tris,
    attributes) pre-centre, a soup. Fails when the bin leaves the opening or crosses the body's outer skin."""
    f = FRUNK_TUB
    tri = T[lid]
    pid = np.unique(np.round(V / 1e-5).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
    ed = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
    _, inv, cnt = np.unique(np.sort(pid[ed], 1), axis=0, return_inverse=True, return_counts=True)
    ed = ed[cnt[inv.ravel()] == 1]                       # the opening's edge (by position: zone splits double vertices)
    C = np.array([0.0, sum(f["y"]) / 2])
    th = np.linspace(0, 2 * math.pi, f["n"], endpoint=False)
    d = np.stack([np.cos(th), np.sin(th)], 1)
    cross = lambda a, b: a[..., 0] * b[..., 1] - a[..., 1] * b[..., 0]  # noqa: E731

    def ring(P, Q, zP, zQ):
        """Nearest crossing of each ray with segments P -> Q (plan): radius and interpolated z."""
        e, w = (Q - P)[None], (P - C)[None]
        den = cross(d[:, None], e)
        with np.errstate(divide="ignore", invalid="ignore"):
            t, s = cross(w, e) / den, cross(w, d[:, None]) / den
        t = np.where((s >= 0) & (s <= 1) & (t > 1e-6), t, np.inf)
        # (FRUNK_TUB outer, Roadster: the farthest crossing, the lid's outer edge past the vents' own edges on it)
        k = np.argmax(np.where(np.isfinite(t), t, -1), 1) if f.get("outer") else np.argmin(t, 1)
        r, s = t[np.arange(len(th)), k], s[np.arange(len(th)), k]
        if not np.isfinite(r).all():
            raise SystemExit("frunk: a ray misses an outline")
        return r, zP[k] + s * (zQ[k] - zP[k])

    def outline(y0, y1, hr, hf, cr):
        p = rounded(np.array([[-hr, y0], [hr, y0], [hf, y1], [-hf, y1]]), cr)
        return ring(p, np.roll(p, -1, 0), np.zeros(len(p)), np.zeros(len(p)))[0]
    r_o, z_o = ring(V[ed[:, 0], :2], V[ed[:, 1], :2], V[ed[:, 0], 2], V[ed[:, 1], 2])
    (y0, y1), (hr, hf), tp = f["y"], f["half"], f["taper"]
    r_t = outline(y0, y1, hr, hf, f["corner"])
    r_f = outline(y0 + tp, y1 - tp, hr - tp, hf - tp, max(f["corner"] - tp, 0.02))
    if (r_t + f["rim"] > r_o - 0.01).any():
        raise SystemExit(f"frunk: the bin's rim reaches the opening (margin {(r_o - r_t - f['rim']).min():.3f})")
    z_s = z_o - f["ledge"]                               # trim shelf and the bin's rim
    pt = lambda r, z: np.column_stack([C + d * r[:, None], np.broadcast_to(z, r.shape)])  # noqa: E731
    rim = pt(r_t, z_s)
    # the floor: a plane `depth` under the rim's rear and front middles (the lid falls 0.3 grid to the nose; a level
    # floor left the front 3 cm deep); depth (rear, front): a floor rising to the nose (something under it there)
    deps = f["depth"] if isinstance(f["depth"], tuple) else (f["depth"],) * 2
    (yr, zr), (yf, zf) = ((rim[i, 1], z_s[i] - dp) for i, dp in zip(np.argmin(np.abs(th[:, None] - [1.5 * math.pi,
                                                                                                    0.5 * math.pi]), 0), deps))
    plane = lambda p: np.column_stack([p[:, :2], zr + (p[:, 1] - yr) * (zf - zr) / (yf - yr)])  # noqa: E731
    rings = [pt(r_o, z_o), pt(r_o, z_s), pt(r_t + f["rim"], z_s), rim, plane(pt(r_f, 0.0))]
    # (cell, faces up): jamb, shelf, rim, wall; the floor "dash", up
    bands = [("base", False), ("base", True), ("console", True), ("dash", False)]
    tris, cl, up = [], [], []
    for (a, b), (c, u) in zip(zip(rings, rings[1:]), bands):
        b1, a1 = np.roll(b, -1, 0), np.roll(a, -1, 0)
        tris += [np.stack([a, a1, b1], 1), np.stack([a, b1, b], 1)]
        cl += [c] * 2 * len(th)
        up += [u] * 2 * len(th)
    fl = rings[-1]
    centre = plane(np.array([[*C, 0.0]]))[0]
    tris.append(np.stack([np.broadcast_to(centre, fl.shape), fl, np.roll(fl, -1, 0)], 1))
    cl += ["dash"] * len(th)
    up = np.array(up + [True] * len(th))
    P = np.concatenate(tris)
    n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    want = np.where(up[:, None], [[0, 0, 1.0]], np.column_stack([C - P.mean(1)[:, :2], np.zeros(len(P))]))
    flip = (n * want).sum(1) < 0
    P[flip] = P[flip][:, [0, 2, 1]]
    n[flip] *= -1
    # the shelf and rim twist between rays (z follows the opening edge): their two triangles per quad tilt opposite
    # ways and lit as stripes; they shade straight up (the floor is one plane)
    n[:-len(th)][up[:-len(th)]] = (0, 0, 1)
    # poke-through: from inside the bin (floor centre, 2 cm up) to every bin vertex nothing of the body's skin is crossed
    tree, o = bvh_of([(V, body_tris)]), Vector(centre + [0, 0, 0.02])
    for p in np.concatenate(rings[2:]):
        v = Vector(p) - o
        hit = tree.ray_cast(o, v.normalized(), v.length - 1e-4)
        if hit[0] is not None:
            raise SystemExit(f"frunk: the bin crosses the body at {np.round(hit[0], 3).tolist()}")
    # A second skin above the rim misses every inside-out ray. Look down from above the open compartment too.
    if f.get("cutout"):
        z = float(z_o.max()) + 0.1
        down = Vector((0, 0, -1))
        for x, y, target in np.vstack([centre, fl, rim]):
            hit = tree.ray_cast(Vector((x, y, z)), down, z - target)
            if hit[0] is not None:
                raise SystemExit(f"frunk: body hides the floor or rim at {np.round(hit[0], 3).tolist()}")
    area = lambda r: 0.5 * (r * np.roll(r, -1)).sum() * math.sin(2 * math.pi / len(th))  # noqa: E731  (fan of rays)
    top, bot, dep = area(r_t), area(r_f), z_s.mean() - fl[:, 2].mean()
    vol = (top + bot + math.sqrt(top * bot)) / 3 * dep / K ** 3 * 1000
    print(f"FRUNK opening y {C[1] + (d[:, 1] * r_o).min():.3f}..{C[1] + (d[:, 1] * r_o).max():.3f} z {z_o.min():.3f}.."
          f"{z_o.max():.3f}, floor z {zr:.3f} (rear)..{zf:.3f} (front), bin {top / K ** 2:.2f} m2 top, "
          f"{deps[0] / K * 100:.0f}-{deps[1] / K * 100:.0f} cm deep, ~{vol:.0f} L, {len(P)} tris")
    return P.reshape(-1, 3), np.arange(3 * len(P)).reshape(-1, 3), corners(np.array([attr(c) for c in cl]), n)


def quads_soup(quads, cells, faces_in, attr, two_sided=()):
    """Flat quads (N x 4 x 3, pre-centre) as triangles wound to face faces_in (N x 3 directions), cabin palette cells,
    flat normals; the quads indexed in two_sided also get a reversed copy. -> (points, tris, attributes)."""
    Q = np.array(quads, float)
    P = np.concatenate([Q[:, [0, 1, 2]], Q[:, [0, 2, 3]]])
    want = np.concatenate([faces_in, faces_in])
    cl = list(cells) * 2
    n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    flip = (n * want).sum(1) < 0
    P[flip] = P[flip][:, [0, 2, 1]]
    n[flip] *= -1
    two = np.concatenate([np.isin(np.arange(len(Q)), two_sided)] * 2)
    P, n, cl = np.concatenate([P, P[two][:, [0, 2, 1]]]), np.concatenate([n, -n[two]]), cl + [c for c, t in zip(cl, two) if t]
    return P.reshape(-1, 3), np.arange(3 * len(P)).reshape(-1, 3), corners(np.array([attr(c) for c in cl]), n)


def tonneau_strips(dv, attr):
    """A rolling tonneau (the source's cover quad, corners dv) as ROLL_N boxes across its length, front (0) to rear,
    TONNEAU_T thick under its top face, the cover's cabin cell. The engine drops animation scale (AnimationPlayer.java:
    1209-1273 blends position and rotation only; tesla-ctbody-1030a: a scaled cover stood up whole), so the strips
    slide and stack instead, each on its own bone (pieces()). -> (points, tris, attrs, (strip per point, front
    direction, up normal, length)) pre-centre."""
    front = dv[:, 1] > dv[:, 1].mean()
    (FL, FR), (RL, RR) = (s[np.argsort(s[:, 0])][[0, -1]] for s in (dv[front], dv[~front]))
    n = np.cross(FR - FL, RL - FL)
    n /= np.linalg.norm(n) * np.sign(n[2])
    fwd = (FL + FR - RL - RR) / 2
    L = np.linalg.norm(fwd)
    fwd /= L
    side = (FR - FL) / np.linalg.norm(FR - FL)
    Q, out = [], []
    for k in range(ROLL_N):
        f0, f1 = k / ROLL_N, (k + 1) / ROLL_N
        top = [FL + (RL - FL) * f0, FR + (RR - FR) * f0, FR + (RR - FR) * f1, FL + (RL - FL) * f1]
        bot = [p - n * C["TONNEAU_T"] for p in top]
        Q += [top, bot, [top[0], top[1], bot[1], bot[0]], [top[3], top[2], bot[2], bot[3]],
              [top[0], top[3], bot[3], bot[0]], [top[1], top[2], bot[2], bot[1]]]
        out += [n, -n, fwd, -fwd, -side, side]
    P, t, a = quads_soup(Q, ["dash"] * len(Q), np.array(out), attr)
    strip = np.repeat(np.arange(len(Q)) // 6, 3)      # quads_soup: every quad's first triangle, then every second one
    return P, t, a, (np.concatenate([strip, strip]), fwd, n, L)


def soft_strips(V, T, A, sel, shift):
    """A stowing soft top (DOORS angle "stow", SOFT_TOP; Roadster): the part's own triangles (fabric outside, lining
    inside: a closed shell, no slab), each in one of SOFT_TOP n strips across its length by its centre's y (the prep
    cut the source along the strip lines), each strip on its own bone (pieces()). The path every strip's front edge
    follows (centred, (y, z)): the top's centre line front to rear (its highest point every 1 cm of y within 5 cm of
    the middle), then SOFT_TOP path (pre-centre) over the roll hoop and down into the body. -> (points, tris, attrs,
    (strip per point, front y and rear y per strip, path, its cumulative length))."""
    st = C["SOFT_TOP"]
    P = V[T[sel]].reshape(-1, 3)
    cy = P.reshape(-1, 3, 3).mean(1)[:, 1]
    lo, hi = P[:, 1].min(), P[:, 1].max()
    edges = lo + (hi - lo) * np.arange(st["n"] + 1) / st["n"]
    strip = st["n"] - 1 - np.clip(np.searchsorted(edges, cy, side="right") - 1, 0, st["n"] - 1)   # 0 = the front
    mid = P[np.abs(P[:, 0]) < 0.05]
    ys = np.arange(hi, lo - 0.01, -0.01)
    top = [(y, mid[np.abs(mid[:, 1] - y) < 0.006, 2].max()) for y in ys if (np.abs(mid[:, 1] - y) < 0.006).any()]
    path = np.array(top + [(y, z) for y, z in st["path"]], float) - [shift[1], shift[2]]
    path = path[np.r_[True, np.linalg.norm(np.diff(path, axis=0), axis=1) > 1e-6]]
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
    s_of = lambda y: float(np.interp(-y, -path[:len(top), 0], cum[:len(top)]))   # noqa: E731  (roof part: y falls)
    fronts = [s_of(edges[st["n"] - k] - shift[1]) for k in range(st["n"])]
    rears = [s_of(edges[st["n"] - 1 - k] - shift[1]) for k in range(st["n"])]
    n_ = int(sel.sum())
    return P, np.arange(3 * n_).reshape(-1, 3), A[sel], (np.repeat(strip, 3), fronts, rears, path, cum)


def bed_tub(V, Tb, attr):
    """A pickup's cargo bed (BED_TUB; the source has none): floor (two-sided: the camera sees under the rear), walls
    up to the rails' inner edge (x and top along y, polylines), wheel humps, the front wall; faces into the bed, the
    lining's cabin palette cell. The tailgate's inner panel closes it at the rear. BED_TUB ledge (optional, (width,
    walls' top polyline)): the walls `width` inboard of the rails, up to that top (the manual's bed heights), a ledge
    out to the rails and a riser up to them. BED_TUB shade (optional, dict: cells floor, rib, rim, well (the floor
    under the humps, seen only through the wheel wells), wall (bottom to top), bands (heights over the floor where the
    wall cells change), ribs (count, width, height)): a cell per surface instead of `cell`, the walls, humps' sides and
    front wall in horizontal bands, longitudinal ribs on the floor between the humps (the tailgate's inner panel:
    gate_bands). -> (points, tris, attrs) pre-centre."""
    b = BED_TUB
    sh = b.get("shade")
    (y0, y1), z = b["y"], b["z"]
    xr = lambda y: np.interp(y, *np.array(b["rail_x"]).T)        # noqa: E731  (y ascending)
    top = lambda y: np.interp(y, *np.array(b["top"]).T)         # noqa: E731
    xw, wt, cuts = xr, top, [np.array(b["top"])[:, 0]]          # the walls' x and top
    if b.get("ledge"):
        lw, lt = b["ledge"]
        xw = lambda y: xr(y) - lw                                # noqa: E731
        wt = lambda y: np.interp(y, *np.array(lt).T)             # noqa: E731
        cuts.append(np.array(lt)[:, 0])
    (hy0, hy1), hx, hz = b["hump"]
    ys = np.unique(np.concatenate([np.linspace(y1, y0, 9), [hy0, hy1], *cuts]))
    ys = ys[(ys >= y1) & (ys <= y0)]
    Q, cell, inward, two = [], [], [], []

    def quad(p, d, two_sided=False, zone="floor"):
        if two_sided:
            two.append(len(Q))
        Q.append(p)
        cell.append(sh[zone] if sh else b["cell"])
        inward.append(d)

    def wall(pa, pb, lo, hi, d, two_sided=False):
        """A vertical quad from (x, y) pa to pb, bottoms lo, tops hi (per end); shaded: cut at the bands."""
        cut = [z + h for h in sh["bands"]] if sh else []
        za, zb = [lo[0], *[c for c in cut if lo[0] < c < hi[0]], hi[0]], [lo[1], *[c for c in cut if lo[1] < c < hi[1]], hi[1]]
        if len(za) != len(zb):
            raise SystemExit(f"BED_TUB shade: a band crosses a wall's top or foot between y {pa[1]:.3f} and {pb[1]:.3f}")
        for k in range(len(za) - 1):
            q = [(*pa, za[k]), (*pb, zb[k]), (*pb, zb[k + 1]), (*pa, za[k + 1])]
            if sh:
                Q.append(q)
                cell.append(sh["wall"][sum(c <= za[k] + 1e-9 for c in cut)])
                inward.append(d)
                if two_sided:
                    two.append(len(Q) - 1)
            else:
                quad(q, d, two_sided)
    for ya, yb in zip(ys[:-1], ys[1:]):
        ym = (ya + yb) / 2
        hump = hy1 <= ym <= hy0
        if sh and hump:     # under the humps sh["well"]: seen only through the wheel wells (the official's are black)
            for xs, zone in (((-xr(ya), -hx, -hx, -xr(yb)), "well"), ((-hx, hx, hx, -hx), "floor"),
                             ((hx, xr(ya), xr(yb), hx), "well")):
                quad([(xs[0], ya, z), (xs[1], ya, z), (xs[2], yb, z), (xs[3], yb, z)], (0, 0, 1), True, zone)
        else:
            quad([(-xr(ya), ya, z), (xr(ya), ya, z), (xr(yb), yb, z), (-xr(yb), yb, z)], (0, 0, 1), True)
        for s in (-1, 1):
            zb = hz if hump else z                     # the wall stands on the hump there
            wall((s * xw(ya), ya), (s * xw(yb), yb), (zb, zb), (wt(ya), wt(yb)), (-s, 0, 0))
            if b.get("ledge"):                         # the ledge out to the rails, the riser up to them
                quad([(s * xw(ya), ya, wt(ya)), (s * xr(ya), ya, wt(ya)), (s * xr(yb), yb, wt(yb)),
                      (s * xw(yb), yb, wt(yb))], (0, 0, 1), zone="rim")
                quad([(s * xr(ya), ya, wt(ya)), (s * xr(yb), yb, wt(yb)), (s * xr(yb), yb, top(yb)),
                      (s * xr(ya), ya, top(ya))], (-s, 0, 0), zone="rim")
            if hump:                                   # the hump: top and inner face
                quad([(s * hx, ya, hz), (s * xr(ya), ya, hz), (s * xr(yb), yb, hz), (s * hx, yb, hz)], (0, 0, 1))
                wall((s * hx, ya), (s * hx, yb), (z, z), (hz, hz), (-s, 0, 0))
                if sh:                                 # its back toward the wheel well (else the floor beyond showed)
                    xo = s * (hx + 0.002)
                    quad([(xo, ya, z), (xo, yb, z), (xo, yb, hz), (xo, ya, hz)], (s, 0, 0), zone="well")
    for s in (-1, 1):                                  # the humps' front and rear faces, toward the floor beyond them
        for yh, d in ((hy0, 1), (hy1, -1)):
            wall((s * hx, yh), (s * xr(yh), yh), (z, z), (hz, hz), (0, d, 0))
    # front wall, two-sided: it stands at the rear doors' rear edge, seen from the cabin through their glass
    wall((-xr(y0), y0), (xr(y0), y0), (z, z), (top(y0), top(y0)), (0, -1, 0), True)
    if sh and sh.get("ribs"):                          # floor ribs between the humps, front wall to tailgate: top, sides
        n, w, h = sh["ribs"]
        for xc in (np.arange(n) - (n - 1) / 2) * (2 * hx / (n + 1)):
            xa, xb, zt = xc - w / 2, xc + w / 2, z + h
            quad([(xa, y1, zt), (xb, y1, zt), (xb, y0, zt), (xa, y0, zt)], (0, 0, 1), zone="rib")
            for xs, d in ((xa, -1), (xb, 1)):
                quad([(xs, y1, z), (xs, y0, z), (xs, y0, zt), (xs, y1, zt)], (d, 0, 0), zone="rib")
    vol = sum((2 * xw((ya + yb) / 2)) * (yb - ya) * (wt((ya + yb) / 2) - z) for ya, yb in zip(ys[:-1], ys[1:]))
    print(f"BED y {y1:.3f}..{y0:.3f}, floor z {z:.3f}, {len(Q)} quads, ~{vol / K ** 3 * 1000:.0f} L to the rails")
    return quads_soup(Q, cell, np.array(inward, float), attr, two)


def gate_bands(P, t, a, attr):
    """BED_TUB shade: the tailgate's inner panel (its slab's faces into the bed, GATE_IN) under the bed walls' bands, a
    quad per band 3 mm into the bed over the panel's plane and width (pre-centre, closed). -> (points, tris, attrs)."""
    sh, z = BED_TUB["shade"], BED_TUB["z"]
    tri = P[t]
    n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    inner = (n @ np.array(pv.GATE_IN, float) > 0.5) & (a[:, 0, 2] == attr("dash")[2])
    pts = tri[inner].reshape(-1, 3)
    lo, hi = pts[pts[:, 2] < pts[:, 2].min() + 0.01], pts[pts[:, 2] > pts[:, 2].max() - 0.01]
    (yb, zb), (yt, zt) = lo[:, 1:].mean(0), hi[:, 1:].mean(0)
    xa, xb = pts[:, 0].min(), pts[:, 0].max()
    off = np.array(pv.GATE_IN, float) * 0.003
    zs = [zb, *[z + h for h in sh["bands"] if zb < z + h < zt], zt]
    Q, cells = [], []
    for k in range(len(zs) - 1):
        ya, yc = (np.interp(v, (zb, zt), (yb, yt)) for v in zs[k:k + 2])
        Q.append([np.array(p) + off for p in ((xa, ya, zs[k]), (xb, ya, zs[k]), (xb, yc, zs[k + 1]), (xa, yc, zs[k + 1]))])
        cells.append(sh["wall"][sum(z + h <= zs[k] + 1e-9 for h in sh["bands"])])
    return quads_soup(Q, cells, np.repeat([pv.GATE_IN], len(Q), 0).astype(float), attr)


def roof_bar(V, Tb, attr):
    """The off-road light bar on the roof's front edge (ROOF_BAR, every Cybertruck): a box on the roof (ray straight
    down at its centre), housing black, its front face the lens. -> (points, tris, attrs) pre-centre."""
    r = ROOF_BAR
    tree = bvh_of([(V, Tb)])
    hit = tree.ray_cast(Vector((0, r["y"], 5.0)), Vector((0, 0, -1)))[0]
    z0 = hit.z + 0.004
    x, y0, y1, z1 = r["w"] / 2, r["y"] - r["d"] / 2, r["y"] + r["d"] / 2, z0 + r["h"]
    Q = [[(-x, y0, z1), (x, y0, z1), (x, y1, z1), (-x, y1, z1)],               # top
         [(-x, y1, z0), (x, y1, z0), (x, y1, z1), (-x, y1, z1)],               # front: the lens
         [(-x, y0, z0), (x, y0, z0), (x, y0, z1), (-x, y0, z1)],               # back
         [(-x, y0, z0), (-x, y1, z0), (-x, y1, z1), (-x, y0, z1)], [(x, y0, z0), (x, y1, z0), (x, y1, z1), (x, y0, z1)]]
    out = np.array([(0, 0, 1), (0, 1, 0), (0, -1, 0), (-1, 0, 0), (1, 0, 0)], float)
    print(f"ROOF_BAR y {r['y']:.3f} on the roof at z {z0:.3f}, {r['w']:.2f} x {r['d']:.3f} x {r['h']:.3f}")
    return quads_soup(Q, ["base", r["lens"], "base", "base", "base"], out, attr)


def cell_prisms(V, Tb, attr):
    """CELL_PRISMS (Cybertruck's splash flaps under the arch legs): per item a convex prism across x on both sides, a
    cabin palette cell (cell): |x| from x[0] to x[1] and its side-view profile yz ((y, z) convex, in order),
    pre-centre. -> (points, tris, attrs) pre-centre."""
    P, cl, nr = [], [], []
    for pr in C["CELL_PRISMS"]:
        yz = np.array(pr["yz"], float)
        k = len(yz)
        for sx in (-1, 1):
            Q = np.array([(sx * x, y, z) for x in pr["x"] for y, z in yz])
            ctr = Q.mean(0)
            for f in [list(range(k)), list(range(k, 2 * k))] + [[i, (i + 1) % k, k + (i + 1) % k, k + i] for i in range(k)]:
                for j in range(1, len(f) - 1):
                    t = Q[[f[0], f[j], f[j + 1]]]
                    n = np.cross(t[1] - t[0], t[2] - t[0])
                    n /= np.linalg.norm(n)
                    if n @ (t.mean(0) - ctr) < 0:
                        t, n = t[[0, 2, 1]], -n
                    P.append(t)
                    nr.append(n)
                    cl.append(pr["cell"])
    P = np.array(P)
    return P.reshape(-1, 3), np.arange(3 * len(P)).reshape(-1, 3), corners(np.array([attr(c) for c in cl]), np.array(nr))


def build_cabin(bodyV, Tb, Ab, meshes, shift):
    """The mod's own cabin and trunk (cabin.py) inside this body: shell rays against the closed car (centred), shell
    faces in a door opening coded for the shader. -> (points, tris, attrs) centred, to join the body."""
    cy, zmid = shift[1], shift[2]
    cls = uv1_class(Ab)
    doors = {p: (P, t[uv1_class(a) == 0]) for p, P, t, a in meshes}
    bvh = {"body": bvh_of([(bodyV, Tb[cls == 0])]),
           "glass": bvh_of([(bodyV, Tb[cls == 2])] + [(P, t[uv1_class(a) == 2]) for _, P, t, a in meshes]),
           "door": bvh_of(list(doors.values()))}
    belt, trunk_floor = BELT_Z - zmid, GATE_Z - zmid - cab.TRUNK_DROP
    o = Vector((0, cab.TRUNK_Y, trunk_floor + 0.1))       # the shell's rear end: tailgate inner panel / bumper behind
    rear = min(h[3] for b in bvh.values() for h in (b.ray_cast(o, Vector((0, -1, 0))),) if h[0] is not None)
    trunk_end = cab.TRUNK_Y - rear + cab.CABIN_INSET
    if C.get("CABIN_REAR_Y") is not None:          # a pickup: the cabin ends at the bed's front wall (the bed is apart)
        trunk_end = C["CABIN_REAR_Y"]
    arch = (REAR_ARCH[0] - cy, REAR_ARCH[1] - zmid, REAR_ARCH[2])
    (y0, z0), (y1, z1) = LINES["S"]
    opening = dict(y=tuple(y - cy for y in DOOR_Y), sill=SILL_Z - zmid, gate=GATE_Z - zmid,
                   seam=lambda z: y0 + (y1 - y0) * (z + zmid - z0) / (z1 - z0) - cy,
                   each={p: bvh_of([d]) for p, d in doors.items()})
    print(f"CABIN trunk floor z {trunk_floor:.3f}, rear wall y {trunk_end:.3f}")
    ob = cab.cabin_mesh(bvh, belt, trunk_floor, trunk_end, arch, opening)
    ob.data.attributes.new("liner", "BOOLEAN", "FACE")
    V, T, A, _ = pv.soup(ob, np.zeros(3))
    bpy.data.objects.remove(ob)
    return V, T, A


def cut_z(P, t, a, rows, zc):
    """Triangles `rows` of (P, t, a: corner attributes) that cross z = zc cut along it (DOOR_INNER: its colour edge on
    the line, not the big triangles' zigzag by centre; tesla-cc-cabin-r1). The piece on the lone corner's side keeps the
    row, the other two are appended (winding kept); new corners interpolate the attributes. -> P, t, a, rows + new."""
    P, t, a = list(P), list(t), list(a)
    new = []
    for r in rows:
        z = np.array([P[i][2] for i in t[r]]) > zc
        if z.all() or not z.any():
            continue
        lone = int(np.flatnonzero(z == (z.sum() == 1))[0])
        o = [(lone + 1) % 3, (lone + 2) % 3]
        tri, att = t[r], a[r]
        pts = []
        for j in o:
            p0, p1 = P[tri[lone]], P[tri[j]]
            s = (zc - p0[2]) / (p1[2] - p0[2])
            P.append(p0 + s * (p1 - p0))
            pts.append((len(P) - 1, att[lone] + s * (att[j] - att[lone])))
        (q1, a1), (q2, a2) = pts
        t[r], a[r] = np.array([tri[lone], q1, q2]), np.stack([att[lone], a1, a2])
        t += [np.array([q1, tri[o[0]], tri[o[1]]]), np.array([q1, tri[o[1]], q2])]
        a += [np.stack([a1, att[o[0]], att[o[1]]]), np.stack([a1, att[o[1]], a2])]
        new += [len(t) - 2, len(t) - 1]
    return np.array(P), np.array(t), np.array(a), np.concatenate([rows, np.array(new, int)])


def pillar_cover(V, T, glass, pane, cab_attr):
    """PILLAR_COVER (optional, Cybercab) {pairs: ((pane A, pane B), ..), gap, depth, cell}: an inner trim across the
    gap between two window panes (GLASS_ZONES names), from the panes' own edges: along every open edge of A whose
    two ends have B within `gap` across it (not along it: the windscreen's top edge by the door glass's corner), two
    quads from A's edge in to a ridge `depth` x the gap behind the gap's middle (against both panes' normals) and out
    to B's nearest points, facing the cabin. The A pillar of a body whose panes
    are a skin over a thin corner (Cybercab r11: windscreen to door glass 5-20 cm): seen through the windscreen the
    far pillar's reversed skin stood edge on, a grey line with the ground through the door glass behind it (e2e
    cc7a arch-m-S0)."""
    pc = C["PILLAR_COVER"]
    pid = np.unique(np.round(V / 1e-5).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
    fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)
    tris, nin, gaps = [], [], []
    for a, b in pc["pairs"]:
        sa, sb = glass & (pane == GLASS_ZONES.index(a)), glass & (pane == GLASS_ZONES.index(b))
        if not (sa.any() and sb.any()):
            continue
        bb = bvh_of([(V, T[sb])])
        tri, n_a = T[sa], fn[sa]
        ed = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
        _, inv, cnt = np.unique(np.sort(pid[ed], 1), axis=0, return_inverse=True, return_counts=True)
        open_ = cnt[inv.ravel()] == 1
        memo = {}       # one ridge point per edge vertex (its first face's normal): per edge, the faces cracked apart
        for (i, j), na in zip(ed[open_], np.tile(n_a, (3, 1))[open_]):
            ends = []
            for v in (i, j):
                if pid[v] not in memo:
                    p = V[v]
                    q, nb, _, d = bb.find_nearest(Vector(p), pc["gap"])
                    if q is not None:
                        n = na + np.array(nb)
                        n /= np.linalg.norm(n)
                        q = np.array(q)
                        memo[pid[v]] = (p, q, (p + q) / 2 - n * pc["depth"] * d, n)
                    else:
                        memo[pid[v]] = None
                if memo[pid[v]] is None:
                    break
                ends.append(memo[pid[v]])
            if len(ends) < 2:
                continue
            (p0, q0, m0, n0), (p1, q1, m1, n1) = ends
            e, g = p1 - p0, (q0 + q1 - p0 - p1) / 2
            if abs(e @ g) > 0.8 * np.linalg.norm(e) * np.linalg.norm(g):
                continue
            gaps += [np.linalg.norm(q0 - p0), np.linalg.norm(q1 - p1)]
            for quad, away in (((p0, p1, m1, m0), q0), ((m0, m1, q1, q0), p0)):   # facing away from the other pane
                for t3 in ((quad[0], quad[1], quad[2]), (quad[0], quad[2], quad[3])):
                    nt = np.cross(t3[1] - t3[0], t3[2] - t3[0])
                    tris.append(t3 if nt @ (away - t3[0]) < 0 else (t3[0], t3[2], t3[1]))
                    nin.append(-(n0 + n1))
    P = np.array(tris, float).reshape(-1, 3, 3)
    # lit as one surface facing in (against the panes): the panes' dense, ragged edges folded the faces over each
    # other, light chevrons along the pillar
    n = np.array(nin, float).reshape(-1, 3)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    print(f"PILLAR_COVER {len(P)} tris, gap {min(gaps, default=0):.4f}-{max(gaps, default=0):.4f}")
    return P.reshape(-1, 3), np.arange(3 * len(P)).reshape(-1, 3), corners(cab_attr(pc["cell"]), n)


def cowl_shelf(V, T, glass, pane, solid, cab_attr):
    """COWL_SHELF (optional, Cybercab) {reach, cell}: a strip from the windscreen's (WinT) bottom edge back (level,
    against the edge's way out of the pane) and down at 45 degrees to the first face of solid (the cabin: the body's
    trim at the glass's foot stopped it at once; level, it passed over the dash's top beside the middle) within
    `reach`, facing up and back: the slot between the glass's foot and the dash's front opened into the nose, whose
    walls face the wheel wells (Cybercab r11: through the windscreen's foot from behind and the sides, the ground
    showed along it)."""
    cs = C["COWL_SHELF"]
    sa = glass & (pane == GLASS_ZONES.index("WinT"))
    pid = np.unique(np.round(V / 1e-5).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
    tri = T[sa]
    fn = np.cross(V[tri[:, 1]] - V[tri[:, 0]], V[tri[:, 2]] - V[tri[:, 0]])
    fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)
    ed = np.concatenate([tri[:, [0, 1, 2]], tri[:, [1, 2, 0]], tri[:, [2, 0, 1]]])   # edge, third corner
    _, inv, cnt = np.unique(np.sort(pid[ed[:, :2]], 1), axis=0, return_inverse=True, return_counts=True)
    open_ = cnt[inv.ravel()] == 1
    bottom, way = [], {}
    for (i, j, k), n in zip(ed[open_], np.tile(fn, (3, 1))[open_]):
        p0, p1 = V[i], V[j]
        t = np.cross(p1 - p0, n)
        t = t / np.linalg.norm(t) * np.sign(t @ ((p0 + p1) / 2 - V[k]))   # in the pane's plane, out of it
        # out of the pane forward, level: the bottom edge only (not the sides, the top). r13's foot lies level for its
        # last 6 cm (the cowl's smooth arc), where the pane's downhill (and normal's back) direction was undefined
        th = np.array([t[0], t[1], 0.0]) / max(math.hypot(t[0], t[1]), 1e-12)
        if th[1] < 0.7:
            continue
        bottom.append((i, j))
        for v in (pid[i], pid[j]):
            way[v] = way.get(v, 0) + th
    # one ray per corner (its edges' mean way out): per edge, a shared corner's two rays parted and the strips
    # between them let the nose through (r13: iso NE / SW 36 rays each)
    hit = {}
    for v, th in way.items():
        p = V[np.flatnonzero(pid == v)[0]]
        d = (Vector((-th[0], -th[1], 0.0)).normalized() + Vector((0, 0, -1))).normalized()
        h = solid.ray_cast(Vector(p) + Vector((0, 0, -1e-3)), d, cs["reach"])[0]
        hit[v] = None if h is None else np.array(h) + (0, 0, 1e-3)
    tris = []
    for i, j in bottom:
        p0, p1, h0, h1 = V[i], V[j], hit[pid[i]], hit[pid[j]]
        if h0 is None or h1 is None:
            continue
        for t3 in ((p0, p1, h1), (p0, h1, h0)):
            nt = np.cross(t3[1] - t3[0], t3[2] - t3[0])
            tris.append(t3 if nt[2] > 0 else (t3[0], t3[2], t3[1]))
    n_edges = len(bottom)
    P = np.array(tris, float).reshape(-1, 3, 3)
    n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    print(f"COWL_SHELF {len(P)} tris on {n_edges} bottom edges")
    return P.reshape(-1, 3), np.arange(3 * len(P)).reshape(-1, 3), corners(cab_attr(cs["cell"]), n)


def pieces(car, c, shift):
    """Whole car -> body FBX and doors FBX (slab doors, VehicleSkeleton, hinge keys). -> triangles per piece."""
    V, T, A, _ = pv.soup(car, shift)
    me = car.data
    tf = np.repeat(np.arange(len(me.polygons)), [p.loop_total - 2 for p in me.polygons])
    cutout = FRUNK_TUB and FRUNK_TUB.get("cutout")
    if cutout:
        # Seal only the source panel gaps, not the new cut edges: the tub has its own jamb.
        seal_tri = T, ((c["part"] == 0) & (c["paint"] | c["carbon"]))[tf]
        V, T, A, tf = frunk_cutout(V, T, A, tf, c, cutout)
    part, glass, mirror = c["part"][tf], c["glass"][tf], c["mirror"][tf]
    panel = (c["paint"] | c["carbon"])[tf]                # body panels, whatever their colour (CARBON's are black)
    part0 = part                                          # (slab_seam_dark: a door's strips along its grooves stay seams)
    if C.get("DOOR_GROOVE_BODY"):   # (Cybercab) a door seam's whole V groove (prep grooves()) on the body: its door half
        # (Trim on the door's panel) went out with the open door past its edge strips, a 2.5 mm dark lip drawn as a
        # dashed line. Its faces: a door's Trim faces with every corner within 4 mm of the seam (the V's bottom, the
        # door Trim edges shared with the body's Trim): the cut 2.5 mm out, 2 mm up, measured up to 3.8 mm; the door's
        # other trim (belt, mirror base) from 4.1 mm. Here, not in classify: there the UVs repacked and the textures
        # moved; in prep the panel change re-held the Trim's seams in the decimation and moved every vertex
        part = part.copy()
        P, pk = np.unique(np.round(V, 6), axis=0, return_inverse=True)
        pk = pk.ravel()[T]
        trim = c["obj"][tf] == "Trim"
        on_body = np.zeros(len(P), bool)
        on_body[pk[trim & (part == 0)]] = True
        for d in ("DoorFrontLeft", "DoorFrontRight"):
            door = trim & (part == PARTS.index(d))
            e = pk[door][:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)
            a, b = P[e[on_body[e].all(1)]].transpose(1, 0, 2)
            vs = np.unique(pk[door])
            q, ab = P[vs][:, None] - a, b - a
            s = np.clip((q * ab).sum(2) / np.maximum((ab * ab).sum(1), 1e-18), 0, 1)
            near = np.zeros(len(P), bool)
            near[vs] = np.linalg.norm(q - s[..., None] * ab, axis=2).min(1) < 0.004 * K
            g = door & near[pk].all(1)
            part[g] = 0
            print(f"DOOR_GROOVE_BODY {d}: {int(g.sum())} of {int(door.sum())} trim tris, seam {len(a)} edges")
    # SHELL_OBJS (Model Y L's Blade_YL): closed solids riding a door, outer faces only like the mirror cap (a slab's
    # inner copy of a face along the door's offset lay in that face's plane: dark depth fight on the spoiler's ends)
    shell = np.isin(c["obj"][tf], C.get("SHELL_OBJS", ()))

    def cab_attr(cell):
        return np.array([0, 0, pv.CABIN_UV1_U - CELL[cell], 0, 0, 0, 1], float)
    back_liner = ~glass & ((part == 0) & panel | (part > 0) & ~panel)
    if C.get("WORDMARK"):    # (Cybercab) no reversed copies under its wordmarks: 3 mm over their panel's skin, whose
        back_liner &= ~np.array([str(o).startswith("Badge_WORD_") for o in c["obj"][tf]])   # slab is behind them
    # TRIM_BACKS (optional, Cybercab int-r10): the body's non-panel faces (black trim: the rear arches' lips) whose centre
    # is in one of these boxes ((lo, hi), ...; centred mesh coords) get the reversed liner copy too. Behind the cabin the
    # trunk walls' top drops below them, and through the windscreen's top corners (the game's front views) their culled
    # backs let the ground through: light triangles, cabin-r2 e_windscreen; at the windscreen's lower corners (r11) the
    # A pillars' black feet let the sky through from inside
    if C.get("TRIM_BACKS"):
        ctr = V[T].mean(1)
        for lo, hi in C["TRIM_BACKS"]:
            lo, hi = np.array(lo) + shift, np.array(hi) + shift
            back_liner |= (part == 0) & ~glass & ~panel & np.all((ctr >= lo) & (ctr <= hi), 1)
    # TRIM_BACKS_GLASS (optional, Cybercab): every body non-panel face (window surrounds, the B pillar's divider, the A
    # pillars' feet) with a corner or its centre within this distance of a window pane gets it too, from the panes
    # themselves, so a new body round needs no boxes: from inside, a culled divider between the door glass and the
    # quarter light let the sky through (e2e cc7a vd-day-driver-e)
    if C.get("TRIM_BACKS_GLASS"):
        win = glass & (c["pane"][tf] >= 0) & (c["pane"][tf] != GLASS_ZONES.index("LightBarL"))
        gw = bvh_of([(V, T[win])])
        cand = np.nonzero((part == 0) & ~glass & ~panel & ~back_liner)[0]
        r = C["TRIM_BACKS_GLASS"]
        near = [any(gw.find_nearest(Vector(p), r)[0] is not None for p in (*V[T[i]], V[T[i]].mean(0))) for i in cand]
        back_liner[cand[near]] = True
        print(f"TRIM_BACKS_GLASS {int(np.sum(near))} faces within {r} of the panes")

    def backs(sel, recolour, base, up=None):
        """Reversed copies on their own vertices (the FBX import keeps one of two faces on the same vertices). up (the
        body's, LINER_UP): those whose centre is over the belt + dz and ahead of y (centred) that cell instead."""
        n = int(sel.sum())
        a = A[sel][:, [0, 2, 1]].copy()
        a[..., 4:] *= -1
        if recolour:
            a[..., :4] = cab_attr("liner")[:4]
        if recolour and up:
            ctr = V[T[sel]].mean(1)
            a[(ctr[:, 2] > BELT_Z + up["dz"]) & (ctr[:, 1] > up["y"] + shift[1]), :, :4] = cab_attr(up["cell"])[:4]
        return V[T[sel][:, [0, 2, 1]]].reshape(-1, 3), base + np.arange(3 * n).reshape(-1, 3), a
    # no reversed glass on Model Y: every source pane is a closed slab (outer and inner face 0.9 mm apart, the rim), so
    # its inner face already shows the glass from inside; a reversed outer face on top put two layers there (darker,
    # and the two crossed where their triangulations differ). A source with one-sided panes (GLASS_BACKS) gets reversed
    # copies of those panes, drawn after the outer ones: else an open door's window and the far side's windows, seen
    # from inside or through the near glass, had no glass (feat/edges-1025 back_glass). Not the windscreen or roof:
    # the camera never sees their inside
    gback = glass & np.isin(c["pane"][tf], [GLASS_ZONES.index(z) for z in GLASS_BACKS])
    back_sets = lambda sel: ((sel & back_liner, True),) + (((sel & gback, False),) if gback.any() else ())  # noqa: E731
    body_t, body_a, bodyV = [T[part == 0]], [A[part == 0]], V
    # LINER_UP (optional, Cybercab: rider guide 05, the headliner and pillars light grey): {cell, dz, y}
    adds = [backs(sel, rec, 0, C.get("LINER_UP")) for sel, rec in back_sets(part == 0)]
    gb = bvh_of([(V, T[glass])])
    solid = bvh_of([(V, T)]) if SEAL_CLIP else None
    seams = None
    if C.get("SEAL_RIBBON"):    # points along every panel's open edges, all parts (seals: a gap has another across)
        from mathutils.kdtree import KDTree
        # `skip`: parts without (nor partners for) them (Model S's liftgate: its bottom edge over the bumper)
        skip = [PARTS.index(nm) for nm in pv.DOORS if nm in C["SEAL_RIBBON"].get("skip", ())]
        tri = T[panel & ~np.isin(part, skip)]
        ed = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
        pid = np.unique(np.round(V / 1e-5).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
        _, inv, cnt = np.unique(np.sort(pid[ed], 1), axis=0, return_inverse=True, return_counts=True)
        b = cnt[inv.ravel()] == 1
        oe, op = ed[b], np.tile(part[panel & ~np.isin(part, skip)], 3)[b]
        pts, pp = [], []
        for p, q, k in zip(V[oe[:, 0]], V[oe[:, 1]], op):       # every 4 mm along each edge
            for f in np.linspace(0, 1, max(2, int(np.linalg.norm(q - p) / 0.0033) + 1)):
                pts.append(p + (q - p) * f)
                pp.append(k)
        kd = KDTree(len(pts))
        for i, p in enumerate(pts):
            kd.insert(Vector(p), i)
        kd.balance()
        seams = (kd, pp)
    # SEAL_FULL: the body's side of those parts' gaps full too (Model S: with SEAL_COVER and the short SEAL the
    # strips along the liftgate's sides went, and the open liftgate's gap to the C-pillar showed the ground)
    fullk = [PARTS.index(nm) for nm in pv.DOORS if nm in C.get("SEAL_FULL", ())]
    near_full = bvh_of([(V, T[np.isin(part, fullk)])]) if fullk else None
    if not cutout:
        seal_tri = T, (part == 0) & panel
    adds += [seals(V, *seal_tri, cab_attr("base"), gb, solid, seams and (*seams, 0), near_full=near_full)]
    lines = seam_lines(V, T, part, panel, gb) if C.get("SEAM_LINE") else {}
    adds += [lines[0]] if 0 in lines else []
    adds += [groove_line(V, T, part, panel)] if C.get("GROOVE_LINE") else []
    adds += [bar_strip(V, T, A, part, c["obj"][tf])] if C.get("BAR_WIDE") else []
    for v, t, a in adds:
        body_t.append(t + len(bodyV))
        bodyV = np.concatenate([bodyV, v])
        body_a.append(a)
    conv = np.array(Matrix.Rotation(-math.pi / 2, 3, "X"))
    meshes, hinges, strips, elbows, upper, stows, cab_a = [], {}, {}, {}, {}, {}, {}
    mat = bpy.data.materials.new(pv.NAME)
    for pname, (sd, axis, ang, secs) in pv.DOORS.items():
        k = PARTS.index(pname)
        sel = part == k
        lid = pname == "EngineDoor"
        off = (np.array([-sd, 0, 0]) if sd else np.array((0, 0, -1) if lid else pv.GATE_IN)) * pv.DOOR_T
        if axis == "falcon":     # the inner panel in towards the cabin below the elbow, down under the roof part
            w = np.clip((V[:, 2] - FALCON["elbow"][1] + 0.12) / 0.12, 0, 1)
            d = np.column_stack([-sd * (1 - w), np.zeros(len(V)), -w])
            off = d / np.linalg.norm(d, axis=1, keepdims=True) * pv.DOOR_T
        if lid and C.get("LID_TILT"):    # (y0, y1, k) Model X: the lid's inner panel also k back per unit down, from
            y0, y1, k = C["LID_TILT"]    # none at y0 to all at y1 (its front lip's twin stood out of the nose below)
            w = np.clip((V[:, 1] - y0) / (y1 - y0), 0, 1)
            d = np.column_stack([np.zeros(len(V)), -k * w, -np.ones(len(V))])
            off = d / np.linalg.norm(d, axis=1, keepdims=True) * pv.DOOR_T
        skin = sel & panel & ~mirror & ~shell            # the mirror cap: outer faces only (a closed shell)
        pub = None
        if ang == "roll":                                # the tonneau: strips of its own (tonneau_strips)
            P, t, a, strips[pname] = tonneau_strips(V[np.unique(T[sel])], cab_attr)
        elif ang == "stow":                              # the soft top: its own strips, no slab (soft_strips)
            P, t, a, stows[pname] = soft_strips(V, T, A, sel, shift)
        else:
            # the belt in V's frame (pre-centre: soup + shift; the centred BELT_Z - zmid made every edge strip of a door
            # the liner's, its lowest point 0.25 over the ground, the centred belt 0.145: Cybercab cabin-r2, 242 of 1,163
            # strips over the belt on the front left door). The lids (the hood: EngineDoor; Cybercab and Semi have none)
            # keep every strip the liner's: their skin's edge sampled a baked stripe band (Model 3) and their grooves
            # (Roadster) into a light / dark comb (p09 S1). With SLAB_SHUT_SEEN the tailgate / trunk lid (TrunkDoor)
            # keeps its published strips (pub) whole
            belt = -np.inf if lid else BELT_Z
            slab = lambda bz: pv.slab(V, T, A, skin, off, cab_attr("dash"), bz,  # noqa: E731
                                      outer_extra=sel & ~skin, by_pos=bool(C.get("SPLIT_COLOURS")))
            P, t, a, sedge = slab(belt)
            if sd and C.get("SLAB_SEAM_DARK"):
                a = slab_seam_dark(V, T[skin], T[part0 == k], a, cab_attr("dash"), gb, *C["SLAB_SEAM_DARK"])
            if sd and C.get("SLAB_SKIN_NORMALS"):
                a = slab_skin_normals(V, T[skin], A[skin], a, by_pos=bool(C.get("SPLIT_COLOURS")))
            if C.get("SLAB_SHUT_SEEN"):     # the published slab (centred belt): seen strips' colours, the cabin's doors
                pub = slab(BELT_Z - shift[2])[2]
            if pub is not None and pname == "TrunkDoor":   # (p09 review) shut-seen gave Model S's open tailgate foot
                a = pub                                     # a red / grey / dark red patchwork
            elif pub is not None and not lid:   # t past the piece's outer faces (in T, its glass taken out)
                n0 = int(sel.sum())
                a = slab_shut_seen(V, T[~glass], (back_liner | (part > 0) & panel)[~glass], P, t[n0:],
                                   np.concatenate([T[sel & ~glass], t[n0:]]), a, len(sedge), pub, belt)
            if sd and C.get("DOOR_INNER"):  # (Cybercab: rider guide pp.7 / 11, ERG p.19) the inner panel's cell (cell);
                di = C["DOOR_INNER"]         # optional upper = (cell, dz): over the belt + dz that cell, cut on that line
                n0 = int((sel & ~skin).sum() + skin.sum())
                inner = np.arange(n0, n0 + int(skin.sum()))
                if "upper" in di:
                    zc = BELT_Z + di["upper"][1]
                    P, t, a, inner = cut_z(P, t, a, inner, zc)
                    hi = P[t[inner]].mean(1)[:, 2] > zc
                    a[inner[hi], :, :4] = cab_attr(di["upper"][0])[:4]
                    inner = inner[~hi]
                a[inner, :, :4] = cab_attr(di["cell"])[:4]
            # SEAL_NONE (optional): parts without seal strips (Cybercab's lid: its prep panels share their edges, no gap
            # to close; clipped where they met the tail lamp bar, the bottom edge's strips hung under the open lid as
            # a dashed black line)
            extra = [backs(bsel, rec, 0) for bsel, rec in back_sets(sel)] + ([] if pname in C.get("SEAL_NONE", ()) else [
                seals(V, T, skin, cab_attr("base"), gb, solid, seams and k not in skip and (*seams, k) or None,
                      full=pname in C.get("SEAL_FULL", ()))]) + ([lines[k]] if k in lines else [])
            if pname == "TrunkDoor" and BED_TUB and BED_TUB.get("shade"):    # inner panel: the bed walls' bands
                extra.append(gate_bands(P, t, a, cab_attr))
            for v, bt, ba in extra:
                t = np.concatenate([t, bt + len(P)])
                P = np.concatenate([P, v])
                a = np.concatenate([a, ba])
        if sd:      # door card details on the inner panel (the slab alone was one flat grey sheet: user image 12)
            front = pname.startswith("DoorFront")
            ys = (DOOR_Y[1], DOOR_Y[0]) if front else (DOOR_Y[2], DOOR_Y[1])
            ob = cab.door_card(bvh_of([(P, t)]), sd, ys, BELT_Z, "front" if front else "rear")
            v, bt, ba, _ = pv.soup(ob, np.zeros(3))
            bpy.data.objects.remove(ob)
            t = np.concatenate([t, bt + len(P)])
            P = np.concatenate([P, v])
            a = np.concatenate([a, ba])
        if lid:     # the front trunk in the body, under the lid's outline
            Pt, tt, at_ = frunk_tub(V, T, skin, T[part == 0], cab_attr)
            body_t.append(tt + len(bodyV))
            bodyV = np.concatenate([bodyV, Pt])
            body_a.append(at_)
        dv = V[np.unique(T[sel])]
        if axis == "falcon":     # FALCON: the roof hinge and the elbow (|x|, z); the two bones split at the elbow
            (hx, hz), (ex, ez), (sx, sz) = FALCON["hinge"], FALCON["elbow"], FALCON["side"]
            h = np.array([sd * hx, 0.0, hz])
            elbows[pname] = np.array([sd * ex, 0.0, ez]) - shift
            # upper bone: inboard / above the line through the elbow that halves the corner between the roof (towards
            # the hinge) and the side glass (towards FALCON side); a slab's inner twin (P[n + i], n = len(V)) goes
            # with its outer vertex
            r_, s_ = (np.array(v, float) / np.linalg.norm(v) for v in ((ex - hx, hz - ez), (ex - sx, sz - ez)))
            nv = (r_ - s_) / np.linalg.norm(r_ - s_)
            ref = P.copy()
            ref[:2 * len(V)] = np.concatenate([V, V])
            upper[pname] = (ex - np.abs(ref[:, 0])) * nv[0] + (ref[:, 2] - ez) * nv[1] > 0
        elif pname in C.get("DOOR_HINGE", {}):   # a hinge point of the car's (pre-centre grid; Cybercab's butterfly
            h = np.array(C["DOOR_HINGE"][pname], float)   # doors turn about a raked axis at the A-pillar's foot)
        elif sd:
            low = dv[dv[:, 2] < BELT_Z]
            yh = low[:, 1].max()
            near = low[low[:, 1] > yh - 0.05]
            h = np.array([sd * (sd * near[:, 0]).max(), yh, 0.0])
        elif lid:
            mid = dv[np.abs(dv[:, 0]) < 0.08]
            h = np.array([0.0, *mid[np.argmin(mid[:, 1]), 1:]])
        elif ang in ("roll", "stow"):       # the tonneau: its front edge (strip 0, the canister lid; not a hinge)
            mid = dv[np.abs(dv[:, 0]) < 0.08]
            h = np.array([0.0, *mid[np.argmax(mid[:, 1]), 1:]])
        elif GATE_HINGE == "front":         # sedan trunk lid: hinged under the rear window's foot, its front edge
            mid = dv[np.abs(dv[:, 0]) < 0.08]
            h = np.array([0.0, *mid[np.argmax(mid[:, 1]), 1:]])
        elif GATE_HINGE == "bottom":        # pickup tailgate: its lower edge, at the inner panel (level with the bed floor)
            low = dv[np.argmin(dv[:, 2])]
            h = np.array([0.0, low[1] + pv.DOOR_T * pv.GATE_IN[1], low[2]])
        else:                               # hatch: the tailgate's top edge; GATE_HINGE_DROP (Model X) that much lower:
            # a crowned roof's front edge sits under a hinge at its top, so its sides swung back and up off the roof
            h = np.array([0.0, dv[:, 1].max(), dv[:, 2].max() - C.get("GATE_HINGE_DROP", 0.0)])
        hinges[pname] = h - shift
        meshes.append((pname, P - shift, t, a))
        if pub is not None:     # (SLAB_SHUT_SEEN) for build_cabin, whose shell rays meet the doors' paint: the paint
            cab_a[pname] = np.concatenate([pub, a[len(pub):]])    # strips moved its walls (Model X: through the glass)
        print(f"DOOR {pname}: {int(sel.sum())} faces, {len(t)} tris, hinge {np.round(h, 3).tolist()}")
    for build, cfg in ((bed_tub, "BED_TUB"), (roof_bar, "ROOF_BAR"), (cell_prisms, "CELL_PRISMS")):   # a pickup's bed, its
        # roof light bar, palette-cell solids (no skin island: the skin's layout stays)
        if C.get(cfg):
            Pt, tt, at_ = build(bodyV, np.concatenate(body_t), cab_attr)
            body_t.append(tt + len(bodyV))
            bodyV = np.concatenate([bodyV, Pt])
            body_a.append(at_)
    bpy.data.objects.remove(car)
    # (a stowing soft top is no wall of the cabin: the shell's rays pass it, so none of the shell stays up there with
    # the top stowed)
    cv, ct, ca = build_cabin(bodyV - shift, np.concatenate(body_t), np.concatenate(body_a),
                             [(p, P, t, cab_a.get(p, a)) for p, P, t, a in meshes if p not in stows], shift)
    body_t.append(ct + len(bodyV))
    bodyV = np.concatenate([bodyV, cv + shift])
    body_a.append(ca)
    # PILLAR_COVER, COWL_SHELF: after the cabin (its shell's rays must not meet them; the shelf reaches the dash)
    trims = [pillar_cover(V, T, glass, c["pane"][tf], cab_attr)] if C.get("PILLAR_COVER") else []
    if C.get("COWL_SHELF"):
        trims.append(cowl_shelf(V, T, glass, c["pane"][tf], bvh_of([(cv + shift, ct)]), cab_attr))
    for v, t, a in trims:
        body_t.append(t + len(bodyV))
        bodyV = np.concatenate([bodyV, v])
        body_a.append(a)
    Tb, Ab = np.concatenate(body_t), np.concatenate(body_a)
    body = pv.soup_object(pv.NAME, bodyV - shift, Tb, Ab, mat)
    # glass drawn last (template part CabinGlass, Liftgate.lua): every window in a static model drawn after every door,
    # so it blends over a far door instead of hiding it by depth (models.md 8). The body's glass moves there (below,
    # after skf_doors.blend keeps the whole body for view / appcar); each door keeps its window and the glass model
    # gets a closed copy, both tagged with the door's shell bit number k in UV1 u (+ GLASS_DOOR_U x k): the frag draws
    # the door's own window while bit k is set (open or swinging) and the copy while it is clear
    gb_ = uv1_class(Ab) == 2
    gl_v, gl_t, gl_a, n = [bodyV - shift], [Tb[gb_]], [Ab[gb_]], len(bodyV)
    for i, (pname, P, t, a) in enumerate(meshes):
        g = uv1_class(a) == 2
        if not g.any():
            continue
        if pname not in cab.SHELL_DOORS:
            raise SystemExit(f"{pname}: glass but no shell bit (cabin.SHELL_DOORS)")
        a = a.copy()
        a[g, :, 2] += pv.GLASS_DOOR_U * (cab.SHELL_DOORS.index(pname) + 1)
        meshes[i] = (pname, P, t, a)
        gl_v.append(P)
        gl_t.append(t[g] + n)
        gl_a.append(a[g])
        n += len(P)
    glass_ob = pv.soup_object(pv.NAME + "_Glass", np.concatenate(gl_v), np.concatenate(gl_t), np.concatenate(gl_a), mat)
    arm = bpy.data.objects.new("VehicleSkeleton", bpy.data.armatures.new("VehicleSkeleton"))
    bpy.context.scene.collection.objects.link(arm)
    pv.select_only(arm)
    bpy.ops.object.mode_set(mode="EDIT")
    for pname in pv.DOORS:          # bones at the origin, unrotated: bind = identity (models.md 9); a rolling cover's
        nb = ROLL_N if pname in strips else C["SOFT_TOP"]["n"] if pname in stows else 2 if pname in upper else 1
        for s in range(nb):   # strips / a soft top's strips / a falcon door's lower part get <part>_bone<s>
            eb = arm.data.edit_bones.new(pname + "_bone" + (str(s) if s else ""))    # part get <part>_bone<s>
            eb.head, eb.tail = Vector((0, 0, 0)), Vector((0, 0.3, 0))
    bpy.ops.object.mode_set(mode="OBJECT")
    obs = [arm]
    for pname, P, t, a in meshes:
        af = a.copy()
        af[..., 4:] = a[..., 4:] @ conv.T
        ob = pv.soup_object(pname, P @ conv.T, t, af, mat)
        if pname in strips:
            for s in range(ROLL_N):
                ob.vertex_groups.new(name=pname + "_bone" + (str(s) if s else "")).add(
                    np.flatnonzero(strips[pname][0] == s).tolist(), 1.0, "REPLACE")
        elif pname in stows:             # soft top: strip s on _bone<s> (soup_object keeps every point: one per corner)
            for s in range(C["SOFT_TOP"]["n"]):
                ob.vertex_groups.new(name=pname + "_bone" + (str(s) if s else "")).add(
                    np.flatnonzero(stows[pname][0] == s).tolist(), 1.0, "REPLACE")
        elif pname in upper:             # falcon door: upper part on _bone, lower on _bone1 (soup_object keeps the used
            up = upper[pname][np.unique(t.ravel())]          # points in index order)
            ob.vertex_groups.new(name=pname + "_bone").add(np.flatnonzero(up).tolist(), 1.0, "REPLACE")
            ob.vertex_groups.new(name=pname + "_bone1").add(np.flatnonzero(~up).tolist(), 1.0, "REPLACE")
        else:
            ob.vertex_groups.new(name=pname + "_bone").add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
        ob.parent = arm
        ob.modifiers.new("arm", "ARMATURE").object = arm
        obs.append(ob)
    sc = bpy.context.scene
    sc.render.fps = pv.CLIP_FPS
    ad = arm.animation_data_create()
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"

    def hinge_pose(pname, o):
        """Part pname open by o (0..1): turned its angle x o about its axis through its hinge; DOOR_LIFT (optional,
        cars/<car>.py {part: (x, y, z) pre-centre grid}, the Roadster 2's wing rising on its struts) also moves it that
        far x o."""
        q = Quaternion(Vector(conv @ np.array(pv.DOORS[pname][1], float)), math.radians(pv.DOORS[pname][2] * o))
        h = Vector(conv @ hinges[pname])
        lift = Vector(conv @ (np.array(C.get("DOOR_LIFT", {}).get(pname, (0.0, 0.0, 0.0)), float) * o))
        return h - q @ h + lift, q

    def falcon_pose(pname, s, o):
        """Falcon door open by o: the upper part (s 0) turns up about the roof hinge; the lower part (s 1) turns with
        it and folds back out at the elbow: q1 q2, (h1 - q1 h1) + q1 (h2 - q2 h2)."""
        t1, t2 = pv.DOORS[pname][2]
        ax = Vector(conv @ np.array((0.0, 1.0, 0.0)))
        q1, h1 = Quaternion(ax, math.radians(t1 * o)), Vector(conv @ hinges[pname])
        if not s:
            return h1 - q1 @ h1, q1
        q2, h2 = Quaternion(ax, math.radians(t2 * o)), Vector(conv @ elbows[pname])
        return h1 - q1 @ h1 + q1 @ (h2 - q2 @ h2), q1 @ q2

    def roll_pose(pname, s, o):
        """Strip s of a rolling cover, open by o (0..1): the cover slides to the front as one, each strip at most to
        strip 0's place, sinking under the strips ahead of it as it passes under strip 0 (a stack: the canister)."""
        _, fwd, n, L = strips[pname]
        w = L / ROLL_N
        d = o * (ROLL_N - 1) * w
        sink = s * 1.05 * C["TONNEAU_T"] * min(max(d / w - (s - 1), 0.0), 1.0)
        return Vector(conv @ (fwd * min(d, s * w) - n * sink)), Quaternion()

    def stow_pose(pname, s, o):
        """Strip s of a stowing soft top, open by o (0..1): every strip's front edge o x the travel further along the
        path (soft_strips; open, the last strip's rear edge on the path's end), the strip turned about x onto the
        path's chord from there to its rear edge's spot. Position and rotation only: the engine's blend drops scale."""
        _, fr, rr, path, cum = stows[pname]
        at = lambda u: np.array([0.0, np.interp(u, cum, path[:, 0]), np.interp(u, cum, path[:, 1])])  # noqa: E731
        d = o * (cum[-1] - rr[-1])
        f0, r0, f1, r1 = at(fr[s]), at(rr[s]), at(fr[s] + d), at(rr[s] + d)
        phi = math.atan2(*(r1 - f1)[[2, 1]]) - math.atan2(*(r0 - f0)[[2, 1]])
        q = Quaternion(Vector(conv @ np.array((1.0, 0.0, 0.0))), math.atan2(math.sin(phi), math.cos(phi)))
        return Vector(conv @ f1) - q @ Vector(conv @ f0), q
    end = 1
    for pname, (_, axis, ang, secs) in pv.DOORS.items():
        act = bpy.data.actions.new(pname + "_closing")
        act.use_fake_user = True
        ad.action = act
        last = 1 + round(secs * pv.CLIP_FPS)
        end = max(end, last)
        for fr in range(1, last + 1):
            u = (fr - 1) / (last - 1)
            o = 1 - u * u * (3 - 2 * u)
            for pb in arm.pose.bones:
                bp, _, s = pb.name.partition("_bone")
                pb.location, pb.rotation_quaternion = (Vector((0, 0, 0)), Quaternion()) if bp != pname else \
                    roll_pose(pname, int(s or 0), o) if ang == "roll" else \
                    stow_pose(pname, int(s or 0), o) if ang == "stow" else \
                    falcon_pose(pname, int(s or 0), o) if axis == "falcon" else hinge_pose(pname, o)
                pb.keyframe_insert("location", frame=fr)
                pb.keyframe_insert("rotation_quaternion", frame=fr)
        act.frame_range = (1, last)
    ad.action = None
    for pb in arm.pose.bones:
        pb.location, pb.rotation_quaternion = (0, 0, 0), (1, 0, 0, 0)
    sc.frame_start, sc.frame_end = 1, end
    for o in [body, glass_ob] + obs[1:]:
        pv.order_faces(o)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(TMP, "skf_doors.blend"))   # the body with its glass (view, appcar)
    pv.keep_faces(body, pv.face_classes(body) != 2)
    pv.export_fbx(body, os.path.join(pv.VEH_DIR, pv.NAME + ".fbx"))
    pv.export_fbx(glass_ob, os.path.join(pv.VEH_DIR, glass_ob.name + ".fbx"))
    pv.export_doors(obs)
    pieces_ = [body, glass_ob] + obs[1:]
    counts = {o.name: pv.tris(o) for o in pieces_}
    cls = {o.name: [int((pv.face_classes(o) == k).sum()) for k in range(3)] for o in pieces_}
    print("TRIS", counts, "total", sum(counts.values()), "paint/cabin/glass", cls)
    # read back: two UV layers, one bone group per door, faces still paint -> cabin -> glass, every pane where it belongs
    def zones(o):
        """(door k, pane) of o's glass faces (GLASS_ZONES names) read back from UV1: the frag's floor((u - 2) / 16) and
        floor((u - 2) mod 16 / 2)."""
        u = np.empty(len(o.data.loops) * 2)
        o.data.uv_layers["UV1"].data.foreach_get("uv", u)
        ls = np.empty(len(o.data.polygons), np.int64)
        o.data.polygons.foreach_get("loop_start", ls)
        fu = u[0::2][ls]
        t = np.mod(fu[fu > 1.5] - pv.GLASS_UV1_SHIFT, pv.GLASS_TINT_U)     # (less the GLASS_SHADE level)
        return {(int(k), GLASS_ZONES[int(z)]) for k, z in zip(np.floor(t / pv.GLASS_DOOR_U),
                                                                np.floor(np.mod(t, pv.GLASS_DOOR_U) / 2))}
    info = lambda o: (o.name, pv.tris(o), len(o.vertex_groups), [u.name for u in o.data.uv_layers],  # noqa: E731
                      pv.face_classes(o), zones(o))
    glass_name = glass_ob.name
    got = [info(pv.import_fbx(os.path.join(pv.VEH_DIR, nm + ".fbx"))) for nm in (pv.NAME, glass_name)]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=os.path.join(pv.VEH_DIR, pv.DOORS_FBX + ".fbx"), automatic_bone_orientation=False)
    got += sorted(info(o) for o in bpy.data.objects if o.type == "MESH")
    want = {pv.NAME: set(), glass_name: {(0, z) for z in PANES["Body"]}}
    for k, v in PANES.items():
        if k != "Body":
            want[k] = {(cab.SHELL_DOORS.index(k) + 1 if k in cab.SHELL_DOORS else 0, z) for z in v}
            want[glass_name] |= want[k]
    for nm, t, vg, uv, cl, gz in got:
        print("CHECK FBX", nm, "tris", t, "groups", vg, "uv", uv, "glass", sorted(gz))
        groups = 0 if nm in (pv.NAME, glass_name) else ROLL_N if nm in strips else \
            C["SOFT_TOP"]["n"] if nm in stows else 2 if nm in upper else 1
        if (uv[:2] != ["UV0", "UV1"] or (cl[1:] < cl[:-1]).any() or (vg == 1 if groups == 0 else vg != groups)
                or gz != want[nm]
                or t != counts[nm]):    # the importer drops a triangle on the same vertices as another
            raise SystemExit(f"{nm}: uv {uv}, groups {vg}, classes out of order {(cl[1:] < cl[:-1]).sum()}, glass {gz}, "
                             f"tris {t} of {counts[nm]}")
    if sorted(nm for nm, *_ in got[2:]) != sorted(pv.DOORS):
        raise SystemExit(f"doors FBX meshes {[nm for nm, *_ in got[2:]]}, want {sorted(pv.DOORS)}")
    json.dump({"tris": counts, "total": sum(counts.values()), "classes": cls},
              open(os.path.join(TMP, "tris.json"), "w"), indent=1)
    return counts


# ---------------------------------------------------------------- offline view (game camera, culled, magenta = hole)

APP_SIZE, APP_MARGIN, APP_ELEV = (480, 240), 6, 12   # PhoneApp.lua's car image: px, margin left / right / bottom, deg
APP_GLASS = (32, 36, 43)                            # material sRGB; renders about 29-42 (blue-grey) under APP_LIGHT
APP_LIGHT, APP_EXPOSURE = "paint.sl", 0.5           # Workbench studio light: glossy studio look, brighter than the
#                                                    game view; PearlWhite's 95th percentile stays under 255
APP_DIR = os.path.join(pv.MEDIA, "textures", "MinidoracatTesla", "HUD")


def stage_view(out, heads, state, skin="UltraRed", app=False):
    """Game camera offline view; app=True: the phone App's car image at out (transparent, wheels, dark glass, low
    camera, framed by the projected mesh so every paint gets the same frame)."""
    bpy.ops.wm.open_mainfile(filepath=os.path.join(TMP, "skf_doors.blend"))
    arm = bpy.data.objects["VehicleSkeleton"]
    body = bpy.data.objects[pv.NAME]
    doors = [bpy.data.objects[p] for p in pv.DOORS]
    arm.matrix_world = Matrix.Rotation(math.pi / 2, 4, "X")
    openp = {"all": [p for p in pv.DOORS if p in PARTS[1:5]], "gate": ["TrunkDoor"], "frunk": ["EngineDoor"], "shut": [],
             "every": list(pv.DOORS),
             "fl": ["DoorFrontLeft"], "fr": ["DoorFrontRight"], "rl": ["DoorRearLeft"], "rr": ["DoorRearRight"],
             "rear": ["DoorRearLeft", "DoorRearRight"], "tonneau": ["TrunkTonneau"], "bed": ["TrunkDoor", "TrunkTonneau"],
             "soft": ["SoftTop"], "wing": ["TeslaWing"]}[state]
    ad = arm.animation_data
    poses = {}
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        bp = pb.name.partition("_bone")[0]
        if bp in openp:
            ad.action = bpy.data.actions[bp + "_closing"]
            bpy.context.scene.frame_set(int(os.environ.get("FRAME", 1)))     # FRAME: a frame of the clip (1 = open)
            poses[pb.name] = (pb.location.copy(), pb.rotation_quaternion.copy())
    ad.action = None
    for pb in arm.pose.bones:
        pb.location, pb.rotation_quaternion = poses.get(pb.name, (Vector(), (1, 0, 0, 0)))
    bpy.context.view_layer.update()
    img = bpy.data.images.load(os.path.join(pv.TEX_DIR, f"{pv.NAME}_{skin}.png"))
    CAB = [(22, 22, 24), (40, 40, 44), (100, 100, 106), (30, 30, 32), (58, 58, 62), (112, 106, 98), (46, 46, 50),
           (28, 28, 30), (16, 16, 18), (170, 192, 214),
           (88, 88, 92), (120, 120, 126), (44, 44, 48), (58, 58, 62), (72, 72, 76), (128, 128, 134),   # bed_*
           (226, 226, 230)]    # silver (the frag's CABIN, pzveh CABIN_CELLS; it was clipped to bed_rim here)

    def mat(name, rgb=None, tex=False):
        m = bpy.data.materials.new(name)
        m.use_backface_culling = True
        m.use_nodes = True
        bs = m.node_tree.nodes["Principled BSDF"]
        if tex:
            nd = m.node_tree.nodes.new("ShaderNodeTexImage")
            nd.image = img
            m.node_tree.links.new(nd.outputs[0], bs.inputs[0])
        else:
            m.diffuse_color = (*[(x / 255) ** 2.2 for x in rgb], 1)
        return m
    M = [mat("paint", tex=True), mat("glass", APP_GLASS if app else (40, 230, 230))] + [mat(f"cab{i}", x) for i, x in enumerate(CAB)]
    glass_mode = os.environ.get("GLASS", "opaque")
    # TINT=1: body shell and reversed paint (liner) green, every door piece's inside orange (where they cross, both show)
    tint = os.environ.get("TINT") == "1"
    MB = M[:3] + [mat("liner_tint", (40, 200, 60))] + M[4:] if tint else M
    MD = M[:2] + [mat("door_tint", (240, 140, 30))] * len(CAB) if tint else M
    for o in [body] + doors:
        me = o.data
        me.uv_layers.active = me.uv_layers["UV0"]
        u1 = np.empty(len(me.loops) * 2)
        me.uv_layers["UV1"].data.foreach_get("uv", u1)
        ls = np.empty(len(me.polygons), np.int64)
        me.polygons.foreach_get("loop_start", ls)
        fu = u1[0::2][ls]
        idx = np.where(fu > 1.5, 1, np.where(fu < -1.0, 2 + np.clip((-fu - 2.0).astype(int), 0, len(CAB) - 1), 0))
        o.data.materials.clear()
        for m in (MB if o is body else MD):
            o.data.materials.append(m)
        me.polygons.foreach_set("material_index", idx)
        keep = idx != 1 if glass_mode == "hide" else np.ones(len(idx), bool)
        if o is body and os.environ.get("SHELL", "drop") == "drop":    # the frag drops an open door's shell (cabin.py
            fv = u1[1::2][ls]                                          # UV1 v = door k + d, d < 0 inside its opening)
            k = np.floor(fv + 0.5).astype(int)
            ks = [cab.SHELL_DOORS.index(p) + 1 for p in openp if p in cab.SHELL_DOORS]
            keep &= ~((fu < -1.0) & np.isin(k, ks) & (fv < k))
        if not keep.all():
            pv.keep_faces(o, keep)
    # HIDE=DoorFrontRight,..: leave pieces out of the render
    hide = set(filter(None, os.environ.get("HIDE", "").split(",")))
    for o in bpy.data.objects:
        o.hide_render = o.type == "MESH" and (not (o is body or o in doors) or o.name in hide)
    # ARMOR=1: the TeslaArmor kit (<NAME>_Armor.fbx, armor.py), RACK=1 or RACK=<model id> (ROOF_RACK's keys): the roof
    # rack (<NAME>_RoofRack.fbx or <NAME>_<id>.fbx, roofrack.py; RACK=PushBar: pushbar.py's), on their palette.
    # KIT=<fbx>[@x,y,z];..: more part models (temp builds) at that body-mesh offset; one on the light bar palette
    # (lightbar.py: UV1 u < -64) in flat cell colours
    kits = [os.path.join(pv.VEH_DIR, pv.NAME + "_Armor.fbx")] if os.environ.get("ARMOR") == "1" else []
    rack = os.environ.get("RACK", "")
    if rack:
        kits.append(os.path.join(pv.VEH_DIR, pv.NAME + ("_RoofRack" if rack == "1" else "_" + rack) + ".fbx"))
    kits += filter(None, os.environ.get("KIT", "").split(";"))
    LB_RGB = {0: (35, 38, 42), 1: (16, 16, 18), 2: (85, 90, 98), 8: (225, 45, 45), 11: (45, 110, 235),
              12: (255, 150, 20), 13: (255, 150, 20), 16: (255, 205, 20)}
    for spec in kits:
        path, _, off = spec.partition("@")
        bpy.ops.import_scene.fbx(filepath=path, axis_forward="-Z", axis_up="Y")
        kit = bpy.context.selected_objects[0]
        if off:
            kit.matrix_world = Matrix.Translation([float(v) for v in off.split(",")]) @ kit.matrix_world
        kit.data.materials.clear()
        u1 = np.empty(len(kit.data.loops) * 2)
        kit.data.uv_layers[-1].data.foreach_get("uv", u1)
        if u1[0::2].min() < -64:
            ls = np.empty(len(kit.data.polygons), np.int64)
            kit.data.polygons.foreach_get("loop_start", ls)
            cells = np.rint(-u1[0::2][ls] - 64.5).astype(int)
            order = sorted(set(cells.tolist()))
            for c in order:
                kit.data.materials.append(mat(f"lb{c}", LB_RGB.get(c, (200, 0, 200))))
            kit.data.polygons.foreach_set("material_index", np.array([order.index(c) for c in cells]))
            continue
        km = bpy.data.materials.new("armor")
        km.use_backface_culling = True
        km.use_nodes = True
        tx = km.node_tree.nodes.new("ShaderNodeTexImage")
        tx.image = bpy.data.images.load(os.path.join(pv.TEX_DIR, "MinidoracatTesla_Armor.png"))
        tx.interpolation = "Closest"
        km.node_tree.links.new(tx.outputs[0], km.node_tree.nodes["Principled BSDF"].inputs[0])
        kit.data.materials.append(km)
        kit.data.uv_layers.active = kit.data.uv_layers[0]
    # EXTRA=<a.ply>,..: more meshes in this frame (+Y front, +Z up, grid units; e.g. passengers posed by seat_head.py's
    # place()), drawn plain skin-coloured
    for f in filter(None, os.environ.get("EXTRA", "").split(",")):
        bpy.ops.wm.ply_import(filepath=f)
        bpy.context.selected_objects[0].data.materials.append(mat("extra", (176, 140, 112)))
    # WHEELS=1: the wheel FBX at the four script offsets (rendered centre = offset + WHEEL_LIFT), STEER=<rad> turns the
    # front pair about the vertical (the game's m.rotationY, BaseVehicle.java:7440), SPIN=<rad> turns all about the axle;
    # the rear pair on <NAME>_WheelRear when the script has it (TIRE_AXLES), on <NAME>_WheelAxle (Semi's PHYS: whole
    # axles, the front wheel's texture)
    if app or os.environ.get("WHEELS") == "1":
        block = open(os.path.join(TMP, "geometry_block.txt"), encoding="utf-8").read()
        tags = {"true": "", "false": "Axle" if "_WheelAxle," in block else "Rear" if "part TireRear*" in block else ""}
        src = {}
        for tag in dict.fromkeys(tags.values()):
            bpy.ops.import_scene.fbx(filepath=os.path.join(pv.VEH_DIR, pv.NAME + "_Wheel" + tag + ".fbx"),
                                     axis_forward="-Z", axis_up="Y")
            wheel = src[tag] = bpy.context.selected_objects[0]
            wm = bpy.data.materials.new("wheel" + tag.lower())
            wm.use_backface_culling = True
            wm.use_nodes = True
            tx = wm.node_tree.nodes.new("ShaderNodeTexImage")
            tx.image = bpy.data.images.load(os.path.join(pv.TEX_DIR, pv.NAME + "_wheel" + tag.lower().replace("axle", "")
                                                         + ".png"))
            tx.interpolation = "Closest"
            wm.node_tree.links.new(tx.outputs[0], wm.node_tree.nodes["Principled BSDF"].inputs[0])
            wheel.data.materials.clear()
            wheel.data.materials.append(wm)
        steer, spin = float(os.environ.get("STEER", 0)), float(os.environ.get("SPIN", 0))
        for front, ox, oy, oz in re.findall(r"front = (\w+),\s+offset = (\S+) (\S+) (\S+),", block):
            w = src[tags[front]].copy()
            bpy.context.scene.collection.objects.link(w)
            w.matrix_world = (Matrix.Translation((-float(ox) * pv.S, float(oz) * pv.S, float(oy) * pv.S + float(os.environ.get("WLIFT", pv.WHEEL_LIFT))))
                              @ Matrix.Rotation(steer if front == "true" else 0.0, 4, "Z") @ Matrix.Rotation(spin, 4, "X"))
            w.hide_render = False
        for wheel in src.values():
            wheel.hide_render = True
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.exposure = APP_EXPOSURE if app else 0.0
    sh = sc.display.shading
    sh.light = os.environ.get("LIGHT", "STUDIO")
    sh.color_type = "TEXTURE"
    sh.show_backface_culling = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (1, 0, 1)
    sc.render.film_transparent = app
    if app:
        sh.studio_light = APP_LIGHT
        sc.render.image_settings.color_mode = "RGBA"
        sc.display.render_aa = "32"
    sc.render.resolution_x, sc.render.resolution_y = APP_SIZE if app else (int(os.environ.get("RX", 1600)),
                                                                           int(os.environ.get("RY", 1000)))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = float(os.environ.get("ORTHO", 5.2))
    cam.data.clip_start = float(os.environ.get("CLIP", 0.1))   # CLIP=30: a section through CENTRE (camera 30 away)
    sc.camera = cam
    dist = float(os.environ.get("PERSP", 30))   # PERSP=<grid>: a perspective camera that far, ORTHO wide at CENTRE
    if "PERSP" in os.environ:                   # (a photo's or drawing's side view: wheels nearer than the nose)
        cam.data.type, cam.data.sensor_fit = "PERSP", "HORIZONTAL"
        cam.data.angle = 2 * math.atan(cam.data.ortho_scale / 2 / dist)
    F = {"N": (0, -1), "NE": (1, -1), "E": (1, 0), "SE": (1, 1), "S": (0, 1), "SW": (-1, 1), "W": (-1, 0), "NW": (-1, -1)}
    for h in heads:     # a compass name, or d<deg>: that many degrees clockwise from N (a car parked at an angle)
        f = np.array(F[h], float) if h in F else np.array([math.sin(math.radians(float(h[1:]))), -math.cos(math.radians(float(h[1:])))])
        f /= np.linalg.norm(f)
        right = np.array([-f[1], f[0]])
        cxy = np.array([1, 1]) / math.sqrt(2)
        el = math.radians(APP_ELEV if app else float(os.environ.get("ELEV", 30)))   # ELEV=0 / 89.5: side / top
        d = Vector((cxy @ right * math.cos(el), cxy @ f * math.cos(el), math.sin(el)))
        cam.location = Vector([float(v) for v in os.environ.get("CENTRE", "0,0,0").split(",")]) + d * dist
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = out if app else f"{out}_{h}_{state}.png"
        if app:
            app_frame(cam)
        bpy.ops.render.render(write_still=True)


def app_frame(cam):
    """Ortho scale and camera offset so the visible meshes' projection sits APP_MARGIN px off the left, right and
    bottom edges (or top, if height-limited), centred left-right."""
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    inv = np.array(cam.matrix_world.inverted())
    pts = []
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or o.hide_render:
            continue
        me = o.evaluated_get(dg).data
        co = np.empty(len(me.vertices) * 3)
        me.vertices.foreach_get("co", co)
        m = inv @ np.array(o.matrix_world)
        pts.append(co.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3])
    p = np.concatenate(pts)
    lo, hi = p[:, :2].min(0), p[:, :2].max(0)
    (w, h), g = APP_SIZE, APP_MARGIN
    s = min((w - 2 * g) / (hi[0] - lo[0]), (h - 2 * g) / (hi[1] - lo[1]))   # px per unit
    cam.data.ortho_scale = w / s
    cam.location = cam.matrix_world @ Vector(((lo[0] + hi[0]) / 2, lo[1] + (h / 2 - g) / s, 0))


def stage_appcar(outdir=APP_DIR):
    for name, _ in pv.PAINTS:
        stage_view(os.path.join(outdir, C["APP_CAR"].format(name)), ["S"], "shut", name, app=True)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if argv[0] == "official":
        pv.stage_official()
    elif argv[0] == "build":
        stage_build()
    elif argv[0] == "view":
        stage_view(argv[1], argv[2].split(","), argv[3], *argv[4:])
    elif argv[0] == "appcar":
        stage_appcar(*argv[1:])
    elif argv[0] == "inspect":
        stage_inspect()
    elif argv[0] == "detail":
        stage_detail()
    elif argv[0] == "armor":
        import armor
        armor.build()
    elif argv[0] == "roofrack":
        import roofrack
        roofrack.build(cy=script_cy())
