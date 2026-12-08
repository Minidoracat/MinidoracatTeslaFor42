"""Alternative UV0 unwrapper & two-level exact-shape packer (cars/<car>.py UV_REPACK; Model S uv=2).

Why: Model S's Sketchfab glTF splits into ~3,800 UV islands under Blender's smart_project(60 deg), over half of
them <= 3 faces (< 5 cm^2). Packing 3,800 islands with margin=0.008 leaves 95.2% of the 2048x2048 skin empty,
limiting visible paint density to ~0.65 px/cm.

How (does not alter vertex positions, normals, or triangles on the car mesh -- writes UV0 / UV1 only):
1. Build a temporary copy with vertices welded by position ONLY within identical boundary keys
   (zone, mask_zone, carbon, lamp area, paint, part, glass, lamp, rgb, swatch) so no island crosses a zone/colour border.
2. Normal-cone region growing (cone_deg, edge_deg) + small-chart absorption (min_chart_cm2, absorb_cone_deg) to
   keep exterior panels intact while preventing folded flanges from causing flips; unwrap with Conformal LSCM.
3. Two-stage zero-flip safeguard: islands with any flipped triangle, zero UV area, or extreme stretch are re-segmented
   tighter and unwrapped; any residual bad island uses planar projection along its area-weighted mean normal (falling
   back to smart_project only if planar still flips).
4. Normalize every island to true 3D area scale, apply per-class / per-zone weights, and rotate to minimum AABB.
   Weights (cfg["weights"]): a class weight (vis_paint, hid_paint, glass, stop, light, vis_dark, hid_dark), times
   `<Zone>` (every island of that 512 mask zone); `<Zone>_paint` REPLACES the whole weight of that zone's paint islands.
5. Two-level exact-shape packing on an R x R bitmask grid (R = grid_res; Model S 384: 1 cell = 1.33 texels @512):
   - Small islands sharing (mask_zone, paint, rgb, lamp, glass, vis_paint) pack tightly into super-island buckets
     (inner gap >= inner_margin_uv so Cycles bake / blur never bleeds across islands, while same-zone islands share
     identical mask colour).
   - Large or hollow islands stay concave/holed standalone shapes so buckets and smaller islands pack inside their
     cutouts (door openings, window frames, roof rails).
   - Inter-group clearance: Chebyshev dilation by `gap_cells` cells (Model S 2 cells: >= 2.67 texels @512; the
     closest two mask zones measured 2.75, 11 px @2048).
   - Four corners are reserved for pzveh.cabin_corners (CORNER_PX + Cycles bake margin).
6. Copy UV0 back to the original mesh by 1-to-1 loop index, place SWATCH faces in the right strip, and copy to UV1.
7. Self-check: no two islands share a texel at 2048 (else SystemExit); the log prints the closest two mask zones.
Every cfg key is required (cars/model_s.py UV_REPACK): no default combination has ever been built.
Optional key: `bucket_max` (int, Cybercab: its Grille adds 762 2-face strips to one Head bucket, where O(K*F^2)
MaxRects stalls; when set, any bucket larger than `bucket_max` is chunked after sorting by size; unset cars unchanged).
"""
from collections import deque
import math

import bmesh
import bpy
import numpy as np
from bpy_extras import mesh_utils
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def _compute_visible_faces(car, c):
    """8-direction 30-deg game-camera visibility (same definition as texel_audit.py)."""
    me = car.data
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    tris = np.array([p.vertices[:] for p in me.polygons], dtype=np.int64)
    P = co[tris]
    fn = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
    area = np.linalg.norm(fn, axis=1) / 2
    fn /= np.maximum(2 * area, 1e-12)[:, None]
    cen = P.mean(1)
    op = np.flatnonzero(~c["glass"])
    bvh = BVHTree.FromPolygons([Vector(v) for v in co], tris[op].tolist())
    el = math.radians(30)
    dirs = [np.array([math.cos(el) * math.cos(a), math.cos(el) * math.sin(a), math.sin(el)])
            for a in np.radians(np.arange(0, 360, 45))]
    vis = np.zeros(len(tris), bool)
    for i in op:
        if area[i] <= 1e-9:
            continue
        for d in dirs:
            if fn[i] @ d > 0.05:
                if bvh.ray_cast(Vector(cen[i] + fn[i] * 2e-3 + d * 1e-3), Vector(d))[0] is None:
                    vis[i] = True
                    break
    return vis


def _face_keys(c, swatch_mask):
    """Composite boundary key per face: welding and chart merging never cross any of these attributes."""
    mzone = c["zone"] if "mask_zone" not in c else np.where(c["mask_zone"] >= 0, c["mask_zone"], c["zone"])
    rgb_id = np.unique(np.round(c["rgb"], 4), axis=0, return_inverse=True)[1].ravel()
    keys = np.empty(len(c["zone"]), dtype=np.int64)
    tup = list(zip(
        c["zone"].tolist(), mzone.tolist(), c["carbon"].tolist(), c["area"].tolist(),
        c["paint"].tolist(), c["part"].tolist(), c["glass"].tolist(), c["lamp"].tolist(),
        rgb_id.tolist(), swatch_mask.tolist(),
    ))
    uniq = {}
    for i, t in enumerate(tup):
        if t not in uniq:
            uniq[t] = len(uniq)
        keys[i] = uniq[t]
    return keys, mzone, rgb_id


