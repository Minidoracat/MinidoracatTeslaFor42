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
    local c = { level = level, xp = 0, mech = {}, inv = inv, x = 100.5, y = 98.5 } -- at the Engine area's centre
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

H.section("D4 the mechanics window asks VehicleManager before it queues (repair REPAIR, take SALVAGE)")
local globals = { "ISVehicleMenu", "VehicleUtils", "ItemTag", "ISVehiclePartMenu", "ISTimedActionQueue", "ISPathFindAction",
    "ISUnlockVehicleDoor", "ISOpenVehicleDoor", "ISCloseVehicleDoor", "HaloTextHelper", "MinidoracatVehicleManagerAPI" }
local before = {}
for i, g in ipairs(globals) do before[i] = rawget(_G, g) end
local queued, told, exited = {}, {}, 0
local function action(kind) return { new = function() return { kind = kind } end } end
ISVehicleMenu = { onExit = function() exited = exited + 1 end }
VehicleUtils = { getItems = function() return nil, { WRENCH = { wrench } } end, RequiredKeyNotFound = function() return true end }
ItemTag = { WRENCH = "WRENCH" }
ISVehiclePartMenu = { toPlayerInventory = function() end }
ISTimedActionQueue = { add = function(a) queued[#queued + 1] = a.kind or a.Type end }
ISPathFindAction = { pathToVehicleArea = function() return { kind = "path" } end }
ISUnlockVehicleDoor, ISOpenVehicleDoor, ISCloseVehicleDoor = action("unlock"), action("open"), action("close")
HaloTextHelper = { addBadText = function(chr, t) told[#told + 1] = { chr = chr, t = t } end }
-- the hood shut and locked, the mechanic seated, no key in hand (VehicleUtils.RequiredKeyNotFound above)
local hood = { locked = true, open = false }
function hood:isLocked() return self.locked end
function hood:isOpen() return self.open end
tv.parts.EngineDoor = { getId = function() return "EngineDoor" end, getVehicle = function() return tv end,
    getDoor = function() return hood end, getInventoryItem = function() return {} end }
local pm = mechanic(6, 1)
function pm:getVehicle() return tv end
function pm:getPlayerNum() return 0 end
function pm.inv:getFirstTypeRecurse() return {} end
local vmSays -- canUse's answer for each code
local vmAsks -- each question since ask(): code:query
local function ask(fn)
    queued, told, exited, vmAsks = {}, {}, 0, {}
    fn(pm, te)
    return table.concat(queued, ",")
end
local full = "path,unlock,open,"
MinidoracatVehicleManagerAPI = { canUse = function(_, _, code, ctx)
    vmAsks[#vmAsks + 1] = code .. ":" .. tostring(ctx and ctx.query)
    local a = vmSays[code] or { false, "NO_SHARE" }
    return a[1], a[2]
end }
vmSays = { REPAIR = { true, "OWNER" } }
local got = ask(DU.onTake)
check(got == "" and exited == 0 and hood.locked and not hood.open and #told == 1 and told[1].chr == pm
    and told[1].t == T.denyText("NOT_OWNER") and table.concat(vmAsks, ",") == "SALVAGE:true",
    "D4a SALVAGE refused, the hood shut and locked: nothing queued (no exit, unlock, open), still locked, the reason once; asked as a query")
vmSays = { REPAIR = { false, "RENT_LOCKED" }, SALVAGE = { true, "SHARED" } }
got = ask(DU.onRepair)
check(got == "" and exited == 0 and #told == 1 and told[1].t == T.denyText("RENT_LOCKED"),
    "D4b REPAIR refused for a rent lock: nothing queued, its own reason once")
vmSays = { SALVAGE = { true, "SHARED" } }
got = ask(DU.onTake)
check(got == full .. "ISMinidoracatTeslaTakeDriveUnitParts,close" and exited == 1 and #told == 0,
    "D4c SALVAGE granted: vanilla's queue (exit, walk, unlock, open, take, close), nothing said")
vmSays = { REPAIR = { true, "OWNER" } }
got = ask(DU.onRepair)
check(got == full .. "ISMinidoracatTeslaRepairDriveUnit,close" and #told == 0, "D4c REPAIR granted: vanilla's queue")
vmSays = { REPAIR = { true, "UNCLAIMED" }, SALVAGE = { true, "UNCLAIMED" } }
check(ask(DU.onTake) == full .. "ISMinidoracatTeslaTakeDriveUnitParts,close" and #told == 0, "D4d an unclaimed car: queued")
MinidoracatVehicleManagerAPI = nil
check(ask(DU.onTake) == full .. "ISMinidoracatTeslaTakeDriveUnitParts,close" and #told == 0, "D4d no VehicleManager: queued")
tv.parts.EngineDoor = nil
for i, g in ipairs(globals) do rawset(_G, g, before[i]) end
ItemTag = itemTagBefore
