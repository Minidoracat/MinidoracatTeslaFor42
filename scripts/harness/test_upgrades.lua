-- Upgrades.lua (references/upgrades.md): which parts the protection kits shield, what each kit can still soak up, the bull bar's
-- visibility with the glass drawn after it, the fridge's zeroed content amount and its state dropped on removal,
-- the roof rack's two looks (one model shown, the fitted item's), and the server hooks called only when they exist.
-- The part and item contract is scripts/upgrades_check.py.
local check = H.check
local T = MinidoracatTesla
H.require("MinidoracatTesla/Upgrades")
local A, F = T.Armor, T.Fridge

-- o.init: the part's script init (getLuaFunction); the livery parts default to this MOD's, false for none
local INIT = { TeslaPushBar = "MinidoracatTesla.Init.PushBar", TeslaTaxiSign = "MinidoracatTesla.Init.TaxiSign",
    lightbar = "MinidoracatTesla.Init.Lightbar" }
local function part(id, o)
    o = o or {}
    local p = { id = id, cat = o.cat, item = o.item, window = o.window, light = o.light, cond = 100, md = {}, shown = {}, log = {} }
    local script = { getModelById = function(_, m) return m == "Raised" and o.raised and {} or nil end }
    local init = o.init == nil and INIT[id] or o.init or nil
    function p:getScriptPart() return script end
    function p:getLuaFunction(name) return name == "init" and init or nil end
    function p:getId() return self.id end
    function p:getCategory() return self.cat end
    function p:getWindow() return self.window end
    function p:getLight() return self.light end
    function p:getInventoryItem() return self.item end
    function p:getCondition() return self.cond end
    function p:getModData() return self.md end
    function p:setModelVisible(m, b) self.shown[m] = b; self.log[#self.log + 1] = m .. "=" .. tostring(b) end
    function p:setContainerContentAmount(v) self.content = v end
    return p
end
local function item(full)
    local it = { full = full, cap = 12 }
    function it:getFullType() return self.full end
    function it:setItemCapacity(c) self.cap = c end
    return it
end
local function car(parts)
    local v = { parts = {}, tx = 0 }
    for _, p in ipairs(parts) do v.parts[p.id] = p end
    function v:getPartById(id) return self.parts[id] end
    function v:transmitPartModData() self.tx = self.tx + 1 end
    return v
end

H.section("Upgrades: armor")
local shielded = { part("DoorFrontLeft", { cat = "door" }), part("EngineDoor", { cat = "bodywork" }),
    part("WindowFrontLeft", { window = {} }), part("HeadlightLeft", { light = {} }), part("Engine"), part("GasTank") }
local bare = { part("TireFrontLeft", { cat = "tire" }), part("BrakeFrontLeft", { cat = "brakes" }),
    part("SeatFrontLeft", { cat = "seat" }), part("TeslaArmor", { cat = "upgrade" }) }
local okIn, okOut = true, true
for _, p in ipairs(shielded) do okIn = okIn and A.covers(p) end
for _, p in ipairs(bare) do okOut = okOut and not A.covers(p) end
check(okIn and okOut, "covers: door / bodywork, windows, lights, Engine, GasTank; not tyres, brakes, seats or itself")

local glass, armor = part("CabinGlass"), part("TeslaArmor")
local v = car({ glass, armor })
check(A.pool(v) == nil and A.pool(car({})) == nil, "no kit (or no part): no pool")
armor.item = item("Base.MinidoracatTesla_ArmorInner")
local pts, kp, size = A.pool(v)
check(pts == 600 and kp == armor and size == 600, "Inner kit at 100 %: 600 points, its part, its size")
armor.cond = 25
check(A.pool(v) == 150, "Inner at 25 %: 150 points left")
armor.cond = 0
check(A.pool(v) == nil, "a spent kit (0 %): no pool")
armor.cond = 100
local tracked, untracked = 0, 0
A.track, A.untrack = function() tracked = tracked + 1 end, function() untracked = untracked + 1 end
T.Init.Armor(v, armor)
check(armor.shown.Armor == false and #glass.log == 0 and tracked == 1, "Inner fitted: no bull bar, glass untouched, tracked")
armor.item = item("Base.MinidoracatTesla_ArmorOuter")
T.Init.Armor(v, armor)
check(A.pool(v) == 1200 and armor.shown.Armor == true and table.concat(glass.log, ",") == "Glass=false,Glass=true" and tracked == 2,
    "Outer fitted: 1200 points, bull bar shown, glass drawn after it, tracked")
T.InstallComplete.Armor(v, armor)
check(armor.shown.Armor == true and tracked == 3, "install complete: bull bar shown, tracked")
armor.item = nil
T.UninstallComplete.Armor(v, armor)
check(armor.shown.Armor == false and untracked == 1, "uninstall complete (item already gone): bull bar hidden, untracked")
A.track, A.untrack = nil, nil
armor.item = item("Base.MinidoracatTesla_ArmorOuter")
T.Init.Armor(v, armor)
check(armor.shown.Armor == true, "no server hooks (a client): init still syncs the bull bar")

H.section("Upgrades: a livery car's push bar gives way to the bull bar")
-- part TeslaPushBar (MinidoracatTesla_PushBar.txt): no item, model PushBar shown unless the Outer kit's bull bar is
local glassP, armorP, bar = part("CabinGlass"), part("TeslaArmor"), part("TeslaPushBar")
local pbv = car({ glassP, armorP, bar })
T.Init.PushBar(pbv, bar)
check(bar.shown.PushBar == true and armorP.shown.Armor == nil and table.concat(glassP.log, ",") == "Glass=false,Glass=true",
    "Init.PushBar, no kit: push bar shown (the bull bar is the kit's own init), the glass drawn after it")
armorP.item = item("Base.MinidoracatTesla_ArmorInner")
T.Init.PushBar(pbv, bar)
T.Init.Armor(pbv, armorP)
check(bar.shown.PushBar == true and armorP.shown.Armor == false, "Inner kit (no look): the push bar stays")
armorP.item = item("Base.MinidoracatTesla_ArmorOuter")
T.Init.PushBar(pbv, bar)
check(bar.shown.PushBar == false, "Outer kit, the push bar's init: push bar hidden")
bar.shown.PushBar = nil
T.Init.Armor(pbv, armorP)
check(bar.shown.PushBar == false, "Outer kit, the kit's init (either order on load): push bar hidden")
local after = {}
local savedAfter = T.Liftgate.glassAfter
T.Liftgate.glassAfter = function(veh, parts) after[#after + 1] = { veh, parts } end
armorP.item = nil
T.UninstallComplete.Armor(pbv, armorP)
check(bar.shown.PushBar == true and armorP.shown.Armor == false and #after == 1 and after[1][1] == pbv
    and #after[1][2] == 1 and after[1][2][1] == armorP,
    "Outer taken off: push bar shown again, glassAfter with the kit's part (the clients wait until its item is gone)")
armorP.item = item("Base.MinidoracatTesla_ArmorOuter")
T.InstallComplete.Armor(pbv, armorP)
check(bar.shown.PushBar == false and armorP.shown.Armor == true, "Outer fitted: push bar hidden, bull bar shown")
armor.item = nil
T.UninstallComplete.Armor(v, armor)
check(#after == 1, "a car without a push bar: a kit taken off calls no glassAfter")
T.Liftgate.glassAfter = savedAfter
local lone = part("TeslaPushBar")
T.Init.PushBar(car({ lone }), lone)
check(lone.shown.PushBar == true, "no TeslaArmor part at all: push bar shown")

H.section("Upgrades: a livery car's taxi sign and light bar move up onto the Outer kit's roof basket")
-- part TeslaTaxiSign / lightbar with a model Raised (MinidoracatTesla_TaxiSign.txt; MinidoracatTesla_Lightbar.txt on
-- Model 3 / Y / YL / S): Default without the Outer kit, Raised with it
local glassT, armorT, sign = part("CabinGlass"), part("TeslaArmor"), part("TeslaTaxiSign", { raised = true })
local tv = car({ glassT, armorT, sign })
T.Init.TaxiSign(tv, sign)
check(sign.shown.Default == true and sign.shown.Raised == false and table.concat(glassT.log, ",") == "Glass=false,Glass=true",
    "Init.TaxiSign, no kit: Default shown, Raised hidden, the glass drawn after it")
armorT.item = item("Base.MinidoracatTesla_ArmorInner")
T.Init.Armor(tv, armorT)
check(sign.shown.Default == true and sign.shown.Raised == false, "Inner kit (no basket): the sign stays down")
armorT.item = item("Base.MinidoracatTesla_ArmorOuter")
T.InstallComplete.Armor(tv, armorT)
check(sign.shown.Default == false and sign.shown.Raised == true and armorT.shown.Armor == true, "Outer fitted: the sign up on the basket")
sign.shown = {}
T.Init.TaxiSign(tv, sign)
check(sign.shown.Default == false and sign.shown.Raised == true, "Outer kit, the sign's init on load: up")
after = {}
T.Liftgate.glassAfter = function(veh, parts) after[#after + 1] = { veh, parts } end
armorT.item = nil
T.UninstallComplete.Armor(tv, armorT)
check(sign.shown.Default == true and sign.shown.Raised == false and #after == 1 and after[1][2][1] == armorT,
    "Outer taken off: the sign back down, glassAfter with the kit's part")
local up, flat, armorL = part("lightbar", { raised = true }), part("lightbar"), part("TeslaArmor")
local upv, flatv = car({ part("TeslaArmor", { item = item("Base.MinidoracatTesla_ArmorOuter") }), up }), car({ armorL, flat })
T.Init.Lightbar(upv, up)
check(up.shown.Default == false and up.shown.Raised == true, "light bar with a Raised mount, Outer kit on load: up on the basket")
T.Init.Lightbar(flatv, flat)
armorL.item = item("Base.MinidoracatTesla_ArmorOuter")
T.InstallComplete.Armor(flatv, armorL)
check(flat.shown.Default == true and flat.shown.Raised == nil and #after == 1,
    "light bar without one (no basket there): stays shown with the Outer kit, nothing else toggled")
armorL.item = nil
T.UninstallComplete.Armor(flatv, armorL)
check(flat.shown.Default == true and #after == 2, "its kit taken off: still shown, the glass last again (glassAfter)")
local own, armorO = part("lightbar", { init = false }), part("TeslaArmor")
local ownv = car({ armorO, own })
armorO.item = item("Base.MinidoracatTesla_ArmorOuter")
T.InstallComplete.Armor(ownv, armorO)
armorO.item = nil
T.UninstallComplete.Armor(ownv, armorO)
check(next(own.shown) == nil and #after == 2,
    "a pack's own light bar (no init of ours): never toggled by the kit, no glassAfter for it")
T.Liftgate.glassAfter = savedAfter
local loneS = part("TeslaTaxiSign", { raised = true })
T.Init.TaxiSign(car({ loneS }), loneS)
check(loneS.shown.Default == true and loneS.shown.Raised == false, "no TeslaArmor part at all: the sign down")

H.section("Upgrades: fridge")
local fr = part("TeslaFridge", { item = item("Base.MinidoracatTesla_Fridge") })
local fv = car({ fr })
check(F.part(fv) == fr and F.part(car({ part("TeslaFridge") })) == nil and F.part(car({})) == nil, "part: the fitted fridge only")
T.Init.Fridge(fv, fr)
check(fr.content == 0 and fr.item.cap == 0, "init: content amount and item capacity zeroed (requireEmpty reads them)")
fr.md.fridge = { mode = "cool", items = {} }
local dropped = 0
F.untrack = function() dropped = dropped + 1 end
fr.item = nil
T.UninstallComplete.Fridge(fv, fr)
check(fr.md.fridge == nil and fv.tx == 1 and dropped == 1, "uninstall complete: state dropped and sent, untracked")
F.untrack = nil
T.UninstallComplete.Fridge(fv, fr)
check(fv.tx == 2, "no server hook: uninstall complete still clears")
local sv = SandboxVars
SandboxVars = { FridgeFactor = 5, FoodRotSpeed = 1 }
local a, b = F.fridgeFactor(), F.rotSpeed()
SandboxVars = {}
check(a == 0.03 and b == 1.7 and F.fridgeFactor() == 0.2 and F.rotSpeed() == 1.0,
    "sandbox tables: FridgeFactor 5 = 0.03, FoodRotSpeed 1 = 1.7, unset = the default 3")
SandboxVars = sv

H.section("Upgrades: roof rack")
local rglass = part("CabinGlass")
local rk = part("TeslaRoofRack", { item = item("Base.MinidoracatTesla_RoofRack") })
local rv = car({ rglass, rk })
rk.content, rk.item.cap = 60, 60 -- an admin repair filled both (VehiclePart.java:964-966)
T.Init.RoofRack(rv, rk)
check(rk.content == 0 and rk.item.cap == 0 and rk.shown.RoofRack == true and rk.shown.RoofRackDeck == false
    and table.concat(rglass.log, ",") == "Glass=false,Glass=true",
    "basket on load: zeroed as the fridge (requireEmpty), basket shown, platform hidden, glass drawn after it")
rk.item = item("Base.MinidoracatTesla_RoofRackDeck")
T.InstallComplete.RoofRack(rv, rk)
check(rk.shown.RoofRack == false and rk.shown.RoofRackDeck == true, "platform fitted: platform shown, basket hidden")
rk.item = nil
T.UninstallComplete.RoofRack(rv, rk)
check(rk.shown.RoofRack == false and rk.shown.RoofRackDeck == false, "removed (the item already gone): both hidden")
rglass.log = {}
T.Init.RoofRack(rv, rk)
check(rk.content == 0 and #rglass.log == 0 and not rk.shown.RoofRack and not rk.shown.RoofRackDeck,
    "no rack on load: nothing shown, glass untouched")
