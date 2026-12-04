-- Tesla Semi: the backstop for a parked Semi still rocking on its wheels (Workshop cards #167 / #169). Vanilla sleeps a
-- driverless car once isAtRest has held 1 s (CarController.java:1023-1039; speed2D under 0.025, |vy| under 0.5, origin
-- within 0.2 floor of its square, BaseVehicle.java:4370-4395). Up to 0.15.0 a parked Semi never did: it rocked at
-- speed2D 0.064 with its origin 0.578 up and, motor on, hit whoever stood by it. The fix is in its script, a lower
-- centre of mass (rest 0.434) and stoppingMovementForce 0, which fed the rocking (references/semi.md "停車抖動"): a push
-- settles within 1.3 s (E2E fix167-poke2), a save from before falling 0.146 to the new rest height within 8 s
-- (fix167-loadS). Kept should some case still rock: each Semi this machine builds (OnSpawnVehicleEnd, every load,
-- BaseVehicle.java:913) is looked at once a game minute, and one seen rocking (awake, at rest by vanilla's test but for
-- its speed, under ROCK; nobody driving it, not towed, not hitching, any trailer it tows not moving either) and seen
-- rocking again SETTLE_MS or more later gets vanilla's own sleep call (CarController.java:1036). Not at the first look:
-- one still settling would freeze where it is (fix167-loadAB, without the script fix: slept mid-bounce 2.8 cm low).
-- Only a machine running the car's physics has it awake: SP, or the MP client it was given to (CarController.java:
-- 997-999); the server never runs it (BaseVehicle.java:4182) and does not load this file. Vanilla checks every frame
-- and wakes the car if it is not at rest or a car is driven within 3 tiles (CarController.java:1004-1008, 1023-1027;
-- a hit or engine force is "not at rest", BaseVehicle.java:4371-4378); sleeping zeroes its speed, so only something
-- still pushing it wakes it. AutoDrive's summon already wakes a car vanilla put to sleep when it stopped
-- (MDAD_Driver.lua Drive.wakePush).
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
-- cars: id -> 0, or when (getTimestampMs) it was first seen rocking; logged: ids put to sleep once (one log line each).
-- shortcut: wall-clock time, so an SP pause between two looks counts toward SETTLE_MS; at worst a car frozen mid-settle
-- sits a few cm off its rest height until next moved
local SR = { SCRIPT = "Base.MinidoracatTesla_Semi", ROCK = 0.2, SETTLE_MS = 3000, cars = {}, logged = {} }
T.SemiRest = SR
local pos, vel = Vector3f.new(), Vector3f.new()

function SR.onSpawn(v)
    if v:getScriptName() == SR.SCRIPT and not SR.cars[v:getId()] then SR.cars[v:getId()] = 0 end
end
Events.OnSpawnVehicleEnd.Add(SR.onSpawn)

-- The origin's height in floors: getWorldPos z (BaseVehicle.java:1894) less the square's floor, as isAtRest's
-- origin.y / 2.44949 - square z (:4387-4391).
function SR.rocking(v)
    if not v:isPhysicsActive() or v:isAtRest() or v:getDriver() or v:getVehicleTowedBy() or v:isAttachingTrailer() then
        return false
    end
    local sq, t = v:getSquare(), v:getVehicleTowing()
    return v:getSpeed2D() < SR.ROCK and math.abs(v:getLinearVelocity(vel):y()) < 0.5 and sq ~= nil and sq:hasFloor()
        and v:getWorldPos(0, 0, 0, pos):z() - sq:getZ() <= 0.2 and not (t and t:getSpeed2D() >= SR.ROCK)
end

-- true when it put the car to sleep
function SR.settle(v)
    local id, now = v:getId(), getTimestampMs()
    if not SR.rocking(v) then SR.cars[id] = 0; return false end
    if SR.cars[id] == 0 then SR.cars[id] = now; return false end
    if now - SR.cars[id] < SR.SETTLE_MS then return false end
    local s2 = v:getSpeed2D()
    SR.cars[id] = 0
    v:setPhysicsActive(false) -- the trailer it tows too (BaseVehicle.java:4196-4199)
    if not SR.logged[id] then
        SR.logged[id] = true
        T.log(string.format("Semi %d parked and still rocking (speed %.3f): put to sleep", id, s2))
    end
    return true
end

-- a car gone, or its id given to another car, leaves the list (a reload builds it again: OnSpawnVehicleEnd)
function SR.minute()
    local gone
    for id in pairs(SR.cars) do
        local v = getVehicleById(id)
        if v and v:getScriptName() == SR.SCRIPT then
            SR.settle(v)
        else
            gone = gone or {}
            gone[#gone + 1] = id
        end
    end
    if gone then for _, id in ipairs(gone) do SR.cars[id], SR.logged[id] = nil, nil end end
end
Events.EveryOneMinute.Add(SR.minute)
