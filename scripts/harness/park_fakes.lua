-- Fakes for test_sentry.lua / test_camp.lua (not a test file itself: no test_ prefix).
-- Only the engine surface Sentry/Camp/Inbox/ParkModes and TeslaLogic's Battery writers touch.
-- Globals are installed only when the harness did not provide them.
local F = {}

F.ms = 0
F.hours = 100
F.logs = {}
F.sent = {}

local function ensure(name, value) if _G[name] == nil then _G[name] = value end end
-- Globals replaced outright are restored by F.done() so later harness tests see the originals.
local saved = {}
local function set(name, value)
    if saved[name] == nil then saved[name] = { v = _G[name] } end
    _G[name] = value
end
function F.done()
    for name, s in pairs(saved) do _G[name] = s.v end
end

-- Events: the smoke harness provides Events/H.fire/H.count; standalone runs get a minimal copy.
if not (H and H.fire) then
    local handlers = {}
    Events = setmetatable({}, { __index = function(t, name)
        local ev = { Add = function(fn) handlers[name] = handlers[name] or {}; table.insert(handlers[name], fn) end,
            Remove = function(fn)
                local list = handlers[name] or {}
                for i = #list, 1, -1 do if list[i] == fn then table.remove(list, i) end end
            end }
        rawset(t, name, ev)
        return ev
    end })
    H = H or {}
    function H.fire(name, ...) local list = handlers[name] or {} for i = #list, 1, -1 do if list[i] then list[i](...) end end end
    function H.count(name) return #(handlers[name] or {}) end
end
F.fire, F.handlers = H.fire, H.count

if getTimestampMs == nil then getTimestampMs = function() return F.ms end end
function F.advance(ms) if H.advanceMs then H.advanceMs(ms) else F.ms = F.ms + ms end end
set("isClient", function() return false end) -- dedicated-server path: T.send uses sendServerCommand
set("isServer", function() return true end)
ensure("SandboxVars", {})
local gt = {
    getWorldAgeHours = function() return F.hours end,
    getHour = function() return 18 end,
    getMinutes = function() return 42 end,
    getMinutesPerDay = function() return 90 end,
    getDeltaMinutesPerDay = function() return 30 / 90 end, -- GameTime.java:433-435
    getUnmoddedMultiplier = function() return 1 end, -- a door's clip clock (T.clipStep: Liftgate's shell bits)
}
set("getGameTime", function() return gt end) -- tests drive the clock
-- outside air the car sits in (ClimateManager.getAirTemperatureForSquare with the car: base + cabin offset)
F.air = 10
set("getClimateManager", function()
    return { getAirTemperatureForSquare = function(_, sq, v) return F.air + v:getInsideTemperature() end }
end)
ensure("CharacterStat", { BOREDOM = "BOREDOM" })
CharacterStat.FOOD_SICKNESS = CharacterStat.FOOD_SICKNESS or "FOOD_SICKNESS"
ensure("ItemTag", { PILLOW = "PILLOW" })

local moddata = {}
ModData = ModData or {}
ModData.getOrCreate = ModData.getOrCreate or function(k) moddata[k] = moddata[k] or {}; return moddata[k] end

