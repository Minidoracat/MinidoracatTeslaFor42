"""Export the Tesla vehicles (body, closed doors, glass, wheels, optional accessories) into compact model.bin files.

Usage (from repo root):
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python scripts/livery/export_model.py -- --car all --out temp/livery-packs --verify
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python scripts/livery/export_model.py -- --car cybertruck --out temp/livery-packs --verify --verify-only
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python scripts/livery/export_model.py -- --car cybertruck --out temp/livery-packs --verify-only --render temp/livery-model-shots --render-acc lightbar,pushbar

Binary Contract (`model.bin`, TLM1):
-----------------------------------
Header + Compressed Payload:
    Bytes 0..4   : ASCII magic "TLM1"
    Bytes 4..end : zlib.compress(payload, level=9)

Payload Layout (all integers little-endian):
    u32le jsonLen
    bytes[jsonLen]   UTF-8 JSON metadata
    bytes[pad4]      0x00 padding so blob section starts at 4-byte aligned offset
    blob section     All blob offsets in JSON are relative to the start of the blob section
                     and are multiples of 4; each blob is padded with 0x00 to a 4-byte boundary.

JSON Schema:
{
    "version": 1,
    "car": "<car id from packs.json, e.g. 'cybertruck'>",
    "vehicle": "<vehicle script id, e.g. 'MinidoracatTesla_Cybertruck'>",
    "bbox": {
        "min": [min_x, min_y, min_z],
        "max": [max_x, max_y, max_z]
    },
    "sources": {
        "<repo-relative path with forward slashes>": "<64-char lowercase sha256>"
    },
    "meshes": [
        {
            "kind": "body" | "glass" | "wheel" | "wheelRear" | "lightbar" | "taxiSign" | "pushbar",
            "vertexCount": <int>,
            "indexCount": <int, multiple of 3>,
            "pos": <int blob offset: Uint16x3, length vertexCount*6, quantized to global bbox>,
            "nrm": <int blob offset: Int8x3, length vertexCount*3, signed unit normal * 127>,
            "uv":  <optional int blob offset: Uint16x2, length vertexCount*4, normalized [0,1]*65535,
                    (0,0)=top-left, v down (v = 1 - blender_v). Present on body, glass, wheel,
                    wheelRear, pushbar; omitted on lightbar, taxiSign>,
            "col": <optional int blob offset: Uint8x3, length vertexCount*3, sRGB 0..255.
                    Present only on lightbar, taxiSign; omitted on all others>,
            "tex": <optional "wheel" | "wheelRear" | "armor": key in top-level "textures".
                    Present on wheel ("wheel"), wheelRear ("wheelRear", or "wheel" when sharing front
                    wheel texture e.g. Semi), pushbar ("armor"); omitted on body, glass, lightbar, taxiSign>,
            "idx": <int blob offset: Uint32, length indexCount*4, counter-clockwise triangle indices>
        }
    ],
    "textures": {
        "wheel":     { "width": <int>, "height": <int>, "rgba": <int blob offset: Uint8, w*h*4, top-down sRGB> },
        "wheelRear": { "width": <int>, "height": <int>, "rgba": <int blob offset: Uint8, w*h*4, top-down sRGB> },
        "armor":     { "width": <int>, "height": <int>, "rgba": <int blob offset: Uint8, w*h*4, top-down sRGB> }
    }
}

Coordinate & Dequantization Rules (for viewer3d.js):
- World space is Y-up in meters: Blender (x, y, z) -> (x, z - ground_z, -y), with wheel bottoms at y ~= 0.
- Position dequantization for axis c in [0, 1, 2]:
      v_c = bbox.min[c] + (q_u16[c] / 65535.0) * (bbox.max[c] - bbox.min[c])
- Normal dequantization:
      n = normalize(vec3(q_i8[0], q_i8[1], q_i8[2]) / 127.0)
- UV dequantization (when "uv" is present):
      u = q_u16[0] / 65535.0,  v = q_u16[1] / 65535.0  (top-down, flipY=false)
- Texture DataTexture: top-down RGBA Uint8, flipY=false, SRGBColorSpace.
- Mesh order when present: body, wheel, wheelRear, pushbar, lightbar, taxiSign, glass.
  At most one mesh per kind. Wheels are baked into world space.
"""
import argparse
import hashlib
import json
import math
import os
import re
import struct
import sys
import traceback
import zlib

import numpy as np

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MOD_MEDIA = os.path.join(REPO, "MOD", "MinidoracatTeslaFor42", "Contents", "mods", "MinidoracatTeslaFor42", "42", "media")
VEH_DIR = os.path.join(MOD_MEDIA, "models_X", "vehicles")
TEX_DIR = os.path.join(MOD_MEDIA, "textures", "Vehicles")
SCR_DIR = os.path.join(MOD_MEDIA, "scripts", "vehicles")
PACKS_JSON = os.path.join(REPO, "scripts", "livery", "packs.json")

SCALE = 1.82
WHEEL_LIFT = 0.11
BODY_MAX_TRIS = 40000
# Collapse decimation crumples Model X's hood and tail at any budget up to 80k (2026-12-08 renders), so it ships its full
# 121k-triangle body (model.bin 1.75 MB instead of 0.66 MB; only fetched when Model X is picked)
FULL_BODY_CARS = {"model_x"}
# metres a decimated body corner may sit from the source surface before its triangle is dropped: normal collapse error on
# these cars stays under 0.05 (Model 3 peaks at 0.03-0.05); decimating Model X threw 88 triangles 0.1-6 m off (2026-12-08)
DECIMATE_MAX_DRIFT = 0.05
KINDS_ORDER = ("body", "wheel", "wheelRear", "pushbar", "lightbar", "taxiSign", "glass")

