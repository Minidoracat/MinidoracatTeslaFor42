-- Mechanics window, Tesla batteries: the high voltage pack (part GasTank) and the 12V (part Battery).
-- Install: vanilla lists only items above 0 condition (VehicleUtils.getItems, Vehicles.lua:1033). A pack cannot be
-- repaired and its condition does nothing (the charge is the part's content, CheckEngine.Battery reads only that), so
-- a pack worn to 0 would never go back in. An empty pack slot's Install submenu also lists this car's packs at 0
-- around the player, queued like vanilla's (ISVehiclePartMenu.onInstallPart); the install test (Vehicles.lua:894-918)
-- and the server (no Lua isValid there, NetTimedAction.java:118-120; the item by id, PZNetKahluaTableImpl.java:516-521)
-- never look at its condition.
-- Part Info: vanilla shows the gas tank's and car battery's texts (IGUI_Vehicle_CondInfo<id>, ISVehicleMechanics.lua:
-- 314-321: less capacity, leaks; charged by the engine); ours instead.
require "Vehicles/ISUI/ISVehicleMechanics"
require "MinidoracatTesla/Core"

local T = MinidoracatTesla

-- this pack type at 0 condition where vanilla looks for parts to install (VehicleUtils.getContainers,
-- Vehicles.lua:1015-1024: the inventory, its bags, the loot window's containers and floor)
local function wornOut(playerNum, itemType)
    local out = {}
    for _, container in ipairs(VehicleUtils.getContainers(playerNum)) do
        local items = container:getItems()
        for i = 0, items:size() - 1 do
            local item = items:get(i)
            if item:getCondition() <= 0 and item:getFullType() == itemType then out[#out + 1] = item end
        end
    end
    return out
end

-- vanilla's tooltip counts only items above 0 (ISVehicleMechanics.lua:730-736): show the pack as found
local function found(opt, itemType)
    local tip, name = opt.toolTip, getItemDisplayName(itemType)
    local missing = " " .. ISVehicleMechanics.bhs .. name .. " 0/1 <LINE>"
    local s, e = tip.description:find(missing, 1, true)
    if s then
        tip.description = tip.description:sub(1, s - 1) .. " " .. ISVehicleMechanics.ghs .. name .. " 1/1 <LINE>"
            .. tip.description:sub(e + 1)
    end
end

-- vanilla's Install submenu (:241-271): a row per pack type, each with a list of the player's packs
local function addWornOut(win, part)
    local install = win.context:getOptionFromName(getText("IGUI_Install"))
    -- no submenu: vanilla greyed Install (tools, recipe, key; :243-245)
    local sub = install and install.subOption and win.context:getSubMenu(install.subOption)
    if not sub then return end
    local playerObj = getSpecificPlayer(win.playerNum)
    local types = part:getItemType()
    for i = 0, types:size() - 1 do
        local itemType = types:get(i)
        local worn = wornOut(win.playerNum, itemType)
        local row = #worn > 0 and sub:getOptionFromName(getItemName(itemType))
        if row then
            local items = row.subOption and sub:getSubMenu(row.subOption)
            if not items then -- only packs at 0: vanilla greyed the row and gave it no list (:258-259)
                items = ISContextMenu:getNew(sub)
                sub:addSubMenu(row, items)
                row.notAvailable = false
                found(row, itemType)
            end
            for _, item in ipairs(worn) do
                local opt = items:addOption(item:getDisplayName() .. " (" .. item:getCondition() .. "%)", playerObj,
                    ISVehiclePartMenu.onInstallPart, part, item)
                opt.itemForTexture = item
                win:doMenuTooltip(part, opt, "install", itemType)
                found(opt, itemType)
            end
        end
    end
end

local function partInfo(win, key)
    local opt = win.context:getOptionFromName(getText("ContextMenu_PartInfo"))
    if opt and opt.toolTip then opt.toolTip.description = getText(key) end
end

local doPartContextMenu = ISVehicleMechanics.doPartContextMenu
function ISVehicleMechanics:doPartContextMenu(part, x, y)
    -- vanilla returns before building (paused, or seated without admin) and leaves the last menu here; the list and
    -- joypad callers (:202, :1464) do not clear it as onRightMouseUp does (:1026)
    self.context = nil
    doPartContextMenu(self, part, x, y)
    local vehicle = part:getVehicle()
    if not self.context or not T.isTesla(vehicle) then return end
    if part == T.Battery.part(vehicle) then
        if not part:getInventoryItem() then addWornOut(self, part) end
        partInfo(self, "IGUI_MinidoracatTesla_CondInfoGasTank")
    elseif part:getId() == "Battery" then
        partInfo(self, "IGUI_MinidoracatTesla_CondInfoBattery")
    end
end