def _cone_charts(bm, f_nrm, f_area_cm2, cone_deg, edge_deg, min_chart_cm2, absorb_cone_deg, subset=None):
    """Normal-cone BFS region growing from largest faces + greedy small-chart absorption."""
    n_polys = len(bm.faces)
    in_sub = np.ones(n_polys, bool) if subset is None else np.zeros(n_polys, bool)
    if subset is not None:
        in_sub[subset] = True

    cos_cone = math.cos(math.radians(cone_deg))
    cos_edge = math.cos(math.radians(edge_deg))
    cos_abs = math.cos(math.radians(absorb_cone_deg))

    adj = [[] for _ in range(n_polys)]
    for e in bm.edges:
        if len(e.link_faces) == 2:
            f0, f1 = e.link_faces[0].index, e.link_faces[1].index
            if in_sub[f0] and in_sub[f1]:
                el = e.calc_length()
                ndot = float(f_nrm[f0] @ f_nrm[f1])
                adj[f0].append((f1, el, ndot))
                adj[f1].append((f0, el, ndot))

    sub_idx = np.flatnonzero(in_sub)
    order = sub_idx[np.lexsort((sub_idx, -f_area_cm2[sub_idx]))]

    cid = np.full(n_polys, -1, dtype=np.int64)
    chart_nsum = []
    chart_area = []

    for seed in order:
        if cid[seed] >= 0:
            continue
        c_idx = len(chart_area)
        cid[seed] = c_idx
        nsum = f_nrm[seed] * max(f_area_cm2[seed], 1e-6)
        asum = float(f_area_cm2[seed])
        q = deque([int(seed)])
        while q:
            u = q.popleft()
            mean_n = nsum / max(np.linalg.norm(nsum), 1e-12)
            for v, el, ndot in adj[u]:
                if cid[v] >= 0:
                    continue
                if ndot >= cos_edge and float(f_nrm[v] @ mean_n) >= cos_cone:
                    cid[v] = c_idx
                    nsum = nsum + f_nrm[v] * max(f_area_cm2[v], 1e-6)
                    asum += float(f_area_cm2[v])
                    q.append(v)
        chart_nsum.append(nsum)
        chart_area.append(asum)

    if min_chart_cm2 > 0:
        n_c = len(chart_area)
        parent = list(range(n_c))

        def find(x):
            while parent[x] != x:
                parent[x] = parent[parent[x]]
                x = parent[x]
            return x

        alive_area = {i: chart_area[i] for i in range(n_c)}
        alive_nsum = {i: chart_nsum[i].copy() for i in range(n_c)}
        changed = True
        while changed:
            changed = False
            cadj = {}
            for u in sub_idx:
                cu = find(int(cid[u]))
                for v, el, _ in adj[u]:
                    if v < u:
                        continue
                    cv_ = find(int(cid[v]))
                    if cu != cv_:
                        cadj.setdefault(cu, {})
                        cadj[cu][cv_] = cadj[cu].get(cv_, 0.0) + el
                        cadj.setdefault(cv_, {})
                        cadj[cv_][cu] = cadj[cv_].get(cu, 0.0) + el
            small = sorted((a, ci) for ci, a in alive_area.items() if a < min_chart_cm2 and ci in cadj)
            merged = set()
            for _, ci in small:
                rc = find(ci)
                if rc != ci or rc in merged or rc not in cadj:
                    continue
                nc = alive_nsum[rc]
                nc_u = nc / max(np.linalg.norm(nc), 1e-12)
                cands = []
                for nb, el in cadj[rc].items():
                    rnb = find(nb)
                    if rnb == rc:
                        continue
                    nnb = alive_nsum[rnb]
                    nnb_u = nnb / max(np.linalg.norm(nnb), 1e-12)
                    if float(nc_u @ nnb_u) >= cos_abs:
                        cands.append((el, alive_area.get(rnb, 0.0), rnb))
                if not cands:
                    continue
                _, _, best = max(cands)
                parent[rc] = best
                alive_area[best] += alive_area.pop(rc)
                alive_nsum[best] = alive_nsum[best] + alive_nsum.pop(rc)
                merged.add(rc)
                merged.add(best)
                changed = True
        for i in sub_idx:
            cid[i] = find(int(cid[i]))
    return cid


def _check_bad_islands(me, f_area_cm2, swatch_mask, max_stretch=6.0):
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers["UV0"].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    lt = np.array([p.loop_total for p in me.polygons])
    ls = np.cumsum(lt) - lt
    U = uv[ls[:, None] + np.arange(3)]
    signed_uva = ((U[:, 1, 0] - U[:, 0, 0]) * (U[:, 2, 1] - U[:, 0, 1]) -
                  (U[:, 1, 1] - U[:, 0, 1]) * (U[:, 2, 0] - U[:, 0, 0])) * 0.5
    abs_uva = np.abs(signed_uva)

    bad = []
    for isl in mesh_utils.mesh_linked_uv_islands(me):
        ia = np.array(isl)
        if swatch_mask[ia[0]]:
            continue
        s = signed_uva[ia]
        a3 = f_area_cm2[ia]
        au = abs_uva[ia]
        tot_a = a3.sum()
        tot_u = au.sum()
        if tot_u < 1e-10 and tot_a > 1e-4:
            bad.append(isl)
        elif (s > 1e-12).any() and (s < -1e-12).any():
            bad.append(isl)
        elif len(ia) > 4 and tot_u > 1e-10:
            ok = a3 > 0.01 * (tot_a / len(ia))
            if ok.any():
                ratios = (au[ok] / tot_u) / (a3[ok] / tot_a)
                if np.percentile(ratios, 95) > max_stretch or np.percentile(ratios, 5) < 1.0 / max_stretch:
                    bad.append(isl)
    return bad


