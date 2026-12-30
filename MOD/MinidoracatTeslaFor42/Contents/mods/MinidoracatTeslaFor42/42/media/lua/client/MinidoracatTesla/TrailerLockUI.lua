-- The Semi trailers' lock (shared TrailerLock.lua), the players' side, MP only: lock and unlock at the back of a trailer
-- (right click and the vehicle radial), the transfers a lock ends, and the loot windows when one near changes.
if not isClient() then return end
require "TimedActions/ISInventoryTransferAction"
require "BodyDragging/corpseStorageCheck"
require "Vehicles/ISUI/ISVehicleMenu"
require "ISUI/ISInventoryPage"
require "ISUI/ISWorldObjectContextMenu"
require "MinidoracatTesla/Net"
require "MinidoracatTesla/TrailerLock"

local T = MinidoracatTesla
local TL, K = T.TrailerLock, T.Keys
local UI = {}
T.TrailerLockUI = UI

-- ---- menus ----
-- the server's T.isAdmin asks the connection too; a client's checkPermissions is always true (LuaManager.java:3075-3084)
local function isAdmin(player)
    local role = player:getRole()
    return role ~= nil and role:hasCapability(Capability.ManipulateVehicle)
end

-- What the menus at the back of `v` show: the text, the state it asks for (nil: nothing to ask), and the code of the
-- reason it is grey. Nothing when he does not stand there, and where there is no lock
function UI.offer(player, v)
    if not TL.applies() or player:getVehicle() or not T.Livery.isTrailer(v) then return nil end
    local part = v:getPartById(TL.BOX)
    if not part or not v:isInArea(part:getArea(), player) then return nil end
    if part:getModData().locked then
        if TL.mayOpen(v, player) then return getText("ContextMenu_MinidoracatTesla_TrailerUnlock"), false end
        if isAdmin(player) then return getText("ContextMenu_MinidoracatTesla_TrailerUnlockAdmin"), false end
        return getText("ContextMenu_MinidoracatTesla_TrailerUnlock"), false, "TRAILER_NO_KEY"
    end
    if TL.claimed(player, v) then return T.denyText("TRAILER_VM") end
    local _, why = TL.keyToLock(player, v)
    return getText("ContextMenu_MinidoracatTesla_TrailerLock"), true, why
end

local function onLock(player, v, lock)
    T.request(player, "trailerLock", { vid = v:getId(), key = v:getKeyId(), lock = lock })
end

-- mouse and controller both end here (ISVehicleMenu.lua:21-54)
local fill = ISVehicleMenu.FillMenuOutsideVehicle
function ISVehicleMenu.FillMenuOutsideVehicle(playerNum, context, vehicle, test)
    fill(playerNum, context, vehicle, test)
    if test then return end
    local player = getSpecificPlayer(playerNum)
    local text, lock, why = UI.offer(player, vehicle)
    if not text then return end
    local option = context:addOption(text, player, onLock, vehicle, lock)
    option.notAvailable = lock == nil or why ~= nil
    if why then
        option.toolTip = ISWorldObjectContextMenu.addToolTip()
        option.toolTip.description = T.denyText(why)
    end
end

-- only the outside radial asks for the towing slices (ISVehicleMenu.lua:356); vanilla's icon for both ways, as its doors
local towing = ISVehicleMenu.doTowingMenu
function ISVehicleMenu.doTowingMenu(player, vehicle, menu)
    towing(player, vehicle, menu)
    local text, lock, why = UI.offer(player, vehicle)
    if not text then return end
    if why then text = text .. "\n" .. T.wrapText(T.denyText(why), 220, UIFont.Medium) end -- HUDRadial.lua LINE_W
    menu:addSlice(text, getTexture("media/ui/vehicles/vehicle_lockdoors.png"),
        lock ~= nil and not why and onLock or nil, player, vehicle, lock)
end

-- ---- goods ----
-- Everything this transfer takes along: small things of one kind go together, the rest of its queue follows
-- (ISInventoryTransferAction.lua checkQueueList)
local function takes(action, key)
    local function with(item) return item == key or key:getContainer():isInside(item) end
    if with(action.item) then return true end
    for _, q in ipairs(action.queueList) do
        for _, item in ipairs(q.items) do if with(item) then return true end end
    end
    return false
end
-- his last key would be locked in with the goods
local function locksKeyIn(action)
    local v = TL.trailerOf(action.destContainer)
    local id = v and TL.keyId(v)
    if not id then return false end
    local keys = action.character:getInventory():getAllEvalArgRecurse(K.fits, id)
    for i = 0, keys:size() - 1 do if not takes(action, keys:get(i)) then return false end end
    return keys:size() > 0
end

-- MP: vanilla asks the box once, before the first item, and never again (ISInventoryTransferAction.lua:44-78); a menu
-- or a queue from before the lock gets here too. Asked every tick and before each next item
local isValid = ISInventoryTransferAction.isValid
function ISInventoryTransferAction:isValid()
    if TL.shut(self.srcContainer, self.character) or TL.shut(self.destContainer, self.character) then return false end
    if self.item and locksKeyIn(self) then
        HaloTextHelper.addBadText(self.character, T.denyText("TRAILER_LAST_KEY"))
        return false
    end
    return isValid(self)
end

-- the corpse menus find boxes by their squares, not by canAccessContainer (corpseStorageCheck.lua:73-88, 171-186)
local access, toolTip = corpseStorageCheck.canPlayerAccessContainer, corpseStorageCheck.getContainerToolTip
local function shutFor(playerNum, container)
    local player = getSpecificPlayer(playerNum)
    return player ~= nil and TL.shut(container, player)
end
function corpseStorageCheck.canPlayerAccessContainer(playerNum, container)
    return not shutFor(playerNum, container) and access(playerNum, container)
end
function corpseStorageCheck.getContainerToolTip(playerNum, container)
    if not shutFor(playerNum, container) then return toolTip(playerNum, container) end
    local tt = ISInventoryPaneContextMenu.addToolTip()
    tt.description = T.denyText("TRAILER_NO_KEY")
    return tt
end

-- ---- server -> client ----
-- { vid, key, locked, lockKey, by }: the part's own data comes later, with the car's next update. Vanilla lists the
-- containers anew only when he walks or turns (ISInventoryPage.lua:499-507)
T.ClientCommands.trailerLock = function(a)
    local v = getVehicleById(a.vid)
    local part = v and v:getKeyId() == a.key and v:getPartById(TL.BOX)
    if not part then return end
    local md = part:getModData()
    md.locked, md.lockKey = a.locked, a.lockKey
    ISInventoryPage.dirtyUI()
    for i = 0, getNumActivePlayers() - 1 do
        local p = getSpecificPlayer(i)
        if p and p:getOnlineID() == a.by then
            HaloTextHelper.addGoodText(p, getText(a.locked and "IGUI_MinidoracatTesla_App_Locked" or "IGUI_MinidoracatTesla_App_Unlocked"))
        end
    end
end

return UI
