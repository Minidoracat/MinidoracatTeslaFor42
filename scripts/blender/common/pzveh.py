"""Shared car build code (scripts/blender/skf/convert.py, cabin.py, damage_cover.py): paths, mesh helpers, the
door slab and skeleton export, damage-map UV1 from vanilla ModernCar, paint ramps from the official design-studio
renders, the procedural wheel, the vehicle-script geometry block. Axes (Blender): +Y front, +Z up, -X = car left
(driver side), 1 unit = 1 grid; same as vanilla raw FBX coords (vanilla.py). Vehicle script: x = -mesh x, y = mesh z,
z = mesh y, unscaled = grid / 1.82. Numbers and sources: .claude/skills/tesla-dev/references/models.md.
The car is scripts/blender/skf/cars/<CAR>.py (environment CAR, default model_y), applied at import (use).
"""
import bpy, bmesh, math, os, runpy, sys
import numpy as np
from bpy_extras import mesh_utils
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
import vanilla  # noqa: E402
from script_splice import splice  # noqa: E402  (the block into the car's script, body template or not)
sys.path.insert(0, os.path.join(REPO, "scripts"))
import seat_anim  # noqa: E402  (seat_drop: the seat points sit lower, the car's clips lift the body)

CARS = os.path.join(REPO, "scripts", "blender", "skf", "cars")   # one config per car: <car>.py with a dict CAR
MEDIA = os.path.join(REPO, "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media")
VEH_DIR = os.path.join(MEDIA, "models_X", "vehicles")
TEX_DIR = os.path.join(MEDIA, "textures", "Vehicles")
K = 0.826                                   # grid per metre (R5 3), calibration knob


def load(car):
    """The CAR dict of scripts/blender/skf/cars/<car>.py."""
    path = os.path.join(CARS, car + ".py")
    if not os.path.isfile(path):
        known = sorted(f[:-3] for f in os.listdir(CARS) if f.endswith(".py"))
        raise SystemExit(f"CAR={car}: no {path} (cars: {', '.join(known)})")
    return runpy.run_path(path)["CAR"]


def use(cfg):
    """Build the car `cfg` (a cars/<car>.py CAR): this module's car values from it; convert.py and cabin.py read
    theirs from CAR."""
    global CAR, TMP, OFFICIAL, NAME, DOORS_FBX, L, W, H, WHEEL_RIM, WHEEL_SPOKE, WHEEL_DISC, WHEEL_RGB, PAINTS, CAL
    global COMPOSITOR_MODEL, OFFICIAL_OPTS, DOORS, GATE_IN, OY, WHEEL_LIFT, WHEEL_INSET, CAB_BOX, SEAT, SCRIPT_MARK
    global RAMP, BODY_W_Z
    CAR = cfg
    TMP = os.path.join(REPO, "temp", cfg["TMP"])
    OFFICIAL = os.path.join(TMP, "official")    # design-studio renders (stage_official)
    NAME = cfg["NAME"]
    DOORS_FBX = NAME + "_Doors"
    L, W, H = (m * K for m in cfg["DIMS"])      # official length, body width (no mirrors), height
    WHEEL_RIM, WHEEL_SPOKE, WHEEL_DISC, WHEEL_RGB = (cfg[k] for k in ("WHEEL_RIM", "WHEEL_SPOKE", "WHEEL_DISC",
                                                                      "WHEEL_RGB"))
    PAINTS, CAL, COMPOSITOR_MODEL, OFFICIAL_OPTS = (cfg[k] for k in ("PAINTS", "CAL", "COMPOSITOR_MODEL",
                                                                     "OFFICIAL_OPTS"))
    DOORS, GATE_IN, OY, WHEEL_LIFT, WHEEL_INSET = (cfg[k] for k in ("DOORS", "GATE_IN", "OY", "WHEEL_LIFT",
                                                                    "WHEEL_INSET"))
    CAB_BOX, SEAT, SCRIPT_MARK = cfg["CAB_BOX"], cfg["SEAT"], cfg["SCRIPT_MARK"]
    RAMP, BODY_W_Z = cfg["RAMP"], cfg["BODY_W_Z"]


use(load(os.environ.get("CAR", "model_y")))

# UV1 (shared Veh_Damage1/2, Veh_Rust, Veh_Blood_* 512 maps): taken over from this vanilla car (damage_uv1)
DAMAGE_REF, DAMAGE_REF_MASK = "Vehicles_ModernCar", "vehicle_carmodern_mask.png"
WHEEL_TEX, WHEEL_SS = 64, 8                 # wheel texture size; drawn WHEEL_SS times larger, then box-averaged
# wheel (stage_wheel): the car's rim design is WHEEL_RIM / WHEEL_SPOKE / WHEEL_DISC / WHEEL_RGB (cars/<car>.py);
# a surface of revolution (wheel_profile) closed at its middle by a disc (x = +-WHEEL_DISC_X), spokes as geometry
WHEEL_DISC_X = 0.002                        # grid: the disc's two faces either side of the wheel's middle plane
# disc centre and UV radius of the tire radius (planar: sidewall, flange, disc), tread strip v0 and height, and the
# flat-colour spots (u, v) of the geometry that has no planar layout (spokes, hub cap, barrel)
WHEEL_UV = dict(c=(0.5, 0.43), rho=0.40, tread=(0.865, 0.125),
                swatch={"spoke": (0.05, 0.05), "cap": (0.95, 0.05), "barrel": (0.05, 0.80)})
# a car with WHEEL_FACETS (stage_wheel) also has these swatches: silver facets, the lit side of a black spoke; off the
# disc and the tread, on the plain tire colour
FACET_UV = {"facet": (0.95, 0.80), "lit": (0.95, 0.70)}
# WHEEL_LIP (cars/<car>.py, optional): the step from the rim flange into the barrel in WHEEL_RGB's flat `lip` colour off
# this swatch (off the disc and the tread, on the plain tire colour) instead of the planar texture, whose 5 mm flange
# band the 64 px texture blurs into the dark gap round it: the thin bright lip ring between the spokes and the tyre
LIP_UV = {"lip": (0.05, 0.70)}
# WHEEL_SPOKE["lit"] (cars/<car>.py, optional): a spoke whose real face is lit along its middle and dark at its edges
# (Model Y's Arachnid): the full face and its walls take this swatch, WHEEL_RGB's `edge` grey, and the `lit` outline
# (spoke_outline's `shape` format) is drawn over it in the `spoke` grey
EDGE_UV = {"edge": (0.05, 0.60)}
# WHEEL_RGB: game-screen sRGB grey levels; wheel_texture turns each into the texture value that renders it: the
# vehiclewheel output measured on ModernCar's vanilla wheel in the same scenario is 0.143 * tex ** 1.395 (texture
# 37 / 105 / 169 / 189 -> 22 / ~115 / 193 / 214, tesla-modely-tex-1024e scale-S-zoomin). Vehicle textures get no
# mipmaps (ModelManager.java:1320-1322, TextureID.java:427): a 512 wheel sampled at ~10 texels per pixel aliased into
# specks and dotted rings, so it is drawn at 8x and box-averaged to 64
WHEEL_SEG = 30                              # segments round the axle: 12 deg, under 0.2 px off a circle at zoom 0.5
GAIN = 0.88                                 # in-game day screen / texture sRGB (E2E tesla-modely-skin-1024c/d: red
#                                             0.80-0.86, white 0.90-0.97), calibration knob
# paint (convert.py textures): PAINTS (skin order) and their CAL tone are the car's (cars/<car>.py)
COMPOSITOR = ("https://static-assets.tesla.cn/configurator/compositor?context=design_studio_2&options={}&view={}"
              "&model={}&size=1920&bkba_opt=1&crop=0,0,0,0&overlay=0&")
Z = {  # mask zone colours (media/shaders/vehicle_common.frag.h colZone*)
    "Head": (1, 0, 0), "Tail": (0, 1, 0), "DoorRH": (0, 1, 1), "DoorRT": (1, 1, 0), "DoorLH": (1, 0, 1), "DoorLT": (0, 0, 1),
    "WinRH": (0, .5, .5), "WinRT": (.5, .5, 0), "WinLH": (.5, 0, .5), "WinLT": (0, 0, .5), "WinT": (.5, 0, 0), "WinH": (0, .5, 0),
    "GuardRH": (0, .75, .75), "GuardRT": (.75, .75, 0), "GuardLH": (.75, 0, .75), "GuardLT": (0, 0, .75), "Roof": (0, 0, 0),
    "LightRH": (.25, 0, 0), "LightLH": (.75, 0, 0), "LightRT": (0, .75, 0), "LightLT": (0, .25, 0),
    "StopR": (.5, .25, 0), "StopL": (.5, .75, 0), "Hood": (1, 0, .5), "Boot": (0, 1, .5),
    "LightBarL": (.25, .25, .25),   # Tesla lights no LightBar: the roof glass's zone (no part, no damage)
}


def mesh_co(ob):
    a = np.empty(len(ob.data.vertices) * 3)
    ob.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def set_co(ob, co):
    ob.data.vertices.foreach_set("co", np.ascontiguousarray(co).ravel())
    ob.data.update()


def face_centres(ob):
    a = np.empty(len(ob.data.polygons) * 3)
    ob.data.polygons.foreach_get("center", a)
    return a.reshape(-1, 3)


def select_only(*obs):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = obs[-1]


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def dup(ob, name):
    d = ob.copy()
    d.data = ob.data.copy()
    d.name = name
    bpy.context.scene.collection.objects.link(d)
    return d