# Palette RGB (sRGB 0..255) aligned with MinidoracatTesla_vehicle.frag (lines 189-204).
LB_PALETTE = {
    0: (20, 20, 22),       # LB_CELL[0]: housing
    1: (12, 12, 12),       # LB_CELL[1]: feet / TAXI letters
    2: (34, 35, 40),       # LB_CELL[2]: centre module
    8: (255, 26, 15),      # LB_LIT[0] red L
    9: (255, 26, 15),      # LB_LIT[0] red R
    10: (31, 82, 255),     # LB_LIT[1] blue L
    11: (31, 82, 255),     # LB_LIT[1] blue R
    12: (255, 140, 13),    # LB_LIT[2] amber L
    13: (255, 140, 13),    # LB_LIT[2] amber R
    14: (255, 255, 255),   # LB_LIT[3] white L
    15: (255, 255, 255),   # LB_LIT[3] white R
    16: (255, 194, 20),    # LB_SIGN_COL: taxi yellow
}


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            chunk = f.read(1 << 16)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def rel_repo(path):
    return os.path.relpath(path, REPO).replace("\\", "/")


def parse_accessory_templates(txt_path, prefix):
    """Parse `template vehicle <prefix><CarKey> { ... }` taking the first non-Raised `model` block."""
    text = open(txt_path, encoding="utf-8").read()
    out = {}
    pat = re.compile(r"template\s+vehicle\s+" + re.escape(prefix) + r"(\w+)\s*\{")
    for m in pat.finditer(text):
        car_key = m.group(1)
        i = m.end()
        depth = 1
        while i < len(text) and depth > 0:
            ch = text[i]
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
            i += 1
        blk = text[m.end():i - 1]
        for mm in re.finditer(r"model\s+(\w+)\s*\{([^}]*)\}", blk):
            model_name, model_body = mm.group(1), mm.group(2)
            if model_name == "Raised":
                continue
            fm = re.search(r"file\s*=\s*(\S+?)\s*,", model_body)
            if not fm:
                continue
            om = re.search(r"offset\s*=\s*(\S+)\s+(\S+)\s+(\S+)\s*,", model_body)
            off = tuple(float(om.group(k)) for k in (1, 2, 3)) if om else (0.0, 0.0, 0.0)
            out[car_key] = (fm.group(1), off)
            break
    return out


def parse_vehicle_wheels(txt_path, vehicle):
    text = open(txt_path, encoding="utf-8").read()
    wheels = []
    for front, ox, oy, oz in re.findall(r"front\s*=\s*(\w+),\s+offset\s*=\s*(\S+)\s+(\S+)\s+(\S+)\s*,", text):
        wheels.append((front == "true", float(ox), float(oy), float(oz)))
    rear_m = re.search(r"part\s+TireRear\*[\s\S]*?file\s*=\s*(\S+?)\s*,", text)
    rear_file = rear_m.group(1) if rear_m else None
    front_m = re.search(r"part\s+Tire(?:Front)?\*[\s\S]*?file\s*=\s*(\S+?)\s*,", text)
    front_file = front_m.group(1) if front_m else f"{vehicle}_Wheel"
    return wheels, front_file, rear_file


def import_fbx_objects(filepath, **kwargs):
    import bpy
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=filepath, **kwargs)
    return [o for o in set(bpy.data.objects) - before]


def load_texture_rgba_topdown(png_path):
    import bpy
    img = bpy.data.images.load(png_path)
    try:
        w, h = int(img.size[0]), int(img.size[1])
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        rgba = np.clip(np.rint(px.reshape(h, w, 4)[::-1] * 255.0), 0, 255).astype(np.uint8)
        return w, h, np.ascontiguousarray(rgba)
    finally:
        bpy.data.images.remove(img)


def extract_mesh_arrays(objs, mode, clamp_uv=False):
    """Extract triangles (positions in Blender world space, normals, uv0 or palette rgb) from mesh objects.

    mode: "uv" -> returns (pos, nrm, uv_bl, idx)
          "palette" -> returns (pos, nrm, col_u8, idx)
    """
    import bpy
    dg = bpy.context.evaluated_depsgraph_get()
    all_pos = []
    all_nrm = []
    all_attr = []
    all_idx = []
    v_off = 0

    for obj in objs:
        if obj.type != "MESH":
            continue
        ev = obj.evaluated_get(dg)
        me = ev.to_mesh()
        try:
            me.calc_loop_triangles()
            ntris = len(me.loop_triangles)
            if ntris == 0:
                continue
            nverts = len(me.vertices)
            nloops = len(me.loops)

            vco = np.empty(nverts * 3, dtype=np.float64)
            me.vertices.foreach_get("co", vco)
            vco = vco.reshape(-1, 3)

            cn = np.empty(nloops * 3, dtype=np.float64)
            me.corner_normals.foreach_get("vector", cn)
            cn = cn.reshape(-1, 3)

            tri_loops = np.empty(ntris * 3, dtype=np.int32)
            me.loop_triangles.foreach_get("loops", tri_loops)
            tri_loops = tri_loops.reshape(-1, 3)

            tri_verts = np.empty(ntris * 3, dtype=np.int32)
            me.loop_triangles.foreach_get("vertices", tri_verts)
            tri_verts = tri_verts.reshape(-1, 3)

            M = np.array(ev.matrix_world, dtype=np.float64)
            M3 = M[:3, :3]
            if np.linalg.det(M3) < 0:
                tri_loops = tri_loops[:, [0, 2, 1]]
                tri_verts = tri_verts[:, [0, 2, 1]]

            flat_loops = tri_loops.ravel()
            flat_verts = tri_verts.ravel()

            wpos = (vco[flat_verts] @ M3.T) + M[:3, 3]
            nmat = np.linalg.inv(M3).T
            wnrm = cn[flat_loops] @ nmat.T
            nlen = np.linalg.norm(wnrm, axis=1, keepdims=True)
            nlen = np.where(nlen < 1e-12, 1.0, nlen)
            wnrm = wnrm / nlen

            if mode == "uv":
                if len(me.uv_layers) == 0:
                    raise ValueError(f"Object {obj.name} has no UV layer")
                uv = np.empty(nloops * 2, dtype=np.float64)
                me.uv_layers[0].data.foreach_get("uv", uv)
                uv = uv.reshape(-1, 2)[flat_loops]
                if clamp_uv:
                    uv = np.clip(uv, 0.0, 1.0)
                else:
                    umin, umax = float(uv[:, 0].min()), float(uv[:, 0].max())
                    vmin, vmax = float(uv[:, 1].min()), float(uv[:, 1].max())
                    if umin < -1e-4 or umax > 1.0 + 1e-4 or vmin < -1e-4 or vmax > 1.0 + 1e-4:
                        raise ValueError(f"Object {obj.name} UV out of [0,1]: u=[{umin:.5f},{umax:.5f}] v=[{vmin:.5f},{vmax:.5f}]")
                    uv = np.clip(uv, 0.0, 1.0)
                attr = uv
            elif mode == "palette":
                pal_uv = None
                for lyr in me.uv_layers:
                    arr = np.empty(nloops * 2, dtype=np.float64)
                    lyr.data.foreach_get("uv", arr)
                    arr = arr.reshape(-1, 2)
                    if arr[:, 0].min() < -64.0:
                        pal_uv = arr
                        break
                if pal_uv is None:
                    raise ValueError(f"Object {obj.name} missing palette UV layer (u < -64)")
                cells = np.rint(-pal_uv[flat_loops, 0] - 64.5).astype(np.int32)
                cols = np.empty((len(cells), 3), dtype=np.uint8)
                for c in np.unique(cells):
                    c_int = int(c)
                    if c_int not in LB_PALETTE:
                        raise ValueError(f"Object {obj.name} uses unknown palette cell {c_int}")
                    cols[cells == c] = LB_PALETTE[c_int]
                attr = cols
            else:
                raise ValueError(f"Unknown mode: {mode}")

            all_pos.append(wpos)
            all_nrm.append(wnrm)
            all_attr.append(attr)
            all_idx.append(np.arange(v_off, v_off + len(flat_verts), dtype=np.uint32))
            v_off += len(flat_verts)
        finally:
            ev.to_mesh_clear()

    if not all_pos:
        raise ValueError("No triangle geometry extracted")
    return (
        np.concatenate(all_pos, axis=0),
        np.concatenate(all_nrm, axis=0),
        np.concatenate(all_attr, axis=0),
        np.concatenate(all_idx, axis=0),
    )