def _planar_project(me, uv, ls, faces, f_nrm, f_area):
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    tris = np.array([me.polygons[f].vertices[:] for f in faces], dtype=np.int64)
    n = (f_nrm[faces] * np.maximum(f_area[faces], 1e-10)[:, None]).sum(0)
    n /= max(np.linalg.norm(n), 1e-12)
    ref = np.array([0.0, 0.0, 1.0]) if abs(n[2]) < 0.9 else np.array([1.0, 0.0, 0.0])
    u_ax = np.cross(ref, n)
    u_ax /= max(np.linalg.norm(u_ax), 1e-12)
    v_ax = np.cross(n, u_ax)
    pts = co[tris]
    lp = ls[faces, None] + np.arange(3)
    uv[lp, 0] = pts @ u_ax
    uv[lp, 1] = pts @ v_ax


def _min_bbox_rotate(pts):
    if len(pts) < 3:
        lo = pts.min(0)
        return pts - lo, pts.max(0) - lo
    p = pts - pts.mean(0)
    best_a = float("inf")
    best_rot = None
    best_sz = None
    for k in range(36):
        ang = k * (math.pi / 72.0)
        ca, sa = math.cos(ang), math.sin(ang)
        rx = p[:, 0] * ca - p[:, 1] * sa
        ry = p[:, 0] * sa + p[:, 1] * ca
        dx, dy = float(rx.max() - rx.min()), float(ry.max() - ry.min())
        if dx * dy < best_a:
            best_a = dx * dy
            best_rot = np.column_stack([rx - rx.min(), ry - ry.min()])
            best_sz = np.array([dx, dy])
    return best_rot, best_sz


def _maxrects_pack(rects, bin_w, bin_h, gap):
    W, H = bin_w + gap, bin_h + gap
    free = [(0.0, 0.0, W, H)]
    order = sorted(rects, key=lambda r: (-max(r[0], r[1]), -(r[0] * r[1]), r[2]))
    placed = {}
    for w, h, rid in order:
        rw, rh = w + gap, h + gap
        best_sc = (float("inf"), float("inf"))
        best_r = None
        best_rot = False
        for fx, fy, fw, fh in free:
            if rw <= fw + 1e-12 and rh <= fh + 1e-12:
                sc = (min(fw - rw, fh - rh), max(fw - rw, fh - rh))
                if sc < best_sc:
                    best_sc, best_r, best_rot = sc, (fx, fy, rw, rh), False
            if rh <= fw + 1e-12 and rw <= fh + 1e-12:
                sc = (min(fw - rh, fh - rw), max(fw - rh, fh - rw))
                if sc < best_sc:
                    best_sc, best_r, best_rot = sc, (fx, fy, rh, rw), True
        if best_r is None:
            return None
        px, py, pw, ph = best_r
        placed[rid] = (px, py, best_rot)
        new_free = []
        for fx, fy, fw, fh in free:
            if px >= fx + fw - 1e-12 or px + pw <= fx + 1e-12 or py >= fy + fh - 1e-12 or py + ph <= fy + 1e-12:
                new_free.append((fx, fy, fw, fh))
                continue
            if px > fx + 1e-12:
                new_free.append((fx, fy, px - fx, fh))
            if px + pw < fx + fw - 1e-12:
                new_free.append((px + pw, fy, (fx + fw) - (px + pw), fh))
            if py > fy + 1e-12:
                new_free.append((fx, fy, fw, py - fy))
            if py + ph < fy + fh - 1e-12:
                new_free.append((fx, py + ph, fw, (fy + fh) - (py + ph)))
        pruned = []
        for i, (ax0, ay0, aw, ah) in enumerate(new_free):
            if aw < 1e-9 or ah < 1e-9:
                continue
            ax1, ay1 = ax0 + aw, ay0 + ah
            if any(
                i != j and ax0 >= bx0 - 1e-12 and ay0 >= by0 - 1e-12
                and ax1 <= bx0 + bw + 1e-12 and ay1 <= by0 + bh + 1e-12
                and (ax0 > bx0 + 1e-12 or ay0 > by0 + 1e-12 or ax1 < bx0 + bw - 1e-12 or ay1 < by0 + bh - 1e-12 or j < i)
                for j, (bx0, by0, bw, bh) in enumerate(new_free)
            ):
                continue
            pruned.append((ax0, ay0, aw, ah))
        free = pruned
    return placed


