-- Livery packs: other mods add special liveries (police, military, fleet...) as new vehicle ids. Each inherits a
-- Tesla's body template like vanilla's profession vehicles (template! = MinidoracatTesla_Body_<Car>, carModelName =
-- MinidoracatTesla_<Car>, its own skins; vehicle_pickupvan_lights_fossoil.txt) and is registered here, so every
-- feature that looks a car up by its script (T.spec, T.CarPartNames) treats it as that car with its own paints.
--
-- Public format (MinidoracatTeslaAPI.LIVERY_API = 1; fields are only ever added, unknown ones ignored):
--   MinidoracatTeslaLiveries = MinidoracatTeslaLiveries or {}
--   MinidoracatTeslaLiveries[#MinidoracatTeslaLiveries + 1] = { api = 1, id = "MyPack_Cybertruck_Camo",
--       base = "MinidoracatTesla_Cybertruck", uv = 1, name = "Urban Camo", colors = { { h =, s =, v =, name?, weight? } },
--       picture? = "media/textures/MyPack/app_Cybertruck_Camo.png" }
--   colors[i] is the variant script's skin i-1 (same rule as Core.lua Specs colors: only append).
--   picture: the car in the phone app (480x240, as our app_car_*.png); without it, or the file missing, the factory car's.
--   A livery of the trailer (base MinidoracatTesla_SemiTrailer) needs no colors; its id must contain "Trailer", no
--   other id may; none may contain "burnt" or "smashed" in any letter case (the engine reads all three out of the
--   script name).
--   The id is the pack's own vehicle script, with carModelName = its base.
-- A pack queues instead of calling the API: its Lua may run before ours (a server's Mods= order without require;
-- LuaManager.java:1152-1196 loads mod by mod). The queue is read when this file loads and again on OnGameBoot, which
-- comes after every mod's shared Lua (GameServer.java:1536, IngameState.java:1076, Core.java:3553) and before any car.
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
local L = T.Livery or {}
T.Livery = L