def keep_faces(ob, mask):
    """Delete the faces where mask is False (numpy bool per polygon)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f, k in zip(bm.faces, mask) if not k], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()


def thin_seams(bm, tol, max_len):
    """Merge each seam vertex (on exactly two seam edges: open, or between two `panel` values) into the nearer of its
    two seam neighbours when it lies within tol of the line through them and they are at most max_len apart, unless
    that would turn a face round it over (Cybercab: the prep's cut put a seam vertex every 1-2 mm, so the held seams
    kept them all and the door pieces' edge strips and seals ran to 4,730 edges round the trunk lid). -> merged."""
    pl = bm.faces.layers.int.get("panel")

    def seam(e):
        return e.is_boundary or (pl is not None and len({f[pl] for f in e.link_faces}) > 1)
    n = 0
    for _ in range(8):                      # rounds of non-touching merges, welded at once (a merge per op was minutes)
        bm.normal_update()
        weld, touched = {}, set()
        for v in sorted(bm.verts, key=lambda v: (round(abs(v.co.x), 6), v.co.y, v.co.z, v.co.x)):   # mirror pairs
            if v in touched:
                continue
            se = [e for e in v.link_edges if seam(e)]
            if len(se) != 2:
                continue
            a, b = (e.other_vert(v) for e in se)
            ab = b.co - a.co
            if ab.length > max_len or ab.length < 1e-9 or a in touched or b in touched:
                continue
            t = (v.co - a.co).dot(ab) / ab.length_squared
            if not 0 < t < 1 or (a.co + ab * t - v.co).length > tol:
                continue
            tgt = a if (v.co - a.co).length <= (v.co - b.co).length else b
            ring = {w for f in v.link_faces for w in f.verts}
            if ring & touched:
                continue
            ok = True
            for f in v.link_faces:
                if tgt in f.verts:
                    continue
                p = [tgt.co if w is v else w.co for w in f.verts]
                nn = (p[1] - p[0]).cross(p[2] - p[0])
                long_ = max((p[i] - p[i - 1]).length for i in range(3))
                # not over, and not a sliver (height under 1/12 of its longest side: a texel-thin UV strip whose
                # baked AO drew dark streaks across the hood)
                if nn.length < 1e-12 or nn.normalized().dot(f.normal) < 0.7 or nn.length / long_ < long_ / 12:
                    ok = False
                    break
            if ok:
                weld[v] = tgt
                touched |= ring
        if not weld:
            break
        bmesh.ops.weld_verts(bm, targetmap=weld)
        n += len(weld)
    return n


def _crease_side(p, crease):
    """+1 above the crease line z(y), -1 under it, 0 off its y range or inside |x| xmin (crease: ys, zs, xmin)."""
    ys, zs, xmin = crease
    s = np.sign(p[:, 2] - np.interp(p[:, 1], ys, zs))
    s[(p[:, 1] < ys[0]) | (p[:, 1] > ys[-1]) | (np.abs(p[:, 0]) < xmin)] = 0
    return s


def cut_crease(bm, crease):
    """Cut the side faces (|normal x| > 0.5) along the crease line z(y) (crease: ys, zs, xmin; both sides, |x| >
    xmin) -> the vertices on it."""
    ys, zs, xmin = crease
    bm.normal_update()
    vs = [v for v in bm.verts if ys[0] <= v.co.y <= ys[-1] and abs(v.co.x) > xmin]
    d = {v: v.co.z - np.interp(v.co.y, ys, zs) for v in vs}
    cut = [(e, d[e.verts[0]] / (d[e.verts[0]] - d[e.verts[1]])) for e in bm.edges
           if e.verts[0] in d and e.verts[1] in d and d[e.verts[0]] * d[e.verts[1]] < 0
           and any(abs(f.normal.x) > 0.5 for f in e.link_faces)]
    on = {v for v, dv in d.items() if dv == 0}
    for e, t in cut:
        on.add(bmesh.utils.edge_split(e, e.verts[0], t)[1])
    pairs = {}                              # walked in bm.faces order: BMesh elements hash by address (not
    for f in bm.faces:                      # PYTHONHASHSEED), so a set of them made the build differ run to run
        fv = [v for v in f.verts if v in on]
        if len(fv) == 2 and not any(set(e.verts) == set(fv) for e in f.edges):
            pairs.setdefault(frozenset(fv), fv)
    for a, b in pairs.values():
        bmesh.ops.connect_verts(bm, verts=[a, b])
    return on


def decimate(ob, target, keep_boundary=False, snap=None, hold_under=False, thin=None, smooth=None, crease=None):
    """Collapse to target triangles (X symmetric). keep_boundary: open-edge vertices are left out of the decimate
    modifier's vertex group at factor 1000, so collapsing their edges costs that much more and the outline stays; so are
    the vertices between two faces of different `panel` (a face attribute: Cybercab's prep, its seams inside an object).
    hold_under (with keep_boundary): so is the outline of the flat underside (faces facing straight down): without it
    the collapse emptied the Cybercab's floor pan into a few car-long triangles from bumper to bumper, up to 17 cm
    over the cabin floor. thin (tol, max_len, optional): then thin_seams. snap (a distance, optional): every vertex
    the collapse left farther than that off the mesh's own surface goes back onto it (Cybercab: with its seams held, a
    few dozen collapses stood 1-19 cm off, spikes out of the roof and sills); then a face whose middle or edge middles
    still stand 8 x snap off the surface (a long triangle across a notch: the Cybercab's bumper corners, 6-10 cm
    spikes) gets the fine mesh's vertices under it held too and the collapse runs again from the fine mesh, up to 3
    more times. smooth (a radius, with snap): each corner's normal is then the area-weighted mean of the fine faces'
    normals within that radius of its sample point, those within 30 deg of its own (creases stay): one fine face's
    normal per corner gave a vertex's corners different normals, and the prep's own ripples came along (Cybercab:
    the rear quarters like crumpled paper, the hood in light and dark blocks). crease ((ys, zs, xmin), optional, with
    snap): first cut_crease, the cut's vertices held through the collapse, and the smoothing takes for a corner beside
    the line only the fine faces on its own side (Cybercab's knee crease: smoothed across, the door's 9-21 deg turn
    within +-1.5 cm came out a 4 cm ramp of 2-6 deg)."""
    from mathutils.bvhtree import BVHTree
    keep = set()
    if crease:                              # cut along the crease first: its vertices held, its two sides smoothed apart
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        keep = {tuple(np.round(v.co[:], 6)) for v in cut_crease(bm, crease)}
        bm.to_mesh(ob.data)
        bm.free()
        print("DECIMATE crease", ob.name, len(keep), "vertices on it")
    if snap:                                # the mesh as it was, and each face's smooth normal (its corners' mean)
        me = ob.data
        ref = BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [p.vertices[:] for p in me.polygons])
        ref_f = [p.vertices[:] for p in me.polygons]
        ref_co = np.array([v.co[:] for v in me.vertices])
        cn = np.empty(len(me.loops) * 3, np.float32)
        me.corner_normals.foreach_get("vector", cn)
        ls = np.array([p.loop_start for p in me.polygons])
        ref_n = np.add.reduceat(cn.reshape(-1, 3), ls)
        ref_n /= np.maximum(np.linalg.norm(ref_n, axis=1, keepdims=True), 1e-12)
        ref_a = np.array([p.area for p in me.polygons])
        fine = me.copy()
    select_only(ob)
    hold = set(keep)                        # fine-mesh vertex positions held: the crease's, and after a pass left faces
    # off the surface those under them
    for attempt in range(4 if snap else 1):
        if attempt:                         # back to the fine mesh in the same datablock (callers hold it)
            bm = bmesh.new()
            bm.from_mesh(fine)
            bm.to_mesh(ob.data)
            bm.free()
        for _ in range(3):                  # ratio is on triangles; repeat until within 3 %
            n = tris(ob)
            if n <= target * 1.03:
                break
            m = ob.modifiers.new("dec", "DECIMATE")
            m.decimate_type = "COLLAPSE"
            m.ratio = target / n
            # DECIMATE_SYMMETRY False (Semi): the X-symmetric collapse on a source not quite symmetric folded triangles
            # over (61 on the Semi's paint, 0.54 m2: dark diagonal stripes on its rear side panels)
            m.use_symmetry, m.symmetry_axis = CAR.get("DECIMATE_SYMMETRY", True), "X"
            if keep_boundary:
                bm = bmesh.new()
                bm.from_mesh(ob.data)
                edge = {v.index for e in bm.edges if e.is_boundary for v in e.verts}
                pl = bm.faces.layers.int.get("panel")
                if pl is not None:
                    edge |= {v.index for e in bm.edges if len({f[pl] for f in e.link_faces}) > 1 for v in e.verts}
                if hold_under:
                    bm.normal_update()
                    edge |= {v.index for e in bm.edges if len({f.normal.z < -0.99 for f in e.link_faces}) > 1
                             for v in e.verts}
                if hold:
                    edge |= {v.index for v in bm.verts if tuple(np.round(v.co[:], 6)) in hold}
                bm.free()
                if "interior" in ob.vertex_groups:
                    ob.vertex_groups.remove(ob.vertex_groups["interior"])
                ob.vertex_groups.new(name="interior").add([i for i in range(len(ob.data.vertices)) if i not in edge],
                                                          1.0, "REPLACE")
                m.vertex_group, m.vertex_group_factor = "interior", 1000.0
            bpy.ops.object.modifier_apply(modifier=m.name)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.0005)
        # a collapse can fold two triangles onto the same three vertices; the FBX importer keeps one of them (readback
        # was 4 short), and the pair z-fights in game
        seen, twins = set(), []
        for f in bm.faces:
            k = frozenset(v.index for v in f.verts)
            if k in seen:
                twins.append(f)
            seen.add(k)
        bmesh.ops.delete(bm, geom=twins, context="FACES_ONLY")
        if thin:
            print("DECIMATE thin", ob.name, thin_seams(bm, *thin), "seam vertices merged")
        bad = []
        if snap:
            off = [(v, loc) for v in bm.verts for loc in (ref.find_nearest(v.co)[0],) if (loc - v.co).length > snap]
            for v, loc in off:
                v.co = loc
            for f in bm.faces:
                t = [v.co for v in f.verts]
                probes = [sum(t, Vector()) / len(t)] + [(t[i] + t[i - 1]) / 2 for i in range(len(t))]
                if max(ref.find_nearest(p)[3] for p in probes) > 8 * snap:
                    bad.append(probes)
            print("DECIMATE snap", ob.name, len(off), "vertices back onto the surface,", len(bad), "faces off it",
                  f"(pass {attempt + 1})")
        if CAR.get("DECIMATE_RECALC", True):   # False (Semi): it turned its cab liner's inward faces all outward
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(ob.data)
        bm.free()
        if not bad or attempt == 3:
            break
        for probes in bad:                  # the fine faces under the off face's middle and edge middles
            for p in probes:
                hold.update(tuple(np.round(ref_co[i], 6)) for i in ref_f[ref.find_nearest(p)[2]])
    if snap:   # the collapse kept a few of the fine mesh's corner normals and gave the rest their big triangle's: each
        me = ob.data   # corner takes the old surface's normal just inside its own face (a crease's own side)
        bpy.data.meshes.remove(fine)
        me.update()
        co = mesh_co(ob)
        lv = np.empty(len(me.loops), np.int64)
        me.loops.foreach_get("vertex_index", lv)
        fc = np.repeat(face_centres(ob), [p.loop_total for p in me.polygons], 0)
        n = [np.array([ref_n[ref.find_nearest(Vector(p))[2]] for p in co[lv] + (fc - co[lv]) * t], np.float32)
             for t in (0.05, 0.25)]
        # a corner on a fillet (its normal 5 % in turns > 10 deg by 25 % in) takes the face's own side 25 % in: else a
        # long triangle from a fillet across a flat face shades as one long streak (the rear bumper's stripes, the port
        # lid's bright triangle, batch 6); elsewhere 5 % (25 % everywhere facets the curved paint)
        far = (n[0] * n[1]).sum(1) < np.cos(np.radians(10))
        print("DECIMATE normals", ob.name, int(far.sum()), "of", len(far), "corners 25 % in")
        n = np.where(far[:, None], n[1], n[0])
        if smooth:
            c30, out = np.cos(np.radians(30)), n.copy()
            ps = co[lv] + (fc - co[lv]) * 0.05
            if crease:                      # a corner beside the crease takes the fine faces on its own side only
                sp = _crease_side(ps, crease)
                rs = _crease_side(np.array([ref_co[list(f)].mean(0) for f in ref_f]), crease)
            for i, p in enumerate(ps):
                hits = [h[2] for h in ref.find_nearest_range(Vector(p), smooth)]
                if hits:
                    w = ref_a[hits] * ((ref_n[hits] @ n[i]) > c30)
                    if crease and sp[i]:
                        w = w * (rs[hits] == sp[i])
                    s = w @ ref_n[hits]
                    if s @ s > 1e-18:
                        out[i] = s / np.sqrt(s @ s)
            print("DECIMATE smooth", ob.name, smooth, int(((out * n).sum(1) < np.cos(np.radians(2))).sum()), "of",
                  len(n), "corners turned > 2 deg")
            n = out
        if "custom_normal" in me.attributes:
            me.attributes.remove(me.attributes["custom_normal"])
        me.attributes.new("custom_normal", "FLOAT_VECTOR", "CORNER").data.foreach_set("vector", n.ravel())


def img_np(img):
    a = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(img.size[1], img.size[0], 4)


def save_png(arr, path, name):
    h, w = arr.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(np.ascontiguousarray(arr, dtype=np.float32).ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img


def box_blur(a, r):
    """Separable box blur (radius r px) of a 2-D array, edges clamped."""
    for ax in (0, 1):
        p = np.pad(a, [(r + 1, r) if i == ax else (0, 0) for i in range(2)], mode="edge")
        c = np.cumsum(p, axis=ax)
        a = (np.take(c, np.arange(2 * r + 1, c.shape[ax]), axis=ax) - np.take(c, np.arange(0, c.shape[ax] - 2 * r - 1), axis=ax)) / (2 * r + 1)
    return a


def export_fbx(ob, path):
    select_only(ob)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH"},
                             apply_scale_options="FBX_SCALE_UNITS", bake_space_transform=True,
                             axis_forward="-Z", axis_up="Y", mesh_smooth_type="OFF",
                             add_leaf_bones=False, bake_anim=False, path_mode="STRIP")


def read_fbx(path):
    """A static FBX export_fbx wrote, back in mesh coords (it wrote Blender (x, y, z) as (x, z, -y)): -> [(verts, tris,
    UV1 u per corner)] per geometry, in the file's order."""
    from io_scene_fbx import parse_fbx
    kids = lambda e, name: [c for c in e.elems if c.id == name.encode()]   # noqa: E731
    out = []
    for g in kids(kids(parse_fbx.parse(path)[0], "Objects")[0], "Geometry"):
        V = np.array(kids(g, "Vertices")[0].props[0]).reshape(-1, 3)[:, [0, 2, 1]] * [1, -1, 1]
        pvi = np.array(kids(g, "PolygonVertexIndex")[0].props[0])
        if len(pvi) % 3 or (pvi[2::3] >= 0).any():
            raise SystemExit(f"{path}: not all triangles")
        uv = kids(g, "LayerElementUV")[1]
        u1 = np.array(kids(uv, "UV")[0].props[0]).reshape(-1, 2)[np.array(kids(uv, "UVIndex")[0].props[0]), 0]
        out.append((V, np.where(pvi < 0, -pvi - 1, pvi).reshape(-1, 3), u1))
    return out


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def wheel_swatches():
    """The wheel's flat-colour UV spots: WHEEL_UV's, FACET_UV's when the car has WHEEL_FACETS, LIP_UV's with WHEEL_LIP,
    EDGE_UV's with a WHEEL_SPOKE `lit` outline."""
    return {**WHEEL_UV["swatch"], **(FACET_UV if CAR.get("WHEEL_FACETS") else {}),
            **(LIP_UV if CAR.get("WHEEL_LIP") else {}), **(EDGE_UV if "lit" in WHEEL_SPOKE else {})}


def wheel_texture(r_out, rim, ch=None):
    """WHEEL_TEX^2 grey texture values (0..1), rows top-down, in the WHEEL_UV layout: the disc (sidewall, flange and the
    rotor disc behind the spokes, planar), the tread strip (around x across) and the swatches. r_out = shoulder radius,
    rim = flange radius, both / tire radius. ch (0-2): that channel, WHEEL_TINT's colours (cars/<car>.py, optional:
    {WHEEL_RGB key: sRGB}; Cybercab's gold covers) over their grey."""
    rgb = {**WHEEL_RGB, **({k: v[ch] for k, v in CAR.get("WHEEL_TINT", {}).items()} if ch is not None else {})}
    n, g = WHEEL_TEX * WHEEL_SS, {k: (np.array(v, float) / 0.143) ** (1 / 1.395) / 255 for k, v in rgb.items()}
    (cu, cv), rho, (v0, h) = WHEEL_UV["c"], WHEEL_UV["rho"], WHEEL_UV["tread"]
    U, V = np.meshgrid((np.arange(n) + 0.5) / n, 1 - (np.arange(n) + 0.5) / n)
    x, y = (U - cu) / rho, (cv - V) / rho
    r = np.hypot(x, y)
    aa = 1.5 / (n * rho)                                                # 1.5 px in tire-radius units
    inside = lambda e: np.clip((e - r) / aa + 0.5, 0, 1)                 # coverage of r < e  # noqa: E731
    mix = lambda a, b, t: a + (b - a) * t                                # noqa: E731
    img = mix(g["dark"], g["rotor"], inside(WHEEL_DISC["rotor"] * rim))   # behind the spokes: rotor, dark round it
    img = mix(img, g["hat"], inside(WHEEL_DISC["hat"] * rim))
    img = mix(img, g["lip"], 1 - inside(rim - 0.015))                  # flange face
    # WHEEL_FACETS pattern (Semi's front aluminium disc wheel): the face's planar UV (stage_wheel) on the disc out to the
    # flange (the flange too: polished out to the tyre), in the `face` grey, `marks` on it: (WHEEL_RGB key, n round the
    # wheel, centre radius, radial and tangential half size; rim flange radius units) each an ellipse (the dark hub,
    # the lug nuts' ring, the hand holes)
    pat = (CAR.get("WHEEL_FACETS") or {}).get("pattern")
    if pat:
        face = inside(rim)
        img = mix(img, g[pat["face"]], face)
        th = np.arctan2(y, x)
        for key, k, rc, hr, ht in pat["marks"]:
            d = th - np.round(th * k / (2 * np.pi)) * 2 * np.pi / k              # off the nearest mark's centreline
            e = np.hypot((r * np.cos(d) - rc * rim) / hr, r * np.sin(d) / ht) / rim   # 1 on the ellipse
            img = mix(img, g[key], np.clip((1 - e) * min(hr, ht) * rim / aa + 0.5, 0, 1) * face)
    t = np.clip((r - rim) / (r_out - rim), 0, 1)
    side = mix(g["tire"][0], g["tire"][1], np.sin(np.pi * t) ** 2)     # faint sheen mid-sidewall (round: it spins)
    side = mix(side, g["gap"], inside(rim + 0.02))                     # dark joint between the flange and the bead
    img = mix(side, img, inside(rim))
    b = (V - v0) / h                                                    # tread: 0..1 across, U around
    tr = g["tread"] * (0.8 + 0.2 * smoothstep(0.0, 0.08, np.minimum(b, 1 - b)))   # rounded shoulders
    img = np.where((b > -0.02) & (b < 1.02), tr, img)
    img = np.where((r > r_out + 0.02) & ((b < -0.02) | (b > 1.02)), g["tire"][0], img)
    for k, (su, sv) in wheel_swatches().items():
        img = np.where((np.abs(U - su) < 3 / WHEEL_TEX) & (np.abs(V - sv) < 3 / WHEEL_TEX), g[k], img)
    return img.reshape(WHEEL_TEX, WHEEL_SS, WHEEL_TEX, WHEEL_SS).mean((1, 3))


