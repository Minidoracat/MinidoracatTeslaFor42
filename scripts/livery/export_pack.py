"""Export a 2D-to-UV0 livery pack for any built vehicle without modifying MOD/ or convert.py.

Usage:
    blender -b --factory-startup --python scripts/livery/export_pack.py -- --car model_y
    blender -b --factory-startup --python scripts/livery/export_pack.py -- --car cybertruck --out temp/livery-packs/cybertruck
"""
import argparse
import hashlib
import json
import math
import os
import shutil
import struct
import sys
import types
import zlib

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

_ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
_PRE = argparse.ArgumentParser(add_help=False)
_PRE.add_argument("--car", default=os.environ.get("CAR", "model_y"))
_PRE_ARGS, _ = _PRE.parse_known_args(_ARGV)

CAR_ALIASES = {
    "modely": "model_y", "model_y": "model_y",
    "modelyl": "model_yl", "model_yl": "model_yl",
    "model3": "model_3", "model_3": "model_3",
    "models": "model_s", "model_s": "model_s",
    "modelx": "model_x", "model_x": "model_x",
    "cybertruck": "cybertruck",
    "roadster": "roadster",
    "roadster2": "roadster2",
    "cybercab": "cybercab",
    "semi": "semi",
    "semitrailer": "semi_trailer", "semi_trailer": "semi_trailer",
    "semitrailerpup": "semi_trailer_pup", "semi_trailer_pup": "semi_trailer_pup",
    "semitrailercontainer": "semi_trailer_container", "semi_trailer_container": "semi_trailer_container",
}
# the Semi's trailers: scripts/blender/semi_trailer/build.py's TRAILERS key
TRAILER_KEYS = {"semi_trailer": "53", "semi_trailer_pup": "pup", "semi_trailer_container": "container"}

def _canonical_car(raw):
    k = raw.strip().lower().replace("-", "_")
    if k in CAR_ALIASES:
        return CAR_ALIASES[k]
    k2 = k.replace("_", "")
    if k2 in CAR_ALIASES:
        return CAR_ALIASES[k2]
    return raw

_CANON_CAR = _canonical_car(_PRE_ARGS.car)
_IS_TRAILER = _CANON_CAR in TRAILER_KEYS
if not _IS_TRAILER:
    os.environ["CAR"] = _CANON_CAR

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
SKF_DIR = os.path.join(REPO, "scripts", "blender", "skf")
COMMON_DIR = os.path.join(REPO, "scripts", "blender", "common")
TRAILER_DIR = os.path.join(REPO, "scripts", "blender", "semi_trailer")
PACKS_JSON = os.path.join(HERE, "packs.json")

sys.path.insert(0, COMMON_DIR)
sys.path.insert(0, SKF_DIR)
import pzveh as pv  # noqa: E402
import convert as cv  # noqa: E402

SHADE_SCALE = 1.5
BLEND_THRESHOLD = 0.15

BASE_COLORS_COMMON = [
    {"id": "white", "label": "Pearl / Ceramic White", "rgb": [228, 228, 226]},
    {"id": "grey",  "label": "Dark Grey",             "rgb": [92, 95, 100]},
    {"id": "black", "label": "Stealth Black",         "rgb": [36, 36, 38]},
    {"id": "red",   "label": "Crimson Red",           "rgb": [168, 30, 34]},
    {"id": "blue",  "label": "Abyss Blue",            "rgb": [34, 58, 96]},
    {"id": "olive", "label": "Tactical Green",        "rgb": [68, 80, 62]},
]

FINISHES_CAR = [
    {"id": "gloss",     "label": "Gloss (254)",         "alpha": 254},
    {"id": "stainless", "label": "Stainless (253)",     "alpha": 253},
    {"id": "matte",     "label": "Matte / Satin (252)", "alpha": 252},
    {"id": "soft",      "label": "Soft Gloss (251)",    "alpha": 251},
    {"id": "soft2",     "label": "Extra Soft (250)",    "alpha": 250},
]

DISPLAY_NAMES = {
    "model_y": "Tesla Model Y Performance",
    "model_yl": "Tesla Model Y L",
    "model_3": "Tesla Model 3 Performance",
    "model_s": "Tesla Model S Plaid",
    "model_x": "Tesla Model X Plaid",
    "cybertruck": "Tesla Cybertruck (Cyberbeast)",
    "roadster": "Tesla Roadster 2.5 Sport",
    "roadster2": "Tesla Roadster Rocket",
    "cybercab": "Tesla Cybercab",
    "semi": "Tesla Semi Long Range",
    "semi_trailer": "Tesla Semi 53ft Dry Van Trailer",
    "semi_trailer_pup": "Tesla Semi 28ft Dry Van Trailer",
    "semi_trailer_container": "Tesla Semi 40ft Container Trailer",
}


def _ceil64(x):
    return int(math.ceil(x / 64.0) * 64)


def _compute_view_specs(car_id, span):
    if car_id == "cybertruck":
        return 400.0, [
            {"id": 0, "name": "left",  "label": "LEFT VIEW  |  <-- FRONT     REAR -->",  "width": 2048, "height": 768},
            {"id": 1, "name": "right", "label": "RIGHT VIEW  |  <-- REAR     FRONT -->", "width": 2048, "height": 768},
            {"id": 2, "name": "top",   "label": "TOP VIEW  |  FRONT UP  |  L / R",       "width": 1024, "height": 2048},
            {"id": 3, "name": "front", "label": "FRONT VIEW  |  <-- RIGHT    LEFT -->",  "width": 1024, "height": 768},
            {"id": 4, "name": "rear",  "label": "REAR VIEW  |  <-- LEFT     RIGHT -->",  "width": 1024, "height": 768},
        ]
    sx, sy, sz = float(span[0]), float(span[1]), float(span[2])
    px = max(80.0, min(440.0, math.floor(1840.0 / max(sy, 0.1) / 10.0) * 10.0))
    w_side = 2048
    h_side = max(512, _ceil64(sz * px + 180.0))
    w_front = max(512, _ceil64(sx * px + 200.0))
    return px, [
        {"id": 0, "name": "left",  "label": "LEFT VIEW  |  <-- FRONT     REAR -->",  "width": w_side,  "height": h_side},
        {"id": 1, "name": "right", "label": "RIGHT VIEW  |  <-- REAR     FRONT -->", "width": w_side,  "height": h_side},
        {"id": 2, "name": "top",   "label": "TOP VIEW  |  FRONT UP  |  L / R",       "width": w_front, "height": w_side},
        {"id": 3, "name": "front", "label": "FRONT VIEW  |  <-- RIGHT    LEFT -->",  "width": w_front, "height": h_side},
        {"id": 4, "name": "rear",  "label": "REAR VIEW  |  <-- LEFT     RIGHT -->",  "width": w_front, "height": h_side},
    ]


def _corner_rgb(me, attr_name):
    a = me.color_attributes[attr_name]
    arr = np.empty(len(a.data) * 4, dtype=np.float32)
    a.data.foreach_get("color", arr)
    return arr.reshape(-1, 4)[:, :3]


def _set_face_or_loop_attr(me, name, values, lt):
    if name in me.color_attributes:
        me.color_attributes.remove(me.color_attributes[name])
    a = me.color_attributes.new(name, "FLOAT_COLOR", "CORNER")
    v = np.asarray(values, dtype=np.float32)
    if len(v) != int(lt.sum()):
        v = np.repeat(v, lt, axis=0)
    rgba = np.concatenate([v, np.ones((len(v), 1), dtype=np.float32)], axis=1)
    a.data.foreach_set("color", rgba.ravel())


