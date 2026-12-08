-- A Plysken Solar Revolution (Workshop 3725311427, written against 6.10.2) battery bank pays for charging with its
-- charge in Ah, not with the fuel PSR rewrites from that charge on every pass (issue #13; Chargers.lua T.solarBank).
-- Only the loaded banks of its network pay: PSR rereads a bank that stayed loaded from its battery items on every pass
-- (PowerBankSystem_Server.lua:831-843), so the items must carry what is taken, and PSR's next pass spreads the network's
-- total back over every member by capacity (distributeCharge), the unloaded ones too. PSR's Lua is never required (it
-- may not be installed); a PSR whose names do not match this pays nothing and powers no charger.
if isClient() then return end
require "MinidoracatTesla/Chargers"
local T = MinidoracatTesla
local S = {}
T.Solar = S

-- Ah per kWh: a 12 V bank (user 2026-12-09), times PSR's consumption sandbox (PowerBankObject_Server.lua:185) and ours
function S.ahPerKwh()
    local psr = SandboxVars.PSR
    return 1000 / 12 * (psr and tonumber(psr.consumptionMultiplier) or 100) / 100 * T.chargeFuelMul()
end

local broken = false -- set once for the session: PSR's names no longer match these
local function mismatch(what)
    if not broken then T.log("PSR battery bank: " .. tostring(what) .. "; it powers no charger") end
    broken = true
end
local function has(t, names)
    for i = 1, #names do if type(t[names[i]]) ~= "function" then return false end end
    return true
end
local function system() -- PSR's server system object, nil without PSR
    local gos = SGlobalObjects.getSystemByName("psr_powerbank") -- SGlobalObjects.java:60-69
    return gos and gos:getModData()                              -- PowerBankSystem_Server.lua:1170-1178
end

