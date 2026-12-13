-- The vehicle radial keeps vanilla actions, a single Tesla Controls entry, and Rocket's separate thruster ring.
-- Rebuild each ring on selection: seats, power and equipment can change while the previous ring is open.
require "Vehicles/ISUI/ISVehicleMenu"
require "ISUI/ISWorldObjectContextMenu"
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Chargers"
require "MinidoracatTesla/HUD"

local T = MinidoracatTesla
local TEX = "media/textures/MinidoracatTesla/HUD/"
-- The centre text's lines (UIFont.Medium, RadialMenu.java:106) stay inside the icon ring: ISRadialMenu's radii 100 /
-- 200 (ISPlayerData.lua:146) put the 64-px icons' inner edge 118 px out, about 220 px across at the text's rows.
-- One line past that ran over the icons (E2E tesla-ctlang-1031m-ko: Korean "충전 케이블이 꽂혀 있으면 ...").
local LINE_W = 220
-- a slice's second line, broken to the ring's width (Core.lua T.wrapText)
local function line2(s) return "\n" .. T.wrapText(s, LINE_W, UIFont.Medium) end

-- Label = next action. A blue underline marks an active switch without tinting the white glyph.
local function control(menu, icon, label, state, desc, fn, ...)
    local text = T.wrapText(label, LINE_W, UIFont.Medium)
    if state then text = text .. line2(getText("IGUI_MinidoracatTesla_Radial_State" .. state)) end
    if desc then text = text .. line2(desc) end
    local suffix = not fn and "_off" or (state and state ~= "Off" and "_on" or "")
    menu:addSlice(text, getTexture(TEX .. "radial_" .. icon .. suffix .. ".png"), fn, ...)
end

local function switch(menu, icon, id, on, tip, fn, ...)
    local label = getText("IGUI_MinidoracatTesla_Radial_" .. id .. (on and "Off" or "On"))
    control(menu, icon, label, on and "On" or "Off", getText(tip), fn, ...)
end

local function onCamp(player, vehicle)
    T.HUD.toggleCamp(player, vehicle)
end

local function onChargeStatus(player, vehicle)
    T.ChargeCard.open(player:getPlayerNum(), vehicle)
end

local function onRoofLight(player, vehicle)
    T.request(player, "roofLight", { vid = vehicle:getId() }) -- Truck.lua, server
end

-- a switch the server flips for this car: `bdm` (Camp.lua) or `chill` (Battery.lua)
local function onCommand(player, vehicle, cmd)
    T.request(player, cmd, { vid = vehicle:getId() })
end

local function onFridge(player, vehicle, mode)
    T.request(player, "fridge", { vid = vehicle:getId(), mode = mode }) -- server Fridge.lua
end
local FRIDGE_KEY = { cool = "IGUI_MinidoracatTesla_Radial_FridgeCool", freeze = "IGUI_MinidoracatTesla_Radial_FridgeFreeze" }

