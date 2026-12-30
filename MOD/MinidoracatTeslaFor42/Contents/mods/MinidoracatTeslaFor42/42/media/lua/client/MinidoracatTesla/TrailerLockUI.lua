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
-- the server's T.isAdmin asks the connection too; a client's checkPermissions is always true (LuaManager.java:3182-3191)
local function isAdmin(player)
    local role = player:getRole()
    return role ~= nil and role:hasCapability(Capability.ManipulateVehicle) and T.primaryLogin(player) ~= nil
end

-- What the menus at the back of `v` show: the text, the state it asks for (nil: nothing to ask), and the code of the
-- reason it is grey. Nothing when he does not stand there, and where there is no lock
function UI.offer(player, v)
    if not TL.applies() or player:getVehicle() or not T.Livery.isTrailer(v) then return nil end
    local part = v:getPartById(TL.BOX)
    -- isInArea leaves his height out (BaseVehicle.java:8335-8348)
    if not part or not v:isInArea(part:getArea(), player) or not T.sameFloor(player, v) then return nil end
    if TL.data(v).locked then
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

-- only the outside radial asks for the towing slices (ISVehicleMenu.lua:356)
local towing = ISVehicleMenu.doTowingMenu
function ISVehicleMenu.doTowingMenu(player, vehicle, menu)
    towing(player, vehicle, menu)
    local text, lock, why = UI.offer(player, vehicle)
    if not text then return end
    text = T.wrapText(text, 220, UIFont.Medium) -- HUDRadial.lua LINE_W
    if why then text = text .. "\n" .. T.wrapText(T.denyText(why), 220, UIFont.Medium) end
    local live = lock ~= nil and not why
    menu:addSlice(text, getTexture("media/textures/MinidoracatTesla/HUD/radial_lock" .. (live and "" or "_off") .. ".png"),
        live and onLock or nil, player, vehicle, lock)
end

-- ---- goods ----
-- his last key would be locked in with the goods: every key he has is `item` itself or in the bag it is
local function locksKeyIn(chr, item, dest)
    local v = TL.trailerOf(dest)
    local id = v and TL.keyId(v)
    if not id then return false end
    local inside = item:IsInventoryContainer() and item:getInventory():getAllEvalArgRecurse(K.fits, id)
    if inside and inside:size() == 0 or not inside and not K.fits(item, id) then return false end
    local keys = chr:getInventory():getAllEvalArgRecurse(K.fits, id)
    for i = 0, keys:size() - 1 do
        local key = keys:get(i)
        if key ~= item and not (inside and inside:contains(key)) then return false end
    end
    return keys:size() > 0
end

-- MP: vanilla asks the box once, before the first item, and never again (ISInventoryTransferAction.lua:44-78); a menu
-- or a queue from before the lock gets here too. Asked every tick and after each item
local isValid = ISInventoryTransferAction.isValid
function ISInventoryTransferAction:isValid()
    if not isValid(self) or TL.shut(self.srcContainer, self.character) or TL.shut(self.destContainer, self.character) then
        return false
    end
    if not locksKeyIn(self.character, self.item, self.destContainer) then return true end
    HaloTextHelper.addBadText(self.character, T.denyText("TRAILER_LAST_KEY"))
    return false
end
-- What one transfer takes over from the queue goes to the server without isValid (start and perform, :306-317, 508-530):
-- nothing for whom the box is shut. A key or a bag stays a transfer of its own, so the above looks at it before it goes;
-- into an unlocked box too, somebody may lock it before its turn
local merge, canMerge = ISInventoryTransferAction.checkQueueList, ISInventoryTransferAction.canMergeAction
function ISInventoryTransferAction:checkQueueList()
    if not TL.shut(self.srcContainer, self.character) and not TL.shut(self.destContainer, self.character) then merge(self) end
end
function ISInventoryTransferAction:canMergeAction(action)
    if not canMerge(self, action) then return false end
    local item = action.item
    return not (item:IsInventoryContainer() or item:getKeyId() ~= -1) or not TL.applies() or not TL.trailerOf(self.destContainer)
end

-- The corpse menus find boxes by their squares, not by canAccessContainer (corpseStorageCheck.lua:60-64, 154-162). To put
-- one in: grey, and why. To take one out: a box not his is left out, the line alone would tell him what is in there
local access, toolTip = corpseStorageCheck.canPlayerAccessContainer, corpseStorageCheck.getContainerToolTip
local function refusal(playerNum, container)
    local player = getSpecificPlayer(playerNum)
    return player and TL.refusal(container, player)
end
function corpseStorageCheck.canPlayerAccessContainer(playerNum, container)
    return not refusal(playerNum, container) and access(playerNum, container)
end
function corpseStorageCheck.getContainerToolTip(playerNum, container)
    local why = refusal(playerNum, container)
    if not why then return toolTip(playerNum, container) end
    local tt = ISInventoryPaneContextMenu.addToolTip()
    tt.description = T.denyText(why)
    return tt
end
local grab = corpseStorageCheck.doContextGrabCorpsesFromContainers
function corpseStorageCheck.doContextGrabCorpsesFromContainers(playerNum, menu, objects)
    local insert = LuaTableUtil.insertUnique
    LuaTableUtil.insertUnique = function(self, list, c)
        return refusal(playerNum, c) and list or insert(self, list, c)
    end
    local ok, err = pcall(grab, playerNum, menu, objects)
    LuaTableUtil.insertUnique = insert
    if not ok then error(err) end
end

-- vanilla lists the containers anew only when he walks or turns (ISInventoryPage.lua:499-507): his last key gone while
-- he stands there (dropped, his phone unpaired), the window would show the goods on, and crafting list them from its
-- other tabs
function UI.check()
    for i = 0, getNumActivePlayers() - 1 do
        local p, page = getSpecificPlayer(i), getPlayerLoot(i)
        for _, tab in ipairs(p and page and page.backpacks or {}) do
            if TL.shut(tab.inventory, p) then return ISInventoryPage.dirtyUI() end
        end
    end
end
Events.EveryOneMinute.Add(UI.check)

-- ---- server -> client ----
-- { vid, key, locked, lockKey, lockSeq, by }
T.ClientCommands.trailerLock = function(a)
    local v = getVehicleById(a.vid)
    if not v or v:getKeyId() ~= a.key or a.lockSeq < (TL.data(v).lockSeq or 0) then return end
    TL.told[a.vid] = a
    ISInventoryPage.dirtyUI()
    for i = 0, getNumActivePlayers() - 1 do
        local p = getSpecificPlayer(i)
        if p and p:getOnlineID() == a.by then
            HaloTextHelper.addGoodText(p, getText(a.locked and "IGUI_MinidoracatTesla_App_Locked" or "IGUI_MinidoracatTesla_App_Unlocked"))
        end
    end
end

return UI