def _rebuild_whole_blend():
    """Rebuild skf_whole.blend up to UV/attribute prep without calling textures() or writing MOD/."""
    os.makedirs(cv.TMP, exist_ok=True)
    car, names, wheels, tire, rear = cv.load_source()
    sizes = cv.edit(car, names)
    c = cv.zones(car, names, sizes, heads=not cv.LAMPS.get("head_cut"))
    co = pv.mesh_co(car)
    ctr = (co.min(0) + co.max(0)) / 2
    zmid = float(ctr[2])
    shift = np.array([0.0, ctr[1], zmid])
    pv.set_co(car, co - shift)
    hc_pre = bool(cv.LAMPS.get("head_cut") and cv.LAMPS["head_cut"].get("before_unwrap"))
    if hc_pre:
        cv.head_cut(car)
        c = cv.zones(car, names, sizes, shift)
    cv.unwrap(
        car,
        c["obj"],
        np.isin(c["zone"], [cv.ZN.index("StopL"), cv.ZN.index("StopR")]) if cv.C.get("STOP_UV_SCALE") else None,
        c=c,
    )
    if cv.LAMPS.get("head_cut") and not hc_pre:
        cv.head_cut(car)
        c = cv.zones(car, names, sizes, shift)

    me = car.data
    lt = np.array([p.loop_total for p in me.polygons], dtype=np.int64)
    aux = np.stack([c["paint"].astype(float), (c["lamp"] > 0).astype(float), (c["lamp"] == 2).astype(float)], 1)
    fz = pv.face_centres(car)
    hgt = np.repeat(((fz[:, 2] - fz[:, 2].min()) / np.ptp(fz[:, 2]))[:, None], 3, 1)
    if cv.C.get("HGT_CORNER"):
        lv = np.empty(len(me.loops), np.int64)
        me.loops.foreach_get("vertex_index", lv)
        hgt = np.repeat(((pv.mesh_co(car)[lv, 2] - fz[:, 2].min()) / np.ptp(fz[:, 2]))[:, None], 3, 1)
    ink_mat = (cv.INK or {}).get("mat")
    badge_val = np.where(
        c["mat"] == "badge_chrome", 1.0,
        np.where(c["mat"] == ink_mat, 0.85,
                 np.where(c["mat"] == "badge_etch", 0.62, 0.5 * (c["badge"] | (c["area"] > 0)))),
    )
    badge = np.repeat(badge_val[:, None], 3, 1)

    _set_face_or_loop_attr(me, "b_col", c["rgb"], lt)
    _set_face_or_loop_attr(me, "b_aux", aux, lt)
    _set_face_or_loop_attr(me, "b_hgt", hgt, lt)
    _set_face_or_loop_attr(me, "b_badge", badge, lt)
    if c["rail"].any():
        _set_face_or_loop_attr(me, "b_rail", np.repeat(c["rail"][:, None], 3, 1), lt)
    if c["tone"][:, 0].any():
        _set_face_or_loop_attr(me, "b_tone", c["tone"], lt)
    if cv.C.get("RECESS"):
        _set_face_or_loop_attr(me, "b_recess", np.repeat(c["recess"][:, None].astype(float), 3, 1), lt)

    if cv.C.get("UV_HOLD_MOVE"):
        cv.hold_move(car, shift)

    if "liner" not in me.attributes:
        me.attributes.new("liner", "BOOLEAN", "FACE")
    pv.damage_uv1(car, np.array(cv.ZN, object)[c["zone"]])
    u1 = np.empty(len(me.loops) * 2, dtype=np.float32)
    me.uv_layers["UV1"].data.foreach_get("uv", u1)
    u1 = u1.reshape(-1, 2)
    lp = np.repeat(c["pane"], lt)
    assert 0 <= cv.C.get("GLASS_SHADE", 0) <= 2, "GLASS_SHADE out of range"
    u1[lp >= 0, 0] += pv.GLASS_UV1_SHIFT + 2 * lp[lp >= 0] + pv.GLASS_TINT_U * cv.C.get("GLASS_SHADE", 0)
    me.uv_layers["UV1"].data.foreach_set("uv", u1.ravel())

    whole_blend = os.path.join(cv.TMP, "skf_whole.blend")
    bpy.ops.wm.save_as_mainfile(filepath=whole_blend)
    print("REBUILD skf_whole saved", whole_blend)
    return bpy.data.objects[pv.NAME]


def _open_or_build_whole(rebuild=False):
    whole_blend = os.path.join(cv.TMP, "skf_whole.blend")
    if rebuild:
        return _rebuild_whole_blend()
    if os.path.isfile(whole_blend):
        bpy.ops.wm.open_mainfile(filepath=whole_blend)
        return bpy.data.objects[pv.NAME]
    raise SystemExit(f"Missing {whole_blend}; build the vehicle first before exporting livery pack.")


