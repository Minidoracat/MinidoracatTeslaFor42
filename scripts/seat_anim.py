# /// script
# requires-python = ">=3.11"
# dependencies = ["numpy"]
# ///
"""Tesla seated poses from vanilla Bob_IdleDriving (the only player-vehicle idle clip, AnimSets/player-vehicle/idle/
default.xml), so a seated passenger fits the low Tesla cabins: head and caps under the roof, buttocks on the cushion,
back on the backrest, feet on the floor (models.md / seating.md "坐姿與車頂"; offline check scripts/blender/skf/
seat_head.py). Each pose is a list of rigid turns about model X (xanim.articulate, CLIPS): the front seats lean the
whole body back (Bip01 about the pelvis, the clip's origin), both lift the thighs at the hips and open the knees, so the
feet come up to the floor of a seat that sits lower than vanilla's chair pose. Each car gets its own copy of both,
lifted (DROP below), a car with a steering wheel a passenger copy of each with the hands on the thighs (PFRONT / PREAR,
from vanilla Bob_IdlePassenger), and the AnimSet nodes that pick them.

    uv run scripts/seat_anim.py           write the clips into MOD media/anims_X/Bob/ and the nodes into
                                          media/AnimSets/player-vehicle/idle|aim|actions|enter|exit|switchseat/
    uv run scripts/seat_anim.py --check   exit 1 when a shipped clip or node differs from a fresh build (after a game
                                          update, a seat change in cars/<car>.py) or a stale one is left over
                                          (scripts/verify_local.py runs it, so verify_mod.py and pre-commit do)

The clips go in anims_X/Bob: a MOD's own anims_X folders (not Bob / Kate / Zombie) are read only when the MOD also has a
common/media/anims_X (ModelManager.loadHumanAnimations returns early, ModelManager.java:1807-1823; this MOD has no
common folder), while Bob is read from the version folder by itself (loadModAnimations, ModelManager.java:1678-1699).
E2E tesla-seathead-1101d: from anims_X/MinidoracatTesla the node matched and played no clip (character in bind pose).
"""
import copy
import glob
import math
import os
import runpy
import sys
import tempfile
import xml.etree.ElementTree as ET

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "blender", "common"))
from xanim import REPARENT, articulate, pose, quat, read_anim, write_anim  # noqa: E402

PZ = "D:/SteamLibrary/steamapps/common/ProjectZomboid/media"
SRC = f"{PZ}/anims_X/Bob/Bob_IdleDriving.x"
# vanilla's passenger idle, played by nothing (vanilla draws no passengers): Bob_IdleDriving's frames with the hands on
# the thighs (only the UpperArm, Forearm, Hand, finger and Prop bones differ; static over keys 0 and 800)
PSRC = f"{PZ}/anims_X/Bob/Bob_IdlePassenger.x"
MEDIA = os.path.join(HERE, "..", "MOD", "MinidoracatTeslaFor42", "Contents", "mods", "MinidoracatTeslaFor42", "42",
                     "media")
