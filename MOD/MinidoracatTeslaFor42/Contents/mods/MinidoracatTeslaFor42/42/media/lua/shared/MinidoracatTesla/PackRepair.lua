-- High voltage battery repair (shared): wraps vanilla ISFixVehiclePartAction:complete (in-car repair via
-- template GasTank repairMechanic = true) and ISFixAction:complete (inventory repair of an uninstalled pack).
-- Vanilla ISFixVehiclePartAction:complete (42.22.2:41, 42.23 RC4:52) references an undefined `part` in its
-- non-item-container branch, and FixingManager.fixItem drops condition by 1 on failure (which would turn 1% into 0%
-- and permanently destroy the pack). Here:
--   - 0% packs are refused (return false, no materials spent), and so is an in-car pack already at full condition.
--   - So is a repair whose materials left the main inventory mid-action: vanilla fixItem repairs first and takes what
--     is there after (FixingManager.java:35-67,87-104).
--   - A failed repair on a 1%+ pack stops at 1% (condition restored to 1 without sound, clearing broken).
--   - In-car repair runs inside T.Armor.around so protection kits settle exterior damage first and re-snapshot after,
--     skips doInventoryItemStats (no container capacity overwrite), syncs condition + item, and clamps charge via B.set.
if getModStorage ~= nil then
    require "Vehicles/TimedActions/ISFixVehiclePartAction"
-- compat-4222: 42.23 穩定後刪 else 舊路徑，保留 Vehicles/TimedActions。
else
    require "TimedActions/ISFixVehiclePartAction"
end
require "TimedActions/ISFixAction"
require "MinidoracatTesla/Core"

local T = MinidoracatTesla

-- refit: a pane or light knocked out is put back first, as the kit's minute would (the new snapshot would else keep it
-- lost); only an install into that very slot leaves it out (Armor.lua A.around)
local function kept(v, fn)
    local A = T.Armor
    if A and A.around then return A.around(v, fn, true) end
    return fn()
end

-- what FixingManager.useFixer can still take: items of the fixer's full type in the main inventory, the pack aside
local function enough(chr, fixer, item)
    local need, name, items = fixer:getNumberOfUse(), fixer:getFixerName(), chr:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        if it ~= item and it:getFullType() == name then
            need = need - (instanceof(it, "DrainableComboItem") and it:getCurrentUses() or 1)
            if need <= 0 then return true end
        end
    end
    return false
end

local origPartComplete = ISFixVehiclePartAction.complete
function ISFixVehiclePartAction:complete()
    local part = self.vehiclePart
    local vehicle = part and part:getVehicle()
    if not (vehicle and T.isTesla(vehicle) and part == T.Battery.part(vehicle)) then
        return origPartComplete(self)
    end
    local item = part:getInventoryItem()
    -- the pack the repair began on (ISFixVehiclePartAction:new), not one swapped in meanwhile; vanilla's mechanics menu
    -- offers a repair at full condition too (ISVehicleMechanics.lua:224)
    if not item or item ~= self.item or item:getCondition() >= item:getConditionMax()
        or not enough(self.character, self.fixer, item) then return false end
    local ok = kept(vehicle, function()
        -- the kit may just have paid a hit back, to full
        if part:getCondition() <= 0 or item:getCondition() <= 0 or item:getCondition() >= item:getConditionMax() then
            return false
        end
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
    if item:getCondition() <= 0 or not enough(self.character, self.fixer, item) then return false end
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
