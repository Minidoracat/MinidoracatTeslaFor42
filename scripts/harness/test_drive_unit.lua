-- Drive unit: Tesla repair / salvage with Drive Unit Parts (vanilla formulas), vanilla Engine Parts actions refused
-- on a Tesla, mechanics menu options swapped on a Tesla only. Real menu, real actions and MP: E2E drive-unit-sp / -mp.
local T = MinidoracatTesla
local check = H.check
H.side(false, true)

-- ---- fakes: vanilla classes (ISBaseObject:derive, ISRepairEngine:new) and the objects complete() touches
local Base = {}
function Base:derive(t) local o = setmetatable({}, self); self.__index = self; o.Type = t; return o end
local function vanillaNew(jobType)
    return function(self, character, part, item, maxTimeInit)
        local o = setmetatable({}, self); self.__index = self
        o.character, o.part, o.vehicle, o.item, o.maxTimeInit = character, part, part and part:getVehicle(), item, maxTimeInit
        o.jobType = jobType
        return o
    end
end
ISRepairEngine = Base:derive("ISRepairEngine")
ISRepairEngine.isValid = function() return true end
ISRepairEngine.complete = function(self) self.vanillaRan = true; return true end
ISRepairEngine.new = vanillaNew("IGUI_RepairEngine")
ISTakeEngineParts = Base:derive("ISTakeEngineParts")
ISTakeEngineParts.isValid = ISRepairEngine.isValid
ISTakeEngineParts.complete = ISRepairEngine.complete
ISTakeEngineParts.new = vanillaNew("IGUI_TakeEngineParts")
H.stub("Vehicles/TimedActions/ISRepairEngine")
H.stub("Vehicles/TimedActions/ISTakeEngineParts")

Perks = { Mechanics = "Mechanics" }
IsoObjectChange = { MECHANIC_ACTION_DONE = 1 }
function addXp(chr, perk, n) chr.xp = chr.xp + n end
function sendRemoveItemFromContainer() end
function sendAddItemsToContainer() end
getGameTime().getCalender = function() return { getTimeInMillis = function() return 0 end } end
local itemTagBefore = rawget(_G, "ItemTag")
ItemTag = { WRENCH = "WRENCH" }

