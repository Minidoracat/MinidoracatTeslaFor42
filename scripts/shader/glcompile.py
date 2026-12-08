# /// script
# requires-python = ">=3.10"
# dependencies = ["glfw", "PyOpenGL", "numpy"]
# ///
"""Offline compile + link of MinidoracatTesla_vehicle (vanilla vehicle_multiuv_noreflect as control) the way
ShaderUnit.java prepares them: #include "x" inlines x.h and adds x.glsl as an extra unit (:68-82,226-300); GL 2.1 mode
rewrites #version 330 -> 120, layout(...) in -> attribute (:296-350). Hidden GLFW window, compatibility context.
Also checks the reflection test: an empty texture unit 8 must read reflectionsOn = 0, a bound 4 x 4 texture 1; and
draws the light bar's lens and a colZone25 paint texel to read back which TextureLightsEnables2 slot lights what.

  uv run scripts/shader/glcompile.py          (exit 1 on any compile / link failure; set PZ_DIR for another install)

No GPU OpenGL (a VM: glGetString fails with error 1282)? Point PZ_GL_DLL at a Mesa opengl32.dll (llvmpipe), e.g.
C:/temp/blender52-mesa/opengl32.dll.
"""
import os
import re, sys
from pathlib import Path

if os.environ.get("PZ_GL_DLL"):
    # GLFW finds the loaded module by name; PyOpenGL asks find_library for a full path and would take system32's
    import ctypes, ctypes.util
    ctypes.WinDLL(os.environ["PZ_GL_DLL"])
    _find = ctypes.util.find_library
    ctypes.util.find_library = lambda n: os.environ["PZ_GL_DLL"] if n.lower() == "opengl32" else _find(n)
import glfw
from OpenGL import GL

VAN = Path(os.environ.get("PZ_DIR", "D:/SteamLibrary/steamapps/common/ProjectZomboid")) / "media/shaders"
MOD = Path(__file__).resolve().parents[2] / "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/shaders"


def find(name):
    for d in (MOD, VAN):
        if (d / name).exists():
            return d / name
    raise FileNotFoundError(name)


def prep(path, gl21, vert, extra):
    out = []
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        m = re.match(r'\s*#include\s+"([^"]+)"', line)
        if m:
            out.append(prep(find(m.group(1) + ".h"), gl21, vert, extra))
            g = m.group(1) + ".glsl"
            if g not in extra:
                extra.append(g)
            continue
        if gl21:
            if re.search(r"#version (330|110|130|140|430)", line):
                line = "#version 120"
            m = re.match(r"layout\s*\(\s*location\s*=\s*(\d+)\s*\)\s*in\s+(\w+)\s+(\w+);", line.strip()) if vert else None
            if m:
                line = f"attribute {m.group(2)} {m.group(3)};"
        out.append(line)
    return "\n".join(out)


def compile_(kind, src):
    s = GL.glCreateShader(kind)
    GL.glShaderSource(s, src)
    GL.glCompileShader(s)
    if not GL.glGetShaderiv(s, GL.GL_COMPILE_STATUS):
        raise RuntimeError(GL.glGetShaderInfoLog(s).decode())
    return s


def link(name, gl21, vsuffix="_static"):
    extra = []
    units = [compile_(GL.GL_VERTEX_SHADER, prep(find(name + vsuffix + ".vert"), gl21, True, []))]
    units.append(compile_(GL.GL_FRAGMENT_SHADER, prep(find(name + ".frag"), gl21, False, extra)))
    done = set()
    while extra:
        g = extra.pop(0)
        if g in done:
            continue
        done.add(g)
        units.append(compile_(GL.GL_FRAGMENT_SHADER, prep(find(g), gl21, False, extra)))
    p = GL.glCreateProgram()
    for u in units:
        GL.glAttachShader(p, u)
    GL.glLinkProgram(p)
    if not GL.glGetProgramiv(p, GL.GL_LINK_STATUS):
        raise RuntimeError(GL.glGetProgramInfoLog(p).decode())
    return p


