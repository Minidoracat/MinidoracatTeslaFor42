# -*- coding: utf-8 -*-
"""升級件（防護件 TeslaArmor、車用冰箱 TeslaFridge、六台車的架子 TeslaRoofRack／TeslaHitchRack）與車身件類型的腳本契約：
scripts/verify_local.py 會呼叫；單獨跑
`python scripts/upgrades_check.py`。每台車照 scripts/vehicle_parts.py 解析完範本與覆寫後檢查（references/upgrades.md）。

- 容器零件的 id 不是 fridge／freezer：容器類型就是零件 id，這兩個名字會被引擎當成家用冰箱、冷凍庫（ItemContainer.java:3872-3881）
- 兩個升級件十台車都有；install／uninstall 都有 test（沒有就裝不上、拆不下，BaseVehicle.java:8459-8478）；
  category 不是 door／bodywork（殭屍與近戰挑這兩類，空零件也挑，BaseVehicle.java:9596-9599）；mechanicRequireKey；
  沒有 skills（門檻只放在配方；有 skills 就有失敗機率，Vehicles.lua:1463-1485）
- TeslaFridge 與架子：capacity = 0（沒裝時打不開，BaseVehicle.java:8439-8453）、conditionAffectsCapacity = false、
  拆卸 requireEmpty；架子照 RACKS 表（卡 #146、#578）：哪台車、哪個零件、收哪些物品、容量、技工站位、金工等級，其他車沒有這兩個
  零件；itemType 等於那台車的物品、物品 MaxCapacity 等於表裡的容量；RACKS 的物品合起來等於 Upgrades.lua T.RoofRack.MODEL 的鍵集，
  每個物品的 model 照 model Armor 的規則；架子是那台車的最後一個零件（舊車的零件順序不變）；Cybertruck 三種物品除了
  Icon、DisplayName 與 Tooltip、三條配方除了產物都一樣；init 與拆裝 complete 照外觀顯示 model
- TeslaArmor 的車頂籃（卡 #578）：只有 BASKET_CARS 四台有 container，寫法同上、test 是 ContainerAccess.RoofBasket；十台的拆卸都要
  requireEmpty（車頂籃有東西時拆不下）；ArmorOuter 物品不寫 MaxCapacity（其他車的套件不能放東西，容量由 T.Armor.sync 給）
- TeslaArmor 與架子不是 setAllModelsVisible（引擎會把同一個零件的 model 全部打開，外觀由 Lua 決定）
- itemType 的物品都存在、ConditionMax = 100；TeslaArmor 的 itemType 等於 Upgrades.lua 的 T.Armor.SOAK 鍵集，SOAK 都是 100 的正倍數
  （一格車況是整數點）；兩個防護件各有一條 fixing（Require 只有它，Fixer、GlobalItem 的物品原版都有）；TeslaArmor 沒有
  repairMechanic（防護件只在拆下後修）
- TeslaArmor 的 model Armor（有外觀件）：十台都要在本車腳本寫，file 是本車的 <車>_Armor、那個 model 區塊的 mesh 是
  vehicles/<車>_Armor（不借別台的護桿）、fbx 存在、兩層 UV（vehiclewheel 著色器讀第二層，verify_mod 第 17 項同理）、
  texture 是共用色盤 Vehicles/MinidoracatTesla_Armor 且圖檔存在
- 每個升級件物品的 Icon 有對應的 textures/Item_<Icon>.png（不借原版圖示）
- 每個升級件一條配方、各產出 1 個，產物與技能門檻照方案（MetalWelding:3／MetalWelding:5／Electricity:4／架子照 RACKS）；本 MOD 每條
  craftRecipe 都列在 Recipes.lua 的 RECIPES（漏列的話專用伺服器上進度條跑完卻做不出東西）；Armor.lua 的 A.GUARDED
  含每個升級件（伺服器拆卸時查鑰匙）
- 車身件三型都能裝（卡 #145）：itemType 是原版車身件（座椅、引擎蓋、尾門、門、擋風玻璃、車窗）的零件，都要
  specificItem = false、itemType 列 1／2／3 號，且三個物品原版都有；同一台車每張座椅的 install、uninstall 表相同（卡 #153）
- Cybertruck 是商用型（mechanicType = 2），它和 Semi 的車身件拆裝要 Intermediate Mechanics；驅動電池（GasTank）
  仍是 Advanced Mechanics、Mechanics:7（卡 #146）
- MOD/ 沒有試做殘留（S0 的 ArmorTrial／FridgeTrial 等名稱與 TRIAL 註解）
- Charging.lua C.UPGRADE_LOOT 的戰利品清單名稱都在原版 ProceduralDistributions.lua（injectLoot 遇到不存在的名稱會靜默略過）；
  架子只列兩個：Cybertruck 的鋼管籃、其他車的 HitchRack（各款各列會各擲一次、各加一次殭屍密度加成，ItemPickerJava.java:1037、
  2108；同組的其他款由 C.rackLook 平均換出）

只靠本 repo 的檢查先跑（含十台車的 model Armor）；每台車的零件檢查（範本要用原版腳本解析）要原版腳本、戰利品清單名稱
要原版 ProceduralDistributions.lua，各自缺哪個就只 SKIP 那一段，其他檢查照常判定。車數不是 10 台就 FAIL（腳本搬家或
改名時不會一條都沒查卻通過）。
"""
import glob
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vehicle_parts as vp  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MEDIA = os.path.join(REPO, "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media")
UPGRADES = ("TeslaArmor", "TeslaFridge")   # every car
RACK_PARTS = ("TeslaRoofRack", "TeslaHitchRack")
TRUCK = "MinidoracatTesla_Cybertruck"
# car -> its rack: part, items (Base.MinidoracatTesla_<name>), capacity, area the mechanic stands in, Metal Welding level
RACKS = {TRUCK: ("TeslaRoofRack", ("RoofRack", "RoofRackDeck", "RoofRackBed"), "60", "SeatFrontLeft", 4),
         "MinidoracatTesla_ModelX": ("TeslaHitchRack", ("HitchRack",), "40", "TeslaHitch", 4),
         "MinidoracatTesla_Cybercab": ("TeslaRoofRack", ("RoofRackCybercab",), "40", "SeatFrontLeft", 4),
         "MinidoracatTesla_Roadster": ("TeslaRoofRack", ("RoofRackRoadster",), "20", "TruckBed", 3),
         "MinidoracatTesla_Roadster2": ("TeslaRoofRack", ("RoofRackRoadster2",), "20", "SeatFrontLeft", 3),
         "MinidoracatTesla_Semi": ("TeslaRoofRack", ("RoofRackSemi",), "60", "SeatFrontLeft", 4)}
