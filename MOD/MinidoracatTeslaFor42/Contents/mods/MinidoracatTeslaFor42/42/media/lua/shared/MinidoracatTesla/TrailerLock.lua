-- The Semi trailers' lock (issue #27), MP only: a locked box is open to whoever carries the key, a key card or a paired
-- phone of the Semi it was locked behind, wherever that Semi is by now; to anyone else it is not there. On the box's
-- part modData, which only the server sends (BaseVehicle.java:8264-8271) and the car saves: locked = true or nil,
-- lockKey = that Semi's key id, kept when unlocked so the same key locks it again, lockSeq = the number of the last
-- change. A trailer without them is unlocked.
-- Vanilla asks a part's test when it lists the containers near, for heavy things on the client, and for crafting on the
-- server too (BaseCraftingLogic.java:767-776). Everything after that is asked here and in client TrailerLockUI.lua.
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Keys"
require "MinidoracatTesla/Livery"
require "TimedActions/ISGrabCorpseItem"
require "TimedActions/ISEquipHeavyItem"
require "TimedActions/ISDropCorpseIntoContainer"
require "Entity/TimedActions/ISItemSlotAddAction"

local T = MinidoracatTesla
local K = T.Keys
local TL = {}
T.TrailerLock = TL
TL.BOX = "SemiTrailerCargo"
TL.TRACTOR = "Base.MinidoracatTesla_Semi"

function TL.applies()
    return (isClient() or isServer()) and not (SandboxVars and SandboxVars.VehicleEasyUse)
end

-- clients: the server's last word by trailer (its id; key: another car may have that id by now), client
-- TrailerLockUI.lua. It comes before the part's data or after newer data, neither is ordered: the higher lockSeq counts
TL.told = {}
function TL.data(v)
    local part = v:getPartById(TL.BOX)
    if not part then return {} end
    local md, told = part:getModData(), TL.told[v:getId()]
    return told and told.key == v:getKeyId() and told.lockSeq > (md.lockSeq or 0) and told or md
end

-- the key id trailer `v` asks for now; nil: open to all
function TL.keyId(v)
    local d = TL.applies() and TL.data(v)
    return d and d.locked and d.lockKey or nil
end
function TL.mayOpen(v, chr)
    local id = TL.keyId(v)
    return id == nil or K.carries(chr, id)
end

-- the key id `player` locks it with: the Semi's it is hitched to, else the one it was locked with before, whichever he
-- carries the key of; or nil and the reason
function TL.keyToLock(player, v)
    local semi, old = v:getVehicleTowedBy(), TL.data(v).lockKey
    if semi and T.Livery.baseOf(semi) == TL.TRACTOR then
        if K.carries(player, semi:getKeyId()) then return semi:getKeyId() end
    elseif not old then
        return nil, "TRAILER_HITCH"
    end
    if old and K.carries(player, old) then return old end
    return nil, "TRAILER_NO_KEY"
end

-- VehicleManager has it on record: only its CARGO right counts then (its own guard, around canAccessContainer), and no
-- lock is put on. One from before stays until unlocked: anybody may claim a trailer that has no owner
function TL.claimed(player, v)
    local api = MinidoracatVehicleManagerAPI
    if not (api and api.canUse) then return false end
    local _, why = T.authorized(player, v, "CARGO", true)
    return why ~= "UNCLAIMED"
end

function T.ContainerAccess.SemiCargo(vehicle, part, chr)
    return Vehicles.ContainerAccess.TruckBedOpen(vehicle, part, chr) and TL.mayOpen(vehicle, chr)
end

-- the trailer whose box this container is, or lies in, a bag in a bag too
function TL.trailerOf(container)
    local c = container and (container:getOutermostContainer() or container)
    local part = c and c:getVehiclePart()
    return part and part:getId() == TL.BOX and part:getVehicle() or nil
end
function TL.shut(container, chr)
    local v = TL.trailerOf(container)
    return v ~= nil and not TL.mayOpen(v, chr)
end

-- why `chr` may not have what is in there, or put anything in: the lock, or VehicleManager; nil: he may. doing: the deed
-- itself, VehicleManager writes a refusal or an admin's bypass down then
function TL.refusal(container, chr, ...)
    local doing = ...
    local v = TL.trailerOf(container)
    if not v then return nil end
    if not TL.mayOpen(v, chr) then return "TRAILER_NO_KEY" end
    return T.vmRefusal(chr, v, { "CARGO" }, not doing) and "TRAILER_VM" or nil
end

-- Corpses, heavy things and what a crafting station's slot takes straight from the box move in the server's complete(),
-- which asks neither (isValid runs on the client only, NetTimedAction.java) and first puts down what he carries. False
-- there ends the client's action too
local function guard(cls, container)
    for _, name in ipairs({ "isValid", "complete" }) do
        local orig = cls[name]
        cls[name] = function(self)
            return not TL.refusal(container(self), self.character, name == "complete") and orig(self)
        end
    end
end
local function ofItem(action) return action.item and action.item:getContainer() end
guard(ISGrabCorpseItem, ofItem)
guard(ISEquipHeavyItem, ofItem)
guard(ISItemSlotAddAction, ofItem)
guard(ISDropCorpseIntoContainer, function(action) return action.targetContainer end)
