"""Seated passengers against the car, every seat of every car (offline): heads, hair and hats against the shell; the
body against its own seat; the feet against the cabin floor; the legs against the rest of the cabin; what the game's
depth (the passenger referenced apart from the car, module comment at SAG) hides of the body from the 8 headings.

    B="C:/Program Files/Blender Foundation/Blender 5.2/blender.exe"
    "$B" -b --factory-startup --python scripts/blender/skf/seat_head.py -- [car ...] [--json out.json] [--sweep]
        [--vanilla-pose] [--tall-lua MOD/.../shared/MinidoracatTesla/TallHats.lua] [--holes]
    cars: ModelY Model3 ModelS ModelX Cybertruck ModelYL Roadster Cybercab Semi Roadster2 (default: all); vanilla CarNormal
    ModernCar SportsCar always (baseline).
    --sweep: for a red seat, how many mm lower it has to go for the head set (and the legs there).
    --vanilla-pose: every Tesla seat in vanilla Bob_IdleDriving instead of the car's clips (what a passenger shows
        without SeatPose.lua's variables: at the lowered seat point, the body DROP lower than the MOD pose).
    --tall-lua: write the per-seat set of vanilla hats (base:hat / base:fullhat, what the hider hides) that leave the
        shell by more than TALL_MM (either body), read by server/MinidoracatTesla/HatHide.lua (the hat is hidden while
        its wearer sits there). It writes the whole table: refused with a car list, --vanilla-pose or SHIFT. Its header
        hashes each car's inputs (scripts/tall_hats.py); verify_local fails once any of them changes without a rerun.
    --holes: for every seat (including the vanilla baselines), cast rays from every body vertex not occluded by the
        body itself toward the camera across two elevations (26.57 and 30 deg) x every 15 deg azimuth (0..345). Any
        vertex whose ray reaches the camera without hitting a front-facing shell, door, cabin or glass face is a leak
        (seen through culled back-faces, or outside the car; seen through glass is not a leak). Reports leaked / total
        vertices, worst camera direction, body-part breakdown, and spatially clustered "last crossed back-face"
        positions and normals; written into --json under each seat's "holes" key. Doors and lids closed only.
    SHIFT="Model3/Rear:dy:dz ..." (env): what-if, those passengers moved (grid) before a rebuild; DIAG: see the code.
    FBX_DIR="path/to/fbx" (env): optional override for Tesla vehicle FBX directory (default MOD/.../models_X/vehicles).
Exit 1 when a Tesla seat shows the head, a cap or helmet in COMMON, or a hairstyle that clears vanilla ModernCar's
driver (ModernCar does not fit mohawks, liberty spikes or the tall hats in TALL either; those may clip), or when sit /
back / feet / knees leave FIT, or the game would hide more of the torso and upper arms than OCC (depth()), or a front
seat point is off the depth reference (seat_anim.py SEAT_REF_H; README: the knowledge base's seating.md "坐姿與車頂").

How a passenger is drawn (pz/ = decompiled 42.21.0): the seat's clip (vanilla Bob_IdleDriving, player-vehicle idle;
Tesla seats the idle clip that seat plays, scripts/seat_anim.py idle_clips: the car's own copies of the MOD's poses,
CLIPS / LIFTS, the passengers' from Bob_IdlePassenger, the pelvis DROP over the model origin; the aim clips differ in
the arm bones only, so head, hats, sit, back, feet and knees measure the same) puts the body around the model origin;
it is placed at the seat's `position inside` offset (x vehicle scale,
VehicleScript.java:498, plus the model offset, BaseVehicle.java:1908-1911), turned 180 deg and scaled 1.5 (Model.java:
214-226). Static hats ride the Bip01_Head model transform x their
.X frame matrix (AnimatedModel.java:1446-1489). The car is the body + doors FBX (doors at rest = closed) minus cabin
faces (UV1 u < -1.25: seats, dash, door cards); vanilla cars: the whole mesh (vanilla never draws passengers:
showPassenger is false unless a script sets it, so they are a geometry baseline only).
For every vertex P of a set: clearance = (where the ray from Bip01_Spine1 through P leaves the shell) - |P - spine|;
negative = P is outside the shell = drawn over the roof / pillar / glass. Printed in mm (k 0.826 grid per metre).
legs: calf and foot vertices the same way. sit / back / feet / knees: fit() (the cabin's closed parts by UV1 cell).
"""
import bpy, glob, json, math, os, re, sys
from collections import Counter
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "common"))
import vanilla  # noqa: E402
from xanim import NUM, pose, read_anim, read_x, skin  # noqa: E402
sys.path.insert(0, os.path.join(HERE, "..", ".."))
import seat_anim  # noqa: E402  (the MOD's seated poses: CLIPS, the cars' lifted copies LIFTS, scripts/seat_anim.py)
import tall_hats  # noqa: E402  (TallHats.lua's input hashes and the car list, scripts/tall_hats.py)

PZ = vanilla.PZ
M = os.path.normpath(os.path.join(HERE, "..", "..", "..", "MOD", "MinidoracatTeslaFor42", "Contents", "mods",
                                  "MinidoracatTeslaFor42", "42", "media"))
K, CHAR_SCALE = 0.826, 1.5
TESLA = tall_hats.TESLA
VANILLA = {"ModernCar": "vehicle_car_modern", "CarNormal": "vehicle_car_normal", "SportsCar": "vehicle_car_sports"}
VANILLA_ANIM = f"{PZ}/anims_X/Bob/Bob_IdleDriving.x"
FRONT, REAR = "MinidoracatTesla_IdleDrivingRecline", "MinidoracatTesla_IdleDrivingRear"
UPPER = ("Bip01_Head", "Bip01_Neck", "Bip01_HeadNub")          # body vertices whose main bone is one of these
HEAD_LOCS = {"hat", "fullhat", "fullsuithead", "jackethat", "jackethat_bulky", "sweaterhat", "maskfull", "mask"}
HIDE_LOCS = ("hat", "fullhat")   # --tall-lua: what the hider hides (HatHide.lua HATS)
CI_LOC = {}                      # ClothingItem -> its item's BodyLocation (character())
CAP = "Hat_BaseballCap"
COMMON = (CAP, "Hat_HardHat", "Hat_Fireman", "Hat_CrashHelmet", "Hat_CrashHelmetFULL", "Hat_Army", "Hat_RiotHelmet",
          "Hat_FootballHelmet")   # caps and helmets that have to fit (2026-11-01 Main / user: tall hats may clip)