RACK_ITEMS = {"Base.MinidoracatTesla_" + n: (cap, lv) for _, names, cap, _, lv in RACKS.values() for n in names}
truck_racks = ["Base.MinidoracatTesla_" + n for n in RACKS[TRUCK][1]]
BASKET_CARS = {"MinidoracatTesla_" + c for c in ("Model3", "ModelY", "ModelYL", "ModelS")}   # the Outer kit's roof basket holds 40
BODY = ("NormalCarSeat", "EngineDoor", "TrunkDoor", "Windshield", "RearWindshield", "FrontWindow", "RearWindow",
        "FrontCarDoor", "RearCarDoor")   # vanilla body part items, <name>1/2/3 per mechanic type (items/normal.txt)
# the vanilla family each body part id takes, so a front door listing rear doors fails (longest prefix wins: WindshieldRear
# before Windshield); the Roadster's SoftTop, Roadster Rocket's TeslaWing and the Cybertruck's TrunkTonneau take trunk lids
BODY_PART = {"DoorFront": "FrontCarDoor", "DoorRear": "RearCarDoor", "EngineDoor": "EngineDoor", "Seat": "NormalCarSeat",
             "TrunkDoor": "TrunkDoor", "TrunkTonneau": "TrunkDoor", "SoftTop": "TrunkDoor", "TeslaWing": "TrunkDoor",
             "WindowFront": "FrontWindow", "WindowRear": "RearWindow", "Windshield": "Windshield",
             "WindshieldRear": "RearWindshield"}


