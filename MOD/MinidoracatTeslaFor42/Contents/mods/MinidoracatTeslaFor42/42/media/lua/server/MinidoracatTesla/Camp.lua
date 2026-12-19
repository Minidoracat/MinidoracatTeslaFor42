-- Camp Mode (server). Heater keeps running with the motor off, drawing from the main pack, with auto climate
-- (heat or cool toward C.COMFORT unless the player set the knob); the 12V part update (DC-DC top-up) also lives here.
-- Rides the vanilla per-game-minute part update: the Engine part update (TeslaLogic) calls Camp.onEngineUpdate, which
-- keeps needPartsUpdate on while camping, eases the boredom of everyone awake inside (the screen), and turns camp off
-- when the cabin is empty, the motor runs, or the pack drops below the sandbox limit (C.minPct).
if isClient() then
    -- A livery car's light bar on, motor off, nobody aboard: the engine runs the Battery part's update on clients too
    -- (BaseVehicle.drainBatteryUpdateHack, BaseVehicle.java:7914-7929, no client check). Vanilla's, as on a vanilla
    -- police car (its light bar drain, siren shut-off); the DC-DC top-up stays the server's.
    function MinidoracatTesla.Update.Battery12V(vehicle, part, elapsedMinutes)
        Vehicles.Update.Battery(vehicle, part, elapsedMinutes)
    end
    return
end
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Commands"
require "MinidoracatTesla/ParkModes"
require "MinidoracatTesla/CampPower"
require "MinidoracatTesla/Inbox"

local T = MinidoracatTesla
local C = T.Camp
T.Update = T.Update or {}
T.ServerCommands = T.ServerCommands or {}

local function heaterOff(vehicle)
    local h = vehicle:getPartById("Heater")
    if h and h:getModData().active and not vehicle:isEngineRunning() then
        h:getModData().active = false
        vehicle:transmitPartModData(h)
    end
end

function C.start(player, vehicle)
    local ok, why = C.canEnable(player, vehicle)
    if not ok then
        if why then T.deny(player, why, vehicle:getId()) end
        return
    end
    local part = T.Battery.part(vehicle)
    local md = part:getModData()
    if md.sentry then T.Sentry.disarm(vehicle, "camp") end -- the two modes are exclusive (Tesla manual)
    md.camp = { by = T.account(player), at = getGameTime():getWorldAgeHours() } -- by nil: a split-screen guest (Core.lua)
    -- one tap from a running car, like shifting into Park: the vanilla shut-off (ISShutOffVehicleEngine.lua:30). Its
    -- ShuttingDown switches the heater off on the spot (BaseVehicle.java:7469-7473, SP :7560-7563), so it goes first;
    -- MP clients parse the engine state before part modData in one update packet (VehicleUpdatePacket.java:104,124)
    if vehicle:isEngineRunning() then vehicle:shutOff() end
    -- engine shutdown switched the heater off; turn it back on
    local h = vehicle:getPartById("Heater")
    if h then
        local hd = h:getModData()
        hd.active = true
        -- auto climate unless the player set the knob: nothing set yet, or still the stop auto climate picked last time
        if not tonumber(hd.temperature) or hd.temperature == 0 or hd.temperature == hd.auto then
            hd.temperature = C.autoTemp(vehicle)
            hd.auto = hd.temperature
        else
            hd.auto = nil
        end
        vehicle:transmitPartModData(h)
    end
    C.cabinLight(vehicle, true)
    vehicle:setNeedPartsUpdate(true)
    vehicle:transmitPartModData(part)
    T.log("camp on vid=" .. vehicle:getId() .. " by " .. player:getUsername())
end

-- reason: nil (manual / motor started / sentry armed), "left", "lowBattery"
function C.stop(vehicle, ...)
    local part, reason = ...
    part = part or T.Battery.part(vehicle)
    local c = part and part:getModData().camp
    if not c then return end
    part:getModData().camp = nil
    heaterOff(vehicle)
    C.cabinLight(vehicle, false)
    vehicle:transmitPartModData(part)
    T.log("camp off vid=" .. vehicle:getId() .. " " .. tostring(reason))
    if reason == "lowBattery" then
        local e = T.Inbox.entry(vehicle, "lowBattery", "camp")
        e.pct = C.minPct() -- the card title's %1
        T.Inbox.notify(c.by, e)
    end
end

