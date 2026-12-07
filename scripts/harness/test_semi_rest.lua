-- client/SemiRest.lua: a parked Semi seen rocking on its wheels (awake, not at rest only for its speed) at a game
-- minute's look and again SETTLE_MS or more later, where it was, gets vanilla's sleep call; one rocking at one look
-- only (still settling), moved, built again or the clock set back in between waits again; a Semi driven, towed,
-- hitching, being summoned, run by another machine (MP), moving fast, bouncing, with no floor under it, still above
-- its rest height, towing a trailer still moving, asleep or already at rest by vanilla's test, any other car, and a
-- Semi gone are left alone. That the call keeps it asleep in game is E2E semi-park-sp (pokes, existing=1).
local H = H
local check = H.check
local saved = { Vector3f = Vector3f }
Vector3f = { new = function()
    local v = { _y = 0, _z = 0 }
    function v:y() return self._y end
    function v:z() return self._z end
    return v
end }
H.require("MinidoracatTesla/SemiRest")
local T = MinidoracatTesla
local SR = T.SemiRest

-- a car as the physics leaves it: rocking = awake, not at rest, speed2D 0.064, |vy| 0.1, origin 0.434 up (0.177 floor)
local function car(script, o)
    local v = H.vehicle({ script = script })
    v.active, v.rest, v.s2, v.vy, v.h, v.sleeps = true, false, 0.064, 0.1, 0.434 / 2.44949, 0
    for k, val in pairs(o or {}) do v[k] = val end
    function v:isPhysicsActive() return self.active end
    function v:isAtRest() return self.rest end
    function v:getSpeed2D() return self.s2 end
    function v:isAttachingTrailer() return self.attaching == true end
    function v:getVehicleTowing() return self.towing end
    function v:isLocalPhysicSim() return self.lsim ~= false end
    function v:getLinearVelocity(out) out._y = self.vy; return out end
    function v:getSquare()
        if self.noSquare then return nil end
        local car = self
        return { getZ = function() return car.z or 0 end, hasFloor = function() return car.floor ~= false end }
    end
    function v:getWorldPos(_, _, _, out) out._z = self.z + self.h; return out end
    function v:setPhysicsActive(on)
        if not on then self.sleeps = self.sleeps + 1 end
        self.active = on
    end
    SR.onSpawn(v)
    return v
end

-- two looks SETTLE_MS apart
local function twice()
    SR.minute()
    H.advanceMs(SR.SETTLE_MS)
    SR.minute()
end
-- two looks SETTLE_MS apart with fn between them
local function across(fn)
    SR.minute()
    H.advanceMs(SR.SETTLE_MS)
    fn()
    SR.minute()
end

H.section("semi rest: a Semi still rocking a while after it was first seen goes to sleep")
local logs = #H.logLines
local semi = car(SR.SCRIPT)
SR.minute()
check(semi.sleeps == 0 and semi.active, "rocking at the first look: no call yet (it may still be settling)")
H.advanceMs(SR.SETTLE_MS - 1)
SR.minute()
check(semi.sleeps == 0, "rocking again under SETTLE_MS later: no call yet")
H.advanceMs(1)
SR.minute()
check(semi.sleeps == 1 and not semi.active, "still rocking SETTLE_MS after the first look: vanilla's sleep call")
check(#H.logLines == logs + 1 and H.logLines[#H.logLines]:find("Semi " .. semi:getId(), 1, true) ~= nil,
    "one log line naming the car")
