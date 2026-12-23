-- Charging: plug / unplug, time-difference settlement, grid first then generator fuel, cable length, relink after
-- restart, and the charge commands. No OnTick: EveryOneMinute is one comparison unless a settle is due (a game minute,
-- not ten: a Supercharger books about 4 kWh a minute, so a due settle (target, shut-off, dry generator) is late by at
-- most one minute; main agent 2026-11-09).
-- Link state lives in the battery part modData `chg` (architecture.md section 4); the charger Lua object only holds vid.
if isClient() then return end
require "MinidoracatTesla/Chargers"
require "MinidoracatTesla/Battery"
require "MinidoracatTesla/ChargerSystem"
require "MinidoracatTesla/Solar"
require "MinidoracatTesla/LiveWire"
require "TimedActions/ISActivateGenerator" -- wrapped below (aroundGenerator), as Powershare.lua requires its own

local T = MinidoracatTesla
local B = T.Battery
local LW = T.LiveWire
local C = T.Charge or {} -- client/ChargerMenu.lua adds the queue helpers to the same table in SP
T.Charge = C

C.DEFAULT_TARGET = 90
C.MAX_STEP_H = 1      -- re-settle at least hourly: generator switched off, car towed away, power back
C.RETRY_H = 1 / 6     -- charger square not loaded yet, or the Cybertruck it ran on (C.settle chg.hold): try again then
C.LW_STEP_H = 1 / 6   -- charging on Live Wire: its step (LW_Simulation.lua EveryTenMinutes), so a cut circuit or a
                      -- changed load is seen within it
local HUGE = 1e30

local active, activeCount, nextDueHour = {}, 0, HUGE -- active[luaObject] = due world hour

local function sys() return SMinidoracatTeslaChargerSystem and SMinidoracatTeslaChargerSystem.instance end

-- nextDueHour stays the exact minimum; the O(active) rescan only runs on settles, never in the idle path
local function recompute()
    nextDueHour = HUGE
    for _, d in pairs(active) do
        if d < nextDueHour then nextDueHour = d end
    end
end
function C.schedule(o, due)
    local old = active[o]
    if old == nil then activeCount = activeCount + 1 end
    active[o] = due
    if due <= nextDueHour then nextDueHour = due
    elseif old ~= nil and old <= nextDueHour then recompute() end
end
local draws = {} -- draws[luaObject] = { key = supplier keyId, kw = charging share }: cars a Cybertruck feeds (supplyKw)
function C.unschedule(o)
    draws[o] = nil
    local old = active[o]
    if old == nil then return end
    active[o] = nil
    activeCount = activeCount - 1
    if old <= nextDueHour then recompute() end
end
function C.activeCount() return activeCount end
function C.nextDue() return nextDueHour end

-- world hour when grid power ends: doesPowerGridExist is worldAgeDays <= ElecShutModifier (SandboxOptions.java:1290-1292),
-- worldAgeDays = hours/24 + (TimeSinceApo-1)*30 (GameTime.java:897-899)
function C.gridOffHour()
    local shut = SandboxVars.ElecShutModifier
    if type(shut) ~= "number" then return HUGE end
    return (shut - (getSandboxOptions():getTimeSinceApo() - 1) * 30) * 24
end

-- world hour the grid powers this charger until (-HUGE = never had it): T.gridReaches (Chargers.lua: the fridge rule,
-- a Mobile Connector only indoors, a Supercharger the gas pump rule: any square not isNoPower, ItemContainer.java:2347-2349)
local function gridUntil(kind, sq)
    return T.gridReaches(kind, sq) and C.gridOffHour() or -HUGE
end

-- LG Extended Electricity (Workshop 3779562002) when it is on, else nil. Its range takeover sets GeneratorTileRange to 1
-- (LGEEGrid.lua:8552-8596) and it lights a generator's own circle and the buildings it is wired into itself, through
-- relay positions with no generator on them (LGEECore.lua:1-47), so the sandbox-range scan below finds none (issue #4).
local function lg()
    local L = LGEE
    return L and L.eachKnownGenerator and L.buildingReached and L.generatorVertical and L.generatorRange and L.reaches
        and L.isExtended and L.getOption and L.getOption("Enabled") == true and L or nil
end
C.lg = lg

-- A switch changed what LG lights (a generator wired, a cord, a breaker, a machine filed or dropped): every plugged-in
-- charger settles again once LG's sweep is done (EveryOneMinute below; LGEE.sweepPending, LGEEGrid.lua:6430-6432: on a
-- big world a sweep runs over several ticks, :6396-6406).
local lgPending = false
function C.lgSwitched()
    if lg() then lgPending = true end
end

