-- Phone app (server/MinidoracatTesla/Remote.lua): reach (grid up: any distance; grid down: Bluetooth, sandbox
-- BluetoothRange, default 50), only phone
-- key holders get answers or may act, VehicleManager rights on top of the key, the last record for an unloaded car
-- (with the paint), the horn's one-shot OnTick, alerts per car, the bearing the client draws (Keys.bearing); the
-- client (client/MinidoracatTesla/PhoneApp.lua): pages, back, joypad rows, paint picture, scrolling, text fit.
-- Runs after test_hud / test_keys / test_liftgate / test_charging (name order): HUD, Keys, Liftgate and Charging are
-- loaded by then.
local F = dofile("scripts/harness/park_fakes.lua")
local check = (H and H.check) or function(ok, label) print((ok and "  PASS  " or "  FAIL  ") .. label); if not ok then error(label) end end

require "MinidoracatTesla/Core"
require "MinidoracatTesla/ParkModes"
require "MinidoracatTesla/Battery"
require "MinidoracatTesla/Inbox"
require "MinidoracatTesla/Sentry"
require "MinidoracatTesla/Keys"
require "MinidoracatTesla/KeyActions"
require "MinidoracatTesla/Liftgate"
local T = MinidoracatTesla
local K, S = T.Keys, T.Sentry
local statsBefore = { flashes = S.stats.flashes, tickAdds = S.stats.tickAdds, tickRemoves = S.stats.tickRemoves }

local grid = true
local savedWorld = getWorld
getWorld = function() return { isHydroPowerOn = function() return grid end } end
local savedSound = playServerSound
playServerSound = function() end
-- the server-only GOS store (smoke_harness.lua H.gos; never Global ModData, which any client may fetch by name)
local gos = H.gos
require "MinidoracatTesla/Remote"
local R = T.Remote
local cmds = T.ServerCommands

-- ------------------------------------------------------------------ fakes: doors, horn, phone key inventory
local function door(id)
    local d = { locked = false, open = false, broken = false }
    local p = { id = id, d = d }
    function p:getId() return self.id end
    function p:getInventoryItem() return {} end
    p.doorObj = {
        isLocked = function() return d.locked end, setLocked = function(_, b) d.locked = b end,
        isOpen = function() return d.open end, setOpen = function(_, b) d.open = b end,
        isLockBroken = function() return d.broken end,
    }
    function p:getDoor() return self.doorObj end
    return p
end
local function tesla(keyId)
    local v = F.track(F.vehicle({ keyId = keyId, pct = 80 }))
    v.z = 0
    v.doors = { door("DoorFrontLeft"), door("DoorFrontRight"), door("DoorRearLeft"), door("DoorRearRight") }
    v.parts.TrunkDoor, v.parts.EngineDoor = door("TrunkDoor"), door("EngineDoor")
    for _, d in ipairs(v.doors) do v.parts[d.id] = d end
    v.hue = 0.6
    function v:getZ() return self.z end
    function v:getDebugZ() return self.dz or self.z end
    function v:getPassengerDoor(seat) return self.doors[seat + 1] end
    function v:areAllDoorsLocked()
        for _, d in ipairs(self.doors) do if not d.d.locked then return false end end
        return true
    end
    function v:transmitPartDoor() self.doorTx = (self.doorTx or 0) + 1 end
    function v:getColorHue() return self.hue end
    v.charge12 = 1
    function v:getBatteryCharge() return self.charge12 end
    function v:getColorSaturation() return 0.5 end
    function v:getColorValue() return 0.5 end
    function v:setColorHSV(h) self.hue = h end
    function v:onHornStart() self.horn = true; self.hornStarts = (self.hornStarts or 0) + 1 end
    function v:onHornStop() self.horn = false end
    v.skinIndex = 4 -- UltraRed (Core.lua colors[5])
    function v:getSkinIndex() return self.skinIndex end
    return v
end