def _bake_cache_digest(car, present_opt):
    me = car.data
    co = pv.mesh_co(car).astype(np.float32)
    lv = np.empty(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", lv)
    uv0 = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers["UV0"].data.foreach_get("uv", uv0)

    h = hashlib.sha256()
    hdr = {
        "skin_size": int(cv.SKIN),
        "uv_fill": bool(cv.C.get("UV_FILL")),
        "layers": sorted(present_opt),
    }
    if cv.C.get("UV_FILL_REACH") is not None:
        hdr["uv_fill_reach"] = float(cv.C["UV_FILL_REACH"])
    header = json.dumps(hdr, sort_keys=True).encode("utf-8")
    h.update(header)
    h.update(co.tobytes())
    h.update(lv.tobytes())
    h.update(uv0.tobytes())
    for attr_name in ("b_aux", "b_hgt", "b_badge", *sorted(present_opt)):
        if attr_name in me.color_attributes:
            h.update(attr_name.encode("utf-8"))
            h.update(_corner_rgb(me, attr_name).astype(np.float32).tobytes())
    whole_blend = os.path.join(cv.TMP, "skf_whole.blend")
    if os.path.isfile(whole_blend):
        h.update(_sha256_file(whole_blend).encode("ascii"))
    return h.hexdigest()


def _bake_or_load(car, use_cache=True):
    cache_path = os.path.join(cv.TMP, "livery_bake_cache.npz")
    co = pv.mesh_co(car)
    lo_ = co.min(0).astype(np.float32)
    hi_ = co.max(0).astype(np.float32)
    span = (hi_ - lo_).astype(np.float32)

    optional_attrs = ("b_rail", "b_tone", "b_recess", "b_col")
    me = car.data
    present_opt = [a for a in optional_attrs if a in me.color_attributes]
    input_digest = _bake_cache_digest(car, present_opt)

    if use_cache and os.path.isfile(cache_path):
        with np.load(cache_path) as z:
            need_keys = [a[2:] for a in present_opt]
            saved_digest = str(z["cache_digest"].item()) if "cache_digest" in z.files else None
            if saved_digest == input_digest and all(k in z.files for k in need_keys):
                print("CACHE load", cache_path)
                return {k: z[k] for k in z.files if k != "cache_digest"}
            reason = "digest mismatch" if saved_digest != input_digest else f"missing layers {need_keys}"
            print(f"CACHE stale ({reason}), rebaking")

    me.uv_layers.active = me.uv_layers["UV0"]
    me.uv_layers["UV0"].active_render = True

    lv = np.empty(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", lv)
    layers = {
        "aux": _corner_rgb(me, "b_aux"),
        "hgt": _corner_rgb(me, "b_hgt"),
        "badge": _corner_rgb(me, "b_badge"),
        "pos": (co[lv] - lo_) / span,
    }
    if "b_cov" not in me.color_attributes:
        # Ensure cov is baked even for cars without UV_FILL (roadster, roadster2)
        layers["cov"] = np.ones((len(me.polygons), 3), dtype=np.float32)
    for a in present_opt:
        layers[a[2:]] = _corner_rgb(me, a)

    drop_names = {"b_" + k for k in layers} | {"b_cov"}
    for attr_name in [a.name for a in me.color_attributes if a.name in drop_names]:
        me.color_attributes.remove(me.color_attributes[attr_name])

    b = cv.bake(car, layers, ao=True)
    data = {
        "pos": (b["pos"][::-1, :, :3] * span + lo_).astype(np.float32),
        "nrm": (b["nrm"][::-1, :, :3] * 2.0 - 1.0).astype(np.float32),
        "ao": b["ao"][::-1, :, 0].astype(np.float32),
        "aux": b["aux"][::-1, :, :3].astype(np.float32),
        "hgt": b["hgt"][::-1, :, 0].astype(np.float32),
        "badge": b["badge"][::-1, :, 0].astype(np.float32),
        "cov": (b["cov"][::-1, :, 0] > 0.5) if "cov" in b else np.ones(b["ao"].shape[:2], bool),
        "baked": (b["baked"][::-1, :, 0] > 0.5) if "baked" in b else (b["cov"][::-1, :, 0] > 0.5),
        "bbox_lo": lo_,
        "bbox_hi": hi_,
    }
    if "rail" in b:
        data["rail"] = b["rail"][::-1, :, 0].astype(np.float32)
    if "tone" in b:
        data["tone"] = b["tone"][::-1, :, :2].astype(np.float32)
    if "recess" in b:
        data["recess"] = b["recess"][::-1, :, 0].astype(np.float32)
    if "col" in b:
        data["col"] = b["col"][::-1, :, :3].astype(np.float32)

    data["cache_digest"] = np.array(input_digest)
    os.makedirs(cv.TMP, exist_ok=True)
    np.savez_compressed(cache_path, **data)
    print("CACHE saved", cache_path)
    return {k: v for k, v in data.items() if k != "cache_digest"}


def _fill_missing_paint(paint_base, baked_cov, pos, nrm, ao, hgt):
    H, W = paint_base.shape
    missing = paint_base & ~baked_cov
    n_miss = int(missing.sum())
    if n_miss == 0:
        return 0
    src = np.where(baked_cov, np.arange(H * W, dtype=np.int64).reshape(H, W), -1)
    todo = missing.copy()
    for _ in range(32):
        if not todo.any():
            break
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dy == 0 and dx == 0:
                    continue
                sh = np.full_like(src, -1)
                sh[max(dy, 0):H + min(dy, 0), max(dx, 0):W + min(dx, 0)] = \
                    src[max(-dy, 0):H + min(-dy, 0), max(-dx, 0):W + min(-dx, 0)]
                take = todo & (sh >= 0)
                if take.any():
                    src[take] = sh[take]
                    todo[take] = False
    filled = paint_base & ~baked_cov & (src >= 0)
    idx = src[filled]
    pos[filled] = pos.reshape(-1, 3)[idx]
    nrm[filled] = nrm.reshape(-1, 3)[idx]
    ao[filled] = ao.ravel()[idx]
    hgt[filled] = hgt.ravel()[idx]
    print(f"PACK fill_missing_paint: {n_miss} missing, {int(filled.sum())} filled, {int(todo.sum())} unfilled")
    return n_miss


def _reconstruct_face_info(car):
    """Reconstruct c={'paint', 'part', 'obj'} on skf_whole car via panel attr or tight skf_doors.blend match."""
    me = car.data
    n_poly = len(me.polygons)
    ls = np.empty(n_poly, np.int64)
    me.polygons.foreach_get("loop_start", ls)
    paint_face = _corner_rgb(me, "b_aux")[ls, 0] > 0.5
    mi = np.empty(n_poly, np.int64)
    me.polygons.foreach_get("material_index", mi)
    mat_names = np.array([m.name for m in me.materials], dtype=object)[mi]

    part_face = np.zeros(n_poly, np.int64)
    panel_parts = cv.C.get("PANEL_PARTS")
    if panel_parts and "panel" in me.attributes:
        p_attr = np.empty(n_poly, np.int32)
        me.attributes["panel"].data.foreach_get("value", p_attr)
        for pid, pname in panel_parts.items():
            if pname in cv.PARTS:
                part_face[p_attr == pid] = cv.PARTS.index(pname)
        return {"paint": paint_face, "part": part_face, "obj": mat_names}

    doors_blend = os.path.abspath(os.path.join(cv.TMP, "skf_doors.blend"))
    if os.path.isfile(doors_blend):
        rot = Matrix.Rotation(math.pi / 2, 4, "X")
        rot_np = np.array(rot.to_3x3(), dtype=np.float32)
        door_bvhs = []
        with bpy.data.libraries.load(doors_blend) as (src, dst):
            wanted = [nm for nm in pv.DOORS if nm in src.objects and nm in cv.PARTS]
            dst.objects = wanted
        for ob in dst.objects:
            if ob is None or ob.type != "MESH":
                continue
            dme = ob.data
            n_d = len(dme.polygons)
            if n_d == 0:
                continue
            dco = pv.mesh_co(ob)
            dco_zup = dco @ rot_np.T
            u1 = np.empty(len(dme.loops) * 2, dtype=np.float32)
            dme.uv_layers["UV1"].data.foreach_get("uv", u1)
            dls = np.empty(n_d, np.int64)
            dme.polygons.foreach_get("loop_start", dls)
            ext = u1[0::2][dls] >= -1.0
            polys = [p.vertices[:] for k, p in enumerate(dme.polygons) if ext[k]]
            if polys:
                dfn = [Vector(rot @ p.normal) for k, p in enumerate(dme.polygons) if ext[k]]
                bvh = BVHTree.FromPolygons([Vector(v) for v in dco_zup], polys)
                door_bvhs.append((cv.PARTS.index(ob.name), bvh, dfn))
        for ob in dst.objects:
            if ob is not None:
                bpy.data.objects.remove(ob, do_unlink=True)

        fc = pv.face_centres(car)
        fn = [p.normal for p in me.polygons]
        cand = np.flatnonzero(paint_face | (mat_names == "Trim"))
        for fi in cand:
            pt = Vector(fc[fi])
            n_cur = fn[fi]
            best_d = 1e-4
            best_p = 0
            for pidx, bvh, dfn in door_bvhs:
                _, _, fidx, dist = bvh.find_nearest(pt, best_d)
                if dist is not None and dist < best_d and n_cur.dot(dfn[fidx]) > 0.99:
                    best_d = dist
                    best_p = pidx
            part_face[fi] = best_p

    return {"paint": paint_face, "part": part_face, "obj": mat_names}


def _read_shift():
    gj = os.path.join(cv.TMP, "geometry.json")
    if os.path.isfile(gj):
        d = json.load(open(gj, encoding="utf-8"))
        return np.array([0.0, float(d.get("centre_y", 0.0)), float(d.get("zmid", 0.0))], dtype=np.float32)
    return np.zeros(3, dtype=np.float32)


def _compute_shade(car, data, paint_base, keep_mask, pos, nrm, ao, hgt, gink=None):
    nz = nrm[..., 2]
    lit = 0.55 + 0.45 * ao
    q_raw = (cv.PAINT_Q[0] + cv.PAINT_Q[1] * np.clip((nz + 0.3) / 1.2, 0.0, 1.0) + cv.PAINT_Q[2] * hgt) * lit
    pm = keep_mask.astype(np.float32)
    br = int(cv.C.get("PAINT_BLUR", 3))
    den = np.maximum(pv.box_blur(pv.box_blur(pm, br), br), 1e-6)
    qb = pv.box_blur(pv.box_blur(q_raw * pm, br), br) / den
    qb = np.where(keep_mask | (den > 0.05), qb, q_raw)

    pc, tg = zip(*cv.C.get("PAINT_TARGET", cv.PAINT_TARGET))
    ends = cv.C.get("PAINT_ENDS", cv.PAINT_ENDS)
    qk = qb[keep_mask]
    qp = qb[paint_base]
    anc = cv.C.get("PAINT_ANCHORS") or [qk.min(), *np.percentile(qk, pc), qk.max()]  # as convert.py's paint spread
    q_interp = np.interp(qp, anc, [ends[0], *tg, ends[1]])
    if "rail" in data:
        q_interp += (dict(cv.C.get("PAINT_TARGET", cv.PAINT_TARGET))[50] - q_interp) * data["rail"][paint_base]
    if "tone" in data:
        t0 = data["tone"][..., 0][paint_base]
        t1 = data["tone"][..., 1][paint_base]
        q_interp += (np.interp(t1 * 100.0, pc, tg) - q_interp) * t0

    q_map = np.zeros_like(qb)
    q_map[paint_base] = q_interp
    shade = np.clip((0.68 + 0.62 * q_map) * (0.82 + 0.18 * ao), 0.50, 1.20)

    # Apply car-specific shading (bottom-up coordinates are used inside convert helpers when comparing 2D arrays;
    # since pos/nrm/paint_base are all flipped together to top-down, spatial lookups on pos/nrm match 1-to-1).
    shift = _read_shift()
    face_info = None
    if cv.C.get("SEAM_SHADE") or cv.C.get("LIP_SHADE"):
        face_info = _reconstruct_face_info(car)

    if cv.C.get("SEAM_SHADE"):
        seam = cv.seam_shade(car, face_info, pos, paint_base)
        shade *= seam
    if cv.C.get("RECESS") and "recess" in data:
        rec = cv.recess(pos + shift, paint_base & (data["recess"] > 0.5))
        shade *= rec
    if gink is not None:
        shade *= gink
    elif cv.C.get("GROOVE_INK") and "col" in data:
        gink, _ = cv.groove_ink(pos + shift, paint_base, data["col"])
        shade *= gink
    if cv.C.get("LIP_SHADE"):
        lips = cv.lip_shade(car, face_info, pos, paint_base, nrm)
        shade *= lips

    shade = np.clip(shade, 0.0, SHADE_SCALE)
    shade_u8 = np.where(paint_base, np.round(np.clip(shade / SHADE_SCALE, 0.0, 1.0) * 255.0).astype(np.uint8), 0)
    return shade_u8


def _project_coords(view_id, pts, cx, cy, cz, px_per_grid, view_specs):
    x, y, z = pts[..., 0], pts[..., 1], pts[..., 2]
    spec = view_specs[view_id]
    w, h = float(spec["width"]), float(spec["height"])
    if view_id == 0:
        u = 0.5 + (cy - y) * px_per_grid / w
        v = 0.5 + (cz - z) * px_per_grid / h
    elif view_id == 1:
        u = 0.5 + (y - cy) * px_per_grid / w
        v = 0.5 + (cz - z) * px_per_grid / h
    elif view_id == 2:
        u = 0.5 + (x - cx) * px_per_grid / w
        v = 0.5 + (cy - y) * px_per_grid / h
    elif view_id == 3:
        u = 0.5 + (cx - x) * px_per_grid / w
        v = 0.5 + (cz - z) * px_per_grid / h
    elif view_id == 4:
        u = 0.5 + (x - cx) * px_per_grid / w
        v = 0.5 + (cz - z) * px_per_grid / h
    else:
        raise ValueError(view_id)
    return u, v


def _encode_lut(skin_size, v0, v1_eff, w1_u8, u0, vv0, u1, vv1):
    n_pix = len(v0)
    u0_q = np.round(np.clip(u0, 0.0, 1.0) * 65535.0).astype(np.uint16)
    v0_q = np.round(np.clip(vv0, 0.0, 1.0) * 65535.0).astype(np.uint16)
    u1_q = np.round(np.clip(u1, 0.0, 1.0) * 65535.0).astype(np.uint16)
    v1_q = np.round(np.clip(vv1, 0.0, 1.0) * 65535.0).astype(np.uint16)

    def delta_u8(arr):
        a = arr.astype(np.uint8)
        d = np.empty_like(a)
        d[0] = a[0]
        d[1:] = (a[1:] - a[:-1]) & 0xFF
        return d

    v0v1 = (v0 & 0x07) | ((v1_eff & 0x07) << 4)
    planes = [
        v0v1,
        w1_u8,
        delta_u8((u0_q >> 8) & 0xFF),
        delta_u8(u0_q & 0xFF),
        delta_u8((v0_q >> 8) & 0xFF),
        delta_u8(v0_q & 0xFF),
        delta_u8((u1_q >> 8) & 0xFF),
        delta_u8(u1_q & 0xFF),
        delta_u8((v1_q >> 8) & 0xFF),
        delta_u8(v1_q & 0xFF),
    ]
    raw = b"".join(pl.tobytes() for pl in planes)
    comp = zlib.compress(raw, level=9)
    header = struct.pack("<4sIIIII", b"TLUT", 1, skin_size, skin_size, n_pix, 1)
    return header + comp


def _build_lut(paint_base, pos, nrm, cx, cy, cz, px_per_grid, view_specs):
    ys, xs = np.nonzero(paint_base)
    n_pix = len(ys)
    p = pos[ys, xs]
    n = nrm[ys, xs]
    n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-8)

    scores = np.stack([-n[:, 0], n[:, 0], n[:, 2], n[:, 1], -n[:, 1]], axis=1)
    order = np.argsort(-scores, axis=1)
    v0 = order[:, 0].astype(np.uint8)
    v1 = order[:, 1].astype(np.uint8)
    s0 = scores[np.arange(n_pix), v0]
    s1 = scores[np.arange(n_pix), v1]

    neg = s0 <= 0.0
    if neg.any():
        sc_no_top = scores[neg].copy()
        sc_no_top[:, 2] = -1e9
        v0[neg] = np.argmax(sc_no_top, axis=1).astype(np.uint8)
        s0[neg] = sc_no_top[np.arange(neg.sum()), v0[neg]]
        s1[neg] = -1e9

    a0 = np.maximum(0.0, s0 - BLEND_THRESHOLD) ** 3
    a1 = np.maximum(0.0, s1 - BLEND_THRESHOLD) ** 3
    denom = a0 + a1
    w1_f = np.where((~neg) & (a1 > 0.0) & (denom > 1e-12), a1 / np.maximum(denom, 1e-12), 0.0)
    w1_u8 = np.round(np.clip(w1_f, 0.0, 1.0) * 255.0).astype(np.uint8)
    v1_eff = np.where(w1_u8 > 0, v1, np.uint8(7))

    u0 = np.empty(n_pix, dtype=np.float32)
    vv0 = np.empty(n_pix, dtype=np.float32)
    u1 = np.zeros(n_pix, dtype=np.float32)
    vv1 = np.zeros(n_pix, dtype=np.float32)
    for vid in range(5):
        m0 = v0 == vid
        if m0.any():
            u0[m0], vv0[m0] = _project_coords(vid, p[m0], cx, cy, cz, px_per_grid, view_specs)
        m1 = v1_eff == vid
        if m1.any():
            u1[m1], vv1[m1] = _project_coords(vid, p[m1], cx, cy, cz, px_per_grid, view_specs)

    return _encode_lut(paint_base.shape[0], v0, v1_eff, w1_u8, u0, vv0, u1, vv1)


def _render_templates(car, out_dir, cx, cy, cz, px_per_grid, view_specs, vehicle_name,
                      is_paint_tri, is_glass_tri, keep_tri, tri_mat):
    me = car.data
    me.calc_loop_triangles()
    n_tris = len(me.loop_triangles)
    tl = np.empty(n_tris * 3, np.int64)
    me.loop_triangles.foreach_get("loops", tl)
    tl = tl.reshape(-1, 3)
    lv = np.empty(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", lv)
    tv = lv[tl]

    co = pv.mesh_co(car)
    p0, p1, p2 = co[tv[:, 0]], co[tv[:, 1]], co[tv[:, 2]]
    fn = np.cross(p1 - p0, p2 - p0)
    fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)

    edges = np.concatenate([tv[:, [0, 1]], tv[:, [1, 2]], tv[:, [2, 0]]], axis=0)
    edge_tri = np.tile(np.arange(n_tris), 3)
    valid_e = keep_tri[edge_tri]
    edges = edges[valid_e]
    edge_tri = edge_tri[valid_e]
    se = np.sort(edges, axis=1)
    order = np.lexsort((se[:, 1], se[:, 0]))
    se_s = se[order]
    et_s = edge_tri[order]

    _, start_idx, counts = np.unique(se_s, axis=0, return_index=True, return_counts=True)
    open_edges = se_s[start_idx[counts == 1]]
    open_tris = et_s[start_idx[counts == 1]]

    pair_mask = counts == 2
    pair_i0 = start_idx[pair_mask]
    pair_i1 = pair_i0 + 1
    t_a, t_b = et_s[pair_i0], et_s[pair_i1]
    e_pair = se_s[pair_i0]

    dot_ab = (fn[t_a] * fn[t_b]).sum(1)
    mat_diff = tri_mat[t_a] != tri_mat[t_b]
    paint_diff = is_paint_tri[t_a] != is_paint_tri[t_b]
    glass_diff = is_glass_tri[t_a] != is_glass_tri[t_b]
    crease = dot_ab < math.cos(math.radians(28.0))

    tri_cat = np.where(is_paint_tri, 1, np.where(is_glass_tri, 2, 3))
    cat_rgb = np.array([
        [0, 0, 0, 0],
        [220, 226, 232, 235],
        [139, 180, 214, 215],
        [82, 88, 96, 235],
    ], dtype=np.uint8)

    cam_dir = [
        np.array([-1.0, 0.0, 0.0]),
        np.array([ 1.0, 0.0, 0.0]),
        np.array([ 0.0, 0.0, 1.0]),
        np.array([ 0.0, 1.0, 0.0]),
        np.array([ 0.0,-1.0, 0.0]),
    ]

    for spec in view_specs:
        vid = spec["id"]
        W, H = spec["width"], spec["height"]
        fwd = cam_dir[vid]

        u_v, v_v = _project_coords(vid, co, cx, cy, cz, px_per_grid, view_specs)
        px_v = u_v * (W - 1)
        py_v = v_v * (H - 1)
        depth_v = co @ fwd

        facing = (fn @ fwd) > 0.02
        vis_idx = np.flatnonzero(keep_tri & facing)

        zbuf = np.full((H, W), -1e9, dtype=np.float32)
        cbuf = np.zeros((H, W), dtype=np.uint8)

        for ti in vis_idx:
            i0, i1, i2 = tv[ti]
            x0, y0, z0 = px_v[i0], py_v[i0], depth_v[i0]
            x1, y1, z1 = px_v[i1], py_v[i1], depth_v[i1]
            x2, y2, z2 = px_v[i2], py_v[i2], depth_v[i2]
            xmin = max(0, int(math.floor(min(x0, x1, x2))))
            xmax = min(W - 1, int(math.ceil(max(x0, x1, x2))))
            ymin = max(0, int(math.floor(min(y0, y1, y2))))
            ymax = min(H - 1, int(math.ceil(max(y0, y1, y2))))
            if xmin > xmax or ymin > ymax:
                continue
            den = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
            if abs(den) < 1e-6:
                continue
            gx = np.arange(xmin, xmax + 1, dtype=np.float32)[None, :]
            gy = np.arange(ymin, ymax + 1, dtype=np.float32)[:, None]
            w1 = ((gx - x0) * (y2 - y0) - (x2 - x0) * (gy - y0)) / den
            w2 = ((x1 - x0) * (gy - y0) - (gx - x0) * (y1 - y0)) / den
            w0 = 1.0 - w1 - w2
            inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
            if not inside.any():
                continue
            zz = w0 * z0 + w1 * z1 + w2 * z2
            sub_z = zbuf[ymin:ymax + 1, xmin:xmax + 1]
            hit = inside & (zz > sub_z)
            if hit.any():
                sub_z[hit] = zz[hit]
                cbuf[ymin:ymax + 1, xmin:xmax + 1][hit] = tri_cat[ti]

        rgba = cat_rgb[cbuf].copy()

        def draw_line(x0, y0, x1, y1, color, width):
            dx, dy = x1 - x0, y1 - y0
            steps = max(1, int(math.ceil(max(abs(dx), abs(dy)))))
            ts = np.linspace(0.0, 1.0, steps + 1)
            xs = np.round(x0 + dx * ts).astype(int)
            ys = np.round(y0 + dy * ts).astype(int)
            offs = [(0, 0)] if width <= 1 else [(0, 0), (1, 0), (0, 1), (-1, 0), (0, -1)]
            for ox, oy in offs:
                px = np.clip(xs + ox, 0, W - 1)
                py = np.clip(ys + oy, 0, H - 1)
                rgba[py, px] = color

        def draw_edges(edge_arr, color, width, bias=0.025):
            if len(edge_arr) == 0:
                return
            a, b = edge_arr[:, 0], edge_arr[:, 1]
            xm = 0.5 * (px_v[a] + px_v[b])
            ym = 0.5 * (py_v[a] + py_v[b])
            zm = 0.5 * (depth_v[a] + depth_v[b])
            ix = np.clip(np.round(xm).astype(int), 0, W - 1)
            iy = np.clip(np.round(ym).astype(int), 0, H - 1)
            vis = zm >= (zbuf[iy, ix] - bias)
            for k in np.flatnonzero(vis):
                draw_line(float(px_v[a[k]]), float(py_v[a[k]]), float(px_v[b[k]]), float(py_v[b[k]]), color, width)

        draw_edges(e_pair[crease & ~glass_diff & ~paint_diff & ~mat_diff], (95, 102, 112, 220), 1)
        draw_edges(e_pair[glass_diff], (28, 92, 145, 255), 2)
        draw_edges(e_pair[(paint_diff | mat_diff) & ~glass_diff], (25, 28, 32, 255), 2)
        draw_edges(open_edges[facing[open_tris]], (16, 18, 22, 255), 2, bias=0.04)

        rgba[12:44, 16:W - 16] = (20, 24, 30, 200)
        _draw_text(rgba, 28, 20, f"{spec['label']}  |  {vehicle_name} ({W}x{H})", (235, 242, 248, 255), scale=2)

        out_path = os.path.join(out_dir, f"template_{spec['name']}.png")
        _write_png(out_path, rgba)
        print("TEMPLATE", out_path)


_FONT_5X7 = {
    "A": ("01110", "10001", "10001", "11111", "10001", "10001", "10001"),
    "B": ("11110", "10001", "10001", "11110", "10001", "10001", "11110"),
    "C": ("01110", "10001", "10000", "10000", "10000", "10001", "01110"),
    "D": ("11110", "10001", "10001", "10001", "10001", "10001", "11110"),
    "E": ("11111", "10000", "10000", "11110", "10000", "10000", "11111"),
    "F": ("11111", "10000", "10000", "11110", "10000", "10000", "10000"),
    "G": ("01110", "10001", "10000", "10111", "10001", "10001", "01110"),
    "H": ("10001", "10001", "10001", "11111", "10001", "10001", "10001"),
    "I": ("01110", "00100", "00100", "00100", "00100", "00100", "01110"),
    "K": ("10001", "10010", "10100", "11000", "10100", "10010", "10001"),
    "L": ("10000", "10000", "10000", "10000", "10000", "10000", "11111"),
    "M": ("10001", "11011", "10101", "10101", "10001", "10001", "10001"),
    "N": ("10001", "11001", "10101", "10011", "10001", "10001", "10001"),
    "O": ("01110", "10001", "10001", "10001", "10001", "10001", "01110"),
    "P": ("11110", "10001", "10001", "11110", "10000", "10000", "10000"),
    "R": ("11110", "10001", "10001", "11110", "10100", "10010", "10001"),
    "S": ("01111", "10000", "10000", "01110", "00001", "00001", "11110"),
    "T": ("11111", "00100", "00100", "00100", "00100", "00100", "00100"),
    "U": ("10001", "10001", "10001", "10001", "10001", "10001", "01110"),
    "V": ("10001", "10001", "10001", "10001", "10001", "01010", "00100"),
    "W": ("10001", "10001", "10001", "10101", "10101", "11011", "10001"),
    "X": ("10001", "10001", "01010", "00100", "01010", "10001", "10001"),
    "Y": ("10001", "10001", "01010", "00100", "00100", "00100", "00100"),
    "0": ("01110", "10001", "10011", "10101", "11001", "10001", "01110"),
    "1": ("00100", "01100", "00100", "00100", "00100", "00100", "01110"),
    "2": ("01110", "10001", "00001", "00110", "01000", "10000", "11111"),
    "3": ("11110", "00001", "00001", "01110", "00001", "00001", "11110"),
    "4": ("00010", "00110", "01010", "10010", "11111", "00010", "00010"),
    "5": ("11111", "10000", "11110", "00001", "00001", "10001", "01110"),
    "6": ("01110", "10000", "10000", "11110", "10001", "10001", "01110"),
    "7": ("11111", "00001", "00010", "00100", "01000", "01000", "01000"),
    "8": ("01110", "10001", "10001", "01110", "10001", "10001", "01110"),
    "9": ("01110", "10001", "10001", "01111", "00001", "00001", "01110"),
    "|": ("00100", "00100", "00100", "00100", "00100", "00100", "00100"),
    "-": ("00000", "00000", "00000", "11111", "00000", "00000", "00000"),
    "<": ("00010", "00100", "01000", "10000", "01000", "00100", "00010"),
    ">": ("01000", "00100", "00010", "00001", "00010", "00100", "01000"),
    "/": ("00001", "00010", "00010", "00100", "01000", "01000", "10000"),
    "(": ("00010", "00100", "01000", "01000", "01000", "00100", "00010"),
    ")": ("01000", "00100", "00010", "00010", "00010", "00100", "01000"),
    "_": ("00000", "00000", "00000", "00000", "00000", "00000", "11111"),
    " ": ("00000", "00000", "00000", "00000", "00000", "00000", "00000"),
}


def _draw_text(rgba, x, y, text, color, scale=2):
    H, W = rgba.shape[:2]
    cx = x
    for ch in text:
        g = _FONT_5X7.get(ch.upper(), _FONT_5X7[" "])
        for ry, row in enumerate(g):
            for rx, bit in enumerate(row):
                if bit == "1":
                    y0 = y + ry * scale
                    x0 = cx + rx * scale
                    if 0 <= y0 < H and 0 <= x0 < W:
                        rgba[y0:min(H, y0 + scale), x0:min(W, x0 + scale)] = color
        cx += 6 * scale


def _write_png(path, arr):
    if arr.ndim == 2:
        h, w = arr.shape
        color_type = 0
        raw_rows = b"".join(b"\x00" + arr[r].tobytes() for r in range(h))
    else:
        h, w, c = arr.shape
        assert c == 4
        color_type = 6
        raw_rows = b"".join(b"\x00" + arr[r].tobytes() for r in range(h))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, color_type, 0, 0, 0)
    idat = zlib.compress(raw_rows, level=6)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", ihdr))
        f.write(chunk(b"IDAT", idat))
        f.write(chunk(b"IEND", b""))