def surface_bvh(objs):
    """BVH of the meshes' undeformed world-space surface (built before the decimate modifier is added)."""
    from mathutils.bvhtree import BVHTree

    verts, polys = [], []
    for o in objs:
        base = len(verts)
        verts.extend(o.matrix_world @ v.co for v in o.data.vertices)
        polys.extend([base + i for i in p.vertices] for p in o.data.polygons)
    return BVHTree.FromPolygons(verts, polys)


def drop_far_triangles(arrays, bvh, tol):
    """Drop the triangles with a corner farther than tol from the source surface.

    Collapse decimation sometimes throws a vertex metres away (Model X: corners at x = 2.1 m and 6.2 m on a 1.9 m wide
    car, a spike the game never draws because it uses the full mesh). extract_mesh_arrays gives one vertex per corner
    and idx = arange, so triangles are consecutive triples.
    """
    from mathutils import Vector

    pos, nrm, attr, _ = arrays
    far = np.fromiter((bvh.find_nearest(Vector(p.tolist()))[3] > tol for p in pos), dtype=bool, count=len(pos))
    keep_tri = ~far.reshape(-1, 3).any(axis=1)
    keep = np.repeat(keep_tri, 3)
    n = int(keep.sum())
    return (pos[keep], nrm[keep], attr[keep], np.arange(n, dtype=np.uint32)), int((~keep_tri).sum())


def deduplicate_quantized(qpos, qnrm, qattr):
    """Deduplicate vertices that share identical quantized (pos, nrm, uv/col)."""
    n = len(qpos)
    attr_bytes = qattr.shape[1] * qattr.dtype.itemsize
    dt = np.dtype([("p", "V6"), ("n", "V3"), ("a", f"V{attr_bytes}")])
    keys = np.empty(n, dtype=dt)
    keys["p"] = np.ascontiguousarray(qpos, dtype="<u2").view("V6").ravel()
    keys["n"] = np.ascontiguousarray(qnrm, dtype="i1").view("V3").ravel()
    keys["a"] = np.ascontiguousarray(qattr).view(f"V{attr_bytes}").ravel()
    _, uniq_idx, inv = np.unique(keys, return_index=True, return_inverse=True)
    # Sort uniq_idx in original first-appearance order for determinism
    order = np.argsort(uniq_idx, kind="stable")
    remap = np.empty(len(order), dtype=np.uint32)
    remap[order] = np.arange(len(order), dtype=np.uint32)
    sel = uniq_idx[order]
    return qpos[sel], qnrm[sel], qattr[sel], remap[inv]


