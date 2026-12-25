-- A Tesla the engine builds (a new spawn, or Pack & Throw putting a packed car back; issue #20): its load handlers
-- (OnSpawnVehicleEnd) run once, on the next tick or on Pack & Throw's restored event, on the car's final keyId and part
-- modData. On the event itself the car still has the spawn's random keyId and blank parts (BaseVehicle.java:818
-- OnSpawnVehicleStart, then createPhysics, then the caller); Pack & Throw writes the saved ones right after
-- (Unpack.spawn -> Snapshot.restore). `created` is saved (BaseVehicle.java:2659,2768) and set once the first build is
-- done (:853): a car that has it at the start comes from the save.
-- Single-player: a car from the save waits too, for its chunk to be in (LoadChunk, IsoChunk.java:3813,4007: the same
-- call; issue #21). One left with the motor, alarm or siren on went on updating out of the world, and right after
-- OnSpawnVehicleEnd it gets that copy's parts (BaseVehicle.java:7988-7990,8180-8196): what a handler wrote on its
-- parts would be lost, while what it took from a generator, placed or sent stays. The MP server keeps no such copy
-- (IsoChunk.java:3273-3276): a car from the save is not deferred there.
if isClient() then return end
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
local S = {}
T.Spawned = S

-- The light parts a player can neither see nor repair (nodisplay, no item) are full after every load (issue #26): the
-- engine rolls their condition once (VehicleParts.java:240-243) and dims the light by it (VehiclePart.java:713-723).
-- Their inits fill them (Truck.lua, CampPower.lua); this is for what comes after the init: a second roll by whoever
-- built the car (addVehicleDebug, story cars), Pack & Throw's saved conditions, and in SP adoptParts (above).
local LIGHTS = { "RoofLight", "BedLight", "CabinLight" }
function S.lights(v)
    for _, id in ipairs(LIGHTS) do
        local p = v:getPartById(id)
        if p and p:getCondition() < 100 then
            p:setCondition(100)
            v:transmitPartCondition(p)
        end
    end
end

-- the load handlers, in an order that keeps what they rely on: the lights filled before Armor's snapshot, that before
-- Battery's repay may use it, Charge's relink before Fridge settles on its record, Remote last so the car it remembers
-- is the settled one
local ORDER = {
    { "Spawned", "lights" },
    { "Liftgate", "onLoad" }, { "Armor", "track" }, { "Battery", "onLoad" }, { "Camp", "onLoad" }, { "Charge", "onLoad" },
    { "Fridge", "onLoad" }, { "Keys", "register" }, { "Powershare", "onLoad" }, { "Sentry", "onLoad" }, { "Thruster", "onLoad" },
    { "Remote", "onLoad" },
}

local ticking = false
local tick

-- run the load handlers for v if it is still waiting; a car removed meanwhile, or not the one its id names, gets none
function S.settle(v)
    local how = T.justBuilt[v]
    if not how then return end
    T.justBuilt[v] = nil
    local id = v:getId()
    if v:isRemovedFromWorld() or id < 0 or getVehicleById(id) ~= v then return end
    -- a truck put back may have fed chargers from its outlet before it was packed: that supply broke meanwhile
    -- (Charging.lua C.supplyEnded), not ran on through the capsule
    local s = T.spec(v)
    if how == "new" and s and (s.powershare or s.bedOutlet) and T.Powershare then pcall(T.Powershare.broke, v) end
    for _, h in ipairs(ORDER) do
        local fn = T[h[1]] and T[h[1]][h[2]]
        if fn then
            local ok, err = pcall(fn, v)
            if not ok then T.log("spawn settle " .. h[1] .. "." .. h[2] .. " failed vid=" .. id .. ": " .. tostring(err)) end
        end
    end
end

-- settle the cars waiting now; how = only those ("load"), nil = all
local function settleAll(how)
    local cars = {}
    for v, h in pairs(T.justBuilt) do
        if how == nil or h == how then cars[#cars + 1] = v end
    end
    for _, v in ipairs(cars) do S.settle(v) end
end

-- one tick after: the caller that built the car (addVehicleDebug and what follows it) has returned
-- (removed only when nothing waits: a car built while these settle waits for the next tick on this same hook, never
-- removed and added again inside one OnTick pass, which would skip the hook after it, Event.java:52-62)
function tick()
    settleAll(nil)
    for _ in pairs(T.justBuilt) do return end
    Events.OnTick.Remove(tick)
    ticking = false
end

function S.onStart(v)
    if T.justBuilt[v] or not T.isTesla(v) then return end -- waiting already: a rebuild (scriptReloaded) keeps "new"
    local how = v:isCreated() and "load" or "new"
    if how == "load" and isServer() then return end
    T.justBuilt[v] = how
    if not ticking then
        ticking = true
        Events.OnTick.Add(tick)
    end
end
Events.OnSpawnVehicleStart.Add(S.onStart)
if not isServer() then Events.LoadChunk.Add(function() settleAll("load") end) end

-- Pack & Throw (Unpack.spawn): the car's keyId, modData and cargo are back; settle it now, not a tick later
LuaEventManager.AddEvent("OnMinidoracatPackThrowVehicleRestored")
Events.OnMinidoracatPackThrowVehicleRestored.Add(function(v) S.settle(v) end)
