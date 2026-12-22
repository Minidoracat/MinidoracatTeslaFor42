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
-- start looks with haveThisKeyId only, the power key with K.bagKeyStarts too (Keys.lua). VehicleManager is asked here
-- (vmRefusal is nil without it): up to 0.20.1 it guards only the start action, which the accelerator never runs, and
-- later ones tryStartEngine, which SP's controller calls from Java, past any guard on the Lua side.
-- Plugged in, W is no way to start the car (it says to unplug it, client ChargerMenu.lua) but the start does reach us:
-- with the motor off the controller drops our forced brake every update (park, CarController.java:345-354,985-990).
-- query: as T.vmRefusal.
local function bagKeyMay(player, v, query)
    local pack = T.Battery.part(v) -- nil: no car, or not a Tesla
    return pack and pack:getModData().chg == nil and v:isDriver(player) and not v:isEngineRunning()
        and not v:isEngineStarted() and T.Keys.bagKeyStarts(player, v) and not T.vmRefusal(player, v, { "DRIVE" }, query)
end
-- A start sure to fail (volts: the 12V once charged for it; VehicleEngine.java:310-316) is not begun, the driver is told
-- why. The motor would come back to Idle with W still down, and a drunk driver's controller drops the pedals while it is
-- not Idle (CarController.java:188-195,343-345): it would try again, a second 12V charge for the same press. 0.1 itself
-- fails: a 12V at 12.5% reads 0.09999999 once charged (floats, DrainableComboItem.java:82-90).
local function canStart(player, v, volts)
    local why = nil
    if not v:hasEnoughGasToRun() then why = "CANT_START" elseif volts <= 0.1 then why = "NO_12V" end
    if why then T.deny(player, why, v:getId()) end
    return not why
end
-- MP: started just before vanilla's handler, which then finds the motor not Idle and does nothing: no second 12V charge,
-- no missing-key icon (BaseVehicle.java:7586-7628). A drive unit at condition or quality 0 is left to vanilla: that
-- failed start does not wait for Idle, so two would draw zombies twice. A VehicleManager that guards tryStartEngine puts
-- the start, or its refusal, on its record there (ActionGuards.lua mayStart): here it is only asked, one entry per press.
local function bagKeyStart(player, v)
    local engine = v:getPartById("Engine")
    if not (engine and engine:getCondition() > 0 and v:getEngineQuality() > 0) then return end
    local guards = MinidoracatVehicleManager and MinidoracatVehicleManager.Guards
    if bagKeyMay(player, v, guards ~= nil and guards.R.wrapped.tryStartEngine == true)
        and canStart(player, v, v:getBatteryCharge() - 0.025) then v:tryStartEngine(true) end
end
-- SP: the car controller tries the start itself, from Java, once per press (engineStartingFromKeyboard,
-- CarController.java:329-345). Not finding the key it charges the 12V its 0.025, shows the missing-key icon and leaves the
-- motor Idle (BaseVehicle.java:7595-7611). That try is let happen, seen by its charge, and only the start it refused is
-- begun here: engineDoStarting charges nothing (VehicleEngine.java:348-353). Whether a press tries at all (brake, aiming,
-- a controller, cruise...) stays the controller's to say. Nothing is lent to the car or the player: isHotwired is saved
-- with the car, at once when someone gets in or out (BaseVehicle.java:2494,2558), and a start from here before the
-- controller's would not count as the press's one.
-- The 12V is read in the driver's OnPlayerUpdate, just before the controller (IsoPlayer.java:2286,2339), and again in the
-- same frame's OnTick. shortcut: a DC-DC top-up in that very frame (once a game minute, of a 12V the charge leaves below
-- 95%) hides the charge, W then has to be pressed again; compare in CheckOperate.Battery if players notice.
local watching = false -- while a Forward key is down at the wheel
local driver, car, charge -- player 0, his car and its 12V before the controller's turn
local function forwardDown()
    local core = getCore()
    return isKeyDown(core:getKey("Forward")) or isKeyDown(core:getAltKey("Forward"))
end
local function before(p)
    if p:getPlayerNum() ~= 0 then return end -- the keyboard's
    driver, car = p, p:getVehicle()
    charge = car and car:getBatteryCharge()
end
local function after()
    local p, v = driver, car
    if not p then return end -- just took the seat (T.onDriveSeat): his next update is the first one watched
    -- that charge alone, of a 12V over 10% (vanilla fails the rest without looking for a key, :7600-7601): the other
    -- player of a split screen may be taking the 12V out
    local refused = v and charge > 0.1 and math.abs(charge - v:getBatteryCharge() - 0.025) < 0.005
    -- the keys up: the pedals read while one was down were acted on just now (:4325-4341), no try is still to come
    if refused or not forwardDown() or not v or not v:isDriver(p) or v:isEngineRunning() then
        Events.OnPlayerUpdate.Remove(before)
        Events.OnTick.Remove(after)
        watching, driver, car = false, nil, nil
    end
    if refused and bagKeyMay(p, v, false) then
        p:SayDebug("") -- over the icon, before it is drawn
        if canStart(p, v, v:getBatteryCharge()) then v:engineDoStarting() end
    end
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
            -- a search through every bag: past the budget only vanilla's own look
            if not T.CommandRate.limited(player, command) then bagKeyStart(player, v) end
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
        -- the keyboard drives player 0's car only; no Forward key down: gone again this very frame
        if part and not watching and v:isKeyboardControlled() then
            watching = true
            Events.OnPlayerUpdate.Add(before)
            Events.OnTick.Add(after)
        end
    end
end
-- W already down as the driver takes the seat: no key event is to come, but the controller reads the key all the same
function T.onDriveSeat()
    if forwardDown() then T.onDriveKey(getCore():getKey("Forward")) end
end
if not isClient() and not isServer() then
    Events.OnKeyStartPressed.Add(T.onDriveKey)
    Events.OnEnterVehicle.Add(T.onDriveSeat)
    -- this event is the dashboard's own (ISVehicleDashboard.lua:716), a client file loaded after this one
    Events.OnGameStart.Add(function() Events.OnSwitchVehicleSeat.Add(T.onDriveSeat) end)
end
