# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow>=10"]
# ///
"""Upgrade kit item icons (Item_MinidoracatTesla_ArmorInner / ArmorOuter / Fridge / RoofRack / RoofRackDeck / RoofRackBed.png): primitives in Blender, the
Workbench render and 32 px fit of drive_unit_icon.py (build.fit_icon). Drawn here, no Tesla artwork.

    uv run scripts/blender/props/upgrade_icons.py          # renders temp/props/icons/<kind>_icon.png, writes the MOD icons
    uv run scripts/blender/props/upgrade_icons.py RoofRack # only the kinds named
    uv run scripts/blender/props/upgrade_icons.py --cpu    # no GPU (Workbench needs one): Cycles CPU as build.py --cpu
"""
import math
import subprocess
import sys
from pathlib import Path

try:
    import bpy
    from mathutils import Vector
except ImportError:
    bpy = None

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
RAW = ROOT / "temp" / "props" / "icons"
TEX = ROOT / "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/textures"
KINDS = ("ArmorInner", "ArmorOuter", "Fridge", "RoofRack", "RoofRackDeck", "RoofRackBed")


def mat(name, rgb, rough=0.85, spec=0.15):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)                    # Workbench MATERIAL colour
    m.use_nodes = True                             # Cycles (--cpu)
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = rough  # 0.85: the white world would grey out the dark parts
    bsdf.inputs["Specular IOR Level"].default_value = spec
    return m


def add(kind, loc, rot, m, scale=None, **kw):
    getattr(bpy.ops.mesh, f"primitive_{kind}_add")(location=loc, rotation=rot, **kw)
    ob = bpy.context.object
    if scale:
        ob.scale = scale
    ob.data.materials.append(m)
    return ob


def tube(a, b, m, r):
    """A cylinder from point a to point b (x, y, z)."""
    a, b = Vector(a), Vector(b)
    ob = add("cylinder", (a + b) / 2, (0, 0, 0), m, radius=r, depth=(b - a).length, vertices=24)
    ob.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
    return ob


def armor_inner():
    """Reinforcement kit: three steel plates fanned out, bolt holes along the top plate's edges, a few bolts."""
    steel, edge, hole, bolt = (mat("steel", (0.50, 0.52, 0.55)), mat("edge", (0.34, 0.36, 0.38)),
                               mat("hole", (0.08, 0.08, 0.09)), mat("bolt", (0.62, 0.55, 0.30)))
    for i, (dz, rz) in enumerate(((0.0, -12), (0.12, 0), (0.24, 12))):
        add("cube", (0, 0, dz), (0, 0, math.radians(rz)), steel if i == 2 else edge, (1.0, 0.62, 0.04), size=1)
    r = math.radians(12)
    for sx in (-0.42, 0.42):
        for sy in (-0.22, 0, 0.22):
            x, y = sx * math.cos(r) - sy * math.sin(r), sx * math.sin(r) + sy * math.cos(r)
            add("cylinder", (x, y, 0.265), (0, 0, 0), hole, radius=0.04, depth=0.02, vertices=16)
    for x, y in ((0.62, -0.42), (0.74, -0.28), (0.56, -0.22)):      # loose bolts next to the stack
        add("cylinder", (x, y, 0.05), (0, 0, 0), bolt, radius=0.06, depth=0.08, vertices=6)
        add("cylinder", (x, y, 0.13), (0, 0, 0), bolt, radius=0.025, depth=0.12, vertices=12)