TALL = ("Hat_Stovepipe", "Hat_Spiffo", "Hat_DeerHeadress", "Hat_TinFoilHat", "Hat_BunnyEarsBlack", "Hat_Wizard")
TALL_MM = -10   # --tall-lua: deeper out of the shell than this (mm) = hidden in that seat (~1 px at the user's zoom)
# sit / back / feet limits, mm (min over both bodies >= lo, max <= hi; negative = into the seat / under the floor).
# 25 mm is about 3 px at the closest zoom (the user's screenshot user-1104-seat-body.png: about 135 px a grid); the
# backs that showed sunk into the seat there measured -78..-20 (Model S driver, 2026-11-01). A gap shows as daylight: sit and back
# allow less of it than of sinking (clothes sit 5-15 mm off the body and fill some).
# grip: the driver's hands (each hand's centre) off the steering wheel's nearest part (cabin.py steering): the old 421
# mm torus left them 79 / 48 / 47 mm off on the Cybertruck / Model S / X, the real wheels (2026-12-06) at most 35
FIT = {"sit": (-25, 10), "back": (-25, 20), "feet": (-25, 25), "knees": (-25, float("inf")),
       "grip": (-float("inf"), 45)}
CELLS = ("floor", "liner", "seat", "base", "dash", "trim", "console", "wheel", "screen_back", "screen", "bed_floor",
         "bed_rib", "bed_wall_lo", "bed_wall_mid", "bed_wall_hi", "bed_rim", "silver")      # pzveh.py CABIN_CELLS
CABIN_UV1_U = -2.5                                                                # pzveh.py CABIN_UV1_U
# closed cabin parts (cabin.py part() / the steering wheel's rim and grips); not silver or bed_rim: the Rocket's seats
# and tank are drawn in those (roadster2.py CABIN_CELL_MAP), and its seat in silver would count as the legs' own seat
PARTS = ("seat", "base", "dash", "console", "wheel")


def cell_map(car):
    """The car's CABIN_CELL_MAP (scripts/blender/skf/cars/*.py, cabin.py: a part's name -> the palette cell it is drawn
    in; Cybercab's seats and dash): the palette index each of PARTS and floor is drawn in."""
    import importlib.util
    for path in glob.glob(os.path.join(HERE, "cars", "*.py")):
        text = open(path, encoding="utf-8").read()
        if f'NAME="MinidoracatTesla_{car}"' not in text:
            continue
        if "CABIN_CELL_MAP" not in text:
            return {c: CELLS.index(c) for c in PARTS + ("floor",)}
        spec = importlib.util.spec_from_file_location("car_" + os.path.basename(path)[:-3], path)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        m = mod.CAR.get("CABIN_CELL_MAP", {})
        return {c: CELLS.index(m.get(c, c)) for c in PARTS + ("floor",)}
    raise SystemExit(f"seat_head: no cars/*.py with NAME MinidoracatTesla_{car}")


# what the car may wrongly hide (depth()): torso and upper arms (gated); the head separately (reported)
TORSO = ("Bip01_Spine", "Bip01_Spine1", "Bip01_L_Clavicle", "Bip01_R_Clavicle", "Bip01_BackPack", "Bip01_L_UpperArm",
         "Bip01_R_UpperArm")
HEAD = ("Bip01_Head", "Bip01_Neck")
# the game camera (orthographic, 30 deg down, from the car's south-east looking north-west) by the car's heading: the
# forward vector on the map (x east, y south), convert.py stage_view's table. S = front-left 3/4 (driver side near),
# SE = straight front, E = front-right 3/4, SW / NE = left / right side, W / NW / N = from behind
HEADINGS = {"N": (0, -1), "NE": (1, -1), "E": (1, 0), "SE": (1, 1), "S": (0, 1), "SW": (-1, 1), "W": (-1, 0),
            "NW": (-1, -1)}
# The game's depth for a seated passenger (seating.md "乘客的深度", pz/ 42.21.0): a character's depth reference is the
# square depth at its own x, y, z (ModelSlotRenderData.java:126-128, 224-233), which for a passenger is its seat's x, y
# on the car's floor level (BaseVehicle.java:3488-3494 sets it to getPassengerWorldPos, :1922-1927 puts z on
# fastfloor(getZ())), against its origin, the seat point (:829-835, after Model.java:214-226 CharacterModelCameraBegin);
# the car's is the square depth at its physics origin height (ModelSlotRenderData.java:236-247) against its origin
# drawn centerOfMassMagic 0.7 lower (Model.java:503-505). Same depth scale both ways (IsoDepthHelper 0.0028867 a level
# = 2.44949 units, 0.0014434 a square; Core.scale / 10 per unit: 0.0023570 of depth a grid unit along the view). So a
# passenger draws as if its seat point sat on the ground: H * d_z farther than the car around it (d_z = sin 30 deg),
# H = seat point height over the physics wheels' bottom + SAG (the 0.7 cancels), less CHAR_BIAS (:835 draws characters
# 1e-4 nearer). Measured: a constant 0.3 grid back on the front row's faces showed the Cybertruck's (H 0.65) driver
# whole from the front (E2E tesla-seatwrap-1102-diagG). The seat points now sit at that reference (seat_anim.py
# SEAT_REF_H ~ 2 CHAR_BIAS over it: E = 0 in front, the rear rows -0.01) and the clips lift the body
SAG = 0.063                        # the physics wheels' sag at rest: E2E seat-head-sp physZ, five cars within 6 mm
CHAR_BIAS = 1e-4 / 0.0023570226    # grid
SEAT_POINT_MM = 10                 # a front seat point this far off SEAT_REF_H fails (the script not rebuilt)
# the gate: share of the torso and upper arms that the game hides while geometry shows them (max over both bodies),
# every heading <= 10 % (3e976d9, the seat point at the hips: front / front 3/4 64-96 % on every front seat, rear seats
# up to 91 %; at the reference: 0 %)
OCC = dict.fromkeys(HEADINGS, 0.10)


_MODELS = {}


def model_path(rel):
    if not _MODELS:
        for p in glob.glob(f"{PZ}/models_X/**/*.[xX]", recursive=True):
            _MODELS[os.path.relpath(p, f"{PZ}/models_X")[:-2].replace("\\", "/").lower()] = p
    rel = re.sub(r"^media/models_x/|\.x$", "", rel.replace("\\", "/").lower())
    return _MODELS.get(rel)


