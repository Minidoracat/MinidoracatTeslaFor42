-- client/SemiRest.lua: a parked Semi rocking on its wheels (awake, not at rest only for its speed) gets vanilla's sleep
-- call once a game minute; a Semi driven, towed, hitching, moving fast, still above its rest height, asleep or already
-- at rest by vanilla's test, any other car, and a Semi gone are left alone. That the call keeps it asleep in game is
-- E2E semi-park-sp (pokes, existing=1).
local H = H
local check = H.check
local saved = { Vector3f = Vector3f }
Vector3f = { new = function()
    local v = { _z = 0 }
    function v:z() return self._z end
    return v
end }
H.require("MinidoracatTesla/SemiRest")
local T = MinidoracatTesla
local SR = T.SemiRest

-- a car as the physics leaves it: rocking = awake, not at rest, speed2D 0.064, origin 0.434 up (0.177 floor)
local function car(script, o)
    local v = H.vehicle({ script = script })
    v.active, v.rest, v.s2, v.h, v.sleeps = true, false, 0.064, 0.434 / 2.44949, 0
    for k, val in pairs(o or {}) do v[k] = val end
    function v:isPhysicsActive() return self.active end
    function v:isAtRest() return self.rest end
    function v:getSpeed2D() return self.s2 end
    function v:isAttachingTrailer() return self.attaching == true end
    function v:getWorldPos(_, _, _, out) out._z = self.z + self.h; return out end
    function v:setPhysicsActive(on)
        if not on then self.sleeps = self.sleeps + 1 end
        self.active = on
    end
    SR.onSpawn(v)
    return v
end

H.section("semi rest: a parked Semi rocking goes to sleep")
local logs = #H.logLines
local semi = car(SR.SCRIPT)
SR.minute()
check(semi.sleeps == 1 and not semi.active, "rocking with nobody in it: vanilla's sleep call, once")
check(#H.logLines == logs + 1 and H.logLines[#H.logLines]:find("Semi " .. semi:getId(), 1, true) ~= nil,
    "one log line naming the car")
semi.active = true -- woken again (bumped) and rocking
SR.minute()
check(semi.sleeps == 2 and #H.logLines == logs + 1, "rocking again a minute later: asleep again, no second log line")
SR.minute()
check(semi.sleeps == 2, "asleep: no call")
local up = car(SR.SCRIPT, { z = 1 })
SR.minute()
check(up.sleeps == 1, "parked on the floor above: its height counted from that floor")

H.section("semi rest: left to vanilla")
local function untouched(o, label)
    local v = car(SR.SCRIPT, o)
    SR.minute()
    check(v.sleeps == 0 and v.active, label)
end
untouched({ driver = H.player({ name = "driver" }) }, "someone at the wheel")
untouched({ towedBy = H.vehicle({ script = "Base.PickUpTruck" }) }, "towed by another car")
untouched({ attaching = true }, "hitching a trailer")
untouched({ s2 = 0.2 }, "moving at 0.2 tiles/s or faster")
untouched({ h = 0.578 / 2.44949 }, "still at the height a save from before had (falling)")
untouched({ rest = true }, "at rest by vanilla's own test: vanilla sleeps it")
local my = car("Base.MinidoracatTesla_ModelY")
local trailer = car("Base.MinidoracatTesla_SemiTrailer")
SR.minute()
check(my.sleeps == 0 and trailer.sleeps == 0, "a Model Y or the Semi's trailer rocking: not watched")

H.section("semi rest: cars gone")
local gone = car(SR.SCRIPT)
H.removeVehicle(gone)
SR.minute()
check(gone.sleeps == 0 and SR.cars[gone:getId()] == nil, "a Semi unloaded leaves the list")
H.addVehicle(gone)
SR.minute()
check(gone.sleeps == 0, "loaded again under the same id: not watched until it is built (OnSpawnVehicleEnd)")
SR.onSpawn(gone)
SR.minute()
check(gone.sleeps == 1, "built again: watched")
local other = car(SR.SCRIPT)
other.script = "Base.PickUpTruck" -- its id given to another car
SR.minute()
check(other.sleeps == 0 and SR.cars[other:getId()] == nil, "an id now on another car: dropped")

-- the cars here stay out of the later tests' minute
SR.cars = {}
Vector3f = saved.Vector3f
