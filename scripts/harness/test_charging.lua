-- Charging: settle arithmetic (grid, generator fuel, target), cable length, scheduler cost, relink, plug guards, commands.
local check, near = H.check, H.near
H.side(false, true)

-- ---- fakes: world squares, generator, vanilla GOS classes ----
IsoDirections = { N = "N", S = "S", W = "W", E = "E" }
local squares = {}
local function key(x, y, z) return x .. "," .. y .. "," .. z end
local function square(x, y, z, o)
    o = o or {}
    local outside = o.outside
    if outside == nil then outside = o.room == nil end -- the fake's default: a room is indoors, anything else outdoors
    local sq = { x = x, y = y, z = z, room = o.room, noPower = o.noPower or false, elec = o.elec or false, gen = nil,
        special = {}, outside = outside }
    function sq:getX() return self.x end
    function sq:getY() return self.y end
    function sq:getZ() return self.z end
    function sq:getRoom() return self.room end
    function sq:getBuilding() return self.building end
    function sq:isNoPower() return self.noPower end
    function sq:haveElectricity() return self.elec end
    function sq:isOutside() return self.outside end
    function sq:hasGridPower() return not self.noPower end
    function sq:getGenerator() return self.gen end
    function sq:getVehicleContainer() return self.vehicle end
    function sq:getAdjacentSquare(d)
        local dx, dy = 0, 0
        if d == "N" then dy = -1 elseif d == "S" then dy = 1 elseif d == "W" then dx = -1 else dx = 1 end
        return squares[key(self.x + dx, self.y + dy, self.z)]
    end
    squares[key(x, y, z)] = sq
    return sq
end
function getCell() return { getGridSquare = function(_, x, y, z) return squares[key(x, y, z)] end } end
local apo = 1
function getSandboxOptions() return { getTimeSinceApo = function() return apo end } end
Vector3f = { new = function() local v = { _x = 0, _y = 0 }; function v:x() return self._x end; function v:y() return self._y end; return v end }
-- floors: the engine's own copy of GeneratorVerticalPowerRange, read when a generator is made (IsoGenerator.java:94-115)
IsoGenerator = { floors = 3, isPoweringSquare = function(gx, gy, gz, x, y, z) -- IsoGenerator.java:720-726
    local r, vr = SandboxVars.GeneratorTileRange or 20, IsoGenerator.floors
    return z >= math.max(-32, gz - vr) and z <= math.min(31, gz + vr) and (x - gx) ^ 2 + (y - gy) ^ 2 <= r * r
end }

local function generator(fuel, on)
    local g = { fuel = fuel, on = on }
    function g:isActivated() return self.on end
    function g:getFuel() return self.fuel end
    function g:setFuel(f) self.fuel = math.max(0, math.min(f, 10)) end
    function g:getSprite() return { getName = function() return "appliances_misc_01_0" end } end -- a vanilla generator
    function g:hasModData() return self.md ~= nil end
    function g:getModData() self.md = self.md or {}; return self.md end
    return g
end

H.stub("Map/SGlobalObjectSystem")
H.stub("Map/SGlobalObject")
local function derive(base, name)
    local c = setmetatable({ Type = name }, { __index = base })
    c.__index = c
    return c
end
SGlobalObject = { derive = derive }
SGlobalObject.__index = SGlobalObject
function SGlobalObject.new(cls, sys, g)
    local o = setmetatable(g, cls)
    o.luaSystem, o.x, o.y, o.z = sys, g.gx_, g.gy_, g.gz_
    return o
end
function SGlobalObject:getIsoObject() return self.iso end
function SGlobalObject:updateOnClient() self.updates = (self.updates or 0) + 1 end
SGlobalObjectSystem = { derive = derive }
SGlobalObjectSystem.__index = SGlobalObjectSystem
function SGlobalObjectSystem.new(cls, name)
    local o = setmetatable({ objs = {}, systemName = name }, cls)
    o.system = { setModDataKeys = function() end, setObjectModDataKeys = function(_, k) o.saved = k end,
        setObjectSyncKeys = function(_, k) o.synced = k end }
    o:initSystem()
    o:initLuaObjects()
    return o
end
function SGlobalObjectSystem:initSystem() end
function SGlobalObjectSystem:initLuaObjects() end
function SGlobalObjectSystem:getLuaObjectCount() return 0 end
function SGlobalObjectSystem:getLuaObjectAt(x, y, z) return self.objs[key(x, y, z)] end
function SGlobalObjectSystem:getLuaObjectOnSquare(sq) return sq and self:getLuaObjectAt(sq:getX(), sq:getY(), sq:getZ()) end
function SGlobalObjectSystem:loadIsoObject(iso) end
function SGlobalObjectSystem.RegisterSystemClass(cls) cls.instance = cls:new() end
MapObjects = { OnLoadWithSprite = function(list, fn) H.onLoadSprites = list end }
-- vanilla ISUninstallVehiclePart:complete on success (ISUninstallVehiclePart.lua:62-69): the pack takes the part's
-- content, the part's item goes; fail = nothing happens
local uninstallBefore = ISUninstallVehiclePart -- other files' (park_fakes.lua): restored at the end
ISUninstallVehiclePart = { complete = function(self)
    if self.fail then return true end
    self.taken, self.content = self.part:getInventoryItem(), self.part:getContainerContentAmount() -- :63 setItemCapacity
    self.part.item = nil
    return true
end }

require "MinidoracatTesla/Charging"
local T, B, C = MinidoracatTesla, MinidoracatTesla.Battery, MinidoracatTesla.Charge
local SYS = SMinidoracatTeslaChargerSystem.instance
check(SYS ~= nil and SYS.systemName == "MinidoracatTeslaCharger", "charger system registered under its contract name")
check(SYS.saved[1] == "kind" and SYS.saved[3] == "owner" and SYS.synced[3] == "owner" and SYS.synced[4] == "vid",
    "saves kind/facing/owner, syncs kind/facing/owner/vid")
