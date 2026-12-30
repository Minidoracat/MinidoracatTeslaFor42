# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow>=10"]
# ///
"""Build the Tesla HUD atlas (1x and 2x PNG) and its Lua index.

    uv run scripts/hud/build_atlas.py   (a Pillow with libraqm: see below)

Outputs (overwritten):
  media/textures/MinidoracatTesla/HUD/atlas1x.png, atlas2x.png
  media/textures/MinidoracatTesla/HUD/radial_*.png (white, _on underlined, _off disabled)
  media/textures/MinidoracatTesla/HUD/app_arrow1x.png, app_arrow2x.png (phone app location page arrow, drawn rotated)
  media/textures/MinidoracatTesla/HUD/app_ring.png (phone app summon range: radar and pick map, tinted when drawn)
  media/textures/MinidoracatTesla/HUD/map_car.png, map_round.png (MiniMap car marker and its disc)
  media/lua/client/MinidoracatTesla/HUDAtlas.lua

Digits are rendered from Inter (SIL OFL 1.1, scripts/hud/fonts/OFL.txt). Font files never
go into MOD/. Icons are drawn here from 16-unit vector paths (all original artwork).
Also asserts the palette contrast ratios (the design's measured values) so a colour edit
that breaks readability fails the build.

Text is laid out by Pillow's libraqm (fractional advances); without it Pillow falls back to hinted whole-pixel advances
and every glyph's metrics in HUDAtlas.lua change, so the build stops. PyPI's Windows wheels have no libraqm: use
MSYS2's mingw-w64-x86_64-python-pillow (its python.exe with mingw64/bin on PATH).
"""
import math
import os

from PIL import Image, ImageDraw, ImageFont, features

assert features.check("raqm"), "Pillow without libraqm: HUDAtlas.lua glyph metrics would change (see the docstring)"

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
MEDIA = os.path.join(REPO, "MOD", "MinidoracatTeslaFor42", "Contents", "mods", "MinidoracatTeslaFor42", "42", "media")
TEX_DIR = os.path.join(MEDIA, "textures", "MinidoracatTesla", "HUD")
LUA_OUT = os.path.join(MEDIA, "lua", "client", "MinidoracatTesla", "HUDAtlas.lua")
FONTS = os.path.join(HERE, "fonts")
SS = 8  # supersampling for vector art

# ---- palette (official Tesla dark-mode tokens, DESIGN.md / HUD.C / PhoneApp.lua) -----
PAL = {
    "bg": "#171717", "black": "#000000", "surface": "#1F2023", "track": "#2A2B2E",
    "control": "#353535", "disabled": "#505152",
    "text": "#F3F3F3", "text2": "#989999", "text3": "#8A8B8B", "white": "#FFFFFF",
    "accent": "#4371F4", "accentFill": "#3268FE",
    "ok": "#33C758", "warn": "#FDE44A", "danger": "#FF4D4F", "red": "#FF3131",
    # phone app: official Tesla app v4.63.5 (DESIGN.md); PhoneApp.lua keeps the same hex values
    "appBg": "#161718", "appCard": "#1B1C1D", "appElevated": "#222324",
    "appText": "#F3F3F3", "appText2": "#989999", "appWeak": "#505152",
    "appLine": "#2D2D2D", "appBorder": "#3C3C3C",
    "appBlue": "#3268FE", "appRing": "#668AEC", "appPin": "#FF3131",
}