def export_car(entry, out_root, acc_maps):
    import bpy
    from mathutils import Matrix

    car = entry["car"]
    vehicle = entry["vehicle"]
    car_key = vehicle[len("MinidoracatTesla_"):]
    sources = {}

    def track(path):
        sources[rel_repo(path)] = sha256_file(path)
        return path

    bpy.ops.wm.read_factory_settings(use_empty=True)

    # 1. Body + closed Doors
    body_objs = []
    body_fbx = os.path.join(VEH_DIR, f"{vehicle}.fbx")
    body_objs.extend(o for o in import_fbx_objects(track(body_fbx)) if o.type == "MESH")

    doors_fbx = os.path.join(VEH_DIR, f"{vehicle}_Doors.fbx")
    if os.path.isfile(doors_fbx):
        imported_doors = import_fbx_objects(track(doors_fbx))
        arm = next((o for o in imported_doors if o.type == "ARMATURE"), None)
        door_meshes = [o for o in imported_doors if o.type == "MESH"]
        if arm:
            arm.animation_data_create()
            for o in door_meshes:
                if any(m.type == "ARMATURE" for m in o.modifiers):
                    act = next((a for a in bpy.data.actions if a.name.endswith(f"|{o.name}_closing")), None)
                    if act:
                        arm.animation_data.action = act
                        if getattr(act, "slots", None) and len(act.slots):
                            arm.animation_data.action_slot = act.slots[0]
                        bpy.context.scene.frame_set(int(act.frame_range[1]))
                dg = bpy.context.evaluated_depsgraph_get()
                ev = o.evaluated_get(dg)
                me = bpy.data.meshes.new_from_object(ev, depsgraph=dg)
                closed = bpy.data.objects.new(o.name + "_closed", me)
                closed.matrix_world = Matrix.Rotation(math.pi / 2, 4, "X") @ ev.matrix_world
                bpy.context.scene.collection.objects.link(closed)
                body_objs.append(closed)
                bpy.data.objects.remove(o, do_unlink=True)
            bpy.data.objects.remove(arm, do_unlink=True)
        else:
            body_objs.extend(door_meshes)

    for o in body_objs:
        me = o.data
        while len(me.uv_layers) > 1:
            me.uv_layers.remove(me.uv_layers[-1])
        me.materials.clear()

    raw_body_tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in body_objs)
    body_ref = None
    if raw_body_tris > BODY_MAX_TRIS and car not in FULL_BODY_CARS:
        body_ref = surface_bvh(body_objs)
        ratio = BODY_MAX_TRIS / float(raw_body_tris)
        for o in body_objs:
            m = o.modifiers.new("dec", "DECIMATE")
            m.decimate_type = "COLLAPSE"
            m.ratio = ratio

    # 2. Glass
    glass_objs = []
    glass_fbx = os.path.join(VEH_DIR, f"{vehicle}_Glass.fbx")
    if os.path.isfile(glass_fbx):
        for o in import_fbx_objects(track(glass_fbx)):
            if o.type == "MESH":
                while len(o.data.uv_layers) > 1:
                    o.data.uv_layers.remove(o.data.uv_layers[-1])
                o.data.materials.clear()
                glass_objs.append(o)

    # 3. Wheels (from vehicle script)
    veh_txt = track(os.path.join(SCR_DIR, f"{vehicle}.txt"))
    wheels_spec, front_wheel_name, rear_wheel_name = parse_vehicle_wheels(veh_txt, vehicle)
    if not wheels_spec:
        raise ValueError(f"{vehicle}: no wheels parsed from {veh_txt}")

    wheel_objs = []
    wheel_rear_objs = []
    loaded_wheel_meshes = {}

    def get_wheel_src(model_name):
        if model_name not in loaded_wheel_meshes:
            fbx_p = track(os.path.join(VEH_DIR, f"{model_name}.fbx"))
            objs = [o for o in import_fbx_objects(fbx_p, axis_forward="-Z", axis_up="Y") if o.type == "MESH"]
            if len(objs) != 1:
                raise ValueError(f"{fbx_p}: expected 1 mesh, got {len(objs)}")
            src = objs[0]
            while len(src.data.uv_layers) > 1:
                src.data.uv_layers.remove(src.data.uv_layers[-1])
            src.data.materials.clear()
            loaded_wheel_meshes[model_name] = src
        return loaded_wheel_meshes[model_name]

    for i, (is_front, ox, oy, oz) in enumerate(wheels_spec):
        use_rear_bucket = (not is_front) and (rear_wheel_name is not None)
        model_name = rear_wheel_name if use_rear_bucket else front_wheel_name
        src = get_wheel_src(model_name)
        wobj = bpy.data.objects.new(f"W_{i}", src.data)
        wobj.matrix_world = Matrix.Translation((-ox * SCALE, oz * SCALE, oy * SCALE + WHEEL_LIFT)) @ src.matrix_world
        bpy.context.scene.collection.objects.link(wobj)
        if use_rear_bucket:
            wheel_rear_objs.append(wobj)
        else:
            wheel_objs.append(wobj)

    for src in loaded_wheel_meshes.values():
        bpy.data.objects.remove(src, do_unlink=True)

    textures_data = {}
    # by the wheel model's name: the Semi's trailers share the 53 ft one's wheel
    wheel_tex_path = track(os.path.join(TEX_DIR, f"{front_wheel_name.removesuffix('_Wheel')}_wheel.png"))
    textures_data["wheel"] = load_texture_rgba_topdown(wheel_tex_path)

    wheel_rear_tex_key = None
    if wheel_rear_objs:
        rear_png = os.path.join(TEX_DIR, f"{vehicle}_wheelrear.png")
        if os.path.isfile(rear_png):
            textures_data["wheelRear"] = load_texture_rgba_topdown(track(rear_png))
            wheel_rear_tex_key = "wheelRear"
        else:
            wheel_rear_tex_key = "wheel"

    # 4. Accessories (lightbar, taxiSign, pushbar)
    acc_objs = {}
    for kind, (txt_path, tpl_map) in acc_maps.items():
        if car_key not in tpl_map:
            continue
        track(txt_path)
        fname, (ox, oy, oz) = tpl_map[car_key]
        fbx_p = track(os.path.join(VEH_DIR, f"{fname}.fbx"))
        objs = [o for o in import_fbx_objects(fbx_p, axis_forward="-Z", axis_up="Y") if o.type == "MESH"]
        if not objs:
            raise ValueError(f"{fbx_p}: no mesh found")
        xform = Matrix.Translation((-ox * SCALE, oz * SCALE, oy * SCALE))
        for o in objs:
            o.data.materials.clear()
            o.matrix_world = xform @ o.matrix_world
        acc_objs[kind] = objs
        if kind == "pushbar":
            armor_png = track(os.path.join(TEX_DIR, "MinidoracatTesla_Armor.png"))
            textures_data["armor"] = load_texture_rgba_topdown(armor_png)

    # 5. Extract all raw geometries in Blender Z-up world coords
    raw_meshes = {}
    body_arrays = extract_mesh_arrays(body_objs, "uv", clamp_uv=False)
    if body_ref is not None:
        body_arrays, dropped = drop_far_triangles(body_arrays, body_ref, DECIMATE_MAX_DRIFT)
        print(f"[{car}] decimated body: dropped {dropped} triangle(s) more than {DECIMATE_MAX_DRIFT} m off the source surface")
    raw_meshes["body"] = ("uv", None, body_arrays)
    raw_meshes["wheel"] = ("uv", "wheel", extract_mesh_arrays(wheel_objs, "uv", clamp_uv=False))
    if wheel_rear_objs:
        raw_meshes["wheelRear"] = ("uv", wheel_rear_tex_key, extract_mesh_arrays(wheel_rear_objs, "uv", clamp_uv=False))
    if "pushbar" in acc_objs:
        raw_meshes["pushbar"] = ("uv", "armor", extract_mesh_arrays(acc_objs["pushbar"], "uv", clamp_uv=False))
    if "lightbar" in acc_objs:
        raw_meshes["lightbar"] = ("palette", None, extract_mesh_arrays(acc_objs["lightbar"], "palette"))
    if "taxiSign" in acc_objs:
        raw_meshes["taxiSign"] = ("palette", None, extract_mesh_arrays(acc_objs["taxiSign"], "palette"))
    if glass_objs:
        raw_meshes["glass"] = ("uv", None, extract_mesh_arrays(glass_objs, "uv", clamp_uv=True))

    # Ground alignment: lowest wheel vertex z -> y = 0
    ground_z = float(raw_meshes["wheel"][2][0][:, 2].min())
    if "wheelRear" in raw_meshes:
        ground_z = min(ground_z, float(raw_meshes["wheelRear"][2][0][:, 2].min()))

    # Convert Blender (x, y, z) -> Y-up (x, z - ground_z, -y)
    converted = {}
    bmin = np.array([np.inf, np.inf, np.inf], dtype=np.float64)
    bmax = np.array([-np.inf, -np.inf, -np.inf], dtype=np.float64)
    for kind in KINDS_ORDER:
        if kind not in raw_meshes:
            continue
        mode, tex_key, (pos_bl, nrm_bl, attr, idx) = raw_meshes[kind]
        pos_y = np.column_stack([pos_bl[:, 0], pos_bl[:, 2] - ground_z, -pos_bl[:, 1]])
        nrm_y = np.column_stack([nrm_bl[:, 0], nrm_bl[:, 2], -nrm_bl[:, 1]])
        bmin = np.minimum(bmin, pos_y.min(axis=0))
        bmax = np.maximum(bmax, pos_y.max(axis=0))
        converted[kind] = (mode, tex_key, pos_y, nrm_y, attr, idx)

    span = np.where((bmax - bmin) < 1e-9, 1.0, bmax - bmin)

    # 6. Quantize, deduplicate, and pack blobs
    blob_parts = []
    blob_len = 0

    def push_blob(raw_bytes):
        nonlocal blob_len
        off = blob_len
        pad = (-len(raw_bytes)) & 3
        blob_parts.append(raw_bytes)
        if pad:
            blob_parts.append(b"\x00" * pad)
        blob_len += len(raw_bytes) + pad
        return off

    meshes_json = []
    for kind in KINDS_ORDER:
        if kind not in converted:
            continue
        mode, tex_key, pos_y, nrm_y, attr, _ = converted[kind]
        qpos = np.clip(np.rint(((pos_y - bmin) / span) * 65535.0), 0, 65535).astype("<u2")
        qnrm = np.clip(np.rint(nrm_y * 127.0), -127, 127).astype("i1")
        if mode == "uv":
            u = attr[:, 0]
            v = 1.0 - attr[:, 1]
            qattr = np.clip(np.rint(np.column_stack([u, v]) * 65535.0), 0, 65535).astype("<u2")
        else:
            qattr = attr.astype("u1")

        qpos_u, qnrm_u, qattr_u, uidx = deduplicate_quantized(qpos, qnrm, qattr)
        entry_m = {
            "kind": kind,
            "vertexCount": int(len(qpos_u)),
            "indexCount": int(len(uidx)),
            "pos": push_blob(qpos_u.tobytes()),
            "nrm": push_blob(qnrm_u.tobytes()),
        }
        if mode == "uv":
            entry_m["uv"] = push_blob(qattr_u.tobytes())
        else:
            entry_m["col"] = push_blob(qattr_u.tobytes())
        if tex_key is not None:
            entry_m["tex"] = tex_key
        entry_m["idx"] = push_blob(uidx.astype("<u4").tobytes())
        meshes_json.append(entry_m)

    textures_json = {}
    for tkey, (tw, th, rgba) in textures_data.items():
        textures_json[tkey] = {
            "width": tw,
            "height": th,
            "rgba": push_blob(rgba.tobytes()),
        }

    meta = {
        "version": 1,
        "car": car,
        "vehicle": vehicle,
        "bbox": {
            "min": [round(float(x), 6) for x in bmin],
            "max": [round(float(x), 6) for x in bmax],
        },
        "sources": dict(sorted(sources.items())),
        "meshes": meshes_json,
        "textures": textures_json,
    }
    json_bytes = json.dumps(meta, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    json_pad = (-len(json_bytes)) & 3
    payload = struct.pack("<I", len(json_bytes)) + json_bytes + (b"\x00" * json_pad) + b"".join(blob_parts)
    compressed = b"TLM1" + zlib.compress(payload, level=9)

    out_dir = os.path.join(out_root, car)
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, "model.bin")
    with open(out_path, "wb") as f:
        f.write(compressed)
    return out_path


