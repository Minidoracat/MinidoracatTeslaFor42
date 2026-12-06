"""Export a 2D-to-UV0 livery pack for a built car without modifying MOD/ or convert.py.

Usage:
    blender -b --factory-startup --python scripts/livery/export_pack.py -- --car cybertruck --out temp/livery-t0/pack/cybertruck
"""
import argparse
import hashlib
import json
import math
import os
import shutil
import struct
import sys
import zlib

import bpy
import numpy as np

# Parse --car before importing pzveh/convert because pzveh loads CAR on import.
_ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
_PRE = argparse.ArgumentParser(add_help=False)
_PRE.add_argument("--car", default=os.environ.get("CAR", "model_y"))
_PRE_ARGS, _ = _PRE.parse_known_args(_ARGV)
os.environ["CAR"] = _PRE_ARGS.car

HERE = os.path.dirname(os.path.abspath(__file__))
SKF_DIR = os.path.abspath(os.path.join(HERE, "..", "blender", "skf"))
COMMON_DIR = os.path.abspath(os.path.join(HERE, "..", "blender", "common"))
sys.path.insert(0, COMMON_DIR)
sys.path.insert(0, SKF_DIR)
import pzveh as pv  # noqa: E402
import convert as cv  # noqa: E402

PX_PER_GRID = 400.0
SHADE_SCALE = 1.5
BLEND_THRESHOLD = 0.15

VIEW_SPECS = [
    {"id": 0, "name": "left",  "label": "LEFT VIEW  |  <-- FRONT     REAR -->",  "width": 2048, "height": 768},
    {"id": 1, "name": "right", "label": "RIGHT VIEW  |  <-- REAR     FRONT -->", "width": 2048, "height": 768},
    {"id": 2, "name": "top",   "label": "TOP VIEW  |  FRONT UP  |  L / R",       "width": 1024, "height": 2048},
    {"id": 3, "name": "front", "label": "FRONT VIEW  |  <-- RIGHT    LEFT -->",  "width": 1024, "height": 768},
    {"id": 4, "name": "rear",  "label": "REAR VIEW  |  <-- LEFT     RIGHT -->",  "width": 1024, "height": 768},
]


def _corner_rgb(me, attr_name):
    a = me.color_attributes[attr_name]
    arr = np.empty(len(a.data) * 4, dtype=np.float32)
    a.data.foreach_get("color", arr)
    return arr.reshape(-1, 4)[:, :3]


def _open_or_build_whole():
    whole_blend = os.path.join(cv.TMP, "skf_whole.blend")
    if os.path.isfile(whole_blend):
        bpy.ops.wm.open_mainfile(filepath=whole_blend)
        car = bpy.data.objects[pv.NAME]
        return car
    os.makedirs(cv.TMP, exist_ok=True)
    car, names, wheels, tire, rear = cv.load_source()
    sizes = cv.edit(car, names)
    c = cv.zones(car, names, sizes, heads=not cv.LAMPS.get("head_cut"))
    co = pv.mesh_co(car)
    ctr = (co.min(0) + co.max(0)) / 2
    shift = np.array([0.0, ctr[1], float(ctr[2])])
    pv.set_co(car, co - shift)
    cv.unwrap(car, c["obj"], np.isin(c["zone"], [cv.ZN.index("StopL"), cv.ZN.index("StopR")]) if cv.C.get("STOP_UV_SCALE") else None)
    if cv.LAMPS.get("head_cut"):
        cv.head_cut(car)
        c = cv.zones(car, names, sizes, shift)
    # Attach corner attributes needed by bake() without touching MOD/
    me = car.data
    lt = np.array([p.loop_total for p in me.polygons])
    aux = np.stack([c["paint"].astype(float), (c["lamp"] > 0).astype(float), (c["lamp"] == 2).astype(float)], 1)
    fz = pv.face_centres(car)
    if cv.C.get("HGT_CORNER"):
        lv = np.empty(len(me.loops), np.int64)
        me.loops.foreach_get("vertex_index", lv)
        hgt = np.repeat(((pv.mesh_co(car)[lv, 2] - fz[:, 2].min()) / np.ptp(fz[:, 2]))[:, None], 3, 1)
    else:
        hgt = np.repeat(((fz[:, 2] - fz[:, 2].min()) / np.ptp(fz[:, 2]))[:, None], 3, 1)
    badge = np.repeat(np.where(c["mat"] == "badge_chrome", 1.0, np.where(
        c["mat"] == (cv.INK or {}).get("mat"), 0.85, np.where(c["mat"] == "badge_etch", 0.62,
                                                              0.5 * (c["badge"] | (c["area"] > 0)))))[:, None], 3, 1)
    for k, arr in (("b_aux", aux), ("b_hgt", hgt), ("b_badge", badge)):
        attr = me.color_attributes.new(k, "FLOAT_COLOR", "CORNER")
        v = arr if len(arr) == lt.sum() else np.repeat(arr, lt, 0)
        attr.data.foreach_set("color", np.concatenate([v, np.ones((lt.sum(), 1))], 1).astype(np.float32).ravel())
    return car


