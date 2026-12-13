"""TeslaThruster's jets (part TeslaThruster, models Lift / Side / Rear; roadster2.md): one static mesh per group in
the body's frame (part model offset 0, as armor.py). One core per nozzle; the four rear jets share two sheaths.
UV v = 16 * nozzle + 8 * rear + 4 * lift + 2 * sheath + circumference fraction (0..1). Shader
MinidoracatTesla_jet draws them procedurally (no texture: it runs as a vehicle shader for the time uniform, and that
path binds the car's skin, shaders/MinidoracatTesla_jet.frag).
Also writes the ground glow JetGlow (--tex-only: just the glow). Generate RocketMist separately with
scripts/gen_rocket_mist.py.

Nozzles: `nozzles` of temp/skf_r2/roadster2_lines.json (R2Body's prep frame: metres, +Y front, +Z up, -X car left,
ground z = 0, y = 0 at mid-length) taken to the mesh frame with temp/skf_r2/geometry.json (centre_y, zmid; grid);
u runs 0 at the nozzle to 1 at the far end.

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
# Length / width multipliers and core fraction in nozzle order: front left/right, rear left/right.
LIFT = ((1.00, 0.94, 0.62), (0.94, 1.00, 0.58), (0.97, 0.90, 0.65), (0.90, 0.97, 0.60))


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
    with open(o["lines"], encoding="utf-8") as f:
        noz = json.load(f)["nozzles"]
    with open(o["geom"], encoding="utf-8") as f:
        geom = json.load(f)
    print(f"jets: nozzles from {o['lines']}, centre_y={geom['centre_y']:.3f} zmid={geom['zmid']:.3f}")
    to_mesh = lambda p: np.array([p[0] * K, p[1] * K - geom["centre_y"], p[2] * K - geom["zmid"]])  # noqa: E731
    return {g: [to_mesh(p) for p in noz[g]] for g in ("lift", "side", "rear")}, noz["r"]


def cone(p0, d, length, r0, r1, v0, exponent, drift, rings=10, sides=16):
    """Open tube, dimensions in metres except p0 (mesh frame). UV seam shares vertices so the normals match."""
    phase = 2 * math.pi * 0.237 * (v0 // 16)
    sheath = v0 % 4 == 2
    d = np.asarray(d, float)
    a = np.array([1.0, 0, 0]) if abs(d[0]) < 0.9 else np.array([0, 1.0, 0])
    e1 = np.cross(d, a); e1 /= np.linalg.norm(e1)
    e2 = np.cross(d, e1)
    verts, quads, uvs = [], [], []
    for i in range(rings + 1):
        t = i / rings
        r = r0 + (r1 - r0) * t ** exponent
        w = max(0, (t - 0.28) / 0.72)
        w = w * w * (3 - 2 * w)
        shift = drift * w * (1 if sheath else 0.35)
        axis = d * length * t + shift * (e1 * math.sin(phase + 5 * t) + e2 * 0.625 * math.cos(phase + 4 * t))
        for j in range(sides):
            th = 2 * math.pi * j / sides
            radius = r
            if sheath:
                ripple = 0.08 + 0.07 * math.sin(3 * th + 4 * t + phase) + 0.04 * math.sin(5 * th - 7 * t + phase)
                radius *= 1 - w * max(0, ripple)
            verts.append(p0 + K * (axis + radius * (math.cos(th) * e1 + math.sin(th) * e2)))
            if i == rings:
                continue
            a0, a1 = i * sides + j, i * sides + (j + 1) % sides
            quads.append((a0, a1, a1 + sides, a0 + sides))
            lo, hi = v0 + j / sides, v0 + (j + 1) / sides
            uvs.append([(t, lo), (t, hi), ((i + 1) / rings, hi), ((i + 1) / rings, lo)])
    return verts, quads, uvs


def build(group, nozzles, r0):
    V, Q, U = [], [], []

    def add(*args):
        v, q, u = cone(*args)
        Q.extend(tuple(k + len(V) for k in face) for face in q)
        V.extend(v)
        U.extend(u)

    for i, p in enumerate(nozzles):
        band = 16 * i
        if group == "lift":
            along, across, core = LIFT[i]
            add(p, (0, 0, -1), 4 * along * core, r0 * 0.8, 0.11, band + 4, 1.05, 0.08)
            add(p, (0, 0, -1), 4 * along, r0 * 1.3, 0.96 * across, band + 6, 1.40, 0.08)
        elif group == "side":
            d = (float(np.sign(p[0])), 0, 0)
            add(p, d, 1.75 * 0.64, r0 * 0.8, 0.045, band, 1.05, 0.035)
            add(p, d, 1.75, r0 * 1.3, 0.19, band + 2, 1.30, 0.035)
        else:
            add(p, (0, -1, 0), (0.58, 0.65, 0.61, 0.54)[i], r0, 0.06, band + 8, 1.05, 0, 6, 12)
    if group == "rear":
        for i in (0, 2):
            centre = (nozzles[i] + nozzles[i + 1]) / 2
            add(centre, (0, -1, 0), 1.70, 0.155, 0.46, 16 * i + 10, 1.25, 0.045)
    me = bpy.data.meshes.new(group)
    me.from_pydata([tuple(x) for x in V], [], Q)
    me.shade_smooth()
    # Keep automatic smooth normals, but export them ByPolygonVertex. PZ 42.22.2 reads
    # Blender's ByVertice/IndexToDirect as a single normal, hiding every jet at some rolls.
    me.normals_split_custom_set([(0, 0, 0)] * len(me.loops))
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
            print(f"jets: {ob.name} {len(noz)} nozzles, {len(ob.data.polygons) * 2} triangles")
    tex = os.path.join(o["out"], "textures", "MinidoracatTesla")
    os.makedirs(tex, exist_ok=True)
    glow_texture(os.path.join(tex, "JetGlow.png"))


main()
