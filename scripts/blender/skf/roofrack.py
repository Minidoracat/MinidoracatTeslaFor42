"""TeslaRoofRack's models (the Cybertruck's, card #146; Cybercab, Semi and both Roadsters, card #578) and TeslaHitchRack's
(Model X, card #578); one per item, model <id>, file <NAME>_<id>: basket / deck: two crossbars on four feet on the roof,
the load frame on them, all along the roof's slope (or level), on the TeslaArmor palette (armor.py: same cells, same
check). The car's ROOF_RACK (cars/<car>.py) holds one entry per model id and says where: |x|, y pre-centre like ARMOR.
style "basket": armor.roof()'s tube basket (rails, posts, slats); "deck": a flat platform (flat bar edge, deck slats, a
wind fairing at the front); "bed": a level frame on punched steel side panels along the sails, from over the rear doors
to the bed's rear (no crossbar feet); "pod": a low closed box strapped to the roof; "hitch": a tray behind the tail on a
bar from the tow hitch (part TeslaHitchRack; the others TeslaRoofRack, pzveh.geometry). check() is armor.check(): no
triangle crosses the body or any door, the gate, the tonneau at any frame of its clip, nor hides a lamp from the game's
eight views; and the car's own TeslaArmor kit stays clear of it.

    "$B" -b --factory-startup --python scripts/blender/skf/convert.py -- roofrack     # these only, from the shipped car
"""
import json, math, os
import numpy as np
from mathutils import Vector
from mathutils.geometry import tessellate_polygon
import armor as am
import pzveh as pv


def load_floor(car, g, Ysh):
    """The rack's load floor (the crossbars' top): z = a + b y over its footprint, b the roof's slope there (0 when
    level), lifted so the crossbars' underside is `gap` over the highest roof under every station."""
    xe = max(g["x"], g.get("feet_x", 0) + 0.03)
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


def _poly_area(pts):
    """Signed area of a 2D polygon in (u, v); > 0 is CCW."""
    n = len(pts)
    return 0.5 * sum(pts[i][0] * pts[(i + 1) % n][1] - pts[(i + 1) % n][0] * pts[i][1] for i in range(n))


def _clean_poly(pts, eps=1e-6):
    """Drop near-duplicate and collinear vertices from a 2D polygon."""
    out = []
    for p in pts:
        if not out or math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > eps:
            out.append(p)
    if len(out) > 1 and math.hypot(out[0][0] - out[-1][0], out[0][1] - out[-1][1]) <= eps:
        out.pop()
    changed = True
    while changed and len(out) >= 3:
        changed = False
        nxt = []
        n = len(out)
        for i in range(n):
            a, b, c = out[(i - 1) % n], out[i], out[(i + 1) % n]
            ux, uy, vx, vy = b[0] - a[0], b[1] - a[1], c[0] - b[0], c[1] - b[1]
            lu, lv = math.hypot(ux, uy), math.hypot(vx, vy)
            if lu <= eps or lv <= eps or (abs(ux * vy - uy * vx) <= eps * lu * lv and ux * vx + uy * vy > 0):
                changed = True
            else:
                nxt.append(b)
        out = nxt
    return out


def _clip_hp(pts, a, b, c):
    """Sutherland-Hodgman clip of a 2D polygon against half-plane a*u + b*v + c >= 0."""
    if not pts:
        return []
    out = []
    n = len(pts)
    for i in range(n):
        p0, p1 = pts[i], pts[(i + 1) % n]
        d0, d1 = a * p0[0] + b * p0[1] + c, a * p1[0] + b * p1[1] + c
        if d0 >= 0:
            out.append(p0)
            if d1 < 0:
                t = d0 / (d0 - d1)
                out.append((p0[0] + t * (p1[0] - p0[0]), p0[1] + t * (p1[1] - p0[1])))
        elif d1 >= 0:
            t = d0 / (d0 - d1)
            out.append((p0[0] + t * (p1[0] - p0[0]), p0[1] + t * (p1[1] - p0[1])))
    return out


def _clip_poly(pts, hps):
    p = list(pts)
    for a, b, c in hps:
        p = _clip_hp(p, a, b, c)
        if len(p) < 3:
            return []
    return _clean_poly(p)