def _bake_or_load(car, use_cache=True):
    cache_path = os.path.join(cv.TMP, "livery_bake_cache.npz")
    co = pv.mesh_co(car)
    lo_ = co.min(0).astype(np.float32)
    hi_ = co.max(0).astype(np.float32)
    span = (hi_ - lo_).astype(np.float32)

    if use_cache and os.path.isfile(cache_path):
        z = np.load(cache_path)
        print("CACHE load", cache_path)
        return {k: z[k] for k in z.files}

    me = car.data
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
    b = cv.bake(car, layers, ao=True)
    # Flip Blender bottom-up images to top-down PNG row order once here
    data = {
        "pos": (b["pos"][::-1, :, :3] * span + lo_).astype(np.float32),
        "nrm": (b["nrm"][::-1, :, :3] * 2.0 - 1.0).astype(np.float32),
        "ao": b["ao"][::-1, :, 0].astype(np.float32),
        "aux": b["aux"][::-1, :, :3].astype(np.float32),
        "hgt": b["hgt"][::-1, :, 0].astype(np.float32),
        "badge": b["badge"][::-1, :, 0].astype(np.float32),
        "cov": (b["cov"][::-1, :, 0] > 0.5) if "cov" in b else np.ones(b["ao"].shape[:2], bool),
        "baked": (b["baked"][::-1, :, 0] > 0.5) if "baked" in b else (b["aux"][::-1, :, 0] > 0.5),
        "bbox_lo": lo_,
        "bbox_hi": hi_,
    }
    os.makedirs(cv.TMP, exist_ok=True)
    np.savez_compressed(cache_path, **data)
    print("CACHE saved", cache_path)
    return data


def _fill_missing_paint(paint_base, baked_cov, pos, nrm, ao, hgt):
    """Fill any paint pixel in base.png that was outside baked_cov via nearest 8-neighbour propagation."""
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


def _compute_shade(paint_base, keep_mask, nrm, ao, hgt):
    nz = nrm[..., 2]
    lit = 0.55 + 0.45 * ao
    q_raw = (cv.PAINT_Q[0] + cv.PAINT_Q[1] * np.clip((nz + 0.3) / 1.2, 0.0, 1.0) + cv.PAINT_Q[2] * hgt) * lit
    pm = keep_mask.astype(np.float32)
    den = np.maximum(pv.box_blur(pv.box_blur(pm, 3), 3), 1e-6)
    qb = pv.box_blur(pv.box_blur(q_raw * pm, 3), 3) / den
    qb = np.where(keep_mask | (den > 0.05), qb, q_raw)

    pc, tg = zip(*cv.C.get("PAINT_TARGET", cv.PAINT_TARGET))
    ends = cv.C.get("PAINT_ENDS", cv.PAINT_ENDS)
    qk = qb[keep_mask]
    qp = qb[paint_base]
    q_interp = np.interp(qp, [qk.min(), *np.percentile(qk, pc), qk.max()], [ends[0], *tg, ends[1]])
    q_map = np.zeros_like(qb)
    q_map[paint_base] = q_interp

    shade = np.clip((0.68 + 0.62 * q_map) * (0.82 + 0.18 * ao), 0.50, 1.20)
    shade_u8 = np.where(paint_base, np.round(np.clip(shade / SHADE_SCALE, 0.0, 1.0) * 255.0).astype(np.uint8), 0)
    return shade_u8, shade


