-- SemiSpawn.lua: the Semi and the trailer put down by the server in long parking lots (no zone table), each lot rolled
-- once, only on clear ground, the minute hook only while a lot waits
local check = H.check
local T = MinidoracatTesla
local saved = { getCell = getCell, SafeHouse = SafeHouse, ScriptManager = ScriptManager, addVehicleDebug = addVehicleDebug,
    IsoDirections = IsoDirections, cm = __classmetatables, IsoWorld = IsoWorld, WorldGenParams = WorldGenParams,
    IsoFlagType = IsoFlagType, IsoPropertyType = IsoPropertyType, pct = SandboxVars.MinidoracatTesla.SemiSpawnChance,
    other = SandboxVars.MinidoracatTesla.SemiOtherTrailersSpawnChance }
SandboxVars.MinidoracatTesla.SemiOtherTrailersSpawnChance = 0 -- the other trailers have their own section below
-- the world generation seed string (single player: the new game screen's; a server: its ini's Seed)
local seedString = "Kentucky1993"
WorldGenParams = { INSTANCE = { getSeedString = function() return seedString end } }

local function list(t) return { size = function() return #t end, get = function(_, i) return t[i + 1] end } end

-- the IsoWorld method table the module wraps (vanilla doMapZones calls it, metazoneHandler.lua:120,143)
local registered = {}
local methods = { registerVehiclesZone = function(_, name, kind, x, y, z, w, h)
    registered[#registered + 1] = name
    return { name = name }
end }
IsoWorld = { class = "IsoWorld.class" }
__classmetatables = { [IsoWorld.class] = { __index = methods } }

-- the cars' boxes as the scripts give them (runtime: extents and centre of mass x 1.82): Semi 2.079 x 6.492 with the
-- centre of mass 0.601 behind, trailer 2.148 x 13.343 with it 2.937 ahead
local function vec(x, y, z) return { x = function() return x end, y = function() return y end, z = function() return z end } end
local DIMS = { ["Base.MinidoracatTesla_Semi"] = { 2.079, 6.492, -0.601 }, ["Base.MinidoracatTesla_SemiTrailer"] = { 2.148, 13.343, 2.937 } }
-- the other trailers' from their own scripts
for _, name in ipairs({ "MinidoracatTesla_SemiTrailerPup", "MinidoracatTesla_SemiTrailerContainer" }) do
    local f = assert(io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/scripts/vehicles/" .. name .. ".txt"))
    local txt = f:read("*a")
    f:close()
    local w, l = txt:match("\n%s*extents = (%S+) %S+ (%S+),")
    DIMS["Base." .. name] = { w * 1.82, l * 1.82, txt:match("\n%s*centerOfMassOffset = %S+ %S+ (%S+),") * 1.82 }
end
ScriptManager = { instance = { getVehicle = function(_, name)
    local d = DIMS[name]
    return d and { getExtents = function() return vec(d[1], 2, d[2]) end,
        getCenterOfMassOffset = function() return vec(0, 0, d[3]) end }
end } }
-- IsoDirections.java:9-29: the angle is ordinal x 2 pi / 8 (N 0, W 2, S 4, E 6)
local function isoDir(name, ordinal) return { name = name, toAngle = function() return ordinal * math.pi / 4 end } end
IsoDirections = { N = isoDir("N", 0), W = isoDir("W", 2), S = isoDir("S", 4), E = isoDir("E", 6) }
IsoFlagType = setmetatable({}, { __index = function(_, k) return k end })
IsoPropertyType = { GARAGE_DOOR = "GarageDoor" }

-- the world: every square clear outdoor floor unless `mods` says otherwise ({ solid = true }, { trans = true } a fence,
-- { tree = true }, { stairs = true }, { flag = "WallN" } that flag or property, { thump = true } a player's build,
-- { item = true } something dropped on it, { paint = true } / { grass = true } an object with no collision, { safe =
-- true } in a safehouse, { car = true } a car over it, { zombie = true } / { player = true } someone on it, { crop =
-- true }, { gen = true } a generator, { chair = true } furniture without collision, { trash = true } litter, { hedge =
-- true } wild grass or a bush: both can be picked up, IsMoveAble like the chair);
-- `unloaded` true: no chunk loaded, { x0, x1 }: none whose squares x0..x1; `others`: the cars in the cell
local mods, squares, unloaded, others = {}, {}, false, {}
local function square(x, y)
    local k = x .. "," .. y
    if squares[k] then return squares[k] end
    local function obj(class, name)
        local props = { has = function(_, p) return p == "IsMoveAble" and name ~= nil or p == "vegitation" and name == "Hedge" end,
            get = function(_, p) return p == "CustomName" and name or nil end }
        return { _class = class, getSprite = function() return { getProperties = function() return props end } end }
    end
    local o, floor = mods[k] or {}, obj()
    local objs = { floor }
    if o.paint or o.grass then objs[#objs + 1] = obj() end
    if o.chair then objs[#objs + 1] = obj(nil, "Chair") end
    if o.trash then objs[#objs + 1] = obj(nil, "Trash") end
    if o.hedge then objs[#objs + 1] = obj(nil, "Hedge") end
    if o.thump then objs[#objs + 1] = obj("IsoThumpable") end
    local mov = (o.zombie and { { _class = "IsoZombie" } }) or (o.player and { { _class = "IsoPlayer" } }) or {}
    local items = o.item and { { _class = "IsoWorldInventoryObject" } } or {}
    local sq = { _safe = o.safe,
        getX = function() return x end, getY = function() return y end,
        isSolidFloor = function() return true end, isOutside = function() return not o.inside end,
        isSolid = function() return o.solid == true end, isSolidTrans = function() return o.trans == true end,
        HasTree = function() return o.tree == true end, HasStairs = function() return o.stairs == true end,
        has = function(_, f) return f ~= nil and o.flag == f end,
        isWaterSquare = function() return false end, getObjects = function() return list(objs) end,
        getWorldObjects = function() return { isEmpty = function() return #items == 0 end } end,
        getFloor = function() return floor end, isVehicleIntersecting = function() return o.car == true end,
        getDeadBody = function() return nil end, getMovingObjects = function() return list(mov) end,
        hasFarmingPlant = function() return o.crop == true end, getGenerator = function() return o.gen and {} or nil end }
    squares[k] = sq
    return sq
end
local function setMods(m) mods, squares = m, {} end
getCell = function() return {
    getGridSquare = function(_, x, y, z) return z == 0 and square(x, y) or nil end,
    getChunkForGridSquare = function(_, x)
        if unloaded == true or (type(unloaded) == "table" and x >= unloaded[1] and x <= unloaded[2]) then return nil end
        return true
    end,
    -- IsoCell.vehicles, a HashSet: iterator() only
    getVehicles = function() return { iterator = function()
        local i = 0
        return { hasNext = function() return i < #others end, next = function() i = i + 1; return others[i] end }
    end } end,
} end
-- a car standing at x, y whose body covers the squares x0..x1, y0..y1 (isIntersectingSquare, z 0); `asked` counts;
-- level and kmh: on a floor above, moving
local function otherCar(x, y, x0, y0, x1, y1, script, level, kmh)
    return { asked = 0, getX = function() return x end, getY = function() return y end,
        getZ = function() return level or 0 end, getDebugZ = function() return level or 0 end, getCurrentSpeedKmHour = function() return kmh or 0 end,
        getVehicleTowedBy = function() return nil end,
        getScriptName = function() return script or "Base.CarNormal" end,
        isIntersectingSquare = function(self, sx, sy, sz)
            self.asked = self.asked + 1
            return sz == 0 and sx >= x0 and sx <= x1 and sy >= y0 and sy <= y1
        end }
end
SafeHouse = { getSafeHouse = function(sq) return sq._safe and {} or nil end }

-- addVehicleDebug: placed[i] = { script, dir, x, y, v }; rejectNext: the engine refuses the next one (sqlId -1)
local placed, rejectNext, doorLocked = {}, false, false
local function part(wheel)
    return { cond = nil, amount = 20, getInventoryItem = function() return {} end,
        setRandomCondition = function(self) self.cond = "random" end,
        getWheelIndex = function() return wheel end, getContainerCapacity = function() return wheel ~= -1 and 35 or 0 end,
        setContainerContentAmount = function(self, a) self.amount = a end }
end
addVehicleDebug = function(script, dir, skin, sq)
    local parts = { part(-1), part(0), part(1) }
    local v = { script = script, sqlId = rejectNext and -1 or 1, parts = parts,
        getSqlId = function(self) return self.sqlId end,
        setZone = function(self, z) self.zone = z end, setVehicleType = function(self, t) self.type = t end,
        getPartById = function(self, id)
            if script ~= "Base.MinidoracatTesla_Semi" then return nil end
            if id == "Engine" then return parts[1] end
            if id == "DoorFrontLeft" then return { getDoor = function() return { isLocked = function() return doorLocked end } end } end
        end,
        setAlarmed = function(self, a) self.alarmed = a end,
        getPartCount = function() return #parts end, getPartByIndex = function(_, i) return parts[i + 1] end,
        setRust = function(self, r) self.rust = r end,
        setAngles = function(self, x, y, z) self.angles = { x, y, z } end }
    rejectNext = false
    placed[#placed + 1] = { script = script, dir = dir.name, x = sq:getX(), y = sq:getY(), v = v }
    return v
end

H.setRand(0.5) -- ZombRand: E / W and N / S pick the second, no alarm, no rust
H.side(false, true) -- a dedicated server until the single player section
H.require("MinidoracatTesla/SemiSpawn")
local S = T.SemiSpawn
local SEMI, TRAILER, PUP, CONTAINER = S.CARS[1], S.CARS[2], S.CARS[3], S.CARS[4]

H.section("semi spawn: the lots")
check(S.installed, "the registerVehiclesZone wrap is in")
local function zone(name, kind, x, y, z, w, h) return methods.registerVehiclesZone({}, name, kind, x, y, z, w, h, {}) end
local z1 = zone("", "ParkingStall", 100, 100, 0, 60, 5) -- both fit, one after the other (the footprints 8 and 15 long)
check(z1 and z1.name == "" and registered[1] == "", "the wrap runs vanilla's register and returns its zone")
zone("parkingstall", "ParkingStall", 200, 100, 0, 5, 10)  -- Semi only, north-south: the wall lot
zone("", "ParkingStall", 300, 100, 0, 10, 5)              -- Semi only: the safehouse lot
zone("", "ParkingStall", 400, 100, 0, 10, 5)              -- Semi only: the free lot
zone("", "ParkingStall", 500, 100, 0, 10, 5)              -- Semi only: the lot the engine refuses
zone("", "ParkingStall", 600, 100, 0, 10, 5)              -- Semi only: chance 0
zone("", "ParkingStall", 100, 100, 0, 60, 5)              -- the same rect again: dropped like checkVehiclesZones
zone("", "ParkingStall", 700, 100, 1, 30, 5)              -- upstairs: not a lot
zone("", "TrafficJam", 800, 100, 0, 30, 5)                -- another kind
zone("", "ParkingStall", 900, 100, 0, 7, 5)               -- too short for the Semi
zone("", "ParkingStall", 1000, 100, 0, 30, 2)             -- too narrow
zone("", "ParkingStall", 1100, 100, 0, 10, 5)             -- Semi only: a long car's body over it
zone("", "ParkingStall", 1200, 100, 0, 10, 5)             -- Semi only: placed while another waits
zone("", "ParkingStall", 1300, 100, 0, 10, 5)             -- Semi only: the settle
zone("", "ParkingStall", 1400, 100, 0, 10, 5)             -- Semi only: the chance turned down
zone("", "ParkingStall", 1500, 100, 0, 14, 5)             -- 14 long: the Semi, not the trailer (15)
zone("", "ParkingStall", 1600, 100, 0, 15, 5)             -- 15 long: both
zone("", "ParkingStall", 1700, 100, 0, 10, 5)             -- room for one: a Semi and a 28 ft trailer hit it at once
check(#S.zones == 15, "parkingstall zones at z 0, no duplicate rect: " .. #S.zones)
H.fire("OnLoadedMapZones")
local function near(a, b) return math.abs(a - b) < 0.006 end
check(near(SEMI.a, 2.64) and near(SEMI.b, 3.85) and near(TRAILER.a, 9.61) and near(TRAILER.b, 3.73)
    and near(SEMI.wid, 2.079) and near(TRAILER.wid, 2.148),
    "the bodies from the script's extents and centre of mass = the measured ones (semiA-bcd-1): Semi a " .. SEMI.a
    .. " b " .. SEMI.b .. ", trailer a " .. TRAILER.a .. " b " .. TRAILER.b)
-- isIntersectingSquare round the car put down squared, relative to its square (RESULTS-A.md, SP and a dedicated
-- server's client the same): x0, y0, x1, y1
local MEASURED = {
    semi = { N = { -2, -3, 1, 3 }, E = { -4, -2, 2, 1 }, S = { -2, -4, 1, 2 }, W = { -3, -2, 3, 1 } },
    trailer = { N = { -2, -10, 1, 3 }, E = { -4, -2, 9, 1 }, S = { -2, -4, 1, 9 }, W = { -10, -2, 3, 1 } },
}
for _, car in ipairs({ SEMI, TRAILER }) do
    for dir, m in pairs(MEASURED[car.key]) do
        local x0, y0, x1, y1 = S.box(car, dir)
        local got = { math.floor(x0), math.floor(y0), math.floor(x1), math.floor(y1) }
        local f = { S.footprint(0, 0, dir, car) }
        check(got[1] == m[1] and got[2] == m[2] and got[3] == m[3] and got[4] == m[4]
            and f[1] <= m[1] and f[2] <= m[2] and f[3] >= m[3] and f[4] >= m[4],
            car.key .. " facing " .. dir .. ": the squares under the box = the measured " .. table.concat(m, ",")
            .. " (got " .. table.concat(got, ",") .. "), the footprint with the margin round them (" .. table.concat(f, ",") .. ")")
    end
end
check(SEMI.need == 8 and TRAILER.need == 15, "a lot's long side needs the footprint: Semi " .. tostring(SEMI.need)
    .. ", trailer " .. tostring(TRAILER.need) .. " (vanilla map: 1,563 and 1,293 lots)")
-- S.place draws one way along the lot and never tries the other: right only while both ways take the same length
for _, car in ipairs(S.CARS) do
    local _, n0, _, n1 = S.footprint(0, 0, "N", car)
    local _, s0, _, s1 = S.footprint(0, 0, "S", car)
    check(n1 - n0 == s1 - s0 and car.a <= S.NEAR and car.b <= S.NEAR,
        car.key .. ": the same length facing either way (" .. n1 - n0 + 1 .. "), its body within S.NEAR of its position")
end
check(PUP.key == "pup" and PUP.need == 8, "the 28 ft trailer: lots of 8 or longer, the Semi's (" .. tostring(PUP.need) .. ")")
check(CONTAINER.key == "container" and CONTAINER.need == 11, "the 40 ft container: 11 or longer (" .. tostring(CONTAINER.need) .. ")")
local function lotsIn(wx, wy)
    local t, l = {}, S.byChunk[wx * 100000 + wy] or {}
    for i = 1, #l, 2 do t[#t + 1] = S.CARS[l[i + 1]].key .. "@" .. S.zones[l[i]].x end
    return table.concat(t, " ")
end
check(lotsIn(12, 12) == "semi@100 trailer@100 pup@100 container@100" and lotsIn(19, 13) == lotsIn(12, 12),
    "the 60 x 5 lot: every car, in every chunk it touches (" .. lotsIn(12, 12) .. ")")
check(lotsIn(112, 12) == "" and lotsIn(125, 12) == "", "too short (7) or too narrow: no lot")
check(lotsIn(37, 12) == "semi@300 pup@300", "a 10 x 5 lot: not the 53 ft trailer, not the container")
check(lotsIn(187, 12) == "semi@1500 pup@1500 container@1500" and lotsIn(200, 12) == "semi@1600 trailer@1600 pup@1600 container@1600",
    "14 long: not the 53 ft trailer; 15 long: it too")

H.section("semi spawn: the roll")
local seed = 12345
local same = S.roll(S.zones[1], 1, seed) == S.roll(S.zones[1], 1, seed)
local hits, n = 0, 0
for x = 0, 99 do
    for y = 0, 99 do
        n = n + 1
        if S.roll({ x = 3000 + x * 37, y = 9000 + y * 41, w = 10, h = 5 }, 1, seed) * 100 < 1.5 then hits = hits + 1 end
    end
end
check(same and hits > 100 and hits < 200, "the same lot rolls the same; 1.5% of 10000 lots hit: " .. hits)
-- the rolls of the released cars: a change here gives old saves other lots than the ones they have done marks for
check(math.floor(S.roll(S.zones[1], 1, seed) * 2147483647 + 0.5) == 1543951768
    and math.floor(S.roll(S.zones[1], 2, seed) * 2147483647 + 0.5) == 1782926988, "the Semi's and the trailer's rolls as released")
-- the later cars' own rolls: at 10% each alone about 1 lot in 10, and any pair with one of them in it about 1 in 100
do
    local n1, n2 = {}, {}
    for x = 0, 99 do
        for y = 0, 99 do
            local hit = {}
            for ci = 1, #S.CARS do
                hit[ci] = S.roll({ x = 3000 + x * 37, y = 9000 + y * 41, w = 20, h = 5 }, ci, seed) < 0.1
                if hit[ci] then
                    n1[ci] = (n1[ci] or 0) + 1
                    for cj = 1, ci - 1 do if hit[cj] then n2[ci .. "+" .. cj] = (n2[ci .. "+" .. cj] or 0) + 1 end end
                end
            end
        end
    end
    local ok, line = true, ""
    for ci = 3, #S.CARS do
        ok = ok and n1[ci] > 850 and n1[ci] < 1150
        for cj = 1, ci - 1 do
            local c = n2[ci .. "+" .. cj] or 0
            ok, line = ok and c > 60 and c < 140, line .. " " .. ci .. "+" .. cj .. "=" .. c
        end
    end
    check(ok, "the later cars roll apart from every other car (10000 lots at 10%, both hit:" .. line .. ")")
end
-- the trailer's lots at twice the chance (user 2026-11-18): a roll between the chance and twice it is the trailer's only
local rs, rt = S.roll(S.zones[1], 1, seed) * 100, S.roll(S.zones[1], 2, seed) * 100
check(S.hit(S.zones[1], 1, seed, rs * 1.01) and not S.hit(S.zones[1], 1, seed, rs * 0.99)
    and S.hit(S.zones[1], 2, seed, rt * 0.51) and not S.hit(S.zones[1], 2, seed, rt * 0.49),
    "a hit: the Semi's roll under the chance, the trailer's under twice it (rolls " .. rs .. ", " .. rt .. ")")
local s1 = S.seed()
seedString = "Kentucky1994"
local s2 = S.seed()
seedString = ""
local s0 = S.seed()
seedString = "Kentucky1993"
check(s1 == S.seed() and s1 ~= s2 and s0 == 0 and s1 > 0 and s1 < 2147483647,
    "the seed from the world generation seed string: the same string the same seed, another one another (" .. s1 .. ")")

local function chunkAt(ox, oy)
    return { getGridSquare = function(_, x, y, z) return square(ox + x, oy + y) end }
end
local hooks = H.count("EveryOneMinute")
local function queued() local c = 0 for _ in pairs(S.queue) do c = c + 1 end return c end
local done = function() return ModData.getOrCreate(S.MODDATA).done end

H.section("semi spawn: placed")
SandboxVars.MinidoracatTesla.SemiSpawnChance = 100
-- the 60 x 5 lot painted and grown over: road paint along its middle row, grass along the row past it (no collision:
-- they block nothing, semiA-lots-2)
local painted = {}
for x = 96, 163 do painted[x .. ",102"] = { paint = true }; painted[x .. ",103"] = { grass = true } end
setMods(painted)
H.fire("LoadChunk", chunkAt(96, 96))
H.fire("LoadChunk", chunkAt(104, 96)) -- the same lot from its next chunk: queued once
check(queued() == 2 and H.count("EveryOneMinute") == hooks + 1, "a hit lot's chunk loads: both cars queued, one minute hook")
H.fire("EveryOneMinute")
check(#placed == 0, "nothing before the chunk settles")
H.advanceMs(S.SETTLE_MS)
H.fire("EveryOneMinute")
check(#placed == 1, "settled: one lot a minute")
H.fire("EveryOneMinute")
check(#placed == 2 and queued() == 0 and H.count("EveryOneMinute") == hooks, "both put down, the queue empty, hook removed")
local function box(p)
    local car = p.script == SEMI.script and SEMI or TRAILER
    return { S.footprint(p.x, p.y, p.dir, car) }
end
local a, b = box(placed[1]), box(placed[2])
local inLot = true
for _, f in ipairs({ a, b }) do
    -- the footprint with the margin inside the lot's long side
    if f[1] < 100 or f[3] > 159 then inLot = false end
end
check(inLot and placed[1].y == 102 and placed[2].y == 102 and placed[1].dir == "W" and placed[2].dir == "W",
    "along the lot's long side, on its middle row, over the paint and the grass")
check(a[3] < b[1] or b[3] < a[1], "the second car not on the first (" .. a[1] .. "-" .. a[3] .. ", " .. b[1] .. "-" .. b[3] .. ")")
local ang1, ang2 = placed[1].v.angles, placed[2].v.angles
check(ang1 and ang2 and ang1[1] == 0 and math.abs(ang1[2] - 270) < 1e-9 and ang1[3] == 0 and math.abs(ang2[2] - 270) < 1e-9,
    "squared to its heading when put down: setAngles(0, deg(W's angle + pi) = 270, 0)")
local v = placed[1].v
check(v.zone == "parkingstall" and v.type == "parkingstall" and v.parts[1].cond == "random" and v.parts[2].cond == "random",
    "a parked car's condition: parkingstall zone and type, each part's random condition")
check(v.parts[2].amount == 35 and v.parts[3].amount == 35 and v.parts[1].amount == 20 and v.rust == 0,
    "tyres full, other parts untouched, rust by the zone quality")
-- the alarm (rand 0 = the sandbox chance hits): vanilla's door create takes it off an unlocked car (Vehicles.lua:158-170)
local function alarmOf(script, locked)
    doorLocked = locked
    local c = addVehicleDebug(script, { name = "W" }, nil, { getX = function() return 0 end, getY = function() return 0 end })
    placed[#placed] = nil
    H.setRand(0)
    S.naturalize(c)
    H.setRand(0.5)
    doorLocked = false
    return c.alarmed
end
check(alarmOf(SEMI.script, true) == true and alarmOf(SEMI.script, false) == nil and alarmOf(TRAILER.script, true) == nil,
    "the alarm: a locked Semi can have one; an unlocked one never (its first door pull would sound it), nor a trailer")
local k1 = S.lotKey(S.zones[1], SEMI)
check(done()[k1] == S.RULES and done()[S.lotKey(S.zones[1], TRAILER)] == S.RULES, "both lots done with the rules' version")

H.section("semi spawn: rolled once")
H.fire("LoadChunk", chunkAt(96, 96))
check(queued() == 0 and H.count("EveryOneMinute") == hooks, "the lot loads again (this session or the next): done in ModData, nothing queued")

H.section("semi spawn: no room")
-- a dedicated server: the first minute sees the lot's chunks loaded, SETTLE later it is put down
local function settleTick()
    H.fire("EveryOneMinute")
    H.advanceMs(S.SETTLE_MS)
    H.fire("EveryOneMinute")
end
-- the north-south lot 200,100 5 x 10: a fence on its middle row under every place the Semi could take
setMods({ ["201,105"] = { trans = true }, ["202,105"] = { trans = true }, ["203,105"] = { trans = true } })
H.fire("LoadChunk", chunkAt(200, 104))
settleTick()
check(#placed == 2 and done()[S.lotKey(S.zones[2], SEMI)] == S.RULES and H.count("EveryOneMinute") == hooks,
    "a fence in the way: no car, the lot done")
setMods({ ["305,102"] = { safe = true } }) -- one square of the lot in a safehouse
H.fire("LoadChunk", chunkAt(296, 96))
settleTick()
check(#placed == 2 and done()[S.lotKey(S.zones[3], SEMI)] == S.RULES, "one square under the body in a safehouse: no car")

setMods({ ["1,1"] = { solid = true }, ["2,1"] = { car = true }, ["3,1"] = { player = true }, ["4,1"] = { inside = true },
    ["5,1"] = { safe = true }, ["6,1"] = { zombie = true }, ["7,1"] = { paint = true }, ["8,1"] = { grass = true },
    ["9,1"] = { trans = true }, ["10,1"] = { tree = true }, ["11,1"] = { stairs = true }, ["12,1"] = { thump = true },
    ["13,1"] = { item = true }, ["14,1"] = { flag = "WallN" }, ["15,1"] = { flag = "HoppableW" },
    ["16,1"] = { flag = "GarageDoor" } })
local function sqFree(x) return S.free(square(x, 1)) end
check(sqFree(0) and sqFree(6) and sqFree(7) and sqFree(8) and not S.free(nil),
    "a square: clear floor, a zombie, road paint, grass yes")
local blocked = {}
for x = 1, 16 do
    if x < 6 or x > 8 then blocked[#blocked + 1] = sqFree(x) and x or nil end
end
check(#blocked == 0, "a square: solid, a car, a player, indoors, a safehouse, a fence, a tree, stairs, a player's build, "
    .. "an item on it, a wall edge, a hoppable edge, a garage door no (free: " .. table.concat(blocked, ",") .. ")")

H.section("semi spawn: waits for its squares")
setMods({ ["405,102"] = { zombie = true } })
unloaded = true
H.fire("LoadChunk", chunkAt(400, 96))
H.advanceMs(S.SETTLE_MS)
H.fire("EveryOneMinute")
check(#placed == 2 and queued() == 1 and H.count("EveryOneMinute") == hooks + 1, "squares around it not loaded: it waits")
H.advanceMs(S.TTL_MS)
H.fire("EveryOneMinute")
check(queued() == 0 and done()[S.lotKey(S.zones[4], SEMI)] == nil and H.count("EveryOneMinute") == hooks,
    "never loaded: dropped from the queue, not done")
unloaded = false
H.fire("LoadChunk", chunkAt(400, 96))
settleTick()
check(#placed == 3 and placed[3].x == 404, "loaded next time: put down over the zombie at 405 (it does not block, as vanilla)")

H.section("semi spawn: refused")
rejectNext = true
H.fire("LoadChunk", chunkAt(496, 96))
settleTick()
check(#placed == 4 and placed[4].v.zone == nil and done()[S.lotKey(S.zones[5], SEMI)] == S.RULES,
    "the engine refuses it (sqlId -1): left alone, the lot done")

H.section("semi spawn: a long car standing off the lot")
-- the lot 1100,100 10 x 5: a car standing 8 squares north of its middle row (further than isVehicleIntersecting's
-- 4, the squares say free) with its body over the whole lot; another one far off is not even asked
local over, far = otherCar(1105, 94, 1095, 95, 1115, 106), otherCar(5000, 5000, 4990, 4990, 5010, 5010)
others = { over, far }
H.fire("LoadChunk", chunkAt(1096, 96))
settleTick()
check(#placed == 4 and done()[S.lotKey(S.zones[9], SEMI)] == S.RULES and over.asked > 0 and far.asked == 0,
    "every car in the cell near the lot asked (isIntersectingSquare): its body over the lot, no room")
others = {}

H.section("semi spawn: a lot waiting does not hold the others up")
-- the lot at 1300 queued first, its chunks not loaded; the one at 1200 a moment later
unloaded = { 1280, 1340 }
H.fire("LoadChunk", chunkAt(1296, 96))
H.advanceMs(1)
H.fire("LoadChunk", chunkAt(1200, 96))
settleTick()
local kA = S.lotKey(S.zones[11], SEMI)
check(#placed == 5 and placed[5].x >= 1200 and placed[5].x < 1210 and queued() == 1 and S.queue[kA] and not S.queue[kA].ready
    and done()[kA] == nil, "the older lot still not loaded: the newer one put down past it, the older waits")

H.section("semi spawn: SETTLE from its chunks all loaded")
-- the lot at 1300 has been queued SETTLE and more: loaded now, it still waits SETTLE from this minute
unloaded = false
H.fire("EveryOneMinute")
H.advanceMs(S.SETTLE_MS - 1)
H.fire("EveryOneMinute")
check(#placed == 5 and S.queue[kA], "loaded a minute ago, queued long before: not before SETTLE from the load")
unloaded = { 1280, 1340 } -- one chunk gone again: the settle starts over
H.fire("EveryOneMinute")
unloaded = false
H.fire("EveryOneMinute")
H.advanceMs(S.SETTLE_MS - 1)
H.fire("EveryOneMinute")
check(#placed == 5 and S.queue[kA], "a chunk unloaded in between: SETTLE again from the reload")
H.advanceMs(1)
H.fire("EveryOneMinute")
check(#placed == 6 and placed[6].x >= 1300 and done()[kA] == S.RULES and H.count("EveryOneMinute") == hooks,
    "SETTLE after the reload: put down")

H.section("semi spawn: the chance turned down with lots queued")
H.fire("LoadChunk", chunkAt(1400, 96))
local kC = S.lotKey(S.zones[12], SEMI)
SandboxVars.MinidoracatTesla.SemiSpawnChance = 0
H.fire("EveryOneMinute")
check(#placed == 6 and queued() == 0 and done()[kC] == nil and H.count("EveryOneMinute") == hooks,
    "chance 0 before it settles: off the queue, not done, hook removed")
SandboxVars.MinidoracatTesla.SemiSpawnChance = 100
H.fire("LoadChunk", chunkAt(1400, 96))
settleTick()
check(#placed == 7 and placed[7].x >= 1400 and done()[kC] == S.RULES, "turned back up: its next load puts it down")

H.section("semi spawn: its car already in the lot (G1)")
-- the Semi's lot 1500,100 14 x 5: a Semi standing just north of it (not in the lot, not over it) is no record; nor is
-- one on a deck above it, one driving through it, one on the next lot's first square (bodies kept off the lot here)
local k15 = S.lotKey(S.zones[13], SEMI)
others = { otherCar(1509, 94, 1509, 94, 1509, 94, SEMI.script), otherCar(1505, 102, 1509, 94, 1509, 94, SEMI.script, 1),
    otherCar(1506, 102, 1509, 94, 1509, 94, SEMI.script, 0, -40), otherCar(1514, 102, 1509, 94, 1509, 94, SEMI.script) }
H.fire("LoadChunk", chunkAt(1496, 96))
settleTick()
check(#placed == 8 and placed[8].x >= 1500 and placed[8].x < 1520 and done()[k15] == S.RULES,
    "a Semi parked off the lot, above it, driving through, on the next lot's edge: the lot gets its own")
others = {}
-- a crash after vehicles.db took the car, before the world save took the done mark: the next session sees the lot
-- again, with the car we put down standing in it
done()[k15] = nil
local p = placed[8]
others[#others + 1] = otherCar(p.x, p.y, p.x - 1, p.y - 1, p.x + 1, p.y + 1, SEMI.script)
H.fire("LoadChunk", chunkAt(1496, 96))
settleTick()
check(#placed == 8 and done()[k15] == S.RULES and queued() == 0 and H.count("EveryOneMinute") == hooks,
    "the done mark lost, its Semi in the lot: nothing put down again, the lot done")
check(ModData.getOrCreate(S.MODDATA).seed == nil, "no seed kept in ModData: the world's seed string is the record")
others = {}

H.section("semi spawn: chance 0")
SandboxVars.MinidoracatTesla.SemiSpawnChance = 0
H.fire("LoadChunk", chunkAt(600, 96))
check(queued() == 0 and H.count("EveryOneMinute") == hooks, "chance 0: nothing queued, no hook")

H.section("semi spawn: single player")
SandboxVars.MinidoracatTesla.SemiSpawnChance = 100
H.side(false, false)
H.fire("LoadChunk", chunkAt(600, 96))
H.fire("EveryOneMinute")
check(#placed == 9 and placed[9].x >= 600 and queued() == 0 and H.count("EveryOneMinute") == hooks,
    "single player: put down the next game minute, no settle wait")
H.side(false, true)

H.section("semi spawn: the trailer's doubled chance, from the load to the put-down")
-- the 15 long lot 1600,100, the chance between half the trailer's roll and the roll: only the doubling hits it, and
-- the minute's re-roll must hit it as the load did (else it leaves the queue unplaced)
local zt = S.zones[14]
local pct = S.roll(zt, 2, S.seed()) * 100 * 0.6
SandboxVars.MinidoracatTesla.SemiSpawnChance = pct
local semiToo = S.hit(zt, 1, S.seed(), pct)
H.fire("LoadChunk", chunkAt(1600, 96))
settleTick()
local last = placed[#placed]
check(not semiToo and #placed == 10 and last.script == TRAILER.script and last.x >= 1600
    and done()[S.lotKey(zt, TRAILER)] == S.RULES and done()[S.lotKey(zt, SEMI)] == nil and queued() == 0,
    "a trailer's roll between the chance and twice it: the trailer put down, no Semi")
SandboxVars.MinidoracatTesla.SemiSpawnChance = nil
check(T.semiSpawnPct() == 1.5, "unset: 1.5%")

H.section("semi spawn: the other trailers' own roll and switch (SemiOtherTrailersSpawnChance)")
do
    local SV = SandboxVars.MinidoracatTesla
    local kP, kC, n0 = S.lotKey(S.zones[1], PUP), S.lotKey(S.zones[1], CONTAINER), #placed
    -- an old save: the 60 x 5 lot is done for the Semi and the 53 ft trailer
    check(done()[k1] == S.RULES and done()[S.lotKey(S.zones[1], TRAILER)] == S.RULES and done()[kP] == nil, "fixture: a lot of an old save")
    setMods({})
    SV.SemiSpawnChance, SV.SemiOtherTrailersSpawnChance = 100, 0
    H.fire("LoadChunk", chunkAt(96, 96))
    check(queued() == 0 and done()[kP] == nil, "0: none queued, the Semi's own chance no matter, not done")
    SV.SemiSpawnChance, SV.SemiOtherTrailersSpawnChance = 0, 100
    H.fire("LoadChunk", chunkAt(96, 96))
    check(queued() == 0 and T.semiOtherSpawnPct() == 0, "the Semi's chance 0: the other trailers off with it")
    SV.SemiSpawnChance = 100
    H.fire("LoadChunk", chunkAt(96, 96))
    check(queued() == 2 and S.queue[kP] and S.queue[kC], "on: the lot rolls for each of the other trailers, not again for the released two")
    SV.SemiOtherTrailersSpawnChance = 0
    H.fire("EveryOneMinute")
    check(queued() == 0 and done()[kP] == nil, "turned down while it waits: off the queue, not done")
    SV.SemiOtherTrailersSpawnChance = 100
    H.fire("LoadChunk", chunkAt(96, 96))
    settleTick()
    H.fire("EveryOneMinute")
    local ok = #placed == n0 + 2 and queued() == 0 and done()[kP] == S.RULES and done()[kC] == S.RULES
    for i, car in ipairs({ PUP, CONTAINER }) do
        local p = placed[n0 + i]
        local f = { S.footprint(p.x, p.y, p.dir, car) }
        ok = ok and p.script == car.script and f[1] >= 100 and f[3] <= 159
    end
    check(ok, "each put down inside the lot, one a minute, done under its own key")
    H.fire("LoadChunk", chunkAt(96, 96))
    check(queued() == 0, "the lot loads again: once only")
    -- one lot, room for one, both rolled a hit in the same load: the older car goes first
    H.fire("LoadChunk", chunkAt(1696, 96))
    check(queued() == 2, "a Semi and a 28 ft trailer queued for the 10 long lot")
    settleTick()
    H.fire("EveryOneMinute")
    check(#placed == n0 + 3 and placed[#placed].script == SEMI.script and done()[S.lotKey(S.zones[15], PUP)] == S.RULES and queued() == 0,
        "the Semi takes it as before the new trailer existed; no room for the trailer")
    -- what people put on an old lot blocks every car
    setMods({ ["1,1"] = { crop = true }, ["2,1"] = { gen = true }, ["3,1"] = { chair = true }, ["4,1"] = { paint = true },
        ["5,1"] = { trash = true }, ["6,1"] = { hedge = true } })
    ok = true
    for x = 1, 3 do ok = ok and not S.free(square(x, 1)) end
    check(ok, "a crop, a generator, furniture: no room")
    for x = 4, 6 do ok = ok and S.free(square(x, 1)) end
    check(ok, "road paint, litter, wild grass: room")
    setMods({ ["505,102"] = { crop = true } }) -- under every place the trailer could take on the 10 long lot
    H.fire("LoadChunk", chunkAt(496, 96))
    settleTick()
    check(#placed == n0 + 3 and done()[S.lotKey(S.zones[5], PUP)] == S.RULES, "a crop on the lot: nothing over it")
    local bed, rows = { x = 5000, y = 100, w = 60, h = 5 }, {}
    for x = 5000, 5059, 5 do rows[x .. ",102"] = { crop = true } end
    for _, car in ipairs(S.CARS) do
        setMods({ ["5029,102"] = { crop = true } }) -- in the middle, where it looks first
        S.recent = {}
        local n1, res = #placed, S.place(bed, car, 0)
        local p = placed[#placed]
        local x0, _, x1 = S.footprint(p.x, p.y, p.dir, car)
        ok = res == "placed" and #placed == n1 + 1 and (x1 < 5029 or x0 > 5029) and x0 >= 5000 and x1 <= 5059
        setMods(rows)
        S.recent = {}
        check(ok and S.place(bed, car, 0) == "noroom" and #placed == n1 + 1,
            car.key .. ": put down beside a crop in the middle of the lot, none between crops 5 apart")
    end
    setMods({})
    SV.SemiSpawnChance, SV.SemiOtherTrailersSpawnChance = nil, nil
    check(T.semiOtherSpawnPct() == 1.5, "unset: 1.5%")
    SV.SemiOtherTrailersSpawnChance = 0
    S.recent = {}
end

H.section("semi spawn: livery table (MinidoracatTeslaAPI.semiSpawns, R5)")
local API = MinidoracatTeslaAPI
local savedSpawns = API.semiSpawns
local function skipLogs(from, text)
    local c = 0
    for i = from + 1, #H.logLines do
        local ln = H.logLines[i]
        if ln:find("[MinidoracatTeslaFor42] semi spawn: row ", 1, true) == 1
            and (not text or ln:find(text, 1, true)) then c = c + 1 end
    end
    return c
end
-- 10: every S.CARS key exists in API.semiSpawns with its own factory script row
do
    local okAll = type(API.semiSpawns) == "table"
    for _, car in ipairs(S.CARS) do
        local e = okAll and API.semiSpawns[car.key]
        local r = type(e) == "table" and type(e.vehicles) == "table" and e.vehicles[car.script]
        okAll = okAll and type(r) == "table" and type(r.spawnChance) == "number" and r.spawnChance > 0
    end
    check(okAll, "every S.CARS key is in API.semiSpawns with its own factory script row")
end
-- 1: factory row only -> always the factory script across rand 0, 0.5, 0.999
do
    local ok = true
    for _, r in ipairs({ 0, 0.5, 0.999 }) do
        H.setRand(r)
        ok = ok and S.pick(SEMI) == SEMI.script and S.pick(TRAILER) == TRAILER.script
    end
    H.setRand(0.5)
    check(ok, "factory row only: rand 0 / 0.5 / 0.999 all pick the factory Semi and trailer")
end
-- register two Semi liveries and one trailer livery for cases 2-9
local LFOOD = "Base.TestLivSpawn_Semi_Food"
local LRED = "Base.TestLivSpawn_Semi_Red"
local LTRAILER = "Base.TestLivSpawn_SemiTrailer_Food"
check(H.livery({ api = 1, id = "TestLivSpawn_Semi_Food", base = "MinidoracatTesla_Semi", uv = 1,
        colors = { { h = 0.05, s = 0.7, v = 0.7 } } })
    and H.livery({ api = 1, id = "TestLivSpawn_Semi_Red", base = "MinidoracatTesla_Semi", uv = 1,
        colors = { { h = 0.0, s = 0.8, v = 0.6 } } })
    and H.livery({ api = 1, id = "TestLivSpawn_SemiTrailer_Food", base = "MinidoracatTesla_SemiTrailer", uv = 1 }),
    "fixture: two Semi liveries and one trailer livery registered")
local semiRows = API.semiSpawns.semi.vehicles
local trailerRows = API.semiSpawns.trailer.vehicles
-- 2: two registered Semi liveries at 10 each beside factory 100 -> 100 / 10 / 10 over 120 uniform draws
semiRows[LFOOD] = { spawnChance = 10 }
semiRows[LRED] = { spawnChance = 10 }
do
    local cnt = {}
    for k = 0, 119 do
        H.setRand((k + 0.5) / 120)
        local sc = S.pick(SEMI)
        cnt[sc] = (cnt[sc] or 0) + 1
    end
    H.setRand(0.5)
    check(cnt[SEMI.script] == 100 and cnt[LFOOD] == 10 and cnt[LRED] == 10,
        "two Semi liveries at 10 each beside factory 100: 100 / 10 / 10 over 120 draws (got "
        .. tostring(cnt[SEMI.script]) .. "/" .. tostring(cnt[LFOOD]) .. "/" .. tostring(cnt[LRED]) .. ")")
end
-- 3: unregistered ID at weight 1000 -> never picked, logged once across two picks
do
    local UNREG = "Base.TestLivSpawn_Semi_Unreg"
    semiRows[UNREG] = { spawnChance = 1000 }
    local log0, hitUnreg = #H.logLines, 0
    for _, r in ipairs({ 0, 0.5, 0.999 }) do
        H.setRand(r)
        if S.pick(SEMI) == UNREG then hitUnreg = hitUnreg + 1 end
    end
    S.pick(SEMI)
    H.setRand(0.5)
    semiRows[UNREG] = nil
    check(hitUnreg == 0 and skipLogs(log0, UNREG) == 1,
        "unregistered ID with weight 1000: 0 picks, skipped logged once across repeated picks")
end
-- 4: Model Y and trailer livery under semi -> 0 picks; same trailer livery under trailer -> picked
do
    local MY = "Base.MinidoracatTesla_ModelY"
    semiRows[MY] = { spawnChance = 500 }
    semiRows[LTRAILER] = { spawnChance = 500 }
    local log0, badHits = #H.logLines, 0
    for k = 0, 19 do
        H.setRand((k + 0.5) / 20)
        local sc = S.pick(SEMI)
        if sc == MY or sc == LTRAILER then badHits = badHits + 1 end
    end
    semiRows[MY], semiRows[LTRAILER] = nil, nil
    trailerRows[LTRAILER] = { spawnChance = 100 }
    local trHits = 0
    for k = 0, 19 do
        H.setRand((k + 0.5) / 20)
        if S.pick(TRAILER) == LTRAILER then trHits = trHits + 1 end
    end
    trailerRows[LTRAILER] = nil
    H.setRand(0.5)
    check(badHits == 0 and skipLogs(log0, MY) == 1 and skipLogs(log0, LTRAILER) == 1 and trHits == 10,
        "Model Y and trailer livery in semi: 0 picks (logged); same trailer livery in trailer: picked (" .. trHits .. "/20)")
end
-- a livery of each later trailer: drawn from its own table, never from another trailer's
do
    local rows, ok = API.semiSpawns, true
    for car, id in pairs({ [PUP] = "TestLivSpawn_SemiTrailerPup_Food", [CONTAINER] = "TestLivSpawn_SemiTrailerContainer_Food" }) do
        ok = ok and H.livery({ api = 1, id = id, base = car.script:sub(6), uv = 1 })
        for _, other in ipairs(S.CARS) do rows[other.key].vehicles["Base." .. id] = { spawnChance = 1000000 } end
        H.setRand(0.5)
        for _, other in ipairs(S.CARS) do ok = ok and (S.pick(other) == "Base." .. id) == (other == car) end
        for _, other in ipairs(S.CARS) do rows[other.key].vehicles["Base." .. id] = nil end
        T.Livery.byId["Base." .. id], H.vehicleScripts["Base." .. id] = nil, nil
    end
    check(ok, "a livery of the 28 ft trailer, of the container: picked for its own trailer only")
end
-- 5: bad rows and weights: 0, -5, "10", NaN, row=true, numeric key, a table key whose tostring fails -> none picked,
-- no error; 0 and -5 not logged
do
    semiRows[LFOOD], semiRows[LRED] = nil, nil
    local ZERO, NEG = "Base.TestLivSpawn_Semi_Zero", "Base.TestLivSpawn_Semi_Neg"
    semiRows[ZERO] = { spawnChance = 0 }
    semiRows[NEG] = { spawnChance = -5 }
    local log0 = #H.logLines
    local pZero = S.pick(SEMI)
    local silentOff = skipLogs(log0) == 0 and pZero == SEMI.script
    semiRows[ZERO], semiRows[NEG] = nil, nil
    local badKey = setmetatable({}, { __tostring = function() error("format failed") end })
    local badKeys = { "Base.TestLivSpawn_Str", "Base.TestLivSpawn_NaN", badKey, "Base.TestLivSpawn_Bool", 42 }
    semiRows[badKeys[1]] = { spawnChance = "10" }
    semiRows[badKeys[2]] = { spawnChance = 0 / 0 }
    semiRows[badKeys[3]] = { spawnChance = 10 }
    semiRows[badKeys[4]] = true
    semiRows[badKeys[5]] = { spawnChance = 10 }
    local log1, allOk, badPick = #H.logLines, true, 0
    for _, r in ipairs({ 0, 0.5, 0.999 }) do
        H.setRand(r)
        local ok, sc = pcall(S.pick, SEMI)
        if not ok then allOk = false elseif sc ~= SEMI.script then badPick = badPick + 1 end
    end
    H.setRand(0.5)
    for _, k in ipairs(badKeys) do semiRows[k] = nil end
    check(silentOff and allOk and badPick == 0 and skipLogs(log1) == 5 and skipLogs(log1, "row table skipped") == 1,
        "bad weights (0, -5, '10', NaN, row=true, numeric key, unprintable table key): no error, none picked, 0/-5 silent, 5 bad rows logged")
end
-- 5b: the weight's top on a registered Semi livery: 1e9 is never picked (logged once), 1000000 itself is
do
    semiRows[SEMI.script].spawnChance = 0
    semiRows[LFOOD] = { spawnChance = 1e9 }
    local log0, hits = #H.logLines, 0
    for _, r in ipairs({ 0, 0.5, 0.999 }) do
        H.setRand(r)
        if S.pick(SEMI) == LFOOD then hits = hits + 1 end
    end
    local overOk = hits == 0 and skipLogs(log0, LFOOD) == 1
    semiRows[LFOOD] = { spawnChance = 1000000 }
    H.setRand(0.5)
    local topOk = S.pick(SEMI) == LFOOD
    semiRows[LFOOD], S.skipped[LFOOD], semiRows[SEMI.script].spawnChance = nil, nil, 100
    check(overOk and topOk, "registered Semi livery: weight 1e9 never picked and logged once, weight 1000000 picked")
end
-- 5c: same 1:1 ratio at a tiny and a normal scale (factory off): both halves picked either way. ZombRandFloat takes
-- and returns Java floats (LuaManager.java ZombRandFloat(float, float)); here it narrows as the engine does, so a
-- total of 2e-50 drawn as ZombRandFloat(0, total) would round to 0 and always give the first row
do
    local keepRand = ZombRandFloat
    local function f32(x) return (string.unpack("f", string.pack("f", x))) end
    ZombRandFloat = function(a, b) return f32(keepRand(f32(a), f32(b))) end
    semiRows[SEMI.script].spawnChance = 0
    local ok = true
    for _, w in ipairs({ 1e-50, 1 }) do
        semiRows[LFOOD], semiRows[LRED] = { spawnChance = w }, { spawnChance = w }
        local got = {}
        for _, r in ipairs({ 0.25, 0.75 }) do
            H.setRand(r)
            got[S.pick(SEMI)] = true
        end
        ok = ok and got[LFOOD] and got[LRED]
    end
    H.setRand(0.5)
    ZombRandFloat = keepRand
    semiRows[LFOOD], semiRows[LRED], semiRows[SEMI.script].spawnChance = nil, nil, 100
    check(ok, "two Semi liveries at 1:1, weights 1e-50 and 1: each picked at rand 0.25 / 0.75")
end
-- a table that is already there without the later keys (a pack's own, a reload): the missing ones are added
do
    local mine = { vehicles = { ["Base.X"] = { spawnChance = 7 } } }
    API.semiSpawns = { semi = mine }
    dofile("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/shared/MinidoracatTesla/API.lua")
    local s = MinidoracatTeslaAPI.semiSpawns
    check(s.semi == mine and s.pup and s.pup.vehicles[PUP.script] and s.container and s.container.vehicles[CONTAINER.script],
        "a semiSpawns table already there keeps its rows and gets the keys it lacks")
    MinidoracatTeslaAPI.semiSpawns, MinidoracatTeslaAPI.roofRack = true, nil
    dofile("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/shared/MinidoracatTesla/API.lua")
    check(MinidoracatTeslaAPI.semiSpawns.semi.vehicles[SEMI.script] and MinidoracatTeslaAPI.roofRack,
        "a pack's semiSpawns that is no table: made anew, the rest of the API loads")
    MinidoracatTeslaAPI.semiSpawns = savedSpawns
end
-- 6: empty vehicles, semiSpawns.semi = nil, semiSpawns = nil -> fallback to car.script
do
    local keepSemi = API.semiSpawns.semi
    local keepVeh = keepSemi.vehicles
    keepSemi.vehicles = {}
    local r1 = S.pick(SEMI)
    API.semiSpawns.semi = nil
    local r2 = S.pick(SEMI)
    API.semiSpawns = nil
    local r3, r4 = S.pick(SEMI), S.pick(TRAILER)
    API.semiSpawns = savedSpawns
    API.semiSpawns.semi = keepSemi
    keepSemi.vehicles = keepVeh
    check(r1 == SEMI.script and r2 == SEMI.script and r3 == SEMI.script and r4 == TRAILER.script,
        "empty vehicles, missing car entry, or nil semiSpawns: falls back to car.script")
end
-- 7: factory 0, livery 10 -> always livery
local keepFactory = semiRows[SEMI.script].spawnChance
semiRows[SEMI.script].spawnChance = 0
semiRows[LFOOD] = { spawnChance = 10 }
do
    local ok = true
    for _, r in ipairs({ 0, 0.5, 0.999 }) do
        H.setRand(r)
        ok = ok and S.pick(SEMI) == LFOOD
    end
    H.setRand(0.5)
    check(ok, "factory weight 0, livery 10: always picks the livery")
end
-- 8: integration LoadChunk -> settleTick places the livery, naturalizes it, logs `... as <script>` keeping log prefix
do
    SandboxVars.MinidoracatTesla.SemiSpawnChance = 100
    S.recent = {}
    local log0, nBefore = #H.logLines, #placed
    H.fire("LoadChunk", chunkAt(1600, 96)) -- zt = S.zones[14]: trailer done earlier, Semi still undone
    settleTick()
    local lp = placed[#placed]
    local foundLine, pKey, px, py, hasAs = nil, nil, nil, nil, false
    for i = log0 + 1, #H.logLines do
        local msg = H.logLines[i]:match("^%[MinidoracatTeslaFor42%] (.+)$")
        if msg then
            local k, x, y = msg:match("^semi spawn: (%a+) at (%d+),(%d+)")
            if k then
                foundLine, pKey, px, py = msg, k, x, y
                hasAs = msg:sub(-#(" as " .. LFOOD)) == " as " .. LFOOD
            end
        end
    end
    check(#placed == nBefore + 1 and lp.script == LFOOD and lp.v.zone == "parkingstall"
        and foundLine ~= nil and pKey == "semi" and px ~= nil and py ~= nil and hasAs,
        "integration: livery Semi placed via LoadChunk->settleTick, parkingstall zone, log keeps prefix and ends with 'as <script>'")
    -- 9: clear done and stand that livery car in the lot -> "there", not placed again
    local k16 = S.lotKey(zt, SEMI)
    done()[k16] = nil
    S.recent = {}
    others = { otherCar(lp.x, lp.y, lp.x - 1, lp.y - 1, lp.x + 1, lp.y + 1, LFOOD) }
    local res = S.place(zt, SEMI, getTimestampMs())
    H.fire("LoadChunk", chunkAt(1600, 96))
    settleTick()
    check(res == "there" and #placed == nBefore + 1 and done()[k16] == S.RULES,
        "done cleared with the livery Semi standing in the lot: 'there', no second car placed")
    others = {}
end
-- restore semiSpawns and clean up livery fixtures
semiRows[SEMI.script].spawnChance = keepFactory
semiRows[LFOOD], semiRows[LRED], trailerRows[LTRAILER] = nil, nil, nil
S.skipped = {}
for _, k in ipairs({ LFOOD, LRED, LTRAILER }) do
    T.Specs[k], T.CarPartNames[k], T.Livery.byId[k], H.vehicleScripts[k] = nil, nil, nil, nil
end

setMods({})
getCell, SafeHouse, ScriptManager, addVehicleDebug, IsoDirections, __classmetatables, IsoWorld, WorldGenParams =
    saved.getCell, saved.SafeHouse, saved.ScriptManager, saved.addVehicleDebug, saved.IsoDirections, saved.cm, saved.IsoWorld,
    saved.WorldGenParams
IsoFlagType, IsoPropertyType = saved.IsoFlagType, saved.IsoPropertyType
SandboxVars.MinidoracatTesla.SemiSpawnChance = saved.pct
SandboxVars.MinidoracatTesla.SemiOtherTrailersSpawnChance = saved.other
