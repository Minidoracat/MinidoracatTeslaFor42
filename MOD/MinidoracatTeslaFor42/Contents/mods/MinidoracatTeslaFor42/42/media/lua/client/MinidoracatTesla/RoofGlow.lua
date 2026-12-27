-- Cybertruck roof lights: a ring of light on the ground around the truck while they are on (card 662). The spot itself
-- (Truck.lua Init.RoofLight) lights only its cone ahead. Each client places its own IsoLightSource at the truck's tile;
-- the switch is the RoofLight part's, which the engine already syncs. It lights the ground and goes through walls; it
-- does not widen what a player can see.
-- AGENTS.md rule 2 exception (approved by the user, card 662): one handler while a Cybertruck is loaded here, none
-- otherwise. The light is replaced only when the truck's tile changes, as vanilla's lightbar does
-- (BaseVehicle.java:6051-6155). OnTickEvenPaused runs every frame, paused or not (IngameState.java:1338,
-- GameWindow.java:362), so a switch flipped in a pause shows at once.
-- Leaving the world needs nothing here: the engine clears the cell's lights and reloads Lua (IngameState.exit).
require "MinidoracatTesla/Truck"

local T = MinidoracatTesla
local cars = {} -- { v = vehicle, light = IsoLightSource or nil, x, y, z = the light's tile }
local G = { RADIUS = 10, LEVEL = 0.6, cars = cars } -- LEVEL is doubled and capped at 1 by LightingJNI.java:324-328
T.RoofGlow = G

local function off(c)
    if c.light then
        getCell():removeLamppost(c.light)
        c.light = nil
    end
end

local function isTruck(v) return T.isTesla(v) and v:getPartById("RoofLight") end -- another MOD's part may have the name

-- unloaded, deleted, its id another car's, or another car now (burnt out, script changed). Every removal frees the id
-- (BaseVehicle.removeFromWorld, BaseVehicle.java:8094-8100); not isRemovedFromWorld: a server's VehicleRemove with the
-- local player still aboard frees the id without it (:8055, VehicleRemovePacket.java:43-51).
local function gone(v)
    return getVehicleById(v:getId()) ~= v or not isTruck(v)
end

local function tick()
    for i = #cars, 1, -1 do
        local c = cars[i]
        local v = c.v
        if gone(v) then
            off(c)
            table.remove(cars, i)
        else
            local sq = T.Truck.roofLightOn(v) and v:getSquare() -- nil: the tile under it is not loaded, so no light
            if not sq then
                off(c)
            else
                local x, y, z = sq:getX(), sq:getY(), sq:getZ()
                if not c.light or c.x ~= x or c.y ~= y or c.z ~= z then
                    off(c)
                    c.light = getCell():addLamppost(x, y, z, G.LEVEL, G.LEVEL, G.LEVEL, G.RADIUS)
                    c.x, c.y, c.z = x, y, z
                end
            end
        end
    end
    if #cars == 0 then Events.OnTickEvenPaused.Remove(tick) end
end

-- every load, SP and MP client (BaseVehicle.java:913); again on the same car after scriptReloaded
function G.onSpawn(v)
    if not isTruck(v) then return end
    for i = 1, #cars do
        if cars[i].v == v then return end
    end
    if #cars == 0 then Events.OnTickEvenPaused.Add(tick) end
    cars[#cars + 1] = { v = v }
end
Events.OnSpawnVehicleEnd.Add(G.onSpawn)

return G