OUT = os.path.join(MEDIA, "anims_X", "Bob")
NODES = os.path.join(MEDIA, "AnimSets", "player-vehicle")
# {pose: [(bone, deg)]}: front seats, rear rows (Model X's 2nd and 3rd rows too); seat_head.py poses the passengers
# from this table (posed())
CLIPS = {
    "MinidoracatTesla_IdleDrivingRecline": [("Bip01", 25.0), ("Bip01_L_Thigh", -10.0), ("Bip01_R_Thigh", -10.0)],
    "MinidoracatTesla_IdleDrivingRear": [("Bip01_L_Thigh", 30.0), ("Bip01_R_Thigh", 30.0),
                                         ("Bip01_L_Calf", -40.0), ("Bip01_R_Calf", -40.0)],
}
FRONT, REAR = "MinidoracatTesla_IdleDrivingRecline", "MinidoracatTesla_IdleDrivingRear"
# Passengers (issue #5, 2026-11-30: every seat held the steering wheel): Bob_IdlePassenger turned as the same seat's
# driving pose (its car's POSES too) less the arm turns, the forearms then laid on the thighs (lap()). Aiming keeps the
# driving clips: the hands come up to aim.
PFRONT, PREAR = "MinidoracatTesla_IdlePassengerRecline", "MinidoracatTesla_IdlePassengerRear"
PASSENGER = {PFRONT: FRONT, PREAR: REAR}
ARM = ("UpperArm", "Forearm", "Hand")
# model units per thigh length the hands' line falls towards the knee (lap()): the thigh thins, and a line level with
# the bone sank the hands 28-33 mm into the front seats' thighs and floated them 30 mm over the rear rows' (mesh-measured
# on both bodies, 2026-11-30); fitted over five poses to within 7 mm
TAPER = 0.053
# Seated passengers' depth (seating.md "乘客的深度"): a character's depth reference is the square depth at its own
# x, y, z (ModelSlotRenderData.java:126-128, 224-233), for a passenger its seat's x, y on the car's floor level
# (BaseVehicle.java:3488-3494, 1922-1927), against its model origin, the seat point (ModelSlotRenderData.java:322-327,
# 829-835; Model.java:214-226). With the seat point H over the physics ground the body drew E = H sin 30 - 0.042 grid
# farther than the car around it and the seats wrapped it. So every seat point sits DROP lower in the vehicle script
# (pzveh.geometry): the front ones SEAT_REF_H over the physics ground (E = 0; H = SEAT h + WHEEL_LIFT - PASSENGER_REF:
# the physics wheels touch 0.015 lower than the drawn ones and sag 0.063 at rest, E2E seat-head-sp physZ), the rear
# rows SEAT rear / third drop lower (E -0.01). Each car's copies of the clips lift the body by DROP (/ 1.5: the
# character's scale, Model.java:225), so it draws where it would at the old seat point. DROP differs per car (0.33-0.57
# grid), so the clips do too: one shared clip would leave E +-0.06.
# Vanilla's chair clips need no lift: Bob_SatChairOut (exit, played at the inside position until ISExitVehicle:perform
# moves the character out) and Bob_SatChairIn (switch seat at the old seat; enter at the outside position,
# BaseVehicle.enter :2510) have their origin at the feet, the seated pelvis 0.315 above it, so around the lowered seat
# point they sit within 0.03 grid of the lifted idle (around the old one they rose 0.47 through the roof).
PASSENGER_REF, SEAT_REF_H, CHAR_SCALE = 0.078, 0.084, 1.5
CARS = os.path.join(HERE, "blender", "skf", "cars")


def seat_drop(cfg):
    """grid: how much lower every seat point of the car `cfg` (a cars/<car>.py CAR) sits in the vehicle script"""
    return cfg["SEAT"]["h"] + cfg["WHEEL_LIFT"] - PASSENGER_REF - SEAT_REF_H


# {LIFTS clip: [(bone, deg)]}: a car's own turns in place of CLIPS' (cars/<car>.py SEAT_POSE {"front"|"rear": turns},
# a cabin the shared pose does not fit: the Roadster's low roof and floor)
POSES = {}
# cars with a steering wheel (cars/<car>.py DASH wheel): their passengers get PFRONT / PREAR. The Cybercab has none and
# its front pose already rests both front seats' hands on the thighs (cybercab.py SEAT_POSE)
WHEEL = set()


def drops():
    """{car model name (vehicle script name after MinidoracatTesla_ = Core.lua Specs model): DROP grid}; fills POSES"""
    out = {}
    for p in sorted(glob.glob(os.path.join(CARS, "*.py"))):
        cfg = runpy.run_path(p)["CAR"]
        car = cfg["NAME"].split("_", 1)[1]
        out[car] = seat_drop(cfg)
        POSES.update({f"{dict(front=FRONT, rear=REAR)[k]}_{car}": t for k, t in cfg.get("SEAT_POSE", {}).items()})
        if cfg["DASH"]["wheel"] is not None:
            WHEEL.add(car)
    return out


DROPS = drops()
# {clip: (CLIPS pose it copies, lift in model units)}: <pose>_<model> per car
LIFTS = {f"{c}_{car}": (c, d / CHAR_SCALE) for car, d in DROPS.items()
         for c in (FRONT, REAR, *((PFRONT, PREAR) if car in WHEEL else ()))}


def idle_clips(car):
    """(the driver's, the front passenger's, the rear rows') idle clip of `car`"""
    return tuple(f"{c}_{car}" for c in ((FRONT, PFRONT, PREAR) if car in WHEEL else (FRONT, FRONT, REAR)))