def body_family(pid):
    keys = [k for k in BODY_PART if pid.startswith(k)]
    return BODY_PART[max(keys, key=len)] if keys else None


COMMERCIAL = ("MinidoracatTesla_Cybertruck", "MinidoracatTesla_Semi")
RESIDUE = ("ArmorTrial", "ArmorS0", "FridgeTrial", "UpgTest", "UpgBox", "TRIAL")

items = {}
for p in glob.glob(os.path.join(MEDIA, "scripts", "items", "*.txt")):
    body = vp.strip_comments(open(p, encoding="utf-8").read())
    for m in re.finditer(r"\bitem\s+(\w+)\s*\{([^{}]*)\}", body):
        items["Base." + m[1]] = {k: v.strip() for k, v in re.findall(r"(\w+)\s*=\s*([^,\n]*)", m[2])}
lua = open(os.path.join(MEDIA, "lua/shared/MinidoracatTesla/Upgrades.lua"), encoding="utf-8").read()
kblock = re.search(r"\bA\.SOAK\s*=\s*\{(.*?)\n\}", lua, re.S)
armor_soak = {k: v.strip() for k, v in re.findall(r'\["([\w.]+)"\]\s*=\s*([^,]*)', kblock[1])} if kblock else {}   # up to the comma: a value may run on
rblock = re.search(r"\blocal R\s*=\s*\{\s*MODEL\s*=\s*\{(.*?)\}\s*\}", lua, re.S)   # T.RoofRack.MODEL: item -> model id
rack_model = dict(re.findall(r'\["([\w.]+)"\]\s*=\s*"(\w+)"', rblock[1])) if rblock else {}
models = {}
for p in glob.glob(os.path.join(MEDIA, "scripts", "models", "*.txt")):
    for m in re.finditer(r"\bmodel\s+(\w+)\s*\{([^{}]*)\}", vp.strip_comments(open(p, encoding="utf-8").read())):
        models[m[1]] = dict(re.findall(r"(\w+)\s*=\s*([^,\n]*)", m[2]))

bad = []
for base, _, files in os.walk(os.path.join(REPO, "MOD")):
    for name in files:
        if os.path.splitext(name)[1] not in (".lua", ".txt", ".json", ".xml"):
            continue
        path = os.path.join(base, name)
        text = open(path, encoding="utf-8", errors="replace").read()
        bad += [f"{os.path.relpath(path, REPO)}: 試做殘留 {w}" for w in RESIDUE if w in name or re.search(rf"\b{w}\b", text)]

KITS = {"MinidoracatTesla_MakeArmorInner": ("Base.MinidoracatTesla_ArmorInner", "MetalWelding:3"),
        "MinidoracatTesla_MakeArmorOuter": ("Base.MinidoracatTesla_ArmorOuter", "MetalWelding:5"),
        "MinidoracatTesla_MakeFridge": ("Base.MinidoracatTesla_Fridge", "Electricity:4"),
        **{"MinidoracatTesla_Make" + it.removeprefix("Base.MinidoracatTesla_"): (it, f"MetalWelding:{lv}")
           for it, (_, lv) in RACK_ITEMS.items()}}
if set(rack_model) != set(RACK_ITEMS):
    bad.append(f"Upgrades.lua T.RoofRack.MODEL 的物品要等於 RACKS 的（差 {sorted(set(rack_model) ^ set(RACK_ITEMS))}）")
for recipe, (item, _) in KITS.items():
    icon = items.get(item, {}).get("Icon", "")
    if not os.path.isfile(os.path.join(MEDIA, "textures", f"Item_{icon}.png")):
        bad.append(f"{item}: Icon {icon or '（沒有）'} 找不到 textures/Item_{icon}.png")