def _pack_bucket_tight(items, gap):
    if len(items) == 1:
        w, h, rid = items[0]
        return {rid: (0.0, 0.0, False)}, w, h
    tot_a = sum((w + gap) * (h + gap) for w, h, _ in items)
    max_s = max(max(w, h) for w, h, _ in items)
    lo = max(max_s, math.sqrt(tot_a) * 0.95)
    hi = lo * 2.0
    while _maxrects_pack(items, hi, hi, gap) is None:
        hi *= 1.5
    best_p = _maxrects_pack(items, hi, hi, gap)
    for _ in range(12):
        mid = (lo + hi) * 0.5
        p = _maxrects_pack(items, mid, mid, gap)
        if p is not None:
            best_p, hi = p, mid
        else:
            lo = mid
    bw = max(best_p[rid][0] + (h if best_p[rid][2] else w) for w, h, rid in items)
    bh = max(best_p[rid][1] + (w if best_p[rid][2] else h) for w, h, rid in items)
    return best_p, bw, bh


def _dilate_chebyshev(mask, r):
    if r <= 0:
        return mask
    H, W = mask.shape
    out_h = np.zeros((H + 2 * r, W), dtype=bool)
    for dy in range(2 * r + 1):
        out_h[dy:dy + H, :] |= mask
    out = np.zeros((H + 2 * r, W + 2 * r), dtype=bool)
    for dx in range(2 * r + 1):
        out[:, dx:dx + W] |= out_h
    return out


def _rasterize_tris_bool(tris_uv, scale):
    T = tris_uv * scale
    mx = T.reshape(-1, 2).max(0)
    W = max(1, int(math.ceil(mx[0])) + 1)
    H = max(1, int(math.ceil(mx[1])) + 1)
    mask = np.zeros((H, W), dtype=bool)
    for t in T:
        x0 = max(0, int(math.floor(t[:, 0].min())))
        y0 = max(0, int(math.floor(t[:, 1].min())))
        x1 = min(W, int(math.ceil(t[:, 0].max())) + 1)
        y1 = min(H, int(math.ceil(t[:, 1].max())) + 1)
        if x1 <= x0 or y1 <= y0:
            continue
        if (x1 - x0) <= 2 and (y1 - y0) <= 2:
            mask[y0:y1, x0:x1] = True
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        a, b, cp = t
        s1 = (b[0] - a[0]) * (gy - a[1]) - (b[1] - a[1]) * (gx - a[0])
        s2 = (cp[0] - b[0]) * (gy - b[1]) - (cp[1] - b[1]) * (gx - b[0])
        s3 = (a[0] - cp[0]) * (gy - cp[1]) - (a[1] - cp[1]) * (gx - cp[0])
        l1 = max(math.hypot(b[0] - a[0], b[1] - a[1]), 1e-9)
        l2 = max(math.hypot(cp[0] - b[0], cp[1] - b[1]), 1e-9)
        l3 = max(math.hypot(a[0] - cp[0], a[1] - cp[1]), 1e-9)
        eps = 0.65
        inside = (((s1 >= -eps * l1) & (s2 >= -eps * l2) & (s3 >= -eps * l3)) |
                  ((s1 <= eps * l1) & (s2 <= eps * l2) & (s3 <= eps * l3)))
        mask[y0:y1, x0:x1] |= inside
    return mask


def _mask_to_row_ints(mask):
    H, W = mask.shape
    rows = []
    for y in range(H):
        v = 0
        for x in np.flatnonzero(mask[y]):
            v |= (1 << int(x))
        rows.append(v)
    return rows, W, H


def _find_leftmost_zero_run(occ_int, run_len, max_x):
    if max_x < 1:
        return -1
    rem, cur, res, off, step = run_len, occ_int, 0, 0, 1
    while rem > 0:
        if rem & 1:
            res |= (cur >> off)
            off += step
        rem >>= 1
        if rem > 0:
            cur = cur | (cur >> step)
            step <<= 1
    valid_mask = ((1 << max_x) - 1) << 1
    free = (~res) & valid_mask
    if free == 0:
        return -1
    return (free & -free).bit_length() - 1


