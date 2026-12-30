-- Mechanics window, Tesla drive unit: vanilla's "Take Engine Parts" / "Repair Engine" (ISVehicleMechanics.lua:324-341,
-- hardcoded to Base.EngineParts) become "Take Drive Unit Parts" / "Repair Drive Unit" with our item. The two options are
-- rewritten in place after vanilla builds the menu, so the order stays. Requirements, tooltip layout (:641-686) and the
-- queued actions (:418-493) follow vanilla.
require "Vehicles/ISUI/ISVehicleMechanics"
require "MinidoracatTesla/DriveUnit"
require "MinidoracatTesla/Confirm"

local T, DU = MinidoracatTesla, MinidoracatTesla.DriveUnit

local function findWrench(pn)
    local _, tagToItem = VehicleUtils.getItems(pn)
    local list = tagToItem and tagToItem[ItemTag.WRENCH] or nil
    if not list then return nil end
    for i = 1, #list do
        local it = list[i]
        if it and (not it.isBroken or not it:isBroken()) and (not it.getCondition or it:getCondition() > 0)
            and not T.isCargo(it) then -- Pack & Throw before 0.5.26 lists its capsules' cargo here too
            return it
        end
    end
    return nil
end

local function validTake(playerObj, vehicle, part)
    if not playerObj or not vehicle or not part then return nil end
    local pn = playerObj:getPlayerNum()
    local cur = getSpecificPlayer(pn)
    if cur ~= playerObj or (cur.isDead and cur:isDead()) then return nil end
    local curVeh = part:getVehicle()
    if curVeh ~= vehicle or not T.isTesla(curVeh) then return nil end
    if curVeh.isRemovedFromWorld and curVeh:isRemovedFromWorld() then return nil end
    local vid = curVeh.getId and curVeh:getId() or nil
    if vid and getVehicleById and getVehicleById(vid) ~= curVeh then return nil end
    if part:getId() ~= "Engine" or curVeh:getPartById("Engine") ~= part then return nil end
    local wrench = findWrench(pn)
    if not wrench or not DU.canTake(cur, part, wrench) then return nil end
    return cur
end

-- ISVehicleMechanics.onRepairEngine / onTakeEngineParts (:418-449, :463-493). VehicleManager refuses this work (repair:
-- REPAIR, take: SALVAGE, as DriveUnit.lua registerVM gives its guard): its reason, nothing queued, before the hood's
-- unlock and open, which its guard on our complete() would leave open behind the refusal (the queue drops the close).
local function queue(playerObj, part, cls, withParts, code)
    local refused = T.vmRefusal(playerObj, part:getVehicle(), { code }, true)
    if refused then
        HaloTextHelper.addBadText(playerObj, T.denyText(refused))
        return
    end
    local wrench = findWrench(playerObj:getPlayerNum())
    if not wrench then return end
    if playerObj:getVehicle() then ISVehicleMenu.onExit(playerObj) end
    ISVehiclePartMenu.toPlayerInventory(playerObj, wrench)
    local parts = withParts and T.ownItems(playerObj, DU.ITEM, 1)
    if parts and parts:size() > 0 then ISVehiclePartMenu.toPlayerInventory(playerObj, parts:get(0)) end
    local vehicle = part:getVehicle()
    ISTimedActionQueue.add(ISPathFindAction:pathToVehicleArea(playerObj, vehicle, part:getArea()))
    local door = vehicle:getPartById("EngineDoor")
    local lid = door and door:getDoor() and door:getInventoryItem() and not door:getDoor():isOpen() and door or nil
    if lid then
        if lid:getDoor():isLocked() and VehicleUtils.RequiredKeyNotFound(lid, playerObj) then
            ISTimedActionQueue.add(ISUnlockVehicleDoor:new(playerObj, lid))
        end
        ISTimedActionQueue.add(ISOpenVehicleDoor:new(playerObj, vehicle, lid))
    end
    ISTimedActionQueue.add(cls:new(playerObj, part, wrench, 300))
    if lid then ISTimedActionQueue.add(ISCloseVehicleDoor:new(playerObj, vehicle, lid)) end