# ---- character sets in .X model space (posed): {name: vertices}
def character(clip):
    """clip: a seat_anim.CLIPS or LIFTS name, None = vanilla Bob_IdleDriving"""
    anim = read_anim(seat_anim.source(clip) if clip else VANILLA_ANIM)
    G = pose(anim)
    if clip:
        G = seat_anim.posed(anim[0], G, clip)
    sets, bodies = {}, {}
    for b in ("MaleBody", "FemaleBody"):
        path = f"{PZ}/models_X/Skinned/{b}.x"
        V, sw, _ = read_x(path)
        P = skin(V, sw, G)
        wmax, main = np.zeros(len(V)), np.full(len(V), "", object)
        for bone, (idx, w, _) in sw.items():
            up = w > wmax[idx]
            wmax[idx[up]], main[idx[up]] = w[up], bone
        sets[f"body:{b}"] = P[np.isin(main, UPPER)]
        sets[f"legs:{b}"] = P[np.array([m.startswith(("Bip01_L_Calf", "Bip01_R_Calf", "Bip01_L_Foot", "Bip01_R_Foot",
                                                       "Bip01_L_Toe", "Bip01_R_Toe")) for m in main])]
        sets[f"butt:{b}"] = P[np.isin(main, ("Bip01_Pelvis", "Bip01_L_Thigh", "Bip01_R_Thigh"))]
        sets[f"back:{b}"] = P[np.isin(main, ("Bip01_Spine", "Bip01_Spine1", "Bip01_L_Clavicle", "Bip01_R_Clavicle",
                                             "Bip01_BackPack", "Bip01_DressBack", "Bip01_DressBack02"))]
        sets[f"feet:{b}"] = P[np.isin(main, ("Bip01_L_Foot", "Bip01_R_Foot"))]
        for s in "LR":                                  # fit grip
            sets[f"hand{s}:{b}"] = P[np.array([m.startswith((f"Bip01_{s}_Hand", f"Bip01_{s}_Finger")) for m in main])]
        # whole posed body with its faces: depth() and --holes
        bodies[b] = dict(P=P, F=x_faces(path, len(V)), torso=np.isin(main, TORSO), head=np.isin(main, HEAD), main=main)
    neck = G["Bip01_Neck"][3, 1]                     # hair and hats: what is above the neck (suits and long hair hang lower)
    for p in sorted(glob.glob(f"{PZ}/models_X/Skinned/Hair/*.x")):
        V, sw, _ = read_x(p)
        P = skin(V, sw, G)
        sets[f"hair:{os.path.basename(p)[:-2]}"] = P[P[:, 1] > neck]
    # head clothing: item scripts with a head BodyLocation -> ClothingItem XML -> male / female model
    items = {}
    for p in glob.glob(f"{PZ}/scripts/**/*.txt", recursive=True):
        t = open(p, encoding="utf-8", errors="ignore").read()
        for m in re.finditer(r"\n\s*item (\w+)\s*\{(.*?)\n\s*\}", t, re.S):
            loc = re.search(r"BodyLocation\s*=\s*(?:\w+:)?(\w+)", m[2])
            ci = re.search(r"ClothingItem\s*=\s*(\w+)", m[2])
            if loc and ci and loc[1].lower() in HEAD_LOCS:
                items.setdefault(ci[1], m[1])
                CI_LOC.setdefault(ci[1], loc[1].lower())
    hats, missing = {}, []
    for ci in sorted(items):
        x = f"{PZ}/clothing/clothingItems/{ci}.xml"
        if not os.path.exists(x):
            missing.append(ci)
            continue
        t = open(x, encoding="utf-8-sig", errors="ignore").read()
        static = "<m_Static>true" in t
        bone = (re.search(r"<m_AttachBone>(\w+)", t) or [None, "Bip01_Head"])[1]
        for sex in ("Male", "Female"):
            rel = (re.search(rf"<m_{sex}Model>([^<]+)", t) or [None, ""])[1].strip()
            path = rel and model_path(rel)
            if not path:
                missing.append(f"{ci}:{sex}:{rel}") if rel else None
                continue
            V, sw, F = read_x(path)
            P = skin(V, sw, G) if sw and not static else (np.c_[V, np.ones(len(V))] @ F @ G[bone])[:, :3]
            hats[f"hat:{ci}:{sex[0]}"] = P[P[:, 1] > neck]
    return G, sets, hats, items, missing, bodies


def x_faces(path, n):
    """triangles of a .X file's first mesh (n vertices; read_x reads the same block up to its first child)"""
    t = open(path, encoding="latin-1").read()
    s = re.search(r"\n\s*Mesh \w* ?\{", t).end()
    a = np.array(NUM.findall(t[s:t.index("{", s)].rsplit("\n", 1)[0]), float).astype(int)
    i, out = 2 + 3 * n, []
    for _ in range(a[1 + 3 * n]):
        k, f = a[i], a[i + 1:i + 1 + a[i]]
        out += [(f[0], f[j], f[j + 1]) for j in range(1, k - 1)]
        i += 1 + k
    return np.array(out)


# ---- cars: shell BVH and seats in mesh coordinates (grid units: +Y front, +Z up, -X left)
def script_seats(path):
    t = open(path, encoding="utf-8", errors="ignore").read()
    seats = []
    for m in re.finditer(r"passenger (\w+)\s*\{.*?position inside\s*\{\s*offset\s*=\s*([-\d. ]+),", t, re.S):
        sx, sy, sz = map(float, m[2].split())
        seats.append((m[1], np.array([sx, sy, sz])))
    scale = float(re.search(r"model\s*\{[^}]*?scale\s*=\s*([\d.]+)", t, re.S)[1])
    return seats, scale


def shell_tesla(car):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    name = f"MinidoracatTesla_{car}"
    vdir = os.environ.get("FBX_DIR") or f"{M}/models_X/vehicles"
    for f in (name, name + "_Doors", name + "_Glass"):
        bpy.ops.import_scene.fbx(filepath=f"{vdir}/{f}.fbx")
    for o in bpy.data.objects:
        if o.type == "ARMATURE":
            o.data.pose_position = "REST"
    dg, at = bpy.context.evaluated_depsgraph_get(), cell_map(car)
    tris, cab, seat, floor, draw, cells, occ, occ_kind = [], [], [], [], [], [], [], []
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        me = o.evaluated_get(dg).to_mesh()
        me.calc_loop_triangles()
        co = np.array([o.matrix_world @ v.co for v in me.vertices])
        if o.parent and o.parent.type == "ARMATURE":   # door pieces sit in the bone frame (Y up) at rest (texel_audit.py)
            co = np.c_[co[:, 0], -co[:, 2], co[:, 1]]
        lt = np.array([t.loops[:] for t in me.loop_triangles])
        lv = np.array([lp.vertex_index for lp in me.loops])
        u = np.empty(len(me.loops) * 2)
        me.uv_layers[1].data.foreach_get("uv", u)
        uv1 = u.reshape(-1, 2)[lt][:, 0]
        u = uv1[:, 0]
        keep = u >= -1.25                                       # cabin faces (seats, dash, door cards) are not the shell
        cell = np.where(keep, -1, np.round(CABIN_UV1_U - u).astype(int))   # cabin.py: UV1 u = CABIN_UV1_U - cell
        # what the game draws opaque (glass blends, UV1 u >= 1.5): each face's cabin cell (-1: not cabin)
        opaque = u < 1.5
        all_t = co[lv[lt]]
        occ.append(all_t)
        occ_kind.append(np.where(u >= 1.5, "glass", np.where(keep, "shell", "cabin")))
        draw.append(all_t[opaque])
        cells.append(cell[opaque])
        tris.append(all_t[keep])
        cab.append(all_t[~keep])
        for c in PARTS:                                       # closed parts the legs may run into (by the palette cell
            idx = lv[lt[~keep & (cell == at[c])]]             # the car draws each in: cell_map)
            if len(idx):
                seat.extend((c, p) for p in components(co, idx))
        floor.append(co[lv[lt[~keep & (cell == at["floor"])]]])
    return (np.concatenate(tris), np.concatenate(cab), *script_seats(f"{M}/scripts/vehicles/{name}.txt"),
            dict(parts=seat, floor=np.concatenate(floor), draw=np.concatenate(draw), cell=np.concatenate(cells),
                 occ=np.concatenate(occ), occ_kind=np.concatenate(occ_kind)))


