-- Cybertruck (plan-cybertruck-1030 items 2 and 5): the bed's Vault rule (Core.lua ContainerAccess.Vault), the tonneau
-- cover on the dashboard and in the car's lock (Liftgate.lua), bed lights on Auto, the roof light bar command and
-- Armor Glass (Truck.lua). The real light, anim and the second client are E2E.
local check = H.check
local T = MinidoracatTesla
local MEDIA = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/shared/MinidoracatTesla/"

local saved = { ISSmashWindow = ISSmashWindow, instanceof = instanceof, getOnlinePlayers = getOnlinePlayers,
    sendDamage = sendDamage, getPlayer = getPlayer }
function getPlayer() return nil end -- SP partAnim's sound (Liftgate.lua client handler)
-- vanilla ISSmashWindow (shared/TimedActions/ISSmashWindow.lua:23-60): start hands SP to Java, complete hits on the
-- MP server only
ISSmashWindow = {
    isValid = function() return true end, -- ISSmashWindow.lua:5-7
    start = function(self) self.character.javaSmash = (self.character.javaSmash or 0) + 1 end,
    complete = function(self)
        if isServer() and not self.window:isDestroyed() then self.window:hit(self.character) end
        return true
    end,
    setActionAnim = function(self, anim) self.anim = anim end,
}
function instanceof(o, cls) return type(o) == "table" and o._class == cls end
local damaged = {}
function sendDamage(p) damaged[#damaged + 1] = p end
H.stub("TimedActions/ISSmashWindow")
H.side(false, false)
dofile(MEDIA .. "Truck.lua")
local R = T.Truck

-- ------------------------------------------------------------------ fakes
local function door(v, id, item)
    local d = { open = false, locked = false, broken = false }
    function d:isOpen() return self.open end
    function d:setOpen(b) self.open = b end
    function d:isLocked() return self.locked end
    function d:setLocked(b) self.locked = b end
    function d:isLockBroken() return self.broken end
    v.parts[id] = { id = id, door = d, item = item ~= false and {} or nil, getId = function(self) return self.id end,
        getDoor = function(self) return self.door end, getInventoryItem = function(self) return self.item end,
        getVehicle = function() return v end }
    return d
end
local function light(v, id)
    local l = { active = false, tx = 0 }
    function l:getActive() return self.active end
    v.parts[id] = { id = id, light = l, getId = function(self) return self.id end, getLight = function(self) return self.light end,
        setLightActive = function(self, b) if self.light.active ~= b then self.light.active = b; self.light.tx = self.light.tx + 1 end end }
    return l
end
local function truck(o)
    o = o or {}
    o.script = o.script or "Base.MinidoracatTesla_Cybertruck"
    local v = H.vehicle(o)
    v.area = {} -- areas the test stands the player in
    function v:isInArea(id, chr) return chr.areas and chr.areas[id] == true end
    function v:transmitPartDoor() self.doorTx = (self.doorTx or 0) + 1 end
    local cabinDoorObj = {
        isLocked = function() return v.cabinLocked == true end,
        setLocked = function(_, b) v.cabinLocked = b end,
        isLockBroken = function() return false end,
        isOpen = function() return false end,
    }
    local cabinDoorPart = { getId = function() return "DoorFrontLeft" end, getDoor = function() return cabinDoorObj end, getInventoryItem = function() return {} end }
    function v:getPassengerDoor(seat) return seat == 0 and cabinDoorPart or nil end
    function v:areAllDoorsLocked() return self.cabinLocked == true end
    function v:toggleLockedDoor(part) if not part.door.broken then part.door.locked = false end end
    function v:playPartAnim() end
    function v:playPartSound() end
    v.gate, v.cover = door(v, "TrunkDoor"), door(v, "TrunkTonneau")
    door(v, "EngineDoor")
    v.bed = { getArea = function() return "TruckBed" end, getId = function() return "TruckBed" end }
    v.parts.TruckBed = v.bed
    return v
end
local function at(...)
    local p = H.player({})
    p.areas = {}
    for _, a in ipairs({ ... }) do p.areas[a] = true end
    return p
end

-- ------------------------------------------------------------------ Vault
H.section("Cybertruck bed: the Vault rule")
local v = truck()
local vault = T.ContainerAccess.Vault
local rear, side, nowhere = at("TruckBed"), at("BedSide"), at()
local function reach(p) return vault(v, v.bed, p) end
check(not reach(rear) and not reach(side) and not reach(nowhere), "both shut: not from the rear, not from the side")
v.gate.open = true
check(reach(rear) and not reach(side), "tailgate down: from the rear only")
v.gate.open, v.cover.open = false, true
check(reach(rear) and reach(side) and not reach(nowhere), "tonneau open: from the rear and the sides")
v.gate.open = true
check(reach(rear) and reach(side), "both open: rear and sides")
local inside = at("TruckBed")
inside.vehicle = v
check(not vault(v, v.bed, inside), "sitting in the truck: never (vanilla TruckBed rule)")
v.gate.open, v.cover.open = false, false
v.parts.TrunkTonneau.item = nil
check(reach(rear) and reach(side), "tonneau removed: open from the rear and the sides")
v.parts.TrunkTonneau.item = {}
v.parts.TrunkDoor.item = nil
check(reach(rear) and not reach(side), "tailgate removed, tonneau shut: the rear only")
v.parts.TrunkDoor.item = {}
v.gate.locked, v.cover.locked = true, true
v.cover.open = true
check(reach(side), "locked car, tonneau left open: still reached (the lock holds it where it is, manual p.32)")
v.cover.open, v.gate.locked, v.cover.locked = false, false, false
check(T.ContainerAccess.Frunk ~= nil and T.lidOpen(v, "Nothing") == true, "a lid the car lacks counts as open (T.lidOpen)")

-- ------------------------------------------------------------------ tonneau on the dashboard, lock, bed lights
H.section("Cybertruck: tonneau cover on the dashboard, in the car's lock; bed lights on Auto")
-- SP load of Liftgate.lua over plain vanilla door actions (ISOpenVehicleDoor.lua:61-97): it wraps their complete
saved.ISOpenVehicleDoor, saved.ISCloseVehicleDoor = ISOpenVehicleDoor, ISCloseVehicleDoor
ISOpenVehicleDoor = { complete = function(self) self.part:getDoor():setOpen(true); return true end }
ISCloseVehicleDoor = { complete = function(self) self.part:getDoor():setOpen(false); return true end }
dofile(MEDIA .. "Liftgate.lua")
local L = T.Liftgate
check(L.PARTS.TrunkTonneau and T.LIDS.TrunkTonneau, "tonneau is a dashboard door and a lid that locks with the car")
local bl = light(v, "BedLight")
local driver = H.player({})
driver.vehicle, v.driver = v, driver
v.cover.locked = true
T.ServerCommands.liftgate(driver, { vid = v:getId(), part = "TrunkTonneau" })
check(v.cover.open and not v.cover.locked and bl.active and bl.tx == 1, "driver opens the locked tonneau: unlocked, open, bed lights on")
T.ServerCommands.liftgate(driver, { vid = v:getId(), part = "TrunkDoor" })
check(v.gate.open and bl.active and bl.tx == 1, "tailgate down too: lights stay on, nothing resent")
T.ServerCommands.liftgate(driver, { vid = v:getId(), part = "TrunkTonneau" })
check(not v.cover.open and bl.active, "tonneau shut, tailgate still down: lights on")
T.ServerCommands.liftgate(driver, { vid = v:getId(), part = "TrunkDoor" })
check(not v.gate.open and not bl.active and bl.tx == 2, "both shut: lights off")
-- vanilla open / close actions (Liftgate.lua wraps their complete)
ISOpenVehicleDoor.complete({ vehicle = v, part = v.parts.TrunkDoor, character = driver })
check(v.gate.open and bl.active, "tailgate opened by hand (vanilla action): lights on")
ISCloseVehicleDoor.complete({ vehicle = v, part = v.parts.TrunkDoor, character = driver })
check(not v.gate.open and not bl.active, "...and shut by hand: off")
v.parts.TrunkTonneau.item = nil
v.cover.open = true
R.bedLight(v)
check(not bl.active, "a removed tonneau is no lid to sense: lights stay off")
v.parts.TrunkTonneau.item, v.cover.open = {}, false
L.lockLids(v, true)
check(v.cover.locked and v.gate.locked, "car locked: the tonneau locks with the tailgate")
L.lockLids(v, false)
check(not v.cover.locked, "unlocked with the car")
v.cabinLocked = true
v.cover.open = true
check(L.relock(v, v.parts.TrunkTonneau) == false, "open tonneau on a locked car: not relocked while open")
v.cover.open = false
check(L.relock(v, v.parts.TrunkTonneau) == true and v.cover.locked, "shut on a locked car: locked again")
v.cabinLocked, v.cover.locked = false, false
local my = H.vehicle({ script = "Base.MinidoracatTesla_ModelY" })
check(pcall(R.bedLight, my), "a car with no bed lights: nothing to do, no error")

-- ------------------------------------------------------------------ light part inits
H.section("Cybertruck: roof and bed light inits (full condition from the server or SP only, issue #26)")
for _, side in ipairs({ { "SP", false, false, 100 }, { "MP server", false, true, 100 }, { "MP client", true, false, 12 } }) do
    H.side(side[2], side[3])
    for _, l in ipairs({ { "RoofLight", 54, 0.90 }, { "BedLight", 4, 0.45 } }) do
        local p = { cond = 12, getTable = function() return { xOffset = "0", yOffset = "2" } end,
            setCondition = function(self, c) self.cond = c end,
            createSpotLightColor = function(self, x, y, dist, intensity) self.dist, self.intensity = dist, intensity end }
        T.Init[l[1]](v, p)
        check(p.cond == side[4] and p.dist == l[2] and p.intensity == l[3], side[1] .. ": " .. l[1] .. " built, condition " .. p.cond)
    end
end
H.side(false, false)

-- ------------------------------------------------------------------ roof light bar
H.section("Cybertruck: roof light bar (roofLight command)")
local rl = light(v, "RoofLight")
local cmd = T.ServerCommands.roofLight
local function denied(reason) local s = H.sent[#H.sent]; return s and s.command == "deny" and s.args.reason == reason end
cmd(driver, { vid = v:getId() })
check(rl.active and rl.tx == 1 and R.roofLightOn(v), "driver: on, sent once (setLightActive)")
cmd(driver, { vid = v:getId() })
check(not rl.active and rl.tx == 2, "again: off")
H.side(false, true)
local passenger = H.player({ name = "bob", x = v.x, y = v.y })
passenger.vehicle = v
cmd(passenger, { vid = v:getId() })
check(denied("NOT_DRIVER") and not rl.active and rl.tx == 2, "passenger: NOT_DRIVER, unchanged")
local far = H.player({ name = "far", x = v.x + 40, y = v.y })
cmd(far, { vid = v:getId() })
check(denied("TOO_FAR") and not rl.active, "40 tiles away: TOO_FAR")
cmd(driver, { vid = 9.5 })
check(denied("NO_VEHICLE") and not rl.active, "a fractional vid: NO_VEHICLE")
my.driver = driver
driver.vehicle = my
cmd(driver, { vid = my:getId() })
check(not denied("NOT_DRIVER"), "a car without a light bar: nothing, no deny")
driver.vehicle = v
H.side(false, false)

-- ------------------------------------------------------------------ Armor Glass
H.section("Cybertruck: Armor Glass takes 3 smashes (ISSmashWindow)")
local function glass(car)
    local w = { _class = "VehicleWindow", hp = 100, hits = 0 }
    local part = { getVehicle = function() return car end, getId = function() return "WindowFrontLeft" end,
        getItemType = function() return { "Base.FrontWindow" } end }
    function part:getInventoryItem() if w.glassGone then return nil end return {} end
    function w:getPart() return part end
    function w:getHealth() return self.hp end
    function w:isDestroyed() return self.hp <= 0 end
    function w:isOpen() return self.open == true end
    function w:damage(n) -- VehicleWindow.java:76-79: only a hittable window (whole, shut, glass in)
        if self.hp <= 0 or self.open or self.glassGone then return end
        self.hits = self.hits + 1; self.dmg = (self.dmg or 0) + 1; self.hp = math.max(0, self.hp - n)
    end
    function w:hit() self.hits = self.hits + 1; self.hp = 0 end -- :71-74, whatever its state
    return w
end
local function hands(p, weapon)
    function p:getPrimaryHandItem() return weapon and { _class = "HandWeapon" } or nil end
    function p:getSecondaryHandItem() return nil end
    p.cuts = 0
    function p:getBodyDamage() return { setScratchedWindow = function() p.cuts = p.cuts + 1 end } end
    return p
end
local thief = hands(H.player({ name = "thief" }), true)
local w = glass(v)
local a = setmetatable({ character = thief, window = w, vehiclePart = {} }, { __index = ISSmashWindow })
a:start()
check(a.anim == "Destroy" and not thief.javaSmash, "SP start: a heavy swing, not vanilla's one-hit Java smash")
a:complete()
check(not w:isDestroyed() and w.hp == 66, "SP first smash: cracked, 66 left")
a:complete()
check(not w:isDestroyed() and w.hp == 32, "second: 32 left")
a:complete()
check(w:isDestroyed() and w.hits == 3, "third: broken")
check(a:complete() == true and w.hits == 3, "a broken window: nothing more")
H.side(true, false)
local w2 = glass(v)
a = setmetatable({ character = thief, window = w2 }, { __index = ISSmashWindow })
a:complete()
check(w2.hp == 100, "MP client: complete hits nothing (the server counts)")
H.side(false, true)
a:complete()
check(w2.hp == 66 and thief.cuts == 0 and #damaged == 0, "MP server: counts the smash; a weapon in hand cuts nobody")
local bare = hands(H.player({ name = "fist" }), false)
a = setmetatable({ character = bare, window = w2 }, { __index = ISSmashWindow })
a:complete()
check(w2.hp == 32 and bare.cuts == 1 and damaged[1] == bare, "bare hands: a cut, sent to the client (sendDamage)")
H.side(false, false)
local mw = glass(my)
a = setmetatable({ character = thief, window = mw }, { __index = ISSmashWindow })
a:start()
a:complete()
check(thief.javaSmash == 1 and not a.anim and mw.hp == 100, "Model Y SP: vanilla start (Java smash), vanilla complete")
H.side(false, true)
a:complete()
check(mw:isDestroyed() and mw.hits == 1, "Model Y MP server: one hit breaks it, as vanilla")
local house = { _class = "IsoWindow", isDestroyed = function() return false end, hit = function(self) self.hitIt = true end }
a = setmetatable({ character = thief, window = house }, { __index = ISSmashWindow })
a:complete()
check(house.hitIt, "a house window: vanilla")
H.side(false, false)
local wo = glass(v)
wo.open = true -- rolled down: vanilla's complete would hit it and break it in one go (VehicleWindow.java:71-74)
local before = thief.javaSmash or 0
a = setmetatable({ character = thief, window = wo }, { __index = ISSmashWindow })
check(a:isValid() == false, "a Cybertruck window rolled down: refused before the swing (isValid false)")
H.side(false, true)
check(a:complete() == false and wo.hp == 100 and wo.hits == 0 and (thief.javaSmash or 0) == before,
    "rolled down, a client skipping isValid: the server's complete refuses it, the glass untouched")
H.side(false, false)
local wg = glass(v)
wg.glassGone = true
a = setmetatable({ character = thief, window = wg }, { __index = ISSmashWindow })
a:start()
check(a:isValid() == true and (thief.javaSmash or 0) == before + 1 and not a.anim, "no glass fitted: vanilla's action")
local wy = glass(my)
wy.open = true
a = setmetatable({ character = thief, window = wy }, { __index = ISSmashWindow })
check(a:isValid() == true, "a Model Y window rolled down: vanilla (no Armor Glass)")

H.section("Cybertruck: Armor Glass with a protection kit fitted (Armor.lua A.around)")
-- the real Armor.lua (loaded by test_armor; test_drive_unit puts it back): a kit settles and snapshots around each
-- smash, so the minute after a smash gives none of it back (else the kit would pay each 34 back and it never broke)
local A = T.Armor
local function kitted(kit)
    local c = truck()
    local w = glass(c)
    local wp, pane = w:getPart(), { getID = function() return 501 end, getFullType = function() return "Base.FrontWindow3" end }
    function wp:getInventoryItem() if w.glassGone then return nil end return pane end
    function wp:getCategory() return nil end
    function wp:getWindow() return w end
    function wp:getLight() return nil end
    function wp:getCondition() return w.hp end -- the window's health is the part's condition (VehicleWindow.java:76-89)
    function wp:setCondition(n) w.hp = n end
    local kp = { getId = function() return "TeslaArmor" end, getCategory = function() return "upgrade" end, cond = 100 }
    local kitItem = { getFullType = function() return "Base.MinidoracatTesla_Armor" .. kit end, getID = function() return 502 end }
    function kp:getInventoryItem() return kitItem end
    function kp:getCondition() return self.cond end
    function kp:setCondition(n) self.cond = n end
    c.parts.TeslaArmor = kp
    local list = { wp, kp }
    function c:getPartCount() return #list end
    function c:getPartByIndex(i) return list[i + 1] end
    function c:transmitPartCondition() end
    function c:transmitPartWindow() end
    A.track(c)
    return c, w
end
check(A and A.around and A.minute, "Armor.lua's A.around / A.minute are loaded")
for _, s in ipairs({ { false, "SP" }, { true, "MP server" } }) do
    for _, kit in ipairs({ "Inner", "Outer" }) do
        H.side(false, s[1])
        local c, kw = kitted(kit)
        a = setmetatable({ character = thief, window = kw }, { __index = ISSmashWindow })
        local hps = {}
        for i = 1, 3 do a:complete(); A.minute(); hps[i] = kw.hp end
        check(hps[1] == 66 and hps[2] == 32 and hps[3] == 0 and kw:isDestroyed(),
            s[2] .. ", kit " .. kit .. ": a minute after each smash gives nothing back (66, 32), the third breaks it")
        A.untrack(c); H.removeVehicle(c)
    end
end
H.side(false, false)

H.section("Cybertruck: bed 130 and glove box 10 on older trucks (T.Init.TruckCap), the roof rack's reach")
check(H.scriptValue("vehicles/MinidoracatTesla_Cybertruck.txt", "capacity", "part TruckBed") == T.CT_CAP.TruckBed
    and T.CT_CAP.TruckBed == 130 and H.scriptValue("vehicles/MinidoracatTesla_Cybertruck.txt", "capacity", "part Frunk") == 14,
    "script: the bed 130 = T.CT_CAP.TruckBed, the frunk still 14")
local function capPart(id, max)
    local it = { max = max }
    function it:getMaxCapacity() return self.max end
    function it:setMaxCapacity(n) self.max = n end
    local p = { id = id, item = max and it or nil, stats = 0 }
    function p:getId() return self.id end
    function p:getInventoryItem() return self.item end
    function p:getMechanicSkillInstaller() return 3 end
    function p:doInventoryItemStats(i, skill) self.stats, self.skill, self.statsItem = self.stats + 1, skill, i end
    return p, it
end
local bedP, bedI = capPart("TruckBed", 110)
T.Init.TruckCap(v, bedP)
check(bedI.max == 130 and bedP.stats == 1 and bedP.statsItem == bedI and bedP.skill == 3,
    "an older truck's bed item 110 -> 130, the box sized again from it (doInventoryItemStats, its installer's skill)")
T.Init.TruckCap(v, bedP)
check(bedI.max == 130 and bedP.stats == 1, "next load: already 130, left alone")
local bigP, bigI = capPart("TruckBed", 150)
T.Init.TruckCap(v, bigP)
check(bigI.max == 150 and bigP.stats == 0, "an item over 130 (another mod, an admin): never lowered")
check(pcall(T.Init.TruckCap, v, (capPart("TruckBed", nil))), "the bed with no item: nothing, no error")
local lootP, lootI = capPart("TruckBed", 85)
T.Init.TruckCap(v, lootP)
check(lootI.max == 85 and lootP.stats == 0, "a smaller bed fitted later (loot NormalTrunk2 85): kept, a reload does not make it 130")
local gb2P, gb2I = capPart("GloveBox", 7)
T.Init.TruckCap(v, gb2P)
check(gb2I.max == 7 and gb2P.stats == 0, "a glove box item other than the old GloveBox3's 5: kept")
local gbP, gbI = capPart("GloveBox", 5)
T.Init.TruckCap(v, gbP)
check(gbI.max == 10 and gbP.stats == 1, "the glove box of a type 3 truck (GloveBox3, 5) -> 10, GloveBox2's")
local frP, frI = capPart("Frunk", 5)
T.Init.TruckCap(v, frP)
check(frI.max == 5 and frP.stats == 0, "any other part id: left alone")
local rack = T.ContainerAccess.RoofRack
local rp = { getInventoryItem = function(self) return self.item end }
local okSides = true
for _, a in ipairs({ "SeatFrontLeft", "SeatFrontRight", "SeatRearLeft", "SeatRearRight" }) do
    okSides = okSides and rack(v, rp, at(a)) == true
end
check(okSides, "roof rack: reached from any of the four doors' areas, on both sides")
check(not rack(v, rp, at("TruckBed")) and not rack(v, rp, at("BedSide")) and not rack(v, rp, at()),
    "...not from behind the bed, the bed's sides, or out of reach")
local sitting = at("SeatFrontLeft")
sitting.vehicle = v
check(not rack(v, rp, sitting), "...nor from inside the truck")
v.cabinLocked = true
check(rack(v, rp, at("SeatRearRight")), "...a locked truck too: an open rack has no lock")
v.cabinLocked = false
rp.item = { getFullType = function() return "Base.MinidoracatTesla_RoofRackBed" end }
check(rack(v, rp, at("BedSide")) and rack(v, rp, at("SeatRearLeft")) and rack(v, rp, at("SeatRearRight")),
    "bed rack: reached from the rear doors' areas or the bed's flanks")
check(not rack(v, rp, at("SeatFrontLeft")) and not rack(v, rp, at("SeatFrontRight"))
    and not rack(v, rp, at("TruckBed")) and not rack(v, rp, at()),
    "...not from the front doors, behind the bed, or out of reach")
local sittingBed = at("SeatRearLeft")
sittingBed.vehicle = v
check(not rack(v, rp, sittingBed), "...nor from inside the truck")
v.cabinLocked = true
check(rack(v, rp, at("BedSide")), "...a locked truck too: open bed rack has no lock")
local function reach(full) -- the areas a rack is reached from
    rp.item = { getFullType = function() return full end }
    local s = {}
    for _, a in ipairs({ "SeatFrontLeft", "SeatFrontRight", "SeatRearLeft", "SeatRearRight", "BedSide", "TruckBed", "TeslaHitch" }) do
        if rack(v, rp, at(a)) then s[#s + 1] = a end
    end
    return table.concat(s, ",")
end
check(reach("Base.MinidoracatTesla_RoofRackRoadster") == "TruckBed", "the Roadster's luggage rack: from behind only, as its trunk")
check(reach("Base.MinidoracatTesla_HitchRack") == "TeslaHitch", "Model X's hitch rack: from the ground round it only")
check(reach("Base.MinidoracatTesla_RoofRackSemi") == "SeatFrontLeft,SeatFrontRight,SeatRearLeft,SeatRearRight"
    and reach("Base.MinidoracatTesla_RoofRackCybercab") == reach("Base.MinidoracatTesla_RoofRackSemi"),
    "the Semi's and the Cybercab's: from beside the doors")
local thrBat = T.Battery.part
T.Battery.part = function() return { getModData = function() return { thr = rp.thr } end } end
rp.thr = { gas = 1 }
local boxOpen = reach("Base.MinidoracatTesla_RoofRackRoadster2")
rp.thr = { gas = 0, busy = { act = "kickflip" } }
local boxShut = reach("Base.MinidoracatTesla_RoofRackRoadster2")
T.Battery.part = thrBat
check(boxOpen == "SeatFrontLeft,SeatFrontRight,SeatRearLeft,SeatRearRight" and boxShut == "",
    "the Roadster Rocket's box: from beside the doors, shut while the thrusters run")
rp.item, v.cabinLocked = nil, false

H.section("a new Tesla's body parts take its own grade out of the 1;2;3 list (BodyGrade.lua)")
local VU, made = VehicleUtils, 0
VehicleUtils = { createPartInventoryItem = function() made = made + 1; return "item" end } -- vanilla's random pick
require "MinidoracatTesla/BodyGrade"
local grade = VehicleUtils.createPartInventoryItem
VehicleUtils = VU
local function itemList(...)
    local a = { ... }
    return { size = function() return #a end, get = function(_, i) return a[i + 1] end }
end
local function bgCar(script, mt)
    local chosen = {}
    return { getScriptName = function() return script end,
        getScript = function() return { getMechanicType = function() return mt end } end,
        getChoosenParts = function() return { get = function(_, k) return chosen[k] end, put = function(_, k, x) chosen[k] = x end } end,
        chosen = chosen }
end
local function bgPart(car, ...)
    local l = itemList(...)
    return { getVehicle = function() return car end, getItemType = function() return l end, getInventoryItem = function() return nil end }
end
local DOORS = "Base.FrontCarDoor1;Base.FrontCarDoor2;Base.FrontCarDoor3;"
local my, ct = bgCar("Base.MinidoracatTesla_ModelY", 3), bgCar("Base.MinidoracatTesla_Cybertruck", 2)
check(grade(bgPart(my, "Base.FrontCarDoor1", "Base.FrontCarDoor2", "Base.FrontCarDoor3")) == "item"
    and my.chosen[DOORS] == "Base.FrontCarDoor3" and made == 1, "Model Y (type 3): its doors are FrontCarDoor3, then vanilla's create")
grade(bgPart(ct, "Base.FrontCarDoor1", "Base.FrontCarDoor2", "Base.FrontCarDoor3"))
check(ct.chosen[DOORS] == "Base.FrontCarDoor2", "Cybertruck (type 2): FrontCarDoor2")
local tyres = bgPart(my, "Base.OldTire3", "Base.NormalTire3", "Base.ModernTire3")
grade(tyres)
check(my.chosen["Base.OldTire3;Base.NormalTire3;Base.ModernTire3;"] == nil and made == 3, "tyres (three kinds of one grade): vanilla's pick")
ct.chosen[DOORS] = "Base.FrontCarDoor1"
grade(bgPart(ct, "Base.FrontCarDoor1", "Base.FrontCarDoor2", "Base.FrontCarDoor3"))
check(ct.chosen[DOORS] == "Base.FrontCarDoor1", "a choice already made for the car is kept (the other doors match it)")
local vanillaCar = bgCar("Base.CarNormal", 1)
grade(bgPart(vanillaCar, "Base.FrontCarDoor1", "Base.FrontCarDoor2", "Base.FrontCarDoor3"))
check(vanillaCar.chosen[DOORS] == nil and made == 5, "a vanilla car: untouched")

ISSmashWindow, instanceof, getOnlinePlayers, sendDamage = saved.ISSmashWindow, saved.instanceof, saved.getOnlinePlayers, saved.sendDamage
getPlayer, ISOpenVehicleDoor, ISCloseVehicleDoor = saved.getPlayer, saved.ISOpenVehicleDoor, saved.ISCloseVehicleDoor
H.side(false, true)
