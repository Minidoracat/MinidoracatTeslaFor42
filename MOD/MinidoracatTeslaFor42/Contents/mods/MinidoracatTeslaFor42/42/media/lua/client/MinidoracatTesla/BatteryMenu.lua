-- Mechanics window, Tesla batteries: the high voltage pack (part GasTank) and the 12V (part Battery).
-- Part Info: vanilla shows the gas tank's and car battery's texts (IGUI_Vehicle_CondInfo<id>, ISVehicleMechanics.lua:
-- 314-321: less capacity, leaks; charged by the engine); ours instead, built dynamically for the drive pack from live
-- condition, effective/nominal capacity, and the server's wear/capacity-loss sandbox settings.
-- Repair: a 0% pack cannot be repaired; grey out vanilla's Repair option and explain why. 0% packs are also not listed
-- for installation (vanilla VehicleUtils.getItems skips 0% items).
require "Vehicles/ISUI/ISVehicleMechanics"
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
local B = T.Battery

local function fmtMul(mul)
    return (string.format("%.1f", 1 / mul):gsub("%.0$", ""))
end

local function buildPackInfo(part)
    local lines = { getText("IGUI_MinidoracatTesla_PackInfo_Intro") }
    if part:getInventoryItem() then
        local cond = part:getCondition()
        local cap = math.floor(B.capacity(part) + 0.5)
        local nom = math.floor(B.nominal(part) + 0.5)
        lines[#lines + 1] = getText("IGUI_MinidoracatTesla_PackInfo_Now", tostring(cond), tostring(cap), tostring(nom))
    end
    local loss = T.capLoss()
    if loss <= 0 then
        lines[#lines + 1] = getText("IGUI_MinidoracatTesla_PackInfo_CapOff")
    else
        local p50 = math.floor((1 - loss * 0.5) * 100 + 0.5)
        -- B.capacity at 1%, rounded down ("about": 50.5% reads 50, as the sandbox tooltip and the change notes say)
        local p1 = math.max(1, math.floor((1 - loss * 0.99) * 100 + 1e-9))
        lines[#lines + 1] = getText("IGUI_MinidoracatTesla_PackInfo_Cap", tostring(p50), tostring(p1))
    end
    local mul = T.wearMul()
    if mul <= 0 then
        lines[#lines + 1] = getText("IGUI_MinidoracatTesla_PackInfo_WearOff")
    elseif math.abs(mul - 1) < 1e-6 then
        lines[#lines + 1] = getText("IGUI_MinidoracatTesla_PackInfo_Wear")
    else
        lines[#lines + 1] = getText("IGUI_MinidoracatTesla_PackInfo_WearN", fmtMul(mul))
    end
    lines[#lines + 1] = getText("IGUI_MinidoracatTesla_PackInfo_Damage")
    lines[#lines + 1] = getText("IGUI_MinidoracatTesla_PackInfo_Dead")
    lines[#lines + 1] = getText("IGUI_MinidoracatTesla_PackInfo_Repair")
    return table.concat(lines, "<LINE> ")
end

local function setPartInfo(win, text)
    local opt = win.context:getOptionFromName(getText("ContextMenu_PartInfo"))
    if opt and opt.toolTip then opt.toolTip.description = text end
end

-- tip: why it is greyed out (nil: none; a pack at full condition, PackRepair.lua refuses it)
local function blockRepair(win, ...)
    local why = ...
    local opt = win.context:getOptionFromName(getText("ContextMenu_Repair"))
    if not opt then return end
    opt.notAvailable = true
    opt.subOption = nil
    if not why then return end
    local tip = opt.toolTip
    if not tip then
        tip = ISToolTip:new()
        if tip.initialise then tip:initialise() end
        opt.toolTip = tip
    end
    tip.description = why
end

local doPartContextMenu = ISVehicleMechanics.doPartContextMenu
function ISVehicleMechanics:doPartContextMenu(part, x, y)
    -- vanilla returns before building (paused, or seated without admin) and leaves the last menu here; the list and
    -- joypad callers (:202, :1464) do not clear it as onRightMouseUp does (:1026)
    self.context = nil
    doPartContextMenu(self, part, x, y)
    local vehicle = part:getVehicle()
    if not self.context or not T.isTesla(vehicle) then return end
    if part == B.part(vehicle) then
        local item = part:getInventoryItem()
        if item and (part:getCondition() <= 0 or item:getCondition() <= 0) then
            blockRepair(self, getText("IGUI_MinidoracatTesla_PackInfo_Dead"))
        elseif item and item:getCondition() >= item:getConditionMax() then
            blockRepair(self)
        end
        setPartInfo(self, buildPackInfo(part))
    elseif part:getId() == "Battery" then
        setPartInfo(self, getText("IGUI_MinidoracatTesla_CondInfoBattery"))
    end
end