def program(name, gl21, vsuffix="_static"):
    p = link(name, gl21, vsuffix)
    loc = {u: GL.glGetUniformLocation(p, u) for u in ("TextureRust", "TextureMask", "TexturePainColor", "Texture", "MatrixPalette", "Alpha",
                                                       "ReflectionParam")}
    return loc


def lightbar_pixels():
    """MinidoracatTesla_vehicle (static, GL 3.3) drawn over the window with every vertex on one UV1 code, read back:
    the light bar's L / R lens (UV1 u -LB_U - 0.5 - cell) lit only by its own TextureLightsEnables2 slot (2 = [2][0],
    13 = [1][3]: uploaded transposed as the engine does, Shader.java:712-716), the taxi sign's face (cell 16) and a
    livery pack's white lamp face (cell 17, 18+ white fallback) lit by either headlight slot (4 = [0][1], 8 = [0][2])
    and by no light bar slot, an unused low cell (5) clamped to LB_CELL[2], and a paint texel on mask colZone25
    (our roof glass zone) under a lit lights texel stays the skin with either slot on. -> failures."""
    import ctypes
    import numpy as np
    p = link("MinidoracatTesla_vehicle", False)
    GL.glUseProgram(p)
    u = lambda n: GL.glGetUniformLocation(p, n)   # noqa: E731
    eye = np.identity(4, np.float32)
    for n in ("ModelViewProjection", "transform"):
        GL.glUniformMatrix4fv(u(n), 1, False, eye)
    GL.glUniform3f(u("AmbientColour"), 1, 1, 1)
    GL.glUniform3f(u("TintColour"), 1, 1, 1)
    GL.glUniform4f(u("TexturePainColor"), 0.5, 0.5, 0.5, 1.0)
    texs = {}
    for unit, name, rgba in ((0, "Texture0", (0, 255, 0, 255)), (2, "TextureMask", (64, 64, 64, 255)),
                             (3, "TextureLights", (255, 0, 0, 255))):
        GL.glActiveTexture(GL.GL_TEXTURE0 + unit)
        t = GL.glGenTextures(1)
        GL.glBindTexture(GL.GL_TEXTURE_2D, t)
        GL.glTexImage2D(GL.GL_TEXTURE_2D, 0, GL.GL_RGBA, 1, 1, 0, GL.GL_RGBA, GL.GL_UNSIGNED_BYTE, bytes(rgba))
        GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MIN_FILTER, GL.GL_NEAREST)
        GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MAG_FILTER, GL.GL_NEAREST)
        GL.glUniform1i(u(name), unit)
        texs[name] = t
    for name in ("TextureRust", "TextureDamage1Overlay", "TextureDamage1Shell", "TextureDamage2Overlay",
                 "TextureDamage2Shell", "TextureReflectionA", "TextureReflectionB"):
        GL.glUniform1i(u(name), 9)                  # nothing bound: (0, 0, 0, 1) or (0, 0, 0, 0), alpha unused here
    vb = GL.glGenBuffers(1)
    GL.glBindBuffer(GL.GL_ARRAY_BUFFER, vb)
    bad = []

    def draw(u1, slots, ambient=1.0):
        GL.glUniform3f(u("AmbientColour"), ambient, ambient, ambient)
        # pos (x, y, 0, 1), normal (0, 0, 1, 0), uv (0.5, 0.5), uv2 (u1, 0.5): a triangle over the whole window
        v = np.array([[x, y, 0, 1, 0, 0, 1, 0, 0.5, 0.5, u1, 0.5] for x, y in ((-1, -1), (3, -1), (-1, 3))], np.float32)
        GL.glBufferData(GL.GL_ARRAY_BUFFER, v, GL.GL_STATIC_DRAW)
        for loc, size, off in ((0, 4, 0), (1, 4, 16), (2, 2, 32), (3, 2, 40)):
            GL.glEnableVertexAttribArray(loc)
            GL.glVertexAttribPointer(loc, size, GL.GL_FLOAT, False, 48, ctypes.c_void_p(off))
        m = np.zeros(16, np.float32)
        for s in slots:
            m[s] = 1.0
        GL.glUniformMatrix4fv(u("TextureLightsEnables2"), 1, True, m)
        GL.glClearColor(0.3, 0.3, 0.3, 1)
        GL.glClear(GL.GL_COLOR_BUFFER_BIT)
        GL.glDrawArrays(GL.GL_TRIANGLES, 0, 3)
        px = GL.glReadPixels(32, 32, 1, 1, GL.GL_RGBA, GL.GL_UNSIGNED_BYTE)
        return tuple(px[:3]) if isinstance(px, bytes) else tuple(int(c) for c in np.array(px).ravel()[:3])

    LB_U = 64.0
    sign = -LB_U - 0.5 - 16
    lamp = -LB_U - 0.5 - 17
    cases = [  # (label, UV1 u, enables2 slots set, test on (r, g, b)[, ambient])
        ("L lens (red) with slot 2", -LB_U - 0.5 - 8, (2,), lambda c: c[0] > 230 and c[2] < 120),
        ("L lens (red) with slot 13 only: off", -LB_U - 0.5 - 8, (13,), lambda c: c[0] < 90),
        ("L lens (red), none: off", -LB_U - 0.5 - 8, (), lambda c: c[0] < 90),
        ("R lens (blue) with slot 13", -LB_U - 0.5 - 11, (13,), lambda c: c[2] > 230 and c[0] < 120),
        ("R lens (blue) with slot 2 only: off", -LB_U - 0.5 - 11, (2,), lambda c: c[2] < 90),
        ("housing, both slots: unlit dark", -LB_U - 0.5 - 0, (2, 13), lambda c: max(c) < 40),
        ("paint on colZone25 + lit lights texel, slot 2: the skin", 0.5, (2,), lambda c: c[1] > 230 and c[0] < 20),
        ("paint on colZone25 + lit lights texel, slot 13: the skin", 0.5, (13,), lambda c: c[1] > 230 and c[0] < 20),
        # dim light (0.3): an unlit face is the yellow under it, a lit one the bright yellow
        ("taxi sign face with slot 4 (headlight R)", sign, (4,), lambda c: c[0] > 230 and c[1] > 180 and c[2] < 90, 0.3),
        ("taxi sign face with slot 8 (headlight L)", sign, (8,), lambda c: c[0] > 230 and c[1] > 180 and c[2] < 90, 0.3),
        ("taxi sign face with slots 2 and 13 only: off", sign, (2, 13), lambda c: c[0] < 100 and c[1] < 80, 0.3),
        ("taxi sign face, none: off", sign, (), lambda c: c[0] < 100 and c[1] < 80, 0.3),
        ("taxi sign face, none, daylight: yellow", sign, (), lambda c: c[0] > 230 and 150 < c[1] < 215 and c[2] < 40),
        ("taxi sign letters (cell 1) with slot 4: dark", -LB_U - 0.5 - 1, (4, 8), lambda c: max(c) < 40, 0.3),
        # livery pack's own part lamp face (cell 17; 18+ white fallback) and unused low cells clamped to LB_CELL[2]
        ("lamp face with slot 4 (headlight R)", lamp, (4,), lambda c: min(c) > 245, 0.3),
        ("lamp face with slot 8 (headlight L)", lamp, (8,), lambda c: min(c) > 245, 0.3),
        ("lamp face with slots 2 and 13 only: off", lamp, (2, 13), lambda c: 50 < min(c) and max(c) < 100, 0.3),
        ("lamp face, none, daylight: off-white", lamp, (), lambda c: min(c) > 215 and c[2] < c[0]),
        ("cell 18 with slot 4: white fallback", lamp - 1, (4,), lambda c: min(c) > 245, 0.3),
        ("cell 5 with all slots: clamped to centre module", -LB_U - 0.5 - 5, (2, 13, 4, 8), lambda c: 25 < min(c) and max(c) < 50),
    ]
    for label, u1, slots, ok, *amb in cases:
        c = draw(u1, slots, *amb)
        good = ok(c)
        print("OK  " if good else "FAIL", "lightbar pixel:", label, c)
        if not good:
            bad.append(label)
    GL.glDeleteTextures(list(texs.values()))
    GL.glUseProgram(0)
    return bad


