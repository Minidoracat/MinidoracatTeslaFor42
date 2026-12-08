-- Public, versioned API for other mods. Works on server and client; only glassLast changes anything (locally).
-- hudRect(playerNum) is added by client/MinidoracatTesla/HUD.lua (TeslaDashboard).
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Livery"

local T = MinidoracatTesla
MinidoracatTeslaAPI = MinidoracatTeslaAPI or {}
local API = MinidoracatTeslaAPI
API.apiVersion = 1

function API.isTesla(vehicle) return T.isTesla(vehicle) end

-- pct 0-100, kwh, capacity kWh; nil when the car is not a Tesla or the pack is removed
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

return API