def decode_model_bin(path):
    data = open(path, "rb").read()
    if len(data) < 8 or data[:4] != b"TLM1":
        raise ValueError(f"{path}: invalid magic {data[:4]!r}")
    payload = zlib.decompress(data[4:])
    if len(payload) < 4:
        raise ValueError(f"{path}: truncated payload")
    (json_len,) = struct.unpack("<I", payload[:4])
    if 4 + json_len > len(payload):
        raise ValueError(f"{path}: jsonLen {json_len} exceeds payload {len(payload)}")
    meta = json.loads(payload[4:4 + json_len].decode("utf-8"))
    blob_start = (4 + json_len + 3) & ~3
    if blob_start > len(payload):
        raise ValueError(f"{path}: blob_start {blob_start} exceeds payload {len(payload)}")
    blob = memoryview(payload)[blob_start:]
    return meta, blob, len(data)


def read_blob(blob, offset, count, dtype):
    if not isinstance(offset, int) or offset < 0 or (offset & 3) != 0:
        raise ValueError(f"Invalid 4-byte aligned offset: {offset!r}")
    nbytes = count * np.dtype(dtype).itemsize
    if offset + nbytes > len(blob):
        raise ValueError(f"Blob slice [{offset}:{offset + nbytes}] exceeds blob length {len(blob)}")
    return np.frombuffer(blob[offset:offset + nbytes], dtype=dtype).copy()


