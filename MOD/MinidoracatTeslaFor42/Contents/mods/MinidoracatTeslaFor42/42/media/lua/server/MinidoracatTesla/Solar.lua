-- A solar mod's battery bank pays for charging with its charge in Ah, not with the fuel the mod rewrites from that
-- charge on every pass (Chargers.lua T.solarKind). Two mods, one tile, each with its own lock-out:
-- - Plysken Solar Revolution (Workshop 3725311427, written against 6.10.2; issue #13): the loaded banks of the network
--   pay. PSR rereads a bank that stayed loaded from its battery items on every pass (PowerBankSystem_Server.lua:831-843),
--   so the items must carry what is taken, and PSR's next pass spreads the network's total back over every member by
--   capacity (distributeCharge), the unloaded ones too.
-- - Immersive Solar Arrays [B42 MP] (Workshop 3670551703, id ISA_42, 25.0.2; issue #14): one bank, no network. Its
--   record (the system's pb.charge) is what each 10-minute pass works from and writes to the items
--   (PowerBankSystem_Server.lua:273-291); it rereads the items on a battery move (0/20/60 ticks after, :217-240) and
--   daily (:250-264), so both are written. No cover: it lights GeneratorTileRange like any generator.
-- Neither mod's Lua is required (it may not be installed); one whose names do not match this pays nothing and powers no
-- charger.
if isClient() then return end
require "MinidoracatTesla/Chargers"
local T = MinidoracatTesla
local S = {}
T.Solar = S

-- network: g's bank and the banks that share its charge; stats: the Ah they can pay and their capacity; spread: the
-- records after `total - left` is taken; write: battery items to level u (w.items: the batteries read before).
-- PSR: its own network functions (PowerBankSystem_Shared.lua:437-454) and battery write, as its pass.
-- ISA: one bank. Its pass works from the record alone and writes it to the items (PowerBankSystem_Server.lua:273-291);
-- items and record part after a move its refresh has not counted yet (0-60 ticks, or never for a move it is not told
-- of) or a reload (its unloaded pass moves only the record) and with the same count and capacity neither can be told
-- from the other (Codex review 2026-12-13): it pays the lower of the two, and each loses what is taken. Its items are
-- written here, not through updateBatteries, which also drops refused items on the floor (PowerBankObject_Server.lua
-- :140-164), out of reach of restore.
local function isaStats(_, net, held)
    local p = net[1]
    if not p then return 0, 0 end -- not loaded / no container (banks)
    return math.max(0, math.min(p.charge, held[1])), p.maxcapacity
end
local function isaSpread(_, net, left, _, total) net[1].charge = math.max(0, net[1].charge - (total - left)) end
local function isaWrite(_, w, u)
    for j = 1, #w.items, 2 do w.items[j]:setCurrentUsesFloat(u) end
end
local K = {
    psr = { label = "PSR battery bank", gos = "psr_powerbank", capKey = "PSR_maxCapacity",
        sysApi = { "getLuaObjectAt", "getNetwork", "getNetworkStats", "distributeCharge" },
        bankApi = { "getIsoObject", "calculateBatteryStats", "updateBatteries", "updateGenerator", "saveData" },
        network = function(sys, pb) return sys:getNetwork(pb) end,
        stats = function(sys, net) return sys:getNetworkStats(net) end,
        spread = function(sys, net, n, m) sys:distributeCharge(net, n, m) end,
        write = function(m, _, u) m:updateBatteries(m:getIsoObject():getContainer(), u) end,
        -- PSR's consumption sandbox (PowerBankObject_Server.lua:185)
        mul = function()
            local psr = SandboxVars.PSR
            return (psr and tonumber(psr.consumptionMultiplier) or 100) / 100
        end },
    -- ISA has no consumption multiplier (user 2026-12-13 handoff)
    isa = { label = "ISA battery bank", gos = "isa_powerbank", capKey = "ISA_maxCapacity",
        sysApi = { "getLuaObjectAt" },
        bankApi = { "getIsoObject", "calculateBatteryStats", "updateGenerator", "saveData" },
        network = function(_, pb) return { pb } end, stats = isaStats, spread = isaSpread, write = isaWrite,
        mul = function() return 1 end },
}
local broken = {} -- per mod, set once for the session: its names no longer match these

-- Ah per kWh of bank g: a 12 V bank (user 2026-12-09), times its mod's consumption sandbox and ours
function S.ahPerKwh(g)
    local k = K[T.solarKind(g)]
    return k and 1000 / 12 * k.mul() * T.chargeFuelMul() or 0
end

local function mismatch(k, what)
    if not broken[k] then T.log(K[k].label .. ": " .. tostring(what) .. "; it powers no charger") end
    broken[k] = true
end
local function has(t, names)
    for i = 1, #names do if type(t[names[i]]) ~= "function" then return false end end
    return true
end
local function system(k) -- the mod's server system object, nil without it
    local gos = SGlobalObjects.getSystemByName(K[k].gos) -- SGlobalObjects.java:60-69
    return gos and gos:getModData()                    -- PSR PowerBankSystem_Server.lua:1170-1178, ISA :13-24
end

-- A bank whose battery count or capacity changed since its mod counted them is counted from its container: a move the
-- mod missed (in MP the server moves items in Java, Transaction.java:282-289, and only SP calls ISTransferAction
-- .transferItem, PSR's hook, ISInventoryTransferAction.lua:501-503, Patches.lua:66-77; ISA's MP refresh lags 0-60
-- ticks); the mod's next pass reads the container too (PowerBankSystem_Server.lua:816-843). With the same count and
-- capacity the record stands, as it may carry what the bank made out of reach, which PSR keeps on its first pass back
-- (same lines); a swap for a battery of the same capacity is then caught by S.take writing the batteries from what they
-- hold. Returns that Ah.
local function recount(m)
    local c, cap, n = m.charge, m.maxcapacity, m.batteries
    m:calculateBatteryStats(m:getIsoObject():getContainer())
    local held = m.charge
    if m.batteries == n and math.abs(m.maxcapacity - cap) < 1e-6 then m.charge, m.maxcapacity, m.batteries = c, cap, n end
    return held
end

-- The mod's system, the loaded banks of g's network and the Ah their batteries hold, when g supplies: switched on, its
-- backup generator not running (neither mod drains the bank then: PSR PowerBankObject_Server.lua:134, ISA :95)
local function banks(k, g)
    if broken[k] then return nil end
    local sys = system(k)
    if not (sys and has(sys, K[k].sysApi)) then return mismatch(k, "system API") end
    local pb = sys:getLuaObjectAt(g:getX(), g:getY(), g:getZ())
    if not pb then return nil end -- a tile the mod has not registered (yet): no power, not a mismatch
    if not pb.on or (pb.conGenerator and pb.conGenerator.ison) then return nil end
    local live, held = {}, {}
    for _, m in ipairs(K[k].network(sys, pb)) do
        if not (has(m, K[k].bankApi) and type(m.charge) == "number" and type(m.maxcapacity) == "number") then
            return mismatch(k, "bank API")
        end
        local iso = m:getIsoObject()
        if iso and iso:getContainer() then -- PSR skips a bank with no container (:1667, :1721), ISA (:283)
            live[#live + 1] = m
            held[#live] = recount(m)
        end
    end
    return sys, live, held
end

-- The network's totals; nil when they are no numbers, the mod then locked out (mismatch, not error(): one a pcall
-- catches still lands in the engine's error list, pitfalls.md)
local function stats(k, sys, live, held)
    local total, cap = K[k].stats(sys, live, held)
    if type(total) == "number" and type(cap) == "number" then return total, cap end
    mismatch(k, "network stats are no numbers")
end

-- Ah g's network can give now
function S.avail(g)
    local k = T.solarKind(g)
    if not k then return 0 end
    local ok, a = pcall(function()
        local sys, live, held = banks(k, g)
        return sys and (stats(k, sys, live, held)) or 0
    end)
    if not ok then mismatch(k, a) return 0 end
    return a
end

-- A write that failed partway, put back: the records, the batteries, and after a write that ran the bank dry its state
-- (the mod's own rule on the charge put back) and its copy on clients
local function restore(live, was, dry)
    for i = 1, #was do
        local m, w = live[i], was[i]
        m.charge, m.maxcapacity, m.batteries = w.charge, w.maxcapacity, w.batteries
        for j = 1, #w.items, 2 do w.items[j]:setCurrentUsesFloat(w.items[j + 1]) end
        if dry then pcall(m.updateGenerator, m, nil) end
        pcall(m.saveData, m, true)
    end
end

-- Take up to ah from g's network, shared by capacity; returns the Ah taken. Written as the mod's pass writes it (PSR
-- PowerBankSystem_Server.lua:907-912, ISA :282-291) minus updateGenerator, which in PSR rescans the building's cover on
-- every call (PowerBankObject_Server.lua:1886-1894) and in ISA resets the fuel (:353): only when the bank runs dry, the
-- mods' rule for an empty bank; ISA's charge sprite follows on its next pass.
-- The batteries get what they hold minus what the record lost, not the record: after a swap the mod missed (any swap
-- for the same capacity in MP, see recount), PSR's next pass rereads them (:831-843); a bank just back keeps its record
-- on that pass and PSR rewrites them from it. shortcut (PSR): clamped to empty and full, so batteries swapped for
-- emptier ones before PSR's next pass give the car up to the charge swapped out, each time a player does it; telling a
-- bank that stayed loaded from one just back (PSR's psrWasReachable is local to its file) would let such a bank pay from
-- them. ISA pays the lower of record and batteries (K.isa above). A write that fails partway is put back (restore): the
-- car got nothing, so the bank pays nothing.
function S.take(g, ah)
    local k = T.solarKind(g)
    if ah <= 0 or not k then return 0 end
    local live, was, dry
    local ok, got = pcall(function()
        local sys, held
        sys, live, held = banks(k, g)
        if not sys then return 0 end
        was = {}
        for i = 1, #live do -- the records and the mod's batteries (its own count's test), not other items
            local m = live[i]
            local items = m:getIsoObject():getContainer():getItems()
            local w = { charge = m.charge, maxcapacity = m.maxcapacity, batteries = m.batteries, items = {} }
            for j = 0, items:size() - 1 do
                local it = items:get(j)
                if it:getModData()[K[k].capKey] then
                    w.items[#w.items + 1], w.items[#w.items + 2] = it, it:getCurrentUsesFloat()
                end
            end
            was[i] = w
        end
        local total, cap = stats(k, sys, live, held)
        if not total then return nil end
        if total <= 0 then return 0 end
        local left = total - ah
        if left < 1e-6 then left = 0 end
        dry = left <= 0
        K[k].spread(sys, live, left, cap, total)
        for i = 1, #live do
            local m = live[i]
            local u = m.maxcapacity > 0 and (held[i] - was[i].charge + m.charge) / m.maxcapacity or 0
            K[k].write(m, was[i], math.max(0, math.min(1, u)))
            if dry then m:updateGenerator(nil) end
            m:saveData(true)
        end
        return total - left
    end)
    -- Only a committed drain ends service for other chargers on these PSR banks.
    if ok and got then return got, dry and k == "psr" and live or nil end
    if was then pcall(restore, live, was, dry) end
    if not ok then mismatch(k, got) end
    return 0
end

-- Does PSR bank pb light (x, y, z) through its cover (issue #24): lit, inside it. The cover is a whole building's bounds
-- plus 2, 3 floors down (never below the ground floor) and 16 up (PowerBankObject_Server.lua:373-388). Each square of
-- it that exists and holds no generator is written as a generator position into that square's own chunk (:437-548), and
-- the engine powers a square from any position its 8x8 chunk holds, by the generator range (IsoChunk.java:5157-5170):
-- so past the cover's edge up to the chunk's, and down into a basement.
local function lights(pb, x, y, z)
    local r = pb and pb.PSR_coverRect
    if not r then return false end
    local cx, cy = math.floor(x / 8) * 8, math.floor(y / 8) * 8 -- Kahlua's % truncates: wrong below 0
    for px = math.max(r.x1, cx), math.min(r.x2, cx + 7) do
        for py = math.max(r.y1, cy), math.min(r.y2, cy + 7) do
            for pz = r.z1, r.z2 do
                -- IsoGenerator.java:720-726; its floor range is the engine's own copy, read from the sandbox only when a
                -- generator is made (:94-115), so no cut by SandboxVars here
                if IsoGenerator.isPoweringSquare(px, py, pz, x, y, z) then
                    local sq = getCell():getGridSquare(px, py, pz)
                    if sq and not sq:getGenerator() then
                        return true, x >= r.x1 and x <= r.x2 and y >= r.y1 and y <= r.y2 and z >= r.z1 and z <= r.z2
                    end
                end
            end
        end
    end
    return false
end

-- The PSR bank lighting (x, y, z) through its cover (lights), which reaches past GeneratorTileRange: generator, gx, gy,
-- gz. The nearest whose cover takes the square in, else the nearest that lights it past its edge. ISA has no cover.
function S.find(x, y, z)
    local ok, g, gx, gy, gz = pcall(function()
        local sys = not broken.psr and system("psr")
        if not sys then return nil end
        if not has(sys, { "getLuaObjectCount", "getLuaObjectByIndex" }) then return mismatch("psr", "system index API") end
        local best, bx, by, bz, bd
        for i = 0, sys:getLuaObjectCount() - 1 do -- PSR's server index starts at 0 (PowerBankSystem_Server.lua:152-156)
            local pb = sys:getLuaObjectByIndex(i)
            local lit, inside = lights(pb, x, y, z)
            local d = lit and (pb.x - x) ^ 2 + (pb.y - y) ^ 2 + (pb.z - z) ^ 2 + (inside and 0 or 1e12)
            if lit and (not bd or d < bd) then
                local b = T.generatorAt(pb.x, pb.y, pb.z, nil)
                if b and T.solarKind(b) == "psr" then best, bx, by, bz, bd = b, pb.x, pb.y, pb.z, d end
            end
        end
        return best, bx, by, bz
    end)
    if ok then return g, gx, gy, gz end
    mismatch("psr", g)
    return nil
end

-- Whether the PSR bank at gx, gy, gz still lights (x, y, z) through its cover (a cached S.find); PSR clears its cover
-- while it is off (PowerBankObject_Server.lua:2019-2024)
function S.covers(gx, gy, gz, x, y, z)
    local ok, yes = pcall(function()
        local sys = not broken.psr and system("psr")
        if not sys then return false end
        if not has(sys, K.psr.sysApi) then return mismatch("psr", "system API") end
        return lights(sys:getLuaObjectAt(gx, gy, gz), x, y, z)
    end)
    if ok then return yes end
    mismatch("psr", yes)
    return false
end
