-- Public, versioned API for other mods. Read-only; works on server and client.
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
-- -> true, or false and the reason (one log line)
function API.addLivery(def) return T.Livery.add(def) end
-- the registered def of a livery car (vehicle or script name); nil for a factory Tesla or another car
function API.liveryOf(vehicle) return T.Livery.of(vehicle) end
-- "Base.MinidoracatTesla_<Car>" for a Tesla or one of its liveries (vehicle or script name); nil otherwise
function API.baseOf(vehicle) return T.Livery.baseOf(vehicle) end

return API