-- Java ArrayList stand-in
function F.list(t)
    local list = { size = function() return #t end, get = function(_, i) return t[i + 1] end }
    function list:equals(o)
        for i = 1, math.max(#t, o:size()) do if t[i] ~= o:get(i - 1) then return false end end
        return true
    end
    return list
end
set("ArrayList", { new = function(from) -- of a list: a copy
    local t = {}
    for i = 1, from:size() do t[i] = from:get(i - 1) end
    return F.list(t)
end })
F.online = {}
set("getOnlinePlayers", function() return F.list(F.online) end)

-- server -> client capture (MP path of MinidoracatTesla.send)
set("sendServerCommand", function(player, module, cmd, args)
    F.sent[#F.sent + 1] = { to = player and player:getUsername(), module = module, cmd = cmd, args = args }
end)

VehicleUtils = VehicleUtils or {}
VehicleUtils.compareFloats = VehicleUtils.compareFloats or function(a, b, p)
    local m = 10 ^ p
    return math.floor(a * m + 0.5) ~= math.floor(b * m + 0.5)
end
Vehicles = Vehicles or {}
Vehicles.Update = Vehicles.Update or {}
Vehicles.Update.Battery = Vehicles.Update.Battery or function() end

-- Vanilla timed action classes (Sentry.lua wraps complete() at load time).
local function action(name)
    local cls = _G[name] or {}
    cls.complete = cls.complete or function(self) if self and self.onComplete then self:onComplete() end return true end
    _G[name] = cls
end
for _, n in ipairs({ "ISOpenVehicleDoor", "ISUnlockVehicleDoor", "ISSmashWindow", "ISHotwireVehicle",
    "ISUninstallVehiclePart", "ISInstallVehiclePart" }) do action(n) end

-- The ones that take things out of boxes on the server (Sentry.lua watch): `taken` takes `item`, or each of `used`.
-- The crafting and building ones answer nothing, as vanilla's.
for n, m in pairs({ ISEquipHeavyItem = "complete", ISGrabCorpseItem = "complete", ISItemSlotAddAction = "complete",
    ISHandcraftAction = "performRecipe", ISCraftAction = "complete", ISBuildIsoEntity = "create" }) do
    local cls = _G[n] or {}
    if not cls.takes then -- once: this file runs again for each test, Sentry.lua's wrap stays outside
        local before = cls[m]
        cls.takes, cls[m] = true, function(self)
            for _, it in ipairs(self.taken and (self.used or { self.item }) or {}) do self.taken(it) end
            if before then return before(self) end
        end
        _G[n] = cls
    end
end

-- the world around a car: F.zombies["x,y"] = true puts a zombie on that square (Sentry.trusted); no other squares
F.zombies = {}
set("getCell", function()
    return { getGridSquare = function(_, x, y)
        if not F.zombies[x .. "," .. y] then return nil end
        return { getMovingObjects = function() return F.list({ { _class = "IsoZombie" } }) end }
    end }
end)

-- Vanilla timed action base (shared/TimedActions/ISBaseTimedAction.lua): Camp.lua loads CampPower.lua, whose charge
-- action derives from it. Only what that action calls.
if H and H.stub then H.stub("TimedActions/ISBaseTimedAction") end
if ISBaseTimedAction == nil then
    ISBaseTimedAction = {}
    function ISBaseTimedAction:derive(name)
        local cls = setmetatable({ Type = name }, { __index = self })
        cls.__index = cls
        return cls
    end
    function ISBaseTimedAction.new(cls, character) return setmetatable({ character = character }, cls) end
    function ISBaseTimedAction.stop(self) self.stopped = true end
    function ISBaseTimedAction.perform(self) self.performed = true end
end

-- ------------------------------------------------------------------ parts, vehicle, player
local function part(id, opts)
    local p = { id = id, md = {}, amount = opts.amount or 0, cap = opts.cap or 0, ctype = opts.ctype,
        item = opts.item, lightActive = false, hasLight = opts.light, cond = 100, window = opts.window }
    function p:getId() return self.id end
    function p:getVehicle() return self.veh end
    function p:getModData() return self.md end
    function p:getContainerContentType() return self.ctype end
    function p:getContainerContentAmount() return self.amount end
    function p:setContainerContentAmount(v) self.amount = v end
    function p:getContainerCapacity() return self.cap end
    function p:getInventoryItem() return self.item end
    function p:setLightActive(on) self.lightActive = on end
    function p:getWindow() return self.window and {} or nil end -- VehicleWindow: its health is the part condition
    function p:getDoor() return nil end
    function p:getCondition() return self.cond end
    function p:setCondition(v)
        self.cond = math.max(0, math.min(100, math.floor(v)))
        if self.item and self.item.setCondition then self.item:setCondition(self.cond, false) end
    end
    -- the part script: no models (the fakes' parts are glass, batteries, containers; Liftgate's install wrap asks)
    function p:getScriptPart() return { getModelCount = function() return 0 end } end
    return p
end

local function drainable(full, uses)
    local it = { full = full, uses = uses or 1, cond = 100, md = {} }
    function it:getFullType() return self.full end
    function it:getCurrentUsesFloat() return self.uses end
    function it:setUsedDelta(v) self.uses = v end
    function it:getCondition() return self.cond end
    function it:setCondition(v) self.cond = math.max(0, math.min(100, math.floor(v))) end
    function it:getModData() return self.md end
    return it
end

local nextId = 1
-- o: { pct=, cap=, running=, passengers=, locked=, keyId=, script= (full name, default the Model Y) }
function F.vehicle(o)
    o = o or {}
    local cap = o.cap or 75
    local v = { id = nextId, keyId = o.keyId or (500 + nextId), running = o.running or false,
        script = o.script or "Base.MinidoracatTesla_ModelY",
        passengers = o.passengers or 0, locked = o.locked ~= false, headlights = false, alarmed = true,
        alarmTriggered = 0, needParts = false, transmits = 0, x = 1000, y = 2000 }
    nextId = nextId + 1
    v.parts = {
        GasTank = part("GasTank", { ctype = "Electricity", cap = cap, amount = cap * (o.pct or 80) / 100,
            item = drainable("Base.MinidoracatTesla_TestPack") }),
        Battery = part("Battery", { item = drainable("Base.CarBattery1", o.v12 or 1) }),
        Heater = part("Heater", {}), -- vanilla template_heater.txt has no itemType: no inventory item
        PassengerCompartment = part("PassengerCompartment", {}),
        HeadlightLeft = part("HeadlightLeft", { light = true }),
        HeadlightRight = part("HeadlightRight", { light = true }),
        Windshield = part("Windshield", { window = true }),
        WindowFrontLeft = part("WindowFrontLeft", { window = true }),
    }
    v.lights = { v.parts.HeadlightLeft, v.parts.HeadlightRight }
    v.order = {} -- getPartByIndex order
    for _, id in ipairs({ "GasTank", "Battery", "Heater", "PassengerCompartment", "HeadlightLeft", "HeadlightRight",
        "Windshield", "WindowFrontLeft" }) do
        v.parts[id].veh = v
        v.order[#v.order + 1] = v.parts[id]
    end
    function v:getPartCount() return #self.order end
    function v:getPartByIndex(i) return self.order[i + 1] end
    function v:getVehicleTowing() return self.towing end -- set by a test (a towed fake)
    function v:getVehicleTowedBy() return self.towedBy end
    function v:getMass() return self.mass or 900 end
    function v:getId() return self.id end
    function v:getColorHue() return 0.6 end -- Liftgate's shell bits (OnSpawnVehicleEnd): no door open on these fakes
    function v:getScriptName() return self.script end
    function v:getScript()
        local name = self.script:gsub("^Base%.", "")
        return { getCarModelName = function() return nil end, getName = function() return name end }
    end
    function v:getPartById(id) return self.parts[id] end
    function v:getBattery() return self.parts.Battery end
    function v:isEngineRunning() return self.running end
    function v:getCurrentSpeedKmHour() return self.kmh or 0 end
    function v:getDriver() return self.driver end
    v.seats = {} -- seat index -> fake player
    function v:getSquare() return { getZ = function() return v.z or 0 end, isInARoom = function() return v.inRoom == true end } end
    function v:getInsideTemperature() return tonumber(self.parts.PassengerCompartment:getModData().temperature) or 0 end
    function v:getMaxPassengers() return 4 end
    function v:getCharacter(i) return self.seats[i] end
    function v:getSeat(p) for i, c in pairs(self.seats) do if c == p then return i end end return -1 end
    function v:getPartForSeatContainer(i)
        local tags = self.seatTags and self.seatTags[i] or {}
        return { getItemContainer = function() return { containsTag = function(_, t) return tags[t] == true end } end }
    end
    function v:shutOff() -- vanilla: ShuttingDown switches the heater off on the spot (BaseVehicle.java:7469-7473)
        self.running, self.shutOffs = false, (self.shutOffs or 0) + 1
        self.parts.Heater:getModData().active = false
    end
    function v:hasPassenger() return self.passengers > 0 end
    local fakeDoorObj = {
        isLocked = function() return v.locked == true end,
        setLocked = function(_, b) v.locked = b end,
        isLockBroken = function() return v.lockBroken == true end,
        isOpen = function() return v.doorOpen == true end,
    }
    v._fakeDoor = {
        getId = function() return "DoorFrontLeft" end,
        getVehicle = function() return v end,
        getDoor = function() return fakeDoorObj end,
        getInventoryItem = function() return {} end,
    }
    function v:getPassengerDoor(seat) return seat == 0 and self._fakeDoor or nil end
    function v:areAllDoorsLocked() return self.locked end
    function v:getKeyId() return self.keyId end
    function v:isKeysInIgnition() return self.ignition == true end
    function v:isHotwired() return self.hotwired == true end
    function v:isAnyDoorLocked() return self.locked == true end
    function v:getX() return self.x end
    function v:getY() return self.y end
    function v:getZ() return self.z or 0 end
    function v:getDebugZ() return self.dz or self.z or 0 end
    function v:setAlarmed(b) self.alarmed = b end
    function v:isAlarmed() return self.alarmed == true end
    function v:isPreviouslyEntered() return self.entered == true end
    function v:setPreviouslyEntered(b) self.entered = b end
    function v:triggerAlarm()
        if self.alarmed then self.alarmTriggered = self.alarmTriggered + 1 end
        self.alarmed = false
    end
    function v:transmitAlarmed() end
    function v:getHeadlightsOn() return self.headlights end
    function v:setHeadlightsOn(b)
        if b ~= self.headlights then self.toggles = (self.toggles or 0) + 1 end
        self.headlights = b
    end
    function v:getLightCount() return #self.lights end
    function v:getLightByIndex(i) return self.lights[i + 1] end
    function v:setNeedPartsUpdate(b) self.needParts = b end
    function v:transmitPartModData() self.transmits = self.transmits + 1 end
    function v:transmitPartCondition() self.condTx = (self.condTx or 0) + 1 end
    function v:transmitPartUsedDelta() end
    return v
end

function F.player(name, o)
    o = o or {}
    local p = H.player({ name = name, num = o.num, keys = o.keys })
    p.vehicle, p.dist, p.hand = o.vehicle, o.dist or 2, o.hand
    p.boredom, p.sick, p.sickRate = o.boredom or 0, o.sick or 0, o.sickRate or 0
    p.asleep, p.bedType, p.x, p.y = false, "averageBed", nil, nil
    function p:getStats()
        local me = self
        local field = function(s) return s == CharacterStat.FOOD_SICKNESS and "sick" or "boredom" end
        return { get = function(_, s) return me[field(s)] end,
            remove = function(_, s, n) local f = field(s); me[f] = math.max(0, me[f] - n) end }
    end
    function p:getCorpseSicknessRate() return self.sickRate end
    function p:isAsleep() return self.asleep end
    function p:getPrimaryHandItem() return self.hand end
    function p:getSecondaryHandItem() return nil end
    function p:setBedType(b) self.bedType = b end
    function p:DistTo() return self.dist end
    -- position: o.x/o.y/o.z, or `dist` tiles east of the fake cars' spot (1000, 2000) on floor 0 (Sentry.trusted)
    function p:getX() return self.x or (1000 + self.dist) end
    function p:getY() return self.y or 2000 end
    function p:getZ() return self.z or 0 end
    function p:getCurrentSquare() return { getZ = function() return self.z or 0 end } end
    function p:getInventory()
        local keys = self.keys
        return { haveThisKeyId = function(_, id) return keys[id] and {} or nil end }
    end
    return p
end

F.vehicles = {}
set("getVehicleById", function(id) return F.vehicles[id] end)
function F.track(v) F.vehicles[v:getId()] = v; return v end

function F.lastSent(cmd)
    for i = #F.sent, 1, -1 do if F.sent[i].cmd == cmd then return F.sent[i] end end
end

-- Run the flash OnTick until it removes itself (or give up).
function F.runTicks(maxTicks, stepMs)
    local n = 0
    while F.handlers("OnTick") > 0 and n < maxTicks do
        F.advance(stepMs or 100)
        F.fire("OnTick")
        n = n + 1
    end
    return n
end

-- Keys.lua (TeslaKeys): T.legit also looks for a key card / phone key in bags; these fake players carry none.
-- Kept as its own block at the end (CampMode's branch edits F.player above).
local basePlayer = F.player
function F.player(name, o)
    local p = basePlayer(name, o)
    local inv = p.getInventory
    function p:getInventory()
        local t = inv(self)
        t.getFirstTypeEvalArgRecurse = function() return nil end
        return t
    end
    return p
end

return F
