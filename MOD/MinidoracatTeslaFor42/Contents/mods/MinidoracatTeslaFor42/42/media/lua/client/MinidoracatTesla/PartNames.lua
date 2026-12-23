-- EV names for the part ids a Tesla reuses (GasTank = high voltage battery, Engine = drive unit, ...), Tesla only.
-- Vanilla builds every part name as getText("IGUI_VehiclePart" .. id) (ISVehicleMechanics.lua:64, :1076) and the
-- vehicle script has no per-car display name (VehicleScript.java:924-949), so while the methods below run for a
-- Tesla, getText maps the vanilla keys to ours (T.partNameKey, the tables in shared Core.lua); the inventory window's
-- container buttons are renamed at the end.
-- Other cars and every other caller see vanilla getText.
-- The new Frunk part needs no mapping: IGUI_VehiclePartFrunk is our own key (no vanilla part has that id).
require "Vehicles/ISUI/ISVehicleMechanics"
require "Vehicles/ISUI/ISVehicleMenu"
require "ISUI/ISInventoryPage"
require "Definitions/ContainerButtonIcons"
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
local unpack = unpack or table.unpack

local vanillaGetText -- set only while a wrapped method runs for a Tesla
local vanillaGetTextOrNull
local script -- that Tesla's script name
local currentVehicle -- that Tesla
local function teslaGetText(key, ...)
    return vanillaGetText(T.partNameKey(script, key) or key, ...)
end
-- the effective capacity at the charge's own precision (vanilla rounds it to 3 places, ISVehicleMechanics.lua:1127),
-- so the charge never reads above it and a worn small pack (Cybercab at 1%: 0.476 kWh) never reads as 0
local function capText(kwh) return tostring(math.floor(kwh * 1000 + 0.5) / 1000) end
local function teslaGetTextOrNull(key, ...)
    local a1 = ...
    if key == "IGUI_Vehicle_ContainerCapacity_Electricity" and type(a1) == "string" and currentVehicle then
        local part = T.Battery.part(currentVehicle)
        if part and part:getInventoryItem() then
            local kwh = T.Battery.capacity(part)
            local cap = capText(kwh)
            local eff = a1:gsub(" / %d+$", " / " .. cap)
            -- raw content above a pack a hit wore smaller (the next Battery.set trims it): reads full
            if part:getContainerContentAmount() > kwh then eff = cap .. " / " .. cap end
            return vanillaGetTextOrNull(key, eff)
        end
    end
    return vanillaGetTextOrNull(key, ...)
end

-- Wrap owner[name]; vehicleOf(...) picks the car from the call's arguments.
function T.withPartNames(owner, name, vehicleOf)
    local orig = owner[name]
    owner[name] = function(...)
        local v = vehicleOf(...)
        if vanillaGetText or not T.isTesla(v) then return orig(...) end
        script, currentVehicle = v:getScriptName(), v
        vanillaGetText, getText = getText, teslaGetText
        if getTextOrNull then vanillaGetTextOrNull, getTextOrNull = getTextOrNull, teslaGetTextOrNull end
        local r = { pcall(orig, ...) }
        getText, vanillaGetText = vanillaGetText, nil -- restore even when orig errors
        if vanillaGetTextOrNull then getTextOrNull, vanillaGetTextOrNull = vanillaGetTextOrNull, nil end
        script, currentVehicle = nil, nil
        if not r[1] then error(r[2]) end
        return unpack(r, 2)
    end
end

local function windowVehicle(self) return self.vehicle end
T.withPartNames(ISVehicleMechanics, "initParts", windowVehicle)
-- render draws the car overlay tooltips and the selected part's detail (ISVehicleMechanics.lua:1142,1221): one wrap per frame
T.withPartNames(ISVehicleMechanics, "render", windowVehicle)
-- the install / uninstall tooltip names parts too ("needs to be empty", ISVehicleMechanics.lua:808-831)
T.withPartNames(ISVehicleMechanics, "doMenuTooltip", windowVehicle)
-- The out-of-charge line (charge <= 0.1, a dead pack too) skips getTextOrNull: vanilla appends " (0 / " .. the item's
-- whole-number capacity .. ")" itself (ISVehicleMechanics.lua:1084,1265). The same swap to the effective capacity on
-- the part detail it draws and the car overlay tooltip it sets.
local renderNames = ISVehicleMechanics.render
function ISVehicleMechanics:render(...)
    local v = self.vehicle
    local part = v and T.isTesla(v) and T.Battery.part(v)
    if not (part and part:getInventoryItem()) then return renderNames(self, ...) end
    -- vanilla's out-of-charge line only (round(charge, 3) <= 0.1); every other line goes through getTextOrNull above
    if part:getContainerContentAmount() > 0.11 then return renderNames(self, ...) end
    local from = " (0 / " .. part:getContainerCapacity() .. ")"
    local to = " (0 / " .. capText(T.Battery.capacity(part)) .. ")"
    if from == to then return renderNames(self, ...) end -- full size (or capacity loss off): nothing to swap
    local function fix(s)
        if type(s) == "string" and s:sub(-#from) == from then return s:sub(1, -#from - 1) .. to end
        return s
    end
    local own, draw = rawget(self, "drawText"), self.drawText
    if draw then self.drawText = function(me, text, ...) return draw(me, fix(text), ...) end end
    local r = { pcall(renderNames, self, ...) }
    self.drawText = own
    if self.tooltip then self.tooltip.description = fix(self.tooltip.description) end
    if not r[1] then error(r[2]) end
    return unpack(r, 2)
end
-- same vehicle pick as the menu itself (ISVehicleMenu.lua:278,294)
T.withPartNames(ISVehicleMenu, "showRadialMenuOutside", function(playerObj)
    return not playerObj:getVehicle() and ISVehicleMenu.getVehicleToInteractWith(playerObj) or nil
end)

-- container buttons of the loot / inventory window: refreshBackpacks names them getText("IGUI_VehiclePart" .. type)
-- before calling addContainerButton (ISInventoryPage.lua:1586,1610,1766), for whatever cars are in reach
local addContainerButton = ISInventoryPage.addContainerButton
function ISInventoryPage:addContainerButton(container, texture, name, tooltip)
    local part = container and container:getVehiclePart() -- ItemContainer.java:3427
    local v = part and part:getVehicle()
    local key = v and T.isTesla(v) and (part:getId() == "TeslaArmor" and "IGUI_MinidoracatTesla_Part_RoofBasket" -- what the kit holds things in
        or T.partNameKey(v:getScriptName(), "IGUI_VehiclePart" .. part:getId()))
    if key then name, tooltip = getText(key), getText(key) end
    return addContainerButton(self, container, texture, name, tooltip)
end

-- the racks get the bed's button picture: a part id is its container's type, and the button's picture is
-- ContainerButtonIcons[type] (ISInventoryPage.lua:1498-1499), as FridgeUI.lua does
ContainerButtonIcons.TeslaRoofRack = ContainerButtonIcons.TruckBed
ContainerButtonIcons.TeslaHitchRack = ContainerButtonIcons.TruckBed
ContainerButtonIcons.TeslaArmor = ContainerButtonIcons.TruckBed -- the bull bar kit's roof basket