# AnimSet nodes ({car: {folder: [(node, clip, condition variable, ConditionPriority)]}}): the driver's node (3) is
# checked before the front seats' (2), and that before the rear rows' (1), each also matching the seats above it; the
# first match wins (AnimNode.java:358-370, AnimState.java:40-53). Vanilla's idle/default.xml and aim nodes have no
# conditions and priority 0. In a car "aim" follows the aim key even with the window shut (IsoPlayer.java:4412-4446)
# and vanilla's aim nodes play standing clips (aim_default.xml: Bob_IdleAim1Hand, no bone mask): the aim nodes keep the
# seated driving clip. Driving, steering, the horn, a door opened from the seat and sleeping stay in idle (the
# player-vehicle actiongroup has no other state for them). The variables are set by client/MinidoracatTesla/SeatPose.lua.
NODE_KINDS = {car: {"idle": [*([("idle_drive", drive, "MinidoracatTeslaDriver", 3)] if drive != front else []),
                             ("idle_recline", front, "MinidoracatTeslaRecline", 2),
                             ("idle_rear", rear, "MinidoracatTeslaSeated", 1)],
                    "aim": [("aim_recline", f"{FRONT}_{car}", "MinidoracatTeslaRecline", 2),
                            ("aim_seated", f"{REAR}_{car}", "MinidoracatTeslaSeated", 1)]}
              for car in DROPS for drive, front, rear in [idle_clips(car)]}
SEATS = {"MinidoracatTeslaDriver": "driver's seat", "MinidoracatTeslaRecline": "front seats",
         "MinidoracatTeslaSeated": "rear rows"}


def node_xml(folder, node, clip, var, prio, car):
    """one player-vehicle node, written out in full (no x_extends: family pitfalls.md, Linux servers)"""
    aim = folder == "aim"
    lines = [
        '<?xml version="1.0" encoding="utf-8"?>',
        f"<!-- Written by scripts/seat_anim.py (NODE_KINDS): {car}, {SEATS[var]}. -->",
        "<animNode>",
        f"\t<m_Name>MinidoracatTesla_{node}_{car}</m_Name>",
        *(["\t<m_Priority>4</m_Priority>"] if aim else []),
        f"\t<m_ConditionPriority>{prio}</m_ConditionPriority>",
        f"\t<m_AnimName>{clip}</m_AnimName>",
        f"\t<m_BlendTime>{'0.30' if aim else '0.20'}</m_BlendTime>",
        "\t<m_SpeedScale>0.80</m_SpeedScale>",
        *(["\t<m_SyncTrackingEnabled>false</m_SyncTrackingEnabled>"] if aim else []),
        "\t<m_Conditions>", f"\t\t<m_Name>{var}</m_Name>", "\t\t<m_Type>BOOL</m_Type>", "\t\t<m_Value>true</m_Value>",
        "\t</m_Conditions>",
        "\t<m_Conditions>", "\t\t<m_Name>MinidoracatTeslaCar</m_Name>", "\t\t<m_Type>STRING</m_Type>",
        f"\t\t<m_Value>{car}</m_Value>", "\t</m_Conditions>",
        "</animNode>", ""]
    return "\r\n".join(lines)


# Seated versions of vanilla's whole-body action nodes (seating.md "坐著做動作"). player-vehicle "actions" is a substate:
# it plays on a sub layer over idle / aim (actiongroups/player-vehicle/actions/actions.xml isSubState, idle/to_actions.xml
# asSubstate) and its clip only drives the bones of the node's m_SubStateBoneWeights (AnimationPlayer.java:433-440,
# 1212-1263). A node naming the skeleton root Dummy01 (descendants included) drives the whole body, root included, so
# the standing clip plays at the seat point: legs and hips through the cabin floor with the lowered seat points
# (E2E tesla-seatacts-1102-after2, BandageLeftLeg head 0.25-0.36 grid under the idle), through the roof before them.
# Every such node (after x_extends) gets a copy that adds MinidoracatTeslaSeated and a higher m_ConditionPriority: a
# state's nodes are kept sorted by priority, then condition count (AnimState.addNode, AnimState.java:90-105), and the
# first match wins over every lower one (AnimState.java:40-53, AnimNode.compareSelectionConditions :358-370). The copy
# keeps the clip, events and speeds and drops the weights: the engine then masks the clip to the upper body
# (Bip01_Spine1 0.5 and Neck, BackPack, Prop1, Prop2 with their children, AnimNode.java:249-255), and the hips, legs and
# root stay on the MOD's lifted seated clip.
VANILLA_ACTIONS = f"{PZ}/AnimSets/player-vehicle/actions"