-- Called at the end of MinidoracatTesla.Update.Engine (architecture.md section 5).
-- needPartsUpdate is not saved and vanilla clears it when the engine is cold (Vehicles.lua:557-559).
function C.onEngineUpdate(vehicle, part, minutes)
    local bp = vehicle:getPartById("GasTank")
    if not bp or not bp:getModData().camp then return end
    if vehicle:isEngineRunning() then return C.stop(vehicle, bp) end
    -- no exit event on the server (VehicleExitPacket.java:68-73; OnExitVehicle is client-only).
    -- SP may hand in a VirtualVehicle (unloaded car, VirtualVehicle.java) that has no hasPassenger: nobody inside.
    if not vehicle.hasPassenger or not vehicle:hasPassenger() then return C.stop(vehicle, bp, "left") end
    if T.Battery.pct(bp) < C.minPct() and not T.Battery.onCharger(bp) then return C.stop(vehicle, bp, "lowBattery") end
    vehicle:setNeedPartsUpdate(true)
    -- the screen: boredom eases for everyone awake inside (asleep: no TV either, ISRadioInteractions.lua:189). Stats are
    -- the server's in MP (IsoPlayer.java:3046-3050) and reach the client with the periodic PlayerStats packet
    -- (NetworkPlayerManager.java:34-35). C.BOREDOM_RATE is per GameTime multiplier unit, which sums to 48 per real
    -- second (0.8 x fpsMultiplier 60/fps per frame: GameTime.java:986, FPSTracking.java:39); a game minute lasts
    -- minutesPerDay x 60 / 1440 real seconds.
    local units = 48 * minutes * getGameTime():getMinutesPerDay() * 60 / 1440
    for i = 0, vehicle:getMaxPassengers() - 1 do
        local chr = vehicle:getCharacter(i)
        if chr and not chr:isAsleep() then chr:getStats():remove(CharacterStat.BOREDOM, C.BOREDOM_RATE * units) end
    end
end

-- Vehicle (re)load after restart or chunk reload: needPartsUpdate starts false (BaseVehicle.java:380),
-- so a camping car would never update again. Re-enable; the next engine update checks occupants.
function C.onLoad(vehicle) -- BaseVehicle.java:904; a car being built waits for Spawned.lua
    if T.newSpawn(vehicle) then return end
    local bp = vehicle:getPartById("GasTank")
    if bp and bp:getModData().camp then vehicle:setNeedPartsUpdate(true) end
end
Events.OnSpawnVehicleEnd.Add(C.onLoad)