def verify_model_bin(path, expected_car=None):
    meta, blob, file_bytes = decode_model_bin(path)
    if meta.get("version") != 1:
        raise ValueError(f"{path}: version={meta.get('version')!r}, expected 1")
    if expected_car and meta.get("car") != expected_car:
        raise ValueError(f"{path}: car={meta.get('car')!r}, expected {expected_car!r}")
    bbox = meta.get("bbox")
    if not isinstance(bbox, dict) or len(bbox.get("min", [])) != 3 or len(bbox.get("max", [])) != 3:
        raise ValueError(f"{path}: invalid bbox {bbox!r}")
    bmin = np.array(bbox["min"], dtype=np.float64)
    bmax = np.array(bbox["max"], dtype=np.float64)
    if np.any(bmin > bmax):
        raise ValueError(f"{path}: inverted bbox {bmin} > {bmax}")
    span = bmax - bmin

    sources = meta.get("sources")
    if not isinstance(sources, dict) or not sources:
        raise ValueError(f"{path}: empty sources")
    for rel, expected_sha in sources.items():
        full = os.path.join(REPO, rel)
        if not os.path.isfile(full):
            raise ValueError(f"{path}: missing source {rel}")
        actual_sha = sha256_file(full)
        if actual_sha != expected_sha:
            raise ValueError(f"{path}: sha256 mismatch for {rel}: {actual_sha} != {expected_sha}")

    textures = meta.get("textures")
    if not isinstance(textures, dict):
        raise ValueError(f"{path}: missing textures dict")
    for tkey, tinfo in textures.items():
        tw, th = int(tinfo["width"]), int(tinfo["height"])
        if tw <= 0 or th <= 0:
            raise ValueError(f"{path}: texture {tkey} invalid dims {tw}x{th}")
        _ = read_blob(blob, tinfo["rgba"], tw * th * 4, "u1")

    meshes = meta.get("meshes")
    if not isinstance(meshes, list) or not meshes:
        raise ValueError(f"{path}: empty meshes")

    seen_kinds = set()
    decoded = {}
    total_verts = 0
    total_tris = 0

    for m in meshes:
        kind = m.get("kind")
        if kind not in KINDS_ORDER:
            raise ValueError(f"{path}: unknown mesh kind {kind!r}")
        if kind in seen_kinds:
            raise ValueError(f"{path}: duplicate mesh kind {kind!r}")
        seen_kinds.add(kind)

        vc = int(m["vertexCount"])
        ic = int(m["indexCount"])
        if vc <= 0 or ic <= 0 or (ic % 3) != 0:
            raise ValueError(f"{path}: mesh {kind} invalid counts vc={vc} ic={ic}")

        qpos = read_blob(blob, m["pos"], vc * 3, "<u2").reshape(vc, 3)
        qnrm = read_blob(blob, m["nrm"], vc * 3, "i1").reshape(vc, 3)
        idx = read_blob(blob, m["idx"], ic, "<u4")
        if int(idx.max()) >= vc:
            raise ValueError(f"{path}: mesh {kind} index {int(idx.max())} >= vertexCount {vc}")

        pos = bmin + (qpos.astype(np.float64) / 65535.0) * span

        if kind in ("lightbar", "taxiSign"):
            if "uv" in m or "tex" in m:
                raise ValueError(f"{path}: mesh {kind} must not have uv/tex")
            if "col" not in m:
                raise ValueError(f"{path}: mesh {kind} missing col")
            _ = read_blob(blob, m["col"], vc * 3, "u1").reshape(vc, 3)
        else:
            if "col" in m:
                raise ValueError(f"{path}: mesh {kind} must not have col")
            if "uv" not in m:
                raise ValueError(f"{path}: mesh {kind} missing uv")
            quv = read_blob(blob, m["uv"], vc * 2, "<u2").reshape(vc, 2)
            uv = quv.astype(np.float64) / 65535.0
            if uv.min() < 0.0 or uv.max() > 1.0:
                raise ValueError(f"{path}: mesh {kind} UV outside [0,1]")
            if kind in ("wheel", "wheelRear", "pushbar"):
                tkey = m.get("tex")
                if tkey not in textures:
                    raise ValueError(f"{path}: mesh {kind} invalid tex {tkey!r}")
            elif "tex" in m:
                raise ValueError(f"{path}: mesh {kind} must not have tex")

        decoded[kind] = pos
        total_verts += vc
        total_tris += ic // 3

    if "body" not in decoded or "wheel" not in decoded:
        raise ValueError(f"{path}: missing required body/wheel mesh")

    # Wheel assertions: bottom y ~= 0 and X symmetric
    w_all = [decoded["wheel"]]
    if "wheelRear" in decoded:
        w_all.append(decoded["wheelRear"])
        w_r = decoded["wheelRear"]
        if abs(float(w_r[:, 0].min()) + float(w_r[:, 0].max())) >= 0.02:
            raise ValueError(f"{path}: wheelRear not X symmetric: [{w_r[:,0].min():.4f}, {w_r[:,0].max():.4f}]")
    w_f = decoded["wheel"]
    if abs(float(w_f[:, 0].min()) + float(w_f[:, 0].max())) >= 0.02:
        raise ValueError(f"{path}: wheel not X symmetric: [{w_f[:,0].min():.4f}, {w_f[:,0].max():.4f}]")
    w_cat = np.concatenate(w_all, axis=0)
    w_min_y = float(w_cat[:, 1].min())
    if abs(w_min_y) > 0.01:
        raise ValueError(f"{path}: wheels bottom y={w_min_y:.4f} not ~= 0")

    # Body + glass bbox (panoramic roof is in glass)
    body_pts = decoded["body"]
    if "glass" in decoded:
        body_pts = np.concatenate([body_pts, decoded["glass"]], axis=0)
    body_min = body_pts.min(axis=0)
    body_max = body_pts.max(axis=0)

    # Accessory assertions
    for kind in ("lightbar", "taxiSign"):
        if kind in decoded:
            ap = decoded[kind]
            amin, amax = ap.min(axis=0), ap.max(axis=0)
            if (amin[0] < body_min[0] - 0.01 or amax[0] > body_max[0] + 0.01 or
                    amin[2] < body_min[2] - 0.01 or amax[2] > body_max[2] + 0.01):
                raise ValueError(f"{path}: {kind} XZ [{amin[0]:.3f},{amax[0]:.3f}]x[{amin[2]:.3f},{amax[2]:.3f}] outside body XZ [{body_min[0]:.3f},{body_max[0]:.3f}]x[{body_min[2]:.3f},{body_max[2]:.3f}]")
            dz = abs(float(amin[1]) - float(body_max[1]))
            if dz >= 0.15:
                raise ValueError(f"{path}: {kind} bottom y={amin[1]:.4f} vs body top y={body_max[1]:.4f} (diff={dz:.4f} >= 0.15)")

    if "pushbar" in decoded:
        pp = decoded["pushbar"]
        pmin, pmax = pp.min(axis=0), pp.max(axis=0)
        # Front pushbar mounts ahead of the front bumper (-Z in Y-up) while its brackets extend back under the nose.
        if (pmin[0] < body_min[0] - 0.01 or pmax[0] > body_max[0] + 0.01 or
                pmin[2] < body_min[2] - 0.15 or pmax[2] > body_max[2] + 0.01 or pmax[2] < body_min[2]):
            raise ValueError(f"{path}: pushbar XZ [{pmin[0]:.3f},{pmax[0]:.3f}]x[{pmin[2]:.3f},{pmax[2]:.3f}] out of body range [{body_min[0]:.3f},{body_max[0]:.3f}]x[{body_min[2]:.3f},{body_max[2]:.3f}]")
        if pmin[1] < 0.0 or pmax[1] > body_max[1]:
            raise ValueError(f"{path}: pushbar Y [{pmin[1]:.3f},{pmax[1]:.3f}] out of [0, {body_max[1]:.3f}]")

    kinds_str = ",".join(m["kind"] for m in meshes)
    print(f"{meta['car']}: verts={total_verts} tris={total_tris} bytes={file_bytes} kinds={kinds_str}")
    return meta


