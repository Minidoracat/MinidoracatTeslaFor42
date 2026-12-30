--[[
Smoke harness: fake PZ globals, load the real MOD Lua, then dofile scripts/harness/test_*.lua in name order.

    lua scripts/smoke_harness.lua        (run from the repo root; plain Lua 5.x)

Each test file uses the global H (helpers below) and the real MOD tables. It is standard Lua, not Kahlua:
next/xpcall/table.sort misuse is caught by scripts/verify_mod.py, not here. Engine-only behaviour needs E2E.

Writing tests: run the path that would crash (second round, cleanup), add negative assertions for every
safety boundary, and plant a violation once to prove a new check catches it.
]]

local MEDIA = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua"

H = { failures = 0, sent = {}, clientSent = {}, logLines = {} }

-- a number from the real scripts (after = text that starts the block, e.g. "item MinidoracatTesla_ModelYBattery")
function H.scriptValue(file, key, after)
    local f = assert(io.open(MEDIA:gsub("/lua$", "/scripts/") .. file, "r"))
    local s = f:read("*a")
    f:close()
    if after then s = s:sub((assert(s:find(after, 1, true), after))) end
    return tonumber(s:match("\n%s*" .. key .. "%s*=%s*([%d%.]+)"))
end
-- the side doors a Tesla has, by the template its script inherits (MinidoracatTesla_template.txt: Core, CoreNoFrunk,
-- Cab, Solo and SoloNoFrunk the front two, Base all four; test_cabin checks the template file against this); car =
-- "ModelY". -> door ids, template name
H.TEMPLATE_DOORS = { MinidoracatTeslaCab = { "DoorFrontLeft", "DoorFrontRight" },
    MinidoracatTeslaSolo = { "DoorFrontLeft", "DoorFrontRight" },
    MinidoracatTeslaSoloNoFrunk = { "DoorFrontLeft", "DoorFrontRight" },
    MinidoracatTeslaCore = { "DoorFrontLeft", "DoorFrontRight" },
    MinidoracatTeslaCoreNoFrunk = { "DoorFrontLeft", "DoorFrontRight" },
    MinidoracatTeslaBase = { "DoorFrontLeft", "DoorFrontRight", "DoorRearLeft", "DoorRearRight" } }
function H.carDoors(car)
    local f = assert(io.open(MEDIA:gsub("/lua$", "/scripts/") .. "vehicles/MinidoracatTesla_" .. car .. ".txt", "r"))
    local s = f:read("*a")
    f:close()
    local own = s:match("\n%s*vehicle MinidoracatTesla_" .. car .. "%s*(%b{})") or ""
    local tpl = own:match("\n%s*template! = ([%w_]+),")
    -- a car split into its body template and its paints (livery packs inherit the body): the body's template
    local body = tpl and s:match("\n%s*template vehicle " .. tpl .. "%s*(%b{})")
    if body then tpl = body:match("\n%s*template! = ([%w_]+),") end
    return H.TEMPLATE_DOORS[tpl], tpl
end
-- per Tesla: its script's engineForce and its pack item's int MaxCapacity (H.vehicle; other packs get 63)
local ENGINE_FORCE, PACK_CAP = {}, {}
for _, car in ipairs({ "ModelY", "Model3", "Cybertruck", "ModelS", "ModelX", "ModelYL", "Roadster", "Cybercab", "Semi",
    "Roadster2" }) do
    ENGINE_FORCE["Base.MinidoracatTesla_" .. car] = H.scriptValue("vehicles/MinidoracatTesla_" .. car .. ".txt", "engineForce")
    PACK_CAP["Base.MinidoracatTesla_" .. car .. "Battery"] = H.scriptValue("items/MinidoracatTesla_items.txt", "MaxCapacity",
        "item MinidoracatTesla_" .. car .. "Battery")
end

-- ---------------------------------------------------------------- side, time, sandbox
local side = { client = false, server = true }
function isClient() return side.client end
function isServer() return side.server end
function H.side(client, server) side.client, side.server = client, server end -- (false,true)=MP server, (false,false)=SP

