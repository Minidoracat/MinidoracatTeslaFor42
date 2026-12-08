"""blender -b --python fbx_cmp.py -- a.fbx b.fbx : per mesh, triangle multiset (0.1 mm) and UV0 diffs (not UV1,
normals or winding: a diagnostic, not a release check)"""
import sys
from collections import Counter
import bpy, numpy as np

def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path)
    for o in bpy.data.objects:
        if o.type == "ARMATURE":
            o.data.pose_position = "REST"
    dg, out = bpy.context.evaluated_depsgraph_get(), {}
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        me = o.evaluated_get(dg).to_mesh()
        me.calc_loop_triangles()
        co = np.array([o.matrix_world @ v.co for v in me.vertices])
        lt = np.array([t.loops[:] for t in me.loop_triangles])
        lv = np.array([l.vertex_index for l in me.loops])
        uv = np.zeros((len(me.loops), 2))
        if me.uv_layers:
            me.uv_layers[0].data.foreach_get("uv", uv.ravel())
        P = np.round(co[lv[lt]] / 1e-4).astype(np.int64)
        U = np.round(uv[lt] / 1e-5).astype(np.int64)
        keys = Counter()
        for p, u in zip(P, U):
            o3 = sorted(range(3), key=lambda i: tuple(p[i]))
            keys[(tuple(map(tuple, p[o3])), tuple(map(tuple, u[o3])))] += 1
        out[o.name] = keys
    return out

a, b = sys.argv[sys.argv.index("--") + 1:][:2]
A, Bm = load(a), load(b)
for n in sorted(set(A) | set(Bm)):
    ka, kb = A.get(n, Counter()), Bm.get(n, Counter())
    ga = Counter(k[0] for k in ka.elements()); gb = Counter(k[0] for k in kb.elements())
    print(f"MESH {n}: tris {sum(ka.values())} -> {sum(kb.values())}, geom removed {sum((ga - gb).values())} added {sum((gb - ga).values())}, "
          f"geom+uv removed {sum((ka - kb).values())} added {sum((kb - ka).values())}")