L.API = 1
-- the bodies a livery can take: "Base.<car>" -> its UV revision (scripts/livery/packs.json; scripts/livery_check.py
-- keeps the two alike). Each has a body template (template vehicle MinidoracatTesla_Body_<Car> in its script file); a livery of
-- anything else would inherit nothing (VehicleScript.java:289-291 logs "template not found", the car has no parts).
-- The revision goes up when a body's UV layout changes: a texture baked for the old one no longer fits.
L.UV = {
    ["Base.MinidoracatTesla_ModelY"] = 1, ["Base.MinidoracatTesla_ModelYL"] = 1, ["Base.MinidoracatTesla_Model3"] = 1,
    ["Base.MinidoracatTesla_ModelS"] = 1, ["Base.MinidoracatTesla_ModelX"] = 1, ["Base.MinidoracatTesla_Cybertruck"] = 1,
    ["Base.MinidoracatTesla_Roadster"] = 1, ["Base.MinidoracatTesla_Cybercab"] = 1, ["Base.MinidoracatTesla_Semi"] = 1,
    ["Base.MinidoracatTesla_Roadster2"] = 1, ["Base.MinidoracatTesla_SemiTrailer"] = 1,
}
-- the one body that is no Tesla (Core.lua Specs): its liveries get no spec, only their base (the Semi's hitch asks)
L.TRAILER = "Base.MinidoracatTesla_SemiTrailer"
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

-- h up to 0.999 (three decimals, as the factory paints): the hue's whole part carries the doors' shader bits
-- (Liftgate.lua) and the car keeps it as a float, where 0.99999999 is 1. NaN fails every comparison.
local function unit(x, top) return type(x) == "number" and x >= 0 and x <= top end
local function goodColor(c)
    return type(c) == "table" and unit(c.h, 0.999) and unit(c.s, 1) and unit(c.v, 1)
        -- T.pickColor adds the weights up for ZombRand: whole numbers from 1
        and (c.weight == nil or (type(c.weight) == "number" and c.weight >= 1 and c.weight % 1 == 0))
end

-- -> true, or false and the reason (NOT_A_TABLE, NO_API, API_TOO_NEW, BAD_ID, UNKNOWN_BASE, NO_COLORS, BAD_COLOR,
-- DUPLICATE_ID, NO_SCRIPT); every refusal writes one log line
function L.add(def)
    if type(def) ~= "table" then return refuse(nil, "NOT_A_TABLE") end
    if type(def.api) ~= "number" then return refuse(def, "NO_API") end
    if def.api > L.API then return refuse(def, "API_TOO_NEW", "api " .. def.api .. " > " .. L.API) end
    if type(def.id) ~= "string" or not def.id:match("^[%w_]+$") then return refuse(def, "BAD_ID") end
    local base = type(def.base) == "string" and full(def.base) or nil
    if not (base and L.UV[base]) then return refuse(def, "UNKNOWN_BASE", tostring(def.base)) end
    local spec = T.Specs[base] -- nil: the trailer
    -- the engine tells a trailer, a burnt and a smashed car by the script name (BaseVehicle.java:9272, 10117, 10387,
    -- 11639; CarController.java:389; lower-cased for the wrecks in IsoChunk.java:1028, ScriptManager.java:861),
    -- vanilla's menus and TowLink.lua too
    local trailer = def.id:find("Trailer", 1, true) ~= nil
    if trailer ~= (spec == nil) then return refuse(def, "BAD_ID", "a trailer's id contains Trailer, no other does") end
    local low = def.id:lower()
    if low:find("burnt", 1, true) or low:find("smashed", 1, true) then return refuse(def, "BAD_ID", "Burnt / Smashed") end
    if spec then
        if type(def.colors) ~= "table" or #def.colors == 0 then return refuse(def, "NO_COLORS") end
        local total = 0
        for i, c in ipairs(def.colors) do
            if not goodColor(c) then return refuse(def, "BAD_COLOR", "colors[" .. i .. "]") end
            total = total + (c.weight or 1)
        end
        -- ZombRand casts its bound to an int (LuaManager.java:7004, RandAbstract.java:15-30): past 2147483647 it wraps,
        -- and a bound of 0 or less answers 0, so T.pickColor would draw the wrong colours or only the first
        if total > 2147483647 then return refuse(def, "BAD_COLOR", "the weights add up to more than 2147483647") end
    end
    local key = "Base." .. def.id
    local had = L.byId[key]
    if (had and had ~= def) or (not had and (T.Specs[key] or L.UV[key])) then return refuse(def, "DUPLICATE_ID") end
    -- its own script on that body, else the id would make somebody else's car a Tesla (scripts load before any Lua:
    -- GameWindow.java:203/982, GameServer.java:1487/1509, IngameState.java:1047/1069)
    local vs = getScriptManager():getVehicle(key)
    if not vs or "Base." .. tostring(vs:getCarModelName()) ~= base then return refuse(def, "NO_SCRIPT") end
    -- one colour for each skin of that script, in the skins' order (T.pickColor draws a skin by its colour's place)
    if spec and vs:getSkinCount() ~= #def.colors then
        return refuse(def, "BAD_COLOR", #def.colors .. " colors, " .. vs:getSkinCount() .. " skins in its script")
    end
    L.byId[key] = def
    if not had and def.uv ~= L.UV[base] then
        T.log("livery " .. key .. ": made for UV " .. tostring(def.uv) .. " of its car, now " .. L.UV[base]
            .. " (its texture needs baking again)")
    end
    if not spec then
        if not had then T.log("livery " .. key .. " on " .. base) end
        return true
    end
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
    return name and L.byId[name] or nil
end

-- the factory car a car or script name is ("Base.MinidoracatTesla_Cybertruck" for its liveries too, the trailer's for
-- the trailer and its liveries); nil for any other car
function L.baseOf(v)
    local name = scriptName(v)
    local def = name and L.byId[name]
    if def then return full(def.base) end
    return name and (T.Specs[name] or L.UV[name]) and name or nil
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
