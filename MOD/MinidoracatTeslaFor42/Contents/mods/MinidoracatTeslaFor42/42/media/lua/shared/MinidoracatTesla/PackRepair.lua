-- High voltage battery repair (shared): wraps vanilla ISFixVehiclePartAction:complete (in-car repair via
-- template GasTank repairMechanic = true) and ISFixAction:complete (inventory repair of an uninstalled pack).
-- Vanilla ISFixVehiclePartAction:complete (ISFixVehiclePartAction.lua:41) references an undefined local `part` in its
-- non-item-container branch, and FixingManager.fixItem drops condition by 1 on failure (which would turn 1% into 0%
-- and permanently destroy the pack). Here:
--   - 0% packs are refused (return false, no materials spent).
--   - A failed repair on a 1%+ pack stops at 1% (condition restored to 1 without sound, clearing broken).
--   - In-car repair runs inside T.Armor.around so protection kits settle exterior damage first and re-snapshot after,
--     skips doInventoryItemStats (no container capacity overwrite), syncs condition + item, and clamps charge via B.set.
require "TimedActions/ISFixVehiclePartAction"
require "TimedActions/ISFixAction"
require "MinidoracatTesla/Core"

local T = MinidoracatTesla

local function kept(v, fn)
    local A = T.Armor
    if A and A.around then return A.around(v, fn) end
    return fn()
end

local origPartComplete = ISFixVehiclePartAction.complete
function ISFixVehiclePartAction:complete()
    local part = self.vehiclePart
    local vehicle = part and part:getVehicle()
    if not (vehicle and T.isTesla(vehicle) and part == T.Battery.part(vehicle)) then
        return origPartComplete(self)
    end
    local item = part:getInventoryItem()
    if not item then return false end
    local ok = kept(vehicle, function()
        if part:getCondition() <= 0 or item:getCondition() <= 0 then return false end
        FixingManager.fixItem(item, self.character, self.fixing, self.fixer)
        local c = math.max(1, item:getCondition())
        if item:getCondition() ~= c then item:setCondition(c, false) end
        part:setCondition(c)
        vehicle:updatePartStats()
        vehicle:updateBulletStats()
        vehicle:transmitPartCondition(part)
        vehicle:transmitPartItem(part)
        if T.Battery.set then T.Battery.set(vehicle, part, T.Battery.kwh(part)) end
        return true
    end)
    return ok == true
end

local origItemComplete = ISFixAction.complete
function ISFixAction:complete()
    local item = self.item
    if not (item and T.Packs[item:getFullType()]) then
        return origItemComplete(self)
    end
    if item:getCondition() <= 0 then return false end
    local ok = origItemComplete(self)
    if item:getCondition() <= 0 then
        item:setCondition(1, false)
        if item.syncItemFields then
            item:syncItemFields() -- InventoryItem.java:4421-4440 (same as FixingManager.java:58,61)
        elseif syncItemFields then
            syncItemFields(self.character, item)
        end
    end
    return ok
end