def components(co, idx):
    """closed cabin parts (cabin.py part(): one rounded box each on its own vertices; the wheel's torus) -> [triangles
    (n,3,3)]; open pieces (door cards, flat-shaded strips on split vertices) are left out: no inside to measure"""
    root = {}

    def find(a):
        while root.setdefault(a, a) != a:
            root[a] = root[root[a]]
            a = root[a]
        return a
    for a, b, c in idx:
        root[find(b)] = find(a)
        root[find(c)] = find(a)
    lab = np.array([find(t[0]) for t in idx])
    out = []
    for k in np.unique(lab):
        f = idx[lab == k]
        e = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1)
        if len(f) >= 12 and (np.unique(e, axis=0, return_counts=True)[1] == 2).all():   # every edge on two faces
            out.append(co[f])
    return out


def shell_vanilla(car):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob = vanilla.load(f"Vehicles_{car}", uv=False)
    me = ob.data
    me.calc_loop_triangles()
    co = np.array([v.co for v in me.vertices])
    tris = co[np.array([t.vertices[:] for t in me.loop_triangles])]
    return tris, tris, *script_seats(f"{PZ}/scripts/generated/vehicles/{VANILLA[car]}.txt"), None


def bvh(tris):
    return BVHTree.FromPolygons([Vector(v) for v in tris.reshape(-1, 3)], [(3 * i, 3 * i + 1, 3 * i + 2) for i in range(len(tris))])


def place(P, seat, scale, drop=0.0):
    """.X model-space vertices -> car mesh coordinates (see the docstring); drop: mm lower than the script seat"""
    sx, sy, sz = seat * scale
    sy -= drop / 1000 * K
    return np.c_[-sx - CHAR_SCALE * P[:, 0], sz - CHAR_SCALE * P[:, 2], sy + CHAR_SCALE * P[:, 1]]


def exit_hit(tree, a, d, far):
    """first face the ray leaves the shell through (normal along the ray): skips the inner side of a double shell
    (vanilla headliners, our reversed liner copies and two-sided glass) and vanilla's seats; (point, normal, dist)"""
    o, gone = a, 0.0
    for _ in range(64):
        p, n, _, t = tree.ray_cast(o, d, far - gone)
        if p is None:
            return None
        if n.dot(d) > 0:
            return p, n, gone + t
        gone += t + 1e-4
        o = p + d * 1e-4
    return None


def clearance(tree, A, P, diag=None):
    """min over P of (shell exit distance along spine->P) - |P - spine|, in mm; +inf when no ray meets the shell"""
    best, worst = np.inf, None
    a = Vector(A)
    for p in P:
        d = Vector(p) - a
        L = d.length
        hit = exit_hit(tree, a, d.normalized(), L + 0.5)
        if hit and hit[2] - L < best:
            best, worst = hit[2] - L, (p, hit[0], hit[1])
    if diag and worst:
        print("DIAG", diag, "spine", np.round(A, 3), "vertex", np.round(worst[0], 3), "hit", np.round(worst[1], 3),
              "normal", np.round(worst[2], 2))
    return best / K * 1000


def signed(tree, P):
    """mm, min over P of the distance to a closed part's surface, negative inside it (by the depth). Inside = the first
    face straight up is seen from behind (the nearest face's normal alone flips at the rounded boxes' edges)"""
    best, up = np.inf, Vector((0, 0, 1))
    for p in P:
        p = Vector(p)
        d = tree.find_nearest(p)[3]
        h = tree.ray_cast(p, up)
        best = min(best, -d if h[0] is not None and h[1].dot(up) > 0 else d)
    return best / K * 1000


def along(tree, P, d):
    """mm, min over P of how far each vertex sits off the part's surface along d: inside (the first face along d seen
    from behind) -> minus the way out along d (a cushion's 9 cm: the nearest face would be its underside); outside ->
    the gap back along -d to the face it rests on (inf when none)"""
    best, d = np.inf, Vector(d)
    for p in P:
        p = Vector(p)
        h = tree.ray_cast(p, d)
        if h[0] is not None and h[1].dot(d) > 0:
            best = min(best, -h[3])
        else:
            g = tree.ray_cast(p, -d)
            if g[0] is not None and g[1].dot(d) > 0:
                best = min(best, g[3])
    return best / K * 1000


def first_part(parts, o, d):
    hits = [(t, i) for i, tr in enumerate(parts) for _, _, _, t in [tr.ray_cast(Vector(o), Vector(d), 1.5)] if t is not None]
    return parts[min(hits)[1]] if hits else None


def fit(fx, G, sets, seat, scale, drop=0.0, driver=False):
    """mm: sit = buttocks and thighs against the cushion under the pelvis (measured straight up / down), back = back and
    shoulders against the backrest behind Bip01_Spine1 (measured forward / back); negative: sunk into it by that much,
    positive: a gap; (min, max) over the two bodies. feet = the lowest foot against the cabin floor straight under / over
    it (negative: through the floor); knees = thighs, calves and feet against every other closed cabin part (the seat
    ahead, the dash, the console, the wheel; negative: in it, by the distance to its nearest face); driver (a car with
    a steering wheel): grip = the hand farther off the wheel, its centre to the nearest wheel part's surface."""
    at = lambda b: place(np.array([G[b][3, :3]]), seat, scale, drop)[0]
    pel, sp = at("Bip01_Pelvis"), at("Bip01_Spine1")
    seats = [t for c, t, _ in fx["parts"] if c == "seat"]
    cushion = first_part(seats, pel + (0, 0.10, 0.4), (0, 0, -1))
    backrest = first_part(seats, sp, (0, -1, 0))
    out = {}
    for key, part, d in (("sit", cushion, (0, 0, 1)), ("back", backrest, (0, 1, 0))):
        v = [along(part, place(sets[f"{'butt' if key == 'sit' else 'back'}:{b}"], seat, scale, drop), d) if part else np.nan
             for b in ("MaleBody", "FemaleBody")]
        out[key] = (min(v), max(v))
    # the passenger's own seat (cushion, backrest, bolsters, base; a bench's one base): parts centred within its footprint
    other = [(c, t, m) for c, t, m in fx["parts"] if not (c in ("seat", "base") and abs(m[1] - pel[1]) < 0.35
                                                          and (abs(m[0] - pel[0]) < 0.25 or c == "base"))]
    legs = [place(np.concatenate([sets[f"legs:{b}"], sets[f"butt:{b}"]]), seat, scale, drop) for b in ("MaleBody", "FemaleBody")]
    kn = [(signed(t, P), c, tuple(np.round(m - pel, 2))) for c, t, m in other for P in legs]
    out["knees"] = min(kn)[0]
    if os.environ.get("DIAG") == "knees":
        print("DIAG knees (mm, part, its centre - pelvis)", sorted((round(v), c, m) for v, c, m in kn if v < 0)[:4])
    down, up, feet = Vector((0, 0, -1)), Vector((0, 0, 1)), np.inf
    for b in ("MaleBody", "FemaleBody"):
        for p in place(sets[f"feet:{b}"], seat, scale, drop):
            h = fx["floor"].ray_cast(Vector(p), down, 0.5)
            if h[0] is not None:
                feet = min(feet, h[3])
            else:
                h = fx["floor"].ray_cast(Vector(p), up, 0.5)
                if h[0] is not None:
                    feet = min(feet, -h[3])
    out["feet"] = feet / K * 1000
    wheel = [t for c, t, _ in fx["parts"] if c == "wheel"]
    if driver and wheel:
        out["grip"] = max(min(signed(t, place(sets[f"hand{s}:{b}"], seat, scale, drop).mean(0, keepdims=True))
                              for t in wheel) for s in "LR" for b in ("MaleBody", "FemaleBody"))
    return out


