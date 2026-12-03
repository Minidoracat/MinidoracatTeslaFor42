-- Inventory right-click "Repair" on a spent protection kit. At 0 % the item is broken (InventoryItem.setCondition,
-- VehiclePart.setCondition passes it on) and vanilla's menu only offers Repair on items that are not
-- (ISInventoryPaneContextMenu.lua:203-204); the kits are made to be welded back from 0 (MinidoracatTesla_fixing.txt),
-- so the same entry for these two, built as vanilla builds it (:903-912): same fixing, skills, items and ISFixAction.
local KITS = { ["Base.MinidoracatTesla_ArmorInner"] = true, ["Base.MinidoracatTesla_ArmorOuter"] = true }

Events.OnFillInventoryObjectContextMenu.Add(function(playerNum, context, items)
    for _, item in ipairs(ISInventoryPane.getActualItems(items)) do
        if KITS[item:getFullType()] and item:isBroken() then
            local fixes = FixingManager.getFixes(item)
            if fixes:isEmpty() then return end
            local opt = context:addOption(getText("ContextMenu_Repair") .. " " .. getItemName(item:getFullType()), items, nil)
            local sub = ISContextMenu:getNew(context)
            context:addSubMenu(opt, sub)
            for i = 0, fixes:size() - 1 do
                ISInventoryPaneContextMenu.buildFixingMenu(item, playerNum, fixes:get(i), i, opt, sub)
            end
            return
        end
    end
end)