recipes = {}
for p in glob.glob(os.path.join(MEDIA, "scripts", "recipes", "*.txt")):
    for chunk in re.split(r"\bcraftRecipe\s+", vp.strip_comments(open(p, encoding="utf-8").read()))[1:]:
        name, body = re.match(r"(\w+)\s*\{(.*)", chunk, re.S).groups()
        out = re.search(r"\boutputs\s*\{([^{}]*)\}", body)
        skill = re.search(r"\bSkillRequired\s*=\s*([^,\n]*)", body)
        recipes[name] = (re.findall(r"\bitem\s+(\d+\s+[\w.]+)", out[1]) if out else [], skill[1].strip() if skill else "",
                         " ".join(re.sub(r"\boutputs\s*\{[^{}]*\}", "", body).split()).rstrip("} "))   # the last one runs on to the module's }
for recipe, (item, skill) in KITS.items():
    got = recipes.get(recipe)
    if not got or got[0] != [f"1 {item}"] or got[1] != skill:
        bad.append(f"配方 {recipe} 要產出 1 個 {item}、SkillRequired = {skill}（實際 {got and got[:2]}）")
if len({recipes.get(r, (0, 0, r))[2] for r, (it, _) in KITS.items() if it in truck_racks}) != 1:
    bad.append("Cybertruck 三種車頂架的配方除了產物要一樣（材料、工具、時間、學會條件）")
learn = open(os.path.join(MEDIA, "lua/server/MinidoracatTesla/Recipes.lua"), encoding="utf-8").read()
listed = re.search(r"\blocal RECIPES\s*=\s*\{(.*?)\}", learn, re.S)
listed = set(re.findall(r'"(\w+)"', listed[1])) if listed else set()
bad += [f"配方 {r} 沒列在 Recipes.lua 的 RECIPES" for r in sorted(set(recipes) - listed)]
armor_lua = open(os.path.join(MEDIA, "lua/server/MinidoracatTesla/Armor.lua"), encoding="utf-8").read()
guarded = re.search(r"\bA\.GUARDED\s*=\s*\{(.*?)\}", armor_lua)
guarded = set(re.findall(r"(\w+)\s*=\s*true", guarded[1])) if guarded else set()
bad += [f"Armor.lua A.GUARDED 沒有 {u}（伺服器拆卸不查鑰匙）" for u in (*UPGRADES, *RACK_PARTS) if u not in guarded]
if len({tuple(sorted((k, v) for k, v in items.get(it, {}).items() if k not in ("Icon", "DisplayName", "Tooltip"))) for it in truck_racks}) != 1:
    bad.append("Cybertruck 三種車頂架的物品除了 Icon、DisplayName、Tooltip 要一樣（重量、容量、車況…）")
if "MaxCapacity" in items.get("Base.MinidoracatTesla_ArmorOuter", {}):
    bad.append("Base.MinidoracatTesla_ArmorOuter 不寫 MaxCapacity（只有四台車的車頂籃能放，T.Armor.sync 在裝上時給）")
for it, (cap, _) in RACK_ITEMS.items():
    if items.get(it, {}).get("MaxCapacity") != cap:
        bad.append(f"{it} MaxCapacity 要 {cap}（{items.get(it, {}).get('MaxCapacity')}）")
fixes = {}   # Require item -> [(fixing name, its Require items, Fixer items, GlobalItem items)]
for p in glob.glob(os.path.join(MEDIA, "scripts", "**", "*.txt"), recursive=True):
    for m in re.finditer(r"\bfixing\s+(\w+)\s*\{([^{}]*)\}", vp.strip_comments(open(p, encoding="utf-8").read())):
        # every Require counts, each up to its comma (a value may run over lines): vanilla adds them all up (Fixing.java:39-49,98-103)
        reqs = [x.strip() for req in re.findall(r"\bRequire\s*=\s*([^,]*)", m[2]) for x in req.split(";") if x.strip()]
        fixers = re.findall(r"\bFixer\s*=\s*([\w.]+)", m[2])
        globals_ = re.findall(r"\bGlobalItem\s*=\s*([\w.]+)", m[2])
        for it in reqs:
            fixes.setdefault(it, []).append((m[1], reqs, fixers, globals_))