def _bitmask_pack(items, G, swatch_u, R=256, gap_cells=2, corner_cells=4):
    W_lim = int(math.floor(R * (1.0 - swatch_u))) - 1
    H_lim = R - 1
    canvas = [0] * R
    cmask = (1 << corner_cells) - 1
    for y in range(corner_cells):
        canvas[y] |= cmask
    for y in range(R - corner_cells, R):
        canvas[y] |= cmask

    scale = G * R
    rasters = []
    for it in items:
        if it["is_rect"]:
            iw = max(1, int(math.ceil(it["w"] * scale)))
            ih = max(1, int(math.ceil(it["h"] * scale)))
            if iw > W_lim - 2 or ih > H_lim - 2:
                return None
            rots = [(0, iw, ih)] + ([(1, ih, iw)] if iw != ih else [])
            rasters.append((iw * ih, max(iw, ih), it["id"], True, rots))
        else:
            m0 = _rasterize_tris_bool(it["tris"], scale)
            if max(m0.shape) > min(W_lim - 2, H_lim - 2):
                return None
            rot_vars = []
            for rk in (0, 1, 2, 3):
                mr = np.rot90(m0, k=rk) if rk else m0
                rows_r, rw, rh = _mask_to_row_ints(mr)
                nz = sorted([(r, rows_r[r]) for r in range(rh) if rows_r[r]], key=lambda t: -t[1].bit_count())
                rot_vars.append((rk, nz, rw, rh, mr))
            rasters.append((int(m0.sum()), max(m0.shape), it["id"], False, rot_vars))

    rasters.sort(key=lambda t: (-t[0], -t[1], t[2]))
    placed = {}

    for _, _, iid, is_rect, variants in rasters:
        best_pos = None
        if is_rect:
            for rk, rw, rh in variants:
                if rw > W_lim - 2 or rh > H_lim - 2:
                    continue
                max_y, max_x = H_lim - rh, W_lim - rw
                y_cap = max_y if best_pos is None else min(max_y, best_pos[0])
                for y in range(1, y_cap + 1):
                    occ = 0
                    for r in range(y, y + rh):
                        occ |= canvas[r]
                    x = _find_leftmost_zero_run(occ, rw, max_x)
                    if x >= 0:
                        if best_pos is None or (y, x) < (best_pos[0], best_pos[1]):
                            best_pos = (y, x, rk, (rw, rh))
                        break
            if best_pos is None:
                return None
            py, px, rk, (rw, rh) = best_pos
            placed[iid] = (px, py, rk)
            x0, x1 = max(0, px - gap_cells), min(R, px + rw + gap_cells)
            rmask = ((1 << (x1 - x0)) - 1) << x0
            for cy in range(max(0, py - gap_cells), min(R, py + rh + gap_cells)):
                canvas[cy] |= rmask
        else:
            for rk, nz, rw, rh, mr in variants:
                if rw > W_lim - 2 or rh > H_lim - 2:
                    continue
                max_y, max_x = H_lim - rh, W_lim - rw
                y_cap = max_y if best_pos is None else min(max_y, best_pos[0])
                r0, b0 = nz[0]
                rest = nz[1:]
                found_rot = False
                for y in range(1, y_cap + 1):
                    c0 = canvas[y + r0]
                    for x in range(1, max_x + 1):
                        if c0 & (b0 << x):
                            continue
                        hit = False
                        for r_idx, bits in rest:
                            if canvas[y + r_idx] & (bits << x):
                                hit = True
                                break
                        if not hit:
                            if best_pos is None or (y, x) < (best_pos[0], best_pos[1]):
                                best_pos = (y, x, rk, mr)
                            found_rot = True
                            break
                    if found_rot:
                        break
            if best_pos is None:
                return None
            py, px, rk, mr = best_pos
            placed[iid] = (px, py, rk)
            md = _dilate_chebyshev(mr, gap_cells)
            drows, _, dh = _mask_to_row_ints(md)
            sh = px - gap_cells
            for r_idx in range(dh):
                cy = py - gap_cells + r_idx
                if 0 <= cy < R and drows[r_idx]:
                    canvas[cy] |= (drows[r_idx] << sh) if sh >= 0 else (drows[r_idx] >> (-sh))
    return placed


def _self_check(isl_data, out_uv, size=2048, reach=24):
    """Rasterize every island (conservative, as the packer does) at `size`: the texels two islands share, and the
    Chebyshev px between the closest two texels of different 512 mask zones (None past `reach`)."""
    lab = np.zeros((size, size), np.int32)
    zone = np.zeros((size, size), np.int32)
    clash = 0
    for k, d in enumerate(isl_data, 1):
        T = out_uv[d["lp"]].reshape(-1, 3, 2) * size
        o = np.maximum(np.floor(T.reshape(-1, 2).min(0)).astype(np.int64), 0)
        m = _rasterize_tris_bool(T - o, 1.0)
        m = m[:size - o[1], :size - o[0]]
        win = lab[o[1]:o[1] + m.shape[0], o[0]:o[0] + m.shape[1]]
        clash += int((m & (win != 0)).sum())
        win[m] = k
        zone[o[1]:o[1] + m.shape[0], o[0]:o[0] + m.shape[1]][m] = d["bkey"][0] + 1
    nz = np.pad(zone != 0, 1)
    inner = np.ones((size, size), bool)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            inner &= nz[1 + dy:1 + dy + size, 1 + dx:1 + dx + size]
    ys, xs = np.nonzero((zone != 0) & ~inner)
    zb = zone[ys, xs]
    for r in range(1, reach + 1):
        for dy in range(-r, r + 1):
            for dx in ((-r, r) if abs(dy) < r else range(-r, r + 1)):
                yy, xx = ys + dy, xs + dx
                ok = (yy >= 0) & (yy < size) & (xx >= 0) & (xx < size)
                z2 = zone[yy[ok], xx[ok]]
                if ((z2 != 0) & (z2 != zb[ok])).any():
                    return clash, r
    return clash, None