def wheel_profile(R, rr, hw):
    """Outer half (x >= 0) of the wheel's cross-section as (x, radius) strips from the tread centre to the hub: the
    low-profile tire (tread, shoulder, bulging sidewall, bead, rim flange), the step from the flange into the barrel,
    the barrel (inside face, seen through the spokes) and the disc that closes the wheel at its middle (dark, the rotor,
    its hat). Normals are smooth along a strip and split between strips. Grid units: R tire radius, rr rim flange
    radius, hw half tire width. TIRE_SHOULDER (cars/<car>.py, optional): (tread's flat half width, shoulder radius)
    for a squarer all-terrain shoulder than the default (0.075, 0.030)."""
    # the tread's flat part to 0.075, less on a tyre under ~255 mm (hw - the shoulder's 0.0303): the fixed 0.075 put
    # the shoulder out at 0.105 whatever the width (Model 3's 235 front read 254 mm wide); every other car's hw is
    # over 0.105, so their wheels stay as they were
    fl, sr, sd = min(0.075, hw - 0.0303), 0.030, 0.0345  # shoulder: flat to fl, radius sr, its centre sd under R
    if CAR.get("TIRE_SHOULDER"):
        fl, sr = CAR["TIRE_SHOULDER"]
        sd = 0.0045 + sr
    tire = [(0.0, R), (fl, R - 0.0045)]
    for a in (45, 90):
        t = math.radians(a)
        tire.append((fl + sr * math.sin(t), R - sd + sr * math.cos(t)))
    # TIRE_BULGE (optional, (out, down) grid): the sidewall's widest point that far out of hw and down from R (Cybercab:
    # 8 mm out, high up the short sidewall its big aero covers leave)
    bx, bd = CAR.get("TIRE_BULGE", (0.0022, 0.052))
    tire += [(hw + bx, R - bd), (hw - 0.0075, rr + 0.006), (hw - 0.0100, rr + 0.002)]
    step = [tire[-1], (hw - 0.0150, rr - 0.004)]
    barrel = [step[-1], (WHEEL_DISC_X, rr - 0.004)]
    disc = [barrel[-1], (WHEEL_DISC_X, WHEEL_DISC["rotor"] * rr), (WHEEL_DISC_X, WHEEL_DISC["hat"] * rr),
            (WHEEL_DISC_X, 0.0)]
    return tire, step, barrel, disc


def spoke_x(r, rr, hw):
    """Front face x of the spokes at radius r (grid): WHEEL_SPOKE inset at the barrel, dished toward the hub."""
    sp = WHEEL_SPOKE
    return hw - sp["inset"] - sp["dish"] * (1 - r / rr)


def spoke_outline(rr, rb, shape=None):
    """One Y spoke's outline (radius, angle off its centreline), counter-clockwise seen from +x (y right, z up); the
    whole spoke turned `sweep` rad more at the barrel than at the hub (a swept, turbine-like spoke). `shape` (optional,
    rr units, tangential half widths): the left edge's (r, t) from the hub out to the barrel, then the window between
    the arms from the barrel down to its tip (t 0); r past the barrel ends on it. Without it the Y is drawn from hub /
    fork / spread / main / arm. shape (argument): that outline instead of WHEEL_SPOKE's (its `lit` band). A shape with
    `polar` instead: the whole outline, (r, deg) counter-clockwise, no mirror and no sweep (an asymmetric blade)."""
    sp = WHEEL_SPOKE
    shape = shape or sp.get("shape")
    if shape and "polar" in shape:     # (Model S) any outline: (r rr units, angle deg) all the way round, as given
        return [(min(r * rr, rb), math.radians(a)) for r, a in shape["polar"]]
    if shape:
        half = [(min(r * rr, rb), -t * rr) for r, t in shape["outer"] + shape["inner"]]
    else:
        h, f, a, w = sp["hub"] * rr, sp["fork"] * rr, sp["spread"], sp["arm"] * rr
        centre = lambda r: r * a * max(0.0, r - f) / (rb - f)              # arm centreline, tangential  # noqa: E731
        crotch = next(r for r in np.linspace(f, rb, 200) if centre(r) >= w)
        left = [(h, -sp["main"][0] * rr), (f, -sp["main"][1] * rr)] + [(r, -centre(r) - w)
                                                                      for r in (f + 0.5 * (rb - f), rb)]
        inner = [(rb, -centre(rb) + w), (f + 0.75 * (rb - f), -centre(f + 0.75 * (rb - f)) + w), (crotch, 0.0)]
        half = left + inner                              # hub, out along the left edge, back down the left arm's inside
    h = half[0][0]
    pts = half + [(r, -t) for r, t in reversed(half[:-1])]
    out = [(r, t / r) for r, t in pts]
    return [(r, ang + sp["sweep"] * (r - h) / (rb - h)) for r, ang in out] if sp["sweep"] else out