def cam_dir(h):
    """unit vector from the car to the game camera in mesh coordinates (+X right, +Y front, +Z up) for heading h: the
    iso camera sits south-east of everything and looks 30 deg down (convert.py stage_view, same formula)"""
    f = np.array(HEADINGS[h], float) / np.hypot(*HEADINGS[h])
    cxy, el = np.array([1, 1]) / np.sqrt(2), np.radians(30)
    return Vector((cxy @ np.array([-f[1], f[0]]) * np.cos(el), cxy @ f * np.cos(el), np.sin(el)))


def passenger_height(path, seat, scale):
    """H (module comment) for a seat from the vehicle script: seat point height over the physics wheels' bottom + SAG"""
    m = re.search(r"wheel \w+\s*\{.*?offset\s*=\s*([-\d. ]+),.*?radius\s*=\s*([\d.]+)", open(path).read(), re.S)
    return place(np.zeros((1, 3)), seat, scale)[0][2] - (float(m[1].split()[1]) - float(m[2])) * scale - SAG


def line_hits(tree, p, d, span=3.0):
    """every face on the line through p along d: [(t, face, drawn)], t > 0 nearer the camera; drawn = the face looks
    at the camera (the game culls back faces)"""
    o, gone, out = Vector(p) - d * span, 0.0, []
    while True:
        loc, n, i, t = tree.ray_cast(o, d, 2 * span - gone)
        if loc is None:
            return out
        gone += t
        out.append((gone - span, i, n.dot(d) > 0))   # gone > span: in front of p
        o, gone = loc + d * 1e-5, gone + 1e-5


def depth(fx, bodies, seat, scale, Hp):
    """The game's picture of one passenger against the car (module comment), by heading, max over both bodies:
    wrap = share of the torso / upper-arm (head) vertices that face the camera past the body itself and that geometry
    shows but the game hides (a drawn face on the line at t > -E, E = Hp d_z - CHAR_BIAS); xray = share of all such
    body vertices geometry hides (a drawn face at t > 0) that the game shows. The car's own faces keep their order (no
    cabin face moves), so its seats can no longer cover each other wrongly (e340b8c's push: up to 39 %)."""
    tree = bvh(fx["draw"])
    out = {h: dict(torso=0.0, head=0.0, xray=0.0) for h in HEADINGS}
    for h in HEADINGS:
        d = cam_dir(h)
        E = Hp * np.array(d)[2] - CHAR_BIAS
        for m in bodies.values():
            P = place(m["P"], seat, scale)
            body = BVHTree.FromPolygons([Vector(p) for p in P], m["F"].tolist())
            n = {k: [0, 0] for k in ("torso", "head", "xray")}
            for k, p in enumerate(P):
                if body.ray_cast(Vector(p) + d * 1e-4, d, 4.0)[0] is not None:   # behind the body's own front
                    continue
                hits = [(t, i) for t, i, drawn in line_hits(tree, p, d) if drawn]
                truth = any(t > 0 for t, _ in hits)
                game = any(t > -E for t, _ in hits)
                for key in ("torso", "head"):
                    if m[key][k] and not truth:
                        n[key][0] += 1
                        n[key][1] += game
                if truth:
                    n["xray"][0] += 1
                    n["xray"][1] += not game
            for key, (a, b) in n.items():
                out[h][key] = max(out[h][key], b / max(a, 1))
    return out


HOLE_ELEVS = (26.57, 30.0)
HOLE_AZS = tuple(range(0, 360, 15))
HOLE_CLUSTER_R = 0.25   # grid (~30 cm): merge nearby back-face crossings into one hole cluster
HOLE_PART_ORDER = ("foot", "calf", "thigh", "torso", "arm", "head")


def _body_part(bone):
    if bone.startswith(("Bip01_L_Foot", "Bip01_R_Foot", "Bip01_L_Toe", "Bip01_R_Toe")):
        return "foot"
    if bone.startswith(("Bip01_L_Calf", "Bip01_R_Calf")):
        return "calf"
    if bone.startswith(("Bip01_L_Thigh", "Bip01_R_Thigh")):
        return "thigh"
    if bone in UPPER:
        return "head"
    if bone.startswith(("Bip01_L_UpperArm", "Bip01_R_UpperArm", "Bip01_L_Forearm", "Bip01_R_Forearm",
                        "Bip01_L_Hand", "Bip01_R_Hand", "Bip01_L_Finger", "Bip01_R_Finger")):
        return "arm"
    return "torso"


def _hole_region(pos):
    x, y, z = pos
    sx = "left" if x < -0.15 else "right" if x > 0.15 else "center"
    sy = "front" if y > 0.25 else "rear" if y < -0.25 else "mid"
    return f"{sx}-{sy}"


