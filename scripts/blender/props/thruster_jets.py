"""TeslaThruster's jets (part TeslaThruster, models Lift / Side / Rear; roadster2.md): one static mesh per group in
the body's frame (part model offset 0, as armor.py), per nozzle two open cones: a thin bright core (uv v 0..1) and a
wider faint sheath (v 2..3); the lift group's v runs 4 higher (LIFT_V), which picks the shader's lift look. Shader
MinidoracatTesla_jet draws them procedurally (no texture: it runs as a vehicle shader for the time uniform, and that
path binds the car's skin, shaders/MinidoracatTesla_jet.frag).
Also writes the landing fog's mounds MinidoracatTesla/JetFog1..6 (tall dual-peak, tall right-peak with hole, mid cleft,
low dense, wide wispy, pre-touchdown thin) and the ground glow JetGlow (client ThrusterFx.lua; not under Vehicles/:
verify_local reads those as car skins).

Nozzles: `nozzles` of temp/skf_r2/roadster2_lines.json (R2Body's prep frame: metres, +Y front, +Z up, -X car left,
ground z = 0, y = 0 at mid-length) taken to the mesh frame with temp/skf_r2/geometry.json (centre_y, zmid; grid);
either file missing -> the estimate below (no official dimensions yet). A cone's u runs 0 at the nozzle to 1 at its
far end, v around it.

    "$B" -b --factory-startup --python scripts/blender/props/thruster_jets.py -- [--lines F] [--geom F] [--out DIR] [--tex-only]
"""
import json, math, os, sys
import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
MEDIA = os.path.join(REPO, "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media")
K = 0.826                       # grid per metre (pzveh.K)
NAME = "MinidoracatTesla_Roadster2_Jet"
# Estimate (metres, prep frame) for a ~4.3 m car: lift under the wheels, side at the nose corners, rear four in the
# diffuser. Replace by R2Body's nozzles once the body exists.
ESTIMATE = {"lift": [[-0.55, 1.30, 0.22], [0.55, 1.30, 0.22], [-0.55, -1.30, 0.22], [0.55, -1.30, 0.22]],
            "side": [[-0.95, 1.75, 0.45], [0.95, 1.75, 0.45]],
            "rear": [[-0.62, -2.15, 0.45], [-0.25, -2.15, 0.45], [0.25, -2.15, 0.45], [0.62, -2.15, 0.45]],
            "r": 0.06}
GEOM_ESTIMATE = {"centre_y": 0.0, "zmid": 0.50}
# Per group: direction (mesh frame; side: outward by the nozzle's x), length (metres), far-end radius of the core and of
# the sheath, the core's share of the length. Narrow at the nozzle; the lift sheath spreads to about two wheels wide at
# the ground from 3 m, steam fanning out into fog (f2-kickflip-replay 11m27; the user's pick of the r2fx-sp-12
# look-alikes, V2: 0.60 m x 1.6); the boost jets are short and merged into one bundle a side (four side by side read as
# a comb, r2fx-sp-8; thrust-060 17m27).
SHAPE = {"lift": ((0, 0, -1), 4.0, 0.14, 0.96, 0.7), "side": (None, 1.2, 0.05, 0.24, 0.7),
         "rear": ((0, -1, 0), 1.6, 0.16, 0.50, 0.7)}
LIFT_V = 4.0
RINGS, SIDES = 10, 16


def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"lines": os.path.join(REPO, "temp/skf_r2/roadster2_lines.json"),
         "geom": os.path.join(REPO, "temp/skf_r2/geometry.json"),
         "out": MEDIA, "tex-only": False}
    i = 0
    while i < len(a):
        if a[i] == "--tex-only":
            o["tex-only"] = True
            i += 1
        elif i + 1 < len(a):
            o[a[i].lstrip("-")] = a[i + 1]
            i += 2
        else:
            i += 1
    return o


def table(o):
    noz, geom = ESTIMATE, GEOM_ESTIMATE
    if os.path.isfile(o["lines"]):
        noz = json.load(open(o["lines"], encoding="utf-8")).get("nozzles") or ESTIMATE
    if os.path.isfile(o["geom"]):
        geom = json.load(open(o["geom"], encoding="utf-8"))
    src = "lines" if noz is not ESTIMATE else "estimate"
    print(f"jets: nozzles from {src}, centre_y={geom['centre_y']:.3f} zmid={geom['zmid']:.3f}")
    to_mesh = lambda p: np.array([p[0] * K, p[1] * K - geom["centre_y"], p[2] * K - geom["zmid"]])  # noqa: E731
    return {g: [to_mesh(p) for p in noz[g]] for g in ("lift", "side", "rear")}, noz.get("r", 0.06) * K


