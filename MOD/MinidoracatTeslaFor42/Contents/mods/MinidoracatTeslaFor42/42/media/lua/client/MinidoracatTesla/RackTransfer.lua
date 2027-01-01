-- MP: putting something into a rack or a roof basket ends when it is taken off meanwhile (Upgrades.lua A.box). Once
-- started, vanilla's client no longer asks the box (ISInventoryTransferAction.lua:62,87), and the server drops the
-- transfer without a word: the bar would stay full for 10 seconds. SP asks the box every tick itself (:119-121).
-- And sentry: a thing taken off an armed car's rack is told to the server, which has no event for it (Sentry.lua
-- rackTake; it decides who may, and looks for itself what left).
require "TimedActions/ISInventoryTransferAction"
require "MinidoracatTesla/Upgrades"

local T = MinidoracatTesla
local A = T.Armor

local function quietly(fn, ...) -- never in the way of vanilla's transfer
    local ok, r = pcall(fn, ...)
    if ok then return r end
    T.log("rack transfer error " .. tostring(r))
end

if not isClient() then -- SP: the server's files are loaded here too
    local transferItem = ISInventoryTransferAction.transferItem
    function ISInventoryTransferAction:transferItem(item)
        local held = quietly(T.Sentry.rackHold, self.character, self.srcContainer, { item })
        local r = transferItem(self, item)
        if held then quietly(T.Sentry.rackCheck, held) end
        return r
    end
    return
end

-- MP: every transfer between boxes goes through these two globals, a batch at a time (ISInventoryTransferAction.lua:313,
-- 456,509,526). The first word goes before the transfer, while the things still lie there; the second after the client
-- let go of it, done, refused, stopped or timed out: whether anything left is for the server to see. A client may have
-- stopped one the server had just done, and a batch refused halfway has moved its first half (Transaction.java:122-129).
local told = {} -- transaction id -> who is taking
local function tell(player, items, src, dest)
    local part, rack = A.rackOf(src)
    if not part or not items then return end
    local _, to = A.rackOf(dest)
    if to == rack then return end -- from a bag to the rack it lies on, or back
    local v = part:getVehicle()
    local pack = T.Battery.part(v)
    if not (pack and pack:getModData().sentry) then return end
    local ids = {}
    for i, it in ipairs(items) do ids[i] = it:getID() end
    T.request(player, "rackTake", { vid = v:getId(), part = part:getId(), ids = ids })
    return player
end
local create, remove = createItemTransaction, removeItemTransaction
function createItemTransaction(character, items, src, dest)
    local who = quietly(tell, character, items, src, dest)
    local id = create(character, items, src, dest)
    if id ~= 0 then told[id] = who end -- 0: refused here, nothing was asked for
    return id
end
function removeItemTransaction(id, cancelled)
    remove(id, cancelled)
    local who = id and told[id]
    if who then
        told[id] = nil
        quietly(T.request, who, "rackTaken", {})
    end
end

local isValid = ISInventoryTransferAction.isValid
function ISInventoryTransferAction:isValid()
    local ok = isValid(self)
    -- dontAdd: the thing has left its box already
    if ok and not self.dontAdd and self.destContainer:getAcceptItemFunction() == A.ACCEPT then
        return self.destContainer:isItemAllowed(self.item)
    end
    return ok
end