local function container(...)
    local c = { items = { ... } }
    function c:getFirstTypeEvalArgRecurse(t, fn, arg)
        for _, it in ipairs(self.items) do if it.ft == t and fn(it, arg) then return it end end
    end
    function c:getAllTypeRecurse(t)
        local out = {}
        for _, it in ipairs(self.items) do if it.ft == t then out[#out + 1] = it end end
        return { size = function() return #out end, get = function(_, i) return out[i + 1] end }
    end
    function c:containsTypeRecurse(t) return self:getAllTypeRecurse(t):size() > 0 end
    function c:haveThisKeyId() return nil end
    return c
end
local nextPhone = 70000
local function phoneKey(keyId)
    nextPhone = nextPhone + 1
    local it = { ft = K.PHONE_KEY, keyId = keyId, id = nextPhone }
    function it:getKeyId() return self.keyId end
    function it:getID() return self.id end
    function it:hasModData() return self.md ~= nil end
    function it:getModData() self.md = self.md or {}; return self.md end
    return it
end
-- a phone key paired with several cars, as KeyActions.phonePair leaves it (server record + client mirror)
local function multiPhone(ids)
    local it = phoneKey(ids[#ids])
    T.Store.get("phones")[tostring(it.id)] = ids
    local cars = {}
    for i = 1, #ids do cars[i] = "MinidoracatTesla_ModelY" end
    it:getModData()[K.PAIRED], it.md[K.PAIRED_CARS] = ids, cars
    return it
end
local function player(name, inv, x, y)
    local p = H.player({ name = name, x = x, y = y })
    p.inv = inv
    function p:getInventory() return self.inv end
    return p
end
local function last(cmd) local m = F.lastSent(cmd); return m and m.args end
local function act(p, a, on) F.sent = {}; cmds.appAction(p, { key = p.key, act = a, on = on }); return last("appDone") end

local v = tesla(9001)
F.fire("OnSpawnVehicleEnd", v)
local owner = player("owner", container(phoneKey(9001)), v.x + 500, v.y)
owner.key = 9001
local stranger = player("stranger", container(), v.x + 1, v.y)
stranger.key = 9001
F.online = { owner, stranger }

-- ------------------------------------------------------------------ reach
H.section("phone app: reach")
SandboxVars.MinidoracatTesla = SandboxVars.MinidoracatTesla or {}
local TSB = SandboxVars.MinidoracatTesla
TSB.BluetoothRange = nil
check(K.btRange() == 50, "Bluetooth range: sandbox unset -> 50")
check(K.appReach(owner, v) == "net", "grid up: 500 tiles away -> net (any distance while the server has the car)")
TSB.BluetoothRange = 0
check(K.appReach(owner, v) == "net", "grid up, Bluetooth range 0: still net (the range is for a power cut only)")
TSB.BluetoothRange = nil
grid = false
check(K.appReach(owner, v) == nil, "grid down: 500 tiles -> no link")
owner.x = v.x + 50
check(K.appReach(owner, v) == "bt", "grid down, default range: 50 tiles -> Bluetooth")
owner.x = v.x + 50.5
check(K.appReach(owner, v) == nil, "grid down, default range: 50.5 tiles -> no link")
check(K.appReach(owner, nil) == nil, "car not loaded -> no link")
TSB.BluetoothRange = 0
owner.x = v.x
check(K.btRange() == 0 and K.appReach(owner, v) == nil, "grid down, range 0: no link even beside the car")
TSB.BluetoothRange = 100
owner.x = v.x + 64
check(K.btRange() == 64 and K.appReach(owner, v) == "bt", "range 100: clamped to 64 (64 tiles -> Bluetooth)")
owner.x = v.x + 64.5
check(K.appReach(owner, v) == nil, "...64.5 tiles -> no link")
TSB.BluetoothRange = -5
check(K.btRange() == 0, "range -5: clamped to 0")
TSB.BluetoothRange = "x"
check(K.btRange() == 50, "range unreadable (a string): 50")
TSB.BluetoothRange = 0 / 0
check(K.btRange() == 50, "range NaN: 50")
TSB.BluetoothRange = 12
owner.x = v.x + 12
check(K.appReach(owner, v) == "bt", "range 12: 12 tiles -> Bluetooth")
owner.x = v.x + 13
check(K.appReach(owner, v) == nil, "range 12: 13 tiles -> no link")
local gtNL = getText
getText = function(k, a) return a and (k .. "|" .. a) or k end
check(T.denyText("NO_LINK") == "IGUI_MinidoracatTesla_Deny_NO_LINK|12", "NO_LINK text carries the range set (12)")
TSB.BluetoothRange = nil
check(T.denyText("NO_LINK") == "IGUI_MinidoracatTesla_Deny_NO_LINK|50", "...and the default when unset (50)")
getText = gtNL
grid = true
owner.x = v.x + 500

-- ------------------------------------------------------------------ holders only
H.section("phone app: holders only")
F.sent = {}
cmds.appStatus(stranger, { key = 9001 })
check(last("appState") == nil, "appStatus without the phone key: no answer about the car")
local d = act(stranger, "unlock")
check(d and d.why == "NO_PHONE_KEY" and d.key == nil, "appAction without the phone key: NO_PHONE_KEY")
v.doors[1].d.locked = true
d = act(stranger, "unlock")
check(v.doors[1].d.locked, "stranger's unlock changed nothing")
v.doors[1].d.locked = false
F.sent = {}
cmds.appAction(owner, { key = 9001.5, act = "lock" })
check(last("appDone").why == "NO_PHONE_KEY" and not v.doors[1].d.locked, "fractional key -> refused")
F.sent = {}
cmds.appAction(owner, { key = 9001, act = "selfDestruct" })
check(#F.sent == 0, "unknown action: ignored")

-- ------------------------------------------------------------------ actions over the network
H.section("phone app: actions")
d = act(owner, "lock")
check(d and d.why == nil and v:areAllDoorsLocked() and v.parts.TrunkDoor.d.locked, "net, 500 tiles: lock -> every door and the trunk locked")
check(last("appState") and last("appState").locked == true and last("appState").link == "net", "after an action: fresh appState (locked, net)")
F.runTicks(50, 450)
v.parts.GasTank:getModData().sentry = { by = "owner", at = F.hours, kwh = 50, since = F.hours }
d = act(owner, "unlock")
check(d.why == nil and not v.doors[1].d.locked and v.parts.GasTank:getModData().sentry == nil, "unlock: doors open, sentry disarmed (like the card)")
F.runTicks(50, 450)
local fl = S.stats.flashes
d = act(owner, "flash")
check(d.why == nil and S.stats.flashes == fl + 1, "flash: the sentry flash")
F.runTicks(50, 450)

-- horn: vanilla onHornStart, stopped by a one-shot OnTick after a second
local ticks = F.handlers("OnTick")
v.charge12 = 0
d = act(owner, "horn")
check(d.why == "NO_12V" and not v.horn and F.handlers("OnTick") == ticks, "horn with a flat 12 V battery -> NO_12V, no OnTick (vanilla needs power)")
v.charge12 = 1
d = act(owner, "horn")
check(d.why == nil and v.horn == true and F.handlers("OnTick") == ticks + 1, "horn: vanilla horn on, one OnTick")
act(owner, "horn")
check(v.hornStarts == 1, "horn again while sounding: not restarted")
F.advance(900); F.fire("OnTick")
check(v.horn == true, "horn: still on at 0.9 s")
F.advance(200); F.fire("OnTick")
check(v.horn == false and F.handlers("OnTick") == ticks and R.hornCount() == 0, "horn: off after 1 s, OnTick removed")

-- sentry from far away: the usual rules but not the 10 tiles
d = act(owner, "sentry", true)
check(d.why == "UNLOCKED", "sentry on with doors unlocked -> UNLOCKED (original rule)")
act(owner, "lock")
F.runTicks(50, 450)
d = act(owner, "sentry", true)
check(d.why == nil and v.parts.GasTank:getModData().sentry ~= nil, "sentry on from 500 tiles (app reach instead of 10 tiles)")
local s0, a0 = v.parts.GasTank:getModData().sentry, R.stats.actions
d = act(owner, "sentry", true)
check(d.why == nil and d.on == true and v.parts.GasTank:getModData().sentry == s0 and R.stats.actions == a0,
    "sentry on again (a 2 s old view, a double tap): nothing changes, not counted as an action")
do -- #8 broken lock: app lock sets appState.locked = true and warns BROKEN_LOCK
    local bv = tesla(9002)
    bv.doors[2].d.broken = true
    F.fire("OnSpawnVehicleEnd", bv)
    local bp = player("bapp", container(phoneKey(9002)), bv.x + 1, bv.y)
    local savedOnline = F.online
    F.online = { owner, stranger, bp }
    F.sent = {}
    cmds.appAction(bp, { key = 9002, act = "lock" })
    local st = last("appState")
    local den = F.lastSent("deny")
    check(st and st.locked == true and den and den.args.reason == "BROKEN_LOCK" and den.args.part == "DoorFrontRight",
        "broken lock: app lock -> appState.locked == true and BROKEN_LOCK DoorFrontRight")
    F.runTicks(50, 450)
    -- Commit 3: ACT.unlock with PASSENGER-only unlocks cabin, keeps lids locked
    MinidoracatVehicleManagerAPI = { canUse = function(_, _, perm)
        if perm == "PASSENGER" then return true, "MEMBER" end
        return false, "NOT_SHARED"
    end }
    bv.doors[2].d.broken = false
    cmds.appAction(bp, { key = 9002, act = "lock" })
    F.runTicks(50, 450)
    cmds.appAction(bp, { key = 9002, act = "unlock" })
    F.runTicks(50, 450)
    check(not bv.doors[1].d.locked and bv.parts.TrunkDoor.d.locked and bv.parts.EngineDoor.d.locked,
        "app unlock PASSENGER-only: cabin unlocked, TrunkDoor & EngineDoor kept locked")
    MinidoracatVehicleManagerAPI = nil
    -- Commit 5: lock confirmation chirp toggle (default on -> off -> noop -> on, VM/link/holder guards)
    local bmd = bv.parts.GasTank:getModData()
    local r0 = R.remember(bv, true)
    check(r0 and r0.chirp == true, "chirp: default appState.chirp == true when noChirp unset")
    local tx0, acts0 = bv.transmits, R.stats.actions
    F.sent = {}
    cmds.appAction(bp, { key = 9002, act = "chirp", on = false })
    local cd = last("appDone")
    local cs = last("appState")
    check(cd and cd.why == nil and cd.on == false and bmd.noChirp == true and bv.transmits == tx0 + 1
        and cs and cs.chirp == false and R.stats.actions == acts0 + 1,
        "chirp off: noChirp true, transmitted, appDone.on=false, appState.chirp=false")
    -- repeat off -> noop
    cmds.appAction(bp, { key = 9002, act = "chirp", on = false })
    check(R.stats.actions == acts0 + 1 and bv.transmits == tx0 + 1, "chirp off again: noop")
    -- lock while quiet does not emit chirp and sends chirp=false in appDone
    cmds.appAction(bp, { key = 9002, act = "lock" })
    check(last("appDone") and last("appDone").chirp == false, "appAction lock with noChirp -> appDone.chirp=false")
    F.runTicks(50, 450)
    -- stranger / VM refuse
    MinidoracatVehicleManagerAPI = { canUse = function() return false, "NOT_SHARED" end }
    cmds.appAction(bp, { key = 9002, act = "chirp", on = true })
    check(last("appDone").why == "NOT_OWNER" and bmd.noChirp == true, "chirp VM refused -> NOT_OWNER, modData unchanged")
    MinidoracatVehicleManagerAPI = nil
    cmds.appAction(stranger, { key = 9002, act = "chirp", on = true })
    check(last("appDone").why == "NO_PHONE_KEY" and bmd.noChirp == true, "chirp without phone key -> NO_PHONE_KEY")
    -- no link -> NO_LINK
    local gSaved = grid
    grid = false
    bp.x = bv.x + 500
    cmds.appAction(bp, { key = 9002, act = "chirp", on = true })
    check(last("appDone").why == "NO_LINK" and bmd.noChirp == true, "chirp with no link -> NO_LINK")
    grid = gSaved
    bp.x = bv.x + 1
    -- chirp on clears modData field
    cmds.appAction(bp, { key = 9002, act = "chirp", on = true })
    cd = last("appDone")
    check(cd and cd.why == nil and cd.on == true and bmd.noChirp == nil, "chirp on: noChirp cleared (nil)")
    cmds.appAction(bp, { key = 9002, act = "lock" })
    check(last("appDone") and last("appDone").chirp == true, "appAction lock with chirp on -> appDone.chirp=true")
    F.runTicks(50, 450)
    F.online = savedOnline
    F.vehicles[bv.id] = nil
end
d = act(owner, "sentry", false)
check(d.why == nil and v.parts.GasTank:getModData().sentry == nil, "sentry off remotely")
d = act(owner, "sentry", false)
check(d.why == "SENTRY_OFF", "sentry off when already off -> SENTRY_OFF")

-- frunk / liftgate: unlock first, open, animate; closing on a locked car locks the lid again
check(v:areAllDoorsLocked(), "car locked before the liftgate")
d = act(owner, "trunk", true)
check(d.why == nil and v.parts.TrunkDoor.d.open and not v.parts.TrunkDoor.d.locked, "liftgate: was locked -> unlocked and opened")
check(last("partAnim") and last("partAnim").part == "TrunkDoor" and last("partAnim").sound == true, "liftgate: partAnim with sound to clients")
d = act(owner, "trunk", false)
check(d.on == false and not v.parts.TrunkDoor.d.open and v.parts.TrunkDoor.d.locked, "liftgate closed on a locked car: locked again")
v.parts.TrunkDoor.d.locked, v.parts.TrunkDoor.d.broken = false, true -- unlocked with a broken lock (vanilla spawns these)
act(owner, "trunk", true)
d = act(owner, "trunk", false)
check(d.on == false and not v.parts.TrunkDoor.d.locked, "broken lock: closing doesn't lock it (it could never open again)")
check(act(owner, "trunk", true).why == nil, "broken lock: opens again from the app")
act(owner, "trunk", false)
v.parts.TrunkDoor.d.broken = false
v.kmh = 20
d = act(owner, "frunk", true)
check(d.why == "MOVING" and not v.parts.EngineDoor.d.open, "frunk while moving -> MOVING")
v.kmh = 0
d = act(owner, "frunk", true)
check(d.why == nil and v.parts.EngineDoor.d.open and d.on == true, "frunk opens (appDone on = true)")
d = act(owner, "frunk", false)
check(d.why == nil and not v.parts.EngineDoor.d.open and d.on == false, "frunk closes (appDone on = false)")
check(v.parts.EngineDoor.d.locked, "frunk lid closed on a locked car: locked again, same rule as the liftgate")
v.parts.TrunkDoor.d.open = true -- someone opened the liftgate by hand since the app's last poll
local tx = v.doorTx or 0
d = act(owner, "trunk", true)
check(d.why == nil and v.parts.TrunkDoor.d.open and d.on == true and (v.doorTx or 0) == tx, "liftgate already open, app asks open: nothing moves")
d = act(owner, "trunk", false)
check(d.why == nil and not v.parts.TrunkDoor.d.open and d.on == false, "liftgate: app asks closed -> closed")
-- the Cybertruck's tonneau cover: the same swing as the liftgate (unlock, open, close locks again on a locked car);
-- a car without one says NO_DOOR and moves nothing
d = act(owner, "tonneau", true)
check(d.why == "NO_DOOR", "tonneau on a car without one -> NO_DOOR")
v.parts.TrunkTonneau = door("TrunkTonneau")
v.parts.TrunkTonneau.d.locked = true
d = act(owner, "tonneau", true)
check(d.why == nil and d.on == true and v.parts.TrunkTonneau.d.open and not v.parts.TrunkTonneau.d.locked
    and last("partAnim") and last("partAnim").part == "TrunkTonneau", "tonneau: was locked -> unlocked, opened, partAnim")
check(last("appState") and last("appState").tonneau == true, "tonneau: the record says open")
d = act(owner, "tonneau", false)
check(d.why == nil and not v.parts.TrunkTonneau.d.open and v.parts.TrunkTonneau.d.locked, "tonneau closed on a locked car: locked again")
v.parts.TrunkTonneau = nil
do -- the Roadster's soft top (Specs softTop): the liftgate's rules; a car without the flag says NO_DOOR even with the part
local scriptY = v.script
v.parts.SoftTop = door("SoftTop")
local top = v.parts.SoftTop.d
d = act(owner, "softtop", true)
check(d.why == "NO_DOOR" and not top.open, "softtop on a Model Y (no Specs softTop), even with a SoftTop part -> NO_DOOR")
v.script = "Base.MinidoracatTesla_Roadster"
d = act(stranger, "softtop", true)
check(d.why == "NO_PHONE_KEY" and not top.open, "softtop without the phone key: NO_PHONE_KEY, the top stays shut")
v.kmh = 20
d = act(owner, "softtop", true)
check(d.why == "MOVING" and not top.open, "softtop while moving -> MOVING (2.5 owner's manual 7-9)")
v.kmh = 0
top.locked = true
d = act(owner, "softtop", true)
check(d.why == nil and d.on == true and top.open and not top.locked and last("partAnim")
    and last("partAnim").part == "SoftTop" and last("partAnim").sound == true, "softtop: was locked -> unlocked, opened, partAnim with sound")
check(last("appState") and last("appState").softtop == true, "softtop: the record says open (top down)")
d = act(owner, "softtop", false)
check(d.why == nil and d.on == false and not top.open and top.locked, "softtop closed on a locked car: locked again (Liftgate L.LIDS)")
-- the hats of whoever sits in it follow the top: every way it moves tells HatHide (server HatHide.lua H.car). Counted
-- as "told or not": other harness files load Liftgate.lua again, each load wraps the actions once more
H.require("MinidoracatTesla/HatHide")
local moved, hatCar = 0, T.HatHide.car
T.HatHide.car = function(c) if c == v then moved = moved + 1 end end
local function told(f) local was = moved; f(); return moved > was end
local roof = v.parts.SoftTop
function roof:getScriptPart() return { getModelCount = function() return 0 end } end
check(told(function() act(owner, "softtop", true) end) and told(function() act(owner, "softtop", false) end),
    "soft top opened, closed: HatHide told each time")
check(told(function() ISUninstallVehiclePart.complete({ vehicle = v, part = roof }) end)
    and told(function() ISInstallVehiclePart.complete({ vehicle = v, part = roof, item = {} }) end),
    "soft top taken off, fitted: told")
owner._admin = true -- the mechanics cheat (harness checkPermissions)
check(told(function() T.Liftgate.onVehicleCommand("vehicle", "repair", owner, { vehicle = v:getId() }) end),
    "the admin repair (refits a missing top): told")
owner._admin = nil
check(not told(function() ISUninstallVehiclePart.complete({ vehicle = v, part = v.parts.TrunkDoor }) end),
    "another part taken off: not told")
T.HatHide.car = hatCar
R.remember(v)
check(R.record(9001).softtop == false, "record: softtop false when shut on a Roadster")
v.script = scriptY
R.remember(v)
check(R.record(9001).softtop == nil, "record: no softtop field on other cars")
v.parts.SoftTop = nil
end
do -- the Roadster Rocket's wing (Specs wing): the soft top's rules, but it never locks; NO_DOOR without the flag
local scriptY = v.script
v.parts.TeslaWing = door("TeslaWing")
local wing = v.parts.TeslaWing.d
d = act(owner, "wing", true)
check(d.why == "NO_DOOR" and not wing.open, "wing on a Model Y (no Specs wing), even with a TeslaWing part -> NO_DOOR")
v.script = "Base.MinidoracatTesla_Roadster2"
v.kmh = 20
d = act(owner, "wing", true)
check(d.why == "MOVING" and not wing.open, "wing while moving -> MOVING")
v.kmh = 0
d = act(owner, "wing", true)
check(d.why == nil and d.on == true and wing.open and last("partAnim") and last("partAnim").part == "TeslaWing",
    "wing: rises (appDone on = true, partAnim)")
check(last("appState") and last("appState").wing == true, "wing: the record says up")
local bpart = T.Battery.part(v)
bpart:getModData().chg = { power = "grid" }
d = act(owner, "wing", false)
check(d.why == "CABLE_PLUGGED" and wing.open, "E2: the wing lowered from the app with a charge cable in -> CABLE_PLUGGED, it stays up")
bpart:getModData().chg = nil
d = act(owner, "wing", false)
check(d.why == nil and d.on == false and not wing.open and not wing.locked, "wing lowered on a locked car: never locked")
R.remember(v)
check(R.record(9001).wing == false, "record: wing false when down on a Roadster Rocket")
v.script = scriptY
R.remember(v)
check(R.record(9001).wing == nil, "record: no wing field on other cars")
v.parts.TeslaWing = nil
end
do -- (a block: the main chunk is near Lua's 200 locals)
-- the Model X's falcon wing doors (Specs falcon): both at once, the same rules as the liftgate. On a car without them
-- (this Model Y: ordinary rear doors) falcon says NO_DOOR and its rear doors stay shut
local RL, RR = v.parts.DoorRearLeft.d, v.parts.DoorRearRight.d
d = act(owner, "falcon", true)
check(d.why == "NO_DOOR" and not RL.open and not RR.open, "falcon on a Model Y -> NO_DOOR, its rear doors stay shut")
check(last("appState") == nil, "falcon refused: no appState sent")
local script0 = v.script
v.script = "Base.MinidoracatTesla_ModelX"
for _, dd in ipairs(v.doors) do dd.d.locked = true end
v.kmh = 20
d = act(owner, "falcon", true)
check(d.why == "MOVING" and not RL.open and not RR.open and RL.locked, "falcon while moving -> MOVING, nothing moves")
v.kmh = 0
RR.broken = true
d = act(owner, "falcon", true)
check(d.why == "LOCK_BROKEN" and not RL.open and not RR.open and RL.locked and RR.locked,
    "falcon, the right wing's lock broken -> LOCK_BROKEN before anything moves (the left stays shut and locked)")
RR.broken = false
-- review cc-1: opening the wings unlocks the car, so sentry goes off with it (like the app's unlock; S.canArm needs a
-- locked car)
local md = v.parts.GasTank:getModData()
md.sentry = { by = "owner", at = F.hours, kwh = 50, since = F.hours }
d = act(owner, "falcon", true)
check(md.sentry == nil and last("appState").sentry == false, "falcon opened with sentry on: sentry disarmed, the record says off")
local anims = {}
for _, m in ipairs(F.sent) do if m.cmd == "partAnim" then anims[#anims + 1] = m.args.part end end
table.sort(anims)
check(d.why == nil and d.on == true and RL.open and RR.open and not RL.locked and not RR.locked
    and table.concat(anims, ",") == "DoorRearLeft,DoorRearRight", "falcon: both wings unlocked and opened, partAnim for each")
check(last("appState") and last("appState").falcon == true, "falcon: the record says open")
local fa = R.stats.actions
md.sentry = { by = "owner", at = F.hours, kwh = 50, since = F.hours }
d = act(owner, "falcon", true)
check(d.why == nil and d.on == true and R.stats.actions == fa, "falcon already open, app asks open: nothing moves")
check(md.sentry ~= nil, "falcon already open: nothing moved, sentry left as it was")
md.sentry = nil
d = act(owner, "falcon", false)
check(d.why == nil and d.on == false and not RL.open and not RR.open and RL.locked and RR.locked,
    "falcon closed while the front doors are locked: both wings locked again (the car stays locked)")
check(last("appState").falcon == false and last("appState").locked == true, "falcon: the record says shut, car locked")
RL.open = true -- someone opened the left wing by hand: one open is enough for the app's 'open'
d = act(owner, "falcon", false)
check(d.why == nil and not RL.open and not RR.open, "falcon: one wing open, app asks closed -> it closes")
-- review R1-1: the wings lock again however they were shut, while both front doors are locked
act(owner, "falcon", true)
RL.open = false -- the left one shut by hand (unlocked), then the app shuts the right one: both lock
d = act(owner, "falcon", false)
check(d.why == nil and not RR.open and RL.locked and RR.locked, "falcon: one shut by hand, the app shuts the other -> both lock")
act(owner, "falcon", true)
RL.open, RR.open = false, false -- both shut by hand, unlocked: the app's close has nothing to move and still locks them
local fa2 = R.stats.actions
d = act(owner, "falcon", false)
check(d.why == nil and RL.locked and RR.locked, "falcon: both shut by hand, the app's close (nothing to move) locks them")
check(R.stats.actions == fa2 + 1, "falcon: that relock counts as an action (logged), not 'already so'")
-- review round 2 (R2-3): a liftgate shut while the wings stood open and unlocked stays unlocked (the cabin is not all
-- locked); once the wings lock again the car reads locked, so the lids lock with them
local tg = v.parts.TrunkDoor.d
act(owner, "falcon", true)
act(owner, "trunk", true)
act(owner, "trunk", false)
check(not tg.open and not tg.locked, "liftgate shut while the wings stand unlocked: not locked yet")
d = act(owner, "falcon", false)
check(d.why == nil and RL.locked and RR.locked and tg.locked and v.parts.EngineDoor.d.locked,
    "app: wings open -> liftgate open, shut -> wings shut: wings and liftgate locked")
act(owner, "falcon", true)
RL.open = false -- shut by hand: the close action's hook (Liftgate.relock) locks it
check(T.Liftgate.relock(v, v:getPartById("DoorRearLeft")) == true and RL.locked, "falcon: a wing shut by hand locks (Liftgate.relock)")
act(owner, "falcon", false)
v.script = script0
RL.open = false
RL.locked = false
check(T.Liftgate.relock(v, v:getPartById("DoorRearLeft")) == false and not RL.locked,
    "Model Y rear door shut on a locked car: an ordinary door, not relocked")
RL.locked = true
v.script = "Base.MinidoracatTesla_ModelX"
-- review R1-2: a removed lid or wing (part there, no item) with its door object still "open" reads shut in the app
local gate = v.parts.TrunkDoor
gate.d.open = true
function gate:getInventoryItem() return nil end
RL.open = true
local rlGet = v.parts.DoorRearLeft.getInventoryItem
function v.parts.DoorRearLeft:getInventoryItem() return nil end
R.remember(v)
local rec = R.record(v.keyId)
check(rec ~= nil and rec.trunk == false and rec.falcon == false, "removed liftgate / left wing, door 'open': the app reads them shut")
gate.getInventoryItem, gate.d.open = function() return {} end, false
v.parts.DoorRearLeft.getInventoryItem, RL.open = rlGet, false
v.doors[1].d.locked = false
act(owner, "falcon", true)
act(owner, "falcon", false)
check(not RL.locked and not RR.locked, "falcon closed on an unlocked car: the wings stay unlocked")
local rlPart, rrPart = v.parts.DoorRearLeft, v.parts.DoorRearRight
v.parts.DoorRearLeft = nil
d = act(owner, "falcon", true)
check(d.why == nil and RR.open and not RL.open, "falcon, left wing removed: the right one still opens")
act(owner, "falcon", false)
v.parts.DoorRearRight = nil
check(act(owner, "falcon", true).why == "NO_DOOR", "falcon, both wings removed -> NO_DOOR")
v.parts.DoorRearLeft, v.parts.DoorRearRight = rlPart, rrPart
v.script = script0
for _, dd in ipairs(v.doors) do dd.d.locked = true end
end
do -- the Cybercab (Specs butterfly, frunk = false): its two doors at once (they swing up and out, rider guide p.5); no
-- frunk and no hood from the app ("the hood cannot be opened"). Other cars: butterfly NO_DOOR, their frunk as before
local FL, FR, hood = v.parts.DoorFrontLeft.d, v.parts.DoorFrontRight.d, v.parts.EngineDoor.d
local script0 = v.script
d = act(owner, "butterfly", true)
check(d.why == "NO_DOOR" and not FL.open and not FR.open, "butterfly on a Model Y -> NO_DOOR, its front doors stay shut")
v.script = "Base.MinidoracatTesla_ModelX"
d = act(owner, "butterfly", true)
check(d.why == "NO_DOOR" and not FL.open and not FR.open, "butterfly on a Model X (falcon, not butterfly) -> NO_DOOR")
v.script = "Base.MinidoracatTesla_Cybercab"
d = act(owner, "falcon", true)
check(d.why == "NO_DOOR" and not v.parts.DoorRearLeft.d.open, "falcon on a Cybercab -> NO_DOOR (only the flag counts)")
d = act(owner, "frunk", true)
check(d.why == "NO_DOOR" and not hood.open, "frunk on a Cybercab (no front trunk) -> NO_DOOR, the hood stays shut")
for _, dd in ipairs(v.doors) do dd.d.locked = true end
v.kmh = 20
d = act(owner, "butterfly", true)
check(d.why == "MOVING" and not FL.open and not FR.open and FL.locked, "butterfly while moving -> MOVING, nothing moves")
v.kmh = 0
FR.broken = true
d = act(owner, "butterfly", true)
check(d.why == "LOCK_BROKEN" and not FL.open and not FR.open and FL.locked and FR.locked,
    "butterfly, the right door's lock broken -> LOCK_BROKEN before anything moves")
FR.broken = false
local md = v.parts.GasTank:getModData()
md.sentry = { by = "owner", at = F.hours, kwh = 50, since = F.hours } -- review cc-1: opening disarms sentry (car unlocked)
F.sent = {}
d = act(owner, "butterfly", true)
check(md.sentry == nil and last("appState").sentry == false, "butterfly opened with sentry on: sentry disarmed, the record says off")
local anims = {}
for _, m in ipairs(F.sent) do if m.cmd == "partAnim" then anims[#anims + 1] = m.args.part end end
table.sort(anims)
check(d.why == nil and d.on == true and FL.open and FR.open and not FL.locked and not FR.locked
    and table.concat(anims, ",") == "DoorFrontLeft,DoorFrontRight", "butterfly: both doors unlocked and opened, partAnim for each")
check(last("appState") and last("appState").butterfly == true and last("appState").frunk == nil and last("appState").falcon == nil,
    "butterfly: the record says open; no frunk or falcon field on a Cybercab")
local ba = R.stats.actions
md.sentry = { by = "owner", at = F.hours, kwh = 50, since = F.hours }
d = act(owner, "butterfly", true)
check(d.why == nil and d.on == true and R.stats.actions == ba, "butterfly already open, app asks open: nothing moves")
check(md.sentry ~= nil, "butterfly already open: nothing moved, sentry left as it was")
md.sentry = nil
d = act(owner, "butterfly", false)
check(d.why == nil and d.on == false and not FL.open and not FR.open and not FL.locked and not FR.locked,
    "butterfly closed: shut, and unlocked (opening them unlocked the car, as by hand; the app's lock locks it)")
check(last("appState").butterfly == false and last("appState").locked == false, "butterfly: the record says shut, car unlocked")
check(act(owner, "lock").why == nil and FL.locked and FR.locked, "the app's lock locks the Cybercab's doors again")
v.script = script0
R.remember(v)
check(R.record(9001).butterfly == nil and R.record(9001).frunk == false, "Model Y record: no butterfly field, its frunk shut")
for _, dd in ipairs(v.doors) do dd.d.locked = true end
end

-- charging: no cable -> NOT_PLUGGED; with a cable the call goes to Charge.setStopped
d = act(owner, "charge", false)
check(d.why == "NOT_PLUGGED", "charge with no cable -> NOT_PLUGGED")
local realStop = T.Charge and T.Charge.setStopped
T.Charge = T.Charge or {}
local stopArg
T.Charge.setStopped = function(car, stop) stopArg = { car, stop }; return true end
d = act(owner, "charge", false)
check(d.why == nil and stopArg[1] == v and stopArg[2] == true, "charge off -> Charge.setStopped(v, true)")
act(owner, "charge", true)
check(stopArg[2] == false, "charge on -> Charge.setStopped(v, false)")
T.Charge.setStopped = realStop

-- ------------------------------------------------------------------ power out: Bluetooth only
H.section("phone app: power out")
grid = false
owner.x = v.x + 51
d = act(owner, "unlock")
check(d.why == "NO_LINK" and v:areAllDoorsLocked(), "grid down, 51 tiles: NO_LINK, still locked")
owner.x = v.x + 49
d = act(owner, "unlock")
check(d.why == nil and not v:areAllDoorsLocked(), "grid down, 49 tiles: Bluetooth, unlocked")
F.runTicks(50, 450)
F.sent = {}
owner.x = v.x + 51
cmds.appStatus(owner, { key = 9001 })
local st = last("appState")
check(st and st.link == nil and st.pct ~= nil and st.locked == false, "grid down, 51 tiles: status = last record, no link")
grid = true

-- ------------------------------------------------------------------ last record for an unloaded car
H.section("phone app: last record")
act(owner, "lock")
F.runTicks(50, 450)
local hours = F.hours
F.vehicles[v:getId()] = nil -- the car unloads
F.sent = {}
cmds.appStatus(owner, { key = 9001 })
st = last("appState")
check(st and st.link == nil and st.x == math.floor(v.x) and st.locked == true and st.pct == 80 and st.car == "MinidoracatTesla_ModelY",
    "unloaded: the server's last record (position, locked, battery)")
check(st and st.h ~= nil, "last record carries its game hour")
check(st and st.skin == 4, "last record carries the paint (skin index) for the app's car picture")
local db = gos[T.Store.SYSTEM]
local saved = {}
for _, k in ipairs(db.keys) do saved[k] = true end
check(db and db.registers == 1 and db.md.seen["9001"] ~= nil and saved.seen and saved.alerts and saved.inbox and saved.keyIds,
    "records in the server-only GOS store (saved keys seen, alerts, inbox, keyIds; registered once)")
check(db.md.getInitialStateForClient() == nil, "GOS system sends nothing to clients")
local wild = tesla(7777) -- a Tesla the world spawned, never seen by an app
R.onLoad(wild)
R.remember(wild)
check(db.md.seen["7777"] == nil, "a loaded car the app never asked about gets no record")
F.vehicles[wild:getId()] = nil
-- a livery whose pack was removed loads as a random car with the same keyId (livery.md T3): the key registry, the
-- record and the alerts of that keyId go, only when the keyId was a livery ("livs") whose script is gone
do
    local ids, livs = T.Store.get("keyIds"), T.Store.get("livs")
    local GONE = "Base.Gone_Cybertruck_Camo"
    local function was(key, liv) -- a Tesla the app knew, with an alert
        ids[key], db.md.seen[key] = "MinidoracatTesla_Cybertruck", { car = "MinidoracatTesla_Cybertruck", script = liv or "Base.MinidoracatTesla_Cybertruck" }
        T.Store.get("alerts")[key], livs[key] = { { key = tonumber(key) } }, liv
    end
    local function now(key, script)
        local c = F.vehicle({ keyId = tonumber(key) })
        c.script = script
        local n = #H.logLines
        F.fire("OnSpawnVehicleEnd", c)
        return #H.logLines - n
    end
    local function kept(key) return ids[key] and db.md.seen[key] and T.Store.get("alerts")[key] end
    was("6001", GONE)
    check(now("6001", "Base.StepVan") == 1 and ids["6001"] == nil and db.md.seen["6001"] == nil
        and T.Store.get("alerts")["6001"] == nil and livs["6001"] == nil,
        "a livery's keyId on another car, its script gone: registry, record, alerts and the mark dropped, one log line")
    check(now("6001", "Base.StepVan") == 0, "...loading again: nothing, no log")
    was("6002", GONE)
    check(now("6002", "Base.TrailerCover") == 1 and not kept("6002"), "...on a trailer too (the car it carried is gone)")
    was("6003", GONE)
    H.vehicleScripts[GONE] = {}
    check(now("6003", "Base.StepVan") == 0 and kept("6003") and livs["6003"] == GONE,
        "the pack still there (another car drew the same keyId, or the def was refused): kept")
    H.vehicleScripts[GONE] = nil
    was("6004")
    check(now("6004", "Base.StepVan") == 0 and kept("6004"), "a factory Tesla's keyId on a vanilla car (the same random number): kept")
    check(now("6005", "Base.StepVan") == 0, "a vanilla car's own keyId: nothing")
    -- K.register (the same event): a livery car leaves its script; a keyId that was one follows the car it is now
    local LIV = "Base.TestLivApp_Cybertruck_Mark"
    T.Specs[LIV], T.Livery.byId[LIV] = T.Specs["Base.MinidoracatTesla_Cybertruck"], {}
    local lc = tesla(6006)
    lc.script = LIV
    F.fire("OnSpawnVehicleEnd", lc)
    local marked = livs["6006"]
    T.Specs[LIV], T.Livery.byId[LIV] = nil, nil
    lc.script = "Base.MinidoracatTesla_ModelY"
    function lc:getScript() return { getCarModelName = function() return nil end, getName = function() return "MinidoracatTesla_ModelY" end } end
    F.fire("OnSpawnVehicleEnd", lc)
    check(marked == LIV and livs["6006"] == nil and ids["6006"] == "MinidoracatTesla_ModelY",
        "a livery car's keyId keeps its script name; the engine made it a factory Model Y: no mark, the registry says Model Y")
    F.vehicles[lc:getId()] = nil
    -- keyIds are random: the same one on a second Tesla model while the first is still a script is two cars' ("dups")
    local dups = T.Store.get("dups")
    local function model(c, name)
        c.script = "Base." .. name
        function c:getScript() return { getCarModelName = function() return nil end, getName = function() return name end } end
        F.fire("OnSpawnVehicleEnd", c)
    end
    local dc = tesla(6007)
    H.vehicleScripts["Base.MinidoracatTesla_ModelY"] = {}
    model(dc, "MinidoracatTesla_ModelY")
    model(dc, "MinidoracatTesla_ModelY")
    local alone = dups["6007"]
    H.vehicleScripts["Base.MinidoracatTesla_ModelY"] = nil
    model(dc, "MinidoracatTesla_Model3")
    local gone = dups["6007"]
    H.vehicleScripts["Base.MinidoracatTesla_ModelY"] = {}
    ids["6007"] = "MinidoracatTesla_ModelY"
    model(dc, "MinidoracatTesla_Model3")
    local d7 = dups["6007"] or {}
    check(alone == nil and gone == nil and dups["6006"] == nil and d7["Base.MinidoracatTesla_ModelY"] and d7["Base.MinidoracatTesla_Model3"]
        and ids["6007"] == "MinidoracatTesla_ModelY",
        "the same car again, or the first model's script gone: one car; a second model with the first still a script: both scripts marked")
    -- once shared, every script the keyId turns up on counts (its livery gone, the engine made the car a third model)
    H.vehicleScripts["Base.MinidoracatTesla_ModelY"] = nil
    model(dc, "MinidoracatTesla_ModelS")
    check(dups["6007"]["Base.MinidoracatTesla_ModelS"] == true, "a shared keyId on a third model, the earlier script gone: added all the same")
    -- that keyId's last car was a livery whose pack is gone, a vanilla car now: everything of the keyId goes, shared or not
    was("6007", GONE)
    check(now("6007", "Base.StepVan") == 1 and not kept("6007") and T.Store.get("alerts")["6007"] == nil and livs["6007"] == nil,
        "a shared keyId whose livery is gone: dropped like any other (its alerts may be the gone car's)")
    H.vehicleScripts["Base.MinidoracatTesla_ModelY"] = nil
    F.vehicles[dc:getId()] = nil
    for _, k in ipairs({ "6003", "6004", "6006", "6007" }) do ids[k], db.md.seen[k], T.Store.get("alerts")[k], livs[k], dups[k] = nil, nil, nil, nil, nil end
end
d = act(owner, "unlock")
check(d.why == "NOT_LOADED", "unloaded: actions refused (NOT_LOADED) even with the grid up")
local other = tesla(4242) -- the id is reused by another car: never mistaken for ours
other.id = v:getId()
F.vehicles[other.id] = other
check(R.loadedCar(9001) == nil, "vehicle id reused by another car: not this keyId's car")
F.vehicles[other.id] = v

-- ------------------------------------------------------------------ VehicleManager rights on top of the key
H.section("phone app: VehicleManager")
local asked = {}
local answer = { ok = false, why = "NOT_AUTHORIZED" }
MinidoracatVehicleManagerAPI = { canUse = function(p, car, code, ctx)
    asked[#asked + 1] = { code = code, silent = ctx and ctx.silent, mod = ctx and ctx.mod }
    return answer.ok, answer.why
end }
d = act(owner, "unlock")
check(d.why == "NOT_OWNER" and v:areAllDoorsLocked(), "car bound to someone else: phone key holder refused (NOT_OWNER), still locked")
check(asked[#asked].code == "PASSENGER" and asked[#asked].silent == false and asked[#asked].mod == T.MODULE,
    "VM asked PASSENGER, not silent (an admin's remote unlock is audited like in person)")
answer.why = "RENT_LOCKED"
d = act(owner, "flash")
check(d.why == "RENT_LOCKED", "VM rental lock -> RENT_LOCKED")
answer.why = "FACTION_PAUSED"
check(act(owner, "horn").why == "FACTION_PAUSED", "VM faction paused -> FACTION_PAUSED")
asked = {}
act(owner, "frunk")
check(#asked == 2 and asked[1].code == "REPAIR" and asked[2].code == "SALVAGE", "frunk: VM REPAIR or SALVAGE (the hood adapter)")
asked = {}
act(owner, "trunk")
check(asked[1].code == "CARGO", "liftgate: VM CARGO")
asked = {}
do
local vmScript = v.script
v.script = "Base.MinidoracatTesla_Roadster"
v.parts.SoftTop = door("SoftTop")
d = act(owner, "softtop", true)
check(asked[1].code == "PASSENGER" and d.why == answer.why and not v.parts.SoftTop.d.open,
    "soft top: VM PASSENGER (like the doors); refused (" .. tostring(d.why) .. ") -> nothing moves")
v.parts.SoftTop, v.script = nil, vmScript
end
do
local vmScript = v.script
asked = {}
v.script = "Base.MinidoracatTesla_Roadster2"
v.parts.TeslaWing = door("TeslaWing")
d = act(owner, "wing", true)
check(asked[1] and asked[1].code == "PASSENGER" and d.why == answer.why and not v.parts.TeslaWing.d.open,
    "Roadster Rocket wing: VM PASSENGER (like the soft top); refused (" .. tostring(d.why) .. ") -> nothing moves")
v.parts.TeslaWing, v.script = nil, vmScript
asked = {}
end
do
local vmScript = v.script
asked = {}
v.script = "Base.MinidoracatTesla_Cybercab"
d = act(owner, "butterfly", true)
check(asked[1].code == "PASSENGER" and d.why == answer.why and not v.parts.DoorFrontLeft.d.open,
    "Cybercab doors: VM PASSENGER (like the doors in person); refused (" .. tostring(d.why) .. ") -> nothing moves")
v.script = vmScript
asked = {}
end
asked = {}
act(owner, "charge", true)
check(asked[1].code == "FUEL", "charging: VM FUEL")
answer.why = "NOT_AUTHORIZED"
do
    asked = {}
    local script0 = v.script
    v.script = "Base.MinidoracatTesla_ModelX"
    d = act(owner, "falcon", true)
    v.script = script0
    check(#asked == 1 and asked[1].code == "PASSENGER" and d.why == "NOT_OWNER" and not v.parts.DoorRearLeft.d.open,
        "falcon wings: VM PASSENGER (rear doors in person); car bound to someone else -> refused, nothing opens")
end
asked = {}
v.parts.GasTank:getModData().sentry = nil
d = act(owner, "sentry", true)
check(d.why == "NOT_OWNER" and asked[1].code == "PASSENGER" and v.parts.GasTank:getModData().sentry == nil,
    "sentry: VM PASSENGER like a remote lock; car bound to someone else -> an old phone key can't arm it")
v.parts.GasTank:getModData().sentry = { by = "owner", at = F.hours, kwh = 50, since = F.hours }
d = act(owner, "sentry", false)
check(d.why == "NOT_OWNER" and v.parts.GasTank:getModData().sentry ~= nil, "...nor turn it off from afar")
v.parts.GasTank:getModData().sentry = nil
F.sent = {}
asked = {}
cmds.appStatus(owner, { key = 9001 })
st = last("appState")
check(st and st.deny == "NOT_OWNER" and st.x == nil and asked[1].code == "TRACK" and asked[1].silent == true,
    "status: VM TRACK (silent), refused -> no position")
F.vehicles[v:getId()] = nil -- unloaded: VM can't be asked, so no record and no alerts (a revoked share stays revoked)
F.sent = {}
cmds.appStatus(owner, { key = 9001 })
st = last("appState")
check(st and st.deny == "UNVERIFIED" and st.x == nil and st.pct == nil, "older VehicleManager (no canTrackKeyId), car unloaded: status refused (UNVERIFIED), no record")
cmds.appAlerts(owner, { key = 9001 })
check(last("appAlerts") and last("appAlerts").deny == "UNVERIFIED" and last("appAlerts").list == nil, "older VehicleManager, car unloaded: no alerts, told why")
F.vehicles[v:getId()] = v
answer.ok, answer.why = true, "UNCLAIMED"
d = act(owner, "unlock")
check(d.why == nil and not v:areAllDoorsLocked(), "unclaimed car (VM UNCLAIMED): the phone key is enough")
F.runTicks(50, 450)
d = act(stranger, "unlock")
check(d.why == "NO_PHONE_KEY", "unclaimed car: no phone key still refused (VM UNCLAIMED is not enough)")
do
    -- canUse is the loaded car's: the record and the alerts are the keyId's, so the keyId's records of this model have
    -- to allow it too (a second car of the model with the same keyId cannot be told apart)
    local track, twinOk = {}, true
    MinidoracatVehicleManagerAPI.canTrackKeyId = function(p, keyId, script)
        track[#track + 1] = { keyId = keyId, script = script }
        return twinOk, twinOk and "OWNER" or "NOT_AUTHORIZED"
    end
    F.sent = {}
    cmds.appStatus(owner, { key = 9001 })
    local mine = last("appState")
    twinOk = false
    F.sent = {}
    cmds.appStatus(owner, { key = 9001 })
    cmds.appAlerts(owner, { key = 9001 })
    st = last("appState")
    check(mine.deny == nil and mine.x ~= nil and track[1].keyId == 9001 and track[1].script == v:getScriptName()
        and st.deny == "NOT_OWNER" and st.x == nil and last("appAlerts").deny == "NOT_OWNER" and last("appAlerts").list == nil,
        "loaded car, canUse passes: asked by keyId and its model too; another record of them refuses -> no position, no alerts")
    -- a keyId two models share ("dups"): canUse on the loaded car, then both models' records
    T.Store.get("dups")["9001"] = { [v:getScriptName()] = true, ["Base.B"] = true }
    twinOk, track, asked = true, {}, {}
    F.sent = {}
    cmds.appStatus(owner, { key = 9001 })
    local seen = {}
    for _, t in ipairs(track) do seen[t.script] = true end
    check(last("appState").deny == nil and asked[1].code == "TRACK" and #track == 2 and seen[v:getScriptName()] and seen["Base.B"],
        "loaded car whose keyId two models share: canUse, then each model's records")
    MinidoracatVehicleManagerAPI.canTrackKeyId = nil
    F.sent = {}
    cmds.appStatus(owner, { key = 9001 })
    cmds.appAlerts(owner, { key = 9001 })
    check(last("appState").deny == "UNVERIFIED" and last("appAlerts").deny == "UNVERIFIED" and last("appAlerts").list == nil,
        "...an older VehicleManager cannot ask about the other model: nothing shown (UNVERIFIED), loaded or not")
    T.Store.get("dups")["9001"] = nil
end
MinidoracatVehicleManagerAPI = nil

-- ------------------------------------------------------------------ record while charging: the HUD's projection
H.section("phone app: charging record")
local gas = v.parts.GasTank
gas:getModData().chg = { kw = 10, last = F.hours - 0.5, added = 0, target = 90 }
local before = T.Battery.kwh(gas)
local r = R.remember(v)
local want = T.Battery.chargeEstimate(gas, gas:getModData().chg, F.hours)
check(want > before and r.pct == math.floor(want * 100 / T.Battery.capacity(gas) + 0.5) and r.chg == "charging",
    "charging: record pct = the HUD projection since the last settlement")
check(r.mins and r.mins > 0, "charging: minutes left from the projection")
do -- a Supercharger: the kW on its DC curve at the projected charge, the minutes on the same curve as the card's
gas:getModData().chg = { kind = "Supercharger", kw = 250, peak = 250, last = F.hours - 0.05, added = 0, target = 90 }
local sr = R.remember(v)
local sk, _, sh, scap = T.Battery.chargeEstimate(gas, gas:getModData().chg, F.hours)
check(sr.kw == math.floor(T.Battery.chargeKwAt(gas:getModData().chg, scap, sk) * 10 + 0.5) / 10 and sr.kw < 250
    and sr.mins == math.floor(sh * 60 + 0.5), string.format("Supercharger: the app shows %.1f kW and %d min, the card's curve",
        sr.kw, sr.mins or -1))
end
do
    local c = gas:getModData().chg
    local amount = T.Battery.kwh(gas)
    gas:setContainerContentAmount(T.Battery.capacity(gas) * 0.85)
    c.paused, c.target = "stopped", 80
    check(R.remember(v).atLimit == true, "phone snapshot blocks resume above the new limit")
    c.target = 90
    local stopped = R.remember(v)
    check(not stopped.atLimit and stopped.chg == "stopped", "raising the limit permits Start but does not press it")
    c.paused = nil
    gas:setContainerContentAmount(amount)
end
local wasRunning = v.running
v.running = true
check(R.remember(v).drive == false, "motor on while plugged in: the app says Parked, like the HUD's P")
gas:getModData().chg = nil
check(R.remember(v).drive == true, "motor on, unplugged: Driving")
SandboxVars.CarGasConsumption = 0 -- vanilla Gas Consumption 0: driving takes no charge (Core.lua T.kmPerKwh nil)
local rz = R.remember(v)
check(rz.km == nil and rz.pct ~= nil, "Gas Consumption 0: the record has no km (no range limit), pct as usual")
local gasKwh = T.Battery.kwh(gas)
gas:setContainerContentAmount(0)
check(R.remember(v).km == 0, "Gas Consumption 0, empty pack: the record says 0 km")
gas:setContainerContentAmount(gasKwh)
SandboxVars.CarGasConsumption = nil
check(R.remember(v).km ~= nil, "...a number again once driving takes charge")
-- r.soh records pack condition (37, 0, nil when no pack)
do
    local c0, it0 = gas:getCondition(), gas.item
    gas:setCondition(37)
    local s37 = R.remember(v).soh
    gas:setCondition(0)
    local s0 = R.remember(v).soh
    gas.item = nil
    local snil = R.remember(v).soh
    gas.item = it0
    gas:setCondition(c0)
    check(s37 == 37 and s0 == 0 and snil == nil,
        "Remote.remember records r.soh = 37, 0 at dead pack, nil when pack missing")
end
v.running = wasRunning
-- the battery update also runs for VirtualVehicle (no getKeyId): no record, the drain goes on
local realRemember, remembered = R.remember, 0
R.remember = function() remembered = remembered + 1 end
local fakePart = { getInventoryItem = function() return {} end, getModData = function() return { dur = 1 } end,
    getCondition = function() return 100 end }
T.Update.Battery({ _class = "VirtualVehicle" }, fakePart, 0)
check(remembered == 0, "battery update with a VirtualVehicle (no getKeyId): no record")
T.Update.Battery({ _class = "BaseVehicle" }, fakePart, 0)
check(remembered == 1, "battery update with a BaseVehicle: record")
R.remember = realRemember

-- ------------------------------------------------------------------ alerts per car
H.section("phone app: alerts")
for i = 1, 12 do T.Inbox.notify("owner", { kind = "touch", what = "door", key = 9001, i = i }) end
T.Inbox.notify("owner", { kind = "touch", what = "door", key = 5555 })
F.sent = {}
cmds.appAlerts(owner, { key = 9001 })
local al = last("appAlerts")
check(al and #al.list == R.MAX_ALERTS and al.list[R.MAX_ALERTS].i == 12, "alerts: this car's newest 10")
F.sent = {}
cmds.appAlerts(stranger, { key = 9001 })
check(last("appAlerts") == nil, "alerts: nothing for a player without the phone key")

-- ------------------------------------------------------------------ one phone key, several cars
H.section("phone app: one phone, several cars")
local v2 = tesla(9002)
v2.skinIndex = 1 -- PearlWhite
F.fire("OnSpawnVehicleEnd", v2)
local two = player("two", container(multiPhone({ 9001, 9002 })), v.x + 500, v.y)
F.sent = {}
cmds.appAction(two, { key = 9001, act = "flash" })
check(last("appDone") and last("appDone").why == nil, "two-car phone (item keyId 9002): flash the car paired first")
F.runTicks(50, 450)
F.sent = {}
cmds.appStatusAll(two, { keys = { 9001, 9002, 4242, 9001.5 } })
local all = last("appStates")
check(all and #all.list == 2 and all.list[1].key == 9001 and all.list[2].key == 9002 and all.list[2].skin == 1,
    "batch (the car list): one state per car the phone holds, the rest left out")
F.sent = {}
cmds.appStatusAll(owner, { keys = { 9001, 9002 } })
all = last("appStates")
check(#all.list == 1 and all.list[1].key == 9001, "batch from a phone for 9001 only: nothing about 9002")
F.sent = {}
cmds.appAction(owner, { key = 9002, act = "unlock" })
check(last("appDone").why == "NO_PHONE_KEY", "a phone for 9001 only: 9002's unlock -> NO_PHONE_KEY")
local big = {}
for i = 1, 100 do big[i] = 9001 end
F.sent = {}
local status0 = R.stats.status
cmds.appStatusAll(two, { keys = big })
check(#last("appStates").list == 1 and R.stats.status == status0 + 1, "batch: a repeated key answered once")
for i = 1, 100 do big[i] = i % 2 == 0 and 9001 or 9002 end
big[17] = 1 -- (past MAX_BATCH: never looked at)
F.sent = {}
cmds.appStatusAll(two, { keys = big })
check(#last("appStates").list == 2, "batch: at most MAX_BATCH keys read, each car once")
F.sent = {}
cmds.appStatusAll(two, { keys = "9001" })
check(#F.sent == 0, "batch: keys not a list -> ignored")

-- ------------------------------------------------------------------ summon (ACT.summon, a fake MinidoracatAutoDriveAPI)
H.section("phone app: summon (server)")
local AD = { summonApiVersion = 1, calls = {}, stops = {}, info = {}, answer = { true } }
function AD.startSummon(p, car, opts)
    AD.calls[#AD.calls + 1] = { p = p, car = car, opts = opts }
    if AD.answer[1] then AD.info[car] = { by = p:getUsername(), phase = "starting", mode = opts.mode, startedMs = 5000 + #AD.calls } end
    return AD.answer[1], AD.answer[2]
end
function AD.stopSummon(car, code) AD.stops[#AD.stops + 1] = { car = car, code = code }; AD.info[car] = nil; return true end
function AD.summonInfo(car) return AD.info[car] end
function v:getVehicleTowing() return self.towing end
function v:getVehicleTowedBy() return nil end
function v:isEngineWorking() return self.working ~= false end
local function summon(p, on, extra)
    F.sent = {}
    local args = { key = p.key, act = "summon", on = on }
    for k, val in pairs(extra or {}) do args[k] = val end
    cmds.appAction(p, args)
    return last("appDone")
end
v.running = false
d = summon(owner, true)
check(d.why == "NO_AUTODRIVE" and #AD.calls == 0 and not v.running, "no AutoDrive summon API: NO_AUTODRIVE, nothing started")
MinidoracatAutoDriveAPI = { summonApiVersion = 0, startSummon = AD.startSummon, stopSummon = AD.stopSummon, summonInfo = AD.summonInfo }
check(summon(owner, true).why == "NO_AUTODRIVE", "summonApiVersion 0: NO_AUTODRIVE")
MinidoracatAutoDriveAPI = AD
F.vehicles[v:getId()] = nil
check(summon(owner, true).why == "NOT_LOADED" and #AD.calls == 0, "car not loaded on the server: NOT_LOADED")
F.vehicles[v:getId()] = v
MinidoracatAutoDriveAPI = AD
check(summon(stranger, true).why == "NO_PHONE_KEY" and #AD.calls == 0, "no phone key: NO_PHONE_KEY")
grid = false
owner.x = v.x + 51
check(summon(owner, true).why == "NO_LINK" and #AD.calls == 0, "grid down, 51 tiles: NO_LINK")
SandboxVars.MinidoracatTesla.BluetoothRange = 10
owner.x = v.x + 20
check(summon(owner, true).why == "NO_LINK" and #AD.calls == 0, "grid down, Bluetooth range 10, 20 tiles: NO_LINK")
SandboxVars.MinidoracatTesla.BluetoothRange = nil
owner.x = v.x + 20
asked = {}
answer.ok, answer.why = false, "NOT_AUTHORIZED"
MinidoracatVehicleManagerAPI = { canUse = function(p, car, code, ctx)
    asked[#asked + 1] = { code = code, silent = ctx and ctx.silent }
    if code == "TRACK" then return true, "MEMBER" end
    return answer.ok, answer.why
end }
d = summon(owner, true)
check(d.why == "NOT_OWNER" and #asked == 2 and asked[1].code == "TRACK" and asked[1].silent and asked[2].code == "DRIVE"
    and not asked[2].silent and #AD.calls == 0,
    "VehicleManager asked TRACK (silent), then DRIVE (not silent); only TRACK shared -> NOT_OWNER, AutoDrive never called")
do -- both rights, as the app: its summon page needs the car's state (TRACK) before the press (DRIVE)
    local rights = { DRIVE = true }
    MinidoracatVehicleManagerAPI = { canUse = function(_, _, code) return rights[code] == true, rights[code] and "MEMBER" or "NOT_AUTHORIZED" end }
    d = summon(owner, true)
    check(d.why == "NOT_OWNER" and #AD.calls == 0 and d.pn == 0, "only DRIVE shared (no TRACK): NOT_OWNER, AutoDrive never called")
    F.sent = {}
    cmds.appStatus(owner, { key = 9001 })
    check(last("appState").deny == "NOT_OWNER" and last("appState").pn == 0, "...the same car the app shows nothing of")
    owner.num = 1
    check(summon(owner, true).pn == 1, "the answer names the split-screen player")
    F.sent = {}
    T.Remote.summonEnded(v, "ARRIVED", owner, 9001)
    cmds.appStatus(owner, { key = 9001 })
    check(last("appDone").act == "summonEnd" and last("appDone").pn == 1 and last("appState").pn == 1, "...so do the summon's end and the state")
    owner.num = 0
    rights.TRACK = true
    d = summon(owner, true)
    check(d.why == nil and #AD.calls == 1 and last("appState").pn == 0 and last("appState").summon.mine, "TRACK and DRIVE: on its way")
    d = summon(owner, true, { mode = "dumb", dir = -1 })
    check(d.why == "SUMMON_RUNNING" and #AD.calls == 1 and AD.info[v].mode == "come", "another kind while it runs: refused, not a yes for something else")
    rights.TRACK = nil
    d = summon(owner, false)
    check(d.why == nil and #AD.stops == 1, "TRACK taken back while it runs: the summoner's Stop still works")
    AD.calls, AD.stops = {}, {}
end
MinidoracatVehicleManagerAPI = nil
owner.vehicle = v
check(summon(owner, true).why == "NOT_OUTSIDE", "summoner in a car: NOT_OUTSIDE")
owner.vehicle = nil
v.passengers = 1
check(summon(owner, true).why == "OCCUPIED", "someone in the car: OCCUPIED")
v.passengers = 0
v.parts.GasTank:getModData().chg = { kw = 7 }
check(summon(owner, true).why == "CABLE_PLUGGED", "plugged in: CABLE_PLUGGED")
v.parts.GasTank:getModData().chg = nil
v.towing = {}
check(summon(owner, true).why == "TOWED", "towing: TOWED")
v.towing = nil
v.charge12 = 0
check(summon(owner, true).why == "NO_12V", "flat 12 V: NO_12V")
v.charge12 = 1
v.working = false
check(summon(owner, true).why == "CANT_START" and #AD.calls == 0, "motor can't run (empty pack): CANT_START")
v.working = nil
do -- the motor still on (it stops within the second) and the pack at 0%: PACK_DEAD before AutoDrive is asked
    local gp = v.parts.GasTank
    local c0, k0, run0 = gp:getCondition(), gp:getContainerContentAmount(), v.running
    gp:getModData().dur = 1
    gp:setCondition(0)
    v.running = true
    check(summon(owner, true).why == "PACK_DEAD" and #AD.calls == 0, "motor still on, pack at 0%: PACK_DEAD, AutoDrive not asked")
    gp:setCondition(c0)
    gp:setContainerContentAmount(k0)
    v.running = run0
end
check(summon(owner, true, { mode = "fly" }).why == "NO_TARGET", "unknown mode: NO_TARGET")
check(summon(owner, true, { mode = "target", x = 0 / 0, y = 5 }).why == "NO_TARGET", "target with NaN: NO_TARGET")
check(summon(owner, true, { mode = "dumb", dir = 2 }).why == "NO_TARGET" and #AD.calls == 0, "dumb with dir 2: NO_TARGET")
AD.answer = { false, "UI_MinidoracatAutoDrive_NeedModule" }
d = summon(owner, true)
check(d.why == "UI_MinidoracatAutoDrive_NeedModule" and #AD.calls == 1, "AutoDrive refuses: its translation key goes to the app")
check(T.denyText(d.why) == "UI_MinidoracatAutoDrive_NeedModule" and T.denyText("IGUI_MVM_Protected") == "IGUI_MVM_Protected"
    and T.denyText("TOWED") == "IGUI_MinidoracatTesla_Deny_TOWED", "denyText: whole keys as they are, Tesla codes as Deny_<code>")
AD.answer, AD.calls = { true }, {}
AD.oldInbox = db.md.inbox.owner
db.md.inbox.owner = "broken"
v.parts.GasTank:getModData().sentry = { by = "owner", at = F.hours, kwh = 50, since = F.hours }
d = summon(owner, true)
check(not T.account(owner) and last("appState").summon.mine, "a damaged Tesla inbox cannot hide the active summoner's Stop button")
local c1 = AD.calls[1]
check(d.why == nil and d.on == true and #AD.calls == 1 and c1.p == owner and c1.car == v and c1.opts.mode == "come"
    and c1.opts.startEngine == true and type(c1.opts.onEnd) == "function", "come: startSummon once (mode come, startEngine, onEnd)")
check(v.parts.GasTank:getModData().sentry == nil, "sentry switched off once the car is on its way")
F.runTicks(50, 450)
d = summon(owner, true)
check(d.why == nil and d.on == true and #AD.calls == 1, "start again while it runs: done, startSummon not called twice")
F.sent = {}
cmds.appStatus(owner, { key = 9001 })
st = last("appState")
check(st.vid == v:getId() and st.summon and st.summon.mine == true and st.summon.phase == "starting" and st.summon.mode == "come",
    "status over a live link: the vehicle id and the summon (mine, phase, mode)")
local two2 = player("other", container(phoneKey(9001)), v.x + 3, v.y)
two2.key = 9001
check(summon(two2, true).why == "UI_MinidoracatAutoDrive_SummonBusy", "another holder starts while it runs: SummonBusy")
F.sent = {}
cmds.appStatus(two2, { key = 9001 })
check(last("appState").summon.mine == false, "the other holder sees someone else's summon")
do
    local info, before = AD.info[v], F.online
    local duplicate = H.player({ name = "owner" })
    local split = H.player({ name = "owner", num = 1 })
    F.online = { owner, split }
    check(T.Remote.isSummoner(owner, info) and not T.Remote.isSummoner(split, info), "only the primary login is the summoner")
    F.online = { owner, duplicate }
    check(not T.Remote.isSummoner(owner, info) and not T.Remote.isSummoner(duplicate, info), "ambiguous name: neither gets the summoner-only shortcut")
    F.online = before
    check(not T.Remote.isSummoner(owner, nil) and not T.Remote.isSummoner(two2, info), "no summon, or another name: no")
end
grid = false
owner.x, two2.x = v.x + 55, v.x + 55
d = summon(two2, false)
check(d.why == "NO_LINK" and #AD.stops == 0, "grid down, 55 tiles: another holder's stop is refused (NO_LINK)")
asked = {}
answer.ok, answer.why = false, "NOT_AUTHORIZED"
MinidoracatVehicleManagerAPI = { canUse = function(p, car, code) asked[#asked + 1] = code; return false, "NOT_AUTHORIZED" end }
d = summon(owner, false)
local askedDrive = false
for _, c in ipairs(asked) do if c == "DRIVE" then askedDrive = true end end
check(d.why == nil and d.on == false and #AD.stops == 1 and AD.stops[1].code == "CANCELLED" and not askedDrive,
    "grid down, 55 tiles, share taken back, inbox damaged: the summoner's own stop still works (no reach, no DRIVE asked)")
db.md.inbox.owner = AD.oldInbox
MinidoracatVehicleManagerAPI = nil
grid = true
owner.x, two2.x = v.x + 500, v.x + 3
d = summon(owner, false)
check(d.why == nil and d.on == false and #AD.stops == 1, "stop when none runs: done, nothing called")
-- grid down: the picked spot within Bluetooth from the player too (the app's ring), checked again on the server
grid = false
owner.x = v.x + 20
AD.calls = {}
d = summon(owner, true, { mode = "target", x = owner.x + 51, y = owner.y })
check(d.why == "UI_MinidoracatAutoDrive_SummonTooFar" and #AD.calls == 0,
    "grid down: a spot 51 tiles from the player (past Bluetooth 50) -> too far, nothing started")
d = summon(owner, true, { mode = "target", x = owner.x + 50, y = owner.y })
check(d.why == nil and #AD.calls == 1, "grid down: a spot 50 tiles away -> AutoDrive asked")
AD.info[v] = nil
grid = true
owner.x = v.x + 500
AD.calls = {}
summon(owner, true, { mode = "target", x = 1012.5, y = 1990.5 })
c1 = AD.calls[1]
check(c1 and c1.opts.mode == "target" and c1.opts.x == 1012.5 and c1.opts.y == 1990.5, "target: x, y handed over as sent")
AD.info[v] = nil
local batt, realStart, realEnd = {}, T.Battery.summonStart, T.Battery.summonEnd -- the drain's start and last leg
T.Battery.summonStart = function(car, ms) batt.start, batt.ms = car, ms end
T.Battery.summonEnd = function(car) batt.ended = car end
summon(owner, true, { mode = "dumb", dir = -1 })
check(AD.calls[2].opts.mode == "dumb" and AD.calls[2].opts.dir == -1 and AD.calls[2].opts.x == nil, "dumb: dir handed over")
check(batt.start == v and batt.ms == AD.info[v].startedMs and batt.ended == nil,
    "started: the battery marks where this summon (AutoDrive's startedMs) starts")
F.sent = {}
local touched = 0
MinidoracatVehicleManager = { Parked = { touch = function(car) if car == v then touched = touched + 1 end end } }
AD.calls[2].opts.onEnd(v, "ARRIVED", owner) -- AutoDrive's call, through the closure ACT.summon gave it
MinidoracatVehicleManager = nil
d = last("appDone")
check(d and d.act == "summonEnd" and d.why == "ARRIVED" and d.key == 9001 and touched == 1 and batt.ended == v,
    "onEnd: the summoner hears the stop code; VehicleManager's parked guard touched; the battery charges the last leg")
F.sent = {}
T.Battery.summonEnd = function() error("a removed car") end
local okEnd = pcall(AD.calls[2].opts.onEnd, v, "GONE", owner) -- AutoDrive calls onEnd in a pcall
d = last("appDone")
check(not okEnd and d and d.why == "GONE", "an error after it (swallowed by AutoDrive): the summoner heard the end first")
T.Battery.summonStart, T.Battery.summonEnd = realStart, realEnd
F.sent = {}
R.summonEnded(v, "LEFT", nil)
check(#F.sent == 0, "onEnd with the summoner gone: nothing sent, no error")
F.sent = {}
AD.calls[2].opts.onEnd(nil, "GONE", owner) -- the car itself gone: AutoDrive has no vehicle to hand back
d = last("appDone")
check(d and d.act == "summonEnd" and d.why == "GONE" and d.key == 9001, "onEnd GONE (no vehicle): the summoner still hears it")
AD.info[v] = nil
owner.x = v.x + 500
grid = true
MinidoracatAutoDriveAPI = nil

-- ------------------------------------------------------------------ client bearing (pure math in PhoneApp.lua)
H.section("phone app: bearing")
local function bearing(...)
    local _, ci, ang = K.bearing(...)
    return ci, ang
end
local ci, ang = bearing(0, 0, 0, -100)
check(ci == 1 and ang > 0 and ang < 90, "car due north (-y): compass N, arrow up-right on the iso screen")
ci, ang = bearing(0, 0, 100, 100)
check(ci == 4 and math.abs(ang - 180) < 1e-6, "car south-east (+x+y): compass SE, arrow straight down")
ci, ang = bearing(0, 0, 0, 100)
check(ci == 5 and ang > 180 and ang < 270, "car due south: compass S, arrow down-left (no negative angle)")
ci, ang = bearing(0, 0, -100, 0)
check(ci == 7 and ang > 270 and ang < 360, "car due west: compass W (index from a negative atan2), arrow up-left")

-- ------------------------------------------------------------------ client: pages, joypad, paint, fit (PhoneApp.lua)
-- UI fakes of its own (only what PhoneApp / HUD.drawTip touch); DrawText calls are kept to check nothing is drawn
-- outside the phone. getText returns the key, so every string is long: the fitting is exercised everywhere.
H.section("phone app: client")
H.side(true, false)
local SW, SH = 1920, 1009
function getPlayerScreenLeft() return 0 end
function getPlayerScreenTop() return 0 end
function getPlayerScreenWidth() return SW end
function getPlayerScreenHeight() return SH end
UIFont = { Small = "Small", Medium = "Medium", Large = "Large" }
local FONT_H, CHAR_W = { Small = 19, Medium = 22, Large = 30 }, { Small = 8, Medium = 10, Large = 13 }
local tmFake = { getFontHeight = function(_, f) return FONT_H[f] end, MeasureStringX = function(_, f, s) return #s * CHAR_W[f] end }
function getTextManager() return tmFake end
function getTexture(path) return { path = path } end
local gtime = getGameTime()
gtime.getHour, gtime.getMinutes = function() return 14 end, function() return 32 end
local drawn, recording = {}, true
local UI = {}
UI.__index = UI
function UI:derive(name) local t = { Type = name }; setmetatable(t, { __index = self }); t.__index = t; return t end
function UI:new(x, y, w, h) local o = { x = x, y = y, width = w, height = h, visible = true, children = {} }; setmetatable(o, self); return o end
function UI:initialise() end
function UI:instantiate()
    local me = self
    self.javaObject = {
        DrawSubTextureRGBA = function() end, DrawTextureAngle = function() end, DrawTextureScaled = function() end,
        DrawLine = function() end,
        DrawText = function(_, font, s, x, y) if recording then drawn[#drawn + 1] = { font = font, s = s, x = x, y = y, el = me } end end,
    }
    if self.createChildren then self:createChildren() end
end
function UI:setX(x) self.x = x end
function UI:setY(y) self.y = y end
function UI:setWidth(w) self.width = w end
function UI:setHeight(h) self.height = h end
function UI:setVisible(v) self.visible = v end
function UI:isVisible() return self.visible end
function UI:getIsVisible() return self.visible end
function UI:addToUIManager() end
function UI:removeFromUIManager() end
function UI:bringToTop() end
function UI:addChild(c) self.children[#self.children + 1] = c end
function UI:removeChild(c)
    for i = #self.children, 1, -1 do
        if self.children[i] == c then table.remove(self.children, i); return end
    end
end
function UI:update() end
function UI:getAbsoluteX() return self.x end
function UI:getAbsoluteY() return self.y end
function UI:setStencilRect() end
function UI:clearStencilRect() end
function UI:drawTextureScaled() end
function UI:drawTextRight(s, x, y, r, g, b, a, font) self.javaObject:DrawText(font, s, x - #s * CHAR_W[font], y) end
function UI:drawTextCentre(s, x, y, r, g, b, a, font) self.javaObject:DrawText(font, s, x - #s * CHAR_W[font] / 2, y) end
function UI:onGainJoypadFocus(jd) self.joyfocus = jd end
function UI:onLoseJoypadFocus() self.joyfocus = nil end
ISPanelJoypad = UI:derive("ISPanelJoypad")
ISUIElement = UI:derive("ISUIElement")
-- the pick page's UIWorldMap (PickMap): the real projection (WorldMapRenderer.getWorldScale: 2^zoom * height / EARTH
-- pixels a square; setZoom clamped to 12..max zoom), 2 px a square before any zoom
local mapCalls = { data = 0, style = 0, zoom = nil, lines = 0 }
UIWorldMap = { new = function(el)
    local api = { el = el, cx = 0, cy = 0, maxZ = 18 }
    function api:k() return self.z and 2 ^ self.z * self.el.height / 40075016.68557849 or 2 end
    function api:setMapItem() end
    function api:setMaxZoom(z) self.maxZ = z end
    function api:addData() mapCalls.data = mapCalls.data + 1 end
    function api:endDirectoryData() end
    function api:addImages() end
    function api:setBoundsFromWorld() end
    function api:setBoolean(n, b) mapCalls[n] = b end
    function api:centerOn(x, y) self.cx, self.cy = x, y end
    function api:setZoom(z) self.z = math.max(12, math.min(self.maxZ, z)); mapCalls.zoom = self.z end
    function api:worldToUIX(x) return (x - self.cx) * self:k() + self.el.width / 2 end
    function api:worldToUIY(_, y) return (y - self.cy) * self:k() + self.el.height / 2 end
    function api:uiToWorldX(x) return self.cx + (x - self.el.width / 2) / self:k() end
    function api:uiToWorldY(_, y) return self.cy + (y - self.el.height / 2) / self:k() end
    local jo = {
        DrawSubTextureRGBA = function() end,
        DrawLine = function() mapCalls.lines = mapCalls.lines + 1 end,
        DrawText = function(_, font, s, x, y) if recording then drawn[#drawn + 1] = { font = font, s = s, x = x, y = y, el = el } end end,
    }
    function jo:getAPIv3() return api end
    for _, m in ipairs({ "setX", "setY", "setWidth", "setHeight", "setAnchorLeft", "setAnchorTop" }) do jo[m] = function() end end
    return jo
end }
MapItem = { getSingleton = function() return {} end }
function getLotDirectories() return { size = function() return 1 end, get = function() return "Muldraugh, KY" end } end
function fileExists() return true end
MapUtils = { initDefaultStyleV1 = function() mapCalls.style = mapCalls.style + 1 end }
ISButton = UI:derive("ISButton")
function ISButton:new(x, y, w, h, title, target, onclick)
    local o = UI.new(self, x, y, w, h)
    o.title, o.target, o.onclick, o.enable, o.borderColor = title, target, onclick, true, { a = 1 }
    return o
end
function ISButton:setEnable(e) self.enable = e; self.borderColor = { a = 1 } end
function ISButton:isMouseOver() return self.mouseOver == true end
function ISButton:forceClick() if self.visible and self.enable then self.onclick(self.target, self) end end -- ISButton.lua
Joypad = { AButton = 0, BButton = 1, LBumper = 4, RBumper = 5 }
JoypadState = { players = {} }
function setJoypadFocus() end
ISWorldMap = { IsAllowed = function() return true end, ShowWorldMap = function() end, render = function() end, close = function() end }
-- the phone's dropped spot (PhoneApp posFile): a file store; vanilla ISPanelJoypad's drag (moveWithMouse) sets moving
local files = { legacy = {}, fault = {}, readers = 0 }
do
    local legacy, fault = files.legacy, files.fault
    local function reader(s)
        if not s or fault.open then return nil end
        s = s:gsub("\r\n", "\n"):gsub("\r", "\n")
        if s ~= "" and s:sub(-1) ~= "\n" then s = s .. "\n" end
        local nextLine = s:gmatch("([^\n]*)\n")
        files.readers = files.readers + 1
        -- Kahlua turns a Java exception in readLine into no return values (MethodCaller.java:34-43), never a Lua error
        return { readLine = function()
            local line = nextLine()
            if fault.first or (fault.interrupted and not line) then return end
            return line
        end, close = function() files.readers = files.readers - 1 end }
    end
    local function writer(name)
        if fault.write then return nil end
        local buf = {}
        return { write = function(_, s) buf[#buf + 1] = s end, close = function() files[name] = table.concat(buf) end }
    end
    H.modStorage = {
        reader = function(_, name) return not fault.exists and reader(files[name] or legacy[name]) or nil end,
        -- a Java exception in exists() returns nothing: unknown, not "missing"
        exists = function(_, name)
            if fault.exists then return end
            return files[name] ~= nil or legacy[name] ~= nil
        end,
        writer = function(_, name) return writer(name) end,
    }
end
function ISPanelJoypad:onMouseDown() self.moving = true end
function ISPanelJoypad:onMouseUp() self.moving = false end
function ISPanelJoypad:onMouseUpOutside() self.moving = false end
H.stub("ISUI/ISPanelJoypad")
H.stub("ISUI/ISButton")
H.stub("ISUI/Maps/ISWorldMap")
H.stub("ISUI/Maps/ISMapDefinitions")
H.stub("ISUI/ISUIElement")
require "MinidoracatTesla/PhoneApp"
local App = T.PhoneApp
local myInv = container(multiPhone({ 9001, 9002 }))
local me = { getX = function() return 1000 end, getY = function() return 1990 end, isDead = function() return false end,
    getInventory = function() return myInv end }
local realSpecific = getSpecificPlayer
getSpecificPlayer = function() return me end
local function sentLast() local m = H.clientSent[#H.clientSent]; return m and m.command, m and m.args end
;(function()
    local screen, handler, players = MainScreen, ISUIHandler, getNumActivePlayers
    local menu, dead, inv, oldDead = false, false, myInv, me.isDead
    local bind = 0
    MainScreen = { instance = { getIsVisible = function() return menu end } }
    ISUIHandler = { allUIVisible = true }
    getNumActivePlayers = function() return 2 end
    T.Units.appKey = { getValue = function() return bind end }
    me.isDead = function() return dead end
    local sent = #H.clientSent
    H.fire("OnKeyPressed", 0)
    H.fire("OnKeyPressed", 46)
    bind = 46
    menu = true
    H.fire("OnKeyPressed", 46)
    menu, ISUIHandler.allUIVisible = false, false
    H.fire("OnKeyPressed", 46)
    ISUIHandler.allUIVisible, dead = true, true
    H.fire("OnKeyPressed", 46)
    dead, myInv = false, container()
    H.fire("OnKeyPressed", 46)
    myInv, bind = inv, 47
    H.fire("OnKeyPressed", 46)
    check(not App.get(0) and not App.get(1) and #H.clientSent == sent,
        "no app or request for unbound, old key, Esc, hidden UI, dead or missing phone key")
    JoypadState.players[1] = {}
    files["MinidoracatTesla_phone1.txt"] = "120 80"
    H.fire("OnKeyPressed", 47)
    local phone = App.get(1)
    check(phone and phone.pos and phone.x == 120 and phone.y == 80,
        "another split-screen player: their own file, read when their app is made")
    check(not App.get(0) and phone and phone.active and phone.key == 9001 and phone.page == "home",
        "new binding opens the keyboard player's first paired car, not the controller player's")
    App.open(1, { keyId = 9002, page = "location" })
    sent = #H.clientSent
    H.fire("OnKeyPressed", 47)
    check(phone.active and phone.page == "location" and phone.key == 9002 and #H.clientSent == sent,
        "a second press keeps the selected car and page without another request")
    phone:close()
    JoypadState.players[1], me.isDead, T.Units.appKey = nil, oldDead, nil
    MainScreen, ISUIHandler, getNumActivePlayers = screen, handler, players
end)()
local a = App.open(0, { keyId = 9001 })
local function state(t)
    local s = { key = 9001, link = "net", grid = true, car = "MinidoracatTesla_ModelY", x = 1000, y = 2000, pct = 80, km = 600,
        locked = true, skin = 4, h = H.hours() }
    for k, val in pairs(t or {}) do s[k] = val end
    for k, val in pairs(t or {}) do if val == false and k ~= "locked" and k ~= "chirp" then s[k] = nil end end -- false = not sent (except locked, chirp)
    H.advanceMs(1) -- a new state time: the app's change signature
    T.ClientCommands.appState(s)
    if a:read() then a:layout() end
end
-- every string drawn by a full redraw of the current page sits inside the phone
local function textInside()
    drawn = {}
    a:prerender()
    a:render()
    for _, d in ipairs(drawn) do
        local wid = #d.s * CHAR_W[d.font]
        if d.x < 0 or d.x + wid > a.width + 0.5 then return false, d.s .. " at " .. d.x .. "+" .. wid .. " > " .. a.width end
    end
    return #drawn > 0, #drawn .. " strings"
end
check(a and a.inUI and a.page == "home" and sentLast() == "appAlerts", "open: home page, asks for the alerts once (the list's count)")
state()
local colors = T.Specs["Base.MinidoracatTesla_ModelY"].colors
check(a.carTex.path == "media/textures/MinidoracatTesla/HUD/app_car_UltraRed.png", "skin 4 -> the UltraRed picture")
local missing = {}
for _, c in ipairs(colors) do
    local f = io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/textures/MinidoracatTesla/HUD/app_car_" .. c.name .. ".png", "rb")
    if f then f:close() else missing[#missing + 1] = c.name end
end
check(#missing == 0, "a car picture for each of the 8 paints (" .. table.concat(missing, ",") .. ")")
state({ link = false, skin = false })
check(a.paintName == colors[1].name and a.sSub2 ~= nil and not a.b.lock.enable,
    "a record from before the paint field: first paint; offline: 'can't reach' line, lock greyed")
state({ skin = 99 })
check(a.paintName == colors[1].name, "unknown skin index -> first paint")
local realGTkm = getText
getText = function(k, a) return a and (k .. "|" .. a) or k end
state({ km = false }) -- vanilla Gas Consumption 0: the record has no km (Remote.lua)
check(a.sBat:find("_App_Km|--", 1, true) ~= nil, "no km in the record (Gas Consumption 0): the battery line says -- (" .. a.sBat .. ")")
getText = realGTkm
-- why the controls are grey with the grid down (Workshop guide comment 2026-11-07: a generator did not bring the
-- phone back): the power-cut reason with the Bluetooth range, record or not; the grid up and no link: the last record
getText = function(k, n) return n and (k .. "|" .. n) or k end
state({ link = false, grid = false })
check(a.sSub2 == "IGUI_MinidoracatTesla_Deny_NO_LINK|50",
    "grid down, past Bluetooth: the power-cut reason with the range (" .. tostring(a.sSub2) .. ")")
state({ link = false, grid = false, pct = false })
check(a.sSub2 == "IGUI_MinidoracatTesla_Deny_NO_LINK|50", "grid down, no record yet: the same reason (" .. tostring(a.sSub2) .. ")")
state({ link = "bt", grid = false })
check(a.sSub2 == nil, "grid down, within Bluetooth: no why line")
state({ link = false, grid = false, deny = "NOT_OWNER" })
check(a.sSub2 == nil, "grid down but refused: the refusal is the status line, no power-cut reason")
state({ link = false })
check(a.sSub2 == "IGUI_MinidoracatTesla_App_FootOff", "grid up, no link (car not loaded): the last-record line")
getText = realGTkm
-- units (Units.lua): imperial is display only; the app's next read picks the option up with no new state
H.section("phone app: units")
getText = function(k, n) return n and (k .. "|" .. n) or k end
state()
local metricBat = a.sBat
T.Units.opt = { getValue = function() return 2 end }
local rereadU = a:read()
check(rereadU == true and a.sBat:find("_App_Miles|373", 1, true) ~= nil and a.sDist == "IGUI_MinidoracatTesla_App_Feet|30",
    "Imperial, the next read: 600 km is 373 mi, the car 10.5 tiles away is 30 ft (" .. a.sBat .. ", " .. tostring(a.sDist) .. ")")
state({ km = false })
check(a.sBat:find("_App_Miles|--", 1, true) ~= nil, "... no km in the record: -- with the miles key (" .. a.sBat .. ")")
state({ y = 2000 + 1609 })
check(a.sDist == "IGUI_MinidoracatTesla_App_Miles|1.0", "... a mile away: 1.0 mi (" .. tostring(a.sDist) .. ")")
state({ link = false, grid = false })
check(a.sSub2 == "IGUI_MinidoracatTesla_Deny_NO_LINK_Ft|160",
    "... grid down, past Bluetooth: the reason's own key with the 50 tiles in feet (" .. tostring(a.sSub2) .. ")")
T.Units.opt = nil
rereadU = a:read()
check(rereadU == true and a.sSub2 == "IGUI_MinidoracatTesla_Deny_NO_LINK|50", "back on Metric, the next read: metres again")
state()
check(a.sBat == metricBat and a.sDist == "IGUI_MinidoracatTesla_App_Meters|11",
    "... the home page as before (" .. a.sBat .. ", " .. tostring(a.sDist) .. ")")
-- pack health (soh): home page swaps the battery line to HUD_PackDead at 0% only
state({ soh = 0 })
check(a.packDead == true and a.sBat == "IGUI_MinidoracatTesla_HUD_PackDead",
    "app home: soh 0 shows HUD_PackDead in place of battery line")
state({ soh = 1 })
check(a.packDead == false and a.sBat == metricBat,
    "app home: soh 1 keeps the normal battery line")
getText = realGTkm
a.distKey = nil -- the distance line again in the harness's plain getText
state()
-- each car its own picture files, paints, wordmark, map glyph and lid words (Specs appCar / colors / model,
-- T.CarPartNames): the Model 3 shares six paint names with the Model Y, so a shared file name would show the other car
check(a.model == "ModelY" and a.b.trunk.tipKey == "IGUI_MinidoracatTesla_Tip_AppTrunk"
    and a.rowSub.controls == "IGUI_MinidoracatTesla_App_ControlsSub", "Model Y: wordmark ModelY, the liftgate's tip and words")
T.ClientCommands.appDone({ key = 9001, act = "trunk", on = true })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_trunk_on", "Model Y: 'liftgate opened'")
state({ car = "MinidoracatTesla_Model3", skin = 5 })
local c3 = T.Specs["Base.MinidoracatTesla_Model3"].colors
check(a.carTex.path == "media/textures/MinidoracatTesla/HUD/app_car_model3_DeepBlue.png" and a.paintName == c3[6].name
    and a.model == "Model3" and T.HUDAtlas[2].wm_Model3 ~= nil and T.HUDAtlas[2].car_Model3 ~= nil,
    "Model 3 skin 5 -> app_car_model3_DeepBlue (its own paint table), MODEL 3 wordmark, its own top view")
missing = {}
for _, c in ipairs(c3) do
    local f = io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/textures/MinidoracatTesla/HUD/app_car_model3_" .. c.name .. ".png", "rb")
    if f then f:close() else missing[#missing + 1] = c.name end
end
check(#missing == 0, "Model 3: a car picture for each of its 8 paints (" .. table.concat(missing, ",") .. ")")
check(a.b.trunk.tipKey == "IGUI_MinidoracatTesla_Tip_AppTrunkLid" and a.b.qtrunk.tipKey == "IGUI_MinidoracatTesla_Tip_AppTrunkLid"
    and a.b.lock.tipKey == "IGUI_MinidoracatTesla_Tip_AppUnlockLid"
    and a.rowSub.controls == "IGUI_MinidoracatTesla_App_ControlsSubLid", "Model 3: tips and the controls line say trunk (lid)")
local realGT = getText -- the cell is narrow: short words so fitText keeps them whole
getText = function(k, ...)
    if k == "IGUI_MinidoracatTesla_App_TrunkLid" then return "LID" elseif k == "IGUI_MinidoracatTesla_App_Trunk" then return "GATE" end
    return realGT(k, ...)
end
a.b.controls:forceClick()
local lidTitle = a.b.trunk.sTitle
a.b.back:forceClick()
getText = realGT
check(lidTitle == "LID", "Model 3: the controls page's lid button is titled with the trunk lid key (" .. tostring(lidTitle) .. ")")
T.ClientCommands.appDone({ key = 9001, act = "trunk", on = false })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_trunkLid_off", "Model 3: 'trunk closed', not 'liftgate closed'")
-- Cybertruck: a tonneau cell after the tailgate (Specs tonneau) and the Powershare cell (Specs powershare), the
-- tailgate's words, the lock tips naming the tonneau; the other cars have neither cell
state({ car = "MinidoracatTesla_Cybertruck", skin = 0, tonneau = true })
a.b.controls:forceClick()
-- the controls page's cells as placed on it (shown), in the page's order
local function shownCells()
    local out = {}
    for _, id in ipairs({ "flash", "horn", "chirp", "frunk", "trunk", "tonneau", "falcon", "butterfly", "softtop", "wing",
        "powershare", "kickflip", "backflip" }) do
        if a.b[id].shown then out[#out + 1] = id end
    end
    return table.concat(out, ",")
end
local cells = shownCells()
check(cells == "flash,horn,chirp,frunk,trunk,tonneau,powershare" and a.b.tonneau.shown and a.b.tonneau.on
    and a.b.tonneau.icon == "i_tonneau" and a.b.tonneau.tipKey == "IGUI_MinidoracatTesla_Tip_AppTonneau"
    and a.b.trunk.tipKey == "IGUI_MinidoracatTesla_Tip_AppTailgate", "Cybertruck: cells " .. cells .. ", tonneau open and lit")
check(a.b.lock.tipKey == "IGUI_MinidoracatTesla_Tip_AppUnlockCybertruck"
    and a.rowSub.controls == "IGUI_MinidoracatTesla_App_ControlsSubCybertruck", "Cybertruck: lock tip and controls line name the tonneau")
a.b.tonneau:forceClick()
local tcmd, targs = sentLast()
check(tcmd == "appAction" and targs.act == "tonneau" and targs.on == false, "tonneau cell on an open cover -> appAction tonneau, on = false")
a:focusFirst("powershare")
check(a.b.powershare.joypadFocused and a.b.powershare:isVisible(), "Cybertruck: the joypad reaches the Powershare cell, on screen")
a:setFocus(nil)
-- the bed outlet's how-to sentence runs long (EN 79 characters, DE 99, JP 44; a multiplayer font like CatLang draws
-- German about 1.5 times as wide): up to four lines, nothing cut. The fake font is 8 px a character
local longWhy = string.rep("Wort ", 21) .. "Wort" -- 109 characters, 22 words: four lines of the 31-character row
getText = function(k, ...)
    if k == "IGUI_MinidoracatTesla_App_OutletWhy_Gate" then return longWhy end
    return realGT(k, ...)
end
state({ car = "MinidoracatTesla_Cybertruck", skin = 0, tonneau = true, ps = "armed", outlet = true, outletWhy = "Gate" })
a:setPage("powershare")
local subs, words = a.b.outlet.sSubs, 0
for _, l in ipairs(subs) do for _ in l:gmatch("Wort") do words = words + 1 end end
check(#subs == 4 and subs[4]:find("Wort", 1, true) and words == 22 and not table.concat(subs):find("...", 1, true)
    and a.b.outlet.ch >= 4 * 19, "a 109-character outlet sentence on a 31-character row: four lines, all of it, the row tall enough ("
    .. table.concat(subs, "|") .. ")")
ok, why = textInside()
check(ok, "Powershare page with the four-line sentence: text inside (" .. why .. ")")
-- line breaks follow the family rules (Core.lua T.cutLine): Japanese breaks beside any character, the space between a
-- number and its CJK unit holds ("2 マス"; the old wrap broke at the last space: "...から 2 / マス...", E2E
-- tesla-ctlang-1031m-jp), French ":" never starts a line (the outlet row is 31 characters of the 8 px fake font)
do -- (a block: the main chunk is near Lua's 200 locals)
local function outletLines(sentence)
    getText = function(k, ...)
        if k == "IGUI_MinidoracatTesla_App_OutletWhy_Gate" then return sentence end
        return realGT(k, ...)
    end
    state({ car = "MinidoracatTesla_Cybertruck", skin = 0, tonneau = true, ps = "armed", outlet = true, outletWhy = "Gate" })
    a:setPage("powershare")
    return a.b.outlet.sSubs
end
local jp = outletLines("給電中：荷台から 2 マス以内のモバイルコネクターに給電")
check(#jp >= 2 and not jp[1]:find("2$") and not jp[2]:find("^マ") and #jp[1] >= 3 * 9,
    "Japanese outlet sentence: a full first line, the number kept with its unit (" .. table.concat(jp, "|") .. ")")
local fr = outletLines("aaaa " .. string.rep("a", 25) .. " : bbb")
local colonStart = false
for _, l in ipairs(fr) do if l:sub(1, 1) == ":" then colonStart = true end end
check(#fr == 2 and not colonStart and fr[1] == "aaaa", "French ' :' holds: no line starts with ':' (" .. table.concat(fr, "|") .. ")")
-- Korean breaks at spaces only (Core.lua ideographic: no Hangul; tesla-ctlang-1031n-ko cut "공급하 / 지")
local ko = outletLines("충전 케이블이 꽂혀 있으면 공급하지 않습니다")
check(ko[1] == "충전 케이블이 꽂혀" and ko[2] == "있으면 공급하지" and ko[3] == "않습니다",
    "Korean outlet sentence: broken at spaces (" .. table.concat(ko, "|") .. ")")
getText = realGT
end
-- the state line keeps its kW (CatLang's German "Versorgt das Haus · 0.24 kW" ran past the Large font and lost the
-- kW, E2E tesla-ctlayout-1031f-de): Large while it fits, else Medium; laid out and drawn in the same font, never cut
local psTw = a.width - 2 * a.pad
for _, c in ipairs({ { n = math.floor(psTw / CHAR_W.Large), font = UIFont.Large },
    { n = math.floor(psTw / CHAR_W.Medium), font = UIFont.Medium } }) do
    local line = string.rep("k", c.n)
    getText = function(k, ...)
        if k == "IGUI_MinidoracatTesla_App_PsBackup" then return line end
        return realGT(k, ...)
    end
    state({ car = "MinidoracatTesla_Cybertruck", skin = 0, ps = "backup", psKw = 0.24 })
    a:setPage("powershare")
    drawn = {}
    a:prerender()
    a:render()
    local drawnIn
    for _, d in ipairs(drawn) do if d.s == line then drawnIn = d.font end end
    check(a.psFont == c.font and a.sPsStateFit == line and drawnIn == c.font, "Powershare state of " .. c.n
        .. " characters on a " .. psTw .. " px line: " .. tostring(c.font) .. ", whole (laid out " .. tostring(a.psFont)
        .. ", drawn " .. tostring(drawnIn) .. ", " .. tostring(a.sPsStateFit) .. ")")
end
getText = realGT
a:setPage("controls")
a.b.back:forceClick()
T.ClientCommands.appDone({ key = 9001, act = "trunk", on = true })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_tailgate_on", "Cybertruck: 'tailgate opened'")
T.ClientCommands.appDone({ key = 9001, act = "tonneau", on = false })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_tonneau_off", "Cybertruck: 'tonneau cover closed'")
-- Model S: its own pictures (app_car_models_*; six paint names shared with the Model Y), MODEL S wordmark, the
-- liftgate's words (Model Y's), no tonneau or Powershare cell
state({ car = "MinidoracatTesla_ModelS", skin = 6 })
local cs = T.Specs["Base.MinidoracatTesla_ModelS"].colors
check(a.carTex.path == "media/textures/MinidoracatTesla/HUD/app_car_models_SolidBlack.png" and a.paintName == cs[7].name
    and a.model == "ModelS" and T.HUDAtlas[2].wm_ModelS ~= nil and T.HUDAtlas[2].trim_ModelS ~= nil
    and a.b.trunk.tipKey == "IGUI_MinidoracatTesla_Tip_AppTrunk",
    "Model S skin 6 -> app_car_models_SolidBlack, MODEL S wordmark and Plaid trim, the liftgate's tip")
missing = {}
for _, c in ipairs(cs) do
    local f = io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/textures/MinidoracatTesla/HUD/app_car_models_" .. c.name .. ".png", "rb")
    if f then f:close() else missing[#missing + 1] = c.name end
end
check(#cs == 8 and #missing == 0, "Model S: a car picture for each of its 8 paints (" .. table.concat(missing, ",") .. ")")
a.b.controls:forceClick()
check(shownCells() == "flash,horn,chirp,frunk,trunk" and not a.b.tonneau.shown, "Model S: no tonneau or Powershare cell")
a.b.back:forceClick()
-- Model X: a falcon wing cell after the liftgate (Specs falcon), its title and tip through carKey, the controls line
-- naming the falcon wings (T.CarPartNames); one press asks for both wings (Remote.lua ACT.falcon)
do
getText = function(k, ...) if k == "IGUI_MinidoracatTesla_App_Falcon" then return "WINGS" end return realGT(k, ...) end
state({ car = "MinidoracatTesla_ModelX", skin = 0, falcon = false })
a.b.controls:forceClick()
local xc = shownCells()
check(xc == "flash,horn,chirp,frunk,trunk,falcon" and a.b.falcon.shown and not a.b.falcon.on and not a.b.tonneau.shown
    and a.b.falcon.icon == "i_falcon" and a.b.falcon.tipKey == "IGUI_MinidoracatTesla_Tip_AppFalcon"
    and a.b.falcon.sTitle == "WINGS" and T.HUDAtlas[2].i_falcon ~= nil, "Model X: cells " .. xc .. ", the falcon wing cell, shut")
getText = realGT
check(a.rowSub.controls == "IGUI_MinidoracatTesla_App_ControlsSubModelX", "Model X: the controls line names the falcon wings")
a.b.falcon:forceClick()
local fcmd, fargs = sentLast()
check(fcmd == "appAction" and fargs.act == "falcon" and fargs.on == true, "falcon cell, wings shut -> appAction falcon, on = true")
state({ car = "MinidoracatTesla_ModelX", skin = 0, falcon = true })
check(a.b.falcon.on, "Model X: a wing open -> the falcon cell lit")
a.b.falcon:forceClick()
fcmd, fargs = sentLast()
check(fcmd == "appAction" and fargs.act == "falcon" and fargs.on == false, "falcon cell, a wing open -> appAction falcon, on = false")
a.b.back:forceClick()
T.ClientCommands.appDone({ key = 9001, act = "falcon", on = true })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_falcon_on", "Model X: 'falcon wing doors opened'")
check(a.model == "ModelX" and T.HUDAtlas[2].wm_ModelX ~= nil and T.HUDAtlas[2].trim_ModelX ~= nil,
    "Model X: its wordmark and trim (Plaid) are in the atlas")
end
do -- Roadster (Specs softTop): a soft top cell after the trunk; the trunk's and lock tip's words name the trunk lid and soft top
state({ car = "MinidoracatTesla_Roadster", skin = 0, softtop = false })
a.b.controls:forceClick()
local rc = shownCells()
check(rc == "flash,horn,chirp,frunk,trunk,softtop" and a.b.softtop.shown and not a.b.softtop.on and not a.b.tonneau.shown
    and not a.b.falcon.shown and a.b.softtop.icon == "i_softtop" and T.HUDAtlas[1].i_softtop ~= nil and T.HUDAtlas[2].i_softtop ~= nil
    and a.b.softtop.tipKey == "IGUI_MinidoracatTesla_Tip_AppSofttop" and a.b.trunk.tipKey == "IGUI_MinidoracatTesla_Tip_AppTrunkLid",
    "Roadster: cells " .. rc .. ", the soft top cell (shut), the trunk lid's words")
check(a.rowSub.controls == "IGUI_MinidoracatTesla_App_ControlsSubRoadster"
    and a.b.lock.tipKey:find("Roadster", 1, true) ~= nil, "Roadster: the controls line and the lock tip name the soft top")
a.b.softtop:forceClick()
local rcmd, rargs = sentLast()
check(rcmd == "appAction" and rargs.act == "softtop" and rargs.on == true, "soft top cell, top up -> appAction softtop, on = true")
state({ car = "MinidoracatTesla_Roadster", skin = 0, softtop = true })
check(a.b.softtop.on, "Roadster: top down -> the soft top cell lit")
a.b.softtop:forceClick()
rcmd, rargs = sentLast()
check(rcmd == "appAction" and rargs.act == "softtop" and rargs.on == false, "soft top cell, top down -> appAction softtop, on = false")
a.b.back:forceClick()
T.ClientCommands.appDone({ key = 9001, act = "softtop", on = true })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_softtop_on", "Roadster: 'soft top opened'")
T.ClientCommands.appDone({ key = 9001, act = "trunk", on = false })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_trunkLid_off", "Roadster: 'trunk closed', not 'liftgate closed'")
check(App.carLabel(nil, "MinidoracatTesla_Roadster") == "Roadster" and a.model == "Roadster" and a.carSpr == "car_Roadster",
    "Roadster: named 'Roadster', its own top view")
state({ car = "MinidoracatTesla_ModelY", skin = 0, softtop = true })
a.b.controls:forceClick()
check(not shownCells():find("softtop", 1, true), "Model Y: no soft top cell (a stray softtop field in its record too)")
a.b.back:forceClick()
end
do -- Cybercab (Specs butterfly, frunk = false): a doors cell, no frunk cell, no frunk quick button; trunk lid words
state({ car = "MinidoracatTesla_Cybercab", skin = 0, butterfly = false })
a.b.controls:forceClick()
local cc = shownCells()
check(cc == "flash,horn,chirp,trunk,butterfly" and a.b.butterfly.shown and not a.b.frunk.shown and not a.b.butterfly.on
    and not a.b.falcon.shown and a.b.butterfly.icon == "i_butterfly" and T.HUDAtlas[1].i_butterfly ~= nil
    and T.HUDAtlas[2].i_butterfly ~= nil and a.b.butterfly.tipKey == "IGUI_MinidoracatTesla_Tip_AppButterfly"
    and a.b.trunk.tipKey == "IGUI_MinidoracatTesla_Tip_AppTrunkLid", "Cybercab: cells " .. cc .. ", the doors cell (shut), no frunk")
check(a.rowSub.controls == "IGUI_MinidoracatTesla_App_ControlsSubCybercab"
    and a.b.lock.tipKey == "IGUI_MinidoracatTesla_Tip_AppUnlockLid", "Cybercab: its controls line, the (locked) lock tip names doors and trunk")
a.b.butterfly:forceClick()
local ccmd, cargs = sentLast()
check(ccmd == "appAction" and cargs.act == "butterfly" and cargs.on == true, "doors cell, doors shut -> appAction butterfly, on = true")
state({ car = "MinidoracatTesla_Cybercab", skin = 0, butterfly = true })
check(a.b.butterfly.on, "Cybercab: a door open -> the doors cell lit")
-- joypad rows match the app-controls/b layout: callouts, flash/horn, car extras, chirp toggle
local function navShown()
    local out = {}
    for _, row in ipairs(a:navRows()) do
        local ids = {}
        for _, id in ipairs(row) do if a.b[id] and a.b[id].shown then ids[#ids + 1] = id end end
        if #ids > 0 then out[#out + 1] = table.concat(ids, ",") end
    end
    return table.concat(out, "|")
end
a:focusFirst("lock")
a:onJoypadDirRight()
check(a.b.trunk.joypadFocused, "Cybercab joypad: right from Lock -> Trunk callout")
a:onJoypadDirDown()
check(a.b.horn.joypadFocused, "Cybercab joypad: down from Trunk -> Horn")
a:onJoypadDirLeft()
check(a.b.flash.joypadFocused, "Cybercab joypad: left from Horn -> Flash")
a:onJoypadDirDown()
check(a.b.butterfly.joypadFocused, "Cybercab joypad: down from Flash -> the doors card")
a:onJoypadDirDown()
check(a.b.chirp.joypadFocused, "Cybercab joypad: down from doors -> dedicated Chirp toggle")
a:setFocus(nil)
a.b.back:forceClick()
check(table.concat(a.quick, ",") == "lock,qcharge,qtrunk" and not a.b.qfrunk.shown and a.b.qtrunk.shown,
    "Cybercab home: no frunk quick button (lock, charge, trunk)")
T.ClientCommands.appDone({ key = 9001, act = "butterfly", on = true })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_butterfly_on", "Cybercab: 'doors opened'")
check(App.carLabel(nil, "MinidoracatTesla_Cybercab") == "Cybercab" and a.model == "Cybercab" and a.carSpr == "car_Cybercab"
    and T.HUDAtlas[2].wm_Cybercab ~= nil and T.HUDAtlas[2].trim_Cybercab ~= nil, "Cybercab: named 'Cybercab', its own top view and wordmark")
state({ car = "MinidoracatTesla_ModelY", skin = 0, butterfly = true })
a.b.controls:forceClick()
check(shownCells() == "flash,horn,chirp,frunk,trunk", "Model Y: frunk cell, no doors cell (a stray butterfly field in its record too)")
a.b.back:forceClick()
check(table.concat(a.quick, ",") == "lock,qcharge,qfrunk,qtrunk" and a.b.qfrunk.shown, "Model Y home: its frunk quick button")
-- every car's controls joypad rows match its app-controls/b layout as drawn (all 10 cars)
for car, want in pairs({
    ModelY = "back,close|frunk,lock,trunk|flash,horn|chirp",
    ModelYL = "back,close|frunk,lock,trunk|flash,horn|chirp",
    Model3 = "back,close|frunk,lock,trunk|flash,horn|chirp",
    ModelS = "back,close|frunk,lock,trunk|flash,horn|chirp",
    ModelX = "back,close|frunk,lock,trunk|flash,horn|falcon|chirp",
    Cybertruck = "back,close|frunk,lock,trunk|flash,horn|tonneau,powershare|chirp",
    Roadster = "back,close|frunk,lock,trunk|flash,horn|softtop|chirp",
    Cybercab = "back,close|lock,trunk|flash,horn|butterfly|chirp",
    Semi = "back,close|lock|flash,horn|chirp",
    Roadster2 = "back,close|lock,trunk|flash,horn|butterfly,wing|kickflip,backflip|chirp",
}) do
    state({ car = "MinidoracatTesla_" .. car, skin = 0 })
    a.b.controls:forceClick()
    local got = navShown()
    local okC, whyC = textInside()
    check(got == want and okC, car .. ": controls joypad rows " .. got .. " (" .. whyC .. ")")
    a.b.back:forceClick()
end
state({ car = "MinidoracatTesla_ModelY", skin = 0, chirp = true })
a.b.controls:forceClick()
check(a.b.chirp.shown and a.b.chirp.on and a.b.chirp.sub == "IGUI_MinidoracatTesla_App_ChirpOn"
    and a.b.chirp.icon == "i_chirp",
    "Model Y chirp card (F7): shown, lit, sub ChirpOn, dedicated i_chirp icon")
a.b.chirp:forceClick()
local chcmd, chargs = sentLast()
check(chcmd == "appAction" and chargs.act == "chirp" and chargs.on == false, "chirp on -> press asks chirp false")
state({ car = "MinidoracatTesla_ModelY", skin = 0, chirp = false })
check(not a.b.chirp.on and a.b.chirp.sub == "IGUI_MinidoracatTesla_App_ChirpOff", "chirp off -> dimmed, sub ChirpOff")
a.b.chirp:forceClick()
chcmd, chargs = sentLast()
check(chcmd == "appAction" and chargs.act == "chirp" and chargs.on == true, "chirp off -> press asks chirp true")
T.ClientCommands.appDone({ key = 9001, act = "chirp", on = false })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_chirp_off", "appDone chirp off -> App_Done_chirp_off toast")
T.ClientCommands.appDone({ key = 9001, act = "lock", chirp = true })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_lock",
    "F8 appDone lock: server chirp=true overrides stale cache chirp=false -> App_Done_lock")
T.ClientCommands.appDone({ key = 9001, act = "lock", chirp = false })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_lock_quiet", "appDone lock with chirp=false -> App_Done_lock_quiet")
state({ car = "MinidoracatTesla_ModelY", skin = 0, chirp = true })
T.ClientCommands.appDone({ key = 9001, act = "lock", chirp = false })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_lock_quiet",
    "F8 appDone lock: server chirp=false overrides stale cache chirp=true -> App_Done_lock_quiet")
T.ClientCommands.appDone({ key = 9001, act = "lock", chirp = true })
check(a.toast.text == "IGUI_MinidoracatTesla_App_Done_lock", "appDone lock while chirp on -> App_Done_lock")
a.b.controls:forceClick()
a:focusFirst("frunk")
a:onJoypadDirRight()
check(a.b.lock.joypadFocused, "Model Y joypad: right from Frunk -> Lock")
a:onJoypadDirRight()
check(a.b.trunk.joypadFocused, "Model Y joypad: right from Lock -> Liftgate")
a:onJoypadDirDown()
check(a.b.horn.joypadFocused, "Model Y joypad: down from Liftgate -> Horn")
a:onJoypadDirDown()
check(a.b.chirp.joypadFocused, "Model Y joypad: down from Horn -> Chirp toggle")
a:setFocus(nil)
a.b.back:forceClick()
end
do -- Semi (frunk, trunk = false): flash, honk and chirp; the controls line and the lock tip name only those and two doors
state({ car = "MinidoracatTesla_Semi", skin = 0 })
a.b.controls:forceClick()
local sc = shownCells()
check(sc == "flash,horn,chirp" and not a.b.frunk.shown and not a.b.trunk.shown and a.rowSub.controls == "IGUI_MinidoracatTesla_App_ControlsSubSemi"
    and a.b.lock.tipKey == "IGUI_MinidoracatTesla_Tip_AppUnlockSemi",
    "Semi: cells " .. sc .. ", its controls line, the (locked) lock tip names its two doors, no liftgate")
a.b.back:forceClick()
end
state({ car = "MinidoracatTesla_Model3", skin = 5 })
a.b.controls:forceClick()
check(shownCells() == "flash,horn,chirp,frunk,trunk" and not a.b.tonneau.shown and not a.b.falcon.shown,
    "Model 3: no tonneau or falcon wing cell")
a.b.back:forceClick()
a:onMap()
check(App.mapCar and App.mapCar.spr == "car_Model3", "Model 3: the world map marker draws the Model 3 top view")
-- no server record with a model yet (paired, never seen live, or VehicleManager said no): the phone key's mirror
-- names the car, so the Model 3 still gets its picture and its lid words, not the Model Y's
local mirror = myInv.items[1].md[K.PAIRED_CARS]
mirror[1] = "MinidoracatTesla_Model3"
a = App.open(0, { keyId = 9001 })
state({ car = false })
check(a.carHint == "MinidoracatTesla_Model3" and a.model == "Model3" and a.carSpr == "car_Model3"
    and a.b.trunk.tipKey == "IGUI_MinidoracatTesla_Tip_AppTrunkLid"
    and a.carTex.path:find("app_car_model3_", 1, true) ~= nil, "no model in the record: the phone key's mirror says Model 3")
mirror[1] = "MinidoracatTesla_ModelY"
-- every car in T.Specs has what the HUD and the app draw for it: zones, top view and wordmark at both scales, a
-- picture per paint, a plug item (a third car added to Specs without them fails here, not in game).
local gaps = {}
for script, s in pairs(T.Specs) do
    local function need(ok, what) if not ok then gaps[#gaps + 1] = script .. " " .. what end end
    need(T.HUD.ZONES[s.model], "HUD.ZONES")
    for k = 1, 2 do
        for _, pre in ipairs({ "car_", "wm_", "trim_" }) do need(T.HUDAtlas[k][pre .. s.model], pre .. s.model .. "@" .. k) end
    end
    for _, c in ipairs(s.colors) do -- the app pictures (convert.py appcar)
        local f = io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/textures/MinidoracatTesla/HUD/"
            .. s.appCar .. c.name .. ".png", "rb")
        need(f, s.appCar .. c.name)
        if f then f:close() end
    end
    need(s.plug and s.plug.item and s.plug.z, "plug")
end
check(#gaps == 0, "every Specs car has its zones, atlas sprites, app pictures and plug (" .. table.concat(gaps, ", ") .. ")")
App.mapCar = nil
a = App.open(0, { keyId = 9001 })
state({ car = "SomethingElse" })
check(a.carTex == nil and a.model == nil and a.paintName == nil and a.b.trunk.tipKey == "IGUI_MinidoracatTesla_Tip_AppTrunk",
    "a car that is no Tesla script: no picture, no wordmark, no other car's paint")
state()
check(a.height <= SH - 8 and a.scrollMax == 0, "1920x1009, S=1: the home page fits (" .. a.height .. " px), no scrolling")
local ok, why = textInside()
check(ok, "home: no text outside the phone (" .. why .. ")")
-- pages: list rows open them, back returns (app-controls/b also shows top-right close)
for _, page in ipairs({ "controls", "location", "security", "charging" }) do
    a.b[page]:forceClick()
    local wantClose = page == "controls"
    local fine = a.page == page and a.b.back:isVisible() and (a.b.close:isVisible() == wantClose)
    ok, why = textInside()
    check(fine and ok and a.height <= SH - 8, page .. ": opened from its row, back shown, text inside (" .. why .. ")")
    a.b.back:forceClick()
    check(a.page == "home" and a.b.controls:isVisible(), page .. ": back -> home")
end
a.b.security:forceClick()
check(sentLast() == "appAlerts", "security page asks for the alerts again")
a.b.back:forceClick()
-- remote actions: lock (locked -> unlock), a lid asks the opposite of what is shown
a.b.lock:forceClick()
local cmd, args = sentLast()
check(cmd == "appAction" and args.act == "unlock" and args.key == 9001, "home lock icon on a locked car -> unlock")
state({ chg = "charging", kw = 11.5, target = 90, mins = 50 })
check(a.b.qcharge.enable and a.b.qcharge.on and a.rowEm.charging ~= nil, "charging: quick bolt lit, list row leads with the state")
-- a home row's grey line that does not fit falls back to its shorter one (rowAlt), one that fits stays whole
-- (CatLang draws Latin about 1.5x wide: "Southwest, 122 m · updated just now" overflowed in English on a server)
local shortKw = { IGUI_MinidoracatTesla_App_ChargingNow = "On", IGUI_MinidoracatTesla_App_Kw = "11 kW",
    IGUI_MinidoracatTesla_App_ToTarget = string.rep("long ", 30), IGUI_MinidoracatTesla_Sep = " - " }
getText = function(k, ...) return shortKw[k] or realGT(k, ...) end
state({ chg = "charging", kw = 11.5, target = 90, mins = 50 })
check(a.b.charging.sSub == a.rowAlt.charging and a.rowAlt.charging ~= a.rowSub.charging
    and a.rowAlt.charging:find("11 kW", 1, true) and not a.rowAlt.charging:find("long", 1, true),
    "charging row too long for the row: the rate only (" .. tostring(a.b.charging.sSub) .. ")")
getText = realGT
a.rowSub.location, a.rowAlt.location = "near", "x"
a:layout()
check(a.b.location.sSub == "near", "a row line that fits: the full one, not the shorter")
a.rowSub.location = string.rep("far ", 40)
a:layout()
check(a.b.location.sSub == "x", "a row line past the row: the shorter one")
ok, why = textInside()
check(ok, "home with shorter row lines: text inside (" .. why .. ")")
-- why the controls are grey: a sentence past the line wraps to a second one (EN "Can't reach the car, showing the last
-- record" ran past the line in the multiplayer font)
getText = function(k, ...)
    if k == "IGUI_MinidoracatTesla_App_FootOff" then return string.rep("Wort ", 9) .. "Wort" end
    return realGT(k, ...)
end
state({ link = false })
local sub2Tw = a.width - 2 * a.pad
check(#a.sSub2s == 2 and not table.concat(a.sSub2s):find("...", 1, true) and #(a.sSub2s[1] .. a.sSub2s[2]) >= 48,
    "a 49-character why on a " .. sub2Tw .. " px line: two lines, all of it (" .. table.concat(a.sSub2s, "|") .. ")")
ok, why = textInside()
check(ok, "home with the two-line why: text inside (" .. why .. ")")
getText = realGT
state({ chg = "charging", kw = 11.5, target = 90, mins = 50 })
a.b.qcharge:forceClick()
cmd, args = sentLast()
check(args.act == "charge" and args.on == false, "quick bolt while charging -> stop charging")
state()
check(not a.b.qcharge.enable and a.b.qcharge.tipKey == "IGUI_MinidoracatTesla_App_NotPlugged", "not plugged: bolt greyed, its tip says why")
state({ chg = "stopped", target = 80, pct = 85, atLimit = true })
a:setPage("charging")
check(not a.b.charge.shown and not a.b.qcharge.enable and a.sEta == "IGUI_MinidoracatTesla_Tip_CardFull",
    "manual stop above the limit: both shortcuts stay off and the charge page explains why")
a:setPage("home")
state({ chg = "full", target = 90 })
check(not a.b.qcharge.enable and a.b.qcharge.tipKey == "IGUI_MinidoracatTesla_Tip_AppChargeStart", "charged full: bolt greyed, tip is its function (still plugged in)")
state()
-- joypad: rows per page, A presses, B back / close
local jd = {}
a:onGainJoypadFocus(jd)
check(a.b.lock.joypadFocused, "joypad: first control (lock) focused")
a:onJoypadDirRight()
check(a.b.qcharge.joypadFocused and not a.b.lock.joypadFocused, "joypad: right -> charge icon")
a:onJoypadDirUp()
check(a.b.cars.joypadFocused, "joypad: up -> the car name (car list)")
a:onJoypadDirRight()
check(a.b.close.joypadFocused, "joypad: right -> close")
a:onJoypadDirDown(); a:onJoypadDirDown()
check(a.b.controls.joypadFocused, "joypad: down twice -> Controls row")
a:onJoypadDown(Joypad.AButton)
check(a.page == "controls" and a.b.frunk.joypadFocused, "joypad: A opens Controls, focus on Frunk callout")
a:onJoypadDirRight(); a:onJoypadDirRight()
check(a.b.trunk.joypadFocused, "joypad: right twice -> Liftgate callout")
a:onJoypadDown(Joypad.AButton)
cmd, args = sentLast()
check(args.act == "trunk" and args.on == true, "joypad: A on Liftgate -> open it")
a:onJoypadDown(Joypad.BButton)
check(a.page == "home" and a.b.controls.joypadFocused, "joypad: B on a sub page -> home, focus back on its row")
state({ link = false })
a:onJoypadDirUp() -- Controls row -> the quick icon nearest its centre, then left to the end of the row
for _ = 1, 4 do a:onJoypadDirLeft() end
check(a.b.lock.joypadFocused and not a.b.lock.enable, "offline: lock focused but greyed")
local n = #H.clientSent
a:onJoypadDown(Joypad.AButton)
check(#H.clientSent == n, "joypad: A on a greyed control sends nothing")
state()
a:onJoypadDown(Joypad.BButton)
check(not a.inUI and a.key == nil, "joypad: B on home closes the app")
-- split screen: half the height, the page scrolls and the joypad focus scrolls itself into view
SW, SH = 960, 504
a = App.open(0, { keyId = 9001 })
state()
check(a.height <= SH - 8 and a.scrollMax > 0, "split screen (960x504): no taller than the screen (" .. a.height .. "), the page scrolls")
a:onGainJoypadFocus(jd)
for _ = 1, 5 do a:onJoypadDirDown() end
local row = a.b.charging
check(row.joypadFocused and row:isVisible() and a.scroll > 0 and row.y >= a.yBody and row.y + row.height <= a.yBodyEnd,
    "split screen: down to Charging scrolls it into view (scroll " .. a.scroll .. ")")
ok, why = textInside()
check(ok, "split screen: text inside the phone (" .. why .. ")")
a:onMouseWheel(-100)
check(a.scroll == 0 and a.b.lock:isVisible() and not a.b.charging:isVisible(),
    "mouse wheel up: back to the top; the Charging row below the fold is hidden (no clicks over the toast)")
-- Security page with 10 alerts on the half screen: an alerts reply draws at once, joypad down past Sentry Mode
-- scrolls the list, a control only half inside the visible part takes no clicks
check(not a.b.security:isVisible(), "the Security row half below the fold takes no clicks until scrolled in")
a:onMouseWheel(5)
a.b.security:forceClick()
local list, realParkUI = {}, T.ParkUI
for i = 1, 10 do list[i] = { i = i } end
T.ParkUI = { card = function(e) return { title = "alert " .. e.i, detail = "detail", time = "14:0" .. (e.i % 10) } end }
T.ClientCommands.appAlerts({ key = 9001, list = list })
ok, why = pcall(function() a:prerender(); a:render() end)
check(ok and #a.alerts == 10, "alerts arriving between updates: drawn at once (" .. tostring(why) .. ")")
check(a.scrollMax > 0 and a.b.sentry.joypadFocused, "split screen, 10 alerts: the Security page scrolls; joypad on Sentry Mode")
a:onJoypadDirDown(); a:onJoypadDirDown()
check(a.b.sentry.joypadFocused and a.scroll > 0, "joypad down past Sentry Mode scrolls the alerts (" .. a.scroll .. ")")
a:onJoypadDirUp()
check(a.b.back.joypadFocused, "joypad up from the list: back")
a:onJoypadDirDown()
check(a.b.sentry.joypadFocused and a.scroll == 0 and a.b.sentry:isVisible(), "joypad down again: Sentry Mode scrolled back in view")
a:onMouseWheel(1)
local partial = false
for _, b in ipairs(a.buttons) do
    if b:isVisible() and b.cy >= a.yBody and (b.y < a.yBody or b.y + b.height > a.yBodyEnd) then partial = true end
end
check(a.scroll > 0 and not a.b.sentry:isVisible() and not partial, "scrolled: a control not wholly in view takes no clicks")
ok, why = textInside()
check(ok, "Security page with 10 alerts: text inside the phone (" .. why .. ")")
T.ParkUI = realParkUI
a:onJoypadDown(Joypad.BButton)
a:onJoypadDirDown(); a:onJoypadDirDown(); a:onJoypadDirDown() -- Security row -> Charging, the last one
a:showToast(string.rep("word ", 40), false)
a:layout()
ok, why = textInside()
check(ok and a.yToast and a.yToast + 2 * 19 <= a.height, "a long toast: two lines at the bottom, inside (" .. why .. ")")
check(a.b.charging.joypadFocused and a.b.charging:isVisible(), "the toast shortens the page: the focused Charging row scrolls back in view")
-- "Show on map" from the Location page: the app steps aside, closing the map brings it back on Location
a.b.location:forceClick()
a.b.map:forceClick()
check(not a.inUI and App.mapCar ~= nil, "map: the app closes, the marker is set")
ISWorldMap.close({})
check(a.inUI and a.page == "location" and App.mapCar == nil, "map closed: the app back on the Location page, marker gone")
-- ---------------------------------------------------------------- the car list (one phone key, several cars)
H.section("phone app: car list")
SW, SH = 1920, 1009
a:setPage("home")
state()
local function rowsShown()
    local n = 0
    while a.b["pick" .. (n + 1)] and a.b["pick" .. (n + 1)].shown do n = n + 1 end
    return n
end
local sent0 = #H.clientSent
a.b.cars:forceClick()
cmd, args = sentLast()
check(a.page == "cars" and cmd == "appStatusAll" and #args.keys == 1 and args.keys[1] == 9002,
    "car name -> the list; one batch for the other paired car (the selected one is polled anyway)")
check(rowsShown() == 2 and a.b.pick1.cur and not a.b.pick2.cur and a.b.pick2.sSub == "IGUI_MinidoracatTesla_App_Loading",
    "two rows in pairing order, the current car marked, the other loading")
T.ClientCommands.appStates({ list = { { key = 9002, link = nil, grid = true, car = "MinidoracatTesla_ModelY", x = 1200,
    y = 1990, pct = 41, km = 300, skin = 1, h = H.hours() - 2 } } })
check(a:read() and a:layout() == nil, "batch answer: the open list redraws")
local line2 = a:carLine(a.b.pick2.pick) -- (the drawn row is cut to fit: getText returns the long keys here)
check(line2:find("41%", 1, true) == 1 and line2:find("LastSeen", 1, true) and App.carLabel(9002):find("Pearl White", 1, true),
    "batch answer: the other car's line (41% · last seen) and paint")
check(#H.clientSent == sent0 + 1, "the list asked once (no batch per redraw)")
check(App.carLabel(nil, "MinidoracatTesla_ModelYL") == "Model Y L" and App.carLabel(nil, "MinidoracatTesla_ModelY") == "Model Y"
    and App.carLabel(nil, "MinidoracatTesla_Model3") == "Model 3",
    "car names: Specs label for the Model Y L ('Model Y L', not 'Model YL'), the split model elsewhere")
ok, why = textInside()
check(ok, "car list: text inside the phone (" .. why .. ")")
-- joypad: D-pad picks, A selects, B closes the list
a:onGainJoypadFocus(jd)
check(a.b.pick1.joypadFocused, "joypad on the list: the current car focused")
a:onJoypadDirDown()
check(a.b.pick2.joypadFocused, "joypad: down -> the next car")
a:onJoypadDown(Joypad.AButton)
cmd, args = sentLast()
check(a.page == "home" and a.key == 9002 and a.paintName == "PearlWhite" and cmd == "appAlerts" and args.key == 9002,
    "A: switched to the other car (its paint at once from the last view), its alerts asked")
H.advanceMs(App.POLL_MS + 1)
a:update()
cmd, args = sentLast()
check(cmd == "appStatus" and args.key == 9002, "only the selected car is polled")
a:setPage("cars")
a:onJoypadDown(Joypad.BButton)
check(a.page == "home" and a.key == 9002, "B on the list: back home, same car")
-- a refusal in the batch keeps its reason (no place), the row says why instead of loading forever (review 2026-10-27)
T.ClientCommands.appStates({ list = { { key = 9002, deny = "NOT_OWNER" } } })
check(App.seen[9002].deny == "NOT_OWNER" and App.seen[9002].x == nil and a:carLine({ key = 9002 }) == T.denyText("NOT_OWNER"),
    "refused in the batch: the row shows why, no place kept")
state()
-- more paired cars than the server answers per request: the list asks in chunks of App.BATCH, one a LIST_MS
local savedPhones = myInv
local many = {}
for i = 1, 18 do many[i] = 7000 + i end
myInv = container(multiPhone(many))
App.open(0, { keyId = 7018 })
H.advanceMs(App.LIST_MS)
local sentM = #H.clientSent
local function listReqs(asked)
    local reqs = 0
    for i = sentM + 1, #H.clientSent do
        local s = H.clientSent[i]
        if s.command == "appStatusAll" then
            reqs = reqs + 1
            check(#s.args.keys <= R.MAX_BATCH, "chunk " .. reqs .. ": at most the server's MAX_BATCH")
            for _, k in ipairs(s.args.keys) do asked[k] = true end
        end
    end
    return reqs
end
local asked = {}
a.b.cars:forceClick()
a:update()
a.b.back:forceClick()
a.b.cars:forceClick() -- opened again within the second: no second round on top
check(listReqs({}) == 1, "18 cars: the first 16 at once, the rest not in the same second (reopening adds none)")
myInv = container(myInv.items[1], multiPhone({ 8001, 8002 })) -- a second phone picked up while the round goes out
a.b.back:forceClick()
a.b.cars:forceClick()
check(listReqs({}) == 1, "a second phone mid-round: still nothing more this second")
H.advanceMs(App.LIST_MS)
a:update()
H.advanceMs(App.LIST_MS)
a:update()
local all17 = true
local reqs = listReqs(asked)
for i = 1, 17 do if not asked[7000 + i] then all17 = false end end
check(reqs == 2 and all17 and asked[8001] and asked[8002] and App.BATCH == R.MAX_BATCH,
    "a second later the update sends the rest, the new phone's cars with it: two requests cover all 19 others")
myInv = container(multiPhone(many))
a:setPage("cars") -- a new round of 17, held back: the last request went out this same second
sentM = #H.clientSent
H.advanceMs(-60000) -- the player's wall clock jumps back a minute
a:update()
check(listReqs({}) == 1, "client clock set back mid-round: the round goes on, not stuck until the clock catches up")
H.advanceMs(60000)
-- 50 paired cars (4 requests a round), the list opened and closed twice a second for 10 s: through the server's
-- dispatch (Commands.lua CommandRate) every request gets through, at most one a second
for i = 19, 50 do many[i] = 7000 + i end
myInv = container(multiPhone(many))
App.open(0, { keyId = 7050 })
me.getOnlineID, me.getUsername = function() return 9101 end, function() return "me" end
H.advanceMs(App.LIST_MS)
local fromL, times, gotL, dropL = #H.clientSent, {}, 0, T.CommandRate.dropped.appStatusAll or 0
for tick = 0, 99 do
    H.side(true, false)
    if tick % 5 == 0 then (a.page == "cars" and a.b.back or a.b.cars):forceClick() end
    a:update()
    for i = fromL + 1, #H.clientSent do
        if H.clientSent[i].command == "appStatusAll" then times[#times + 1] = tick * 100 end
    end
    local got
    got, fromL = H.serve(fromL)
    gotL = gotL + (got.appStatusAll or 0)
    H.advanceMs(100)
end
check(#times == 10 and gotL == 10 and H.busiest(times, 10000) * 1.5 <= T.CommandRate.LIMITS.appStatusAll.max
    and (T.CommandRate.dropped.appStatusAll or 0) == dropL,
    "50 cars, list opened 10 times in 10 s: " .. #times .. " requests (one a second), all reach the server's handler")
local eighteen = {}
for i = 1, 18 do eighteen[i] = 7000 + i end
myInv = container(multiPhone(eighteen))
App.open(0, { keyId = 7018 })
a:setPage("cars")
H.advanceMs(App.LIST_MS) -- (the next list opens below send at once)
-- the list's joypad rows are this app's own (split screen: another app's list keeps its length)
local other = setmetatable({ page = "cars", navCars = { { "back" }, { "pick1" } } }, { __index = App })
check(#a:navRows() == 19 and #other:navRows() == 2, "car list joypad rows per app, not shared")
myInv = savedPhones
App.open(0, { keyId = 9002 })
T.ClientCommands.appStates({ list = { { key = 9002, link = nil, grid = true, car = "MinidoracatTesla_ModelY", x = 1200,
    y = 1990, pct = 41, km = 300, skin = 1, h = H.hours() - 2 } } }) -- back to its last view before the refusal
state()
-- VehicleManager's cars (MinidoracatTesla.VMLink): a paired one merges into its row, an unpaired one gets its own
T.VMLink = { cars = function() return {
    { oid = "o-1", keyId = 9001, script = "Base.MinidoracatTesla_ModelY", x = 1000, y = 2000, ageMs = 1000 },
    { oid = "o-2", keyId = 5555, script = "Base.MinidoracatTesla_ModelY", x = 1003, y = 1990, ageMs = 300000 } } end }
a:setPage("cars")
check(rowsShown() == 3 and a.b.pick3.pick.oid == "o-2" and a.b.pick1.pick.oid == "o-1"
    and a:carLine(a.b.pick3.pick):find("App_VmTag", 1, true) and a:carLine(a.b.pick3.pick):find("DirDist", 1, true)
    and a:carLine(a.b.pick3.pick):find("MinsAgo", 1, true), "VehicleManager: paired car merged, the unpaired one listed (tag, place, age)")
a.b.pick3:forceClick()
check(a.key == nil and a.oid == "o-2" and a.vmOnly and a.hasPos and a.sSub2 == "IGUI_MinidoracatTesla_App_NotPaired",
    "unpaired VehicleManager car selected: its last position, why the buttons are dim")
check(a.b.lock.enable and not a.b.lock.lit and a.b.lock.hint, "remote buttons dim but pressable")
local n0 = #H.clientSent
a.b.lock:forceClick()
check(#H.clientSent == n0 and a.toast and a.toast.text == "IGUI_MinidoracatTesla_App_JoinHint",
    "pressing one sends nothing, says how to add the car")
H.advanceMs(App.POLL_MS + 1)
a:update()
check(#H.clientSent == n0, "an unpaired car is never polled from the server")
a.b.location:forceClick()
check(a.b.map.shown and a.b.map.enable and not a.b.navcar.shown, "location: map yes; navigate hidden without the MiniMap")
-- Navigate to car: only with MiniMap navApiVersion >= 12 (setNavTarget)
local navArgs
MinidoracatMiniMapAPI = { navApiVersion = 11, setNavTarget = function(...) navArgs = { ... }; return true, "ok" end }
a:setPage("location")
check(not a.b.navcar.shown, "MiniMap navApiVersion 11: no navigate button")
MinidoracatMiniMapAPI.navApiVersion = 12
a:setPage("location")
check(a.b.navcar.shown and a.b.navcar.enable, "MiniMap navApiVersion 12: navigate button")
ok, why = textInside()
check(ok, "location with both buttons: text inside (" .. why .. ")")
a.b.navcar:forceClick()
check(navArgs and navArgs[1] == 0 and navArgs[2] == 1003.5 and navArgs[3] == 1990.5 and navArgs[4] == a.sName
    and a.toast.text == "IGUI_MinidoracatTesla_App_NavSet", "navigate: setNavTarget(player, the car's square centre, name), toast")
MinidoracatMiniMapAPI.setNavTarget = function() return true, "prompted" end
a.b.navcar:forceClick()
check(a.toast.text == "IGUI_MinidoracatTesla_App_NavPrompted", "MiniMap asks first (prompted): told to confirm there")
MinidoracatMiniMapAPI.setNavTarget = function() return false, "nearby" end
a.b.navcar:forceClick()
check(a.toast.text == "IGUI_MinidoracatTesla_App_NavNearby" and not a.toast.ok, "nearby: says so")
MinidoracatMiniMapAPI.setNavTarget = function() return false, "busy" end
a.b.navcar:forceClick()
check(a.toast.text == "IGUI_MinidoracatTesla_App_NavFailed", "other refusals: can't set now")
MinidoracatMiniMapAPI = nil
-- opening on a given car (VehicleManager's menu: opts.keyId / opts.oid)
check(App.open(0, { oid = "o-1" }).key == 9001, "open { oid }: the paired car it maps to")
check(App.open(0, { keyId = 5555 }).oid == "o-2", "open { keyId } of an unpaired VehicleManager car: that car")
check(App.open(0, 9001) ~= nil and a.key == 9001, "open with a non-table: the first car, no error")
local savedInv = myInv
myInv = container()
check(App.open(0, { keyId = 9001 }) == nil, "no phone key on the player: the app does not open")
myInv = savedInv
App.open(0, { keyId = 9001 })
state()
a:setPage("home")

-- ---------------------------------------------------------------- dragging the phone (moveWithMouse, its file)
H.section("phone app: drag")
check(not a.pos and a.x == SW - a.width - 40, "never dragged: the right half of the screen")
a:onMouseDown(5, 5)
a.x, a.y = 300, 200 -- ISPanelJoypad:onMouseMove while the button is held
a:layout() -- a poll's layout mid-drag
check(a.x == 300 and a.y == 200, "a layout during the drag does not snap the phone back")
a:onMouseUp(5, 5)
check(files["MinidoracatTesla_phone0.txt"] == "300 200" and a.x == 300 and a.y == 200 and not a.moving,
    "dropped: it stays there, the spot written to this player's file")
files["MinidoracatTesla_phone0.txt"] = nil
a:onMouseDown(5, 5)
a:onMouseUp(5, 5)
check(files["MinidoracatTesla_phone0.txt"] == nil and a.x == 300, "a click on the background is not a drag: nothing written")
a:setPage("security")
check(a.x == 300 and a.y == math.min(200, SH - a.height - 4), "another page: same spot (moved up only if it would not fit)")
a:setPage("home")
a:onMouseDown(5, 5)
a.x, a.y = 1900, -30
a:onMouseUpOutside(5, 5) -- let go off the game window
check(a.x == SW - a.width - 4 and a.y == 4 and files["MinidoracatTesla_phone0.txt"] == "1900 -30",
    "dropped half off the screen: pulled back inside (the drop is kept as it was)")
a.pos = { x = 300, y = 200 }
a:onMouseDown(5, 5)
a:close() -- closed mid-drag: no mouse-up will come
App.open(0, { keyId = 9001 })
check(not a.moving and a.x == 300, "closed mid-drag: reopened at its spot, not stuck moving")
local b2 = App.open(1, { keyId = 9001 })
check(b2 ~= a and b2.pos and b2.x == 120 and b2.y == 80, "moving the first player's phone leaves the second player's position alone")
b2:close()
do
    local legacy, fault = files.legacy, files.fault
    local function drop(app, x, y)
        app:onMouseDown(5, 5)
        app.x, app.y = x, y
        app:onMouseUp(5, 5)
    end
    local function open(slot, value)
        local name = "MinidoracatTesla_phone" .. slot .. ".txt"
        legacy[name], files[name] = "210 75", value
        return App.open(slot, { keyId = 9001 }), name
    end
    local app, name = open(2, nil)
    check(app.x == 210 and app.y == 75 and files[name] == nil, "legacy drop read without shadowing it")
    drop(app, 340, 90)
    check(files[name] == "340 90" and legacy[name] == "210 75", "drag replaces only this slot's private position")
    app:close()
    app, name = open(3, "-50 65")
    check(app.pos.x == -50 and app.x == 4 and app.y == 65 and files[name] == "-50 65", "clamp only the display, not the file")
    app:close()
    for i, ending in ipairs({ "\n", "\r\n", "\r" }) do
        app, name = open(13 + i, "230 65" .. ending)
        check(app.x == 230 and app.y == 65 and files[name] == "230 65" .. ending,
            "a single line terminator preserves the saved position: " .. i)
        app:close()
    end
    for i, bad in ipairs({ "", "truncated", "10 20junk", "10 20\n30 40", string.rep("9", 400) .. " 5" }) do
        app, name = open(3 + i, bad)
        check(not app.pos and files[name] == bad, "invalid drop neither revives legacy nor rewrites on open: " .. i)
        drop(app, 300, 80)
        check(files[name] == "300 80", "deliberate drop replaces invalid position: " .. i)
        app:close()
    end
    for i, stage in ipairs({ "open", "exists", "first", "interrupted", "write" }) do
        fault[stage] = true
        app, name = open(20 + i, "110 70")
        drop(app, 305, 85)
        check(app.x == 305 and files[name] == "110 70", stage .. " failed: temporary move, no overwrite")
        fault[stage] = nil
        drop(app, 370, 80)
        check(files[name] == "370 80", stage .. " recovered: next drag persists")
        app:close()
    end
    for i, stage in ipairs({ "open", "exists", "first", "interrupted" }) do
        fault[stage] = true
        app, name = open(30 + i, "115 72")
        check(not app.pos and app.posUnreadable, stage .. " at first open: default spot, marked unreadable")
        app:close()
        fault[stage] = nil
        app = App.open(30 + i, { keyId = 9001 })
        check(app.pos and app.pos.x == 115 and app.pos.y == 72 and not app.posUnreadable,
            stage .. " cleared: reopening reads the saved spot again")
        app:close()
    end
    fault.first = true
    app, name = open(35, "115 72")
    drop(app, 305, 85)
    local held = app.pos
    app:close()
    fault.first = nil
    app = App.open(35, { keyId = 9001 })
    check(app.pos == held and app.x == 305 and files[name] == "115 72",
        "dragged while unreadable: reopening keeps this drag, does not read the file back over it")
    app:close()
    check(files.readers == 0, "every position reader was closed, failures included")
end
a.pos = nil
a:layout()

-- ---------------------------------------------------------------- a busy minute against the server's budget
-- The real app for a minute (update every 100 ms: its 2 s polls) under a player clicking twice a second without a
-- break: a tour (car list and picks, security page and Sentry, controls, quick buttons, closing and reopening), then
-- 10 s each of mashing the horn, flipping between the cars (each pick: appAlerts and a poll at once) and in and out of
-- the security page, then the tour again. Every request goes through the server's dispatch (Commands.lua
-- CommandRate): none may be dropped, and each command's busiest 10 s keeps half its budget again to spare.
H.section("phone app: a busy minute within the server's budget")
local CR = T.CommandRate
me.getOnlineID, me.getUsername = function() return 9100 end, function() return "me" end
local tour = { "cars", "pick2", "cars", "pick1", "security", "sentry", "back", "controls", "flash", "horn", "frunk",
    "trunk", "back", "lock", "qtrunk", "qfrunk", "cars", "pick2", "close", "open" }
local script = {}
local function add(ids, n) for i = 1, n do script[#script + 1] = ids[(i - 1) % #ids + 1] end end
add(tour, 20)
add({ "controls" }, 1); add({ "horn" }, 19)
add({ "back" }, 1); add({ "cars", "pick2", "cars", "pick1" }, 19)
add({ "pick1" }, 1); add({ "security", "back" }, 18); add({ "open" }, 1)
add(tour, 40)
local dropped0, from, sentN, gotN, clicks, missed = {}, #H.clientSent, {}, {}, 0, {}
for k, n in pairs(CR.dropped) do dropped0[k] = n end
local perWin, times = {}, {} -- command -> send times (ms), to report the busiest 10 s
for tick = 0, 599 do
    H.side(true, false)
    if tick % 5 == 0 then -- a click every 0.5 s
        clicks = clicks + 1
        local id = script[clicks]
        if id == "open" then App.open(0, { keyId = 9001 })
        elseif a.b[id] and a.b[id].shown and a.b[id].enable then a.b[id]:forceClick()
        else missed[#missed + 1] = id .. "@" .. a.page end
    end
    a:update()
    for i = from + 1, #H.clientSent do
        local c = H.clientSent[i].command
        sentN[c] = (sentN[c] or 0) + 1
        times[c] = times[c] or {}
        times[c][#times[c] + 1] = tick * 100
    end
    local got
    got, from = H.serve(from)
    for c, n in pairs(got) do gotN[c] = (gotN[c] or 0) + n end
    H.advanceMs(100)
end
local same, line = true, {}
for c, n in pairs(sentN) do
    if gotN[c] ~= n then same = false end
    local busiest = H.busiest(times[c], 10000)
    perWin[c] = busiest
    line[#line + 1] = c .. " " .. n .. " (busiest 10 s " .. busiest .. ")"
end
table.sort(line)
local none = true
for k, n in pairs(CR.dropped) do if n ~= (dropped0[k] or 0) then none = false end end
check(#missed == 0, "the click script followed the pages (" .. (#missed == 0 and clicks .. " clicks" or table.concat(missed, ", ")) .. ")")
check(same and none and (sentN.appStatus or 0) >= 30 and (sentN.appAlerts or 0) >= 10 and (sentN.appAction or 0) >= 30
    and (sentN.appStatusAll or 0) >= 6, "every request reached its handler: " .. table.concat(line, ", "))
for c, n in pairs(perWin) do
    local lim = CR.LIMITS[c] or CR.LIMITS.default
    check(n * 1.5 <= lim.max, c .. ": busiest 10 s (" .. n .. ") has half its budget again to spare (" .. lim.max .. ")")
end

-- ---------------------------------------------------------------- summon pages (a fake client MinidoracatAutoDriveAPI)
H.section("phone app: summon (client)")
local P = "IGUI_MinidoracatTesla_App_"
local VID = v:getId() -- v is loaded (getVehicleById), 10 tiles south of the player
local function sread() a.sumNext = 0; a:read(); a:layout() end
local halos, realHalo = {}, HaloTextHelper -- an app closed when its summon ends: the words over the player's head
HaloTextHelper = { addGoodText = function(_, t) halos[#halos + 1] = t end, addBadText = function(_, t) halos[#halos + 1] = t end }
a:setPage("home")
state({ vid = VID })
check(not a.b.summon.shown and #a:navRows() == 7, "no AutoDrive summon API: no Summon row")
local CL = { summonApiVersion = 1, reach = 64, can = { come = { true }, dumb = { true }, target = { true } }, asked = {} }
function CL.canSummon(pn, car, opts)
    CL.asked[#CL.asked + 1] = { car = car, mode = opts.mode, x = opts.x, y = opts.y, dir = opts.dir }
    local r = CL.can[opts.mode]
    return r[1], r[2]
end
function CL.summonState() return CL.st end
function CL.summonReach() return CL.reach end
function CL.summonReasonText(code) return "R_" .. code end
MinidoracatAutoDriveAPI = CL
state({ vid = VID })
sread()
local bs = a.b
check(bs.summon.shown and bs.summon.cy > bs.location.cy and bs.summon.cy < bs.security.cy,
    "with the API: the Summon row between Location and Security")
check(a.rowSub.summon:find(P .. "SummonReady", 1, true) == 1, "Summon row: within range (and how far the car is)")
ok, why = textInside()
check(ok and a.height <= SH - 8, "home with the Summon row: text inside, fits (" .. a.height .. " px)")
a:onGainJoypadFocus(jd)
a:focusFirst("location")
a:onJoypadDirDown()
check(bs.summon.joypadFocused, "joypad: Location row, down -> Summon row")
a:onJoypadDown(Joypad.AButton)
sread()
check(a.page == "summon" and bs.come.shown and bs.come.enable and bs.pick.shown and bs.fwd.enable and bs.rev.enable
    and bs.come.joypadFocused, "A: the summon page, come / pick / forward / back usable, focus on Come to me")
local sawCar, sawDumb = false, false
for _, q in ipairs(CL.asked) do
    if q.car == v and q.mode == "come" then sawCar = true end
    if q.mode == "dumb" then sawDumb = true end
end
check(sawCar and sawDumb, "canSummon asked with the car this game has loaded, for come and for dumb")
check(a.sSumState == P .. "SummonCarAt" and a.sSumSub == P .. "SummonRange" and a.radCarX ~= nil
    and a.radCarY > a.radCY, "ready: where the car is, the range, the car's dot south of the player")
ok, why = textInside()
check(ok, "summon page: text inside (" .. why .. ")")
do -- units: the summon range in feet
    local realGTu = getText
    getText = function(k, n) return n and (k .. "|" .. n) or k end
    T.Units.opt = { getValue = function() return 2 end }
    sread()
    local ft = a.sSumSub
    T.Units.opt = nil
    sread()
    check(ft == P .. "SummonRangeFt|210" and a.sSumSub == P .. "SummonRange|64",
        "Imperial: the 64 tile range reads 210 ft (" .. tostring(ft) .. "); Metric: 64 m")
    getText = realGTu
    sread()
end
-- come: starting -> driving -> stop pressed -> CANCELLED
bs.come:forceClick()
cmd, args = sentLast()
check(cmd == "appAction" and args.act == "summon" and args.on == true and args.mode == "come" and args.key == 9001,
    "Come to me -> appAction summon on, mode come")
sread()
check(a.sumPhase == "starting" and bs.come.shown and bs.come.style == "stop" and not bs.fwd.shown and not bs.pick.shown,
    "starting: one button, Come to me now Stop")
T.ClientCommands.appDone({ key = 9001, act = "summon", on = true })
check(a.toast.text == P .. "Done_summon_on" and a.sumPhase == "starting", "server ok: toast, still starting")
CL.st = { vid = VID, phase = "driving", dist = 12, mode = "come" }
sread()
check(a.sumPhase == "driving" and a.sSumState == P .. "SummonComing" and a.rowEm.summon == a.sSumState,
    "AutoDrive driving: the car is coming (the home row says so too)")
do -- units: the driving line (how far, how fast)
    local realGTu, speedU = getText, v.kmh
    getText = function(k, n) return n and (k .. "|" .. n) or k end
    v.kmh = 30
    T.Units.opt = { getValue = function() return 2 end }
    sread()
    local line = a.sSumSub
    T.Units.opt = nil
    sread()
    check(line:find(P .. "Feet|40", 1, true) == 1 and line:find(P .. "SummonMph|19", 1, true) ~= nil
        and a.sSumSub:find(P .. "Meters|12", 1, true) == 1 and a.sSumSub:find(P .. "SummonKmh|30", 1, true) ~= nil,
        "driving, 12 tiles away at 30 km/h: 40 ft and 19 mph (" .. line .. "); Metric: 12 m and 30 km/h")
    getText, v.kmh = realGTu, speedU
    sread()
end
bs.come:forceClick()
cmd, args = sentLast()
check(args.act == "summon" and args.on == false and a.sum.stopAsked, "Stop -> appAction summon off")
T.ClientCommands.appDone({ key = 9001, act = "summon", why = "NO_LINK" })
check(a.sumPhase == "driving" or a.sum.phase == "driving", "the stop refused (NO_LINK): still driving")
do -- units: the server's NO_LINK (Remote.lua appAction) as a toast
    local realGTu = getText
    getText = function(k, n) return n and (k .. "|" .. n) or k end
    T.Units.opt = { getValue = function() return 2 end }
    T.ClientCommands.appDone({ key = 9001, act = "summon", why = "NO_LINK" })
    local toast = a.toast and a.toast.text
    T.Units.opt, getText = nil, realGTu
    check(toast == "IGUI_MinidoracatTesla_Deny_NO_LINK_Ft|160", "Imperial: the server's NO_LINK toast in feet (" .. tostring(toast) .. ")")
end
T.ClientCommands.appDone({ key = 9001, act = "summonEnd", why = "ARRIVED" })
sread()
check(a.sumPhase == "arrived" and a.toast.text == "R_ARRIVED" and a.toast.ok and bs.finish.shown and not bs.come.shown,
    "summonEnd ARRIVED: arrived, AutoDrive's words, Done")
CL.st = { vid = VID, phase = "ended", code = "ARRIVED", dist = 4 }
bs.finish:forceClick()
sread()
check(a.sum == nil and a.sumPhase == "ready" and bs.come.shown, "Done: ready again (an old ended state does not end anything)")
-- refused at the start, then try again; a stop code
bs.rev:forceClick()
cmd, args = sentLast()
check(args.mode == "dumb" and args.dir == -1 and args.x == nil, "Back -> dumb, dir -1")
sread()
check(bs.rev.style == "stop" and not bs.come.shown, "back running: its button is the Stop")
T.ClientCommands.appDone({ key = 9001, act = "summon", why = "TOWED" })
sread()
check(a.sumPhase == "stopped" and a.sSumState == P .. "SummonRefused" and a.sSumNote == "IGUI_MinidoracatTesla_Deny_TOWED"
    and a.rowSub.summon == "" and bs.again.shown and bs.finish.shown, "refused (TOWED): why in full, Try again / Done")
bs.again:forceClick()
cmd, args = sentLast()
check(args.mode == "dumb" and args.dir == -1 and a.sumPhase ~= nil, "Try again: the same summon (dumb back)")
CL.st = { vid = VID, phase = "driving", dist = 5, mode = "dumb" }
sread()
CL.st = { vid = VID, phase = "ended", code = "ZOMBIES", dist = 5 }
sread()
check(a.sumPhase == "stopped" and a.sum.code == "ZOMBIES" and a.sSumState == P .. "Done_summon_off"
    and a.sSumNote == "R_ZOMBIES" and a.rowEm.summon == a.sSumState
    and a.rowSub.summon == getText("IGUI_MinidoracatTesla_Sep") .. "R_ZOMBIES" and a.rowAlt.summon == "",
    "AutoDrive ended (ZOMBIES) before the server's word: stopped, its reason in the note line and after the home row's headline")
T.ClientCommands.appDone({ key = 9001, act = "summonEnd", why = "CANCELLED" })
sread()
check(a.sum == nil and a.sumPhase == "ready", "summonEnd CANCELLED: back to ready")
CL.st = nil
-- greyed with AutoDrive's reason
CL.can.come = { false, "UI_MinidoracatAutoDrive_NeedModule" }
sread()
check(not bs.come.enable and not bs.pick.enable and bs.fwd.enable and a.sSumNote == "UI_MinidoracatAutoDrive_NeedModule",
    "canSummon come refused: come / pick grey, forward still usable, the reason under the buttons")
local n1 = #H.clientSent
bs.come:forceClick()
check(#H.clientSent == n1, "a grey Come to me sends nothing")
ok, why = textInside()
check(ok, "greyed summon page: text inside (" .. why .. ")")
CL.can.come = { true }
state({ vid = VID, summon = { phase = "driving", mode = "come", mine = false } })
sread()
check(not bs.come.enable and not bs.fwd.enable and a.sSumNote == "UI_MinidoracatAutoDrive_SummonBusy",
    "someone else's summon of this car: everything grey, says so")
state({ vid = VID, summon = { phase = "driving", mode = "target", mine = true } })
sread()
check(a.sumPhase == "starting" and a.sum.mode == "target" and bs.pick.style == "stop",
    "my summon running when the app opens: shown as running, its button the Stop")
a.sum = nil
state({ vid = VID })
sread()
-- reopened: the client's copy of a state with a summon is not trusted; an ended summon goes back to ready
state({ vid = VID, summon = { phase = "driving", mode = "dumb", mine = true } })
sread()
check(a.sumPhase == "starting" and a.sum.dir == -1 and not a.sum.adopted and bs.rev.style == "stop",
    "running when the app opens: its dir from this game's last request (Back), that button the Stop")
a:close()
T.ClientCommands.appDone({ key = 9001, act = "summonEnd", why = "ARRIVED" }) -- the app is closed: over the head
check(halos[#halos] == "R_ARRIVED", "summonEnd with the app closed: AutoDrive's words over the player's head")
App.open(0, { keyId = 9001 })
a:setPage("summon")
sread()
check(a.sumPhase == "ready" and a.sum == nil, "reopened after it ended unheard: ready (the cached state's summon ignored)")
state({ vid = VID })
sread()
check(a.sumPhase == "ready", "...and the server's state without a summon keeps it so")
App.sumReq[9001] = nil
state({ vid = VID, summon = { phase = "driving", mode = "dumb", mine = true } })
CL.st = { vid = VID, phase = "driving", dist = 6, mode = "dumb" }
sread()
check(a.sum.adopted and a.sSumState == P .. "Driving", "running, no request of ours for it: no guessed direction")
T.ClientCommands.appDone({ key = 9001, act = "summonEnd", why = "BLOCKED" })
sread()
check(a.sumPhase == "stopped" and not bs.again.shown and bs.finish.shown and bs.finish.style == "main",
    "it stopped: no Try again (its dir unknown), Done")
bs.finish:forceClick()
CL.st = nil
state({ vid = VID, summon = { phase = "driving", mode = "come", mine = true } })
sread()
state({ vid = VID }) -- the summon ended and its summonEnd was lost: the next state says no summon
sread()
check(a.sumPhase == "ready", "running, then a server state without it: ended unheard, ready")
-- this app's own summon: the server took it (appDone on), then a state without it: ended unheard, ready
bs.come:forceClick()
T.ClientCommands.appDone({ key = 9001, act = "summon", on = true })
state({ vid = VID, summon = { phase = "starting", mode = "come", mine = true } })
sread()
check(a.sumPhase == "starting", "own summon: running while the server's states show it")
state({ vid = VID })
sread()
check(a.sumPhase == "ready" and a.sum == nil, "own summon, then a state without it: ready")
-- the stop refused because the server lost the car (NOT_LOADED): not stuck on a summon nobody runs
bs.come:forceClick()
T.ClientCommands.appDone({ key = 9001, act = "summon", on = true })
state({ vid = VID, summon = { phase = "starting", mode = "come", mine = true } })
sread()
bs.come:forceClick()
T.ClientCommands.appDone({ key = 9001, act = "summon", why = "NOT_LOADED" })
sread()
check(a.sumPhase == "stopped" and a.sSumNote == "IGUI_MinidoracatTesla_Deny_NOT_LOADED" and bs.finish.shown,
    "the stop refused NOT_LOADED: stopped with the reason, Done")
bs.finish:forceClick()
state({ vid = VID })
sread()
-- reopened with no link (grid down, the car past Bluetooth): AutoDrive's own summonState still gives the Stop
App.sumReq[9001] = { mode = "target", x = 1012.5, y = 1990.5 }
a:close()
App.open(0, { keyId = 9001 })
a:setPage("summon")
state({ link = false })
CL.st = { vid = VID, phase = "driving", dist = 40, mode = "target" }
sread()
check(a.sum and a.sum.mode == "target" and a.sum.x == 1012.5 and a.sumPhase == "driving" and bs.pick.style == "stop",
    "no link, AutoDrive says this player's summon of this car drives: shown running, its Stop")
bs.pick:forceClick()
cmd, args = sentLast()
check(cmd == "appAction" and args.act == "summon" and args.on == false, "...and the Stop goes to the server")
T.ClientCommands.appDone({ key = 9001, act = "summon", on = false })
sread() -- AutoDrive's state still says driving for a moment
check(a.sumPhase == "ready" and a.sum == nil, "stopped: ready (AutoDrive's lagging 'driving' does not bring it back)")
-- no link, the summon arrives: where it stopped is the car's live place until Done (the record is from the last link)
a:close()
App.open(0, { keyId = 9001 })
a:setPage("summon")
App.sumReq[9001] = { mode = "target", x = 1012.5, y = 1990.5 }
state({ link = false })
CL.st = { vid = VID, phase = "driving", dist = 40, mode = "target" }
sread()
T.ClientCommands.appDone({ key = 9001, act = "summonEnd", why = "ARRIVED" })
CL.st = { vid = VID, phase = "ended", code = "ARRIVED", mode = "target" }
sread()
check(a.sumPhase == "arrived" and a.sumCarX == v:getX(), "no link, arrived: the car's live place, not the last record")
bs.finish:forceClick()
sread()
-- AutoDrive keeps its last result all session: an ended one gives no live place (the share taken back: no position)
CL.st = { vid = VID, phase = "ended", code = "ARRIVED", mode = "target" }
a:close()
App.open(0, { keyId = 9001 })
a:setPage("summon")
state({ link = false, deny = "NOT_AUTHORIZED", x = false, y = false, pct = false })
sread()
check(a.sum == nil and a.sumPhase == "ready" and a.sumCarX == nil, "no link, AutoDrive's summon over: no live place of the car")
-- no link, this player summons another car (another key): not this one's
v.keyId = 9002
CL.st = { vid = VID, phase = "driving", dist = 9, mode = "come" }
a:close()
App.open(0, { keyId = 9001 })
a:setPage("summon")
state({ link = false })
sread()
check(a.sum == nil and a.sumPhase == "ready", "no link, AutoDrive drives a car with another key: not taken for this one")
v.keyId, CL.st = 9001, nil
-- reopened, and a refusal comes before any state: shown, no Try again
a:close()
App.open(0, { keyId = 9001 })
a:setPage("summon")
T.ClientCommands.appDone({ key = 9001, act = "summon", why = "NO_LINK" })
state({ link = false })
sread()
check(a.sumPhase == "stopped" and not bs.again.shown and bs.finish.shown, "a refusal this app knew nothing of: Done only")
bs.finish:forceClick()
-- a refused start with AutoDrive's old result for this car still there: no live place (the start never ran)
a:close()
App.open(0, { keyId = 9001 })
a:setPage("summon")
state({ link = false, deny = "NOT_AUTHORIZED", x = false, y = false, pct = false })
CL.st = { vid = VID, phase = "ended", code = "ARRIVED", mode = "come" }
T.ClientCommands.appDone({ key = 9001, act = "summon", why = "NOT_AUTHORIZED" })
sread()
check(a.sumPhase == "stopped" and a.sumCarX == nil, "a refused start, AutoDrive's old result: no live place of the car")
bs.finish:forceClick()
CL.st = nil
-- reopened, and the end comes before any state: shown, but no Try again (nothing known of it)
a:close()
App.open(0, { keyId = 9001 })
a:setPage("summon")
T.ClientCommands.appDone({ key = 9001, act = "summonEnd", why = "BLOCKED" })
state({ vid = VID })
sread()
check(a.sumPhase == "stopped" and not bs.again.shown and bs.finish.shown, "an end this app knew nothing of: Done only")
bs.finish:forceClick()
-- reopened on the cached state (link, vid) while this player summons another car that now has that vid (ids reused)
a:close()
v.keyId = 9002
CL.st = { vid = VID, phase = "driving", dist = 9, mode = "come" }
App.open(0, { keyId = 9001 })
a:setPage("summon")
sread()
check(a.sum == nil and a.sumPhase == "ready", "AutoDrive's summon of another car with the cached vid: not taken for this one")
v.keyId, CL.st = 9001, nil
state({ vid = 98765 }) -- the server has the car, this game has not loaded it
sread()
check(not bs.come.enable and not bs.fwd.enable and a.sSumNote == "UI_MinidoracatAutoDrive_SummonTooFar",
    "car not loaded in this game: too far (not 'within range'), all grey")
state({ vid = VID })
sread()
a:onGainJoypadFocus(jd)
a:focusFirst("come")
bs.come:forceClick()
sread()
check(bs.come.joypadFocused and bs.come.style == "stop", "joypad on the running summon's Stop")
T.ClientCommands.appDone({ key = 9001, act = "summonEnd", why = "ARRIVED" })
sread()
check(bs.finish.joypadFocused, "it arrived, its Stop gone: the joypad moves to Done")
bs.finish:forceClick()
sread()
-- the first time this game opens the app (a new app, nothing seen yet) with AutoDrive already there
local seenKeep = App.seen
App.seen = {}
local okOpen, a2 = pcall(App.open, 1, { keyId = 9001 })
check(okOpen and a2 and a2.inUI and a2.sumApi, "first open with the summon API installed: opens (" .. tostring(a2) .. ")")
if okOpen and a2 then a2:close() end
App.seen = seenKeep
-- pick a spot
bs.pick:forceClick()
sread()
local map = bs.spot
check(a.page == "pick" and map and map.shown and map:isVisible() and mapCalls.data == 1 and mapCalls.style == 1
    and mapCalls.HideUnvisited == true and mapCalls.Isometric == false,
    "Pick a spot: the map (vanilla data and style, only what the player has seen, top-down)")
check(map.joypadFocused and not bs.go.enable and a.sPickNote == P .. "SummonPickHint", "no pin yet: Go here grey, the hint")
map:prerender()
check(map.mapAPI.cx == 1000 and map.mapAPI.cy == 1990 and mapCalls.zoom > 17 and mapCalls.zoom < 19,
    "the map on the player, zoomed to the range (" .. tostring(mapCalls.zoom) .. ")")
-- 10.2 squares east, 14.8 north at the map's real scale (the pin: the middle of that square)
map:onMouseUp(map.width / 2 + 10.2 * map.mapAPI:k(), map.height / 2 - 14.8 * map.mapAPI:k())
sread()
local lastPin = CL.asked[#CL.asked]
check(a.pin.x == 1010.5 and a.pin.y == 1975.5 and lastPin.mode == "target" and lastPin.x == 1010.5 and bs.go.enable
    and a.sPickNote == P .. "SummonSpotAt", "a click drops the pin on that square; canSummon asked for it; Go here usable")
local okDraw = pcall(function() a:prerender(); a:render(); map:render() end)
check(okDraw, "pick page draws (map overlay too)")
ok, why = textInside()
check(ok, "pick page: text inside (" .. why .. ")")
CL.can.target = { false, "UI_MinidoracatAutoDrive_SummonTooFar" }
sread()
check(not bs.go.enable and a.sPickNote == "UI_MinidoracatAutoDrive_SummonTooFar", "pin out of range: Go here grey, why")
CL.can.target = { true }
-- grid down: the ring and the spot no further than Bluetooth (Keys.btRange); AutoDrive's own reach (64) is above it
SandboxVars.MinidoracatTesla.BluetoothRange = 12
state({ vid = VID, grid = false, link = "bt" })
sread()
check(a.sumR == 12 and not bs.go.enable and a.sPickNote == "UI_MinidoracatAutoDrive_SummonTooFar",
    "grid down, Bluetooth 12: the ring 12, the pin 18 tiles away out of reach (" .. tostring(a.sumR) .. ")")
SandboxVars.MinidoracatTesla.BluetoothRange = nil
sread()
check(a.sumR == 50 and bs.go.enable, "grid down, Bluetooth unset: the ring 50, the pin inside it")
state({ vid = VID })
sread()
check(a.sumR == 64 and bs.go.enable, "grid up: the ring is AutoDrive's reach (64)")
a:onJoypadDirRight()
sread()
check(a.pin.x == 1012.5 and map.joypadFocused, "joypad on the map: right moves the pin 2 tiles")
a:onJoypadDown(Joypad.AButton)
check(bs.go.joypadFocused, "A on the map: on to Go here")
a:onJoypadDown(Joypad.AButton)
cmd, args = sentLast()
check(args.act == "summon" and args.mode == "target" and args.x == 1012.5 and args.y == 1975.5 and a.page == "summon",
    "Go here -> appAction target with the pin, back on the summon page")
sread()
check(a.sumPhase == "starting" and bs.pick.style == "stop" and a.radPinX ~= nil, "target running: Pick a spot is the Stop, the pin on the radar")
T.ClientCommands.appDone({ key = 9001, act = "summonEnd", why = "CANCELLED" })
sread()
bs.pick:forceClick()
a:onJoypadDown(Joypad.BButton)
check(a.page == "summon", "B on the pick page: back to the summon page")
a:onJoypadDown(Joypad.BButton)
check(a.page == "home" and bs.summon.joypadFocused, "B on the summon page: home, on the Summon row")
a:setPage("summon")
ISWorldMap.IsAllowed = function() return false end
sread()
check(not bs.pick.shown and bs.come.shown and not bs.spot:isVisible() and not bs.zoomIn.shown and bs.close.shown,
    "world map off on the server: no Pick a spot, no UIWorldMap, fallback radar with top-right close")
ok, why = textInside()
check(ok, "summon fallback radar (world map off): text inside (" .. why .. ")")
ISWorldMap.IsAllowed = function() return true end
sread()
;(function() -- app-summon/a & c: shared real map, z-order occlusion, zoom, running white stop, split-screen large font
    local m = bs.spot
    check(m and m:isVisible() and mapCalls.data == 1 and mapCalls.style == 1,
        "summon ready shares the single UIWorldMap instance")
    local function childIdx(el)
        for i = 1, #a.children do if a.children[i] == el then return i end end
        return 0
    end
    local spotIdx = childIdx(m)
    check(spotIdx > 0 and childIdx(bs.back) > spotIdx and childIdx(bs.close) > spotIdx
        and childIdx(bs.zoomIn) > spotIdx and childIdx(bs.zoomOut) > spotIdx,
        "z-order: floating map buttons sit above PickMap so clicks are never swallowed by the map")
    check(bs.back:isVisible() and bs.zoomIn:isVisible() and bs.zoomOut:isVisible() and not bs.close:isVisible(),
        "summon ready: floating back + zoomIn/zoomOut shown, close hidden")
    check(a.pillX > bs.back.cx + bs.back.cw and a.pillX + a.pillW < bs.zoomIn.cx,
        "summon status pill does not overlap floating back or zoom buttons")
    -- clicking the map on summon does not drop a pin; clicking on pick does
    local prevPin = a.pin
    check(m:onMouseDown() == false and m:onMouseUp(10, 10) == false and a.pin == prevPin,
        "summon page: map click does not drop a pin")
    -- zoom buttons, limits, wheel and joypad LB/RB: every press a key takes moves the map's real zoom (mapAPI)
    m:prerender()
    local z0 = mapCalls.zoom
    bs.zoomIn:forceClick()
    m:prerender()
    check(mapCalls.zoom > z0 and a.mapZoomDelta > 0, "zoomIn button increases map zoom")
    local zMoved, zPrev, zn = true, mapCalls.zoom, 0
    local function pressAll(id, sign) -- presses `id` while it is enabled; false once a press leaves the zoom as it was
        zn = 0
        while bs[id].enable and zn < 12 do
            bs[id]:forceClick()
            m:prerender()
            if (mapCalls.zoom - zPrev) * sign < 1e-6 then zMoved = false end
            zPrev, zn = mapCalls.zoom, zn + 1
        end
    end
    pressAll("zoomIn", 1)
    check(zMoved and not bs.zoomIn.enable and bs.zoomOut.enable,
        "zoomIn: every press zooms the map in, disabled at the upper limit (zoom " .. zPrev .. ")")
    pressAll("zoomOut", -1)
    check(zMoved and not bs.zoomOut.enable and bs.zoomIn.enable,
        "zoomOut: every press zooms the map out, disabled at the lower limit (zoom " .. zPrev .. ")")
    -- a short summon range (16): the map reaches its real 21 before the delta's limit; + goes off there, - works at once
    CL.reach = 16
    sread()
    m:prerender()
    zPrev = mapCalls.zoom
    pressAll("zoomIn", 1)
    check(zMoved and zn >= 1 and math.abs(zPrev - 21) < 1e-6 and not bs.zoomIn.enable,
        "range 16: every + moves the map, up to its real 21, then + is off (" .. zn .. " presses)")
    bs.zoomOut:forceClick()
    m:prerender()
    check(mapCalls.zoom < 21 - 1e-6 and bs.zoomIn.enable, "range 16: at 21 the first - zooms out at once")
    zPrev = mapCalls.zoom
    local wheelOk = m:onMouseWheel(-1) == true
    m:prerender()
    check(wheelOk and mapCalls.zoom > zPrev, "range 16: the wheel zooms in within the same limits")
    zPrev = mapCalls.zoom
    m:onMouseWheel(-1)
    m:prerender()
    a:onJoypadDown(Joypad.LBumper)
    local zLB = mapCalls.zoom
    m:prerender()
    check(zLB == zPrev and mapCalls.zoom < zPrev, "range 16: the wheel stops at 21, LB zooms out at once")
    -- the range shrinks under a map zoomed in all the way: the delta inside the new limits at once
    CL.reach = 64
    sread()
    pressAll("zoomIn", 1)
    CL.reach = 16
    sread()
    m:prerender()
    zPrev = mapCalls.zoom
    bs.zoomOut:forceClick()
    m:prerender()
    check(math.abs(zPrev - 21) < 1e-6 and mapCalls.zoom < zPrev, "range 64 -> 16 zoomed in: clamped to 21, the first - zooms out")
    CL.reach = 64
    sread()
    for _ = 1, 10 do bs.zoomOut:forceClick() end
    a:zoomMap(1.5)
    local zMid = a.mapZoomDelta
    check(m:onMouseWheel(-1) == true and a.mapZoomDelta > zMid, "mouse wheel up on map zooms in when page does not scroll")
    a:onJoypadDown(Joypad.LBumper)
    check(a.mapZoomDelta == zMid, "joypad LBumper zooms out")
    a:onJoypadDown(Joypad.RBumper)
    check(a.mapZoomDelta > zMid, "joypad RBumper zooms in")
    -- running summon (app-summon/c): close shown, zoom hidden, full-width white stop, guidance line + N drawn
    bs.come:forceClick()
    CL.st = { vid = VID, phase = "driving", dist = 10, mode = "come" }
    sread()
    check(m:isVisible() and bs.close:isVisible() and not bs.zoomIn:isVisible() and not bs.zoomOut:isVisible(),
        "summon running (c): map stays visible, top-right close shown, zoom controls hidden")
    check(bs.come.style == "stop" and bs.come.cw == a.width - 2 * a.pad
        and a.sSumNote == "IGUI_MinidoracatTesla_Tip_AppSummonStop",
        "summon running (c): full-width white Stop button with Tip_AppSummonStop hint below")
    check(m:onMouseWheel(-1) == true, "summon running: wheel stays absorbed without zooming")
    local linesBefore = mapCalls.lines
    drawn = {}
    a:prerender(); a:render(); m:render()
    local sawNorth = false
    for _, d in ipairs(drawn) do if d.s == "N" and d.el == m then sawNorth = true end end
    check(mapCalls.lines > linesBefore and sawNorth, "summon running map draws straight guidance line and N indicator")
    ok, why = textInside()
    check(ok, "summon running (c): text inside (" .. why .. ")")
    -- stop still works cleanly
    bs.come:forceClick()
    T.ClientCommands.appDone({ key = 9001, act = "summon", on = false })
    CL.st = nil
    sread()
    check(a.sumPhase == "ready", "summon running (c): Stop returns to ready")
    -- pick page: joypad A with no pin focuses Cancel (not stuck on disabled Go)
    a.pin = nil
    bs.pick:forceClick()
    sread()
    check(m.joypadFocused and not bs.go.enable, "pick with no pin: map focused, Go disabled")
    m:forceClick()
    check(bs.cancel.joypadFocused, "pick joypad A with Go disabled: focuses Cancel instead of getting stuck")
    bs.cancel:forceClick()
    -- split-screen + large font: map shrinks gracefully and stays visible, wheel falls through to page scroll
    local oldSW, oldSH, oldFH = SW, SH, FONT_H.Small
    SW, SH, FONT_H.Small = 960, 504, 26
    a:setPage("pick")
    sread()
    check(m:isVisible() and a.mapH >= math.floor(72 * a.S) and m.height == a.mapH,
        "split screen + large font: map adapts height (" .. tostring(a.mapH) .. " px) and stays visible")
    if a.scrollMax > 0 then check(m:onMouseWheel(1) == false, "split screen with scrollMax > 0: wheel lets page scroll") end
    ok, why = textInside()
    check(ok, "split screen + large font pick page: text inside (" .. why .. ")")
    SW, SH, FONT_H.Small = oldSW, oldSH, oldFH
    a:setPage("home")
    check(a.mapZoomDelta == 0, "leaving summon/pick resets mapZoomDelta to 0")
    a:setPage("summon")
    sread()
end)()
;(function() -- a running summon frames its own map (no garbage); a short window keeps its whole Stop, state and map
    local m = bs.spot
    local api = m.mapAPI
    local function inMap(x, y) -- inside the map below the status pill, at the map's real projection
        local ux, uy = api:worldToUIX(x, y), api:worldToUIY(x, y)
        return ux >= 0 and ux <= m.width and uy >= a.pillBottom - a.mapY and uy <= m.height
    end
    local function garbage()
        recording = false
        collectgarbage("collect"); collectgarbage("stop")
        a:prerender(); a:render(); m:prerender(); m:render()
        local kb = collectgarbage("count")
        for _ = 1, 200 do a:prerender(); a:render(); m:prerender(); m:render() end
        local grew = collectgarbage("count") - kb
        collectgarbage("restart")
        recording = true
        return grew
    end
    local function stopRun()
        bs[a.sumRun]:forceClick()
        T.ClientCommands.appDone({ key = 9001, act = "summon", on = false })
        CL.st = nil
        sread()
    end
    local vy = v.y
    CL.reach = 64
    v.y = 1960 -- 30 squares north of the player (1990)
    sread()
    bs.zoomIn:forceClick()
    bs.zoomIn:forceClick()
    m:prerender()
    check(a.mapZoomDelta == 1.5 and not inMap(v.x, v.y), "range 64, zoomed in twice: the car 30 squares north is off the ready map")
    bs.come:forceClick()
    CL.st = { vid = VID, phase = "driving", dist = 30, mode = "come" }
    sread()
    m:prerender()
    local zRun = mapCalls.zoom
    check(a.sumRun == "come" and inMap(v.x, v.y) and inMap(me:getX(), me:getY()) and m:isVisible() and not bs.zoomIn:isVisible(),
        "running come: the car and the player inside the map, under the pill; no zoom keys (zoom " .. tostring(zRun) .. ")")
    a.mapZoomDelta = 1.5 -- a stale ready zoom
    m:prerender()
    check(mapCalls.zoom == zRun and inMap(v.x, v.y), "running: the ready page's zoom is not used")
    a.mapZoomDelta = 0
    a:onJoypadDown(Joypad.RBumper)
    m:onMouseWheel(-1)
    m:prerender()
    check(mapCalls.zoom == zRun and a.mapZoomDelta == 0, "running: bumpers and wheel leave the framing alone")
    local g = garbage()
    check(g < 1, "running come: 200 redraws with the guidance line allocate nothing (" .. string.format("%.2f", g) .. " KB)")
    stopRun()
    a:summonSend(true, { mode = "target", x = 1040.5, y = 2010.5 })
    CL.st = { vid = VID, phase = "driving", dist = 40, mode = "target" }
    sread()
    m:prerender()
    check(a.sumRun == "pick" and inMap(1040.5, 2010.5) and inMap(v.x, v.y) and inMap(me:getX(), me:getY()),
        "running target: the spot, the car and the player inside the map")
    g = garbage()
    check(g < 1, "running target: 200 redraws with the guidance line allocate nothing (" .. string.format("%.2f", g) .. " KB)")
    stopRun()
    -- 640x360 split screen, Small font 26: the ready page scrolls; started from Come to me with a two-line toast, the
    -- run shows its whole Stop, its state and the map without scrolling, and the Stop takes the press
    local oldSW, oldSH, oldFH = SW, SH, FONT_H.Small
    SW, SH, FONT_H.Small = 640, 360, 26
    sread()
    a:onGainJoypadFocus(jd)
    a:focusFirst("come")
    local long = string.rep("toast ", 12)
    a:showToast(long, true)
    sread()
    check(a.scrollMax > 0 and bs.come.joypadFocused and bs.come:isVisible(), "small window, ready: the page scrolls, Come to me on screen")
    local function runShown(what)
        local st = bs.come
        local sy = st.cy - a.dy
        local stateIn, subDrawn, noteDrawn, allIn = false, false, false, true
        st.joypadFocused = false -- (its help text would draw the hint's words too)
        drawn = {}
        a:prerender()
        a:render()
        st.joypadFocused = true
        for _, d in ipairs(drawn) do
            if d.el == a then
                if d.s == a.sSumStateFit and d.y >= a.yBody and d.y + FONT_H[d.font] <= a.yBodyEnd then stateIn = true end
                if a.sSumSubFit ~= "" and d.s == a.sSumSubFit then subDrawn = true end
                if d.s == a.sSumNote then noteDrawn = true end
                if d.y < 0 or d.y + FONT_H[d.font] > a.height then allIn = false end
            end
        end
        check(st.style == "stop" and st:isVisible() and sy >= a.yBody and sy + st.ch <= a.yBodyEnd and a.scrollMax == 0
            and a.scroll == 0 and m:isVisible() and m.height == a.mapH and a.mapH >= math.floor(72 * a.S) and stateIn and allIn
            and subDrawn == (a.sSumSubFit ~= "") and noteDrawn == (a.sSumNotes ~= nil),
            "small window, running, " .. what .. ": whole Stop, state and map on screen, no scroll; what is laid out is drawn (map "
            .. a.mapH .. ", Stop " .. sy .. "-" .. (sy + st.ch) .. " in " .. a.yBody .. "-" .. a.yBodyEnd .. ", scroll "
            .. a.scrollMax .. ", state " .. tostring(stateIn) .. ", inside " .. tostring(allIn) .. ", sub " .. tostring(subDrawn)
            .. "/" .. a.sSumSubFit .. ", note " .. tostring(noteDrawn) .. ")")
        return subDrawn
    end
    a:onJoypadDown(Joypad.AButton)
    T.ClientCommands.appDone({ key = 9001, act = "summon", on = true })
    CL.st = { vid = VID, phase = "driving", dist = 30, mode = "come" }
    a:showToast(long, true)
    sread()
    check(a.toast and a.toast.l2 and not runShown("two-line toast"), "small window, two-line toast: the distance line gives way")
    a.toast = nil
    sread()
    check(runShown("no toast"), "small window, no toast: the distance line back")
    a:onJoypadDown(Joypad.AButton)
    local scmd, sargs = sentLast()
    check(scmd == "appAction" and sargs.act == "summon" and sargs.on == false, "small window: the Stop takes the press")
    T.ClientCommands.appDone({ key = 9001, act = "summon", on = false })
    CL.st = nil
    sread()
    check(a.sumPhase == "ready" and a.sum == nil, "small window: stopped, ready again")
    SW, SH, FONT_H.Small = oldSW, oldSH, oldFH
    a:onLoseJoypadFocus(jd)
    a.toast, v.y = nil, vy
    sread()
end)()
-- "Summon to Me" in the phone's right-click menu (KeysUI.lua UI.summonOption; the menu itself: test_keys.lua)
;(function()
    local D, AK = "IGUI_MinidoracatTesla_Deny_", "UI_MinidoracatAutoDrive_"
    local p0, p1 = H.player({ name = "menu0", x = 1000, y = 1990 }), H.player({ name = "menu1", x = 1000, y = 1990, num = 1 })
    local vm, gsp, halo = MinidoracatVehicleManagerAPI, getSpecificPlayer, HaloTextHelper
    CL.st, a.sum = nil, nil
    MinidoracatAutoDriveAPI = nil
    check(App.summonBlocked(p0) == D .. "NO_AUTODRIVE", "menu: no AutoDrive -> says so")
    MinidoracatAutoDriveAPI = CL
    CL.asked = {}
    check(App.summonBlocked(p0) == nil and #CL.asked == 1 and CL.asked[1].car == nil and CL.asked[1].mode == "come",
        "menu: AutoDrive asked once without a car: nothing in the way")
    CL.can.come = { false, AK .. "SummonOnFoot" }
    check(App.summonBlocked(p0) == AK .. "SummonOnFoot" and App.summonCarWhy(p0, v) == AK .. "SummonOnFoot", "menu: AutoDrive's reason as it is")
    CL.can.come = { true }
    CL.st = { vid = VID, phase = "driving", dist = 12, mode = "come" }
    check(App.summonBlocked(p0) == D .. "SUMMON_RUNNING", "menu: the player's own summon runs")
    CL.st.phase = "ended"
    check(App.summonBlocked(p0) == nil, "menu: an ended one is over")
    CL.st = nil
    a.sum = { phase = "starting", mode = "come" }
    check(App.summonBlocked(p0) == D .. "SUMMON_RUNNING" and App.summonBlocked(p1) == nil, "menu: just pressed in the open app, for that player only")
    a.sum = nil

    check(App.summonCarWhy(p0, v) == nil and App.summonCarWhy(p0, false) == nil, "menu: a car in reach, or one only the server can tell: usable")
    check(App.summonCarWhy(p0, nil) == AK .. "SummonTooFar", "menu: not loaded here, grid up: too far")
    grid = false
    check(App.summonCarWhy(p0, nil) == D .. "NO_LINK", "menu: not loaded here, grid down: no link")
    p0.x = v.x + 51
    check(App.summonCarWhy(p0, v) == D .. "NO_LINK", "menu: grid down, past Bluetooth: no link")
    p0.x, grid = 1000, true
    local rights = {}
    MinidoracatVehicleManagerAPI = { canUse = function(_, _, code) return rights[code] == true, rights[code] and "MEMBER" or "NOT_AUTHORIZED" end }
    check(App.summonCarWhy(p0, v) == D .. "NOT_OWNER", "menu: nothing shared: refused")
    rights.TRACK = true
    check(App.summonCarWhy(p0, v) == D .. "NOT_OWNER", "menu: TRACK alone is not enough")
    rights.TRACK, rights.DRIVE = nil, true
    check(App.summonCarWhy(p0, v) == D .. "NOT_OWNER", "menu: DRIVE alone is not enough")
    rights.TRACK = true
    check(App.summonCarWhy(p0, v) == nil, "menu: TRACK and DRIVE: usable")
    MinidoracatVehicleManagerAPI = vm

    a:setPage("pick")
    App.summonCome(p0, 9001)
    local c, q = sentLast()
    check(c == "appAction" and q.key == 9001 and q.act == "summon" and q.on == true and q.mode == "come" and a.sum.phase == "starting"
        and a.sum.mode == "come" and a.page == "summon", "menu, app open on this car: the page's own press, off the pick page to the Stop")
    a.sum = nil
    a:setPage("home")
    App.summonCome(p0, 9001)
    check(a.page == "home" and a.sum and a.sum.phase == "starting", "...any other page stays")
    a.sum = nil
    App.sumReq[9002] = nil
    App.summonCome(p0, 9002)
    c, q = sentLast()
    check(c == "appAction" and q.key == 9002 and q.on == true and q.mode == "come" and a.sum == nil and App.sumReq[9002] == nil,
        "menu, app open on another car: sent for the menu's car, the page left alone")

    a:setPage("summon")
    App.sumReq[9001] = nil
    H.advanceMs(1) -- newer than the end before it, or summonRead ignores it whoever it is for
    T.ClientCommands.appState({ key = 9001, link = true, grid = true, vid = VID, pn = 1, summon = { phase = "driving", mode = "come", mine = true } })
    sread()
    check(a.sum == nil and App.summonBlocked(p0) == nil, "the other player's summon of this car: not mine, my menu still works")
    state({ vid = VID, summon = { phase = "driving", mode = "come", mine = true } })
    sread()
    check(a.sum and a.sum.mode == "come" and not a.sum.adopted, "called from the menu, the app opened later: known, Try again offered")
    a.sum = nil
    App.sumReq[9001] = { mode = "dumb", dir = -1 }
    App.summonCome(p0, 9001) -- pressed before this game heard of the one on its way
    T.ClientCommands.appDone({ key = 9001, act = "summon", why = "SUMMON_RUNNING", pn = 0 })
    state({ vid = VID, summon = { phase = "driving", mode = "dumb", mine = true } })
    sread()
    check(a.sum and a.sum.mode == "dumb" and a.sum.dir == -1 and bs.rev.style == "stop",
        "refused, one is on its way already: that one is shown, its dir kept, its button the Stop")
    bs.rev:forceClick()
    c, q = sentLast()
    check(c == "appAction" and q.act == "summon" and q.on == false, "...and the Stop goes to the server")
    a.sum = nil

    local said = {}
    HaloTextHelper = { addGoodText = function(p, t) said[#said + 1] = { p = p, t = t, ok = true } end,
        addBadText = function(p, t) said[#said + 1] = { p = p, t = t } end }
    getSpecificPlayer = function(pn) return ({ [0] = p0, [1] = p1 })[pn] end
    a.toast = nil
    T.ClientCommands.appDone({ key = 9001, act = "summon", why = "OCCUPIED", pn = 1 })
    check(#said == 1 and said[1].p == p1 and said[1].t == D .. "OCCUPIED" and a.toast == nil and a.sum == nil,
        "the answer goes to the player who asked, not to the other's open app")
    T.ClientCommands.appDone({ key = 9001, act = "summonEnd", why = "ARRIVED", pn = 1 })
    check(#said == 2 and said[2].p == p1 and a.sum == nil, "...the summon's end too")
    table.remove(said)
    T.ClientCommands.appDone({ key = 9001, act = "summon", why = "OCCUPIED", pn = 0 })
    check(#said == 1 and a.toast and a.toast.text == D .. "OCCUPIED", "...and to that player's own app when it is open")
    T.ClientCommands.appDone({ key = 9002, act = "summon", on = true, pn = 0 })
    check(#said == 2 and said[2].p == p0 and said[2].ok, "app open on another car: over the head")
    HaloTextHelper, getSpecificPlayer = halo, gsp
    a.toast, a.sum = nil, nil
    a:setPage("summon")
    sread()
end)()
-- a summonEnd with the app closed: over the player's head
recording = false
collectgarbage("collect"); collectgarbage("stop")
a:prerender(); a:render(); bs.spot:render()
local kb0 = collectgarbage("count")
for _ = 1, 200 do a:prerender(); a:render(); bs.spot:render() end
local grew0 = collectgarbage("count") - kb0
collectgarbage("restart")
recording = true
check(grew0 < 1, "summon page + PickMap: 200 redraws allocate nothing (" .. string.format("%.2f", grew0) .. " KB)")
MinidoracatAutoDriveAPI = nil
a.sum, a.pin = nil, nil
a:setPage("home")
state()
check(not a.b.summon.shown, "API gone: the Summon row gone")
HaloTextHelper = realHalo
a:onLoseJoypadFocus(jd) -- the redraw check below measures the page without a focused control's help text
a:setPage("location")

-- ---------------------------------------------------------------- MiniMap markers (MiniMapBridge.lua)
H.section("phone app: MiniMap markers")
local provider
MinidoracatMiniMapAPI = { markerApiVersion = 3, registerMarkerProvider = function(owner, fn) provider = { owner, fn } end }
require "MinidoracatTesla/MiniMapBridge"
local B = T.MiniMapBridge
check(not B.registered and provider == nil, "not registered before OnGameStart")
B.register()
check(B.registered and provider[1] == T.MOD_ID, "OnGameStart with the MiniMap: provider registered")
local mk = provider[2](0, "mini")
local ids = {}
for _, m in ipairs(mk.markers) do ids[m.id] = m end
check(ids["tesla:9001"] and ids["tesla:9002"] and not ids["tesla:5555"] and ids["tesla:9001"].state == "live"
    and ids["tesla:9001"].badge and ids["tesla:9001"].x == 1000.5, "markers: the app's cars, live, with the badge")
check(provider[2](0, "world") == mk and provider[2](1, "mini") == nil, "same table every frame; split-screen guests none")
local rev = mk.revision
state() -- the 2 s poll: same place
check(provider[2](0, "mini") == mk, "a poll that changes nothing: same table")
MinidoracatVehicleManager = { MiniMapBridge = { registered = true } }
H.advanceMs(B.CHECK_MS + 1)
mk = provider[2](0, "mini")
ids = {}
for _, m in ipairs(mk.markers) do ids[m.id] = m end
check(mk.revision == rev + 1 and not ids["tesla:9001"] and ids["tesla:9002"], "a car VehicleManager's bridge draws: not twice")
MinidoracatVehicleManager = nil
H.advanceMs(App.FRESH_MS + 1)
mk = provider[2](0, "mini")
local faded = true
for _, m in ipairs(mk.markers) do if m.state == "live" then faded = false end end
check(#mk.markers == 2 and faded, "10 minutes without a look: faded")
state()
mk = provider[2](0, "mini")
ids = {}
for _, m in ipairs(mk.markers) do ids[m.id] = m end
check(ids["tesla:9001"].state == "live" and ids["tesla:9002"].state ~= "live", "a fresh look: that car live again")
-- a car no longer on the phone (removed, or the phone handed over): its marker goes, though App.seen still has it
local keptInv = myInv
myInv = container(phoneKey(9001))
App.seenRev = App.seenRev + 1 -- (KeysUI's phoneUnpaired does this)
mk = provider[2](0, "mini")
ids = {}
for _, m in ipairs(mk.markers) do ids[m.id] = m end
check(ids["tesla:9001"] and not ids["tesla:9002"] and App.seen[9002] ~= nil, "removed from the phone: no marker for it")
-- the phone for 9001 handed over, one for 9002 picked up: as many markers, other cars (no seenRev move: the 10 s check)
myInv = container(phoneKey(9002))
H.advanceMs(B.CHECK_MS + 1)
mk = provider[2](0, "mini")
ids = {}
for _, m in ipairs(mk.markers) do ids[m.id] = m end
check(ids["tesla:9002"] and not ids["tesla:9001"] and B.drawsWorld(0, 9002) == false,
    "a phone swapped for another one: its cars' markers, not the old ones (same count)")
myInv = keptInv
App.seenRev = App.seenRev + 1
provider[2](0, "mini")
App.mapCar = { x = 1, y = 1, pn = 0, key = 9001 }
local realDraw, draws = App.drawMapCar, 0
App.drawMapCar = function() draws = draws + 1 end -- (the real one needs the world map's mapAPI)
provider[2](0, "world") -- the MiniMap draws our markers on the world map this frame
ISWorldMap:render()
check(draws == 0, "with the MiniMap's world map marker: the app's temporary marker is not drawn too")
H.advanceMs(2000) -- its world map layers off (WMLayers): it stops asking for "world"
ISWorldMap:render()
check(draws == 1, "MiniMap world layers off: the app's temporary marker again")
App.mapCar.pn = 1
provider[2](0, "world")
ISWorldMap:render()
check(draws == 2, "split-screen player 1 (no MiniMap markers for it): the temporary marker")
App.drawMapCar, App.mapCar = realDraw, nil
B.registered = false
MinidoracatMiniMapAPI, T.VMLink = nil, nil

do -- the Roadster Rocket in the app: a show checked here first, its real reason shown (D5), then sent with its n; the
    -- wing cell off while a charge cable is in (E2, Remote.lua wing refuses it then)
local rv = H.vehicle({ script = "Base.MinidoracatTesla_Roadster2" })
rv.keyId = 9001
F.track(rv) -- loaded here (park_fakes' getVehicleById)
local th, ok = T.Thruster, false
local why = "THRUST_ROOM"
T.Thruster = { check = function() if ok then return true end return false, why end, nextN = function() return 4242 end,
    whyText = function(v, w) return T.denyText(w) .. (w == "THRUST_NO_AIR" and v == rv and " +refill" or "") end }
state({ car = "MinidoracatTesla_Roadster2", vid = rv.id, wing = true, chg = "charging" })
check(not a.b.wing.lit and a.b.wing.tipKey == "IGUI_MinidoracatTesla_Deny_CABLE_PLUGGED",
    "E2: the wing up, a cable in: its cell off, the tip says why")
state({ car = "MinidoracatTesla_Roadster2", vid = rv.id, wing = true })
check(a.b.wing.lit, "E2: the wing up, no cable: its cell on")
local n0 = #H.clientSent
a:onButton({ act = "kickflip" })
check(#H.clientSent == n0 and a.toast and a.toast.text == T.denyText("THRUST_ROOM"),
    "D5: the car loaded here, no room for the show: the toast says THRUST_ROOM (not NOT_LOADED)")
why = "THRUST_NO_AIR"
a:onButton({ act = "kickflip" })
local preSaid = a.toast.text
T.ClientCommands.appDone({ key = 9001, act = "backflip", why = "THRUST_NO_AIR" })
check(preSaid == T.denyText("THRUST_NO_AIR") .. " +refill" and a.toast.text == preSaid,
    "no air for the show, checked here or refused by the server: said as the ring says it, with when it is full (H.whyText)")
why = "THRUST_ROOM"
ok = true
a:onButton({ act = "kickflip" })
local cmd, args = sentLast()
check(cmd == "appAction" and args.act == "kickflip" and args.n == 4242 and args.key == 9001, "the show asked with its n")
state({ car = "MinidoracatTesla_Roadster2", vid = rv.id + 1000 })
n0 = #H.clientSent
a:onButton({ act = "backflip" })
check(#H.clientSent == n0 and a.toast.text == T.denyText("NOT_LOADED"), "the car not loaded here: NOT_LOADED")
T.Thruster = th
F.vehicles[rv.id] = nil
end

-- a livery (Livery.lua): the server's record names the model (car = carModelName, the Cybertruck) and the livery's
-- script; the app shows the livery's paint name and the Cybertruck's cells, words and first picture (a livery has no
-- picture of its own). Without the record's script (an older record): the Cybertruck's own paint.
do
local LKEY = "Base.TestLivApp_Cybertruck_Mark"
local ldef = { api = 1, id = "TestLivApp_Cybertruck_Mark", base = "MinidoracatTesla_Cybertruck", uv = 1, name = "Test Mark",
    colors = { { h = 0.1, s = 0.6, v = 0.5 } } }
check(H.livery(ldef), "fixture: a Cybertruck livery")
a:setPage("home")
state({ car = "MinidoracatTesla_Cybertruck", script = LKEY, skin = 0, tonneau = true })
check(a.paintName == "Test Mark" and a.script == LKEY and a.model == "Cybertruck" and a.carSpr == "car_Cybertruck"
    and a.carTex and a.carTex.path == "media/textures/MinidoracatTesla/HUD/app_car_cybertruck_Stainless.png"
    and a.sName == "IGUI_VehicleNameMinidoracatTesla_Cybertruck",
    "livery record: its paint name, the Cybertruck's name, model and first picture (" .. tostring(a.carTex and a.carTex.path) .. ")")
check(App.carLabel(9001) == "Cybertruck" .. getText("IGUI_MinidoracatTesla_Sep") .. "Test Mark", "car list label: Cybertruck · Test Mark")
a.b.controls:forceClick()
check(shownCells() == "flash,horn,chirp,frunk,trunk,tonneau,powershare"
    and a.b.trunk.tipKey == "IGUI_MinidoracatTesla_Tip_AppTailgate", "livery: the Cybertruck's cells and tailgate words")
a:setPage("home")
state({ car = "MinidoracatTesla_Cybertruck", script = false, skin = 0, tonneau = true })
check(a.paintName == "Stainless" and a.script == "Base.MinidoracatTesla_Cybertruck", "no script in the record: the Cybertruck's paint")
-- its own picture (def.picture); the file missing (getTexture nil): the Cybertruck's first picture again
ldef.picture = "media/textures/TestLivApp/app_mark.png"
state({ car = "MinidoracatTesla_Cybertruck", script = LKEY, skin = 0, tonneau = true })
check(a.carTex and a.carTex.path == ldef.picture, "livery with a picture: its own in the app")
local realTex = getTexture
getTexture = function(p) if p ~= ldef.picture then return realTex(p) end end
state({ car = "MinidoracatTesla_Cybertruck", script = LKEY, skin = 0, tonneau = true, pct = 79 })
check(a.carTex and a.carTex.path == "media/textures/MinidoracatTesla/HUD/app_car_cybertruck_Stainless.png",
    "...the picture's file missing: the Cybertruck's first picture")
getTexture = realTex
ldef.picture = nil
local savedVML = T.VMLink
T.VMLink = { cars = function() return { { oid = "livoid", script = LKEY } } end }
local rows = App.cars(0, me)
local row = rows[#rows]
T.VMLink = savedVML
check(row.oid == "livoid" and row.car == "MinidoracatTesla_Cybertruck" and row.script == LKEY,
    "VehicleManager-only livery: car = the model it names, script = the livery's")
T.Specs[LKEY], T.CarPartNames[LKEY], T.Livery.byId[LKEY] = nil, nil, nil
state()
end

;(function() -- UI v2: app-home/af2, app-controls/b callout geometry & split-screen scroll, F5 duplicate car #1/#2
    H.section("phone app: ui v2 & F5")
    -- app-home/af2: percentage & range split, 1080p footer complete without scrolling
    a:setPage("home")
    state({ car = "MinidoracatTesla_ModelY", skin = 4, pct = 78, km = 312, locked = true })
    check(a.sPct == "78%" and a.sRange ~= "" and a.xRange > a.xPct and a.scrollMax == 0
        and a.yTrim < a.height and a.wmSpr ~= nil and a.trimSpr ~= nil,
        "home af2: split pct/range, wordmark/trim cached and footer fits on 1080p without scrolling")
    ok, why = textInside()
    check(ok, "home af2: text inside (" .. why .. ")")
    -- app-controls/b: non-overlapping callouts aligned to hood/roof/rear, car extras reachable, split-screen scroll
    state({ car = "MinidoracatTesla_Cybertruck", skin = 0, frunk = true, trunk = false, tonneau = true, chirp = true })
    a:setPage("controls")
    local fb, lb, tb = a.b.frunk, a.b.lock, a.b.trunk
    check(fb.shown and lb.shown and tb.shown and fb.cx + fb.cw < lb.cx and lb.cx + lb.cw < tb.cx,
        "controls b: frunk/lock/trunk callouts sit left/center/right without overlap")
    check(a.ctlLineFrunk > a.yCar and a.ctlLineFrunk < a.yCar + a.carH
        and a.ctlLineLock > a.yCar and a.ctlLineLock < a.yCar + a.carH
        and a.ctlLineTrunk > a.yCar and a.ctlLineTrunk < a.yCar + a.carH,
        "controls b: leader line endpoints terminate on the car silhouette")
    check(a.b.tonneau.cy > a.b.flash.cy + a.b.flash.ch and a.b.chirp.cy > a.b.tonneau.cy + a.b.tonneau.ch
        and a.b.chirp.icon == "i_chirp" and a.b.chirp.sSubs and #a.b.chirp.sSubs >= 1,
        "controls b + F7: extras sit below flash/horn and dedicated i_chirp card sits below extras")
    local oldSW, oldSH = SW, SH
    SW, SH = 960, 504
    state({ car = "MinidoracatTesla_Roadster2", skin = 0, wing = true, chirp = true })
    a:setPage("controls")
    a:onGainJoypadFocus(jd)
    check(a.scrollMax > 0 and not a.b.frunk.shown and a.b.lock.shown and a.b.trunk.shown,
        "Roadster2 split-screen controls: no frunk callout, page scrolls")
    for _ = 1, 6 do a:onJoypadDirDown() end
    check(a.b.chirp.joypadFocused and a.b.chirp:isVisible() and a.scroll > 0,
        "Roadster2 split-screen controls: joypad scrolls all the way to dedicated Chirp toggle without occlusion")
    ok, why = textInside()
    check(ok, "Roadster2 split-screen controls: text inside (" .. why .. ")")
    a:onLoseJoypadFocus(jd)
    SW, SH = oldSW, oldSH
    -- F5: duplicate model + identical paint gets pairing-order #1/#3 (matching KeysUI unpair); App.carLabel unchanged; no keyId leak
    local savedInvF5 = myInv
    local savedSeen = { [9101] = App.seen[9101], [9102] = App.seen[9102], [9103] = App.seen[9103],
        [9104] = App.seen[9104], [9105] = App.seen[9105] }
    local f5Phone = multiPhone({ 9101, 9102, 9103, 9104, 9105 })
    f5Phone.md[K.PAIRED_CARS] = {
        "MinidoracatTesla_ModelY", "MinidoracatTesla_ModelY", "MinidoracatTesla_ModelY",
        "MinidoracatTesla_Model3", "MinidoracatTesla_Model3",
    }
    myInv = container(f5Phone)
    App.seen[9101] = { key = 9101, car = "MinidoracatTesla_ModelY", skin = 4, pct = 80, h = H.hours() } -- slot #1: Ultra Red
    App.seen[9102] = { key = 9102, car = "MinidoracatTesla_ModelY", skin = 1, pct = 55, h = H.hours() } -- slot #2: Pearl White (unique)
    App.seen[9103] = { key = 9103, car = "MinidoracatTesla_ModelY", skin = 4, pct = 60, h = H.hours() } -- slot #3: Ultra Red
    App.seen[9104] = { key = 9104, car = "MinidoracatTesla_Model3", pct = 70, h = H.hours() } -- slot #4: no skin
    App.seen[9105] = { key = 9105, car = "MinidoracatTesla_Model3", pct = 40, h = H.hours() } -- slot #5: no skin
    local sep = getText("IGUI_MinidoracatTesla_Sep")
    check(App.carLabel(9101) == "Model Y" .. sep .. "Ultra Red" and App.carLabel(9103) == "Model Y" .. sep .. "Ultra Red"
        and App.carLabel(9104) == "Model 3",
        "F5: App.carLabel return values are unchanged (no suffix, no keyId)")
    a = App.open(0, { keyId = 9101 })
    a:setPage("cars")
    check(a.b.pick1.sTitle:sub(-3) == " #1" and a.b.pick2.sTitle:find("Model Y", 1, true) == 1
        and not a.b.pick2.sTitle:find("#", 1, true) and a.b.pick3.sTitle:sub(-3) == " #3"
        and a.b.pick4.sTitle == "Model 3 #4" and a.b.pick5.sTitle == "Model 3 #5",
        "F5: duplicate labels carry phone pairing slot (#1/#3, #4/#5) matching KeysUI unpair order; unique paint unchanged")
    local f5pA, f5pB = multiPhone({ 9101 }), multiPhone({ 9103, 9102 })
    App.seen[9102].skin = 4
    myInv = container(f5pA, f5pB)
    a = App.open(0, { keyId = 9101 })
    a:setPage("cars")
    check(a.b.pick1.sTitle:sub(-5) == " #1.1" and a.b.pick2.sTitle:sub(-5) == " #2.1"
        and a.b.pick3.sTitle:sub(-5) == " #2.2" and a.b.pick2.pick.key == 9103,
        "same paint on two phones: list numbers match the removal menu's phone and pairing slot")
    local leaked = false
    for i = 1, 2 do
        local row = a.b["pick" .. i]
        local txtAll = (row.sTitle or "") .. " " .. (row.sSub or "")
        for _, kid in ipairs({ "9101", "9102", "9103", "9104", "9105" }) do
            if txtAll:find(kid, 1, true) then leaked = true end
        end
    end
    check(not leaked, "F5: car list never exposes raw keyId")
    ok, why = textInside()
    check(ok, "F5 car list: text inside (" .. why .. ")")
    myInv = savedInvF5
    for k, val in pairs(savedSeen) do App.seen[k] = val end
    for _, k in ipairs({ 9101, 9102, 9103, 9104, 9105 }) do if savedSeen[k] == nil then App.seen[k] = nil end end
    a = App.open(0, { keyId = 9001 })
    a:setPage("home")
    state()
end)()

-- redraw allocates nothing
;(function()
    recording = false
    collectgarbage("collect"); collectgarbage("stop")
    a:prerender(); a:render()
    local kb = collectgarbage("count")
    for _ = 1, 200 do a:prerender(); a:render() end
    local grew = collectgarbage("count") - kb
    collectgarbage("restart")
    check(grew < 1, "home: 200 redraws allocate nothing (" .. string.format("%.2f", grew) .. " KB)")
    a:setPage("controls")
    collectgarbage("collect"); collectgarbage("stop")
    a:prerender(); a:render()
    local kbc = collectgarbage("count")
    for _ = 1, 200 do a:prerender(); a:render() end
    local grewc = collectgarbage("count") - kbc
    collectgarbage("restart")
    check(grewc < 1, "controls: 200 redraws allocate nothing (" .. string.format("%.2f", grewc) .. " KB)")
    recording = true
end)()
a:close()
getSpecificPlayer = realSpecific
H.side(false, true)

-- ------------------------------------------------------------------ restore (later tests use their own fakes)
Events.OnSpawnVehicleEnd.Remove(R.onLoad)
T.Remote = nil
getWorld, playServerSound = savedWorld, savedSound
for k, n in pairs(statsBefore) do S.stats[k] = n end
F.done()
-- the app's door swings above: a closing one keeps its shell bit until the clip ends (Liftgate.syncShell's one-shot
-- OnTick, on the clip clock); let them end so no OnTick is left for the next file
H.setMultiplier(40)
for _ = 1, 20 do H.fire("OnTick") end
H.setMultiplier(1)
