-- Live Wire (Workshop 3821807453, written against 2.3.5, API version 1 revision 10; issue #15). Its inverters light
-- their squares as generator positions with no IsoGenerator on them (LW_Anchor.lua), so the generator scan
-- (Charging.lua C.findGenerator) finds none. The chargers are registered as a Live Wire consumer instead: Live Wire bills
-- the watts reported here (o.lwW: the kW charging times ChargeFuelMultiplier, PSR's rule) from its own batteries and
-- production, and Charging.lua books that kW over the hours Live Wire's network served it. Nothing here runs without
-- batman_LiveWire loaded; mod.info requires nothing.
require "MinidoracatTesla/Chargers"

local T = MinidoracatTesla
local LW = T.LiveWire or {} -- server Charging.lua keeps this table
T.LiveWire = LW

LW.ID = "MinidoracatTeslaCharger" -- Live Wire's link marks name consumers by it: never rename after release
LW.LOAD = 0.8 -- share of the network's capacity a charger may use: Live Wire's heavy-load line (LW_Defs.lua HEAVY_LOAD_RATIO)

local NEED = { "registerConsumer", "gridAt", "inverter", "consumerPowered", "consumerLink", "consumerChanged",
    "estimateWatts" }

-- the charger Lua object on iso's square (server and SP: SMinidoracatTeslaChargerSystem is a server file), or nil
local function chargerOf(iso)
    local s = SMinidoracatTeslaChargerSystem and SMinidoracatTeslaChargerSystem.instance
    local sq = s and iso and iso:getSquare()
    return sq and s:getLuaObjectOnSquare(sq) or nil
end

-- Registered while files load, on both sides (Live Wire closes registration on OnInitGlobalModData, LW_Extension.lua;
-- a client needs it for the wiring menu). Tesla may load before Live Wire, so its API file is required here.
local function hook()
    LW.API = nil -- set once Live Wire took the registration
    if not getActivatedMods():contains("batman_LiveWire") then return end
    local ok, err = pcall(require, "LiveWire/LW_API")
    local API = LiveWire and LiveWire.API
    if not ok or type(API) ~= "table" or API.version ~= 1 then
        return T.log("Live Wire loaded but not its API version 1 (" .. tostring(err) .. "): chargers do not use it")
    end
    for i = 1, #NEED do
        if type(API[NEED[i]]) ~= "function" then
            return T.log("Live Wire API has no " .. NEED[i] .. ": chargers do not use it")
        end
    end
    local sprites = {}
    for name in pairs(T.ChargerSprites) do sprites[#sprites + 1] = name end
    local done, why = API.registerConsumer(LW.ID, {
        sprites = sprites,
        category = "charger",
        circuit = "equipment",
        link = { level = 3 }, -- wired to an inverter by electric wire: Live Wire's own menu, wires and refunds
        powerConsumption = function(iso)
            local o = chargerOf(iso)
            return o and o.lwW or 0
        end,
    })
    if not done then return T.log("Live Wire refused the chargers (" .. tostring(why) .. ")") end
    LW.API = API
end
hook()

-- Live Wire's network snapshot (LW_API.lua gridAt) powering charger o (iso its object, sq its square) now, or nil.
-- Wired to an inverter: that inverter's network, wherever the charger stands. Else on the wiring (T.wiredPower) in an
-- inverter's area. Either way Live Wire says it has current (consumerPowered: no circuit or breaker cuts it) and the
-- network is on.
-- shortcut: gridAt answers the nearest covering network, on or off; where two overlap and the nearer one is off the
-- charger reads unpowered. Find the billing one with API.eachBilled if anyone reports it.
function LW.supply(o, iso, sq)
    local API = LW.API
    if not (API and iso) then return nil end
    local snap
    local link = API.consumerLink(iso)
    if link then
        local inv = API.inverter(link)
        if inv and inv.master then inv = API.inverter(inv.master) end -- a coupled slave: its master's network
        snap = inv and API.gridAt(inv.x, inv.y, inv.z)
        if snap and not (snap.inverter and snap.inverter.id == inv.id) then snap = nil end
    elseif T.wiredPower(o.kind, sq) then
        snap = API.gridAt(sq:getX(), sq:getY(), sq:getZ())
        -- its inverter's square unloaded: Live Wire measures the area's draw only round a loaded inverter
        -- (LW_Simulation.lua resolveInverter, measureDemand), so ours would go unbilled
        local inv = snap and snap.inverter and API.inverter(snap.inverter.id)
        if not (inv and getCell():getGridSquare(inv.x, inv.y, inv.z)) then snap = nil end
    end
    local inv = snap and snap.inverter
    if not (inv and inv.powered == true and inv.state == "on" and API.consumerPowered(iso)) then return nil end
    return snap
end

-- kW charger o may charge at on network snap, at most kw: LW.LOAD of its capacity less what else it runs (its demand
-- holds this charger's own reported draw, LW.report), 0.1 kW steps, never below 0. Live Wire trips over its capacity
-- (LW_Physics.lua demandW > maxW). ChargeFuelMultiplier 0: nothing billed, nothing held back.
function LW.kw(o, snap, kw)
    local API = LW.API
    local per = API.estimateWatts(1000 * T.chargeFuelMul()) -- billed W per kW, Live Wire's PowerScale and profile on
    if per <= 0 then return kw end
    local others = math.max(0, (snap.demand or 0) - API.estimateWatts(o.lwW or 0))
    local room = math.floor((LW.LOAD * (snap.inverter.maxW or 0) - others) / per * 10) / 10
    return math.max(0, math.min(kw, room))
end

local function changed(iso)
    local ok, err = pcall(LW.API.consumerChanged, iso)
    if not ok then T.log("Live Wire consumerChanged failed: " .. tostring(err)) end
end

-- Charger o now draws kw (0: none). Live Wire measures before it steps (LW_Simulation.lua Sim.stepGrid), so the
-- stretch up to now is measured at the old draw first, then once more at the new one (a zero-length step). Unchanged:
-- nothing.
function LW.report(o, iso, kw)
    local w = kw > 0 and kw * 1000 * T.chargeFuelMul() or 0
    if w <= 0 then w = nil end
    if o.lwW == w then return end
    local live = LW.API and iso
    if live then changed(iso) end
    o.lwW = w
    if live then changed(iso) end
end

local warned = false
local function mismatch(what)
    if not warned then T.log("Live Wire power history " .. what .. ": counting the network as on while it is now") end
    warned = true
end

-- state of a history log (entries { t = hour, [field] = state }, oldest first) at hour t, v0 before its first entry
local function at(log, field, v0, t)
    local v = v0
    for i = 1, #log do
        if log[i].t > t then break end
        v = log[i][field]
    end
    return v
end

local function wellFormed(log)
    if type(log) ~= "table" then return false end
    for i = 1, #log do
        if type(log[i]) ~= "table" or type(log[i].t) ~= "number" then return false end
    end
    return true
end

-- Hours between t0 and t1 inverter id's network served its equipment: on in Live Wire's private power history, which
-- its own fridge catch-up reads (LW_PowerHistory.lua: log of { t, on } after log0 from `since`; panelLog of { t, off }
-- for the equipment circuit after panel0). fresh (the car just loaded, Charging.lua C.settle): with Live Wire's
-- SimulateUnloaded off nothing ran while away (LW_Simulation.lua resolveInverter skips the step), 0. A history that is
-- not that shape: the whole stretch if onNow (the network serves the charger now), 0 for an absence, logged once.
-- ponytail: a single breaker on its circuit is not in the history; such a cut counts as on until the next settle
-- (at most Charging.lua C.LW_STEP_H while charging).
function LW.onHours(id, t0, t1, fresh, onNow)
    if not LW.API or t1 <= t0 then return 0 end
    local LC = LiveWire and LiveWire.Config -- the live option (LW_Config.lua: SandboxVars can be stale in single player)
    local sim = LC and LC.get and LC.get("SimulateUnloaded")
    if sim == nil then sim = SandboxVars and SandboxVars.LiveWire and SandboxVars.LiveWire.SimulateUnloaded end
    if fresh and sim == false then return 0 end
    local R = LiveWire and LiveWire.Registry
    local data = R and R.data
    local h = id and type(data) == "table" and type(data.powerHistory) == "table" and data.powerHistory[id]
    if type(h) ~= "table" or type(h.since) ~= "number" or not wellFormed(h.log)
        or not (h.panelLog == nil or wellFormed(h.panelLog)) then
        mismatch(h and "not as expected" or "missing")
        return (onNow and not fresh) and t1 - t0 or 0
    end
    local panel = h.panelLog or {}
    t0 = math.max(t0, h.since)
    local cuts = { t0 } -- change hours inside the stretch, ascending (insertion: Kahlua's table.sort is unsafe here)
    for _, log in ipairs({ h.log, panel }) do
        for i = 1, #log do
            local t = log[i].t
            if t > t0 and t < t1 then
                local j = #cuts
                while cuts[j] > t do cuts[j + 1] = cuts[j]; j = j - 1 end
                cuts[j + 1] = t
            end
        end
    end
    cuts[#cuts + 1] = t1
    local on = 0
    for i = 1, #cuts - 1 do
        local a, b = cuts[i], cuts[i + 1]
        if b > a and at(h.log, "on", h.log0 == true, a) == true and at(panel, "off", h.panel0 == true, a) ~= true then
            on = on + b - a
        end
    end
    return on
end