def _project_coords(view_id, pts, cx, cy, cz):
    """Map centred mesh coordinates (+Y front, +Z up, -X left) to normalized (u, v) in [0, 1]."""
    x, y, z = pts[..., 0], pts[..., 1], pts[..., 2]
    spec = VIEW_SPECS[view_id]
    w, h = float(spec["width"]), float(spec["height"])
    if view_id == 0:    # left: nose (+Y) left, tail (-Y) right
        u = 0.5 + (cy - y) * PX_PER_GRID / w
        v = 0.5 + (cz - z) * PX_PER_GRID / h
    elif view_id == 1:  # right: tail (-Y) left, nose (+Y) right
        u = 0.5 + (y - cy) * PX_PER_GRID / w
        v = 0.5 + (cz - z) * PX_PER_GRID / h
    elif view_id == 2:  # top: left (-X) left, right (+X) right, nose (+Y) up
        u = 0.5 + (x - cx) * PX_PER_GRID / w
        v = 0.5 + (cy - y) * PX_PER_GRID / h
    elif view_id == 3:  # front: right (+X) left, left (-X) right
        u = 0.5 + (cx - x) * PX_PER_GRID / w
        v = 0.5 + (cz - z) * PX_PER_GRID / h
    elif view_id == 4:  # rear: left (-X) left, right (+X) right
        u = 0.5 + (x - cx) * PX_PER_GRID / w
        v = 0.5 + (cz - z) * PX_PER_GRID / h
    else:
        raise ValueError(view_id)
    return u, v


def _build_lut(paint_base, pos, nrm, cx, cy, cz):
    ys, xs = np.nonzero(paint_base)
    n_pix = len(ys)
    p = pos[ys, xs]
    n = nrm[ys, xs]
    n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-8)

    # View scores: 0=left(-x), 1=right(+x), 2=top(+z), 3=front(+y), 4=rear(-y)
    scores = np.stack([-n[:, 0], n[:, 0], n[:, 2], n[:, 1], -n[:, 1]], axis=1)
    order = np.argsort(-scores, axis=1)
    v0 = order[:, 0].astype(np.uint8)
    v1 = order[:, 1].astype(np.uint8)
    s0 = scores[np.arange(n_pix), v0]
    s1 = scores[np.arange(n_pix), v1]

    # Fallback for underside faces where all 5 views have negative dot product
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
            u0[m0], vv0[m0] = _project_coords(vid, p[m0], cx, cy, cz)
        m1 = v1_eff == vid
        if m1.any():
            u1[m1], vv1[m1] = _project_coords(vid, p[m1], cx, cy, cz)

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
    header = struct.pack("<4sIIIII", b"TLUT", 1, 2048, 2048, n_pix, 1)
    return header + comp