def _cluster_holes(hits):
    """Single-linkage cluster leak rays by their last crossed back-face position (or vertex position if outside).
    Separate 'outside' (no back-face crossed) from back-face leaks so exposed limbs never merge with arch holes."""
    if not hits:
        return []
    # Quantise anchors to 2 cm voxels first so clustering stays fast even on hundreds/thousands of rays.
    vox_id, vox_pts, vox_out, hit_vox = {}, [], [], []
    for h in hits:
        out = h["back_pos"] is None
        pt = h["vert_pos"] if out else h["back_pos"]
        key = (out, round(pt[0] / 0.02), round(pt[1] / 0.02), round(pt[2] / 0.02))
        vid = vox_id.get(key)
        if vid is None:
            vid = len(vox_pts)
            vox_id[key] = vid
            vox_pts.append(pt)
            vox_out.append(out)
        hit_vox.append(vid)
    pts = np.array(vox_pts, float)
    n = len(pts)
    parent = list(range(n))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    r2 = HOLE_CLUSTER_R * HOLE_CLUSTER_R
    for i in range(n):
        d2 = np.sum((pts[i + 1:] - pts[i]) ** 2, axis=1)
        for off in np.nonzero(d2 <= r2)[0]:
            j = i + 1 + int(off)
            if vox_out[i] == vox_out[j]:
                parent[find(j)] = find(i)
    groups = {}
    for h, vid in zip(hits, hit_vox):
        groups.setdefault(find(vid), []).append(h)
    clusters = []
    for gh in groups.values():
        outside = gh[0]["back_pos"] is None
        kinds = Counter(h["back_kind"] for h in gh)
        pos = np.array([h["vert_pos"] if outside else h["back_pos"] for h in gh], float)
        vpos = np.array([h["vert_pos"] for h in gh], float)
        if outside:
            nmean = None
        else:
            ns = np.array([h["back_norm"] for h in gh], float)
            nm = ns.mean(0)
            nl = float(np.linalg.norm(nm))
            nmean = [round(float(c), 3) for c in (nm / nl if nl > 1e-6 else nm)]
        vset = {b: set() for b in ("MaleBody", "FemaleBody")}
        pset = {b: {} for b in ("MaleBody", "FemaleBody")}
        dir_v = {}
        for h in gh:
            b, vi, prt = h["body"], h["vert"], h["part"]
            vset[b].add(vi)
            pset[b].setdefault(prt, set()).add(vi)
            dir_v.setdefault((h["az"], h["el"]), {"MaleBody": set(), "FemaleBody": set()})[b].add(vi)
        worst_k, worst_sets = max(dir_v.items(), key=lambda kv: (len(kv[1]["MaleBody"]) + len(kv[1]["FemaleBody"]),
                                                                  max(len(kv[1]["MaleBody"]), len(kv[1]["FemaleBody"])),
                                                                  -kv[0][1], -kv[0][0]))
        parts_union = {p: len(pset["MaleBody"].get(p, ())) + len(pset["FemaleBody"].get(p, ()))
                       for p in HOLE_PART_ORDER if p in pset["MaleBody"] or p in pset["FemaleBody"]}
        parts_by_body = {b: {p: len(pset[b][p]) for p in HOLE_PART_ORDER if p in pset[b]}
                         for b in ("MaleBody", "FemaleBody")}
        pmean = pos.mean(0)
        clusters.append(dict(
            region=_hole_region(pmean),
            kind=kinds.most_common(1)[0][0],
            kinds=dict(kinds),
            rays=len(gh),
            verts={b: len(vset[b]) for b in ("MaleBody", "FemaleBody")},
            parts=parts_by_body,
            parts_total=parts_union,
            worst_dir=dict(az=worst_k[0], el=worst_k[1],
                           MaleBody=len(worst_sets["MaleBody"]), FemaleBody=len(worst_sets["FemaleBody"])),
            az_list=sorted({h["az"] for h in gh}),
            elev_list=sorted({h["el"] for h in gh}),
            pos_mean=[round(float(c), 3) for c in pmean],
            pos_min=[round(float(c), 3) for c in pos.min(0)],
            pos_max=[round(float(c), 3) for c in pos.max(0)],
            norm_mean=nmean,
            vert_min=[round(float(c), 3) for c in vpos.min(0)],
            vert_max=[round(float(c), 3) for c in vpos.max(0)],
        ))
    clusters.sort(key=lambda c: (-max(c["verts"].values()), -c["rays"]))
    return clusters


def _make_hole_cache(tris, kinds):
    """Precompute per-triangle unit normals and cache per-direction front-facing / back-facing BVHs for a car."""
    e1, e2 = tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]
    nrm = np.cross(e1, e2)
    ln = np.linalg.norm(nrm, axis=1)
    valid = ln > 1e-12
    tris = tris[valid]
    kinds = kinds[valid]
    nrm = nrm[valid] / ln[valid, None]
    dirs = []
    for el in HOLE_ELEVS:
        er = math.radians(el)
        ce, se = math.cos(er), math.sin(er)
        for az in HOLE_AZS:
            ar = math.radians(az)
            vn = np.array([ce * math.cos(ar), ce * math.sin(ar), se], float)
            dirs.append((az, el, Vector(vn), vn))
    return dict(tris=tris, kinds=kinds, nrm=nrm, dirs=dirs, front={}, back={})


def _dir_bvh(cache, key, vn, is_front):
    bucket = cache["front"] if is_front else cache["back"]
    got = bucket.get(key)
    if got is not None:
        return got
    dots = cache["nrm"] @ vn
    idx = np.nonzero(dots > 0 if is_front else dots <= 0)[0]
    if len(idx) == 0:
        res = (None, idx)
    else:
        res = (bvh(cache["tris"][idx]), idx)
    bucket[key] = res
    return res


def holes(hcache, bodies, seat, scale):
    """Test every body vertex across HOLE_ELEVS x HOLE_AZS for rays reaching the camera without hitting any
    front-facing car face (shell, door, cabin or glass), skipping vertices occluded by the body itself.
    Front-facing and back-facing faces are cast against separate BVHs per view direction so coplanar reversed
    liner copies never mask a front-facing outer shell face."""
    total, leaked_v, part_v, elev_v, dir_v, hits = {}, {}, {}, {}, {}, []
    kinds = hcache["kinds"]
    nrm = hcache["nrm"]
    for b, m in bodies.items():
        P = place(m["P"], seat, scale)
        total[b] = len(P)
        leaked_v[b] = set()
        part_v[b] = {}
        elev_v[b] = {el: set() for el in HOLE_ELEVS}
        parts = [_body_part(bn) for bn in m["main"]]
        body_bvh = BVHTree.FromPolygons([Vector(p) for p in P], m["F"].tolist())
        pvecs = [Vector(p) for p in P]
        for az, el, v, vn in hcache["dirs"]:
            dkey = (az, el)
            dv = dir_v.setdefault(dkey, {"MaleBody": set(), "FemaleBody": set()})[b]
            ftree, _ = _dir_bvh(hcache, dkey, vn, True)
            btree, bidx = None, None
            for k, pv in enumerate(pvecs):
                if body_bvh.ray_cast(pv + v * 1e-4, v, 4.0)[0] is not None:   # occluded by own body
                    continue
                if ftree is not None and ftree.ray_cast(pv + v * 1e-4, v, 10.0)[0] is not None:
                    continue
                if btree is None and bidx is None:
                    btree, bidx = _dir_bvh(hcache, dkey, vn, False)
                bhit = btree.ray_cast(pv + v * 1e-4, v, 10.0) if btree is not None else (None, None, None, None)
                if bhit[0] is not None:
                    orig = int(bidx[bhit[2]])
                    bn = nrm[orig]
                    back_pos = (float(bhit[0].x), float(bhit[0].y), float(bhit[0].z))
                    back_norm = (float(bn[0]), float(bn[1]), float(bn[2]))
                    back_kind = str(kinds[orig])
                else:
                    back_pos, back_norm, back_kind = None, None, "outside"
                leaked_v[b].add(k)
                part_v[b].setdefault(parts[k], set()).add(k)
                elev_v[b][el].add(k)
                dv.add(k)
                hits.append(dict(
                    body=b, vert=k, part=parts[k], az=az, el=el,
                    vert_pos=(float(pv.x), float(pv.y), float(pv.z)),
                    back_pos=back_pos, back_norm=back_norm, back_kind=back_kind,
                ))
    ranked_dirs = sorted(
        ((az, el, len(s["MaleBody"]), len(s["FemaleBody"])) for (az, el), s in dir_v.items()
         if s["MaleBody"] or s["FemaleBody"]),
        key=lambda t: (-(t[2] + t[3]), -max(t[2], t[3]), t[1], t[0]),
    )
    worst = None if not ranked_dirs else dict(az=ranked_dirs[0][0], el=ranked_dirs[0][1],
                                              MaleBody=ranked_dirs[0][2], FemaleBody=ranked_dirs[0][3])
    top_dirs = [dict(az=az, el=el, MaleBody=nm, FemaleBody=nf) for az, el, nm, nf in ranked_dirs[:8]]
    return dict(
        total=total,
        leaked={b: len(leaked_v[b]) for b in ("MaleBody", "FemaleBody")},
        by_elev={str(el): {b: len(elev_v[b][el]) for b in ("MaleBody", "FemaleBody")} for el in HOLE_ELEVS},
        parts={b: {p: len(part_v[b][p]) for p in HOLE_PART_ORDER if p in part_v[b]} for b in ("MaleBody", "FemaleBody")},
        worst_dir=worst,
        top_dirs=top_dirs,
        clusters=_cluster_holes(hits),
    )