local worldHours = 1000
local nowMs = 5000000
function H.hours() return worldHours end
function H.setHours(h) worldHours = h end
function getTimestampMs() return nowMs end
function H.advanceMs(ms) nowMs = nowMs + ms end
H.paused = false
function isGamePaused() return H.paused end -- SP pause (H.paused = true)
local unmodded = 1 -- GameTime.getUnmoddedMultiplier: frame time x 60 x the game speed (GameTime.java:1018-1022)
function H.setMultiplier(m) unmodded = m end
local gameTime = {
    getWorldAgeHours = function() return worldHours end,
    getMinutesPerDay = function() return 90 end, -- DayLength default: 1 game minute = 3.75 s
    getHour = function() return 9 end, getMinutes = function() return 30 end,
    getUnmoddedMultiplier = function() return unmodded end,
}
function getGameTime() return gameTime end

SandboxVars = { MinidoracatTesla = { RangeMultiplier = 1.0, ChargeSpeedMultiplier = 1.0 },
    VehicleEasyUse = false, ZombieAttractionMultiplier = 1.0, GeneratorFuelConsumption = 0.1 }
H.mods = {} -- getActivatedMods: ids set true are loaded
function getActivatedMods() return { contains = function(_, id) return H.mods[id] == true end } end

local rand = 0.5 -- ZombRandFloat returns min + rand*(max-min)
function H.setRand(r) rand = r end
function ZombRandFloat(a, b) return a + (b - a) * rand end
function ZombRand(a, b) if b then return a + math.floor((b - a) * rand) end return math.floor(a * rand) end

