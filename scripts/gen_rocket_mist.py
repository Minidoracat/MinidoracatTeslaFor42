# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy==2.5.4", "pillow==13.0.0"]
# ///
"""Regenerate Roadster Rocket mist: uv run scripts/gen_rocket_mist.py (no Blender or source art)."""
import argparse
import re
from pathlib import Path
import numpy as np
from PIL import Image

# Layer, width, height, seed, density, lobes (u, height above base, radius, vertical radius, swirl).
PLATES = [
    ("Punch", 472, 176, 4101, 3.1, [(-.18,.32,.60,.28,.07),(.27,.38,.47,.29,-.08),(.08,.24,.81,.16,0)]),
    ("Boil", 480, 190, 4102, 3.8, [(-.31,.37,.39,.27,.06),(.25,.40,.43,.36,-.14),(.06,.26,.70,.19,0)]),
    ("RollL", 508, 256, 4103, 3.8, [(.12,.30,.52,.23,-.04),(-.28,.41,.45,.33,.14),(-.15,.61,.31,.19,.11),(-.49,.23,.34,.16,-.08)]),
    ("RollR", 512, 256, 4104, 4.2, [(-.11,.32,.66,.24,-.06),(.15,.50,.35,.29,-.10),(.39,.57,.30,.22,-.17),(.49,.22,.32,.16,.05)]),
    ("BreakL", 500, 224, 4105, 2.9, [(.22,.28,.48,.21,-.03),(-.13,.46,.40,.28,.21),(-.46,.33,.26,.21,.09),(-.48,.66,.22,.14,.09)]),
    ("BreakR", 512, 236, 4106, 3.2, [(-.26,.26,.48,.23,.02),(.25,.38,.51,.22,-.12),(.13,.59,.32,.17,-.20),(.50,.28,.25,.13,.05)]),
    ("Skirt", 512, 200, 4107, 2.6, [(.10,.39,.68,.23,-.10),(-.43,.50,.32,.20,.08),(.57,.48,.23,.21,-.05),(-.04,.28,.53,.17,0)]),
    ("FanA", 376, 96, 4108, 2.3, [(-.30,.34,.44,.22,.04),(.27,.46,.44,.25,-.12),(.0,.20,.75,.13,0)]),
    ("FanB", 382, 96, 4109, 2.2, [(.28,.34,.49,.20,.07),(-.44,.49,.31,.21,-.11),(-.18,.26,.61,.15,0)]),
    ("Knot", 430, 182, 4110, 3.4, [(-.13,.43,.54,.32,.12),(.27,.32,.46,.26,-.06)]),
    ("Wake", 444, 160, 4112, 3.1, [(-.19,.43,.43,.25,.17),(.18,.38,.52,.23,-.06),(.02,.25,.73,.19,0)]),
]

MEDIA = Path(__file__).resolve().parents[1] / "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media"


def banks():
    """Check the actual Lua schedule, not a second copy of its timings."""
    fx = (MEDIA / "lua/shared/MinidoracatTesla/ThrusterFx.lua").read_text(encoding="utf-8")
    table = fx.split("F.PUFFS = {", 1)[1].split("\n}", 1)[0]
    for mode, rows in re.findall(r"(\w+)\s*=\s*\{(.*?)\n    \},", table, re.S):
        events = []
        for row in rows.strip().splitlines():
            x, y, tex, peak, life, delay = row.strip(" {},").split(",")
            name = re.fullmatch(r'\s*mist\("(\w+)"\)', tex)[1]
            events.append((name, int(x), int(y), float(peak), int(life), int(delay)))
        if any(a[1] + a[2] > b[1] + b[2] for a, b in zip(events, events[1:])):
            raise ValueError(f"{mode}: banks not in back-to-front order")
        yield mode, events


def unit(x):
    return np.clip(x, 0, 1)


def smooth(x):
    a = unit(x)
    return a * a * (3 - 2 * a)