def stage_wheel(r, width, rim=None, tag="", axle=None):
    """Procedural wheel (axle along X, vanilla Vehicles_Wheel convention), both faces alike: tire radius r and width in
    grid, spokes per the car's WHEEL_SPOKE (Model Y 21" Arachnid 2.0, Model 3 20" Warp); MOD wheel FBX (two equal UV layers) + 64^2 texture. -> triangle count.
    rim: the rim flange radius (grid; default WHEEL_RIM x r), tag: after "_Wheel" / "_wheel" in the file names (a
    second wheel model: TIRE_AXLES' rear, the front's rim on the rear tyre). axle (Semi's PHYS): one model for a whole
    axle, this wheel at each x (grid) round the axle's one physics wheel, on the untagged wheel's texture (no PNG of
    its own). Fresh scene: the caller saves its own .blend first."""
    from mathutils.geometry import tessellate_polygon
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rr = rim or WHEEL_RIM * r
    strips = wheel_profile(r, rr, width / 2)
    rb = strips[2][0][1]                                 # barrel radius: the spokes end on it
    n = WHEEL_SEG
    (cu, cv), rho, (v0, h) = WHEEL_UV["c"], WHEEL_UV["rho"], WHEEL_UV["tread"]
    sw, fc = wheel_swatches(), CAR.get("WHEEL_FACETS")
    lip = fc and fc.get("ring")                           # the step strip takes the ring's last swatch (below)
    step = lip[-1] if lip else "lip" if CAR.get("WHEEL_LIP") else None   # ... or WHEEL_LIP's flat lip colour
    xw = strips[0][3][0]                                 # the tread strip spans the tread and both shoulders
    ang = [2 * math.pi * j / n - math.pi for j in range(n + 1)]
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UV0")
    rings, loop_n, loop_v = {}, [], []

    def ring(x, rad):
        key = (round(x, 6), round(rad, 6))
        if key not in rings:
            rings[key] = [bm.verts.new((x, rad * math.cos(a), rad * math.sin(a))) for a in ang[:n]] if rad > 1e-9 \
                else [bm.verts.new((x, 0.0, 0.0))] * n
        return rings[key]

    for side in (1, -1):
        for si, pts in enumerate(strips):
            p = np.array(pts, float)
            t = np.gradient(p, axis=0)
            nrm = np.stack([-t[:, 1], t[:, 0]], 1)       # outward (x, radius) normal of the profile walked hub-wards
            nrm /= np.linalg.norm(nrm, axis=1, keepdims=True)
            for i in range(len(pts) - 1):
                ra, rb_ = ring(side * p[i, 0], p[i, 1]), ring(side * p[i + 1, 0], p[i + 1, 1])
                tread = si == 0 and i < 3
                for j in range(n):
                    corners = [(ra, i, j), (ra, i, j + 1), (rb_, i + 1, j + 1), (rb_, i + 1, j)]
                    if side < 0:
                        corners.reverse()                # mirrored half: keep the winding outward
                    corners = [c for k, c in enumerate(corners) if c[0][c[2] % n] not in
                               [d[0][d[2] % n] for d in corners[:k]]]          # the hub ring is one vertex
                    f = bm.faces.new([c[0][c[2] % n] for c in corners])
                    for lp, (rg, pi, col) in zip(f.loops, corners):
                        x, y, z = lp.vert.co
                        lp[uv].uv = (col / n, v0 + (x / xw * 0.5 + 0.5) * h) if tread else sw["barrel"] if si == 2 \
                            else sw[step] if si == 1 and step else (cu - y / r * rho, cv + z / r * rho)
                        nx, nr = nrm[pi]
                        loop_n.append((side * nx, nr * math.cos(ang[col]), nr * math.sin(ang[col])))
                        loop_v.append(lp.vert)

    def flat(vs, want, spot):
        """Face on verts vs, wound to face `want`, flat normal, UV on a swatch (spot None: the disc's planar layout)."""
        f = bm.faces.new(vs)
        f.normal_update()
        if f.normal.dot(want) < 0:
            f.normal_flip()
        for lp in f.loops:
            lp[uv].uv = sw[spot] if spot else (cu - lp.vert.co.y / r * rho, cv + lp.vert.co.z / r * rho)
            loop_n.append(tuple(f.normal))
            loop_v.append(lp.vert)

    # WHEEL_TURN (a wheel whose real design is the same both sides of the car, Model Y L's Machina cover): the game draws
    # all four wheels from this one model, moved but never mirrored (BaseVehicle.java:4511-4538), so the left wheels
    # show its -x face and the right ones its +x face. Faces mirrored through x = 0 (the default) turn the right side's
    # pattern the other way round; with WHEEL_TURN the +x face's spokes and facet shapes are the -x face's turned 180 deg
    # about the vertical, here y (export_fbx writes y as the file's Z, the vehicle frame's up: convert.py stage_view
    # stands the raw wheel mesh on Z), (x, y, z) -> (-x, y, -z): the default +x face mirrored in z (`fz`). The round
    # parts (profile, hub cap, facet face, ring) map onto themselves (WHEEL_SEG is even), so they are left as they are
    turn = CAR.get("WHEEL_TURN")
    sp, outline = WHEEL_SPOKE, spoke_outline(rr, rb)
    # `lit` (optional): the face and the walls in the `edge` grey, the lit band over the face, 1.5 mm in front
    lit, face = (spoke_outline(rr, rb, sp["lit"]), "edge") if "lit" in sp else (None, "spoke")
    hw = width / 2
    for side in (1, -1):
        out, fz = Vector((side, 0, 0)), -1 if turn and side > 0 else 1
        for k in range(sp["n"]):
            a0 = 2 * math.pi * k / sp["n"] + math.radians(sp.get("at", 0))   # `at` (optional): first spoke, deg
            yz = [(rad * math.cos(a0 + da), fz * rad * math.sin(a0 + da)) for rad, da in outline]
            front = [bm.verts.new((side * spoke_x(rad, rr, hw), y, z)) for (rad, _), (y, z) in zip(outline, yz)]
            back = [bm.verts.new((side * (spoke_x(rad, rr, hw) - sp["depth"]), y, z))
                    for (rad, _), (y, z) in zip(outline, yz)]
            for tri in tessellate_polygon([[Vector((y, z, 0)) for y, z in yz]]):
                flat([front[i] for i in tri], out, face)
            if lit:
                lz = [(rad * math.cos(a0 + da), fz * rad * math.sin(a0 + da)) for rad, da in lit]
                lv = [bm.verts.new((side * (spoke_x(rad, rr, hw) + 0.0015), y, z)) for (rad, _), (y, z) in zip(lit, lz)]
                for tri in tessellate_polygon([[Vector((y, z, 0)) for y, z in lz]]):
                    flat([lv[i] for i in tri], out, "spoke")
            m = len(outline)
            for i in range(m):
                j = (i + 1) % m
                if {outline[i][0], outline[j][0]} == {rb} or {outline[i][0], outline[j][0]} == {outline[0][0]}:
                    continue                             # ends on the barrel and under the hub cap: no wall
                (y0, z0), (y1, z1) = yz[i], yz[j]
                flat([front[i], front[j], back[j], back[i]], fz * Vector((0, z1 - z0, -(y1 - y0))), face)
        rc, xc = sp["cap"] * rr, spoke_x(sp["cap"] * rr, rr, hw) + 0.004
        ca, cn, fc_ = ang[:n], n, 1                      # the hub cap round, or WHEEL_SPOKE cap_n sided (from `at`,
        if sp.get("cap_n"):                              # turned with the spokes)
            cn, fc_ = sp["cap_n"], fz
            ca = [2 * math.pi * k / cn + math.radians(sp.get("at", 0)) for k in range(cn)]
        cf = [bm.verts.new((side * xc, rc * math.cos(a), fc_ * rc * math.sin(a))) for a in ca]
        cb = [bm.verts.new((side * (xc - sp["depth"] - 0.006), rc * math.cos(a), fc_ * rc * math.sin(a))) for a in ca]
        hub = bm.verts.new((side * (xc + 0.003), 0.0, 0.0))
        cap = fc.get("axle_cap", "cap") if fc and axle else "cap"
        for j in range(cn):
            flat([hub, cf[j], cf[(j + 1) % cn]], out, cap)
            flat([cf[j], cf[(j + 1) % cn], cb[(j + 1) % cn], cb[j]],
                 Vector((0, math.cos(ca[j] + math.pi / cn), fc_ * math.sin(ca[j] + math.pi / cn))), cap)
    # WHEEL_FACETS (an aero cover, Model Y L's 19" Machina 2.0): a flat face over the spokes' back, `sink` behind their
    # front, from the hub cap to the barrel (the disc and barrel behind it hidden), the spokes (if any) standing out of
    # it as relief; the face takes the `face` swatch's colour. On it, `n` times round the wheel (the first `at` deg off
    # the first spoke), the flat polygons `shapes`: (swatch, ((radius / rim flange radius, angle deg), ...)), a little in
    # front of the face. `ring` (inner radius / rim flange radius, swatch[, step swatch]): a band from there out to the
    # barrel, and the step from the flange into the barrel, in that swatch or the step swatch if given (a thin machined
    # rim edge: the 64 px texture blurs a flange ring away; a dark step leaves the band alone, thinner); the shapes stop
    # at its inner radius. `axle_face` (Semi): the whole-axle model's face in that swatch instead (the drive axles' flat
    # grey covers on the front wheel's texture), `axle_cap` its hub cap's swatch (their small centre disc); `pattern`
    # (Semi, wheel_texture): the other wheel's face on the disc's planar layout instead of the `face` swatch
    if fc:
        cx = lambda rad: spoke_x(rad, rr, hw) - fc["sink"]                    # noqa: E731
        radii = np.linspace(sp["cap"] * rr, rb, fc["rings"] + 1)
        rmax = fc["ring"][0] * rr if lip else rb
        for side in (1, -1):
            out, fz = Vector((side, 0, 0)), -1 if turn and side > 0 else 1
            rg = [[bm.verts.new((side * cx(rad), rad * math.cos(a), rad * math.sin(a))) for a in ang[:n]]
                  for rad in radii]
            for a_, b_ in zip(rg[:-1], rg[1:]):
                for j in range(n):
                    flat([a_[j], a_[(j + 1) % n], b_[(j + 1) % n], b_[j]], out,
                         fc.get("axle_face", fc["face"]) if axle else None if "pattern" in fc else fc["face"])
            if lip:
                band = [[bm.verts.new((side * (cx(rad) + 0.0015), rad * math.cos(a), rad * math.sin(a)))
                         for a in ang[:n]] for rad in (rmax, rb)]
                for j in range(n):
                    flat([band[0][j], band[0][(j + 1) % n], band[1][(j + 1) % n], band[1][j]], out, lip[1])
            for k in range(fc["n"]):
                a0 = 2 * math.pi * k / fc["n"] + math.radians(fc["at"])
                for spot, pts in fc["shapes"]:
                    rd = [(min(f * rr, rmax), a0 + math.radians(d)) for f, d in pts]
                    yz = [(rad * math.cos(a), fz * rad * math.sin(a)) for rad, a in rd]
                    vs = [bm.verts.new((side * (cx(rad) + 0.0015), y, z)) for (rad, _), (y, z) in zip(rd, yz)]
                    for tri in tessellate_polygon([[Vector((y, z, 0)) for y, z in yz]]):
                        flat([vs[i] for i in tri], out, spot)
    me = bpy.data.meshes.new(NAME + "_Wheel" + tag)
    bm.verts.index_update()
    loop_v = [v.index for v in loop_v]
    bm.to_mesh(me)
    bm.free()
    low = bpy.data.objects.new(NAME + "_Wheel" + tag, me)
    bpy.context.scene.collection.objects.link(low)
    lv = np.empty(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", lv)
    assert lv.tolist() == loop_v, "bmesh -> mesh reordered the loops"
    me.shade_smooth()
    me.attributes.new("custom_normal", "FLOAT_VECTOR", "CORNER").data.foreach_set(
        "vector", np.array(loop_n, np.float32).ravel())
    me.update()
    # vehiclewheel_static.vert reads uv at location 3 (location 2 is the tangent of the vanilla wheels' .txt meshes), but
    # an FBX static mesh is pos, normal, UV0, UV1, bound by element index (ImportedStaticMesh.java:29-35,
    # VertexBufferObject.java:324-345). With one UV map the shader read attribute 3 left over from an earlier draw:
    # garbage UVs. UV1 = UV0 puts the wheel's own UVs there
    me.uv_layers.new(name="UV1")
    if axle:            # the copies joined into `low` (active, last): the attributes and UVs go with them
        from mathutils import Matrix
        cps = []
        for x in axle[:-1]:
            m2 = me.copy()
            m2.transform(Matrix.Translation((x, 0, 0)))
            cps.append(bpy.data.objects.new(f"{low.name}_{len(cps)}", m2))
            bpy.context.scene.collection.objects.link(cps[-1])
        me.transform(Matrix.Translation((axle[-1], 0, 0)))
        select_only(*cps, low)
        bpy.ops.object.join()
    else:
        args = (strips[0][3][1] / r, rr / r if rim else WHEEL_RIM)
        grey = wheel_texture(*args)[::-1]                                                      # rows run bottom-up
        rgb = [wheel_texture(*args, ch=i)[::-1] for i in range(3)] if CAR.get("WHEEL_TINT") else [grey] * 3
        save_png(np.dstack([*rgb, np.ones_like(grey)]), os.path.join(TEX_DIR, NAME + "_wheel" + tag.lower() + ".png"),
                 "wheel" + tag.lower())
    mat = bpy.data.materials.new(NAME + "_Wheel" + tag)
    me.materials.append(mat)
    export_fbx(low, os.path.join(VEH_DIR, NAME + "_Wheel" + tag + ".fbx"))
    print("WHEEL" + tag, "tris", tris(low), "radius", r, "rim", round(rr, 4), "barrel", round(rb, 4), "width", width,
          "spoke back x", round(spoke_x(rb, rr, width / 2) - WHEEL_SPOKE["depth"], 4))
    return tris(low)


# zones that take UV1 only from the same ModernCar zones (the maps draw cracks and broken-lamp holes there); everything
# else takes the body panels. ModernCar has one UV1 triangle per lamp (its tail lamps are the Stop zones) and our head
# bar is 1.5 grid wide: our lamps (along, z) tile round that triangle at DAMAGE_PX (DAMAGE_LAMPS; by nearest surface
# the corner lamps landed off it on blank texels). ModernCar's boot is a long deck with a
# short back while our tailgate is mostly upright: by nearest surface it took the dent blob on the boot's back
# (Veh_Damage1 58% vs ModernCar 18%), so its bounding box is first fitted onto ModernCar's (DAMAGE_BOX). A long sloped
# tailgate (Cybercab) fitted onto that whole box runs ahead of ModernCar's deck: DAMAGE_BOX_REF (per car) narrows the box
DAMAGE_GROUPS = (("WinT",), ("WinH",), ("WinLH",), ("WinLT",), ("WinRH",), ("WinRT",),
                 ("LightLH",), ("LightRH",), ("LightLT", "StopL"), ("LightRT", "StopR"), ("Boot",))
DAMAGE_LAMPS, DAMAGE_BOX = (7, 8, 9, 10), (11,)          # group numbers (index in DAMAGE_GROUPS + 1)
DAMAGE_PX = 80                                           # lamp UV1 density, px of 512 per grid (vanilla panels 75-100)
GROUP_OF = {z: i + 1 for i, zs in enumerate(DAMAGE_GROUPS) for z in zs}
ZCODE = np.array([""] * 125, object)            # mask colour (channels in quarters) -> zone name
for _k, _c in Z.items():
    ZCODE[int(np.rint(np.array(_c) * 4) @ [25, 5, 1])] = _k


def zone_codes(rgba):
    """Zone code (index into ZCODE) per mask texel, -1 off the 27 colours (antialiased edges) or where alpha < 0.5."""
    q = rgba[..., :3] * 4
    c = np.rint(q).astype(np.int64) @ [25, 5, 1]
    ok = (np.abs(q - np.rint(q)).max(-1) < 0.08) & (rgba[..., 3] > 0.5) & (ZCODE[c] != "")
    return np.where(ok, c, -1)


def fan_tris(me):
    """Loop-index triples of every polygon's fan triangulation, and each triangle's polygon."""
    ls, lt = (np.empty(len(me.polygons), np.int64) for _ in range(2))
    me.polygons.foreach_get("loop_start", ls)
    me.polygons.foreach_get("loop_total", lt)
    t, p = [], []
    for k in range(1, lt.max() - 1):
        s = np.flatnonzero(lt > k + 1)
        t.append(np.stack([ls[s], ls[s] + k, ls[s] + k + 1], 1))
        p.append(s)
    return np.concatenate(t), np.concatenate(p)


def loop_data(me, uv_names):
    lv = np.empty(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", lv)
    uvs = []
    for nm in uv_names:
        a = np.empty(len(me.loops) * 2)
        me.uv_layers[nm].data.foreach_get("uv", a)
        uvs.append(a.reshape(-1, 2))
    return lv, uvs


def tri_dist(p, a, b, c):
    """Squared distance from p to triangle abc and the barycentric weights (..., 3) of p projected on its plane, not
    clamped to the triangle (broadcasts)."""
    ab, ac, ap = b - a, c - a, p - a
    d00, d01, d11 = (ab * ab).sum(-1), (ab * ac).sum(-1), (ac * ac).sum(-1)
    d20, d21 = (ap * ab).sum(-1), (ap * ac).sum(-1)
    den = np.maximum(d00 * d11 - d01 * d01, 1e-12)
    v, w = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
    plane = np.stack([1 - v - w, v, w], -1)
    d = np.where((v >= 0) & (w >= 0) & (v + w <= 1), ((ap - v[..., None] * ab - w[..., None] * ac) ** 2).sum(-1), np.inf)
    vs = (a, b, c)
    for i, j in ((0, 1), (0, 2), (1, 2)):                 # outside: nearest point of an edge
        e = vs[j] - vs[i]
        t = np.clip(((p - vs[i]) * e).sum(-1) / np.maximum((e * e).sum(-1), 1e-12), 0, 1)
        d = np.minimum(d, ((p - vs[i] - t[..., None] * e) ** 2).sum(-1))
    return d, plane


def nearest_tri(p, tri, chunk=256, normals=None, tn=None):
    """Index of the triangle (M x 3 x 3) nearest to each point (N x 3) and the point's barycentric weights on its plane
    (extrapolated past its edges: clamped to the edge, a third of the faces collapsed to a line where our surface
    reaches past ModernCar's, e.g. our door bottoms 14 cm below its side strip; capping the extrapolation at 15 cm
    collapsed more). With normals: only triangles within 73 deg (|cos| > 0.3) of the point's normal, all of them where
    none is."""
    idx, bary = np.empty(len(p), np.int64), np.empty((len(p), 3))
    for s in range(0, len(p), chunk):
        d, bc = tri_dist(p[s:s + chunk, None], tri[None, :, 0], tri[None, :, 1], tri[None, :, 2])
        if normals is not None:
            ok = np.abs(normals[s:s + chunk] @ tn.T) > 0.3
            d = np.where(ok | ~ok.any(1, keepdims=True), d, np.inf)
        k = d.argmin(1)
        idx[s:s + chunk], bary[s:s + chunk] = k, bc[np.arange(len(k)), k]
    return idx, bary


def uv_cover(tris):
    """512 x 512 texels (rows from the bottom, as img_np) whose centres lie in any of the UV triangles (N x 3 x 2)."""
    m = np.zeros((512, 512), bool)
    yy, xx = np.mgrid[0:512, 0:512]
    P = np.stack([(xx + 0.5) / 512, (yy + 0.5) / 512], -1)
    for q in tris:
        lo = np.clip(np.floor(q.min(0) * 512).astype(int), 0, 512)
        hi = np.clip(np.ceil(q.max(0) * 512).astype(int), 0, 512)
        e1, e2 = q[1] - q[0], q[2] - q[0]
        den = e1[0] * e2[1] - e1[1] * e2[0]
        if (hi <= lo).any() or abs(den) < 1e-12:
            continue
        p = P[lo[1]:hi[1], lo[0]:hi[0]] - q[0]
        b1 = (p[..., 0] * e2[1] - p[..., 1] * e2[0]) / den
        b2 = (e1[0] * p[..., 1] - e1[1] * p[..., 0]) / den
        m[lo[1]:hi[1], lo[0]:hi[0]] |= (b1 >= 0) & (b2 >= 0) & (b1 + b2 <= 1)
    return m


def damage_own(me, co, fc, fn, blv, fgrp, fisl, out, rco, rn, ru1, risl, rcls, tries):
    """DAMAGE_OWN (optional per car: how many other ModernCar islands to try): a body face (group 0) whose UV1 lands on
    texels of Veh_Damage1/2 that are opaque but no ModernCar body panel's (a lamp's broken-glass art, or art no ModernCar
    triangle maps) takes the next nearest ModernCar body island (same pick as damage_uv1, nearest first) where less of
    it does; out (UV1 per loop) and fisl change in place. Why (Cybercab r10 on): our rear corner facet sits where
    ModernCar has its tail lamp, extrapolated off ModernCar's tail panel (one half of a UV quad, the other half the
    lamp) onto the lamp hole: a brown block at condition < 40; the duck lip's end cap ran off it onto a grey streak no
    ModernCar triangle uses, drawn untinted in Tail: a white dot at < 60. One landing mostly on solid art (mean alpha of
    the two maps over 0.5) takes, among islands as clean, one where they are less opaque: the rear corner's small rear
    facets, nearest-clean on ModernCar's hood front, sat on a solid dent spot there and drew it as a lone grey-brown
    blob under the lip's end at < 60 (e2e cc8a r55). (Every landing to its least opaque: 12,700 cm2 moved, the front's
    damage a third fainter.)"""
    def grow(m):                    # one texel, 8 neighbours
        p = np.pad(m, 1)
        return np.any([p[1 + i:513 + i, 1 + j:513 + j] for i in (-1, 0, 1) for j in (-1, 0, 1)], 0)

    body = grow(grow(uv_cover(ru1[rcls == 0])))     # 2 px: just past an island's edge is still that panel's pattern
    VT = os.path.join(vanilla.PZ, "textures", "Vehicles")
    ink = np.max([img_np(bpy.data.images.load(os.path.join(VT, f"Veh_Damage{i}.png")))[..., 3] for i in (1, 2)], 0)
    opaque = ink > 0.5
    # grow: the maps are sampled bilinear; a lamp's art runs ~3 px past its triangle (ModernCar's tail panel shares the
    # lamp's UV quad: the hole crosses the diagonal into the panel's half). Not-skin triangles (-1) are not grown: the
    # rocker undersides border the door strip
    other = grow(grow(grow(uv_cover(ru1[rcls > 0])))) | uv_cover(ru1[rcls < 0])
    bad = grow(opaque) & ~(body & ~other)
    ft, fp = fan_tris(me)
    r = np.random.default_rng(0).random((16, 2))
    r[r.sum(1) > 1] = 1 - r[r.sum(1) > 1]
    w = np.stack([1 - r.sum(1), r[:, 0], r[:, 1]], 1)

    def frac(uv, F, m=None):
        """Share of the faces' (F) UV1 samples on bad texels, or their mean of m (maps repeat)."""
        t = np.flatnonzero(np.isin(fp, F))
        s = np.einsum("sk,tkc->tsc", w, uv[ft[t]]) % 1
        hit = (bad if m is None else m)[(s[..., 1] * 512).astype(int) % 512, (s[..., 0] * 512).astype(int) % 512]
        hit = hit.mean(1)
        return (np.bincount(fp[t], hit, len(fc)) / np.maximum(np.bincount(fp[t], minlength=len(fc)), 1))[F]

    F = np.flatnonzero(fgrp == 0)
    best = frac(out, F)
    F, best = F[best > 0], best[best > 0]
    best_ink = frac(out, F, ink)
    T = np.flatnonzero(rcls == 0)
    isl = np.unique(risl[T])
    cand = np.empty((len(F), len(isl)))            # distance from each face to each island (normals as nearest_tri)
    for s in range(0, len(F), 256):
        d, _ = tri_dist(fc[F[s:s + 256], None], rco[T][None, :, 0], rco[T][None, :, 1], rco[T][None, :, 2])
        ok = np.abs(fn[F[s:s + 256]] @ rn[T].T) > 0.3
        d = np.where(ok | ~ok.any(1, keepdims=True), d, np.inf)
        cand[s:s + 256] = np.stack([d[:, risl[T] == k].min(1) for k in isl], 1)
    cand[np.arange(len(F)), np.searchsorted(isl, fisl[F])] = np.inf       # the island it has
    order = np.argsort(cand, 1)[:, :tries]
    ls = np.empty(len(me.polygons), np.int64)
    me.polygons.foreach_get("loop_start", ls)
    lt = np.empty(len(me.polygons), np.int64)
    me.polygons.foreach_get("loop_total", lt)
    for j in range(order.shape[1]):
        for k in np.unique(order[:, j]):
            S = np.flatnonzero((order[:, j] == k) & np.isfinite(cand[np.arange(len(F)), order[:, j]]))
            if not len(S):
                continue
            L = np.concatenate([np.arange(ls[f], ls[f] + lt[f]) for f in F[S]])
            TT = T[risl[T] == isl[k]]
            kk, bc = nearest_tri(co[blv[L]], rco[TT])
            uv = out.copy()
            uv[L] = np.einsum("nk,nkc->nc", bc, ru1[TT[kk]])
            fr, fi = frac(uv, F[S]), frac(uv, F[S], ink)
            better = (fr < best[S]) | ((fr == best[S]) & (best_ink[S] > 0.5) & (fi < best_ink[S]))
            for i in np.flatnonzero(better):
                f = F[S[i]]
                out[ls[f]:ls[f] + lt[f]] = uv[ls[f]:ls[f] + lt[f]]
            fisl[F[S[better]]], best[S[better]], best_ink[S[better]] = isl[k], fr[better], fi[better]
    print("DAMAGE_OWN", len(F), "body faces on bad texels:", int((best == 0).sum()), "moved off them,",
          int((best > 0).sum()), "still partly on them")


def damage_uv1(body, fzone):
    """UV1 of the body (the shared Veh_Damage1/2, Veh_Rust and Veh_Blood_* 512 maps) taken over from vanilla ModernCar:
    its skin is stretched onto ours (length and height by bbox, width by the half width below the belt) and every face
    takes ModernCar's UV1 nearby: DAMAGE_GROUPS zones only from the same ModernCar zones, the rest only from its body
    panels. Each face picks one ModernCar UV1 island (nearest triangle within 73 deg of its normal) and each corner takes
    the UV1 of that island's nearest triangle at its projection (nearest_tri), so the pattern runs on across a panel and
    never stretches over an island seam. Both sides share ModernCar's side strip, as in vanilla. UV0 x 0.56 (before
    2026-10-24) put the car in the maps' empty lower-left corner: windscreen and left windows never cracked.
    fzone: mask zone per polygon (face_zones).
    Must run before the doors are cut out of the body: the door meshes keep the body's UV0 / UV1."""
    ref = vanilla.load(DAMAGE_REF)
    rm = ref.data
    rm.uv_layers.active = rm.uv_layers["UV1"]
    pisl = np.empty(len(rm.polygons), np.int64)
    for k, faces in enumerate(mesh_utils.mesh_linked_uv_islands(rm)):
        pisl[faces] = k
    rt, rp = fan_tris(rm)
    lv, (u0, u1) = loop_data(rm, ("UV0", "UV1"))
    rco, ru0, ru1, risl = mesh_co(ref)[lv][rt], u0[rt], u1[rt], pisl[rp]
    bpy.data.objects.remove(ref)
    # zone of each ModernCar triangle: majority of 64 samples on its mask. Skin = painted at most of them (its interior,
    # underbody and wheel wells are not, and the nearest surface must be the outside) and a real UV1 triangle: 176 of
    # its 406 skin triangles (4.2 of 18.4 grid^2: edges, jambs, part of the hood and boot) have UV1 collapsed to a point
    # (under 20 px of the 512 maps per grid, vs 75-100 on the panels); our faces nearest to them got one texel
    r = np.random.default_rng(0).random((64, 2))
    r[r.sum(1) > 1] = 1 - r[r.sum(1) > 1]
    uv = np.einsum("sk,tkc->tsc", np.stack([1 - r.sum(1), r[:, 0], r[:, 1]], 1), ru0)
    msk = img_np(bpy.data.images.load(os.path.join(vanilla.PZ, "textures", "Vehicles", DAMAGE_REF_MASK)))
    h, w = msk.shape[:2]
    c = zone_codes(msk[np.clip((uv[..., 1] * h).astype(int), 0, h - 1), np.clip((uv[..., 0] * w).astype(int), 0, w - 1)])
    e, f = ru1[:, 1] - ru1[:, 0], ru1[:, 2] - ru1[:, 0]
    a3 = np.linalg.norm(np.cross(rco[:, 1] - rco[:, 0], rco[:, 2] - rco[:, 0]), axis=1)
    skin = ((c >= 0).mean(1) > 0.5) & (np.abs(e[:, 0] * f[:, 1] - e[:, 1] * f[:, 0]) * 512 ** 2 > 20 ** 2 * a3)
    cnt = np.stack([(c == k).sum(1) for k in range(125)], 1)
    rzone = ZCODE[cnt.argmax(1)]
    grp = lambda zn: np.array([GROUP_OF.get(z, 0) for z in zn])  # noqa: E731
    rcls = np.where(skin, grp(rzone), -1)
    # stretch ModernCar onto the body
    co = mesh_co(body)

    def frame(v):
        lo, hi = v.min(0), v.max(0)
        return lo, hi, np.abs(v[v[:, 2] < lo[2] + 0.55 * (hi[2] - lo[2]), 0]).max()   # below the belt: no mirrors
    (blo, bhi, bw), (rlo, rhi, rw) = frame(co), frame(rco[skin].reshape(-1, 3))
    s = np.array([bw / rw, *((bhi - blo) / (rhi - rlo))[1:]])
    off = np.array([0, *(blo - rlo * s)[1:]])
    rco = rco * s + off
    rn = np.cross(rco[:, 1] - rco[:, 0], rco[:, 2] - rco[:, 0])
    rn /= np.maximum(np.linalg.norm(rn, axis=1, keepdims=True), 1e-12)
    me = body.data
    fn = np.empty(len(me.polygons) * 3)
    me.polygons.foreach_get("normal", fn)
    fn, fc = fn.reshape(-1, 3), face_centres(body)
    fcls = grp(fzone)
    blv, _ = loop_data(me, ())
    lt = np.empty(len(me.polygons), np.int64)
    me.polygons.foreach_get("loop_total", lt)
    lf = np.repeat(np.arange(len(lt)), lt)
    box = {}                                        # group -> (our min, size, ModernCar min, size)
    for g in DAMAGE_BOX:
        # optional per car (DAMAGE_BOX_REF {group: dict(islands=ModernCar UV1 islands, y=(lo, hi))}): ModernCar's box from
        # those islands only, and only the part (lo, hi) of its length (0 its rear, 1 its front) taken as the target
        ref_ = CAR.get("DAMAGE_BOX_REF", {}).get(g, {})
        isl = ref_.get("islands")
        p, q = co[blv[fcls[lf] == g]], rco[(rcls == g) & (np.isin(risl, isl) if isl else True)].reshape(-1, 3)
        if len(p) and len(q):
            qlo, qsz = q.min(0), np.ptp(q, 0)
            if "y" in ref_:
                qlo[1], qsz[1] = qlo[1] + ref_["y"][0] * qsz[1], (ref_["y"][1] - ref_["y"][0]) * qsz[1]
            box[g] = (p.min(0), np.maximum(np.ptp(p, 0), 1e-6), qlo, qsz)
    put = lambda p, g: (p - box[g][0]) / box[g][1] * box[g][3] + box[g][2] if g in box else p  # noqa: E731
    fgrp, fisl = fcls.copy(), np.empty(len(fc), np.int64)
    for g in range(len(DAMAGE_GROUPS) + 1):
        F = np.flatnonzero(fcls == g)
        T = np.flatnonzero(rcls == g)
        if not len(T):
            T, fgrp[F] = np.flatnonzero(rcls == 0), 0
        k, _ = nearest_tri(put(fc[F], g), rco[T], normals=fn[F], tn=rn[T])
        fisl[F] = risl[T[k]]
    # corners: the face's island (its triangles of the same group), UV1 of the nearest one's plane there
    out = np.empty((len(blv), 2))
    key = fisl[lf] * 16 + fgrp[lf]
    for kk in np.unique(key):
        L = np.flatnonzero(key == kk)
        T = np.flatnonzero((risl == kk // 16) & (rcls == kk % 16))
        vv, inv = np.unique(blv[L], return_inverse=True)
        k, bc = nearest_tri(put(co[vv], kk % 16), rco[T])
        out[L] = np.einsum("nk,nkc->nc", bc, ru1[T[k]])[inv]
    if CAR.get("DAMAGE_OWN"):
        damage_own(me, co, fc, fn, blv, fgrp, fisl, out, rco, rn, ru1, risl, rcls, CAR["DAMAGE_OWN"])
    for g in CAR.get("DAMAGE_FILL", ()):   # optional per car: the group's UV1 stretched box onto ModernCar's island box
        L, q = np.flatnonzero(fgrp[lf] == g), ru1[rcls == g].reshape(-1, 2)
        if len(L) and len(q):
            u = out[L]
            out[L] = q.min(0) + (u - u.min(0)) / np.maximum(np.ptp(u, 0), 1e-9) * np.ptp(q, 0)
    for g in DAMAGE_LAMPS:      # lamps: tiled at panel density round ModernCar's lamp triangle, our corner lamp at its
        L = np.flatnonzero(fgrp[lf] == g)      # centre (else the bar's middle): the box round it is half blank
        if not len(L):
            continue
        p = co[blv[L]]
        a = [int(np.argmax(np.ptp(p[:, :2], 0))), 2]         # along the lamp (x or y), across it (z)
        q = ru1[rcls == g].reshape(-1, 2)
        s = np.argsort(-np.ptp(q, 0))                       # the UV box's long, short side
        size = np.ptp(q, 0)[s]
        fl = lf[L]
        stop = np.isin(fzone[fl], ("StopL", "StopR"))
        o = p[stop].mean(0) if stop.any() else (p.min(0) + p.max(0)) / 2
        t = (p[:, a] - o[a]) * DAMAGE_PX / 512
        cen = np.stack([np.bincount(fl, t[:, i]) for i in range(2)], 1)[fl] / np.bincount(fl)[fl, None]
        # optional per car (DAMAGE_LAMP_AT {group: UV1}): another tile centre in the triangle's box (small lamps)
        ctr = np.array(CAR.get("DAMAGE_LAMP_AT", {}).get(g, q.mean(0)), float)
        out[L[:, None], s] = ctr[s] + t - np.round(cen / size) * size    # whole faces per tile
    me.uv_layers["UV1"].data.foreach_set("uv", out.ravel())
    print("UV1 from", DAMAGE_REF, "islands", len(np.unique(fisl)), "faces per own-zone group",
          {"/".join(zs): int((fgrp == i + 1).sum()) for i, zs in enumerate(DAMAGE_GROUPS)})


# Vanilla layout (SportsCarWithDoors.fbx, ModernCarWithDoors_ez.fbx): one FBX, armature "VehicleSkeleton" (the root
# ImportedSkeleton.java:57-60 looks up), one bone "<Part>_bone" per door, one mesh per door weighted 1.0 to its bone
# ("<file>|<mesh>", ProcessedAiScene.java:97-124), one clip per door; the take name is cut at its first '|'
# (ImportedSkeleton.java:336-340), Blender writes "VehicleSkeleton|<action>". Skinned meshes carry pos, normal,
# weights, indices, UV0, UV1 (ImportedSkinnedMesh.java:74-82) = vehicle_multiuv_noreflect.vert's locations, read by
# the MOD's media/shaders/MinidoracatTesla_vehicle.vert (static = false picks <name>.vert, ShaderProgram.java:278-286).
# A part model draws with the parent car's skin, mask, damage and uninstall uniforms (Model.java:534-585), so the doors
# keep the body's UV0 / UV1 and textures.
DOOR_T, JAMB_T = 0.06, 0.08       # grid: door slab thickness (inner panel offset), body jamb depth
# DOORS (cars/<car>.py): part -> side (-1 = left, x < 0; 0 = tailgate), hinge axis, open angle (deg), clip seconds;
# GATE_IN: the tailgate's inward direction (its inner panel's offset)
CLIP_FPS = 30
DOOR_RATE = 2.5                  # default part-anim playback rate (Core.lua T.DOOR_RATE); per-part overrides in CAR["DOOR_RATE"]


def soup(ob, shift):
    """Triangle soup of a mesh: positions (+shift), tris, per-corner UV0 / UV1 / normal (7 floats), liner flag."""
    me = ob.data
    nl = len(me.loops)
    lv = np.empty(nl, np.int64)
    me.loops.foreach_get("vertex_index", lv)
    attr = []
    for nm in ("UV0", "UV1"):
        a = np.empty(nl * 2)
        me.uv_layers[nm].data.foreach_get("uv", a)
        attr.append(a.reshape(-1, 2))
    cn = np.empty(nl * 3, np.float32)
    me.corner_normals.foreach_get("vector", cn)
    attr = np.concatenate(attr + [cn.reshape(-1, 3)], 1)
    ls, lt = (np.empty(len(me.polygons), np.int64) for _ in range(2))
    me.polygons.foreach_get("loop_start", ls)
    me.polygons.foreach_get("loop_total", lt)
    lin = np.array([d.value for d in me.attributes["liner"].data], bool)
    tl, tf = [], []
    for p, (s, n) in enumerate(zip(ls, lt)):            # fan (liners are quads)
        for i in range(1, n - 1):
            tl.append((s, s + i, s + i + 1))
            tf.append(p)
    tl = np.array(tl)
    return mesh_co(ob) + shift, lv[tl], attr[tl], lin[tf]


def slab(V, T, A, sel, off, liner_attr, belt, outer_extra=None, by_pos=False):
    """Door piece: its outer faces, an inner panel DOOR_T in along off (liner_attr colour, normals in) and edge strips
    that close the slab (each takes the colour just inside its outer edge; above `belt` z liner_attr). outer_extra:
    faces with no inner panel (the mirror). by_pos: boundary edges by position, so a UV split inside the skin
    (convert.py SPLIT_COLOURS) is no edge. Returns points, tris, attributes and the boundary edges (directed as in
    the piece)."""
    tri, att = T[sel], A[sel]
    ed = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
    ea = np.concatenate([att[:, [0, 1]], att[:, [1, 2]], att[:, [2, 0]]])
    und = np.sort(np.unique(np.round(V, 6), axis=0, return_inverse=True)[1].ravel()[ed] if by_pos else ed, 1)
    _, inv, cnt = np.unique(und, axis=0, return_inverse=True, return_counts=True)
    bnd = cnt[inv.ravel()] == 1
    base = len(V)
    inner_v = V + off                                    # vertex i's inner twin is base + i
    it = tri[:, [0, 2, 1]] + base
    ia = np.repeat(liner_attr[None, None], len(tri) * 3, 0).reshape(len(tri), 3, -1).copy()
    ia[..., 4:] = -att[:, [0, 2, 1], 4:]
    a, b = ed[bnd, 0], ed[bnd, 1]
    st = np.concatenate([np.stack([b, a, a + base], 1), np.stack([b, a + base, b + base], 1)])
    fa = frame_black(pull_in(ea[bnd], att.mean(1)[np.tile(np.arange(len(tri)), 3)[bnd]]), V[a], V[b], liner_attr, belt)
    sa = np.concatenate([np.stack([fa[:, 1], fa[:, 0], fa[:, 0]], 1), np.stack([fa[:, 1], fa[:, 0], fa[:, 1]], 1)])
    P = np.concatenate([V, inner_v])
    nrm = np.cross(P[st[:, 1]] - P[st[:, 0]], P[st[:, 2]] - P[st[:, 0]])
    sa[..., 4:] = (nrm / np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-12))[:, None]
    parts_t, parts_a = [tri, it, st], [att, ia, sa]
    if outer_extra is not None:
        parts_t.insert(0, T[outer_extra])
        parts_a.insert(0, A[outer_extra])
    return P, np.concatenate(parts_t), np.concatenate(parts_a), np.stack([a, b], 1)


def pull_in(corner_attr, centre_attr, f=0.3):
    """Edge-strip UVs a little inside the face they continue: the mask is sampled bilinearly, and an edge UV on a
    zone border would put a body jamb in the door's zone (painted 0.2 grey once the door is removed)."""
    out = corner_attr.copy()
    out[..., :4] += (centre_attr[:, None, :4] - corner_attr[..., :4]) * f
    return out


def frame_black(edge_attr, pa, pb, liner_attr, belt):
    """Strips along an edge above the belt are black (window frames and their seals): there the outline runs through
    frit and roof-rail triangles, and their colours made a red-and-black comb along the door top (tesla-doors-1024a)."""
    out = edge_attr.copy()
    up = (pa[:, 2] > belt + 0.02) & (pb[:, 2] > belt + 0.02)
    out[up, :, :4] = liner_attr[:4]
    return out


def soup_object(name, V, T, A, mat):
    """Mesh object from a triangle soup (unused vertices dropped), UV0 / UV1 and free corner normals. A triangle on
    the same three vertices as an earlier one is dropped: the FBX importer keeps only one (the build's read-back)."""
    _, first = np.unique(np.sort(T, 1), axis=0, return_index=True)
    if len(first) < len(T):
        keep = np.sort(first)
        print("SOUP", name, len(T) - len(keep), "duplicate triangles dropped")
        T, A = T[keep], A[keep]
    used, T = np.unique(T.ravel(), return_inverse=True)
    T = T.reshape(-1, 3)
    me = bpy.data.meshes.new(name)
    me.from_pydata(V[used].tolist(), [], T.tolist())
    for k, nm in ((0, "UV0"), (2, "UV1")):
        me.uv_layers.new(name=nm).data.foreach_set("uv", np.ascontiguousarray(A[..., k:k + 2]).ravel())
    me.attributes.new("custom_normal", "FLOAT_VECTOR", "CORNER").data.foreach_set(
        "vector", np.ascontiguousarray(A[..., 4:7], np.float32).ravel())
    me.materials.append(mat)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def export_doors(obs):
    """Doors FBX: the armature, its skinned meshes and every action as a take (convert.py pieces)."""
    select_only(*obs)
    bpy.ops.export_scene.fbx(filepath=os.path.join(VEH_DIR, DOORS_FBX + ".fbx"), use_selection=True,
                             object_types={"ARMATURE", "MESH"}, apply_scale_options="FBX_SCALE_UNITS",
                             bake_space_transform=False, axis_forward="Y", axis_up="Z", mesh_smooth_type="OFF",
                             add_leaf_bones=False, primary_bone_axis="Y", secondary_bone_axis="X",
                             armature_nodetype="NULL", bake_anim=True, bake_anim_use_all_bones=True,
                             bake_anim_use_nla_strips=False, bake_anim_use_all_actions=True,
                             bake_anim_force_startend_keying=True, bake_anim_step=1.0, bake_anim_simplify_factor=0.0,
                             path_mode="STRIP")


# cabin palette cells, in MinidoracatTesla_vehicle.frag CABIN[] order (the colours live there): a cabin face carries
# UV1 = (CABIN_UV1_U - cell, 0) (the loader flips v, ImportedStaticMesh.java:59)
# (the bed_* cells: convert.py bed_tub's BED_TUB shade, the Cybertruck's cargo bed; silver: the Cybercab's dash band,
# CABIN_CELL_MAP; appended, so the others keep their numbers)
CABIN_CELLS = ("floor", "liner", "seat", "base", "dash", "trim", "console", "wheel", "screen_back", "screen",
               "bed_floor", "bed_rib", "bed_wall_lo", "bed_wall_mid", "bed_wall_hi", "bed_rim", "silver")
CABIN_UV1_U = -2.5
GLASS_UV1_SHIFT = 2.0     # glass faces: UV1 u + this (the shader takes it back off for the damage maps)
GLASS_DOOR_U = 16.0       # a door's glass: UV1 u + this x its shell bit number (cabin.SHELL_DOORS, 1-based; 0 the body's)
GLASS_TINT_U = 128.0      # every glass face: UV1 u + this x the car's GLASS_SHADE (cars/<car>.py, optional; 0 the family's
#                           glass): the frag's GLASS_SHUT level; over the doors' 16 x 5 + 14

# Project Viewpoint (Workshop 3809306528, a 3-D view; models.md 8 "Viewpoint") draws every vehicle face with the skin
# at its UV0, and every cabin face sits on UV0 (0, 0) (cabin.py: MinidoracatTesla_vehicle.frag colours it from UV1 and
# reads no skin there), so the skin's black corner was the whole cabin there. Each corner gets CABIN_UV0_RGB
# (cabin_corners): which corner the sample reads depends on the wrap (repeat: the four mixed, clamped: one) and
# Viewpoint's filter (Lanczos reads ~3 texels round it at the default 512 car textures). Calibration knob:
# CABIN_UV0_RGB (Viewpoint screenshots).
CABIN_UV0_RGB, CORNER_PX = (52, 52, 56), 12


def cabin_corners(rgba):
    """Paint a skin's four corners CABIN_UV0_RGB, alpha 1 (in place; H x W x 4 floats, either row order): each a square
    of up to CORNER_PX texels, short of the nearest texel that is not black (an island's bleed: Model X's is 7 texels
    from a corner). -> the four squares' sizes."""
    sizes = []
    for sy in (1, -1):
        for sx in (1, -1):
            blk = rgba[::sy, ::sx][:CORNER_PX, :CORNER_PX]
            used = np.argwhere((blk[..., :3] > 0.5 / 255).any(-1))
            n = int(used.max(1).min()) if len(used) else CORNER_PX
            blk[:n, :n, :3] = np.array(CABIN_UV0_RGB) / 255
            blk[:n, :n, 3] = 1.0
            sizes.append(n)
    return sizes


# the cabin detail model (cabin.py detail_mesh; drawn only under Viewpoint, models.md 8): one texture for every car
# (the Cybercab its own, detail_tex), DETAIL_RGB's cells (sRGB) along its top rows, the centre screen's picture in
# DETAIL_PICTURE. A face of a cell has its UV0 at that cell's centre (one colour at any filter). The cabin cells start
# from the frag's CABIN[] (vanilla's view); Viewpoint lights them its own way, so they are tuned on its screenshots
# (calibration knob): seat from CABIN[]'s 100 (a step brighter for the isometric view) to the skin corners' grey
# (CABIN_UV0_RGB, the door panels next to it), the stitch above it to stay visible (tesla-vd-1108a: 100 read near
# white in the sun).
DETAIL_TEX, DETAIL_PX, DETAIL_CELL_PX = "MinidoracatTesla_Detail", 256, 16
DETAIL_RGB = {
    "floor": (22, 22, 24), "liner": (40, 40, 44), "seat": (52, 52, 56), "base": (30, 30, 32), "dash": (58, 58, 62),
    "trim": (112, 106, 98), "console": (46, 46, 50), "wheel": (28, 28, 30), "screen_back": (16, 16, 18),
    "screen": (170, 192, 214), "stitch": (92, 92, 98), "mat": (18, 18, 20), "chrome": (170, 172, 176),
    "vent": (8, 8, 9), "mirror": (24, 24, 26), "mirror_glass": (120, 128, 136)}
DETAIL_PICTURE = (0.0, 0.0, 1.0, 0.625)    # UV (u0, v0, u1, v1): 256 x 160 texels at the bottom


def detail_cells():
    """DETAIL_RGB and the car's own cells after it (optional DETAIL_RGB_EXTRA, Cybercab: the red of the buckles' buttons
    and the STOP sign; they go in its own texture, DETAIL_TEX below)."""
    return {**DETAIL_RGB, **CAR.get("DETAIL_RGB_EXTRA", {})}


def detail_tex():
    """The detail texture's name: the shared one, or the car's own (optional DETAIL_TEX, with its extra cells)."""
    return CAR.get("DETAIL_TEX", DETAIL_TEX)


def detail_uv(cell):
    """UV0 of a detail cell's centre (rows of DETAIL_PX / DETAIL_CELL_PX cells from the top)."""
    k, per = list(detail_cells()).index(cell), DETAIL_PX // DETAIL_CELL_PX
    return ((k % per + 0.5) * DETAIL_CELL_PX / DETAIL_PX, 1 - (k // per + 0.5) * DETAIL_CELL_PX / DETAIL_PX)


def detail_texture():
    """Write TEX_DIR/detail_tex().png: the cells, and in DETAIL_PICTURE the centre screen as seen from the seat (u 0 =
    the car's left, the driver's side): the car view on the driver's third, the map with the route and the position
    arrow on the rest, the dock along the bottom. Rows bottom-up (Blender's)."""
    n = DETAIL_PX
    img = np.zeros((n, n, 4))
    img[..., 3] = 1.0
    for c, rgb in detail_cells().items():
        u, v = detail_uv(c)
        x, y, h = int(u * n), int(v * n), DETAIL_CELL_PX // 2
        img[y - h:y + h, x - h:x + h, :3] = np.array(rgb) / 255
    u0, v0, u1, v1 = DETAIL_PICTURE
    w, h = int((u1 - u0) * n), int((v1 - v0) * n)
    X, Y = np.meshgrid(np.arange(w) + 0.5, np.arange(h) + 0.5)     # picture texels, y up
    pic = np.zeros((h, w, 3))

    def fill(mask, rgb):
        pic[mask] = np.array(rgb) / 255

    def seg(p, q, r):        # within r of the segment p-q
        p, q = np.array(p, float), np.array(q, float)
        t = np.clip(((X - p[0]) * (q - p)[0] + (Y - p[1]) * (q - p)[1]) / ((q - p) @ (q - p)), 0, 1)
        return np.hypot(X - p[0] - t * (q - p)[0], Y - p[1] - t * (q - p)[1]) <= r

    fill(np.ones((h, w), bool), (34, 38, 46))                        # map
    for p, q in (((84, 104), (256, 112)), ((150, 16), (176, 160)), ((84, 52), (256, 30)), ((214, 16), (246, 160))):
        fill(seg(p, q, 3.0), (70, 78, 90))                           # roads
    fill(seg((166, 30), (172, 84), 2.6) | seg((172, 84), (184, 108), 2.6) | seg((184, 108), (256, 116), 2.6),
         (70, 150, 250))                                             # route
    fill((np.abs(X - 166) < (42 - Y) * 0.45) & (Y > 30) & (Y < 42), (235, 238, 242))   # position arrow
    car_view = X < 84
    fill(car_view, (18, 18, 21))
    for lx in (20, 64):
        fill(car_view & (np.abs(X - lx) < 1.2) & ((Y // 10) % 2 == 0), (70, 70, 76))      # lane dashes
    body = (np.abs(X - 42) < 13) & (np.abs(Y - 88) < 28)
    corner = (np.abs(X - 42) > 7) & (np.abs(Y - 88) > 22) & (np.hypot(np.abs(X - 42) - 7, np.abs(Y - 88) - 22) > 6)
    fill(body & ~corner, (205, 207, 212))                            # the car from above
    fill((np.abs(X - 42) < 10) & (Y > 94) & (Y < 104), (60, 64, 72))   # its glass roof
    fill(Y < 16, (12, 12, 14))                                       # dock
    for i in range(7):
        fill((np.abs(X - (40 + 29 * i)) < 4) & (np.abs(Y - 8) < 4), (150, 152, 158))
    img[int(v0 * n):int(v0 * n) + h, int(u0 * n):int(u0 * n) + w, :3] = pic
    save_png(img, os.path.join(TEX_DIR, detail_tex() + ".png"), "detail")



def face_classes(ob):
    """Per face: 0 paint, 1 cabin, 2 glass, from UV1 u at its first corner (MinidoracatTesla_vehicle.frag)."""
    me = ob.data
    u = np.empty(len(me.loops) * 2)
    me.uv_layers["UV1"].data.foreach_get("uv", u)
    ls = np.empty(len(me.polygons), np.int64)
    me.polygons.foreach_get("loop_start", ls)
    fu = u[0::2][ls]
    return np.where(fu < CABIN_UV1_U / 2, 1, np.where(fu > GLASS_UV1_SHIFT * 0.75, 2, 0))


def order_faces(ob):
    """Faces sorted paint, cabin, glass (stable), one material: a mesh draws its triangles in index order (FBX polygon
    order; the loader's post-process steps keep it, FileTask_LoadMesh.java:54-62), so the glass blends over the cabin
    and over the characters seated in it, drawn before the car."""
    cls = face_classes(ob)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    rank = {f: int(c) * len(cls) + i for i, (f, c) in enumerate(zip(bm.faces, cls))}
    bm.faces.sort(key=lambda f: rank[f])
    bm.faces.index_update()
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.polygons.foreach_set("material_index", np.zeros(len(ob.data.polygons), np.int64))
    while len(ob.data.materials) > 1:
        ob.data.materials.pop()
    if (np.diff(face_classes(ob)) < 0).any():
        raise SystemExit(f"{ob.name}: faces still out of paint / cabin / glass order")


def import_fbx(path):
    """FBX -> mesh in Blender axes (identity transform), the inverse of export_fbx; fresh scene."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path, axis_forward="-Z", axis_up="Y", bake_space_transform=True)
    return [o for o in bpy.data.objects if o.type == "MESH"][0]


def inside(bvh, p):
    """Point enclosed by the car (body, doors, glass): rays to both sides and up all hit it. The parts together are not
    one closed surface (door gaps, jambs), so a parity count is meaningless."""
    return all(bvh.ray_cast(Vector(p), Vector(d))[0] is not None for d in ((1, 0, 0), (-1, 0, 0), (0, 0, 1)))


S = 1.82              # vehicle scale (R5 3), model script scale = 1/S
SURROUND_STEP = 0.6   # world (= mesh) units between zombies' stands along a car's side (SurroundVehicle.java:70-90)


def f4(*v):
    return " ".join(f"{x:.4f}" for x in v)


def geometry(body, zmid, wl, r, tire_w, belt_z, doors_y, port_yz, extra_areas=(), extra=(), rear=None):
    """Vehicle script geometry block, spliced into the vehicle script (copy in TMP/geometry_block.txt). Mesh (x, y, z
    rel. mesh centre) -> script (-x, z, y) / S. wl: (side, centre y, centre z pre-centre, outer |x|) per wheel; r,
    tire_w: tire radius and width (grid); belt_z: window bottom (pre-centre z); doors_y: (front door front, B pillar,
    rear door rear) mesh y; port_yz: charge port (mesh y, pre-centre z), x from a ray onto the left side. extra_areas:
    more areas (name, mesh y centre, mesh length; across the body and both standing strips); extra: more script lines
    (a car's own parts), before the doors. rear: the rear axle's (radius, width) when its tyres differ (TIRE_AXLES):
    its wheels take them and the rear tyre parts the second wheel model <NAME>_WheelRear (stage_wheel tag)."""
    from mathutils.bvhtree import BVHTree
    co = mesh_co(body)
    me = body.data
    liner = np.array([d.value for d in me.attributes["liner"].data], bool)
    bc = co[sorted({i for k, p in enumerate(me.polygons) if not liner[k] for i in p.vertices})]
    w_body = 2 * np.abs(bc[bc[:, 2] < BODY_W_Z * H - zmid][:, 0]).max()   # below the mirrors
    hgt, ln = bc[:, 2].max() - bc[:, 2].min(), np.ptp(bc[:, 1])
    ext = (w_body / S, hgt / S, ln / S)
    bvh = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    if CAR.get("PORT_X") is None:
        hit = bvh.ray_cast(Vector((-3, port_yz[0], port_yz[1] - zmid)), Vector((1, 0, 0)))[0]
    else:   # PORT_X (mesh x; Cybercab): a port in the rear bumper, from behind onto the tail at (PORT_X, PORT z)
        hit = bvh.ray_cast(Vector((CAR["PORT_X"], -9, port_yz[1] - zmid)), Vector((0, 1, 0)))[0]
        port_yz = (hit.y, port_yz[1])
    port = (-hit.x / S, (port_yz[1] - zmid) / S, port_yz[0] / S)
    belt = belt_z - zmid
    front_y, bpil_y, rear_y = doors_y
    # SEAT front_only (a two-seater): the front row only, PassengerSeat2, the head on template MinidoracatTeslaCore,
    # MinidoracatTeslaCoreNoFrunk or MinidoracatTeslaCab; SEAT solo (one seat, the Roadster Rocket): the driver's only,
    # MinidoracatTeslaPassengerSeat1, the head on MinidoracatTeslaSolo or MinidoracatTeslaSoloNoFrunk;
    # doors_y's third value is then where the cabin ends (cabin.py's ring cut), no door
    solo = SEAT.get("solo")
    two = SEAT.get("front_only") or solo
    if two and SEAT.get("third"):
        raise SystemExit("SEAT: front_only and third")
    lo = (bc[:, 2].min() + belt) / 2
    cab = ((belt + bc[:, 2].max()) / 2, *CAB_BOX)
    aw, ah = 0.4725, 0.4725
    # PHYS (Semi): the physics in the prep's metres (front axle y 0, +Y front, ground 0, -X left), not off the mesh: the
    # centre of mass `com` (y, height) is the body's origin and the chassis box `body`, the physics `boxes` and the areas
    # sit relative to it; the wheels, attachments and passengers relative to the model offset `mo`, the mesh centre
    # placed by the front axle (wl) and the ground (zmid) (VehicleScript.toBullet, BaseVehicle.areaPositionWorld,
    # getAttachmentLocalPos; the stage-1 prototype's common_head / pbox)
    ph = CAR.get("PHYS")
    if ph:
        cy, ch = ph["com"]
        fa = max(w[1] for w in wl)                       # the front axle's mesh y
        mo = (0.0, (zmid - K * ch) / S, -(fa + K * cy) / S)

        def rel(x, y, z):                                # a prep point from the centre of mass (script)
            return 0.0 - K * x / S, K * (z - ch) / S, K * (y - cy) / S   # (0.0 -: no "-0.0000" on the centre line)

        def box(b):                                      # ((x0, x1), (y0, y1), (z0, z1)) -> (centre, size) (script)
            (x0, x1), (y0, y1), (z0, z1) = b
            return rel((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (K * abs(x1 - x0) / S, K * (z1 - z0) / S,
                                                                      K * (y1 - y0) / S)
        com, ext = box(ph["body"])
        pbox = [box(b) for b in ph["boxes"]]
    else:
        mo = com = (0.0, OY, 0.0)
        pbox = [((0, lo / S + OY, 0), ((w_body - 0.03) / S, (belt - bc[:, 2].min()) / S, (ln - 0.06) / S)),
                ((0, cab[0] / S + OY, (cab[2] + cab[3]) / 2 / S), (cab[1] / S, (bc[:, 2].max() - belt) / S,
                                                                  (cab[2] - cab[3]) / S))]
    sx = ext[0] / 2 + aw / 2
    out = [
        "        model", "        {", f"            file = {NAME},", f"            scale = {S},", f"            offset = {f4(*mo)},", "        }",
        *[ln for p, _ in PAINTS for ln in ("        skin", "        {", f"            texture = Vehicles/{NAME}_{p},", "        }")],
        f"        textureMask = Vehicles/{NAME}_mask,", f"        textureLights = Vehicles/{NAME}_lights,",
        "        textureDamage1Overlay = Vehicles/Veh_Blood_Mask,", "        textureDamage2Overlay = Vehicles/Veh_Blood_Hvy,",
        "        textureDamage1Shell = Vehicles/Veh_Damage1,", "        textureDamage2Shell = Vehicles/Veh_Damage2,",
        "        textureRust = Vehicles/Veh_Rust,",
        f"        template = {'MinidoracatTeslaPassengerSeat1' if solo else 'PassengerSeat2' if two else 'PassengerSeat6' if SEAT.get('third') else 'PassengerSeat4'},",
        f"        extents = {f4(*ext)},", f"        physicsChassisShape = {f4(*ext)},",
        f"        centerOfMassOffset = {f4(*com)},",
        f"        shadowExtents = {f4(ext[0], ext[2])},", f"        shadowOffset = {f4(0, com[2]) if ph else '0.0 0.0'},",
        "        useChassisPhysicsCollision = false,",
    ]
    for (o, e) in pbox:
        out += ["        physics box", "        {", f"            offset = {f4(*o)},", f"            extents = {f4(*e)},", "        }"]
    names = {(-1, 1): "FrontLeft", (1, 1): "FrontRight", (-1, -1): "RearLeft", (1, -1): "RearRight"}
    # mirror each axle: the source tires sit up to 1 mm apart side to side, and with only the rear wheels braking
    # (PZVehicle::control) that asymmetry seeds a yaw that grows through every full stop, always the same way: Model 3
    # 0.3460/-0.3464 front, 0.3499/-0.3496 rear spun 9-29 deg from 122 km/h, mirrored 0-7 (feel-sp tesla-m3m-1028-brake-a, -m)
    wl = [(sxn, *np.mean([w[1:] for w in wl if (w[1] > 0) == (yc > 0)], 0)) for sxn, yc, zc, xo in wl]
    if ph:      # PHYS wheels: (name, prep x, prep y) of the tyre (r, w metres); each Rear* one a whole axle (WheelAxle)
        pr, pw = ph["tyre"]
        for nm, x, y in ph["wheels"]:
            o = np.subtract(rel(x, y, pr), mo) - (0, WHEEL_LIFT / S, 0)
            out += [f"        wheel {nm}", "        {", f"            front = {str(nm.startswith('Front')).lower()},",
                    f"            offset = {f4(*o)},", f"            radius = {(K * pr - 0.015) / S:.4f},",
                    f"            width = {K * pw:.4f},", "        }"]
    else:
        for sxn, yc, zc, xo in wl:
            nm = names[(sxn, 1 if yc > 0 else -1)]
            wr, ww = rear if rear and yc < 0 else (r, tire_w)
            out += [f"        wheel {nm}", "        {", f"            front = {'true' if yc > 0 else 'false'},",
                    f"            offset = {f4(-sxn * (xo - ww / 2 - WHEEL_INSET) / S, (zc - zmid - WHEEL_LIFT) / S, yc / S)},",
                    f"            radius = {(wr - 0.015) / S:.4f},", f"            width = {ww:.4f},", "        }"]
    # a part's models are its own: `part TireRear*` loads into the parts the template made, each its own model list
    # (VehicleScript.java:310-322, 967-972); installing / removing a tyre shows / hides that part's model
    # (VehiclePart.java:148-155, 175-182), drawn at its wheel (BaseVehicle.java:1752, 4503-4518)
    tags = (("TireFront*", ""), ("TireRear*", "Axle")) if ph else (("TireFront*", ""), ("TireRear*", "Rear")) if rear \
        else (("Tire*", ""),)
    for pat, tag in tags:
        out += [f"        part {pat}", "        {", "            model InflatedTirePlusWheel", "            {",
                f"                file = {NAME}_Wheel{tag},", "            }", "        }"]
    seat_y, ground = (SEAT["h"] - zmid) / S, -zmid / S
    fz = (front_y + bpil_y) / 2 - SEAT["back"][0]
    seats = (("FrontLeft", 1, fz, (front_y, bpil_y)), ("FrontRight", -1, fz, (front_y, bpil_y)))
    if not two:             # (a two-seater: the front row only, through the front doors)
        rz = (bpil_y + rear_y) / 2 - SEAT["back"][1]
        seats += (("RearLeft", 1, rz, (bpil_y, rear_y)), ("RearRight", -1, rz, (bpil_y, rear_y)))
    third = SEAT.get("third")   # 6 seats (Model X): 2nd row Middle* through the rear doors, 3rd row Rear* `back` behind
    if third:                   # the rear door's rear edge, getting in and out at the 2nd row's spot (its own way in)
        tz = rear_y - third["back"]
        span = (tz + aw * S / 2, tz - aw * S / 2)
        seats = seats[:2] + (("MiddleLeft", 1, rz, (bpil_y, rear_y)), ("MiddleRight", -1, rz, (bpil_y, rear_y)),
                             ("RearLeft", 1, tz, span), ("RearRight", -1, tz, span))
    places = seats      # every seat's place has its area: a solo car's empty one too (the right door and window's)
    if solo:
        seats = seats[:1]
    at = SEAT.get("at", {})
    for nm, side, z, door in seats:        # showPassenger: the 3-D cabin shows whoever sits there through the glass
        row3 = bool(third) and nm.startswith("Rear")
        # optional SEAT front_x: the front row's side x apart from the 2nd row's x (default x; cabin.py FRONT_X)
        x, oz, oa = (third["x"], rz, nm.replace("Rear", "Middle")) if row3 else (
            SEAT.get("front_x", SEAT["x"]) if nm.startswith("Front") else SEAT["x"], z, nm)
        # the 2nd row sits SEAT["rear"] lower, the 3rd `drop` lower than the front (the roof falls towards the back)
        sy = seat_y - (third["drop"] if row3 else SEAT.get("rear", 0) if nm[0] in "RM" else 0) / S
        sy -= seat_anim.seat_drop(CAR) / S   # at the depth reference: the car's own clips lift the body (seat_anim.py)
        own = [f"            door = Door{nm.replace('Middle', 'Rear')},"] if third and nm.startswith("Middle") else []
        # SEAT at (Semi): {seat: (mesh x, - left; mesh y shift[, ...])}, a seat off the side-by-side row (cabin.py)
        ix, iz = (0.0 - at[nm][0] / S, (z + at[nm][1]) / S) if nm in at else (side * x / S, z / S)
        out += [f"        passenger {nm}", "        {", *own, "            showPassenger = true,", "            position inside", "            {",
                f"                offset = {f4(ix, sy, iz)},", "                rotate = 0.0 0.0 0.0,", "            }",
                "            position outside", "            {",
                f"                offset = {f4(side * (w_body / 2 + SEAT['out']) / S, ground, oz / S)},", "                rotate = 0.0 0.0 0.0,",
                f"                area = Seat{oa},", "            }", "        }"]
    # a hitch rack (ROOF_RACK style hitch, Model X) stands where the trunk is reached from: TruckBed keeps its centre but
    # spans the ground beside and behind the tray (its `area`, mesh units), and TeslaHitch, the rack's own, is the same
    hitch = next((g for g in CAR.get("ROOF_RACK", {}).values() if g["style"] == "hitch"), None)
    rear_ = (0, -(ext[2] / 2 + ah / 2), *((v / S for v in hitch["area"]) if hitch else (ext[0], ah)))
    areas = [("Engine", 0, ext[2] / 2 + ah / 2, ext[0], ah), ("TruckBed", *rear_), ("GasTank", sx, port[2], aw, ah)]
    # a seat off its door (SEAT at) behind the door's rear edge (Semi's folding seat): its area's rear edge one stand
    # spacing behind the seat. A zombie hits a seat's window only standing in that seat's area, else its own area's door /
    # bodywork part, else nothing (AttackVehicleState.java:123-178), and reaches the passenger only there
    # (isPassengerExposed :203-237); its stands are 0.155 out of the sides every 0.6 along them (SurroundVehicle.java:
    # 47-93; world = mesh units). So every stand within 0.6 of the seat is in the area, whatever the stands' phase.
    # The area's centre is also where that seat gets in and out (position outside area, BaseVehicle.java:2111-2130,
    # 6643-6656)
    for nm, side, z, door in places:
        back = min(door[1], z + at[nm][1] - SURROUND_STEP) if nm in at else door[1]
        areas.append(("Seat" + nm, side * sx, ((door[0] + back) / 2) / S, aw, (door[0] - back) / S))
    for nm, yc_, ln_ in extra_areas:           # across the body and both standing strips (a pickup's bed sides)
        areas.append((nm, 0, yc_ / S, ext[0] + 2 * aw, ln_ / S))
    if ph:      # areas from the centre of mass: Engine / TruckBed off the chassis box, the rest off the mesh centre
        areas = [(a[0], a[1], a[2] + (com[2] if i < 2 else mo[2]), *a[3:]) for i, a in enumerate(areas)]
        areas += [("Tire" + nm, sx if "Left" in nm else -sx, rel(x, y, 0)[2], aw, ah) for nm, x, y in ph["wheels"]]
    else:
        areas[3 + len(places):3 + len(places)] = [("Tire" + names[(sxn, 1 if yc > 0 else -1)], -sxn * sx, yc / S, aw, ah)
                                                for sxn, yc, zc, xo in wl]
    if hitch:
        areas.append(("TeslaHitch", *rear_))
    for nm, ax, az, w, h in areas:
        out += [f"        area {nm}", "        {", f"            xywh = {f4(ax, az, w, h)},", "        }"]
    if ph:      # PHYS attach: (name, prep point, canAttach) instead of the vanilla trailer / trailerfront hitches
        for nm, p, can in ph["attach"]:
            out += [f"        attachment {nm}", "        {", f"            offset = {f4(*np.subtract(rel(*p), mo))},",
                    "            rotate = 0.0 0.0 0.0,", f"            canAttach = {can},", "        }"]
    else:
        tow = (bc[:, 2].min() + 0.08) / S
        out += ["        attachment trailer", "        {", f"            offset = {f4(0, tow, -(ln / 2 + 0.03) / S)},",
                "            rotate = 0.0 0.0 0.0,", "            zoffset = -1.0,", "        }",
                "        attachment trailerfront", "        {", f"            offset = {f4(0, tow, (ln / 2 + 0.03) / S)},",
                "            rotate = 0.0 0.0 0.0,", "            zoffset = 1.0,", "        }"]
    out += [f"        /* charge port: side end of the left tail light ({CAR['PORT_NOTE']}) */" if not CAR.get("PORT")
            else f"        /* charge port: {CAR['PORT_NOTE']} */",
            "        attachment chargeport", "        {", f"            offset = {f4(*port)},", "            rotate = 0.0 0.0 0.0,", "        }"]
    out += list(extra)
    # animated doors (convert.py pieces): the clip runs open -> closed, so Open plays it reversed and Opened holds its start
    # (not animated; vanilla vehicle_car_sports_ez.txt layout); ISOpenVehicleDoor / ISCloseVehicleDoor play Open /
    # Close, a new model instance of an open door holds Opened (BaseVehicle.java:3926-3930). No Closed: a shut door
    # then has no track, and AnimationPlayer skips the skeleton when it has none (AnimationPlayer.java:512-529), where a
    # Closed pose track (animate = false, never finishes) made every loaded car compute 6 skeletons every frame
    # (models.md 9). The pose of a shut door is the mesh's own (bind pose = shut) or Close's last frame.
    # One model per door, its window in the door mesh: each door's AnimationPlayer advances once a frame (postupdate,
    # BaseVehicle.java:3932-3938), playing Open / Close at DOOR_RATE or CAR["DOOR_RATE"] (default 2.5)
    for part in DOORS:
        clip = part + "_closing"
        rate = float(CAR.get("DOOR_RATE", {}).get(part, DOOR_RATE))
        out += [f"        part {part}", "        {", "            model Default", "            {",
                f"                file = {NAME}_{part},", "            }"]
        for anim, rev, live in (("Close", False, True), ("Open", True, True), ("Opened", False, False)):
            out += [f"            anim {anim}", "            {", f"                anim = {clip},"]
            out += ["                reverse = true,"] * rev
            out += [f"                rate = {rate},"] if live else ["                animate = false,"]
            out += ["            }"]
        out += ["        }"]
    # every window in one static model drawn after the doors (template part CabinGlass, Liftgate.lua)
    out += ["        part CabinGlass", "        {", "            model Glass", "            {",
            f"                file = {NAME}_Glass,", "            }", "        }"]
    # the cabin's detail, shown only under Viewpoint (template part CabinDetail, ViewpointCabin.lua, cabin.detail_mesh)
    out += ["        part CabinDetail", "        {", "            model Detail", "            {",
            f"                file = {NAME}_Detail,", "            }", "        }"]
    # the outer armour kit (template part TeslaArmor, Upgrades.lua T.Armor.sync; skf/armor.py builds it)
    if CAR.get("ARMOR"):
        out += ["        part TeslaArmor", "        {", "            model Armor", "            {",
                f"                file = {NAME}_Armor,", "            }", "        }"]
    # the car's racks (part TeslaRoofRack in its script, a tow hitch's TeslaHitchRack; one model per item;
    # skf/roofrack.py builds them)
    if CAR.get("ROOF_RACK"):
        out += [f"        part {'TeslaHitchRack' if hitch else 'TeslaRoofRack'}", "        {"]
        for mid in CAR["ROOF_RACK"]:
            out += [f"            model {mid}", "            {", f"                file = {NAME}_{mid},", "            }"]
        out += ["        }"]
    block = "\n".join(out) + "\n"
    open(os.path.join(TMP, "geometry_block.txt"), "w", newline="\n").write(block)
    # splice into the vehicle script: everything after the geometry marker up to the vehicle's closing brace is ours
    # (a car split into its body template and its paints: the skins go to the car, script_splice.py).
    # The hand-written head above the marker inherits the template with these doors and seats (MinidoracatTesla_
    # template.txt: Core the front doors and seats, CoreNoFrunk the same without the frunk (Cybercab), Cab without the
    # frunk, trunk and glove box (Semi), Solo / SoloNoFrunk the driver's seat only (Roadster Rocket), Base the rear
    # ones too) and says as many seats
    path = os.path.join(MEDIA, "scripts", "vehicles", NAME + ".txt")
    text = open(path, encoding="utf-8").read()
    head = text.index("\n", text.index(SCRIPT_MARK)) + 1
    tpls = ("Solo", "SoloNoFrunk") if solo else ("Core", "CoreNoFrunk", "Cab") if two else ("Base",)
    seats_line = f"\n        seats = {len(seats)},"
    if not (any(f"template! = MinidoracatTesla{t}," in text[:head] for t in tpls) and seats_line in text[:head]):
        raise SystemExit(f"{NAME}.txt: the head above {SCRIPT_MARK!r} must have template! = MinidoracatTesla"
                         f"{' or '.join(tpls)} and {seats_line.strip()!r} (SEAT front_only {bool(two)}, solo {bool(solo)})")
    script = splice(text, block, SCRIPT_MARK, NAME)
    # a whole `template = X` (not X/part/Y) clears the physics boxes and turns useChassisPhysicsCollision back on
    # (VehicleScript.java:1226-1241, 1298-1305): every one must come before both, or the car keeps its chassis box only
    lines = [ln.strip() for ln in script.split("\n")]
    whole = [i for i, ln in enumerate(lines) if ln.startswith("template = ") and "/" not in ln]
    phys = [i for i, ln in enumerate(lines) if ln.startswith(("useChassisPhysicsCollision", "physics box"))]
    if whole and phys and whole[-1] > phys[0]:
        raise SystemExit(f"{NAME}.txt: {lines[whole[-1]]!r} (line {whole[-1] + 1}) after {lines[phys[0]]!r} "
                         f"(line {phys[0] + 1}): it would clear the physics boxes")
    open(path, "w", encoding="utf-8", newline="\n").write(script)
    return {"zmid_ground": zmid, "body_width": w_body, "body_height": hgt, "length": ln,
            "port_mesh": [hit.x, port_yz[0], port_yz[1]], "wheelbase": wl[0][1] - wl[2][1], "wheel_radius": r,
            **({"wheel_radius_rear": rear[0]} if rear else {})}


def official_ramp(code, n=32):
    """sRGB paint colour per V quantile (n bins) of the official design-studio SIDE render of `code` (stage official):
    body side below the belt inside the car's bbox (RAMP: rows t, columns u), the wheel arches (circles round the
    wheel centres u at row wt, radius wr of the width) cut out, nose left."""
    a = img_np(bpy.data.images.load(os.path.join(OFFICIAL, f"{code}_SIDE.png")))[::-1].astype(np.float64)  # rows top-down
    m = a[..., 3] > 0.9
    ys, xs = np.nonzero(m)
    x0, y0, w, h = xs.min(), ys.min(), np.ptp(xs), np.ptp(ys)
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
    u, t = (xx - x0) / w, (yy - y0) / h
    keep = m & (t > RAMP["t"][0]) & (t < RAMP["t"][1]) & (u > RAMP["u"][0]) & (u < RAMP["u"][1])
    for cu in RAMP["wheels"]:                                            # wheels + arches
        keep &= ((u - cu) * w) ** 2 + ((t - RAMP["wt"]) * h) ** 2 > (RAMP["wr"] * w) ** 2
    px = a[..., :3][keep & ~np.any([(u > u0) & (u < u1) & (t > t0) & (t < t1) for u0, u1, t0, t1 in RAMP["cut"]], 0)] \
        if RAMP.get("cut") else a[..., :3][keep]   # cut: (u0, u1, t0, t1) boxes left out (windows)
    px = px[np.argsort(px.max(1), kind="stable")]
    e = np.linspace(0, len(px), n + 1).astype(int)
    return np.array([px[e[i]:e[i + 1]].mean(0) for i in range(n)])


def film_ramp(name, n=32, mix=None):
    """official_ramp for a wrap film: sRGB paint colour per V quantile of the film's shop image (OFFICIAL/films/<name>,
    a front 3/4 view on transparency), its lit door panels (CAR FILM_BOX: columns u, rows t of the car's bbox).
    mix ((box, share), ...): each box gives round(share x n) bins of its own quantiles, sorted together (a film whose
    door panels are all dark and whose colour shows only on the lit up-facing surfaces: the top bins from those)."""
    a = img_np(bpy.data.images.load(os.path.join(OFFICIAL, "films", name)))[::-1].astype(np.float64)  # rows top-down
    m = (a[..., 3] > 0.8) & (a[..., :3].min(-1) < 0.92)
    ys, xs = np.nonzero(m)
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
    u, t = (xx - xs.min()) / np.ptp(xs), (yy - ys.min()) / np.ptp(ys)
    out = []
    for b, share in mix or ((CAR["FILM_BOX"], 1.0),):
        k = round(share * n)
        px = a[..., :3][m & (u > b["u"][0]) & (u < b["u"][1]) & (t > b["t"][0]) & (t < b["t"][1])]
        px = px[np.argsort(px.max(1), kind="stable")]
        e = np.linspace(0, len(px), k + 1).astype(int)
        out += [px[e[i]:e[i + 1]].mean(0) for i in range(k)]
    out = np.array(out)
    return out if mix is None else out[np.argsort(out.max(1), kind="stable")]


def stage_official():
    """Download the design-studio renders (SIDE for official_ramp, FRONT34 / REAR34 for comparison sheets)."""
    import urllib.request
    os.makedirs(OFFICIAL, exist_ok=True)
    for _, code in PAINTS:
        opts = OFFICIAL_OPTS.format(code)
        for view in ("SIDE", "FRONT34", "REAR34"):
            req = urllib.request.Request(COMPOSITOR.format(opts, view, COMPOSITOR_MODEL), headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(req, timeout=60) as r, open(os.path.join(OFFICIAL, f"{code}_{view}.png"), "wb") as f:
                f.write(r.read())
