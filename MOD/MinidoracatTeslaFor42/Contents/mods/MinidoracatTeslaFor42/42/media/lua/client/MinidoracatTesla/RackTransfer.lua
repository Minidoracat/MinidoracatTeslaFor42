-- MP: putting something into a rack or a roof basket ends when it is taken off meanwhile (Upgrades.lua A.box). Once
-- started, vanilla's client no longer asks the box (ISInventoryTransferAction.lua:62,87), and the server drops the
-- transfer without a word: the bar would stay full for 10 seconds. SP asks the box every tick itself (:119-121).
-- And sentry: a thing taken off a rack is told to the server, which has no event for it (Sentry.lua rackTake; it knows
-- whether the car is armed and who may, and looks for itself what left).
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
        -- not in its box any more (the other player of a split screen was quicker): vanilla plays the action out and
        -- moves nothing (ISInventoryTransferAction.lua:38-41,632-641)
        local held = item:getContainer() == self.srcContainer
            and quietly(T.Sentry.rackHold, self.character, self.srcContainer, { item })
        local r = transferItem(self, item)
        if held then quietly(T.Sentry.rackCheck, held) end
        return r
    end
    return
end

-- MP: every transfer between boxes goes through these two globals, a batch at a time (ISInventoryTransferAction.lua:313,
-- 456,509,526). The first word goes before the transfer, while the things still lie there; the second after the client
-- let go of it, done, refused, stopped or timed out: whether anything left is for the server to see. A client may have stopped
-- one the server had just done, and a batch that failed halfway has moved its first half (Transaction.java:122-129; the
-- client is not told, it times out). `n` pairs the two: words can come in out of turn (PacketTypes.java: ClientCommand
-- is reliable, not ordered).
local told, batches = {}, {} -- transaction id -> { who = the taker, n = which batch of his }; player num -> his last n
local function tell(player, items, src, dest)
    local part, rack = A.rackOf(src)
    if not part or not items then return end
    local _, to = A.rackOf(dest)
    if to == rack then return end -- from a bag to the rack it lies on, or back
    local ids = {}
    for i, it in ipairs(items) do
        -- vanilla's own look just before it asks (TransactionManager.java:388-394). No: nothing goes out, and with a full
        -- box it tries the next thing each frame (ISInventoryTransferAction.lua:163,526)
        if not isItemTransactionConsistent(it, src, dest, nil, player) then return end
        ids[i] = it:getID()
    end
    local n = (batches[player:getPlayerNum()] or 0) + 1
    batches[player:getPlayerNum()] = n
    T.request(player, "rackTake", { vid = part:getVehicle():getId(), part = part:getId(), ids = ids, n = n })
    return { who = player, n = n }
end
local create, remove = createItemTransaction, removeItemTransaction
function createItemTransaction(character, items, src, dest)
    local batch = quietly(tell, character, items, src, dest)
    local id = create(character, items, src, dest)
    if id ~= 0 then told[id] = batch end -- 0: refused here, nothing was asked for
    return id
end
function removeItemTransaction(id, cancelled)
    local batch = id and told[id]
    -- the server said no: nothing of it moved (ItemTransactionPacket.java:157-173), and what is off the rack by now
    -- somebody else took. One that timed out is off the list, which answers yes to both (TransactionManager.java:362-368)
    local refused = batch and isItemTransactionRejected(id) and not isItemTransactionDone(id)
    remove(id, cancelled)
    if batch then
        told[id] = nil
        quietly(T.request, batch.who, "rackTaken", { n = batch.n, refused = refused })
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