-- HEPA: take back from everyone inside the corpse sickness of the last `minutes`. Java adds it each frame on the
-- server (MP: the client's BodyDamage.Update returns for its own player, BodyDamage.java:2097-2107), rate x the
-- GameTime multiplier, the rate already after masks, clothing and traits (BodyDamage.java:2478-2506, kept in
-- IsoGameCharacter.getCorpseSicknessRate :16107); over a game minute that sums to rate x `units`, as for the camp
-- screen above. The stats reach the client with the 1 s PlayerStats sync (NetworkPlayerManager.java:9-41). The
-- "stench" moodle reads the rate itself (Moodle.java:550-570) and stays lit. ponytail: the rate of this frame for all
-- of `minutes` (Update.Heater caps them at T.MAX_ELAPSED); off by that much when the corpse count changed meanwhile.
function C.filterAir(vehicle, minutes)
    if not vehicle.getCharacter then return end -- SP VirtualVehicle (unloaded): nobody inside
    local units = 48 * minutes * getGameTime():getMinutesPerDay() * 60 / 1440
    for i = 0, vehicle:getMaxPassengers() - 1 do
        local chr = vehicle:getCharacter(i)
        local rate = chr and chr:getCorpseSicknessRate() or 0
        if rate > 0 then chr:getStats():remove(CharacterStat.FOOD_SICKNESS, rate * units) end
    end
end

-- Heater part update: vanilla Vehicles.Update.Heater (Vehicles.lua:577-623) with an EV heat pump:
-- powered when the motor runs or camp is on, no engine-temperature gate, draws the main pack (or a powered charger,
-- Battery.draw) not the 12V.
local heaterMinutes = {} -- per vehicle id, vanilla's sync throttle (Vehicles.elaspedMinutesForHeater)
function T.Update.Heater(vehicle, part, elapsedMinutes)
    local pc = vehicle:getPartById("PassengerCompartment")
    if not pc then return end
    local pcData = pc:getModData()
    if not tonumber(pcData.temperature) then pcData.temperature = 0.0 end
    local hd = part:getModData()
    if not tonumber(hd.temperature) then hd.temperature = 0 end
    local bp = vehicle:getPartById("GasTank")
    local camp = bp ~= nil and bp:getModData().camp ~= nil
    if camp and hd.auto ~= nil then
        if hd.temperature ~= hd.auto then
            hd.auto = nil -- the player turned the knob (vanilla toggleHeater, VehicleCommands.lua:91-99): theirs from now on
        else
            local t = C.autoTemp(vehicle) -- day and night: follow the outside air
            if t ~= hd.auto then
                hd.temperature, hd.auto = t, t
                vehicle:transmitPartModData(part)
            end
        end
    end
    local target = hd.temperature
    local powered = vehicle:isEngineRunning() or camp
    local previous = pcData.temperature
    local running = hd.active and powered -- the Heater part has no item (template_heater.txt), like vanilla
    if running and target > 0 and pcData.temperature < target then
        pcData.temperature = math.min(pcData.temperature + elapsedMinutes, target)
    elseif running and target < 0 and pcData.temperature > target then
        pcData.temperature = math.max(pcData.temperature - elapsedMinutes, target)
    elseif not (running and target ~= 0) then
        if pcData.temperature > 0 then
            pcData.temperature = math.max(pcData.temperature - 0.1 * elapsedMinutes, 0)
        else
            pcData.temperature = math.min(pcData.temperature + 0.1 * elapsedMinutes, 0)
        end
    end
    local fan = running and target ~= 0
    -- draw and filter for at most T.MAX_ELAPSED minutes like Update.Battery: the first update after the parts stopped
    -- updating hands in the whole stopped time (VehicleParts.java:381-386), nobody inside meanwhile
    local m = math.min(elapsedMinutes, T.MAX_ELAPSED)
    if fan and bp then T.Battery.draw(vehicle, bp, C.HEATER_KW * m / 60) end
    -- Bioweapon Defense Mode (Specs hepa): the fan runs with the knob at 0 too, at the climate's draw (the manuals give
    -- no figure for it). HEPA filters whenever the climate runs or BDM is on (manuals: "whenever the climate control
    -- system is on"; BDM keeps the cabin at positive pressure).
    local spec = T.spec(vehicle) -- nil: a livery whose def was refused (Livery.lua L.add)
    local hepa = powered and bp ~= nil and spec ~= nil and spec.hepa
    local bdm = hepa and bp:getModData().bdm == true
    if bdm and not fan then T.Battery.draw(vehicle, bp, C.HEATER_KW * m / 60) end
    if hepa and (fan or bdm) then C.filterAir(vehicle, m) end
    -- same sync throttle as vanilla: rounded value moved and more than 2 minutes since the last send
    local id = vehicle:getId()
    local acc = (heaterMinutes[id] or 0) + elapsedMinutes
    heaterMinutes[id] = acc
    if isServer() and acc > 2 and VehicleUtils.compareFloats(previous, pcData.temperature, 2) then
        heaterMinutes[id] = 0
        vehicle:transmitPartModData(pc)
    end
end

-- Battery (12V) part update: vanilla first, then the DC-DC top-up from the main pack whenever it holds >= 5%
-- (Battery.lua B.dcdc; radio, lights and the alarm all need 12V > 0: VehiclePart.java:744-746, BaseVehicle.java:9398).
-- A parked car runs part updates once a driver sits down (BaseVehicle.java:1806-1808), so a long-parked Tesla
-- with a charged pack starts; camp and sentry keep updates on while parked.
function T.Update.Battery12V(vehicle, part, elapsedMinutes)
    Vehicles.Update.Battery(vehicle, part, elapsedMinutes)
    T.Battery.dcdc(vehicle)
end

-- ------------------------------------------------------------------ commands
local function vehicleOf(args) return args and T.vehicleById(args.vid) or nil end

T.ServerCommands.campOn = function(player, args)
    local v = vehicleOf(args)
    if player and v then C.start(player, v) end
end

T.ServerCommands.campOff = function(player, args)
    local v = vehicleOf(args)
    if not (player and v) then return end
    local ok, why = C.canDisable(player, v)
    if not ok then
        if why then T.deny(player, why, v:getId()) end
        return
    end
    C.stop(v)
end

-- `bdm` { vid }: Bioweapon Defense Mode on a car with HEPA (Specs hepa), anyone inside (the real switch is on the
-- climate screen); with VehicleManager also its PASSENGER right (Remote.vmAllows: unclaimed cars pass). No reply for a
-- car without HEPA: the radial never offers it. md.bdm only when on.
T.ServerCommands.bdm = function(player, args)
    local v = T.commandVehicle(player, args) -- Commands.lua
    if not v then return end
    if player:getVehicle() ~= v then return T.deny(player, "NOT_INSIDE", v:getId()) end
    local spec = T.spec(v)
    if not (spec and spec.hepa) then return end
    local ok, why = T.Remote.vmAllows(player, v, { "PASSENGER" }) -- Remote.lua
    if not ok then return T.deny(player, why, v:getId()) end
    local part = T.Battery.part(v)
    if not part then return end
    local md = part:getModData()
    md.bdm = (not md.bdm) or nil
    v:transmitPartModData(part)
    T.log("bdm " .. (md.bdm and "on" or "off") .. " vid=" .. v:getId() .. " by " .. player:getUsername())
end

-- MP sleep in a car: the client picks the bed quality (ISWorldObjectContextMenu.lua:1058,1085; our client wraps
-- getBedQuality) and only tells the server "asleep" (player/onVehicleSleep, server/ClientCommands.lua:636-639), but the
-- sleep itself is the server's: fatigue recovery reads the server copy's bed type (IsoPlayer.java:3046-3050,3080-3097)
-- and the stats sync back. Vanilla never sets that copy (IsoGameCharacter.java:628 default "averageBed"), so put the
-- client's camping value there too, and the default back when sleeping in a car without camp.
Events.OnClientCommand.Add(function(module, command, player, args)
    if module ~= "player" or command ~= "onVehicleSleep" or not (args and args.isAsleep) or not player then return end
    local v = player:getVehicle()
    player:setBedType(C.bedType(player, v) or "averageBed")
end)