def cone(p0, d, length, r0, r1, v0=0.0):
    """Open tube from p0 along unit d: verts, quads (outward), uv per quad corner (u along, v around from v0)."""
    d = np.asarray(d, float)
    a = np.array([1.0, 0, 0]) if abs(d[0]) < 0.9 else np.array([0, 1.0, 0])
    e1 = np.cross(d, a); e1 /= np.linalg.norm(e1)
    e2 = np.cross(d, e1)
    verts, quads, uvs = [], [], []
    for i in range(RINGS + 1):
        t = i / RINGS
        r = r0 + (r1 - r0) * t ** 0.75
        for j in range(SIDES + 1):          # seam duplicated so v runs 0..1
            th = 2 * math.pi * j / SIDES
            verts.append(p0 + d * length * t + r * (math.cos(th) * e1 + math.sin(th) * e2))
    for i in range(RINGS):
        for j in range(SIDES):
            a0, b0 = i * (SIDES + 1) + j, (i + 1) * (SIDES + 1) + j
            quads.append((a0, a0 + 1, b0 + 1, b0))      # e1 x e2 = d: counter-clockwise seen from outside
            uvs.append([(i / RINGS, v0 + j / SIDES), (i / RINGS, v0 + (j + 1) / SIDES),
                        ((i + 1) / RINGS, v0 + (j + 1) / SIDES), ((i + 1) / RINGS, v0 + j / SIDES)])
    return verts, quads, uvs


def build(group, nozzles, r0):
    d0, length, r_core, r_sheath, core = SHAPE[group]
    if group == "rear" and len(nozzles) > 2:   # one bundle a side, as wide at the nozzle as the pair it covers
        sides = [[p for p in nozzles if p[0] < 0], [p for p in nozzles if p[0] >= 0]]
        r0 += max(abs(s[0][0] - s[-1][0]) for s in sides) / 2
        nozzles = [np.mean(s, axis=0) for s in sides]
    V, Q, U = [], [], []
    v0 = LIFT_V if group == "lift" else 0.0
    for p in nozzles:
        d = d0 or (float(np.sign(p[0])), 0.0, 0.0)
        for v, q, u in (cone(p, d, length * core * K, r0 * 0.8, r_core * K, v0),
                        cone(p, d, length * K, r0 * 1.3, r_sheath * K, v0 + 2.0)):
            Q += [tuple(k + len(V) for k in f) for f in q]
            V += v
            U += u
    me = bpy.data.meshes.new(group)
    me.from_pydata([tuple(x) for x in V], [], Q)
    uv = me.uv_layers.new(name="UVMap")
    uv.data.foreach_set("uv", np.array(U, np.float32).ravel())
    me.update()
    ob = bpy.data.objects.new(NAME + group.capitalize(), me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def export_fbx(ob, path):
    """pzveh.export_fbx (same axes as the body, so offset 0 lines up)."""
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH"},
                             apply_scale_options="FBX_SCALE_UNITS", bake_space_transform=True,
                             axis_forward="-Z", axis_up="Y", mesh_smooth_type="OFF",
                             add_leaf_bones=False, bake_anim=False, path_mode="STRIP")