-- VehicleManager's adapter registration hooks, one fake event each (not fired here: H.fire would run every test's handlers)
local onServer, onGame, evBefore = {}, {}, { rawget(Events, "OnGameStart"), rawget(Events, "OnServerStarted") }
rawset(Events, "OnGameStart", { Add = function(fn) onGame[#onGame + 1] = fn end })
rawset(Events, "OnServerStarted", { Add = function(fn) onServer[#onServer + 1] = fn end })
require "MinidoracatTesla/DriveUnit"
rawset(Events, "OnGameStart", evBefore[1])
rawset(Events, "OnServerStarted", evBefore[2])
local DU = T.DriveUnit

local function car(script, cond)
    local v = H.vehicle({ script = script })
    v.condTx = 0
    function v:getMechanicalID() return "M" .. self.id end
    function v:transmitPartCondition() self.condTx = self.condTx + 1 end
    -- Engine area 1.6 x 0.86 tiles centred 2 tiles north of the car: the server's reach is its half diagonal + 2 = 2.908
    local engineArea = { getW = function() return 1.6 end, getH = function() return 0.86 end }
    function v:getScript() return { getEngineRepairLevel = function() return 6 end,
        getAreaById = function(_, id) return id == "Engine" and not v.noArea and engineArea or nil end } end
    function v:getAreaCenter(id)
        if id ~= "Engine" or v.noArea then return nil end
        return { getX = function() return v.x end, getY = function() return v.y - 2 end }
    end
    local e = v.parts.Engine
    e._class = "VehiclePart"
    e.cond = cond
    function e:getVehicle() return v end
    function e:getCondition() return self.cond end
    function e:setCondition(c) self.cond = c end
    function e:getArea() return "Engine" end
    return v, e
end
-- an item: by default the mechanic's wrench (Wrench tag, some condition, outermost container its owner's inventory);
-- floor = true has none (InventoryItem.getOutermostContainer on the ground: nil); box = another outermost container;
-- bag = the container it sits in directly (a bag in the owner's inventory), the outermost one still the owner's
local function tool(o)
    local it = { _class = "InventoryItem", tag = "WRENCH", cond = 5 }
    for k, val in pairs(o or {}) do it[k] = val end
    function it:getID() return 9 end
    function it:setJobType() end
    function it:hasTag(t) return t == self.tag end
    function it:getCondition() return self.cond end
    function it:getOutermostContainer()
        if self.floor then return nil end
        return self.box or self.owner:getInventory()
    end
    function it:getContainer() return self.bag or self:getOutermostContainer() end
    return it
end
local wrench = tool() -- each new mechanic() holds it
local function mechanic(level, parts)
    local inv = { n = parts, removed = 0, added = 0 }
    function inv:getNumberOfItem(t) return t == DU.ITEM and self.n or 0 end
    function inv:getSomeTypeRecurse(t, k)
        local list = {}
        for i = 1, math.min(k, self.n) do list[i] = { getContainer = function() return inv end } end
        return { size = function() return #list end, get = function(_, i) return list[i + 1] end }
    end
    function inv:DoRemoveItem() self.n = self.n - 1; self.removed = self.removed + 1 end
    function inv:AddItems(t, k) assert(t == DU.ITEM, t); self.n = self.n + k; self.added = self.added + k; return {} end
    local c = { _class = "IsoPlayer", level = level, xp = 0, mech = {}, inv = inv, x = 100.5, y = 98.5 } -- at the Engine area's centre
    function inv:getParent() return c end
    function c:getPerkLevel() return self.level end
    function c:getInventory() return self.inv end
    function c:getMechanicsItem(id) return self.mech[id] end
    function c:addMechanicsItem(id) self.mech[id] = true end
    function c:sendObjectChange() end
    function c:getX() return self.x end
    function c:getY() return self.y end
    function c:getUsername() return "mech" end
    function c:getVehicle() return self.vehicle end -- nil: on foot
    wrench.owner = c
    return c
end

-- a kit (server/Armor.lua A.around) stands in here: records the car and the drive unit's condition when it settles
-- (before the action's change) and when it takes the new snapshot (after). owed = the condition the settle gives the
-- drive unit back to (what a kit owes from a hit since the last minute), once
local armor, arounds, te, owed = T.Armor, {}, nil, nil
T.Armor = { around = function(v, fn)
    if owed and te then te.cond, owed = owed, nil end
    local s = { v = v, before = te and te.cond }
    arounds[#arounds + 1] = s
    local r = fn()
    s.after = te and te.cond
    return r
end }

H.section("vanilla Engine Parts actions refuse a Tesla")
local tv
tv, te = car(nil, 50)
local who = mechanic(10, 3)
local act = ISRepairEngine:new(who, te, wrench, 300)
check(act:isValid() == false and act:complete() == false and not act.vanillaRan and te.cond == 50,
    "ISRepairEngine on a Tesla: isValid false, complete false (server), condition unchanged")
local take = ISTakeEngineParts:new(who, te, wrench, 300)
check(take:isValid() == false and take:complete() == false and not take.vanillaRan, "ISTakeEngineParts on a Tesla: refused")
check(#arounds == 0, "refused: no kit settling around it")
local nv, ne = car("Base.CarNormal", 50)
local va = ISRepairEngine:new(who, ne, wrench, 300)
check(va:isValid() == true and va:complete() == true and va.vanillaRan, "ISRepairEngine on a vanilla car: vanilla runs")
check(ISTakeEngineParts:new(who, ne, wrench, 300):complete() == true, "ISTakeEngineParts on a vanilla car: vanilla runs")
-- another mod reuses ISRepairEngine for a part without an item (Repair & Dismantle Any Car: heater, frunk)
local heater = { getId = function() return "Heater" end, getVehicle = function() return tv end }
arounds = {}
local ha = ISRepairEngine:new(who, heater, wrench, 300)
check(ha:isValid() == true and ha:complete() == true and ha.vanillaRan,
    "ISRepairEngine on a Tesla part that is not the Engine: not refused, the wrapped action runs")
local ht = ISTakeEngineParts:new(who, heater, wrench, 300)
check(ht:complete() == true and ht.vanillaRan and #arounds == 2 and arounds[1].v == tv and arounds[2].v == tv,
    "...both vanilla actions on it run inside the kit's settle / new snapshot (else a kit gives salvaged condition back)")

H.section("repair with Drive Unit Parts")
check(ISMinidoracatTeslaRepairDriveUnit:new(who, ne, wrench, 300):isValid() == false
    and ISMinidoracatTeslaRepairDriveUnit:new(who, ne, wrench, 300):complete() == false and ne.cond == 50,
    "our repair refuses a vanilla car")
local m6 = mechanic(6, 3)
local r = ISMinidoracatTeslaRepairDriveUnit:new(m6, te, wrench, 300)
check(r:isValid() and r.jobType == "IGUI_MinidoracatTesla_RepairDriveUnit" and r.maxTimeInit == 300, "new(): fields named as parameters, our job text")
arounds = {}
check(r:complete() == true and te.cond == 53 and m6.inv.removed == 3 and tv.condTx == 1 and m6.xp == 3,
    "level 6 (= repair level): +1 per part, 3 parts used, condition sent, 3 XP")
check(#arounds == 1 and arounds[1].v == tv and arounds[1].before == 50 and arounds[1].after == 53,
    "repair: the kit settles at 50, before the parts go in, and snapshots the repaired 53")
local again = ISMinidoracatTeslaRepairDriveUnit:new(mechanic(6, 1), te, wrench, 300)
again.character.mech["M" .. tv.id .. "2"] = true
again:complete()
check(again.character.xp == 0 and te.cond == 54, "repeat repair on the same car: no XP (vanilla mechanics item 2)")
te.cond = 95
local m10 = mechanic(10, 5)
ISMinidoracatTeslaRepairDriveUnit:new(m10, te, wrench, 300):complete()
check(te.cond == 100 and m10.inv.removed == 2 and m10.inv.n == 3, "level 10: +3 per part, stops at 100 (2 of 5 used)")
local capped = { c = 0, getCondition = function(s) return s.c end, setCondition = function(s, c) s.c = c end }
check(DU.repair(capped, 1, 12) == 1 and capped.c == 5, "per-part gain capped at 5")
te.cond = 50
local m0 = mechanic(6, 0)
local logs0 = #H.logLines
arounds = {}
check(ISMinidoracatTeslaRepairDriveUnit:new(m0, te, wrench, 300):complete() == false and te.cond == 50 and m0.xp == 0
    and next(m0.mech) == nil and #arounds == 0 and #H.logLines == logs0 + 1
    and H.logLines[#H.logLines]:find("why=parts", 1, true) ~= nil,
    "no Drive Unit Parts on a server: refused as the menu (DU.canRepair), no XP, no kit settle, logged why=parts")
local low = mechanic(5, 3)
local lowLogs = #H.logLines
check(ISMinidoracatTeslaRepairDriveUnit:new(low, te, wrench, 300):complete() == false and te.cond == 50 and low.inv.n == 3
    and low.xp == 0 and #H.logLines == lowLogs + 1 and H.logLines[#H.logLines]:find("why=level", 1, true) ~= nil,
    "under the repair level: refused on the server, logged why=level")
-- 2026-11-22 round 2: the kit's settle can make the drive unit whole (snapshot 100, 99 now, nothing kept)
te.cond, owed = 99, 100
local mFull = mechanic(10, 3)
local cTx = tv.condTx
check(ISMinidoracatTeslaRepairDriveUnit:new(mFull, te, wrench, 300):complete() == false and te.cond == 100
    and mFull.inv.n == 3 and mFull.inv.removed == 0 and mFull.xp == 0 and next(mFull.mech) == nil and tv.condTx == cTx,
    "repair, 99 given back to 100 by the kit's settle: refused, no part used, no XP, no mechanics item")
te.cond = 100
local mFull2 = mechanic(6, 2)
local fullLogs = #H.logLines
check(ISMinidoracatTeslaRepairDriveUnit:new(mFull2, te, wrench, 300):complete() == false and mFull2.inv.removed == 0
    and mFull2.xp == 0 and #H.logLines == fullLogs,
    "repair at 100 (someone finished first): refused the same way, no line (two players on one car, not a forged request)")
te.cond = 50

H.section("take Drive Unit Parts")
local zr = ZombRand
local rolled
ZombRand = function(a, b) rolled = { a, b }; return 10 end
te.cond = 64
local tm = mechanic(6, 0)
local tk = ISMinidoracatTeslaTakeDriveUnitParts:new(tm, te, wrench, 300)
check(tk:isValid() and tk.jobType == "IGUI_MinidoracatTesla_TakeDriveUnitParts", "take: valid on a Tesla, our job text")
arounds = {}
check(tk:complete() == true and tm.inv.added == 6 and te.cond == 0 and tm.xp == 3,
    "level 6: random(20/3, 20) -> 10 points a part, 64 -> 6 parts, condition 0, 6/2 XP")
check(#arounds == 1 and arounds[1].v == tv and arounds[1].before == 64 and arounds[1].after == 0,
    "take: the kit settles at 64 and snapshots the 0 (else it gives the salvaged condition back)")
-- the kit gives back 59 -> 65 before the take: parts counted from 65 (6), not 59 (5)
te.cond, owed = 59, 65
local tmK = mechanic(6, 0)
arounds = {}
check(ISMinidoracatTeslaTakeDriveUnitParts:new(tmK, te, wrench, 300):complete() == true and tmK.inv.added == 6
    and te.cond == 0 and #arounds == 1 and arounds[1].before == 65 and arounds[1].after == 0,
    "take right before the minute: what the kit gives back (59 -> 65) counts, 6 parts not 5, then 0")
check(rolled[1] == 20 / 3 and rolled[2] == 20, "roll range is vanilla's c/3..c with c = 20 - skill")
DU.salvage(50, 30)
check(rolled[2] == 5, "c never below 5")
te.cond = 64
local tm2 = mechanic(6, 0)
tm2.mech["M" .. tv.id .. "3"] = true
ISMinidoracatTeslaTakeDriveUnitParts:new(tm2, te, wrench, 300):complete()
check(tm2.xp == 0, "repeat salvage on the same car: no XP")
te.cond = 11
local tm3 = mechanic(6, 0)
ZombRand = function(a, b) rolled = { a, b }; return 19 end
ISMinidoracatTeslaTakeDriveUnitParts:new(tm3, te, wrench, 300):complete()
ZombRand = function(a, b) rolled = { a, b }; return 10 end
check(tm3.inv.added == 0 and te.cond == 0 and tm3.xp == 2, "condition 11, below one part (19 points a part): none given, 1 + 1 XP")
local tLow = #H.logLines
check(ISMinidoracatTeslaTakeDriveUnitParts:new(mechanic(5, 0), te, wrench, 300):complete() == false
    and #H.logLines == tLow + 1 and H.logLines[#H.logLines]:find("why=level", 1, true) ~= nil,
    "under the repair level: refused, logged why=level")
check(ISMinidoracatTeslaTakeDriveUnitParts:new(tm, ne, wrench, 300):complete() == false, "vanilla car: refused")

H.section("server: the mechanics menu's conditions asked again (ISVehicleMechanics.lua:324-333)")
local Take, Repair = ISMinidoracatTeslaTakeDriveUnitParts, ISMinidoracatTeslaRepairDriveUnit
local function lastLog() return H.logLines[#H.logLines] or "" end
-- refused before the kit: false, one log line why=<why>, nothing changed (part, items, XP, mechanics items, sent, kit)
local function refusedClean(cls, chr, part, item, why, label)
    local logs, cond, n, tx = #H.logLines, part.cond, chr.inv.n, tv.condTx
    arounds = {}
    local ok = cls:new(chr, part, item, 300):complete() == false and #H.logLines == logs + 1
        and lastLog():find("why=" .. why, 1, true) ~= nil and part.cond == cond and chr.inv.n == n and chr.inv.added == 0
        and chr.inv.removed == 0 and chr.xp == 0 and next(chr.mech) == nil and tv.condTx == tx and #arounds == 0
    check(ok, label)
end
te.cond = 64
local door = { _class = "VehiclePart", cond = 70 }
function door:getId() return "DoorFrontLeft" end
function door:getVehicle() return tv end
function door:getCondition() return self.cond end
function door:setCondition(c) self.cond = c end
function door:getArea() return "Engine" end -- only its id tells it from the drive unit
local mt = mechanic(6, 0)
refusedClean(Take, mt, door, wrench, "part", "take on a Tesla door: refused, why=part, the door keeps 70")
check(lastLog() == "[MinidoracatTeslaFor42] drive unit take refused vid=" .. tv.id .. " part=DoorFrontLeft by mech why=part",
    "the refusal line: action, car, part, account, why")
refusedClean(Repair, mechanic(6, 3), door, wrench, "part", "repair on a Tesla door: refused, why=part, no Drive Unit Part used")
local seated = { cond = nil } -- a character in the Tesla: has getVehicle(), is not a VehiclePart
function seated:getVehicle() return tv end
refusedClean(Take, mechanic(6, 0), seated, wrench, "part", "the part a character sitting in the Tesla: refused, why=part, no error")
mt = mechanic(6, 0)
refusedClean(Take, mt, te, tool({ tag = "PENCIL", owner = mt }), "wrench", "item a pencil: refused, why=wrench")
mt = mechanic(6, 0)
refusedClean(Take, mt, te, tool({ floor = true }), "wrench", "a wrench on the ground: refused, why=wrench")
mt = mechanic(6, 0)
refusedClean(Take, mt, te, tool({ cond = 0, owner = mt }), "wrench", "a wrench at condition 0: refused, why=wrench")
mt = mechanic(6, 0)
refusedClean(Take, mt, te, tool({ owner = mechanic(6, 0) }), "wrench", "someone else's wrench: refused, why=wrench")
mt = mechanic(6, 0)
-- a bag that was attached (IsoGameCharacter.java:3582-3588) keeps the wearer as its container's parent once dropped
refusedClean(Take, mt, te, tool({ box = { getParent = function() return mt end } }), "wrench",
    "a wrench in a bag on the ground whose container still names the mechanic its parent: refused, why=wrench")
mt = mechanic(6, 0)
refusedClean(Take, mt, te, 5, "wrench", "the item not an item (a number): refused, why=wrench")
mt = mechanic(6, 3)
refusedClean(Repair, mt, te, tool({ tag = "PENCIL", owner = mt }), "wrench", "repair with a pencil: refused, why=wrench")
mt = mechanic(6, 0)
mt.y = 98.5 + 40
refusedClean(Take, mt, te, wrench, "far", "40 tiles away: refused, why=far")
mt = mechanic(6, 3)
mt.y = 98.5 + 40
refusedClean(Repair, mt, te, wrench, "far", "repair 40 tiles away: refused, why=far")
mt = mechanic(6, 0)
mt.y = 98.5 + 2.92
refusedClean(Take, mt, te, wrench, "far", "2.92 tiles from the Engine area's centre (reach 2.908): refused")
mt = mechanic(6, 0)
mt.y = 98.5 + 2.90
check(Take:new(mt, te, wrench, 300):complete() == true and mt.inv.added == 6 and te.cond == 0, "2.90 tiles: given")
te.cond = 64
mt = mechanic(6, 0)
check(Take:new(mt, te, tool({ owner = mt, bag = { getParent = function() return mt end } }), 300):complete() == true
    and mt.inv.added == 6 and te.cond == 0, "a wrench in a bag in the mechanic's inventory (outermost container theirs): given")
te.cond, tv.noArea = 64, true
refusedClean(Take, mechanic(6, 0), te, wrench, "area", "a car without an Engine area: refused, why=area")
tv.noArea = nil
te.cond = 64
mt = mechanic(6, 0)
mt.vehicle = tv -- in a seat the server has the mechanic at the car, within reach of its Engine area on every Tesla
refusedClean(Take, mt, te, wrench, "seated", "sitting in the car, within reach: refused, why=seated")
mt = mechanic(6, 3)
mt.vehicle = tv
refusedClean(Repair, mt, te, wrench, "seated", "repair sitting in the car: refused, why=seated")
-- the take's "above 10", on the condition the parts are counted from (after the kit's settle)
te.cond = 10
mt = mechanic(6, 0)
local logs = #H.logLines
arounds = {}
check(Take:new(mt, te, wrench, 300):complete() == false and te.cond == 10 and mt.inv.added == 0 and mt.xp == 0
    and next(mt.mech) == nil and #arounds == 1 and #H.logLines == logs + 1 and lastLog():find("why=condition", 1, true) ~= nil,
    "take at condition 10: refused inside the kit's settle, why=condition, still 10, no parts, no XP")
te.cond = 11
mt = mechanic(6, 0)
check(Take:new(mt, te, wrench, 300):complete() == true and mt.inv.added == 1 and te.cond == 0, "take at condition 11: given")
te.cond, owed = 10, 65
mt = mechanic(6, 0)
arounds = {}
check(Take:new(mt, te, wrench, 300):complete() == true and mt.inv.added == 6 and te.cond == 0 and arounds[1].before == 65,
    "take at 10 the kit gives back to 65: given, 6 parts counted from 65")

H.section("SP: complete() as before the server's checks (the menu has checked them)")
H.side(false, false)
local spLogs = #H.logLines
te.cond = 64
local sp = mechanic(6, 0)
sp.vehicle, sp.y = tv, 98.5 + 40
check(Take:new(sp, te, tool({ tag = "PENCIL", owner = sp }), 300):complete() == true and sp.inv.added == 6 and te.cond == 0,
    "SP take with a pencil, 40 tiles away, seated: given as before")
te.cond = 5
sp = mechanic(6, 0)
check(Take:new(sp, te, wrench, 300):complete() == true and sp.inv.added == 0 and te.cond == 0 and sp.xp == 2,
    "SP take at condition 5: none given, 1 + 1 XP, as before")
te.cond = 50
sp = mechanic(6, 0)
check(Repair:new(sp, te, wrench, 300):complete() == true and te.cond == 50 and sp.xp == 2,
    "SP repair with no Drive Unit Parts: nothing repaired, vanilla's 1 + 1 XP, as before")
check(Repair:new(mechanic(5, 3), te, wrench, 300):complete() == false, "SP under the repair level: refused")
check(#H.logLines == spLogs, "SP: no refusal lines")
H.side(false, true)
ZombRand = zr
T.Armor = armor

H.section("menu requirements (ISVehicleMechanics.lua:325,333)")
te.cond = 50
check(DU.canRepair(mechanic(6, 1), te, wrench) and DU.canTake(mechanic(6, 0), te, wrench), "level 6, wrench, part: both available")
check(not DU.canRepair(mechanic(6, 0), te, wrench), "repair: needs a part")
check(not DU.canRepair(mechanic(5, 1), te, wrench) and not DU.canTake(mechanic(5, 0), te, wrench), "under level 6: neither")
check(not DU.canRepair(mechanic(6, 1), te, nil) and not DU.canTake(mechanic(6, 0), te, nil), "no wrench: neither")
te.cond = 100
check(not DU.canRepair(mechanic(6, 1), te, wrench), "repair: not at 100")
te.cond = 10
check(not DU.canTake(mechanic(6, 0), te, wrench), "take: needs condition above 10")

H.section("mechanics menu options")
H.stub("Vehicles/ISUI/ISVehicleMechanics")
H.stub("ISUI/ISModalDialog")
local function opt(name) return { name = name, target = "vanilla", onSelect = "vanilla" } end
ISVehicleMechanics = { ghs = "<G>", bhs = "<B>",
    getWrench = function(_, chr) return chr.wrench end,
    doPartContextMenu = function(self)
        self.context = { options = { opt("ContextMenu_PartInfo"), opt("IGUI_TakeEngineParts"), opt("IGUI_RepairEngine") },
            setWidth = function(c, w) c.width = w end, calcWidth = function() return 123 end }
    end }
ISToolTip = { new = function() return { initialise = function() end, setVisible = function() end } end }
function getSpecificPlayer() return "player0" end
function getItemDisplayName(t) return t end
require "MinidoracatTesla/DriveUnitMenu"
te.cond = 50
local win = { chr = mechanic(6, 0), playerNum = 0 }
win.chr.wrench = wrench
ISVehicleMechanics.doPartContextMenu(win, te, 0, 0)
local o = win.context.options
check(o[2].name == "IGUI_MinidoracatTesla_TakeDriveUnitParts" and o[3].name == "IGUI_MinidoracatTesla_RepairDriveUnit"
    and o[1].name == "ContextMenu_PartInfo", "Tesla: both options renamed in place, order kept")
check(o[2].onSelect == DU.onTake and o[3].onSelect == DU.onRepair and o[2].param1 == te and o[2].target == "player0",
    "Tesla: options queue our actions")
check(o[2].notAvailable == false and o[3].notAvailable == true, "no Drive Unit Parts: take available, repair greyed")
check(o[3].toolTip.description:find("<B>" .. DU.ITEM .. " 0/1", 1, true) ~= nil
    and o[2].toolTip.description:find("Tooltip_MinidoracatTesla_TakeDriveUnitPartsWarning", 1, true) ~= nil
    and not o[3].toolTip.description:find("EngineParts", 1, true), "tooltips name our item and our warning")
check(win.context.width == 123, "menu width recomputed for the longer names")
local nwin = { chr = win.chr, playerNum = 0 }
ISVehicleMechanics.doPartContextMenu(nwin, ne, 0, 0)
check(nwin.context.options[2].name == "IGUI_TakeEngineParts" and nwin.context.options[3].onSelect == "vanilla",
    "vanilla car: vanilla options untouched")

H.section("VehicleManager's action guard over our two actions")
local specs = {}
MinidoracatVehicleManagerAPI = { registerActionAdapter = function(spec) specs[#specs + 1] = spec end }
-- one event's handlers fired alone: the adapters they register, by class
local function fired(handlers)
    specs = {}
    for _, fn in ipairs(handlers) do fn() end
    local by = {}
    for _, s in ipairs(specs) do by[s.class] = s end
    return by, #specs
end
local probe = { part = te }
local function registersOurs(handlers)
    local by, n = fired(handlers)
    local sr, ss = by.ISMinidoracatTeslaRepairDriveUnit, by.ISMinidoracatTeslaTakeDriveUnitParts
    return n == 2 and sr ~= nil and ss ~= nil and sr.class == ISMinidoracatTeslaRepairDriveUnit.Type
        and ss.class == ISMinidoracatTeslaTakeDriveUnitParts.Type and sr.action == "REPAIR" and ss.action == "SALVAGE"
        and #sr.stages == 1 and sr.stages[1] == "complete" and #ss.stages == 1 and ss.stages[1] == "complete"
        and sr.vehicleOf(probe) == tv and sr.partOf(probe) == te and ss.vehicleOf({}) == nil
end
check(#onServer == 1 and registersOurs(onServer),
    "D1 OnServerStarted alone (a dedicated server): repair REPAIR, salvage SALVAGE, at complete")
check(#onGame == 1 and registersOurs(onGame), "D1 OnGameStart alone (SP, a client): repair REPAIR, salvage SALVAGE, at complete")
local byClass = fired(onGame) -- D3's guard below wraps these
local sr, ss = byClass.ISMinidoracatTeslaRepairDriveUnit, byClass.ISMinidoracatTeslaTakeDriveUnitParts
MinidoracatVehicleManagerAPI = nil
local quiet = pcall(onGame[1] or function() error("none") end)
MinidoracatVehicleManagerAPI = {}
quiet = quiet and pcall(onGame[1]) and pcall(onServer[1] or function() error("none") end)
check(quiet, "D2 no VehicleManager, or one without registerActionAdapter: nothing, no error")
MinidoracatVehicleManagerAPI = nil
-- VehicleManager's outer wrap (its ActionGuards.lua install/makeWrapper): canUse for the adapter's action; refused, false
local granted
local completeBefore = {}
for _, s in ipairs(specs) do
    local cls, inner = _G[s.class], _G[s.class].complete
    completeBefore[cls] = inner
    cls.complete = function(a) if s.action ~= granted then return false end return inner(a) end
end
granted = "REPAIR"
te.cond = 64
local dm = mechanic(6, 3)
check(ss and ISMinidoracatTeslaTakeDriveUnitParts:new(dm, te, wrench, 300):complete() == false and te.cond == 64
    and dm.inv.added == 0, "D3 REPAIR only: the salvage refused, condition and items untouched")
check(sr and ISMinidoracatTeslaRepairDriveUnit:new(dm, te, wrench, 300):complete() == true and te.cond > 64,
    "D3 REPAIR only: the repair runs")
granted = "SALVAGE"
local cond3 = te.cond
check(sr and ISMinidoracatTeslaRepairDriveUnit:new(mechanic(6, 3), te, wrench, 300):complete() == false and te.cond == cond3,
    "D3 SALVAGE only: the repair refused, condition untouched")
check(ss and ISMinidoracatTeslaTakeDriveUnitParts:new(mechanic(6, 0), te, wrench, 300):complete() == true and te.cond == 0,
    "D3 SALVAGE only: the salvage runs")
for cls, inner in pairs(completeBefore) do cls.complete = inner end

H.section("D4 & F6 mechanics window: VehicleManager guard, salvage confirmation, joypad, split-screen & re-validation")
H.side(true, false) -- the mechanics window asks the client projection, not the dedicated server
local globals = { "ISVehicleMenu", "VehicleUtils", "ItemTag", "ISVehiclePartMenu", "ISTimedActionQueue", "ISPathFindAction",
    "ISUnlockVehicleDoor", "ISOpenVehicleDoor", "ISCloseVehicleDoor", "HaloTextHelper", "MinidoracatVehicleManagerAPI",
    "getSpecificPlayer", "ISModalDialog", "ISPanelJoypad", "JoypadState", "Joypad", "setJoypadFocus", "Keyboard",
    "getPlayerScreenLeft", "getPlayerScreenTop", "getPlayerScreenWidth", "getPlayerScreenHeight", "getTextManager", "UIFont" }
local before = {}
for i, g in ipairs(globals) do before[i] = rawget(_G, g) end
local queued, told, exited, opened = {}, {}, 0, {}
local function action(kind) return { new = function() return { kind = kind } end } end
local wrenchesByPlayer = {}
ISVehicleMenu = { onExit = function() exited = exited + 1 end }
VehicleUtils = {
    getItems = function(pn) return nil, { WRENCH = wrenchesByPlayer[pn] } end,
    RequiredKeyNotFound = function() return true end,
}
ItemTag = { WRENCH = "WRENCH" }
ISVehiclePartMenu = { toPlayerInventory = function() end }
ISTimedActionQueue = { add = function(a) queued[#queued + 1] = a.kind or a.Type end }
ISPathFindAction = { pathToVehicleArea = function() return { kind = "path" } end }
ISUnlockVehicleDoor, ISOpenVehicleDoor, ISCloseVehicleDoor = action("unlock"), action("open"), action("close")
HaloTextHelper = { addBadText = function(chr, t) told[#told + 1] = { chr = chr, t = t } end }
local viewports = { [0] = { 0, 0, 960, 1080 }, [1] = { 960, 0, 960, 1080 } }
getPlayerScreenLeft = function(pn) return (viewports[pn] or viewports[0])[1] end
getPlayerScreenTop = function(pn) return (viewports[pn] or viewports[0])[2] end
getPlayerScreenWidth = function(pn) return (viewports[pn] or viewports[0])[3] end
getPlayerScreenHeight = function(pn) return (viewports[pn] or viewports[0])[4] end
UIFont = { Small = "Small" }
getTextManager = function()
    return {
        getFontHeight = function() return 18 end,
        MeasureStringX = function(_, _, s) return #tostring(s) * 7 end,
    }
end
Keyboard = { KEY_ESCAPE = 1, KEY_RETURN = 28, KEY_NUMPADENTER = 156 }
Joypad = { AButton = 0, BButton = 1, Texture = { AButton = "texA", BButton = "texB" } }
JoypadState = { players = {} }
setJoypadFocus = function(pn, ctrl)
    local jd = JoypadState.players[pn + 1]
    if not jd then return end
    if ctrl ~= nil and ctrl ~= jd.focus then
        jd.prevprevfocus = jd.prevfocus
        jd.prevfocus = jd.focus
    end
    jd.focus = ctrl
end
ISPanelJoypad = {
    onGainJoypadFocus = function(self, jd) self.joyfocus = jd end,
    onLoseJoypadFocus = function(self) self.joyfocus = nil end,
}
local function fakeButton(dlg, internal, title)
    local b = { target = dlg, internal = internal, title = title, x = 0, width = 100, height = 24,
        visible = true, enable = true, onclick = ISModalDialog.onClick }
    function b:enableAcceptColor() self.color = "accept" end
    function b:enableCancelColor() self.color = "cancel" end
    function b:setWidthToTitle(minW, isJ) self.width = math.max(minW or 0, #self.title * 7 + 10 + (isJ and 37 or 0)) end
    function b:getWidth() return self.width end
    function b:setX(nx) self.x = nx end
    function b:getIsVisible() return self.visible and self.target.visible end
    function b:setJoypadFocused(v) self.joypadFocused = v end
    function b:setJoypadButton(tex) self.isJoypad = true; self.joypadTexture = tex end
    function b:clearJoypadButton() self.isJoypad = false; self.joypadTexture = nil end
    function b:forceClick()
        if not self:getIsVisible() or not self.enable then return end
        self.onclick(self.target, self)
    end
    return b
end
ISModalDialog = {}
ISModalDialog.__index = ISModalDialog
function ISModalDialog.CalcSize(w, h, text)
    local n = 1
    for _ in tostring(text):gmatch("\n") do n = n + 1 end
    return math.max(w, 240), math.max(h, 75 + n * 18)
end
function ISModalDialog:new(x, y, w, h, text, yesno, target, onclick, pn, p1, p2)
    local cw, ch = ISModalDialog.CalcSize(w, h, text)
    local d = setmetatable({ x = x, y = y, width = cw, height = ch, text = text, yesno = yesno,
        target = target, onclick = onclick, player = pn, param1 = p1, param2 = p2,
        visible = true, wantKeyEvents = false, inUI = false }, self)
    opened[#opened + 1] = d
    return d
end
function ISModalDialog:initialise()
    self.yes = fakeButton(self, "YES", "Yes")
    self.no = fakeButton(self, "NO", "No")
end
function ISModalDialog:getWidth() return self.width end
function ISModalDialog:getHeight() return self.height end
function ISModalDialog:setWidth(w) self.width = w end
function ISModalDialog:setX(x) self.x = x end
function ISModalDialog:setY(y) self.y = y end
function ISModalDialog:setVisible(v) self.visible = v end
function ISModalDialog:getIsVisible() return self.visible end
function ISModalDialog:addToUIManager() self.inUI = true end
function ISModalDialog:removeFromUIManager() self.inUI = false end
function ISModalDialog:setWantKeyEvents(v) self.wantKeyEvents = v end
function ISModalDialog:clearISButtons()
    if self.ISButtonA then self.ISButtonA:clearJoypadButton(); self.ISButtonA = nil end
    if self.ISButtonB then self.ISButtonB:clearJoypadButton(); self.ISButtonB = nil end
end
function ISModalDialog:setISButtonForA(b) self.ISButtonA = b; b:setJoypadButton(Joypad.Texture.AButton) end
function ISModalDialog:setISButtonForB(b) self.ISButtonB = b; b:setJoypadButton(Joypad.Texture.BButton) end
function ISModalDialog:onClick(button)
    self:destroy()
    if self.onclick then self.onclick(self.target, button, self.param1, self.param2) end
end
function ISModalDialog:onJoypadBeforeDeactivate()
    if self.removeIfJoypadDeactivated then self:destroy() end
end
local function pressKey(dlg, k)
    if dlg.onKeyRelease then dlg:onKeyRelease(k) end
    return dlg.isKeyConsumed and dlg:isKeyConsumed(k) or false
end

-- the hood shut and locked, the mechanic seated, no key in hand (VehicleUtils.RequiredKeyNotFound above)
te.cond = 50 -- D3 above salvaged te to 0
local hood = { locked = true, open = false }
function hood:isLocked() return self.locked end
function hood:isOpen() return self.open end
tv.parts.EngineDoor = { getId = function() return "EngineDoor" end, getVehicle = function() return tv end,
    getDoor = function() return hood end, getInventoryItem = function() return {} end }
local pm = mechanic(6, 1)
function pm:getVehicle() return tv end
function pm:getPlayerNum() return 0 end
function pm:isDead() return self.dead == true end
function pm.inv:getFirstTypeRecurse() return {} end
local pm2 = mechanic(6, 0)
function pm2:getVehicle() return nil end
function pm2:getPlayerNum() return 1 end
function pm2:isDead() return self.dead == true end
local playersByNum = { [0] = pm, [1] = pm2 }
getSpecificPlayer = function(pn) return playersByNum[pn] end
local wrench2 = tool({ owner = pm2 })
wrenchesByPlayer[0] = { wrench }
wrenchesByPlayer[1] = { wrench2 }

local vmSays -- canUse's answer for each code
local vmAsks -- each question since ask(): code:query
local function resetRun() queued, told, exited, vmAsks, opened = {}, {}, 0, {}, {} end
local function ask(fn, p, part)
    resetRun()
    local ret = fn(p or pm, part or te)
    return table.concat(queued, ","), ret
end
local function askTakeYes(p, part)
    resetRun()
    local dlg = DU.onTake(p or pm, part or te)
    if dlg then dlg.yes:forceClick() end
    return table.concat(queued, ","), dlg
end
local full = "path,unlock,open,"
MinidoracatVehicleManagerAPI = { canUse = function(_, _, code, ctx)
    vmAsks[#vmAsks + 1] = code .. ":" .. tostring(ctx and ctx.query)
    local a = vmSays[code] or { false, "NO_SHARE" }
    return a[1], a[2]
end }
vmSays = { REPAIR = { true, "OWNER" } }
local got, ret = ask(DU.onTake)
check(got == "" and ret == nil and #opened == 0 and exited == 0 and hood.locked and not hood.open and #told == 1 and told[1].chr == pm
    and told[1].t == T.denyText("NOT_OWNER") and table.concat(vmAsks, ",") == "SALVAGE:true",
    "D4a SALVAGE refused, the hood shut and locked: nil returned, no modal, nothing queued (no exit, unlock, open), still locked, the reason once; asked as a query")
vmSays = { REPAIR = { false, "RENT_LOCKED" }, SALVAGE = { true, "SHARED" } }
got = ask(DU.onRepair)
check(got == "" and #opened == 0 and exited == 0 and #told == 1 and told[1].t == T.denyText("RENT_LOCKED"),
    "D4b REPAIR refused for a rent lock: no modal, nothing queued, its own reason once")
vmSays = { REPAIR = { true, "OWNER" } }
got = ask(DU.onRepair)
check(got == full .. "ISMinidoracatTeslaRepairDriveUnit,close" and #opened == 0 and #told == 0,
    "D4c REPAIR granted: direct vanilla queue with no confirmation dialog")

-- F6: salvage confirmation dialog, default safe cancel (NO / ESC / Return / NumpadEnter / supersede), zero queued actions
vmSays = { SALVAGE = { true, "SHARED" } }
local dlg
got, dlg = ask(DU.onTake)
check(got == "" and exited == 0 and hood.locked and #opened == 1 and dlg ~= nil and dlg == opened[#opened]
    and dlg.yesno == true and dlg.inUI and dlg.text == "IGUI_MinidoracatTesla_ConfirmTakeDriveUnit"
    and dlg.yes.color == "cancel" and dlg.no.color == "accept" and dlg.wantKeyEvents == true,
    "F6: DU.onTake returns opened localized ISModalDialog (no args), destructive color swap, zero actions queued yet")
dlg.no:forceClick()
check(not dlg.inUI and #queued == 0 and exited == 0 and hood.locked, "F6: NO click cancels with zero queued actions")

for _, kcode in ipairs({ Keyboard.KEY_ESCAPE, Keyboard.KEY_RETURN, Keyboard.KEY_NUMPADENTER }) do
    ask(DU.onTake)
    local kd = opened[#opened]
    local consumed = pressKey(kd, kcode)
    check(consumed == true and not kd.inUI and #queued == 0 and exited == 0,
        "F6: key " .. kcode .. " cancels safely, consumes release after destroy, zero queued actions")
end
-- supersede
ask(DU.onTake)
local dOld = opened[#opened]
DU.onTake(pm, te)
local dNew = opened[#opened]
check(not dOld.inUI and dNew.inUI, "F6: second DU.onTake destroys previous confirm for same player")
dOld:onClick(dOld.yes)
dNew.no:forceClick()
check(#queued == 0 and exited == 0, "F6: stale YES on superseded modal queues nothing")

-- F6 joypad: default focus NO, A/B/Right->A/deactivate cancel safely, Left->A confirms and restores focus chain cleanly
do
    local rootWin = { visible = true, getIsVisible = function(self) return self.visible end }
    local invWin = { visible = true, getIsVisible = function(self) return self.visible end }
    local mechWin = { visible = true, getIsVisible = function(self) return self.visible end }
    local jd = { focus = mechWin, prevfocus = invWin, prevprevfocus = rootWin }
    JoypadState.players[1] = jd

    ask(DU.onTake)
    local jdlg = opened[#opened]
    check(jd.focus == jdlg, "F6 joypad: modal takes joypad focus")
    jdlg:onGainJoypadFocus(jd)
    check(jdlg.joypadIndex == 2 and jdlg.no.joypadFocused == true and jdlg.yes.joypadFocused == false
        and jdlg.ISButtonA == nil and jdlg.ISButtonB == jdlg.no,
        "F6 joypad: default focus is NO, A not bound to YES, B bound to NO")
    jdlg:onJoypadDown(Joypad.AButton)
    check(#queued == 0 and exited == 0 and jd.focus == mechWin and jd.prevfocus == invWin and jd.prevprevfocus == rootWin,
        "F6 joypad: immediate A cancels safely and restores focus chain without dead modal")

    ask(DU.onTake)
    jdlg = opened[#opened]
    jdlg:onGainJoypadFocus(jd)
    jdlg:onJoypadDirLeft()
    jdlg:onJoypadDown(Joypad.BButton)
    check(#queued == 0 and jd.focus == mechWin and jd.prevfocus ~= jdlg, "F6 joypad: Left -> B cancels safely")

    ask(DU.onTake)
    jdlg = opened[#opened]
    jdlg:onGainJoypadFocus(jd)
    jdlg:onJoypadDirLeft()
    jdlg:onJoypadDirRight()
    jdlg:onJoypadDown(Joypad.AButton)
    check(#queued == 0 and jd.focus == mechWin, "F6 joypad: Left -> Right -> A cancels safely")

    ask(DU.onTake)
    jdlg = opened[#opened]
    jdlg:onGainJoypadFocus(jd)
    jdlg:onJoypadBeforeDeactivate(jd)
    jdlg:onClick(jdlg.yes)
    check(#queued == 0 and jd.focus == mechWin, "F6 joypad: controller deactivate cancels safely and blocks stale YES")

    mechWin.visible = false
    ask(DU.onTake)
    opened[#opened].no:forceClick()
    check(jd.focus == nil and jd.prevfocus == nil and jd.prevprevfocus == nil,
        "F6 joypad: hidden saved focus clears chain instead of focusing hidden window")
    mechWin.visible = true
    jd.focus, jd.prevfocus, jd.prevprevfocus = mechWin, invWin, rootWin
    ask(DU.onTake)
    jdlg = opened[#opened]
    local otherWin = { visible = true, getIsVisible = function() return true end }
    setJoypadFocus(0, otherWin)
    jdlg:destroy()
    check(jd.focus == otherWin and jd.prevfocus == mechWin and jd.prevprevfocus == nil,
        "F6 joypad: external focus preserved and dead modal scrubbed from prevfocus")

    jd.focus, jd.prevfocus, jd.prevprevfocus = mechWin, invWin, rootWin
    ask(DU.onTake)
    jdlg = opened[#opened]
    jdlg:onGainJoypadFocus(jd)
    jdlg:onJoypadDirLeft()
    jdlg:onJoypadDown(Joypad.AButton)
    check(table.concat(queued, ",") == full .. "ISMinidoracatTeslaTakeDriveUnitParts,close" and exited == 1
        and #told == 0 and jd.focus == mechWin and jd.prevfocus == invWin,
        "D4c / F6 joypad: Left -> A confirms YES, queues vanilla salvage sequence, restores focus")
    JoypadState.players[1] = nil
end

-- F6 split-screen: independent modals and viewports, P2 skips keyboard hook
do
    resetRun()
    DU.onTake(pm2, te)
    check(#opened == 0 and #queued == 0 and #told == 1 and told[1].t == T.denyText("NOT_OWNER"),
        "F6 split-screen: a claimed car's SALVAGE projection alone cannot give P2 a confirmation")
    local claimed = vmSays
    vmSays = { SALVAGE = { true, "UNCLAIMED" } }
    resetRun()
    DU.onTake(pm, te)
    local dp1 = opened[#opened]
    DU.onTake(pm2, te)
    local dp2 = opened[#opened]
    check(dp1.inUI and dp2.inUI and dp1.x >= 0 and dp1.x + dp1.width <= 960
        and dp2.x >= 960 and dp2.x + dp2.width <= 1920 and dp1.wantKeyEvents == true and dp2.wantKeyEvents == false,
        "F6 split-screen: P1 and P2 modals independent, centered in own viewports, P2 skips keyboard")
    pressKey(dp1, Keyboard.KEY_ESCAPE)
    check(not dp1.inUI and dp2.inUI and #queued == 0, "F6 split-screen: P1 ESC closes P1 only")
    dp2.yes:forceClick()
    check(table.concat(queued, ",") == full .. "ISMinidoracatTeslaTakeDriveUnitParts,close" and exited == 0,
        "F6 split-screen: P2 YES queues salvage on P2 (on foot -> no exit)")
    vmSays = claimed
end

-- F6 YES re-validation failures (all queue nothing, no crash) & double-click idempotency
do
    local function openAndMutate(mutate)
        resetRun()
        DU.onTake(pm, te)
        local d = opened[#opened]
        mutate(d)
        d.yes:forceClick()
        return table.concat(queued, ","), d
    end
    -- dead player
    local q = openAndMutate(function() pm.dead = true end)
    pm.dead = false
    check(q == "" and exited == 0, "F6 re-verify: player died before YES -> nothing queued")
    -- slot nil / replaced
    q = openAndMutate(function() playersByNum[0] = nil end)
    playersByNum[0] = pm
    check(q == "" and exited == 0, "F6 re-verify: player slot nil before YES -> nothing queued")
    q = openAndMutate(function() playersByNum[0] = mechanic(6, 0) end)
    playersByNum[0] = pm
    check(q == "" and exited == 0, "F6 re-verify: player slot replaced before YES -> nothing queued")
    -- condition dropped to <= 10 (10 and 0)
    q = openAndMutate(function() te.cond = 10 end)
    te.cond = 50
    check(q == "" and exited == 0, "F6 re-verify: condition dropped to 10 before YES -> nothing queued")
    q = openAndMutate(function() te.cond = 0 end)
    te.cond = 50
    check(q == "" and exited == 0, "F6 re-verify: condition dropped to 0 before YES -> nothing queued")
    -- wrench dropped or broken
    q = openAndMutate(function() wrenchesByPlayer[0] = {} end)
    wrenchesByPlayer[0] = { wrench }
    check(q == "" and exited == 0, "F6 re-verify: wrench dropped before YES -> nothing queued")
    q = openAndMutate(function() wrench.cond = 0 end)
    wrench.cond = 5
    check(q == "" and exited == 0, "F6 re-verify: wrench broken before YES -> nothing queued")
    -- mechanics level dropped
    q = openAndMutate(function() pm.level = 5 end)
    pm.level = 6
    check(q == "" and exited == 0, "F6 re-verify: mechanics level dropped below 6 before YES -> nothing queued")
    -- VM SALVAGE revoked while modal open
    q = openAndMutate(function() vmSays = { SALVAGE = { false, "RENT_LOCKED" } } end)
    vmSays = { SALVAGE = { true, "SHARED" } }
    check(q == "" and exited == 0 and hood.locked and #told == 1 and told[1].t == T.denyText("RENT_LOCKED"),
        "F6 re-verify: VM SALVAGE revoked before YES -> refusal halo once, nothing queued, hood stays locked")
    -- vehicle removed / unloaded / original Engine part swapped or detached (use dedicated Tesla tv2)
    local tv2, te2 = car("Base.MinidoracatTesla_ModelY", 50)
    resetRun()
    DU.onTake(pm, te2)
    local d2 = opened[#opened]
    H.removeVehicle(tv2)
    d2.yes:forceClick()
    check(#queued == 0 and exited == 0, "F6 re-verify: vehicle unloaded/removed (getVehicleById nil) before YES -> nothing queued")

    local tv3, te3 = car("Base.MinidoracatTesla_ModelY", 50)
    resetRun()
    DU.onTake(pm, te3)
    local d3 = opened[#opened]
    function tv3:isRemovedFromWorld() return true end
    d3.yes:forceClick()
    check(#queued == 0 and exited == 0, "F6 re-verify: vehicle isRemovedFromWorld() before YES -> nothing queued")
    H.removeVehicle(tv3)

    local tv4, te4 = car("Base.MinidoracatTesla_ModelY", 50)
    resetRun()
    DU.onTake(pm, te4)
    local d4 = opened[#opened]
    tv4.parts.Engine = { getId = function() return "Engine" end, getVehicle = function() return tv4 end }
    d4.yes:forceClick()
    check(#queued == 0 and exited == 0, "F6 re-verify: original Engine part replaced before YES -> nothing queued")
    H.removeVehicle(tv4)

    -- non-Tesla vehicle Engine part: DU.onTake refuses immediately without opening confirm
    resetRun()
    local nonTeslaDlg = DU.onTake(pm, ne)
    check(nonTeslaDlg == nil and #opened == 0 and #queued == 0 and exited == 0,
        "F6: non-Tesla Engine part returns nil, opens no confirm and queues nothing")

    -- double-click YES idempotency
    resetRun()
    DU.onTake(pm, te)
    local dOnce = opened[#opened]
    dOnce.yes:forceClick()
    dOnce:onClick(dOnce.yes)
    check(table.concat(queued, ",") == full .. "ISMinidoracatTeslaTakeDriveUnitParts,close" and exited == 1,
        "F6: double-click YES queues salvage only once")
end

vmSays = { REPAIR = { true, "OWNER" }, SALVAGE = { true, "UNCLAIMED" } }
check(askTakeYes() == full .. "ISMinidoracatTeslaTakeDriveUnitParts,close" and #told == 0, "D4d an unclaimed car: confirmed -> queued")
MinidoracatVehicleManagerAPI = nil
check(askTakeYes() == full .. "ISMinidoracatTeslaTakeDriveUnitParts,close" and #told == 0, "D4d no VehicleManager: confirmed -> queued")
tv.parts.EngineDoor = nil
for i, g in ipairs(globals) do rawset(_G, g, before[i]) end
ItemTag = itemTagBefore
H.side(false, true)
