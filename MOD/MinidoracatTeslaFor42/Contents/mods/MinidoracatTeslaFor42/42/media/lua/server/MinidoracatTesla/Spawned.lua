-- A Tesla the engine builds (a new spawn, or Pack & Throw putting a packed car back; issue #20): its load handlers
-- (OnSpawnVehicleEnd) run once, on the next tick or on Pack & Throw's restored event, on the car's final keyId and part
-- modData. On the event itself the car still has the spawn's random keyId and blank parts (BaseVehicle.java:818
-- OnSpawnVehicleStart, then createPhysics, then the caller); Pack & Throw writes the saved ones right after
-- (Unpack.spawn -> Snapshot.restore). A car loaded from the save is not deferred: `created` is saved
-- (BaseVehicle.java:2659,2768) and set once the first build is done (:853).
if isClient() then return end
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
local S = {}
T.Spawned = S

-- the load handlers in the order a load from the save runs them (shared Liftgate, then the server files by name):
-- Armor's snapshot before Battery's repay may use it, Charge's relink before Fridge settles on its record; Remote
-- moved last, so the car it remembers is the settled one
local ORDER = {
    { "Liftgate", "onLoad" }, { "Armor", "track" }, { "Battery", "onLoad" }, { "Camp", "onLoad" }, { "Charge", "onLoad" },
    { "Fridge", "onLoad" }, { "Keys", "register" }, { "Powershare", "onLoad" }, { "Sentry", "onLoad" }, { "Thruster", "onLoad" },
    { "Remote", "onLoad" },
}

local ticking = false
local tick

-- run the load handlers for v if it is still waiting; a car removed meanwhile, or not the one its id names, gets none
function S.settle(v)
    if not T.justBuilt[v] then return end
    T.justBuilt[v] = nil
    local id = v:getId()
    if v:isRemovedFromWorld() or id < 0 or getVehicleById(id) ~= v then return end
    -- a truck put back may have fed chargers from its outlet before it was packed: that supply broke meanwhile
    -- (Charging.lua C.supplyEnded), not ran on through the capsule
    local s = T.spec(v)
    if s and (s.powershare or s.bedOutlet) and T.Powershare then pcall(T.Powershare.broke, v) end
    for _, h in ipairs(ORDER) do
        local fn = T[h[1]] and T[h[1]][h[2]]
        if fn then
            local ok, err = pcall(fn, v)
            if not ok then T.log("spawn settle " .. h[1] .. "." .. h[2] .. " failed vid=" .. id .. ": " .. tostring(err)) end
        end
    end
end

-- one tick after: the caller that built the car (addVehicleDebug and what follows it) has returned
-- (removed only when nothing waits: a car built while these settle waits for the next tick on this same hook, never
-- removed and added again inside one OnTick pass, which would skip the hook after it, Event.java:52-62)
function tick()
    local cars = {}
    for v in pairs(T.justBuilt) do cars[#cars + 1] = v end
    for _, v in ipairs(cars) do S.settle(v) end
    for _ in pairs(T.justBuilt) do return end
    Events.OnTick.Remove(tick)
    ticking = false
end

function S.onStart(v)
    if v:isCreated() or not T.isTesla(v) then return end
    T.justBuilt[v] = true
    if not ticking then
        ticking = true
        Events.OnTick.Add(tick)
    end
end
Events.OnSpawnVehicleStart.Add(S.onStart)

-- Pack & Throw (Unpack.spawn): the car's keyId, modData and cargo are back; settle it now, not a tick later
LuaEventManager.AddEvent("OnMinidoracatPackThrowVehicleRestored")
Events.OnMinidoracatPackThrowVehicleRestored.Add(function(v) S.settle(v) end)