for it in armor_soak:
    got = fixes.get(it, [])
    if len(got) != 1:
        bad.append(f"{it} 要剛好一條 fixing（{[g[0] for g in got]}）")
    elif got[0][1] != [it] or not got[0][2] or not got[0][3]:
        name, reqs, fixers, globals_ = got[0]
        bad.append(f"fixing {name}：Require 只能有 {it}，Fixer、GlobalItem 都要有（Require {reqs}、Fixer {fixers}、GlobalItem {globals_}）")
bad += [f"Upgrades.lua T.Armor.SOAK {it} = {n} 不是 100 的正倍數" for it, n in armor_soak.items()
        if not re.fullmatch(r"[1-9]\d*", n) or int(n) % 100]

DISTS = os.path.join(os.path.dirname(vp.PZ), "lua", "server", "Items", "ProceduralDistributions.lua")
charging = open(os.path.join(MEDIA, "lua/server/MinidoracatTesla/Charging.lua"), encoding="utf-8").read()
loot = re.search(r"\bC\.UPGRADE_LOOT\s*=\s*\{(.*?)\n\}", charging, re.S)
loot_lists = set(re.findall(r"(\w+)\s*=\s*[\d.]+", loot[1])) if loot else set()
looks = re.search(r"\blocal RACK_LOOKS\s*=\s*\{(.*?)\n\}", charging, re.S)   # listed -> the rest of its group (C.rackLook)
looks = {k: re.findall(r'"([\w.]+)"', v) for k, v in re.findall(r'\["([\w.]+)"\]\s*=\s*\{([^}]*)\}', looks[1])} if looks else {}
listed_racks = {it for it in RACK_ITEMS if loot and f'["{it}"]' in loot[1]}
if listed_racks != set(looks):
    bad.append(f"C.UPGRADE_LOOT 列的架子要剛好是 RACK_LOOKS 的鍵（{sorted(listed_racks)}、{sorted(looks)}）")
groups = sorted(sorted([k, *v]) for k, v in looks.items())
if groups != sorted([sorted(truck_racks), sorted(set(RACK_ITEMS) - set(truck_racks))]):
    bad.append(f"Charging.lua RACK_LOOKS 要剛好兩組：Cybertruck 的三款、其他五台車的架子，每個物品各一次（{groups}）")
if not loot_lists:
    bad.append("Charging.lua 找不到 C.UPGRADE_LOOT 的清單名稱")

# local: each car's own script names its model Armor (the template has none: a model without a file throws)
CARS = 10   # Model Y / 3 / S / X / YL, Roadster, Cybertruck, Cybercab, Semi, Roadster Rocket (the Semi's trailers are separate scripts)
ARMOR_TEX = "Vehicles/MinidoracatTesla_Armor"
if not os.path.isfile(os.path.join(MEDIA, "textures", ARMOR_TEX + ".png")):
    bad.append(f"共用色盤 textures/{ARMOR_TEX}.png 不存在")