def _clip_segment(p0, p1, hps):
    """Clip a 2D segment against convex half-planes; return remaining length (0 if outside)."""
    t0, t1 = 0.0, 1.0
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    for a, b, c in hps:
        num = -(a * p0[0] + b * p0[1] + c)
        den = a * dx + b * dy
        if abs(den) < 1e-12:
            if num > 0:
                return 0.0
        else:
            t = num / den
            if den > 0:
                t0 = max(t0, t)
            else:
                t1 = min(t1, t)
        if t0 > t1:
            return 0.0
    return (t1 - t0) * math.hypot(dx, dy)


def _clip_tee(u, v, tee, inv, hps):
    """Clip a T or inverted-T slot against convex half-planes, splitting cleanly into 0, 1, or 2 simple polygons."""
    tw, th, tb, ts = tee
    hw, hh, hs = tw / 2, th / 2, ts / 2
    if not inv:
        vy = v - hh + tb
        full = [(u - hw, v - hh), (u + hw, v - hh), (u + hw, vy), (u + hs, vy),
                (u + hs, v + hh), (u - hs, v + hh), (u - hs, vy), (u - hw, vy)]
        bar = [(u - hw, v - hh), (u + hw, v - hh), (u + hw, vy), (u - hw, vy)]
        stem = [(u - hs, vy), (u + hs, vy), (u + hs, v + hh), (u - hs, v + hh)]
    else:
        vy = v + hh - tb
        full = [(u - hs, v - hh), (u + hs, v - hh), (u + hs, vy), (u + hw, vy),
                (u + hw, v + hh), (u - hw, v + hh), (u - hw, vy), (u - hs, vy)]
        bar = [(u - hw, vy), (u + hw, vy), (u + hw, v + hh), (u - hw, v + hh)]
        stem = [(u - hs, v - hh), (u + hs, v - hh), (u + hs, vy), (u - hs, vy)]
    cb, cs = _clip_poly(bar, hps), _clip_poly(stem, hps)
    if not cb and not cs:
        return []
    if not cs:
        return [cb]
    if not cb:
        return [cs]
    if _clip_segment((u - hs, vy), (u + hs, vy), hps) > 1e-5:
        cf = _clip_poly(full, hps)
        return [cf] if cf else []
    return [cb, cs]


def _accept_hole(p, min_area=2.0e-5, min_span=0.003):
    if len(p) < 3 or abs(_poly_area(p)) < min_area:
        return False
    us, vs = [q[0] for q in p], [q[1] for q in p]
    return (max(us) - min(us)) >= min_span and (max(vs) - min(vs)) >= min_span


def _edge_inward_hp(p0, p1, inset):
    """Half-plane inset by `inset` to the left of directed edge p0 -> p1 (inward for a CCW outer loop)."""
    du, dv = p1[0] - p0[0], p1[1] - p0[1]
    dn = math.hypot(du, dv)
    nx, ny = -dv / dn, du / dn
    return (nx, ny, -(nx * p0[0] + ny * p0[1]) - inset)