def _text_only(el):
    return len(el) == 0 and bool((el.text or "").strip())


def _resolve(child, parent):
    """PZXmlUtil.resolve (PZXmlUtil.java:124-183, TagTable :365-445): the child overrides; an element matches the
    parent's by x_name, or else by tag and index among that tag; a text-only element replaces; others merge"""
    if _text_only(child):
        return copy.deepcopy(child)
    out = ET.Element(child.tag, {**parent.attrib, **child.attrib})
    table = []                                   # [tag, name, index, element]
    for el in parent:
        table.append([el.tag, el.get("x_name", ""), sum(t[0] == el.tag for t in table), copy.deepcopy(el)])
    seen = {}
    for el in child:
        name, idx = el.get("x_name", ""), seen.get(el.tag, 0)
        seen[el.tag] = idx + 1
        hit = next((t for t in table if t[0] == el.tag and (t[1] == name if name else t[2] == idx)), None)
        if hit:
            hit[3] = _resolve(el, hit[3])
        else:
            table.append([el.tag, name, idx, copy.deepcopy(el)])
    out.extend(t[3] for t in table)
    return out


def expanded(path):
    """a vanilla node file with its x_extends chain resolved (PZXmlUtil.parseXml, PZXmlUtil.java:50-72)"""
    root = ET.parse(path).getroot()
    ext = root.get("x_extends")
    return _resolve(root, expanded(os.path.join(os.path.dirname(path), ext))) if ext else root


def seated_action_nodes():
    """{path: xml text}: a seated copy of every vanilla actions node whose weights include Dummy01"""
    out = {}
    for path in sorted(glob.glob(os.path.join(VANILLA_ACTIONS, "*.xml"))):
        node = expanded(path)
        if not any(w.findtext("boneName") == "Dummy01" for w in node.findall("m_SubStateBoneWeights")):
            continue
        assert all(c.findtext("m_Type") != "OR" for c in node.findall("m_Conditions")), f"{path}: OR conditions"
        name = node.findtext("m_Name")
        node.attrib.pop("x_extends", None)
        for w in node.findall("m_SubStateBoneWeights"):
            node.remove(w)
        node.find("m_Name").text = f"MinidoracatTesla_seated_{name}"
        prio = node.find("m_ConditionPriority")
        if prio is None:
            prio = ET.Element("m_ConditionPriority")
            node.insert(list(node).index(node.find("m_Name")) + 1, prio)
        prio.text = str(int(prio.text or 0) + 1)
        cond = ET.SubElement(node, "m_Conditions")
        for tag, text in (("m_Name", "MinidoracatTeslaSeated"), ("m_Type", "BOOL"), ("m_Value", "true")):
            ET.SubElement(cond, tag).text = text
        ET.indent(node, "\t")
        body = ET.tostring(node, encoding="unicode")
        text = "\r\n".join(['<?xml version="1.0" encoding="utf-8"?>',
                            f"<!-- Written by scripts/seat_anim.py (seated_action_nodes) from vanilla actions/"
                            f"{os.path.basename(path)}. -->", *body.split("\n"), ""])
        out[os.path.join(NODES, "actions", f"MinidoracatTesla_seated_{name}.xml")] = text
    return out


CLIMB_VANILLA = "1.60"
CLIMB_SPEED = "2.40"
CLIMB_STATES = (("enter", "MinidoracatTeslaClimb"), ("exit", "MinidoracatTeslaSeated"),
                ("switchseat", "MinidoracatTeslaSeated"))