-- Cybertruck switches (server Powershare.lua PS.set): the charge cable's rule (T.mayUseCable), like the charge card.
-- id: "Powershare" / "Outlet" (texts and icons), cmd: the server command prefix, on: switched on now, note: switched on
-- but giving nothing, why (the phone app's line, T.psStopWhy / T.outletWhy)
local function onSwitch(player, vehicle, cmd, on)
    T.request(player, cmd .. (on and "Off" or "On"), { vid = vehicle:getId() })
end
local function addSwitch(menu, player, vehicle, id, cmd, on, note)
    local label = getText("IGUI_MinidoracatTesla_Radial_" .. id .. (on and "Off" or "On"))
    local ok, why = T.mayUseCable(player, vehicle, true)
    local icon = id:lower()
    if not ok then
        control(menu, icon, label, nil, T.denyText(why), nil)
    else
        local state = on and "On" or "Off"
        control(menu, icon, label, not note and state or nil, note or getText("IGUI_MinidoracatTesla_HUD_" .. id .. "Sub"),
            onSwitch, player, vehicle, cmd, on)
    end
end

local function back(player, vehicle)
    if player:getVehicle() ~= vehicle then return end
    -- undisplay queues removal. Until UIManager.update, the vanilla toggle would close the menu again.
    local menu = getPlayerRadialMenu(player:getPlayerNum())
    menu:setVisible(false)
    ISVehicleMenu.showRadialMenu(player)
    menu:setVisible(true)
end

-- Without a menu, only describe the active controls. Don't build commands or check permissions until selected.
local function controls(player, vehicle, part, menu)
    local spec, md = T.spec(vehicle), part:getModData()
    local driver = vehicle:isDriver(player)
    local roof = driver and vehicle:getPartById("RoofLight")
    local lit = roof and T.Truck and T.Truck.roofLightOn(vehicle)
    local fp = T.Fridge and T.Fridge.part(vehicle)
    local f = fp and fp:getModData().fridge
    local on = md.camp ~= nil
    local ps = spec.powershare and md.ps ~= nil and md.ps.on == true
    local stop = ps and T.psStopWhy(part)
    local outlet = spec.bedOutlet and md.outlet == true
    local whyOff = outlet and T.outletWhy(vehicle, part)
    if not menu then
        local title = T.wrapText(getText("IGUI_MinidoracatTesla_Radial_Controls"), LINE_W, UIFont.Medium)
        local active = {}
        local function add(id)
            active[#active + 1] = getText("IGUI_MinidoracatTesla_Radial_Active" .. id)
        end
        if on then add("Camp") end
        if ps and not stop then add("Powershare") end
        if outlet and not whyOff then add("Outlet") end
        if lit then add("RoofLight") end
        if spec.hepa and md.bdm then add("Bdm") end
        if driver and md.chill then add("Chill") end
        if f then add("Fridge") end
        if #active == 0 then return title end
        return title .. line2(getText("IGUI_MinidoracatTesla_Radial_Active", table.concat(active, ", ")))
    end

    local ok, why = true, nil
    local Camp = T.Camp
    if Camp and Camp.canEnable then
        if on then ok, why = Camp.canDisable(player, vehicle, true) else ok, why = Camp.canEnable(player, vehicle, true) end
    end
    if ok then
        switch(menu, "camp", "Camp", on, "IGUI_MinidoracatTesla_HUD_CampSub", onCamp, player, vehicle)
    else
        local label = getText(on and "IGUI_MinidoracatTesla_Radial_CampOff" or "IGUI_MinidoracatTesla_Radial_CampOn")
        control(menu, "camp", label, nil, why and T.denyText(why), nil)
    end
    menu:addSlice(getText("IGUI_MinidoracatTesla_Radial_ChargeStatus") .. line2(getText("IGUI_MinidoracatTesla_Tip_ChargeStatus")),
        getTexture(TEX .. "radial_charge.png"), onChargeStatus, player, vehicle)
    if spec.powershare then
        local note = stop == "spot" and getText("IGUI_MinidoracatTesla_App_PsStoppedSpot")
            or stop and getText("IGUI_MinidoracatTesla_App_PsStoppedSub", tostring(T.psFloor(part))) or nil
        addSwitch(menu, player, vehicle, "Powershare", "ps", ps, note)
    end
    if spec.bedOutlet then
        addSwitch(menu, player, vehicle, "Outlet", "outlet", outlet,
            whyOff and getText("IGUI_MinidoracatTesla_App_OutletWhy_" .. whyOff) or nil)
    end
    if roof then
        switch(menu, "lightbar", "RoofLight", lit, "IGUI_MinidoracatTesla_Tip_RoofLight", onRoofLight, player, vehicle)
    end
    -- Bioweapon Defense Mode: anyone inside, like its switch on the climate screen (owner's manuals). The official names
    -- run past the ring in French, Spanish, Polish, Russian ("Activer le mode de défense contre les armes
    -- biologiques"): the title breaks to the ring's width too.
    if spec.hepa then
        switch(menu, "bdm", "Bdm", md.bdm == true, "IGUI_MinidoracatTesla_Tip_Bdm", onCommand, player, vehicle, "bdm")
    end
    -- Chill: the driver, moving too (Controls > Dynamics on the real car)
    if driver then
        switch(menu, "chill", "Chill", md.chill == true, "IGUI_MinidoracatTesla_Tip_Chill", onCommand, player, vehicle, "chill")
    end
    if fp then
        local mode = not f and "cool" or f.mode == "cool" and "freeze" or false
        local label = getText(FRIDGE_KEY[mode] or "IGUI_MinidoracatTesla_Radial_FridgeOff")
        local ok, why = T.Fridge.canSet(player, vehicle, mode, true)
        local state = not f and "Off" or f.mode == "cool" and "Cool" or "Freeze"
        if ok then
            control(menu, "fridge", label, state, nil, onFridge, player, vehicle, mode)
        else
            control(menu, "fridge", label, state, why and T.denyText(why), nil)
        end
    end
    local label = T.wrapText(getText("IGUI_MinidoracatTesla_Radial_Back"), LINE_W, UIFont.Medium)
    menu:addSlice(label, getTexture(TEX .. "radial_back.png"), back, player, vehicle)
end

local function openControls(player, vehicle)
    if player:getVehicle() ~= vehicle then return end
    local part = T.Battery.part(vehicle)
    if not part then return end
    local pn = player:getPlayerNum()
    local menu = getPlayerRadialMenu(pn)
    menu:clear()
    controls(player, vehicle, part, menu)
    menu:center()
    menu:addToUIManager()
    if JoypadState.players[pn + 1] then
        menu:setHideWhenButtonReleased(Joypad.DPadUp)
        setJoypadFocus(pn, menu)
        player:setJoypadIgnoreAimUntilCentered(true)
    end
end

local function addSlices(menu, player, vehicle)
    local part = T.Battery.part(vehicle)
    if not part then return end
    -- phone key or key card in a wallet or bag (Keys.lua bagKeyStarts): the car takes it as a key, but vanilla looks with
    -- haveThisKeyId and offers hotwiring instead of "Start Engine" (ISVehicleMenu.lua:93-120); that slice becomes "Start
    -- Engine" in place (no such slice: one more at the end)
    if vehicle:isDriver(player) and vehicle:isEngineWorking() and not vehicle:isEngineStarted() and not vehicle:isEngineRunning()
        and not SandboxVars.VehicleEasyUse and T.Keys and T.Keys.bagKeyStarts(player, vehicle) then
        local text, tex = getText("ContextMenu_VehicleStartEngine"), getTexture("media/ui/vehicles/vehicle_ignitionON.png")
        local skill, at = getText("ContextMenu_VehicleHotwireSkill"), nil
        for i, s in ipairs(menu.slices) do
            if s.command[1] == ISVehicleMenu.onHotwire or s.text == skill then at = i; break end
        end
        if at then
            menu.slices[at].command = { ISVehicleMenu.onStartEngine, player } -- what a click runs (ISRadialMenu.lua:18-27,71-76)
            menu:setSliceText(at, text)
            menu:setSliceTexture(at, tex)
        else
            menu:addSlice(text, tex, ISVehicleMenu.onStartEngine, player)
        end
    end
    menu:addSlice(controls(player, vehicle, part, nil), getTexture(TEX .. "radial_tesla.png"), openControls, player, vehicle)
    -- thrusters (Roadster Rocket): the driver; opens its own ring (Thruster.lua H.openRing)
    local thr = T.Thruster and T.Thruster.radialSlice
    if thr then thr(menu, player, vehicle) end
    -- vanilla's own "Sleep" slice (ISVehicleMenu.lua:225): second line = vanilla's bed tooltip (Tooltip_BedType)
    for i, s in ipairs(menu.slices) do
        if s.command[1] == ISVehicleMenu.onSleep then
            local bed = ISWorldObjectContextMenu.getBedQuality(player, nil)
            menu:setSliceText(i, s.text .. line2(getText("Tooltip_BedType", getText("Tooltip_BedType_" .. bed)))) -- ISRadialMenu.lua:55
        end
    end
end

-- Sleeping while camping counts as an average bed; the server copy gets the same value (server Camp.lua)
local origBed = ISWorldObjectContextMenu.getBedQuality
function ISWorldObjectContextMenu.getBedQuality(playerObj, bed)
    local v = playerObj:getVehicle()
    return (v and T.Camp.bedType and T.Camp.bedType(playerObj, v)) or origBed(playerObj, bed)
end

local orig = ISVehicleMenu.showRadialMenu
function ISVehicleMenu.showRadialMenu(playerObj)
    local menu = getPlayerRadialMenu(playerObj:getPlayerNum())
    local wasOpen = menu:isReallyVisible()
    orig(playerObj)
    if wasOpen then return end
    local sc = UIManager.getSpeedControls()
    if sc and sc:getCurrentGameSpeed() == 0 then return end -- vanilla returned early (:58-59)
    local vehicle = playerObj:getVehicle()
    if vehicle and T.isTesla(vehicle) then addSlices(menu, playerObj, vehicle) end
end
