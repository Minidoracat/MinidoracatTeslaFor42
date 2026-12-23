-- Model X's hitch rack (part TeslaHitchRack, references/upgrades.md): the look and the box are the roof racks'
-- (Upgrades.lua T.RoofRack). Here, what the tow hitch adds: the tray sits on the rear hitch, so the car has the rack or
-- something towed there, never both. Its front hitch (`trailerfront`, the car being towed forwards) is free.
-- client/MinidoracatTesla/HitchRackUI.lua has where a player stands.
require "MinidoracatTesla/Upgrades"

local T = MinidoracatTesla
local H = {}
T.HitchRack = H
T.InstallTest = T.InstallTest or {}

function H.fitted(vehicle)
    local p = vehicle and vehicle:getPartById("TeslaHitchRack")
    return p ~= nil and p:getInventoryItem() ~= nil
end

local function rear(attachment) return attachment ~= "trailerfront" end
-- is a vehicle on this car's rear hitch, whichever of the two tows? getTowAttachmentSelf is each one's own hitch
-- (BaseVehicle.java setVehicleTowing, setVehicleTowedBy)
local function hitched(vehicle)
    return (vehicle:getVehicleTowing() or vehicle:getVehicleTowedBy()) ~= nil and rear(vehicle:getTowAttachmentSelf())
end
-- ...or will be: a saved pair whose other half is not loaded (yet); the engine hitches the two later by itself, asking
-- Java only. The car that was towed has no hitch saved (nil): either counts. One whose partner is gone waits for ever
-- (BaseVehicle.java:3295-3300), but that car cannot be driven either (CarController.java:997-1001).
function H.towing(vehicle)
    return hitched(vehicle) or vehicle:isWaitingToReattachTowingPartner() and rear(vehicle:getTowAttachmentSelf())
end
function H.blocks(a, b, attachmentA, attachmentB)
    return H.fitted(a) and rear(attachmentA) or H.fitted(b) and rear(attachmentB)
end

-- fitting it: vanilla's test (grey in the menu when false), an admin's cheat too; Armor.lua's installRefusal asks again
-- when the work is done
function T.InstallTest.HitchRack(vehicle, part, chr)
    return not H.towing(vehicle) and Vehicles.InstallTest.Default(vehicle, part, chr)
end

-- every load and an admin repair, which fits every empty slot (VehiclePart.java:955-972): on a car that tows, off again.
-- On a load nothing is hitched yet, and a car waiting for its partner keeps the rack: it may be towed by the front one.
function T.Init.HitchRack(vehicle, part)
    if not isClient() and part:getInventoryItem() and hitched(vehicle) then
        part:setInventoryItem(nil)
        vehicle:transmitPartItem(part)
    end
    T.Init.RoofRack(vehicle, part)
end

-- Towing asks canAttachTrailer first (vanilla's slices: ISVehicleTrailerUtils.lua:10, for either car), then the server
-- (SP: this machine) hitches with addPointConstraint (VehicleCommands.lua:341); positionTrailer moves the trailer
-- before it calls that inside Java. Another MOD's towing goes through the same three. Wrapped in the class's method
-- table (as SemiSpawn.lua's zone index), so for Lua callers only: the engine's own re-hitching of a pair on load calls
-- Java's. The arguments go on as they came (Kahlua picks the overload by their number). Wrapped once: a reload of this
-- file changes H.REFUSE only, so what another MOD has wrapped round it since stays.
H.REFUSE = {}
local MARK = "MinidoracatTesla_HitchRack_"
local function wrap(name, refuse)
    H.REFUSE[name] = refuse
    local mt = BaseVehicle and __classmetatables and __classmetatables[BaseVehicle.class]
    local methods = mt and mt.__index
    local orig = methods and methods[name]
    if not orig then return T.log("hitch rack: no " .. name) end
    if rawget(methods, MARK .. name) then return end
    rawset(methods, MARK .. name, true)
    methods[name] = function(self, ...)
        if MinidoracatTesla.HitchRack.REFUSE[name](self, ...) then return false end
        return orig(self, ...)
    end
end
wrap("canAttachTrailer", function(self, other, a, b) return H.blocks(self, other, a, b) end)
if not isClient() then -- a client only repeats what the server has hitched (TowLink.lua)
    wrap("addPointConstraint", function(self, _, other, a, b) return H.blocks(self, other, a, b) end)
    wrap("positionTrailer", function(self, trailer) return H.blocks(self, trailer, "trailer", "trailer") end)
end