def climb_nodes():
    """{path: xml text}: faster enter / exit / switchseat nodes gated on a Tesla condition variable"""
    out = {}
    for state, var in CLIMB_STATES:
        path = os.path.join(PZ, "AnimSets", "player-vehicle", state, "default.xml")
        node = expanded(path)
        node.attrib.pop("x_extends", None)
        speed = node.find("m_SpeedScale")
        assert speed is not None and speed.text == CLIMB_VANILLA, f"{path}: m_SpeedScale {speed and speed.text}"
        speed.text = CLIMB_SPEED
        name_el = node.find("m_Name")
        name_el.text = f"MinidoracatTesla_{state}"
        prio = node.find("m_ConditionPriority")
        if prio is None:
            prio = ET.Element("m_ConditionPriority")
            node.insert(list(node).index(name_el) + 1, prio)
        prio.text = "1"
        cond = ET.SubElement(node, "m_Conditions")
        for tag, text in (("m_Name", var), ("m_Type", "BOOL"), ("m_Value", "true")):
            ET.SubElement(cond, tag).text = text
        ET.indent(node, "\t")
        body = ET.tostring(node, encoding="unicode")
        text = "\r\n".join(['<?xml version="1.0" encoding="utf-8"?>',
                            f"<!-- Written by scripts/seat_anim.py (climb_nodes) from vanilla {state}/default.xml. -->",
                            *body.split("\n"), ""])
        out[os.path.join(NODES, state, f"MinidoracatTesla_{state}.xml")] = text
    return out


def nodes():
    """{path: xml text} of every node"""
    return {**{os.path.join(NODES, folder, f"MinidoracatTesla_{node}_{car}.xml"): node_xml(folder, node, clip, var, prio, car)
               for car, kinds in NODE_KINDS.items() for folder, ks in kinds.items() for node, clip, var, prio in ks},
            **seated_action_nodes(),
            **climb_nodes()}


def source(clip):
    """the vanilla clip `clip` (CLIPS or LIFTS) is made from"""
    return PSRC if LIFTS.get(clip, (clip, 0.0))[0] in PASSENGER else SRC


def _thigh(M, s):
    """side `s`'s thigh in the YZ plane: hip, unit vector to the knee, unit normal up off it, length"""
    a = M[f"Bip01_{s}_Thigh"][3, 1:3]
    v = M[f"Bip01_{s}_Calf"][3, 1:3] - a
    L = np.linalg.norm(v)
    u = v / L
    n = np.array([-u[1], u[0]])
    return a, u, (n if n[0] > 0 else -n), L


def lap(G0, G):
    """[(Bip01_<s>_Forearm, deg)]: each forearm turned about its elbow (the upper arm left where the body's turns put it)
    so the hand rests on its thigh as in G0 (Bob_IdlePassenger): on the line through G0's hand point (its height over the
    thigh bone, its share of the thigh's length) that falls TAPER per thigh length towards the knee, the crossing nearer
    that point. In the YZ plane: the turns are about model X. The wrist stays: turned with the thigh it sank the hand
    deeper in three poses of four (mesh-measured)."""
    out = []
    for s in "LR":
        a, u, n, L = _thigh(G0, s)
        h = G0[f"Bip01_{s}_Hand"][3, 1:3] - a
        d, t = h @ n, h @ u / L
        a, u, n, L = _thigh(G, s)
        w = u * L - n * TAPER
        w /= np.linalg.norm(w)
        e = G[f"Bip01_{s}_Forearm"][3, 1:3]
        r = G[f"Bip01_{s}_Hand"][3, 1:3] - e
        q = a + u * t * L + n * d - e
        B, C = q @ w, q @ q - r @ r
        assert B * B >= C, f"Bip01_{s}_Hand cannot reach its thigh"
        p = q + w * min((-B + k * math.sqrt(B * B - C) for k in (1, -1)), key=abs)
        along = (e + p - a) @ u / L
        assert 0.15 < along < 0.8, f"Bip01_{s}_Hand {along:.2f} along its thigh"   # seat-head-sp HANDS: t 0.1-0.8
        deg = math.degrees(math.atan2(p[1], p[0]) - math.atan2(r[1], r[0]))
        out.append((f"Bip01_{s}_Forearm", (deg + 180) % 360 - 180))
    return out


def turns(bones, G, clip):
    """[(bone, deg)] that make `clip` from G, its source clip's pose: CLIPS' (a car's POSES'); a passenger clip's are the
    same seat's driving turns less the arm ones, then lap()'s"""
    base = LIFTS.get(clip, (clip, 0.0))[0]
    if base not in PASSENGER:
        return POSES.get(clip, CLIPS[base])
    body = [x for x in turns(bones, G, PASSENGER[base] + clip[len(base):]) if not x[0].endswith(ARM)]
    return body + lap(G, articulate(bones, G, body))


