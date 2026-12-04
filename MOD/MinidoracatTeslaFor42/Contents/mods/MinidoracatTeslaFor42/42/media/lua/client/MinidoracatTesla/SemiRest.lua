-- Tesla Semi: a parked Semi that keeps rocking on its wheels gets the sleep vanilla gives every parked car (Workshop
-- cards #167 / #169). Vanilla puts a driverless car's body to sleep once isAtRest has held 1 s (CarController.java:
-- 1023-1039): speed2D under 0.025, |vy| under 0.5, origin within 0.2 floor of its square (BaseVehicle.java:4370-4395).
-- Up to 0.15.0 the Semi rested with its origin 0.578 up, over that height: its body never slept, kept rocking (speed2D
-- up to 0.064) and, motor on, hit whoever stood by it (references/semi.md). The lower centre of mass puts it at 0.434
-- now, and a Semi parked since sleeps on its own. One rocking already does not stop, as vanilla sleeps only a car
-- standing still: a save from before falls 0.146 into it (E2E semi-park-sp inv167-loadB). Vanilla's own sleep call
-- (CarController.java:1036) stops it for good (inv167-loadC).
-- Here: each Semi this machine builds (OnSpawnVehicleEnd, every load, BaseVehicle.java:913) is watched, and once a game
-- minute one awake and at rest by vanilla's test but for its speed (under ROCK; |vy| under 0.5, a square with a floor,
-- origin within 0.2 floor), with nobody driving it, not towed, not hitching and any trailer it tows not moving either,
-- gets that call. Only a machine running the car's physics has it awake: SP, or the MP client it was given to
-- (CarController.java:997-999); the server never runs it (BaseVehicle.java:4182) and does not load this file. Vanilla
-- checks every frame and wakes the car if it is not at rest or a car is driven within 3 tiles (CarController.java:
-- 1004-1008, 1023-1027; a hit or engine force is "not at rest", BaseVehicle.java:4371-4378); sleeping zeroes its speed,
-- so only something still pushing it wakes it. AutoDrive's summon already wakes a car vanilla put to sleep when it
-- stopped (MDAD_Driver.lua Drive.wakePush).
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
local SR = { SCRIPT = "Base.MinidoracatTesla_Semi", ROCK = 0.2, cars = {} } -- cars: id -> true, "slept" once logged
T.SemiRest = SR
local pos, vel = Vector3f.new(), Vector3f.new()

function SR.onSpawn(v)
    if v:getScriptName() == SR.SCRIPT and not SR.cars[v:getId()] then SR.cars[v:getId()] = true end
end
Events.OnSpawnVehicleEnd.Add(SR.onSpawn)

-- true when it put the car to sleep. The origin's height in floors: getWorldPos z (BaseVehicle.java:1894) less the
-- square's floor, as isAtRest's origin.y / 2.44949 - square z (:4387-4391).
function SR.settle(v)
    if not v:isPhysicsActive() or v:isAtRest() or v:getDriver() or v:getVehicleTowedBy() or v:isAttachingTrailer() then
        return false
    end
    local s2, sq, t = v:getSpeed2D(), v:getSquare(), v:getVehicleTowing()
    if s2 >= SR.ROCK or math.abs(v:getLinearVelocity(vel):y()) >= 0.5 or not sq or not sq:hasFloor()
        or v:getWorldPos(0, 0, 0, pos):z() - sq:getZ() > 0.2 or t and t:getSpeed2D() >= SR.ROCK then
        return false
    end
    v:setPhysicsActive(false) -- the trailer it tows too (BaseVehicle.java:4196-4199)
    if SR.cars[v:getId()] ~= "slept" then
        SR.cars[v:getId()] = "slept"
        T.log(string.format("Semi %d parked and rocking (speed %.3f): put to sleep", v:getId(), s2))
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
    if gone then for _, id in ipairs(gone) do SR.cars[id] = nil end end
end
Events.EveryOneMinute.Add(SR.minute)