def _sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            b = f.read(65536)
            if not b:
                break
            h.update(b)
    return h.hexdigest()


def _load_packs_json():
    if not os.path.isfile(PACKS_JSON):
        return []
    with open(PACKS_JSON, encoding="utf-8") as f:
        return json.load(f)


def _sources(veh_dir, name, base_skin_path):
    """What a pack is baked from: the body, its doors (the same texture) and the factory skin under the paint.
    scripts/livery_check.py fails when one of them changes until the pack is exported again."""
    paths = [os.path.join(veh_dir, f"{name}.fbx"), os.path.join(veh_dir, f"{name}_Doors.fbx"), base_skin_path]
    return {os.path.relpath(p, REPO).replace(os.sep, "/"): _sha256_file(p) for p in paths if os.path.isfile(p)}


def _update_packs_json(car_id, vehicle, uv_rev_arg, uvhash, sources, reset_uvhash=False):
    entries = _load_packs_json()
    by_car = {e["car"]: e for e in entries}
    prev = by_car.get(car_id)

    if uv_rev_arg is not None:
        uv_rev = int(uv_rev_arg)
    elif prev is not None:
        uv_rev = int(prev["uv"])
    else:
        uv_rev = 1

    if not reset_uvhash and prev is not None and prev["uvhash"] != uvhash and uv_rev <= int(prev["uv"]):
        raise SystemExit(
            f"ABORT {car_id}: uvhash changed ({prev['uvhash']} -> {uvhash}) while uv stayed at {uv_rev}. "
            f"If {os.path.join(cv.TMP, 'skf_whole.blend')} was built before the current MOD FBX (e.g. the car was "
            f"rebuilt in another worktree), rerun with --rebuild-whole first; bump --uv {int(prev['uv']) + 1} only "
            f"for a deliberate UV change."
        )

    by_car[car_id] = {
        "car": car_id,
        "vehicle": vehicle,
        "uv": uv_rev,
        "uvhash": uvhash,
        "sources": sources,
    }
    ordered = [by_car[k] for k in sorted(by_car)]
    with open(PACKS_JSON, "w", encoding="utf-8", newline="\n") as f:
        json.dump(ordered, f, indent=2)
        f.write("\n")
    print("PACKS.JSON updated:", car_id, "uv=", uv_rev, "uvhash=", uvhash)
    return uv_rev