-- A bank whose battery count or capacity changed since PSR counted them is counted from its container: a move PSR
-- missed (in MP the server moves items in Java, Transaction.java:282-289, and only SP calls ISTransferAction
-- .transferItem, PSR's hook, ISInventoryTransferAction.lua:501-503, Patches.lua:66-77); PSR's next pass reads the
-- container too (PowerBankSystem_Server.lua:816-843). With the same count and capacity the record stands, as it may
-- carry what the bank made out of reach, which PSR keeps on its first pass back (same lines); a swap for a battery of
-- the same capacity is then caught by S.take writing the batteries from what they hold. Returns that Ah.
local function recount(m)
    local c, cap, n = m.charge, m.maxcapacity, m.batteries
    m:calculateBatteryStats(m:getIsoObject():getContainer())
    local held = m.charge
    if m.batteries == n and math.abs(m.maxcapacity - cap) < 1e-6 then m.charge, m.maxcapacity, m.batteries = c, cap, n end
    return held
end

-- PSR's system, the loaded banks of g's network and the Ah their batteries hold, when g supplies: switched on, its
-- backup generator not running (PSR does not drain the bank then, PowerBankObject_Server.lua:134)
local function banks(g)
    if broken then return nil end
    local sys = system()
    if not (sys and has(sys, { "getLuaObjectAt", "getNetwork", "getNetworkStats", "distributeCharge" })) then
        return mismatch("system API")
    end
    local pb = sys:getLuaObjectAt(g:getX(), g:getY(), g:getZ())
    if not pb then return nil end -- a tile PSR has not registered (yet): no power, not a mismatch
    if not pb.on or (pb.conGenerator and pb.conGenerator.ison) then return nil end
    local live, held = {}, {}
    for _, m in ipairs(sys:getNetwork(pb)) do
        if not (has(m, { "getIsoObject", "calculateBatteryStats", "updateBatteries", "updateGenerator", "saveData" })
            and type(m.charge) == "number" and type(m.maxcapacity) == "number") then return mismatch("bank API") end
        local iso = m:getIsoObject()
        if iso and iso:getContainer() then -- PSR skips a bank with no container (:1667, :1721)
            live[#live + 1] = m
            held[#live] = recount(m)
        end
    end
    return sys, live, held
end

-- PSR's network totals; nil when they are no numbers, PSR then locked out (mismatch, not error(): one a pcall catches
-- still lands in the engine's error list, pitfalls.md)
local function stats(sys, live)
    local total, cap = sys:getNetworkStats(live)
    if type(total) == "number" and type(cap) == "number" then return total, cap end
    mismatch("getNetworkStats returns no numbers")
end

-- Ah g's network can give now
function S.avail(g)
    local ok, a = pcall(function()
        local sys, live = banks(g)
        return sys and (stats(sys, live)) or 0
    end)
    if not ok then mismatch(a) return 0 end
    return a
end

-- A write that failed partway, put back: the records, the batteries, and after a write that ran the bank dry its state
-- (PSR's own rule on the charge put back) and its copy on clients
local function restore(live, was, dry)
    for i = 1, #was do
        local m, w = live[i], was[i]
        m.charge, m.maxcapacity, m.batteries = w.charge, w.maxcapacity, w.batteries
        for j = 1, #w.items, 2 do w.items[j]:setCurrentUsesFloat(w.items[j + 1]) end
        if dry then pcall(m.updateGenerator, m, nil) end
        pcall(m.saveData, m, true)
    end
end

-- Take up to ah from g's network, shared by capacity (PSR's own distributeCharge); returns the Ah taken. Written as
-- PSR's pass writes it (PowerBankSystem_Server.lua:907-912) minus updateGenerator, which rescans the building's cover
-- on every call (PowerBankObject_Server.lua:1886-1894): only when the bank runs dry, PSR's rule for an empty bank.
-- The batteries get what they hold minus what the record lost, not the record: after a swap PSR missed (any swap for
-- the same capacity in MP, see recount), its next pass rereads them (:831-843); a bank just back keeps its record on
-- that pass and PSR rewrites them from it. shortcut: clamped to empty and full, so batteries swapped for emptier ones
-- before PSR's next pass give the car up to the charge swapped out, each time a player does it; telling a bank that
-- stayed loaded from one just back (PSR's psrWasReachable is local to its file) would let such a bank pay from them.
-- A write that fails partway is put back (restore): the car got nothing, so the bank pays nothing.
function S.take(g, ah)
    if ah <= 0 then return 0 end
    local live, was, dry
    local ok, k = pcall(function()
        local sys, held
        sys, live, held = banks(g)
        if not sys then return 0 end
        was = {}
        for i = 1, #live do -- the records and PSR's batteries (its own count's test, :1720-1741), not other items
            local m = live[i]
            local items = m:getIsoObject():getContainer():getItems()
            local w = { charge = m.charge, maxcapacity = m.maxcapacity, batteries = m.batteries, items = {} }
            for j = 0, items:size() - 1 do
                local it = items:get(j)
                if it:getModData().PSR_maxCapacity then
                    w.items[#w.items + 1], w.items[#w.items + 2] = it, it:getCurrentUsesFloat()
                end
            end
            was[i] = w
        end
        local total, cap = stats(sys, live)
        if not total then return nil end
        if total <= 0 then return 0 end
        local left = total - ah
        if left < 1e-6 then left = 0 end
        dry = left <= 0
        sys:distributeCharge(live, left, cap)
        for i = 1, #live do
            local m = live[i]
            local u = m.maxcapacity > 0 and (held[i] - was[i].charge + m.charge) / m.maxcapacity or 0
            m:updateBatteries(m:getIsoObject():getContainer(), math.max(0, math.min(1, u)))
            if dry then m:updateGenerator(nil) end
            m:saveData(true)
        end
        return total - left
    end)
    if ok and k then return k end
    if was then pcall(restore, live, was, dry) end
    if not ok then mismatch(k) end
    return 0
end

local function inCover(pb, x, y, z)
    local r = pb and pb.PSR_coverRect
    return r and x >= r.x1 and x <= r.x2 and y >= r.y1 and y <= r.y2 and z >= r.z1 and z <= r.z2
end

-- The bank lighting (x, y, z) through PSR's cover of a whole building (its bounds plus 2, 3 floors down and 16 up,
-- PowerBankObject_Server.lua:373-388), which reaches past GeneratorTileRange: generator, gx, gy, gz
function S.find(x, y, z)
    local ok, g, gx, gy, gz = pcall(function()
        local sys = not broken and system()
        if not sys then return nil end
        if not has(sys, { "getLuaObjectCount", "getLuaObjectByIndex" }) then return mismatch("system index API") end
        for i = 0, sys:getLuaObjectCount() - 1 do -- PSR's server index starts at 0 (PowerBankSystem_Server.lua:152-156)
            local pb = sys:getLuaObjectByIndex(i)
            if inCover(pb, x, y, z) then
                local b = T.generatorAt(pb.x, pb.y, pb.z, nil)
                if b and T.solarBank(b) then return b, pb.x, pb.y, pb.z end
            end
        end
    end)
    if ok then return g, gx, gy, gz end
    mismatch(g)
    return nil
end

-- Whether the bank at gx, gy, gz still covers (x, y, z) (a cached S.find); PSR clears its cover while it is off (:1953)
function S.covers(gx, gy, gz, x, y, z)
    local ok, yes = pcall(function()
        local sys = not broken and system()
        return sys and inCover(sys:getLuaObjectAt(gx, gy, gz), x, y, z) or false
    end)
    return ok and yes or false
end