def seat_report(car, nm, tree, seat, scale, sets, spine, drop=0.0, keys=None):
    A = place(spine, seat, scale, drop)[0]
    dg = os.environ.get("DIAG", "")
    return {k: clearance(tree, A, place(v, seat, scale, drop), f"{car}/{nm}/{k}" if dg and f"{car}/{nm}/{k}".startswith(dg) else None)
            for k, v in sets.items() if keys is None or k in keys}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = argv[argv.index("--json") + 1] if "--json" in argv else None
    cars = [a for a in argv if a in TESLA] or list(TESLA)
    # SeatPose.lua: the driver's seat (FrontLeft, the Semi's centre seat too) plays the car's FRONT copy, the other front
    # seat its PFRONT, the rear rows PREAR (seat_anim.idle_clips; no wheel: FRONT / REAR); --vanilla-pose:
    # Bob_IdleDriving everywhere
    van = "--vanilla-pose" in argv
    do_holes = "--holes" in argv
    if "--tall-lua" in argv and (van or set(cars) != set(TESLA) or os.environ.get("SHIFT")):
        sys.exit("--tall-lua writes the whole table: every Tesla in the MOD pose (no car list, --vanilla-pose, SHIFT)")
    print("POSE tesla seats:", "vanilla Bob_IdleDriving" if van else f"{FRONT} {seat_anim.CLIPS[FRONT]} / {REAR} "
          f"{seat_anim.CLIPS[REAR]}; passengers Bob_IdlePassenger, forearms on the thighs (TAPER {seat_anim.TAPER})")
    poses = {None: character(None)}
    _, _, hats, items, missing, _ = poses[None]
    print("HATS", len(items), "items", len(hats), "models; missing", missing)
    res, red, base_ok = {}, [], None
    for car in list(VANILLA) + cars:
        tris, cabt, seats, scale, fx = shell_vanilla(car) if car in VANILLA else shell_tesla(car)
        tree = bvh(tris)
        occ_cache = None
        if do_holes:
            if fx:
                occ_cache = _make_hole_cache(fx["occ"], fx["occ_kind"])
            else:
                occ_cache = _make_hole_cache(tris, np.full(len(tris), "vanilla", object))
        if fx:
            fx = dict(parts=[(c, bvh(t), t.reshape(-1, 3).mean(0)) for c, t in fx["parts"]], floor=bvh(fx["floor"]),
                      draw=fx["draw"], cell=fx["cell"])
        for nm, seat in seats:
            # what-if: SHIFT="Model3/Rear:dy:dz ..." moves those passengers dy forward / dz up (mesh grid units) before
            # a rebuild (head, hats, feet and knees hold; sit / back need the seat moved too: rebuild and rerun)
            for w in os.environ.get("SHIFT", "").split():
                key, dy, dz = w.split(":")
                if f"{car}/{nm}".startswith(key):
                    seat = seat + (0, float(dz) / scale, float(dy) / scale)
            clip = None if van or car not in TESLA else \
                seat_anim.idle_clips(car)[0 if nm == "FrontLeft" else 1 if nm.startswith("Front") else 2]
            if clip not in poses:
                poses[clip] = character(clip)
            G, sets, hats, _, _, bodies = poses[clip]
            allsets, spine = {**sets, **hats}, np.array([G["Bip01_Spine1"][3, :3]])
            c = seat_report(car, nm, tree, seat, scale, allsets, spine)
            if car == "ModernCar" and nm == "FrontLeft":    # the hair and hats that clear vanilla's ModernCar driver
                base_ok = sorted(k for k, v in c.items() if k.startswith(("hair:", "hat:")) and v >= 0)
            body = min(c["body:MaleBody"], c["body:FemaleBody"])
            legs = min(c["legs:MaleBody"], c["legs:FemaleBody"])
            f = fit(fx, G, sets, seat, scale, driver=nm == "FrontLeft" and car in seat_anim.WHEEL) if fx else None
            hair = [k for k in c if k.startswith("hair:")]
            hk = min(hair, key=c.get)
            cap = min(c[f"hat:{CAP}:M"], c[f"hat:{CAP}:F"])
            hr = sorted((k for k in c if k.startswith("hat:")), key=c.get)
            need = {"body:MaleBody", "body:FemaleBody", *(f"hat:{h}:{s}" for h in COMMON for s in "MF"),
                    *(k for k in base_ok if k.startswith("hair:"))}
            ok_red = sorted(k for k in need if c[k] < 0)
            tall = " ".join(f"{h[4:]} {min(c[f'hat:{h}:M'], c[f'hat:{h}:F']):.0f}" for h in TALL)
            fs = (f"sit {f['sit'][0]:4.0f}..{f['sit'][1]:<4.0f} back {f['back'][0]:4.0f}..{f['back'][1]:<4.0f} "
                  f"feet {f['feet']:4.0f} knees {f['knees']:4.0f}" + (f" grip {f['grip']:4.0f}" if "grip" in f else "")) \
                if f else "-"
            print(f"SEAT {car:10s} {nm:12s} head {body:5.0f} cap {cap:5.0f} fit {min(c[k] for k in need):5.0f} legs {legs:5.0f} | {fs} | "
                  f"hair<0 {sum(c[k] < 0 for k in hair)}/{len(hair)} worst {c[hk]:5.0f} ({hk[5:]}) | hats<0 "
                  f"{sum(c[k] < 0 for k in hr)}/{len(hr)} | must-fit <0: {len(ok_red)} {' '.join(ok_red[:3])} | ModernCar-ok hats <0: "
                  f"{sum(c[k] < 0 for k in base_ok if k.startswith('hat:'))} | {tall}")
            res[f"{car}/{nm}"] = dict(clear={k: round(float(v), 1) for k, v in c.items()}, fit=f)
            if do_holes:
                hl = holes(occ_cache, bodies, seat, scale)
                res[f"{car}/{nm}"]["holes"] = hl
                lm, lf = hl["leaked"]["MaleBody"], hl["leaked"]["FemaleBody"]
                tm, tf = hl["total"]["MaleBody"], hl["total"]["FemaleBody"]
                if lm == 0 and lf == 0:
                    print(f"HOLES {car:10s} {nm:12s} leak M 0/{tm} F 0/{tf} (none)")
                else:
                    w = hl["worst_dir"]
                    pm = ",".join(f"{k}:{v}" for k, v in hl["parts"]["MaleBody"].items())
                    pf = ",".join(f"{k}:{v}" for k, v in hl["parts"]["FemaleBody"].items())
                    print(f"HOLES {car:10s} {nm:12s} leak M {lm}/{tm} F {lf}/{tf} | "
                          f"worst az={w['az']} el={w['el']} (M {w['MaleBody']} F {w['FemaleBody']}) | "
                          f"parts M{{{pm}}} F{{{pf}}} | clusters {len(hl['clusters'])}")
                    for ci, cl in enumerate(hl["clusters"], 1):
                        pmin, pmax = cl["pos_min"], cl["pos_max"]
                        ns = "outside" if cl["norm_mean"] is None else f"({cl['norm_mean'][0]:+.2f},{cl['norm_mean'][1]:+.2f},{cl['norm_mean'][2]:+.2f})"
                        cw = cl["worst_dir"]
                        cp = ",".join(f"{k}:{v}" for k, v in cl["parts_total"].items())
                        print(f"      #{ci} {cl['kind']:7s} {cl['region']:12s} verts M {cl['verts']['MaleBody']:3d} F {cl['verts']['FemaleBody']:3d} "
                              f"(rays {cl['rays']:4d}) worst az={cw['az']:3d} el={cw['el']} | "
                              f"pos x[{pmin[0]:+.3f}..{pmax[0]:+.3f}] y[{pmin[1]:+.3f}..{pmax[1]:+.3f}] z[{pmin[2]:+.3f}..{pmax[2]:+.3f}] "
                              f"norm {ns} | parts {cp}")
            if fx:
                Hp = passenger_height(f"{M}/scripts/vehicles/MinidoracatTesla_{car}.txt", seat, scale)
                oc = depth(fx, bodies, seat, scale, Hp)
                res[f"{car}/{nm}"]["depth"] = dict(H=round(float(Hp), 4),
                                                   **{h: {k: round(v, 3) for k, v in o.items()} for h, o in oc.items()})
                row = lambda k: " ".join(f"{h} {100 * oc[h][k]:3.0f}" for h in HEADINGS)   # noqa: E731
                print(f"DEPTH {car:10s} {nm:12s} seat point H {Hp:.3f} (E {Hp * 0.5 - CHAR_BIAS:+.4f})\n"
                      f"      wrap torso+arms % {row('torso')}\n      wrap head %       {row('head')}\n"
                      f"      xray body %       {row('xray')}")
                over = [f"{h} {100 * oc[h]['torso']:.0f}%>{100 * lim:.0f}%" for h, lim in OCC.items() if oc[h]["torso"] > lim]
                if over:
                    print(f"DEPTH {car}/{nm} the car wraps the body: {', '.join(over)}")
                    red.append(f"{car}/{nm}:depth")
                dz = (Hp - seat_anim.SEAT_REF_H) / K * 1000
                if nm.startswith("Front") and not abs(dz) <= SEAT_POINT_MM:
                    print(f"DEPTH {car}/{nm} the seat point is {dz:+.0f} mm off the depth reference (seat_anim.py "
                          "SEAT_REF_H): rebuild the car (convert.py build), or passenger_height and seat_drop disagree")
                    red.append(f"{car}/{nm}:seatpoint")
            span = {k: (v if isinstance(v, tuple) else (v, v)) for k, v in (f or {}).items()}
            off = [k for k, (lo, hi) in FIT.items() if f and k in span and not (lo <= span[k][0] and span[k][1] <= hi)]
            if off and car in TESLA:
                print(f"FIT {car}/{nm} outside {', '.join(off)} (limits mm {FIT})")
                red.append(f"{car}/{nm}:{'/'.join(off)}")
            if car in TESLA and ok_red:
                red.append(f"{car}/{nm}")
                if "--sweep" in argv:   # mm lower the seat must go for the must-fit set
                    keys = need
                    lo, hi = 0.0, 250.0
                    while hi - lo > 2:
                        mid = (lo + hi) / 2
                        cc = seat_report(car, nm, tree, seat, scale, allsets, spine, mid, keys)
                        lo, hi = (lo, mid) if min(cc.values()) >= 0 else (mid, hi)
                    cc = seat_report(car, nm, tree, seat, scale, allsets, spine, hi, {"legs:MaleBody", "legs:FemaleBody"})
                    print(f"SWEEP {car:10s} {nm:12s} drop {hi:4.0f} mm -> legs {min(cc.values()):5.0f} (the cabin seat "
                          "moves with the passenger when rebuilt: rerun after the build for sit / back / feet)")
    if out:
        json.dump(dict(pose=None if van else {k: seat_anim.CLIPS[k] for k in (FRONT, REAR)}, seats=res,
                       vanilla_ok=base_ok), open(out, "w"), indent=0)
    if "--tall-lua" in argv:
        rows = []
        for key, r in sorted(res.items()):
            if key.split("/")[0] not in TESLA:
                continue
            ci = sorted({k.split(":")[1] for k, v in r["clear"].items()
                         if k.startswith("hat:") and v < TALL_MM and CI_LOC.get(k.split(":")[1]) in HIDE_LOCS})
            rows.append(f'    ["{key}"] = {{ ' + ", ".join(f"{c} = true" for c in ci) + " },")
        open(argv[argv.index("--tall-lua") + 1], "w", encoding="utf-8", newline="\n").write(
            "-- Generated by scripts/blender/skf/seat_head.py --tall-lua: per Tesla seat (<model>/<passenger id>), the\n"
            f"-- vanilla ClothingItems that leave the roof by more than {-TALL_MM} mm. HatHide.lua hides them there.\n"
            "-- The inputs it was measured on (scripts/tall_hats.py; verify_local fails when one changes):\n"
            + tall_hats.header() +
            "MinidoracatTesla = MinidoracatTesla or {}\nMinidoracatTesla.TallHats = {\n" + "\n".join(rows) + "\n}\n")
    print("RESULT", "FAIL " + " ".join(red) if red else "PASS")
    sys.exit(1 if red else 0)


main()
