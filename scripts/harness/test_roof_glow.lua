-- The ring of ground light a Cybertruck's roof lights put around it (client/MinidoracatTesla/RoofGlow.lua): one light
-- per lit truck on its own tile, replaced only on a tile change, gone with the switch, the car or its part, and no
-- per-frame handler without a Cybertruck. How the light looks and what the engine keeps is E2E roof-glow-*.
local check = H.check
local T = MinidoracatTesla
local saved = { getCell = getCell, ISSmashWindow = ISSmashWindow }
ISSmashWindow = { isValid = function() end, start = function() end, complete = function() end } -- Truck.lua wraps these in place
H.stub("TimedActions/ISSmashWindow")

H.section("roof glow")
local ends = H.count("OnSpawnVehicleEnd")
H.require("MinidoracatTesla/RoofGlow")
check(H.count("OnSpawnVehicleEnd") > ends, "hooked on OnSpawnVehicleEnd (every load, SP and MP client)")
local G = T.RoofGlow
local TICK = "OnTickEvenPaused"

-- the engine's lights: removeLamppost only marks one, the next light check takes it out (IsoCell.java:1211-1248)
local lamps, adds, removes = {}, 0, 0
local cell = {}
function cell:addLamppost(x, y, z, r, g, b, rad)
    adds = adds + 1
    local l = { x = x, y = y, z = z, r = r, g = g, b = b, rad = rad, life = -1 }
    lamps[#lamps + 1] = l
    return l
end
function cell:removeLamppost(l) removes = removes + 1; l.life = 0 end
function getCell() return cell end
local street = cell:addLamppost(200, 300, 0, 1, 1, 1, 8) -- someone else's, on the truck's first tile
adds = 0
local function frame()
    H.fire(TICK)
    for i = #lamps, 1, -1 do if lamps[i].life == 0 then table.remove(lamps, i) end end
end
local function at(x, y, z)
    local n = 0
    for _, l in ipairs(lamps) do
        if l ~= street and l.x == x and l.y == y and l.z == z and l.rad == 10 and l.r == 0.6 and l.g == 0.6 and l.b == 0.6 then n = n + 1 end
    end
    return n
end
local function ours() return #lamps - 1 end

local function lamp(on) return { getLight = function() return { getActive = function() return on end } end } end
local function car(script, x, y, z)
    local v = H.vehicle({ script = script, x = x, y = y, z = z })
    v.parts.RoofLight = lamp(false)
    function v:isRemovedFromWorld() return self.removed == true end
    function v:getSquare()
        if self.noSquare then return nil end
        local sx, sy, sz = math.floor(self.x), math.floor(self.y), math.floor(self.z)
        return { getX = function() return sx end, getY = function() return sy end, getZ = function() return sz end }
    end
    return v
end
local function truck(x, y, z) return car("Base.MinidoracatTesla_Cybertruck", x, y, z) end
local function spawn(v) G.onSpawn(v); return v end -- not H.fire: other files' handlers want more of a car
local function unload(v) v.removed = true; frame(); H.removeVehicle(v) end

H.side(true, false)
local base = H.count(TICK)
spawn(car("Base.CarNormal", 200.5, 300.5, 0))
local modely = car("Base.MinidoracatTesla_ModelY", 200.5, 300.5, 0)
modely.parts.RoofLight = nil
spawn(modely)
check(H.count(TICK) == base and #G.cars == 0, "another mod's car with a RoofLight part, a Tesla without one: no per-frame handler")

local a = spawn(truck(200.5, 300.5, 0))
check(H.count(TICK) == base + 1, "a Cybertruck loaded: one handler")
frame()
check(ours() == 0 and adds == 0, "roof lights off: no light")
a.parts.RoofLight = lamp(true)
frame()
check(ours() == 1 and at(200, 300, 0) == 1, "on: one light, radius 10, on the truck's tile")
a.x, a.y = 200.9, 300.1
a.running = true
frame()
a.running = false
spawn(a) -- scriptReloaded on the same car
for _ = 1, 5 do frame() end
check(adds == 1 and removes == 0 and #G.cars == 1 and H.count(TICK) == base + 1,
    "same tile, engine off, the spawn event again on the same car: the same light, still one handler")

a.x = 201.0
frame()
check(at(201, 300, 0) == 1 and ours() == 1, "a tile in x: moved, the old one gone")
a.y = 299.99
frame()
check(at(201, 299, 0) == 1 and ours() == 1, "a tile in y")
a.z = 1
frame()
check(at(201, 299, 1) == 1 and ours() == 1, "a floor up")
a.x, a.y, a.z = 240.5, 280.5, 0
frame()
check(at(240, 280, 0) == 1 and ours() == 1 and adds == 5 and removes == 4, "several tiles and a floor in one frame: one move")
check(street.life == -1, "a street light on the truck's tile was left alone")

a.noSquare = true
frame()
check(ours() == 0 and #G.cars == 1, "its tile not loaded (the engine drops a light out there): off, the truck still followed")
a.noSquare = nil
frame()
check(at(240, 280, 0) == 1 and ours() == 1, "the same tile back: lit again")
a.parts.RoofLight = lamp(false)
frame()
check(ours() == 0 and #G.cars == 1, "switched off (the part swapped, as SP does after the event): dark")
a.parts.RoofLight = { getLight = function() return nil end }
frame()
check(#G.cars == 1, "the part without its light yet: still followed")
a.parts.RoofLight = lamp(true)
frame()

local b = spawn(truck(260.5, 300.5, 0))
b.parts.RoofLight = lamp(true)
frame()
check(ours() == 2 and at(260, 300, 0) == 1 and H.count(TICK) == base + 1, "two trucks: a light each, one handler")
unload(a)
check(ours() == 1 and at(240, 280, 0) == 0 and #G.cars == 1, "one unloaded while lit: its light gone, the other's stays")
a.removed = nil
H.addVehicle(a)
spawn(a)
frame()
check(ours() == 2 and at(240, 280, 0) == 1, "loaded again: lit again")

a.parts.RoofLight = nil
frame()
check(ours() == 1 and #G.cars == 1, "burnt out (the part is gone): light and record gone")
-- the server deleted b with the local player aboard: never marked removed, only its id freed, then given to a new car
H.removeVehicle(b)
frame()
check(ours() == 0 and #G.cars == 0 and H.count(TICK) == base, "id freed without a removal: light gone, no Cybertruck left, handler gone")
b = spawn(truck(260.5, 300.5, 0))
b.parts.RoofLight = lamp(true)
frame()
local van = H.vehicle({ script = "Base.CarNormal", id = b.id, x = 260.5, y = 300.5 })
frame()
check(getVehicleById(b.id) == van and ours() == 0 and H.count(TICK) == base, "id reused by another car: the truck's light gone")

-- an MP client gets the event before the car is in its id map (VehicleFullUpdatePacket.java:81-94)
local c = truck(270.5, 300.5, 0)
c.parts.RoofLight = lamp(true)
H.removeVehicle(c)
spawn(c)
H.addVehicle(c)
frame()
check(at(270, 300, 0) == 1, "the spawn event before the id is known: lit on the first frame")
unload(c)

H.side(false, false)
c = truck(280.5, 300.5, 0)
c.parts.RoofLight = lamp(true)
H.removeVehicle(c) -- SP keeps no such id map (BaseVehicle.java:799-808)
spawn(c)
frame()
check(at(280, 300, 0) == 1, "SP: the id map is not asked")
c.removed = true
frame()
check(ours() == 0 and #G.cars == 0 and H.count(TICK) == base, "nothing left: no light of ours, no handler")

Events.OnSpawnVehicleEnd.Remove(G.onSpawn)
getCell, ISSmashWindow = saved.getCell, saved.ISSmashWindow
