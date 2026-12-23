-- MP: putting something into a rack or a roof basket ends when it is taken off meanwhile (Upgrades.lua A.box). Once
-- started, vanilla's client no longer asks the box (ISInventoryTransferAction.lua:62,87), and the server drops the
-- transfer without a word: the bar would stay full for 10 seconds. SP asks the box every tick itself (:119-121).
if not isClient() then return end
require "TimedActions/ISInventoryTransferAction"
require "MinidoracatTesla/Upgrades"

local A = MinidoracatTesla.Armor
local isValid = ISInventoryTransferAction.isValid
function ISInventoryTransferAction:isValid()
    local ok = isValid(self)
    -- dontAdd: the thing has left its box already
    if ok and not self.dontAdd and self.destContainer:getAcceptItemFunction() == A.ACCEPT then
        return self.destContainer:isItemAllowed(self.item)
    end
    return ok
end
