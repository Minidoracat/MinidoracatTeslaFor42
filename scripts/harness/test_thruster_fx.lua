-- Roadster Rocket thruster effects (shared/MinidoracatTesla/ThrusterFx.lua): which models each mode shows, a car
-- without the part, who gets thrustFx, the hiss's start / stop / tail and the fog's fade. Looks, sound and the second
-- client are E2E (R2Fx, temp/plan-roadster2-1124/build/R2Fx.md).
local check = H.check
local T = MinidoracatTesla
local SRC = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/shared/MinidoracatTesla/ThrusterFx.lua"
local saved = { getOnlinePlayers = getOnlinePlayers, getCell = getCell, getIsoMarkers = getIsoMarkers, Vector3f = Vector3f }

-- engine fakes: squares (light 0.1: night, never drawn: no light info), markers (IsoMarkers.addIsoMarker(table, sq, r,
-- g, b, a)), a forward vector
local markers = {}
function getCell()
    return { getGridSquare = function(_, x, y, z)
        return { x = x, y = y, z = z, getLightLevel = function() return 0.1 end, getLightInfo = function() end }
    end }
end
function getIsoMarkers()
    return { addIsoMarker = function(_, tex, sq, r, g, b, a)
        local m = { tex = tex[1], sq = sq, r = r, g = g, b = b, a = a }
        function m:setAlpha(x) self.a = x end
        function m:remove() self.removed = true end
        markers[#markers + 1] = m
        return m
    end }
end
Vector3f = { new = function() return {} end }
local online = {}
function getOnlinePlayers() return { size = function() return #online end, get = function(_, i) return online[i + 1] end } end

local function car(withPart)
    local v = H.vehicle({ script = "Base.MinidoracatTesla_Roadster2" })
    v.shown, v.played, v.stopped = {}, {}, {}
    if withPart then
        v.parts.TeslaThruster = { setModelVisible = function(_, id, on) v.shown[id] = on end }
    end
    local ids = 0
    v.emitter = { playSoundLoopedImpl = function(_, name) ids = ids + 1; v.played[#v.played + 1] = name; return ids end,
        stopSound = function(_, id) v.stopped[#v.stopped + 1] = id end }
    function v:getEmitter() return self.emitter end
    function v:getForwardVector(out) out.x, out.z = function() return 0 end, function() return 1 end return out end -- +y
    return v
end
local function shown(v)
    local t = {}
    for _, id in ipairs({ "Lift", "Side", "Rear" }) do if v.shown[id] then t[#t + 1] = id end end
    return table.concat(t, "+")
end

-- SP: set() shows the models and calls the client handler straight away
H.side(false, false)
local onStart = {} -- ThrusterFx's OnGameStart, called straight (not every module's)
rawset(Events, "OnGameStart", { Add = function(fn) onStart[#onStart + 1] = fn end })
dofile(SRC)
rawset(Events, "OnGameStart", nil)
local F = T.ThrusterFx
local minute0, tick0 = H.count("EveryOneMinute"), H.count("OnTick") -- other modules' handlers
local function minutes() return H.count("EveryOneMinute") - minute0 end
local function ticks() return H.count("OnTick") - tick0 end
local v = car(true)
F.set(v, "lift")
check(shown(v) == "Lift" and v.played[1] == F.SOUND and #v.played == 1 and minutes() == 1 and #markers == 1
    and markers[1].tex == F.GLOW and markers[1].sq.x == 100 + F.GLOW_AT and markers[1].sq.y == 100 + F.GLOW_AT
    and markers[1].r == 1 and ticks() == 2,
    "SP lift from rest: Lift only, the hiss starts with its game-minute check, the take-off glow in front of the car, the floor's tick on")
F.set(v, "flip")
check(shown(v) == "Lift+Side" and #v.played == 1 and #markers == 1, "flip: Lift + Side, the same hiss, no glow")
F.set(v, "lift")
check(#markers == 1, "lift again in the air: no glow")
F.set(v, "boost")
local nb, fog = #F.PUFFS.boost, markers[2]
local mist = "media/textures/MinidoracatTesla/RocketMist"
check(shown(v) == "Rear" and #markers == 1 + nb and fog.tex == mist .. "Knot.png"
    and fog.sq.x == 100 and fog.sq.y == 100 - F.FOG_BEHIND and fog.a == 0
    and fog.r == F.FOG_MIN_LIGHT and fog.g == fog.r and fog.b == fog.r and ticks() == 2,
    "boost: Rear only, its puffs right behind the tail (facing +y), a dark square's grey, fading in, the jets' tick on")
F.set(v, "land")
local nl = #F.PUFFS.land
check(shown(v) == "" and #v.stopped == 1 and v.played[2] == F.SOUND_END and #markers == 1 + nb + nl
    and markers[2 + nb].sq.x == 100 + F.PUFFS.land[1][1] and markers[2 + nb].sq.y == 100 + F.PUFFS.land[1][2]
    and markers[#markers].tex ~= F.GLOW and minutes() == 0 and F.stats.fog == 2,
    "land: all hidden, hiss stopped with its tail, puffs around the car, no glow, minute check off")
F.set(v, nil)
check(shown(v) == "" and #v.played == 2 and #markers == 1 + nb + nl, "nil: all hidden, no tail, no fog")
F.set(v, "warp")
check(shown(v) == "" and #v.played == 2, "an unknown mode: all hidden, nothing played")

-- each marker fades in, then out over its own life; gone at the end, and the tick removes itself
local banks, depth = {}, -math.huge
for i = 2 + nb, #markers do
    local m = markers[i]
    local z = m.sq.x + m.sq.y
    check(z >= depth, "fog: nearer banks blend over farther ones")
    depth, banks[m.tex] = z, m
end
local centre, outer = banks[mist .. "Punch.png"], banks[mist .. "BreakR.png"]
H.advanceMs(150)
H.fire("OnTick")
check(centre.a > 0.7 and outer.a == 0, "fog: centre visible before the outer bank")
H.advanceMs(850)
H.fire("OnTick")
check(markers[1].removed and centre.removed and not outer.removed and outer.a > 0.5,
    "fog: after one second the glow and centre are gone while the outer bank remains")
H.advanceMs(1430)
H.fire("OnTick")
local all = true
for _, m in ipairs(markers) do all = all and m.removed end
check(all and ticks() == 0, "fog: every puff gone after its life, tick removed")

do
    local other = car(true)
    local before, count = #markers, F.stats.fog
    local args = { vid = other.id, mode = "lift", fog = { x = 100, y = 100, z = 0 } }
    T.ClientCommands.thrustFx(args)
    check(#markers == before and F.stats.fog == count and ticks() == 1 and #other.played == 1,
        "unexpected fog on lift: no landing; sound and jet still start")
    args.mode = "unknown"
    T.ClientCommands.thrustFx(args)
    check(#markers == before and F.stats.fog == count and ticks() == 0 and #other.stopped == 1,
        "unexpected fog on unknown mode: no landing; sound and jet still stop")
    F.set(other, "lift")
    F.set(other, "land")
    H.advanceMs(-1)
    H.fire("OnTick")
    local cleared = true
    for i = before + 1, #markers do cleared = cleared and markers[i].removed end
    check(cleared and ticks() == 0, "clock rollback before birth: even glow and delayed banks retire in one tick")
    H.advanceMs(350)
    H.fire("OnTick")
    check(markers[#markers].a == 0 and ticks() == 0, "clock catches up: no replay")
end

-- a car without the part: nothing at all
local plain = car(false)
local sent = F.stats.sent
F.set(plain, "lift")
check(next(plain.shown) == nil and #plain.played == 0 and F.stats.sent == sent, "no TeslaThruster: quietly nothing")

-- the hiss stops when the car is gone from this client (game-minute check), or after SOUND_MAX_MS without a command
F.set(v, "lift")
H.removeVehicle(v)
H.fire("EveryOneMinute")
check(#v.stopped == 2 and minutes() == 0, "unloaded car: hiss stopped, minute check off")
H.addVehicle(v)
F.set(v, "lift")
H.advanceMs(F.SOUND_MAX_MS - 1)
H.fire("EveryOneMinute")
check(#v.stopped == 2, "a long hover inside the backstop keeps its hiss")
F.set(v, "lift") -- renewed
H.advanceMs(F.SOUND_MAX_MS - 1)
H.fire("EveryOneMinute")
check(#v.stopped == 2, "a command renews the backstop")
H.advanceMs(2)
H.fire("EveryOneMinute")
check(#v.stopped == 3 and minutes() == 0, "no command for SOUND_MAX_MS: hiss stopped")

-- MP server: models switched there, thrustFx to every client within NEAR_TILES once, nothing played on the server
H.side(false, true)
local near = H.player({ name = "near", x = v.x + 10, y = v.y })
local far = H.player({ name = "far", x = v.x + T.Liftgate.NEAR_TILES + 1, y = v.y })
online = { near, far }
local n, played = #H.sent, #v.played
F.set(v, "flip")
local s = H.sent[n + 1]
check(shown(v) == "Lift+Side" and #H.sent == n + 1 and s.player == near and s.command == "thrustFx"
    and s.args.vid == v.id and s.args.mode == "flip" and s.args.fog == nil and #v.played == played,
    "MP server flip: models on, thrustFx only to the near client, no fog, no sound on the server")
F.set(v, "land")
s = H.sent[#H.sent]
check(shown(v) == "" and s.args.mode == "land" and s.args.fog and s.args.fog.x == v.x and s.args.fog.y == v.y,
    "MP server land: models off, the fog's place goes along")

-- MP client: set() does nothing (the server owns the models); the handler plays and stops the hiss
H.side(true, false)
local shownBefore = shown(v)
F.set(v, "lift")
check(shown(v) == shownBefore and #H.sent == n + 2, "MP client: set() is a no-op")
T.ClientCommands.thrustFx({ vid = v.id, mode = "lift" })
T.ClientCommands.thrustFx({ vid = v.id, mode = "land", fog = { x = v.x, y = v.y, z = 0 } })
check(v.played[#v.played] == F.SOUND_END and #v.stopped == 4, "MP client: lift then land plays, stops, tails")
local tk = ticks()
T.ClientCommands.thrustFx({ vid = 9999, mode = "lift" })
T.ClientCommands.thrustFx("junk")
check(minutes() == 0 and ticks() == tk + 1,
    "unknown car or junk args: no hiss; the unknown car's jets wait for it to load here (the floor's tick on)")
T.ClientCommands.thrustFx({ vid = 9999, mode = "land" })
check(ticks() == tk, "the unknown car's end: its jets gone, the tick off")
H.advanceMs(10000)
H.fire("OnTick") -- the landing's fog gone, its tick with it
local tw = ticks()
T.ClientCommands.thrustFx({ vid = 9999, mode = "lift" })
H.advanceMs(F.JET_WAIT_MS + 1)
H.fire("OnTick")
check(ticks() == tw, "a car never loaded here: its jets gone JET_WAIT_MS on, the game clock standing still")

-- E3: in flight the server sends lift again each game minute (server Thruster.lua H.onUpdate): no glow, no fog; a
-- client that came near since starts its hiss from it, the others' only renewed
H.side(false, true)
F.set(v, "lift")
F.set(v, "lift")
s = H.sent[#H.sent]
check(s.args.mode == "lift" and s.args.glow == nil and s.args.fog == nil, "E3: lift renewed in flight: no glow, no fog")
H.side(true, false)
local p0, m0 = #v.played, #markers
T.ClientCommands.thrustFx(s.args)
check(#v.played == p0 + 1 and v.played[#v.played] == F.SOUND and #markers == m0 and minutes() == 1,
    "E3: a client's first thrustFx mid-flight: its hiss starts, nothing else")
T.ClientCommands.thrustFx(s.args)
check(#v.played == p0 + 1 and #markers == m0, "E3: the next one: the hiss renewed only")
T.ClientCommands.thrustFx({ vid = v.id, mode = "land" })
-- R9: server-to-client commands are reliable, not ordered (PacketTypes.java:508): a renewal sent before the landing
-- but arriving after it is dropped, else the hiss runs on to the backstop. Every state carries a rising seq
H.side(false, true)
F.set(v, "lift")
local lift1 = H.sent[#H.sent].args
F.set(v, "lift")
local lift2 = H.sent[#H.sent].args
F.set(v, "land")
local landA = H.sent[#H.sent].args
H.side(true, false)
local p1 = #v.played
T.ClientCommands.thrustFx(lift1)
T.ClientCommands.thrustFx(landA)
T.ClientCommands.thrustFx(lift2) -- late
check(type(lift1.seq) == "number" and lift2.seq > lift1.seq and landA.seq > lift2.seq and #v.played == p1 + 2
    and v.played[#v.played] == F.SOUND_END and minutes() == 0,
    "R9: lift, land, then the late renewal: the landing stands (nothing restarted, no minute check)")
-- a car this client loads mid-flight comes without its models (the engine sends them on a change only,
-- VehicleUpdatePacket.java:144-145; r2fxint-mp-2): the client sets them from each state it plays, never from a dropped
-- older one, and the end turns them all off
H.side(false, true)
F.set(v, "lift")
local lateLift = H.sent[#H.sent].args
F.set(v, "flip")
local lateFlip = H.sent[#H.sent].args
F.set(v, "land")
local lateEnd = H.sent[#H.sent].args
H.side(true, false)
v.shown = {}
T.ClientCommands.thrustFx(lateFlip)
check(shown(v) == "Lift+Side", "late client: the renewal it plays shows the mode's models")
T.ClientCommands.thrustFx(lateLift)
check(shown(v) == "Lift+Side", "late client: an older seq changes no model")
T.ClientCommands.thrustFx(lateEnd)
check(shown(v) == "", "late client: the end turns every model off")

-- Issue #10: while a car jets lift, each client makes empty squares on its level around and ahead of it, and the
-- driver's own machine hides the player model while the car is up a level. Squares: [x,y,z] made by
-- createNewGridSquare; level 0 is the street on every loaded tile; `unloaded` [x,y]: a column whose chunk is not in
-- this client's map (no square there, none made). The display flag on a fake Core. Markers muted until the wash (the
-- street would take the glow and fog, and their tick would count among ticks())
do
    local made, recalc, have, unloaded, display, sets, looks, quiet = {}, 0, {}, {}, true, 0, 0, true
    local function key(x, y, z) return x .. "," .. y .. "," .. z end
    local function col(x, y) return x .. "," .. y end
    local street = { getLightLevel = function() return 0.1 end, getLightInfo = function() end,
        getFloor = function() return {} end, TreatAsSolidFloor = function() return false end }
    getCell = function()
        return {
            getGridSquare = function(_, x, y, z)
                looks = looks + 1
                if unloaded[col(x, y)] then return nil end
                return have[key(x, y, z)] or (z == 0 and street or nil)
            end,
            getChunkForGridSquare = function(_, x, y) if not unloaded[col(x, y)] then return {} end end,
            createNewGridSquare = function(_, x, y, z, all)
                if unloaded[col(x, y)] or all ~= false then return nil end
                local sq = { RecalcProperties = function() recalc = recalc + 1 end, getFloor = function() end,
                    TreatAsSolidFloor = function() return false end }
                have[key(x, y, z)], made[#made + 1] = sq, key(x, y, z)
                return sq
            end,
        }
    end
    local savedMarkers = getIsoMarkers
    getIsoMarkers = function()
        return { addIsoMarker = function(_, ...) if not quiet then return savedMarkers():addIsoMarker(...) end end }
    end
    local savedCore, savedNum = getCore, getNumActivePlayers
    local players = 1
    getCore = function()
        return { isDisplayPlayerModel = function() return display end,
            setDisplayPlayerModel = function(_, b) display, sets = b, sets + 1 end }
    end
    getNumActivePlayers = function() return players end
    local function reset() made, recalc, have, unloaded = {}, 0, {}, {} end
    local function made1(x, y, z) for _, k in ipairs(made) do if k == key(x, y, z) then return true end end return false end

    H.side(false, false)
    local c = car(true)
    c.dz, c.vx, c.vy = 1.3, 0, 10 -- 3.2 m up, 10 m/s toward +y (physics z)
    function c:getLinearVelocity(out) out.x, out.z = function() return self.vx end, function() return self.vy end return out end
    local drv = H.player({ name = "pilot" })
    function drv:isLocalPlayer() return self.remote ~= true end
    c.driver = drv
    H.advanceMs(4000)
    H.fire("OnTick") -- the earlier fog gone with its tick (markers muted from here: the street takes no glow or fog)
    local t0 = ticks()
    F.set(c, "lift")
    H.fire("OnTick")
    check(ticks() == t0 + 1 and made1(99, 99, 1) and made1(101, 101, 1) and made1(100, 110, 1) and made1(101, 111, 1)
        and not made1(100, 112, 1) and recalc == #made and F.stats.squares >= #made,
        "lift at 3.2 m, 10 m/s: level 1 around the car and a second ahead (y+10), 3 wide, each recalculated")
    local n0 = #made
    H.fire("OnTick")
    check(#made == n0, "the same tile and level again: nothing made")
    c.dz = 2.3 -- 5.6 m: on level 2 over a roof's floor (BaseVehicle.java:3405)
    H.fire("OnTick")
    check(made1(100, 100, 2) and #made > n0, "the car's level changed (2.3): its squares on level 2")
    reset()
    c.dz, c.y = 0.3, 120.5
    H.fire("OnTick")
    check(#made == 0, "0.3 levels up (0.7 m): no squares yet")
    c.dz = 0.5
    H.fire("OnTick")
    check(made1(100, 120, 1), "0.5 levels up: level 1 made ahead of the engine's own 1.95")
    reset()
    have[key(100, 130, 1)] = { RecalcProperties = function() error("an existing square recalculated") end,
        getFloor = function() end, TreatAsSolidFloor = function() return false end }
    unloaded[col(101, 130)] = true
    c.dz, c.y, c.vy = 1.3, 130.5, 0
    local ok = pcall(H.fire, "OnTick")
    check(ok and not made1(100, 130, 1) and not made1(101, 130, 1) and made1(99, 130, 1) and #made == 7,
        "an existing square left alone, an unloaded chunk's (nil) skipped quietly")
    reset()
    c.dz, c.y, c.vx, c.vy = 1.3, 150.5, 0, 1e9
    H.fire("OnTick")
    local top = 150 + F.LIFT_AHEAD_MAX
    check(made1(100, top + 1, 1) and not made1(100, top + 2, 1) and #made == 3 * (F.LIFT_AHEAD_MAX + 3),
        "a wild 1e9 m/s sample: the squares cut to LIFT_AHEAD_MAX tiles ahead")
    for i, bad in ipairs({ 0 / 0, 1 / 0 }) do
        reset()
        c.y, c.vy = 150.5 + 20 * i, bad
        H.fire("OnTick")
        check(#made == 9 and made1(100, 150 + 20 * i, 1), "a " .. tostring(bad) .. " m/s sample: the car's own 3 x 3 only")
    end
    reset()
    unloaded[col(100, 200)] = true
    c.y, c.vy = 200.5, 0
    H.fire("OnTick")
    local n1 = #made
    unloaded = {}
    H.fire("OnTick")
    check(n1 == 8 and made1(100, 200, 1) and #made == 9,
        "its own square's chunk not loaded yet: the tile again next frame, its square made then")
    -- issue #12: none over nothing. Over a level-1 roof (97-103, 300-305) the car is on level 2: level 2 made over the
    -- roof only, none past its edge (a square with none under it is an occluder: the ground under it drawn black);
    -- there its tile is done all the same, not looked at again each frame
    reset()
    local roof = { RecalcProperties = function() error("the roof recalculated") end, getFloor = function() return {} end,
        TreatAsSolidFloor = function() return false end }
    for x = 97, 103 do for y = 300, 305 do have[key(x, y, 1)] = roof end end
    c.dz, c.y, c.vy = 2.3, 303.5, 5
    H.fire("OnTick")
    local overNothing = 0
    for _, k in ipairs(made) do
        local x, y, z = k:match("^(-?%d+),(-?%d+),(-?%d+)$")
        if not have[key(tonumber(x), tonumber(y), tonumber(z) - 1)] then overNothing = overNothing + 1 end
    end
    check(#made == 12 and made1(100, 305, 2) and not made1(100, 306, 2) and overNothing == 0,
        "issue #12: on level 2 over a roof, 5 m/s toward its edge: level 2 over the roof's 4 rows only, none over nothing")
    c.y = 307.5
    H.fire("OnTick")
    local l0 = looks
    H.fire("OnTick")
    check(#made == 12 and looks == l0, "issue #12: past the edge nothing made, and its tile done (no looks the next frame)")
    c.dz, c.y, c.vy = 1.3, 200.5, 0

    -- the driver's model: hidden on its own machine while the car is up a level, back when it comes down; a remote
    -- driver drawn transparent instead
    c.z = 1
    H.fire("OnTick")
    H.fire("OnTick")
    check(display == false and sets == 1, "the local driver, car on level 1: model hidden once")
    players = 2
    H.fire("OnTick")
    check(display == true and sets == 2, "a second player joins mid-flight: shown (one flag for both)")
    H.fire("OnTick")
    check(display == true and sets == 2, "split screen: never hidden")
    players, c.z = 1, 0
    H.fire("OnTick")
    check(display == true and sets == 2, "car on level 0: shown")
    c.z = 1
    local alpha = {}
    function drv:setAlphaAndTarget(pn, a) alpha[pn] = a end
    drv.remote = true
    H.fire("OnTick")
    check(display == true and sets == 2 and alpha[0] == 0 and alpha[3] == 0,
        "a remote driver: the flag untouched, drawn transparent for each local player")
    drv.remote, drv.dead, alpha = nil, true, {}
    H.fire("OnTick")
    check(display == true and sets == 2 and alpha[0] == nil, "a dead driver: not hidden")
    drv.dead = nil
    H.fire("OnTick")
    check(display == false and sets == 3, "the live local driver again: hidden")
    c.z = 0
    F.set(c, "land")
    check(ticks() == t0 and display == true and sets == 4, "land: the floor's tick off, the model shown again")
    reset()
    H.fire("OnTick")
    check(#made == 0, "after the landing: nothing made")
    display, sets = false, 0 -- hidden by the debug menu before the flight
    c.z = 1
    F.set(c, "lift")
    H.fire("OnTick")
    c.z = 0
    F.set(c, "land")
    check(display == false and sets == 0, "a model already off (debug): left off, not switched on at the end")
    display = true
    F.set(c, "lift")
    c.z = 1
    H.fire("OnTick")
    H.fire("OnPostSave")
    local onSave = display
    H.fire("OnTick")
    local next1 = display
    H.fire("OnDisconnect")
    check(onSave == true and next1 == false and display == true,
        "a save (quitting) or a lost connection: the model back; mid-flight the next tick hides it again")
    local savedDbg = isDebugEnabled
    isDebugEnabled = function() return false end
    display = false -- left off by a game that ended with no event (a lost connection, a kick)
    onStart[1]()
    local onGame = display
    isDebugEnabled = function() return true end
    display = false
    onStart[1]()
    check(#onStart == 1 and onGame == true and display == false,
        "the next game's start: the model back, a debug run's own setting kept")
    isDebugEnabled, display = savedDbg, true
    c.z = 0
    F.set(c, "land")

    -- flip and boost keep the jets' tick (the wash) but make no squares, and up a level (a lift's squares under it)
    -- hide the model as lift does. A state waits through an unload; it ends unrenewed for both LIFT_KEEP_H and
    -- JET_KEEP_MS, and either clock set back alone ends nothing
    local tf = ticks()
    F.set(c, "flip")
    F.set(c, "boost")
    local nm = #made
    H.fire("OnTick")
    check(ticks() == tf + 1 and #made == nm, "flip / boost: the jets' tick on, no squares")
    c.z = 1
    H.fire("OnTick")
    check(display == false, "boost on level 1 (a lift's squares under it): the model hidden too")
    c.z = 0
    H.fire("OnTick")
    check(display == true, "boost back on level 0: shown")
    local c3 = car(true)
    c3.dz = 0
    F.set(c3, "lift")
    F.set(c, "land")
    H.fire("OnTick")
    check(ticks() == tf + 1, "two cars jetting, one lands: the tick stays for the other")
    F.set(c3, "land")
    check(ticks() == tf, "the other lands too: off")
    F.set(c, "lift")
    local function busy(car1, on) T.Battery.part(car1):getModData().thr = on and { busy = { act = "fly" } } or nil end
    busy(c, true)
    reset()
    H.removeVehicle(c)
    H.fire("OnTick")
    check(ticks() == tf + 1 and #made == 0, "the car unloaded here: its state waits, nothing made")
    H.addVehicle(c)
    H.fire("OnTick")
    check(#made > 0, "loaded again, still busy: its squares afresh")
    local c2 = car(true)
    H.removeVehicle(c2)
    c2.id, c2.x, c2.y, c2.dz, c2.vx, c2.vy, c2.getLinearVelocity = c.id, c.x, c.y, c.dz, 0, 0, c.getLinearVelocity
    busy(c2, true)
    H.addVehicle(c2)
    reset()
    H.fire("OnTick")
    check(#made > 0, "loaded again as another object (its key the same): its squares afresh")
    H.removeVehicle(c2)
    H.fire("OnTick")
    c2.keyId = c.keyId + 1
    H.addVehicle(c2)
    reset()
    H.fire("OnTick")
    check(ticks() == tf and #made == 0, "another car with its id (the first one gone): the state over, nothing made")
    H.addVehicle(c)
    F.set(c, "lift")
    H.removeVehicle(c)
    H.fire("OnTick")
    busy(c, false)
    H.addVehicle(c)
    reset()
    H.fire("OnTick")
    check(ticks() == tf and #made == 0, "loaded again no longer busy (landed out of reach, no end here): over")
    busy(c, true)
    H.setHours(H.hours() + F.LIFT_KEEP_H * 0.9)
    F.set(c, "lift") -- the server's game-minute renewal
    H.setHours(H.hours() + F.LIFT_KEEP_H * 0.9)
    H.fire("OnTick")
    check(ticks() == tf + 1, "renewed within LIFT_KEEP_H: still on")
    H.setHours(H.hours() + F.LIFT_KEEP_H * 1.1)
    H.fire("OnTick")
    check(ticks() == tf + 1, "past LIFT_KEEP_H within JET_KEEP_MS (a fast day): still on")
    H.advanceMs(F.JET_KEEP_MS + 1)
    H.fire("OnTick")
    check(ticks() == tf, "no renewal for LIFT_KEEP_H and JET_KEEP_MS: off")
    F.set(c, "lift")
    H.advanceMs(F.JET_KEEP_MS + 1)
    H.fire("OnTick")
    check(ticks() == tf + 1, "past JET_KEEP_MS within LIFT_KEEP_H (a slow day): still on")
    F.set(c, "lift")
    H.setHours(H.hours() - 1)
    H.fire("OnTick")
    check(ticks() == tf + 1, "the game clock set back an hour (E2E's lockLook, an admin): still on")
    H.advanceMs(F.JET_KEEP_MS + 1)
    H.fire("OnTick")
    check(ticks() == tf + 1, "set back, then JET_KEEP_MS on: still on (the game clock counts again from the set-back)")
    H.setHours(H.hours() + F.LIFT_KEEP_H * 1.1)
    H.fire("OnTick")
    check(ticks() == tf, "then LIFT_KEEP_H on too: off")
    F.set(c, "flip")
    H.setHours(H.hours() + F.LIFT_KEEP_H * 1.1) -- a 15-minute day, 2 s into the flip
    H.advanceMs(-60000) -- the computer's clock set back a minute
    H.fire("OnTick")
    check(ticks() == tf + 1, "flip past LIFT_KEEP_H, the computer's clock set back a minute: still on (no 60 s gone by)")
    H.advanceMs(F.JET_KEEP_MS + 1)
    H.fire("OnTick")
    check(ticks() == tf, "JET_KEEP_MS on from the set-back: off")
    H.advanceMs(60000)
    H.setHours(H.hours() + 1)
    F.set(c, "land") -- the hiss and its game-minute check off before the next files

    -- Wash: any jets under WASH_H over the real ground puff a thin fog every WASH_MS, on the ground's level, tinted by
    -- the square's light, fainter higher up; never on an empty square, never counted as the landing's fog
    quiet = false
    reset()
    local info = { getR = function() return 1 end, getG = function() return 0.5 end, getB = function() return 0.2 end }
    local function ground(x, y, z, floor)
        have[key(x, y, z)] = { x = x, y = y, z = z, getLightLevel = function() return 0.8 end,
            getLightInfo = function() return info end, getFloor = function() return floor end,
            TreatAsSolidFloor = function() return false end }
    end
    for x = 97, 102 do for y = 136, 142 do ground(x, y, 0) end end
    local rest, FL = T.Thruster.conf(c).rest, T.Thruster.FLOOR
    c.x, c.y, c.vy, c.z, c.dz = 100.5, 140.5, 0, 0, rest + 0.5 / FL -- 0.5 m up
    local m0, w0, f0 = #markers, F.stats.wash, F.stats.fog
    F.set(c, "flip")
    H.fire("OnTick")
    local w = markers[#markers]
    local peak = F.WASH_PEAK * (1 - 0.5 / F.WASH_H)
    check(#markers == m0 + 1 and w.tex == mist .. "FanA.png" and w.sq.x == 100 and w.sq.y == 140 and w.sq.z == 0
        and math.abs(w.r - 0.8) < 1e-6 and math.abs(w.g - 0.56) < 1e-6 and math.abs(w.b - 0.416) < 1e-6
        and F.stats.wash == w0 + 1 and F.stats.fog == f0,
        "wash: flip 0.5 m up, one puff under the car, tinted 60% toward the light's colour, not counted as fog")
    H.advanceMs(F.FOG_IN_MS)
    H.fire("OnTick")
    check(#markers == m0 + 1 and math.abs(w.a - peak * (1 - F.FOG_IN_MS / F.WASH_LIFE)) < 1e-6,
        "wash: none again within WASH_MS; its alpha fainter for the height")
    H.advanceMs(F.WASH_MS)
    H.fire("OnTick")
    check(#markers == m0 + 2 and markers[#markers].sq == w.sq and markers[#markers].tex ~= w.tex,
        "wash: the next puff changes shape without drifting away from the car")
    H.advanceMs(-60000)
    H.fire("OnTick")
    check(#markers == m0 + 3, "wash: the computer's clock set back a minute: the next puff at once, not a minute late")
    H.advanceMs(60000)
    c.dz = rest + 1.7 / FL
    H.advanceMs(F.WASH_MS)
    H.fire("OnTick")
    check(#markers == m0 + 3, "wash: none from WASH_H up (1.7 m)")
    c.dz = rest - 0.5
    H.advanceMs(F.WASH_MS)
    H.fire("OnTick")
    check(#markers == m0 + 3, "wash: none under the ground (a basement, 1.2 m below level 0's floor)")
    have[key(100, 140, 1)] = { getFloor = function() end, TreatAsSolidFloor = function() return false end }
    c.dz = 1 + rest + 0.5 / FL
    H.advanceMs(F.WASH_MS)
    H.fire("OnTick")
    check(#markers == m0 + 3, "wash: an empty square on level 1 is no ground (2.9 m over the street: none)")
    for x = 97, 102 do for y = 136, 142 do ground(x, y, 1, {}) end end
    H.advanceMs(F.WASH_MS)
    H.fire("OnTick")
    check(#markers == m0 + 4 and markers[#markers].sq.z == 1, "wash: a roof's floor is (0.5 m over it: a puff on the roof)")
    for x = 97, 102 do for y = 136, 142 do have[key(x, y, 1)] = nil end end
    F.set(c, "land")
    -- Roof edge: one real floor, one solid floor and one empty square. Tail is over the empty square.
    ground(100, 140, 1, {})
    ground(101, 139, 1)
    have[key(101, 139, 1)].TreatAsSolidFloor = function() return true end
    ground(100, 138, 1)
    ground(101, 141, 1)
    local roof = #markers
    c.z, c.dz = 1, 1 + rest
    F.set(c, "land")
    check(#markers == roof + 2, "roof fog: only real and solid floors, never empty squares or unloaded banks")
    roof = #markers
    F.set(c, "boost")
    H.fire("OnTick")
    check(#markers == roof, "boost off a roof: neither start cloud nor trail floats over the edge")
    F.set(c, nil)
    for x = 97, 102 do for y = 136, 142 do have[key(x, y, 1)] = nil end end
    H.advanceMs(3000)
    H.fire("OnTick")
    c.z = 0

    -- A thick puff replaces a wash sample, not a landing or an extra timer.
    local function sample(h, dt)
        c.dz = rest + h / FL
        local n = #markers
        H.advanceMs(dt or F.WASH_MS)
        H.fire("OnTick")
        check(#markers <= n + 1, "descent: at most one new marker at each sample")
        return #markers == n + 1 and markers[n + 1].tex
    end
    local function thin(tex) return tex == mist .. "FanA.png" or tex == mist .. "FanB.png" end
    local function thick(tex) return tex == mist .. "Punch.png" or tex == mist .. "Boil.png" end
    local first, w1, f1 = #markers, F.stats.wash, F.stats.fog
    F.set(c, "lift")
    c.z = 1
    check(not sample(3.5) and not sample(2.6), "descent: not on the ground level yet")
    c.z = 0
    check(not sample(3.4) and not sample(2.5), "descent: no puff on a missing first-floor square even when getZ falls back to zero")
    check(thick(sample(1.9)) and F.stats.wash == w1 + 1 and F.stats.fog == f1,
        "descent: the first eligible sample above the thin window is a wash, not land")
    H.advanceMs(150)
    H.fire("OnTick")
    check(markers[#markers].a > 0.6, "descent: first puff at 1.9 m is visible without the thin fan's height fade")
    F.set(c, "lift")
    T.ClientCommands.thrustFx({ vid = c.id, seq = F.seq - 1, mode = "land" })
    check(thick(sample(1.2)) and thick(sample(0.6)), "descent: renewal and stale land preserve the current path")
    local beforeLand = #markers
    F.set(c, "land")
    local alive = 0
    for i = first + 1, #markers do if not markers[i].removed then alive = alive + 1 end end
    check(#markers - beforeLand == nl and nl <= 11 and alive <= 11, "descent: landing stays within the original peak marker count")
    sample(0.2)
    H.advanceMs(3000)
    H.fire("OnTick")
    check(F.stats.wash == w1 + 3 and ticks() == tf, "descent: no catch-up after landing, callbacks off")
    F.set(c, "lift")
    check(thin(sample(0.2)) and thin(sample(1.2)) and thin(sample(1.2)) and thin(sample(1.0)),
        "descent: no thick puff on takeoff, in a hover or for a small height change")
    check(thin(sample(0.6, -60000)), "descent: no comparison across clock rollback")
    check(thin(sample(0.2, 551)), "descent: discard a stale sample")
    check(thin(sample(0.5)) and thin(sample(-0.1)), "descent: no thick puff below the floor")
    H.advanceMs(60000)
    sample(2.4)
    H.removeVehicle(c)
    H.fire("OnTick")
    busy(c, true)
    H.addVehicle(c)
    check(thin(sample(1.2)), "descent: reloaded car does not inherit old height")
    sample(FL + 0.6)
    ground(100, 140, 1, {})
    c.z = 1
    check(thin(sample(FL + 0.6)), "descent: crossing the eave is not a dive")
    have[key(100, 140, 1)] = nil
    c.z = 0
    check(thin(sample(0.2)), "descent: roof to street discards the previous height")
    sample(2.4)
    F.set(c, "flip")
    check(thin(sample(1.4)) and thick(sample(0.8, 550)), "descent: a changed mode needs a fresh sample")
    F.set(c, nil)
    local descent = F.DESCENT
    F.DESCENT = false
    F.set(c, "flip")
    check(not sample(2.4) and thin(sample(1.2)), "descent off: preserve the original thin wash window")
    F.DESCENT = descent
    F.set(c, nil)

    c.dz = rest + 0.5 / FL
    local mb = #markers
    F.set(c, "boost")
    local fb = #markers
    H.fire("OnTick")
    check(fb > mb and #markers == fb + 1 and markers[#markers].tex == mist .. "Wake.png" and markers[#markers].sq.y == 140 - F.FOG_BEHIND,
        "wash: boost, its trail's first puff a low bank behind the tail")
    -- the boost's trail: a puff every TRAIL_MS, each fainter (TRAIL_PEAK down to none at TRAIL_FADE), lasting TRAIL_LIFE
    local hk = 1 - 0.5 / F.WASH_H
    local t1 = markers[#markers]
    H.advanceMs(F.TRAIL_MS)
    H.fire("OnTick")
    local t2 = markers[#markers]
    check(#markers == fb + 2 and t2.sq == t1.sq and math.abs(t1.a - F.TRAIL_PEAK * hk * (F.TRAIL_MS / F.FOG_IN_MS) * (1 - F.TRAIL_MS / F.TRAIL_LIFE)) < 1e-6,
        "trail: the next puff TRAIL_MS on, on the car's path (no wash offset); the first at TRAIL_PEAK, lasting TRAIL_LIFE")
    H.advanceMs(F.FOG_IN_MS)
    H.fire("OnTick")
    local k2 = 1 - F.TRAIL_MS / F.TRAIL_FADE
    check(math.abs(t2.a - F.TRAIL_PEAK * k2 * hk * (1 - F.FOG_IN_MS / F.TRAIL_LIFE)) < 1e-6,
        "trail: the second fainter for its time into the boost")
    H.advanceMs(700 - F.TRAIL_MS - F.FOG_IN_MS)
    H.fire("OnTick")
    check(markers[#markers].tex == t1.tex, "trail: still dense at 700 ms")
    H.advanceMs(80)
    H.fire("OnTick")
    check(thin(markers[#markers].tex), "trail: becomes thin at 780 ms")
    local nt = #markers
    H.advanceMs(1300 - 780)
    H.fire("OnTick")
    check(#markers == nt, "trail: none from 1300 ms on (the jet alone)")
    local wl = F.stats.wash
    F.set(c, "land")
    H.advanceMs(F.WASH_MS)
    H.fire("OnTick")
    check(F.stats.wash == wl and ticks() == tf + 1, "wash: none after the landing (only the fog's tick left)")

    -- MP server: F.set registers nothing there (the server makes no squares)
    H.side(false, true)
    local ts = ticks()
    F.set(c, "lift")
    check(ticks() == ts, "MP server: no floor's tick")
    F.set(c, "land")
    getCore, getNumActivePlayers, getIsoMarkers = savedCore, savedNum, savedMarkers
end

H.advanceMs(4000)
H.fire("OnTick")
H.side(false, true)
getOnlinePlayers, getCell, getIsoMarkers, Vector3f = saved.getOnlinePlayers, saved.getCell, saved.getIsoMarkers, saved.Vector3f