function getText(key, ...) return key end
function getTextOrNull(key) return key end
-- vehicle scripts by full name: Livery.lua L.add asks for a livery's own, Remote R.onLoad whether one still exists
H.vehicleScripts = {}
function getScriptManager() return { getVehicle = function(_, name) return H.vehicleScripts[name] end } end
-- a test's livery fixture: its script as the pack tool writes it (carModelName = the base), then registered
function H.livery(def)
    H.vehicleScripts["Base." .. def.id] = { getCarModelName = function() return def.base end,
        getSkinCount = function() return def.colors and #def.colors or 0 end }
    return MinidoracatTesla.Livery.add(def)
end
-- MOD log lines (print) are kept, not shown; test output uses io.write
function print(...) local t = {} for i = 1, select("#", ...) do t[#t + 1] = tostring(select(i, ...)) end H.logLines[#H.logLines + 1] = table.concat(t, " ") end

Capability = { ManipulateVehicle = "ManipulateVehicle" }
function checkPermissions(player, cap) return player and player._admin == true end
function instanceof(o, cls)
    return type(o) == "table" and (o._class == cls or (o._class == "IsoAnimal" and cls == "IsoPlayer"))
end

-- ---------------------------------------------------------------- events
local handlers = {}
Events = setmetatable({}, {
    __index = function(t, name)
        local ev = { Add = function(fn) handlers[name] = handlers[name] or {}; table.insert(handlers[name], fn) end,
            Remove = function(fn) -- the first one only, as the game's (Event.java:119): one added twice stays once
                local list = handlers[name] or {}
                for i = 1, #list do if list[i] == fn then table.remove(list, i) break end end
            end }
        rawset(t, name, ev)
        return ev
    end,
})
function H.fire(name, ...) -- as Event.trigger (Event.java:52-62): a handler that removes itself does not skip the next
    local list = handlers[name] or {}
    local i = 1
    while list[i] do
        local fn = list[i]
        fn(...)
        if list[i] == fn then i = i + 1 end
    end
end
function H.count(name) return #(handlers[name] or {}) end

function sendServerCommand(player, module, command, args)
    if args == nil and type(player) == "string" then -- broadcast form (module, command, args): player = nil
        player, module, command, args = nil, player, module, command
    end
    H.sent[#H.sent + 1] = { player = player, module = module, command = command, args = args }
end
function getNumActivePlayers() return 0 end
function sendClientCommand(player, module, command, args)
    H.clientSent[#H.clientSent + 1] = { player = player, module = module, command = command, args = args }
end
-- The MP server receiving what the client sent: H.clientSent after index `from` goes through the real dispatch
-- (Commands.lua, with its per-player budget) one by one, now (getTimestampMs); handlers are swapped for counters so a
-- client test needs no server fakes. Returns { [command] = how many reached the handler }, #H.clientSent.
function H.serve(from)
    local T, got = MinidoracatTesla, {}
    local real, c, s = T.ServerCommands, isClient(), isServer()
    T.ServerCommands = setmetatable({}, { __index = function(_, cmd)
        return real[cmd] and function() got[cmd] = (got[cmd] or 0) + 1 end
    end })
    H.side(false, true)
    for i = from + 1, #H.clientSent do
        local m = H.clientSent[i]
        H.fire("OnClientCommand", m.module, m.command, m.player, m.args)
    end
    H.side(c, s)
    T.ServerCommands = real
    return got, #H.clientSent
end
-- the most of `times` (ascending ms) inside any `ms` long stretch: a client rhythm's busiest window
function H.busiest(times, ms)
    local most, k = 0, 1
    for j = 1, #times do
        while times[j] - times[k] >= ms do k = k + 1 end
        most = math.max(most, j - k + 1)
    end
    return most
end

-- ---------------------------------------------------------------- vehicles
local vehicles = {}
function getVehicleById(id) return vehicles[id and math.floor(id)] end

local function newItem(fullType, maxCap)
    local it = { fullType = fullType, maxCap = maxCap, uses = 1, cond = 100, md = {}, broken = false, syncs = 0 }
    function it:getFullType() return self.fullType end
    function it:getMaxCapacity() return self.maxCap end
    function it:getCurrentUsesFloat() return self.uses end
    function it:setUsedDelta(v) self.uses = v end
    function it:getCondition() return self.cond end
    function it:getConditionMax() return 100 end
    function it:setCondition(v, sound)
        self.cond = math.max(0, math.min(100, math.floor(v)))
        self.broken = self.cond <= 0
    end
    function it:getModData() return self.md end
    function it:syncItemFields() self.syncs = self.syncs + 1 end
    return it
end
H.newItem = newItem

local function newPart(id, opts)
    local p = { id = id, md = {}, item = opts.item, contentType = opts.contentType, cond = opts.cond or 100 }
    function p:getId() return self.id end
    function p:getVehicle() return self.veh end
    function p:getModData() return self.md end
    function p:getInventoryItem() return self.item end
    function p:getContainerContentType() return self.contentType end
    function p:getContainerCapacity() return self.item and self.item:getMaxCapacity() or 0 end
    function p:getContainerContentAmount() return self.md.contentAmount or 0 end
    function p:getCondition() return self.cond end
    function p:setCondition(v)
        self.cond = math.max(0, math.min(100, math.floor(v)))
        if self.item and self.item.setCondition then self.item:setCondition(self.cond, false) end
    end
    -- part.float32 = true: stores what the engine's float keeps (VehiclePart.java:375-387; 20 % of 123 reads 24.6000004)
    function p:setContainerContentAmount(v)
        local cap = self:getContainerCapacity()
        v = math.max(0, math.min(v, cap))
        if self.float32 then v = string.unpack("<f", string.pack("<f", v)) end
        self.md.contentAmount = v
    end
    function p:setRandomCondition() end
    return p
end

-- H.vehicle{ script=, kwh=, pack=(full type), noPack=(true: no battery item in GasTank), cond=, running=, speed=, id=, x=, y=, z= }
local nextId = 1
function H.vehicle(o)
    o = o or {}
    local v = { id = o.id or nextId, script = o.script or "Base.MinidoracatTesla_ModelY", parts = {},
        running = o.running or false, speed = o.speed or 0, brakeSpeed = 0, transmits = 0, usedDeltaTx = 0,
        condTx = 0, itemTx = 0, partStats = 0, bulletStats = 0,
        x = o.x or 100.5, y = o.y or 100.5, z = o.z or 0, good = o.good or false, keyId = 77, driver = nil, feature = nil }
    nextId = math.max(nextId, v.id) + 1
    -- the car's own pack (Model 3 script -> Model 3 pack); any other script keeps the Model Y pack
    local pack = o.pack or (PACK_CAP[v.script .. "Battery"] and v.script .. "Battery") or "Base.MinidoracatTesla_ModelYBattery"
    local packCap = PACK_CAP[pack] or 63
    v.parts.GasTank = newPart("GasTank", { contentType = "Electricity", item = not o.noPack and newItem(pack, packCap) or nil })
    v.parts.Battery = newPart("Battery", { item = newItem("Base.CarBattery3", 0) })
    v.parts.Engine = newPart("Engine", {})
    v.parts.Heater = newPart("Heater", {})
    for _, p in pairs(v.parts) do p.veh = v end
    if not o.legacy then v.parts.GasTank.md.dur = 1 end
    if o.cond ~= nil then v.parts.GasTank:setCondition(o.cond) end
    if o.kwh then v.parts.GasTank:setContainerContentAmount(o.kwh) end
    function v:getId() return self.id end
    function v:getScriptName() return self.script end
    function v:getPartById(id) return self.parts[id] end
    function v:getBattery() return self.parts.Battery end
    function v:isEngineRunning() return self.running end
    function v:getCurrentSpeedKmHour() return self.speed end
    function v:getBrakeSpeedBetweenUpdate() return self.brakeSpeed end
    function v:transmitPartModData() self.transmits = self.transmits + 1 end
    function v:transmitPartUsedDelta() self.usedDeltaTx = self.usedDeltaTx + 1 end
    function v:transmitPartCondition() self.condTx = self.condTx + 1 end
    function v:transmitPartItem() self.itemTx = self.itemTx + 1 end
    function v:updatePartStats() self.partStats = self.partStats + 1 end
    function v:updateBulletStats() self.bulletStats = self.bulletStats + 1 end
    function v:hasEnoughGasToRun() return self.parts.GasTank:getContainerContentAmount() > 0.0005 end
    function v:isGoodCar() return self.good end
    function v:isDriver(p) return self.driver == p end
    function v:getDriver() return self.driver end
    function v:getNetPlayerId() return self.npid or -1 end -- MP physics authority: -1 = the server's (BaseVehicle.java:657)
    -- enter = true, a car on Server only (BaseVehicle.java:4012-4022): hitched to a driverless car, towing it or towed
    -- by it, the engine re-hitches with this car as the tractor and constraintChanged (:10183-10198) gives both to
    -- this car's driver; else this car alone goes to the player. Authority only: who tows whom is not swapped here
    function v:authorizationServerOnSeat(p)
        self.grants = (self.grants or 0) + 1
        if self:getNetPlayerId() ~= -1 then return end
        local t, h = self.getVehicleTowing and self:getVehicleTowing(), self:getVehicleTowedBy()
        local other = t and not t:getDriver() and t or h and not h:getDriver() and h
        if other then
            self.rehitches = (self.rehitches or 0) + 1
            self.npid = self.driver and self.driver:getOnlineID() or -1
            other.npid = self.npid
        else
            self.npid = p:getOnlineID()
        end
    end
    function v:getVehicleTowedBy() return self.towedBy end
    function v:getX() return self.x end
    function v:getY() return self.y end
    function v:getZ() return self.z end
    function v:getDebugZ() return self.dz or self.z end
    function v:getSquare() return vehicles[self.id] == self and { getZ = function() return self.z or 0 end } or nil end -- removed (H.removeVehicle): no square
    function v:getKeyId() return self.keyId end
    function v:isKeysInIgnition() return false end
    function v:isEngineStarted() return self.starting == true end -- Starting..StartingSuccess (VehicleEngine.java:365-370)
    function v:isHotwired() return self.hotwired == true end -- H.vehicle(...).hotwired = true
    local fakeDoorObj = {
        isLocked = function() return v.locked == true end,
        setLocked = function(_, b) v.locked = b end,
        isLockBroken = function() return v.lockBroken == true end,
        isOpen = function() return v.doorOpen == true end,
    }
    v._fakeDoor = {
        getId = function() return "DoorFrontLeft" end,
        getDoor = function() return fakeDoorObj end,
        getInventoryItem = function() return {} end,
    }
    function v:getMaxPassengers() return 4 end
    function v:getPassengerDoor(seat) return seat == 0 and self._fakeDoor or nil end
    function v:getSeat(p) return self.driver == p and 0 or -1 end
    function v:isAnyDoorLocked() return self.locked == true end -- H.vehicle(...).locked = true (BaseVehicle.java:9343)
    function v:setEngineFeature(q, l, f) self.feature = { q, l, f } end
    function v:getEngineQuality() return self.feature and self.feature[1] or 100 end
    function v:setColorHSV(h, s, val) self.hsv = { h, s, val } end
    function v:getColorHue() return (self.hsv or { 0.69 })[1] end
    function v:getColorSaturation() return (self.hsv or { 0, 0.58 })[2] end
    function v:getColorValue() return (self.hsv or { 0, 0, 0.296 })[3] end
    function v:transmitColorHSV() self.colorTx = (self.colorTx or 0) + 1 end
    function v:setSkinIndex(i) self.skin = i end
    function v:transmitSkinIndex() self.skinTx = (self.skinTx or 0) + 1 end
    function v:getScript() return { getEngineLoudness = function() return 20 end, getEngineForce = function() return ENGINE_FORCE[self.script] end } end
    vehicles[v.id] = v
    return v
end
function H.removeVehicle(v) vehicles[v.id] = nil end
function H.addVehicle(v) vehicles[v.id] = v end -- loaded again (H.removeVehicle)

-- H.player{ name=, admin=, x=, y=, z=, keys={id=true}, num=, oid= }; each its own connection slot, online id =
-- slot * 4 + split-screen index like the engine's (GameServer.java:2686, ConnectCoopPacket.java:125): a guest of
-- player p is H.player{ num = 1 } with oid = p.oid + 1
local onlineIds, registered = 0, {}
function getPlayerByOnlineID(id) return registered[id] end
local nobody = { size = function() return 0 end }
function getOnlinePlayers() return nobody end
function H.player(o)
    o = o or {}
    onlineIds = onlineIds + 1
    local p = { name = o.name or "alice", _admin = o.admin or false, x = o.x or 100, y = o.y or 100, z = o.z or 0,
        keys = o.keys or {}, vehicle = nil, num = o.num or 0, oid = o.oid or onlineIds * 4 + (o.num or 0),
        _class = "IsoPlayer" }
    registered[p.oid] = p
    function p:getOnlineID() return self.oid end
    function p:getUsername() return self.name end
    function p:getPlayerNum() return self.num end -- split-screen slot (IsoPlayer.java:979)
    function p:getJoypadBind() return self.pad or -1 end -- H.player.pad: a controller's id; -1 keyboard (IsoPlayer.java)
    function p:isSneaking() return self.sneak == true end -- C toggles it, in a car too (IsoPlayer.java:3373-3377)
    function p:setSneaking(b) self.sneak = b end
    function p:getVehicle() return self.vehicle end
    function p:getX() return self.x end
    function p:getY() return self.y end
    function p:getZ() return self.z end
    function p:getCurrentSquare() return { getZ = function() return self.z or 0 end } end
    -- the engine's: Manhattan (IsoUtils.java:43-45). An object: both floats (IsoMovingObject.java:605-607); x, y: the
    -- DistTo(int, int) overload (:601-603), Lua's numbers cut toward zero (KahluaNumberConverter.java:28-30 intValue)
    function p:DistTo(a, b)
        local x, y
        if type(a) == "table" then
            x, y = a:getX(), a:getY()
        else
            local function int(n) return n < 0 and math.ceil(n) or math.floor(n) end
            x, y = int(a), int(b)
        end
        return math.abs(self.x - x) + math.abs(self.y - y)
    end
    function p:isDead() return self.dead == true end
    function p:isBlockMovement() return false end
    function p:isBuildCheat() return self.buildCheat == true end -- an admin's build cheat (IsoGameCharacter.java:12113)
    function p:getRole() local me = self return { hasCapability = function() return me._admin == true end } end
    function p:getInventory()
        local keys = self.keys
        return { haveThisKeyId = function(_, id) return keys[id] and {} or nil end,
            getFirstTypeEvalArgRecurse = function() return nil end } -- no wallet or bag (test_keys has real ones)
    end
    return p
end

-- vanilla tables the MOD calls into
Vehicles = { ContainerAccess = { TruckBedOpen = function(v, part, chr) -- Vehicles.lua:37-41
    return not chr:getVehicle() and v:isInArea(part:getArea(), chr)
end }, Update = { Engine = function(v) v.vanillaEngine = (v.vanillaEngine or 0) + 1 end }, Use = { EngineDoor = function() end } }
VehicleUtils = { createPartInventoryItem = function(part) return part:getInventoryItem() end }
VehicleZoneDistribution = { parkingstall = { vehicles = {} }, good = { vehicles = {} }, delivery = { vehicles = {} } }

-- Global ModData (ModData.java) and the server's GOS systems (SGlobalObjects.java:31-39): one in-memory copy for the
-- whole run, H.moddata[tag] / H.gos[name] = { md, keys, registers } for the tests to look into. Another mod's system
-- (SGlobalObjects.getSystemByName, :60-69): its Lua object in H.gosByName[name], none by default.
H.moddata, H.gos = {}, {}
function checkSaveFileExists(path)
    local sys = H.gos[path:match("^gos_(.+)%.bin$")]
    return sys ~= nil and sys.version ~= nil
end
ModData = {
    getOrCreate = function(k) H.moddata[k] = H.moddata[k] or {}; return H.moddata[k] end,
    exists = function(k) return H.moddata[k] ~= nil end,
    remove = function(k) local t = H.moddata[k]; H.moddata[k] = nil; return t end,
}
SGlobalObjects = { registerSystem = function(name)
    local sys = H.gos[name] or { md = {}, registers = 0 }
    H.gos[name] = sys
    sys.registers = sys.registers + 1
    return { setModDataKeys = function(_, keys) sys.keys = keys end, setObjectModDataKeys = function() end,
        setObjectSyncKeys = function() end, getModData = function() return sys.md end,
        loadedWorldVersion = function() return sys.version or -1 end }
end, getSystemByName = function(name)
    local md = H.gosByName and H.gosByName[name]
    return md and { getModData = function() return md end } or nil
end }
-- vanilla door and lock actions the MOD wraps at load (Liftgate.lua, Sentry.lua): complete() like vanilla's
-- (shared/Vehicles/TimedActions/*.lua); tests may replace them before loading the module that wraps them
local function doorOf(a) return a.part and a.part.getDoor and a.part:getDoor() end
ISOpenVehicleDoor = { complete = function(self) local d = doorOf(self); if d and not d:isLocked() then d:setOpen(true) end return true end }
ISCloseVehicleDoor = { complete = function(self) local d = doorOf(self); if d then d:setOpen(false) end return true end }
ISLockDoors = { complete = function(self) -- every cabin door that is not broken (ISLockDoors.lua:34-63)
    for seat = 0, self.vehicle:getMaxPassengers() - 1 do
        local door = self.vehicle:getPassengerDoor(seat):getDoor()
        if not door:isLockBroken() then door:setLocked(self.locked) end
    end
    return true
end }
ISLockVehicleDoor = { complete = function(self) -- ISLockVehicleDoor.lua:28-46
    if not self.part:getDoor():isLockBroken() then self.part:getDoor():setLocked(true) end
    return true
end }
-- vanilla part install (ISInstallVehiclePart.lua:93-95, fits the item); Liftgate.lua wraps complete()
ISInstallVehiclePart = { complete = function() return true end }
ISUninstallVehiclePart = { complete = function(self) if self and self.onComplete then self:onComplete() end return true end }
ContainerButtonIcons = { TrailerTrunk = "trunk", TruckBed = "bed" } -- shared/Definitions/ContainerButtonIcons.lua:102-103
-- vanilla floor / wall placement check (ISMoveableSpriteProps.lua:1736); Chargers.lua wraps it. `free` stands in for
-- everything vanilla checks. The cursor panel text (:577) and vanilla's red line helper (:519-527) for the move guard.
-- removeComponentsBeforePlacing: the last call on a placed object before it goes on the square (:2527; Chargers.lua).
ISMoveableSpriteProps = { canPlaceMoveableInternal = function(self, ...) self.got = { n = select("#", ...), ... } return self.free ~= false end,
    getInfoPanelDescription = function() return {} end,
    addLineToInfoTable = function(t, txt, r, g, b) t[#t + 1] = { { txt = txt, r = r, g = g, b = b } }; return t end,
    bhc = { getR = function() return 1 end, getG = function() return 0 end, getB = function() return 0 end },
    removeComponentsBeforePlacing = function(_, obj) return obj.components end }
-- vanilla pick up / place / rotate action (ISMoveablesAction.lua:236-255); Chargers.lua wraps complete(). `done`
-- counts what vanilla would have moved; `onComplete` stands in for what vanilla did to the world (a placed object).
ISMoveablesAction = { complete = function(self)
    self.done = (self.done or 0) + 1
    if self.onComplete then self.onComplete(self) end
    return true
end }
-- vanilla generator actions (ISTakeGenerator.lua:39-53 hands out getGeneratorItemType, ISPlugGenerator.lua:38-41,
-- ISDestroyStuffAction.lua:250-252,330); Powershare.lua refuses them on its own generator. `done` = vanilla ran.
local function vanillaAction(name)
    return { Type = name, complete = function(self) self.done = true; return true end }
end
ISTakeGenerator, ISPlugGenerator, ISDestroyStuffAction =
    vanillaAction("ISTakeGenerator"), vanillaAction("ISPlugGenerator"), vanillaAction("ISDestroyStuffAction")
-- vanilla corpse and heavy item actions; TrailerLock.lua refuses them on a locked trailer's box
ISGrabCorpseItem, ISEquipHeavyItem, ISDropCorpseIntoContainer, ISItemSlotAddAction = vanillaAction("ISGrabCorpseItem"),
    vanillaAction("ISEquipHeavyItem"), vanillaAction("ISDropCorpseIntoContainer"), vanillaAction("ISItemSlotAddAction")
for _, c in ipairs({ ISGrabCorpseItem, ISEquipHeavyItem, ISDropCorpseIntoContainer, ISItemSlotAddAction }) do
    c.isValid = function() return true end
end
-- ISActivateGenerator.lua:40-50 (no failToStart): switches it; Charging.lua settles the chargers around it before and after
ISActivateGenerator = { Type = "ISActivateGenerator", complete = function(self)
    self.done = true
    if self.generator and self.generator.setActivated then self.generator:setActivated(self.activate) end
    return true
end }
FixingManager = { fixItem = function(item, chr, fixing, fixer)
    if FixingManager.onFix then return FixingManager.onFix(item, chr, fixing, fixer) end
    item:setCondition(math.min(100, item:getCondition() + 10), false)
end }
ISFixVehiclePartAction = { Type = "ISFixVehiclePartAction", complete = function(self)
    self.vanillaDone = true
    FixingManager.fixItem(self.item, self.character, self.fixing, self.fixer)
    return true
end }
ISFixAction = { Type = "ISFixAction", complete = function(self)
    self.vanillaDone = true
    FixingManager.fixItem(self.item, self.character, self.fixing, self.fixer)
    return true
end }

-- ---------------------------------------------------------------- loader
local loaded = {}
function require(name)
    if loaded[name] then return true end
    loaded[name] = true
    for _, dir in ipairs({ "shared", "server", "client" }) do
        local chunk = loadfile(MEDIA .. "/" .. dir .. "/" .. name .. ".lua")
        if chunk then chunk(); return true end
    end
    error("require: not found " .. name)
end
H.require = require
-- vanilla modules a test fakes itself (e.g. "Map/SGlobalObjectSystem"): mark as loaded so require skips them
function H.stub(name) loaded[name] = true end
for _, m in ipairs({ "ISOpenVehicleDoor", "ISCloseVehicleDoor", "ISLockDoors", "ISLockVehicleDoor", "ISInstallVehiclePart",
    "ISUninstallVehiclePart" }) do
    H.stub("Vehicles/TimedActions/" .. m)
end
H.stub("Moveables/ISMoveableSpriteProps")
H.stub("Moveables/ISMoveablesAction")
H.stub("Entity/TimedActions/ISItemSlotAddAction")
for _, m in ipairs({ "ISTakeGenerator", "ISPlugGenerator", "ISDestroyStuffAction", "ISActivateGenerator",
    "ISFixAction", "ISGrabCorpseItem", "ISEquipHeavyItem", "ISDropCorpseIntoContainer" }) do H.stub("TimedActions/" .. m) end
-- the mod's own file store (42.23 ModStorage); a test sets H.modStorage to its fake
function getModStorage() return H.modStorage end
H.stub("Vehicles/TimedActions/ISFixVehiclePartAction")
-- A timed action in SP order (IsoGameCharacter.java:9184-9188): first on its player's queue while it runs (`swing`,
-- optional: what happens meanwhile, e.g. SP's smash breaks the glass mid-swing), taken off by perform
-- (ISBaseTimedAction.lua:68-69, ISTimedActionQueue.lua:60-79), then cls.complete(a). A complete wrapper looking for
-- its own action on the queue does not find it, as in game (family pitfalls.md「單機 timed action 先跑 perform 才跑 complete」).
function H.spAction(cls, a, swing)
    local q, was = { queue = { a } }, ISTimedActionQueue
    ISTimedActionQueue = { getTimedActionQueue = function() return q end }
    if swing then swing() end
    table.remove(q.queue, 1)
    local ok = cls.complete(a)
    ISTimedActionQueue = was
    return ok
end

-- ---------------------------------------------------------------- checks
function H.check(ok, label)
    if ok then io.write("  PASS  ", label, "\n")
    else H.failures = H.failures + 1; io.write("  FAIL  ", label, "\n") end
end
function H.near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end
function H.section(title) io.write(title, "\n") end

-- ---------------------------------------------------------------- MOD under test (shared, then server)
for _, name in ipairs({ "MinidoracatTesla/Core", "MinidoracatTesla/Store", "MinidoracatTesla/API", "MinidoracatTesla/Guard", "MinidoracatTesla/Spawns",
    "MinidoracatTesla/Battery", "MinidoracatTesla/Regen", "MinidoracatTesla/Commands", "MinidoracatTesla/PackRepair",
    "MinidoracatTesla/PackCraft" }) do
    require(name)
end

-- ---------------------------------------------------------------- tests
local tests = {} -- both listers print in name order
local lister = io.popen('ls scripts/harness/test_*.lua 2>/dev/null || dir /b /on scripts\\harness\\test_*.lua 2>nul')
if lister then
    for line in lister:lines() do
        line = line:gsub("\r", "")
        if not line:find("/") and not line:find("\\") then line = "scripts/harness/" .. line end
        tests[#tests + 1] = line
    end
    lister:close()
end

for _, path in ipairs(tests) do
    io.write("== ", path, "\n")
    local ok, err = pcall(dofile, path)
    if not ok then H.failures = H.failures + 1; io.write("  FAIL  ", path, " crashed: ", tostring(err), "\n") end
end

io.write("\n")
if #tests == 0 then io.write("no tests found under scripts/harness/\n"); os.exit(1) end
if H.failures > 0 then io.write(H.failures, " failed\n"); os.exit(1) end
io.write("all passed (", #tests, " files)\n")