local = []
for path in sorted(glob.glob(os.path.join(REPO, vp.VEH, "*.txt"))):
    text = open(path, encoding="utf-8").read()
    bodies = vp.Registry([text])   # a car's body template sits in its own file (template vehicle MinidoracatTesla_Body_<Car>)
    for car, b in vp.car_blocks(text):
        if car.startswith("MinidoracatTesla_SemiTrailer"):
            continue
        local.append(car)
        # the car's script is its body template plus its paints (livery packs inherit the body): the body's blocks count
        own = [c for v in b["values"] if vp.kv(v)[0] == "template!" and vp.kv(v)[1] in bodies
               for c in bodies[vp.kv(v)[1]]["children"]] + b["children"]
        rack = RACKS.get(car, ("", ()))
        for pid, mid in (("TeslaArmor", "Armor"), *((rack[0], rack_model.get("Base.MinidoracatTesla_" + n)) for n in rack[1])):
            blocks = [c for c in own if c["type"] == "part" and c["id"] == pid]
            # the rack's own rules and its geometry are two blocks of one part (the geometry's comes last)
            model = next((c for p_ in blocks for c in p_["children"] if c["type"] == "model" and c["id"] == mid), None)
            f = dict(vp.kv(x) for x in model["values"]).get("file") if model else None
            m = models.get(f, {})
            mesh = m.get("mesh", "").strip()
            fbx = os.path.join(MEDIA, "models_X", mesh + ".fbx")
            if not f:
                bad.append(f"{car}: 本車腳本的 part {pid} 沒有 model {mid} 的 file")
            elif f != f"{car}_{mid}" or mesh != f"vehicles/{car}_{mid}":
                bad.append(f"{car}: {pid} model {mid} 要用本車的 {car}_{mid}（file {f}、mesh {mesh or '（沒有）'}）")
            elif not os.path.isfile(fbx):
                bad.append(f"{car}: {pid} model {mid} 的 fbx 不存在（{mesh}）")
            elif open(fbx, "rb").read().count(b"\x0eLayerElementUV") < 2:
                bad.append(f"{car}: {mesh}.fbx 不到兩層 UV")
            if f and m.get("texture", "").strip() != ARMOR_TEX:
                bad.append(f"{car}: model {f} 的 texture 要是共用色盤 {ARMOR_TEX}（{m.get('texture')}）")
if len(local) != CARS:
    bad.append(f"{vp.VEH} 讀到 {len(local)} 台車（要 {CARS} 台）")

skips, checked = [], 0
alltxt = [open(p, encoding="utf-8", errors="replace").read()
          for p in glob.glob(os.path.join(vp.PZ, "**", "*.txt"), recursive=True)]
vanilla = [t for t in alltxt if "template vehicle" in t]
vanilla_items = {m for t in alltxt for m in re.findall(r"^\s*item\s+(\w+)\s*$", t, re.M)}
if vanilla_items:
    bad += [f"fixing {name} 用的 {u} 原版沒有" for it in armor_soak for name, _, fixers, globals_ in fixes.get(it, [])
            for u in fixers + globals_ if u.removeprefix("Base.") not in vanilla_items]
else:
    skips.append("SKIP 防護件 fixing 的材料（找不到原版物品）")
if not vanilla:
    skips.append(f"SKIP 每台車的升級零件（找不到原版範本 {vp.PZ}）")