def bed(kit, car, g, P, Ysh):
    """A bed rack (style "bed"): a level frame from over the rear doors to the bed's rear, each side a punched steel
    panel (T / inverted-T checkerboard + small round holes + front/rear triangular cutouts) standing on the roof's side
    rail and sail, cross bars on the frame, 3 pairs of rubber feet, and a non-lighting lamp pod under the rearmost bar."""
    (yr, yf), (w, h) = (g["y"][0] + Ysh, g["y"][1] + Ysh), g["bar"]
    L = yf - yr
    xs = lambda y: float(np.interp(y, (yr, yf), (g["x"], g["x_front"])))   # noqa: E731  the panels' |x|: wider rearwards
    pt = g["panel"][1]
    z_top = P(0)
    zt = z_top - h / 2
    box = am.rect(-w / 2, w / 2, -h / 2, h / 2)

    # Two-segment lower edge (sill) following the roof rail / sail slope break, sill_gap above the highest sail point
    def roof_u(u):
        y = yf - u
        return max(car.roof(s * (xs(y) + dx), y) for s in (1, -1) for dx in (-pt, 0, pt))

    ub = L * g["sill_bend"]
    u1, u2 = np.linspace(0.0, ub, 15), np.linspace(ub, L, 15)
    vm1 = np.array([z_top - (roof_u(u) + g["sill_gap"]) for u in u1])
    vm2 = np.array([z_top - (roof_u(u) + g["sill_gap"]) for u in u2])
    c1, c2 = np.polyfit(u1, vm1, 1), np.polyfit(u2, vm2, 1)
    c1[1] -= (np.polyval(c1, u1) - vm1).max()
    c2[1] -= (np.polyval(c2, u2) - vm2).max()
    uk = float((c2[1] - c1[1]) / (c1[0] - c2[0])) if abs(c1[0] - c2[0]) > 1e-4 else ub
    if not (0.15 * L < uk < 0.85 * L):
        uk = ub
    u_all = np.linspace(0.0, L, 45)
    vm_all = np.array([z_top - (roof_u(u) + g["sill_gap"]) for u in u_all])
    v_raw = np.where(u_all <= uk, np.polyval(c1, u_all), np.polyval(c2, u_all))
    over = float((v_raw - vm_all).max())
    if over > 0:
        c1[1] -= over
        c2[1] -= over
    v_sill = lambda u: float(np.polyval(c1, u) if u <= uk else np.polyval(c2, u))   # noqa: E731

    u_ft, u_rt = g["front_rake"], L - g["rake"]
    outer = [(u_ft, 0.0), (u_rt, 0.0), (L, v_sill(L)), (uk, v_sill(uk)), (0.0, v_sill(0.0))]
    assert _poly_area(outer) > 0

    # Punch all holes in panel (u, v) coordinates
    du, dv = g["pitch"]
    tee = g["tee"]
    dot_r, dot_n, dot_dx = g["dot"]
    m_top, m_bot, m_end = g["margin"]
    hp_front = _edge_inward_hp(outer[4], outer[0], m_end)
    hp_rear = _edge_inward_hp(outer[1], outer[2], m_end)
    dot_ring = [(dot_r * math.cos(2 * math.pi * k / dot_n), dot_r * math.sin(2 * math.pi * k / dot_n))
                for k in range(dot_n)]

    holes = []
    segs = g["segments"]
    for idx, seg in enumerate(segs["panels"]):
        hps = [(0.0, 1.0, -m_top)]
        hps.append((1.0, -seg["sl"], -seg["ul"]) if seg["ul"] is not None else hp_front)
        hps.append((-1.0, seg["sr"], seg["ur"]) if seg["ur"] is not None else hp_rear)
        if seg["vbot"] is not None:
            hps.append((0.0, -1.0, seg["vbot"]))
        else:
            mb = seg.get("mbot", m_bot)
            c = c1 if idx == 0 else c2
            hps.append((c[0], -1.0, c[1] - mb))
        u_lo = (seg["ul"] if seg["ul"] is not None else 0.0) - tee[0]
        u_hi = (seg["ur"] + seg["sr"] * v_sill(L) if seg["ur"] is not None else L) + tee[0]
        c_lo = math.floor((u_lo - seg["u0"]) / du)
        c_hi = math.ceil((u_hi - seg["u0"]) / du)
        for col in range(c_lo, c_hi + 1):
            uc = seg["u0"] + col * du
            for row in range(6):
                vc = seg["v0"] + row * dv
                inv = bool((col + row + seg["parity"]) % 2)
                for p in _clip_tee(uc, vc, tee, inv, hps):
                    if _accept_hole(p):
                        holes.append(p)
                if not inv and row < 4:
                    vd = vc + dv / 2
                    for sx in (-dot_dx, dot_dx):
                        dp = _clip_poly([(uc + sx + rx, vd + ry) for rx, ry in dot_ring], hps)
                        if _accept_hole(dp):
                            holes.append(dp)

    # Triangular cutouts (front tip uses front sill c1; rear slanted section uses rear sill c2)
    tri_hps_f = [(0.0, 1.0, -0.015), _edge_inward_hp(outer[4], outer[0], 0.008), (c1[0], -1.0, c1[1] - 0.008)]
    tri_hps_r = [(0.0, 1.0, -0.015), _edge_inward_hp(outer[1], outer[2], 0.010), (c2[0], -1.0, c2[1] - 0.010)]
    for tri in segs["tris"]:
        t = list(tri) if _poly_area(tri) > 0 else list(reversed(tri))
        tp = _clip_poly(t, tri_hps_f if sum(p[0] for p in t) / len(t) < uk else tri_hps_r)
        if _accept_hole(tp, min_area=1.5e-5):
            holes.append(tp)

    # Tessellate 2D punched panel once and verify exact area conservation
    outer_ccw = list(outer) if _poly_area(outer) > 0 else list(reversed(outer))
    holes_cw = [list(h) if _poly_area(h) < 0 else list(reversed(h)) for h in holes]
    loops_2d = [outer_ccw] + holes_cw
    pts_2d = [p for loop in loops_2d for p in loop]
    raw_tris = tessellate_polygon([[Vector((p[0], p[1])) for p in loop] for loop in loops_2d])
    tris_ccw = []
    tri_area = 0.0
    for a, b, c in raw_tris:
        p0, p1, p2 = pts_2d[a], pts_2d[b], pts_2d[c]
        cr = (p1[0] - p0[0]) * (p2[1] - p0[1]) - (p1[1] - p0[1]) * (p2[0] - p0[0])
        if abs(cr) < 1e-12:
            continue
        tri_area += 0.5 * abs(cr)
        tris_ccw.append((a, b, c) if cr > 0 else (a, c, b))
    exp_area = abs(_poly_area(outer_ccw)) - sum(abs(_poly_area(h)) for h in holes_cw)
    if abs(tri_area - exp_area) > 1e-4:
        raise SystemExit(f"bed rack panel tessellation area mismatch: got {tri_area:.6f}, expected {exp_area:.6f}")

    # Build left and right punched steel panels (front face, back face, outer rim + hole walls, split verts for sharp edges)
    for s in (1, -1):
        def to_3d(u, v, x_off):
            y = yf - u
            return (s * xs(y) + x_off, y, z_top - v)

        V_hi = [to_3d(u, v, pt / 2) for u, v in pts_2d]
        V_lo = [to_3d(u, v, -pt / 2) for u, v in pts_2d]
        kit.add(V_hi, tris_ccw, "steel", "piece")                               # +X face
        kit.add(V_lo, [(a, c, b) for a, b, c in tris_ccw], "steel", "piece")    # -X face
        wV, wT = [], []
        for loop in loops_2d:
            m = len(loop)
            for i in range(m):
                p0, p1 = loop[i], loop[(i + 1) % m]
                base = len(wV)
                wV += [to_3d(p0[0], p0[1], pt / 2), to_3d(p1[0], p1[1], pt / 2),
                       to_3d(p0[0], p0[1], -pt / 2), to_3d(p1[0], p1[1], -pt / 2)]
                wT += [(base, base + 2, base + 3), (base, base + 3, base + 1)]
        kit.add(wV, wT, "steel", "piece")

        # Top inward flange rail (flush with panel inner face, no z-fighting with outer steel face)
        rail_x = lambda y: s * (xs(y) - pt / 2 - w / 2 - 0.0005)   # noqa: E731
        yf_top, yr_top = yf - u_ft, yf - u_rt
        kit.sweep([(rail_x(yr_top), yr_top, zt), (rail_x(yf_top), yf_top, zt)], box, smooth=False)

        # 3 rubber feet standing on the sail up to the panel's lower edge
        for y in [fy + Ysh for fy in g["feet"]]:
            zr = max(car.roof(s * xs(y) + dx, y + dy) for dx in (-0.012, 0, 0.012) for dy in (-0.03, 0, 0.03))
            z_bot = z_top - v_sill(yf - y)
            kit.sweep([(s * xs(y), y, zr + am.STANDOFF), (s * xs(y), y, z_bot)],
                      am.rect(-0.012, 0.012, -0.03, 0.03), cell="rubber", tag="mount", up=(0, 1, 0), smooth=False)

    # 5 cross bars between the left and right panels' inner faces
    bars = [y + Ysh for y in g["bars"]]
    for y in bars:
        x_in = xs(y) - pt / 2 - 0.001
        kit.sweep([(-x_in, y, zt), (x_in, y, zt)], box, smooth=False)

    # Lamp pod housing under the rearmost cross bar (outer shape only, lights nothing)
    lw, ld, lh = g["lamp"]
    yl, zl = min(bars), zt - h / 2 - lh / 2
    kit.sweep([(-lw / 2, yl, zl), (lw / 2, yl, zl)], am.rect(-ld / 2, ld / 2, -lh / 2, lh / 2), cell="mount", smooth=False)


