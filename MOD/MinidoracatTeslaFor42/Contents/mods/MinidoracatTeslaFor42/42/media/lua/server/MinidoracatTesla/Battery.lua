-- Drive battery (GasTank part, kWh): writers and part lua hooks. Server / SP only.
-- Part hooks run once per game minute on the server (VehicleParts.java:370-414); in SP the car may be a
-- VirtualVehicle, so hooks only use VehiclePartOwner methods (VirtualVehicle.java:185-336).
if isClient() then return end
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
local B = T.Battery

T.MAX_ELAPSED = 10 -- cap per update: chunk reload hands in the whole unloaded time (GameTime.java:1374-1376)
T.BRAKE_WEAR = 0.5   -- regen does most of the braking (owner's manual, Maintenance Service Intervals)
-- new cars carry a Mobile Connector in the trunk this often (%): Tesla shipped one with every car until 2022 and the
-- manual says to keep it in the trunk for long trips; 1 in 4 keeps it a find next to loot and the recipe.
T.MOBILE_IN_TRUNK_PCT = 25
-- ...and an unpaired Smartphone in the glove box this often (%): the owner's phone left behind, so whoever finds the car
-- can pair it there and then (user 2026-10-31); electronics stores still stock them (KeyActions.lua K.LOOT).
T.PHONE_IN_GLOVEBOX_PCT = 25
T.InstallComplete = T.InstallComplete or {}

-- Apply electrical wear (condition points) to the pack item. Fractional points accumulate on item modData.wear; only
-- whole points are deducted, stopping at 1% (0% comes from physical damage only). Returns whole points deducted.
-- A protection kit pays what it still owes the pack first (B.repay); then only the pack's snapshot takes the worn
-- condition (Armor.lua A.keep), so the kit neither absorbs nor restores wear, and what it owes the other parts waits
-- for its minute, after the sentry scan (a whole-car settle here put another pane back before the scan saw it).
function B.wear(vehicle, part, points)
    if type(points) ~= "number" or points <= 0 or points ~= points then return 0 end
    local item = part and part:getInventoryItem()
    if not item then return 0 end
    -- a kit that still owes a pack hit to 1% or below pays it first: the wear counts on the condition it pays back to
    if part:getCondition() <= 1 then B.repay(vehicle, part) end
    if part:getCondition() <= 1 then return 0 end
    local imd = item:getModData()
    local w = (tonumber(imd.wear) or 0) + points
    local whole = math.floor(w + 1e-9)
    if whole < 1 then
        imd.wear = w
        return 0
    end
    B.repay(vehicle, part) -- only raises it
    local cur = part:getCondition()
    local nxt = math.max(1, cur - whole)
    local dropped = cur - nxt
    imd.wear = nxt <= 1 and 0 or math.max(0, w - dropped)
    part:setCondition(nxt)
    vehicle:transmitPartCondition(part)
    -- the smaller pack can no longer hold what it had (the mechanics window shows the raw content)
    local cap = B.capacity(part)
    if part:getContainerContentAmount() > cap then part:setContainerContentAmount(cap) end
    local A = T.Armor
    if A and A.keep then A.keep(vehicle, part) end
    -- VehicleManager's parked guard would put the condition back (ParkedGuard.lua restore): its baseline for this
    -- part alone moves with the wear (Parked.adjust); an older VehicleManager re-takes the whole car's (touch)
    local P = MinidoracatVehicleManager and MinidoracatVehicleManager.Parked
    if P and P.adjust then
        P.adjust(vehicle, part:getId(), -dropped)
    elseif P and P.touch then
        P.touch(vehicle)
    end
    return dropped
end

-- condition points a discharge of kwh wears (BatteryWearMultiplier x nominal packs); 0 when wear is off or no pack
local function wearPoints(part, kwh)
    local mul, nom = T.wearMul(), B.nominal(part)
    if mul <= 0 or nom <= 0 then return 0 end
    return kwh / nom * B.WEAR_PER_PACK * mul
end

-- Wear for kwh discharged outside B.set: a thruster refill's loan a charger did not charge back (Charging.lua)
function B.wearKwh(vehicle, part, kwh)
    if type(kwh) ~= "number" or kwh <= 0 then return 0 end
    return B.wear(vehicle, part, wearPoints(part, kwh))
end

-- A hit a protection kit still owes the pack, paid back now (Armor.lua A.pay): read before it, the charge is cut to
-- the smaller pack for good. Callers that read the capacity or the condition call it first (B.set, B.wear, B.check,
-- Charging.lua C.settle, Thruster.lua H.applyRefill, Sentry.lua S.settle, Fridge.lua). True when the kit paid.
function B.repay(vehicle, part)
    local A = T.Armor
    return A and A.pay and A.pay(vehicle, part) or false
end

-- Clamp, store, transmit on >= 1% move (or empty / full, or once when cap == 0), and book electrical wear on discharge.
-- free (optional, through ...): kWh of this draw that cause no wear (the part of a thruster refill a charger charges
-- back, Thruster.lua H.applyRefill). A kit's debt paid here moves kwh by what it gave back: the caller read the charge
-- against the smaller pack, the change it meant is what is kept (an unclamped kwh keeps a debt below 0, Charging.lua).
function B.set(vehicle, part, kwh, ...)
    local free = ...
    if type(kwh) ~= "number" or kwh ~= kwh then kwh = 0 end
    local seen = B.kwh(part)
    if B.repay(vehicle, part) then kwh = kwh + B.kwh(part) - seen end
    local cap = B.capacity(part)
    local before = B.kwh(part)
    kwh = math.max(0, math.min(kwh, cap))
    part:setContainerContentAmount(kwh) -- VehiclePart.java:387-408
    local md = part:getModData()
    local sent = md.sentKwh
    local send = cap <= 0 and sent ~= 0
        or cap > 0 and (type(sent) ~= "number" or math.abs(kwh - sent) >= cap / 100
            or (kwh == 0 and sent ~= 0) or (kwh == cap and sent ~= cap))
    if send then
        md.sentKwh = kwh
        vehicle:transmitPartModData(part) -- whole part modData, flag 16 (BaseVehicle.java:8225-8232)
    end
    local item = part:getInventoryItem()
    if item then
        local imd = item:getModData()
        if cap > 0 and kwh >= cap * 0.1 - 1e-6 then imd.deep = nil end
        local used = before - kwh - (type(free) == "number" and free or 0)
        local pts = used > 0 and cap > 0 and wearPoints(part, used) or 0
        if pts > 0 then
            if before > 0 and kwh <= 0 and not imd.deep then
                imd.deep = true
                pts = pts + B.WEAR_PER_PACK * T.wearMul()
            end
            B.wear(vehicle, part, pts)
        end
    end
    return kwh
end

-- One-time migration for pre-durability saves (md.dur = 1, an empty slot too; lifts an unmarked 0% pack to 1% so its
-- charge survives). Then a 0% pack: a protection kit may still owe it this loss (it settles every minute), so the kit
-- pays the pack back first (B.repay, that part alone); a pack still at 0% has its stored content forced to 0, so
-- vanilla hasEnoughGasToRun() also blocks starting. Callers about to treat a 0% pack as dead (starting, charging,
-- sentry, fridge) call this first.
function B.check(vehicle, ...) -- ...: the pack part when the caller has it (the part hook)
    local part = ... or B.part(vehicle)
    if not part then return end
    local md, item = part:getModData(), part:getInventoryItem()
    if not md.dur then
        if item and part:getCondition() <= 0 then
            part:setCondition(1)
            vehicle:transmitPartCondition(part)
        end
        md.dur = 1
        vehicle:transmitPartModData(part)
    end
    if item and part:getCondition() <= 0 then
        B.repay(vehicle, part) -- the kit pays the pack alone (Armor.lua A.pay); the other parts wait for its minute
        if part:getCondition() <= 0 and part:getContainerContentAmount() > 0 then B.set(vehicle, part, 0) end
    end
end

-- Add up to kwh without passing targetPct (0-100, default 100). Returns the kWh actually added.
function B.add(vehicle, kwh, targetPct)
    local part = B.part(vehicle)
    if not part or not part:getInventoryItem() or kwh <= 0 then return 0 end
    B.repay(vehicle, part)
    local cap = B.capacity(part)
    local limit = cap * math.max(0, math.min(100, targetPct or 100)) / 100
    local now = B.kwh(part)
    if now >= limit then return 0 end
    local after = B.set(vehicle, part, math.min(limit, now + kwh))
    return after - now
end

-- The car's own loads (climate, camp outlets, 12V, sentry, motor standby): from the charger while it has power
-- (B.onCharger), else from the pack down to empty. A generator's power costs its fuel (user 2026-10-29): the kWh add
-- up in chg.fed until the next charge settle burns them (Charging.lua). Returns the kWh taken from the pack.
function B.draw(vehicle, part, kwh)
    if kwh <= 0 then return 0 end
    B.repay(vehicle, part) -- before onCharger: a 0% the kit owes is no usable pack
    if B.onCharger(part) then
        local chg = part:getModData().chg
        if chg.power ~= "grid" then chg.fed = (chg.fed or 0) + kwh end -- a generator, a PSR bank or a Cybertruck pays (Charging.lua)
        return 0
    end
    local now = B.kwh(part)
    return now - B.set(vehicle, part, now - kwh)
end

-- Refill the 12V battery from the drive pack (or the charger, B.draw). Returns the kWh taken from the pack.
function B.topUp12V(vehicle)
    local bat = vehicle:getBattery() -- VehiclePartOwner.java:76
    local item = bat and bat:getInventoryItem()
    local part = B.part(vehicle)
    -- no spec: a livery pack's car whose def was refused keeps our parts but is no Tesla (Livery.lua L.add)
    local spec = T.spec(vehicle)
    if not item or not part or not spec then return 0 end
    local charge = item:getCurrentUsesFloat() -- same accessor as Vehicles.Update.Battery (Vehicles.lua:507)
    if charge >= 0.99 then return 0 end
    local cap = spec.v12Kwh -- the car's low voltage battery (Core.lua Specs)
    local need = (1 - charge) * cap
    local take = B.onCharger(part) and need or math.min(need, B.kwh(part))
    if take <= 0 then return 0 end
    local paid = B.draw(vehicle, part, take)
    item:setUsedDelta(math.min(1, charge + take / cap)) -- Vehicles.lua:515
    vehicle:transmitPartUsedDelta(bat)                      -- Vehicles.lua:517
    return paid
end

-- DC-DC converter: refill the 12V from the drive pack (>= DCDC_MIN_PCT, or any level on a powered charger) once it
-- drops below 95%.
-- Returns the kWh taken from the pack.
function B.dcdc(vehicle)
    local bat = vehicle:getBattery()
    local item = bat and bat:getInventoryItem()
    if not item or item:getCurrentUsesFloat() >= 0.95 then return 0 end
    local part = B.part(vehicle)
    if B.pct(part) < T.DCDC_MIN_PCT and not B.onCharger(part) then return 0 end
    return B.topUp12V(vehicle)
end

-- ---- part hooks ----

-- GasTank create: the pack item (VehicleUtils.createPartInventoryItem, Vehicles.lua:1153-1194), then a start charge.
function T.Create.Battery(vehicle, part)
    local item = VehicleUtils.createPartInventoryItem(part)
    if not item then return end
    local frac
    if SandboxVars.VehicleEasyUse then
        frac = 1
    elseif vehicle:isGoodCar() then -- Vehicles.lua:225-227
        frac = ZombRandFloat(0.6, 1)
    else
        frac = ZombRandFloat(0.05, 0.6)
    end
    B.set(vehicle, part, B.capacity(part) * frac)
    B.dcdc(vehicle) -- the 12V starts charged too (whichever of the two parts is created last does it)
end

-- Battery (12V) create: vanilla age-based charge (Vehicles.lua:120-130), then the DC-DC top-up.
function T.Create.Battery12V(vehicle, part)
    Vehicles.Create.Battery(vehicle, part)
    B.dcdc(vehicle)
end

-- GasTank install complete (server, ISInstallVehiclePart:complete). The charge rides on the pack item: uninstall
-- stores it (ISUninstallVehiclePart.lua:63) and install restores it (VehiclePart.java:184-193), clamped to the
-- item's int MaxCapacity. Clamp to the exact kWh and send the part modData.
function T.InstallComplete.Battery(vehicle, part)
    part:getModData().sentKwh = nil
    B.set(vehicle, part, B.kwh(part))
end

-- Engine create (new cars only): quality 100 so it starts first try in the cold (VehicleEngine.java:317,326-340), the
-- script engineForce (the one power each car has; vanilla repair() resets it to the same value, VehiclePart.java:999-1005);
-- loudness as vanilla Vehicles.Create.Engine (Vehicles.lua:279-287); a factory paint from the spec: skin index plus
-- the damage tint HSV. Parts are created after every engine skin / colour pick (random skin BaseVehicle.java:822-825,
-- zone or story skins IsoChunk.java:1346-1348 and RandomizedWorldBase.java:167-168 before addToWorld, script colour
-- :1575-1577; createParts :868), so this wins. Transmit as vanilla Commands.setHSV / setSkinIndex
-- (VehicleCommands.lua:440-455): server-only flag 4096 sends both (BaseVehicle.java:9209-9219, VehicleProperties.java:71-74).
function T.Create.Motor(vehicle, part)
    if not SandboxVars.VehicleEasyUse then part:setRandomCondition(nil) end
    local script = vehicle:getScript()
    local loud = (script:getEngineLoudness() or 100) * (SandboxVars.ZombieAttractionMultiplier or 1)
    vehicle:setEngineFeature(100, loud, script:getEngineForce())
    local s = T.spec(vehicle)
    local colors = s and s.colors
    if colors and #colors > 0 then
        local i = T.pickColor(colors) -- by weight (Core.lua); none = 1
        local c = colors[i]
        vehicle:setSkinIndex(i - 1)
        vehicle:setColorHSV(c.h, c.s, c.v)
        vehicle:transmitSkinIndex()
        vehicle:transmitColorHSV()
    end
    -- Engine create runs once per car: the part has no item, so createParts never re-creates it (VehicleParts.java:229-
    -- 247, `created` is saved, VehiclePart.java:543,609; OnSpawnVehicleEnd fires on every load instead). Part containers
    -- exist before any create (VehicleParts.java:309), and with no VehicleDistributions entry for our cars
    -- randomizeContainers never clears or fills them (BaseVehicle.java:8797-8817). A car with no rear trunk (Specs
    -- trunk = false, the Semi: no TruckBed or GloveBox) has them on its seats: the charger on the jump seat
    -- (SeatFrontRight), the phone on the driver's (SeatFrontLeft).
    local trunk = T.hasTrunk(s)
    local bedId, gloveId = trunk and "TruckBed" or "SeatFrontRight", trunk and "GloveBox" or "SeatFrontLeft"
    local bed = vehicle:getPartById(bedId)
    local box = bed and bed:getItemContainer()
    if box and ZombRand(100) < T.MOBILE_IN_TRUNK_PCT then
        box:AddItem("Base.MinidoracatTesla_MobileConnector")
        T.log("new car " .. tostring(vehicle:getScriptName()) .. ": Mobile Connector in " .. bedId)
    end
    local glove = vehicle:getPartById(gloveId)
    local gb = glove and glove:getItemContainer()
    if gb and ZombRand(100) < T.PHONE_IN_GLOVEBOX_PCT then
        gb:AddItem("Base.MinidoracatTesla_Phone")
        T.log("new car " .. tostring(vehicle:getScriptName()) .. ": Smartphone in " .. gloveId)
    end
end

-- Brake update: vanilla wear (Vehicles.lua:709-718) run half the time.
function T.Update.Brakes(vehicle, part, elapsedMinutes)
    if ZombRandFloat(0, 1) < T.BRAKE_WEAR then Vehicles.Update.Brakes(vehicle, part, elapsedMinutes) end
end

-- Summon (AutoDrive's unmanned mode, Remote.lua): nobody drives, and in MP the server reads 0 km/h for such a car
-- (BaseVehicle.java:4312-4316), so the drive term uses the distance moved since the last update instead. Over m game
-- minutes kmh = km / (m * secPerGameMin / 3600), so kwPerKmh * kmh * m / 60 = kwPerKmh * km * 60 / secPerGameMin: the
-- same energy for the same path, whatever speed the server reads. Returns km, or nil when the car is not summoned.
-- The start position belongs to one summon (AutoDrive's startedMs) of one car (keyId: vehicle ids are reused), so a
-- new summon never measures from an old one's end. Remote.lua records it at the start (B.summonStart) and charges the
-- leg after the last update at the end (B.summonEnd): a short summon is over before its car's first part update.
local summonAt = {} -- vehicle id -> { x, y, s = startedMs, k = keyId } at the start or the last update while summoned
function B.summonStart(vehicle, startedMs)
    summonAt[vehicle:getId()] = { vehicle:getX(), vehicle:getY(), s = startedMs, k = vehicle:getKeyId() }
end
-- km since the start or the last update (which becomes the new mark); nil when nothing of this car's summon is kept
local function summonLeg(id, x, y, k)
    local last = summonAt[id]
    if not last or last.k ~= k then return nil end
    local dx, dy = x - last[1], y - last[2]
    last[1], last[2] = x, y
    return math.sqrt(dx * dx + dy * dy) / 1000 -- 1 km = 1000 tiles (Core.lua T.kmPerKwh)
end
function B.summonKm(vehicle)
    if not instanceof(vehicle, "BaseVehicle") then return nil end -- a VirtualVehicle is never summoned
    local api = T.Remote and T.Remote.summonApi and T.Remote.summonApi()
    if not api then return nil end -- no AutoDrive summon: nothing was ever kept
    local id = vehicle:getId()
    local info = api.summonInfo(vehicle)
    if not info then
        summonAt[id] = nil
        return nil
    end
    local x, y, k = vehicle:getX(), vehicle:getY(), vehicle:getKeyId()
    local last = summonAt[id]
    if not last or last.s ~= info.startedMs or last.k ~= k then
        summonAt[id] = { x, y, s = info.startedMs, k = k } -- not seen starting (a reload): from here
        return 0
    end
    return summonLeg(id, x, y, k)
end
-- the summon ended (Remote.lua R.summonEnded): the drive term of the leg since the last update, then forget the car
function B.summonEnd(vehicle)
    local id = vehicle:getId()
    local km = summonLeg(id, vehicle:getX(), vehicle:getY(), vehicle:getKeyId())
    summonAt[id] = nil
    local s, part = T.spec(vehicle), B.part(vehicle)
    if not (km and km > 0 and s and part and part:getInventoryItem()) then return end
    B.draw(vehicle, part, s.kwPerKmh * km * 60 / T.secPerGameMin() * T.driveMul())
end

-- GasTank update: drive draw minus brake regen, every game minute while the car's parts update; cable length check.
-- A plugged-in car stands still in Park, so its running motor is standby only, and that runs on a powered charger (B.draw).
-- Parts update only while needPartsUpdate is on (driver seated, motor running, camping), an alarm sounds or the
-- mechanics window is open (BaseVehicle.java:3507-3511): the phone app's last record (Remote.lua) follows the car then.
function T.Update.Battery(vehicle, part, elapsedMinutes)
    if not part:getInventoryItem() then return end
    B.check(vehicle, part)
    local remember = T.Remote and T.Remote.remember
    if remember and instanceof(vehicle, "BaseVehicle") then remember(vehicle) end -- not a VirtualVehicle
    local chg = part:getModData().chg
    if chg and T.Charge then T.Charge.checkCable(vehicle, part, chg) end
    local km = B.summonKm(vehicle) -- every update: a summon's start position is taken here
    local m = math.min(elapsedMinutes or 0, T.MAX_ELAPSED)
    if m <= 0 then return end
    local s = T.spec(vehicle)
    if not s then return end
    -- a truck that feeds other cars (Powershare, the bed outlet): whether it moved (Charging.lua C.noteMove)
    if (s.powershare or s.bedOutlet) and T.Charge and T.Charge.noteMove then T.Charge.noteMove(vehicle, part) end
    -- thrusters: the tank's refill from this pack, a long flight's noise (Thruster.lua H.onUpdate); with a dead pack
    -- too: it refills nothing then, and a flight its driver left still ends here
    if s.thruster and T.Thruster and T.Thruster.onUpdate and instanceof(vehicle, "BaseVehicle") then T.Thruster.onUpdate(vehicle, part) end
    if not B.usable(part) then return end
    local used = 0
    if vehicle:isEngineRunning() then
        if km then
            used = (s.idleKw * m / 60 + s.kwPerKmh * km * 60 / T.secPerGameMin()) * T.driveMul()
        else
            local kmh = math.abs(vehicle:getCurrentSpeedKmHour())
            -- Core.lua T.driveMul: gas consumption / range; T.towMul: towing (a summon never tows, Remote.lua TOWED)
            used = (s.idleKw + s.kwPerKmh * kmh * T.towMul(vehicle)) * m / 60 * T.driveMul()
        end
        if B.onCharger(part) then
            B.draw(vehicle, part, used)
            used = 0
        end
    end
    local regen = T.Regen and T.Regen.take(vehicle, s, used) or 0
    if used == 0 and regen == 0 then return end
    B.set(vehicle, part, B.kwh(part) - used + regen)
end

-- Engine update: vanilla temperature and needPartsUpdate shut-off (Vehicles.lua:526-560), then camp mode; Chill's force
-- back after an admin repair (vanilla repair() sets the script force, VehiclePart.java:999-1005).
-- MP, last (an engine error here must not cost camp or Chill their minute): a trailer's physics hand-back (no driver
-- of its own) puts its tractor back on Server authority too, driver seated and motor running
-- (BaseVehicle.java:3991-4010). The engine grants the driver only on entering a running car or on the motor starting
-- (:7505-7508, VehicleEnterPacket.java:123-129), so that car never moves again: grant it here. Not a car being towed:
-- there the same call hooks it up the other way round, or leaves the two ends with two owners (:4012-4022), and only
-- the towing side was played (semiF-fix1/2). First off an id no one online has (TowAuth.lua), which is not Server
-- either.
function T.Update.Engine(vehicle, part, elapsedMinutes)
    Vehicles.Update.Engine(vehicle, part, elapsedMinutes)
    local f = T.Camp and T.Camp.onEngineUpdate
    if f then f(vehicle, part, elapsedMinutes) end
    local bp = B.part(vehicle)
    if bp and bp:getModData().chill then B.setForce(vehicle, true) end
    if isServer() and instanceof(vehicle, "BaseVehicle") and vehicle:isEngineRunning() and not vehicle:getVehicleTowedBy() then
        local free = T.TowAuth and T.TowAuth.free
        if free then free(vehicle) end
        local driver = vehicle:getDriver()
        if vehicle:getNetPlayerId() == -1 and driver and instanceof(driver, "IsoPlayer") then
            vehicle:authorizationServerOnSeat(driver, true)
        end
    end
end

-- ------------------------------------------------------------------ Chill
-- The engine force is per car, saved (BaseVehicle.java:2666,2774-2776) and sent with flag 4 (transmitEngine,
-- :9183-9186; the client sets it in VehicleEngine.parse, network/fields/vehicle/VehicleEngine.java:18-56). MP physics
-- runs on the driver's client, which then pushes with the new force. Force is all the throttle there is
-- (CarController.java:754-779), so a lower one limits acceleration and leaves top speed alone. Quality and loudness
-- stay as they are: setFeatures stores (int)(loudness x 0.37037036) (VehicleEngine.java:83-86) and the getter hands
-- back the stored value (:97-98), so pass one that floors back to it (stored + 0.5, scaled up: the product lands
-- 0.13-0.5 above, clear of float rounding). VehicleEngine itself is not exposed to Lua (LuaManager.java), so no
-- setPower. Not a VirtualVehicle (SP, unloaded): it has no engine of its own to set.
B.LOUDNESS_SCALE = 0.37037036
function B.setForce(vehicle, chill)
    if not instanceof(vehicle, "BaseVehicle") then return end
    local spec = T.spec(vehicle)
    local want = chill and (spec and spec.chillForce or T.CHILL_FORCE) or vehicle:getScript():getEngineForce()
    if vehicle:getEnginePower() == want then return end -- BaseVehicle.java:8138
    local loud = math.floor((vehicle:getEngineLoudness() + 0.5) / B.LOUDNESS_SCALE)
    vehicle:setEngineFeature(vehicle:getEngineQuality(), loud, want) -- :8125
    vehicle:transmitEngine()
end

-- `chill` { vid }: the driver switches Chill (owner's manuals: Controls > Dynamics, while driving too); with
-- VehicleManager also its DRIVE right (Remote.vmAllows: unclaimed cars pass). md.chill only when on.
T.ServerCommands = T.ServerCommands or {}
T.ServerCommands.chill = function(player, args)
    local v = T.commandVehicle(player, args) -- Commands.lua
    if not v then return end
    if v:getDriver() ~= player then return T.deny(player, "NOT_DRIVER", v:getId()) end
    local ok, why = T.Remote.vmAllows(player, v, { "DRIVE" }) -- Remote.lua
    if not ok then return T.deny(player, why, v:getId()) end
    local part = B.part(v)
    if not part then return end
    local md = part:getModData()
    md.chill = (not md.chill) or nil
    B.setForce(v, md.chill)
    v:transmitPartModData(part)
    T.log("chill " .. (md.chill and "on" or "off") .. " vid=" .. v:getId() .. " force=" .. v:getEnginePower()
        .. " by " .. player:getUsername())
end

-- Every spawn and load (BaseVehicle.java:8013 -> createPhysics :913): migrate pre-durability saves and zero 0% packs.
-- A car being built waits for Spawned.lua.
function B.onLoad(v)
    if T.isTesla(v) and not T.newSpawn(v) then B.check(v) end
end
Events.OnSpawnVehicleEnd.Add(B.onLoad)