def posed(bones, G, clip):
    """pose() matrices of `clip` (CLIPS or LIFTS) from its source clip's (source()): its turns(), then a LIFTS clip
    moves Bip01 and everything under it up (model +Y) by its lift"""
    up = LIFTS.get(clip, (clip, 0.0))[1]
    G = articulate(bones, G, turns(bones, G, clip))
    if up:
        parent = dict(bones)
        for b, _ in bones:
            a = b
            while a and a != "Bip01":
                a = parent[a]
            if a:
                G[b] = G[b].copy()
                G[b][3, 1] += up
    return G


def build(name, dst):
    src = source(name)
    anim = read_anim(src)
    bones, parent = anim[0], dict(anim[0])
    up = LIFTS.get(name, (name, 0.0))[1]
    rot, pos = {}, {}
    G0 = pose(anim)
    edited = list(dict.fromkeys(b for b, _ in turns(bones, G0, name)))
    G1 = posed(bones, G0, name)
    # an item bone a turn carried (REPARENT): its local is to its .x parent Bip01, so both its keys change
    items = [b for b in REPARENT if not np.allclose(G1[b] @ np.linalg.inv(G1[parent[b]]), G0[b] @ np.linalg.inv(G0[parent[b]]))]

    def local(b, tick):
        G = posed(bones, pose(anim, tick), name)
        return G[b] @ np.linalg.inv(G[parent[b]])

    for b in edited + items:
        rot[b] = [quat(local(b, t)[:3, :3]) for t in anim[1][b]["R"][0]]
    for b in items:
        pos[b] = [local(b, t)[3, :3] for t in anim[1][b]["T"][0]]
    if up:   # Bip01's own position keys (its parent Dummy01 turns model space: local = G[Bip01] @ inv(G[Dummy01]))
        pos["Bip01"] = [(posed(bones, pose(anim, t), name)["Bip01"] @ np.linalg.inv(pose(anim, t)["Dummy01"]))[3, :3]
                        for t in anim[1]["Bip01"]["T"][0]]
    write_anim(src, dst, name, rot, pos)
    # self-check: at every key of an edited bone the written clip poses the skeleton as posed() does, and every hand
    # holds its item as the source clip does
    new = read_anim(dst)
    for b in [*rot, *pos]:
        for tick in anim[1][b]["R" if b in rot else "T"][0]:
            want, got, was = posed(bones, pose(anim, tick), name), pose(new, tick), pose(anim, tick)
            bad = max(np.abs(got[x] - want[x]).max() for x, _ in bones)
            assert bad < 1e-4, f"{name} tick {tick}: posed bones off by {bad}"
            for i, h in REPARENT.items():
                grip = np.abs(got[i] @ np.linalg.inv(got[h]) - was[i] @ np.linalg.inv(was[h])).max()
                assert grip < 1e-4, f"{name} tick {tick}: {i} off its hand by {grip}"


def main():
    check = "--check" in sys.argv
    want = {os.path.normpath(os.path.join(OUT, name + ".x")): name for name in LIFTS}
    xml = {os.path.normpath(p): t for p, t in nodes().items()}
    have = {os.path.normpath(p) for p in glob.glob(os.path.join(OUT, "MinidoracatTesla_*.x"))
            + glob.glob(os.path.join(NODES, "*", "MinidoracatTesla_*.xml"))}
    old = sorted(have - set(want) - set(xml))     # a renamed or dropped car's, the shared clips before per-car ones
    stale = list(old)
    with tempfile.TemporaryDirectory() as d:
        for out, name in want.items():
            tmp = os.path.join(d, name + ".x")
            build(name, tmp if check else out)
            if check and (not os.path.exists(out) or open(tmp, "rb").read() != open(out, "rb").read()):
                stale.append(out)
    for out, text in xml.items():
        same = os.path.exists(out) and open(out, encoding="utf-8").read().replace("\r\n", "\n") == text.replace("\r\n", "\n")
        if check and not same:
            stale.append(out)
        elif not check:
            os.makedirs(os.path.dirname(out), exist_ok=True)
            open(out, "w", encoding="utf-8", newline="").write(text)
    if check:
        print("seat_anim: " + (f"{stale} differ from a fresh build or are left over: run without --check" if stale
                               else f"up to date ({len(want)} clips, {len(xml)} nodes)"))
        sys.exit(1 if stale else 0)
    for p in old:
        os.remove(p)
    print(f"seat_anim: wrote {len(want)} clips, {len(xml)} nodes; removed {len(old)}:",
          " ".join(os.path.basename(p) for p in old))


if __name__ == "__main__":
    main()