def armor_outer():
    """Bull bar, wide and low: gunmetal tubes (bottom bar, centre hoop, grille bars, side wings) on steel brackets.
    Semi-gloss so the tubes catch a highlight along their length: the matte near-black of v1 vanished on dark panels."""
    gun, mount = mat("gunmetal", (0.26, 0.27, 0.29), rough=0.35, spec=0.6), mat("mount", (0.50, 0.52, 0.55))
    r = 0.085
    tube((-0.7, 0, 0), (0.7, 0, 0), gun, r * 1.2)                                     # bottom bar
    for s in (-1, 1):
        tube((s * 0.3, 0, 0), (s * 0.3, 0, 0.5), gun, r)                              # hoop uprights
        tube((s * 0.1, 0, 0), (s * 0.1, 0, 0.75), gun, r * 0.8)                       # grille bars
        tube((s * 0.3, 0, 0.45), (s * 0.68, 0, 0.02), gun, r)                         # side wings
        add("cube", (s * 0.3, 0.2, 0.05), (0, 0, 0), mount, (0.16, 0.34, 0.22), size=1)  # mounting brackets
    add("torus", (0, 0, 0.5), (math.radians(90), 0, 0), gun, major_radius=0.3, minor_radius=r,
        major_segments=48, minor_segments=16)
    hoop = bpy.context.object
    cut = add("cube", (0, 0, 0.2), (0, 0, 0), gun, (1.0, 0.4, 0.6), size=1)          # keep the hoop's top half
    b = hoop.modifiers.new("cut", "BOOLEAN")
    b.operation, b.object = "DIFFERENCE", cut
    bpy.context.view_layer.objects.active = hoop
    bpy.ops.object.modifier_apply(modifier="cut")
    bpy.data.objects.remove(cut)


def fridge():
    """Car fridge: charcoal box, light grey lid with a handle recess, blue display, fold-down side handles."""
    body, lid, dark, blue = (mat("body", (0.025, 0.025, 0.028)), mat("lid", (0.45, 0.47, 0.49)),
                             mat("dark", (0.006, 0.006, 0.006)), mat("blue", (0.05, 0.40, 1.0)))
    add("cube", (0, 0, 0), (0, 0, 0), body, (1.3, 0.7, 0.62), size=1)
    add("cube", (0, 0, 0.37), (0, 0, 0), lid, (1.34, 0.74, 0.14), size=1)
    add("cube", (0, 0, 0.445), (0, 0, 0), dark, (0.5, 0.14, 0.02), size=1)            # lid handle recess
    add("cube", (0, -0.36, 0.38), (0, 0, 0), dark, (1.0, 0.02, 0.03), size=1)          # lid seam
    add("cube", (0.3, -0.355, 0.08), (0, 0, 0), lid, (0.42, 0.02, 0.24), size=1)       # control panel
    add("cube", (0.25, -0.37, 0.1), (0, 0, 0), blue, (0.2, 0.01, 0.11), size=1)        # display
    for i in range(4):                                                                   # front vents
        add("cube", (-0.3, -0.355, 0.16 - i * 0.09), (0, 0, 0), dark, (0.42, 0.02, 0.035), size=1)
    for s in (-1, 1):                                                                    # side handles
        tube((s * 0.68, -0.25, 0.12), (s * 0.68, 0.25, 0.12), lid, 0.035)
        add("cube", (0, s * 0.25, -0.34), (0, 0, 0), dark, (1.2, 0.1, 0.06), size=1)  # feet


def roof_rack():
    """Cybertruck roof rack: a low steel tube basket (floor frame, slats, top rail on short uprights) on two black
    cross bars with rubber feet, the gunmetal of the bull bar kit."""
    gun, dark = mat("gunmetal", (0.26, 0.27, 0.29), rough=0.35, spec=0.6), mat("dark", (0.03, 0.03, 0.035))
    w, d, h, r = 0.7, 0.45, 0.22, 0.045
    loop = ((-w, -d), (w, -d), (w, d), (-w, d))
    for z, rr in ((0.0, r * 0.8), (h, r)):                                              # floor frame, top rail
        for (x0, y0), (x1, y1) in zip(loop, loop[1:] + loop[:1]):
            tube((x0, y0, z), (x1, y1, z), gun, rr)
    for x, y in loop + ((0, -d), (0, d)):                                               # uprights
        tube((x, y, 0), (x, y, h), gun, r * 0.7)
    for x in (-0.45, -0.15, 0.15, 0.45):                                                # floor slats
        tube((x, -d, 0), (x, d, 0), gun, r * 0.55)
    for x in (-0.42, 0.42):                                                             # cross bars, feet
        add("cube", (x, 0, -0.09), (0, 0, 0), dark, (0.1, 1.15, 0.07), size=1)
        for s in (-1, 1):
            add("cube", (x, s * 0.52, -0.16), (0, 0, 0), dark, (0.14, 0.12, 0.09), size=1)


