-- MP: putting something into a rack or a roof basket ends when it is taken off meanwhile (Upgrades.lua A.box). Once
-- started, vanilla's client no longer asks the box (ISInventoryTransferAction.lua:62,87), and the server drops the
-- transfer without a word: the bar would stay full for 10 seconds. SP asks the box every tick itself (:119-121).
-- And sentry: a thing taken off an armed car's rack is told to the server, which has no event for it (Sentry.lua
-- rackTake; it decides who may).
require "TimedActions/ISInventoryTransferAction"
require "MinidoracatTesla/Upgrades"

local T = MinidoracatTesla
local A = T.Armor
local told = {} -- player number and car id -> ms of the last word: one a second, a full rack is dozens of transfers

local function taken(action)
    local part, rack = A.rackOf(action.srcContainer)
    if not part then return end
    local _, to = A.rackOf(action.destContainer)
    if to == rack then return end -- from a bag to the rack it lies on, or back
    local v = part:getVehicle()
    local pack = T.Battery.part(v)
    if not (pack and pack:getModData().sentry) then return end
    local key, t = action.character:getPlayerNum() .. ":" .. v:getId(), getTimestampMs()
    if told[key] and t >= told[key] and t - told[key] < 1000 then return end
    told[key] = t
    T.request(action.character, "rackTake", { vid = v:getId(), part = part:getId() })
end
local function tell(action)
    local ok, err = pcall(taken, action) -- never in the way of vanilla's transfer
    if not ok then T.log("rackTake error " .. tostring(err)) end
end

if not isClient() then
    local transferItem = ISInventoryTransferAction.transferItem
    function ISInventoryTransferAction:transferItem(item)
        local src = self.srcContainer
        local had = A.rackOf(src) and src:contains(item)
        local r = transferItem(self, item)
        if had and not src:contains(item) then tell(self) end
        return r
    end
    return
end

-- MP: perform runs for a transfer that never was, too (nothing to move: id 0), and a removed id reads as done and as
-- rejected at once (TransactionManager.java:362-367). Vanilla forgets the id in both (:448-458,477-512)
for _, name in ipairs({ "perform", "stop" }) do
    local orig = ISInventoryTransferAction[name]
    ISInventoryTransferAction[name] = function(self)
        local id = self.transactionId
        if id and id ~= 0 and isItemTransactionDone(id) and not isItemTransactionRejected(id) then tell(self) end
        return orig(self)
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
