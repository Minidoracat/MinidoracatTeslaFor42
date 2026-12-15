-- Cybertruck Powershare (plan 4: hidden vanilla generator) and the bed outlet (4.4): the state machine, fuel <-> kWh
-- booking, conservation when another Tesla charges, the 11.5 / 9.6 kW caps, the discharge limit, the 30-day fuel cap,
-- unplugging, another generator, GFC 0, the switches' rules, the tailgate.
local check, near = H.check, H.near
H.side(false, true)

local saved = { getCell = getCell, getWorld = getWorld, instanceItem = instanceItem, IsoGenerator = IsoGenerator,
    getOnlinePlayers = getOnlinePlayers, getSpecificPlayer = getSpecificPlayer, getSandboxOptions = getSandboxOptions }
local savedWearMul = SandboxVars.MinidoracatTesla.BatteryWearMultiplier
SandboxVars.MinidoracatTesla.BatteryWearMultiplier = 0 -- keep 123 / 78.4 kWh exact for float32 limit arithmetic; wear is tested in test_battery_wear.lua

local T, B, C -- set once Powershare is loaded (the fakes below read the clock)

-- ---- world fakes: squares (room = indoors), generators (vanilla IsoGenerator's surface), the cell ----
local squares, removed = {}, {}
local function key(x, y, z) return x .. "," .. y .. "," .. z end
local function list(t) return { size = function() return #t end, get = function(_, i) return t[i + 1] end } end
local gens = {} -- every running generator (haveElectricity: in one's range)
local function square(x, y, z, o)
    o = o or {}
    local sq = { x = x, y = y, z = z or 0, room = o.room, special = {}, building = o.room and {} or nil }
    function sq:getX() return self.x end
    function sq:getY() return self.y end
    function sq:getZ() return self.z end
    function sq:getRoom() return self.room end
    function sq:getBuilding() return self.building end
    function sq:isOutside() return self.room == nil end
    function sq:isNoPower() return false end
    function sq:hasGridPower() return T.hours() < C.gridOffHour() end
    function sq:haveElectricity()
        for _, g in ipairs(gens) do
            local dx, dy = g.sq.x - self.x, g.sq.y - self.y
            if g.on and dx * dx + dy * dy <= 400 then return true end
        end
        return false
    end
    function sq:getGenerator() return self.special[1] end
    function sq:getSpecialObjects() return list(self.special) end
    function sq:getAdjacentSquare() return nil end
    function sq:getVehicleContainer() return nil end
    function sq:transmitRemoveItemFromSquare(obj)
        for i = #self.special, 1, -1 do if self.special[i] == obj then table.remove(self.special, i) end end
        for i = #gens, 1, -1 do if gens[i] == obj then table.remove(gens, i) end end
        removed[#removed + 1] = obj
    end
    squares[key(x, y, z or 0)] = sq
    return sq
end
local function sqAt(x, y, z) return squares[key(x, y, z)] end
local cell = { getGridSquare = function(_, x, y, z) return sqAt(x, y, z) end }
getCell = function() return cell end
getWorld = function() return { getCell = function() return cell end } end
getSandboxOptions = function() return { getTimeSinceApo = function() return 1 end } end
local LOAD = 0.02 -- the house's vanilla load units (IsoGenerator base 0.02; tests raise it)
local function newGen(sq, sprite)
    local g = { sq = sq, fuel = 0, on = false, cond = 100, sprite = sprite, _class = "IsoGenerator", syncs = 0 }
    function g:getSquare() return self.sq end
    function g:getSprite() local n = self.sprite; return { getName = function() return n end } end
    function g:isActivated() return self.on end
    function g:setActivated(b) self.on = b end
    function g:getFuel() return self.fuel end
    function g:setFuel(f) self.fuel = math.max(0, math.min(f, 10)); self.syncs = self.syncs + 1 end
    function g:getTotalPowerUsing() return LOAD * (SandboxVars.GeneratorFuelConsumption or 0.1) end -- L/h (:732-734)
    function g:getCondition() return self.cond end
    function g:setCondition(c) self.cond = c end
    function g:setConnected(b) self.connected = b end
    function g:isConnected() return self.connected == true end
    sq.special[#sq.special + 1] = g
    gens[#gens + 1] = g
    return g
end
IsoGenerator = { new = function(item, _, sq) return newGen(sq, item.sprite) end }
instanceItem = function(t)
    if t ~= "Base.MinidoracatTesla_Powershare" then return nil end
    local md = {}
    return { sprite = "minidoracat_tesla_01_12", getModData = function() return md end }
end
local online = {}
getOnlinePlayers = function() return list(online) end
getSpecificPlayer = function() return nil end

local ticks0, mins0 = H.count("OnTick"), H.count("EveryOneMinute")
require "MinidoracatTesla/Powershare"
T, B, C = MinidoracatTesla, MinidoracatTesla.Battery, MinidoracatTesla.Charge
local PS = T.Powershare
local SYS = SMinidoracatTeslaChargerSystem.instance
for _, o in pairs(SYS.objs) do C.unschedule(o) end -- test_charging's chargers: not in this world
SYS.objs = {}
SandboxVars.ElecShutModifier = 14 -- the grid ends at world hour 336 (Charging.lua C.gridOffHour)
SandboxVars.GeneratorFuelConsumption = 0.1
local r0 = T.GEN_FUEL_PER_KWH * 0.1

local function charger(x, y, sprite, o)
    local sq = sqAt(x, y, 0) or square(x, y, 0, o)
    local iso = { sq = sq, sprite = sprite }
    function iso:getSquare() return self.sq end
    function iso:getSprite() local n = self.sprite; return { getName = function() return n end } end
    function iso:setSpriteFromName(n) self.sprite = n end
    function iso:transmitUpdatedSpriteToClients() end
    local lo = SMinidoracatTeslaCharger:new(SYS, { gx_ = x, gy_ = y, gz_ = 0 })
    lo:stateFromIsoObject(iso)
    lo.iso = iso
    SYS.objs[key(x, y, 0)] = lo
    return lo, iso
end
local WALL, MOBILE = "minidoracat_tesla_01_0", "minidoracat_tesla_01_8"

-- a car at (x, y) (charge port there too); Cybertruck: the 123 kWh pack, a tailgate, the bed area 2 tiles behind
local nextKey = 500
local function car(script, kwh, x, y)
    local ct = script == "Base.MinidoracatTesla_Cybertruck"
    nextKey = nextKey + 1
    local v = H.vehicle({ script = script, x = x, y = y, pack = ct and "Base.MinidoracatTesla_CybertruckBattery" or nil })
    v._class = "BaseVehicle"
    v.keyId = nextKey
    local part = v.parts.GasTank
    if ct then part.item.maxCap = 123 end
    part:setContainerContentAmount(kwh)
    function v:getAttachmentWorldPos(_, out) out._x, out._y = self.x, self.y; return out end
    function v:getSquare() return sqAt(math.floor(self.x), math.floor(self.y), 0) or square(math.floor(self.x), math.floor(self.y), 0) end
    function v:getAreaCenter(area)
        if area ~= "TruckBed" then return nil end
        local cx, cy = self.x, self.y + 3
        return { getX = function() return cx end, getY = function() return cy end }
    end
    function v:getScript() return { getCarModelName = function() return script:sub(6) end, getName = function() return script:sub(6) end } end
    function v:areAllDoorsLocked() return false end
    function v:transmitPartDoor() end
    v.gateOpen = false
    local gate = { id = "TrunkDoor", item = {}, md = {} }
    function gate:getId() return self.id end
    function gate:getInventoryItem() return self.item end
    function gate:getVehicle() return v end
    function gate:getDoor()
        return { isOpen = function() return v.gateOpen end, setOpen = function(_, b) v.gateOpen = b end,
            isLocked = function() return false end, isLockBroken = function() return false end }
    end
    v.parts.TrunkDoor = gate
    return v
end
local CT, MY = "Base.MinidoracatTesla_Cybertruck", "Base.MinidoracatTesla_ModelY"
local owner = H.player({ name = "own", x = 300, y = 300 })
local function keyFor(v) owner.keys[v:getKeyId()] = true end
local function plug(v, lo) owner.x, owner.y = lo.x, lo.y; C.plug(owner, v, lo.iso) end -- standing at the charger
local function unplug(v) owner.x, owner.y = v.x, v.y; C.unplug(owner, v) end
local function md(v) return B.part(v):getModData() end
local function gen(v) local ps = md(v).ps; return ps and ps.gx and sqAt(ps.gx, ps.gy, ps.gz):getGenerator() end
local floorKwh = 123 * 0.2

H.section("Powershare: off -> armed on the grid -> backup at the shut-off (plan 4 state machine)")
H.setHours(335)
local wo = charger(300, 300, WALL, { room = {} })
local ct = car(CT, 50, 302.5, 302.5)
keyFor(ct)
plug(ct, wo)
check(T.psState(B.part(ct)) == "off" and md(ct).chg.power == "grid", "plugged on the grid, Powershare off")
check(PS.set(owner, ct, "ps", true) == nil and T.psState(B.part(ct)) == "armed" and md(ct).ps.by == "own",
    "switched on: armed (the grid is up), the owner recorded")
check(#gens == 0, "armed: no generator in the world")
local ctBefore = B.kwh(B.part(ct))
H.setHours(336.5)
C.settle(wo, H.hours())
local g = gen(ct)
check(T.psState(B.part(ct)) == "backup" and g ~= nil and g.on and g.connected, "past the shut-off: backup, a running generator")
check(g and g.sq.x == 302 and g.sq.y == 302 and T.isPowershare(g), "on the car's (outdoor) square, our sprite")
check(md(ct).chg.paused == "nopower" and md(ct).chg.power == nil, "its own charging pauses: it never charges itself")
local avail = B.kwh(B.part(ct)) - floorKwh
check(near(g.fuel, math.min(10, avail * r0, 0.02 * 0.1 * 720), 1e-6) and near(md(ct).ps.fuelSet, g.fuel, 1e-9),
    "fuel = min(10 L, kWh above the limit x r0, 720 h of the load): " .. string.format("%.3f", g.fuel))
check(near(B.kwh(B.part(ct)), ctBefore + 11.5, 1e-6), "the grid hour before the shut-off charged it (11.5), the half hour after nothing")

H.section("Powershare: the house's use is booked by the server's clock x load, never the generator's fuel")
local HOUSE = 0.02 * 0.1 / r0 -- kWh an hour at the base load (0.0157)
local k0 = B.kwh(B.part(ct))
g.fuel = 0 -- a client wrote it (SyncIsoObject: GameServer.java:2969-2980, IsoGenerator.java:607-614)
H.setHours(337)
C.settle(wo, H.hours())
check(near(k0 - B.kwh(B.part(ct)), 0.5 * HOUSE, 1e-6),
    string.format("a client set the fuel to 0: 0.5 h x load booked (%.4f kWh), not the 1.44 L it was given", 0.5 * HOUSE))
check(near(g.fuel, md(ct).ps.fuelSet, 1e-9) and g.fuel > 0, "filled again")
k0 = B.kwh(B.part(ct))
g.fuel, g.connected, g.cond, g.on = 10, false, 5, false -- a client: full tank, unplugged, worn, off
H.setHours(337.5)
C.settle(wo, H.hours())
check(near(k0 - B.kwh(B.part(ct)), 0.5 * HOUSE, 1e-6), "a client set it to 10 L: still 0.5 h x load, nothing given back")
check(g.connected and g.on and g.cond == 100 and near(g.fuel, md(ct).ps.fuelSet, 1e-9),
    "the settle puts back connected, activated, condition and its own fuel")
H.section("Powershare: vanilla's take / plug / smash on ours are refused on the server")
local thief = H.player({ name = "mal2", x = 302, y = 302 })
local function act(cls, field, obj) local a = setmetatable({ character = thief, [field] = obj }, { __index = cls }); return a:complete(), a.done end
local r, done = act(ISTakeGenerator, "generator", g)
check(r == false and not done, "ISTakeGenerator on ours: refused, no hidden item handed out")
r, done = act(ISPlugGenerator, "generator", g)
check(r == false and not done, "ISPlugGenerator (unplug) on ours: refused")
local sw = setmetatable({ character = thief, generator = g, activate = false }, { __index = ISActivateGenerator })
check(sw:complete() == false and not sw.done and g.on, "ISActivateGenerator (switch off) on ours: refused, still running")
r, done = act(ISDestroyStuffAction, "item", g)
check(r == false and not done and gen(ct) == g, "ISDestroyStuffAction (sledgehammer) on ours: refused, still there")
thief.buildCheat = true -- an admin clearing an orphan
thief.num = 1
r, done = act(ISDestroyStuffAction, "item", g)
thief.num = 0
check(r == false and not done and gen(ct) == g, "a split-screen build cheat cannot remove a Powershare generator")
r, done = act(ISDestroyStuffAction, "item", g)
check(r == true and done, "build cheat (isBuildCheat): the sledgehammer is vanilla's")
r, done = act(ISTakeGenerator, "generator", g)
check(r == false and not done, "build cheat: taking it is still refused (the hidden item)")
thief.buildCheat = nil
local plain = newGen(square(290, 290, 0), "appliances_misc_01_0")
r, done = act(ISTakeGenerator, "generator", plain)
check(r == true and done, "a vanilla generator: vanilla's action as usual")
for i = #gens, 1, -1 do if gens[i] == plain then table.remove(gens, i) end end
k0 = B.kwh(B.part(ct))
g.sq:transmitRemoveItemFromSquare(g) -- gone some other way (burnt down)
H.setHours(338)
C.settle(wo, H.hours())
check(near(B.kwh(B.part(ct)), k0, 1e-9), "its generator gone: nothing more booked for it")
g = gen(ct)
check(g ~= nil and T.psState(B.part(ct)) == "backup", "a new one in its place")

H.section("Powershare: another Tesla charges from it, kWh for kWh, 11.5 kW at most together")
local w2 = charger(310, 300, WALL, { room = {} })
local my = car(MY, 20, 311.5, 302.5)
keyFor(my)
H.sent = {}
plug(my, w2)
check(md(my).chg.src == "powershare" and near(md(my).chg.kw, 11.5, 1e-9), "Model Y on a Wall Connector in range: powershare, 11.5 kW")
local ctK, myK = B.kwh(B.part(ct)), B.kwh(B.part(my))
H.setHours(339)
C.settle(w2, H.hours())
local gotMy, lostCt = B.kwh(B.part(my)) - myK, ctK - B.kwh(B.part(ct))
check(near(gotMy, 11.5, 1e-6) and near(lostCt, 11.5 + HOUSE, 1e-6),
    string.format("1 h: Model Y +%.3f, Cybertruck -%.3f (and the house's hour)", gotMy, lostCt))
local m3 = car("Base.MinidoracatTesla_Model3", 20, 321.5, 302.5)
keyFor(m3)
local w3 = charger(320, 300, MOBILE, { room = {} })
plug(m3, w3)
check(md(m3).chg.paused == "nopower" and md(m3).chg.power == "powershare" and md(m3).chg.kw == 0
    and md(m3).chg.sup == ct:getKeyId(), "a second car while the first takes all 11.5 kW: no share, still runs on it (power kept)")
local appKw = function() return md(ct).ps.house + C.drawnKw(ct) end -- Remote.lua psKw
check(near(appKw(), HOUSE + 11.5, 1e-6), "app: the house plus the 11.5 kW the cars take")
B.set(my, B.part(my), 78.4 * 0.9) -- the Model Y full
C.settle(w2, H.hours())
check(md(my).chg.paused == "full" and md(my).chg.power == "powershare" and md(my).chg.kw == 0 and near(appKw(), HOUSE, 1e-6),
    "Model Y full: it still runs on the truck (power kept), its share back, the app shows the house only")
C.settle(w3, H.hours())
check(md(m3).chg.src == "powershare" and near(md(m3).chg.kw, 7.6, 1e-9), "the Model 3 takes the freed share (7.6)")
ctK = B.kwh(B.part(ct))
md(my).chg.fed = 0.3 -- the full Model Y's own loads meanwhile (Battery.draw)
C.settle(w2, H.hours())
check(near(ctK - B.kwh(B.part(ct)), 0.3, 1e-9), "its own loads paid by the truck (chg.fed)")
unplug(m3)
-- a Supercharger in its generator's range (gas pump rule: on the wiring outdoors) takes the share, not its 250 kW
local scLo = charger(300, 312, "minidoracat_tesla_01_16")
local scv = car(MY, 20, 300.5, 314.5)
keyFor(scv)
plug(scv, scLo)
check(md(scv).chg.src == "powershare" and near(md(scv).chg.kw, 11.5, 1e-9) and md(scv).chg.peak == 250
    and near(B.chargeKwAt(md(scv).chg, 78.4, 20), 11.5, 1e-9), "a Model Y on a Supercharger fed by Powershare: the 11.5 kW share caps the 250 kW curve")
unplug(scv)
C.unschedule(scLo)
B.set(my, B.part(my), 20)
C.settle(w2, H.hours())

H.section("Powershare: the discharge limit stops it and tells the owner")
B.set(ct, B.part(ct), floorKwh + 2)
PS.touch(ct) -- the pack moved: refill caps the fuel
myK = B.kwh(B.part(my))
H.setHours(340)
C.settle(w2, H.hours())
check(near(B.kwh(B.part(my)) - myK, 2 - HOUSE, 1e-6) and near(B.kwh(B.part(ct)), floorKwh, 1e-9),
    "the house's last hour is booked first, the Model Y gets the rest above the limit, the limit holds exactly")
C.settle(wo, H.hours())
check(T.psState(B.part(ct)) == "stopped" and gen(ct) == nil and #gens == 0, "stopped: the generator is gone")
check(removed[#removed] == g and not g.on, "switched off before the removal packet (chunk positions cleared)")
local inbox = T.Store.get("inbox").own
check(inbox and inbox[#inbox].what == "powershare" and inbox[#inbox].pct == 20, "offline owner: the stop waits in the inbox (20%)")
check(md(my).chg.paused == "nopower", "the Model Y sees no power after the stop")

H.section("Powershare: lower the limit -> backup again; another generator -> standby, charging as usual")
check(PS.set(owner, ct, "floor", nil, 3) == nil and md(ct).ps.floor == 5, "limit clamps to 5 %")
check(T.psState(B.part(ct)) == "backup" and gen(ct) ~= nil, "5 %: above it again, backup")
check(PS.set(owner, ct, "floor", nil, 95) == nil and md(ct).ps.floor == 90 and T.psState(B.part(ct)) == "stopped",
    "90 %: clamped, below it, stopped")
PS.set(owner, ct, "floor", nil, 20)
B.set(ct, B.part(ct), 100)
C.settle(wo, H.hours())
check(T.psState(B.part(ct)) == "backup", "charged back above: backup")
local other = newGen(square(305, 310, 0), "appliances_misc_01_0")
other.on, other.fuel = true, 10
C.settle(wo, H.hours())
check(T.psState(B.part(ct)) == "armed" and gen(ct) == nil, "another running generator: standby, ours removed")
check(md(ct).chg.src == "generator" and md(ct).chg.paused == nil, "and the Cybertruck charges from it as usual")
check(md(my).chg.src == "generator", "the Model Y moved to that generator too")
other.on = false
for i = #gens, 1, -1 do if gens[i] == other then table.remove(gens, i) end end
C.settle(wo, H.hours())
check(T.psState(B.part(ct)) == "backup", "that generator off: backup again")

H.section("Powershare with LG Extended Electricity (issue #4): filed with LG, no swap with a generator lighting nothing here")
do
local range0, calls = SandboxVars.GeneratorTileRange, {}
SandboxVars.GeneratorTileRange = 1 -- LG's range takeover
LGEE = {
    getOption = function(n) return n == "Enabled" end,
    eachKnownGenerator = function(visit)
        for _, x in ipairs(gens) do visit(nil, { x = x.sq.x, y = x.sq.y, z = x.sq.z }) end
    end,
    generatorRange = function() return 20 end,
    generatorVertical = function() return 1 end,
    reaches = function(px, py, pz, x, y, z, r2, v) return math.abs(z - pz) <= v and (x - px) ^ 2 + (y - py) ^ 2 <= r2 end,
    isExtended = function() return false end,
    buildingReached = function() return false end,
    isForeignGenerator = function() return false end,
    noticeGenerator = function(x) calls[#calls + 1] = x end,
    rebuild = function() calls[#calls + 1] = "rebuild" end,
    vesselFeeds = function() return true end,
}
H.fire("OnInitGlobalModData")
local far = newGen(square(360, 300, 0), "appliances_misc_01_0") -- 60 tiles off: runs, its circle misses the house
far.on, far.fuel = true, 10
unplug(ct)
check(calls[#calls] == "rebuild", "unplugged: ours removed, LG rebuilt without it")
plug(ct, wo)
C.settle(wo, H.hours())
local g2 = gen(ct)
check(T.psState(B.part(ct)) == "backup" and g2 and calls[#calls - 1] == g2 and calls[#calls] == "rebuild",
    "switched on by code: filed with LG (noticeGenerator, rebuild), as its hook does for vanilla's switch")
local h0 = H.hours()
for _ = 1, 3 do H.setHours(H.hours() + 0.01); C.settle(wo, H.hours()) end
H.setHours(h0) -- the bed outlet section below books from this hour
check(T.psState(B.part(ct)) == "backup" and gen(ct) == g2 and far.fuel == 10,
    "a running generator whose circle misses the house: no other power, backup stays, its fuel untouched")
check(LGEE.vesselFeeds({}, { generator = g2 }) == false and LGEE.vesselFeeds({}, { generator = far }) == true,
    "LG's fuel line never feeds ours; other generators as before")
far.on = false
for i = #gens, 1, -1 do if gens[i] == far then table.remove(gens, i) end end
LGEE = nil
SandboxVars.GeneratorTileRange = range0
end

H.section("Powershare: unplugging stops it; off stays off")
unplug(ct)
check(T.psState(B.part(ct)) == "armed" and gen(ct) == nil and #gens == 0, "unplugged: armed, the generator gone")
check(PS.set(owner, ct, "ps", false) == nil and T.psState(B.part(ct)) == "off", "switched off")
plug(ct, wo)
check(T.psState(B.part(ct)) == "off" and #gens == 0, "plugged in again while off: nothing")

H.section("Powershare: the 30-day fuel cap and GFC 0")
PS.set(owner, ct, "ps", true)
g = gen(ct)
B.set(ct, B.part(ct), 123) -- full: the kWh above the limit are no cap here
LOAD = 0.15 -- a fridge + freezer
PS.touch(ct)
check(near(g.fuel, 0.02 * 0.1 * 720, 1e-6), "load 0.15: the cap is 720 h of the generator's own 0.02 (1.44 L), not of the house")
LOAD = 0.05
PS.touch(ct)
check(near(g.fuel, 1.44, 1e-6), "load 0.05: still 1.44 L (the house's load may drop to 0.02 once the mod is gone)")
LOAD = 0.02
SandboxVars.GeneratorFuelConsumption = 0
k0 = B.kwh(B.part(ct))
g.fuel = 4
PS.touch(ct)
check(g.fuel == 10 and B.kwh(B.part(ct)) == k0, "GFC 0: a full tank, nothing booked (vanilla's free generators)")
SandboxVars.GeneratorFuelConsumption = 0.1
PS.touch(ct)
unplug(my)

H.section("Powershare / outlet: who may (the cable rule), which car")
local stranger = H.player({ name = "mal", x = 300, y = 300 })
stranger.getInventory = function() -- no key, card or phone key (Keys.lua K.card)
    return { haveThisKeyId = function() return nil end, getFirstTypeEvalArgRecurse = function() return nil end }
end
ct.locked = true
check(PS.set(stranger, ct, "ps", false) == "CAR_LOCKED" and T.psState(B.part(ct)) == "backup", "a stranger, locked car: CAR_LOCKED, unchanged")
check(PS.set(stranger, ct, "floor", nil, 50) == "CAR_LOCKED" and md(ct).ps.floor == 20, "nor the limit")
check(PS.set(stranger, ct, "outlet", true) == "CAR_LOCKED" and md(ct).outlet == nil, "nor the outlet")
ct.locked = false
check(PS.set(owner, my, "ps", true) == "NO_POWERSHARE" and md(my).ps == nil, "a Model Y: NO_POWERSHARE")
check(PS.set(owner, my, "outlet", true) == "NO_OUTLET" and md(my).outlet == nil, "a Model Y: NO_OUTLET")
check(PS.set(owner, ct, "floor", nil, "x") == "BAD_VALUE" and PS.set(owner, ct, "floor", nil, 0 / 0) == "BAD_VALUE", "a bad limit: BAD_VALUE")
H.sent = {}
ct.locked = true
stranger.x, stranger.y = 303, 303
H.fire("OnClientCommand", "MinidoracatTesla", "psOff", stranger, { vid = ct:getId() })
check(T.psState(B.part(ct)) == "backup" and H.sent[1] and H.sent[1].args.reason == "CAR_LOCKED",
    "psOff command from a stranger next to the locked car: deny CAR_LOCKED")
H.fire("OnClientCommand", "MinidoracatTesla", "psOff", owner, { vid = ct:getId() })
check(T.psState(B.part(ct)) == "off", "psOff command from the key holder: off")
H.fire("OnClientCommand", "MinidoracatTesla", "psOn", owner, { vid = ct:getId() })
check(T.psState(B.part(ct)) == "backup", "psOn command: backup again")
ct.locked = false

H.section("bed outlet: a Mobile Connector by the bed charges another Tesla from the pack")
unplug(ct)
PS.set(owner, ct, "ps", false)
ct.x, ct.y = 400.5, 400.5 -- bed area centre (400.5, 403.5)
local bedMc = charger(401, 404, MOBILE) -- outdoors, no generator
local y2 = car(MY, 30, 402.5, 405.5)
keyFor(y2)
plug(y2, bedMc)
check(md(y2).chg.paused == "nopower", "outlet off: no power")
check(PS.set(owner, ct, "outlet", true) == nil and md(ct).outlet == true and T.OutletCars[ct:getId()] == ct:getKeyId(),
    "outlet on: the server lists the car")
check(md(y2).chg.paused == "nopower", "tailgate up: still none")
ISOpenVehicleDoor.complete({ vehicle = ct, part = ct.parts.TrunkDoor })
check(ct.gateOpen and md(y2).chg.src == "outlet" and near(md(y2).chg.kw, 7.6, 1e-9),
    "tailgate down (by hand): the Mobile Connector has power at once, 7.6 kW")
ctK, myK = B.kwh(B.part(ct)), B.kwh(B.part(y2))
H.setHours(341)
C.settle(bedMc, H.hours())
gotMy, lostCt = B.kwh(B.part(y2)) - myK, ctK - B.kwh(B.part(ct))
check(near(gotMy, 7.6, 1e-6) and near(lostCt, 7.6, 1e-6), string.format("1 h: Model Y +%.3f, Cybertruck -%.3f", gotMy, lostCt))
local y3 = car(MY, 30, 399.5, 405.5)
keyFor(y3)
local bedMc2 = charger(399, 403, MOBILE)
plug(y3, bedMc2)
check(near(md(y3).chg.kw, 9.6 - 7.6, 1e-9), "a second Mobile Connector: what is left of 9.6 kW (2.0)")
unplug(y3)
local farMc = charger(404, 407, MOBILE) -- 3.5 tiles from the bed centre
check(T.bedOutlet("MobileConnector", 404, 407, 0) == nil and T.bedOutlet("MobileConnector", 402, 405, 0) == ct,
    "Chebyshev 2 tiles from the bed area: in; 3 out")
check(T.bedOutlet("WallConnector", 401, 404, 0) == nil, "a Wall Connector never plugs into the outlet")
check(T.bedOutlet("MobileConnector", 401, 404, 0, ct) == nil, "never the truck's own outlet")
myK, ctK = B.kwh(B.part(y2)), B.kwh(B.part(ct))
H.setHours(341.5)
T.Liftgate.swing(ct, ct.parts.TrunkDoor, false, "own") -- the dashboard / app close
check(near(B.kwh(B.part(y2)) - myK, 3.8, 1e-6) and near(ctK - B.kwh(B.part(ct)), 3.8, 1e-6),
    "tailgate up (dashboard): the half hour before it is booked first (3.8 each way)")
check(md(y2).chg.paused == "nopower", "and the Mobile Connector has no power after it")
T.Liftgate.swing(ct, ct.parts.TrunkDoor, true, "own")
check(md(y2).chg.src == "outlet", "down again: power")
H.setHours(342)
myK = B.kwh(B.part(y2))
check(PS.set(owner, ct, "outlet", false) == nil and md(ct).outlet == nil and T.OutletCars[ct:getId()] == nil,
    "outlet off: off the list")
check(near(B.kwh(B.part(y2)) - myK, 3.8, 1e-6) and md(y2).chg.paused == "nopower", "booked up to the switch, then none")
PS.set(owner, ct, "outlet", true)
local wct = charger(398, 398, WALL, { room = {} })
myK = B.kwh(B.part(y2))
H.setHours(342.5)
plug(ct, wct)
check(near(B.kwh(B.part(y2)) - myK, 3.8, 1e-6) and md(y2).chg.paused == "nopower", "the truck plugged in: the outlet stops (p.200)")
unplug(ct)
check(md(y2).chg.src == "outlet", "unplugged: it supplies again")
B.set(ct, B.part(ct), floorKwh + 1)
H.setHours(343)
C.settle(bedMc, H.hours())
check(near(B.kwh(B.part(ct)), floorKwh, 1e-6) and md(y2).chg.paused == "nopower", "down to the 20 % limit, then none")
check(md(y2).chg.hold == nil and md(y2).chg.last == 343, "the truck at its limit is loaded: no wait, booked (to the limit) and moved on")
myK, ctK = B.kwh(B.part(y2)), B.kwh(B.part(ct))
H.setHours(343.25)
PS.set(owner, ct, "floor", nil, 10)
check(near(B.kwh(B.part(y2)), myK, 1e-9) and near(B.kwh(B.part(ct)), ctK, 1e-9) and md(y2).chg.src == "outlet",
    "limit lowered after it stopped: nothing booked for the quarter hour it had none, the outlet from now on")
PS.set(owner, ct, "floor", nil, 20)
check(md(y2).chg.paused == "nopower", "limit back to 20 %: none again")
-- the engine keeps the pack as a float: 20 % of 123 reads back 24.6000004, 3.8e-7 above the limit (T.KWH_EPS)
do
local ctPart = B.part(ct)
ctPart.float32 = true
B.set(ct, ctPart, floorKwh + 1)
md(y2).chg.paused = nil
C.settle(bedMc, H.hours())
H.setHours(343.4)
C.settle(bedMc, H.hours())
check(B.kwh(ctPart) > floorKwh and B.kwh(ctPart) - floorKwh < 1e-5 and PS.avail(ct) == 0 and T.outletWhy(ct, ctPart) == "Floor"
    and md(y2).chg.paused == "nopower" and md(y2).chg.src == nil,
    string.format("float pack at the limit (%.7f, %.1e above): nothing left, the outlet says Floor, the car nopower",
        B.kwh(ctPart), B.kwh(ctPart) - floorKwh))
ctPart.float32 = nil
end

H.section("bed outlet: no retroactive stretch, shares given back, the limit, a truck loading late")
B.set(ct, B.part(ct), 100) -- above the limit again; nothing settles the Model Y now
myK = B.kwh(B.part(y2))
H.setHours(343.5)
C.settle(bedMc, H.hours())
check(near(B.kwh(B.part(y2)), myK, 1e-9) and md(y2).chg.src == "outlet",
    "power came back unseen: the half hour it had none books nothing, the outlet from now on")
plug(y3, bedMc2)
check(near(md(y3).chg.kw, 2.0, 1e-9), "second car: 2.0 kW left")
local lim = 78.4 * 0.9
B.set(y2, B.part(y2), lim - 1)
local y3K = B.kwh(B.part(y3))
H.setHours(344)
C.settle(bedMc, H.hours())
check(md(y2).chg.paused == "full" and near(T.Charge.drawnKw(ct), 2.0, 1e-9), "first car full: it holds 0 kW (drawnKw 2.0)")
C.settle(bedMc2, H.hours())
check(near(B.kwh(B.part(y3)) - y3K, 1.0, 1e-6) and near(md(y3).chg.kw, 7.6, 1e-9),
    "second car: the half hour run at its 2.0 kW share (1.0 kWh), the freed share (7.6) from now on")
y3K = B.kwh(B.part(y3))
H.setHours(344.5)
C.settle(bedMc2, H.hours())
check(near(B.kwh(B.part(y3)) - y3K, 3.8, 1e-6), "next half hour at 7.6 kW")
B.set(ct, B.part(ct), floorKwh + 1)
y3K = B.kwh(B.part(y3))
H.setHours(345)
check(PS.set(owner, ct, "floor", nil, 10) == nil, "limit lowered to 10 %")
check(near(B.kwh(B.part(y3)) - y3K, 1.0, 1e-6), "the stretch before it booked at the old 20 % limit (1 kWh above it)")
B.set(ct, B.part(ct), 100)
C.settle(bedMc2, H.hours())
y3K = B.kwh(B.part(y3))
local last0 = md(y3).chg.last
local function hideCt() T.OutletCars[ct:getId()] = nil; H.removeVehicle(ct) end -- the truck's cell not loaded
local function showCt() H.addVehicle(ct); T.OutletCars[ct:getId()] = ct:getKeyId() end
hideCt()
H.setHours(346)
C.relink(y3)
local hold0 = md(y3).chg.hold
check(near(B.kwh(B.part(y3)), y3K, 1e-9) and md(y3).chg.last == last0 and md(y3).chg.power == "outlet"
    and near(hold0, 346 + C.RETRY_H, 1e-9), "the car loads before the truck that fed it: nothing booked, the record kept, wait until 10 min on")
H.setHours(346.05)
C.settleCar(y3) -- the app / the charge card asking meanwhile
check(near(B.kwh(B.part(y3)), y3K, 1e-9) and md(y3).chg.last == last0 and md(y3).chg.hold == hold0
    and near(C.drawnKw(ct), 7.6, 1e-9), "a settle during the wait (the app): no change, the wait and the share kept")
showCt()
H.setHours(346 + 1 / 6)
C.settle(bedMc2, H.hours())
check(near(B.kwh(B.part(y3)) - y3K, 7.6 * (H.hours() - last0), 1e-6) and md(y3).chg.hold == nil, "the truck back: the whole stretch away booked")
y3K = B.kwh(B.part(y3))
hideCt()
H.setHours(347)
C.relink(y3)
H.setHours(347 + 1 / 6)
C.settle(bedMc2, H.hours())
check(near(B.kwh(B.part(y3)), y3K, 1e-9) and md(y3).chg.paused == "nopower" and md(y3).chg.sup == nil,
    "the truck still away past the wait: nothing, as usual")
showCt()
C.settle(bedMc2, H.hours()) -- on the outlet again
y3K, last0 = B.kwh(B.part(y3)), md(y3).chg.last
hideCt() -- the player walks off: the truck's cell unloads first
H.setHours(348)
C.settle(bedMc2, H.hours())
check(near(B.kwh(B.part(y3)), y3K, 1e-9) and md(y3).chg.last == last0 and md(y3).chg.power == "outlet",
    "the truck unloaded first, the car's own settle meanwhile: it waits too (nothing booked, record kept)")
showCt()
H.setHours(348.1)
ctK = B.kwh(B.part(ct))
PS.set(owner, ct, "outlet", false) -- back and switched off at once
check(near(B.kwh(B.part(y3)) - y3K, 7.6 * (348.1 - last0), 1e-6) and near(ctK - B.kwh(B.part(ct)), 7.6 * (348.1 - last0), 1e-6)
    and md(y3).chg.paused == "nopower", "the truck back, its outlet switched off at once: the stretch away booked first, then none")
PS.set(owner, ct, "outlet", true)
y3K, last0 = B.kwh(B.part(y3)), md(y3).chg.last
hideCt()
H.setHours(349)
C.settle(bedMc2, H.hours())
showCt()
H.setHours(350)
C.relink(y3)
check(near(B.kwh(B.part(y3)) - y3K, 7.6 * (350 - last0), 1e-6), "both back: the whole stretch away booked")

H.section("bed outlet: a car unloaded meanwhile comes back within what is left of the 9.6 kW")
B.set(y3, B.part(y3), 30) -- room to charge in the sections below
y3K = B.kwh(B.part(y3))
H.removeVehicle(y3) -- its cell unloads; its charger's settle finds no car and drops its share
C.settle(bedMc2, H.hours())
B.set(y2, B.part(y2), 30)
C.settle(bedMc, H.hours())
check(near(md(y2).chg.kw, 7.6, 1e-9), "the other car takes the share it left (7.6)")
H.addVehicle(y3)
H.setHours(351)
C.relink(y3)
check(near(B.kwh(B.part(y3)) - y3K, 2.0, 1e-6), "back an hour later: booked at what was left (2.0 kW), not its old 7.6")
unplug(y2)

H.section("bed outlet: two Cybertrucks, the stretch is paid by the one that ran it")
C.settle(bedMc2, H.hours())
local kwRun = md(y3).chg.kw
check(near(kwRun, 7.6, 1e-9) and md(y3).chg.sup == ct:getKeyId(), "y3 on the first truck's outlet at 7.6 kW")
local ctB = car(CT, 100, 400.5, 400.5)
keyFor(ctB)
ct.x, ct.y = 430.5, 400.5 -- the first truck driven off (nothing settles the Model Y)
ctK, y3K = B.kwh(B.part(ct)), B.kwh(B.part(y3))
H.setHours(352)
PS.set(owner, ctB, "outlet", true)
ISOpenVehicleDoor.complete({ vehicle = ctB, part = ctB.parts.TrunkDoor })
check(near(ctK - B.kwh(B.part(ct)), kwRun, 1e-6) and near(B.kwh(B.part(ctB)), 100, 1e-9) and near(B.kwh(B.part(y3)) - y3K, kwRun, 1e-6),
    "the hour before: paid by the first truck, the second untouched")
check(md(y3).chg.src == "outlet" and md(y3).chg.sup == ctB:getKeyId(), "from now on the second truck feeds it")
ctK = B.kwh(B.part(ct))
H.setHours(352.5)
C.settle(bedMc2, H.hours())
check(near(B.kwh(B.part(ct)), ctK, 1e-9) and near(100 - B.kwh(B.part(ctB)), 3.8, 1e-6), "the next half hour: the second one pays")

H.section("bed outlet: the truck's supply ended unseen: the whole stretch if it stayed, one hour if it left or moved")
local function away(hours, move) -- the car's cell unloads (its charger's settle drops its share), back `hours` later
    B.set(y3, B.part(y3), 5)
    B.set(ctB, B.part(ctB), 110) -- room above its limit for the longest stretch
    C.settle(bedMc2, H.hours())
    local kw0, t, yK, cK = md(y3).chg.kw, H.hours(), B.kwh(B.part(y3)), B.kwh(B.part(ctB))
    H.removeVehicle(y3)
    C.settle(bedMc2, H.hours())
    if move then move() end
    H.setHours(t + hours)
    H.addVehicle(y3)
    C.relink(y3)
    return kw0, t, B.kwh(B.part(y3)) - yK, cK - B.kwh(B.part(ctB))
end
local runKw, _, got, lost = away(8)
check(near(runKw, 7.6, 1e-9) and near(got, 7.6 * 8, 1e-6) and near(lost, 7.6 * 8, 1e-6) and md(y3).chg.src == "outlet",
    string.format("the truck stayed, the car away 8 h: the whole stretch (+%.2f / -%.2f), not one hour", got, lost))
_, _, got, lost = away(8, function() ctB.y = 401.5 end) -- pushed a tile, still in reach, no part update saw it roll
check(near(got, 7.6, 1e-6) and near(lost, 7.6, 1e-6) and md(y3).chg.src == "outlet" and md(y3).chg.supY == 401.5,
    "moved a tile, still in reach: one hour booked; it feeds again from where it stands")
local t0d
_, t0d, got, lost = away(8, function()
    T.Update.Battery(ctB, B.part(ctB), 1) -- someone gets in: its parts update, C.noteMove sees it standing
    H.setHours(H.hours() + 1) -- and drives off
    ctB.speed = 30
    T.Update.Battery(ctB, B.part(ctB), 1)
    ctB.speed = 0
    ctB.y = 401.6 -- parked back on its spot (0.1 tile off)
end)
check(near(got, 7.6, 1e-6) and near(lost, 7.6, 1e-6) and B.part(ctB):getModData().brokeAt == t0d + 1,
    "driven off and parked back on the same spot (0.1 tile off): brokeAt says it left, one hour booked")
_, _, got, lost = away(8, function() ctB.y = ctB.y + 0.3 end) -- physics settling on load, never rolled
check(near(got, 7.6 * 8, 1e-6) and near(lost, 7.6 * 8, 1e-6), "a 0.3 tile settle on load, no brokeAt: the whole stretch")
_, _, got, lost = away(8, function() PS.set(owner, ctB, "outlet", false) end) -- switched off where it stands
check(near(got, 7.6, 1e-6) and near(lost, 7.6, 1e-6) and md(y3).chg.paused == "nopower",
    "its outlet switched off while the car was away (it never moved): brokeAt, one hour booked")
PS.set(owner, ctB, "outlet", true)

H.section("C.noteMove: what counts as moving")
local np = B.part(ctB)
local function moved(v, dx, dy, speed)
    np:getModData().brokeAt = nil
    v.x, v.y, v.speed = v.x + dx, v.y + dy, speed or 0
    C.noteMove(v, np)
    v.speed = 0
    return np:getModData().brokeAt ~= nil
end
C.noteMove(ctB, np) -- seen standing
check(moved(ctB, 1, 0) and moved(ctB, -1, 0), "speed 0 (an MP server), a tile between two updates (out and back): moved both times")
check(not moved(ctB, 0.3, 0), "0.3 tile between two updates: not moved")
check(moved(ctB, 0, 0, 20), "standing still at 20 km/h (rolling): moved")
local other = car(CT, 50, ctB.x + 30, ctB.y)
local otherId = other.id
other.id = ctB.id -- the same id handed to another truck that has not moved
check(not moved(other, 0, 0), "the same id on another truck (another keyId): first sight, not moved")
other.id = otherId
check(not moved({ _class = "VirtualVehicle", getId = function() return ctB.id end, x = 0, y = 0, getX = function() return 0 end,
    getY = function() return 0 end, getKeyId = function() return ctB:getKeyId() end, getCurrentSpeedKmHour = function() return 99 end }, 5, 5, 99),
    "a VirtualVehicle (SP, an id given back to the pool): skipped")
H.removeVehicle(other)
ctB.x, ctB.y = 400.5, 400.5
C.settle(bedMc2, H.hours())

H.section("bed outlet + Sentry (the real Sentry.settle): who pays the standby and the car's own loads (chg.fed)")
local S = T.Sentry
local function arm(v) md(v).sentry = { by = "own", at = H.hours(), kwh = B.kwh(B.part(v)), since = H.hours() } end
local function prep(truckKwh)
    B.set(y3, B.part(y3), 40) -- above Sentry's 20 % all the way
    B.set(ctB, B.part(ctB), truckKwh or 110)
    C.settle(bedMc2, H.hours())
    local t1 = H.hours()
    arm(y3)
    return t1, B.kwh(B.part(y3)), B.kwh(B.part(ctB))
end
-- the truck stays, the car away 8 h, disarmed by its key card before its relink: the truck pays all of it
local t, yK, cK = prep()
H.removeVehicle(y3)
C.settle(bedMc2, t)
H.setHours(t + 8)
H.addVehicle(y3)
S.disarm(y3, "own")
check(near(md(y3).chg.fed or 0, 8 * S.KW, 1e-9) and near(B.kwh(B.part(y3)), yK, 1e-9),
    "the truck stayed, disarmed 8 h on: the standby is on the record (chg.fed 2.0), the car's pack untouched")
C.relink(y3)
got, lost = B.kwh(B.part(y3)) - yK, cK - B.kwh(B.part(ctB))
check(near(got, math.min(7.6 * 8, 78.4 * 0.9 - yK), 1e-6) and near(lost, got + 8 * S.KW, 1e-6), string.format(
    "relinked: the truck pays the 8 h of charge and the standby (-%.2f), the car only gains (%+.2f)", lost, got))
-- the truck drives off, the car away 48 h, disarmed before its relink
t, yK, cK = prep()
H.removeVehicle(y3)
C.settle(bedMc2, t)
ctB.x = 470.5
H.setHours(t + 48)
H.addVehicle(y3)
S.disarm(y3, "own")
check(near(md(y3).chg.fed or 0, S.KW, 1e-9) and near(yK - B.kwh(B.part(y3)), 47 * S.KW, 1e-6),
    "the truck drove off, disarmed 48 h on: 1 h of standby on the record, the other 47 h off the car's pack")
C.relink(y3)
got, lost = B.kwh(B.part(y3)) - yK, cK - B.kwh(B.part(ctB))
check(near(lost, 7.6 + S.KW / 48, 1e-6) and near(got, 7.6 - 47 * S.KW - S.KW * 47 / 48, 1e-6) and md(y3).chg.paused == "nopower",
    string.format("relinked: the truck pays an hour of charge and the capped hour's part of the record (-%.4f), the car the rest", lost))
ctB.x = 400.5
-- the truck closes its outlet where it stands while the car is away 48 h
C.settle(bedMc2, H.hours())
t, yK, cK = prep()
H.removeVehicle(y3)
C.settle(bedMc2, t)
H.setHours(t + 1)
PS.set(owner, ctB, "outlet", false) -- an hour on, where it stands
H.setHours(t + 48)
H.addVehicle(y3)
S.disarm(y3, "own")
check(near(md(y3).chg.fed or 0, S.KW, 1e-9) and near(yK - B.kwh(B.part(y3)), 47 * S.KW, 1e-6), "disarmed: 1 h of standby on the record (brokeAt), 47 h off the car's pack")
C.relink(y3)
got, lost = B.kwh(B.part(y3)) - yK, cK - B.kwh(B.part(ctB))
check(near(lost, 7.6 + S.KW / 48, 1e-6) and near(got, 7.6 - 47 * S.KW - S.KW * 47 / 48, 1e-6),
    "outlet switched off in place while the car was away: the truck pays at most an hour, the car the standby past it")
PS.set(owner, ctB, "outlet", true)
-- waiting for the truck, disarmed meanwhile; the truck loads before the deadline, unmoved: it pays it all
C.settle(bedMc2, H.hours())
t, yK, cK = prep()
H.removeVehicle(ctB)
H.setHours(t + 5)
C.relink(y3)
check(md(y3).chg.hold ~= nil, "the truck not loaded: the car waits")
S.disarm(y3, "own")
check(near(md(y3).chg.fed or 0, 5 * S.KW, 1e-9) and near(B.kwh(B.part(y3)), yK, 1e-9),
    "disarmed while waiting: no verdict yet, the 5 h of standby on the record, the car's pack untouched")
H.addVehicle(ctB)
H.setHours(t + 5.1)
C.settle(bedMc2, H.hours())
got, lost = B.kwh(B.part(y3)) - yK, cK - B.kwh(B.part(ctB))
check(near(got, math.min(7.6 * 5.1, 78.4 * 0.9 - yK), 1e-6) and near(lost, got + 5 * S.KW, 1e-6), "the truck back before the deadline, unmoved: it pays the stretch and the standby")
-- the truck only a little above its limit, Sentry on, the car away 48 h: the car pays what the truck cannot
t, yK, cK = prep(floorKwh + 2)
H.removeVehicle(y3)
C.settle(bedMc2, t)
H.setHours(t + 48)
H.addVehicle(y3)
C.relink(y3)
got = B.kwh(B.part(y3)) - yK
check(near(B.kwh(B.part(ctB)), floorKwh, 1e-9) and near(got, 2 - 48 * S.KW, 1e-6),
    "the truck 2 kWh above its limit: it stops there; the car gets the 2 kWh and pays the 12 kWh of standby itself")
-- the truck still away past the wait, Sentry on and the car's own loads on the record: the car pays them all
md(y3).sentry = nil
t, yK, cK = prep()
md(y3).chg.fed = 0.2 -- its own loads meanwhile (Battery.draw)
H.removeVehicle(ctB)
H.setHours(t + 5)
C.relink(y3)
local holdY = md(y3).chg.hold
H.setHours(holdY)
C.settle(bedMc2, H.hours())
check(near(yK - B.kwh(B.part(y3)), (holdY - t) * S.KW + 0.2, 1e-6) and near(B.kwh(B.part(ctB)), cK, 1e-9) and md(y3).chg.fed == nil,
    "past the wait, the truck still away: no charge, the car pays all its standby and its 0.2 kWh of loads (nothing made up)")
md(y3).sentry = nil
H.addVehicle(ctB)
-- the cable no longer reaches (C.stop tooFar): the record goes, its chg.fed is paid first, not dropped
C.settle(bedMc2, H.hours())
cK = B.kwh(B.part(ctB))
md(y3).chg.fed = 0.5
y3.x = y3.x + 30
C.settle(bedMc2, H.hours())
check(md(y3).chg == nil and near(cK - B.kwh(B.part(ctB)), 0.5, 1e-9), "cable too far: unplugged, the truck that ran it pays its 0.5 kWh of loads first")
y3.x = y3.x - 30
plug(y3, bedMc2)
md(y3).chg.power, md(y3).chg.sup, md(y3).chg.fed = "generator", nil, 0.4 -- as if a vanilla generator ran it
yK = B.kwh(B.part(y3))
y3.x = y3.x + 30
C.settle(bedMc2, H.hours())
check(md(y3).chg == nil and near(yK - B.kwh(B.part(y3)), 0.4, 1e-9), "cable too far on a generator: the car pays its 0.4 kWh of loads itself (not dropped)")
y3.x = y3.x - 30
PS.set(owner, ctB, "outlet", false)

H.section("Powershare: its generator's square not loaded -> wait; a 0 kW share and a full car still settle hourly; a lower limit powers the cars at once")
local h0 = H.hours()
local wd = charger(600, 600, WALL, { room = {} })
local ct4 = car(CT, 100, 602.5, 602.5)
keyFor(ct4)
plug(ct4, wd)
PS.set(owner, ct4, "ps", true)
check(T.psState(B.part(ct4)) == "backup" and gen(ct4) ~= nil, "a fresh truck backing its house up")
local wa, wb = charger(610, 600, WALL, { room = {} }), charger(620, 600, MOBILE, { room = {} })
local ya, yb = car(MY, 20, 611.5, 602.5), car("Base.MinidoracatTesla_Model3", 20, 621.5, 602.5)
keyFor(ya); keyFor(yb)
plug(ya, wa)
plug(yb, wb)
check(md(yb).chg.kw == 0 and md(yb).chg.power == "powershare", "the second car: 0 kW share, power kept")
local ps4 = md(ct4).ps
local gk = key(ps4.gx, ps4.gy, ps4.gz)
local gsq, yaK = squares[gk], B.kwh(B.part(ya))
squares[gk] = nil -- the truck loaded, its generator's square not yet
H.setHours(h0 + 1.5) -- past an hour: the stretch the square comes back to is longer than the cap
C.settle(wa, H.hours())
local hold = md(ya).chg.hold
check(near(B.kwh(B.part(ya)), yaK, 1e-9) and md(ya).chg.last == h0 and hold and near(hold, h0 + 1.5 + C.RETRY_H, 1e-9),
    "the generator's square not loaded: nothing booked, the record kept, wait until 10 min on")
squares[gk] = gsq
H.setHours(hold)
C.settle(wa, H.hours())
check(near(B.kwh(B.part(ya)) - yaK, 11.5 * (hold - h0), 1e-6), string.format("the square back: the whole %.2f h at 11.5 kW, not capped at 1 h", hold - h0))
H.setHours(H.hours() + 1.01)
H.fire("EveryOneMinute")
check(md(yb).chg.last == H.hours(), "past the hour: the 0 kW one's due settle ran (chg.last moved on)")
B.set(ya, B.part(ya), 78.4 * 0.9)
C.settle(wa, H.hours())
check(md(ya).chg.paused == "full" and md(ya).chg.kw == 0, "the first one full: 0 kW")
local h1 = H.hours()
H.setHours(h1 + 1.01)
H.fire("EveryOneMinute")
check(md(ya).chg.last == H.hours(), "past the hour: the full one's due settle ran too")
unplug(ya)
B.set(yb, B.part(yb), 20)
C.settle(wb, H.hours())
B.set(ct4, B.part(ct4), floorKwh + 0.5) -- the Model 3 takes the last half kWh above the limit in its next settle
H.setHours(H.hours() + 0.5)
C.settle(wb, H.hours())
check(md(yb).chg.paused == "nopower" and gen(ct4) ~= nil,
    "the Model 3 17 tiles off (past the outlet's 10, in the generator's range) at the truck's 20 % limit: no power, the generator still there")
PS.set(owner, ct4, "floor", nil, 10)
check(md(yb).chg.src == "powershare", "limit lowered to 10 %: it charges again at once (the generator's range), not at its next hourly settle")
unplug(yb)
unplug(ct4)

H.section("Powershare: nowhere to put the generator -> stopped (spot), the owner told, retried each settle")
local gw = charger(500, 500, WALL, { room = {} })
local ct2 = car(CT, 80, 500.5, 495.5)
for x = 492, 508 do for y = 487, 503 do square(x, y, 0, { room = {} }) end end -- indoors all round: no spot
keyFor(ct2)
plug(ct2, gw)
local function lastNote() local b = T.Store.get("inbox").own or {}; return b[#b] end
local before = lastNote()
PS.set(owner, ct2, "ps", true) -- plugged in, the grid long gone: decides now
check(T.psState(B.part(ct2)) == "stopped" and T.psStopWhy(B.part(ct2)) == "spot" and gen(ct2) == nil,
    "no outdoor square near: stopped, why spot, no generator")
local note = lastNote()
check(note ~= before and note.what == "powershareSpot" and note.kind == "lowBattery",
    "the owner is told (lowBattery / powershareSpot)")
C.settle(gw, H.hours())
check(lastNote() == note, "still no spot on the next settle: not told again")
square(500, 494, 0) -- an outdoor square opens up
C.settle(gw, H.hours())
check(T.psState(B.part(ct2)) == "backup" and gen(ct2) ~= nil, "a spot near now: backup")
unplug(ct2)

H.section("no polling")
H.setMultiplier(40) -- the tailgate's shell bit settles first (Liftgate.syncShell's one-shot OnTick, on the clip clock)
for _ = 1, 20 do H.fire("OnTick") end
H.setMultiplier(1)
check(H.count("OnTick") == ticks0 and H.count("EveryOneMinute") == mins0, "Powershare adds no OnTick / EveryOneMinute")

SandboxVars.MinidoracatTesla.BatteryWearMultiplier = savedWearMul
for k, v in pairs(saved) do _G[k] = v end
