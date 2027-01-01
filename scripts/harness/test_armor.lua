-- Armor.lua (references/upgrades.md section 4): the kit's condition is a pool of A.SOAK points that pays the covered
-- parts' losses back in full after the fact, in part order while it lasts, never above the snapshot, never twice and
-- never for an empty slot; the kit loses the points paid * 100 / its size (randomly rounded) and stops at 0 %; a pane
-- or a light knocked out comes back as a new item of the snapshot's type when the kit can pay all of it, but not one
-- taken off, not inside A.around (a player's own smash) and not while SP's smash animation runs; a changed item is
-- only re-recorded; what is covered; the parts listed once; tracking by the car, not its reused id, and only while the
-- kit has some left; the crash event only; settle before and a new snapshot after part actions (A.around); tracked
-- again after an admin's vanilla vehicle commands only; the sentry scan registered first; the server's key / empty /
-- VehicleManager check on taking TeslaArmor, TeslaFridge or the Cybertruck's TeslaRoofRack off and its slot / item
-- check on fitting them; a taken slot and Model X's hitch in use (TeslaHitchRack) refused in SP too; Project Crossed's
-- hits on a window paid before they land, nobody else's.
local check = H.check
local T = MinidoracatTesla
local MEDIA = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua"

-- Upgrades.lua and Armor.lua run here without being marked loaded and without Liftgate / Sentry: test_liftgate and
-- test_sentry load those themselves later (they wrap the vanilla actions they set up first). The order Armor.lua
-- requires the sentry and adds its minute handler is recorded instead; T.Sentry.smashing and T.Sentry.mended stand in
-- (`smashing` reads the queue as Sentry.lua's does, so SP's smash runs through H.spAction; `mended` lists the windows
-- put back, in order).
local saved = { require = require, ISInstallVehiclePart = ISInstallVehiclePart,
    ISUninstallVehiclePart = ISUninstallVehiclePart, ISSmashWindow = ISSmashWindow, instanceItem = instanceItem,
    Liftgate = T.Liftgate, Keys = T.Keys,
    VehicleUtils = VehicleUtils, IsoObjectChange = IsoObjectChange, Capability = Capability }
local order, minuteAdd = {}, Events.EveryOneMinute.Add
require = function(name)
    if name == "MinidoracatTesla/Sentry" then order[#order + 1] = "sentry"; return true end
    if name == "MinidoracatTesla/Liftgate" or name == "MinidoracatTesla/Upgrades" or name == "MinidoracatTesla/HitchRack"
        or name == "TimedActions/ISSmashWindow" then
        return true
    end
    return saved.require(name)
end
Events.EveryOneMinute.Add = function(fn) order[#order + 1] = "minute"; return minuteAdd(fn) end
T.Liftgate = { glassLast = function() end }
local mended = {}
T.Sentry = T.Sentry or {} -- the table ParkModes.lua keeps (T.Sentry or {}); server Sentry.lua fills it later
saved.smashing, saved.mended = T.Sentry.smashing, T.Sentry.mended
T.Sentry.smashing = function(car_, ...) -- as Sentry.lua's: an ISSmashWindow first on the queue, on this car's window
    local p_ = ...
    local q = ISTimedActionQueue and ISTimedActionQueue.getTimedActionQueue and ISTimedActionQueue.getTimedActionQueue()
    local a = q and q.queue[1]
    local wp = a and a.Type == "ISSmashWindow" and a.window:getPart()
    return wp and car_ == wp:getVehicle() and (p_ == nil or p_ == wp) or false
end
T.Sentry.mended = function(car_, p_) mended[#mended + 1] = p_:getId() end
-- vanilla install / uninstall on success (ISInstallVehiclePart.lua:73-99, ISUninstallVehiclePart.lua:62-69): the item
-- leaves the player's inventory for the part, or the part; vanilla's smash on the server (ISSmashWindow.lua:46-60)
-- knocks a car's pane out (self.knock here)
local vanilla = { install = 0, uninstall = 0, smash = 0 }
ISInstallVehiclePart = { complete = function(self)
    vanilla.install = vanilla.install + 1
    if self.item then
        if self.character.inv then self.character.inv[self.item] = nil end
        self.part.item = self.item
    end
    return true
end }
ISUninstallVehiclePart = { complete = function(self)
    vanilla.uninstall = vanilla.uninstall + 1
    self.part.item = nil
    return true
end }
ISSmashWindow = { complete = function(self)
    vanilla.smash = vanilla.smash + 1
    if self.knock then self.knock() end
    return true
end }
dofile(MEDIA .. "/shared/MinidoracatTesla/Upgrades.lua")
dofile(MEDIA .. "/shared/MinidoracatTesla/HitchRack.lua")
dofile(MEDIA .. "/server/MinidoracatTesla/Armor.lua")
require, Events.EveryOneMinute.Add = saved.require, minuteAdd
local A = T.Armor

-- ---------------------------------------------------------------- fakes
local itemIds = 100
local function item(full)
    itemIds = itemIds + 1
    local it = { full = full or "Base.Part", id = itemIds }
    function it:getFullType() return self.full end
    function it:getID() return self.id end
    function it:setCondition(c) self.cond = c end
    function it:setJobDelta(d) self.job = d end
    return it
end
instanceItem = function(ft) return item(ft) end
local function list(...) -- a java ArrayList<String> (VehiclePart.getItemType)
    local l = { ... }
    function l:contains(x) for _, y in ipairs(self) do if y == x then return true end end return false end
    return l
end
-- slot: the part takes an item (VehiclePart.isInventoryItemUninstalled reads its itemType); one made with an item does
local function part(id, o)
    o = o or {}
    local p = { id = id, cat = o.cat, item = o.item, window = o.window, light = o.light, cond = o.cond or 100,
        sets = 0, refits = 0, tbl = o.tbl, box = o.box, content = 0, types = o.types, slot = o.item ~= nil or o.types ~= nil }
    function p:getItemType() return self.types end
    function p:getId() return self.id end
    function p:getCategory() return self.cat end
    function p:getWindow() return self.window end
    function p:getLight() return self.light end
    function p:getInventoryItem() return self.item end
    function p:setInventoryItem(it) self.refits = self.refits + 1; self.item = it end
    function p:isInventoryItemUninstalled() return self.slot and self.item == nil end
    function p:getCondition() return self.cond end
    function p:setCondition(c) self.sets = self.sets + 1; self.cond = c end
    function p:setModelVisible() end
    function p:getTable(name) return self.tbl and self.tbl[name] end
    function p:getItemContainer() return self.box end
    function p:isContainer() return false end -- a kit or rack here has no box of its own (test_upgrades has)
    function p:getContainerContentAmount() return self.content end
    function p:getMechanicSkillInstaller() return 2 end
    function p:doInventoryItemStats(it, skill) self.stats = (self.stats or 0) + 1; self.statsArgs = { it, skill } end
    return p
end
local nextId = 9000
-- a Model Y's shielded parts and some it leaves alone; kit = "Inner" / "Outer" / nil, at 100 %
local function car(kit, id)
    nextId = nextId + 1
    local v = { id = id or nextId, list = {}, parts = {}, condTx = 0, winTx = 0, itemTx = 0, keyId = 4242, byIndex = 0 }
    local function add(p) v.list[#v.list + 1] = p; v.parts[p.id] = p; p.getVehicle = function() return v end end
    add(part("DoorFrontLeft", { cat = "door", item = item() }))
    add(part("EngineDoor", { cat = "bodywork", item = item() }))
    add(part("WindowFrontLeft", { item = item(), window = {} }))
    add(part("HeadlightLeft", { item = item(), light = {} }))
    add(part("Engine"))
    add(part("GasTank", { item = item() }))
    add(part("TireFrontLeft", { cat = "tire", item = item() }))
    add(part("Battery", { item = item() }))
    add(part("TruckBed", { cat = "bodywork", item = item(), box = { n = 0, isEmpty = function(b) return b.n == 0 end } }))
    add(part("TeslaArmor", { cat = "upgrade", item = kit and item("Base.MinidoracatTesla_Armor" .. kit) or nil,
        types = list("Base.MinidoracatTesla_ArmorInner", "Base.MinidoracatTesla_ArmorOuter") }))
    add(part("TeslaFridge", { cat = "upgrade", item = item("Base.MinidoracatTesla_Fridge"), types = list("Base.MinidoracatTesla_Fridge"),
        tbl = { uninstall = { requireEmpty = "true" } }, box = { n = 0, isEmpty = function(b) return b.n == 0 end } }))
    add(part("TeslaRoofRack", { cat = "upgrade", item = item("Base.MinidoracatTesla_RoofRack"),
        types = list("Base.MinidoracatTesla_RoofRack", "Base.MinidoracatTesla_RoofRackDeck", "Base.MinidoracatTesla_RoofRackBed"),
        tbl = { uninstall = { requireEmpty = "true" } }, box = { n = 0, isEmpty = function(b) return b.n == 0 end } }))
    function v:getId() return self.id end
    function v:getPartCount() return #self.list end
    function v:getPartByIndex(i) self.byIndex = self.byIndex + 1; return self.list[i + 1] end
    function v:getPartById(pid) return self.parts[pid] end
    function v:transmitPartCondition() self.condTx = self.condTx + 1 end
    function v:transmitPartWindow() self.winTx = self.winTx + 1 end
    function v:transmitPartItem() self.itemTx = self.itemTx + 1 end
    function v:getKeyId() return self.keyId end
    function v:setNeedPartsUpdate(b) self.partsUpdate = b end
    H.addVehicle(v)
    return v
end
local function cond(v, pid) return v.parts[pid].cond end
local function hit(v, pid, c) v.parts[pid].cond = c end
local function kitc(v) return v.parts.TeslaArmor.cond end
local function knock(p) p.item, p.cond = nil, 0 end -- VehicleWindow.damage / damageHeadlight at 0

H.section("Armor: order and paying")
check(order[1] == "sentry" and order[2] == "minute" and #order == 2,
    "Armor.lua requires the sentry before adding its minute handler (sentry scans the loss first)")

local v = car("Inner")
T.Init.Armor(v, v.parts.TeslaArmor) -- load: the part init tracks it
check(A.cars[v.id] and A.cars[v.id].v == v, "init with a kit and an id: tracked")
hit(v, "DoorFrontLeft", 60); hit(v, "WindowFrontLeft", 60); hit(v, "Engine", 40)
H.fire("EveryOneMinute")
check(cond(v, "DoorFrontLeft") == 100 and cond(v, "WindowFrontLeft") == 100 and cond(v, "Engine") == 100,
    "Inner: door and window 100 -> 60, Engine (no item) 100 -> 40, all given back in full")
check(kitc(v) == 77, "the kit pays the 140 points: 140 * 100 / 600 = 23.3, rounded down at roll 0.5 (100 -> 77)")
check(v.winTx == 1 and v.condTx == 4, "conditions sent (the three parts and the kit), the window's state too")
H.fire("EveryOneMinute")
check(cond(v, "DoorFrontLeft") == 100 and kitc(v) == 77 and v.condTx == 4, "next minute with no new loss: nothing paid again")
hit(v, "DoorFrontLeft", 50)
H.fire("EveryOneMinute")
check(cond(v, "DoorFrontLeft") == 100 and kitc(v) == 69, "a second hit counts from the last snapshot: 50 paid, 8.3 -> 8 off (77 -> 69)")

local o = car("Outer")
A.track(o) -- OnSpawnVehicleEnd
hit(o, "EngineDoor", 60); hit(o, "HeadlightLeft", 20); hit(o, "GasTank", 92)
A.settle(o)
check(cond(o, "EngineDoor") == 100 and cond(o, "HeadlightLeft") == 100 and cond(o, "GasTank") == 100,
    "Outer: hood 60, light 20, battery 92 all back to 100")
check(kitc(o) == 89, "...128 points off a 1200 kit: 10.7, rounded up at roll 0.5 (100 -> 89)")
do
    local bed, gas, door_ = o.parts.TruckBed, o.parts.GasTank, o.parts.EngineDoor
    local tx = o.itemTx
    hit(o, "TruckBed", 60)
    A.settle(o)
    check(cond(o, "TruckBed") == 100 and bed.stats == 1 and bed.statsArgs[1] == bed.item and bed.statsArgs[2] == 2
        and o.itemTx == tx + 1, "a bed given back (60 -> 100): its box sized again from the item (doInventoryItemStats), the item sent")
    check(not gas.stats and not door_.stats, "the battery (its content is the charge) and a door (no container): not resized")
end
o.byIndex = 0
hit(o, "DoorFrontLeft", 90)
H.fire("EveryOneMinute")
check(o.byIndex == 0 and cond(o, "DoorFrontLeft") == 100, "the parts are listed once: a minute reads the list, not the car's parts")

-- random rounding: whatever the roll, the kit loses floor or ceil of loss * 100 / size and the part is whole again
local okRound, okBack = true, true
for loss = 1, 99, 7 do
    for _, r in ipairs({ 0, 0.3, 0.7, 0.999 }) do
        H.setRand(r)
        for _, kit in ipairs({ "Inner", "Outer" }) do
            local c = car(kit)
            A.track(c)
            hit(c, "DoorFrontLeft", 100 - loss)
            A.settle(c)
            local paid, x = 100 - kitc(c), loss * 100 / A.SOAK["Base.MinidoracatTesla_Armor" .. kit]
            okRound = okRound and (paid == math.floor(x) or paid == math.ceil(x))
            okBack = okBack and cond(c, "DoorFrontLeft") == 100
            H.removeVehicle(c); A.cars[c.id] = nil
        end
    end
end
H.setRand(0.5)
check(okRound, "the kit loses loss * 100 / size rounded down or up at random (Inner and Outer, losses 1-99)")
check(okBack, "...and the part is back to its snapshot")

H.section("Armor: a kit running out")
v = car("Inner")
v.parts.TeslaArmor.cond = 5 -- 30 points left
A.track(v)
hit(v, "DoorFrontLeft", 60); hit(v, "WindowFrontLeft", 80)
H.fire("EveryOneMinute")
check(cond(v, "DoorFrontLeft") == 90 and cond(v, "WindowFrontLeft") == 80 and kitc(v) == 0,
    "30 points left: the first part in order partly back (60 -> 90), the next not (80), the kit at 0")
H.fire("EveryOneMinute")
check(A.cars[v.id] == nil, "the next minute: spent, untracked")
hit(v, "DoorFrontLeft", 70)
H.fire("EveryOneMinute")
check(cond(v, "DoorFrontLeft") == 70, "...and the car takes the loss itself")
local spent = car("Outer")
spent.parts.TeslaArmor.cond = 0
T.Init.Armor(spent, spent.parts.TeslaArmor)
check(A.cars[spent.id] == nil and A.settle(spent) == false, "a spent kit (0 %) on load: not tracked, nothing settled")

H.section("Armor: a pane or a light knocked out")
local function knockable(kit)
    local c = car(kit)
    c.parts.WindowFrontLeft.item = item("Base.FrontWindow2") -- the part takes 1, 2 or 3: not the first
    c.parts.HeadlightLeft.item = item("Base.LightBulb")
    A.track(c)
    return c, c.parts.WindowFrontLeft, c.parts.HeadlightLeft
end
local pane, lamp
v, pane, lamp = knockable("Inner")
local tx = v.itemTx
knock(pane); knock(lamp)
mended = {}
H.fire("EveryOneMinute")
check(pane.refits == 1 and pane.item and pane.item.full == "Base.FrontWindow2" and pane.cond == 100 and pane.item.cond == 100,
    "a pane knocked out: a new one of the snapshot's type (FrontWindow2, not the part's first) at its condition (100)")
check(lamp.refits == 1 and lamp.item and lamp.item.full == "Base.LightBulb" and lamp.cond == 100, "a light the same")
check(v.itemTx == tx + 2 and kitc(v) == 67, "both items sent; the kit pays both whole (200 points: 33.3 -> 33, 100 -> 67)")
check(#mended == 1 and mended[1] == "WindowFrontLeft", "the pane put back moves the sentry's baseline for it (T.Sentry.mended); a light has none")
check(v.partsUpdate == true, "a light put back asks for the parts update (lit again on a parked car)")
H.fire("EveryOneMinute")
check(pane.refits == 1 and kitc(v) == 67, "...once: the new pane is the snapshot from then on")
-- an early settle (A.around: an action, here with refit) lets the sentry look first: it must see the pane out before
-- the kit puts it back (its minute scan runs before A.minute)
v, pane = knockable("Inner")
knock(pane)
local seen
T.Sentry.look = function(car_) if car_ == v then seen = pane.item == nil end end
A.around(v, function() end, true)
T.Sentry.look = nil
check(seen == true and pane.refits == 1, "A.around with refit: the sentry looks before the kit puts the pane back")

v, pane = knockable("Inner")
knock(pane)
A.settle(v) -- A.around's settle: no refit
A.settle(v, true)
check(pane.refits == 0 and pane.item == nil and kitc(v) == 100, "knocked out inside A.around (no refit): left out, and not refitted later")
v, pane, lamp = knockable("Inner")
local function smash(p) return { Type = "ISSmashWindow", window = { _class = "VehicleWindow", getPart = function() return p end } } end
H.spAction(ISSmashWindow, smash(pane), function()
    knock(pane); knock(lamp)
    H.fire("EveryOneMinute")
end)
H.fire("EveryOneMinute")
check(pane.refits == 0 and pane.item == nil, "SP's smash animation on a pane (T.Sentry.smashing): that pane left out, recorded gone")
check(lamp.refits == 1 and lamp.item ~= nil and kitc(v) == 83, "...a light knocked out meanwhile: refitted and paid (100 points: 16.7 -> 17)")
v, pane = knockable("Inner")
pane.item = nil -- taken off: vanilla's uninstall keeps the condition (VehiclePart.java:184-221)
H.fire("EveryOneMinute")
pane.cond = 0
H.fire("EveryOneMinute")
check(pane.refits == 0 and pane.item == nil and pane.cond == 0 and kitc(v) == 100,
    "a pane taken off (condition kept): never refitted, not even at 0 later, and its empty slot not paid for")
v, pane = knockable("Inner")
v.parts.TeslaArmor.cond = 10 -- 60 points: not a whole pane
knock(pane)
H.fire("EveryOneMinute")
check(pane.refits == 0 and pane.item == nil and kitc(v) == 10, "the kit cannot pay the whole pane (60 < 100): not refitted, nothing paid")
v.parts.TeslaArmor.cond = 100
H.fire("EveryOneMinute")
check(pane.refits == 0, "...nor later with the kit full again (recorded gone)")

v, pane = knockable("Inner")
hit(v, "DoorFrontLeft", 60)
local win = { _class = "VehicleWindow" }
function win:getPart() return pane end
ISSmashWindow.complete({ window = win, knock = function() knock(pane) end })
check(vanilla.smash == 2 and cond(v, "DoorFrontLeft") == 100 and pane.item == nil,
    "a player's smash (ISSmashWindow.complete): the loss from before paid first (door 60 -> 100), the pane left out")
H.fire("EveryOneMinute")
check(pane.refits == 0 and pane.item == nil, "...and not refitted the next minute")
ISSmashWindow.complete({ window = { _class = "IsoWindow" } })
check(vanilla.smash == 3, "a house window: vanilla's complete as is")
v, pane = knockable("Inner")
H.spAction(ISSmashWindow, smash(pane), function()
    pane.cond = 0 -- SP's swing on a rolled-down pane: condition 0, the item stays (VehicleWindow.java:63-74)
    H.fire("EveryOneMinute")
    check(pane.cond == 0 and kitc(v) == 100, "SP's smash on a rolled-down pane (item kept at 0): a minute mid-swing leaves it out")
end)
v, pane = knockable("Inner")
H.spAction(ISSmashWindow, smash(pane), function() pane.cond = 0 end) -- no minute mid-swing; SP: vanilla's complete does nothing
H.fire("EveryOneMinute")
check(pane.cond == 0 and pane.item ~= nil and pane.refits == 0 and kitc(v) == 100,
    "...nor complete's settle with the action already off the queue (the pane named by complete), nor the next minute")
-- complete's early settle lets the sentry look. SP: the pane being smashed is left out (Java broke it before complete;
-- Sentry's own smash hook reports it with the smasher's name, or not at all for the owner). MP: vanilla breaks it
-- inside, after the look, so a hit on it from before is seen there and reported (rounds 4, 5 Codex)
v, pane = knockable("Inner")
local looked, skipped, seenCond
T.Sentry.look = function(car_, ...) if car_ == v then looked, skipped = true, ... end end
H.side(false, false)
H.spAction(ISSmashWindow, smash(pane), function() pane.cond = 0 end)
H.side(false, true)
local spSkip, spPane = skipped, pane
v, pane = knockable("Inner")
pane.cond = 80 -- another hit on that pane since the last minute
looked, skipped = false, nil
T.Sentry.look = function(car_, ...) if car_ == v then looked, skipped, seenCond = true, ..., pane.cond end end
ISSmashWindow.complete({ window = smash(pane).window, knock = function() knock(pane) end })
T.Sentry.look = nil
check(spSkip == spPane and looked and skipped == nil and seenCond == 80,
    "smash complete's early settle: SP hands the sentry the smashed pane to leave out; MP leaves none out, the hit before seen")
v, pane = knockable("Inner")
pane.cond = 80 -- a zombie's hit since the last minute
-- an Armor Glass smash: Truck.lua's complete (wrapped inside this one) takes 34 in its own A.around
ISSmashWindow.complete({ window = smash(pane).window, knock = function() A.around(v, function() pane.cond = pane.cond - 34 end) end })
check(pane.cond == 46 and pane.item ~= nil and kitc(v) == 100,
    "an Armor Glass smash through both wraps: the pane's loss from before not given back either (80 -> 46), the kit pays nothing")
H.fire("EveryOneMinute")
check(pane.cond == 46 and kitc(v) == 100, "...nor the next minute")

H.section("Armor: what is left alone")
v = car("Inner")
A.track(v)
pane = v.parts.WindowFrontLeft
pane.item, pane.cond = item(), 50 -- another pane, worse
hit(v, "DoorFrontLeft", 70)
v.parts.DoorFrontLeft.item = item() -- a door swapped
A.settle(v)
check(pane.cond == 50 and cond(v, "DoorFrontLeft") == 70 and kitc(v) == 100, "item changed: nothing given back, nothing paid")
A.settle(v)
check(pane.cond == 50, "item changed: the new one is the snapshot from then on")
hit(v, "TireFrontLeft", 50); hit(v, "Battery", 50)
A.settle(v)
check(cond(v, "TireFrontLeft") == 50 and cond(v, "Battery") == 50 and kitc(v) == 100, "tyres and the 12 V battery are not covered")
v.parts.DoorFrontLeft.item = nil
A.settle(v)
hit(v, "DoorFrontLeft", 40) -- zombies pick an empty door slot too (BaseVehicle.java:9596-9599)
A.settle(v)
check(cond(v, "DoorFrontLeft") == 40 and kitc(v) == 100, "an empty slot losing condition: nothing paid")
v = car("Inner")
hit(v, "DoorFrontLeft", 50) -- worn before the kit went on
A.track(v)
hit(v, "DoorFrontLeft", 80) -- mended
A.settle(v)
check(cond(v, "DoorFrontLeft") == 80 and v.parts.DoorFrontLeft.sets == 0, "condition up: snapshot only")
hit(v, "DoorFrontLeft", 60)
A.settle(v)
check(cond(v, "DoorFrontLeft") == 80, "...the next loss counts from it (60 -> 80): old wear is not mended")
do -- a script swapped (debug): the part count changes
    local rear = part("DoorRearLeft", { cat = "door", item = item() })
    rear.getVehicle = function() return v end
    v.list[#v.list + 1], v.parts.DoorRearLeft = rear, rear
    hit(v, "DoorFrontLeft", 70)
    knock(v.parts.WindowFrontLeft)
    check(pcall(A.settle, v, true), "part count changed with a pane knocked out: a refit pass lists again, no error")
    check(cond(v, "DoorFrontLeft") == 70 and v.parts.WindowFrontLeft.item == nil,
        "part count changed: listed again, that pass only records")
    hit(v, "DoorRearLeft", 50)
    A.settle(v)
    check(cond(v, "DoorRearLeft") == 100, "...the new part counts from then on")
end

H.section("Armor: tracking")
v = car("Inner", -1)
A.track(v)
check(A.cars[-1] == nil, "an id not given yet (-1): not tracked")
v.id = 9500; H.addVehicle(v)
A.track(v) -- OnSpawnVehicleEnd: the id is there now
check(A.cars[9500] and A.cars[9500].v == v, "OnSpawnVehicleEnd tracks it once it has an id")
v.parts.TeslaArmor.item = nil
T.UninstallComplete.Armor(v, v.parts.TeslaArmor)
check(A.cars[9500] == nil, "kit taken off: untracked")
v.parts.TeslaArmor.item = item("Base.MinidoracatTesla_ArmorInner")
T.InstallComplete.Armor(v, v.parts.TeslaArmor)
check(A.cars[9500] and A.cars[9500].v == v, "kit fitted: tracked")
-- unloaded; another car gets the id
H.removeVehicle(v)
local stranger = car(nil, 9500)
hit(stranger, "DoorFrontLeft", 10)
check(A.settle(stranger) == false and cond(stranger, "DoorFrontLeft") == 10, "id reused by a car without a kit: the old snapshot does nothing")
H.fire("EveryOneMinute")
check(A.cars[9500] == nil, "minute: the entry of a car no longer under its id leaves")
local reuse = car("Inner", 9500)
A.track(reuse)
H.removeVehicle(reuse)
local reuse2 = car("Outer", 9500)
hit(reuse2, "Engine", 10) -- no item on either car: only the car itself tells them apart
check(A.settle(reuse2) == false and cond(reuse2, "Engine") == 10,
    "id reused by another car with a kit: not settled with the old car's snapshot")
A.track(reuse2)
hit(reuse2, "Engine", 0)
A.settle(reuse2)
check(cond(reuse2, "Engine") == 10, "...its own snapshot from load on: 10 -> 0 back to 10")
local bare = car(nil)
A.cars[bare.id] = { v = bare }
H.fire("EveryOneMinute")
check(A.cars[bare.id] == nil, "minute: a car without a kit leaves")

H.section("Armor: when")
v = car("Inner")
A.track(v)
local driver = H.player({ name = "drv" })
driver.vehicle = v
hit(v, "DoorFrontLeft", 60)
H.fire("OnPlayerGetDamage", driver, "WEAPONHIT", 5)
H.fire("OnPlayerGetDamage", driver, "FALLDOWN", 5)
check(cond(v, "DoorFrontLeft") == 60, "other damage kinds: no settling")
knock(v.parts.WindowFrontLeft)
H.fire("OnPlayerGetDamage", driver, "CARCRASHDAMAGE", 5)
check(cond(v, "DoorFrontLeft") == 100 and v.parts.WindowFrontLeft.refits == 1,
    "CARCRASHDAMAGE: the car settles at once, a pane knocked out in the crash refitted")
local walker = H.player({ name = "walk" })
H.fire("OnPlayerGetDamage", walker, "CARCRASHDAMAGE", 5)
check(true, "CARCRASHDAMAGE on someone not in a car: nothing")
H.side(false, true)
local mech = H.player({ name = "mech" }) -- no UseMechanicsCheat: vanilla refuses the command (VehicleCommands.lua:30)
hit(v, "DoorFrontLeft", 60)
H.fire("OnClientCommand", "vehicle", "setPartCondition", mech, { vehicle = v.id, part = "DoorFrontLeft", condition = 60 })
H.fire("OnClientCommand", "vehicle", "repair", mech, { vehicle = v.id })
A.settle(v)
check(cond(v, "DoorFrontLeft") == 100, "a non-admin's setPartCondition / repair (refused by vanilla): no new snapshot, still given back")
hit(v, "DoorFrontLeft", 60)
local realPerm = checkPermissions
checkPermissions = function() return true end -- the connection dropped after vanilla refused: reads true for anyone
H.fire("OnClientCommand", "vehicle", "setPartCondition", mech, { vehicle = v.id, part = "DoorFrontLeft", condition = 60 })
checkPermissions = realPerm
A.settle(v)
check(cond(v, "DoorFrontLeft") == 100, "a non-admin whose connection is gone (checkPermissions true): no new snapshot, still given back")
local admin = H.player({ name = "adm", admin = true })
hit(v, "DoorFrontLeft", 50) -- an admin sets the condition (vanilla VehicleCommands setPartCondition)
H.fire("OnClientCommand", "vehicle", "setPartCondition", admin, { vehicle = v.id, part = "DoorFrontLeft", condition = 50 })
A.settle(v)
check(cond(v, "DoorFrontLeft") == 50, "after an admin's setPartCondition: new snapshot, not given back")
hit(v, "EngineDoor", 40)
H.fire("OnClientCommand", "vehicle", "repairPart", admin, { vehicle = v.id })
A.settle(v)
check(cond(v, "EngineDoor") == 40, "after vanilla repairPart: new snapshot")
hit(v, "EngineDoor", 30)
H.fire("OnClientCommand", "vehicle", "crash", admin, { vehicle = v.id })
A.settle(v)
check(cond(v, "EngineDoor") == 40, "other vanilla commands leave the snapshot (30 back to 40)")
hit(v, "TeslaArmor", 0)
H.fire("EveryOneMinute")
check(A.cars[v.id] == nil, "the kit at 0: untracked")
hit(v, "TeslaArmor", 50)
H.fire("OnClientCommand", "vehicle", "setPartCondition", admin, { vehicle = v.id, part = "TeslaArmor", condition = 50 })
check(A.cars[v.id] and A.cars[v.id].v == v, "an admin sets the spent kit back (50): tracked again")
-- part actions: what is owed is given back first, the action's own change kept (A.around)
hit(v, "WindowFrontLeft", 70)
local tyre = item()
v.parts.TireFrontLeft.item = nil
ISInstallVehiclePart.complete({ vehicle = v, part = v.parts.TireFrontLeft, item = tyre, character = admin })
check(cond(v, "WindowFrontLeft") == 100 and v.parts.TireFrontLeft.item == tyre and vanilla.install == 1,
    "a tyre fitted: the window's loss from before is still given back (70 -> 100), not dropped by a new snapshot")
local k0 = kitc(v)
A.settle(v)
check(cond(v, "WindowFrontLeft") == 100 and kitc(v) == k0, "...and only once")
hit(v, "WindowFrontLeft", 65)
H.side(false, false)
ISUninstallVehiclePart.complete({ vehicle = v, part = v.parts.TireFrontLeft, character = admin })
H.side(false, true)
check(cond(v, "WindowFrontLeft") == 100 and v.parts.TireFrontLeft.item == nil and vanilla.uninstall == 1,
    "SP, the tyre taken off: the window's loss given back first (65 -> 100)")
hit(v, "WindowFrontLeft", 60)
A.around(v, function() v.parts.EngineDoor.cond = 0 end) -- e.g. vanilla's engine-parts salvage on a covered part
check(cond(v, "WindowFrontLeft") == 100 and cond(v, "EngineDoor") == 0,
    "A.around: what is owed given back first (60 -> 100), the action's 40 -> 0 kept")
H.fire("EveryOneMinute")
check(cond(v, "EngineDoor") == 0 and cond(v, "WindowFrontLeft") == 100, "...the next minute gives none of it back")

H.section("Armor: taking an upgrade off (server)")
T.Keys = { card = function(p) return p.card end, phoneKey = function() return nil end }
VehicleUtils = setmetatable({ CheckForUnlockedDoorsWindows = function(car) return car.open == true end },
    { __index = saved.VehicleUtils })
IsoObjectChange = { MECHANIC_ACTION_DONE = "mechanicActionDone" }
Capability = setmetatable({ UseMechanicsCheat = "UseMechanicsCheat" }, { __index = saved.Capability })
local function player(name, o)
    local p = H.player(o or {})
    p.name, p.changes = name, {}
    function p:sendObjectChange(what, args) self.changes[#self.changes + 1] = { what = what, success = args.success } end
    return p
end
local function lastDeny()
    local m = H.sent[#H.sent]
    return m and m.command == "deny" and m.args.reason or nil
end
local function takeOff(chr, car_, pid)
    H.sent = {}
    local before = vanilla.uninstall
    local r = ISUninstallVehiclePart.complete({ vehicle = car_, part = car_.parts[pid], character = chr })
    return r, vanilla.uninstall > before
end
v = car("Inner")
A.track(v)
hit(v, "WindowFrontLeft", 60)
local kit = v.parts.TeslaArmor.item
local thief = player("thief")
local r, ran = takeOff(thief, v, "TeslaArmor")
check(r == false and not ran and v.parts.TeslaArmor.item == kit, "no key, locked car: refused, kit stays, vanilla complete not run")
check(lastDeny() == "CAR_LOCKED" and v.itemTx == 1 and thief.changes[1] and thief.changes[1].success == false,
    "refused: told why (CAR_LOCKED), part sent again, mechanics window flashes red")
check(cond(v, "WindowFrontLeft") == 60, "refused: no settling around it (the window's loss waits for the minute)")
A.settle(v)
check(cond(v, "WindowFrontLeft") == 100, "...nor a new snapshot: the minute still gives it back (60 -> 100)")
r, ran = takeOff(thief, v, "TeslaFridge")
check(r == false and not ran and v.parts.TeslaFridge.item ~= nil, "no key: the fridge stays too")
r, ran = takeOff(thief, v, "TeslaRoofRack")
check(r == false and not ran and v.parts.TeslaRoofRack.item ~= nil, "no key: the roof rack stays too (its load is open, the rack is not)")
r, ran = takeOff(thief, v, "Battery")
check(r == true and ran, "any other part: vanilla as is (its own client test)")
v.open = true
r, ran = takeOff(thief, v, "TeslaArmor")
check(r == true and ran and v.parts.TeslaArmor.item == nil, "a door unlocked or open (vanilla's rule): anyone may")
v = car("Inner")
v.parts.TeslaArmor.cond = 100
local owner = player("owner", { keys = { [v.keyId] = true } })
r, ran = takeOff(owner, v, "TeslaArmor")
check(r == true and ran, "this car's key on the player: allowed")
v = car("Outer")
local carded = player("carded")
carded.card = {}
r, ran = takeOff(carded, v, "TeslaArmor")
check(r == true and ran, "this car's key card (this mod's key): allowed")
v = car("Inner")
SandboxVars.VehicleEasyUse = true
r, ran = takeOff(thief, v, "TeslaArmor")
SandboxVars.VehicleEasyUse = false
check(r == true and ran, "VehicleEasyUse: allowed")
v = car("Inner")
r, ran = takeOff(player("adm", { admin = true }), v, "TeslaArmor")
check(r == true and ran, "an admin's mechanics cheat: allowed")
v.parts.TeslaRoofRack.box.n = 1
r, ran = takeOff(player("adm", { admin = true }), v, "TeslaRoofRack")
check(r == false and not ran and v.parts.TeslaRoofRack.item ~= nil,
    "...not a rack with something on it (a transfer the server has taken on would still land in the slot)")
v.parts.TeslaRoofRack.box.n = 0
r, ran = takeOff(player("adm", { admin = true }), v, "TeslaRoofRack")
check(r == true and ran, "...emptied first: allowed")
H.side(false, false)
v = car("Inner")
for _, id in ipairs({ "TeslaRoofRack", "TeslaFridge" }) do
    v.parts[id].box.n = 1
    r, ran = takeOff(player("cheat"), v, id)
    check(r == false and not ran and v.parts[id].item ~= nil, "...SP, whose cheat skips vanilla's test: " .. id .. " with something in it stays")
    v.parts[id].box.n = 0
    r, ran = takeOff(player("cheat"), v, id)
    check(r == true and ran, "...emptied: off, no key asked for")
end
H.side(false, true)
v = car("Inner")
r, ran = takeOff(player("unverified", { admin = true, num = 1 }), v, "TeslaArmor")
check(r == false and not ran and v.parts.TeslaArmor.item ~= nil and lastDeny() == "CAR_LOCKED",
    "mechanics privilege without owner authority cannot remove a locked car's upgrade")
-- the connection gone (checkPermissions reads true for anyone) or the role stale (a split-screen guest's): both refused
local realCheck = checkPermissions
checkPermissions = function() return true end
v = car("Inner")
r, ran = takeOff(player("gone"), v, "TeslaArmor")
check(r == false and not ran and v.parts.TeslaArmor.item ~= nil and lastDeny() == "CAR_LOCKED",
    "no connection (checkPermissions true) but the role without the cheat: refused, still locked")
checkPermissions = realCheck
v = car("Inner")
local stale = player("guest")
function stale:getRole() return { hasCapability = function() return true end } end
r, ran = takeOff(stale, v, "TeslaArmor")
check(r == false and not ran and v.parts.TeslaArmor.item ~= nil and lastDeny() == "CAR_LOCKED",
    "the role says admin but the connection does not (a demoted host's guest): refused")

v = car("Inner")
owner = player("owner", { keys = { [v.keyId] = true } })
v.parts.TeslaFridge.box.n = 2
r, ran = takeOff(owner, v, "TeslaFridge")
check(r == false and not ran and v.parts.TeslaFridge.item ~= nil and lastDeny() == nil,
    "fridge with food in it: refused even with the key (requireEmpty), no message")
v.parts.TeslaFridge.box.n = 0
v.parts.TeslaFridge.content = 1
r, ran = takeOff(owner, v, "TeslaFridge")
check(r == false and not ran, "fridge with a content amount: refused")
v.parts.TeslaFridge.content = 0
r, ran = takeOff(owner, v, "TeslaFridge")
check(r == true and ran, "empty fridge, key: allowed")
v.parts.TeslaRoofRack.box.n = 1
r, ran = takeOff(owner, v, "TeslaRoofRack")
check(r == false and not ran and v.parts.TeslaRoofRack.item ~= nil, "roof rack with something on it: refused even with the key (requireEmpty)")
v.parts.TeslaRoofRack.box.n = 0
r, ran = takeOff(owner, v, "TeslaRoofRack")
check(r == true and ran, "empty roof rack, key: allowed")

v = car("Inner")
owner = player("owner", { keys = { [v.keyId] = true } })
local asked
MinidoracatVehicleManagerAPI = { canUse = function(p, car_, code) asked = code; return p == owner, "NOT_SHARED" end }
r, ran = takeOff(player("member", { keys = { [v.keyId] = true } }), v, "TeslaArmor")
check(r == false and not ran and asked == "SALVAGE" and lastDeny() == "NOT_OWNER",
    "VehicleManager says no (SALVAGE): refused even with the key, NOT_OWNER")
asked = nil
r, ran = takeOff(player("member", { keys = { [v.keyId] = true } }), v, "TeslaRoofRack")
check(r == false and not ran and asked == "SALVAGE" and v.parts.TeslaRoofRack.item ~= nil,
    "...the roof rack as well (asked SALVAGE again)")
r, ran = takeOff(owner, v, "TeslaRoofRack")
check(r == true and ran, "...and the owner VehicleManager allows takes the empty rack off")
MinidoracatVehicleManagerAPI = { canUse = function() return false, "RENT_LOCKED" end }
r = takeOff(owner, v, "TeslaArmor")
check(r == false and lastDeny() == "RENT_LOCKED", "VehicleManager's own reasons are kept")
MinidoracatVehicleManagerAPI = { canUse = function() return true, "UNCLAIMED" end }
r, ran = takeOff(thief, v, "TeslaArmor")
check(r == false and not ran, "VehicleManager says yes (an unclaimed car) but no key on a locked car: refused")
r, ran = takeOff(owner, v, "TeslaArmor")
check(r == true and ran, "VehicleManager yes and the key: allowed")
MinidoracatVehicleManagerAPI = nil

v = car("Inner")
H.side(false, false)
r, ran = takeOff(thief, v, "TeslaArmor")
H.side(false, true)
check(r == true and ran, "SP: no server check (vanilla's own test on this machine)")

H.section("Armor: fitting an upgrade (server)")
-- a player holding `items` in the main inventory (ItemContainer.contains: that container only, ItemContainer.java:693)
local function fitter(name, ...)
    local p = player(name)
    p.inv = {}
    for _, it in ipairs({ ... }) do p.inv[it] = true end
    function p:getInventory()
        local inv = self.inv
        return { contains = function(_, it) return inv[it] == true end, haveThisKeyId = function() return nil end }
    end
    return p
end
local function fit(chr, car_, pid, it)
    H.sent = {}
    local before = vanilla.install
    local r = ISInstallVehiclePart.complete({ vehicle = car_, part = car_.parts[pid], item = it, character = chr })
    return r, vanilla.install > before
end
v = car(nil)
v.open = true -- a door unlocked: the key rule passes, these are the slot / item checks
local kitA, kitB = item("Base.MinidoracatTesla_ArmorInner"), item("Base.MinidoracatTesla_ArmorOuter")
local pa, pb = fitter("a", kitA), fitter("b", kitB)
r, ran = fit(pa, v, "TeslaArmor", kitA)
check(r == true and ran and v.parts.TeslaArmor.item == kitA and pa.inv[kitA] == nil, "empty slot, A's kit in A's inventory: fitted")
v.itemTx = 0
r, ran = fit(pb, v, "TeslaArmor", kitB)
check(r == false and not ran and v.parts.TeslaArmor.item == kitA and pb.inv[kitB] == true,
    "B's install completes second on the same slot: refused, A's kit stays on the car, B keeps his")
check(v.itemTx == 1 and pb.changes[1] and pb.changes[1].success == false and #H.sent == 0,
    "refused: the part sent again, B's mechanics window flashes red, no deny message")
v.parts.TeslaArmor.item = nil
r, ran = fit(pb, v, "TeslaArmor", item("Base.MinidoracatTesla_ArmorOuter"))
check(r == false and not ran and v.parts.TeslaArmor.item == nil, "an item not in the player's main inventory: refused")
r, ran = fit(pb, v, "TeslaArmor", nil)
check(r == false and not ran, "no item at all: refused")
local fr = item("Base.MinidoracatTesla_Fridge")
pb.inv[fr] = true
r, ran = fit(pb, v, "TeslaArmor", fr)
check(r == false and not ran and v.parts.TeslaArmor.item == nil and pb.inv[fr] == true,
    "an item the slot does not take (the fridge into TeslaArmor): refused, kept")
v.parts.TeslaFridge.item = nil
r, ran = fit(pb, v, "TeslaFridge", fr)
check(r == true and ran and v.parts.TeslaFridge.item == fr, "the fridge into an empty TeslaFridge: fitted")
local fr2 = item("Base.MinidoracatTesla_Fridge")
pa.inv[fr2] = true
r, ran = fit(pa, v, "TeslaFridge", fr2)
check(r == false and not ran and v.parts.TeslaFridge.item == fr and pa.inv[fr2] == true, "a second fridge on a fitted one: refused")
v.parts.TeslaRoofRack.item = nil
r, ran = fit(pa, v, "TeslaRoofRack", fr2)
check(r == false and not ran and v.parts.TeslaRoofRack.item == nil and pa.inv[fr2] == true,
    "a fridge into TeslaRoofRack: refused, kept")
local rack = item("Base.MinidoracatTesla_RoofRack")
pa.inv[rack] = true
r, ran = fit(pa, v, "TeslaRoofRack", rack)
check(r == true and ran and v.parts.TeslaRoofRack.item == rack, "the roof rack into an empty TeslaRoofRack: fitted")
local rack2 = item("Base.MinidoracatTesla_RoofRackDeck")
pb.inv[rack2] = true
r, ran = fit(pb, v, "TeslaRoofRack", rack2)
check(r == false and not ran and v.parts.TeslaRoofRack.item == rack and pb.inv[rack2] == true,
    "a second roof rack (the platform) on a fitted one (two players at once): refused, kept")
v.parts.TeslaRoofRack.item = nil
v.open = false
local rack3 = item("Base.MinidoracatTesla_RoofRackDeck")
local outsider = fitter("c", rack3)
r, ran = fit(outsider, v, "TeslaRoofRack", rack3)
check(r == false and not ran and v.parts.TeslaRoofRack.item == nil and outsider.inv[rack3] == true and lastDeny() == "CAR_LOCKED",
    "a locked car, no key: no roof rack forced on (told CAR_LOCKED), the rack kept")
outsider.card = true
r, ran = fit(outsider, v, "TeslaRoofRack", rack3)
check(r == true and ran and v.parts.TeslaRoofRack.item == rack3, "...with this car's key card: fitted (the platform too)")
v.open = true
local bat = item()
r, ran = fit(pb, v, "Battery", bat)
check(r == true and ran and v.parts.Battery.item == bat, "any other part: vanilla as is")
v = car("Inner")
A.track(v)
hit(v, "WindowFrontLeft", 60)
r, ran = fit(pa, v, "TeslaFridge", fr2)
check(r == false and cond(v, "WindowFrontLeft") == 60, "refused install: no settling around it")
H.side(false, false)
v.parts.TeslaArmor.item = nil
r, ran = fit(pb, v, "TeslaArmor", kitB)
check(r == true and ran and v.parts.TeslaArmor.item == kitB, "SP: an item in no inventory of ours: vanilla's own business")
local kitC = item("Base.MinidoracatTesla_ArmorInner")
pa.inv[kitC] = true
r, ran = fit(pa, v, "TeslaArmor", kitC)
check(r == false and not ran and v.parts.TeslaArmor.item == kitB and pa.inv[kitC] == true and kitC.job == 0,
    "SP, two players on one screen: the second kit on the same slot refused, kept, its progress bar cleared")
H.side(false, true)
-- Model X's hitch rack: nothing on the rear hitch when the work is done, an admin's cheat too
local mx, hitch = car(nil), item("Base.MinidoracatTesla_HitchRack")
mx.open = true
mx.parts.TeslaHitchRack = part("TeslaHitchRack", { cat = "upgrade", types = list("Base.MinidoracatTesla_HitchRack") })
local other = {}
function mx:getVehicleTowing() return self.tows end
function mx:getVehicleTowedBy() return self.towedBy end
function mx:getTowAttachmentSelf() return self.hitchedAt end
function mx:isWaitingToReattachTowingPartner() return self.waiting == true end
local admin = fitter("admin", hitch)
admin.admin = true
local function tryHitch(tows, towedBy, at)
    mx.tows, mx.towedBy, mx.hitchedAt, mx.parts.TeslaHitchRack.item, admin.inv[hitch] = tows, towedBy, at, nil, true
    local okFit, ranFit = fit(admin, mx, "TeslaHitchRack", hitch)
    return okFit and ranFit
end
check(not tryHitch(other, nil, "trailer") and admin.inv[hitch] == true and lastDeny() == "TOWED",
    "hitch rack, a trailer hitched on while it was being fitted: refused, kept, told TOWED")
check(not tryHitch(nil, other, "trailer"), "...towed backwards by its rear hitch: refused")
H.side(false, false)
check(not tryHitch(other, nil, "trailer"), "...in SP too")
H.side(false, true)
check(tryHitch(nil, other, "trailerfront"), "...towed by its front hitch: fitted")
check(tryHitch(nil, nil, nil), "...nothing hitched: fitted")
mx.waiting = true
check(not tryHitch(nil, nil, "trailer") and lastDeny() == "TOWED", "...its saved trailer not loaded yet: refused")
mx.waiting = nil

H.section("Armor: Project Crossed's hits on a window (issue #29)")
-- the window class's method table; damage as Java's (VehicleWindow.java:76-102), called with the stack `at` names
local at -- the files on the Lua call stack, the outermost first; false: a Java frame
local glass = {}
function glass:getPart() return self.p end
function glass:isHittable() return self.p.cond > 0 and self.p.item ~= nil and not self.open end
function glass:damage(n)
    if n <= 0 or not self:isHittable() then return end
    self.p.cond = math.max(0, self.p.cond - n)
    if self.p.cond == 0 then self.p.item = nil end
end
local javaDamage = glass.damage
local cw = { CrossedCore, VehicleWindow, __classmetatables, getCurrentCoroutine, getCallframeTop, getCoroutineCallframeStack,
    getFilenameOfCallframe }
VehicleWindow = { class = "zombie.vehicles.VehicleWindow" }
__classmetatables = { [VehicleWindow.class] = { __index = glass } }
function getCurrentCoroutine() return at end
function getCallframeTop(co) return #co end
function getCoroutineCallframeStack(co, i) return { file = co[i + 1] or nil } end
function getFilenameOfCallframe(frame) return frame.file end
local function reload() -- a second load of Armor.lua; its event handlers are there already
    local adds = {}
    for _, name in ipairs({ "EveryOneMinute", "OnSpawnVehicleEnd", "OnPlayerGetDamage" }) do
        adds[name], Events[name].Add = Events[name].Add, function() end
    end
    require = function() return true end
    dofile(MEDIA .. "/server/MinidoracatTesla/Armor.lua")
    require = saved.require
    for name, add in pairs(adds) do Events[name].Add = add end
end
H.side(false, false)
reload()
check(glass.damage == javaDamage, "no Crossed: the window's method is left alone (and nothing of Crossed's is asked for)")
CrossedCore = {}
H.side(false, true)
reload()
check(glass.damage == javaDamage, "Crossed on a server (it never breaks a window there): left alone")
H.side(false, false)
reload()
local once = glass.damage
reload()
check(once ~= javaDamage and glass.damage == once, "Crossed in SP: wrapped, once")

local ASSAULT = { "D:/Zomboid/mods/Crossed/42/media/lua/client/Crossed_VehicleAssault.lua", false,
    "C:\\Workshop\\Tesla\\media\\lua\\server\\MinidoracatTesla\\Armor.lua" }
local GUN = { "C:\\Workshop\\Crossed\\42\\media\\lua\\client\\Crossed_Firearm_Vehicle.lua" }
local LATCH = { "D:/Zomboid/mods/Crossed/42/media/lua/client/Crossed_VehicleLatch.lua" }
local TRUCK = { "D:/Crossed_test/mods/Tesla/42/media/lua/shared/MinidoracatTesla/Truck.lua" }
local OTHER = { "D:/mods/Crossed/42/media/lua/shared/Crossed_Core.lua", false, "D:/mods/X/media/lua/client/NotCrossed_VehicleLatch.lua" }
local function under(kit, kitCond)
    local c = car(kit)
    if kitCond then c.parts.TeslaArmor.cond = kitCond end
    A.track(c)
    return c, setmetatable({ p = c.parts.WindowFrontLeft }, { __index = glass })
end
local function beat(w, files, n) at = files; w:damage(n) end
-- hits of `n` until the window is out
local function hits(w, files, n)
    local k = 0
    while w.p.item and k < 1000 do k = k + 1; beat(w, files, n) end
    return k
end
local w
v, w = under(nil)
check(hits(w, ASSAULT, 50) == 2, "no kit: as before (50 a hit: out on the 2nd)")
v, w = under("Inner")
beat(w, ASSAULT, 30)
check(w.p.cond == 100 and kitc(v) == 95, "Inner, a hit of 30: the window keeps its 100, the kit pays (30 of 600: 100 -> 95)")
H.fire("EveryOneMinute")
check(w.p.cond == 100 and kitc(v) == 95, "...once: the minute finds nothing to pay back")
for _ = 1, 4 do beat(w, ASSAULT, 60) end
A.track(v) -- driven off and loaded again
check(w.p.cond == 100 and kitc(v) == 55, "...part used, the car loaded again: the kit keeps what is left (270 of 600 paid: 55)")
for _ = 1, 5 do beat(w, ASSAULT, 60) end
check(w.p.cond == 100 and kitc(v) == 5, "...and goes on from there (5)")
v, w = under("Inner")
for _ = 1, 10 do beat(w, ASSAULT, 60) end
check(w.p.item ~= nil and w.p.cond == 100 and kitc(v) == 0, "Inner: 10 hits of 60 use up the 600 points, the window is still whole")
beat(w, ASSAULT, 60)
H.fire("EveryOneMinute")
check(w.p.cond == 40 and A.cars[v.id] == nil, "...the next one lands on the window (40), and no minute gives it back")
beat(w, ASSAULT, 60)
check(w.p.item == nil, "...and one more breaks it")
v, w = under("Outer")
check(hits(w, ASSAULT, 60) == 22, "Outer: 1200 points hold 20 hits of 60, the window 2 more")
v, w = under("Inner", 5) -- 30 points left
beat(w, ASSAULT, 55)
check(kitc(v) == 0 and w.p.cond == 75, "a hit bigger than what the kit has left: the kit pays 30, the window takes the other 25")
v, w = under("Inner", 1); w.p.cond = 10
beat(w, ASSAULT, 55)
check(w.p.item == nil and kitc(v) == 0, "...a worn window (10) breaks on the rest of it (49)")
v, w = under("Inner"); w.p.cond = 1
beat(w, ASSAULT, 54)
check(w.p.cond == 1 and kitc(v) == 91, "a worn window (1): the kit pays the hit's 54, not the window's 1")
v, w = under("Inner")
H.setRand(0.9)
beat(w, LATCH, 10)
check(w.p.cond == 100 and kitc(v) == 99, "a hanging one's hit (10 of 600: 1.7, roll 0.9 -> 1)")
beat(w, GUN, 62); beat(w, GUN, 101)
check(w.p.cond == 100 and kitc(v) == 73, "...stray shots, the first (62: 10.3 -> 10) and a later one (101: 16.8 -> 16), a \\ path: the same")
v, w = under("Outer", 1) -- 12 points left
beat(w, LATCH, 10)
check(w.p.cond == 100 and kitc(v) == 1, "Outer at 1 %, a hit of 10 (0.83, roll 0.9): held, the kit still at 1")
H.setRand(0.1)
beat(w, LATCH, 10)
check(w.p.cond == 100 and kitc(v) == 0, "...the next (roll 0.1): held, the kit spent")
H.setRand(0.5)
v, w = under("Inner")
beat(w, OTHER, 30)
check(w.p.cond == 70 and kitc(v) == 100, "another MOD's hit, run by Crossed's shared core or from a file with a like name: lands, nothing paid")
v, w = under("Inner"); w.open = true
beat(w, ASSAULT, 50)
check(kitc(v) == 100, "a window rolled down: no hit, nothing paid")
v, w = under("Inner")
w.p.cond = 85 -- a vanilla zombie's, in Java
beat(w, ASSAULT, 30)
H.fire("EveryOneMinute")
check(w.p.cond == 100 and kitc(v) == 93, "a vanilla zombie's hit (15) waits for the minute as before, the 30 paid at once (45 of 600: 100 -> 93)")
v, w = under("Inner")
A.around(v, function() beat(w, TRUCK, 34) end)
check(w.p.cond == 66 and kitc(v) == 100, "the player's own hit on Armor Glass (Truck.lua, under a folder named Crossed_): lands, nothing paid")
A.around(v, function() beat(w, TRUCK, 34) end)
A.around(v, function() beat(w, TRUCK, 34) end)
H.fire("EveryOneMinute")
check(w.p.item == nil and kitc(v) == 100, "...three break it, with a full kit")
CrossedCore, VehicleWindow, __classmetatables, getCurrentCoroutine, getCallframeTop, getCoroutineCallframeStack,
    getFilenameOfCallframe = cw[1], cw[2], cw[3], cw[4], cw[5], cw[6], cw[7]
H.side(false, true)

-- leave the shared world as it was
A.cars = {}
H.sent = {}
require, ISInstallVehiclePart, ISUninstallVehiclePart = saved.require, saved.ISInstallVehiclePart, saved.ISUninstallVehiclePart
ISSmashWindow, instanceItem = saved.ISSmashWindow, saved.instanceItem
T.Liftgate, T.Keys, VehicleUtils, IsoObjectChange, Capability = saved.Liftgate, saved.Keys,
    saved.VehicleUtils, saved.IsoObjectChange, saved.Capability
T.Sentry.smashing, T.Sentry.mended = saved.smashing, saved.mended
