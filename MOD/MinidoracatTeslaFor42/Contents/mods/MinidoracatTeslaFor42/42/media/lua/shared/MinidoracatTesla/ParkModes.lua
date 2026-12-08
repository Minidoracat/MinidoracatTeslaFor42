-- Sentry and Camp rules shared by the server handlers and the client menus (radial, context menu).
-- State lives in the battery part (GasTank) modData: sentry = { by, at, kwh }, camp = { by, at }.
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
T.Sentry = T.Sentry or {}
T.Camp = T.Camp or {}
local S, C = T.Sentry, T.Camp

S.MIN_PCT = 20      -- arm needs >= 20%; settle turns sentry off below it (Tesla owner's manual)
S.KW = 0.25         -- standby draw, kW of game time
S.RANGE = 10        -- arm/disarm from outside: tiles between player and car
C.HEATER_KW = 1.5   -- heater draw from the main pack while it heats or cools
C.COMFORT = 22      -- auto climate aims the cabin here (ClimateManager.java:716-744 pivots on 22 C too)
-- Heater "temperature" is the cabin's offset from outside; the vanilla knob only has these stops (ISVehicleACUI.lua:76-82)
C.KNOB = { -25, -15, -8, 0, 8, 15, 25 }
-- screen entertainment, boredom removed per GameTime multiplier unit (vanilla stat rates use the same unit,
-- BodyDamage.java:1916-1921). Vanilla TV: a BOR-1 line takes 5 boredom (ISRadioInteractions.lua:25), 32 % of the
-- 13166 broadcast lines carry BOR-1 (RadioData.xml) and a line airs for up to 300/1.25 = 240 units
-- (RadioChannel.java:221,244-248): about 5 per 757 units = 0.0066. The screen has no broadcast content: half of that.
C.BOREDOM_RATE = 0.0033

-- Auto climate: the knob stop that brings the cabin closest to C.COMFORT. The cabin sits on the square's air
-- temperature with the car (greenhouse above 22 C) plus the heater offset (ClimateManager.java:710-760).
function C.autoTemp(vehicle)
    local sq = vehicle:getSquare()
    if not sq then return 0 end
    local off = vehicle:getInsideTemperature() -- BaseVehicle.java:9801
    if sq:isInARoom() and off < 0 then off = 0 end -- indoors only a positive offset counts (:758)
    local need = C.COMFORT - (getClimateManager():getAirTemperatureForSquare(sq, vehicle) - off)
    local best = 0
    for _, k in ipairs(C.KNOB) do
        if math.abs(k - need) < math.abs(best - need) then best = k end
    end
    return best
end

-- Bed quality while camping: an average bed (vanilla rates every car seat a bad bed,
-- ISWorldObjectContextMenu.lua:2923-2934), with a pillow in hand or on the seat as vanilla checks. nil = not camping.
function C.bedType(player, vehicle)
    local part = vehicle and T.Battery.part(vehicle)
    if not (part and part:getModData().camp) then return nil end
    local function pillow(item) return item ~= nil and item:hasTag(ItemTag.PILLOW) end
    local has = pillow(player:getPrimaryHandItem()) or pillow(player:getSecondaryHandItem())
    if not has then
        local seat = vehicle:getPartForSeatContainer(vehicle:getSeat(player))
        local cont = seat and seat:getItemContainer()
        has = cont ~= nil and cont:containsTag(ItemTag.PILLOW)
    end
    return has and "averageBedPillow" or "averageBed"
end

-- Legit user of this car (sentry): the account that armed sentry, a holder of this car's key, or a VehicleManager
-- user with PASSENGER rights on a claimed car. On a car VehicleManager has claimed only its answer counts: a key, card
-- or phone key is anyone's who picked it up (as the card tap, KeyActions keyTap, and the app, Remote.lua VM_CODES).
-- Otherwise (no VehicleManager, or a car it has not claimed) only a key in hand counts, not the rest of T.authorized:
-- UNCLAIMED, EASY_USE (sandbox VehicleEasyUse), a key left in the ignition and a hotwired car (HOTWIRED) would let any
-- stranger pulling the door handle disarm sentry. Hotwiring alone never disarms it; whoever then sets up a phone key
-- in the hotwired car (Keys.lua canPair, user 2026-10-28 "得到") holds a key like any owner and counts from then on.
-- query: true avoids VM DENY logs on UI pre-checks / sentry touch filtering; sentry is a decision of its own
-- (VehicleManager may not have checked PASSENGER on this car for that touch), so an admin's override deciding it is
-- asked again without query for the ADMIN_BYPASS record unless noAudit = true (client menu pre-checks).
function T.legit(player, vehicle, ...)
    local by, query, noAudit = ...
    if by and T.account(player) == by then return true end -- a split-screen guest's name proves nothing (Core.lua)
    local api = MinidoracatVehicleManagerAPI
    if api and api.canUse then
        local ok, why = T.authorized(player, vehicle, "PASSENGER", query)
        if query and not noAudit and ok and why == "ADMIN" then T.authorized(player, vehicle, "PASSENGER") end
        if why ~= "UNCLAIMED" then return ok == true end
    end
    if player:getInventory():haveThisKeyId(vehicle:getKeyId()) then return true end -- ISOpenVehicleDoor.lua:86
    -- key card or phone key in a wallet or bag (Keys.lua): the owner, e.g. opening with the phone key in a bag
    return T.Keys ~= nil and T.Keys.card ~= nil and (T.Keys.card(player, vehicle) or T.Keys.phoneKey(player, vehicle)) ~= nil
end

-- remote: from the phone app (server/MinidoracatTesla/Remote.lua already checked the app's reach, Keys.appReach), so
-- the 10-tile range and "be outside" do not apply; every other condition does.
function S.canArm(player, vehicle, ...)
    local remote, query = ...
    local part = T.Battery.part(vehicle)
    if not part then return false end
    if not remote and player:getVehicle() then return false, "OCCUPIED" end
    if not remote and (player:DistTo(vehicle) > S.RANGE or not T.sameFloor(player, vehicle)) then return false, "TOO_FAR" end
    -- a key left in the ignition is in nobody's hand: say so instead of NOT_OWNER (the owner's own key ends up there,
    -- see C.canEnable)
    if not T.legit(player, vehicle, nil, query, query) then return false, vehicle:isKeysInIgnition() and "KEY_IN_IGNITION" or "NOT_OWNER" end
    if vehicle:isEngineRunning() then return false, "ENGINE_ON" end
    if vehicle:hasPassenger() then return false, "OCCUPIED" end
    local locked, _, ajar = T.lockState(vehicle)
    if not locked then return false, "UNLOCKED" end
    if ajar then return false, "BROKEN_LOCK_OPEN" end
    if T.Battery.pct(part) < S.MIN_PCT and not T.Battery.onCharger(part) then return false, T.Battery.lowWhy(part, "LOW_BATTERY") end
    return true
end

function S.canDisarm(player, vehicle, ...)
    local remote, query = ...
    local part = T.Battery.part(vehicle)
    local s = part and part:getModData().sentry
    if not s then return false end
    if not remote and player:getVehicle() ~= vehicle and (player:DistTo(vehicle) > S.RANGE or not T.sameFloor(player, vehicle)) then return false, "TOO_FAR" end
    if not T.legit(player, vehicle, s.by, query, query) then return false, "NOT_OWNER" end
    return true
end

function C.canEnable(player, vehicle, ...)
    local query = ...
    local part = T.Battery.part(vehicle)
    if not part then return false end
    if player:getVehicle() ~= vehicle then return false, "NOT_INSIDE" end
    -- seated: whoever may ride this car may run its climate. Not T.legit: starting the motor moves the driver's key from
    -- the inventory into the ignition (BaseVehicle.java:7484,7503 -> setKeysInIgnition :8647-8675) and the "leave key
    -- in ignition" option keeps it there after shutdown (:7556-7558), so the owner held no key and got NOT_OWNER
    -- (user 2026-10-25 playtest). VehicleManager's canUse decides when claimed; UNCLAIMED falls back to T.ownRule.
    -- Optional 3rd arg `query`: true for client menu pre-checks so VM does not record DENY/ADMIN_BYPASS audit logs.
    local ok, why = T.authorized(player, vehicle, "PASSENGER", query)
    if why == "UNCLAIMED" then ok = T.ownRule(player, vehicle) end
    if not ok then return false, "NOT_OWNER" end
    -- the real car offers Camp Mode only in Park (owner's manual, "Keep Climate On, Pet Mode, and Camp Mode"): a running
    -- motor is fine (C.start shuts it off in the same tap), a moving car is not
    if not T.stopped(vehicle) then return false, "MOVING" end
    -- hovering still reads 0 km/h: a thruster action running (its busy flag on the pack, server Thruster.lua) is moving
    local thr = part:getModData().thr
    if type(thr) == "table" and thr.busy then return false, "MOVING" end
    -- shutting the motor off stays the driver's call, like the vanilla shut-off (ISShutOffVehicleEngine.lua:5-8)
    if vehicle:isEngineRunning() and vehicle:getDriver() ~= player then return false, "NOT_DRIVER" end
    if T.Battery.pct(part) < C.minPct() and not T.Battery.onCharger(part) then return false, T.Battery.lowWhy(part, "CAMP_LOW_BATTERY") end
    return true
end

function C.canDisable(player, vehicle, ...)
    local query = ...
    local part = T.Battery.part(vehicle)
    local c = part and part:getModData().camp
    if not c then return false end
    if player:getVehicle() ~= vehicle then
        -- from outside: within reach like disarming sentry (no menu offers it there; the server still checks)
        if player:DistTo(vehicle) > S.RANGE or not T.sameFloor(player, vehicle) then return false, "TOO_FAR" end
        if not T.legit(player, vehicle, c.by, query, query) then return false, "NOT_OWNER" end
    end
    return true
end

-- Sentry reads vanilla's "vehicle" commands after vanilla applied them (server/MinidoracatTesla/Sentry.lua); some leave
-- nothing to read by then. This shared file's listener runs before vanilla's: shared Lua loads before server Lua
-- (GameServer.java:1469-1471; SP: LuaManager.java:1247 then GameLoadingState.java:148), and vanilla's VehicleCommands
-- is server Lua. Not on an MP client: its OnClientCommand never fires (SP routes sendClientCommand here, so SP keeps it).
--   damageWindow: VehicleWindow.damage clamps at 0 (VehicleWindow.java:76-89, VehiclePart.java:870-872), so the drop
--   after the fact cannot tell this packet's part from glass lost earlier and not scanned yet: S.preHit is the
--   window's condition the server held when the packet came in.
--   attachTrailer / detachTrailer: the link is gone by then, and with it whom the car was hooked to. Detach unhooks
--   args.vehicle, either side (VehicleCommands.lua:344-351); attach first unhooks whatever A and B were hooked to
--   (BaseVehicle.java:10108-10109), so a third car taking the trailer leaves the old tractor without it. S.preTow is
--   each named car's partners when the packet came in.
function S.beforeVehicleCommand(module, command, player, args)
    if module ~= "vehicle" then return end
    if command == "attachTrailer" or command == "detachTrailer" then
        S.preTow = nil
        if type(args) ~= "table" then return end
        local links = {}
        for _, k in ipairs({ "vehicle", "vehicleA", "vehicleB" }) do
            local v = getVehicleById(tonumber(args[k]) or -1)
            if v then
                local towing, by = v:getVehicleTowing(), v:getVehicleTowedBy()
                if towing then links[#links + 1] = { v, towing } end
                if by then links[#links + 1] = { v, by } end
            end
        end
        S.preTow = { player = player, links = links }
        return
    end
    if command ~= "damageWindow" then return end
    S.preHit = nil
    if type(args) ~= "table" or type(args.part) ~= "string" then return end
    local v = getVehicleById(tonumber(args.vehicle) or -1)
    local part = v and v:getPartById(args.part)
    if part and part:getWindow() then
        S.preHit = { player = player, vid = v:getId(), part = args.part, cond = part:getCondition() }
    end
end
-- looked up per call (not the function value) so the harness can play vanilla's handler right after it
if not isClient() then Events.OnClientCommand.Add(function(...) return S.beforeVehicleCommand(...) end) end