def roof_rack_deck():
    """Cybertruck roof rack, platform: a flat bar edge round a deck of flat slats, a wind fairing at the far end
    leaning back over it, on the basket's black cross bars and rubber feet, the gunmetal of the bull bar kit."""
    gun, dark = mat("gunmetal", (0.26, 0.27, 0.29), rough=0.35, spec=0.6), mat("dark", (0.03, 0.03, 0.035))
    w, d, e = 0.7, 0.45, 0.06                                                           # half width, half depth, edge
    for loc, size in (((0, -d, 0), (2 * w + e, e, e)), ((0, d, 0), (2 * w + e, e, e)),  # flat bar edge
                      ((-w, 0, 0), (e, 2 * d, e)), ((w, 0, 0), (e, 2 * d, e))):
        add("cube", loc, (0, 0, 0), gun, size, size=1)
    for x in (-0.5, -0.25, 0.0, 0.25, 0.5):                                             # deck slats
        add("cube", (x, 0, -0.01), (0, 0, 0), gun, (0.17, 2 * d, 0.025), size=1)
    add("cube", (0, d + 0.02, 0.06), (math.radians(55), 0, 0), gun, (2 * w - 0.1, 0.02, 0.16), size=1)  # fairing
    for x in (-0.42, 0.42):                                                             # cross bars, feet
        add("cube", (x, 0, -0.09), (0, 0, 0), dark, (0.1, 1.15, 0.07), size=1)
        for s in (-1, 1):
            add("cube", (x, s * 0.52, -0.16), (0, 0, 0), dark, (0.14, 0.12, 0.09), size=1)


def roof_rack_bed():
    """Cybertruck roof rack, bed rack: two dark solid steel side panels (low at one end, tall and raked at the other)
    with rows of small dark openings across each panel, a level frame of cross bars on top, black rubber feet, and a
    rear lamp pod."""
    gun = mat("gunmetal", (0.34, 0.35, 0.38), rough=0.35, spec=0.6)
    plate = mat("plate", (0.20, 0.21, 0.24), rough=0.45, spec=0.45)
    hole = mat("hole", (0.012, 0.012, 0.015), rough=0.95, spec=0.0)
    dark = mat("dark", (0.03, 0.03, 0.035))
    w, d, r, x_ft, x_rt = 0.80, 0.44, 0.034, -0.68, 0.65    # half length, half width, bar radius, front/rear top corners
    sill = lambda x: -(0.12 + 0.48 * (x + w) / (2 * w))     # noqa: E731  lower edge under top frame (z = 0)
    pt = 0.035                                              # panel thickness across y

    # Solid trapezoidal side panels (split faces so shade_smooth keeps sharp edges) + recessed black slot rows
    outer = [(x_ft, 0.0), (-w, sill(-w)), (w, sill(w)), (x_rt, 0.0)]
    tris = [(0, 1, 2), (0, 2, 3)]
    for s in (-1, 1):
        yc = s * d
        V, T = [], []
        b0 = len(V)
        V += [(x, yc - pt / 2, z) for x, z in outer]
        T += [(b0 + a, b0 + b, b0 + c) for a, b, c in tris]
        b1 = len(V)
        V += [(x, yc + pt / 2, z) for x, z in outer]
        T += [(b1 + a, b1 + c, b1 + b) for a, b, c in tris]
        for i in range(4):
            p0, p1 = outer[i], outer[(i + 1) % 4]
            bw = len(V)
            V += [(p0[0], yc - pt / 2, p0[1]), (p1[0], yc - pt / 2, p1[1]),
                  (p0[0], yc + pt / 2, p0[1]), (p1[0], yc + pt / 2, p1[1])]
            T += [(bw, bw + 2, bw + 3), (bw, bw + 3, bw + 1)]
        me = bpy.data.meshes.new(f"panel_{s}")
        me.from_pydata(V, [], T)
        me.materials.append(plate)
        ob = bpy.data.objects.new(f"panel_{s}", me)
        bpy.context.scene.collection.objects.link(ob)
        # Rows of dark cutouts on both sides of each panel so they read cleanly as perforated rows at 32 px
        for cx in (-0.42, -0.22, -0.02, 0.18, 0.38, 0.56):
            for cz in (-0.11, -0.25, -0.39):
                if cz - 0.055 > sill(cx - 0.05) + 0.035 and cz - 0.055 > sill(cx + 0.05) + 0.035:
                    x_max = x_rt + (w - x_rt) * ((cz + 0.045) / sill(w))
                    if cx + 0.055 < x_max - 0.03:
                        add("cube", (cx, yc, cz), (0, 0, 0), hole, (0.095, pt + 0.012, 0.075), size=1)
        tube((x_ft, yc, 0), (x_rt, yc, 0), gun, r)                                       # top rail
        for x in (-0.54, 0.02, 0.62):                                                    # rubber feet
            add("cube", (x, yc, sill(x) - 0.045), (0, 0, 0), dark, (0.14, 0.10, 0.075), size=1)
    for x in (x_ft + 0.03, -0.32, 0.0, 0.32, x_rt - 0.04):                               # 5 cross bars
        tube((x, -d, 0), (x, d, 0), gun, r * 0.85)
    add("cube", (x_rt - 0.04, 0, -0.06), (0, 0, 0), dark, (0.07, 0.24, 0.065), size=1)  # rear lamp housing