semi.active = true -- woken again (bumped) and rocking
SR.minute()
check(semi.sleeps == 1, "woken and rocking again: the wait starts again")
H.advanceMs(SR.SETTLE_MS)
SR.minute()
check(semi.sleeps == 2 and #H.logLines == logs + 1, "still rocking SETTLE_MS on: asleep again, no second log line")
SR.minute()
check(semi.sleeps == 2, "asleep: no call")
local settled = car(SR.SCRIPT)
SR.minute()
settled.rest = true -- settled on its own before the next look
SR.minute()
settled.rest = false -- rocking again at the one after
H.advanceMs(SR.SETTLE_MS)
SR.minute()
check(settled.sleeps == 0, "rocking, at rest, rocking again: no call (the wait starts again)")
local up = car(SR.SCRIPT, { z = 1 })
twice()
check(up.sleeps == 1, "parked on the floor above: its height counted from that floor")
local hauling = car(SR.SCRIPT, { towing = { getSpeed2D = function() return 0.05 end } })
twice()
check(hauling.sleeps == 1, "towing a trailer that is barely moving: asleep (the trailer with it)")
local moved = car(SR.SCRIPT)
across(function() moved.x = moved.x + 1 end) -- driven off and parked again a tile on between two looks
check(moved.sleeps == 0, "a tile from where it was first seen rocking: the wait starts again")
H.advanceMs(SR.SETTLE_MS)
SR.minute()
check(moved.sleeps == 1, "still rocking there SETTLE_MS on: asleep")
local back = car(SR.SCRIPT)
across(function() H.advanceMs(-60000) end) -- the computer's clock set back a minute
check(back.sleeps == 0, "the clock set back between two looks: the wait starts again from then")
H.advanceMs(SR.SETTLE_MS)
SR.minute()
check(back.sleeps == 1, "SETTLE_MS after that: asleep")
local rebuilt = car(SR.SCRIPT)
across(function() SR.onSpawn(rebuilt) end) -- unloaded and loaded again within the minute: a new body
check(rebuilt.sleeps == 0, "built again since the first look: the wait starts again")

H.section("semi rest: left to vanilla")
local function untouched(o, label)
    local v = car(SR.SCRIPT, o)
    twice()
    check(v.sleeps == 0 and v.active, label)
end
untouched({ driver = H.player({ name = "driver" }) }, "someone at the wheel")
untouched({ towedBy = H.vehicle({ script = "Base.PickUpTruck" }) }, "towed by another car")
untouched({ attaching = true }, "hitching a trailer")
untouched({ s2 = 0.2 }, "moving at 0.2 tiles/s or faster")
untouched({ vy = -0.5 }, "falling or bouncing at 0.5 vertically")
untouched({ floor = false }, "no floor under it: vanilla never rests it either")
untouched({ noSquare = true }, "no square (a car built for the meta grid, VehiclesDB2.java:584)")
untouched({ h = 0.578 / 2.44949 }, "still at the height a save from before had (falling)")
untouched({ towing = { getSpeed2D = function() return 0.3 end } }, "towing a trailer still rolling")
untouched({ rest = true }, "at rest by vanilla's own test: vanilla sleeps it")
H.side(true, false)
untouched({ lsim = false }, "an MP client the car's physics is not given to (vanilla sleeps it there)")
local given = car(SR.SCRIPT)
twice()
check(given.sleeps == 1, "the MP client running the car's physics: asleep")
H.side(false, true)
local summon = { phase = "driving" }
MinidoracatAutoDriveAPI = { summonState = function(pn) return pn == 1 and summon or nil end }
local called = car(SR.SCRIPT)
summon.vid = called:getId()
twice()
check(called.sleeps == 0, "AutoDrive summoning it from this machine (split-screen player 2): left alone")
summon.phase = "ended"
twice()
check(called.sleeps == 1, "that summon over: watched again")
MinidoracatAutoDriveAPI = nil
local my = car("Base.MinidoracatTesla_ModelY")
local trailer = car("Base.MinidoracatTesla_SemiTrailer")
twice()
check(my.sleeps == 0 and trailer.sleeps == 0, "a Model Y or the Semi's trailer rocking: not watched")

H.section("semi rest: cars gone")
local gone = car(SR.SCRIPT)
H.removeVehicle(gone)
SR.minute()
check(gone.sleeps == 0 and SR.cars[gone:getId()] == nil, "a Semi unloaded leaves the list")
H.removeVehicle(semi)
SR.minute()
check(SR.logged[semi:getId()] == nil, "one put to sleep and unloaded: its one log line can come again once rebuilt")
H.addVehicle(gone)
twice()
check(gone.sleeps == 0, "loaded again under the same id: not watched until it is built (OnSpawnVehicleEnd)")
SR.onSpawn(gone)
twice()
check(gone.sleeps == 1, "built again: watched")
local other = car(SR.SCRIPT)
other.script = "Base.PickUpTruck" -- its id given to another car
SR.minute()
check(other.sleeps == 0 and SR.cars[other:getId()] == nil, "an id now on another car: dropped")
local LRED = "Base.TestLivRest_Semi_Red"
check(T.Livery.add({ api = 1, id = "TestLivRest_Semi_Red", base = "MinidoracatTesla_Semi", uv = 1,
    colors = { { h = 0, s = 0.8, v = 0.6 } } }), "fixture: a Semi livery")
local red = car(LRED)
twice()
check(red.sleeps == 1, "a livery of the Semi (the same body under another id) rocking: put to sleep too")
H.removeVehicle(red)
SR.minute()
T.Specs[LRED], T.CarPartNames[LRED], T.Livery.byId[LRED] = nil, nil, nil

H.section("semi rest: the script keeps the front wheels' parked brake off")
check(H.scriptValue("vehicles/MinidoracatTesla_Semi.txt", "stoppingMovementForce") == 0,
    "Semi stoppingMovementForce 0: at 1 a parked Semi rocks after every push (E2E fix167-poke1)")

-- the cars here stay out of the later tests' minute
SR.cars, SR.logged = {}, {}
Vector3f = saved.Vector3f