def _render_templates(car, out_dir, cx, cy, cz):
    """Render 5 orthographic template PNGs (silhouette + panel seams + glass + creases) directly from the mesh."""
    me = car.data
    me.calc_loop_triangles()
    n_tris = len(me.loop_triangles)
    tl = np.empty(n_tris * 3, np.int64)
    me.loop_triangles.foreach_get("loops", tl)
    tl = tl.reshape(-1, 3)
    tp = np.empty(n_tris, np.int64)
    me.loop_triangles.foreach_get("polygon_index", tp)
    lv = np.empty(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", lv)
    tv = lv[tl]  # (n_tris, 3)

    co = pv.mesh_co(car)
    uv1 = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers["UV1"].data.foreach_get("uv", uv1)
    uv1_u = uv1.reshape(-1, 2)[tl[:, 0], 0]

    aux = _corner_rgb(me, "b_aux")[tl[:, 0]]
    is_paint = aux[:, 0] > 0.5
    is_glass = uv1_u > 1.5
    is_cabin = uv1_u < -1.0

    # Keep exterior triangles (plus bed/liner faces that face up/out, exclude deep cabin interior where UV1 < -1
    # except bed_* cells >= 10, i.e. -2.5 - 10 = -12.5)
    is_bed = uv1_u < -11.5
    keep_tri = ~is_cabin | is_bed

    mi = np.empty(len(me.polygons), np.int64)
    me.polygons.foreach_get("material_index", mi)
    tri_mat = mi[tp]

    # Triangle geometry & face normals
    p0 = co[tv[:, 0]]
    p1 = co[tv[:, 1]]
    p2 = co[tv[:, 2]]
    fn = np.cross(p1 - p0, p2 - p0)
    fn_len = np.linalg.norm(fn, axis=1, keepdims=True)
    fn = fn / np.maximum(fn_len, 1e-12)

    # Edge classification for line art
    edges = np.concatenate([tv[:, [0, 1]], tv[:, [1, 2]], tv[:, [2, 0]]], axis=0)
    edge_tri = np.tile(np.arange(n_tris), 3)
    valid_e = keep_tri[edge_tri]
    edges = edges[valid_e]
    edge_tri = edge_tri[valid_e]
    se = np.sort(edges, axis=1)
    order = np.lexsort((se[:, 1], se[:, 0]))
    se_s = se[order]
    et_s = edge_tri[order]
    same_prev = np.zeros(len(se_s), dtype=bool)
    same_prev[1:] = (se_s[1:] == se_s[:-1]).all(1)

    # Group edges by unique vertex pair (at most 2 adjacent triangles on manifold, take pairs)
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
    paint_diff = is_paint[t_a] != is_paint[t_b]
    glass_diff = is_glass[t_a] != is_glass[t_b]
    crease = dot_ab < math.cos(math.radians(28.0))

    # Color categories for fill
    # 0=empty, 1=paint (#DCE2E8), 2=glass (#8BB4D6), 3=trim/dark (#525860)
    tri_cat = np.where(is_paint, 1, np.where(is_glass, 2, 3))
    cat_rgb = np.array([
        [0, 0, 0, 0],
        [220, 226, 232, 235],
        [139, 180, 214, 215],
        [82, 88, 96, 235],
    ], dtype=np.uint8)

    # View forward vectors (pointing FROM car TOWARD camera for depth sorting: higher dot = closer to camera)
    cam_dir = [
        np.array([-1.0, 0.0, 0.0]),  # left
        np.array([ 1.0, 0.0, 0.0]),  # right
        np.array([ 0.0, 0.0, 1.0]),  # top
        np.array([ 0.0, 1.0, 0.0]),  # front
        np.array([ 0.0,-1.0, 0.0]),  # rear
    ]

    for spec in VIEW_SPECS:
        vid = spec["id"]
        W, H = spec["width"], spec["height"]
        fwd = cam_dir[vid]

        u_v, v_v = _project_coords(vid, co, cx, cy, cz)
        px_v = u_v * (W - 1)
        py_v = v_v * (H - 1)
        depth_v = co @ fwd

        # Keep triangles facing the camera and non-interior
        facing = (fn @ fwd) > 0.02
        vis_idx = np.flatnonzero(keep_tri & facing)

        zbuf = np.full((H, W), -1e9, dtype=np.float32)
        cbuf = np.zeros((H, W), dtype=np.uint8)

        # Sort back-to-front or rasterize with z-buffer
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

        # Crease lines first (thin grey), then window frames (teal), then seams/open edges (black)
        draw_edges(e_pair[crease & ~glass_diff & ~paint_diff & ~mat_diff], (95, 102, 112, 220), 1)
        draw_edges(e_pair[glass_diff], (28, 92, 145, 255), 2)
        draw_edges(e_pair[(paint_diff | mat_diff) & ~glass_diff], (25, 28, 32, 255), 2)
        draw_edges(open_edges[facing[open_tris]], (16, 18, 22, 255), 2, bias=0.04)

        # Header banner in top margin
        rgba[12:44, 16:W - 16] = (20, 24, 30, 200)
        _draw_text(rgba, 28, 20, f"{spec['label']}  |  {pv.NAME} ({W}x{H})", (235, 242, 248, 255), scale=2)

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
    "4": ("00010", "00110", "01010", "10010", "11111", "00010", "00010"),
    "6": ("01110", "10000", "10000", "11110", "10001", "10001", "01110"),
    "7": ("11111", "00001", "00010", "00100", "01000", "01000", "01000"),
    "8": ("01110", "10001", "10001", "01110", "10001", "10001", "01110"),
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
    """Write uint8 (H, W) grayscale or (H, W, 4) RGBA array as PNG using pure stdlib zlib."""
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


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--car", default=os.environ.get("CAR", "model_y"))
    p.add_argument("--out", required=True)
    p.add_argument("--no-cache", action="store_true")
    args = p.parse_args(_ARGV)

    out_dir = os.path.abspath(args.out)
    os.makedirs(out_dir, exist_ok=True)

    car = _open_or_build_whole()
    data = _bake_or_load(car, use_cache=not args.no_cache)

    # Load base skin from MOD/ (read-only) via Blender image loader, preserving exact PNG file copy
    default_paint = pv.PAINTS[0][0]
    base_skin_path = os.path.join(pv.TEX_DIR, f"{pv.NAME}_{default_paint}.png")
    b_img = bpy.data.images.load(base_skin_path)
    base_rgba = np.round(np.clip(pv.img_np(b_img)[::-1], 0.0, 1.0) * 255.0).astype(np.uint8)
    bpy.data.images.remove(b_img)
    paint_base = base_rgba[..., 3] < 255

    bake_paint = data["aux"][..., 0] > 0.5
    overlap = int((paint_base & bake_paint).sum())
    union = int((paint_base | bake_paint).sum())
    print(f"PAINT CHECK: base={int(paint_base.sum())}, bake={int(bake_paint.sum())}, "
          f"overlap={overlap} ({100.0 * overlap / max(int(paint_base.sum()), 1):.3f}%), union={union}")

    pos = data["pos"].copy()
    nrm = data["nrm"].copy()
    ao = data["ao"].copy()
    hgt = data["hgt"].copy()
    _fill_missing_paint(paint_base, data["cov"] & bake_paint, pos, nrm, ao, hgt)

    keep_mask = paint_base & data["baked"] & bake_paint
    paint_mask_u8 = np.where(keep_mask, 255, np.where(paint_base, 128, 0)).astype(np.uint8)

    shade_u8, _ = _compute_shade(paint_base, keep_mask, nrm, ao, hgt)

    lo_, hi_ = data["bbox_lo"], data["bbox_hi"]
    cx, cy, cz = (float((lo_[i] + hi_[i]) * 0.5) for i in range(3))
    lut_bytes = _build_lut(paint_base, pos, nrm, cx, cy, cz)

    # Save pack artifacts
    shutil.copyfile(base_skin_path, os.path.join(out_dir, "base.png"))
    _write_png(os.path.join(out_dir, "paint_mask.png"), paint_mask_u8)
    _write_png(os.path.join(out_dir, "shade.png"), shade_u8)
    with open(os.path.join(out_dir, "lut.bin"), "wb") as f:
        f.write(lut_bytes)

    _render_templates(car, out_dir, cx, cy, cz)

    # Compute UV0 hash (without exposing mesh vertices)
    me = car.data
    uv0 = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers["UV0"].data.foreach_get("uv", uv0)
    uv_hash = hashlib.sha256(np.round(uv0, 5).tobytes()).hexdigest()[:16]

    base_colors = [
        {"id": "stainless", "label": "Stainless Steel (Original Base)", "rgb": None},
        {"id": "white",     "label": "Pearl / Ceramic White", "rgb": [228, 228, 226]},
        {"id": "grey",      "label": "Dark Grey", "rgb": [92, 95, 100]},
        {"id": "black",     "label": "Stealth Black", "rgb": [36, 36, 38]},
        {"id": "red",       "label": "Crimson Red", "rgb": [168, 30, 34]},
        {"id": "blue",      "label": "Abyss Blue", "rgb": [34, 58, 96]},
        {"id": "olive",     "label": "Tactical Green", "rgb": [68, 80, 62]},
    ]
    finishes = [
        {"id": "gloss",     "label": "Gloss (254)",     "alpha": 254},
        {"id": "stainless", "label": "Stainless (253)", "alpha": 253},
        {"id": "matte",     "label": "Matte / Satin (252)", "alpha": 252},
        {"id": "soft",      "label": "Soft Gloss (251)", "alpha": 251},
    ]

    meta = {
        "formatVersion": 1,
        "car": args.car,
        "scriptName": f"Base.{pv.NAME}",
        "displayName": "Tesla Cybertruck (Cyberbeast)",
        "uv": 1,
        "uvHash": uv_hash,
        "skinSize": 2048,
        "shadeScale": SHADE_SCALE,
        "paintPixelCount": int(paint_base.sum()),
        "keepPixelCount": int(keep_mask.sum()),
        "pxPerGrid": PX_PER_GRID,
        "views": VIEW_SPECS,
        "finishes": finishes,
        "defaultFinish": "matte",
        "baseColors": base_colors,
        "files": {
            "base": "base.png",
            "paintMask": "paint_mask.png",
            "shade": "shade.png",
            "lut": "lut.bin",
            "templates": {s["name"]: f"template_{s['name']}.png" for s in VIEW_SPECS},
        },
        "license": {
            "sourceModel": "adamsochi2010 (Mr3DDD) - Tesla CyberTruck",
            "sourceLicense": "CC BY 4.0",
            "attributionRequired": True,
        },
    }
    with open(os.path.join(out_dir, "meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2)
    print("PACK DONE:", out_dir, "paintPixels=", meta["paintPixelCount"], "lutBytes=", len(lut_bytes))


if __name__ == "__main__":
    main()