check(#H.onLoadSprites == 20, "chunk load hook covers the 4 sprites of each of the 3 chargers and the plugged ones of 2")

-- a placed charger at (200,200,0) facing S, inside a room
local function charger(x, y, o, sprite)
    local sq = square(x, y, 0, o)
    local iso = { sq = sq, sprite = sprite or "minidoracat_tesla_01_0" }
    function iso:getSquare() return self.sq end
    function iso:getSprite() local n = self.sprite; return { getName = function() return n end } end
    function iso:setSpriteFromName(n) self.sprite = n end
    function iso:transmitUpdatedSpriteToClients() self.sent = (self.sent or 0) + 1 end
    local lo = SMinidoracatTeslaCharger:new(SYS, { gx_ = x, gy_ = y, gz_ = 0 })
    lo:stateFromIsoObject(iso)
    lo.iso = iso
    SYS.objs[key(x, y, 0)] = lo
    return lo, iso, sq
end
-- a Model Y whose charge port is at (px, py)
local function car(kwh, px, py)
    local v = H.vehicle({ kwh = kwh, x = px, y = py })
    v._class = "BaseVehicle"
    function v:getAttachmentWorldPos(_, out) out._x, out._y = self.x, self.y; return out end
    return v
end
local owner = H.player({ name = "own", keys = { [77] = true }, x = 201, y = 202 })
SandboxVars.ElecShutModifier = 14
SandboxVars.GeneratorFuelConsumption = 0.1
local WC = T.Chargers.WallConnector

H.section("plug and grid settle")
local lo, iso, sq = charger(200, 200, { room = {} })
check(lo.kind == "WallConnector" and lo.facing == "S", "sprite 0 is a south-facing Wall Connector")
local v = car(10, 202.5, 203.5)
H.setHours(100)
C.plug(owner, v, iso)
local chg = B.part(v):getModData().chg
check(chg ~= nil and chg.x == 200 and chg.target == 90 and chg.src == "grid" and chg.paused == nil, "plug links the pack: grid, target 90")
check(lo.vid == v:getId() and lo.updates >= 1, "charger knows the car and syncs vid")
check(C.activeCount() == 1, "one active charger")
H.setHours(102)
C.settle(lo, H.hours())
check(near(B.kwh(B.part(v)), 10 + 2 * 11.5, 1e-6) and near(chg.added, 23, 1e-6), "2 h on grid adds 23 kWh")
H.setHours(110)
C.settle(lo, H.hours())
check(near(B.pct(B.part(v)), 90, 1e-6) and chg.paused == "full" and chg.src == nil, "stops at the 90% target, paused=full")
check(C.nextDue() > H.hours() and C.nextDue() <= H.hours() + C.MAX_STEP_H + 1e-9, "full still re-checks within an hour")

H.section("scheduler cost")
local settles = 0
local realSettle = C.settle
C.settle = function(...) settles = settles + 1; return realSettle(...) end
H.setHours(C.nextDue() - 0.05)
H.fire("EveryOneMinute")
check(settles == 0, "EveryOneMinute before the due hour settles nothing")
H.setHours(C.nextDue() + 0.01)
H.fire("EveryOneMinute")
check(settles == 1, "due hour reached: exactly the due charger settles")
C.settle = realSettle

H.section("chargeTarget / chargeStop")
owner.x, owner.y = 201, 202
H.fire("OnClientCommand", "MinidoracatTesla", "chargeStart", owner, { vid = v:getId(), pct = 100 })
check(chg.target == 90 and chg.paused == "full", "Start never raises the limit of a charged car")
H.fire("OnClientCommand", "MinidoracatTesla", "chargeTarget", owner, { vid = v:getId(), pct = 100 })
check(chg.target == 100 and chg.paused == nil and chg.src == "grid", "raising the target resumes charging")
chg.target = 80
H.fire("OnClientCommand", "MinidoracatTesla", "chargeTarget", owner, { vid = v:getId(), pct = 0 / 0 })
H.fire("OnClientCommand", "MinidoracatTesla", "chargeTarget", owner, { vid = v:getId(), pct = "nan" })
check(chg.target == 80, "a NaN target (0/0, \"nan\"): refused, the target stays")
chg.target = 100
H.fire("OnClientCommand", "MinidoracatTesla", "chargeStop", owner, { vid = v:getId() })
check(chg.paused == "stopped", "chargeStop pauses")
local k = B.kwh(B.part(v))
H.setHours(H.hours() + 1)
C.settle(lo, H.hours())
check(B.kwh(B.part(v)) == k, "no energy while stopped")
for _, target in ipairs({ 80, 100 }) do
    H.fire("OnClientCommand", "MinidoracatTesla", "chargeTarget", owner, { vid = v:getId(), pct = target })
    check(chg.paused == "stopped" and chg.target == target and not chg.src, "manual stop survives setting " .. target .. "%")
    if target == 80 then
        local resumed, why = C.setStopped(v, false)
        check(not resumed and why == "FULL" and chg.paused == "stopped", "phone Start above the new limit keeps the manual stop")
        H.fire("OnClientCommand", "MinidoracatTesla", "chargeStart", owner, { vid = v:getId() })
        check(chg.paused == "stopped" and chg.target == 80, "the card cannot clear a manual stop above the limit either")
    end
end
H.setHours(H.hours() + 0.1)
owner.x = 500
H.fire("OnClientCommand", "MinidoracatTesla", "chargeStart", owner, { vid = v:getId() })
check(chg.paused == "stopped", "out of range: cannot start from the card")
owner.x = 201
H.fire("OnClientCommand", "MinidoracatTesla", "chargeStart", owner, { vid = v:getId(), pct = 50 })
check(chg.target == 100 and not chg.paused and chg.src == "grid" and B.kwh(B.part(v)) == k,
    "explicit Start resumes at the server's limit without billing the stopped interval")
H.fire("OnClientCommand", "MinidoracatTesla", "chargeStop", owner, { vid = v:getId() })
local stranger = H.player({ name = "mal", x = 201, y = 202 })
H.sent = {}
v.locked = true
H.fire("OnClientCommand", "MinidoracatTesla", "chargeTarget", stranger, { vid = v:getId(), pct = 50 })
check(chg.target == 100 and H.sent[1] and H.sent[1].args.reason == "CAR_LOCKED", "strangers cannot change a locked car's target (CAR_LOCKED)")
v.locked = false
-- phone app (Remote.lua): no distance here, the caller checked reach and rights
check(C.setStopped(v, false) == true and chg.paused == nil and chg.src == "grid", "setStopped(false): the app resumes a stopped charge")
check(C.setStopped(v, true) == true and chg.paused == "stopped", "setStopped(true): the app stops it")
C.setStopped(v, false)
local plainCar = H.vehicle({ x = 300, y = 300 })
local ok2, why2 = C.setStopped(plainCar, true)
check(ok2 == false and why2 == "NOT_PLUGGED", "setStopped on a car without a cable: NOT_PLUGGED")

H.section("unplug")
H.fire("OnClientCommand", "MinidoracatTesla", "chargeTarget", owner, { vid = v:getId(), pct = 100 })
B.set(v, B.part(v), 30)
H.setHours(H.hours() + 0.5)
C.unplug(owner, v)
check(near(B.kwh(B.part(v)), 30 + 0.5 * 11.5, 1e-6), "unplug books the energy up to now")
check(B.part(v):getModData().chg == nil and lo.vid == false and C.activeCount() == 0, "unplug clears the link (vid=false so it syncs) and the schedule")
check(T.CheckEngine.Battery(v, B.part(v)) == true, "unplugged car can start again")

H.section("grid shut-off and generator")
-- grid ends at world hour (14 - 0) * 24 = 336 with TimeSinceApo 1
-- stopped (or full) on the grid: still settles at the shut-off hour, the grid runs the car's own loads until then
local loF, isoF = charger(320, 300, { room = {}, elec = true })
local vF = car(5, 322.5, 303.5)
local pF = H.player({ name = "own", keys = { [77] = true }, x = 321, y = 302 })
H.setHours(335.5)
C.plug(pF, vF, isoF)
B.part(vF):getModData().chg.paused = "stopped"
C.settle(loF, H.hours())
check(B.part(vF):getModData().chg.power == "grid" and near(C.nextDue(), 336, 1e-9),
    "stopped on the grid at 335.5: next settle at the 336 shut-off, not an hour later")
C.unplug(pF, vF)
local lo2, iso2, sq2 = charger(300, 300, { room = {}, elec = true })
local genSq = square(305, 300, 0)
genSq.gen = generator(10, true)
local v2 = car(0, 302.5, 303.5)
H.setHours(335)
C.plug(owner2 or H.player({ name = "own", keys = { [77] = true }, x = 301, y = 302 }), v2, iso2)
local chg2 = B.part(v2):getModData().chg
check(chg2 and chg2.src == "grid", "grid while it lasts")
check(C.nextDue() <= 336 + 1e-9, "next settle at the grid shut-off hour")
H.setHours(338)
T.Sentry = T.Sentry or {}
local realSentry0, sentryArgs = T.Sentry.settle, nil
T.Sentry.settle = function(_, t, freeUntil) sentryArgs = { t = t, free = freeUntil } end
check(chg2.power == "grid", "plugged on the grid: power = grid")
C.settle(lo2, H.hours())
T.Sentry.settle = realSentry0
check(sentryArgs and sentryArgs.t == 338 and sentryArgs.free == 338,
    "settle past the grid shut-off with a generator there: it took over, sentry standby free up to now")
local dark, lit = { power = "grid", x = 900, y = 900, z = 0 }, { power = "grid", x = 300, y = 300, z = 0 } -- lit: elec
check(C.powerUntil(dark, 338) == 336 and C.powerUntil(dark, 335) == 335 and C.powerUntil(lit, 338, false) == 336
    and C.powerUntil({ power = "generator" }, 338) == 338 and C.powerUntil({ power = nil }, 338) == nil
    and C.powerUntil(nil, 338) == nil, "powerUntil: grid to the 336 shut-off unless a generator took over, generator to now")
check(C.powerUntil(lit, 338) == 338,
    "powerUntil not told (sentry event between settles): the charger square still has power -> a generator, free to now")
check(chg2.power == "generator", "after the shut-off: power = generator")
local rate = 11.5 * T.fuelPerKwh()
check(near(B.kwh(B.part(v2)), 3 * 11.5, 1e-6), "1 h grid + 2 h generator = 3 h of charge")
check(near(genSq.gen.fuel, 10 - 2 * rate, 1e-6) and near(rate, 11.5 * 100 / 78.4 * 0.1, 1e-9),
    "generator burned 11.5 kW x GEN_FUEL_PER_KWH x GeneratorFuelConsumption per hour for 2 h")
check(chg2.src == "generator" and chg2.paused == nil, "source switched to generator")
genSq.gen.fuel = rate * 0.5 -- half an hour of fuel left
local k2 = B.kwh(B.part(v2))
H.setHours(340)
C.settle(lo2, H.hours())
check(near(B.kwh(B.part(v2)) - k2, 0.5 * 11.5, 1e-6) and genSq.gen.fuel == 0, "charging stops when the generator runs dry")
check(chg2.paused == "nopower" and chg2.src == nil, "no grid, no fuel: paused=nopower")
genSq.gen.fuel = 5
H.setHours(341)
C.settle(lo2, H.hours())
check(chg2.paused == nil and chg2.src == "generator", "refuelled generator resumes on the next settle")

H.section("no power at all")
local lo3, iso3 = charger(400, 400, {}) -- outdoors: fridge rule gives no grid; no generator
local v3 = car(5, 402.5, 403.5)
H.setHours(120)
C.plug(H.player({ name = "own", keys = { [77] = true }, x = 401, y = 402 }), v3, iso3)
local chg3 = B.part(v3):getModData().chg
H.setHours(125)
C.settle(lo3, H.hours())
check(chg3.paused == "nopower" and B.kwh(B.part(v3)) == 5, "outdoor wall connector without generator does not charge")

H.section("LG Extended Electricity (issue #4)")
do -- its range takeover sets GeneratorTileRange to 1 and lights the building from a generator wired into it
local range0 = SandboxVars.GeneratorTileRange
SandboxVars.GeneratorTileRange = 1
local loL, isoL = charger(1500, 1500, { room = {}, elec = true })
local sqL = getCell():getGridSquare(1500, 1500, 0)
local house = { reachedFrom = { [1545] = true } } -- the building's def: rooms in GeneratorRange of the one at 1545
sqL.building = { getDef = function() return house end }
local world0, rooms = getWorld, {} -- the meta-grid's map rooms where no square is loaded (IsoMetaGrid.getRoomAt)
getWorld = function()
    return { getMetaGrid = function() return { getRoomAt = function(_, x, y, z) return rooms[x .. "," .. y .. "," .. z] end } end }
end
local known = {} -- LG's registry: every generator square below
local function genAt(x, o)
    local s = square(x, 1500, 0)
    s.gen = generator(10, true)
    s.gen.foreign, s.gen.extended = o == "solar", o == "wired"
    known[#known + 1] = x
    return s.gen
end
-- a solar bank in reach, a running generator 25 tiles off lighting nothing here, one 45 tiles off wired into the house
local wired45, solar, idle25 = genAt(1545, "wired"), genAt(1510, "solar"), genAt(1525)
local lgOn, switched, sweeping = true, 0, false
local fakeLG = {
    getOption = function(name) return name == "Enabled" and lgOn end,
    isForeignGenerator = function(g) return g.foreign == true end,
    eachKnownGenerator = function(visit)
        for _, x in ipairs(known) do visit(x, { x = x, y = 1500, z = 0 }) end
    end,
    generatorRange = function() return 20 end,
    generatorVertical = function() return 1 end,
    reaches = function(px, py, pz, x, y, z, r2, v)
        return math.abs(z - pz) <= v and (x - px) ^ 2 + (y - py) ^ 2 <= r2
    end,
    isExtended = function(g) return g.extended end,
    isTripped = function(g) return g.tripped == true end,
    exteriorReach = function() return 1 end,
    buildingReached = function(def, gx) return def.reachedFrom[gx] == true end,
    rectReaches = function(rx, ry, rw, rh, gx, gy, r2) -- LGEEPlan.lua:56-67
        local x, y = math.max(rx, math.min(gx, rx + rw - 1)), math.max(ry, math.min(gy, ry + rh - 1))
        return (x - gx) ^ 2 + (y - gy) ^ 2 <= r2
    end,
    sweepPending = function() return sweeping end,
    setExtended = function() switched = switched + 1 end,
    resetBreaker = function() switched = switched + 1 end,
}
local vL = car(5, 1502.5, 1503.5)
H.setHours(400)
C.plug(H.player({ name = "own", keys = { [77] = true }, x = 1501, y = 1502 }), vL, isoL)
local chgL = B.part(vL):getModData().chg
H.setHours(401)
C.settle(loL, H.hours())
check(chgL.paused == "nopower" and B.kwh(B.part(vL)) == 5, "without LG: no generator within GeneratorTileRange 1, no charge")
LGEE = fakeLG
lgOn = false
H.setHours(402)
C.settle(loL, H.hours())
check(chgL.paused == "nopower" and B.kwh(B.part(vL)) == 5, "LG installed but switched off: its registry is not read")
lgOn = true
H.setHours(403)
C.settle(loL, H.hours())
local kL, fL = B.kwh(B.part(vL)), wired45.fuel
H.setHours(404)
C.settle(loL, H.hours())
check(chgL.src == "generator" and near(B.kwh(B.part(vL)) - kL, 11.5, 1e-6), "LG on: charges from the generator wired into its building")
check(near(fL - wired45.fuel, 11.5 * T.fuelPerKwh(), 1e-6) and idle25.fuel == 10 and solar.fuel == 10,
    "that one pays: not a nearer one that lights nothing here, nor a solar bank (LGEE.isForeignGenerator)")
wired45.extended = false -- unwired: the cached one no longer lights the charger
local f45 = wired45.fuel
H.setHours(405)
C.settle(loL, H.hours())
check(chgL.paused == "nopower" and wired45.fuel == f45 and idle25.fuel == 10, "unwired: nopower, no generator pays")
local near12 = genAt(1512) -- a generator whose own circle (GeneratorRange 20) takes in the charger
H.setHours(406)
C.settle(loL, H.hours())
local k12 = B.kwh(B.part(vL))
H.setHours(407)
C.settle(loL, H.hours())
check(chgL.src == "generator" and near(B.kwh(B.part(vL)) - k12, 11.5, 1e-6) and near12.fuel < 10 and solar.fuel == 10,
    "LG on: one whose own circle takes in the charger pays")
sqL.elec = false -- no power on the charger's square: LG's registry is not asked
local f12 = near12.fuel
H.setHours(408)
C.settle(loL, H.hours())
check(chgL.paused == "nopower" and near12.fuel == f12, "LG on, the square unlit: nopower, nobody's fuel taken")
sqL.elec = true
near12.on = false
B.part(vL):setContainerContentAmount(5) -- room to charge for the cases below
wired45.extended, wired45.tripped = true, true -- wired in, its breaker tripped: it lights only its own circle
H.setHours(409)
C.settle(loL, H.hours())
local f45t = wired45.fuel
H.setHours(410)
C.settle(loL, H.hours())
check(chgL.paused == "nopower" and wired45.fuel == f45t, "wired in, breaker tripped: nopower, it does not pay")
wired45.tripped = false
sqL.building = nil -- the charger just outside, the house on its diagonal: LG's ExteriorReach apron
local corner = square(1501, 1501, 0)
corner.building = { getDef = function() return house end }
H.setHours(411)
C.settle(loL, H.hours())
local kc = B.kwh(B.part(vL))
H.setHours(412)
C.settle(loL, H.hours())
check(chgL.src == "generator" and near(B.kwh(B.part(vL)) - kc, 11.5, 1e-6),
    "a charger on the diagonal of a wired house (the apron): it pays")
corner.building = nil -- a player-built base: no BuildingDef, LG wires its sealed, roofed region
rooms["1499,1499,0"] = { getBuilding = function() return house end } -- its square in a chunk not loaded
loL.gx = nil
check(C.findGenerator(loL, sqL, nil) == wired45, "the house's square in a chunk not loaded: the meta-grid's room, it pays")
rooms["1499,1499,0"] = nil
local regions0, asked = IsoRegions, 0
local function list(t) return { size = function() return #t end, get = function(_, i) return t[i + 1] end } end
local function chunkRegion(cx, cy) -- one z-0 layer of an 8x8 chunk
    return { getzLayer = function() return 0 end,
        getDataChunk = function() return { getChunkX = function() return cx end, getChunkY = function() return cy end } end }
end
-- player-built region 7: the charger's chunk (x 1496-1503) and one 1552-1559 that 1545's circle reaches, 1525's not
local base7 = { isEnclosed = function() return true end, getRoofedPercentage = function() return 1 end,
    getID = function() return 7 end, getChunkRegions = function() return list({ chunkRegion(187, 187), chunkRegion(194, 187) }) end }
IsoRegions = { getIsoWorldRegion = function(x, y, z)
    assert(z >= 0 and z < 32, "IsoRegions indexes levels 0..31 (IsoRegions.java:245-246)")
    asked = asked + 1
    return x == 1500 and y == 1500 and base7 or nil
end }
idle25.extended = true -- a second wired candidate, its base elsewhere
loL.gx = nil -- a fresh search over every candidate
local ks = B.kwh(B.part(vL))
H.setHours(413)
C.settle(loL, H.hours())
check(chgL.src == "generator" and near(B.kwh(B.part(vL)) - ks, 11.5, 1e-6) and loL.gx == 1545,
    "in a player-built base the generator is wired into: it pays, not the nearer one whose circle misses the base")
check(asked == 9, "the apron (ExteriorReach 1: 3x3 squares) read once for all the candidates: " .. asked)
local bsq = square(1500, 1500, -1, { room = {}, elec = true })
check(C.findGenerator({ kind = loL.kind, x = 1500, y = 1500, z = -1 }, bsq, nil) == nil,
    "a basement charger: the region graph is not asked below level 0, no generator")
idle25.extended = false
IsoRegions = regions0
check(select(1, C.reach(true)) > 1e6 and C.reach(false) == 20,
    "LG on: a player's generator switch settles every plugged-in charger, ours its own circle")
H.fire("OnInitGlobalModData")
H.setHours(414)
local last0 = chgL.last
fakeLG.setExtended(1545, 1500, 0, true)
check(switched == 1 and chgL.last == H.hours() and last0 < H.hours(), "an LG wiring switch: the chargers settle up to now first")
H.setHours(414.005)
fakeLG.setExtended(1545, 1500, 0, false)
fakeLG.resetBreaker(1545, 1500, 0, nil) -- LG's own bank watcher: no player
check(switched == 3 and chgL.last == 414, "within the game minute: not settled again")
sweeping = true
H.setHours(414 + 1 / 60)
H.fire("EveryOneMinute")
check(chgL.last == 414, "LG's sweep still running: not yet")
sweeping = false
H.setHours(414 + 2 / 60)
H.fire("EveryOneMinute")
check(chgL.last == H.hours(), "the sweep done: every plugged-in charger settles under the new power")
H.setHours(414 + 4 / 60)
fakeLG.resetBreaker(1545, 1500, 0) -- single player: LG's generator menu passes no player (LGEEClient.lua:710)
check(switched == 4 and chgL.last == H.hours(), "a single-player breaker reset (three arguments): settled up to now first")
H.setHours(414 + 6 / 60)
fakeLG.resetBreaker(1545, 1500, 0, nil) -- LG's bank watcher, from inside its walk of the registry
check(switched == 5 and chgL.last == 414 + 4 / 60, "LG's bank watcher reset (an explicit nil player): not settled in its walk")
LGEE = nil
check(C.reach(false) == 2, "LG gone: GeneratorTileRange 1, widened to a Mobile Connector's genTiles 2")
C.unplug(H.player({ name = "own", keys = { [77] = true }, x = 1501, y = 1502 }), vL)
SandboxVars.GeneratorTileRange = range0
getWorld = world0
end

H.section("Plysken Solar Revolution battery bank (issue #13)")
do -- its bank is an IsoGenerator whose fuel PSR rewrites from its charge: it pays in Ah (Solar.lua), never in fuel
local SOLAR = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/server/MinidoracatTesla/Solar.lua"
SandboxVars.MinidoracatTesla = SandboxVars.MinidoracatTesla or {}
local TS = SandboxVars.MinidoracatTesla
local mul0, gfc0, range0 = TS.ChargeFuelMultiplier, SandboxVars.GeneratorFuelConsumption, SandboxVars.GeneratorTileRange
TS.ChargeFuelMultiplier = 1
SandboxVars.PSR = { consumptionMultiplier = 100 }
H.mods.PSR = true
local AH = 1000 / 12 -- Ah per kWh at the defaults (user 2026-12-09: a 12 V bank)
-- PSR's server system as far as Solar.lua reads it; getNetworkStats and distributeCharge as PSR's
-- (PowerBankSystem_Shared.lua:437-454)
local list, psr = {}, {}
function psr:getLuaObjectAt(x, y, z)
    for _, p in ipairs(list) do if p.x == x and p.y == y and p.z == z then return p end end
end
function psr:getLuaObjectCount() return #list end
function psr:getLuaObjectByIndex(i) return list[i + 1] end -- PSR's server index starts at 0
function psr:getNetwork(p)
    local net = { p }
    for _, l in ipairs(p.links or {}) do net[#net + 1] = l end
    return net
end
function psr:getNetworkStats(net)
    local c, m = 0, 0
    for _, p in ipairs(net) do c, m = c + (p.charge or 0), m + (p.maxcapacity or 0) end
    return c, m
end
function psr:distributeCharge(net, n, m)
    for _, p in ipairs(net) do p.charge = m > 0 and n * ((p.maxcapacity or 0) / m) or 0 end
end
H.gosByName = { psr_powerbank = psr }
-- a bank: its tile's IsoGenerator (fuel 5: a fuel nobody may bill), its PSR record and its battery items (one at
-- first, its whole capacity; PSR's counting, PowerBankObject_Server.lua:1720-1741, at full condition)
local function battery(cap, uses, key)
    return { cap = cap, uses = uses, getCurrentUsesFloat = function(s) return s.uses end,
        setCurrentUsesFloat = function(s, u) s.uses = u end,
        getModData = function() return { [key or "PSR_maxCapacity"] = cap } end }
end
local function bank(x, y, cap, charge)
    local s = square(x, y, 0, { room = {} })
    local g = generator(5, true)
    function g:getSprite() return { getName = function() return "solarmod_tileset_01_0" end } end
    function g:getX() return x end
    function g:getY() return y end
    function g:getZ() return 0 end
    s.gen = g
    local p = { x = x, y = y, z = 0, on = true, charge = charge, maxcapacity = cap, batteries = 1, conGenerator = false,
        live = true, box = { items = { battery(cap, cap > 0 and charge / cap or 0) } }, saves = 0, regens = 0, dCharge = 0 }
    function p.box:getItems()
        local t = self.items
        return { size = function() return #t end, get = function(_, i) return t[i + 1] end }
    end
    function p:getIsoObject()
        local box = self.box
        return self.live and { getContainer = function() return box end } or nil
    end
    function p:updateBatteries(c, r)
        c.ratio = r
        for _, it in ipairs(c.items) do it.uses = r end
    end
    function p:calculateBatteryStats(c)
        local n, m, ch = 0, 0, 0
        for _, it in ipairs(c.items) do if it.cap then n, m, ch = n + 1, m + it.cap, ch + it.cap * it.uses end end
        self.batteries, self.maxcapacity, self.charge = n, m, ch
    end
    -- PowerBankObject_Server.lua:1842-1875: on while its charge, or the sun over its load (dCharge), lasts a pass
    function p:updateGenerator()
        self.regens = self.regens + 1
        g.on = self.on and self.charge + self.dCharge > 0
    end
    function p:saveData(t) if t then self.saves = self.saves + 1 end end
    list[#list + 1] = p
    return p, g
end
local function plugAt(x, y, kwh, o, sprite, px, py)
    local lo_, iso_ = charger(x, y, o, sprite)
    local v_ = car(kwh, px or x + 2.5, py or y + 3.5)
    local p_ = H.player({ name = "own", keys = { [77] = true }, x = x + 1, y = y + 2 })
    C.plug(p_, v_, iso_)
    return lo_, v_, B.part(v_):getModData().chg, p_
end
local function gain(lo_, v_, h)
    local k = B.kwh(B.part(v_))
    H.setHours(H.hours() + h)
    C.settle(lo_, H.hours())
    return B.kwh(B.part(v_)) - k
end
local HOUSE = { room = {}, elec = true }

H.setHours(3000) -- the grid long gone
local pb, bg = bank(3005, 3000, 4800, 4800)
local lo1, v1, c1, p1 = plugAt(3000, 3000, 10, HOUSE)
check(c1.power == "solar" and c1.src == "solar", "a PSR bank in range, the grid gone: the Wall Connector runs on it (solar)")
local dk = gain(lo1, v1, 1)
check(near(dk, 11.5, 1e-6) and near(4800 - pb.charge, 11.5 * AH, 1e-6) and bg.fuel == 5,
    string.format("1 h: the car +%.2f kWh, the bank -%.2f Ah (12 V), its fuel never billed", dk, 4800 - pb.charge))
check(near(pb.box.ratio, pb.charge / 4800, 1e-12) and pb.saves >= 1 and pb.regens == 0,
    "written as PSR's pass writes it: battery items at the new charge, saved and sent; the cover not rescanned")
SandboxVars.PSR.consumptionMultiplier = 200
local a = pb.charge
gain(lo1, v1, 1)
check(near(a - pb.charge, 2 * 11.5 * AH, 1e-6), "PSR's consumptionMultiplier 200: twice the Ah")
SandboxVars.PSR.consumptionMultiplier = 100
TS.ChargeFuelMultiplier, SandboxVars.GeneratorFuelConsumption = 0.5, 0.3
a = pb.charge
gain(lo1, v1, 1)
check(near(a - pb.charge, 0.5 * 11.5 * AH, 1e-6), "ChargeFuelMultiplier 0.5: half; GeneratorFuelConsumption plays no part")
TS.ChargeFuelMultiplier = 0
a = pb.charge
B.part(v1):setContainerContentAmount(10)
dk = gain(lo1, v1, 1)
check(near(dk, 11.5, 1e-6) and pb.charge == a, "ChargeFuelMultiplier 0: charging is free, the bank untouched")
TS.ChargeFuelMultiplier, SandboxVars.GeneratorFuelConsumption = 1, gfc0

-- the car's own loads while plugged in (chg.fed): the bank pays them
C.setStopped(v1, true)
c1.fed = 2
a = pb.charge
dk = gain(lo1, v1, 1)
check(dk == 0 and near(a - pb.charge, 2 * AH, 1e-6) and c1.fed == nil,
    "stopped, 2 kWh of the car's own loads: the bank pays 166.67 Ah, not the pack")
C.setStopped(v1, false)
-- the loads past what the bank holds: the pack pays the rest, and the dry bank powers nothing from then on
C.setStopped(v1, true)
pb.charge, c1.fed = AH, 2
dk = gain(lo1, v1, 1)
check(near(dk, -1, 1e-6) and pb.charge == 0 and c1.fed == nil and c1.power == nil,
    string.format("2 kWh of loads, 1 kWh in the bank: the bank 0, the pack %.2f kWh, no power from then", dk))
C.setStopped(v1, false)
pb.regens, pb.on, bg.on = 0, true, true

-- run dry at night: the car gets what the bank had, PSR's own rule switches the bank off
B.part(v1):setContainerContentAmount(10)
pb.charge = 100
C.settle(lo1, H.hours())
dk = gain(lo1, v1, 1)
check(near(dk, 100 / AH, 1e-6) and pb.charge == 0 and pb.regens == 1 and not bg.on and c1.paused == "nopower"
    and bg.fuel == 5, string.format("a 100 Ah bank: the car +%.2f kWh, the bank 0 and off (updateGenerator once), nopower", dk))
pb.charge, bg.on = 50, true
C.settle(lo1, H.hours())
dk = gain(lo1, v1, 1)
check(near(dk, 50 / AH, 1e-6) and pb.charge == 0, "50 Ah back immediately: the next hour gets exactly 50 Ah")

-- The same plug, but this time the bank comes back only just before the card settles (#17).
do
    local part = B.part(v1)
    H.setHours(H.hours() + 10 / 60)
    check(near(B.draw(v1, part, 0.1), 0.1) and not c1.fed, "during the outage the car pays its own loads")
    local k, added = B.kwh(part), c1.added
    pb:updateBatteries(pb.box, 100 / pb.maxcapacity)
    pb:calculateBatteryStats(pb.box)
    pb:updateGenerator()
    local function card() T.ServerCommands.chargeInfo(p1, { vid = v1:getId() }) end
    card()
    check(c1.src == "solar" and c1.last == H.hours() and c1.added == added and B.kwh(part) == k
        and near(pb.charge, 100) and near(pb.box.items[1].uses * pb.maxcapacity, 100),
        "100 Ah back after 10 min without power: opening the card resumes charging without billing the outage")
    H.setHours(H.hours() + 1 / 60)
    card()
    card()
    check(near(B.kwh(part) - k, 11.5 / 60) and near(c1.added - added, 11.5 / 60) and near(100 - pb.charge, 11.5 / 60 * AH),
        "two card reads one minute later: only one powered minute paid, once")
end
-- run dry by the charge with the car's own loads in the same hours: they ran on the bank too, so it pays what it can
-- and the pack the rest, never the next source
pb.charge, bg.on, c1.fed = 100, true, 2
B.part(v1):setContainerContentAmount(10)
dk = gain(lo1, v1, 1)
check(near(dk, 100 / AH - 2, 1e-6) and pb.charge == 0 and c1.fed == nil and c1.power == nil,
    string.format("charging empties a 100 Ah bank, 2 kWh of loads too: the car %+.2f kWh, the pack pays the loads", dk))
pb.dCharge, bg.on = 5, true -- by day PSR keeps an empty bank on while the sun covers its load
check(T.generatorAt(3005, 3000, 0) == nil, "an empty bank PSR keeps on by day: not a source")
pb.dCharge = 0

-- next settle when the bank runs out while charging, not an hour later
pb.charge = 500
local due, sched0 = nil, C.schedule
C.schedule = function(o, d) if o == lo1 then due = d end return sched0(o, d) end
local k1 = B.kwh(B.part(v1))
C.settle(lo1, H.hours())
C.schedule = sched0
check(c1.src == "solar" and due and near(due - H.hours(), B.chargeHours(c1, B.capacity(B.part(v1)), k1, k1 + 500 / AH), 1e-9),
    string.format("500 Ah left: next settle in %.3f h, when it runs dry", (due or 0) - H.hours()))

-- PSR's own bank switch (PSR_ActivatePowerBank, wrapped like ISActivateGenerator): settled under the old state first
local switch = { complete = function(self)
    local p = psr:getLuaObjectAt(self.pbX, self.pbY, self.pbZ)
    p.on = self.activate
    p:updateGenerator()
    return true
end }
C.aroundGenerator(switch, "PSR_ActivatePowerBank")
pb.charge = 4800
B.part(v1):setContainerContentAmount(10)
C.settle(lo1, H.hours())
H.setHours(H.hours() + 0.5)
switch.complete({ pbX = 3005, pbY = 3000, pbZ = 0, activate = false })
check(near(B.kwh(B.part(v1)), 10 + 5.75, 1e-6) and near(4800 - pb.charge, 5.75 * AH, 1e-6) and c1.paused == "nopower",
    "switched off by PSR's action 30 min in: those 30 min paid by the bank, nopower from then")
H.setHours(H.hours() + 0.5)
switch.complete({ pbX = 3005, pbY = 3000, pbZ = 0, activate = true })
dk = gain(lo1, v1, 0.25)
check(near(dk, 11.5 / 4) and near(4800 - pb.charge, 11.5 * 0.75 * AH),
    "PSR switch: 30 min on, 30 off, 15 on; the bank pays only the 45 powered minutes")
C.unplug(p1, v1)
pb.on, bg.on = true, true

-- Unlike an unseen refill, the grid cut-off splits the bill at a known time.
do
    local now = H.hours()
    H.setHours(C.gridOffHour() - 0.5)
    local supply = bank(4101, 3000, 1000, 1000)
    local wall, v, c, p = plugAt(4100, 3000, 10, HOUSE)
    local previous = c.power
    local charged = gain(wall, v, 1)
    check(previous == "grid" and c.power == "solar" and near(charged, 11.5) and near(1000 - supply.charge, 5.75 * AH),
        "30 minutes on grid then 30 on PSR: one hour charged, only the second half billed to the bank")
    C.unplug(p, v)
    H.setHours(now)
end

-- A Supercharger exhausts the network before the Wall Connectors' first bill (#17).
do
    local net = bank(4201, 3000, 400, 400)
    local linked = bank(4301, 3000, 100, 100)
    net.links, linked.links = { linked }, { net }
    local other = bank(4401, 3000, 500, 500)
    local fast, vf, cf, pf = plugAt(4200, 3000, 10, HOUSE, "minidoracat_tesla_01_16")
    local wall, vw, cw, pw = plugAt(4202, 3000, 10, HOUSE)
    local _, vl, cl, pl = plugAt(4300, 3000, 10, HOUSE)
    local _, vo, co, po = plugAt(4400, 3000, 10, HOUSE)
    local start = H.hours()
    B.draw(vl, B.part(vl), 0.2)
    gain(fast, vf, 2 / 60)
    check(cf.paused == "nopower" and net.charge + linked.charge == 0 and near(B.kwh(B.part(vf)), 16)
        and cw.paused == "nopower" and cl.paused == "nopower" and cw.last == H.hours() and cl.last == H.hours(),
        "the fast car took 500 Ah: both the same bank and its linked bank stop powering the other cars")
    check(near(B.kwh(B.part(vl)), 9.8) and not cl.fed, "the peer pays its own 0.2 kWh, not a later refill")
    check(co.last == start and other.charge == 500, "a different PSR network was not settled")
    H.setHours(H.hours() + 10 / 60)
    net:updateBatteries(net.box, 0.25)
    net:calculateBatteryStats(net.box)
    net:updateGenerator()
    T.ServerCommands.chargeInfo(pw, { vid = vw:getId() })
    check(cw.src == "solar" and cw.added == 0 and net.charge == 100, "the later wall bill does not take the refill")
    dk = gain(wall, vw, 1 / 60)
    C.settle(wall, H.hours())
    check(near(dk, 11.5 / 60) and near(net.charge + linked.charge, 100 - dk * AH),
        "the shared network pays only for the next minute, once")
    C.settle(fast, H.hours())
    C.setStopped(vw, true)
    B.draw(vw, B.part(vw), 2)
    C.settle(wall, H.hours())
    check(cf.paused == "nopower" and net.charge + linked.charge == 0 and not cw.fed,
        "a stopped car's loads can also drain the network and pause the fast charger")
    C.unplug(pf, vf)
    C.unplug(pl, vl)
    C.unplug(pw, vw)
    C.unplug(po, vo)
end

-- a network: the loaded banks share the cost by capacity; an unloaded one is never written
local na = bank(3105, 3000, 2000, 2000)
local nb = bank(3200, 3200, 6000, 6000)
na.links = { nb }
local lo2, v2, c2, p2 = plugAt(3100, 3000, 10, HOUSE)
gain(lo2, v2, 1)
check(near(2000 - na.charge, 11.5 * AH / 4, 1e-6) and near(6000 - nb.charge, 11.5 * AH * 3 / 4, 1e-6),
    "two linked banks 1:3: the cost split by capacity")
nb.live = false
local a1, a2 = na.charge, nb.charge
gain(lo2, v2, 1)
check(near(a1 - na.charge, 11.5 * AH, 1e-6) and nb.charge == a2, "the other bank not loaded: only the loaded one pays")
nb.live = true
-- a battery put in whose move PSR missed (its next pass counts the container): counted before paying, never
-- overwritten with the stale record's level
na.charge, nb.charge = 2000, 6000
na:updateBatteries(na.box, 1)
na.box.items[2] = battery(1000, 1)
gain(lo2, v2, 1)
check(near(na.maxcapacity, 3000, 1e-9) and near(3000 - na.charge, 11.5 * AH / 3, 1e-6)
    and near(na.box.items[2].uses * 1000 + na.box.items[1].uses * 2000, na.charge, 1e-6),
    string.format("a 1000 Ah battery PSR has not counted yet: counted first, the bank %.1f/3000 Ah, its items agree",
        na.charge))
na.box.items[2] = nil
na:calculateBatteryStats(na.box)
-- a stale record near empty with such a battery in: what the bank can give counts the container too, so the charge
-- is not cut to the record's 1 Ah
local k2 = B.kwh(B.part(v2))
B.part(v2):setContainerContentAmount(10)
na.charge, nb.charge = 1, 0
na:updateBatteries(na.box, 1 / 2000)
nb:updateBatteries(nb.box, 0)
na.box.items[2] = battery(1000, 1)
dk = gain(lo2, v2, 1)
check(near(dk, 11.5, 1e-6) and near(na.maxcapacity, 3000, 1e-9),
    string.format("1 Ah on record, a full 1000 Ah battery PSR has not counted: the car +%.2f kWh, not 1 Ah's worth", dk))
na.box.items[2] = nil
na:calculateBatteryStats(na.box)
-- a swap for a battery of the same capacity PSR missed (in MP a move never reaches its hook): the record stands, the
-- batteries are written from what they hold, so PSR's next pass (which rereads them) finds them less the take
na.charge, nb.charge = 1000, 3000
na:updateBatteries(na.box, 0.5)
nb:updateBatteries(nb.box, 0.5)
na.box.items[1] = battery(2000, 0.3)
dk = gain(lo2, v2, 1)
check(near(dk, 11.5, 1e-6) and near(na.charge + nb.charge, 4000 - 11.5 * AH, 1e-6)
    and near(na.box.items[1].uses * 2000 + nb.box.items[1].uses * 6000, 600 + 3000 - 11.5 * AH, 1e-6),
    string.format("a half-full battery swapped for a 30%% one unseen: the batteries %.1f Ah, theirs less the take",
        na.box.items[1].uses * 2000 + nb.box.items[1].uses * 6000))
-- swapped for one emptier than its share of the take: written empty, never below (the car is paid from the record)
na.charge, nb.charge = 1000, 3000
na:updateBatteries(na.box, 0.5)
nb:updateBatteries(nb.box, 0.5)
na.box.items[1] = battery(2000, 0.05)
dk = gain(lo2, v2, 1)
check(near(dk, 11.5, 1e-6) and na.box.items[1].uses == 0,
    string.format("a 5%% battery swapped in unseen, its share 240 Ah: written %.4f, not below empty, the car +%.2f kWh",
        na.box.items[1].uses, dk))
B.part(v2):setContainerContentAmount(k2)
-- a write failing on the second bank: the first's record and battery items put back, the car gets nothing
local logs, log0 = {}, T.log
T.log = function(m) logs[#logs + 1] = m end
local sv = nb.saveData
nb.saveData = function(self, t) if self.charge < 6000 then error("broken save") end return sv(self, t) end
nb.charge, nb.box.items[1].uses = 6000, 1
a1 = na.charge
local u1, r1 = na.box.items[1].uses, na.regens
-- an item in the bank that is no PSR battery (PSR's count skips it, PowerBankObject_Server.lua:1729-1739)
local junk = { uses = 1, getCurrentUsesFloat = function() return 1 end, getModData = function() return {} end,
    setCurrentUsesFloat = function(s) s.set = true end }
na.box.items[2] = junk
dk = gain(lo2, v2, 1)
check(dk == 0 and na.charge == a1 and na.box.items[1].uses == u1 and nb.charge == 6000 and nb.box.items[1].uses == 1
    and #logs == 1, "the second bank's save failing: both records and batteries put back, the car +0, one log line")
check(na.regens == r1 and not junk.set,
    "that rollback of a write that ran nothing dry: no updateGenerator, the item that is no battery never written")
na.box.items[2] = nil
nb.saveData, T.log = sv, log0
assert(loadfile(SOLAR))()
-- its backup generator running: PSR does not drain the bank (PowerBankObject_Server.lua:134), a petrol one pays
na.conGenerator = { ison = true }
local pet = square(3110, 3000, 0)
pet.gen = generator(10, true)
a1 = na.charge
gain(lo2, v2, 1)
check(c2.src == "generator" and na.charge == a1 and near(10 - pet.gen.fuel, 11.5 * T.fuelPerKwh(), 1e-9),
    "the bank's backup generator running: the bank is no source, the petrol generator in range pays")
B.draw(v2, B.part(v2), 0.2)
na.conGenerator, pet.gen = false, nil
dk = gain(lo2, v2, 10 / 60)
check(c2.src == "solar" and dk == 0 and not c2.fed and na.charge == a1 and nb.charge == 6000,
    "an unseen backup stop: PSR pays neither the generator's hours nor its 0.2 kWh of loads")
dk = gain(lo2, v2, 1)
check(near(dk, 11.5) and near(a1 + 6000 - na.charge - nb.charge, dk * AH),
    "the new source pays for the powered hour after the backup stopped")
C.unplug(p2, v2)

-- a Mobile Connector outdoors plugged straight into a bank 2 tiles off (decisions.md 2026-10-28)
local mb = bank(3402, 3002, 4800, 4800)
local lo3, v3, c3, p3 = plugAt(3400, 3000, 5, {}, "minidoracat_tesla_01_9", 3402.5, 3000.5)
gain(lo3, v3, 1)
check(c3.src == "solar" and near(4800 - mb.charge, 7.6 * AH, 1e-6), "Mobile Connector 2 tiles from a bank: 7.6 kWh paid in Ah")
C.unplug(p3, v3)

-- PSR lights a whole building (its bounds + 2, PowerBankObject_Server.lua:373-388), past GeneratorTileRange
SandboxVars.GeneratorTileRange = 1
local cb, cbg = bank(3510, 3000, 4800, 4800)
cb.PSR_coverRect = { x1 = 3490, x2 = 3520, y1 = 2990, y2 = 3010, z1 = 0, z2 = 16 }
local lo4, v4, c4, p4 = plugAt(3500, 3000, 10, { room = {}, elec = true })
gain(lo4, v4, 1)
check(c4.src == "solar" and near(4800 - cb.charge, 11.5 * AH, 1e-6), "10 tiles off, GeneratorTileRange 1, inside the bank's cover: it pays")
-- switched off: a charger in its cover, past the generator range, settles first
cb.charge = 4800
B.part(v4):setContainerContentAmount(10)
C.settle(lo4, H.hours())
H.setHours(H.hours() + 0.5)
switch.complete({ pbX = 3510, pbY = 3000, pbZ = 0, activate = false })
check(near(B.kwh(B.part(v4)), 10 + 5.75, 1e-6) and near(4800 - cb.charge, 5.75 * AH, 1e-6) and c4.paused == "nopower",
    "switched off 30 min in, the charger 10 tiles off in its cover: those 30 min paid by the bank, nopower from then")
cb.on, cbg.on = true, true
gain(lo4, v4, 0)
-- the bank taken away and a petrol generator put on its tile: past the generator range it powers nothing here
local sq4 = getCell():getGridSquare(3510, 3000, 0)
sq4.gen = generator(10, true)
gain(lo4, v4, 1)
check(c4.paused == "nopower" and sq4.gen.fuel == 10, "a petrol generator where the bank stood, 10 tiles off: never billed")
sq4.gen = cbg
gain(lo4, v4, 0)
-- the square still lit by something else: past its cover the cached bank no longer pays, nor one whose cover starts a
-- floor up; another bank whose cover takes the charger in does
local a4 = cb.charge
cb.PSR_coverRect = { x1 = 3505, x2 = 3520, y1 = 2990, y2 = 3010, z1 = 0, z2 = 16 }
gain(lo4, v4, 1)
check(c4.paused == "nopower" and cb.charge == a4, "its cover shrunk past the charger, the square still lit: the cached bank no longer pays")
cb.PSR_coverRect = { x1 = 3490, x2 = 3520, y1 = 2990, y2 = 3010, z1 = 1, z2 = 16 }
gain(lo4, v4, 1)
check(c4.paused == "nopower" and cb.charge == a4, "a cover from the floor above, no floor built there: no bank")
square(3500, 3000, 1)
B.part(v4):setContainerContentAmount(10)
gain(lo4, v4, 0)
gain(lo4, v4, 1)
check(c4.src == "solar" and near(a4 - cb.charge, 11.5 * AH, 1e-6), "a floor built above the charger: lit from it, that bank pays")
squares[key(3500, 3000, 1)] = nil
a4 = cb.charge
gain(lo4, v4, 0)
local cb2 = bank(3530, 3000, 4800, 4800)
cb2.PSR_coverRect = { x1 = 3495, x2 = 3540, y1 = 2995, y2 = 3005, z1 = 0, z2 = 16 }
C.settle(lo4, H.hours())
gain(lo4, v4, 1)
check(c4.src == "solar" and cb.charge == a4 and near(4800 - cb2.charge, 11.5 * AH, 1e-6),
    "two banks with covers: the one whose cover takes the charger in pays, the other untouched")
cb2.PSR_coverRect = nil
cb.PSR_coverRect = { x1 = 3505, x2 = 3520, y1 = 2990, y2 = 3010, z1 = 0, z2 = 16 }
getCell():getGridSquare(3500, 3000, 0).elec = false -- out of its cover the square goes dark
gain(lo4, v4, 1)
check(c4.paused == "nopower", "outside the cover: nopower")
C.unplug(p4, v4)

-- issue #24: past the cover's edge the engine still lights the rest of the edge's 8x8 chunk (IsoChunk.java:5157-5170).
-- The charger at 4000,4004 (chunk 4000..4007), the cover from 4004 on, its bank 24 tiles off
SandboxVars.GeneratorTileRange = 20
local eb, ebg = bank(4024, 4004, 4800, 4800)
eb.PSR_coverRect = { x1 = 4004, x2 = 4030, y1 = 3990, y2 = 4010, z1 = 0, z2 = 16 }
local lo7, v7, c7, p7 = plugAt(4000, 4004, 10, { elec = true }, "minidoracat_tesla_01_16")
check(c7.paused == "nopower" and eb.charge == 4800, "the cover's edge has no square in the charger's chunk: no bank")
local edge = square(4004, 4004, 0)
gain(lo7, v7, 0)
local k7 = B.kwh(B.part(v7))
gain(lo7, v7, 0.02)
k7 = B.kwh(B.part(v7)) - k7
check(k7 > 1 and c7.src == "solar" and near(4800 - eb.charge, k7 * AH, 1e-6) and ebg.fuel == 5,
    string.format("4 tiles outside the cover, the same chunk: +%.3f kWh for %.2f Ah of the bank 24 tiles off", k7, 4800 - eb.charge))
local seen, byIndex = 0, psr.getLuaObjectByIndex
psr.getLuaObjectByIndex = function(s, i) seen = seen + 1 return byIndex(s, i) end
gain(lo7, v7, 0.02)
check(seen == 0 and c7.src == "solar", "the next settle keeps the cached bank: the banks not searched again")
psr.getLuaObjectByIndex = byIndex
-- down to a basement: 3 floors, whatever the cover's lowest floor
local function finds(x, y, z) return (select(2, T.Solar.find(x, y, z))) end
check(finds(4000, 4004, -1) == 4024 and finds(4000, 4004, -3) == 4024 and finds(4004, 4004, -3) == 4024
    and finds(4000, 4004, -4) == nil, "a basement: lit 3 floors below the cover, not 4")
SandboxVars.GeneratorVerticalPowerRange = 1
check(finds(4000, 4004, -3) == 4024, "GeneratorVerticalPowerRange turned down in a running game: the engine still lights 3 floors")
IsoGenerator.floors = 1
check(finds(4000, 4004, -1) == 4024 and finds(4000, 4004, -2) == nil, "and one floor once it has read it")
SandboxVars.GeneratorVerticalPowerRange, IsoGenerator.floors = nil, 3
SandboxVars.GeneratorTileRange = 3
check(finds(4000, 4004, 0) == nil and finds(4001, 4004, 0) == 4024, "GeneratorTileRange 3: 3 tiles from the lit square, not 4")
SandboxVars.GeneratorTileRange = 20
check(finds(3999, 4004, 0) == nil and finds(4000, 4007, 0) == 4024 and finds(4000, 4008, 0) == nil,
    "the chunk's last square is lit, the next chunk's first is not")
-- PSR writes no position on a square with a generator
local e7 = eb.charge
edge.gen = generator(0, false)
gain(lo7, v7, 0.02)
check(c7.paused == "nopower" and eb.charge == e7, "the only covered square of the chunk holds a generator: no bank, none billed")
edge.gen = nil
-- two houses either side: the nearer bank that is on pays, the other untouched; one whose cover takes the square in
-- comes before both
local fb, fbg = bank(4000, 4034, 4800, 4800)
fb.PSR_coverRect = { x1 = 3990, x2 = 4010, y1 = 4007, y2 = 4040, z1 = 0, z2 = 16 }
square(4000, 4007, 0)
gain(lo7, v7, 0)
gain(lo7, v7, 0.02)
check(c7.src == "solar" and eb.charge < e7 and fb.charge == 4800, "two covers short of the charger: the nearer bank (24 tiles) pays, not the one 30 off")
table.insert(list, 1, table.remove(list))
check(finds(4000, 4004, 0) == 4024, "the same with the farther one listed first")
ebg.on, eb.on, e7 = false, false, eb.charge
gain(lo7, v7, 0)
gain(lo7, v7, 0.02)
check(c7.src == "solar" and eb.charge == e7 and fb.charge < 4800, "the nearer bank off: the other pays")
fbg.on = false
gain(lo7, v7, 0.02)
local f7 = fb.charge
gain(lo7, v7, 0.02)
check(c7.paused == "nopower" and eb.charge == e7 and fb.charge == f7, "both off: nopower")
ebg.on, eb.on, fbg.on = true, true, true
local ib = bank(4050, 4004, 4800, 4800)
ib.PSR_coverRect = { x1 = 3995, x2 = 4060, y1 = 4000, y2 = 4010, z1 = 0, z2 = 16 }
local last = finds(4000, 4004, 0)
table.insert(list, 1, table.remove(list)) -- PSR lists it first
check(last == 4050 and finds(4000, 4004, 0) == 4050,
    "inside the cover of a bank 50 tiles off, past the edge of two nearer ones: that bank, wherever PSR lists it")
local ib2, ib2g = bank(4040, 4004, 4800, 4800)
ib2.PSR_coverRect = ib.PSR_coverRect
check(finds(4000, 4004, 0) == 4040, "inside two covers: the nearer of the two")
ib2g.on, ib2.on, ib.on = false, false, false
check(finds(4000, 4004, 0) == 4024, "the banks whose covers take it in are off: the one lighting it past its edge")
ib.on, ib.PSR_coverRect = true, { x1 = 3990, x2 = 4000, y1 = 3990, y2 = 4004, z1 = 0, z2 = 16 }
getCell():getGridSquare(4000, 4004, 0).gen = generator(0, false)
check(finds(4000, 4004, 0) == 4024, "in a cover's corner, a generator on the only square of it there is: that bank lights nothing here")
getCell():getGridSquare(4000, 4004, 0).gen = nil
C.unplug(p7, v7)
SandboxVars.GeneratorTileRange = 1

-- LG on (its range takeover, GeneratorTileRange 1): LG gives a PSR bank back the circle the takeover took
-- (LGEEGrid.lua:5974-6045), so a bank 5 tiles off, its cover another house, pays in charge for a charger in that circle,
-- nearer than the petrol generator wired into the charger's house 45 tiles off; out of the circle it never does
local lb = bank(3805, 3000, 4800, 4800)
lb.PSR_coverRect = { x1 = 3803, x2 = 3815, y1 = 2995, y2 = 3005, z1 = 0, z2 = 16 }
local wsq = square(3845, 3000, 0)
wsq.gen = generator(10, true)
wsq.gen.extended = true
local lo6, v6, c6, p6 = plugAt(3800, 3000, 10, { room = {}, elec = true })
getCell():getGridSquare(3800, 3000, 0).building = { getDef = function() return { reachedFrom = { [3845] = true } } end }
LGEE = {
    getOption = function(name) return name == "Enabled" end,
    isForeignGenerator = function(g) return T.solarBank(g) end,
    eachKnownGenerator = function(visit)
        for _, x in ipairs({ 3805, 3845 }) do visit(x, { x = x, y = 3000, z = 0 }) end
    end,
    generatorRange = function() return 20 end,
    generatorVertical = function() return 1 end,
    reaches = function(px, py, pz, x, y, z, r2, v) return math.abs(z - pz) <= v and (x - px) ^ 2 + (y - py) ^ 2 <= r2 end,
    isExtended = function(g) return g.extended == true end,
    buildingReached = function(def, gx) return def.reachedFrom[gx] == true end,
}
C.settle(lo6, H.hours())
gain(lo6, v6, 1)
check(c6.src == "solar" and near(4800 - lb.charge, 11.5 * AH, 1e-6) and wsq.gen.fuel == 10,
    "LG and PSR: the bank 5 tiles off pays in charge (LG lights its circle), not the petrol generator wired in 45 off")
LGEE.generatorRange = function() return 4 end
local lbAh = lb.charge
gain(lo6, v6, 1)
check(c6.src == "generator" and lb.charge == lbAh and near(10 - wsq.gen.fuel, 11.5 * T.fuelPerKwh(), 1e-9),
    "LG and PSR: the bank's circle short of the charger (its cover elsewhere): the petrol generator wired in pays")
LGEE = nil
C.unplug(p6, v6)
SandboxVars.GeneratorTileRange = range0

-- a bank tile with no container (PSR skips one, PowerBankObject_Server.lua:1667,1721): no source, no lock-out
local nc = bank(3700, 3000, 4800, 4800)
nc.box = nil
check(T.generatorAt(3700, 3000, 0) == nil and T.generatorAt(3005, 3000, 0) ~= nil,
    "a bank with no container: it powers nothing, the other banks still do")

LGEE = { isForeignGenerator = function() return true end } -- LG lists every solar bank as foreign
check(T.generatorAt(3510, 3000, 0) ~= nil, "LG marking the PSR bank foreign: it still powers and pays in charge")
LGEE = nil
bank(3600, 3000, 100, 100)
list[#list] = nil -- a bank tile PSR has no record of
check(T.generatorAt(3600, 3000, 0) == nil and T.generatorAt(3510, 3000, 0) ~= nil,
    "a bank tile PSR has not registered: no source, and no lock-out of the banks it knows")

-- fail closed: a PSR whose names do not match pays nothing and powers nothing, logged once; the bank is never left
-- debited for charge the car did not get
logs, log0 = {}, T.log
T.log = function(m) logs[#logs + 1] = m end
local lo5, v5, c5, p5 = plugAt(3000, 3000, 10, HOUSE)
local function closed(label)
    local before = pb.charge
    logs = {}
    dk = gain(lo5, v5, 1)
    check(dk == 0 and c5.paused == "nopower" and pb.charge == before and bg.fuel == 5 and #logs == 1
        and logs[1]:find("PSR battery bank", 1, true), label .. ": no charge, nopower, the bank untouched, one log line")
    assert(loadfile(SOLAR))() -- a fresh session for the next case
end
pb.charge = 4800
H.gosByName = {}
closed("PSR's system not found")
H.gosByName = { psr_powerbank = psr }
C.settle(lo5, H.hours())
pb.PSR_coverRect = {}
closed("its cover's fields renamed")
pb.PSR_coverRect = nil
TS.ChargeFuelMultiplier = 0
C.settle(lo5, H.hours())
pb.PSR_coverRect = {}
closed("the same with charging free of cost")
TS.ChargeFuelMultiplier = 1
pb.PSR_coverRect = nil
H.gosByName = { psr_powerbank = setmetatable({ distributeCharge = false }, { __index = psr }) }
closed("its distributeCharge gone")
H.gosByName = { psr_powerbank = psr }
C.settle(lo5, H.hours())
local ub = pb.updateBatteries
pb.updateBatteries = function() error("renamed field") end
closed("updateBatteries throwing mid-write")
pb.updateBatteries = ub
H.gosByName = { psr_powerbank = setmetatable({ getNetworkStats = function() return {}, 0 end }, { __index = psr }) }
local err0, raised = error, 0
error = function(...) raised = raised + 1 return err0(...) end
closed("getNetworkStats returning no numbers")
error = err0
check(raised == 0, "no numbers: locked without error(), as a caught one still lands in the engine's error list")
H.gosByName = { psr_powerbank = setmetatable({ getLuaObjectCount = false }, { __index = psr }) }
logs = {}
check(T.Solar.find(3500, 3000, 0) == nil and #logs == 1 and logs[1]:find("PSR battery bank", 1, true),
    "its object index gone: the cover search finds nothing and says so once")
assert(loadfile(SOLAR))()
H.gosByName = { psr_powerbank = psr }
-- an ISA build that does not run on 42.22 (BETA / B42.13 / -Fix, ids ISA, ISA-Fix; issue #14), without PSR: the same
-- tile is a plain generator as before issue #13
H.mods.PSR, H.mods.ISA = nil, true
logs, pb.charge, bg.fuel = {}, 4800, 5
dk = gain(lo5, v5, 1)
check(dk > 0 and c5.src == "generator" and bg.fuel < 5 and pb.charge == 4800 and #logs == 0,
    "the bank tile with ISA BETA (id ISA), no PSR: a generator billed in fuel, nothing locked or logged")
H.mods.PSR, H.mods.ISA, bg.fuel = true, nil, 5
C.unplug(p5, v5)

H.section("Immersive Solar Arrays [B42 MP] battery bank (issue #14)")
-- ISA_42: the same tile, its own system (isa_powerbank), one bank and no network, no consumption multiplier; its
-- record and its items both written (ISA rereads the items on a move and daily, PowerBankSystem_Server.lua:217-256)
H.mods.PSR, H.mods.ISA_42 = nil, true
SandboxVars.PSR.consumptionMultiplier = 300 -- PSR's sandbox left in the save: never ISA's rate
local ilist, isa = {}, {}
function isa:getLuaObjectAt(x, y, z)
    for _, p in ipairs(ilist) do if p.x == x and p.y == y and p.z == z then return p end end
end
H.gosByName = { isa_powerbank = isa, psr_powerbank = psr }
local function isaBank(x, y, cap, charge)
    local p, g = bank(x, y, cap, charge)
    list[#list] = nil
    ilist[#ilist + 1] = p
    p.box.items = { battery(cap, cap > 0 and charge / cap or 0, "ISA_maxCapacity") }
    return p, g
end
local ib, ig = isaBank(4005, 3000, 4800, 4800)
ib.links = { pb } -- a PSR network field on an ISA record: ISA has no network, never followed
pb.charge = 4800
local lo7, v7, c7, p7 = plugAt(4000, 3000, 10, HOUSE)
check(c7.power == "solar" and c7.src == "solar", "an ISA_42 bank in range, the grid gone: the Wall Connector runs on it")
dk = gain(lo7, v7, 1)
check(near(dk, 11.5, 1e-6) and near(4800 - ib.charge, 11.5 * AH, 1e-6) and ig.fuel == 5 and pb.charge == 4800,
    string.format("1 h on ISA: the car +%.2f kWh, the bank -%.2f Ah (12 V, no PSR multiplier), its fuel never billed",
        dk, 4800 - ib.charge))
check(near(ib.box.items[1].uses, ib.charge / 4800, 1e-12) and ib.saves >= 1 and ib.regens == 0,
    "written as ISA's pass writes it: the battery at the new charge, saved and sent; updateGenerator not called")
-- a battery put in whose move ISA has not counted yet (its MP refresh lags up to 60 ticks): counted before paying
ib.charge = 1
ib.box.items[1].uses, ib.box.items[2] = 1 / 4800, battery(1000, 1, "ISA_maxCapacity")
dk = gain(lo7, v7, 1)
check(near(dk, 11.5, 1e-6) and ib.batteries == 2 and ib.maxcapacity == 5800 and near(ib.charge, 1001 - 11.5 * AH, 1e-6),
    string.format("a 1000 Ah battery ISA has not counted: counted first, the car +%.2f kWh", dk))
ib.box.items[2] = nil
ib.batteries, ib.maxcapacity = 1, 4800
-- record and battery apart with the same count and capacity, which ISA cannot tell apart (Codex review 2026-12-13):
-- swapped for an emptier battery its refresh has not counted, the record still full: the battery's 480 Ah pays
B.part(v7):setContainerContentAmount(10)
ib.charge, ib.box.items[1].uses = 4800, 0.1
C.settle(lo7, H.hours())
dk = gain(lo7, v7, 1)
check(near(dk, 480 / AH, 1e-6) and near(ib.charge, 4320, 1e-6) and ib.box.items[1].uses == 0 and c7.paused == "nopower",
    string.format("a swap to a 480 Ah battery ISA has not counted: the car +%.2f kWh, not the record's 4800 Ah", dk))
-- back loaded after ISA's unloaded pass grew only the record: the battery's half pays, both lose the take
ib.charge, ib.box.items[1].uses = 4800, 0.5
C.settle(lo7, H.hours())
dk = gain(lo7, v7, 1)
check(near(dk, 11.5, 1e-6) and near(ib.charge, 4800 - 11.5 * AH, 1e-6)
    and near(ib.box.items[1].uses, (2400 - 11.5 * AH) / 4800, 1e-9),
    "the record ahead of a half battery (a reload): 11.5 kWh, the record and the battery each less 958 Ah")
-- the battery ahead of the record (ISA's unloaded pass ran the record down): the record's 50 Ah pays, and each view
-- keeps the rest it had for ISA to settle as it would without us (ReviewGemini 2026-12-13)
ib.charge, ib.box.items[1].uses = 50, 1
C.settle(lo7, H.hours())
dk = gain(lo7, v7, 1)
check(near(dk, 50 / AH, 1e-6) and ib.charge == 0 and near(ib.box.items[1].uses, 4750 / 4800, 1e-9),
    "the battery ahead of a 50 Ah record: 50 Ah worth, the record 0, the battery less 50 Ah")
-- the car's own loads on an ISA bank: at its rate, PSR's multiplier left in the save never applies
ib.charge, ib.box.items[1].uses, ig.on = 4800, 1, true -- ISA's own rule switched it off at 0 above
C.settle(lo7, H.hours())
c7.fed = 2
local f0 = ib.charge
gain(lo7, v7, 1)
check(near(f0 - ib.charge, 13.5 * AH, 1e-6) and c7.fed == nil, "its loads on ISA: 2 kWh more, at 83 Ah per kWh")
-- a write failing partway: record and battery put back, the car gets nothing, ISA locked with one log line
local save0 = ib.saveData
ib.saveData = function() error("renamed field") end
logs = {}
local b0, u0 = ib.charge, ib.box.items[1].uses
dk = gain(lo7, v7, 1)
check(dk == 0 and ib.charge == b0 and ib.box.items[1].uses == u0 and #logs == 1
    and logs[1]:find("ISA battery bank", 1, true), "saveData throwing mid-write: put back, no charge, one log line")
ib.saveData = save0
assert(loadfile(SOLAR))()
C.settle(lo7, H.hours())
ib.charge, ib.box.items[1].uses, ib.regens = 100, 100 / 4800, 0
-- run dry: the car gets what the bank had; ISA's own rule (updateGenerator) switches it off
B.part(v7):setContainerContentAmount(10)
dk = gain(lo7, v7, 1)
check(near(dk, 100 / AH, 1e-6) and ib.charge == 0 and ib.regens == 1 and not ig.on and c7.paused == "nopower",
    string.format("a 100 Ah ISA bank: the car +%.2f kWh, the bank 0 and off, nopower", dk))
ib.charge, ib.box.items[1].uses, ig.on = 4800, 1, true
ib.conGenerator = { ison = true } -- its backup generator running: ISA does not drain the bank (:88)
check(T.generatorAt(4005, 3000, 0) == nil, "ISA's backup generator running: the bank is no source")
ib.conGenerator = false
dk = gain(lo7, v7, 1)
check(near(dk, 11.5) and near(4800 - ib.charge, dk * AH), "ISA's first bill after a refill is unchanged by PSR #17")
-- ISA's timed action switch (ISA_ActivatePowerBank: x, y, z, ActivatePowerbank.lua:7-20): settled under the old state
local iswitch = { complete = function(self)
    local p = isa:getLuaObjectAt(self.x, self.y, self.z)
    p.on = self.activate
    p:updateGenerator()
    return true
end }
C.aroundGenerator(iswitch, "ISA_ActivatePowerBank")
local k7, beforeSwitch = B.kwh(B.part(v7)), ib.charge
H.setHours(H.hours() + 0.5)
iswitch.complete({ x = 4005, y = 3000, z = 0, activate = false })
check(near(B.kwh(B.part(v7)) - k7, 5.75, 1e-6) and near(beforeSwitch - ib.charge, 5.75 * AH, 1e-6) and c7.paused == "nopower",
    "switched off by ISA's action 30 min in: those 30 min paid by the bank, nopower from then")
-- its status window's command (PowerBankSystem_Commands.lua:132-141), wrapped once every file has loaded
local cmds = { activatePowerbank = function(_, args)
    local p = type(args.pb) == "table" and isa:getLuaObjectAt(args.pb.x, args.pb.y, args.pb.z)
    if not p then return end
    p.on = args.activate
    p:updateGenerator()
end }
local req0 = require
require = function(name)
    if name == "ImmersiveSolarArrays/PowerBank/PowerBankSystem_Server" then return { Commands = cmds, instance = isa } end
    return req0(name)
end
C.aroundIsaCommand()
require = req0
cmds.activatePowerbank(nil, { pb = { x = 4005, y = 3000, z = 0 }, activate = true })
check(ig.on and c7.power == "solar" and c7.src == "solar", "switched back on by ISA's status window: charging on it again")
local a7 = ib.charge
H.setHours(H.hours() + 0.5)
cmds.activatePowerbank(nil, { pb = { x = 4005, y = 3000, z = 0 }, activate = false })
check(near(a7 - ib.charge, 5.75 * AH, 1e-6) and c7.paused == "nopower",
    "switched off by its status window 30 min in: those 30 min paid, nopower from then")
local settles, around0 = 0, C.settleAround
C.settleAround = function(...) settles = settles + 1 return around0(...) end
H.setHours(H.hours() + 0.5)
cmds.activatePowerbank(nil, { pb = { x = 4005, y = 3000, z = 0 }, activate = false }) -- its Update button
cmds.activatePowerbank(nil, { pb = { x = 4100, y = 3000, z = 0 }, activate = true }) -- no bank there
cmds.activatePowerbank(nil, { pb = "junk" })
check(settles == 0, "its Update button resending the state, a square with no bank, a malformed command: no settle")
cmds.activatePowerbank(nil, { pb = { x = 4005, y = 3000, z = 0 }, activate = true })
cmds.activatePowerbank(nil, { pb = { x = 4005, y = 3000, z = 0 }, activate = false })
check(settles == 2 and not ib.on, "two flips in one game minute: the first settles before and after, the second not")
C.settleAround = around0
ib.on, ig.on = true, true
-- fail closed per mod: an ISA whose names do not match locks ISA out, logged once; PSR keeps paying
logs = {}
H.gosByName = { isa_powerbank = setmetatable({ getLuaObjectAt = false }, { __index = isa }), psr_powerbank = psr }
local before = ib.charge
dk = gain(lo7, v7, 1)
check(dk == 0 and c7.paused == "nopower" and ib.charge == before and ig.fuel == 5 and #logs == 1
    and logs[1]:find("ISA battery bank", 1, true), "ISA's system API gone: no charge, nopower, untouched, one log line")
H.mods.PSR = true
check(T.solarKind(ig) == "psr", "PSR and ISA_42 both on (their mod.info forbid it): the tile is PSR's")
H.mods.ISA_42 = nil
H.gosByName = { psr_powerbank = psr }
pb.charge = 4800
check(T.generatorAt(3005, 3000, 0) ~= nil, "ISA locked out: a PSR bank still powers (its own lock)")
assert(loadfile(SOLAR))()
C.unplug(p7, v7)
T.log, H.gosByName, SandboxVars.PSR, TS.ChargeFuelMultiplier, H.mods.PSR = log0, nil, nil, mul0, nil
end

H.section("Live Wire (issue #15)")
do -- its inverters light squares with no generator on them: the chargers are its registered consumer (LiveWire.lua)
local LWF = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/shared/MinidoracatTesla/LiveWire.lua"
local TS = SandboxVars.MinidoracatTesla
local mul0 = TS.ChargeFuelMultiplier
TS.ChargeFuelMultiplier = 1
local logs, log0 = {}, T.log
T.log = function(m) logs[#logs + 1] = m end
-- Live Wire's API as far as LiveWire.lua uses it (LW_API.lua): one network "inv1" covering 20 tiles round (4000, 3000, 0)
local net = { maxW = 1500, demand = 0, powered = true, state = "on", scale = 1, ix = 4000 }
local reg, linked, cut, isos, calls = nil, {}, {}, {}, {}
local hist = { log = {}, log0 = true, since = 0, panelLog = {} }
local API = { version = 1 }
function API.registerConsumer(id, d) reg = { id = id, d = d }; return true end
function API.estimateWatts(w) return w * net.scale end
function API.gridAt(x, y, z)
    if z ~= 0 or math.abs(x - 4000) > 20 or math.abs(y - 3000) > 20 then return nil end
    local own = 0 -- the demand Live Wire measured holds the chargers' reported draw (consumerChanged measures again)
    for _, i in ipairs(isos) do own = own + API.estimateWatts(reg.d.powerConsumption(i)) end
    return { inverter = { id = "inv1", maxW = net.maxW, powered = net.powered, state = net.state }, demand = net.demand + own }
end
function API.inverter(id) return id == "inv1" and { id = "inv1", x = net.ix, y = 3000, z = 0 } or nil end
function API.consumerPowered(i) return net.powered and net.state == "on" and not cut[i] end
function API.consumerLink(i) return linked[i] end
function API.consumerChanged(i) calls[#calls + 1] = reg.d.powerConsumption(i); return 1 end
LiveWire = { API = API, Registry = { data = { powerHistory = { inv1 = hist } } } }
H.stub("LiveWire/LW_API")
H.mods.batman_LiveWire = true
assert(loadfile(LWF))()
local LW = T.LiveWire
check(LW.API == API and reg and reg.id == "MinidoracatTeslaCharger" and #reg.d.sprites == 20
    and reg.d.category == "charger" and reg.d.circuit == "equipment" and reg.d.link.level == 3,
    "registered with Live Wire: every idle and plugged charger tile, a wireable equipment-circuit charger")
local function plugAt(x, y, kwh, o, sprite)
    local lo_, iso_ = charger(x, y, o, sprite)
    isos[#isos + 1] = iso_
    local v_ = car(kwh, x + 2.5, y + 3.5)
    local p_ = H.player({ name = "own", keys = { [77] = true }, x = x + 1, y = y + 2 })
    C.plug(p_, v_, iso_)
    return lo_, v_, B.part(v_):getModData().chg, p_, iso_
end
local function gain(lo_, v_, h)
    local k = B.kwh(B.part(v_))
    H.setHours(H.hours() + h)
    C.settle(lo_, H.hours())
    return B.kwh(B.part(v_)) - k
end
local HOUSE = { room = {}, elec = true }
local gsq = square(4005, 3000, 0, HOUSE)
local pg = generator(10, true)
gsq.gen = pg
local scans, fg = 0, C.findGenerator
C.findGenerator = function(...) scans = scans + 1; return fg(...) end

H.setHours(5000) -- the grid long gone
local lo1, v1, c1, p1 = plugAt(4000, 3000, 10, HOUSE)
check(c1.power == "livewire" and c1.src == "livewire" and c1.lw == "inv1" and near(c1.kw, 1.2) and lo1.lwW == 1200
    and scans == 0, "in an inverter's area with a petrol generator in range too: Live Wire first, 80 % of 1500 W, no scan")
check(#calls == 2 and calls[1] == 0 and calls[2] == 1200,
    "its draw reported: measured at the old draw, then at the new one")
local dk = gain(lo1, v1, 1 / 6)
check(near(dk, 0.2) and pg.fuel == 10 and #calls == 2, "10 minutes: 1.2 kWh/h x 1/6 h, no fuel, an unchanged draw not reported")
net.demand = 600
dk = gain(lo1, v1, 1 / 6)
check(near(dk, 0.2) and near(c1.kw, 0.6) and lo1.lwW == 600 and calls[3] == 1200 and calls[4] == 600,
    "a 600 W load came on: the stretch at the 1.2 kW it was billed, then 1200 W - 600 W = 0.6 kW")
local h0 = H.hours()
hist.log = { { t = h0 + 1 / 60, on = false }, { t = h0 + 3 / 60, on = true } }
dk = gain(lo1, v1, 1 / 6)
check(near(dk, 0.6 * 8 / 60), "the network down 2 of the 10 minutes in its power history: 8 minutes booked")
h0 = H.hours()
hist.panelLog = { { t = h0, off = true }, { t = h0 + 1 / 12, off = false } }
dk = gain(lo1, v1, 1 / 6)
check(near(dk, 0.6 / 12), "its equipment circuit cut for 5 minutes: 5 minutes booked")
c1.fed = 0.5
dk = gain(lo1, v1, 1 / 6)
check(near(dk, 0.1 - 0.5) and c1.fed == nil, "the car's own loads on Live Wire: off its own pack, the charge refills it")
net.maxW, net.demand = 4500, 0
dk = gain(lo1, v1, 1 / 6)
check(near(dk, 0.1) and near(c1.kw, 3.6) and lo1.lwW == 3600, "a 4500 W cabinet with nothing else on: 3.6 kW")
net.scale = 2
gain(lo1, v1, 1 / 6)
check(near(c1.kw, 1.8) and lo1.lwW == 1800, "Live Wire's PowerScale 2: each kW billed 2000 W, 1.8 kW")
net.scale, TS.ChargeFuelMultiplier = 1, 2
gain(lo1, v1, 1 / 6)
check(near(c1.kw, 1.8) and lo1.lwW == 3600, "ChargeFuelMultiplier 2: 2000 W reported per kW, 1.8 kW")
TS.ChargeFuelMultiplier = 0
gain(lo1, v1, 1 / 6)
check(near(c1.kw, T.chargerKw("WallConnector", v1)) and lo1.lwW == nil,
    "ChargeFuelMultiplier 0: nothing billed, nothing held back")
TS.ChargeFuelMultiplier, net.maxW, net.demand = 1, 1500, 1500
gain(lo1, v1, 1 / 6)
check(c1.paused == "nopower" and c1.power == "livewire" and c1.src == nil and c1.kw == 0 and lo1.lwW == nil,
    "its other loads past 80 % of the capacity: nopower on Live Wire, nothing drawn")
for _, o in pairs(SYS.objs) do if o ~= lo1 then C.unschedule(o) end end -- the earlier sections' chargers
check(near(C.nextDue(), H.hours() + C.LW_STEP_H), "no spare capacity: re-checked at Live Wire's next step, not an hour on")
dk = gain(lo1, v1, 1)
check(dk == 0, "no spare capacity: nothing booked")
net.demand, net.powered = 0, false
gain(lo1, v1, 1)
check(c1.power == "generator" and c1.lw == nil and lo1.lwW == nil and scans > 0,
    "the network down: the petrol generator in range takes over")
pg.on = false
gain(lo1, v1, 1)
check(c1.power == nil and c1.paused == "nopower", "the generator off too: no power")
net.powered = true
gain(lo1, v1, 1)
check(c1.power == "livewire" and near(c1.kw, 1.2) and lo1.lwW == 1200, "the network back: Live Wire again")
-- a restart: lwW is not saved, while Live Wire's demand (its ModData) still holds the 1200 W measured before it
lo1.lwW, net.demand = nil, 1200
gain(lo1, v1, 1 / 6)
check(c1.paused == "nopower" and near(C.nextDue(), H.hours() + C.LW_STEP_H),
    "after a restart its own old draw is still in Live Wire's demand: no room yet, re-checked at Live Wire's next step")
net.demand = 0
gain(lo1, v1, 1 / 6)
check(near(c1.kw, 1.2) and lo1.lwW == 1200, "Live Wire measured again: 1.2 kW")
net.ix = 4002 -- no square loaded there: Live Wire would not measure the charger's draw (LW_Simulation.lua measureDemand)
gain(lo1, v1, 1 / 6)
check(c1.power ~= "livewire" and lo1.lwW == nil, "the inverter's square not loaded: not Live Wire, its draw would go unbilled")
net.ix = 4000
gain(lo1, v1, 1 / 6)
cut[lo1.iso] = true
gain(lo1, v1, 1 / 6)
check(c1.power == nil and lo1.lwW == nil, "a circuit or breaker of Live Wire's cuts the charger: no power, no draw")
cut[lo1.iso] = nil
gain(lo1, v1, 1 / 6)
C.unplug(p1, v1)
check(B.part(v1):getModData().chg == nil and lo1.lwW == nil and calls[#calls] == 0, "unplugged: Live Wire bills it no more")

-- a Mobile Connector outdoors: off the wiring, only wired to the inverter by Live Wire
local lo2, v2, c2, p2, iso2 = plugAt(4015, 3000, 10, {}, "minidoracat_tesla_01_8")
check(c2.power == nil and not T.chargerPowered("MobileConnector", lo2.iso:getSquare(), iso2),
    "a Mobile Connector outdoors in the area, not wired: no power, as the menu says")
linked[iso2] = "inv1"
gain(lo2, v2, 1 / 6)
check(c2.power == "livewire" and near(c2.kw, 1.2) and T.chargerPowered("MobileConnector", lo2.iso:getSquare(), iso2),
    "wired to the inverter: Live Wire powers it outdoors, and the menu says so")
C.unplug(p2, v2)

-- a Supercharger: the DC curve under the room the network has
net.maxW = 1e6
local lo3, v3, c3, p3 = plugAt(4020, 3000, 66, HOUSE, "minidoracat_tesla_01_16")
local want = B.chargeKwAt({ kw = T.chargerKw("Supercharger", v3), peak = c3.peak }, B.capacity(B.part(v3)), 66)
check(c3.power == "livewire" and want < T.chargerKw("Supercharger", v3) and near(c3.kw, want) and near(lo3.lwW, want * 1000),
    string.format("a Supercharger at 84 %%: billed for its DC curve now (%.1f kW), not its peak", want))
C.unplug(p3, v3)
net.maxW = 1500

-- Live Wire's backup generator: its fuel is Live Wire's
local bsq = square(4030, 3000, 0, HOUSE)
local bg = generator(10, true)
bg:getModData().LiveWireBackup = { id = "b1" }
bsq.gen = bg
check(T.generatorAt(4030, 3000, 0) == nil, "Live Wire's backup generator: never a petrol source of ours")

-- the power history (LW.onHours)
SandboxVars.LiveWire = { SimulateUnloaded = false }
hist.log, hist.panelLog = {}, {}
check(LW.onHours("inv1", 10, 12, true, true) == 0 and LW.onHours("inv1", 10, 12, false, true) == 2,
    "SimulateUnloaded off: nothing ran while the car was away (fresh), the rest as the history says")
LiveWire.Config = { get = function(n) if n == "SimulateUnloaded" then return false end end }
SandboxVars.LiveWire = { SimulateUnloaded = true } -- stale in single player after the in-game editor (LW_Config.lua)
check(LW.onHours("inv1", 10, 12, true, true) == 0, "SimulateUnloaded read live from Live Wire's options, not SandboxVars")
LiveWire.Config, SandboxVars.LiveWire = nil, nil
hist.since = 11
check(LW.onHours("inv1", 10, 12, false, true) == 1, "nothing before the history starts")
hist.since = 0
hist.log = { { t = 9, on = true }, { t = 10.5, on = false }, { t = 11.5, on = true } }
hist.panelLog = { { t = 11, off = true }, { t = 11.25, off = false }, { t = 11.6, off = true }, { t = 11.8, off = false } }
check(near(LW.onHours("inv1", 10, 12, false, true), 0.8),
    "the network down 10.5-11.5 and its equipment circuit cut 11-11.25 and 11.6-11.8: 0.8 of 2 hours")
hist.log, hist.panelLog = {}, {}
logs = {}
LiveWire.Registry.data.powerHistory.inv1 = { log = "renamed" }
check(LW.onHours("inv1", 10, 12, false, true) == 2 and LW.onHours("inv1", 10, 12, true, true) == 0
    and LW.onHours("inv1", 10, 12, false, false) == 0 and #logs == 1 and logs[1]:find("Live Wire power history", 1, true),
    "a history not as expected: the stretch if on now, never an absence, logged once")
LiveWire.Registry.data.powerHistory.inv1 = hist

-- fail closed: no Live Wire API we know, no registration
local function reload(label)
    logs = {}
    assert(loadfile(LWF))()
    check(T.LiveWire == LW and LW.API == nil and #logs == 1, label .. ": Live Wire not used, logged once")
end
API.version = 2
reload("its API version 2")
API.version = 1
local rc = API.registerConsumer
API.registerConsumer = function() return false, "registration_closed" end
reload("its registration closed")
API.registerConsumer = rc
API.consumerChanged = nil
reload("its consumerChanged gone")
H.mods.batman_LiveWire = nil
assert(loadfile(LWF))()
check(LW.API == nil and T.generatorAt(4030, 3000, 0) == bg, "Live Wire not loaded: its backup is a plain generator again")
C.findGenerator, T.log, LiveWire, TS.ChargeFuelMultiplier = fg, log0, nil, mul0
end

H.section("cable length")
v3.x, v3.y = 400.5 + 7, 400.5
H.setHours(126)
C.settle(lo3, H.hours())
check(B.part(v3):getModData().chg == nil and lo3.vid == false, "towed beyond 6 tiles: auto-unplugged")
local lo4, iso4 = charger(500, 500, { room = {} })
local v4 = car(5, 500.5, 500.5)
C.plug(H.player({ name = "own", keys = { [77] = true }, x = 501, y = 501 }), v4, iso4)
T.Sentry = T.Sentry or {}
local realSentry1, sentryPower = T.Sentry.settle, nil
T.Sentry.settle = function(veh) local c = B.part(veh):getModData().chg; sentryPower = c and c.power or "unplugged" end
v4.x = 500.5 + 6.5
T.Update.Battery(v4, B.part(v4), 1)
T.Sentry.settle = realSentry1
check(B.part(v4):getModData().chg == nil, "battery part update also unplugs when the cable no longer reaches")
check(sentryPower == "grid", "auto-unplug books sentry standby first, while the charger still powers it")

H.section("plug guards")
local lo5, iso5 = charger(600, 600, { room = {} })
local v5 = car(5, 600.5 + 8, 600.5)
local p5 = H.player({ name = "own", keys = { [77] = true }, x = 601, y = 601 })
H.sent = {}
C.plug(p5, v5, iso5)
check(H.sent[#H.sent].args.reason == "CABLE_SHORT" and B.part(v5):getModData().chg == nil, "too far for the cable: refused")
v5.x = 602.5
v5.running, v5.speed = true, 5
C.plug(p5, v5, iso5)
check(H.sent[#H.sent].args.reason == "MOVING" and B.part(v5):getModData().chg == nil, "rolling at 5 km/h: refused MOVING")
v5.speed = 0.5
C.plug(p5, v5, iso5)
local chg5 = B.part(v5):getModData().chg
check(chg5 ~= nil and chg5.src == "grid" and chg5.power == "grid", "stopped with the motor running: plugged in and charging (owner's manual, Shifting)")
check(T.CheckEngine.Battery(v5, B.part(v5)) == true, "plugged in: the car can still be started")
local k5 = B.kwh(B.part(v5))
T.Update.Battery(v5, B.part(v5), 10)
check(B.kwh(B.part(v5)) == k5, "plugged into a powered charger: the running motor's standby leaves the pack alone")
C.unplug(p5, v5)
v5.running, v5.speed = false, 0
H.sent = {}
v5.locked = true
C.plug(H.player({ name = "mal", x = 601, y = 601 }), v5, iso5)
check(H.sent[#H.sent].args.reason == "CAR_LOCKED", "no key, car locked, no VehicleManager: refused CAR_LOCKED")
v5.locked = false
C.plug(p5, v5, iso5)
local v6 = car(5, 601.5, 602.5)
C.plug(p5, v6, iso5)
check(H.sent[#H.sent].args.reason == "CHARGER_BUSY" and B.part(v6):getModData().chg == nil, "second car on a busy charger: refused")
local touched = 0
MinidoracatVehicleManager = { Parked = { touch = function() touched = touched + 1 end } }
MinidoracatVehicleManagerAPI = { canUse = function(p, veh, perm) return perm == "FUEL" and p == p5, "OK" end }
C.unplug(p5, v5)
C.plug(p5, v6, iso5)
check(B.part(v6):getModData().chg ~= nil and touched == 0,
    "VehicleManager: FUEL right checked; plug / unplug change no part condition, so no Parked.touch (it would rebase the whole car)")
MinidoracatVehicleManager, MinidoracatVehicleManagerAPI = nil, nil

H.section("relink after restart")
local sentrySettled = 0
T.Sentry = T.Sentry or {}
local realSentry = T.Sentry.settle
T.Sentry.settle = function() sentrySettled = sentrySettled + 1 end
local md6 = B.part(v6):getModData()
-- restart: vehicle ids are reallocated, the charger loses vid, the schedule is empty
H.removeVehicle(v6)
lo5.vid = nil
C.unschedule(lo5)
v6.id = 9001
local reg = H.vehicle({ id = 9001 })
reg.parts, reg.x, reg.y, reg._class = v6.parts, v6.x, v6.y, "BaseVehicle"
reg.getAttachmentWorldPos = v6.getAttachmentWorldPos
H.setHours(H.hours() + 1)
local before = B.kwh(B.part(reg))
H.fire("OnSpawnVehicleEnd", reg)
check(lo5.vid == 9001 and C.activeCount() >= 1, "vehicle load relinks the charger to the new id")
check(B.kwh(B.part(reg)) > before and sentrySettled == 1, "relink settles the offline hour and calls Sentry.settle")
local gone = car(5, 700.5, 700.5)
square(700, 700, 0, { elec = true }) -- a generator powers the square, but the charger is gone
B.part(gone):getModData().chg = { x = 700, y = 700, z = 0, kind = "WallConnector", last = 1, target = 90, power = "grid" }
local goneFree, h0 = nil, H.hours()
T.Sentry.settle = function(_, _, freeUntil) goneFree = freeUntil end
H.setHours(400) -- loaded again after the 336 grid shut-off
H.fire("OnSpawnVehicleEnd", gone)
H.setHours(h0)
check(B.part(gone):getModData().chg == nil, "charger gone while offline: the link is cleared on load")
check(goneFree == 336, "charger gone, square still powered: sentry standby free only to the grid shut-off (no generator takeover)")
T.Sentry.settle = realSentry

H.section("charger removed")
lo5:aboutToRemoveFromSystem()
check(B.part(reg):getModData().chg == nil and not lo5.vid, "picking up the charger unplugs the car")

H.section("mobile connector")
local MC = T.Chargers.MobileConnector
check(MC.kw == 7.6 and MC.cableTiles == 5 and MC.item == "Base.MinidoracatTesla_MobileConnector",
    "Mobile Connector: 7.6 kW, 5-tile cable (official 32 A / 240 V, 6 m)")
check(near(T.fuelPerKwh(), T.GEN_FUEL_PER_KWH * 0.1, 1e-15) and near(T.GEN_FUEL_PER_KWH * 78.4 * 0.1, 10, 1e-9),
    "user 2026-10-28: at the default GeneratorFuelConsumption 0.1, a Model Y 0 -> 100 % (78.4 kWh) burns one 10 L tank")
local mo, miso = charger(800, 800, { room = {} }, "minidoracat_tesla_01_10")
check(mo.kind == "MobileConnector" and mo.facing == "N", "sprite 10 is a north-facing Mobile Connector")
local mp = H.player({ name = "own", keys = { [77] = true }, x = 801, y = 801 })
local mv = car(10, 800.5 + 5.2, 800.5)
H.sent = {}
C.plug(mp, mv, miso)
check(H.sent[#H.sent].args.reason == "CABLE_SHORT" and B.part(mv):getModData().chg == nil, "5.2 tiles: beyond the 5-tile cable, refused")
mv.x = 800.5 + 4.8
H.sent = {}
mv.locked = true
C.plug(H.player({ name = "mal", x = 801, y = 801 }), mv, miso)
check(H.sent[#H.sent].args.reason == "CAR_LOCKED" and B.part(mv):getModData().chg == nil, "in reach, no key, car locked: refused CAR_LOCKED, nothing changes")
mv.locked = false
H.setHours(150)
C.plug(mp, mv, miso)
local mchg = B.part(mv):getModData().chg
check(mchg ~= nil and mchg.kind == "MobileConnector" and near(mchg.kw, 7.6, 1e-9) and mchg.src == "grid",
    "4.8 tiles indoors on the grid: plugged, chg.kw 7.6 (the card and the app read it)")
H.setHours(152)
C.settle(mo, H.hours())
check(near(B.kwh(B.part(mv)), 10 + 2 * 7.6, 1e-6), "2 h on the grid adds 15.2 kWh")
C.unplug(mp, mv)
-- outdoors, no generator: no power, no charge
local mo2, miso2 = charger(820, 800, {}, "minidoracat_tesla_01_8")
local mv2 = car(5, 822.5, 800.5)
H.setHours(160)
C.plug(H.player({ name = "own", keys = { [77] = true }, x = 821, y = 801 }), mv2, miso2)
H.setHours(165)
C.settle(mo2, H.hours())
local mchg2 = B.part(mv2):getModData().chg
check(mchg2.paused == "nopower" and mchg2.power == nil and B.kwh(B.part(mv2)) == 5, "outdoors without a generator: paused=nopower, no energy")
-- Mobile Connector power (decisions.md 2026-10-28): indoors on the building wiring like the Wall Connector; anywhere
-- else only a running generator up to genTiles (2, same floor, Chebyshev) away, plugged straight in
check(MC.genTiles == 2 and WC.genTiles == nil, "Mobile Connector plugs straight into a generator up to 2 tiles away; the Wall Connector never does")
local MRATE = 7.6 * T.fuelPerKwh()
local function mplug(x, y, o, h)
    local lo_, iso_, sq_ = charger(x, y, o, "minidoracat_tesla_01_9")
    local v_ = car(5, x + 2.5, y + 0.5)
    H.setHours(h)
    C.plug(H.player({ name = "own", keys = { [77] = true }, x = x + 1, y = y + 1 }), v_, iso_)
    return lo_, v_, sq_, B.part(v_):getModData().chg
end
-- outdoors inside a generator's power range (the square has electricity), generator 5 tiles away: no power
local mo3, mv3, msq3, mchg3 = mplug(840, 800, { elec = true }, 170)
local mgen = square(845, 800, 0)
mgen.gen = generator(10, true)
H.setHours(173)
C.settle(mo3, H.hours())
check(mchg3.paused == "nopower" and mchg3.power == nil and B.kwh(B.part(mv3)) == 5 and mgen.gen.fuel == 10,
    "outdoors in a generator's range but 5 tiles from it: no power, no charge, its fuel untouched")
check(not T.chargerPowered("MobileConnector", msq3) and T.chargerPowered("WallConnector", msq3),
    "the menu's power check agrees; a Wall Connector on that square would take the generator's range")
-- the generator moves next to it (Chebyshev 2, diagonal): plugged straight in, burns that generator's fuel
mgen.gen = nil
local mgen2 = square(842, 802, 0)
mgen2.gen = generator(10, true)
H.setHours(174)
C.settle(mo3, H.hours())
check(mchg3.src == "generator" and mchg3.power == "generator" and near(B.kwh(B.part(mv3)), 5 + 7.6, 1e-6),
    "generator 2 tiles away (diagonal): 1 h at 7.6 kW")
check(near(mgen2.gen.fuel, 10 - MRATE, 1e-9) and near(MRATE, 7.6 * T.GEN_FUEL_PER_KWH * 0.1, 1e-12),
    "that generator burned 7.6 x GEN_FUEL_PER_KWH x GeneratorFuelConsumption for the hour")
check(T.chargerPowered("MobileConnector", msq3), "the menu's power check sees the generator next to it")
mgen2.gen.on = false
local k3 = B.kwh(B.part(mv3))
H.setHours(175)
C.settle(mo3, H.hours())
check(B.kwh(B.part(mv3)) == k3 and mchg3.paused == "nopower" and mchg3.power == nil, "generator switched off: no charge, paused=nopower")
mgen2.gen.on, mgen2.gen.fuel = true, 0
H.setHours(176)
C.settle(mo3, H.hours())
check(B.kwh(B.part(mv3)) == k3 and mchg3.paused == "nopower", "generator out of fuel: no charge, paused=nopower")
mgen2.gen.fuel = 10
H.setHours(177)
C.settle(mo3, H.hours())
check(mchg3.src == "generator" and near(B.kwh(B.part(mv3)) - k3, 7.6, 1e-6), "refuelled: charges again on the next settle")
-- car unloaded for 4 h (nothing settles), loaded again: relink books the whole stretch on that generator
C.unschedule(mo3)
local f3, k3b = mgen2.gen.fuel, B.kwh(B.part(mv3))
H.setHours(181)
H.fire("OnSpawnVehicleEnd", mv3)
check(near(B.kwh(B.part(mv3)) - k3b, 4 * 7.6, 1e-6) and near(f3 - mgen2.gen.fuel, 4 * MRATE, 1e-9),
    "car loaded again after 4 h: 4 h of charge and 4 h of that generator's fuel")
-- 3 tiles away or another floor: not plugged in; the scan is a 5x5 on the charger's floor
local g3 = square(1003, 1000, 0)
g3.gen = generator(10, true)
local gUp = square(1001, 1000, 1)
gUp.gen = generator(10, true)
check(T.directGenerator("MobileConnector", 1000, 1000, 0) == nil, "3 tiles away or one floor up: not plugged in")
check(T.directGenerator("MobileConnector", 1001, 1000, 0) == g3.gen and T.directGenerator("WallConnector", 1001, 1000, 0) == nil,
    "2 tiles away: plugged in (Mobile Connector only)")
-- sandbox AllowExteriorGenerator off: vanilla's haveElectricity is false outdoors (IsoGridSquare.java:9697); a generator
-- right next to it still powers it
SandboxVars.AllowExteriorGenerator = false
local mo4, mv4, _, mchg4 = mplug(1100, 1000, { elec = false }, 200)
local g4 = square(1101, 1001, 0)
g4.gen = generator(10, true)
H.setHours(202)
C.settle(mo4, H.hours())
check(mchg4.src == "generator" and near(B.kwh(B.part(mv4)), 5 + 2 * 7.6, 1e-6) and near(g4.gen.fuel, 10 - 2 * MRATE, 1e-9),
    "AllowExteriorGenerator off, generator next to it outdoors: plugged straight in, charges and burns its fuel")
SandboxVars.AllowExteriorGenerator = nil
-- indoors without a room (a roofed player-built base): a generator's range powers it through the wiring, 10 tiles away
local mo5, mv5, _, mchg5 = mplug(1200, 1000, { outside = false, elec = true }, 210)
local g5 = square(1210, 1000, 0)
g5.gen = generator(10, true)
H.setHours(212)
C.settle(mo5, H.hours())
check(mchg5.src == "generator" and near(B.kwh(B.part(mv5)), 5 + 2 * 7.6, 1e-6) and near(g5.gen.fuel, 10 - 2 * MRATE, 1e-9),
    "indoors with generator power (no room, roof overhead): the generator 10 tiles away powers it, its fuel burns")
-- the roof comes off (outdoors now): the cached generator 10 tiles away no longer counts, its fuel stays
local sq5 = getCell():getGridSquare(1200, 1000, 0)
sq5.outside = true
local f5 = g5.gen.fuel
H.setHours(213)
C.settle(mo5, H.hours())
check(mchg5.paused == "nopower" and mchg5.power == nil and g5.gen.fuel == f5,
    "roof gone: the cached generator 10 tiles away no longer powers it, its fuel stays")
-- roofed without a room, grid up, no generator: no grid (vanilla's fridge rule needs a room; a player-built room is a
-- NoPower square, IsoGridSquare.java:11617-11633)
sq5.outside, sq5.elec = false, false
check(not T.gridReaches("MobileConnector", sq5) and not T.chargerPowered("MobileConnector", sq5),
    "roofed, no room, no generator: no grid and no power, as for a vanilla fridge")
-- just outside a house (fridge rule: a neighbour in a room): grid for the Wall Connector, not for the Mobile Connector
local edge = square(1300, 1000, 0)
square(1300, 999, 0, { room = {} })
check(T.gridReaches("WallConnector", edge) and not T.gridReaches("MobileConnector", edge),
    "outdoor square next to a room: the grid reaches a Wall Connector there, a Mobile Connector has to be inside")
-- on the wiring the fuel comes from a generator inside vanilla's circular range (IsoGenerator.isPoweringSquare), not
-- from one in the scan box's corner
local mo7, _, _, mchg7 = mplug(1500, 1000, { outside = false, elec = true }, 220)
local corner = square(1480, 980, 0) -- 20, 20: inside the 41 x 41 box, 28 tiles away
corner.gen = generator(10, true)
local g7 = square(1505, 1000, 0)
g7.gen = generator(10, true)
H.setHours(221)
C.settle(mo7, H.hours())
check(mchg7.src == "generator" and corner.gen.fuel == 10 and near(g7.gen.fuel, 10 - MRATE, 1e-9),
    "wired: the generator 5 tiles away pays, not the one in the box corner 28 tiles away")
-- indoors on the grid with a generator 2 tiles away: the grid first, the generator's fuel untouched
local mo8, mv8, _, mchg8 = mplug(1600, 1000, { room = {}, elec = true }, 230)
local g8 = square(1602, 1000, 0)
g8.gen = generator(10, true)
H.setHours(232)
C.settle(mo8, H.hours())
check(mchg8.src == "grid" and near(B.kwh(B.part(mv8)), 5 + 2 * 7.6, 1e-6) and g8.gen.fuel == 10,
    "indoors on the grid with a generator next to it: 2 h on the grid, no fuel burned")
-- indoors on the grid when the shut-off falls between two settles: grid to 336, then the wired generator
local mo6, mv6, _, mchg6 = mplug(1400, 1000, { room = {}, elec = true }, 335)
local g6 = square(1410, 1000, 0)
g6.gen = generator(10, true)
check(mchg6.src == "grid", "indoors on the grid before the shut-off")
H.setHours(338)
C.settle(mo6, H.hours())
check(near(B.kwh(B.part(mv6)), 5 + 3 * 7.6, 1e-6) and near(g6.gen.fuel, 10 - 2 * MRATE, 1e-9) and mchg6.power == "generator",
    "shut-off between settles: 1 h on the grid + 2 h on the wired generator, which pays only its 2 h")
-- sentry event between settles (powerUntil not told): after the shut-off only a generator it can use counts
local outGrid = { power = "grid", kind = "MobileConnector", x = 840, y = 800, z = 0 } -- outdoors, in range, generator 2 away
mgen2.gen.fuel = 10
check(C.powerUntil(outGrid, 338) == 338, "powerUntil, Mobile Connector with a generator 2 tiles away: free to now")
mgen2.gen.on = false
check(C.powerUntil(outGrid, 338) == 336, "powerUntil, Mobile Connector outdoors in a generator's range only: free to the 336 shut-off")

H.section("generator fuel (user 2026-10-29): sandbox multiplier, charging speed, the car's own loads")
-- every kWh a generator gives a Tesla burns GEN_FUEL_PER_KWH x GeneratorFuelConsumption x ChargeFuelMultiplier
SandboxVars.MinidoracatTesla = SandboxVars.MinidoracatTesla or {}
local TS = SandboxVars.MinidoracatTesla
local savedFuelMul, savedSpeedMul = TS.ChargeFuelMultiplier, TS.ChargeSpeedMultiplier
TS.ChargeFuelMultiplier = nil
check(T.chargeFuelMul() == 1 and near(T.fuelPerKwh() * 78.4, 10, 1e-9), "multiplier unset: 1, a full Model Y burns one 10 L tank")
TS.ChargeFuelMultiplier = 0.5
check(near(T.fuelPerKwh() * 78.4, 5, 1e-9), "ChargeFuelMultiplier 0.5: half a tank")
TS.ChargeFuelMultiplier = -1
local mulLow = T.chargeFuelMul()
TS.ChargeFuelMultiplier = 99
check(mulLow == 0 and T.chargeFuelMul() == 10, "the multiplier stays within the sandbox range 0-10")
-- twice as fast at half the fuel: the fuel follows the kWh, not the hours
TS.ChargeFuelMultiplier, TS.ChargeSpeedMultiplier = 0.5, 2
local fo, fv, _, fchg = mplug(1700, 1000, {}, 240)
local fg = square(1701, 1000, 0)
fg.gen = generator(10, true)
H.setHours(241)
C.settle(fo, H.hours())
local fk = B.kwh(B.part(fv)) - 5
check(fchg.src == "generator" and near(fk, 15.2, 1e-6) and near(10 - fg.gen.fuel, fk * T.GEN_FUEL_PER_KWH * 0.1 * 0.5, 1e-9),
    "speed x2, fuel x0.5: 1 h adds 15.2 kWh and burns 15.2 x GEN_FUEL_PER_KWH x GeneratorFuelConsumption x 0.5")
-- stopped (full is the same): no charge, but the car's own loads still run on the generator and cost its fuel
fchg.paused = "stopped"
local fpart = B.part(fv)
local fk0, ff0 = B.kwh(fpart), fg.gen.fuel
check(B.draw(fv, fpart, 1.5) == 0 and near(fchg.fed, 1.5, 1e-12) and B.kwh(fpart) == fk0,
    "a load on the generator-powered charger: nothing from the pack, 1.5 kWh waits in chg.fed")
fv.running = true
T.Update.Battery(fv, fpart, 10)
fv.running = false
local idle = T.spec(fv).idleKw * 10 / 60 * T.driveMul()
check(B.kwh(fpart) == fk0 and near(fchg.fed, 1.5 + idle, 1e-12), "motor standby in Park adds to chg.fed, not to the pack")
-- the standby is drive draw: it follows vanilla Gas Consumption (Core.lua T.driveMul), the loads above do not
local idle1, fed0 = T.spec(fv).idleKw * 10 / 60 / T.rangeMul(), fchg.fed
fv.running = true
SandboxVars.CarGasConsumption = 2
T.Update.Battery(fv, fpart, 10)
local fed2 = fchg.fed
SandboxVars.CarGasConsumption = 0
T.Update.Battery(fv, fpart, 10)
SandboxVars.CarGasConsumption = nil
fv.running = false
check(B.kwh(fpart) == fk0 and near(fed2 - fed0, 2 * idle1, 1e-12) and fchg.fed == fed2,
    "motor standby on the charger: x2 at Gas Consumption 2, nothing at 0")
local billed = fchg.fed
H.setHours(242)
C.settle(fo, H.hours())
check(B.kwh(fpart) == fk0 and fchg.fed == nil and near(ff0 - fg.gen.fuel, billed * T.fuelPerKwh(), 1e-12),
    "next settle: no charge (stopped); the loads burn their kWh x fuel per kWh and chg.fed is cleared")
-- motor standby at the defaults (Gas Consumption 1, ChargeFuelMultiplier 1, GeneratorFuelConsumption 0.1): an hour of
-- the recalibrated idleKw (0.376 kW, Core.lua DRIVE_SCALE) burns 0.048 L, a heater 0.19, Wall Connector charging 1.47
-- (charging.md "插著線時")
TS.ChargeFuelMultiplier = nil
local sf0 = fg.gen.fuel
fv.running = true
for _ = 1, 6 do T.Update.Battery(fv, fpart, 10) end
fv.running = false
H.setHours(242.25)
C.settle(fo, H.hours())
check(B.kwh(fpart) == fk0 and near(sf0 - fg.gen.fuel, 0.376 * T.GEN_FUEL_PER_KWH * 0.1, 1e-9)
    and near(sf0 - fg.gen.fuel, 0.048, 0.0005), string.format("an hour of motor standby on a generator: %.4f L at the defaults", sf0 - fg.gen.fuel))
TS.ChargeFuelMultiplier = 0.5
-- the generator gone by the next settle: the loads it ran are not billed to anyone
fg.gen.on = false
B.draw(fv, fpart, 1.5)
local ff1 = fg.gen.fuel
H.setHours(242.5)
C.settle(fo, H.hours())
check(fchg.fed == nil and fg.gen.fuel == ff1 and fchg.power == nil and B.kwh(fpart) == fk0,
    "generator off by the next settle: its loads go unbilled, chg.fed cleared, the charger has no power now")
fg.gen.on = true
-- on the grid the same loads are free
local _, gv, _, gchg = mplug(1720, 1000, { room = {} }, 243)
B.draw(gv, B.part(gv), 1.5)
check(gchg.power == "grid" and gchg.fed == nil, "a load on grid power: nothing to bill")
-- multiplier 0: the generator charges and runs the loads without burning fuel
TS.ChargeFuelMultiplier = 0
fchg.paused = nil
H.setHours(243)
C.settle(fo, H.hours()) -- the generator is back on: power again
local fk2, ff2 = B.kwh(fpart), fg.gen.fuel
B.draw(fv, fpart, 1.5)
H.setHours(244)
C.settle(fo, H.hours())
check(near(B.kwh(fpart) - fk2, 15.2, 1e-6) and fg.gen.fuel == ff2 and fchg.fed == nil,
    "ChargeFuelMultiplier 0: 1 h of charge and a load, the generator's fuel untouched")
TS.ChargeFuelMultiplier, TS.ChargeSpeedMultiplier = savedFuelMul, savedSpeedMul

H.section("one charger a square")
local function placeSq(...)
    local list = {}
    for _, n in ipairs({ ... }) do
        list[#list + 1] = { getSprite = function() return { getName = function() return n end } end }
    end
    return { getObjects = function() return { size = function() return #list end, get = function(_, i) return list[i + 1] end } end }
end
local function props(sprite, free) return setmetatable({ spriteName = sprite, free = free }, { __index = ISMoveableSpriteProps }) end
local mcS, wcS = "minidoracat_tesla_01_8", "minidoracat_tesla_01_0"
check(props(mcS):canPlaceMoveableInternal(nil, placeSq("floors_01_0")) == true, "Mobile Connector on a free floor: vanilla decides (true)")
check(props(mcS, false):canPlaceMoveableInternal(nil, placeSq()) == false, "vanilla says no: still no")
check(props(mcS):canPlaceMoveableInternal(nil, placeSq("floors_01_0", mcS)) == false, "second Mobile Connector on the same square: refused")
check(props(mcS):canPlaceMoveableInternal(nil, placeSq(wcS)) == false
    and props(wcS):canPlaceMoveableInternal(nil, placeSq("minidoracat_tesla_01_11")) == false,
    "Wall Connector and Mobile Connector never share a square, either order")
check(props("furniture_seating_01_0"):canPlaceMoveableInternal(nil, placeSq(mcS)) == true, "other furniture next to a charger: untouched")
do -- the main chunk is at Lua's 200-local limit
    local pr = props(mcS)
    pr:canPlaceMoveableInternal(nil, placeSq("floors_01_0"), "item")
    local n = pr.got.n
    pr:canPlaceMoveableInternal(nil, placeSq("floors_01_0"), "item", false)
    check(n == 3 and pr.got.n == 4 and pr.got[4] == false,
        "vanilla gets the arguments as its caller passed them: none added when the last one was left out")
end

H.section("mobile connector loot")
ProceduralDistributions = { list = {
    CarSupplyBatteries = { items = { "CarBattery3", 6, "CarBatteryCharger", 10 } },
    GasStoreEmergency = { items = { "CarBatteryCharger", 6 }, junk = { items = { "CarBatteryCharger", 1 } } },
    KitchenCutlery = { items = { "Fork", 10 } },
} }
H.fire("OnPostDistributionMerge")
H.fire("OnPostDistributionMerge") -- a reload must not stack our pairs
local L = ProceduralDistributions.list
local function weightOf(items)
    local n, w = 0, nil
    for i = 1, #items - 1, 2 do if items[i] == MC.item then n, w = n + 1, items[i + 1] end end
    return n, w
end
local n1, w1 = weightOf(L.CarSupplyBatteries.items)
local n2, w2 = weightOf(L.GasStoreEmergency.items)
local n3, w3 = weightOf(L.GasStoreEmergency.junk.items)
check(n1 == 1 and w1 == 5 and n2 == 1 and w2 == 3 and n3 == 1 and w3 == 0.5,
    "every list with the car battery charger gets one Mobile Connector at half its weight, also after a reload")
check(weightOf(L.KitchenCutlery.items) == 0, "lists without the car battery charger stay as they are")
ProceduralDistributions = nil

H.section("mobile connector in a new car's trunk")
local function withTrunk(v)
    local box = { items = {} }
    function box:AddItem(t) self.items[#self.items + 1] = t end
    v.parts.TruckBed = { getItemContainer = function() return box end }
    return box
end
local pct0 = T.MOBILE_IN_TRUNK_PCT
check(pct0 == 25, "default chance: 25 % of new cars")
for _, script in ipairs({ "Base.MinidoracatTesla_ModelY", "Base.MinidoracatTesla_Model3" }) do
    T.MOBILE_IN_TRUNK_PCT = 100
    local nv = H.vehicle({ script = script })
    local box = withTrunk(nv)
    T.Create.Motor(nv, nv:getPartById("Engine"))
    check(#box.items == 1 and box.items[1] == MC.item, script .. ": new car at 100 %: one Mobile Connector in the trunk")
    nv._class = "BaseVehicle"
    H.fire("OnSpawnVehicleEnd", nv) -- every later load fires this, never the part create
    check(#box.items == 1, script .. ": loading the car again adds nothing")
    T.MOBILE_IN_TRUNK_PCT = 0
    local nv0 = H.vehicle({ script = script })
    local box0 = withTrunk(nv0)
    T.Create.Motor(nv0, nv0:getPartById("Engine"))
    check(#box0.items == 0, script .. ": at 0 %: an empty trunk")
end
T.MOBILE_IN_TRUNK_PCT = pct0

H.section("smartphone in a new car's glove box")
do -- own scope: the main chunk is at Lua's 200-local limit
    local function withGlove(v)
        local box = { items = {} }
        function box:AddItem(t) self.items[#self.items + 1] = t end
        v.parts.GloveBox = { getItemContainer = function() return box end }
        return box
    end
    local phonePct0 = T.PHONE_IN_GLOVEBOX_PCT
    check(phonePct0 == 25, "default chance: 25 % of new cars")
    T.MOBILE_IN_TRUNK_PCT = 0
    for _, script in ipairs({ "Base.MinidoracatTesla_ModelY", "Base.MinidoracatTesla_Model3" }) do
        T.PHONE_IN_GLOVEBOX_PCT = 100
        local nv = H.vehicle({ script = script })
        local trunk, glove = withTrunk(nv), withGlove(nv)
        T.Create.Motor(nv, nv:getPartById("Engine"))
        check(#glove.items == 1 and glove.items[1] == "Base.MinidoracatTesla_Phone" and #trunk.items == 0,
            script .. ": new car at 100 %: one unpaired Smartphone in the glove box, nothing in the trunk")
        nv._class = "BaseVehicle"
        H.fire("OnSpawnVehicleEnd", nv) -- every later load fires this, never the part create
        check(#glove.items == 1, script .. ": loading the car again adds no phone")
        T.PHONE_IN_GLOVEBOX_PCT = 0
        local nv0 = H.vehicle({ script = script })
        local glove0 = withGlove(nv0)
        T.Create.Motor(nv0, nv0:getPartById("Engine"))
        check(#glove0.items == 0, script .. ": at 0 %: an empty glove box")
    end
    T.MOBILE_IN_TRUNK_PCT, T.PHONE_IN_GLOVEBOX_PCT = pct0, phonePct0
end

H.section("Semi (no trunk, no glove box): the Mobile Connector on the jump seat, the phone on the driver's seat")
do
    local function seat(v, id)
        local box = { items = {} }
        function box:AddItem(t) self.items[#self.items + 1] = t end
        v.parts[id] = { getItemContainer = function() return box end, getId = function() return id end }
        return box
    end
    local pct0, phonePct0 = T.MOBILE_IN_TRUNK_PCT, T.PHONE_IN_GLOVEBOX_PCT
    T.MOBILE_IN_TRUNK_PCT, T.PHONE_IN_GLOVEBOX_PCT = 100, 100
    local sv = H.vehicle({ script = "Base.MinidoracatTesla_Semi" })
    local drv, jump = seat(sv, "SeatFrontLeft"), seat(sv, "SeatFrontRight")
    T.Create.Motor(sv, sv:getPartById("Engine"))
    check(#jump.items == 1 and jump.items[1] == MC.item and #drv.items == 1 and drv.items[1] == "Base.MinidoracatTesla_Phone",
        "Semi at 100 %: the Mobile Connector in SeatFrontRight, the Smartphone in SeatFrontLeft")
    local mv = H.vehicle({ script = "Base.MinidoracatTesla_ModelY" })
    local mdrv, mjump = seat(mv, "SeatFrontLeft"), seat(mv, "SeatFrontRight")
    local trunk, glove = seat(mv, "TruckBed"), seat(mv, "GloveBox")
    T.Create.Motor(mv, mv:getPartById("Engine"))
    check(#trunk.items == 1 and #glove.items == 1 and #mdrv.items == 0 and #mjump.items == 0,
        "Model Y: still the trunk and the glove box, nothing on its seats")
    T.MOBILE_IN_TRUNK_PCT, T.PHONE_IN_GLOVEBOX_PCT = pct0, phonePct0
end

H.section("keyless rules (user 2026-10-28): plug, unplug, charge card, pick up and rotate the charger")
-- No VehicleManager: a key, a hotwired car (both on a locked car) or an unlocked car -> allowed; a locked car without a
-- key -> CAR_LOCKED everywhere. VehicleManager present: only its FUEL right, locked or not.
local MCS = "minidoracat_tesla_01_8"
local klo, kiso, ksq = charger(900, 900, { room = {} }, MCS)
local kv = car(20, 900.5 + 2, 900.5)
local kOwner = H.player({ name = "own", keys = { [77] = true }, x = 901, y = 901 })
local mal = H.player({ name = "mal", x = 901, y = 901 })
local function kchg() return B.part(kv):getModData().chg end
local function lastDeny() for i = #H.sent, 1, -1 do if H.sent[i].command == "deny" then return H.sent[i].args.reason end end end
-- vanilla's ISMoveablesAction on the charger square through Chargers.lua's wrap; done = vanilla moved it
local function move(mode, sprite, who)
    local a = setmetatable({ mode = mode, character = who or mal, square = ksq, origSpriteName = sprite,
        moveProps = { spriteName = sprite } }, { __index = ISMoveablesAction })
    return a:complete(), a.done == 1
end
local function matrix(label, allowed, deny)
    if not kchg() then C.plug(kOwner, kv, kiso) end
    H.sent = {}
    H.fire("OnClientCommand", "MinidoracatTesla", "chargeTarget", mal, { vid = kv:getId(), pct = 60 })
    check((kchg().target == 60) == allowed and (allowed or lastDeny() == deny), label .. ": charge card target %")
    kchg().target = 90
    H.sent = {}
    H.fire("OnClientCommand", "MinidoracatTesla", "chargeStop", mal, { vid = kv:getId() })
    check((kchg().paused == "stopped") == allowed and (allowed or lastDeny() == deny), label .. ": charge card stop")
    kchg().paused = "stopped"
    H.sent = {}
    H.fire("OnClientCommand", "MinidoracatTesla", "chargeStart", mal, { vid = kv:getId() })
    check((kchg().paused ~= "stopped") == allowed and (allowed or lastDeny() == deny), label .. ": charge card start")
    kchg().paused = nil
    for _, mode in ipairs({ "pickup", "rotate" }) do
        H.sent = {}
        local r, done = move(mode, MCS)
        check(r == allowed and done == allowed and (allowed or lastDeny() == deny), label .. ": " .. mode .. " the plugged Mobile Connector")
    end
    H.sent = {}
    C.unplug(mal, kv)
    check((kchg() == nil) == allowed and (allowed or lastDeny() == deny), label .. ": unplug")
    if not kchg() then
        C.plug(mal, kv, kiso)
        check(kchg() ~= nil, label .. ": plug back in")
    else
        C.unplug(kOwner, kv)
        H.sent = {}
        C.plug(mal, kv, kiso)
        check(kchg() == nil and lastDeny() == deny, label .. ": plug")
    end
end
kv.locked = true
mal.keys[77] = true
matrix("no VehicleManager, the key, car locked", true)
mal.keys[77] = nil
kv.hotwired = true
check(select(2, T.mayUseCable(mal, kv)) == "HOTWIRED", "no VehicleManager: a hotwired car counts as the key in the ignition (HOTWIRED)")
matrix("no VehicleManager, hotwired, car locked", true)
kv.hotwired, kv.locked = false, false
matrix("no VehicleManager, no key, car unlocked", true)
kv.locked = true
matrix("no VehicleManager, no key, car locked", false, "CAR_LOCKED")
check(move("pickup", "some_other_tile") == true, "a locked car's charger square: other moveables are not this rule's business")
C.unplug(kOwner, kv)
check(move("pickup", MCS) == true, "nothing plugged in: anyone picks the Mobile Connector up (vanilla)")
-- the charger names a car that is not here (unloaded, or its id handed to another car): the server refuses the move
-- (NOT_LOADED); a reused id neither counts as the charger taken (relink) nor busy (plug)
C.plug(kOwner, kv, kiso)
local kvid = klo.vid
klo.vid = 424242 -- the plugged car unloaded: settle keeps vid until relink
H.sent = {}
check(move("pickup", MCS) == false and lastDeny() == "NOT_LOADED", "plugged car not loaded: pick up refused on the server (NOT_LOADED)")
local reuse = car(20, 950.5, 950.5)
klo.vid = reuse:getId()
H.sent = {}
check(move("rotate", MCS) == false and lastDeny() == "NOT_LOADED", "the id now names another car (no cable here): still refused")
C.relink(kv)
check(klo.vid == kvid and kchg() ~= nil, "the real car loads again: relinked, the car holding the old id does not count as taken")
C.unplug(kOwner, kv)
klo.vid = reuse:getId()
C.plug(kOwner, kv, kiso)
check(kchg() ~= nil and klo.vid == kvid, "a reused id on the charger: not busy, plugging in takes it over")
C.unplug(kOwner, kv)
-- settle and charger removal with the id handed to a Tesla plugged in elsewhere: that car is left alone
local ylo = charger(950, 950, { room = {} }, MCS)
C.start(ylo, reuse)
local function rchg() return B.part(reuse):getModData().chg end
klo.vid = reuse:getId() -- our car unloaded, its id now the other Tesla's
C.settle(klo, T.hours())
check(rchg() ~= nil and rchg().x == 950 and not klo.vid, "settle: the id names a car plugged in elsewhere -> forgotten, that car stays plugged")
klo.vid = reuse:getId()
C.onChargerRemoved(klo)
check(rchg() ~= nil and rchg().x == 950, "charger removed: the car holding its old id (plugged in elsewhere) stays plugged")
klo.vid = false
C.stop(ylo, reuse, "unplug")
-- the Roadster Rocket (Specs wing): plugging in raises its wing (Liftgate.lua L.chargeWing, faked here), chg.wing
-- remembers it; the unplug lowers it only when this cable raised it
do
    local realL, wingUps = T.Liftgate, {} -- this test loads no Liftgate.lua
    local wasUp = false
    T.Liftgate = { chargeWing = function(_, up) wingUps[#wingUps + 1] = up; local moved = wasUp ~= up; wasUp = up; return moved end }
    local rocket = car(20, 950.5, 950.5)
    rocket.script = "Base.MinidoracatTesla_Roadster2"
    C.start(ylo, rocket)
    check(B.part(rocket):getModData().chg.wing == true and wingUps[1] == true, "Rocket plugged in: wing raised, chg.wing = true")
    C.stop(ylo, rocket, "unplug")
    check(B.part(rocket):getModData().chg == nil and wingUps[2] == false, "...unplugged: the wing it raised lowers")
    wasUp = true
    C.start(ylo, rocket)
    check(B.part(rocket):getModData().chg.wing == nil, "wing already up when plugged in: no chg.wing")
    C.stop(ylo, rocket, "unplug")
    check(#wingUps == 3 and wasUp, "...unplugged: the wing the player raised stays up")
    wingUps = {}
    C.start(ylo, reuse)
    C.stop(ylo, reuse, "unplug")
    check(#wingUps == 0, "a Model Y: the wing never asked")
    T.Liftgate = realL
end
-- the charger's owner (main agent 2026-10-28): its placer, or the owner / a member of the safehouse its square is in,
-- may unplug, stop on the card, pick up and rotate whatever is plugged in, locked or not; not plug in, not the target
local function act(mode, who, onDone)
    local a = setmetatable({ mode = mode, character = who, square = ksq, origSpriteName = MCS,
        moveProps = { spriteName = MCS }, onComplete = onDone }, { __index = ISMoveablesAction })
    return a:complete()
end
SYS.objs[key(900, 900, 0)] = nil
do
    local split = H.player({ name = "mal", x = 901, y = 901, num = 1 })
    local loose = {}
    check(act("place", split, function() SYS.objs[key(900, 900, 0)] = loose end) and not loose.owner,
        "placing a charger on a second seat does not assign the main player's name")
    check(act("pickup", split, function() SYS.objs[key(900, 900, 0)] = nil end) and not SYS.objs[key(900, 900, 0)],
        "a second seat can move an unplugged charger by the normal rules")
end
act("place", mal, function() SYS.objs[key(900, 900, 0)] = klo end) -- vanilla's place: OnObjectAdded makes the object
check(klo.owner == "mal", "placing a charger records its placer (T.account)")
kv.locked = true
C.plug(kOwner, kv, kiso)
do
    local split = H.player({ name = "mal", x = 901, y = 901, num = 1 })
    check(not T.mayUnplug(split, kv) and not act("pickup", split) and lastDeny() == "CAR_LOCKED"
        and klo.owner == "mal", "same name on another seat cannot act as owner or move a locked car's charger")
    check(move("pickup", "not_a_charger", split) and move("place", "not_a_charger", split), "other moveables unaffected on the same seat")
end
check(not T.mayUseCable(mal, kv) and select(2, T.mayUnplug(mal, kv)) == "CHARGER_OWNER",
    "the charger's owner, someone else's locked car: not the cable rule, but T.mayUnplug says CHARGER_OWNER")
H.sent = {}
H.fire("OnClientCommand", "MinidoracatTesla", "chargeTarget", mal, { vid = kv:getId(), pct = 60 })
check(kchg().target ~= 60 and lastDeny() == "CAR_LOCKED", "the charger's owner: the target % stays the cable rule (CAR_LOCKED)")
H.fire("OnClientCommand", "MinidoracatTesla", "chargeStop", mal, { vid = kv:getId() })
check(kchg().paused == "stopped", "the charger's owner stops someone else's locked car on the card")
H.sent = {}
H.fire("OnClientCommand", "MinidoracatTesla", "chargeStart", mal, { vid = kv:getId() })
check(kchg().paused == "stopped" and lastDeny() == "CAR_LOCKED", "a charger owner's stop right cannot restart the car")
check(move("pickup", MCS) == true and move("rotate", MCS) == true, "the charger's owner may pick up and rotate it with that car plugged in")
local fresh
act("rotate", mal, function()
    fresh = SMinidoracatTeslaCharger:new(SYS, { gx_ = 900, gy_ = 900, gz_ = 0 })
    fresh:stateFromIsoObject(kiso)
    SYS.objs[key(900, 900, 0)] = fresh
end)
check(fresh and fresh.owner == "mal", "rotating (pick up + place: a new charger object) keeps the owner")
SYS.objs[key(900, 900, 0)] = klo
local function rotateBy(who)
    local n = SMinidoracatTeslaCharger:new(SYS, { gx_ = 900, gy_ = 900, gz_ = 0 })
    n:stateFromIsoObject(kiso)
    act("rotate", who, function() SYS.objs[key(900, 900, 0)] = n end)
    SYS.objs[key(900, 900, 0)] = klo
    return n
end
check(rotateBy(kOwner).owner == "mal", "someone else turning the charger (the car's key holder): the owner stays mal, not him")
klo.owner = nil
check(rotateBy(kOwner).owner == nil, "turning a charger with no owner on record does not make the turner its owner")
klo.owner = "mal"
act("place", kOwner, function() end) -- vanilla placed nothing new on this square (the one-charger-a-square guard)
check(klo.owner == "mal", "a place on a square whose charger object stays the same leaves its owner alone")
C.unplug(mal, kv)
check(kchg() == nil, "the charger's owner unplugs someone else's locked car")
H.sent = {}
C.plug(mal, kv, kiso)
check(kchg() == nil and lastDeny() == "CAR_LOCKED", "the charger's owner may not plug in a car he has no right to")
C.plug(kOwner, kv, kiso)
local guest = H.player({ name = "guest", x = 901, y = 901 })
SafeHouse = { getSafeHouse = function(sq) return sq == ksq and { playerAllowed = function(_, n) return n == "guest" end } or nil end }
check(select(2, T.mayUnplug(guest, kv)) == "CHARGER_OWNER", "a member of the safehouse the charger stands in counts as its owner")
SafeHouse = nil
check(T.mayUnplug(guest, kv) == false, "no safehouse there: a stranger does not")
klo.owner = nil
check(T.mayUnplug(mal, kv) == false and move("pickup", MCS) == false, "a charger placed before the owner record: the cable rule alone")
klo.owner = "mal"
MinidoracatVehicleManagerAPI = { canUse = function() return false, "NOT_AUTHORIZED" end }
check(select(2, T.mayUnplug(mal, kv)) == "CHARGER_OWNER", "VehicleManager says no: the charger's owner still unplugs")
MinidoracatVehicleManagerAPI = nil
klo.owner = nil
-- unplug is not a remote: near the car or near the charger (queueUnplug walks to the charger); DistTo is Manhattan
local far = H.player({ name = "far", keys = { [77] = true }, x = 930, y = 930 })
H.sent = {}
C.unplug(far, kv)
check(kchg() ~= nil and lastDeny() == "TOO_FAR", "unplug far from both the car and the charger: TOO_FAR")
local kx = kv.x
kv.x = 912 -- the car's centre past T.NEAR (Manhattan) from someone standing at the charger
H.sent = {}
C.unplug(H.player({ name = "upstairs", keys = { [77] = true }, x = 899, y = 899, z = 1 }), kv)
check(kchg() ~= nil and lastDeny() == "TOO_FAR", "unplug from the floor above the charger, the car past T.NEAR: TOO_FAR")
C.unplug(H.player({ name = "side", keys = { [77] = true }, x = 899, y = 899 }), kv)
check(kchg() == nil, "unplug standing at the charger, the car's centre past T.NEAR: allowed")
-- plug the same way (queuePlug walks to the charger): the car aslant at the cable's end, the player on the far side
local ky = kv.y
kv.x, kv.y = 904, 904 -- port 4.95 from the charger's centre (cable 5), 16 (Manhattan) from the player below
check(T.cableReaches(klo.kind, 900, 900, 0, kv), "(the aslant car is in the cable's reach)")
H.sent = {}
C.plug(H.player({ name = "far", keys = { [77] = true }, x = 930, y = 930 }), kv, kiso)
check(kchg() == nil and lastDeny() == "TOO_FAR", "plug far from both the car and the charger: TOO_FAR")
H.sent = {}
C.plug(H.player({ name = "upstairs", keys = { [77] = true }, x = 896, y = 896, z = 1 }), kv, kiso)
check(kchg() == nil and lastDeny() == "TOO_FAR", "plug from the floor above the charger, the car past T.NEAR: TOO_FAR")
C.plug(H.player({ name = "side", keys = { [77] = true }, x = 896, y = 896 }), kv, kiso)
check(kchg() ~= nil, "plug standing at the charger's far side, the aslant car's centre past T.NEAR: allowed")
C.unplug(kOwner, kv)
kv.x, kv.y = kx, ky
MinidoracatVehicleManagerAPI = { canUse = function(p, veh, perm) return perm == "FUEL" and p == kOwner, p == kOwner and "OWNER" or "NOT_AUTHORIZED" end }
for _, locked in ipairs({ true, false }) do
    kv.locked, mal.keys[77], kv.hotwired = locked, true, true
    matrix("VehicleManager says no (key and hotwired too), car " .. (locked and "locked" or "unlocked"), false, "NOT_OWNER")
end
for _, r in ipairs({ "RENT_LOCKED", "FACTION_PAUSED", "QUARANTINED" }) do
    MinidoracatVehicleManagerAPI.canUse = function() return false, r end
    check(select(2, T.mayUseCable(kOwner, kv)) == r, "VehicleManager's " .. r .. " keeps its own reason (T.VM_REASONS)")
end
MinidoracatVehicleManagerAPI.canUse = function(p, veh, perm) return perm == "FUEL" and p == kOwner, p == kOwner and "OWNER" or "NOT_AUTHORIZED" end
mal.keys[77], kv.hotwired, kv.locked = nil, false, false
C.unplug(kOwner, kv)
check(kchg() == nil, "VehicleManager: the car's FUEL holder unplugs")
-- Commit 7: VM UNCLAIMED falls back to T.ownRule (key / locked rules)
MinidoracatVehicleManagerAPI = { canUse = function() return true, "UNCLAIMED" end }
kv.locked = true
check(not T.mayUseCable(mal, kv) and select(2, T.mayUseCable(mal, kv)) == "CAR_LOCKED",
    "VM UNCLAIMED, locked, no key -> CAR_LOCKED")
mal.keys[77] = true
check(T.mayUseCable(mal, kv) == true, "VM UNCLAIMED, locked, holds key -> allowed")
mal.keys[77], kv.locked = nil, false
check(T.mayUseCable(mal, kv) == true and select(2, T.mayUseCable(mal, kv)) == "UNLOCKED",
    "VM UNCLAIMED, unlocked, no key -> UNLOCKED allowed")
MinidoracatVehicleManagerAPI = nil

H.section("taking the pack out while plugged in")
local plo, piso = charger(960, 960, { room = {} })
local pv = car(20, 960.5 + 2, 960.5)
local pp = H.player({ name = "mech", keys = { [77] = true }, x = 961, y = 961 })
local function pchg() return B.part(pv):getModData().chg end
local function pull(fail)
    local a = { vehicle = pv, part = B.part(pv), character = pp, fail = fail }
    ISUninstallVehiclePart.complete(a)
    return a
end
H.setHours(100) -- grid power (the first section's clock)
C.plug(pp, pv, piso)
check(pchg() ~= nil and plo.vid == pv:getId(), "(plugged in)")
H.setHours(H.hours() + 1)
pull(true)
check(pchg() ~= nil and plo.vid == pv:getId(), "the pack stays in (failed uninstall): still plugged in")
local c0 = B.kwh(B.part(pv))
H.setHours(H.hours() + 1)
local a = pull()
check(a.taken ~= nil and pchg() == nil and plo.vid == false, "the pack out: the car's cable record cleared, the charger told (vid false)")
check(near(a.content, c0 + 11.5, 1e-6), "the hour up to then (11.5 kWh) is booked before the pack takes the part's content")
B.part(pv).item = a.taken -- installed again
-- (the Park hold, Core.lua CheckOperate.Battery, is `chg ~= nil`: cleared above. Its client half T.onPluggedDrive is
-- not loaded here, so it is not asked)
C.plug(pp, pv, piso)
check(pchg() ~= nil and plo.vid == pv:getId(), "the pack back in: it plugs into the same charger again")
local other = { item = {}, md = {} } -- another part of the same car (a door, the 12V)
function other:getInventoryItem() return self.item end
function other:getContainerContentAmount() return 0 end
function other:getModData() return self.md end
ISUninstallVehiclePart.complete({ vehicle = pv, part = other, character = pp })
check(other.item == nil and pchg() ~= nil and plo.vid == pv:getId(), "another part taken off: the cable stays as it was")
-- pv's record is stale: its id went to qv, really plugged into plo (VehicleIDMap reuse); taking pv's pack out must not
-- touch qv or plo
local qv = car(30, 960.5 + 2, 960.5)
B.part(qv):getModData().chg = { x = 960, y = 960, z = 0, kind = plo.kind, last = H.hours(), added = 0, target = 90 }
plo.vid = qv:getId()
local q = pull()
check(q.taken ~= nil and pchg() == nil and plo.vid == qv:getId() and B.part(qv):getModData().chg ~= nil,
    "the pack out of a car whose charger now holds another car: only its own record cleared, the other car stays plugged")
B.part(pv).item = q.taken
B.part(qv):getModData().chg = nil
C.plug(pp, pv, piso)
check(pchg() ~= nil and plo.vid == pv:getId(), "(plugged in again)")
local sentryBefore = T.Sentry
T.Sentry = { settle = function() error("sentry boom") end } -- the sentry booking throws while unplugging
local e = pull()
check(e.taken ~= nil and pchg() == nil and plo.vid == false, "the sentry booking throws: the record and the charger's vid still go")
T.Sentry = sentryBefore
B.part(pv).item = e.taken
C.plug(pp, pv, piso)
check(pchg() ~= nil and plo.vid == pv:getId(), "(plugged in again)")
local tx = pv.transmitPartModData
pv.transmitPartModData = function() error("transmit boom") end -- the part sync throws after the record is cleared
local f = pull()
pv.transmitPartModData = tx
check(f.taken ~= nil and pchg() == nil and plo.vid == false, "the part sync throws: the record is gone and the charger is still told")
B.part(pv).item = f.taken
C.plug(pp, pv, piso)
check(pchg() ~= nil and plo.vid == pv:getId(), "(plugged in again)")
B.part(pv).item = nil -- gone some other way (another mod, debug): the next settle unplugs it
C.settle(plo, H.hours())
check(pchg() == nil and plo.vid == false, "settle with the pack gone: the car's record cleared, the charger forgets it")
B.part(pv).item = a.taken
ISUninstallVehiclePart = uninstallBefore

H.section("Supercharger: DC curve, gas pump power, generator at full speed, estimate = settle")
;(function() -- its own function: the file's main chunk is at Lua's 200 locals
local SCS = "minidoracat_tesla_01_16"
for _, o in pairs(SYS.objs) do C.unschedule(o) end -- the earlier sections' chargers: C.nextDue is this one's below
-- the contract's figures (main agent's check of the curve, sc-contract.md): game minutes, +-0.5
local MY_DC, CT_DC = { kw = 250, peak = 250 }, { kw = 325, peak = 325 }
local function mins(chg, cap, a, b) return B.chargeHours(chg, cap, cap * a / 100, cap * b / 100) * 60 end
check(near(mins(MY_DC, 78.4, 10, 90), 36.4, 0.5), string.format("Model Y 10->90 %% in %.2f game minutes (36.4)", mins(MY_DC, 78.4, 10, 90)))
check(near(mins(MY_DC, 78.4, 0, 100), 63.6, 0.5), string.format("Model Y 0->100 %% in %.2f (63.6)", mins(MY_DC, 78.4, 0, 100)))
local avg = 78.4 * 0.7 / (mins(MY_DC, 78.4, 10, 80) / 60)
check(near(avg, 125.5, 0.5), string.format("Model Y 10->80 %% averages %.1f kW (125.5)", avg))
check(near(mins(CT_DC, 123, 10, 90), 44.0, 0.5), string.format("Cybertruck at 325 kW 10->90 %% in %.2f (44.0)", mins(CT_DC, 123, 10, 90)))
check(near(B.chargeKwAt(MY_DC, 78.4, 78.4 * 0.10), 250, 1e-9) and near(B.chargeKwAt(MY_DC, 78.4, 78.4 * 0.5), 128, 1e-9)
    and near(B.chargeKwAt(MY_DC, 78.4, 78.4 * 0.95), 250 * 0.088, 1e-9), "the curve: 250 kW at 10 %, 128 at 50 %, 22 at 95 %")
local gk, gh = B.chargeGain(MY_DC, 78.4, 7.84, 0.25, 70.56)
check(near(gh, 0.25, 1e-12) and near(B.chargeHours(MY_DC, 78.4, 7.84, 7.84 + gk) * 60, 15, 1e-6),
    string.format("chargeGain and chargeHours agree (+%.2f kWh in 15 min)", gk))
-- AC (no peak): the flat kw as before
local ak, ah = B.chargeGain({ kw = 11.5 }, 78.4, 10, 2, 70.56)
check(ak == 11.5 * 2 and ah == 2 and B.chargeHours({ kw = 11.5 }, 78.4, 10, 70.56) == (70.56 - 10) / 11.5
    and B.chargeKwAt({ kw = 7.6 }, 78.4, 50) == 7.6, "AC: chargeGain / chargeHours / chargeKwAt are kw x hours as before")
-- a Cybertruck's share caps it (Powershare 11.5 kW): the curve is far above it at 25 %
local qk = B.chargeGain({ kw = 11.5, peak = 250 }, 78.4, 20, 1, 70.56)
check(near(qk, 11.5, 1e-9), "a 11.5 kW share on the curve: 11.5 kWh an hour")
check(T.chargerKw("Supercharger", car(10, 0, 0)) == 250 and T.chargerKw("WallConnector", car(10, 0, 0)) == 11.5,
    "chargerKw: a Model Y takes 250 of the 1200 kW post; the Wall Connector stays 11.5")

-- gas pump power (ItemContainer.java:2347-2349): outdoors, no room near
local slo, siso, ssq = charger(700, 700, { outside = true }, SCS)
check(slo.kind == "Supercharger" and slo.facing == "S", "sprite 16 is a south-facing Supercharger")
check(T.onWiring("Supercharger", ssq) and T.gridReaches("Supercharger", ssq)
    and not T.gridReaches("MobileConnector", ssq), "outdoors, no room: the grid reaches a Supercharger (not a Mobile Connector)")
ssq.noPower = true
check(not T.gridReaches("Supercharger", ssq) and not T.chargerPowered("Supercharger", ssq), "a no-power zone: no grid")
ssq.elec = true
check(T.wiredPower("Supercharger", ssq) and T.chargerPowered("Supercharger", ssq), "a generator's range (haveElectricity): powered, outdoors too")
ssq.noPower, ssq.elec = false, false
check(T.bedOutlet("Supercharger", 700, 700, 0) == nil, "no bed outlet for a Supercharger")

local sp = H.player({ name = "sc", keys = { [77] = true }, x = 700, y = 702 })
H.setHours(200) -- grid up (shut-off 336)
local sv = car(78.4 * 0.10, 700.5, 702.5)
C.plug(sp, sv, siso)
local schg = B.part(sv):getModData().chg
check(schg and schg.src == "grid" and schg.peak == 250 and schg.kw == 250, "Model Y plugged in: grid, peak 250 (its dcKw), kw 250")
check(near((C.nextDue() - 200) * 60, mins(MY_DC, 78.4, 10, 90), 1e-6),
    string.format("next settle when it reaches the 90 %% target: %.2f min", (C.nextDue() - 200) * 60))
local est = B.chargeEstimate(B.part(sv), schg, 200.25)
H.setHours(200.25)
C.settle(slo, H.hours())
check(near(B.kwh(B.part(sv)), est, 1e-9) and near(B.kwh(B.part(sv)) - 7.84, gk, 1e-9),
    string.format("15 min: the server books what the card / app estimated (+%.2f kWh)", B.kwh(B.part(sv)) - 7.84))
local k, _, left = B.chargeEstimate(B.part(sv), schg, H.hours())
check(near(left * 60, mins(MY_DC, 78.4, k * 100 / 78.4, 90), 1e-9) and near((C.nextDue() - H.hours()) * 60, left * 60, 1e-6),
    "the minutes to target the card shows = the server's schedule")
H.setHours(C.nextDue())
C.settle(slo, H.hours())
check(near(B.pct(B.part(sv)), 90, 1e-6) and schg.paused == "full", string.format("90 %% at %.1f min: full", (H.hours() - 200) * 60))
C.unplug(sp, sv)
local fv = car(70.56 - 2.44e-6, 700.5, 702.5) -- what the float pack reads back for 90 % of 78.4 (VehiclePart.java:375)
C.plug(sp, fv, siso)
check(B.part(fv):getModData().chg.paused == "full", "90 % read back from a float pack (2.4e-6 short): full, not charging forever")
C.unplug(sp, fv)

-- Cybertruck: 325
local ctv = H.vehicle({ script = "Base.MinidoracatTesla_Cybertruck", pack = "Base.MinidoracatTesla_CybertruckBattery", x = 700.5, y = 702.5 })
ctv._class = "BaseVehicle"
ctv.parts.GasTank.item.maxCap = 123
ctv.parts.GasTank:setContainerContentAmount(12.3)
function ctv:getAttachmentWorldPos(_, out) out._x, out._y = self.x, self.y; return out end
C.plug(sp, ctv, siso)
local cchg = B.part(ctv):getModData().chg
check(cchg and cchg.peak == 325 and cchg.kw == 325 and near(B.chargeKwAt(cchg, 123, 12.3), 325, 1e-9),
    "Cybertruck: peak 325 (its dcKw), 325 kW at 10 %")
C.unplug(sp, ctv)

-- Roadster (Specs dcKw = false, acKw 16.8: 70 A x 240 V, 2.5 owner's manual 5-4): every charger, the Supercharger
-- too, gives at most 16.8 kW, flat (no chg.peak, no DC curve); the sandbox speed multiplier on top as for every car
H.section("Roadster: 16.8 kW AC limit, no DC curve")
local RD = "Base.MinidoracatTesla_Roadster"
local function roadster(kwh)
    local v = H.vehicle({ script = RD, kwh = kwh, x = 700.5, y = 702.5 })
    v._class = "BaseVehicle"
    function v:getAttachmentWorldPos(_, out) out._x, out._y = self.x, self.y; return out end
    return v
end
local rv0 = roadster(0)
check(T.Specs[RD].dcKw == false and B.capacity(B.part(rv0)) == 56, "Roadster: dcKw false (not nil: no fall back to T.DC_KW 250), 56 kWh")
check(T.chargerKw("Supercharger", rv0) == 16.8 and T.chargerKw("WallConnector", rv0) == 11.5
    and T.chargerKw("MobileConnector", rv0) == 7.6, "chargerKw: Supercharger 16.8 (its acKw, not 250 or 325), Wall Connector 11.5, Mobile 7.6")
check(T.dcPeak("Supercharger", rv0, 16.8) == nil and T.dcPeak("Supercharger", car(10, 0, 0), 250) == 250
    and T.dcPeak("WallConnector", car(10, 0, 0), 11.5) == nil, "dcPeak: none for the Roadster; the Model Y's Supercharger peak as before; none on AC")
local prevSpeed = TS.ChargeSpeedMultiplier
TS.ChargeSpeedMultiplier = 2
check(T.chargerKw("Supercharger", rv0) == 33.6 and T.chargerKw("WallConnector", rv0) == 23
    and T.chargerKw("Supercharger", car(10, 0, 0)) == 500, "ChargeSpeedMultiplier 2: the cap first, then x2 (33.6, 23; a Model Y 500 as before)")
TS.ChargeSpeedMultiplier = prevSpeed
H.removeVehicle(rv0)
H.setHours(300)
local rv = roadster(5.6)
C.plug(sp, rv, siso)
local rchg = B.part(rv):getModData().chg
check(rchg and rchg.kw == 16.8 and rchg.peak == nil and rchg.src == "grid", "Roadster on the Supercharger: kw 16.8, no peak, the grid")
check(B.chargeKwAt(rchg, 56, 5.6) == 16.8 and B.chargeKwAt(rchg, 56, 50) == 16.8, "flat 16.8 kW at 10 % and at 89 %: no DC curve")
check(near(B.chargeHours(rchg, 56, 0, 56), 56 / 16.8, 1e-12), string.format("0 -> 100 %% in %.4f h = 56 / 16.8", B.chargeHours(rchg, 56, 0, 56)))
local rest = B.chargeEstimate(B.part(rv), rchg, 301)
H.setHours(301)
C.settle(slo, H.hours())
check(near(B.kwh(B.part(rv)), rest, 1e-9) and near(rest, 5.6 + 16.8, 1e-9),
    "an hour: the server books what the charge card and the app estimate (+16.8 kWh)")
local _, _, rleft = B.chargeEstimate(B.part(rv), rchg, H.hours())
check(near(rleft, (56 * 0.9 - 22.4) / 16.8, 1e-9) and near(C.nextDue() - H.hours(), math.min(rleft, C.MAX_STEP_H), 1e-9),
    string.format("the card's %.1f min to target at 16.8 kW flat; the server settles again within the hour", rleft * 60))
C.unplug(sp, rv)
H.removeVehicle(rv)

-- Cybercab (Specs dcKw 152 = 250 x 47.6 / 78.4, user: all152): the DC curve as every car, scaled to its peak, so a
-- 10 -> 90 % Supercharge takes the Model Y's time; AC chargers their own kW
H.section("Cybercab: 152 kW on the DC curve, the Model Y's 10 -> 90 % time")
do
local CC = "Base.MinidoracatTesla_Cybercab"
local cv0 = H.vehicle({ script = CC, kwh = 0, x = 700.5, y = 702.5 })
check(T.Specs[CC].dcKw == 152 and T.Specs[CC].acKw == nil and B.capacity(B.part(cv0)) == 47.6, "Cybercab: dcKw 152, no acKw, 47.6 kWh")
check(T.chargerKw("Supercharger", cv0) == 152 and T.chargerKw("WallConnector", cv0) == 11.5
    and T.chargerKw("MobileConnector", cv0) == 7.6 and T.dcPeak("Supercharger", cv0, 152) == 152
    and T.dcPeak("WallConnector", cv0, 11.5) == nil, "chargerKw: Supercharger 152 (peak 152), Wall Connector 11.5, Mobile 7.6")
H.removeVehicle(cv0)
local function mins(chg, cap, a, b) return B.chargeHours(chg, cap, cap * a / 100, cap * b / 100) * 60 end
local yk, ck = T.Specs["Base.MinidoracatTesla_ModelY"].dcKw, T.Specs[CC].dcKw
local my = mins({ kw = yk, peak = yk }, T.Packs["Base.MinidoracatTesla_ModelYBattery"], 10, 90)
local cc = mins({ kw = ck, peak = ck }, T.Packs["Base.MinidoracatTesla_CybercabBattery"], 10, 90)
check(near(cc, my, 0.5) and near(my, 36.4, 0.5), string.format("Cybercab 10->90 %% in %.2f game minutes, the Model Y %.2f (+-0.5)", cc, my))
H.setHours(350)
local cv = H.vehicle({ script = CC, kwh = 4.76, x = 700.5, y = 702.5 })
cv._class = "BaseVehicle"
function cv:getAttachmentWorldPos(_, out) out._x, out._y = self.x, self.y; return out end
C.plug(sp, cv, siso)
local cchg = B.part(cv):getModData().chg
check(cchg and cchg.kw == 152 and cchg.peak == 152, "Cybercab on the Supercharger: kw 152, peak 152 (the curve)")
check(near(B.chargeKwAt(cchg, 47.6, 4.76), 152, 1e-9) and near(B.chargeKwAt(cchg, 47.6, 23.8), 152 * 0.512, 1e-9),
    "the curve at its peak: 152 kW at 10 %, 77.8 at 50 %")
C.unplug(sp, cv)
H.removeVehicle(cv)
end

-- V4 Supercharger 325 -> 1200 kW for the Semi's 1.2 MW: every other car gets what it got on the 325 kW post (its
-- chargerKw before the change, written out here), on the Wall and Mobile Connectors too; the Semi its 1200 on DC, the
-- connectors' own kW on AC
H.section("Supercharger 1200 kW: the eight cars as at 325, the Semi 1200")
do
local before = { -- { Supercharger, WallConnector, MobileConnector } at kw 325
    ModelY = { 250, 11.5, 7.6 }, Model3 = { 250, 11.5, 7.6 }, Cybertruck = { 325, 11.5, 7.6 }, ModelS = { 250, 11.5, 7.6 },
    ModelX = { 250, 11.5, 7.6 }, ModelYL = { 250, 11.5, 7.6 }, Roadster = { 16.8, 11.5, 7.6 }, Cybercab = { 152, 11.5, 7.6 },
    Semi = { 1200, 11.5, 7.6 }, Roadster2 = { 500, 11.5, 7.6 }, -- the Roadster Rocket came after: its dcKw 500 as is
}
local KINDS = { "Supercharger", "WallConnector", "MobileConnector" }
check(T.Chargers.Supercharger.kw == 1200, "the Supercharger's cap: 1200 kW")
local seen = 0
for script in pairs(T.Specs) do
    local car = script:match("_(%w+)$")
    local want = before[car]
    check(want ~= nil, car .. ": its kW per charger written out above")
    local sv = H.vehicle({ script = script, kwh = 0 })
    for i, kind in ipairs(KINDS) do
        check(want and T.chargerKw(kind, sv) == want[i], string.format("%s on the %s: %s kW (%s)", car, kind,
            tostring(T.chargerKw(kind, sv)), tostring(want and want[i])))
    end
    H.removeVehicle(sv)
    seen = seen + 1
end
check(seen == 10, "ten cars in Specs (" .. seen .. ")")
local sv = H.vehicle({ script = "Base.MinidoracatTesla_Semi", kwh = 0 })
check(B.capacity(B.part(sv)) == 822 and T.dcPeak("Supercharger", sv, 1200) == 1200 and T.dcPeak("WallConnector", sv, 11.5) == nil,
    "Semi: 822 kWh; the DC curve peaks at 1200 on the Supercharger, flat on AC")
H.removeVehicle(sv)
end

-- the grid gone: a generator 2 tiles off, full speed, fuel per kWh
H.setHours(400)
local gsq = square(702, 700, 0, { outside = true })
gsq.gen = generator(10, true)
local gv = car(78.4 * 0.10, 700.5, 702.5)
C.plug(sp, gv, siso)
local gchg = B.part(gv):getModData().chg
check(gchg.src == "generator" and gchg.kw == 250, "after the shut-off: a running generator 2 tiles off, 250 kW")
H.setHours(400.25)
C.settle(slo, H.hours())
local got = B.kwh(B.part(gv)) - 7.84
check(near(got, gk, 1e-9) and near(10 - gsq.gen.fuel, got * T.fuelPerKwh(), 1e-9),
    string.format("15 min on the generator: full speed (+%.2f kWh), fuel = kWh x fuelPerKwh (%.3f L)", got, 10 - gsq.gen.fuel))
check((10 - gsq.gen.fuel) / 0.25 > 11.5 * T.fuelPerKwh() * 10, "per hour it burns over 10x what a Wall Connector does")
gsq.gen.fuel = 1
local k1 = B.kwh(B.part(gv))
H.setHours(401.25)
C.settle(slo, H.hours())
check(gsq.gen.fuel == 0 and near(B.kwh(B.part(gv)) - k1, 1 / T.fuelPerKwh(), 1e-6) and gchg.paused == "nopower",
    string.format("1 L left: +%.2f kWh (1 / fuelPerKwh), then dry: nopower", B.kwh(B.part(gv)) - k1))
C.unplug(sp, gv)
-- the same 1 L driven only by the game-minute event (the schedule, no direct C.settle): dry within that minute
gsq.gen = generator(1, true)
local mh0 = H.hours()
local mv = car(78.4 * 0.10, 700.5, 702.5)
C.plug(sp, mv, siso)
local mchg = B.part(mv):getModData().chg
local dryMin = B.chargeHours(mchg, 78.4, 7.84, 7.84 + 1 / T.fuelPerKwh()) * 60
local m, early = 0, true
while mchg.paused ~= "nopower" and m < 10 do
    if m > 0 and gsq.gen.fuel ~= 1 then early = false end -- nothing booked before the due minute
    m = m + 1
    H.setHours(mh0 + m / 60)
    H.fire("EveryOneMinute")
end
check(mchg.paused == "nopower" and m == math.ceil(dryMin) and early,
    string.format("minute events: the 1 L runs dry at %.2f min, nopower at the minute event %d, nothing booked before", dryMin, m))
check(gsq.gen.fuel == 0 and near(B.kwh(B.part(mv)) - 7.84, 1 / T.fuelPerKwh(), 1e-6),
    string.format("...fuel 0, the car +%.3f kWh = 1 L / fuelPerKwh (kWh and fuel conserved)", B.kwh(B.part(mv)) - 7.84))
C.unplug(sp, mv)

-- switched on 40 min after the shut-off left it on nopower, then off mid-charge, by the vanilla ISActivateGenerator
-- (Charging.lua wraps its complete): only the time it ran is booked, its fuel billed before it stops. Sandbox
-- GeneratorTileRange 1 (its least, SandboxOptions.java:253): the generator plugged straight in 2 tiles off still settles.
local range0 = SandboxVars.GeneratorTileRange
SandboxVars.GeneratorTileRange = 1
local sg = generator(10, false)
function sg:setActivated(b) self.on = b end
function sg:getX() return 702 end
function sg:getY() return 700 end
function sg:getZ() return 0 end
gsq.gen = sg
local lv = car(78.4 * 0.10, 700.5, 702.5)
C.plug(sp, lv, siso)
local lchg, lh0 = B.part(lv):getModData().chg, H.hours()
check(lchg.paused == "nopower", "a Model Y on the post after the shut-off, the generator off: nopower")
H.setHours(lh0 + 40 / 60)
ISActivateGenerator.complete({ generator = sg, activate = true })
check(sg.on and near(B.kwh(B.part(lv)), 7.84, 1e-9) and lchg.last == H.hours() and lchg.src == "generator" and sg.fuel == 10,
    "switched on 40 min later (GeneratorTileRange 1, 2 tiles off): those 40 min book nothing, charging on it from now")
H.setHours(lh0 + 55 / 60)
ISActivateGenerator.complete({ generator = sg, activate = false })
local lk = B.kwh(B.part(lv)) - 7.84
check(not sg.on and near(lk, gk, 1e-9) and near(10 - sg.fuel, lk * T.fuelPerKwh(), 1e-9) and lchg.paused == "nopower",
    string.format("switched off 15 min later (range 1): those 15 min booked (+%.2f kWh), fuel billed (%.3f L), then nopower", lk, 10 - sg.fuel))
H.setHours(lh0 + 85 / 60)
C.settle(slo, H.hours())
check(near(B.kwh(B.part(lv)) - 7.84, lk, 1e-12), "30 min with it off: nothing more")
SandboxVars.GeneratorTileRange = range0

-- the wrap's error paths: a settle that throws never stops the vanilla action; a missing class is logged
local logs, log0, around0 = {}, T.log, C.settleAround
T.log = function(m) logs[#logs + 1] = m end
local fake = { complete = function(self) self.n = (self.n or 0) + 1; return "vanilla" end }
C.aroundGenerator(fake, "FakeAction")
C.settleAround = function() error("boom") end
local fa = { generator = sg }
local fr = fake.complete(fa)
check(fr == "vanilla" and fa.n == 1 and #logs == 2 and logs[1]:find("settle around a generator failed", 1, true),
    "a settle that throws: vanilla's complete still runs once, its return value kept, both failures logged")
C.aroundGenerator(nil, "GoneAction")
check(logs[3] and logs[3]:find("GoneAction.complete missing", 1, true), "the class missing: logged, nothing wrapped")
T.log, C.settleAround = log0, around0
C.unplug(sp, lv)

-- full on a generator with little fuel: no step off the charging power (that ran a settle every game minute); hourly,
-- the car's own loads bill the fuel through chg.fed
sg.on, sg.fuel = true, 0.05
local fullv = car(78.4 * 0.90, 700.5, 702.5)
C.plug(sp, fullv, siso)
local fchg = B.part(fullv):getModData().chg
check(fchg.paused == "full" and fchg.power == "generator" and near(C.nextDue() - H.hours(), C.MAX_STEP_H, 1e-9),
    string.format("full on a generator with 0.05 L: next settle in %.2f h (C.MAX_STEP_H), not within the minute", C.nextDue() - H.hours()))
C.unplug(sp, fullv)
gsq.gen = nil

-- no invisible wall after the MOD goes (Chargers.lua, ISMoveableSpriteProps.lua:2379-2385 sets these on a solid one)
local function thump(sprite, cls)
    local o = { _class = cls or "IsoThumpable", block = true, pass = false, thumpable = true, components = "c", sprite = sprite }
    function o:getSprite() local n = self.sprite; return { getName = function() return n end } end
    function o:setSpriteFromName(n) self.sprite = n end
    function o:setBlockAllTheSquare(b) self.block = b end
    function o:setCanPassThrough(b) self.pass = b end
    function o:setIsThumpable(b) self.thumpable = b end
    return o, ISMoveableSpriteProps.removeComponentsBeforePlacing({}, o)
end
local o1, r1 = thump(SCS)
check(not o1.block and o1.pass and not o1.thumpable and r1 == "c" and o1.sprite == SCS,
    "a placed Supercharger (IsoThumpable): not blocking the square by itself, passable, not thumpable; vanilla's call goes on")
local o3 = thump("minidoracat_tesla_01_21")
local o4 = thump("minidoracat_tesla_01_6", "IsoObject") -- vanilla builds a Wall Connector as IsoObject.new (:2330,2342-2343)
check(not o3.block and o3.sprite == "minidoracat_tesla_01_17" and o4.sprite == "minidoracat_tesla_01_2" and o4.block,
    "a plugged tile placed (item picked up plugged, rotating one): goes on the square idle, same facing, in the add packet; "
    .. "the Wall Connector (IsoObject) too, its fields untouched")
local o2 = thump("furniture_seating_01_0")
check(o2.block and not o2.pass and o2.thumpable and o2.sprite == "furniture_seating_01_0", "anyone else's solid moveable: untouched")
end)()

;(function() -- plugged / idle tile (decisions.md 2026-11-09; Charging.lua C.setBusy)
H.section("charger tile: plugged / idle")
for _, o in pairs(SYS.objs) do C.unschedule(o) end
local WC0, WC4, SC18, SC22 = "minidoracat_tesla_01_0", "minidoracat_tesla_01_4", "minidoracat_tesla_01_18", "minidoracat_tesla_01_22"
local i4, i23 = T.ChargerSprites[WC4], T.ChargerSprites["minidoracat_tesla_01_23"]
check(i4.kind == "WallConnector" and i4.facing == "S" and i4.busy and i23.kind == "Supercharger" and i23.facing == "W" and i23.busy
    and not T.ChargerSprites[WC0].busy, "plugged tiles name the same kind and facing as the idle ones (busy = true)")
check(T.ChargerSprites["minidoracat_tesla_01_12"] == nil and T.ChargerSprites["minidoracat_tesla_01_24"] == nil,
    "no plugged Mobile Connector, nothing past _23")
local own = H.player({ name = "own", keys = { [77] = true } })
local function plugAt(x, sprite)
    local lo, iso = charger(x, 1200, { room = {} }, sprite)
    local v = car(20, x + 1.5, 1200.5)
    own.x, own.y = x + 1, 1201
    C.plug(own, v, iso)
    return lo, iso, v
end

local lo, iso, v = plugAt(1200, WC0)
check(lo.vid == v:getId() and iso.sprite == WC4 and iso.sent == 1, "plug a Wall Connector: plugged tile, sent to the clients once")
C.setBusy(lo, true)
check(iso.sent == 1, "already plugged: no second sprite packet")
local sv = B.part(v):getModData().chg
lo.vid = 424242 -- the car unloaded (its id names no loaded car): settle keeps the link
C.settle(lo, H.hours())
check(iso.sprite == WC4, "car only unloaded (C.settle unschedules): still the plugged tile")
lo.vid = v:getId()
C.unplug(own, v)
check(sv and B.part(v):getModData().chg == nil and iso.sprite == WC0 and iso.sent == 2, "unplug: idle tile, sent")

local slo, siso, scv = plugAt(1210, SC18)
check(siso.sprite == SC22 and slo.facing == "N", "plug a north Supercharger: its north plugged tile, facing kept")
local was = siso.sprite
scv.x = scv.x + 10
C.checkCable(scv, B.part(scv), B.part(scv):getModData().chg)
check(was == SC22 and B.part(scv):getModData().chg == nil and siso.sprite == SC18 and siso.sent == 2,
    "car drives off (tooFar): plugged -> idle tile, sent")

local rlo, riso, rv = plugAt(1220, "minidoracat_tesla_01_1")
check(riso.sprite == "minidoracat_tesla_01_5", "east Wall Connector: _5")
local sent = riso.sent
C.onChargerRemoved(rlo)
check(B.part(rv):getModData().chg == nil and rlo.vid == false and riso.sprite == "minidoracat_tesla_01_5" and riso.sent == sent,
    "picked up / destroyed (removed): unplugged, the leaving tile kept, no sprite packet (it could land after the removal)")

local plo, piso, pv = plugAt(1230, WC0)
was = piso.sprite
B.part(pv).item = nil
C.settle(plo, H.hours())
check(was == WC4 and B.part(pv):getModData().chg == nil and piso.sprite == WC0, "pack gone (pack): plugged -> idle tile")

-- the pack gone some other way than the uninstall action, then the charger removed: the unplug's own settle stops it
-- again with "pack" (C.settle), and that nested unlink must not send a sprite packet either (review round 2)
local qlo, qiso, qv = plugAt(1295, WC0)
B.part(qv).item = nil
local qsent = qiso.sent
C.onChargerRemoved(qlo)
check(B.part(qv):getModData().chg == nil and qiso.sprite == WC4 and qiso.sent == qsent,
    "pack gone, then removed: unplugged by the nested pack stop, the leaving tile kept, no sprite packet")

local mlo, miso = plugAt(1240, "minidoracat_tesla_01_8")
check(mlo.vid and miso.sprite == "minidoracat_tesla_01_8" and miso.sent == nil, "Mobile Connector: one tile, nothing sent")

-- restart: ids reallocated, vid nil. A save from before the plugged tiles: its Wall Connector shows the idle one
local llo, liso, lv = plugAt(1250, WC0)
H.removeVehicle(lv)
llo.vid = nil
C.unschedule(llo)
liso.sprite = WC0
lv.id = 9100
H.addVehicle(lv)
H.fire("OnSpawnVehicleEnd", lv)
check(llo.vid == 9100 and liso.sprite == WC4, "old save's Wall Connector, car loads: relinked, plugged tile")
-- the car's chunk first, the charger's after it (relink found no IsoObject)
H.removeVehicle(lv)
llo.vid, llo.iso = nil, nil
liso.sprite = WC0
lv.id = 9101
H.addVehicle(lv)
H.fire("OnSpawnVehicleEnd", lv)
check(llo.vid == 9101 and liso.sprite == WC0, "charger not loaded at relink: nothing to swap yet")
llo.iso = liso
C.onChargerLoaded(llo, liso)
check(liso.sprite == WC4, "its tile loads later: plugged tile")
-- put back out of reach (a packed car, issue #20) while the charger is not loaded: unplugged at the relink, not left
-- waiting for the charger's square
H.removeVehicle(lv)
llo.vid, llo.iso = nil, nil
lv.id, lv.x = 9102, lv.x + 40
H.addVehicle(lv)
H.fire("OnSpawnVehicleEnd", lv)
check(B.part(lv):getModData().chg == nil and not llo.vid, "out of reach, charger not loaded: unplugged at the relink")
llo.iso = liso
-- a truck backing a house (ps.gx) is left to the charger's settle: its unplug needs the generator's square (PS.update)
local ylo, yiso, yv = plugAt(1305, WC0)
H.removeVehicle(yv)
ylo.vid, ylo.iso = nil, nil
B.part(yv):getModData().ps = { gx = 1, gy = 1, gz = 0 }
yv.id, yv.x = 9103, yv.x + 40
H.addVehicle(yv)
H.fire("OnSpawnVehicleEnd", yv)
check(B.part(yv):getModData().chg ~= nil and ylo.vid == 9103, "out of reach, backing a house: left to the charger's settle")
C.unschedule(ylo)
B.part(yv):getModData().ps, B.part(yv):getModData().chg, ylo.vid, ylo.iso = nil, nil, false, yiso
H.removeVehicle(yv)
-- an old save's car whose pack is gone: relink's settle unplugs it at once, so no plugged-then-idle packet pair
local xlo, xiso, xv = plugAt(1285, WC0)
H.removeVehicle(xv)
xlo.vid = nil
C.unschedule(xlo)
xiso.sprite = WC0
local xsent = xiso.sent
B.part(xv).item = nil
xv.id = 9300
H.addVehicle(xv)
H.fire("OnSpawnVehicleEnd", xv)
check(B.part(xv):getModData().chg == nil and xiso.sprite == WC0 and xiso.sent == xsent,
    "relink unplugged at once by its settle (no pack): idle tile, no sprite packet")
H.removeVehicle(xv)

-- plugged tile, its car deleted or blown up: no car relinks; C.RETRY_H after the tile loaded, the idle tile
local glo, giso = charger(1260, 1200, { room = {} }, SC22)
C.onChargerLoaded(glo, giso)
check(giso.sprite == SC22 and C.nextDue() <= H.hours() + C.RETRY_H + 1e-9, "plugged tile loads with no car: waits for a relink")
H.setHours(H.hours() + C.RETRY_H / 2)
H.fire("EveryOneMinute")
check(giso.sprite == SC22, "half the wait: still plugged")
H.setHours(H.hours() + C.RETRY_H)
H.fire("EveryOneMinute")
check(giso.sprite == SC18 and glo.vid == nil, "no car came: idle tile")
-- the same, but the car relinks within the wait: stays plugged
local klo, kiso, kv = plugAt(1270, SC18)
H.removeVehicle(kv)
klo.vid = nil
C.unschedule(klo)
C.onChargerLoaded(klo, kiso)
kv.id = 9200
H.addVehicle(kv)
H.fire("OnSpawnVehicleEnd", kv)
H.setHours(H.hours() + C.RETRY_H * 2)
H.fire("EveryOneMinute")
check(klo.vid == 9200 and kiso.sprite == SC22, "the car relinks within the wait: plugged tile stays")
-- later the car unloads (only that): its due settle must not take the load check's idle tile
H.removeVehicle(kv)
C.settle(klo, H.hours())
check(kiso.sprite == SC22 and klo.loadCheck == nil, "after a relink the load check is gone: the car only unloading keeps the plugged tile")
H.addVehicle(kv)
C.unplug(own, kv)
-- same session: the chunk loads again, vid still names the car that was deleted meanwhile
local slo2, siso3, sv2 = plugAt(1275, SC18)
H.removeVehicle(sv2)
C.onChargerLoaded(slo2, siso3)
H.setHours(H.hours() + C.RETRY_H + 0.01)
H.fire("EveryOneMinute")
check(slo2.vid ~= nil and siso3.sprite == SC18, "same session, vid still set, no car came after the tile loaded: idle tile")

H.side(false, false) -- SP: no packet
local slo2, siso2 = plugAt(1290, WC0)
check(siso2.sprite == WC4 and siso2.sent == nil, "SP: plugged tile, nothing transmitted")
H.side(false, true)
end)()

;(function() -- E1/S4: the Roadster Rocket's air tank refill (server Thruster.lua H.settle) always off the pack
H.section("thrusters: the tank's refill paid by the pack, booked by C.settle before the charge it adds")
local YS = T.Specs["Base.MinidoracatTesla_ModelY"]
H.require("MinidoracatTesla/Thruster") -- shared
assert(loadfile("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/server/MinidoracatTesla/Thruster.lua"))()
local TH = T.Thruster
YS.thruster = {}
local lo, iso = charger(900, 900, { room = {} }) -- grid: free to the car
local vt = car(40, 902.5, 903.5)
local pt = H.player({ name = "own", keys = { [77] = true }, x = 901, y = 902 })
local part = B.part(vt)
H.setHours(120)
part:getModData().thr = { gas = 0.5, at = H.hours() - 0.25 } -- half the 30 refill minutes due: half a tank, 20 kWh
local k0 = B.kwh(part)
C.plug(pt, vt, iso)
local thr = part:getModData().thr
check(part:getModData().chg ~= nil and near(B.kwh(part), k0 - 20, 1e-6) and near(thr.gas, 1) and thr.at == H.hours(),
    "S4 plug: the plug's settle books the refill owed so far off the pack (20 kWh)")
thr.gas, thr.at = 0.75, H.hours() -- a quarter tank owed (10 kWh): the pack keeps more than its 12 V floor
H.setHours(H.hours() + 0.25)
C.unplug(pt, vt)
local k = B.kwh(part)
check(near(k, k0 - 30 + 0.25 * 11.5, 1e-6) and near(thr.gas, 1) and thr.at == H.hours(),
    "S4 unplug: the refill while plugged off the pack too (10 kWh), then the charge this stretch added: "
    .. string.format("%.4f", k - k0))
TH.settle(vt, part)
check(near(B.kwh(part), k, 1e-6), "... nothing left for the pack to pay after")
thr.busy = { act = "fly", by = "own" }
C.plug(pt, vt, iso)
local s = H.sent[#H.sent]
check(part:getModData().chg == nil and s.command == "deny" and s.args.reason == "THRUST_BUSY",
    "E1: a cable plugged in mid-action: THRUST_BUSY, not linked")
thr.busy = nil
-- S4: the pack at its 12V floor, plugged on the grid: the air is booked before the charge, so this settle refills
-- nothing (the tank stays, its clock moves on: that stretch is not refilled), the charge goes to the pack; from the
-- next settle the charge pays it, cut at the floor
C.plug(pt, vt, iso)
thr = part:getModData().thr
thr.gas, thr.at = 0.5, H.hours()
part:setContainerContentAmount(B.capacity(part) * T.DCDC_MIN_PCT / 100)
local k8 = B.kwh(part)
H.setHours(H.hours() + 0.125)
C.settle(lo, H.hours())
check(thr.gas == 0.5 and thr.at == H.hours() and near(B.kwh(part) - k8, 0.125 * 11.5, 1e-6),
    "S4: the pack at its floor, plugged in: no refill this settle, the tank's clock moved on, only the charge added: "
    .. string.format("gas %.3f kWh %+.4f", thr.gas, B.kwh(part) - k8))
H.setHours(H.hours() + 0.125)
C.settle(lo, H.hours())
check(near(thr.gas, 0.5 + 0.25 * (0.125 * 11.5) / 10, 1e-6) and thr.at == H.hours() and near(B.kwh(part) - k8, 0.125 * 11.5, 1e-6),
    "S4: the next settle: the charge the last one added pays the refill, cut at the floor, then this stretch's charge: "
    .. string.format("gas %.4f kWh %+.4f", thr.gas, B.kwh(part) - k8))
C.unplug(pt, vt)
YS.thruster = nil
Events.OnSpawnVehicleEnd.Remove(TH.onLoad)
end)()