def pod(kit, car, g, P, Ysh):
    """A low closed box on the load floor, `h` tall at its highest, its shell rounded and falling towards the nose; a
    strap over it at each of `bars`, on two rubber feet at +-feet_x."""
    yr, yf = g["y"][0] + Ysh, g["y"][1] + Ysh
    ys = np.linspace(yr, yf, 21)
    t = (ys - yr) / (yf - yr)                                           # 0 the tail, 1 the nose
    half = g["x"] * (1 - np.abs(2 * t - 1) ** 5 * (0.10 + 0.22 * (t > 0.5)))
    tall = g["h"] * (1 - 0.30 * np.clip(1 - t / 0.25, 0, 1) ** 2 - 0.72 * np.clip((t - 0.45) / 0.55, 0, 1) ** 2)
    arc = np.linspace(0, math.pi, 17)
    n = len(arc)

    def ring(w, h, y, off=0.0):             # one cross section, a rounded box, from +x over the top to -x
        return [((w + off) * math.copysign(abs(math.cos(q)) ** 0.45, math.cos(q)), y,
                 P(y) + (h + off) * abs(math.sin(q)) ** 0.55) for q in arc]

    V = np.array([p for w, h, y in zip(half, tall, ys) for p in ring(w, h, y)])
    T = []
    for i in range(len(ys) - 1):            # the last strip (n - 1 -> 0) is the flat floor
        for j in range(n):
            a, b, c, d = i * n + j, i * n + (j + 1) % n, (i + 1) * n + j, (i + 1) * n + (j + 1) % n
            T += [(a, b, c), (b, d, c)]
    nose = (len(ys) - 1) * n
    T += [q for j in range(1, n - 1) for q in ((0, j + 1, j), (nose, nose + j, nose + j + 1))]
    mid = V.mean(0)                         # a convex box: every face looks away from its middle
    out = lambda f: np.cross(V[f[1]] - V[f[0]], V[f[2]] - V[f[0]]) @ (V[list(f)].mean(0) - mid) > 0    # noqa: E731
    kit.add(V, [f if out(f) else (f[0], f[2], f[1]) for f in T], "shell", "piece")
    sw, st = g["bar"]
    for y in [y + Ysh for y in g["bars"]]:
        kit.sweep(ring(np.interp(y, ys, half), np.interp(y, ys, tall), y, st), am.rect(-sw / 2, sw / 2, -st, st),
                  cell="rubber", up=(1, 0, 0), smooth=False)
        for x in (-g["feet_x"], g["feet_x"]):
            zr = max(car.roof(x + dx, y + dy) for dx in (-0.03, 0, 0.03) for dy in (-0.03, 0, 0.03))
            kit.sweep([(x, y, zr + am.STANDOFF), (x, y, P(y) + st)], am.rect(-0.022, 0.022, -0.03, 0.03),
                      cell="rubber", tag="mount", up=(0, 1, 0), smooth=False)