def srgb_u8_to_linear(arr_u8):
    c = arr_u8.astype(np.float32) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def render_model_bin(model_bin_path, out_png, packs_by_car, acc_filter=None):
    import bpy
    import mathutils

    meta, blob, _ = decode_model_bin(model_bin_path)
    car = meta["car"]
    bmin = np.array(meta["bbox"]["min"], dtype=np.float64)
    bmax = np.array(meta["bbox"]["max"], dtype=np.float64)
    span = bmax - bmin

    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene

    # Reconstruct textures from model.bin
    tex_images = {}
    for tkey, tinfo in meta["textures"].items():
        tw, th = int(tinfo["width"]), int(tinfo["height"])
        rgba_top = read_blob(blob, tinfo["rgba"], tw * th * 4, "u1").reshape(th, tw, 4)
        rgba_bot = rgba_top[::-1].astype(np.float32) / 255.0
        img = bpy.data.images.new(f"tex_{tkey}", width=tw, height=th, alpha=True)
        img.pixels.foreach_set(np.ascontiguousarray(rgba_bot).ravel())
        img.pack()
        tex_images[tkey] = img

    # Body default paint texture from packs.json sources
    body_png = next((p for p in packs_by_car[car]["sources"] if p.lower().endswith(".png")), None)
    body_img = bpy.data.images.load(os.path.join(REPO, body_png)) if body_png else None

    def make_tex_mat(name, img, roughness=0.35, metallic=0.1, closest=False):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        nt = mat.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if img is not None:
            tx = nt.nodes.new("ShaderNodeTexImage")
            tx.image = img
            tx.interpolation = "Closest" if closest else "Linear"
            nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
        return mat

    glass_mat = bpy.data.materials.new("glass")
    glass_mat.use_nodes = True
    g_bsdf = glass_mat.node_tree.nodes["Principled BSDF"]
    g_bsdf.inputs["Base Color"].default_value = (0.04, 0.05, 0.07, 1.0)
    g_bsdf.inputs["Roughness"].default_value = 0.08
    g_bsdf.inputs["Metallic"].default_value = 0.25
    g_bsdf.inputs["Alpha"].default_value = 0.58

    all_pts = []
    for m in meta["meshes"]:
        kind = m["kind"]
        if acc_filter is not None and kind in ("lightbar", "taxiSign", "pushbar") and kind not in acc_filter:
            continue
        vc = int(m["vertexCount"])
        ic = int(m["indexCount"])
        qpos = read_blob(blob, m["pos"], vc * 3, "<u2").reshape(vc, 3)
        pos_y = bmin + (qpos.astype(np.float64) / 65535.0) * span
        # Y-up (X, Y, Z) -> Blender Z-up (X, -Z, Y)
        pos_bl = np.column_stack([pos_y[:, 0], -pos_y[:, 2], pos_y[:, 1]])
        all_pts.append(pos_bl)

        idx = read_blob(blob, m["idx"], ic, "<u4").reshape(-1, 3)

        me = bpy.data.meshes.new(kind)
        me.from_pydata(pos_bl.tolist(), [], idx.tolist())

        qnrm = read_blob(blob, m["nrm"], vc * 3, "i1").reshape(vc, 3).astype(np.float64) / 127.0
        nrm_bl = np.column_stack([qnrm[:, 0], -qnrm[:, 2], qnrm[:, 1]])
        me.normals_split_custom_set_from_vertices(nrm_bl.tolist())

        if "uv" in m:
            quv = read_blob(blob, m["uv"], vc * 2, "<u2").reshape(vc, 2).astype(np.float64) / 65535.0
            uv_bl = np.column_stack([quv[:, 0], 1.0 - quv[:, 1]])
            uv_lyr = me.uv_layers.new(name="UV0")
            loop_v = np.empty(len(me.loops), dtype=np.int32)
            me.loops.foreach_get("vertex_index", loop_v)
            uv_lyr.data.foreach_set("uv", np.ascontiguousarray(uv_bl[loop_v], dtype=np.float32).ravel())

        if "col" in m:
            col_u8 = read_blob(blob, m["col"], vc * 3, "u1").reshape(vc, 3)
            col_lin = srgb_u8_to_linear(col_u8)
            rgba = np.column_stack([col_lin, np.ones((vc, 1), dtype=np.float32)])
            ca = me.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
            loop_v = np.empty(len(me.loops), dtype=np.int32)
            me.loops.foreach_get("vertex_index", loop_v)
            ca.data.foreach_set("color", np.ascontiguousarray(rgba[loop_v], dtype=np.float32).ravel())

        me.update()
        ob = bpy.data.objects.new(kind, me)
        sc.collection.objects.link(ob)

        if kind == "body":
            ob.data.materials.append(make_tex_mat("body", body_img, roughness=0.30, metallic=0.15))
        elif kind == "glass":
            ob.data.materials.append(glass_mat)
        elif kind in ("wheel", "wheelRear", "pushbar"):
            ob.data.materials.append(make_tex_mat(kind, tex_images[m["tex"]], roughness=0.75, metallic=0.05, closest=True))
        else:
            cmat = bpy.data.materials.new(kind)
            cmat.use_nodes = True
            nt = cmat.node_tree
            bsdf = nt.nodes["Principled BSDF"]
            bsdf.inputs["Roughness"].default_value = 0.25
            attr_node = nt.nodes.new("ShaderNodeAttribute")
            attr_node.attribute_name = "Col"
            nt.links.new(attr_node.outputs["Color"], bsdf.inputs["Base Color"])
            ob.data.materials.append(cmat)

    pts = np.concatenate(all_pts, axis=0)
    ctr = (pts.min(axis=0) + pts.max(axis=0)) * 0.5
    diag = float(np.linalg.norm(pts.max(axis=0) - pts.min(axis=0)))

    # Ground plane at z = 0
    gm = bpy.data.meshes.new("ground")
    gm.from_pydata([(-20, -20, 0), (20, -20, 0), (20, 20, 0), (-20, 20, 0)], [], [(0, 1, 2, 3)])
    gob = bpy.data.objects.new("ground", gm)
    gmat = bpy.data.materials.new("ground")
    gmat.use_nodes = True
    gmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.14, 0.16, 0.19, 1.0)
    gmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
    gob.data.materials.append(gmat)
    sc.collection.objects.link(gob)

    # Lighting & camera (front 3/4 view matching proto.js 34f: Blender X=right, Y=front, Z=up)
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.28, 0.33, 0.40, 1.0)
    sc.world.node_tree.nodes["Background"].inputs[1].default_value = 1.1

    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.2
    sun.rotation_euler = (math.radians(42), math.radians(15), math.radians(-35))
    sc.collection.objects.link(sun)

    fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "SUN"))
    fill.data.energy = 1.2
    fill.rotation_euler = (math.radians(60), math.radians(-20), math.radians(140))
    sc.collection.objects.link(fill)

    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 45
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam

    d = mathutils.Vector((1.05, 1.25, 0.48)).normalized() * (diag * 1.15)
    cam.location = mathutils.Vector(ctr.tolist()) + d
    cam.rotation_euler = (mathutils.Vector(ctr.tolist()) - cam.location).to_track_quat("-Z", "Y").to_euler()

    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 32
    sc.render.resolution_x = 1280
    sc.render.resolution_y = 800
    sc.view_settings.view_transform = "Standard"
    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    sc.render.filepath = out_png
    bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--car", default="all")
    ap.add_argument("--out", default="temp/livery-packs")
    ap.add_argument("--verify", action="store_true")
    ap.add_argument("--verify-only", action="store_true")
    ap.add_argument("--render", default=None)
    ap.add_argument("--render-acc", default=None)
    args = ap.parse_args(argv)

    packs = json.load(open(PACKS_JSON, encoding="utf-8"))
    packs_by_car = {p["car"]: p for p in packs}
    if args.car == "all":
        targets = packs
    elif args.car in packs_by_car:
        targets = [packs_by_car[args.car]]
    else:
        raise SystemExit(f"Unknown --car {args.car!r}; choices: all, {', '.join(packs_by_car)}")

    out_root = args.out if os.path.isabs(args.out) else os.path.join(REPO, args.out)

    acc_maps = None
    if not args.verify_only:
        lb_txt = os.path.join(SCR_DIR, "MinidoracatTesla_Lightbar.txt")
        ts_txt = os.path.join(SCR_DIR, "MinidoracatTesla_TaxiSign.txt")
        pb_txt = os.path.join(SCR_DIR, "MinidoracatTesla_PushBar.txt")
        acc_maps = {
            "lightbar": (lb_txt, parse_accessory_templates(lb_txt, "MinidoracatTesla_Lightbar_")),
            "taxiSign": (ts_txt, parse_accessory_templates(ts_txt, "MinidoracatTesla_TaxiSign_")),
            "pushbar": (pb_txt, parse_accessory_templates(pb_txt, "MinidoracatTesla_PushBar_")),
        }

    acc_filter = set(args.render_acc.split(",")) if args.render_acc else None

    for entry in targets:
        car = entry["car"]
        model_path = os.path.join(out_root, car, "model.bin")
        if not args.verify_only:
            model_path = export_car(entry, out_root, acc_maps)
        if args.verify or args.verify_only:
            verify_model_bin(model_path, expected_car=car)
        if args.render:
            render_dir = args.render if os.path.isabs(args.render) else os.path.join(REPO, args.render)
            out_png = os.path.join(render_dir, f"{car}.png")
            render_model_bin(model_path, out_png, packs_by_car, acc_filter=acc_filter)


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception:
        traceback.print_exc()
        sys.exit(1)
