-- Livery packs: other mods add special liveries (police, military, fleet...) as new vehicle ids. Each inherits a
-- Tesla's body template like vanilla's profession vehicles (template! = MinidoracatTesla_Body_<Car>, carModelName =
-- MinidoracatTesla_<Car>, its own skins; vehicle_pickupvan_lights_fossoil.txt) and is registered here, so every
-- feature that looks a car up by its script (T.spec, T.CarPartNames) treats it as that car with its own paints.
--
-- Public format (MinidoracatTeslaAPI.LIVERY_API = 1; fields are only ever added, unknown ones ignored):
--   MinidoracatTeslaLiveries = MinidoracatTeslaLiveries or {}
--   MinidoracatTeslaLiveries[#MinidoracatTeslaLiveries + 1] = { api = 1, id = "MyPack_Cybertruck_Camo",
--       base = "MinidoracatTesla_Cybertruck", uv = 1, name = "Urban Camo", colors = { { h =, s =, v =, name?, weight? } } }
--   colors[i] is the variant script's skin i-1 (same rule as Core.lua Specs colors: only append).
-- A pack queues instead of calling the API: its Lua may run before ours (a server's Mods= order without require;
-- LuaManager.java:1152-1196 loads mod by mod). The queue is read when this file loads and again on OnGameBoot, which
-- comes after every mod's shared Lua (GameServer.java:1536, IngameState.java:1076, Core.java:3553) and before any car.
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
local L = T.Livery or {}
T.Livery = L

L.API = 1
-- the cars that have a body template (scripts/vehicles/MinidoracatTesla_<Car>.txt): a livery of another car would
-- inherit nothing (VehicleScript.java:289-291 logs "template not found", the car has no parts)
L.BODIES = { ["Base.MinidoracatTesla_Cybertruck"] = true }
-- "Base.<id>" -> the def registered for it; kept on T so a reload of this file does not take a queued table again as
-- a duplicate
L.byId = L.byId or {}

local function full(name) return name:find(".", 1, true) and name or "Base." .. name end

local function refuse(def, why, ...)
    local detail = ... -- optional: Kahlua leaves a missing argument unset, not nil (family pitfalls.md)
    local id = type(def) == "table" and def.id or nil
    T.log("livery " .. tostring(id) .. " refused: " .. why .. (detail and " (" .. detail .. ")" or ""))
    return false, why
end

local function goodColor(c)
    return type(c) == "table" and type(c.h) == "number" and type(c.s) == "number" and type(c.v) == "number"
end

-- -> true, or false and the reason (NOT_A_TABLE, NO_API, API_TOO_NEW, BAD_ID, UNKNOWN_BASE, NO_COLORS, BAD_COLOR,
-- DUPLICATE_ID); every refusal writes one log line
function L.add(def)
    if type(def) ~= "table" then return refuse(nil, "NOT_A_TABLE") end
    if type(def.api) ~= "number" then return refuse(def, "NO_API") end
    if def.api > L.API then return refuse(def, "API_TOO_NEW", "api " .. def.api .. " > " .. L.API) end
    if type(def.id) ~= "string" or not def.id:match("^[%w_]+$") then return refuse(def, "BAD_ID") end
    local base = type(def.base) == "string" and full(def.base) or nil
    local spec = base and T.Specs[base]
    if not (spec and L.BODIES[base]) or spec.livery then return refuse(def, "UNKNOWN_BASE", tostring(def.base)) end
    if type(def.colors) ~= "table" or #def.colors == 0 then return refuse(def, "NO_COLORS") end
    for i, c in ipairs(def.colors) do
        if not goodColor(c) then return refuse(def, "BAD_COLOR", "colors[" .. i .. "]") end
    end
    local key = "Base." .. def.id
    local had = L.byId[key]
    if (had and had ~= def) or (not had and T.Specs[key]) then return refuse(def, "DUPLICATE_ID") end
    local s = {}
    for k, v in pairs(spec) do s[k] = v end
    local colors = {}
    for i, c in ipairs(def.colors) do
        -- the app shows the paint's name (PhoneApp.lua paintLabel); a livery's single paint is the livery itself
        colors[i] = { name = tostring(c.name or def.name or def.id), weight = c.weight, h = c.h, s = c.s, v = c.v }
    end
    s.colors, s.base, s.livery = colors, base, def
    T.Specs[key] = s
    T.CarPartNames[key] = T.CarPartNames[base]
    L.byId[key] = def
    if not had then T.log("livery " .. key .. " on " .. base .. ", " .. #colors .. " paint(s)") end
    return true
end

-- every entry the queue got since the last read
function L.drain()
    local q = MinidoracatTeslaLiveries
    if type(q) ~= "table" then return end
    if q ~= L.queue then L.queue, L.done = q, 0 end
    local n = #q
    for i = L.done + 1, n do L.add(q[i]) end
    L.done = n
end

local function scriptName(v)
    if type(v) == "string" then return full(v) end
    return v ~= nil and v:getScriptName() or nil
end

-- the livery def of a car or script name; nil for a factory Tesla or any other car
function L.of(v)
    local name = scriptName(v)
    local s = name and T.Specs[name]
    return s and s.livery or nil
end

-- the factory Tesla a car or script name is ("Base.MinidoracatTesla_Cybertruck" for its liveries too); nil for a car
-- that is not a Tesla
function L.baseOf(v)
    local name = scriptName(v)
    local s = name and T.Specs[name]
    return s and (s.base or name) or nil
end

-- some livery of factory car `base` ("Base.MinidoracatTesla_<Car>") is registered
function L.hasLiveries(base)
    for key in pairs(L.byId) do
        local s = T.Specs[key]
        if s and s.base == base then return true end
    end
    return false
end

-- Part lightbar's init (template vehicle MinidoracatTesla_Lightbar_<Car>, scripts/vehicles/MinidoracatTesla_Lightbar.txt),
-- every load on each side: no item shows its model (setAllModelsVisible false, VehiclePart.java:153-155), so show it;
-- then the cabin glass goes last again (Liftgate.lua glassLast: a translucent pane drawn before the bar would hide it,
-- as with the armour). The lights, siren, sync and save are vanilla's (BaseVehicle.java:3503-3538, 5936-5958).
function T.Init.Lightbar(vehicle, part)
    part:setModelVisible("Default", true)
    if T.Liftgate then T.Liftgate.glassLast(vehicle) end
end

L.drain()
Events.OnGameBoot.Add(L.drain)