else:
    cars = vp.resolve({os.path.basename(p): open(p, encoding="utf-8").read()
                       for p in glob.glob(os.path.join(REPO, vp.VEH, "*.txt"))}, vanilla)
    for car, r in sorted(cars.items()):
        if car.startswith("MinidoracatTesla_SemiTrailer"):   # the Semi's trailers have their own scripts, not template Cab
            continue
        checked += 1
        parts = dict(r["parts"])
        bad += [f"{car}: 容器零件 {pid} 的 id 是 {pid.lower()}" for pid, p in parts.items()
                if "container" in p and pid.lower() in ("fridge", "freezer")]
        rack = RACKS.get(car, ("", (), "", "", 0))
        got = [pid for pid in RACK_PARTS if pid in parts]
        if got != ([rack[0]] if rack[0] else []):
            bad.append(f"{car}: 架子零件要是 {rack[0] or '沒有'}（{got}）")
        elif rack[0] and list(parts)[-1] != rack[0]:
            bad.append(f"{car}: {rack[0]} 要是最後一個零件（舊車的零件順序不變；最後是 {list(parts)[-1]}）")
        for pid in (*UPGRADES, *got):
            p = parts.get(pid)
            if not p:
                bad.append(f"{car}: 沒有 part {pid}")
                continue
            v, tabs = p["values"], p.get("tables", {})
            if v.get("category") in ("door", "bodywork"):
                bad.append(f"{car}: {pid} category = {v.get('category')}")
            if v.get("mechanicRequireKey") != "true":
                bad.append(f"{car}: {pid} 沒有 mechanicRequireKey = true")
            for t in ("install", "uninstall"):
                if not tabs.get(t, {}).get("test"):
                    bad.append(f"{car}: {pid} 的 {t} 表沒有 test")
                if "skills" in tabs.get(t, {}):
                    bad.append(f"{car}: {pid} 的 {t} 表有 skills")
            types = [x.strip() for x in v.get("itemType", "").split(";") if x.strip()]
            bad += [f"{car}: {pid} itemType {x} 沒有定義或 ConditionMax 不是 100" for x in types
                    if items.get(x, {}).get("ConditionMax") != "100"]
            if pid == "TeslaArmor" and set(types) != set(armor_soak):
                bad.append(f"{car}: TeslaArmor itemType {sorted(types)} 和 Upgrades.lua T.Armor.SOAK {sorted(armor_soak)} 不同")
            if pid == "TeslaArmor" and v.get("repairMechanic") == "true":
                bad.append(f"{car}: TeslaArmor 不能 repairMechanic（防護件拆下後才修）")
            if pid == "TeslaArmor":
                want = {"capacity": "0", "conditionAffectsCapacity": "false",
                        "test": "MinidoracatTesla.ContainerAccess.RoofBasket"} if car in BASKET_CARS else {}
                if p.get("container", {}) != want:
                    bad.append(f"{car}: TeslaArmor container 要是 {want or '沒有'}（{p.get('container')}）")
                if tabs.get("uninstall", {}).get("requireEmpty") != "true":
                    bad.append(f"{car}: TeslaArmor 拆卸沒有 requireEmpty = true")
            if pid in RACK_PARTS and (types != ["Base.MinidoracatTesla_" + n for n in rack[1]] or v.get("area") != rack[3]):
                bad.append(f"{car}: {pid} 的 itemType、area 要照 RACKS 的 {rack[1]}、{rack[3]}（{types}、{v.get('area')}）")
            if pid != "TeslaFridge" and v.get("setAllModelsVisible") != "false":
                bad.append(f"{car}: {pid} 要 setAllModelsVisible = false（{v.get('setAllModelsVisible')}）")
            if pid != "TeslaArmor":
                c = p.get("container", {})
                if c.get("capacity") != "0" or c.get("conditionAffectsCapacity") != "false":
                    bad.append(f"{car}: {pid} container 要 capacity = 0、conditionAffectsCapacity = false（{c}）")
                if tabs.get("uninstall", {}).get("requireEmpty") != "true":
                    bad.append(f"{car}: {pid} 拆卸沒有 requireEmpty = true")
                init = "MinidoracatTesla.Init." + pid.removeprefix("Tesla")   # zeroes what repair() fills
                if p.get("lua", {}).get("init") != init:
                    bad.append(f"{car}: {pid} 要 lua init = {init}（{p.get('lua')}）")
            if pid in RACK_PARTS:
                done = {t: tabs.get(t, {}).get("complete") for t in ("install", "uninstall")}
                if done != {"install": "MinidoracatTesla.InstallComplete.RoofRack",
                            "uninstall": "MinidoracatTesla.UninstallComplete.RoofRack"}:
                    bad.append(f"{car}: {pid} 拆裝 complete 要 Install／UninstallComplete.RoofRack（{done}）")
                test = ("MinidoracatTesla.InstallTest.HitchRack" if pid == "TeslaHitchRack"   # never with a trailer on
                        else "Vehicles.InstallTest.Default")
                if tabs.get("install", {}).get("test") != test:
                    bad.append(f"{car}: {pid} install test 要是 {test}")
        if car == TRUCK:   # a part's lua block replaces the whole block (VehicleScript LoadLuaFunctions)
            for pid in ("TruckBed", "GloveBox"):
                lua = parts.get(pid, {}).get("lua", {})
                if lua.get("init") != "MinidoracatTesla.Init.TruckCap" or lua.get("create") != "Vehicles.Create.Default":
                    bad.append(f"{car}: {pid} 要 lua create = Vehicles.Create.Default、init = MinidoracatTesla.Init.TruckCap（{lua}）")
        body = 0
        seats = {pid: {t: p.get("tables", {}).get(t) for t in ("install", "uninstall")}
                 for pid, p in parts.items() if body_family(pid) == BODY_PART["Seat"]}
        odd = [pid for pid, t in seats.items() if t != seats.get("SeatFrontLeft")]
        if odd:
            bad.append(f"{car}: {'、'.join(odd)} 的拆裝規則和 SeatFrontLeft 不同")
        for pid, p in parts.items():
            v, tabs = p["values"], p.get("tables", {})
            types = [x.strip() for x in v.get("itemType", "").split(";") if x.strip()]
            bases = {re.sub(r"\d$", "", x.removeprefix("Base.")) for x in types}
            fam = body_family(pid)
            if not fam:
                if bases & set(BODY):
                    bad.append(f"{car}: {pid} 用原版車身件 {sorted(bases)}，但零件 id 不在 BODY_PART 對照表")
                continue
            body += 1
            want = [f"Base.{fam}{n}" for n in (1, 2, 3)]
            raw = v.get("itemType", "")   # as the engine splits it: an empty entry (;;) or a space is a wrong list
            if v.get("specificItem") != "false" or raw != ";".join(want):
                bad.append(f"{car}: 車身件 {pid} 要 specificItem = false、itemType = {';'.join(want)}"
                           f"（specificItem {v.get('specificItem')}、itemType {raw}）")
            elif vanilla_items and not all(x.removeprefix("Base.") in vanilla_items for x in want):
                bad.append(f"{car}: 車身件 {pid} 的 {';'.join(want)} 原版沒有")
            if car in COMMERCIAL:
                rec = {t: tabs.get(t, {}).get("recipes") for t in ("install", "uninstall")}
                if set(rec.values()) != {"Intermediate Mechanics"}:
                    bad.append(f"{car}: 車身件 {pid} 拆裝要 Intermediate Mechanics（{rec}）")
        if body < 5:   # every car has at least two doors, two front windows and the windshield
            bad.append(f"{car}: 只認出 {body} 個車身件（itemType 讀不到？）")
        if car == TRUCK and r["scalars"].get("mechanicType") != "2":
            bad.append(f"{car}: mechanicType 要 2（{r['scalars'].get('mechanicType')}）")
        if car in COMMERCIAL:
            gt = parts.get("GasTank", {}).get("tables", {})
            for t in ("install", "uninstall"):
                if gt.get(t, {}).get("recipes") != "Advanced Mechanics" or "Mechanics:7" not in gt.get(t, {}).get("skills", ""):
                    bad.append(f"{car}: GasTank {t} 要 Advanced Mechanics、Mechanics:7（{gt.get(t)}）")
    if checked != CARS:
        bad.append(f"原版範本解析出 {checked} 台車（要 {CARS} 台）")
if os.path.isfile(DISTS):
    lists = set(re.findall(r"^\t(\w+)\s*=\s*\{", open(DISTS, encoding="utf-8", errors="replace").read(), re.M))
    bad += [f"C.UPGRADE_LOOT 的清單 {n} 不在原版 ProceduralDistributions.lua" for n in sorted(loot_lists - lists)]
else:
    skips.append(f"SKIP 戰利品清單名稱（找不到 {DISTS}）")
skipped = "；".join(skips)

if bad:
    print("升級件腳本契約不符：" + "；".join(bad) + (f"；{skipped}" if skipped else ""))
    sys.exit(1)
print(f"升級件腳本契約（本地 {len(local)} 台車、原版範本解析 {checked} 台、{len(loot_lists)} 張戰利品清單）"
      + (f"；{skipped}" if skipped else ""))