def plate(w, h, seed, density, lobes):
    rng = np.random.default_rng(seed)
    yy, xx = np.indices((h, w), dtype=np.float32)
    x = (xx + .5) * (2 / w) - 1
    y = 1 - (yy + .5) / h
    aspect = .5 * w / h

    def fbm(u, v, scale, levels, falloff=.63):
        field = np.zeros_like(x)
        for i in range(levels):
            a, b = u * scale + 63.3, v * scale + 32.9
            ix, iy = np.floor(a).astype(int), np.floor(b).astype(int)
            tx, ty = smooth(a - ix), smooth(b - iy)
            noise = rng.uniform(-1, 1, (128, 128)).astype(np.float32)
            def row(k):
                return noise[k % 128, ix % 128] * (1 - tx) + noise[k % 128, (ix+1) % 128] * tx
            field += ((1-ty) * row(iy) + ty * row(iy+1)) * falloff**i
            u, v = .80*u - .60*v, .60*u + .80*v
            scale *= 2.04
        return field

    u = x * aspect
    v = y
    for cx, cy, rx, ry, swirl in lobes:
        dx = (x-cx)*aspect
        dy = y-cy
        t = swirl * 1.8 * np.exp(-((dx / (rx*aspect))**2 + (dy/ry)**2))
        u = u - dy*t
        v = v + dx*t
    size = 6 if h > 150 else 5
    shear = fbm(u, v, 4.2, size)
    lift = fbm(u, v, 4.5, size)
    u += .032 * shear
    v += .032 * lift
    detail = fbm(u, v, 9, size, .68)
    crest = fbm(u, v, 4, size)
    X = x + (.057*shear + .039*detail)/aspect
    Y = y + (.052*lift + .021*detail) * unit(y*4)
    depth = np.zeros_like(x)
    for cx, cy, rx, ry, _ in lobes:
        d = 1 - ((X-cx)/rx)**2 - ((Y-cy)/ry)**2 + .35*crest
        depth += .95 * np.logaddexp(0, d*5) / 5
    depth = depth**.765 * np.maximum(.0, .78 + .14*detail + .16*crest)
    alpha = (1 - np.exp(-density*2.25*depth)) * smooth(y/.15) * smooth((1-y)/.18) * smooth((1-abs(x))/.22)
    alpha[[0, -1], :] = 0
    alpha[:, [0, -1]] = 0
    light = unit(.14 + 1.10*y + .070*detail - .145*crest + .088*shear)
    grey = .605 + .395 * light
    rgb = np.stack((grey*.958, grey*.99, grey + .012*(1-light)), axis=-1)
    return Image.fromarray(np.rint(255*unit(np.dstack((rgb, alpha)))).astype(np.uint8))


def generate():
    return {name: plate(*params) for name, *params in PLATES}


def envelope(age, peak, life):
    return peak * min(1, age / 150) * (1 - age / life) if 0 < age < life else 0


def check(images):
    # V4a: 91910433 source PNG alpha sums with 3898ac91's land timings, not its V5 replacement art.
    # Alpha-equivalent pixels before occlusion and overlap. No dependency on the retired files.
    def minimum(label, actual, floor):
        if not actual >= floor:
            raise ValueError(f"{label}: {actual:.4f} < {floor:.4f}")

    mass = {}
    for name, im in images.items():
        rgba = np.asarray(im)
        alpha = rgba[:, :, 3]
        if alpha[[0, -1], :].any() or alpha[:, [0, -1]].any():
            raise ValueError(f"{name}: alpha on the border")
        mass[name] = alpha.sum() / 255
        gray = (rgba[:, :, :3] @ [.2126, .7152, .0722]) / 255
        bottom = 4 * im.height // 5
        mean = np.average(gray, weights=alpha)
        base = np.average(gray[bottom:], weights=alpha[bottom:])
        minimum(name + " luma", mean, .79)
        minimum(name + " bottom luma", base, .65)
        print(f"{name:7} alpha={mass[name]:.2f} gray={mean:.4f} bottom={base:.4f}")
    minimum("Wake", mass["Wake"], 6913188 / 255)
    schedule = dict(banks())
    for label, events, floors in (
        ("land", schedule["land"], (142485.804, 205421.027, 135766.250)),
        ("boost", schedule["boost"], (24193.007, 49687.498, 30240.415)),
    ):
        for ms, floor in zip((200, 450, 1000), floors):
            value = sum(mass[key] * envelope(ms-delay, peak, life)
                        for key, _, _, peak, life, delay in events)
            print(f"{label} {ms} ms: {value:.2f} / {floor:.2f} = {value/floor:.4f}x")
            minimum(f"{label} {ms} ms", value, floor)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Validate the shipped mist PNGs without writing them")
    args = parser.parse_args()
    textures = MEDIA / "textures/MinidoracatTesla"
    if args.check:
        images = {}
        for name, width, height, *_ in PLATES:
            with Image.open(textures / f"RocketMist{name}.png") as im:
                if im.mode != "RGBA" or im.size != (width, height):
                    raise ValueError(f"{name}: expected {width}x{height} RGBA, got {im.size} {im.mode}")
                im.load()
                images[name] = im
        check(images)
    else:
        images = generate()
        check(images)
        for name, im in images.items():
            im.save(textures / f"RocketMist{name}.png")
