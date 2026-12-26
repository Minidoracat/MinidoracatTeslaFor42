-- Public, versioned API for other mods. Works on server and client; only glassLast changes anything (locally).
-- hudRect(playerNum) is added by client/MinidoracatTesla/HUD.lua (TeslaDashboard).
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Livery"

local T = MinidoracatTesla
MinidoracatTeslaAPI = MinidoracatTeslaAPI or {}
local API = MinidoracatTeslaAPI
API.apiVersion = 1

function API.isTesla(vehicle) return T.isTesla(vehicle) end

-- pct 0-100, kwh, effective capacity kWh (the pack's condition and BatteryCapacityLoss shrink it; 0 at 0% condition);
-- nil when the car is not a Tesla or the pack is removed
function API.battery(vehicle)
    local part = T.Battery.part(vehicle)
    if not part or not part:getInventoryItem() then return nil end
    return T.Battery.pct(part), T.Battery.kwh(part), T.Battery.capacity(part)
end

-- km at 50 km/h; math.huge when vanilla Gas Consumption is 0 (driving takes no charge) and the pack has charge, 0 empty
function API.rangeKm(vehicle) return T.rangeKm(vehicle) end

-- true while a charge cable is plugged in (charging, paused or full)
function API.isPluggedIn(vehicle)
    local part = T.Battery.part(vehicle)
    return part ~= nil and part:getModData().chg ~= nil
end

-- Livery packs (shared/MinidoracatTesla/Livery.lua has the format). A pack queues its defs in the global
-- MinidoracatTeslaLiveries rather than calling addLivery: its Lua may run before this file.
API.LIVERY_API = T.Livery.API
-- Shader palette revision available to a livery pack's own parts (1: cell 17 white headlight lamp, UV1 (-81.5, 0.5);
-- architecture.md 13). Test `(MinidoracatTeslaAPI.SHADER_API or 0) >= 1` before showing a lamp model.
API.SHADER_API = 1
-- -> true, or false and the reason (one log line)
function API.addLivery(def) return T.Livery.add(def) end
-- the registered def of a livery car (vehicle or script name); nil for a factory Tesla or another car
function API.liveryOf(vehicle) return T.Livery.of(vehicle) end
-- "Base.MinidoracatTesla_<Car>" for a Tesla or one of its liveries (vehicle or script name); nil otherwise
function API.baseOf(vehicle) return T.Livery.baseOf(vehicle) end
-- The Semi's and its trailers' world spawn (server SemiSpawn.lua; not in VehicleZoneDistribution): the scripts a lot's
-- car is drawn from, by spawnChance in proportion like a zone table's `vehicles`. A livery pack adds rows after
-- `require "MinidoracatTesla/API"`, at file top level or later: the server reads the table at each put-down. A row
-- counts when its weight is above 0 and its script is that car or a registered livery of it; none left: the factory
-- car. Keys are SemiSpawn.lua S.CARS' (never renamed). `or`: a reload of this file keeps the packs' rows.
-- Test `if MinidoracatTeslaAPI.semiSpawns then`, and for pup and container (added later) `semiSpawns.<key>` too.
API.semiSpawns = API.semiSpawns or {
    semi = { vehicles = { ["Base.MinidoracatTesla_Semi"] = { spawnChance = 100 } } },
    trailer = { vehicles = { ["Base.MinidoracatTesla_SemiTrailer"] = { spawnChance = 100 } } },
    pup = { vehicles = { ["Base.MinidoracatTesla_SemiTrailerPup"] = { spawnChance = 100 } } },
    container = { vehicles = { ["Base.MinidoracatTesla_SemiTrailerContainer"] = { spawnChance = 100 } } },
}
-- A livery pack's own part (architecture.md 13): after its init or later code shows a part model on this machine, put
-- the car's window glass back last so it is drawn after that model (Liftgate.lua L.glassLast has why). Only this
-- machine, and nothing on a dedicated server: it draws nothing, and a change to its model list goes to every client
-- near in the next vehicle update, hiding the models a client shows on its own (VehiclePartModels.java:23-46,
-- ViewpointCabin.lua). No-op on a car without glass. Present since the pack's own parts were allowed: test
-- `if MinidoracatTeslaAPI.glassLast then`.
-- (T.Liftgate looked up at the call: every shared file has loaded by then; Upgrades.lua requires it)
function API.glassLast(vehicle)
    if isServer() then return end
    T.Liftgate.glassLast(vehicle)
end
-- true while the Outer protection kit is fitted. A pack's own part that gives way to it reads this in its init, which
-- runs again when a kit is fitted, taken off or refitted by an admin repair. Test `if MinidoracatTeslaAPI.outerKit then`.
function API.outerKit(vehicle) return T.Armor.outer(vehicle) end
-- the fitted roof rack look: "RoofRack" (basket: Cybertruck, Roadster), "RoofRackDeck" (platform: Cybertruck, Cybercab,
-- Semi), "RoofRackBed" (bed rack: Cybertruck), "RoofRackPod" (box: Roadster Rocket), or nil (none fitted, or no
-- TeslaRoofRack part: Model 3, Y, Y L, S and X). A pack's own part that gives way to a rack reads this in its init,
-- which runs again when a rack is fitted, taken off or refitted by an admin repair. Test
-- `if MinidoracatTeslaAPI.roofRack then`.
function API.roofRack(vehicle) return T.RoofRack.look(vehicle) end

return API