def unwrap_repack(car, c, cfg, pv, zn, swatch, swatch_u, skin, lamps, wordmark):
    """Build UV0 / UV1 on `car` using normal-cone chart unwrapping and exact-shape two-level packing."""
    orig_me = car.data
    for nm in [u.name for u in orig_me.uv_layers]:
        orig_me.uv_layers.remove(orig_me.uv_layers[nm])
    orig_me.uv_layers.new(name="UV0")

    obj = c["obj"]
    sobj = obj
    if lamps.get("blade_split"):
        fx = pv.face_centres(car)[:, 0]
        sobj = np.where((obj == "Badge_BLADE") & (fx > 0), "Badge_BLADE_R", obj.astype(object))
    if wordmark:
        sobj = np.where([str(o).startswith("Badge_WORD_") for o in sobj], "Badge_WORD", np.asarray(sobj, object))
    swatch_mask = np.isin(sobj, list(swatch))

    vis = _compute_visible_faces(car, c)
    fkeys, mzone, rgb_id = _face_keys(c, swatch_mask)

    # Position-welded temporary mesh (strictly within identical boundary keys; exact 1-to-1 face order)
    co = pv.mesh_co(car)
    tris = np.array([p.vertices[:] for p in orig_me.polygons], dtype=np.int64)
    qpos = np.round(co / cfg["weld_tol"]).astype(np.int64)
    v_per_corner = tris.ravel()
    vkeys = np.c_[qpos[v_per_corner], np.repeat(fkeys, 3)]
    uniq_vkeys, inv = np.unique(vkeys, axis=0, return_inverse=True)
    inv = inv.ravel()
    w_co = np.zeros((len(uniq_vkeys), 3), dtype=np.float64)
    w_co[inv] = co[v_per_corner]
    w_tris = inv.reshape(-1, 3)

    degen = (w_tris[:, 0] == w_tris[:, 1]) | (w_tris[:, 1] == w_tris[:, 2]) | (w_tris[:, 2] == w_tris[:, 0])
    if degen.any():
        extra_co = []
        base = len(w_co)
        for fi in np.flatnonzero(degen):
            w_tris[fi] = [base + len(extra_co), base + len(extra_co) + 1, base + len(extra_co) + 2]
            extra_co.extend(co[tris[fi]])
        w_co = np.vstack([w_co, np.array(extra_co)])

    tmp_me = bpy.data.meshes.new("_uv_repack_tmp")
    tmp_me.from_pydata(w_co.tolist(), [], w_tris.tolist())
    tmp_me.update()

    bm = bmesh.new()
    bm.from_mesh(tmp_me)
    bm.faces.ensure_lookup_table()
    bm.edges.ensure_lookup_table()
    f_area = np.array([f.calc_area() for f in bm.faces])
    f_area_cm2 = f_area * (1e4 / (pv.K ** 2))
    f_nrm = np.array([f.normal[:] for f in bm.faces])

    cid = _cone_charts(
        bm, f_nrm, f_area_cm2,
        cone_deg=cfg["cone_deg"],
        edge_deg=cfg["edge_deg"],
        min_chart_cm2=cfg["min_chart_cm2"],
        absorb_cone_deg=cfg["absorb_cone_deg"],
    )
    for e in bm.edges:
        e.seam = True if len(e.link_faces) != 2 else bool(cid[e.link_faces[0].index] != cid[e.link_faces[1].index])
    bm.to_mesh(tmp_me)
    bm.free()

    tmp_ob = bpy.data.objects.new("_uv_repack_ob", tmp_me)
    bpy.context.collection.objects.link(tmp_ob)
    tmp_me.uv_layers.new(name="UV0")
    pv.select_only(tmp_ob)

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bm = bmesh.from_edit_mesh(tmp_me)
    bm.faces.ensure_lookup_table()
    for f in bm.faces:
        f.select_set(not bool(swatch_mask[f.index]))
    bmesh.update_edit_mesh(tmp_me)
    bpy.ops.uv.unwrap(method="CONFORMAL", margin=0.001, correct_aspect=True)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Stage 1 bad islands -> tighter cone
    bad1 = _check_bad_islands(tmp_me, f_area_cm2, swatch_mask)
    bad1_faces = [f for isl in bad1 for f in isl]
    if bad1_faces:
        bm = bmesh.new()
        bm.from_mesh(tmp_me)
        bm.faces.ensure_lookup_table()
        bm.edges.ensure_lookup_table()
        sub_cid = _cone_charts(bm, f_nrm, f_area_cm2, 45.0, 45.0, 2.0, 55.0, subset=bad1_faces)
        bad_set = set(bad1_faces)
        for e in bm.edges:
            if len(e.link_faces) == 2:
                f0, f1 = e.link_faces[0].index, e.link_faces[1].index
                if f0 in bad_set and f1 in bad_set and sub_cid[f0] != sub_cid[f1]:
                    e.seam = True
        bm.to_mesh(tmp_me)
        bm.free()
        bpy.ops.object.mode_set(mode="EDIT")
        bm = bmesh.from_edit_mesh(tmp_me)
        bm.faces.ensure_lookup_table()
        for f in bm.faces:
            f.select_set(f.index in bad_set)
        bmesh.update_edit_mesh(tmp_me)
        bpy.ops.uv.unwrap(method="CONFORMAL", margin=0.001, correct_aspect=True)
        bpy.ops.object.mode_set(mode="OBJECT")

    # Stage 2 remaining bad islands -> planar projection, fallback smart_project only if planar still flips
    bad2 = _check_bad_islands(tmp_me, f_area_cm2, swatch_mask)
    bad2_sp = []
    if bad2:
        uv = np.empty(len(tmp_me.loops) * 2)
        tmp_me.uv_layers["UV0"].data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2)
        lt = np.array([p.loop_total for p in tmp_me.polygons])
        ls = np.cumsum(lt) - lt
        for isl in bad2:
            ia = np.array(isl)
            _planar_project(tmp_me, uv, ls, ia, f_nrm, f_area)
            U = uv[ls[ia, None] + np.arange(3)]
            s = ((U[:, 1, 0] - U[:, 0, 0]) * (U[:, 2, 1] - U[:, 0, 1]) -
                 (U[:, 1, 1] - U[:, 0, 1]) * (U[:, 2, 0] - U[:, 0, 0])) * 0.5
            if (s > 1e-12).any() and (s < -1e-12).any():
                bad2_sp.extend(isl)
        tmp_me.uv_layers["UV0"].data.foreach_set("uv", uv.ravel())
        if bad2_sp:
            bset = set(bad2_sp)
            bpy.ops.object.mode_set(mode="EDIT")
            bm = bmesh.from_edit_mesh(tmp_me)
            bm.faces.ensure_lookup_table()
            for f in bm.faces:
                f.select_set(f.index in bset)
            bmesh.update_edit_mesh(tmp_me)
            bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.002, area_weight=0.0, scale_to_bounds=False)
            bpy.ops.object.mode_set(mode="OBJECT")

    uv = np.empty(len(tmp_me.loops) * 2)
    tmp_me.uv_layers["UV0"].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    lt = np.array([p.loop_total for p in tmp_me.polygons])
    ls = np.cumsum(lt) - lt
    U = uv[ls[:, None] + np.arange(3)]
    abs_uva = np.abs((U[:, 1, 0] - U[:, 0, 0]) * (U[:, 2, 1] - U[:, 0, 1]) -
                     (U[:, 1, 1] - U[:, 0, 1]) * (U[:, 2, 0] - U[:, 0, 0])) * 0.5
    poly_a3 = np.array([p.area for p in tmp_me.polygons])
    isls = mesh_utils.mesh_linked_uv_islands(tmp_me)

    # Scale each island to true 3D physical size * class/zone weight, rotate to min AABB
    w_cfg = cfg["weights"]
    stop_zones = {zn.index("StopL"), zn.index("StopR")}
    light_zones = {zn.index(z) for z in ("LightLH", "LightRH", "LightLT", "LightRT")}
    standalone_cm2 = cfg["standalone_cm2"]
    hollow_bbox = cfg["hollow_bbox"]
    R = cfg["grid_res"]
    gap_cells = cfg["gap_cells"]
    corner_cells = cfg["corner_cells"]
    inner_margin_uv = cfg["inner_margin_uv"]

    isl_data = []
    for idx, isl in enumerate(isls):
        ia = np.array(isl)
        if swatch_mask[ia[0]]:
            continue
        a3 = float(poly_a3[ia].sum())
        au = float(abs_uva[ia].sum())
        mz = int(mzone[ia[0]])
        zname = zn[mz]
        is_p = bool(c["paint"][ia].all())
        is_v = bool(vis[ia].any())
        is_g = bool(c["glass"][ia].all())
        w = 1.0
        if is_p:
            w = w_cfg.get("vis_paint", 1.0) if is_v else w_cfg.get("hid_paint", 1.0)
        elif is_g:
            w = w_cfg.get("glass", 1.0)
        elif mz in stop_zones:
            w = w_cfg.get("stop", 1.0)
        elif mz in light_zones:
            w = w_cfg.get("light", 1.0)
        elif not is_v:
            w = w_cfg.get("hid_dark", 1.0)
        else:
            w = w_cfg.get("vis_dark", 1.0)
        if zname in w_cfg:
            w *= w_cfg[zname]
        # Optional paint-specific zone multiplier (lets non-paint mask zones scale independently of paint!)
        if is_p and (zname + "_paint") in w_cfg:
            w = w_cfg[zname + "_paint"]

        lp = (ls[ia, None] + np.arange(3)).ravel()
        if a3 < 1e-12 or au < 1e-12:
            pts = np.zeros((len(lp), 2))
            sz = np.array([1e-4, 1e-4])
            a_w = 1e-8
        else:
            raw = uv[lp] * (math.sqrt(a3 / au) * w)
            pts, sz = _min_bbox_rotate(raw)
            a_w = a3 * w * w

        bw_i, bh_i = float(sz[0]), float(sz[1])
        eff = a_w / max(bw_i * bh_i, 1e-12)
        cm2_i = float(f_area_cm2[ia].sum())
        standalone = (cm2_i >= standalone_cm2) or (eff < 0.35 and (bw_i * bh_i) > hollow_bbox)
        bkey = (mz, int(is_p), int(rgb_id[ia[0]]), int(c["lamp"][ia[0]]), int(is_g), int(is_v and is_p))
        isl_data.append(dict(id=idx, lp=lp, pts=pts, w=bw_i, h=bh_i, a_w=a_w, bkey=bkey, standalone=standalone))

    buckets = {}
    standalones = []
    for d in isl_data:
        if d["standalone"]:
            standalones.append(d)
        else:
            buckets.setdefault(d["bkey"], []).append(d)
    max_b = cfg.get("bucket_max")
    real_buckets = []
    for bkey, blist in sorted(buckets.items()):
        if len(blist) == 1:
            standalones.append(blist[0])
        elif max_b and len(blist) > max_b:
            blist_s = sorted(blist, key=lambda d: (-max(d["w"], d["h"]), -(d["w"] * d["h"]), d["id"]))
            for i in range(0, len(blist_s), max_b):
                chunk = blist_s[i:i + max_b]
                if len(chunk) == 1:
                    standalones.append(chunk[0])
                else:
                    real_buckets.append((bkey, chunk))
        else:
            real_buckets.append((bkey, blist))

    # Pack buckets tightly using estimated global scale, then binary-search exact max global scale G
    tot_aw = sum(d["a_w"] for d in isl_data)
    G_est = math.sqrt(0.32 / max(tot_aw, 1e-9))
    inner_gap_phys = inner_margin_uv / max(G_est, 1e-4)

    pack_items = []
    payloads = {}
    for k, d in enumerate(standalones):
        oid = f"S{k}"
        is_r = (d["a_w"] / max(d["w"] * d["h"], 1e-12)) > 0.72 or (d["w"] * d["h"] < 0.06)
        pack_items.append(dict(id=oid, tris=None if is_r else d["pts"].reshape(-1, 3, 2),
                               w=d["w"], h=d["h"], is_rect=is_r))
        payloads[oid] = ("single", d, is_r)
    for k, (_, blist) in enumerate(real_buckets):
        oid = f"B{k}"
        bplaced, bw, bh = _pack_bucket_tight([(d["w"], d["h"], d["id"]) for d in blist], inner_gap_phys)
        pack_items.append(dict(id=oid, tris=None, w=bw, h=bh, is_rect=True))
        payloads[oid] = ("bucket", (blist, bplaced, bw, bh), True)

    max_s = max(max(x["w"], x["h"]) for x in pack_items)
    g_hi = min((1.0 - swatch_u - 0.02) / max(max_s, 1e-9), math.sqrt(0.75 / max(tot_aw, 1e-9)))
    g_lo = 0.02
    best_G, best_placed = None, None
    for _ in range(9):
        g_mid = (g_lo + g_hi) * 0.5
        p = _bitmask_pack(pack_items, g_mid, swatch_u, R=R, gap_cells=gap_cells, corner_cells=corner_cells)
        if p is not None:
            best_G, best_placed, g_lo = g_mid, p, g_mid
        else:
            g_hi = g_mid
    if best_placed is None:
        raise SystemExit("UV_REPACK: bitmask packer failed to place islands")

    out_uv = np.zeros((len(orig_me.loops), 2), dtype=np.float64)
    scale_px = best_G * R

    def rot_pts(pts_c, rk, w_c, h_c):
        x, y = pts_c[:, 0], pts_c[:, 1]
        if rk == 0:
            return np.column_stack([x, y])
        if rk == 1:
            return np.column_stack([y, w_c - x])
        if rk == 2:
            return np.column_stack([w_c - x, h_c - y])
        return np.column_stack([h_c - y, x])

    for oid, (kind, payload, is_r) in payloads.items():
        px, py, rk = best_placed[oid]
        if kind == "single":
            d = payload
            pts_c = d["pts"] * scale_px
            if is_r:
                w0 = float(max(1, int(math.ceil(d["w"] * scale_px))))
                h0 = float(max(1, int(math.ceil(d["h"] * scale_px))))
            else:
                w0 = float(max(1, int(math.ceil(pts_c[:, 0].max())) + 1))
                h0 = float(max(1, int(math.ceil(pts_c[:, 1].max())) + 1))
            pts_r = rot_pts(pts_c, rk, w0, h0)
            out_uv[d["lp"], 0] = (px + pts_r[:, 0]) / R
            out_uv[d["lp"], 1] = (py + pts_r[:, 1]) / R
        else:
            blist, bplaced, bw, bh = payload
            w0 = float(max(1, int(math.ceil(bw * scale_px))))
            h0 = float(max(1, int(math.ceil(bh * scale_px))))
            for d in blist:
                bx, by, brot = bplaced[d["id"]]
                pts = d["pts"].copy()
                if brot:
                    pts = np.column_stack([pts[:, 1], d["w"] - pts[:, 0]])
                pts[:, 0] += bx
                pts[:, 1] += by
                pts_r = rot_pts(pts * scale_px, rk, w0, h0)
                out_uv[d["lp"], 0] = (px + pts_r[:, 0]) / R
                out_uv[d["lp"], 1] = (py + pts_r[:, 1]) / R

    for k, name in enumerate(swatch):
        cu, cv_, h = 1 - swatch_u / 2, (k + 0.5) / len(swatch), 2 / skin
        for i, dd in enumerate(((-h, -h), (h, -h), (0, h))):
            out_uv[ls[sobj == name] + i] = (cu + dd[0], cv_ + dd[1])

    clash, gap = _self_check(isl_data, out_uv)
    if clash:
        raise SystemExit(f"UV_REPACK: {clash} texels @2048 shared by two islands")

    flat = out_uv.ravel()
    orig_me.uv_layers["UV0"].data.foreach_set("uv", flat)
    orig_me.uv_layers.new(name="UV1").data.foreach_set("uv", flat)
    orig_me.uv_layers.active = orig_me.uv_layers["UV0"]

    bpy.data.objects.remove(tmp_ob, do_unlink=True)
    bpy.data.meshes.remove(tmp_me)
    pv.select_only(car)
    print(f"UV_REPACK {len(isl_data)} islands ({len(standalones)} standalone, {len(real_buckets)} buckets), "
          f"re-cut {len(bad1)} / planar {len(bad2)} islands, fallback_sp={len(bad2_sp)} faces, G={best_G:.4f}, "
          f"island overlap 0, closest mask zones {gap} px @2048")
