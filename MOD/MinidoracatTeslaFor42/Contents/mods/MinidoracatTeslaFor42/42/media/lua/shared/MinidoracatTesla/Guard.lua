-- Command guard: in 42.21 vanilla vehicle/setContainerContentAmount had no permission check (VehicleCommands.lua:76-88
-- then), so any client could set a Tesla's charge. 42.22.2 checks UseMechanicsCheat itself (VehicleCommands.lua:44-56),
-- which only the admin role has (Roles.java:465-469): every call this guard blocks, vanilla now refuses too. Kept as
-- a second line; harmless (a role with ManipulateVehicle but no UseMechanicsCheat passes here and stops there).
-- Registered from shared so it runs before every server/ handler (dedicated server loads all shared before server,
-- GameServer.java:1469-1471; Event.trigger keeps Add order and hands the same args table to every callback,
-- Event.java:52-63). Same approach as VehicleManager shared/MinidoracatVehicleManager_CommandGate.lua:266-279,331-335.
-- Admins pass.
require "MinidoracatTesla/Core"

local T = MinidoracatTesla

local function neutralize(args)
    local keys = {}
    for k in pairs(args) do keys[#keys + 1] = k end
    for _, k in ipairs(keys) do args[k] = nil end
    args.vehicle = -1 -- VehicleIDMap.get(-1) is null, the vanilla handler then just logs (VehicleIDMap.java:65-67)
end

-- The accelerator with the key in a wallet or bag, or on a phone paired last with another car (issue #22): vanilla's own
-- start looks with haveThisKeyId only, the power key with K.bagKeyStarts too (Keys.lua). VehicleManager's guard is on
-- the start action, which the accelerator never runs, so it is asked here (vmRefusal is nil without it).
local function bagKeyMay(player, v)
    return v:isDriver(player) and not v:isEngineRunning() and not v:isEngineStarted()
        and T.Keys.bagKeyStarts(player, v) and not T.vmRefusal(player, v, { "DRIVE" })
end
-- MP: started just before vanilla's handler, which then finds the motor not Idle and does nothing: no second 12V charge,
-- no missing-key icon (BaseVehicle.java:7586-7628). A drive unit at condition or quality 0 is left to vanilla: that
-- failed start does not wait for Idle, so two would draw zombies twice.
local function bagKeyStart(player, v)
    local engine = v:getPartById("Engine")
    if engine and engine:getCondition() > 0 and v:getEngineQuality() > 0 and bagKeyMay(player, v) then v:tryStartEngine(true) end
end
-- SP: the car controller starts the motor itself, the frame after it reads W (IsoPlayer.java:4325-4341), once per press
-- (engineStartingFromKeyboard, CarController.java:329-345). A start from here would not count as that one: a failed one
-- (empty pack, W held) would be tried and charged again. So the car counts as hotwired for the few frames until then,
-- and whether this press starts anything (brake, cable, aiming, a controller, cruise...) stays the controller's to say.
-- OnTickEvenPaused: a pause in between does not leave it on.
local LEND_FRAMES = 5 -- 2 are needed
local function lendKey(v)
    local n = 0
    local function tick()
        n = n + 1
        if n < LEND_FRAMES and not v:isEngineStarted() then return end
        Events.OnTickEvenPaused.Remove(tick)
        v:setHotwired(false)
    end
    v:setHotwired(true)
    Events.OnTickEvenPaused.Add(tick)
end

function T.guardCommand(module, command, player, args)
    if module ~= "vehicle" then return false end
    -- MP accelerator start, and a running car's driver back online (CarController.java:329-333, BaseVehicle.java:
    -- 7698-7703 -> VehicleCommands.lua:10-16, no args.vehicle): zero a 0% pack before vanilla tryStartEngine checks
    -- hasEnoughGasToRun(), without neutralizing the command.
    if command == "startEngine" then
        local v = player and player:getVehicle()
        if v and T.isTesla(v) then
            if T.Battery.check then T.Battery.check(v) end
            bagKeyStart(player, v)
        end
        return false
    end
    if command ~= "setContainerContentAmount" or type(args) ~= "table" then return false end
    if args.part ~= T.BATTERY_PART or type(args.vehicle) ~= "number" then return false end
    local v = getVehicleById(args.vehicle)
    if not v or not T.isTesla(v) or T.isAdmin(player) then return false end
    local id = v:getId()
    neutralize(args)
    T.log("blocked setContainerContentAmount on Tesla " .. tostring(id) .. " from " .. tostring(player and player:getUsername()))
    return true
end

if isServer() and not T.guardRegistered then
    T.guardRegistered = true
    Events.OnClientCommand.Add(function(module, command, player, args) T.guardCommand(module, command, player, args) end)
end

-- SP has no startEngine command: the car controller starts the engine itself on a drive key (CarController.java:
-- 329-337, 938-941), past the guard above and ISStartVehicleEngine. A 0% pack's charge is cleared on that key, before
-- the start finds fuel (VehicleEngine.java:311-316): it fails as an empty pack's does (card #214 E2E bw214-sp-*).
-- A controller's trigger has no key event: a pack that died with charge left is cleared at the motor's next
-- once-a-second check (Core.lua CheckEngine.Battery), so at most one start runs and shuts off within a second.
-- For the same reason a key in a bag starts the motor on this key only, not on a trigger (the power key does).
function T.onDriveKey(key)
    local core = getCore()
    -- the bound keys themselves, modifiers aside (not isKey): the controller reads every key held, so W held then Ctrl
    -- drives on a Ctrl+W binding, while this event sees only the key just pressed. Either key of a binding counts.
    if key ~= core:getKey("Forward") and key ~= core:getAltKey("Forward") and key ~= core:getKey("Backward")
        and key ~= core:getAltKey("Backward") then return end
    for pn = 0, getNumActivePlayers() - 1 do
        local p = getSpecificPlayer(pn)
        local v = p and p:getVehicle()
        local part = v and v:getDriver() == p and T.isTesla(v) and T.Battery.part(v)
        if part and T.Battery.dead(part) and T.Battery.check then T.Battery.check(v, part) end
        -- the keyboard drives player 0's car only
        if part and v:isKeyboardControlled() and isKeyDown(KeybindId.FORWARD) and bagKeyMay(p, v) then lendKey(v) end
    end
end
if not isClient() and not isServer() then Events.OnKeyStartPressed.Add(T.onDriveKey) end