glfw.init()
glfw.window_hint(glfw.VISIBLE, glfw.FALSE)
win = glfw.create_window(64, 64, "glsl", None, None)
glfw.make_context_current(win)
print("GL", GL.glGetString(GL.GL_VERSION).decode(), "|", GL.glGetString(GL.GL_RENDERER).decode())
bad = 0
for name, vs in (("vehicle_multiuv_noreflect", "_static"), ("MinidoracatTesla_vehicle", "_static"), ("MinidoracatTesla_vehicle", ""),
                 ("MinidoracatTesla_viewpoint", "_static"), ("MinidoracatTesla_jet", "_static")):
    for gl21 in (False, True):
        try:
            print("OK  ", name + vs, "GL2.1" if gl21 else "GL3.3", program(name, gl21, vs))
        except Exception as e:  # noqa: BLE001
            bad += 1
            print("FAIL", name, "GL2.1" if gl21 else "GL3.3", str(e)[:2000])
if not bad:
    bad += len(lightbar_pixels())
# unit 8 with nothing bound: textureSize must read <= 1 (the vertex shader's reflectionsOn = 0), with a 4 x 4 texture: 1
VS = "#version 330\nlayout(location=0) in vec2 p; uniform sampler2D T; varying float on;\nvoid main(){ on = textureSize(T,0).x > 1 ? 1.0 : 0.0; gl_Position = vec4(p,0,1); }"
FS = "#version 120\nvarying float on; void main(){ gl_FragColor = vec4(on, 0.0, 0.0, 1.0); }"
p = GL.glCreateProgram()
GL.glAttachShader(p, compile_(GL.GL_VERTEX_SHADER, VS))
GL.glAttachShader(p, compile_(GL.GL_FRAGMENT_SHADER, FS))
GL.glLinkProgram(p)
GL.glUseProgram(p)
GL.glUniform1i(GL.glGetUniformLocation(p, "T"), 8)
import numpy as np
vb = GL.glGenBuffers(1)
GL.glBindBuffer(GL.GL_ARRAY_BUFFER, vb)
GL.glBufferData(GL.GL_ARRAY_BUFFER, np.array([-1, -1, 3, -1, -1, 3], np.float32), GL.GL_STATIC_DRAW)
GL.glEnableVertexAttribArray(0)
GL.glVertexAttribPointer(0, 2, GL.GL_FLOAT, False, 0, None)
for bind in (False, True):
    GL.glActiveTexture(GL.GL_TEXTURE8)
    if bind:
        t = GL.glGenTextures(1)
        GL.glBindTexture(GL.GL_TEXTURE_2D, t)
        GL.glTexImage2D(GL.GL_TEXTURE_2D, 0, GL.GL_RGBA, 4, 4, 0, GL.GL_RGBA, GL.GL_UNSIGNED_BYTE, None)
        GL.glTexParameteri(GL.GL_TEXTURE_2D, GL.GL_TEXTURE_MIN_FILTER, GL.GL_LINEAR)
    GL.glClear(GL.GL_COLOR_BUFFER_BIT)
    GL.glDrawArrays(GL.GL_TRIANGLES, 0, 3)
    px = GL.glReadPixels(32, 32, 1, 1, GL.GL_RGBA, GL.GL_UNSIGNED_BYTE)
    print("unit 8", "bound" if bind else "empty", "reflectionsOn =", px[0] / 255 if isinstance(px, bytes) else px)
glfw.terminate()
sys.exit(1 if bad else 0)