end

function DU.onRepair(playerObj, part) queue(playerObj, part, ISMinidoracatTeslaRepairDriveUnit, true, "REPAIR") end
function DU.onTake(playerObj, part)
    local vehicle = part and part:getVehicle() or nil
    if not validTake(playerObj, vehicle, part) then return end
    local refused = T.vmRefusal(playerObj, vehicle, { "SALVAGE" }, true)
    if refused then
        HaloTextHelper.addBadText(playerObj, T.denyText(refused))
        return
    end
    return T.Confirm.open(playerObj:getPlayerNum(), getText("IGUI_MinidoracatTesla_ConfirmTakeDriveUnit"), function()
        local cur = validTake(playerObj, vehicle, part)
        if not cur then return end
        queue(cur, part, ISMinidoracatTeslaTakeDriveUnitParts, false, "SALVAGE")
    end)
end

-- ISVehicleMechanics:doMenuTooltip "takeengineparts" / "repairengine" (:628-686) with our item and texts
local function tooltip(chr, part, option, wrench, repair)
    local g, b = ISVehicleMechanics.ghs, ISVehicleMechanics.bhs
    local cond, perk = part:getCondition(), chr:getPerkLevel(Perks.Mechanics)
    local level = part:getVehicle():getScript():getEngineRepairLevel()
    local d = getText("Tooltip_craft_Needs") .. " : <LINE>"
    if repair and cond >= 100 then
        d = d .. " " .. b .. " " .. getText("Tooltip_MinidoracatTesla_DriveUnitCondition", cond) .. " <LINE>"
    elseif not repair and cond < 10 then
        d = d .. " " .. b .. " " .. getText("Tooltip_MinidoracatTesla_DriveUnitCondition", cond .. "/10") .. " <LINE>"
    end
    d = d .. " " .. (perk < level and b or g) .. getText("IGUI_perks_Mechanics") .. " " .. perk .. "/" .. level .. " <LINE>"
    d = d .. " " .. (wrench and g .. getItemDisplayName("Base.Wrench") .. " 1/1 <LINE>" or b .. getItemDisplayName("Base.Wrench") .. " 0/1 <LINE>")
    if repair then
        local name = getItemDisplayName(DU.ITEM)
        d = d .. " " .. (DU.count(chr) > 0 and g .. name .. " <LINE>" or b .. name .. " 0/1 <LINE>")
    else
        d = d .. " " .. b .. " " .. getText("Tooltip_MinidoracatTesla_TakeDriveUnitPartsWarning")
    end
    local tip = ISToolTip:new()
    tip:initialise()
    tip:setVisible(false)
    tip.description = d
    option.toolTip = tip
end

local doPartContextMenu = ISVehicleMechanics.doPartContextMenu
function ISVehicleMechanics:doPartContextMenu(part, x, y)
    doPartContextMenu(self, part, x, y)
    if part:getId() ~= "Engine" or not self.context or not T.isTesla(part:getVehicle()) then return end
    local take, repair = getText("IGUI_TakeEngineParts"), getText("IGUI_RepairEngine")
    local playerObj = getSpecificPlayer(self.playerNum)
    local wrench = ISVehicleMechanics:getWrench(self.chr)
    if T.isCargo(wrench) then wrench = findWrench(self.playerNum) end -- the one the click takes, or none
    for _, opt in ipairs(self.context.options) do
        local isRepair = opt.name == repair
        if isRepair or opt.name == take then
            local ok = isRepair and DU.canRepair(self.chr, part, wrench) or not isRepair and DU.canTake(self.chr, part, wrench)
            opt.name = getText(isRepair and "IGUI_MinidoracatTesla_RepairDriveUnit" or "IGUI_MinidoracatTesla_TakeDriveUnitParts")
            opt.target, opt.onSelect, opt.param1 = playerObj, isRepair and DU.onRepair or DU.onTake, part
            opt.notAvailable = not ok
            tooltip(self.chr, part, opt, wrench, isRepair)
        end
    end
    self.context:setWidth(self.context:calcWidth())
end