def _export_skf_car(car_id, out_dir, args):
    car = _open_or_build_whole(rebuild=args.rebuild_whole)
    data = _bake_or_load(car, use_cache=(not args.no_cache) and (not args.rebuild_whole))

    default_paint = pv.PAINTS[0][0]
    base_skin_path = os.path.join(pv.TEX_DIR, f"{pv.NAME}_{default_paint}.png")
    b_img = bpy.data.images.load(base_skin_path)
    base_rgba = np.round(np.clip(pv.img_np(b_img)[::-1], 0.0, 1.0) * 255.0).astype(np.uint8)
    bpy.data.images.remove(b_img)
    paint_base = base_rgba[..., 3] < 255

    bake_paint = data["aux"][..., 0] > 0.5
    gink = None
    eff_bake_paint = bake_paint
    if cv.C.get("GROOVE_INK") and "col" in data:
        shift = _read_shift()
        gink, gfill = cv.groove_ink(data["pos"] + shift, bake_paint, data["col"])
        eff_bake_paint = bake_paint | gfill

    badge_mask = data["badge"] > 0.25
    badge_overlap = int((paint_base & badge_mask).sum())
    if badge_overlap > 0:
        print(f"BADGE WARNING {car_id}: excluded {badge_overlap} badge texels from paint_mask")
        paint_base = paint_base & ~badge_mask
    else:
        print(f"BADGE CHECK {car_id}: 0 badge/emblem texels in paint_mask")

    overlap = int((paint_base & eff_bake_paint).sum())
    print(f"PAINT CHECK {car_id}: base={int(paint_base.sum())}, bake={int(eff_bake_paint.sum())}, "
          f"overlap={overlap} ({100.0 * overlap / max(int(paint_base.sum()), 1):.3f}%)")

    pos = data["pos"].copy()
    nrm = data["nrm"].copy()
    ao = data["ao"].copy()
    hgt = data["hgt"].copy()
    _fill_missing_paint(paint_base, data["cov"] & eff_bake_paint, pos, nrm, ao, hgt)

    q_keep_mask = paint_base & data["baked"] & bake_paint
    keep_mask = paint_base & data["baked"] & eff_bake_paint
    paint_mask_u8 = np.where(keep_mask, 255, np.where(paint_base, 128, 0)).astype(np.uint8)
    shade_u8 = _compute_shade(car, data, paint_base, q_keep_mask, pos, nrm, ao, hgt, gink=gink)

    lo_, hi_ = data["bbox_lo"], data["bbox_hi"]
    span = hi_ - lo_
    cx, cy, cz = (float((lo_[i] + hi_[i]) * 0.5) for i in range(3))
    px_per_grid, view_specs = _compute_view_specs(car_id, span)
    lut_bytes = _build_lut(paint_base, pos, nrm, cx, cy, cz, px_per_grid, view_specs)

    uvhash = hashlib.sha256((paint_mask_u8 > 0).astype(np.uint8).tobytes() + lut_bytes).hexdigest()[:16]
    sources = _sources(pv.VEH_DIR, pv.NAME, base_skin_path)

    if args.no_update_packs:
        uv_rev = int(args.uv or 1)
    else:
        uv_rev = _update_packs_json(car_id, pv.NAME, args.uv, uvhash, sources, reset_uvhash=args.reset_uvhash)

    shutil.copyfile(base_skin_path, os.path.join(out_dir, "base.png"))
    _write_png(os.path.join(out_dir, "paint_mask.png"), paint_mask_u8)
    _write_png(os.path.join(out_dir, "shade.png"), shade_u8)
    with open(os.path.join(out_dir, "lut.bin"), "wb") as f:
        f.write(lut_bytes)

    me = car.data
    me.calc_loop_triangles()
    n_tris = len(me.loop_triangles)
    tl = np.empty(n_tris * 3, np.int64)
    me.loop_triangles.foreach_get("loops", tl)
    tl = tl.reshape(-1, 3)
    tp = np.empty(n_tris, np.int64)
    me.loop_triangles.foreach_get("polygon_index", tp)
    uv1 = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers["UV1"].data.foreach_get("uv", uv1)
    uv1_u = uv1.reshape(-1, 2)[tl[:, 0], 0]
    aux = _corner_rgb(me, "b_aux")[tl[:, 0]]
    is_paint_tri = aux[:, 0] > 0.5
    is_glass_tri = uv1_u > 1.5
    is_cabin_tri = uv1_u < -1.0
    is_bed_tri = uv1_u < -11.5
    keep_tri = ~is_cabin_tri | is_bed_tri
    mi = np.empty(len(me.polygons), np.int64)
    me.polygons.foreach_get("material_index", mi)
    tri_mat = mi[tp]

    _render_templates(car, out_dir, cx, cy, cz, px_per_grid, view_specs, pv.NAME,
                      is_paint_tri, is_glass_tri, keep_tri, tri_mat)

    base_alpha = int(np.median(base_rgba[..., 3][paint_base]))
    alpha_to_finish = {254: "gloss", 253: "stainless", 252: "matte", 251: "soft", 250: "soft2"}
    default_finish = alpha_to_finish.get(base_alpha, "matte")
    first_id = "stainless" if car_id == "cybertruck" else default_paint
    base_colors = [{"id": first_id, "label": f"{default_paint} (Original Base)", "rgb": None}] + BASE_COLORS_COMMON

    meta = {
        "formatVersion": 1,
        "car": car_id,
        "vehicle": pv.NAME,
        "scriptName": f"Base.{pv.NAME}",
        "displayName": DISPLAY_NAMES.get(car_id, pv.NAME),
        "uv": uv_rev,
        "uvhash": uvhash,
        "uvHash": uvhash,
        "skinSize": 2048,
        "shadeScale": SHADE_SCALE,
        "paintPixelCount": int(paint_base.sum()),
        "keepPixelCount": int(keep_mask.sum()),
        "pxPerGrid": px_per_grid,
        "views": view_specs,
        "finishes": FINISHES_CAR,
        "defaultFinish": default_finish,
        "baseColors": base_colors,
        "files": {
            "base": "base.png",
            "paintMask": "paint_mask.png",
            "shade": "shade.png",
            "lut": "lut.bin",
            "templates": {s["name"]: f"template_{s['name']}.png" for s in view_specs},
        },
    }
    with open(os.path.join(out_dir, "meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2)
    print("PACK DONE:", car_id, out_dir, "paintPixels=", meta["paintPixelCount"], "lutBytes=", len(lut_bytes))


def _load_semi_trailer_module(car_id):
    """Load scripts/blender/semi_trailer/build.py helpers without executing its top-level MOD/ export block."""
    build_path = os.path.join(TRAILER_DIR, "build.py")
    with open(build_path, encoding="utf-8") as f:
        src = f.read()
    marker = "\nbpy.ops.wm.read_factory_settings("
    idx = src.find(marker)
    if idx < 0:
        raise RuntimeError(f"Expected main build marker not found in {build_path}")
    mod = types.ModuleType("semi_trailer_build_defs")
    mod.__file__ = build_path
    mod.TRAILER = TRAILER_KEYS[car_id]
    exec(compile(src[:idx], build_path, "exec"), mod.__dict__)
    return mod


def _export_semi_trailer(car_id, out_dir, args):
    st = _load_semi_trailer_module(car_id)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob = st.trailer_body()
    # the templates are drawn from this mesh, the game and the 3D view take the FBX: stop when it is another trailer's or
    # another shape (a changed UV alone does not show here: run build.py after any change to it). The doors are a file
    # of their own there and shut in the mesh here
    ob.data.calc_loop_triangles()
    game = []
    for name in (st.NAME, f"{st.NAME}_Doors"):
        bpy.ops.import_scene.fbx(filepath=os.path.join(st.VEH_DIR, f"{name}.fbx"))
        game += bpy.context.selected_objects
    for o in game:
        if o.type == "MESH":
            o.data.calc_loop_triangles()
    mine = len(ob.data.loop_triangles)
    theirs = sum(len(o.data.loop_triangles) for o in game if o.type == "MESH")
    assert mine == theirs, f"{st.NAME}: {mine} triangles here, {theirs} in the game's FBX files (run build.py again)"
    for o in game:
        bpy.data.objects.remove(o)

    base_skin_path = os.path.join(st.TEX_DIR, f"{st.NAME}.png")
    b_img = bpy.data.images.load(base_skin_path)
    base_rgba = np.round(np.clip(pv.img_np(b_img)[::-1], 0.0, 1.0) * 255.0).astype(np.uint8)
    bpy.data.images.remove(b_img)
    skin_size = int(base_rgba.shape[0])
    assert base_rgba.shape[0] == base_rgba.shape[1], f"Non-square trailer skin: {base_rgba.shape}"

    co = pv.mesh_co(ob)
    lo_, hi_ = co.min(0).astype(np.float32), co.max(0).astype(np.float32)
    span = hi_ - lo_
    cx, cy, cz = (float((lo_[i] + hi_[i]) * 0.5) for i in range(3))
    px_per_grid, view_specs = _compute_view_specs(car_id, span)

    # Mark paintable regions on top-down image matching build.py's region(skin_size, rect, pad)
    paint_mask = np.zeros((skin_size, skin_size), dtype=np.uint8)
    island_id = np.full((skin_size, skin_size), -1, dtype=np.int8)
    island_u = np.zeros((skin_size, skin_size), dtype=np.float32)
    island_v = np.zeros((skin_size, skin_size), dtype=np.float32)

    islands = [
        (0, st.SIDE_L_UV),  # left wall (x < 0)
        (1, st.SIDE_R_UV),  # right wall (x > 0)
        (2, st.ROOF_UV),    # top
        (3, st.FRONT_UV),   # front
        (4, st.REAR_UV),    # rear
    ]
    pad = getattr(st, "SKIN_PAD", round(6 * skin_size / 1024))
    for vid, rect in islands:
        sl_bu, (uu, vv) = st.region(skin_size, rect, pad=pad)
        r0_bu = sl_bu[0].start
        r1_bu = sl_bu[0].stop
        c0 = sl_bu[1].start
        c1 = sl_bu[1].stop
        # Convert bottom-up row slice to top-down slice (row_td = skin_size - 1 - row_bu)
        r_td0 = skin_size - r1_bu
        r_td1 = skin_size - r0_bu
        uu_td = uu[::-1, :]
        vv_td = vv[::-1, :]
        paint_mask[r_td0:r_td1, c0:c1] = 255
        island_id[r_td0:r_td1, c0:c1] = vid
        island_u[r_td0:r_td1, c0:c1] = uu_td
        island_v[r_td0:r_td1, c0:c1] = vv_td

    # Exclude Viewpoint corners (CABIN_UV0_RGB in build.py) and swatch area (SW_U0)
    corner_px = getattr(st, "CORNER_PX", 12)
    for rs in (slice(0, corner_px), slice(skin_size - corner_px, skin_size)):
        for cs in (slice(0, corner_px), slice(skin_size - corner_px, skin_size)):
            paint_mask[rs, cs] = 0
    sw_c0 = int(st.SW_U0 * skin_size)
    sw_r_max_bu = int(math.ceil((st.SW_V0 + 3 * st.SW_CELL) * skin_size)) + max(2, round(2 * skin_size / 1024))
    paint_mask[skin_size - sw_r_max_bu:skin_size, sw_c0:skin_size] = 0

    paint_bool = paint_mask > 0
    print(f"PAINT CHECK {car_id}: paintPixels={int(paint_bool.sum())}")

    # Shade map derived from original base texture luminance relative to nominal paint albedo
    coat_lum = float(np.mean(st.SWATCH[st.COAT]))
    roof_lum = float(np.mean(st.ROOF_RGB))
    lum = (base_rgba[..., :3].astype(np.float32) / 255.0).mean(axis=-1)
    ref_lum = np.where(island_id == 2, roof_lum, coat_lum)
    shade = np.clip(lum / np.maximum(ref_lum, 1e-4), 0.15, SHADE_SCALE)
    shade_u8 = np.where(paint_bool, np.round(np.clip(shade / SHADE_SCALE, 0.0, 1.0) * 255.0).astype(np.uint8), 0)

    # Build exact analytical LUT per paint pixel
    ys, xs = np.nonzero(paint_bool)
    ids = island_id[ys, xs]
    iu = island_u[ys, xs]
    iv = island_v[ys, xs]
    n_pix = len(ys)
    pts = np.zeros((n_pix, 3), dtype=np.float32)

    m_side_l = ids == 0
    if m_side_l.any():
        d = iu[m_side_l] * st.TL
        z = st.T_FLOOR + iv[m_side_l] * (st.TH - st.T_FLOOR)
        pts[m_side_l, 0] = -st.g(st.TW / 2)
        pts[m_side_l, 1] = st.g(st.TL / 2 - d)
        pts[m_side_l, 2] = st.g(z)

    m_side_r = ids == 1
    if m_side_r.any():
        d = iu[m_side_r] * st.TL
        z = st.T_FLOOR + iv[m_side_r] * (st.TH - st.T_FLOOR)
        pts[m_side_r, 0] = st.g(st.TW / 2)
        pts[m_side_r, 1] = st.g(st.TL / 2 - d)
        pts[m_side_r, 2] = st.g(z)

    m_roof = ids == 2
    if m_roof.any():
        d = iu[m_roof] * st.TL
        x = -st.TW / 2 + iv[m_roof] * st.TW
        pts[m_roof, 0] = st.g(x)
        pts[m_roof, 1] = st.g(st.TL / 2 - d)
        pts[m_roof, 2] = st.g(st.TH)

    m_front = ids == 3
    if m_front.any():
        x = -st.TW / 2 + iu[m_front] * st.TW
        z = st.T_FLOOR + iv[m_front] * (st.TH - st.T_FLOOR)
        pts[m_front, 0] = st.g(x)
        pts[m_front, 1] = st.g(st.TL / 2)
        pts[m_front, 2] = st.g(z)

    m_rear = ids == 4
    if m_rear.any():
        x = st.TW / 2 - iu[m_rear] * st.TW  # matches build.py:92 (-x + TW/2)/TW
        z = st.T_FLOOR + iv[m_rear] * (st.TH - st.T_FLOOR)
        pts[m_rear, 0] = st.g(x)
        pts[m_rear, 1] = -st.g(st.TL / 2)
        pts[m_rear, 2] = st.g(z)

    v0 = ids.astype(np.uint8)
    v1_eff = np.full(n_pix, 7, dtype=np.uint8)
    w1_u8 = np.zeros(n_pix, dtype=np.uint8)
    u0 = np.zeros(n_pix, dtype=np.float32)
    vv0 = np.zeros(n_pix, dtype=np.float32)
    u1 = np.zeros(n_pix, dtype=np.float32)
    vv1 = np.zeros(n_pix, dtype=np.float32)
    for vid in (0, 1, 2, 3, 4):
        m = v0 == vid
        if m.any():
            u0[m], vv0[m] = _project_coords(vid, pts[m], cx, cy, cz, px_per_grid, view_specs)

    lut_bytes = _encode_lut(skin_size, v0, v1_eff, w1_u8, u0, vv0, u1, vv1)
    uvhash = hashlib.sha256(paint_bool.astype(np.uint8).tobytes() + lut_bytes).hexdigest()[:16]

    sources = _sources(st.VEH_DIR, st.NAME, base_skin_path)

    if args.no_update_packs:
        uv_rev = int(args.uv or 1)
    else:
        uv_rev = _update_packs_json(car_id, st.NAME, args.uv, uvhash, sources, reset_uvhash=args.reset_uvhash)

    shutil.copyfile(base_skin_path, os.path.join(out_dir, "base.png"))
    _write_png(os.path.join(out_dir, "paint_mask.png"), paint_mask)
    _write_png(os.path.join(out_dir, "shade.png"), shade_u8)
    with open(os.path.join(out_dir, "lut.bin"), "wb") as f:
        f.write(lut_bytes)

    # Render wireframe/silhouette templates from the generated trailer mesh
    me = ob.data
    me.calc_loop_triangles()
    n_tris = len(me.loop_triangles)
    tl = np.empty(n_tris * 3, np.int64)
    me.loop_triangles.foreach_get("loops", tl)
    tl = tl.reshape(-1, 3)
    uv0 = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers["UV0"].data.foreach_get("uv", uv0)
    uv0_c = uv0.reshape(-1, 2)[tl[:, 0]]
    is_paint_tri = (
        ((uv0_c[:, 0] >= st.SIDE_L_UV[0][0] - 0.01) & (uv0_c[:, 0] <= st.SIDE_L_UV[0][1] + 0.01) &
         (uv0_c[:, 1] >= st.SIDE_L_UV[1][0] - 0.01) & (uv0_c[:, 1] <= st.SIDE_L_UV[1][1] + 0.01))
        | ((uv0_c[:, 0] >= st.SIDE_R_UV[0][0] - 0.01) & (uv0_c[:, 0] <= st.SIDE_R_UV[0][1] + 0.01) &
           (uv0_c[:, 1] >= st.SIDE_R_UV[1][0] - 0.01) & (uv0_c[:, 1] <= st.SIDE_R_UV[1][1] + 0.01))
        | ((uv0_c[:, 0] >= st.ROOF_UV[0][0] - 0.01) & (uv0_c[:, 0] <= st.ROOF_UV[0][1] + 0.01) &
           (uv0_c[:, 1] >= st.ROOF_UV[1][0] - 0.01) & (uv0_c[:, 1] <= st.ROOF_UV[1][1] + 0.01))
        | ((uv0_c[:, 0] >= st.REAR_UV[0][0] - 0.01) & (uv0_c[:, 0] <= st.REAR_UV[0][1] + 0.01) &
           (uv0_c[:, 1] >= st.REAR_UV[1][0] - 0.01) & (uv0_c[:, 1] <= st.REAR_UV[1][1] + 0.01))
        | ((uv0_c[:, 0] >= st.FRONT_UV[0][0] - 0.01) & (uv0_c[:, 0] <= st.FRONT_UV[0][1] + 0.01) &
           (uv0_c[:, 1] >= st.FRONT_UV[1][0] - 0.01) & (uv0_c[:, 1] <= st.FRONT_UV[1][1] + 0.01))
    )
    is_glass_tri = np.zeros(n_tris, dtype=bool)
    keep_tri = np.ones(n_tris, dtype=bool)
    tri_mat = np.zeros(n_tris, dtype=np.int64)
    _render_templates(ob, out_dir, cx, cy, cz, px_per_grid, view_specs, st.NAME,
                      is_paint_tri, is_glass_tri, keep_tri, tri_mat)

    meta = {
        "formatVersion": 1,
        "car": car_id,
        "vehicle": st.NAME,
        "scriptName": f"Base.{st.NAME}",
        "displayName": DISPLAY_NAMES[car_id],
        "uv": uv_rev,
        "uvhash": uvhash,
        "uvHash": uvhash,
        "skinSize": skin_size,
        "shadeScale": SHADE_SCALE,
        "paintPixelCount": int(paint_bool.sum()),
        "keepPixelCount": int(paint_bool.sum()),
        "pxPerGrid": px_per_grid,
        "views": view_specs,
        "finishes": [{"id": "opaque", "label": "Trailer Paint (255)", "alpha": 255}],
        "defaultFinish": "opaque",
        "baseColors": [{"id": "RedBrown", "label": "Red Brown (Original Base)", "rgb": None} if st.COAT == "box"
                       else {"id": "White", "label": "White (Original Base)", "rgb": None}] + BASE_COLORS_COMMON,
        "files": {
            "base": "base.png",
            "paintMask": "paint_mask.png",
            "shade": "shade.png",
            "lut": "lut.bin",
            "templates": {s["name"]: f"template_{s['name']}.png" for s in view_specs},
        },
    }
    with open(os.path.join(out_dir, "meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2)
    print("PACK DONE:", car_id, out_dir, "paintPixels=", meta["paintPixelCount"], "lutBytes=", len(lut_bytes))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--car", default=os.environ.get("CAR", "model_y"))
    p.add_argument("--out", default=None)
    p.add_argument("--uv", type=int, default=None)
    p.add_argument("--no-cache", action="store_true")
    p.add_argument("--rebuild-whole", action="store_true")
    p.add_argument("--no-update-packs", action="store_true")
    p.add_argument("--reset-uvhash", action="store_true",
                   help="Overwrite uvhash without raising uv: pre-release fixes, or a resolution-only change "
                        "whose UV coordinates stay the same (the hash covers the rasterised mask, so it moves)")
    args = p.parse_args(_ARGV)

    car_id = _canonical_car(args.car)
    out_dir = os.path.abspath(args.out or os.path.join(REPO, "temp", "livery-packs", car_id))
    os.makedirs(out_dir, exist_ok=True)

    if car_id in TRAILER_KEYS:
        _export_semi_trailer(car_id, out_dir, args)
    else:
        _export_skf_car(car_id, out_dir, args)


if __name__ == "__main__":
    main()