def hitch(kit, car, g, zmid, Ysh):
    """A cargo tray behind the tail (heights over the ground, like ARMOR's): its bar bolts under the floor (`mount`: y),
    runs back under the rear guard at `low`, turns up at `ball` (y: the tow hitch) and carries the tray at `z`."""
    x, (yr, yf), z = g["x"], (g["y"][0] + Ysh, g["y"][1] + Ysh), g["z"] - zmid
    r, c = g["r"], am.circle(g["r"], g["sides"])
    (w, h), low, ball, y0 = g["bar"], g["low"] - zmid, g["ball"] + Ysh, g["mount"] + Ysh
    kit.sweep([(0, y0 + 0.04, low), (0, ball, low), (0, ball, z - r - h / 2), (0, yr + 0.06, z - r - h / 2)],
              am.rect(-w / 2, w / 2, -h / 2, h / 2), smooth=False)
    under = [car.hit((dx, y0 + dy, -4), (0, 0, 1)) for dx in np.linspace(-w, w, 9) for dy in np.linspace(-0.04, 0.04, 9)]
    kit.sweep([(0, y0, low), (0, y0, min(p[2] for p in under) - am.STANDOFF)], am.rect(-w, w, -0.04, 0.04),
              cell="mount", tag="mount", up=(0, 1, 0), smooth=False)
    frame = [(-x, yr), (x, yr), (x, yf), (-x, yf)]
    for lift in (0, g["rail"]):
        kit.sweep(am.fillet([(a, y, z + lift) for a, y in frame], g["corner"], closed=True), c, closed=True)
    for a, y in [(s * x, y) for s in (1, -1) for y in (yr + g["corner"], yf - g["corner"])] + \
            [(s * x / 2, y) for s in (1, 0, -1) for y in (yr, yf)]:
        kit.sweep([(a, y, z), (a, y, z + g["rail"])], c, up=(0, 1, 0))
    for y in np.linspace(yr, yf, g["slats"] + 2)[1:-1]:
        kit.sweep([(-x, y, z), (x, y, z)], am.circle(g["slat_r"], g["sides"]))