def scene(kind):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    {"ArmorInner": armor_inner, "ArmorOuter": armor_outer, "Fridge": fridge, "RoofRack": roof_rack,
     "RoofRackDeck": roof_rack_deck, "RoofRackBed": roof_rack_bed}[kind]()
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = bpy.context.selected_objects[0]
    bpy.ops.object.join()
    bpy.ops.object.shade_smooth()
    return bpy.context.object


def render(ob, out, cpu):
    sc = bpy.context.scene
    if cpu:                                        # props_blender.reset()'s white world and sun, dimmed to keep the darks
        sc.render.engine, sc.cycles.device, sc.cycles.samples = "CYCLES", "CPU", 48
        sc.view_settings.view_transform = "Standard"
        w = sc.world = bpy.data.worlds.new("W")
        w.use_nodes = True
        w.node_tree.nodes["Background"].inputs["Color"].default_value = (1, 1, 1, 1)
        w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.35
        sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
        sun.data.energy = 1.8
        sun.rotation_euler = Vector((0.45, 0.75, -0.75)).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(sun)
    else:
        sc.render.engine = "BLENDER_WORKBENCH"
        sh = sc.display.shading
        sh.light, sh.color_type, sh.show_cavity = "STUDIO", "MATERIAL", False
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = 256
    cs = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    target = sum(cs, Vector()) / 8
    cd = bpy.data.cameras.new("IconCam")
    cd.type, cd.ortho_scale = "ORTHO", 2.4
    cam = bpy.data.objects.new("IconCam", cd)
    sc.collection.objects.link(cam)
    a, e = math.radians(30), math.radians(25)
    cam.location = target + Vector((math.cos(e) * math.sin(a), -math.cos(e) * math.cos(a), math.sin(e))) * 5
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    sc.render.filepath = str(out)
    bpy.ops.render.render(write_still=True)


if bpy:
    args = sys.argv[sys.argv.index("--") + 1:]
    render(scene(args[0]), RAW / f"{args[0]}_icon.png", "--cpu" in args)
else:
    sys.path.insert(0, str(HERE))
    from build import BLENDER, fit_icon
    from PIL import Image
    RAW.mkdir(parents=True, exist_ok=True)
    names = [a for a in sys.argv[1:] if a != "--cpu"]
    unknown = [a for a in names if a not in KINDS]
    if unknown:   # a typo (a kind or an option) would otherwise fall back to all kinds and overwrite every icon
        sys.exit(f"unknown argument {unknown}; kinds {KINDS} and --cpu only")
    for kind in names or KINDS:
        subprocess.run([str(BLENDER), "-b", "--factory-startup", "--python", __file__, "--", kind, *sys.argv[1:]],
                       check=True)
        icon = TEX / f"Item_MinidoracatTesla_{kind}.png"
        fit_icon(Image.open(RAW / f"{kind}_icon.png")).save(icon)
        print(f"wrote {icon}")