-- What LG may wire round charger square sq, gathered once per search (every candidate asks the same): the BuildingDefs
-- of the squares within its ExteriorReach apron (LGEECore.lua:1689-1693; LGEEGrid.lua:2824), and for squares no def
-- covers the sealed, roofed player-built regions (the engine's rule, LGEERegions.lua:39-45), asked of the region graph,
-- which keeps a square whose chunk is not loaded too (:141-159), as the 8x8 boxes of their chunk regions (one z layer
-- each). The graph holds levels 0..31 only (IsoRegions.java:245-246 indexes by z, DataChunk.java:124-126): a basement
-- asks the defs alone.
local function lgAround(L, sq)
    local a = L.exteriorReach and L.exteriorReach() or 1
    local sx, sy, sz, cell = sq:getX(), sq:getY(), sq:getZ(), getCell()
    local regions = L.rectReaches and IsoRegions and sz >= 0 and sz < 32
    local defs, boxes, seen, mg = {}, {}, {}, nil
    for dx = -a, a do
        for dy = -a, a do
            local s = cell:getGridSquare(sx + dx, sy + dy, sz)
            local b = s and s:getBuilding()
            local def = b and b:getDef()
            if not s then -- not loaded: the meta-grid still knows a map building's rooms (IsoMetaGrid.java:355-358)
                mg = mg or getWorld():getMetaGrid()
                local room = mg:getRoomAt(sx + dx, sy + dy, sz)
                def = room and room:getBuilding()
            end
            if def then
                if not seen[def] then seen[def] = true; defs[#defs + 1] = def end
            elseif regions then
                local region = IsoRegions.getIsoWorldRegion(sx + dx, sy + dy, sz)
                local id = region and region:isEnclosed() and region:getRoofedPercentage() >= 0.5 and region:getID()
                local crs = id and not seen[id] and region:getChunkRegions()
                if id then seen[id] = true end
                for j = 0, (crs and crs:size() or 0) - 1 do
                    local cr = crs:get(j)
                    local dc = cr and cr:getDataChunk()
                    if dc then boxes[#boxes + 1] = { cr:getzLayer(), dc:getChunkX() * 8, dc:getChunkY() * 8 } end
                end
            end
        end
    end
    return { defs = defs, boxes = boxes }
end

-- Does LG wire generator g at (x, y, z) into a structure round the charger (lgAround): a map building with any room in
-- its range (every level, LGEECore.lua:2245-2265), or a player-built region with a chunk box in its circle on its
-- levels (LG's own test, LGEERegions.lua:106-118, without listing every region round g). Every one round the square is
-- asked, not the first found (two in reach of one corner).
local function lgWired(L, x, y, z, around, r)
    local r2 = r * r
    for i = 1, #around.defs do
        if L.buildingReached(around.defs[i], x, y, z, r2, nil) then return true end
    end
    local v = L.generatorVertical()
    for i = 1, #around.boxes do
        local b = around.boxes[i]
        if math.abs(b[1] - z) <= v and L.rectReaches(b[2], b[3], 8, 8, x, y, r2) then return true end
    end
    return false
end

-- Does LG light the charger square (ctx.sq) from running generator g at (x, y, z): its own circle (GeneratorRange,
-- vertical GeneratorVerticalRange; LG draws it round every running machine it knows, a tripped one too,
-- LGEEGrid.lua:5925-5970, and round a solar bank that is on, LGEEGrid.lua:5974-6045 in LG 1.11.5), or the structure
-- the charger is in when g is wired into it and its breaker is not tripped (lgWired; ctx.around gathered on the first
-- such ask; never a bank: LG's isExtended is false for one). Cords are not followed: a charger lit only through one
-- finds no generator (nopower).
local function lgPowers(L, g, x, y, z, ctx)
    local sq, r = ctx.sq, L.generatorRange()
    if L.reaches(x, y, z, sq:getX(), sq:getY(), sq:getZ(), r * r, L.generatorVertical()) then return true end
    if not L.isExtended(g) or (L.isTripped and L.isTripped(g)) then return false end
    local own = sq:getBuilding() -- the charger's own building first: one ask, no apron (a cached generator's usual case)
    local def = own and own:getDef()
    if def and L.buildingReached(def, x, y, z, r * r, nil) then return true end
    ctx.around = ctx.around or lgAround(L, sq)
    return lgWired(L, x, y, z, ctx.around, r)
end

-- LG's registry of generator squares (LGEE.eachKnownGenerator, LGEEGrid.lua:742-746, server side; unloaded ones too):
-- the nearest running one that lights the charger (lgPowers), a PSR bank too (LG keeps banks in that registry and
-- gives one back the circle its range takeover took, LGEEGrid.lua:5974-6045; e2e psr-lg-charge-sp). Another mod's
-- solar bank never pays (T.generatorAt), nor a generator whose chunk is not loaded (no object to take fuel from): then
-- nopower, as before.
-- shortcut: of the ones that light it, the nearest when found; it keeps paying while it lights the charger, as vanilla
-- keeps the first it found (findGenerator's cache), not the one LG's circuit bills (LG keeps that internal)
local function lgGenerator(L, o, ctx, skip)
    local best, bx, by, bz, bd
    L.eachKnownGenerator(function(_, p)
        local dx, dy, dz = p.x - o.x, p.y - o.y, p.z - o.z
        local d = dx * dx + dy * dy + dz * dz
        if bd and d >= bd then return end
        local g = T.generatorAt(p.x, p.y, p.z, skip)
        if g and lgPowers(L, g, p.x, p.y, p.z, ctx) then best, bx, by, bz, bd = g, p.x, p.y, p.z, d end
    end)
    if best then o.gx, o.gy, o.gz = bx, by, bz end
    return best
end

-- The generator the charger runs on, cached square first. On the wiring with generator power (T.wiredPower) one scan
-- of the generator range, the circle vanilla powers (IsoGenerator.isPoweringSquare, IsoGenerator.java:720-726), then
-- with LG on its registry (lgGenerator), so the fuel comes from a generator that is powering it; otherwise only one
-- plugged straight in: a running generator within genTiles of a Mobile Connector or a Supercharger (T.directGenerator,
-- decisions.md 2026-10-28; sc-contract). A cached generator outside genTiles only counts while the square is on wired
-- power and in the generator range, with LG on where LG lights it, a PSR bank also where its cover does (below). skip: the
-- plugged car's own Powershare record (Chargers.lua T.generatorAt): so its own truck never counts as other power for
-- Powershare (C.settle -> PS.update).
-- ponytail: square scan (41x41x7 at defaults) only when the cache misses; keep a generator index if it shows up in profiles
function C.findGenerator(o, sq, skip)
    local wired = T.wiredPower(o.kind, sq)
    local L = wired and lg()
    local ctx = L and { sq = sq }
    if o.gx then
        local r = T.Chargers[o.kind].genTiles
        local direct = r and o.gz == o.z and math.abs(o.gx - o.x) <= r and math.abs(o.gy - o.y) <= r
        -- before generatorAt: a PSR whose names no longer match is shut out here, and its bank then powers nothing
        local lit = wired and T.Solar.covers(o.gx, o.gy, o.gz, o.x, o.y, o.z)
        local g = (wired or direct) and T.generatorAt(o.gx, o.gy, o.gz, skip)
        -- a generator found there now powers the charger only inside the generator range, with LG on where LG lights it
        -- (a PSR bank in range, or where LG lights it), a PSR bank also through its cover (S.find): something else standing
        -- on that tile later does not
        local gr, gvr = SandboxVars.GeneratorTileRange or 20, SandboxVars.GeneratorVerticalPowerRange or 3
        local inRange = math.abs(o.gz - o.z) <= gvr and (o.gx - o.x) ^ 2 + (o.gy - o.y) ^ 2 <= gr * gr
        local bank = g and T.solarBank(g)
        if g and (direct or (bank and lit)
            or (L and lgPowers(L, g, o.gx, o.gy, o.gz, ctx)) or ((bank or not L) and inRange)) then
            return g
        end
        o.gx, o.gy, o.gz = nil, nil, nil
    end
    if wired then
        local r = SandboxVars.GeneratorTileRange or 20
        local vr = SandboxVars.GeneratorVerticalPowerRange or 3
        for z = o.z - vr, o.z + vr do
            for x = o.x - r, o.x + r do
                for y = o.y - r, o.y + r do
                    local dx, dy = x - o.x, y - o.y
                    local g = dx * dx + dy * dy <= r * r and T.generatorAt(x, y, z, skip)
                    if g then o.gx, o.gy, o.gz = x, y, z; return g end
                end
            end
        end
        local g = L and lgGenerator(L, o, ctx, skip)
        if g then return g end
        -- a PSR bank lighting the whole building past the generator range (Solar.lua S.find)
        local bx, by, bz
        g, bx, by, bz = T.Solar.find(o.x, o.y, o.z)
        if g then o.gx, o.gy, o.gz = bx, by, bz; return g end
    end
    local g, x, y = T.directGenerator(o.kind, o.x, o.y, o.z, skip)
    if g then o.gx, o.gy, o.gz = x, y, o.z end
    return g
end

-- What powers charger o for car v once the grid is off, or nil: "livewire", the Live Wire network snapshot that
-- supplies it (LiveWire.lua; before any generator, user 2026-12-10); "generator", g; "solar", a PSR or ISA battery bank
-- g, paid in charge (Solar.lua); "powershare", the Cybertruck whose hidden generator powers the house (Powershare.lua; user
-- 2026-10-30 "幫別台特斯拉充電"); "outlet", the Cybertruck whose bed outlet it sits by (Chargers.lua T.bedOutlet). v's
-- own Powershare never counts (plan 4.1: it never charges itself), nor one whose car is not loaded or is at its
-- discharge limit (nobody pays).
function C.source(o, sq, v)
    local snap = LW.supply(o, o:getIsoObject(), sq)
    if snap then return "livewire", snap end
    local part = B.part(v)
    local ps = part and part:getModData().ps
    local g = C.findGenerator(o, sq, ps and ps.gx and ps or nil)
    local PS = T.Powershare
    if g then
        if not T.isPowershare(g) then return T.solarBank(g) and "solar" or "generator", g end
        local sup = PS and PS.carOf(g)
        if sup and PS.avail(sup) > 0 then return "powershare", sup end
    end
    local sup = T.bedOutlet(o.kind, o.x, o.y, o.z, v)
    if sup then return "outlet", sup end
    return nil
end
local function fromCar(src) return src == "powershare" or src == "outlet" end

-- A Cybertruck by its keyId (the same across loads; vehicle ids are handed out again every load, BaseVehicle.java:
-- 793-801), loaded right now, or nil. supIds is kept as trucks supply (supplyKw) and load (Powershare.lua).
C.supIds = C.supIds or {}
function C.carByKey(key)
    local v = key and getVehicleById(C.supIds[key] or -1)
    if v and v:getKeyId() == key then return v end
    return nil
end

-- kW Cybertruck sup's supply `src` has left for charger o: Powershare at most T.PS_KW, the bed outlet T.OUTLET_KW (both
-- times the charging speed sandbox like every charger's kw), less what the others it charges hold (draws).
local function shareLeft(o, key, src)
    local used = 0
    for o2, d in pairs(draws) do
        if o2 ~= o and d.key == key then used = used + d.kw end
    end
    return math.max(0, (src == "powershare" and T.PS_KW or T.OUTLET_KW) * T.chargeMul() - used)
end
-- kW the Cybertruck chg runs on (chg.sup, chg.power) has left for a car holding none of it: a full one (C.settle gives
-- its share back), that gets one at its next settle. 0: the others hold it all, or the truck is not loaded or at its
-- discharge limit (Thruster.lua H.applyRefill: a full car's refill is charged back only with some left)
function C.supplyLeft(chg)
    local sup = C.carByKey(chg.sup)
    if not (sup and T.Powershare and T.Powershare.avail(sup) > 0) then return 0 end
    return shareLeft(nil, chg.sup, chg.power)
end
-- The charging kW charger o gets from sup from now on (0: the others hold it all; the car still runs on sup). A car
-- full or stopped holds 0 (C.settle). ponytail: first come first served; a share another car gave back reaches this
-- one from its next settle on (hourly at most), never for the stretch already run (C.settle wasKw).
local function supplyKw(o, sup, src, kw)
    local key = sup:getKeyId()
    C.supIds[key] = sup:getId()
    local k = math.min(kw, shareLeft(o, key, src))
    draws[o] = { key = key, kw = k }
    return k
end
-- kW Cybertruck sup is charging other cars with now (the app's Powershare page)
function C.drawnKw(sup)
    local key, kw = sup:getKeyId(), 0
    for _, d in pairs(draws) do
        if d.key == key then kw = kw + d.kw end
    end
    return kw
end
-- Take up to kwh from Cybertruck sup's pack, down to its discharge limit, for a car it charges (or runs, chg.fed): what
-- one car gets the other loses, kWh for kWh. Powershare: the house's use up to now is booked first (Powershare.touch),
-- then the generator's fuel follows the pack. Returns the kWh taken.
function C.takeFrom(sup, src, kwh)
    local PS = T.Powershare
    local part = B.part(sup)
    if src == "powershare" then PS.touch(sup) end
    local k = math.min(kwh, PS.avail(sup, part))
    if k <= 0 then return 0 end
    B.set(sup, part, B.kwh(part) - k)
    if src == "powershare" then PS.touch(sup) end
    return k
end

-- Settle the chargers Cybertruck sup feeds (before its supply changes: they book up to now with it), then those
-- within r tiles (Chebyshev) of x, y and vr floors of z (after it changed: they take it from now on; before it, the
-- ones waiting for it after a restart, when draws is empty). Event-time only.
function C.settleSupplied(sup)
    local key, list = sup:getKeyId(), {}
    for o, d in pairs(draws) do
        if d.key == key then list[#list + 1] = o end
    end
    local now = T.hours()
    for i = 1, #list do
        local ok, err = pcall(C.settle, list[i], now)
        if not ok then T.log("settle for a supply change failed: " .. tostring(err)) end
    end
end
function C.settleAround(x, y, z, r, vr, ...)
    local except = ...
    local list = {}
    for o in pairs(active) do
        if math.abs(o.x - x) <= r and math.abs(o.y - y) <= r and math.abs(o.z - z) <= vr then list[#list + 1] = o end
    end
    local now = T.hours()
    for i = 1, #list do
        if T.chargerCar(list[i], list[i].x, list[i].y, list[i].z) ~= except then
            local ok, err = pcall(C.settle, list[i], now)
            if not ok then T.log("settle for a supply change failed: " .. tostring(err)) end
        end
    end
end

-- The charger's tile shows whether a cable is in it (decisions.md 2026-11-09: the gun in its holster when idle, out of
-- it when plugged; Chargers.lua `sprites` / `busy`; the Mobile Connector has one tile). Swapped only when it changes:
-- setSpriteFromName (IsoThumpable also takes it as closedSprite, the one it saves, IsoThumpable.java:372-375,616-618),
-- then on a server UpdateItemSprite to the clients (IsoObject.java:4618-4659, as SRainBarrelGlobalObject.lua:100-101;
-- the client sets the sprite and RecalcAllWithNeighbours, GameClient.java:1122-1166). Neither touches the three
-- blocking fields Chargers.lua turns off at placing, and both tiles carry the same flags, so nothing to recalc here.
-- iso: the charger's IsoObject when the caller has it (a chunk loading: its squares may not be in the cell's grid yet,
-- IsoChunk.java:3799-3829, so o:getIsoObject() may not find it)
-- o.removing (C.onChargerRemoved): the charger is leaving its square, keep its tile whatever path asks (the unplug's
-- own settle can stop it again with "pack"). Its UpdateItemSprite is reliable but unordered (PacketTypes.java:517,
-- 628-647) and the client applies it by square index (GameClient.java:1133-1141): arriving after RemoveItemFromSquare
-- (sent first on a sledgehammer, GameServer.java:2990-2998) it would paint whatever object took that index. A
-- picked-up item keeps the plugged tile; it goes down idle (Chargers.lua removeComponentsBeforePlacing).
function C.setBusy(o, busy, ...)
    local iso = ...
    if o and o.removing then return end
    iso = iso or (o and o:getIsoObject())
    local info = iso and T.chargerInfo(iso)
    local set = info and T.Chargers[info.kind][busy and "busy" or "sprites"]
    local name = set and set[info.facing]
    if not name or iso:getSprite():getName() == name then return end
    iso:setSpriteFromName(name)
    if isServer() then iso:transmitUpdatedSpriteToClients() end
end

function C.unlink(o)
    C.unschedule(o)
    if o.vid then
        -- false, not nil: the update packet only carries keys that have a value, so nil would leave the client's old vid
        -- (CGlobalObjectSystem.java:62-70 rawsets only what arrives)
        o.vid = false
        o:updateOnClient()
    end
    C.setBusy(o, false)
    LW.report(o, o:getIsoObject(), 0) -- Live Wire stops billing it
end

-- A charger's tile loads (ChargerSystem.lua; a placed one, IsoThumpable or the Wall Connector's IsoObject, goes down
-- idle already: Chargers.lua removeComponentsBeforePlacing).
-- Its car already relinked (the car's chunk loaded first, or a save from before the plugged tiles, whose Wall
-- Connector shows the idle one): plugged tile. Loaded plugged with no car yet: the car's own load relinks it
-- (C.relink); still none C.RETRY_H later, that settle (o.loadCheck, cleared by any settle that finds the car) shows the
-- idle tile: the car was deleted or blew up with its cable in. Restart or a chunk loading again in the same session
-- alike (vid may still name the gone car).
function C.onChargerLoaded(o, iso)
    if T.chargerCar(o, o.x, o.y, o.z) then return C.setBusy(o, true, iso) end
    local info = T.chargerInfo(iso)
    if not (info and info.busy) then return end
    o.loadCheck = true
    C.schedule(o, T.hours() + C.RETRY_H)
end

-- Sentry standby and the car fridge (Fridge.lua) are booked on events (Sentry.settle, Fridge.settle) with the power
-- state they ran under (Battery.onCharger), so settle them before that state changes: every charging settle, and
-- before the link goes. Both on one pack go together (Fridge.lua F.settleAll: neither takes the stretch alone).
local function settleSentry(vehicle, now, freeUntil)
    local f = T.Fridge and T.Fridge.settleAll or T.Sentry and T.Sentry.settle
    if f then f(vehicle, now, freeUntil) end
end

-- The Cybertruck that fed chg (chg.sup) and how its supply stands since the last settle (chg.last): away = not all
-- there (not loaded, or its Powershare generator's square not loaded: the car waits for it, C.settle chg.hold);
-- ended = its supply to some charger may have ended at an hour nobody saw (brokeAt after chg.last: it moved, C.noteMove,
-- or its outlet / tailgate / Powershare / an AC cable cut it, Powershare.lua PS.broke), or it is not where it stood
-- then (more than 0.5 tile: pushed, towed, teleported with no part update). Returns sup or nil, ended, away.
function C.supplyEnded(chg)
    local sup = chg.sup and C.carByKey(chg.sup)
    if not sup then return nil, true, true end
    if chg.power == "powershare" and T.Powershare.genAway(sup) then return sup, true, true end
    local broke = B.part(sup) and B.part(sup):getModData().brokeAt
    if broke and broke > (chg.last or 0) then return sup, true, false end
    if chg.supX and (math.abs(sup:getX() - chg.supX) > 0.5 or math.abs(sup:getY() - chg.supY) > 0.5) then return sup, true, false end
    return sup, false, false
end

-- A supplier truck's parts update (Battery.lua; parts update while someone sits in the driver's seat, the motor runs,
-- camping, an alarm or the mechanics window is open, BaseVehicle.java:3507-3511): it rolls (over 0.5 km/h; an MP
-- server may read 0, Battery.lua B.summonKm) or stands over 0.5 tile from where the last update saw it ->
-- md.brokeAt. Catches driving off and back to the same spot between two settles. A VirtualVehicle (SP, an id handed
-- back to the pool, VirtualVehicle.java:40-42,139-145) is skipped; an id now on another truck (keyId) starts over.
local lastPos = {} -- vehicle id -> { keyId, x, y } at its last update (this session; cleared when a car loads)
function C.noteMove(v, part)
    if not instanceof(v, "BaseVehicle") then return end
    local id, key, x, y = v:getId(), v:getKeyId(), v:getX(), v:getY()
    local p = lastPos[id]
    if p and p[1] == key then
        if math.abs(v:getCurrentSpeedKmHour()) > 0.5 or math.abs(p[2] - x) > 0.5 or math.abs(p[3] - y) > 0.5 then
            part:getModData().brokeAt = T.hours()
        end
        p[2], p[3] = x, y
    elseif p then
        p[1], p[2], p[3] = key, x, y
    else
        lastPos[id] = { key, x, y }
    end
end

-- World hour Sentry's standby on a Cybertruck's supply was free until (C.powerUntil and C.settle): `away` (not all
-- there yet) -> now: it goes into chg.fed and the settle that sees the truck decides who pays (C.payFed); `ended` ->
-- at most C.MAX_STEP_H past the last settle, then the car's own pack; else now.
function C.carFreeUntil(chg, now, ended, away)
    if away or not ended then return now end
    return math.min(now, math.min(chg.last or now, now) + C.MAX_STEP_H)
end

-- World hour the charger power recorded in chg (chg.power, Battery.onCharger) lasted until, as of `now`; nil = none.
-- Grid: the shut-off hour, which an unloaded car can pass between two settles, unless a generator took over then
-- (`generator`: C.settle found one; nil = not looked up, e.g. a sentry event between two settles: after the shut-off
-- the charger has power only from a generator, through the wiring or plugged straight in, Chargers.lua). Generator:
-- up to now. A Cybertruck (powershare / outlet): C.carFreeUntil. Every Sentry booking (settles, events, unplugging)
-- goes through here.
-- A generator counts as running the whole stretch since the last settle: fuel running out while charging is scheduled
-- (C.settle), and switching one on or off by hand settles the chargers around it before and after (the
-- ISActivateGenerator wrap below). ponytail: one that stops without that action (vanilla: out of fuel while nothing
-- charges, condition 0, fire, explosion, IsoGenerator.java:216,222,249,253; picked up; another mod) is not seen until
-- the next settle (at most C.MAX_STEP_H): the charge since the last settle is not booked (src nil then), and Sentry's
-- standby and the car's own loads for that stretch are free (chg.power was "generator": up to now; chg.fed dropped).
function C.powerUntil(chg, now, ...)
    local generator = ...
    if not chg or not chg.power then return nil end
    if fromCar(chg.power) then
        local _, ended, away = C.supplyEnded(chg)
        return C.carFreeUntil(chg, now, ended, away)
    end
    local off = chg.power == "grid" and C.gridOffHour()
    if not off or now <= off then return now end
    if generator == nil then
        local sq = getCell():getGridSquare(chg.x, chg.y, chg.z)
        generator = sq ~= nil and (T.wiredPower(chg.kind, sq) or T.directGenerator(chg.kind, chg.x, chg.y, chg.z) ~= nil)
    end
    return generator and now or off
end

-- chg.fed: the car's own loads that ran on its charger's power since the last settle (Battery.draw, Sentry.settle).
-- Cybertruck sup (its supply src) pays `share` of it (1; the capped hour's part of the stretch), down to its limit;
-- whatever nobody pays (the limit, a truck still away, the rest past the cap) comes off the car's own pack: they ran,
-- nothing is made up. Generators: C.settle bills their fuel itself.
function C.payFed(v, part, chg, sup, src, share)
    local fed = chg.fed
    if not fed then return end
    chg.fed = nil
    local paid = sup and C.takeFrom(sup, src, fed * share) or 0
    -- unclamped: a kit paying the pack back in B.set moves this by what it gives back, the debt below 0 included
    if fed - paid > 1e-9 then B.set(v, part, B.kwh(part) - (fed - paid)) end
end

-- The Roadster Rocket's air tank refilled up to now (server Thruster.lua H.settle): the pack pays it, plugged in or
-- not, so C.settle books it before the charge it adds (the source, a shut-off, a generator's fuel, a Cybertruck's cap
-- are the charge's books). Not while a thruster action runs (its end books it); the caller transmits.
local function settleAir(v, part)
    local H = T.Thruster
    local thr = part:getModData().thr
    if not (H and H.settle and H.conf(v)) or (type(thr) == "table" and thr.busy) then return end
    H.settle(v, part)
end

-- The link goes: the stretch since the last settle is booked without a generator taking over after the grid shut-off
-- (C.powerUntil with generator = false): on load with the charger gone or taken (relink) a powered square no longer
-- says this car had a charger. ponytail: a car pulled out of reach after the shut-off pays that bit itself. Its
-- chg.fed is settled first (C.payFed): a Cybertruck's share as in C.settle, a generator's left to the car itself.
local function clearChg(vehicle, part)
    local now = T.hours()
    -- the record goes whatever the sentry booking does: a stale record holds the car in Park (CheckOperate.Battery)
    local ok, err = pcall(function()
        local chg = part:getModData().chg
        settleSentry(vehicle, now, C.powerUntil(chg, now, false))
        if chg and chg.fed then
            local sup, ended, away
            if fromCar(chg.power) then sup, ended, away = C.supplyEnded(chg) end
            local h = now - math.min(chg.last or now, now)
            local share = ended and h > C.MAX_STEP_H and C.MAX_STEP_H / h or 1
            C.payFed(vehicle, part, chg, not away and sup or nil, chg.power, share)
        end
    end)
    if not ok then T.log("sentry / own loads before unplug failed: " .. tostring(err)) end
    -- a thruster refill's loan this charger did not charge back yet goes with the cable: worn (Thruster.lua); its own
    -- call, so an error in the bookings above does not drop it
    ok, err = pcall(function()
        local chg = part:getModData().chg
        local loan = chg and chg.loan
        if loan then
            chg.loan = nil -- cleared first: an error in the booking does not book it again later
            B.wearKwh(vehicle, part, loan)
        end
    end)
    if not ok then T.log("thruster refill loan before unplug failed: " .. tostring(err)) end
    local raised = (part:getModData().chg or {}).wing
    part:getModData().chg = nil
    vehicle:transmitPartModData(part)
    -- unplugged: a Cybertruck's Powershare stops (plan 4: "拔線"), its bed outlet may supply again
    local PS = T.Powershare
    if PS then
        ok, err = pcall(PS.unplugged, vehicle, part)
        if not ok then T.log("powershare after unplug failed: " .. tostring(err)) end
    end
    -- the Roadster Rocket's wing the cable raised goes down again (Liftgate.lua L.chargeWing)
    if raised then
        ok, err = pcall(T.Liftgate.chargeWing, vehicle, false)
        if not ok then T.log("lowering the wing after unplug failed: " .. tostring(err)) end
    end
end

-- A faster charger can empty the shared bank before the others are due. Close only the stretches on that network,
-- before a refill makes them look continuously powered. Snapshot the matches: settling can change active.
local function settleDryPeers(o, now, banks)
    local peers = {}
    for other in pairs(active) do
        if other ~= o and other.gx then
            for _, bank in ipairs(banks) do
                if other.gx == bank.x and other.gy == bank.y and other.gz == bank.z then
                    peers[#peers + 1] = other
                    break
                end
            end
        end
    end
    for _, other in ipairs(peers) do
        local ok, err = pcall(C.settle, other, now, false, false, true)
        if not ok then T.log("settle for a dry bank failed: " .. tostring(err)) end
    end
end

-- The car gets only what the bank actually gave, including a partial or failed take.
local function takeBank(g, kwh, ahK)
    if ahK <= 0 then return kwh end
    local paid, dry = T.Solar.take(g, kwh * ahK)
    return paid / ahK, dry
end

-- Book energy from chg.last to now, pick the source for what comes next, schedule the next settle.
-- here = true skips the cable check (unplugging: the car is still at the charger). fresh = true: the car just loaded
-- (relink): a stretch it ran on a Cybertruck not loaded now waits for it once more (below).
-- bankDrained = true: another charger emptied this PSR network; close the solar interval without charging, car pays its loads.
function C.settle(o, now, ...)
    local here, fresh, bankDrained = ...
    local v = T.chargerCar(o, o.x, o.y, o.z)
    -- A cached generator square can outlive its use. Never settle an unrelated source on a bank notification.
    if bankDrained and (not v or B.part(v):getModData().chg.power ~= "solar") then return end
    if not v then
        -- no car on this cable. vid names no loaded car: unloaded, relink resumes it when it loads. vid names a loaded
        -- car whose record is not this charger (its id handed on, VehicleIDMap.java:49-62,91-95, or its cable gone):
        -- forget the id and never touch that car; ours, still holding its record, relinks to a free charger later.
        -- loadCheck: a plugged tile's check after it loaded (C.onChargerLoaded), no car came: idle tile.
        if o.vid and getVehicleById(o.vid) then C.unlink(o) end
        if o.loadCheck then o.loadCheck = nil; C.setBusy(o, false) end
        return C.unschedule(o)
    end
    o.loadCheck = nil
    local part = B.part(v)
    local md = part:getModData()
    local chg = md.chg
    -- a protection kit pays a hit back first: the whole settle reads one capacity (B.set would else move the charge
    -- under a target worked out on the smaller pack); one to 0% is cleared if it stays there
    B.repay(v, part)
    if B.dead(part) then B.check(v, part) end
    if not B.usable(part) then return C.stop(o, v, "pack") end -- pack gone or at 0% condition
    local iso = o:getIsoObject()
    if not iso then return C.schedule(o, now + C.RETRY_H) end
    if not here and not T.cableReaches(o.kind, o.x, o.y, o.z, v) then return C.stop(o, v, "tooFar") end
    -- the charger's own limit for this car (a Supercharger's: the car's DC peak, its curve on top, Core.lua
    -- B.chargeKwAt; a car with no DC charging its acKw, flat: Chargers.lua T.dcPeak); the grid and a generator give it
    -- whole, a Cybertruck its share (supplyKw)
    local kw = T.chargerKw(o.kind, v)
    chg.peak = T.dcPeak(o.kind, v, kw)
    local own = { kw = kw, peak = chg.peak }
    local sq = iso:getSquare()
    local t0 = math.min(chg.last or now, now)
    local gUntil = gridUntil(o.kind, sq)
    local fuel = T.fuelPerKwh() -- litres per kWh: a full charge costs the same at any charging speed or curve
    -- The stretch since the last settle ran on what chg.power says. Run on a Cybertruck (chg.sup = its keyId, chg.power
    -- powershare / outlet): that truck pays it, at the share it had (draws; after an unload or a restart chg.kw, never
    -- more than its supply has left now); never retroactively for a stretch with no power, the grid or a generator.
    -- That truck not all there (not loaded, or its Powershare generator's square not loaded): cells load and unload
    -- one after the other (the car first on load, the truck first as the player walks off), so wait until chg.hold (a
    -- world hour, set once, again on a fresh load) leaving chg and draws as they are; past it, a truck still away pays
    -- nothing and the car pays its own loads. A truck there books, even at 0 (its outlet off, at its limit, its share
    -- gone); but if its supply may have ended unseen (C.supplyEnded: moved, cut) or this settle finds it no longer
    -- feeding this charger: at most C.MAX_STEP_H is booked (below).
    local wasCar = fromCar(chg.power)
    local wasSrc, supKey = chg.power, wasCar and chg.sup or nil
    local prevSup, ended, gone
    if wasCar then prevSup, ended, gone = C.supplyEnded(chg) end
    local away = gone and (not prevSup and "the Cybertruck it ran on is not loaded" or "its Powershare generator's square is not loaded")
    if away then prevSup = nil end
    if type(chg.hold) ~= "number" then chg.hold = nil end
    if away and now > t0 then
        if fresh or not chg.hold then chg.hold = now + C.RETRY_H end
        if now < chg.hold then
            T.log("charger " .. o.x .. "," .. o.y .. ": " .. tostring(v:getId()) .. " " .. away .. ", settling again at "
                .. string.format("%.3f", chg.hold))
            return C.schedule(o, chg.hold)
        end
    end
    chg.hold = nil
    -- the air first, off the pack: the charge below pays it back
    settleAir(v, part)
    -- the capacity after it: a refill that wears a point shrinks the pack and the target with it
    local cap = B.capacity(part)
    local limit = cap * chg.target / 100
    local wasKw = 0
    if prevSup then
        wasKw = (draws[o] and draws[o].kw) or math.min(chg.kw or 0, shareLeft(o, supKey, wasSrc))
    end
    -- after the grid: Live Wire (its kW held under its network's spare capacity, LW.kw, on the DC curve now), a
    -- generator, or a Cybertruck (its Powershare, its bed outlet) giving kwS of its supply for charging (0: the others
    -- hold it all, the car still runs on it)
    local function pick()
        local s, g, k = nil, nil, kw
        if now >= gUntil then s, g = C.source(o, sq, v) end
        if fromCar(s) then k = supplyKw(o, g, s, kw) else draws[o] = nil end
        if s == "livewire" then k = B.chargeKwAt({ kw = LW.kw(o, g, kw), peak = chg.peak }, cap, B.kwh(part)) end
        return s, g, k
    end
    local src, gen, kwS = pick()
    -- PSR has no refill timestamp. After an outage or an unseen generator stop the bank pays from now on, not
    -- for the preceding charge or loads. Keep the known grid cut-over and ISA's existing rules (#17).
    local fedBank = src == "solar" and (wasSrc == "solar" or wasSrc == "grid" or T.solarKind(gen) ~= "psr") and gen
    local dryBanks
    -- ponytail: the truck's supply may have ended unseen (driven, moved: C.supplyEnded) or it no longer feeds this
    -- charger: at most one more hour, the error of an hourly settle anyway, for the charge, and for Sentry's standby
    -- (C.powerUntil, from then on the car's own pack)
    local capped = prevSup ~= nil and (ended or not (fromCar(src) and gen:getKeyId() == supKey))
    local kwh0 = B.kwh(part)
    local needK = math.max(0, limit - kwh0)
    local gotK = 0
    if not bankDrained and chg.paused ~= "stopped" and needK > 0 and now > t0 then
        local gridH
        gotK, gridH = B.chargeGain(own, cap, kwh0, math.max(0, math.min(now, gUntil) - t0), limit)
        local rest = now - t0 - gridH -- > 0 with need left only past the shut-off, where src was looked up
        if rest > 0 and gotK < needK then
            if wasCar then
                if capped then rest = math.min(rest, C.MAX_STEP_H) end
                if prevSup and wasKw > 0 then
                    local want = B.chargeGain({ kw = wasKw, peak = chg.peak }, cap, kwh0 + gotK, rest, limit)
                    gotK = gotK + C.takeFrom(prevSup, wasSrc, want)
                end
            elseif wasSrc == "livewire" then
                -- Live Wire billed the kW reported at the last settle (LW.report) while its network served the charger;
                -- before the generator branch: a generator found now never pays for it
                local h = LW.onHours(chg.lw, now - rest, now, fresh, src == "livewire")
                gotK = gotK + B.chargeGain({ kw = chg.kw, peak = chg.peak }, cap, kwh0 + gotK, h, limit)
            elseif src == "generator" then
                -- the fuel as the kWh it buys, then charged on the curve; it burns per kWh
                local f = gen:getFuel()
                local to = fuel > 0 and math.min(limit, kwh0 + gotK + f / fuel) or limit
                local k = B.chargeGain(own, cap, kwh0 + gotK, rest, to)
                if fuel > 0 then
                    local burnt = k * fuel
                    gen:setFuel(burnt >= f - 1e-9 and 0 or f - burnt) -- syncs from the server (IsoGenerator.java:509-518)
                end
                gotK = gotK + k
            elseif fedBank then
                local ahK = T.Solar.ahPerKwh(gen)
                local to = ahK > 0 and math.min(limit, kwh0 + gotK + T.Solar.avail(gen) / ahK) or limit
                local k = B.chargeGain(own, cap, kwh0 + gotK, rest, to)
                k, dryBanks = takeBank(gen, k, ahK)
                gotK = gotK + k
            end
        end
    end
    if gotK > 0 then
        local got = B.add(v, gotK, chg.target)
        chg.added = (chg.added or 0) + got
        -- a thruster refill's loan (Thruster.lua H.applyRefill) is paid off by the charge it gets
        if chg.loan then chg.loan = chg.loan - got > T.KWH_EPS and chg.loan - got or nil end
    end
    -- that ran it dry (a generator's fuel, a bank's charge, a Cybertruck's limit): whatever else powers it from now on.
    if (src == "generator" and gen:getFuel() <= 0) or (src == "solar" and T.Solar.avail(gen) <= 0)
        or (fromCar(src) and T.Powershare.avail(gen) <= 0) then
        src, gen, kwS = pick()
    end
    -- state from now on. power: the charger has a source, whether or not it charges (full / stopped / no share); the
    -- car's own loads run on it meanwhile (Battery.onCharger), and off the grid they cost the source (chg.fed, below).
    -- ponytail: they do not slow charging.
    local power = now < gUntil and "grid" or src
    -- Sentry's standby until now was free while the power lasted (one rule with events, C.carFreeUntil); a truck
    -- still away past the wait gave none (t0)
    local freeUntil
    if wasCar then
        freeUntil = not prevSup and t0 or C.carFreeUntil(chg, now, capped, false) -- chg.last is still t0 here
    else
        freeUntil = C.powerUntil(chg, now, src ~= nil)
    end
    chg.last = now
    settleSentry(v, now, freeUntil)
    -- the car's own loads off the grid since the last settle (Battery.lua B.draw, Sentry.lua settle add them up): the
    -- Cybertruck that ran it (C.payFed: capped, its hour's part; the rest, and what it cannot pay, the car itself),
    -- the generator's fuel or the bank's charge. ponytail: a source gone by now (dry, switched off, taken away) is not
    -- billed.
    if chg.fed then
        if wasCar then
            local h = now - t0
            C.payFed(v, part, chg, prevSup, wasSrc, capped and h > C.MAX_STEP_H and C.MAX_STEP_H / h or 1)
        elseif wasSrc == "livewire" or bankDrained or dryBanks then
            -- Live Wire billed only the charging draw. An exhausted bank cannot pay either: never bill its replacement.
            C.payFed(v, part, chg, nil, nil, nil)
        elseif fedBank then
            -- what the bank cannot pay, the pack does (as C.payFed); a bank that ran dry on it powers nothing from now
            local fed = chg.fed
            chg.fed = nil
            local paid
            paid, dryBanks = takeBank(fedBank, fed, T.Solar.ahPerKwh(fedBank))
            if fed - paid > 1e-9 then B.set(v, part, B.kwh(part) - (fed - paid)) end -- unclamped, as C.payFed
            if src == "solar" and T.Solar.avail(gen) <= 0 then
                src, gen, kwS = pick()
                power = now < gUntil and "grid" or src
            end
        elseif src == "generator" then
            if fuel > 0 then gen:setFuel(gen:getFuel() - chg.fed * fuel) end
            chg.fed = nil
        else
            chg.fed = nil
        end
    end
    chg.power = power
    chg.sup = fromCar(power) and gen:getKeyId() or nil
    chg.supX, chg.supY = chg.sup and gen:getX() or nil, chg.sup and gen:getY() or nil -- where it fed from (capped above)
    -- the standby and the loads booked above may have worn a point: the target on the pack as it is now
    cap = B.capacity(part)
    limit = cap * chg.target / 100
    local left = math.max(0, limit - B.kwh(part))
    local charging = power
    if chg.paused == "stopped" then
        charging = nil
    elseif left <= T.KWH_EPS then -- the pack is a float (VehiclePart.java:375-387): 90 % of 78.4 reads back 70.5599976
        chg.paused, charging = "full", nil
    elseif not power or ((fromCar(power) or power == "livewire") and kwS <= 0) then
        -- no source, a Cybertruck whose share the others hold, or a Live Wire network with no spare capacity (power kept)
        chg.paused, charging = "nopower", nil
    else
        chg.paused = nil
    end
    chg.src = charging
    -- what a thruster refill borrowed and this charger does not charge back now (stopped, full on a lowered target,
    -- no power or no share): worn as any discharge; still charging, the next settle pays it off
    if chg.loan and not charging then
        local loan = chg.loan
        chg.loan = nil -- cleared first: an error in the booking does not book it again at the next settle
        -- a point worn lowers the target: at it now, the pack is full (full is judged before no power above)
        if B.wearKwh(v, part, loan) > 0 and chg.paused == "nopower" then
            cap = B.capacity(part)
            limit = cap * chg.target / 100
            if limit - B.kwh(part) <= T.KWH_EPS then chg.paused = "full" end
        end
    end
    -- from a Cybertruck kw is the charging share: 0 while full, stopped or shut out, given back to the others; on Live
    -- Wire the kW it is billed for (LW.report below)
    if fromCar(power) then
        chg.kw = charging and kwS or 0
        draws[o].kw = chg.kw
    elseif power == "livewire" then
        chg.kw = charging and kwS or 0
    else
        chg.kw = kw
    end
    chg.lw = power == "livewire" and gen.inverter.id or nil -- the network whose power history books the next stretch
    md.chg = chg
    v:transmitPartModData(part)
    local k = B.kwh(part)
    local step = C.MAX_STEP_H
    if charging then step = math.min(step, B.chargeHours(chg, cap, k, limit)) end
    -- grid power ends at the shut-off hour, charging or not (full / stopped still power the car's loads)
    if power == "grid" then step = math.min(step, gUntil - now) end
    if charging == "generator" and fuel > 0 then -- its fuel runs out while charging; not charging, the car's own
        -- loads burn it through chg.fed at each settle (hourly), never a step off the charging power
        step = math.min(step, B.chargeHours(chg, cap, k, math.min(limit, k + gen:getFuel() / fuel)))
    end
    local ahK = charging == "solar" and T.Solar.ahPerKwh(gen) or 0
    if ahK > 0 then -- its charge runs out while charging, as a generator's fuel above
        step = math.min(step, B.chargeHours(chg, cap, k, math.min(limit, k + T.Solar.avail(gen) / ahK)))
    end
    -- on Live Wire: each of its steps while charging or waiting for room (after a load, or a restart: its demand still
    -- holds our draw from before, LW.kw), so the power follows the room it has
    if power == "livewire" and (charging or chg.paused == "nopower") then step = math.min(step, C.LW_STEP_H) end
    if fromCar(power) and chg.kw > 0 then -- its limit
        step = math.min(step, B.chargeHours(chg, cap, k, math.min(limit, k + T.Powershare.avail(gen))))
    end
    C.schedule(o, now + math.max(step, 1 / 60))
    LW.report(o, iso, charging == "livewire" and chg.kw or 0)
    if dryBanks and activeCount > 1 then settleDryPeers(o, now, dryBanks) end
    -- a Cybertruck on its own Wall Connector: Powershare decides here, on every settle (plan 4: plugging in, the
    -- shut-off hour, at least hourly while plugged in), whether the house has power without it
    if md.ps and T.Powershare then T.Powershare.update(v, part, o, power ~= nil) end
end

function C.start(o, v)
    local now = T.hours()
    local part = B.part(v)
    -- any charge cable plugged in turns a Cybertruck's bed outlet off (owner's manual p.200 says AC charging; we stop it
    -- for every charger, as the guide tells players): what it fed books up to now (also the cars waiting for it,
    -- Powershare.settleFed), then stops
    local outlet = part:getModData().outlet
    if outlet and T.Powershare then
        T.Powershare.settleFed(v)
        T.Powershare.broke(v) -- a car it fed that is not loaded now books at most an hour more (C.supplyEnded)
    end
    local kw = T.chargerKw(o.kind, v)
    part:getModData().chg = { x = o.x, y = o.y, z = o.z, kind = o.kind, kw = kw, peak = T.dcPeak(o.kind, v, kw),
        last = now, added = 0, src = nil, target = C.DEFAULT_TARGET, paused = nil }
    -- the Roadster Rocket's port is behind its wing: up while the cable is in, chg.wing = this cable raised it
    -- (Liftgate.lua L.chargeWing; clearChg lowers it again)
    local s = T.spec(v)
    if s and s.wing then
        local ok, up = pcall(T.Liftgate.chargeWing, v, true)
        if not ok then T.log("raising the wing for the cable failed: " .. tostring(up)) end
        part:getModData().chg.wing = ok and up or nil
    end
    o.vid = v:getId()
    o:updateOnClient()
    C.setBusy(o, true)
    C.settle(o, now)
    if outlet then C.settleSupplied(v) end
    T.log("plugged " .. tostring(v:getId()) .. " into " .. o.kind .. " at " .. o.x .. "," .. o.y .. "," .. o.z)
end

-- reason: "unplug" | "tooFar" | "removed" | "pack"
function C.stop(o, v, reason)
    local part = v and B.part(v)
    if part and part:getModData().chg then
        -- tooFar: the car left the cable; pack: no pack to book into (settle would come back here)
        if reason ~= "tooFar" and reason ~= "pack" and o and o:getIsoObject() then
            local ok, err = pcall(C.settle, o, T.hours(), true) -- book the energy up to now
            if not ok then T.log("settle before unplug failed: " .. tostring(err)) end
        end
        if part:getModData().chg then -- that settle may have unplugged it already (no pack)
            local ok, err = pcall(clearChg, v, part) -- the charger is told below whatever this does
            if not ok then T.log("clearing the cable record failed: " .. tostring(err)) end
        end
    end
    if o then C.unlink(o) end
    T.log("unplugged " .. tostring(v and v:getId()) .. " (" .. tostring(reason) .. ")")
end

-- only the car on this charger's cable: an id handed to another car (maybe plugged in elsewhere) is not unplugged
function C.onChargerRemoved(o)
    o.removing = true
    local v = T.chargerCar(o, o.x, o.y, o.z)
    if v then C.stop(o, v, "removed") else C.unschedule(o) end
end

-- Taking the pack out while plugged in (vanilla ISUninstallVehiclePart:complete, server / SP): book the energy into
-- the part first (the pack item takes the part's content, ISUninstallVehiclePart.lua:63-64), then unplug once it is
-- out. Left alone, the next settle only made the charger forget the car: the car kept its cable record (held in Park
-- while the pedal was down, Core.lua CheckOperate.Battery) and the charger showed no Unplug row for it.
-- A hook error must never break the vanilla action (Sentry.lua hook): both halves under pcall.
local function packLink(v, part) -- a plugged-in Tesla's pack: its cable record, and its charger if still its own
    local chg = v and part and part == B.part(v) and part:getModData().chg
    if not chg then return nil end
    local s = sys()
    local o = s and s:getLuaObjectAt(chg.x, chg.y, chg.z)
    return chg, o and T.chargerCar(o, o.x, o.y, o.z) == v and o or nil -- another car's charger now: leave it be
end
local uninstall = ISUninstallVehiclePart and ISUninstallVehiclePart.complete
if uninstall then
    function ISUninstallVehiclePart:complete()
        local v, part = self.vehicle, self.part
        local ok, chg, o = pcall(packLink, v, part)
        if not ok then T.log("pack uninstall hook failed: " .. tostring(chg)); chg, o = nil, nil end
        if o and o:getIsoObject() then
            local fine, err = pcall(C.settle, o, T.hours(), true)
            if not fine then T.log("settle before the pack came out failed: " .. tostring(err)) end
        end
        local r = uninstall(self)
        if chg and not part:getInventoryItem() then
            local fine, err = pcall(C.stop, o, v, "pack")
            if not fine then T.log("unplug after the pack came out failed: " .. tostring(err)) end
        end
        return r
    end
end

-- ---- player actions (timed action complete(), server / SP) ----

-- the cable rule (Chargers.lua T.mayUseCable; T.mayUnplug for unplug and stop, which the charger's owner may too) for
-- plug, unplug and the charge card; refused: log, deny with the reason it gives, false
local function mayCable(player, v, what, ...)
    local rule = ...
    local ok, deny, why = (rule or T.mayUseCable)(player, v)
    if ok then return true end
    T.log(what .. " refused for " .. tostring(player:getUsername()) .. ": " .. tostring(why or deny))
    T.deny(player, deny, v:getId())
    return false
end

-- plug / unplug are not remotes: near the car, or near the charger on its floor (queuePlug / queueUnplug walk to the
-- charger, ChargerMenu.lua; DistTo is the Manhattan distance, IsoMovingObject.java:601-607, and DistTo(x, y) has no
-- floor, so a car parked aslant at the cable's end can be > T.NEAR from someone at the charger)
local function near(player, v, x, y, z)
    if player:DistTo(v) <= T.NEAR then return true end
    return math.floor(player:getZ()) == z and player:DistTo(x, y) <= T.NEAR
end

function C.plug(player, v, iso)
    local s = sys()
    local o = s and iso and iso:getSquare() and s:getLuaObjectOnSquare(iso:getSquare())
    local vid = v and v:getId()
    if not o then return T.deny(player, "NO_CHARGER", vid) end
    local part = B.part(v)
    if not part then return T.deny(player, "NO_VEHICLE", vid) end
    if not part:getInventoryItem() then return T.deny(player, "NO_PACK", vid) end
    if not B.usable(part) then return T.deny(player, "PACK_DEAD", vid) end
    if part:getModData().chg then return T.deny(player, "PLUGGED", vid) end
    -- a thruster action running: its tank's refill would change hands mid-action (server Thruster.lua)
    local thr = part:getModData().thr
    if type(thr) == "table" and thr.busy then return T.deny(player, "THRUST_BUSY", vid) end
    if T.chargerCar(o, o.x, o.y, o.z) then return T.deny(player, "CHARGER_BUSY", vid) end -- a reused id is no car here
    if not T.stopped(v) then return T.deny(player, "MOVING", vid) end -- the motor may run: plugging in shifts to Park (owner's manual, Shifting)
    if not near(player, v, o.x, o.y, o.z) then return T.deny(player, "TOO_FAR", vid) end
    if not T.cableReaches(o.kind, o.x, o.y, o.z, v) then return T.deny(player, "CABLE_SHORT", vid) end
    if not mayCable(player, v, "plug") then return end
    C.start(o, v)
end

function C.unplug(player, v)
    local part = B.part(v)
    local chg = part and part:getModData().chg
    local vid = v and v:getId()
    if not chg then return T.deny(player, "NOT_PLUGGED", vid) end
    if not near(player, v, chg.x, chg.y, chg.z) then return T.deny(player, "TOO_FAR", vid) end
    if not mayCable(player, v, "unplug", T.mayUnplug) then return end
    local s = sys()
    C.stop(s and s:getLuaObjectAt(chg.x, chg.y, chg.z), v, "unplug")
end

-- every game minute while the car's parts update (someone drove / towed it): cable length
function C.checkCable(vehicle, part, chg)
    if not instanceof(vehicle, "BaseVehicle") then return end -- SP VirtualVehicle has no attachments
    if T.cableReaches(chg.kind, chg.x, chg.y, chg.z, vehicle) then return end
    local s = sys()
    C.stop(s and s:getLuaObjectAt(chg.x, chg.y, chg.z), vehicle, "tooFar")
end

-- ---- relink: vehicles get a new id every load; the battery part remembers the charger square ----
function C.relink(v)
    local part = B.part(v)
    local chg = part and part:getModData().chg
    if not chg then return end
    local s = sys()
    local o = s and s:getLuaObjectAt(chg.x, chg.y, chg.z)
    local other = o and o.vid and o.vid ~= v:getId() and T.chargerCar(o, o.x, o.y, o.z) -- not a car that took the id
    if not o or other then
        clearChg(v, part)
        T.log("relink: charger gone or taken, cable cleared on " .. tostring(v:getId()))
        return
    end
    -- put back out of the cable's reach (a packed car, issue #20): settle checks this only once the charger loads. Not a
    -- truck backing a house (ps.gx): its unplug needs the generator's square loaded (PS.update), which settle waits for
    local ps = part:getModData().ps
    if not (ps and ps.gx) and not T.cableReaches(o.kind, o.x, o.y, o.z, v) then return C.stop(o, v, "tooFar") end
    o.vid = v:getId()
    o:updateOnClient()
    C.settle(o, T.hours(), nil, true) -- fresh: a Cybertruck that fed it may load a moment later (C.settle)
    -- after settle: one that unplugs it at once (no pack) sends no plugged-then-idle pair of unordered sprite packets
    if o.vid == v:getId() then C.setBusy(o, true) end
    T.log("relinked " .. tostring(v:getId()) .. " to " .. o.kind .. " at " .. o.x .. "," .. o.y .. "," .. o.z)
end

-- vehicle load runs createPhysics, which fires OnSpawnVehicleEnd every time (BaseVehicle.java:7952-7964, :904)
-- A car being built relinks once Spawned.lua runs this again on its restored record.
function C.onLoad(v)
    lastPos[v:getId()] = nil -- the id may have been another car's (C.noteMove; as Regen.lua does)
    if T.isTesla(v) and not T.newSpawn(v) then C.relink(v) end
end
Events.OnSpawnVehicleEnd.Add(C.onLoad)

Events.EveryOneMinute.Add(function()
    if activeCount == 0 then return end
    local now = T.hours()
    local L = lgPending and LGEE
    if L and not (L.sweepPending and L.sweepPending()) then -- LG has applied a switch (C.lgSwitched): all settle now
        lgPending = false
        for o, d in pairs(active) do
            if d > now then C.schedule(o, now) end
        end
    end
    if now < nextDueHour then return end
    local due = {}
    for o, d in pairs(active) do
        if d <= now then due[#due + 1] = o end
    end
    for i = 1, #due do
        local ok, err = pcall(C.settle, due[i], now)
        if not ok then
            T.log("settle failed: " .. tostring(err))
            C.schedule(due[i], now + C.MAX_STEP_H)
        end
    end
end)

-- How far a generator's power reaches chargers (x, y and levels): the sandbox generator range, or a charger plugged
-- straight in (genTiles, fixed 2) when that is wider (GeneratorTileRange may be 1, SandboxOptions.java:253). With LG on
-- (lg above) its own circle (GeneratorRange / GeneratorVerticalRange, LGEECore.lua:1525-1584), or every plugged-in
-- charger when `wired`: a player's generator may be wired into buildings, or cords, past any range.
function C.reach(wired)
    local L = lg()
    if L and wired then return HUGE, HUGE end
    local r = L and L.generatorRange() or SandboxVars.GeneratorTileRange or 20
    for _, c in pairs(T.Chargers) do
        if type(c) == "table" and c.genTiles and c.genTiles > r then r = c.genTiles end
    end
    return r, L and L.generatorVertical() or SandboxVars.GeneratorVerticalPowerRange or 3
end

-- A generator switched on or off (ISActivateGenerator) by hand: the chargers in its reach settle up to now under the
-- old state (its fuel billed), then again from now under the new one (rescheduled). Without this a Supercharger that
-- sat on nopower for 40 minutes would book those 40 minutes on the curve the moment a generator came on (main agent
-- review 2026-11-09). Reach: C.reach(true), an ISA bank's switch too (its square; no cover, it lights the generator
-- range); a PSR bank's switch (no generator, its square) every plugged-in charger, as
-- PSR clears the bank's cover while it is off (PowerBankObject_Server.lua:2019-2024). ISPlugGenerator is not wrapped:
-- connected only sets the field (IsoGenerator.java:581-590); what powers a square (isActivated, isPoweringSquare,
-- haveElectricity) never reads it, and vanilla offers unplugging only while it is off. complete() runs on the server / SP
-- (NetTimedAction.java:132-134); Powershare.lua refuses it on its own generator on top of this. A hook error never
-- breaks the vanilla action.
local function settleSwitch(x, y, z, whole)
    local ok, err = pcall(function()
        C.lgSwitched()
        if activeCount == 0 then return end
        -- a PSR bank lights its whole building past any range (Solar.lua S.find): every plugged-in charger
        local r, vr = HUGE, HUGE
        if not whole then r, vr = C.reach(true) end
        C.settleAround(x, y, z, r, vr)
    end)
    if not ok then T.log("settle around a generator failed: " .. tostring(err)) end
end
function C.aroundGenerator(cls, name)
    local orig = cls and cls.complete
    if not orig then
        T.log(name .. ".complete missing, generator switches do not settle chargers")
        return
    end
    cls.complete = function(self)
        -- PSR's bank switch carries its square instead (PSR_ActivatePowerBank, ActivatePowerbank.lua:29-38), ISA's as
        -- x, y, z (ISA_ActivatePowerBank, ActivatePowerbank.lua:7-20)
        local ok, x, y, z, whole = pcall(function()
            local g = self.generator
            if g then return g:getX(), g:getY(), g:getZ(), false end
            if self.pbX then return self.pbX, self.pbY, self.pbZ, true end
            local b = self.x == nil and self.powerbank -- ISA's complete() falls back to it (ActivatePowerbank.lua:64-70)
            if b then return b:getX(), b:getY(), b:getZ(), false end
            return self.x, self.y, self.z, false
        end)
        if not ok then T.log("settle around a generator failed: " .. tostring(x)) end
        local at = ok and type(x) == "number" and type(y) == "number" and type(z) == "number"
        if at then settleSwitch(x, y, z, whole) end
        local r = orig(self)
        if at then settleSwitch(x, y, z, whole) end
        return r
    end
end
C.aroundGenerator(ISActivateGenerator, "ISActivateGenerator")
-- PSR's and ISA's battery bank switches (shared Lua, loaded before this server file); a bank switched off stops paying
-- from then.
if PSR_ActivatePowerBank then C.aroundGenerator(PSR_ActivatePowerBank, "PSR_ActivatePowerBank") end
if ISA_ActivatePowerBank then
    C.aroundGenerator(ISA_ActivatePowerBank, "ISA_ActivatePowerBank")
elseif getActivatedMods():contains("ISA_42") then
    T.log("ISA's ISA_ActivatePowerBank action missing, its bank switch does not settle chargers")
end
-- ISA's status window switches its bank by a client command instead (PowerBankSystem_Commands.lua:132-141): wrapped
-- the same way, but settled only when it flips a bank ISA knows (its Update button resends the state it has,
-- ISAStatusWindowDetailsView.lua:139-141) and at most once a game minute: the command skips the timed action and
-- Tesla's rate limit, and with LG on a settle reaches every plugged-in charger. shortcut: a flip within a minute of the
-- last one books at the chargers' next settle (switched off: the stretch as no power; on: nopower until then). Its
-- system class is required only with ISA_42 loaded, once every file has (OnInitGlobalModData); require returns the
-- module already run (LuaManager.java:1350-1351), it does not run it again.
local isaBookedAt, isaWrapped = -HUGE, false
function C.aroundIsaCommand()
    if isaWrapped or not getActivatedMods():contains("ISA_42") then return end
    local ok, P = pcall(require, "ImmersiveSolarArrays/PowerBank/PowerBankSystem_Server")
    local cmds = ok and type(P) == "table" and P.Commands
    local orig = type(cmds) == "table" and cmds.activatePowerbank
    if type(orig) ~= "function" then
        T.log("ISA's activatePowerbank command missing, its status window switch does not settle chargers")
        return
    end
    isaWrapped = true
    cmds.activatePowerbank = function(player, args)
        local ok, pb = pcall(function()
            local at = type(args) == "table" and type(args.pb) == "table" and args.pb or nil
            local valid = at and type(at.x) == "number" and type(at.y) == "number" and type(at.z) == "number"
            if not valid then return nil end
            local rec = type(P.instance) == "table" and P.instance:getLuaObjectAt(at.x, at.y, at.z)
            local now = T.hours()
            if not rec or not args.activate == not rec.on or now - isaBookedAt < 1 / 60 then return nil end
            isaBookedAt = now
            return at
        end)
        pb = ok and pb or nil
        if pb then settleSwitch(pb.x, pb.y, pb.z, false) end
        local r = orig(player, args)
        if pb then settleSwitch(pb.x, pb.y, pb.z, false) end
        return r
    end
end
Events.OnInitGlobalModData.Add(C.aroundIsaCommand)

-- LG's own switches change what chargers run on: wiring a generator into its buildings, a cord, a breaker reset (its
-- timed actions and command handler call these: LGEEWireBuildingAction.lua:157, LGEEWireRelayAction.lua:153-181,
-- LGEEGrid.lua:12073-12086; its single-player generator menu, LGEEClient.lua:710, with no player argument). A player's
-- switch: every plugged-in charger books up to now under the old power first, at most once a game minute (a client can
-- send these as fast as LG's floor lets it, :11792-11803, and LG checks them only after this). Every switch: all settle
-- again once LG has applied it (C.lgSwitched). Wrapped once every mod's Lua has loaded (load order is not ours).
-- shortcut: LG's bank watcher resets a breaker from inside its walk of the registry (an explicit nil player,
-- :4771-4779) and is not settled first: a settle there can take a Powershare generator away, and LG's removal handler
-- (:11645-11666) would hand its walk a nil (Kahlua's pairs copies the keys, KahluaTableImpl.java:155-176), so the dark
-- since the charger's last successful settle books on the power back: due at most C.MAX_STEP_H apart, longer while a
-- settle is retried (no charger object). (A car unloaded since books its whole stretch on load the same way, LG or not:
-- its charger is not in `active`, so no settle first would reach it.) A breaker tripping under load
-- (LG's sweep itself) errs the other way: the power before it books as dark at the next settle. Upgrade if LG ever
-- gives a hook after its walk.
local lgWrapped, lgBookedAt = false, -HUGE
Events.OnInitGlobalModData.Add(function()
    local L = LGEE
    if lgWrapped or not L then return end
    lgWrapped = true
    for _, name in ipairs({ "setExtended", "requestWire", "removeWire", "setWireTarget", "resetBreaker" }) do
        local orig = L[name]
        if type(orig) == "function" then
            L[name] = function(...)
                -- the bank watcher passes a fourth, nil player; the single-player menu passes three (Kahlua's select
                -- counts arguments as passed, BaseLib.java:294-299)
                local byLG = name == "resetBreaker" and select("#", ...) >= 4 and select(4, ...) == nil
                local ok, err = pcall(function()
                    if not lg() then return end
                    C.lgSwitched()
                    if activeCount == 0 then return end
                    local now = T.hours()
                    if byLG or now - lgBookedAt < 1 / 60 then return end
                    lgBookedAt = now
                    C.settleAround(0, 0, 0, HUGE, HUGE)
                end)
                if not ok then T.log("settle around an LG switch failed: " .. tostring(err)) end
                return orig(...)
            end
        end
    end
end)

-- ---- commands ----
T.ServerCommands = T.ServerCommands or {}

-- the battery part, its link and the charger it is plugged into; nil and a deny reason when there is none
local function chargerOf(v)
    local part = B.part(v)
    local chg = part and part:getModData().chg
    if not chg then return nil, "NOT_PLUGGED" end
    local s = sys()
    local o = s and s:getLuaObjectAt(chg.x, chg.y, chg.z)
    if not o then clearChg(v, part); return nil, "NO_CHARGER" end
    return part, chg, o
end
-- Settle v's charger now (Powershare.lua: a switch or the discharge limit changed). False when v is not plugged in.
function C.settleCar(v)
    local part, _, o = chargerOf(v)
    if not part then return false end
    C.settle(o, T.hours())
    return true
end

-- rule: the charge card's buttons take the cable rule (T.mayUseCable; stop T.mayUnplug), like plug / unplug and the
-- card's own pre-check (HUDChargeCard.lua); nil = no rule (chargeInfo)
local function linked(player, args, rule)
    local v = T.commandVehicle and T.commandVehicle(player, args, 30)
    if not v then return nil end
    local part, chg, o = chargerOf(v)
    if not part then T.deny(player, chg, v:getId()); return nil end
    if rule and not mayCable(player, v, "charge card", rule) then return nil end
    return v, part, chg, o
end

-- Settle the old interval before changing the switch. Never let a start change the driver's charge limit.
local function setStopped(part, chg, o, stop)
    C.settle(o, T.hours())
    if not part:getModData().chg then return false, B.dead(part) and "PACK_DEAD" or "NOT_PLUGGED" end
    if not stop and T.atChargeLimit(B.capacity(part), B.kwh(part), chg.target) then return false, "FULL" end
    if stop then chg.paused = "stopped" elseif chg.paused == "stopped" then chg.paused = nil end
    C.settle(o, T.hours())
    return true
end

-- Remote.lua already checked reach and rights for the phone.
function C.setStopped(v, stop)
    local part, chg, o = chargerOf(v)
    if not part then return false, chg end
    return setStopped(part, chg, o, stop)
end

-- settle now and sync (the client card estimates from kw and last in between)
T.ServerCommands.chargeInfo = function(player, args)
    local v, _, _, o = linked(player, args, nil)
    if v then C.settle(o, T.hours()) end
end

T.ServerCommands.chargeTarget = function(player, args)
    local v, part, chg, o = linked(player, args, T.mayUseCable)
    if not v then return end
    local pct = tonumber(args.pct)
    if not pct or pct ~= pct then return end -- NaN (0/0 over the wire) would set the target to 100 past the clamp
    C.settle(o, T.hours())
    if not part:getModData().chg then return end
    chg.target = math.max(50, math.min(100, math.floor(pct + 0.5)))
    C.settle(o, T.hours()) -- re-evaluate "full" and power, but respect a manual stop
end

T.ServerCommands.chargeStart = function(player, args)
    local v, part, chg, o = linked(player, args, T.mayUseCable)
    if v then setStopped(part, chg, o, false) end
end

T.ServerCommands.chargeStop = function(player, args)
    local v, part, chg, o = linked(player, args, T.mayUnplug)
    if v then setStopped(part, chg, o, true) end
end

-- ---- loot: the Mobile Connector sits in every procedural list that has vanilla's car battery charger, at half its
-- weight (decisions.md 2026-10-28; ProceduralDistributions.lua: CarSupplyBatteries 10, GasStoreEmergency 6, ...).
-- Our pairs go first so a reload does not stack them (KeyActions.lua phone loot).
C.LOOT_ITEM = "Base.MinidoracatTesla_MobileConnector"
C.LOOT_SHARE = 0.5
local function dropOurs(items, item)
    for i = #items - 1, 1, -2 do
        if items[i] == item then table.remove(items, i + 1); table.remove(items, i) end
    end
end
local function addLoot(items)
    dropOurs(items, C.LOOT_ITEM)
    local w = 0
    for i = 1, #items - 1, 2 do
        if items[i] == "CarBatteryCharger" or items[i] == "Base.CarBatteryCharger" then w = w + (tonumber(items[i + 1]) or 0) end
    end
    if w > 0 then
        table.insert(items, C.LOOT_ITEM)
        table.insert(items, w * C.LOOT_SHARE)
    end
end
-- Upgrade kits (Upgrades.lua; decisions.md 2026-11-22 "craft-loot"): fixed weights in chosen lists, all under the Mobile
-- Connector's, the Bull Bar Kit rarest; each beside vanilla's rarest stock of that list (ProceduralDistributions.lua
-- 42.22: MechanicSpecial ModernTire3 / ModernBrake3 0.5, GarageMetalwork BenchAnvil 0.1, MechanicShelfElectric
-- LightbarRedBlue 0.5, CarSupplyTools HeavyChain_Hook 1, CrateElectronics Mov_Microwave 0.1). Armour: mechanics,
-- garages, metalwork / hardware; fridge: camping, car supply, appliances, garages; roof racks (each fits one car, so
-- rarer than the fridge): car supply, mechanics, camping. New cars carry none. Two rolls for the racks, the Cybertruck's
-- three looks and the other cars' five racks (card #578): only the first of each is listed and C.rackLook turns each one a
-- fill adds into any of its group, evenly; listed items would each roll and each get the zombie-density bonus
-- (ItemPickerJava.java:1037, 2108), more racks than the one chosen.
local RACK_LOOKS = { -- listed -> the rest of its group; ZombRand(#+1): 0 stays as listed
    ["Base.MinidoracatTesla_RoofRack"] = { "Base.MinidoracatTesla_RoofRackDeck", "Base.MinidoracatTesla_RoofRackBed" },
    ["Base.MinidoracatTesla_HitchRack"] = { "Base.MinidoracatTesla_RoofRackCybercab", "Base.MinidoracatTesla_RoofRackRoadster",
        "Base.MinidoracatTesla_RoofRackRoadster2", "Base.MinidoracatTesla_RoofRackSemi" },
}
C.UPGRADE_LOOT = {
    ["Base.MinidoracatTesla_ArmorInner"] = { MechanicSpecial = 0.5, MechanicShelfTools = 0.5, ToolStoreMetalwork = 0.5,
        GarageMechanics = 0.2, GarageMetalwork = 0.2, CrateMechanics = 0.2, CrateMetalwork = 0.2 },
    ["Base.MinidoracatTesla_ArmorOuter"] = { MechanicSpecial = 0.2, MechanicShelfTools = 0.2, ToolStoreMetalwork = 0.2,
        GarageMechanics = 0.1, GarageMetalwork = 0.1, CrateMechanics = 0.1, CrateMetalwork = 0.1 },
    ["Base.MinidoracatTesla_Fridge"] = { CampingStoreCases = 1, CarSupplyTools = 1, ElectronicStoreAppliances = 1,
        MechanicShelfElectric = 0.5, GarageMechanics = 0.2, CrateCamping = 0.2, CrateElectronics = 0.1 },
    ["Base.MinidoracatTesla_RoofRack"] = { CarSupplyTools = 0.5, MechanicSpecial = 0.2, MechanicShelfTools = 0.2,
        CampingStoreCases = 0.2, GarageMechanics = 0.1, CrateMechanics = 0.1, CrateCamping = 0.1 },
    ["Base.MinidoracatTesla_HitchRack"] = { CarSupplyTools = 0.5, MechanicSpecial = 0.2, MechanicShelfTools = 0.2,
        CampingStoreCases = 0.2, GarageMechanics = 0.1, CrateMechanics = 0.1, CrateCamping = 0.1 },
}
function C.injectLoot()
    local lists = ProceduralDistributions and ProceduralDistributions.list
    if not lists then return end
    for _, l in pairs(lists) do
        if type(l) == "table" then
            if type(l.items) == "table" then addLoot(l.items) end
            if type(l.junk) == "table" and type(l.junk.items) == "table" then addLoot(l.junk.items) end
        end
    end
    for item, where in pairs(C.UPGRADE_LOOT) do
        for name, w in pairs(where) do
            local items = type(lists[name]) == "table" and lists[name].items
            if type(items) == "table" then
                dropOurs(items, item)
                table.insert(items, item)
                table.insert(items, w)
            end
        end
    end
end
Events.OnPostDistributionMerge.Add(C.injectLoot)
-- Some vanilla fills pass a distribution, not a container (ItemPickerJava.java:628-630, 1150-1151): instanceof first.
-- shortcut: loot respawn (hasBeenLooted, LootRespawn.java:140-160) adds the listed ones only, as the racks players
-- stored there can't be told from new ones; upgrade if players ask for the others from respawned loot.
function C.rackLook(_, _, container)
    if not instanceof(container, "ItemContainer") or container:isHasBeenLooted() then return end
    for listed, looks in pairs(RACK_LOOKS) do
        if container:contains(listed) then
            local racks = container:getAllType(listed)
            for i = 0, racks:size() - 1 do
                local look = looks[ZombRand(#looks + 1)]
                if look then
                    local rack = racks:get(i)
                    container:DoRemoveItem(rack)
                    container:AddItem(look):setCondition(rack:getCondition(), false)
                end
            end
        end
    end
end
Events.OnFillContainer.Add(C.rackLook)