def _lum(hexc):
    c = [int(hexc[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    c = [v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4 for v in c]
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def contrast(a, b):
    la, lb = sorted((_lum(a), _lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def check_contrast():
    # (fg, bg, minimum): text 4.5:1, icons/graphics 3:1 (WCAG 1.4.3 / 1.4.11)
    rules = [
        ("text", "bg", 4.5), ("text2", "bg", 4.5), ("text3", "bg", 4.5),
        ("text", "surface", 4.5), ("text2", "surface", 4.5), ("text3", "surface", 4.5),
        ("warn", "surface", 4.5), ("ok", "surface", 4.5), ("danger", "surface", 4.5),
        ("accent", "bg", 3.0), ("accent", "surface", 3.0), ("ok", "bg", 3.0),
        ("#FFFFFF", "accentFill", 4.5), ("text2", "track", 3.0), ("text", "track", 4.5),  # hover help
        ("text2", "black", 3.0), ("accent", "black", 3.0), ("white", "black", 4.5),  # HUD dock bar
        ("text", "control", 4.5), ("white", "control", 4.5),  # active segmented control
        ("appText", "appBg", 4.5), ("appText2", "appBg", 4.5), ("text3", "appBg", 4.5),
        ("#FFFFFF", "appBlue", 4.5), ("appBg", "white", 4.5),  # primary blue & summon white stop button
        ("appText", "appCard", 4.5), ("appText2", "appCard", 4.5),  # settings card
        ("appText", "appElevated", 4.5), ("appText2", "appElevated", 4.5),  # floating map pills
        ("appPin", "appElevated", 3.0), ("appRing", "appElevated", 3.0), ("appPin", "appBg", 3.0),
        ("warn", "appBg", 4.5), ("ok", "appBg", 3.0), ("accent", "appBg", 3.0),
    ]
    out = []
    for fg, bg, need in rules:
        a = PAL.get(fg, fg)
        b = PAL.get(bg, bg)
        r = contrast(a, b)
        out.append((fg, bg, round(r, 2)))
        assert r >= need, f"contrast {fg} on {bg} = {r:.2f} < {need}"
    return out


# ---- vector helpers (16-unit viewBox like the design mock) ----------------------------
def quad(p0, p1, p2, n=12):
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]) for t in (i / n for i in range(1, n + 1))]


def path(cmds):
    """Tiny SVG-ish path: list of ("M",x,y) ("L",x,y) ("H",x) ("V",y) ("Q",cx,cy,x,y) ("Z",). Returns list of polylines."""
    polys, cur, start = [], [], None
    for c in cmds:
        k = c[0]
        if k == "M":
            if len(cur) > 1:
                polys.append((cur, False))
            cur = [(c[1], c[2])]
            start = cur[0]
        elif k == "L":
            cur.append((c[1], c[2]))
        elif k == "H":
            cur.append((c[1], cur[-1][1]))
        elif k == "V":
            cur.append((cur[-1][0], c[1]))
        elif k == "Q":
            cur.extend(quad(cur[-1], (c[1], c[2]), (c[3], c[4])))
        elif k == "Z":
            cur.append(start)
            polys.append((cur, True))
            cur = []
    if len(cur) > 1:
        polys.append((cur, False))
    return polys


class Canvas:
    """Draws in a `vw` x `vh` unit space onto a `pw` x `ph` pixel sprite (supersampled)."""

    def __init__(self, pw, ph, vw=16, vh=None):
        vh = vh or vw * ph / pw
        self.pw, self.ph = pw, ph
        self.sx, self.sy = pw * SS / vw, ph * SS / vh
        self.img = Image.new("RGBA", (pw * SS, ph * SS), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def P(self, pts):
        return [(x * self.sx, y * self.sy) for x, y in pts]

    def stroke(self, cmds, w=1.5, color="#FFFFFF"):
        ww = max(1, round(w * self.sx))
        for pts, _closed in path(cmds):
            pp = self.P(pts)
            self.d.line(pp, fill=color, width=ww, joint="curve")
            r = ww / 2
            for x, y in (pp[0], pp[-1]):
                self.d.ellipse((x - r, y - r, x + r, y + r), fill=color)

    def fill(self, cmds, color="#FFFFFF"):
        for pts, _closed in path(cmds):
            self.d.polygon(self.P(pts), fill=color)

    def rrect(self, x, y, w, h, r, fill=None, outline=None, ow=1.5):
        box = (x * self.sx, y * self.sy, (x + w) * self.sx, (y + h) * self.sy)
        self.d.rounded_rectangle(box, radius=r * self.sx, fill=fill, outline=outline,
                                 width=max(1, round(ow * self.sx)) if outline else 0)

    def circle(self, cx, cy, r, fill=None, outline=None, ow=1.5):
        box = ((cx - r) * self.sx, (cy - r) * self.sy, (cx + r) * self.sx, (cy + r) * self.sy)
        self.d.ellipse(box, fill=fill, outline=outline, width=max(1, round(ow * self.sx)) if outline else 0)

    def out(self):
        im = self.img.convert("RGBa").resize((self.pw, self.ph), Image.LANCZOS)
        return im.convert("RGBA")


def _arc_pts(cx, cy, r, a0, a1, step=6):
    n = max(2, int(abs(a1 - a0) / step))
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy - r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def _poly(pts):
    return [("M", *pts[0])] + [("L", *p) for p in pts[1:]]


# icon painters: (canvas) -> None, drawn white in a 16-unit box
def ic_lock(c):
    c.rrect(3.2, 7.2, 9.6, 6.8, 1.6, outline="#FFFFFF", ow=1.3)
    c.stroke(_poly([(5.2, 7.2), (5.2, 5.2)] + _arc_pts(8.0, 5.2, 2.8, 180, 0) + [(10.8, 7.2)]), w=1.3)
    c.circle(8.0, 10.6, 0.85, fill="#FFFFFF")


def ic_unlock(c):
    c.rrect(3.2, 7.4, 9.6, 6.6, 1.6, outline="#FFFFFF", ow=1.3)
    c.stroke(_poly([(5.2, 7.4), (5.2, 4.6)] + _arc_pts(8.0, 4.6, 2.8, 180, 35)), w=1.3)
    c.circle(8.0, 10.7, 0.85, fill="#FFFFFF")


def ic_tesla(c):
    c.fill([("M", 0.6, 2.3), ("Q", 8, -0.4, 15.4, 2.3), ("L", 15, 3.3), ("Q", 8, 0.8, 1, 3.3), ("Z",)])
    c.fill([("M", 1.3, 3.9), ("Q", 4, 2.9, 6.6, 2.8), ("L", 8, 4.4), ("L", 9.4, 2.8),
            ("Q", 12, 2.9, 14.7, 3.9), ("Q", 14.3, 5.1, 12.7, 5.6), ("Q", 12.6, 4.5, 9.6, 4.6),
            ("L", 8, 15.4), ("L", 6.4, 4.6), ("Q", 3.4, 4.5, 3.3, 5.6), ("Q", 1.7, 5.1, 1.3, 3.9), ("Z",)])


def ic_tent(c):
    c.stroke([("M", 1.5, 13.5), ("L", 8, 3), ("L", 14.5, 13.5), ("Z",)])
    c.stroke([("M", 5.5, 13.5), ("L", 8, 9.5), ("L", 10.5, 13.5)])


def ic_headlight(c):  # parabolic lamp housing on left + three fine beams right
    cmds = [("M", 7.0, 3.6)] + [("L", x, y) for x, y in _arc_pts(7.0, 8.0, 4.4, 90, 270)[1:]] + [
        ("Q", 7.8, 8.0, 7.0, 3.6), ("Z",)]
    c.stroke(cmds, w=1.3)
    c.stroke([("M", 10.0, 5.0), ("L", 14.2, 4.3)], w=1.3)
    c.stroke([("M", 10.2, 8.0), ("H", 14.4)], w=1.3)
    c.stroke([("M", 10.0, 11.0), ("L", 14.2, 11.7)], w=1.3)


def ic_heater(c):  # climate control: official thin-line four-blade fan
    cx, cy = 8.0, 8.0
    c.circle(cx, cy, 1.4, outline="#FFFFFF", ow=1.2)
    for k in range(4):
        ang = math.radians(k * 90)
        ca, sa = math.cos(ang), math.sin(ang)

        def rot(x, y):
            return (cx + x * ca - y * sa, cy + x * sa + y * ca)

        cmds = [
            ("M", *rot(0.3, -1.45)),
            ("Q", *rot(-0.7, -4.6), *rot(0.6, -6.2)),
            ("Q", *rot(2.4, -7.0), *rot(4.1, -5.5)),
            ("Q", *rot(5.2, -3.5), *rot(3.1, -1.6)),
            ("L", *rot(1.35, -0.7)),
        ]
        c.stroke(cmds, w=1.25)


def ic_radio(c):
    c.rrect(2.0, 5.4, 12.0, 8.2, 1.6, outline="#FFFFFF", ow=1.3)
    c.stroke([("M", 4.2, 5.4), ("L", 11.4, 2.2)], w=1.3)
    c.stroke([("M", 4.4, 8.2), ("H", 8.4)], w=1.25)
    c.stroke([("M", 4.4, 10.8), ("H", 7.8)], w=1.25)
    c.circle(11.0, 9.6, 1.15, fill="#FFFFFF")


def ic_warn(c):
    c.stroke([("M", 7.3, 2.7), ("Q", 8.0, 1.6, 8.7, 2.7), ("L", 14.1, 12.3),
              ("Q", 14.7, 13.4, 13.4, 13.4), ("H", 2.6), ("Q", 1.3, 13.4, 1.9, 12.3), ("Z",)], w=1.3)
    c.stroke([("M", 8.0, 6.0), ("V", 9.3)], w=1.35)
    c.circle(8.0, 11.4, 0.85, fill="#FFFFFF")


def ic_bolt(c):
    c.fill([("M", 9.5, 1), ("L", 3, 9), ("H", 7.2), ("L", 6.2, 15), ("L", 13, 6.6), ("H", 8.6), ("Z",)])


def ic_check(c):
    c.stroke([("M", 2.8, 8.4), ("L", 6.4, 12.0), ("L", 13.2, 4.4)], w=1.45)


def ic_ring(c):
    c.circle(8, 8, 6.3, outline="#FFFFFF", ow=2.0)


def ic_dot(c):
    c.circle(8, 8, 3.0, fill="#FFFFFF")


def ic_plug(c):
    c.stroke([("M", 6, 2), ("V", 5)])
    c.stroke([("M", 10, 2), ("V", 5)])
    c.stroke([("M", 4, 5), ("H", 12), ("V", 8), ("Q", 12, 11, 8, 11), ("Q", 4, 11, 4, 8), ("Z",)])
    c.stroke([("M", 8, 11), ("V", 14)])


def ic_pause(c):  # charge card "Stop Charging": two clean vertical bars
    c.stroke([("M", 5.2, 3.2), ("V", 12.8)], w=1.9)
    c.stroke([("M", 10.8, 3.2), ("V", 12.8)], w=1.9)


def ic_unplug(c):  # charge card "Unplug": fine-line plug crossed by a diagonal slash with knockout gap
    c.stroke([("M", 6.0, 2.2), ("V", 5.2)], w=1.3)
    c.stroke([("M", 10.0, 2.2), ("V", 5.2)], w=1.3)
    c.stroke([("M", 4.0, 5.2), ("H", 12.0), ("V", 8.0), ("Q", 12.0, 11.2, 8.0, 11.2), ("Q", 4.0, 11.2, 4.0, 8.0), ("Z",)], w=1.3)
    c.stroke([("M", 8.0, 11.2), ("V", 14.0)], w=1.3)
    c.stroke([("M", 2.0, 2.0), ("L", 14.0, 14.0)], w=2.7, color=(0, 0, 0, 0))
    c.stroke([("M", 2.2, 2.2), ("L", 13.8, 13.8)], w=1.35)


def ic_power(c):  # IEC 60417-5009 standby symbol: a ring open at the top and a bar through the gap
    c.stroke(_poly(_arc_pts(8.0, 8.6, 5.4, 128, 412, step=8)), w=1.3)
    c.stroke([("M", 8.0, 1.9), ("V", 7.8)], w=1.3)


def ic_cell(c):  # 24x12 battery outline (viewBox 24x12)
    c.rrect(0.9, 0.9, 20.2, 10.2, 2.5, outline="#FFFFFF", ow=1.4)
    c.rrect(21.8, 3.8, 1.8, 4.4, 0.8, fill="#FFFFFF")


def ic_round(c):
    c.circle(8, 8, 8, fill="#FFFFFF")


def ic_keybg(c):  # 40x40 rounded square, r=10
    c.rrect(0, 0, 16, 16, 4, fill="#FFFFFF")


# phone app: official Tesla fine-line icons (1.3-unit strokes)
def ic_horn(c):  # classic automotive bugle horn (distinct from i_chirp speaker)
    c.stroke([("M", 2.3, 3.0), ("V", 10.6)], w=1.3)
    c.stroke([("M", 2.3, 3.5), ("Q", 5.2, 6.1, 8.4, 6.2), ("H", 13.8)], w=1.3)
    c.stroke([("M", 2.3, 10.1), ("Q", 5.2, 7.6, 8.4, 7.5), ("H", 13.8)], w=1.3)
    c.stroke([("M", 13.8, 5.2), ("V", 8.5)], w=1.3)
    loop = [(7.4, 7.5), (7.4, 9.4)] + _arc_pts(9.4, 9.4, 2.0, 180, 360, step=10) + [(11.4, 7.5)]
    c.stroke(_poly(loop), w=1.3)


def ic_chirp(c):  # lock confirmation sound: speaker cone with two sound wave arcs (distinct from i_horn)
    c.stroke([("M", 1.8, 6.2), ("H", 4.4), ("L", 7.8, 3.4), ("V", 12.6), ("L", 4.4, 9.8), ("H", 1.8), ("Z",)], w=1.3)
    c.stroke(_poly(_arc_pts(8.2, 8.0, 2.8, -42, 42, step=8)), w=1.3)
    c.stroke(_poly(_arc_pts(8.2, 8.0, 5.3, -46, 46, step=8)), w=1.3)


def ic_frunk(c):  # front trunk: side-view car nose facing left with open hood and front wheel
    c.stroke([("M", 3.4, 11.4), ("H", 2.2), ("Q", 1.6, 11.4, 1.6, 10.2), ("V", 8.8),
              ("Q", 1.8, 7.6, 4.4, 7.2), ("H", 9.6), ("L", 14.0, 4.4)], w=1.3)
    c.stroke([("M", 9.0, 11.4), ("H", 14.2)], w=1.3)
    c.stroke([("M", 9.6, 7.2), ("Q", 6.2, 3.5, 2.6, 3.0)], w=1.3)
    c.circle(6.2, 11.2, 2.3, outline="#FFFFFF", ow=1.3)


def ic_trunk(c):  # liftgate: side-view car tail facing right with high roofline, open liftgate and rear wheel
    c.stroke([("M", 1.8, 5.2), ("H", 6.0)], w=1.3)
    c.stroke([("M", 6.0, 5.2), ("Q", 9.6, 2.8, 13.6, 2.2)], w=1.3)
    c.stroke([("M", 1.8, 11.4), ("H", 7.0)], w=1.3)
    c.stroke([("M", 12.6, 11.4), ("H", 13.8), ("Q", 14.4, 11.4, 14.4, 10.2), ("V", 8.0),
              ("Q", 14.2, 7.2, 12.2, 7.2), ("H", 9.4)], w=1.3)
    c.circle(9.8, 11.2, 2.3, outline="#FFFFFF", ow=1.3)


def ic_tonneau(c):  # Cybertruck side view: the bed's open top, the cover rolled up at its front wall
    c.stroke([("M", 1.5, 12), ("V", 8), ("H", 8), ("L", 10, 4), ("L", 14.5, 8), ("V", 12), ("Z",)], w=1.3)
    c.circle(8.2, 6.2, 1.3, fill="#FFFFFF")
    c.stroke([("M", 2.5, 6), ("H", 6)], w=1.3)


def ic_falcon(c):  # Model X falcon wing doors, seen from behind: the body, both wings raised from the roof
    c.stroke([("M", 3, 14), ("V", 11), ("L", 5, 8.5), ("H", 11), ("L", 13, 11), ("V", 14), ("Z",)], w=1.3)
    c.stroke([("M", 7, 8.5), ("L", 4, 3), ("L", 1.5, 5.5)], w=1.3)
    c.stroke([("M", 9, 8.5), ("L", 12, 3), ("L", 14.5, 5.5)], w=1.3)


def ic_softtop(c):  # Roadster side view, top down: the low body on its wheels, the windscreen, the top folded behind
    c.stroke([("M", 1.5, 11), ("V", 8.5), ("H", 9), ("L", 14.5, 9.8), ("V", 11), ("Z",)], w=1.3)
    c.stroke([("M", 9, 8.5), ("L", 7.6, 4.8)], w=1.3)
    c.rrect(2.3, 6.2, 3.6, 2.0, 1.0, fill="#FFFFFF")
    for x in (4.4, 11.6):
        c.circle(x, 11.9, 1.7, fill="#FFFFFF")


def ic_butterfly(c):  # Cybercab side view: the low body on its wheels, the door swung up and forward off the sill
    c.stroke([("M", 1.5, 11), ("V", 8.5), ("L", 4.5, 7.5), ("H", 14.5), ("V", 11), ("Z",)], w=1.3)
    c.stroke([("M", 5.5, 7.5), ("L", 3.5, 2.5), ("L", 6.5, 1), ("L", 11, 7.5)], w=1.3)
    for x in (4.4, 11.6):
        c.circle(x, 11.9, 1.7, fill="#FFFFFF")


def ic_wing(c):  # Roadster Rocket side view: the low body on its wheels, the wing raised on its struts over the tail
    c.stroke([("M", 1.5, 11), ("V", 8.5), ("L", 6, 7), ("H", 14.5), ("V", 11), ("Z",)], w=1.3)
    c.stroke([("M", 3.5, 8), ("L", 3.5, 4.5)], w=1.3)
    c.rrect(0.8, 2.6, 6.4, 2.0, 0.8, fill="#FFFFFF")
    for x in (4.4, 11.6):
        c.circle(x, 11.9, 1.7, fill="#FFFFFF")


def ic_lightbar(c):  # roof light bar: the bar and its beams ahead
    c.rrect(2, 2.5, 12, 3, 1.2, outline="#FFFFFF", ow=1.3)
    for x0, x1 in ((4, 2.5), (8, 8), (12, 13.5)):
        c.stroke([("M", x0, 7.5), ("L", x1, 13.5)], w=1.3)


def ic_lockfill(c):  # locked: solid rounded body + clean semi-circular shackle
    c.rrect(3.2, 7.2, 9.6, 6.8, 1.8, fill="#FFFFFF")
    c.stroke(_poly([(5.2, 7.2), (5.2, 5.1)] + _arc_pts(8.0, 5.1, 2.8, 180, 0) + [(10.8, 7.2)]), w=1.35)


def ic_carfront(c):  # kept unchanged for external map_car.png (MiniMapBridge.lua)
    c.stroke([("M", 2, 11), ("L", 3.5, 7), ("H", 12.5), ("L", 14, 11), ("V", 13), ("H", 2), ("Z",)], w=1.3)
    c.circle(5, 11, 0.8, fill="#FFFFFF")
    c.circle(11, 11, 0.8, fill="#FFFFFF")


def ic_carfront_ui(c):  # "Controls" row: fine-line front car with roofline, mirrors, headlights and tyres
    c.stroke([("M", 3.4, 7.2), ("L", 4.8, 4.0), ("Q", 5.3, 3.2, 6.4, 3.2), ("H", 9.6),
              ("Q", 10.7, 3.2, 11.2, 4.0), ("L", 12.6, 7.2)], w=1.3)
    c.stroke([("M", 2.1, 6.7), ("H", 3.4)], w=1.3)
    c.stroke([("M", 12.6, 6.7), ("H", 13.9)], w=1.3)
    c.rrect(2.0, 7.2, 12.0, 4.6, 1.5, outline="#FFFFFF", ow=1.3)
    c.circle(4.6, 9.5, 0.85, fill="#FFFFFF")
    c.circle(11.4, 9.5, 0.85, fill="#FFFFFF")
    c.rrect(2.8, 11.6, 1.7, 2.0, 0.5, fill="#FFFFFF")
    c.rrect(11.5, 11.6, 1.7, 2.0, 0.5, fill="#FFFFFF")


def ic_nav(c):  # "Location" row
    c.fill([("M", 8, 1.5), ("L", 13, 14), ("L", 8, 11), ("L", 3, 14), ("Z",)])


def ic_shield(c):  # "Security" row
    c.stroke([("M", 8, 1.5), ("L", 13.5, 3.5), ("V", 8), ("Q", 13.5, 12.5, 8, 14.5), ("Q", 2.5, 12.5, 2.5, 8),
              ("V", 3.5), ("Z",)], w=1.3)


def ic_chev(c):  # list row ">"
    c.stroke([("M", 5.8, 3.0), ("L", 10.8, 8.0), ("L", 5.8, 13.0)], w=1.4)


def ic_chevdown(c):  # app home: the car name's "v" (opens the car list)
    c.stroke([("M", 3.4, 5.8), ("L", 8.0, 10.4), ("L", 12.6, 5.8)], w=1.4)


def ic_back(c):  # sub page "<"
    c.stroke([("M", 10.3, 3.0), ("L", 5.3, 8.0), ("L", 10.3, 13.0)], w=1.4)


def ic_close(c):
    c.stroke([("M", 3.5, 3.5), ("L", 12.5, 12.5)], w=1.4)
    c.stroke([("M", 12.5, 3.5), ("L", 3.5, 12.5)], w=1.4)


def ic_wheel(c):  # "Summon" row: official fine-line steering wheel
    c.circle(8.0, 8.0, 6.1, outline="#FFFFFF", ow=1.35)
    c.circle(8.0, 8.3, 1.4, fill="#FFFFFF")
    c.stroke([("M", 2.3, 7.2), ("Q", 5.2, 6.8, 8.0, 8.0), ("Q", 10.8, 6.8, 13.7, 7.2)], w=1.35)
    c.stroke([("M", 8.0, 8.8), ("V", 13.8)], w=1.35)


def ic_pin(c):  # summon target: tangent-smooth teardrop map pin with hole, tip at (8, 15)
    cx, cy, r, ty = 8.0, 6.1, 4.5, 15.0
    a = math.acos(r / (ty - cy))
    tx, py = r * math.sin(a), cy + r * math.cos(a)
    c.circle(cx, cy, r, fill="#FFFFFF")
    c.fill([("M", cx - tx, py), ("L", cx, ty), ("L", cx + tx, py), ("Z",)])
    c.circle(cx, cy, 1.85, fill=(0, 0, 0, 0))


def ic_house(c):  # Cybertruck Powershare (app cell, radial): a house with a bolt in it
    c.stroke([("M", 1.8, 8.2), ("L", 8, 2.4), ("L", 14.2, 8.2)], w=1.3)
    c.stroke([("M", 3.6, 6.8), ("V", 14), ("H", 12.4), ("V", 6.8)], w=1.3)
    c.fill([("M", 8.9, 6.6), ("L", 5.9, 10.8), ("H", 7.8), ("L", 7.1, 13.4), ("L", 10.1, 9.2), ("H", 8.2), ("Z",)])


def ic_outlet(c):  # Cybertruck bed outlet (radial): a socket face, two slots and the ground hole
    c.rrect(2.2, 2.2, 11.6, 11.6, 2.6, outline="#FFFFFF", ow=1.3)
    c.stroke([("M", 6, 5.4), ("V", 8.6)], w=1.3)
    c.stroke([("M", 10, 5.4), ("V", 8.6)], w=1.3)
    c.circle(8, 11.2, 1.0, fill="#FFFFFF")


def ic_biohazard(c):  # Bioweapon Defense Mode (radial): three rings around a centre ring, the biohazard trefoil
    cx, cy = 8, 8.6
    for a in (90, 210, 330):
        c.circle(cx + 3.1 * math.cos(math.radians(a)), cy - 3.1 * math.sin(math.radians(a)), 3.3, outline="#FFFFFF", ow=1.3)
    c.circle(cx, cy, 1.3, fill="#FFFFFF")


def ic_chill(c):  # Chill (radial): a speedometer arc with the needle resting low
    r, cx, cy = 6.2, 8, 9.5
    pts = [(cx + r * math.cos(math.radians(a)), cy - r * math.sin(math.radians(a))) for a in range(210, -31, -10)]
    c.stroke([("M", *pts[0])] + [("L", *p) for p in pts[1:]], w=1.3)
    a = math.radians(160)
    c.stroke([("M", cx, cy), ("L", cx + 4.3 * math.cos(a), cy - 4.3 * math.sin(a))], w=1.5)
    c.circle(cx, cy, 1.2, fill="#FFFFFF")


def ic_fridge(c):  # car fridge (radial): an upright fridge, freezer door over the main door, a handle on each
    c.rrect(3.4, 1.8, 9.2, 12.4, 1.6, outline="#FFFFFF", ow=1.3)
    c.stroke([("M", 4.1, 7.0), ("H", 11.9)], w=1.3)  # rrect strokes inward; caps stay inside the outline
    c.stroke([("M", 5.9, 4.3), ("V", 5.2)], w=1.3)
    c.stroke([("M", 5.9, 9.2), ("V", 11.4)], w=1.3)


def _arc(c, cx, cy, r, a0, a1, w=1.3):  # stroke an arc a0 -> a1 (degrees, counter-clockwise on screen) with a head at a1
    n = max(2, int(abs(a1 - a0) / 8))
    pts = [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy - r * math.sin(math.radians(a0 + (a1 - a0) * i / n)))
           for i in range(n + 1)]
    c.stroke([("M", *pts[0])] + [("L", *p) for p in pts[1:]], w=w)
    a, s = math.radians(a1), 1 if a1 > a0 else -1  # head along the tangent
    tx, ty = -math.sin(a) * s, -math.cos(a) * s
    nx, ny = math.cos(a), -math.sin(a)
    x, y = pts[-1]
    c.fill([("M", x + 2.2 * tx, y + 2.2 * ty), ("L", x + 1.5 * nx, y + 1.5 * ny), ("L", x - 1.5 * nx, y - 1.5 * ny), ("Z",)])


def _car_side(c, dy=0, dx=0):  # a low two-seater seen from the side, nose right
    c.stroke([("M", 2.4 + dx, 11 + dy), ("V", 9.2 + dy), ("L", 6 + dx, 8.2 + dy), ("L", 8 + dx, 6.6 + dy), ("H", 10.4 + dx),
              ("L", 13.6 + dx, 8.6 + dy), ("V", 11 + dy), ("Z",)], w=1.2)
    c.circle(5 + dx, 11.4 + dy, 1.3, fill="#FFFFFF")
    c.circle(11.2 + dx, 11.4 + dy, 1.3, fill="#FFFFFF")


def ic_thruster(c):  # thrusters (radial entry): a rocket nozzle with its flame
    c.stroke([("M", 6.4, 1.8), ("H", 9.6), ("L", 11.8, 7.6), ("H", 4.2), ("Z",)], w=1.3)
    c.fill([("M", 5.2, 9), ("H", 10.8), ("Q", 10.6, 12.2, 8, 15.4), ("Q", 5.4, 12.2, 5.2, 9), ("Z",)])


def ic_kickflip(c):  # kickflip: the car seen from behind, an arrow rolling round it
    c.rrect(4.4, 8, 7.2, 3.2, 1, outline="#FFFFFF", ow=1.2)
    c.stroke([("M", 5.6, 8.2), ("L", 6.6, 6), ("H", 9.4), ("L", 10.4, 8.2)], w=1.2)
    _arc(c, 8, 8.4, 6.6, 200, -20)


def ic_backflip(c):  # backflip: the car side on, an arrow going back over it
    _car_side(c, 1.4)
    _arc(c, 8, 9, 6.4, 20, 160)


def ic_boost(c):  # boost: the car side on and speed lines behind it
    _car_side(c, 0, 1.4)
    c.stroke([("M", 0.6, 8.6), ("H", 2.6)], w=1.2)
    c.stroke([("M", 0.2, 10.6), ("H", 2.6)], w=1.2)
    c.stroke([("M", 1.4, 6.6), ("H", 5.4)], w=1.2)


def ic_fly(c):  # fly: the car side on, lifted on two flames
    _car_side(c, -3.4)
    for x in (5, 11.2):
        c.fill([("M", x, 10.4), ("Q", x + 1.8, 12.4, x, 15), ("Q", x - 1.8, 12.4, x, 10.4), ("Z",)])


def ic_land(c):  # land: an arrow down onto the ground
    c.stroke([("M", 8, 1.8), ("V", 9)], w=1.4)
    c.fill([("M", 8, 11.6), ("L", 4.6, 7.6), ("H", 11.4), ("Z",)])
    c.stroke([("M", 2.2, 14), ("H", 13.8)], w=1.4)


def app_ring():  # the summon range on the app's radar and its pick map: 10% disc, full ring; white, tinted when drawn
    n = 256
    big = Image.new("RGBA", (n * SS // 2, n * SS // 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    s = SS // 2
    w = 3 * s
    d.ellipse((w / 2, w / 2, n * s - w / 2, n * s - w / 2), fill=(255, 255, 255, 26))
    d.ellipse((w / 2, w / 2, n * s - w / 2, n * s - w / 2), outline=(255, 255, 255, 255), width=w)
    return big.resize((n, n), Image.LANCZOS)


def map_icons():  # MiniMap marker provider (MiniMapBridge.lua): whole textures, white, tinted when drawn
    out = {}
    for key, fn in (("map_car", ic_carfront), ("map_round", ic_round)):
        c = Canvas(32, 32, 16)
        fn(c)
        out[key] = c.out()
    return out


def app_arrow(k):  # 48 px at 1x, pointing up (the mock's "M8 1.5L13 14L8 11L3 14Z"), white: tinted when drawn
    c = Canvas(48 * k, 48 * k, 16)
    ic_nav(c)
    return c.out()



# ---- car (top view, nose to the right; left side of the car = top edge) ------------
# One sprite per car, car_<Specs model> (HUD.lua and the app's maps pick it by the car's model); the door overlays and
# the clickable zones (HUD.lua ZONES) line up with both. Units: viewBox 170x96 drawn at 150x85 px.
CAR_VB = (170, 96)
CAR_PX = (150, 85)


def car_wheels(c):
    for x, y in ((40, 16), (110, 16), (40, 72), (110, 72)):
        c.rrect(x, y, 19, 8, 2, fill="#0B0D0F", outline="#8E98A3", ow=1.1)


def b_pillar(c, y0, y1):  # B-pillar seam lines (door split) — subtle
    c.stroke([("M", 78, y0 + 0.6), ("V", y0 + 3)], w=1.0, color="#4A525B")
    c.stroke([("M", 78, y1 - 3), ("V", y1 - 0.6)], w=1.0, color="#4A525B")


def car_modely(c):  # Model Y: the glass roof runs into the liftgate glass (x 34-51)
    car_wheels(c)
    body = [("M", 34, 22), ("H", 122), ("Q", 142, 22, 146, 36), ("V", 60), ("Q", 142, 74, 122, 74),
            ("H", 34), ("Q", 22, 74, 22, 62), ("V", 34), ("Q", 22, 22, 34, 22), ("Z",)]
    c.fill(body, "#2A3037")
    c.stroke(body, w=1.3, color="#AEB6BF")
    c.fill([("M", 102, 29), ("Q", 117, 29, 120, 38), ("V", 58), ("Q", 117, 67, 102, 67), ("Z",)], "#15191E")
    c.fill([("M", 39, 31), ("H", 51), ("V", 65), ("H", 39), ("Q", 34, 65, 34, 60), ("V", 36), ("Q", 34, 31, 39, 31), ("Z",)], "#15191E")
    b_pillar(c, 22, 74)


def car_modelyl(c):
    """Model Y L (owner's manual: 4,969 x 1,920 mm, wheelbase 3,040, overhangs front 889 / rear 1,040; 255/45R19 front,
    275/45R19 rear) at the Model Y's 0.0259 viewBox units per mm, nose on the Model Y's (x 146): as wide as the Model
    Y, the same from the nose to the B-pillar (windscreen, front doors, x 78 seam). Behind it 179 mm longer: the
    rear 17.3, the axles on the official wheelbase (x 123 and 44.2), the rear doors' lower half 150 mm further back
    (DOOR_GEOM rear from x 52.1) and a longer roof to the liftgate glass (x 29.4-46.4, the Model Y's moved back with
    the tail). HUD.lua ZONES.ModelYL follows these edges."""
    for x0, w in ((113.8, 18.4), (34.8, 18.9)):  # front 712 mm, rear 730 mm tyres on the axles
        for y in (16, 72):
            c.rrect(x0, y, w, 8, 2, fill="#0B0D0F", outline="#8E98A3", ow=1.1)
    body = [("M", 29.3, 22), ("H", 122), ("Q", 142, 22, 146, 36), ("V", 60), ("Q", 142, 74, 122, 74),
            ("H", 29.3), ("Q", 17.3, 74, 17.3, 62), ("V", 34), ("Q", 17.3, 22, 29.3, 22), ("Z",)]
    c.fill(body, "#2A3037")
    c.stroke(body, w=1.3, color="#AEB6BF")
    c.fill([("M", 102, 29), ("Q", 117, 29, 120, 38), ("V", 58), ("Q", 117, 67, 102, 67), ("Z",)], "#15191E")
    c.fill([("M", 34.4, 31), ("H", 46.4), ("V", 65), ("H", 34.4), ("Q", 29.4, 65, 29.4, 60), ("V", 36),
            ("Q", 29.4, 31, 34.4, 31), ("Z",)], "#15191E")
    b_pillar(c, 22, 74)


def car_model3(c):
    """Model 3 (4,724 x 1,848 mm against the Model Y's 4,790 x 1,921: 98.6% as long, 96% as wide; same wheelbase
    class, so the same wheels): a sedan, the rear glass (x 43-56, up to where the rear doors' outline starts) behind
    the trunk lid's front seam (x 40), the lid (x 23-40) body colour. HUD.lua ZONES.Model3 follows these edges."""
    car_wheels(c)
    body = [("M", 36, 23), ("H", 121), ("Q", 141, 23, 145, 37), ("V", 59), ("Q", 141, 73, 121, 73),
            ("H", 36), ("Q", 23, 73, 23, 62), ("V", 34), ("Q", 23, 23, 36, 23), ("Z",)]
    c.fill(body, "#2A3037")
    c.stroke(body, w=1.3, color="#AEB6BF")
    c.fill([("M", 101, 30), ("Q", 116, 30, 119, 38), ("V", 58), ("Q", 116, 66, 101, 66), ("Z",)], "#15191E")
    c.fill([("M", 47, 31), ("H", 56), ("V", 65), ("H", 47), ("Q", 43, 65, 43, 60), ("V", 36), ("Q", 43, 31, 47, 31), ("Z",)], "#15191E")
    c.stroke([("M", 40, 29), ("Q", 38.5, 48, 40, 67)], w=1.0, color="#4A525B")  # trunk lid seam
    b_pillar(c, 23, 73)


def car_cybertruck(c):
    """Cyberbeast (owner's manual p.245-246: 5,683 x 2,032 mm, wheelbase 3,635, overhangs front 878 / rear 1,170; bed
    floor 1,825 long, p.249) at 0.0257 viewBox units per mm: as wide as the Model Y here, 2.80 times as long. Rear 8,
    nose 154; the tailgate (x 8-9.5), the bed under the tonneau's slats (x 9.5-56.4) to the bed's front wall, the rear
    glass (x 58-62), the doors split at x 87 and the front doors end at the frunk lid (x 118); the glass roof runs from
    the rear glass to the windscreen's foot. HUD.lua ZONES.Cybertruck follows these edges."""
    for x in (26.6, 120.0):  # 35" tyres (890 mm) on the axles, x 38.1 and 131.5
        for y in (16, 72):
            c.rrect(x, y, 23, 8, 2, fill="#0B0D0F", outline="#8E98A3", ow=1.1)
    body = [("M", 8, 22), ("H", 149), ("L", 154, 30), ("V", 66), ("L", 149, 74), ("H", 8), ("Z",)]
    c.fill(body, "#2A3037")
    c.stroke(body, w=1.3, color="#AEB6BF")
    c.fill([("M", 9.5, 25), ("H", 56.4), ("V", 71), ("H", 9.5), ("Z",)], "#323941")  # tonneau over the bed
    for x in range(14, 56, 5):  # its slats
        c.stroke([("M", x, 26), ("V", 70)], w=0.8, color="#262B31")
    c.stroke([("M", 56.4, 25), ("V", 71)], w=1.0, color="#4A525B")  # bed front wall
    c.fill([("M", 62, 29), ("L", 120, 31), ("V", 65), ("L", 62, 67), ("Z",)], "#15191E")  # glass roof, windscreen
    c.fill([("M", 58, 30), ("H", 61), ("V", 66), ("H", 58), ("Z",)], "#15191E")  # rear glass
    c.stroke([("M", 9.5, 23), ("V", 73)], w=1.0, color="#4A525B")  # tailgate seam
    c.stroke([("M", 118, 25), ("L", 120, 31)], w=1.0, color="#4A525B")  # frunk lid seams
    c.stroke([("M", 118, 71), ("L", 120, 65)], w=1.0, color="#4A525B")
    for y0, y1 in ((22, 25), (71, 74)):  # B-pillar seam
        c.stroke([("M", 87, y0 + 0.6), ("V", y1 - 0.6)], w=1.0, color="#4A525B")


def car_models(c):
    """Model S Plaid (owner's manual 2026: 5,046 x 1,987 mm, wheelbase 2,960, overhangs front 963 / rear 1,123) at the
    Model Y's 0.0259 viewBox units per mm: rear 16.4, nose 147; 19" wheels (712 mm) on the axles, x 45.5 and 122. A
    liftback: the liftgate (x 16.4-48.4) carries the rear glass, from the roof hinge back; the glass roof runs on to
    the windscreen's foot (x 114), the frunk lid from there to the nose. Doors split at x 76.4 (rear doors from 48.1,
    front doors to 105.3). HUD.lua ZONES.ModelS follows these edges."""
    for x in (36.3, 112.8):
        for y in (16, 72):
            c.rrect(x, y, 18.4, 8, 2, fill="#0B0D0F", outline="#8E98A3", ow=1.1)
    body = [("M", 30, 23), ("H", 125), ("Q", 145, 23, 147, 38), ("V", 58), ("Q", 145, 73, 125, 73),
            ("H", 30), ("Q", 16.4, 73, 16.4, 61), ("V", 35), ("Q", 16.4, 23, 30, 23), ("Z",)]
    c.fill(body, "#2A3037")
    c.stroke(body, w=1.3, color="#AEB6BF")
    c.fill([("M", 30, 30), ("H", 108), ("Q", 113, 30, 114.4, 38), ("V", 58), ("Q", 113, 66, 108, 66), ("H", 30),
            ("Q", 26, 66, 26, 60), ("V", 36), ("Q", 26, 30, 30, 30), ("Z",)], "#15191E")   # rear glass, roof, windscreen
    c.stroke([("M", 48.4, 30), ("V", 66)], w=1.0, color="#4A525B")  # liftgate hinge (rear glass / roof glass)
    for y0, y1 in ((23, 26), (70, 73)):  # B-pillar seam
        c.stroke([("M", 76.4, y0 + 0.6), ("V", y1 - 0.6)], w=1.0, color="#4A525B")


def car_modelx(c):
    """Model X (owner's manual p.222: 5,057 x 1,999 mm, wheelbase 2,965, overhangs front 988 / rear 1,104) at 0.026
    viewBox units per mm: as wide as the Model Y here. Rear 18, nose 149, axles x 46.7 and 123.8. The liftgate (x
    18-49.9) carries the rear glass; each falcon wing door runs from the roof's spine (y 46.5 / 49.5) down its side,
    from the liftgate's seam (x 49.9) to the B-pillar (x 85), its glass on the roof; the panoramic windscreen runs from
    the B-pillar to the frunk lid (x 120). HUD.lua ZONES.ModelX follows these edges."""
    for x in (37.2, 114.3):  # 20" wheels (about 755 mm) on the axles
        for y in (16, 72):
            c.rrect(x, y, 19, 8, 2, fill="#0B0D0F", outline="#8E98A3", ow=1.1)
    body = [("M", 32, 22), ("H", 128), ("Q", 147, 22, 149, 38), ("V", 58), ("Q", 147, 74, 128, 74),
            ("H", 32), ("Q", 18, 74, 18, 62), ("V", 34), ("Q", 18, 22, 32, 22), ("Z",)]
    c.fill(body, "#2A3037")
    c.stroke(body, w=1.3, color="#AEB6BF")
    c.fill([("M", 86, 28), ("H", 104), ("Q", 117, 29, 120, 38), ("V", 58), ("Q", 117, 67, 104, 68), ("H", 86), ("Z",)],
           "#15191E")  # windscreen over the front seats
    c.rrect(51.5, 27, 32.5, 19.5, 3, fill="#15191E")  # falcon wing glass, left (top) and right
    c.rrect(51.5, 49.5, 32.5, 19.5, 3, fill="#15191E")
    c.fill([("M", 27, 31), ("H", 47), ("V", 65), ("H", 27), ("Q", 23, 65, 23, 60), ("V", 36), ("Q", 23, 31, 27, 31), ("Z",)],
           "#15191E")  # liftgate glass
    c.stroke([("M", 49.9, 22.6), ("V", 73.4)], w=1.0, color="#4A525B")  # liftgate / falcon wing seam
    c.stroke([("M", 51, 48), ("H", 84)], w=1.0, color="#4A525B")  # the wings' roof hinge (spine)
    for y0, y1 in ((22, 27), (69, 74)):  # B-pillar seam
        c.stroke([("M", 85, y0 + 0.6), ("V", y1 - 0.6)], w=1.0, color="#4A525B")


def car_roadster(c):
    """Roadster 2.5 (owner's manual 10-15: 3,946 x 1,851 mm with mirrors, wheelbase 2,351, overhangs front 871 / rear 723;
    195/50 R16 front, 225/45 R17 rear, 10-4) at the Model Y's 0.0259 viewBox units per mm, nose on the Model Y's (x 146):
    rear 43.8, axles x 123.4 and 62.6. The body without mirrors about 1,730 mm wide (y 25-71). The car model's edges
    (scripts/blender/skf/cars/roadster.py; the manual's side view draws the wheels nearer than the ends, its seams sit
    off by up to 35 cm): the trunk lid from x 51.2, the soft top over the seats (x 80.3-99.8, from the roll hoop to the
    windscreen's top), the windscreen to its foot (x 119.1), the doors x 80.3-110.2, the hood ahead. HUD.lua
    ZONES.Roadster follows these edges."""
    for x0, w in ((115.6, 15.6), (54.4, 16.4)):  # front 601 mm, rear 634 mm tyres on the axles
        for y in (19, 69):
            c.rrect(x0, y, w, 8, 2, fill="#0B0D0F", outline="#8E98A3", ow=1.1)
    body = [("M", 56, 25), ("H", 124), ("Q", 142, 26, 146, 40), ("V", 56), ("Q", 142, 70, 124, 71),
            ("H", 56), ("Q", 43.8, 71, 43.8, 60), ("V", 36), ("Q", 43.8, 25, 56, 25), ("Z",)]
    c.fill(body, "#2A3037")
    c.stroke(body, w=1.3, color="#AEB6BF")
    c.fill([("M", 99.8, 33), ("L", 116.5, 31), ("Q", 119.6, 48, 116.5, 65), ("L", 99.8, 63), ("Z",)], "#15191E")  # windscreen
    c.rrect(80.3, 34, 19.5, 28.3, 3, fill="#1B1F24")  # soft top
    c.stroke([("M", 81.1, 34.6), ("V", 61.7)], w=1.0, color="#4A525B")  # its rear edge, the roll hoop
    c.stroke([("M", 51.2, 28), ("Q", 49.7, 48, 51.2, 68)], w=1.0, color="#4A525B")  # trunk lid seam
    for y0, y1 in ((25, 28), (68, 71)):  # door seams
        for x in (80.3, 110.2):
            c.stroke([("M", x, y0 + 0.6), ("V", y1 - 0.6)], w=1.0, color="#4A525B")


def car_roadster2(c):
    """Roadster Rocket at the Model Y's 0.0259 viewBox units per mm, nose on the Model Y's (x 146), on the built body
    (temp/skf_r2/roadster2_src.blend, prep_roadster2.py's frame, metres: nose y 2.05, tail -2.055, the nozzles to
    -2.075): tail 39.3, tyres front x 117.9-133.8 and rear 48.1-65.5. The outline is the body's plan (|x| max per 0.1 m
    of y, y 23.7-72.3 at its widest; the nose 1.44 m and the tail 1.70 m across, both square). The canopy glass to its
    foot (y 1.40, x 129.2), the roof glass behind it to the hatch (y -0.45, x 81.2), the rear hatch (TrunkDoor, glass)
    to the wing's front edge (y -1.40, x 56.6), the wing (y -2.075 to -1.40, |x| 0.734) over the tail; the doors x
    83.1-113.4 (y -0.378 to 0.79). HUD.lua ZONES.Roadster2 follows these edges: the wing to x 56.6, the hatch from there
    to the doors (x 83.1), the doors to x 113.4; the hood opens nothing (no front trunk)."""
    for x0, w, ys in ((117.9, 15.9, (18.2, 69.8)), (48.1, 17.4, (18.2, 69.8))):
        for y in ys:
            c.rrect(x0, y, w, 8, 2, fill="#0B0D0F", outline="#8E98A3", ow=1.1)
    half = [(39.3, 48), (39.3, 26.0), (41.1, 25.2), (43.7, 24.5), (46.3, 24.2), (48.9, 24.0), (54.1, 25.4), (59.2, 25.4),
            (64.4, 24.0), (77.4, 24.4), (92.9, 24.7), (108.4, 24.3), (118.8, 23.8), (131.8, 23.7), (136.9, 24.6),
            (139.5, 25.2), (142.1, 26.1), (143.4, 27.6), (144.7, 28.7), (146, 29.4)]   # tail centre round the left side
    body = ([("M", *half[0])] + [("L", x, y) for x, y in half[1:]] + [("L", x, 96 - y) for x, y in half[::-1]]
            + [("Z",)])
    c.fill(body, "#2A3037")
    c.stroke(body, w=1.3, color="#AEB6BF")
    # the glass on the model's plan (GlassTop, GlassRoof, GlassDoorL / R, GlassHatch: |x| max per 0.05 m of y)
    c.fill([("M", 100.7, 34.4), ("L", 108.4, 33.2), ("L", 112.3, 27.6), ("L", 122.7, 26.8), ("L", 127.9, 35.3),
            ("Q", 130.5, 48, 127.9, 60.7), ("L", 122.7, 69.2), ("L", 112.3, 68.4), ("L", 108.4, 62.8), ("L", 100.7, 61.6),
            ("Z",)], "#15191E")  # canopy: the windscreen wrapped round to the sides ahead of the doors
    for s in (1, -1):  # door glass, the roof's sides down to the door's waist
        c.fill([("M", 83.8, 48 - 18 * s), ("L", 112.3, 48 - 20.4 * s), ("L", 108.4, 48 - 14.8 * s), ("L", 100.7, 48 - 13.6 * s),
                ("L", 83.8, 48 - 13.4 * s), ("Z",)], "#1B1F24")
    c.fill([("M", 81.2, 34.6), ("H", 100.7), ("V", 61.4), ("H", 81.2), ("Z",)], "#15191E")  # roof glass
    c.stroke([("M", 100.7, 34.6), ("V", 61.4)], w=1.0, color="#4A525B")  # the windscreen's top edge
    c.fill([("M", 57.4, 40.7), ("L", 80.6, 35.8), ("V", 60.2), ("L", 57.4, 55.3), ("Z",)], "#15191E")  # rear hatch (V)
    c.stroke([("M", 81.2, 34.6), ("V", 61.4)], w=1.0, color="#4A525B")  # its hinge seam at the roof's end
    for x, y0 in ((83.1, 24.4), (113.4, 24.2)):  # door seams, from the body's edge 3 units in
        for a, b in ((y0, y0 + 3), (96 - y0 - 3, 96 - y0)):
            c.stroke([("M", x, a + 0.6), ("V", b - 0.6)], w=1.0, color="#4A525B")
    c.rrect(39.6, 29.0, 17.0, 38.0, 1.5, fill="#3A424B", outline="#AEB6BF", ow=1.0)  # the wing over the tail


def car_cybercab(c):
    """Cybercab (rider guide: 1,754 mm wide) at the Model Y's 0.0259 viewBox units per mm, nose on the Model Y's (x 146),
    on the built body (scripts/blender/skf/cars/cybercab.py, prep_cybercab.py's thirteenth round, metres; nose y 2.330,
    tail -2.217): tail 28.2, axles x 123.2 (y 1.4495) and 53.3 (y -1.2505, the rear track 65 mm in each side). The
    outline is the body's plan (|x| max per 0.1 m of y, y 25.3-70.7 at its widest, narrower and round at the rear). The
    doors x 77.0-115.0 (their outer edge at the body's widest, z 0.65: y -0.334 to 1.135), the windscreen ahead of them,
    the trunk lid from the roof's end (y -0.788, x 65.2) to the tail; x 65.2-77.0 (the rear quarter) opens nothing and
    the hood opens nothing (no front trunk). HUD.lua ZONES.Cybercab follows these edges."""
    for x0, w, ys in ((114.2, 18.0, (19.5, 68.5)), (44.0, 18.6, (21.7, 66.3))):  # front and rear tyres (rider guide
        for y in ys:                                                                # sizes) on the axles
            c.rrect(x0, y, w, 8, 2, fill="#0B0D0F", outline="#8E98A3", ow=1.1)
    half = [(28.2, 48), (28.7, 36.9), (30.0, 33.7), (32.0, 30.6), (34.6, 29.6), (37.2, 28.9), (39.8, 28.2), (42.4, 27.6),
            (45.0, 27.6), (52.8, 27.2), (76.1, 26.6), (109.7, 25.9), (130.5, 25.3), (133.1, 25.4), (135.6, 26.0),
            (138.2, 27.5), (140.8, 30.0), (143.4, 33.4), (146, 43.9)]      # tail centre round the left side to the nose
    body = ([("M", *half[0])] + [("L", x, y) for x, y in half[1:]] + [("L", x, 96 - y) for x, y in half[::-1]]
            + [("Z",)])
    c.fill(body, "#2A3037")
    c.stroke(body, w=1.3, color="#AEB6BF")
    c.fill([("M", 94.7, 31), ("L", 110.6, 29), ("Q", 114.6, 48, 110.6, 67), ("L", 94.7, 65), ("Z",)], "#15191E")  # windscreen
    c.fill([("M", 59.1, 32), ("H", 64.6), ("V", 64), ("H", 59.1), ("Q", 57.6, 48, 59.1, 32), ("Z",)], "#15191E")  # rear glass
    c.stroke([("M", 65.2, 27), ("Q", 63.7, 48, 65.2, 69)], w=1.0, color="#4A525B")  # trunk lid seam at the roof's end
    for x, y0 in ((77.0, 26.5), (115.0, 25.6)):  # door seams, from the body's edge 3 units in
        for a, b in ((y0, y0 + 3), (96 - y0 - 3, 96 - y0)):
            c.stroke([("M", x, a + 0.6), ("V", b - 0.6)], w=1.0, color="#4A525B")


def _semi_x(y):  # Semi: a prep length coordinate (metres, nose +1.193, tail -6.66) to viewBox x
    return round(SEMI_NOSE - (1.193 - y) * SEMI_K, 2)


def _semi_y(x):  # a prep width coordinate (metres, the left side negative) to viewBox y (the left side up)
    return round(48 + x * SEMI_K, 2)


# the Semi at 19.6 viewBox units per metre (76 % of the Model Y's 25.9: its 7.85 m tractor fills the picture), nose
# at x 158 (the Cybertruck's reaches 159), tail at 4.1
SEMI_K, SEMI_NOSE = 19.6, 158.0


def car_semi(c):
    """Semi (tractor), on the built body (temp/skf_semi/semi_src.glb, the prep frame: front +y, left -x; metres): the
    cab and its side fairings 2.517 m wide from the nose (y 1.193) to y -3.93, rounded in plan ahead of y 0.25; the
    front axle at y 0 (its tyres under the cab, out of a plan view), the two drive axles at
    -4.42 / -5.64 with dual tyres (x 0.623-0.893 and 0.957-1.227) open behind the cab, the frame between them with the
    fifth wheel (y -5.08), the fenders at the tail (-6.14 to -6.66). The doors y -0.66 to -1.73 (seams), hinged at
    their rear edge; the windscreen (y -0.175 at its corners, 0.69 at the middle of its foot), the vent windows ahead
    of the doors, the mirrors on their arms (x 1.5); the roof's crown sloping down ahead of y -2.1; the charge port on
    the left fairing behind the cab (y -3.45, cars/semi.py PORT). HUD.lua ZONES.Semi follows these edges."""
    X, Y = _semi_x, _semi_y
    tyre = dict(fill="#0B0D0F", outline="#8E98A3", ow=1.1)
    for yc in (-4.42, -5.64):  # drive axles: dual tyres each side, 0.98 m across
        for x0, x1 in ((-1.227, -0.957), (-0.893, -0.623), (0.623, 0.893), (0.957, 1.227)):
            c.rrect(X(yc - 0.49), Y(x0), X(yc + 0.49) - X(yc - 0.49), Y(x1) - Y(x0), 1.5, **tyre)
    c.rrect(X(-6.24), Y(-0.6), X(-3.9) - X(-6.24), Y(0.6) - Y(-0.6), 1.5, fill="#20252B", outline="#4A525B", ow=1.0)
    for x0, x1 in ((-1.235, -0.62), (0.62, 1.235)):  # fenders behind the rear axle
        c.rrect(X(-6.66), Y(x0), X(-6.14) - X(-6.66), Y(x1) - Y(x0), 1.2, fill="#2A3037", outline="#8E98A3", ow=1.0)
    c.rrect(X(-5.5), Y(-0.5), X(-4.66) - X(-5.5), Y(0.5) - Y(-0.5), 3, fill="#3A424B", outline="#8E98A3", ow=1.0)
    c.stroke([("M", X(-5.08), 48), ("H", X(-5.5))], w=1.2, color="#15191E")  # the fifth wheel's throat, open behind
    half = [(-3.93, 1.258), (0.25, 1.248), (0.45, 1.218), (0.6, 1.187), (0.7, 1.137), (0.8, 1.074), (0.9, 0.974),
            (1.0, 0.827), (1.1, 0.601), (1.15, 0.44), (1.185, 0.25)]  # |x| per y: the body's plan
    body = ([("M", X(half[0][0]), Y(-half[0][1]))] + [("L", X(y), Y(-x)) for y, x in half[1:]]
            + [("L", X(y), Y(x)) for y, x in half[::-1]] + [("Z",)])
    c.fill(body, "#2A3037")
    c.stroke(body, w=1.3, color="#AEB6BF")
    for s in (-1, 1):  # mirrors on their arms
        c.stroke([("M", X(0.3), Y(1.24 * s)), ("V", Y(1.40 * s))], w=1.0, color="#AEB6BF")
        c.rrect(X(0.2), Y(-1.5) if s < 0 else Y(1.38), X(0.39) - X(0.2), Y(-1.38) - Y(-1.5), 0.8, fill="#2A3037",
                outline="#AEB6BF", ow=1.0)
        c.fill([("M", X(-0.65), Y(1.25 * s)), ("L", X(0.22), Y(1.235 * s)), ("L", X(0.12), Y(1.0 * s)), ("Z",)],
               "#15191E")  # vent window
    c.fill([("M", X(-0.175), Y(-0.875)), ("Q", X(0.225), 48, X(-0.175), Y(0.875)), ("L", X(0.35), Y(1.0)),
            ("Q", X(1.03), 48, X(0.35), Y(-1.0)), ("Z",)], "#15191E")  # windscreen
    c.stroke([("M", X(-3.3), Y(-1.12)), ("H", X(-2.1)), ("Q", X(-0.95), Y(-1.05), X(-0.85), 48),
              ("Q", X(-0.95), Y(1.05), X(-2.1), Y(1.12)), ("H", X(-3.3))], w=1.0, color="#4A525B")  # roof crown
    c.stroke([("M", X(-3.38), Y(-1.2)), ("V", Y(1.2))], w=1.0, color="#4A525B")  # the cab's back, fairings behind
    for y in (-0.66, -1.73):  # door seams, from the body's edge 3 units in
        for a, b in ((Y(-1.258), Y(-1.258) + 3), (Y(1.258) - 3, Y(1.258))):
            c.stroke([("M", X(y), a + 0.6), ("V", b - 0.6)], w=1.0, color="#4A525B")
    c.rrect(X(-3.45) - 1.3, Y(-1.258) + 0.6, 2.6, 2.2, 0.6, fill="#8E98A3")  # charge port (left fairing)


def tow_semi(c):
    """The Semi's 53 ft trailer, hitched (HUD.lua draws it over car_Semi while the Semi tows one): 16.15 x 2.6 m, its
    front 0.914 m ahead of the kingpin on the fifth wheel (y -4.166, references/semi.md 1), at the tractor's scale.
    Its roof covers the drive axles; the picture has room for 2.7 of its 16 m, so the box is drawn as a technical
    drawing's break: its front, a zigzag cut, its tail (the rear frame) at the picture's left edge."""
    X, Y = _semi_x, _semi_y
    front, y0, y1 = X(-4.166), Y(-1.3), Y(1.3)
    cut0, cut1, tail = 37.0, 27.0, 2.0
    zig = [(y0 + (y1 - y0) * i / 4, 2.4 if i % 2 else -2.4) for i in range(5)]
    pieces = ([("M", front, y0), ("V", y1), ("H", cut0 + zig[-1][1])] + [("L", cut0 + d, y) for y, d in zig[::-1]]
              + [("Z",)],
              [("M", tail, y0), ("H", cut1 + zig[0][1])] + [("L", cut1 + d, y) for y, d in zig] + [("H", tail), ("Z",)])
    # the cut between, in the panel's colour: the tractor's frame drawn under it stays hidden
    c.fill([("M", cut1 + zig[0][1], y0)] + [("L", cut1 + d, y) for y, d in zig[1:]]
           + [("L", cut0 + d, y) for y, d in zig[::-1]] + [("Z",)], "#121417")
    for p in pieces:
        c.fill(p, "#262B32")
        c.stroke(p, w=1.3, color="#AEB6BF")
    for y in (y0 + 2.2, y1 - 2.2):  # the roof's side rails
        c.stroke([("M", front - 2.2, y), ("H", cut0 + 4)], w=1.0, color="#4A525B")
        c.stroke([("M", cut1 - 4, y), ("H", tail + 3.6)], w=1.0, color="#4A525B")
    c.stroke([("M", front - 2.2, y0 + 2.2), ("V", y1 - 2.2)], w=1.0, color="#4A525B")  # the front wall's top
    c.rrect(tail + 0.7, y0 + 0.7, 2.2, y1 - y0 - 1.4, 0.5, fill="#3A424B")  # the rear frame over the doors


CARS = {"ModelY": car_modely, "Model3": car_model3, "Cybertruck": car_cybertruck, "ModelS": car_models, "ModelX": car_modelx,
        "ModelYL": car_modelyl, "Roadster": car_roadster, "Cybercab": car_cybercab, "Semi": car_semi,
        "Roadster2": car_roadster2}
# what a car tows, drawn over its top view (tow_<model>, HUD.lua)
TOWS = {"Semi": tow_semi}


def dashed(c, x0, y0, x1, y1, w=1.8, dash=3.0, gap=2.0):
    L = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / L, (y1 - y0) / L
    t = 0.0
    while t < L:
        e = min(L, t + dash)
        c.stroke([("M", x0 + ux * t, y0 + uy * t), ("L", x0 + ux * e, y0 + uy * e)], w=w)
        t = e + gap


# door overlay geometry (viewBox): front / rear door spans, the car's left and right edges, the rear lid's closed and
# open lines, the hood's; a car not listed uses the Model Y / Model 3 one and the plain door_<kind> sprites
DOOR_GEOM = {
    None: {"front": (78, 100), "rear": (56, 78), "y": (22, 74), "tr": ((22, 36, 60), (16, 34, 62)),
           "hd": ((146, 38, 58), (152, 36, 60)), "kinds": ("FL", "FR", "RL", "RR", "TR", "HD")},
    # the tailgate folds down behind the bed; the tonneau rolls into its canister at the bed's front wall
    "Cybertruck": {"front": (87, 118), "rear": (62, 87), "y": (22, 74), "tr": ((8, 28, 68), (2, 26, 70)),
                   "hd": ((154, 34, 62), (159, 32, 64)), "kinds": ("FL", "FR", "RL", "RR", "TR", "TN", "HD")},
    # Model S: doors at its own seams, the liftgate's rear edge at x 16.4, the nose at 147 (car_models)
    "ModelS": {"front": (76.4, 105.3), "rear": (48.1, 76.4), "y": (23, 73), "tr": ((16.4, 36, 60), (10.5, 34, 62)),
               "hd": ((147, 38, 58), (153, 36, 60)), "kinds": ("FL", "FR", "RL", "RR", "TR", "HD")},
    # falcon: the rear doors are the Model X's falcon wings (spine y 48), drawn raised instead of swung out
    "ModelX": {"front": (85, 113), "rear": (49.9, 85), "y": (22, 74), "falcon": 48, "tr": ((18, 36, 60), (12, 34, 62)),
               "hd": ((149, 38, 58), (155, 36, 60)), "kinds": ("FL", "FR", "RL", "RR", "TR", "HD")},
    # Model Y L: the Model Y's front doors and frunk lid (door_FL / FR / HD); its rear doors reach 150 mm further back
    # (x 52.1) and the liftgate's rear edge is the longer tail (x 17.3, car_modelyl)
    "ModelYL": {"front": (78, 100), "rear": (52.1, 78), "y": (22, 74), "tr": ((17.3, 36, 60), (11.3, 34, 62)),
                "hd": ((146, 38, 58), (152, 36, 60)), "kinds": ("RL", "RR", "TR")},
    # Roadster: two doors (x 80.3-110.2) on its narrower body (y 25 / 71), the trunk lid's rear edge at x 43.8, the soft
    # top over the seats (st: x0 its rear edge, the roll hoop, where it folds; x1 the windscreen's top; y0, y1); the hood
    # is the Model Y's (nose x 146: plain door_HD)
    "Roadster": {"front": (80.3, 110.2), "rear": (80.3, 80.3), "y": (25, 71), "tr": ((43.8, 38, 58), (37.8, 36, 60)),
                 "st": (80.3, 99.8, 34, 62.3), "kinds": ("FL", "FR", "TR", "ST")},
    # Cybercab: two doors (x 77.0-115.0) that swing up and out from the front (butterfly: drawn raised, not swung out),
    # along the body's edge there (y 26.0 / 70.0), the trunk lid's rear edge at x 28.2; no hood (no front trunk: no
    # door_HD)
    "Cybercab": {"front": (77.0, 115.0), "rear": (77.0, 77.0), "y": (26.0, 70.0), "butterfly": True,
                 "tr": ((28.2, 38, 58), (22.2, 36, 60)), "kinds": ("FL", "FR", "TR")},
    # Roadster Rocket (car_roadster2): two doors (x 83.1-113.4) that swing up and out as the Cybercab's (butterfly),
    # along the body's edge (y 24.5 / 71.5); the rear hatch hinged at its front (y -0.45), its rear edge at the wing
    # (x 56.6) rising 50 degrees to about x 65.4 (cars/roadster2.py DOORS); the wing over the tail (wg: x0, x1, y0, y1;
    # raised 0.12 m back, drawn 3 units behind); no hood (no front trunk)
    "Roadster2": {"front": (83.1, 113.4), "rear": (83.1, 83.1), "y": (24.5, 71.5), "butterfly": True,
                  "tr": ((56.6, 36, 60), (65.4, 35, 61)), "wg": (39.6, 56.6, 29, 67), "kinds": ("FL", "FR", "TR", "WG")},
    # Semi: two doors (x 100.7-121.7, car_semi's seams) hinged at their rear edge, swung 65 degrees (cars/semi.py
    # DOORS), along the cab's side (y 23.3 / 72.7); no trunk, no hood (no front trunk)
    "Semi": {"front": (100.7, 121.7), "rear": (100.7, 100.7), "y": (23.3, 72.7), "rearhinge": 65, "kinds": ("FL", "FR")},
}


def door_overlay(kind, g):
    def paint(c):
        if kind in ("RL", "RR") and g.get("falcon"):  # falcon wing: its footprint dashed, the raised wing up on the spine
            x0, x1 = g["rear"]
            side, spine = (g["y"][0], g["falcon"] - 1.5) if kind == "RL" else (g["y"][1], g["falcon"] + 1.5)
            for a, b, cc, d in ((x0, side, x1, side), (x0, side, x0, spine), (x1, side, x1, spine)):
                dashed(c, a, b, cc, d)
            tip = spine + (-8 if kind == "RL" else 8)  # the folded lower panel stands out a little past the hinge
            c.stroke([("M", x0 + 2, tip), ("L", x0 + 2, spine), ("H", x1 - 2), ("L", x1 - 2, tip)], w=2.8)
        elif kind in ("FL", "FR") and g.get("butterfly"):  # butterfly door: its footprint dashed; raised from its front
            x0, x1 = g["front"]                            # hinge, up and out, it stands off the side, foreshortened
            y = g["y"][0] if kind == "FL" else g["y"][1]
            out = -9 if kind == "FL" else 9
            dashed(c, x0, y, x1, y)
            c.stroke([("M", x1, y), ("L", x1 - 6, y + out), ("H", x0 + 8), ("L", x0 + 4, y + out * 0.4)], w=2.8)
        elif kind in ("FL", "FR") and g.get("rearhinge"):  # hinged at the rear edge: the front edge swings out
            x0, x1 = g["front"]
            y = g["y"][0] if kind == "FL" else g["y"][1]
            out = -1 if kind == "FL" else 1
            a = math.radians(g["rearhinge"])
            dashed(c, x0, y, x1, y)
            c.stroke([("M", x0, y), ("L", x0 + (x1 - x0) * math.cos(a), y + out * (x1 - x0) * math.sin(a))], w=2.8)
        elif kind in ("FL", "RL", "FR", "RR"):
            x0, x1 = g["front"] if kind[0] == "F" else g["rear"]
            y = g["y"][0] if kind[1] == "L" else g["y"][1]
            out = -17 if kind[1] == "L" else 17
            dashed(c, x0, y, x1, y)
            c.stroke([("M", x1, y), ("L", x1 - 18, y + out)], w=2.8)
        elif kind == "TR":  # trunk / tailgate (rear = left)
            (dx, dy0, dy1), (sx, sy0, sy1) = g["tr"]
            dashed(c, dx, dy0, dx, dy1)
            c.stroke([("M", sx, sy0), ("V", sy1)], w=2.8)
        elif kind == "TN":  # tonneau: the bed's outline, the cover rolled up at the front wall
            for x0, y0, x1, y1 in ((10, 25, 55, 25), (10, 71, 55, 71), (10, 25, 10, 71)):
                dashed(c, x0, y0, x1, y1)
            c.stroke([("M", 55, 24), ("V", 72)], w=2.8)
        elif kind == "ST":  # soft top: the roof's outline dashed, the top folded down at its rear edge
            x0, x1, y0, y1 = g["st"]
            for a, b, cc, d in ((x0, y0, x1, y0), (x0, y1, x1, y1), (x1, y0, x1, y1)):
                dashed(c, a, b, cc, d)
            c.stroke([("M", x0, y0 - 1), ("V", y1 + 1)], w=2.8)
        elif kind == "WG":  # wing: its footprint dashed, the raised wing drawn behind it
            x0, x1, y0, y1 = g["wg"]
            for a, b, cc, d in ((x0, y0, x1, y0), (x0, y1, x1, y1), (x0, y0, x0, y1), (x1, y0, x1, y1)):
                dashed(c, a, b, cc, d)
            c.stroke([("M", x0 - 3, y0 - 1), ("V", y1 + 1)], w=2.8)
        elif kind == "HD":  # hood (front = right)
            (dx, dy0, dy1), (sx, sy0, sy1) = g["hd"]
            dashed(c, dx, dy0, dx, dy1)
            c.stroke([("M", sx, sy0), ("V", sy1)], w=2.8)
    return paint


# ---- glyphs -------------------------------------------------------------------------
GLYPH_SETS = [
    # name, font file, size(1x), chars, fixed-advance digits
    ("big", "Inter-Light.ttf", 58, "0123456789", True),
    ("mid", "Inter-SemiBold.ttf", 20, "0123456789%", True),
    ("sm", "Inter-Regular.ttf", 17, "0123456789PRND", True),
    ("smb", "Inter-SemiBold.ttf", 17, "PRND", False),
]
# key, font, size (1x), text, letter spacing (px at 1x); the phone app's footer wordmark and trim (restyle mock);
# inf: the dashboard range with no limit (vanilla Gas Consumption 0, HUD.lua; the game's own fonts have no U+221E);
# mph, mi: the imperial unit words (Units.lua)
WORDS = [("kmh", "Inter-Regular.ttf", 14, "km/h", 0), ("km", "Inter-Regular.ttf", 17, "km", 0),
         ("mph", "Inter-Regular.ttf", 14, "mph", 0), ("mi", "Inter-Regular.ttf", 17, "mi", 0),
         ("inf", "Inter-Regular.ttf", 17, "\u221e", 0),
         ("wm_ModelY", "Inter-Light.ttf", 15, "MODEL Y", 5), ("trim_ModelY", "Inter-Regular.ttf", 13, "Performance", 0),
         ("wm_Model3", "Inter-Light.ttf", 15, "MODEL 3", 5), ("trim_Model3", "Inter-Regular.ttf", 13, "Performance", 0),
         ("wm_Cybertruck", "Inter-Light.ttf", 15, "CYBERTRUCK", 3), ("trim_Cybertruck", "Inter-Regular.ttf", 13, "Cyberbeast", 0),
         ("wm_ModelS", "Inter-Light.ttf", 15, "MODEL S", 5), ("trim_ModelS", "Inter-Regular.ttf", 13, "Plaid", 0),
         ("wm_ModelX", "Inter-Light.ttf", 15, "MODEL X", 5), ("trim_ModelX", "Inter-Regular.ttf", 13, "Plaid", 0),
         # the Model Y L comes in one version (Long Range All-Wheel Drive; "Model Y L AWD" / "Premium All-Wheel Drive")
         ("wm_ModelYL", "Inter-Light.ttf", 15, "MODEL Y L", 5),
         ("trim_ModelYL", "Inter-Regular.ttf", 13, "All-Wheel Drive", 0),
         # the Roadster 2.5 Sport (the car's own badge reads "Roadster Sport")
         ("wm_Roadster", "Inter-Light.ttf", 15, "ROADSTER", 5), ("trim_Roadster", "Inter-Regular.ttf", 13, "2.5 Sport", 0),
         # the Cybercab comes in one version (gold, 47.6 kWh); Tesla runs it as its Robotaxi
         ("wm_Cybercab", "Inter-Light.ttf", 15, "CYBERCAB", 3), ("trim_Cybercab", "Inter-Regular.ttf", 13, "Robotaxi", 0),
         # the Roadster Rocket (the new Roadster's top version, plan-roadster2-1124)
         ("wm_Roadster2", "Inter-Light.ttf", 15, "ROADSTER", 5), ("trim_Roadster2", "Inter-Regular.ttf", 13, "Rocket", 0),
         # the Semi built here is the Long Range (822 kWh)
         ("wm_Semi", "Inter-Light.ttf", 15, "SEMI", 5), ("trim_Semi", "Inter-Regular.ttf", 13, "Long Range", 0)]


def render_text(fontfile, size, s, track=0):
    f = ImageFont.truetype(os.path.join(FONTS, fontfile), size)
    cap = f.getbbox("H", anchor="ls")[1]
    if track:  # letter-spaced: each character at its own pen x, `track` added after every one
        xs, x = [], 0.0
        for ch in s:
            xs.append(x)
            x += f.getlength(ch) + track
        adv = x - track
        boxes = [f.getbbox(ch, anchor="ls") for ch in s if ch != " "]
        l, t, b = min(bb[0] for bb in boxes), min(bb[1] for bb in boxes), max(bb[3] for bb in boxes)
        r = math.ceil(xs[-1] + f.getbbox(s[-1], anchor="ls")[2])
        runs = list(zip(s, xs))
    else:
        l, t, r, b = f.getbbox(s, anchor="ls")
        adv, runs = f.getlength(s), [(s, 0)]
    w, h = max(1, r - l), max(1, b - t)
    im = Image.new("RGBA", (w + 2, h + 2), (255, 255, 255, 0))
    mask = Image.new("L", (w + 2, h + 2), 0)
    d = ImageDraw.Draw(mask)
    for text, px in runs:
        d.text((1 - l + px, 1 - t), text, font=f, fill=255, anchor="ls")
    im.putalpha(mask)
    return im, l - 1, t - 1 - cap, adv


def build_sprites(k):
    """Return dict name -> (image, ox, oy, adv) at scale k."""
    sp = {}
    for name, ff, size, chars, mono in GLYPH_SETS:
        imgs = {ch: render_text(ff, size * k, ch) for ch in chars}
        adv = max(v[3] for ch, v in imgs.items() if ch.isdigit()) if mono else None
        for ch, (im, ox, oy, a) in imgs.items():
            key = f"{name}_{'pct' if ch == '%' else ch}"
            if mono and ch.isdigit():  # centre inside the fixed cell
                ox += (adv - a) / 2
                a = adv
            sp[key] = (im, ox, oy, a)
    for key, ff, size, s, track in WORDS:
        sp[key] = render_text(ff, size * k, s, track * k)

    icons16 = {
        "lock": ic_lock, "unlock": ic_unlock, "tent": ic_tent, "headlight": ic_headlight,
        "heater": ic_heater, "radio": ic_radio, "warn": ic_warn, "bolt": ic_bolt, "check": ic_check,
        "ring": ic_ring, "dot": ic_dot, "plug": ic_plug, "pause": ic_pause, "unplug": ic_unplug, "power": ic_power,
        "horn": ic_horn, "chirp": ic_chirp, "frunk": ic_frunk, "trunk": ic_trunk, "lockfill": ic_lockfill,
        "carfront": ic_carfront_ui, "falcon": ic_falcon,
        "nav": ic_nav, "shield": ic_shield, "chev": ic_chev, "chevdown": ic_chevdown, "back": ic_back, "close": ic_close,
        "wheel": ic_wheel, "pin": ic_pin, "tonneau": ic_tonneau, "powershare": ic_house, "softtop": ic_softtop,
        "butterfly": ic_butterfly, "wing": ic_wing,
    }
    for key, fn in icons16.items():
        c = Canvas(18 * k, 18 * k, 16)
        fn(c)
        sp["i_" + key] = (c.out(), 0, 0, 0)
    c = Canvas(24 * k, 12 * k, 24, 12)
    ic_cell(c)
    sp["cell"] = (c.out(), 0, 0, 0)
    c = Canvas(32 * k, 32 * k, 16)
    ic_round(c)
    sp["round"] = (c.out(), 0, 0, 0)
    c = Canvas(40 * k, 40 * k, 16)
    ic_keybg(c)
    sp["keybg"] = (c.out(), 0, 0, 0)
    sp["solid"] = (Image.new("RGBA", (4 * k, 4 * k), (255, 255, 255, 255)), 0, 0, 0)

    cw, ch = CAR_PX[0] * k, CAR_PX[1] * k
    for model, draw in CARS.items():
        c = Canvas(cw, ch, CAR_VB[0], CAR_VB[1])
        draw(c)
        sp["car_" + model] = (c.out(), 0, 0, 0)
    for model, draw in TOWS.items():  # cropped like the door overlays
        c = Canvas(cw, ch, CAR_VB[0], CAR_VB[1])
        draw(c)
        im = c.out()
        bb = im.getbbox()
        sp["tow_" + model] = (im.crop(bb), bb[0], bb[1], 0)
    for model, g in DOOR_GEOM.items():
        for kind in g["kinds"]:
            c = Canvas(cw, ch, CAR_VB[0], CAR_VB[1])
            door_overlay(kind, g)(c)
            im = c.out()
            bb = im.getbbox()
            sp["door_" + kind + ("_" + model if model else "")] = (im.crop(bb), bb[0], bb[1], 0)
    return sp


def pack(sprites, width, pad):
    order = sorted(sprites, key=lambda n: (-sprites[n][0].height, n))
    x = y = shelf = 0
    pos = {}
    for n in order:
        im = sprites[n][0]
        if x + im.width + pad > width:
            x, y, shelf = 0, y + shelf + pad, 0
        pos[n] = (x + pad, y + pad)
        x += im.width + pad
        shelf = max(shelf, im.height)
    height = 1
    while height < y + shelf + 2 * pad:
        height *= 2
    atlas = Image.new("RGBA", (width, height), (255, 255, 255, 0))
    for n, (px, py) in pos.items():
        atlas.paste(sprites[n][0], (px, py))
    return atlas, pos


def radial_icons():
    out = {}
    for key, fn, color in (("radial_tesla", ic_tesla, "#F3F5F7"), ("radial_back", ic_back, "#F3F5F7"),
                           ("radial_camp", ic_tent, "#F3F5F7"), ("radial_camp_off", ic_tent, "#6B737C"),
                           ("radial_charge", ic_plug, "#F3F5F7"), ("radial_lightbar", ic_lightbar, "#F3F5F7"),
                           ("radial_powershare", ic_house, "#F3F5F7"), ("radial_powershare_off", ic_house, "#6B737C"),
                           ("radial_outlet", ic_outlet, "#F3F5F7"), ("radial_outlet_off", ic_outlet, "#6B737C"),
                           ("radial_bdm", ic_biohazard, "#F3F5F7"), ("radial_chill", ic_chill, "#F3F5F7"),
                           ("radial_fridge", ic_fridge, "#F3F5F7"), ("radial_fridge_off", ic_fridge, "#6B737C"),
                           ("radial_lock", ic_lock, "#F3F5F7"), ("radial_lock_off", ic_lock, "#6B737C"),
                           ("radial_thrust", ic_thruster, "#F3F5F7"), ("radial_thrust_land", ic_land, "#F3F5F7"),
                           ("radial_thrust_kickflip", ic_kickflip, "#F3F5F7"), ("radial_thrust_kickflip_off", ic_kickflip, "#6B737C"),
                           ("radial_thrust_backflip", ic_backflip, "#F3F5F7"), ("radial_thrust_backflip_off", ic_backflip, "#6B737C"),
                           ("radial_thrust_boost", ic_boost, "#F3F5F7"), ("radial_thrust_boost_off", ic_boost, "#6B737C"),
                           ("radial_thrust_fly", ic_fly, "#F3F5F7"), ("radial_thrust_fly_off", ic_fly, "#6B737C")):
        c = Canvas(48, 48, 16)
        # draw at 1.5px scale-adjusted stroke so it reads at 48px like vanilla radial icons
        fn(c)
        im = c.out()
        r, g, b = (int(color[i:i + 2], 16) for i in (1, 3, 5))
        tint = Image.new("RGBA", im.size, (r, g, b, 255))
        tint.putalpha(im.getchannel("A"))
        out[key] = tint
        if key in {"radial_camp", "radial_lightbar", "radial_powershare", "radial_outlet", "radial_bdm", "radial_chill", "radial_fridge"}:
            active = Image.new("RGBA", im.size)
            active.paste(tint, (0, -2))
            ImageDraw.Draw(active).rounded_rectangle((12, 44, 35, 47), radius=2, fill=PAL["accent"])
            out[key + "_on"] = active
    return out


def lua_entry(name, sp, pos, k):
    im, ox, oy, adv = sp[name]
    x, y = pos[name]
    # solid: sample the centre so linear filtering never reaches the transparent border
    if name == "solid":
        return "{%d,%d,%d,%d,0,0,0}" % (x + k, y + k, 2 * k, 2 * k)
    return "{%d,%d,%d,%d,%g,%g,%g}" % (x, y, im.width, im.height, round(ox, 2), round(oy, 2), round(adv, 2))


def main():
    contrasts = check_contrast()
    os.makedirs(TEX_DIR, exist_ok=True)
    lua = ["-- Generated by scripts/hud/build_atlas.py; do not edit by hand.",
           "-- Entry = { x, y, w, h, ox, oy, adv } in atlas pixels of that scale.",
           "MinidoracatTesla = MinidoracatTesla or {}",
           "MinidoracatTesla.HUDAtlas = {"]
    for k in (1, 2):
        sp = build_sprites(k)
        atlas, pos = pack(sp, 512 * k, 2 * k)
        fn = f"atlas{k}x.png"
        atlas.save(os.path.join(TEX_DIR, fn), optimize=True)
        lua.append("  [%d] = {" % k)
        lua.append('    tex = "media/textures/MinidoracatTesla/HUD/%s",' % fn)
        for name in sorted(sp):
            lua.append("    %s = %s," % (name, lua_entry(name, sp, pos, k)))
        lua.append("  },")
        print(f"atlas{k}x: {atlas.size[0]}x{atlas.size[1]}, {len(sp)} sprites")
    lua.append("}")
    for key, im in radial_icons().items():
        im.save(os.path.join(TEX_DIR, key + ".png"), optimize=True)
    for key, im in map_icons().items():
        im.save(os.path.join(TEX_DIR, key + ".png"), optimize=True)
    for k in (1, 2):
        app_arrow(k).save(os.path.join(TEX_DIR, f"app_arrow{k}x.png"), optimize=True)
    app_ring().save(os.path.join(TEX_DIR, "app_ring.png"), optimize=True)
    with open(LUA_OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lua) + "\n")
    print("contrast:", ", ".join(f"{a}/{b}={r}" for a, b, r in contrasts))


if __name__ == "__main__":
    main()
