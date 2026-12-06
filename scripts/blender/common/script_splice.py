"""Splice a car's generated geometry block into its vehicle script (pzveh.geometry; no Blender needed, so it can be
checked offline).

Two layouts:
- factory: one `vehicle <NAME>`; everything after the geometry marker line up to its closing brace is the block.
- body: `template vehicle MinidoracatTesla_Body_<Car>` (the marker and everything but the paints) followed by
  `vehicle <NAME> { template! = MinidoracatTesla_Body_<Car>, <skins> }` (livery packs inherit the body; tesla-dev
  references/two-seat.md "範本"). The block's skins go to the car, the rest after the marker in the body.
"""
import re

SKIN = re.compile(r"        skin\n        \{\n(?:            [^\n]*\n)*?        \}\n")


def splice(text, block, mark, name):
    head = text.index("\n", text.index(mark)) + 1
    tail = text.rindex("    }\n}")
    body = re.search(r"\n    template vehicle (MinidoracatTesla_Body_\w+)\s*\{\n", text)
    if not body:
        return text[:head] + block + text[tail:]
    car = re.search(r"\n    vehicle " + re.escape(name) + r"\s*\{\n        template! = " + body[1] + r",\n", text)
    if not (car and body.end() < head < car.start()):
        raise SystemExit(f"{name}.txt: the marker {mark!r} must be in template vehicle {body[1]}, followed by "
                         f"vehicle {name} {{ template! = {body[1]}, ... }}")
    close = text.rindex("\n    }\n", head, car.start()) + 1      # the body's closing brace
    return text[:head] + SKIN.sub("", block) + text[close:car.end()] + "".join(SKIN.findall(block)) + text[tail:]