def save_png(arr, path):
    """arr: rows bottom-up (Blender pixel order), RGBA 0..1."""
    h, w = arr.shape[:2]
    img = bpy.data.images.new(os.path.basename(path), w, h, alpha=True)
    img.pixels.foreach_set(np.ascontiguousarray(arr, np.float32).ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()


def value_noise(h, w, cells, rng):
    """Smooth noise 0..1: random cells x cells grid, bicubic-ish (smoothstep) upsampled to h x w."""
    g = rng.random((cells + 1, cells + 1))
    y, x = np.meshgrid(np.linspace(0, cells, h, endpoint=False), np.linspace(0, cells, w, endpoint=False), indexing="ij")
    i, j = y.astype(int), x.astype(int)
    fy, fx = y - i, x - j
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    top = g[i, j] * (1 - fx) + g[i, j + 1] * fx
    bot = g[i + 1, j] * (1 - fx) + g[i + 1, j + 1] * fx
    return top * (1 - fy) + bot * fy


def _build_spheres(w, h, rng, kind, stretch):
    """Build 3-tier sphere hierarchy: 4 large -> 6 mid on upper half -> 3 small each (100 spheres total)."""
    # Large base layouts per variant: (cx_frac, cy_frac, r_hfrac, cz)
    layouts = {
        1: [(0.36, 0.49, 0.27, 0.35), (0.25, 0.36, 0.22, 0.65),
            (0.51, 0.38, 0.24, 0.82), (0.76, 0.39, 0.23, 0.48)],   # peak left, right notch -> dual unequal peaks, balanced CoM
        2: [(0.17, 0.36, 0.28, 0.55), (0.37, 0.57, 0.24, 0.42),
            (0.60, 0.55, 0.24, 0.72), (0.68, 0.34, 0.19, 0.86)],   # peak right, waist hole, balanced CoM
        3: [(0.36, 0.44, 0.26, 0.50), (0.25, 0.31, 0.22, 0.78),
            (0.64, 0.43, 0.25, 0.60), (0.75, 0.31, 0.21, 0.35)],   # top-down channel, lower body connected
        4: [(0.24, 0.33, 0.28, 0.42), (0.41, 0.38, 0.30, 0.82),
            (0.58, 0.36, 0.29, 0.56), (0.75, 0.32, 0.27, 0.70)],   # dense base, no holes
        5: [(0.23, 0.35, 0.24, 0.38), (0.40, 0.44, 0.28, 0.78),
            (0.60, 0.40, 0.27, 0.55), (0.76, 0.33, 0.23, 0.85)],   # 1.8x horizontal stretch, wispy ends
        6: [(0.24, 0.36, 0.24, 0.45), (0.42, 0.45, 0.27, 0.82),
            (0.60, 0.42, 0.27, 0.52), (0.76, 0.35, 0.23, 0.72)],   # 2.4x horizontal stretch, thin fog
    }
    spheres = []
    for cx_f, cy_f, r_f, cz in layouts[kind]:
        r0 = r_f * h * rng.uniform(0.95, 1.05)
        rx0 = min(r0 * stretch, 0.25 * w)
        cx0 = np.clip(cx_f * w + rng.uniform(-0.02, 0.02) * w, rx0 * 0.72 + 8, w - rx0 * 0.72 - 8)
        cy0 = np.clip(cy_f * h + rng.uniform(-0.02, 0.02) * h, r0 * 0.65 + 6, h - r0 * 0.85 - 6)
        spheres.append((cx0, cy0, cz, rx0, r0, r0, 1.15))
        # 6 mid spheres on upper half of each large sphere
        for m in range(6):
            ang = math.pi * (-0.06 + 1.12 * (m + rng.uniform(0.18, 0.82)) / 6.0)
            r1 = r0 * rng.uniform(0.48, 0.62)
            rx1 = r1 * stretch
            dist1 = r0 * rng.uniform(0.45, 0.74)
            cx1 = np.clip(cx0 + math.cos(ang) * dist1 * stretch, rx1 * 0.72 + 6, w - rx1 * 0.72 - 6)
            cy1 = np.clip(cy0 + math.sin(ang) * dist1, r1 * 0.60 + 5, h - r1 * 0.90 - 5)
            cz1 = cz + rng.uniform(-0.24, 0.34)
            spheres.append((cx1, cy1, cz1, rx1, r1, r1, 0.85))
            # 3 small spheres on upper/outer side of each mid sphere
            for s in range(3):
                sang = ang + rng.uniform(-0.65, 0.65)
                r2 = r1 * rng.uniform(0.48, 0.65)
                rx2 = r2 * stretch
                dist2 = r1 * rng.uniform(0.42, 0.72)
                cx2 = np.clip(cx1 + math.cos(sang) * dist2 * stretch, rx2 * 0.70 + 5, w - rx2 * 0.70 - 5)
                cy2 = np.clip(cy1 + math.sin(sang) * dist2, r2 * 0.55 + 5, h - r2 * 0.92 - 5)
                cz2 = cz1 + rng.uniform(-0.20, 0.25)
                spheres.append((cx2, cy2, cz2, rx2, r2, r2, 0.62))
    return spheres


def _aniso_noise(h, w, cy, cx, rng):
    """Smooth value noise with independent y/x grid resolution (allows isotropic or horizontal streaks)."""
    g = rng.random((cy + 1, cx + 1))
    y, x = np.meshgrid(np.linspace(0, cy, h, endpoint=False), np.linspace(0, cx, w, endpoint=False), indexing="ij")
    i, j = y.astype(int), x.astype(int)
    fy, fx = y - i, x - j
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    top = g[i, j] * (1 - fx) + g[i, j + 1] * fx
    bot = g[i + 1, j] * (1 - fx) + g[i + 1, j + 1] * fx
    return top * (1 - fy) + bot * fy


def _iso_noise(h, w, cell_px, rng):
    """Aspect-ratio aware smooth noise with roughly square cells of `cell_px` pixels."""
    return _aniso_noise(h, w, max(3, int(round(h / cell_px))), max(3, int(round(w / cell_px))), rng)


def _blur_2d(arr, sigma):
    """Separable 2D Gaussian blur (edge-padded) using pure numpy."""
    if sigma <= 0.0:
        return arr
    rad = max(1, int(math.ceil(2.5 * sigma)))
    k_x = np.arange(-rad, rad + 1, dtype=np.float64)
    ker = np.exp(-0.5 * (k_x / sigma) ** 2)
    ker /= np.sum(ker)
    tmp = np.pad(arr, ((0, 0), (rad, rad)), mode="edge")
    out_x = np.zeros_like(arr, dtype=np.float64)
    for i, wt in enumerate(ker):
        out_x += wt * tmp[:, i:i + arr.shape[1]]
    tmp_y = np.pad(out_x, ((rad, rad), (0, 0)), mode="edge")
    out = np.zeros_like(arr, dtype=np.float64)
    for i, wt in enumerate(ker):
        out += wt * tmp_y[i:i + arr.shape[0], :]
    return out


def _soften_alpha_edge(a, sigma):
    """Apply small-radius blur to alpha edges only (keeps core opacity intact and RGB untouched)."""
    if sigma <= 0.0:
        return a
    ab = _blur_2d(a, sigma)
    # Blend strongly across the 0..0.88 edge transition without thinning the dense core
    w_edge = np.clip((0.90 - a) / 0.75, 0.0, 1.0)
    return np.clip(a * (1.0 - w_edge) + ab * w_edge, 0.0, 1.0)


def _fit_to_canvas(arr, target_bot, target_w_frac=0.955, top_margin=4, post_blur=0.0):
    """Soften edges first, crop alpha > 0.10 bbox, uniformly scale to span >= 94% width, align bottom & CoM."""
    h, w, _ = arr.shape
    a = arr[..., 3]
    if post_blur > 0.0:
        a = _soften_alpha_edge(a, post_blur * 0.85)
    mask = a > 0.10
    if not np.any(mask):
        return arr
    ys, xs = np.where(mask)
    x0, x1 = int(xs.min()), int(xs.max())
    y0, y1 = int(ys.min()), int(ys.max())   # rows bottom-up: y0 is bottom, y1 is top
    bw = x1 - x0 + 1
    bh = y1 - y0 + 1

    # Horizontal alpha centre of mass in source coordinates
    a_sum = float(np.sum(a))
    cx_src = float(np.sum(a * (np.arange(w, dtype=np.float64)[None, :])) / max(1e-6, a_sum))

    s_w = (target_w_frac * w) / bw
    s_h = (h - target_bot - top_margin) / bh
    s = min(s_w, s_h)

    # Place bottom at target_bot, and shift horizontally so CoM lands near canvas centre w/2
    tx_ideal = (w / 2.0) - (cx_src - x0) * s
    tx = float(np.clip(tx_ideal, 2.0, max(2.0, w - 2.0 - bw * s)))
    ty = float(target_bot)

    dst_y, dst_x = np.meshgrid(np.arange(h, dtype=np.float64), np.arange(w, dtype=np.float64), indexing="ij")
    src_x = (dst_x - tx) / s + x0
    src_y = (dst_y - ty) / s + y0

    in_bounds = (src_x >= 0.0) & (src_x <= w - 1.0) & (src_y >= 0.0) & (src_y <= h - 1.0)
    sx_c = np.clip(src_x, 0.0, w - 1.0)
    sy_c = np.clip(src_y, 0.0, h - 1.0)
    ix0 = np.floor(sx_c).astype(int)
    iy0 = np.floor(sy_c).astype(int)
    ix1 = np.minimum(ix0 + 1, w - 1)
    iy1 = np.minimum(iy0 + 1, h - 1)
    fx = sx_c - ix0
    fy = sy_c - iy0
    w00 = (1.0 - fy) * (1.0 - fx)
    w01 = (1.0 - fy) * fx
    w10 = fy * (1.0 - fx)
    w11 = fy * fx

    out = np.zeros_like(arr)
    for c in range(3):
        ch = arr[..., c]
        out[..., c] = ch[iy0, ix0] * w00 + ch[iy0, ix1] * w01 + ch[iy1, ix0] * w10 + ch[iy1, ix1] * w11
    a_res = a[iy0, ix0] * w00 + a[iy0, ix1] * w01 + a[iy1, ix0] * w10 + a[iy1, ix1] * w11
    a_res = np.where(in_bounds, a_res, 0.0)
    # Softly guard canvas top/side edges (leave bottom intact at target_bot)
    a_res *= np.clip(np.minimum(dst_x + 0.5, w - dst_x - 0.5) / 2.0, 0.0, 1.0)
    a_res *= np.clip((h - 1.0 - dst_y) / 2.0, 0.0, 1.0)
    out[..., 3] = a_res
    return out


def mound_texture(path, w, h, seed, kind=1, stretch=1.0, alpha_scale=1.0,
                  target_bot=10, edge_tight=1.0, post_blur=0.0):
    """One mound of landing fog (IsoMarkers: bottom centre on its tile, its own size, no scaling;
    IsoSprite.renderTextureWithDepth). 3-tier sphere cluster (4 -> 6 -> 3) with ~5% domain warp, front-sphere
    normal lighting from upper-left-front, tightened soft edge with wispy noise and uneven base fade, then fitted
    to match the target canvas span, bottom clearance and horizontal centre of mass."""
    rng = np.random.default_rng(seed)
    y, x = np.meshgrid(np.arange(h) + 0.5, np.arange(w) + 0.5, indexing="ij")   # y up from bottom row
    # ~5% coordinate warp so spheres are not perfect circles
    wx = (0.62 * value_noise(h, w, 5, rng) + 0.38 * value_noise(h, w, 10, rng) - 0.5) * 2.0
    wy = (0.62 * value_noise(h, w, 5, rng) + 0.38 * value_noise(h, w, 10, rng) - 0.5) * 2.0
    xw = x + 0.05 * w * wx
    yw = y + 0.05 * h * wy

    spheres = _build_spheres(w, h, rng, kind, stretch)
    d = np.zeros((h, w))
    z_max = np.full((h, w), -1e9)
    r_norm = 1.30

    # Pass 1: accumulate density and smooth front-most surface height (no hard cut at qn=1)
    for cx, cy, cz, rx, ry, rz, amp in spheres:
        dx = (xw - cx) / rx
        dy = (yw - cy) / ry
        q = dx * dx + dy * dy
        d += amp * np.exp(-2.12 * edge_tight * (q ** 1.48))
        dz_smooth = np.exp(-0.85 * q / (r_norm * r_norm))
        z_surf = cz + (rz / h) * dz_smooth * 1.45 - 0.34 * q
        z_max = np.maximum(z_max, z_surf)

    # Pass 2: smooth softmax blend of front-most sphere normal (zero hard seam lines)
    beta = 14.5
    w_sum = np.full((h, w), 1e-8)
    snx = np.zeros((h, w))
    sny = np.zeros((h, w))
    snz = np.full((h, w), 1e-8)
    for cx, cy, cz, rx, ry, rz, amp in spheres:
        dx = (xw - cx) / rx
        dy = (yw - cy) / ry
        q = dx * dx + dy * dy
        dz_smooth = np.exp(-0.85 * q / (r_norm * r_norm))
        z_surf = cz + (rz / h) * dz_smooth * 1.45 - 0.34 * q
        wt = amp * np.exp(-1.10 * q) * np.exp(np.clip(beta * (z_surf - z_max), -35.0, 0.0))
        w_sum += wt
        snx += wt * (dx / r_norm)
        sny += wt * (dy / r_norm)
        snz += wt * np.maximum(0.20, dz_smooth)

    nx = snx / w_sum
    ny = sny / w_sum
    nz = snz / w_sum
    # Aspect-aware vapor turbulence in normal so wide/low sprites don't get horizontal stripes
    turb = 0.55 * _iso_noise(h, w, 24.0, rng) + 0.45 * _iso_noise(h, w, 11.0, rng)
    tgy, tgx = np.gradient(turb)
    nx += tgx * 3.8
    ny += tgy * 3.8
    nlen = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-8
    nx, ny, nz = nx / nlen, ny / nlen, nz / nlen

    # Macro silhouette shaping per variant (notches, hole, channel)
    if kind == 1:
        # Notch on the right creating two unequal peaks while keeping the lower waist connected
        notch = ((xw - 0.62 * w) / (0.09 * w)) ** 2 + ((yw - 0.96 * h) / (0.34 * h)) ** 2
        d *= 1.0 - 0.76 * np.exp(-1.6 * notch)
    elif kind == 2:
        # Translucent/open oval hole in the waist
        hole = ((xw - 0.44 * w) / (0.072 * w)) ** 2 + ((yw - 0.43 * h) / (0.095 * h)) ** 2
        d *= 1.0 - 0.96 * np.exp(-1.8 * (hole ** 1.4))
    elif kind == 3:
        # Top-down canyon channel that stays connected along the lower mound
        d += 0.65 * np.exp(-(((xw - 0.50 * w) / (0.15 * w)) ** 2 + ((yw - 0.31 * h) / (0.14 * h)) ** 2))
        cx_chan = 0.50 * w + 0.03 * w * (yw / h - 0.5)
        chan_x = ((xw - cx_chan) / (0.068 * w)) ** 2
        chan_y = np.clip((yw - 0.45 * h) / (0.36 * h), 0.0, 1.0)
        d *= 1.0 - 0.85 * np.exp(-1.7 * chan_x) * (chan_y ** 0.8)
    elif kind == 4:
        # Extra dense bottom core
        d *= 1.18 + 0.25 * np.exp(-((yw - 0.30 * h) / (0.24 * h)) ** 2)

    # Alpha tightening + wispy edge + uneven base fade (no hard bottom cut line)
    n_med = 0.55 * _iso_noise(h, w, 36.0, rng) + 0.45 * _iso_noise(h, w, 16.0, rng)
    k_den = 2.05 if kind == 1 else 1.70
    a0 = 1.0 - np.exp(-k_den * d * (0.68 + 0.64 * n_med))
    a = np.clip((a0 - 0.18) / 0.62, 0.0, 1.0)

    if stretch > 1.3:
        wisp = 0.55 * _aniso_noise(h, w, 18, 7, rng) + 0.45 * _aniso_noise(h, w, 32, 13, rng)
        end_band = np.clip((np.abs(2.0 * x / w - 1.0) - 0.48) / 0.42, 0.0, 1.0)
        a *= 1.0 - end_band * 0.42 * (1.0 - wisp)
    else:
        wisp = 0.55 * _iso_noise(h, w, 15.0, rng) + 0.45 * _iso_noise(h, w, 8.0, rng)

    edge_band = np.clip((0.92 - a) / 0.82, 0.0, 1.0)
    a *= 1.0 - edge_band * 0.38 * (1.0 - wisp)

    base = h * (0.09 * value_noise(1, w, 7, rng)[0] + 0.20 * np.abs(2 * x / w - 1) ** 2.6 + 0.04 * (wisp - 0.5))
    a *= np.clip((y - base) / (0.095 * h), 0.0, 1.0)
    a *= np.clip(np.minimum(x, w - x) / (0.05 * w), 0.0, 1.0)
    a *= np.clip((h - y) / (0.04 * h), 0.0, 1.0)

    # Lighting from front-sphere normal (light from upper-left-front) + volumetric contrast calibrated on core
    lit = 0.5 + 0.5 * (-0.35 * nx + 0.75 * ny + 0.55 * nz)
    core_mask = a > 0.75
    if np.any(core_mask):
        l_lo, l_hi = np.percentile(lit[core_mask], [12, 92])
        z_lo, z_hi = np.percentile(z_max[core_mask], [12, 92])
    else:
        l_lo, l_hi = 0.50, 0.86
        z_lo, z_hi = np.percentile(z_max, [15, 92])
    lit_c = np.clip((lit - l_lo) / max(0.08, l_hi - l_lo), 0.0, 1.0)
    z_occ = np.clip((z_max - z_lo) / max(0.05, z_hi - z_lo), 0.0, 1.0)
    cloud_n = 0.50 * _iso_noise(h, w, 46.0, rng) + 0.32 * _iso_noise(h, w, 22.0, rng) + 0.18 * _iso_noise(h, w, 10.0, rng) - 0.5
    raw_shade = 0.50 * lit_c + 0.32 * z_occ + 0.18 * np.clip((y / h - 0.15) / 0.65, 0.0, 1.0) + 0.34 * cloud_n
    # Expand contrast gently around core mean so core luminance std >= 0.095 while keeping smooth shadows
    shade = np.clip((raw_shade - 0.16) / 0.68, 0.0, 1.0)
    shade = shade * shade * (3.0 - 2.0 * shade)

    arr = np.zeros((h, w, 4))
    for k, (lo, top_c) in enumerate(((0.56, 0.97), (0.64, 0.99), (0.74, 1.0))):
        arr[..., k] = lo + (top_c - lo) * shade

    arr[..., 3] = a * 0.94
    arr = _fit_to_canvas(arr, target_bot=target_bot, target_w_frac=0.955, top_margin=4, post_blur=post_blur)
    arr[..., 3] *= alpha_scale
    save_png(arr, path)


def glow_texture(path):
    """Ground glow under the jets at take-off: a 2:1 ellipse (a disc on the iso ground), white centre to cyan, fading
    to nothing at the edge. Stands on the tile 2 down-right of the car (ThrusterFx.lua) so its middle lands under the
    car."""
    h, w = 256, 512
    y, x = np.meshgrid((np.arange(h) + 0.5) / h * 2 - 1, (np.arange(w) + 0.5) / w * 2 - 1, indexing="ij")
    r2 = np.clip(x * x + y * y, 0, 1)
    g = (1 - r2) ** 2.5
    arr = np.zeros((h, w, 4))
    for k, c in enumerate((0.30, 0.85, 1.0)):
        arr[..., k] = c + (1 - c) * g ** 2
    arr[..., 3] = g * 0.85
    save_png(arr, path)


def main():
    o = args()
    if not o["tex-only"]:
        groups, r0 = table(o)
        for ob in list(bpy.data.objects):
            bpy.data.objects.remove(ob)
        for g, noz in groups.items():
            ob = build(g, noz, r0)
            export_fbx(ob, os.path.join(o["out"], "models_X", "vehicles", ob.name + ".fbx"))
            print(f"jets: {ob.name} {len(noz)} cones")
    tex = os.path.join(o["out"], "textures", "MinidoracatTesla")
    os.makedirs(tex, exist_ok=True)
    # official touch-down fog (f1-ramp 07m18.5): about 3-4 car heights tall, 2.8 car lengths wide, dense core 1.6;
    # here the car's roof stands ~110 px over its tile at the default zoom, its length ~240 px across the screen.
    # ((w, h), kind, stretch, alpha_scale, target_bot, edge_tight, post_blur)
    specs = (
        ((460, 280), 1, 1.0, 1.0,  15, 2.05, 0.3),
        ((440, 260), 2, 1.0, 1.0,   9, 1.45, 0.9),
        ((420, 190), 3, 1.0, 1.0,  22, 1.55, 0.9),
        ((416, 130), 4, 1.0, 1.0,   3, 1.02, 2.2),
        ((520, 150), 5, 1.8, 1.0,   5, 1.15, 1.6),
        ((380, 96),  6, 2.4, 0.75,  4, 0.95, 2.4),
    )
    for k, ((w, h), kind, stretch, a_scale, t_bot, e_tight, p_blur) in enumerate(specs, 1):
        mound_texture(os.path.join(tex, f"JetFog{k}.png"), w, h, 30 + k, kind, stretch, a_scale,
                      target_bot=t_bot, edge_tight=e_tight, post_blur=p_blur)
    glow_path = os.path.join(tex, "JetGlow.png")
    if not (o["tex-only"] and os.path.isfile(glow_path)):
        glow_texture(glow_path)


main()