def build_kit(car, zmid, cy, g):
    Ysh = -cy
    kit = am.Kit()
    if g["style"] == "hitch":
        hitch(kit, car, g, zmid, Ysh)
        return kit
    P = load_floor(car, g, Ysh)
    if g["style"] in ("bed", "pod"):        # their own feet, not crossbars on four posts
        {"bed": bed, "pod": pod}[g["style"]](kit, car, g, P, Ysh)
    else:
        bars(kit, car, g, P, Ysh)
        {"basket": basket, "deck": deck}[g["style"]](kit, g, P, Ysh)
    return kit


def build(zmid=None, cy=None):
    """Build each of the car's racks (ROOF_RACK, one per model id), check it (armor.check), write <NAME>_<id>.fbx.
    zmid, cy: the body's centring in stage_build, on the car it just built; else (cy: convert.py's script_cy) the car as
    shipped (armor.Shipped). -> {model id: its triangles}."""
    if zmid is None:
        car = am.Shipped()
        geo = car.geo
        zmid = geo["zmid"]
    else:
        car, geo = am.Car(), json.load(open(os.path.join(pv.TMP, "geometry.json")))
    worn = os.path.join(pv.VEH_DIR, pv.NAME + "_Armor.fbx")
    others = [("armour kit", v, t) for v, t, _ in pv.read_fbx(worn)] if os.path.isfile(worn) else []
    os.makedirs(pv.TMP, exist_ok=True)
    tris = {}
    for mid, g in pv.CAR["ROOF_RACK"].items():
        kit = build_kit(car, zmid, cy, g)
        ob = am.mesh(kit)
        ob.name = ob.data.name = f"{pv.NAME}_{mid}"
        res, bad = am.check(car, ob, kit, zmid, cy, geo, others)
        V = np.concatenate(kit.V)
        res = {"tris": len(ob.data.polygons), "bbox": [V.min(0).round(4).tolist(), V.max(0).round(4).tolist()], **res}
        json.dump(res, open(os.path.join(pv.TMP, f"roofrack_check_{mid}.json"), "w"), indent=1)
        print("ROOFRACK", mid, json.dumps(res))
        if bad:
            raise SystemExit(f"{pv.NAME} {mid}: fails {bad} (TMP/roofrack_check_{mid}.json)")
        pv.export_fbx(ob, os.path.join(pv.VEH_DIR, f"{pv.NAME}_{mid}.fbx"))
        tris[mid] = len(ob.data.polygons)
    am.texture()
    return tris
