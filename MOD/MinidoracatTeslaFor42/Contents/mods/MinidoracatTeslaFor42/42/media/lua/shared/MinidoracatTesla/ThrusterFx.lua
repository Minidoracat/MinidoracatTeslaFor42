-- Roadster Rocket thruster effects (references/roadster2.md): the jets of part TeslaThruster (models Lift, Side, Rear),
-- their hiss and the white fog on landing and boost. F.set(vehicle, mode) runs on the server and in SP only (the
-- flight code calls it): it shows the mode's models, which the engine syncs to every client that has the car on a
-- change only (BaseVehicle.setModelVisible sets PartModels, BaseVehicle.java:1737-1760; VehiclePartModels.java:23-46),
-- and tells the clients near the car (Liftgate.sendNear; SP: the handler directly) to show the mode's models too, play
-- the sound, drop the fog and flash the take-off glow: thrustFx { vid, mode, seq, fog = { x, y, z } or nil,
-- glow = { x, y, z } or nil }. A car without the part does nothing. While a car jets, each client also puffs a thin
-- wash under it near the ground (F.WASH_*), and while it jets "lift" keeps it a level up off the zombies (F.floorAhead,
-- issue #10).
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Liftgate"

local T = MinidoracatTesla
local F = {}
T.ThrusterFx = F
F.PART = "TeslaThruster"
F.IDS = { "Lift", "Side", "Rear" }
-- the models each mode shows; "land", nil and anything else: none
F.MODELS = { lift = { Lift = true }, flip = { Lift = true, Side = true }, boost = { Rear = true } }
F.SOUND, F.SOUND_END = "MinidoracatTesla_RoadsterJet", "MinidoracatTesla_RoadsterJetEnd"
-- Fog: a dense mound piling up round the spot, as the official touch-down (f1-ramp 07m18.5: about 3-4 car heights
-- tall, 2.8 car lengths wide), low toward the camera and tall behind, densest at once and gone in 2-3 s.
-- { dx, dy, texture (1 tall, 2 tall in another shape, 3 mid, 4 low, 5 wide low, 6 the wash's thin haze), peak alpha,
-- life ms, delay ms }; +x +y is toward the camera (screen: dx - dy across, dx + dy down). The inner ring comes first
-- and goes first, the outer
-- ring 170-300 ms later and lasts longer, so the cloud seems to roll outward (a marker cannot grow, IsoMarkers.java:142);
-- behind the car the two tall shapes cross-fade on one tile so it seems to churn. The top is two tall mounds side by
-- side (broad, round), the flanks differ (wide low on the left, mid on the right) and the banks sit off the even
-- diagonals with uneven delays: mounds all centred and stepping out evenly read as a pointed tree (r2fx-sp-11). The
-- bank on the car's own tile hides its lower half; none stands straight in front of it (a tier, r2fx-sp-10).
F.FOG = { "media/textures/MinidoracatTesla/JetFog1.png", "media/textures/MinidoracatTesla/JetFog2.png",
    "media/textures/MinidoracatTesla/JetFog3.png", "media/textures/MinidoracatTesla/JetFog4.png",
    "media/textures/MinidoracatTesla/JetFog5.png", "media/textures/MinidoracatTesla/JetFog6.png" }
F.PUFFS = {
    land = { { -1, -1, 1, 0.9, 1300, 0 }, { -1, -1, 2, 0.85, 1700, 365 }, { -2, -1, 2, 0.7, 1600, 80 },
        { -1, -2, 3, 0.7, 1700, 120 }, { -1, 1, 5, 0.85, 1800, 0 }, { 1, -1, 3, 0.8, 1800, 0 }, { 0, 0, 4, 0.85, 1800, 0 },
        { -3, 0, 5, 0.55, 2400, 255 }, { 0, -3, 4, 0.5, 2300, 300 }, { 2, 0, 5, 0.55, 2500, 170 },
        { -1, 2, 4, 0.5, 2500, 210 } },
    -- a dense ball right behind the tail (F.FOG_BEHIND), then spreading left and right of it on screen (one above the
    -- other read as a stack of three discs)
    boost = { { 0, 0, 3, 0.9, 1500, 0 }, { -1, 1, 5, 0.6, 2000, 250 }, { 1, -1, 4, 0.6, 2000, 250 } },
}
F.FOG_IN_MS = 150
-- each puff takes its own square's light once: a night fog must not shine like a lamp, nor sink into the dark (official
-- night fog is lit up by the car's lights; 0.3 left it barely there, r2fx-sp-8), and FOG_HUE of the light's colour so it
-- sits in the scene's tint instead of a neutral grey
F.FOG_MIN_LIGHT, F.FOG_HUE = 0.5, 0.6
F.FOG_BEHIND = 2 -- tiles behind the car's centre for the boost's fog: its tail and rear nozzles
-- Ground glow at take-off (lift from no jets): one flat ellipse standing 2 tiles toward the camera so its middle lands
-- under the car; the jets' light, so not shaded. Not on landing: there it tinted the fog's front bank blue (r2fx-sp-6b).
F.GLOW, F.GLOW_AT, F.GLOW_ALPHA, F.GLOW_MS = "media/textures/MinidoracatTesla/JetGlow.png", 2, 0.7, 800
F.last = {} -- server: each car's current jet mode, for the take-off glow
F.SOUND_MAX_MS = 20 * 60000 -- backstop: a hiss no command renewed for this long stops (the car is checked anyway)
F.stats = { set = 0, sent = 0, fog = 0, loops = 0, stops = 0, squares = 0, wash = 0 }
F.seq = 0 -- server: the last state's number (F.set)

-- the mode's models on, the others off; a model already in that state is left alone (BaseVehicle.java:1719-1760)
local function show(part, mode)
    local on = F.MODELS[mode] or {}
    for _, id in ipairs(F.IDS) do part:setModelVisible(id, on[id] == true) end
end

function F.set(vehicle, mode)
    if isClient() or not vehicle then return end
    local part = vehicle:getPartById(F.PART)
    if not part then return end
    F.stats.set = F.stats.set + 1
    show(part, mode)
    -- seq: rising with every state sent; a client plays none older than the last it had for the car (server to client
    -- commands are reliable, not ordered, PacketTypes.java:508: a renewed hiss after the landing must not restart it)
    F.seq = F.seq + 1
    local args = { vid = vehicle:getId(), mode = mode, seq = F.seq }
    local x, y = vehicle:getX(), vehicle:getY()
    if mode == "boost" then
        local f = vehicle:getForwardVector(Vector3f.new()) -- physics frame: world y is its z
        x, y = x - f:x() * F.FOG_BEHIND, y - f:z() * F.FOG_BEHIND
    end
    if mode == "land" or mode == "boost" then args.fog = { x = x, y = y, z = vehicle:getZ() } end
    if mode == "lift" and not F.last[args.vid] then
        args.glow = { x = vehicle:getX(), y = vehicle:getY(), z = vehicle:getZ() }
    end
    F.last[args.vid] = F.MODELS[mode] and mode or nil
    F.stats.sent = F.stats.sent + 1
    if not isServer() then return T.ClientCommands.thrustFx(args) end
    T.Liftgate.sendNear(vehicle, "thrustFx", args)
end

if not isServer() then
    -- Fog and glow: IsoMarkers stand-up sprites, each drawn at its texture's own size, bottom centre on its tile's
    -- centre, with that tile's depth (IsoMarkers.java:116-150; IsoSprite.java:1302-1327). A marker has no scale or
    -- sub-tile position setter (setPos takes whole tiles, IsoMarkers.java:299-304; the size is the texture's, :142),
    -- so the cloud is several banks on different tiles, each on its own clock: hidden until its delay, in over
    -- F.FOG_IN_MS, then out linearly. One OnTick, removed when the last one is gone (a field: E2E swaps it to measure it).
    local fogs = {}
    function F.fogTick()
        local now = getTimestampMs()
        for i = #fogs, 1, -1 do
            local f = fogs[i]
            local t = now - f.at
            if t >= f.life then
                f.m:remove()
                table.remove(fogs, i)
            else
                f.m:setAlpha(f.peak * math.max(0, math.min(1, t / F.FOG_IN_MS)) * (1 - t / f.life))
            end
        end
        if #fogs == 0 then Events.OnTick.Remove(F.fogTick) end
    end
    local function add(tex, sq, r, g, b, peak, life, ...)
        local delay = ... -- optional (glow passes none; family pitfalls.md)
        local m = sq and getIsoMarkers():addIsoMarker({ tex }, sq, r, g, b, 0)
        if not m then return end
        if #fogs == 0 then Events.OnTick.Add(F.fogTick) end
        fogs[#fogs + 1] = { m = m, at = getTimestampMs() + (delay or 0), peak = peak, life = life }
    end
    -- a puff's colour: its square's light level (floored at FOG_MIN_LIGHT), tinted FOG_HUE toward the light's own
    -- colour. getLightInfo is the colour the square was last drawn with, nil on one never drawn (IsoGridSquare.java:
    -- 7913-7920); getLightLevel is its brightest channel (:10332-10339)
    local function lit(sq)
        local l = math.max(F.FOG_MIN_LIGHT, math.min(1, sq:getLightLevel(0)))
        local i = sq:getLightInfo(0)
        local m = i and math.max(i:getR(), i:getG(), i:getB()) or 0
        if m < 0.01 then return l, l, l end
        local k, w = F.FOG_HUE / m, 1 - F.FOG_HUE
        return l * (w + i:getR() * k), l * (w + i:getG() * k), l * (w + i:getB() * k)
    end
    local function tile(p)
        if type(p) ~= "table" or not tonumber(p.x) or not tonumber(p.y) then return end
        return math.floor(p.x), math.floor(p.y), math.floor(tonumber(p.z) or 0)
    end
    local function fog(p, mode)
        local x, y, z = tile(p)
        if not x then return end
        local cell = getCell()
        for _, q in ipairs(F.PUFFS[mode] or F.PUFFS.land) do
            local sq = cell:getGridSquare(x + q[1], y + q[2], z)
            if sq then
                local r, g, b = lit(sq)
                add(F.FOG[q[3]], sq, r, g, b, q[4], q[5], q[6])
            end
        end
        F.stats.fog = F.stats.fog + 1
    end
    local function glow(p)
        local x, y, z = tile(p)
        if x then add(F.GLOW, getCell():getGridSquare(x + F.GLOW_AT, y + F.GLOW_AT, z), 1, 1, 1, F.GLOW_ALPHA, F.GLOW_MS) end
    end

    -- Hiss: one looping sound per car on its emitter, played on this client only (playSoundLoopedImpl; playSound on
    -- an MP client also asks the server to relay it and no stop follows, references/api-sources.md). It stops on
    -- "land" (with the tail), on nil, and by the game-minute check when the car is gone from this client (unloaded,
    -- or loaded again as a new object) or no command came for F.SOUND_MAX_MS.
    local loops, n = {}, 0
    local check
    local function stop(vid, tail)
        local s = loops[vid]
        loops[vid] = nil
        n = n - 1
        s.emitter:stopSound(s.id)
        if tail then s.emitter:playSoundLoopedImpl(F.SOUND_END) end
        F.stats.stops = F.stats.stops + 1
        if n == 0 then Events.EveryOneMinute.Remove(check) end
    end
    check = function()
        local now = getTimestampMs()
        for vid, s in pairs(loops) do
            local v = getVehicleById(vid)
            if not v or v:getEmitter() ~= s.emitter or now - s.at > F.SOUND_MAX_MS then stop(vid, false) end
        end
    end
    local function sound(vid, on, tail)
        local s = loops[vid]
        if s and on then s.at = getTimestampMs() return end
        if s then return stop(vid, tail) end
        local v = on and getVehicleById(vid)
        local emitter = v and v:getEmitter()
        local id = emitter and emitter:playSoundLoopedImpl(F.SOUND)
        if not id or id == 0 then return end
        if n == 0 then Events.EveryOneMinute.Add(check) end
        loops[vid], n = { emitter = emitter, id = id, at = getTimestampMs() }, n + 1
        F.stats.loops = F.stats.loops + 1
    end

    -- Issue #10: zombies neither hit nor bang on a car in manual flight. The engine puts a car on the level of its
    -- origin's square when that square exists and it or the one below has a floor (BaseVehicle.java:3404-3410), and a
    -- zombie's hit (BaseVehicle.java:2976-3027) and bang (IsoZombie.java:810) want the zombie on that level. So each
    -- client (the driver's, an onlooker's, SP) makes empty squares on the car's level around and ahead of it while the
    -- car jets "lift" (fly and its landing): every machine puts a car on a level from its own squares (a remote car too,
    -- VehicleManager.java:290-291,335-340) and the zombies a client owns are hit there (IsoGameCharacter.java:
    -- 15017-15030); the server updates no zombie (MovingObjectUpdateScheduler.java:42-50). Empty squares are not saved
    -- (IsoGridSquare.java:2819-2821) and go with their chunk. RecalcProperties makes them exterior (no gap in the fog,
    -- ImprovedFog.java:461-465) and has that level's lighting reread (IsoGridSquare.java:7375-7377: an onlooker sees no
    -- car on a square its lighting never read, BaseVehicle.java:6474; tesla-zfmp-1202d). From (1.95 - rest) floors up
    -- (4.6 m on flat ground) the car is two levels up with no floor under it: back on level 0 (client Thruster.lua
    -- flyTop keeps the climb under it). Up a level the engine draws the people in the car a level higher
    -- (ModelSlotRenderData.java:315-321), in any jet mode (a stunt over a lift's squares too): the driver's own machine
    -- hides the player model meanwhile (IsoPlayer.java:1923; the Rocket's cabin is closed), never in split screen (one
    -- flag for both); an onlooker's machine draws that remote driver transparent (IsoPlayer.render draws a remote
    -- player whatever that flag says).
    -- Issue #12: only over a square (one on the level under): a square with none under it is an occluder, and the
    -- engine leaves a diamond of lower squares undrawn, black (FBORenderCutaways.java:972-1001, :990;
    -- FBORenderOcclusion.java:206-243; FBORenderCell.java:1285), as off a roof's edge; nor does the engine ever put a
    -- car on it, with no floor on it or under it (BaseVehicle.java:3404-3410).
    -- Iron rule 2 exception (AGENTS.md): one OnTick on a client while a car near it jets, off when none does.
    F.LIFT_FROM, F.LIFT_AHEAD_S, F.LIFT_KEEP_H = 0.4, 1, 0.05 -- levels up, seconds ahead, game hours without a renewal
    F.LIFT_AHEAD_MAX = 16 -- tiles ahead at most: past flyVmax's 15 m/s, a wilder sample (a remote car's physics) cut to it
    -- a jet state with no renewal for LIFT_KEEP_H and JET_KEEP_MS is over (fly is renewed each game minute, a stunt's
    -- few seconds are not: on a 15-minute day LIFT_KEEP_H alone is under 2 s); either clock set back counts again from
    -- then, never as time gone by (the game clock set back by an admin or E2E's lockLook ends no flight). A car not
    -- loaded here waits JET_WAIT_MS on the computer's clock alone (renewals come each game minute: 60 s on the longest
    -- day, SandboxOptions.java:406-414), so a game clock held back never keeps the tick
    F.JET_KEEP_MS, F.JET_WAIT_MS = 30000, 120000
    local V = Vector3f.new()
    -- s = { x, y, lv }: the tile and level last done; again only on a new tile or level
    function F.floorAhead(v, s)
        local dz = v:getDebugZ()
        local lv = math.floor(dz + 0.05) -- BaseVehicle.java:3405
        if lv < 1 then lv = dz >= F.LIFT_FROM and 1 or nil end
        local x, y = v:getX(), v:getY()
        local cx, cy = math.floor(x), math.floor(y)
        if not lv or (cx == s.x and cy == s.y and lv == s.lv) then return end
        local vel = v:getLinearVelocity(V) -- physics frame: world y is its z
        local dx, dy = vel:x() * F.LIFT_AHEAD_S, vel:z() * F.LIFT_AHEAD_S
        if not (math.abs(dx) < 1 / 0 and math.abs(dy) < 1 / 0) then dx, dy = 0, 0 end -- NaN or infinite: no sample
        local m = math.max(math.abs(dx), math.abs(dy))
        if m > F.LIFT_AHEAD_MAX then dx, dy = dx * F.LIFT_AHEAD_MAX / m, dy * F.LIFT_AHEAD_MAX / m end
        local n = math.ceil(math.min(m, F.LIFT_AHEAD_MAX))
        local cell = getCell()
        for i = 0, n do
            local px, py = math.floor(x + dx * i / math.max(1, n)), math.floor(y + dy * i / math.max(1, n))
            for ox = -1, 1 do
                for oy = -1, 1 do
                    local qx, qy = px + ox, py + oy
                    if not cell:getGridSquare(qx, qy, lv) and cell:getGridSquare(qx, qy, lv - 1) then
                        local sq = cell:createNewGridSquare(qx, qy, lv, false) -- nil: its chunk not loaded
                        if sq then
                            sq:RecalcProperties()
                            F.stats.squares = F.stats.squares + 1
                        end
                    end
                end
            end
        end
        -- its chunk in this client's map: this tile done (its square made, or none over nothing), else again next frame
        -- (createNewGridSquare makes none outside it, IsoCell.java:4336-4363)
        if cell:getChunkForGridSquare(cx, cy, lv) then s.x, s.y, s.lv = cx, cy, lv end
    end
    -- Wash: near the ground any jets throw up a thin fog, one puff every WASH_MS while the car is under WASH_H over the
    -- real ground (take-off, a low hover, the landing, a stunt's run-up and touch-down, the boost's trail), so the
    -- landing's main fog (after touch-down) follows a haze, not a gap. Each client from the car it draws: no command.
    -- Thruster.groundZ counts floors only (floorAhead's empty squares are no ground). Kept apart from stats.fog, which
    -- E2E reads as "landed".
    F.WASH_H, F.WASH_MS, F.WASH_PEAK, F.WASH_LIFE = 1.6, 300, 0.55, 900 -- metres, ms, alpha at the ground, ms
    F.WASH_AT = { { 0, 0 }, { -1, 0 }, { 0, -1 }, { -1, -1 } } -- successive puffs on different tiles
    F.PRE_LAND = true
    -- the boost's trail (user 2026-12-02, the dense pick): a puff behind the tail every TRAIL_MS on the car's path, a low
    -- bank (JetFog4) over its first 60%, then the thin haze, fading to none TRAIL_FADE ms in (from standstill the boost
    -- lasts about 0.6 s), so the road behind thins to the jet alone. Fainter or shorter read as nothing (fxrec-1202t:
    -- the start's cloud hides the first 0.3 s; fxrec-1202u at 0.85 over 900 ms, barely)
    F.TRAIL_MS, F.TRAIL_PEAK, F.TRAIL_FADE, F.TRAIL_LIFE = 80, 0.9, 1300, 2600
    local function wash(v, s, ms)
        local trail = s.mode == "boost"
        s.wash = ms + (trail and F.TRAIL_MS or F.WASH_MS)
        local TH = T.Thruster
        local g = TH.groundZ(v)
        local c = TH.conf(v)
        local h = (v:getDebugZ() - g - (c and c.rest or 0)) * TH.FLOOR
        -- Remember even the sample above the ceiling. A new floor under the car is not a descent.
        local wide = false
        if F.PRE_LAND and not trail and not s.preLandWash then
            wide = h >= 0.10 and s.prevWashZ == g and ms > s.prevWashMs and ms - s.prevWashMs <= 550
                and s.prevWashH - h >= 0.30
            s.prevWashH, s.prevWashZ, s.prevWashMs = h, g, ms
        end
        if h < -0.5 or h >= F.WASH_H then return end -- under the ground (a basement): groundZ reads level 0's floors
        local peak, life, tex, o = F.WASH_PEAK, F.WASH_LIFE, F.FOG[6], F.WASH_AT[1]
        local x, y = v:getX(), v:getY()
        if trail then
            local k = 1 - (ms - s.ms) / F.TRAIL_FADE -- s.ms: when the boost's state came (a boost is not renewed)
            if k <= 0 then return end
            peak, life = F.TRAIL_PEAK * k, F.TRAIL_LIFE
            if k > 0.4 then tex = F.FOG[4] end
            local f = v:getForwardVector(V) -- physics frame: world y is its z
            x, y = x - f:x() * F.FOG_BEHIND, y - f:z() * F.FOG_BEHIND
        else
            s.wi = (s.wi or 0) % #F.WASH_AT + 1
            o = F.WASH_AT[s.wi]
        end
        local sq = getCell():getGridSquare(math.floor(x) + o[1], math.floor(y) + o[2], g)
        if not sq then return end
        if wide then
            -- The staggered tile may be past the edge even when the car is still over the roof.
            if not (sq:getFloor() or sq:TreatAsSolidFloor()) then return end
            tex, s.preLandWash = F.FOG[5], true
        end
        local r, gr, b = lit(sq)
        add(tex, sq, r, gr, b, peak * (1 - math.max(0, h) / F.WASH_H), life)
        F.stats.wash = F.stats.wash + 1
    end

    -- [vid] = { v (nil: not loaded here), key (its getKeyId), mode, at (game hours), ms, wash (next puff), x, y, lv
    -- (floorAhead), wi (wash tile) }. A car not loaded here when its state comes (sendNear's NEAR_TILES reach past this
    -- client's map), or unloaded and loaded again, keeps its state: the squares come when it is here
    local jets, nJet, hid = {}, 0, false
    local function unhide()
        if hid then
            getCore():setDisplayPlayerModel(true)
            hid = false
        end
    end
    -- a car loaded here after its state came: the same car (another may get its id once it is gone) and still in an
    -- action (the server's busy flag, server Thruster.lua; it may have landed out of this client's reach, where the
    -- end never came)
    local function still(v, s)
        local bp = T.Battery.part(v)
        local thr = bp and bp:getModData().thr
        return (s.key == nil or v:getKeyId() == s.key) and type(thr) == "table" and thr.busy ~= nil
    end
    -- mode: the jet mode now (F.MODELS), or nil: no jets; v: the car when loaded here (the server says it jets)
    local function jet(vid, mode, v)
        local s = jets[vid]
        if mode then
            if not s then
                if nJet == 0 then Events.OnTick.Add(F.liftTick) end
                s, nJet = {}, nJet + 1
                jets[vid] = s
            end
            if s.mode ~= mode then s.preLandWash, s.prevWashZ = nil, nil end
            s.mode, s.at, s.ms = mode, getGameTime():getWorldAgeHours(), getTimestampMs()
            if v and v ~= s.v then
                local key = v:getKeyId()
                if key ~= s.key then s.preLandWash = nil end
                s.v, s.key, s.x, s.y, s.lv, s.prevWashZ = v, key, nil, nil, nil, nil
            end
        elseif s then
            jets[vid], nJet = nil, nJet - 1
            if nJet == 0 then
                Events.OnTick.Remove(F.liftTick)
                unhide()
            end
        end
    end
    function F.liftTick() -- added and removed by this field (E2E swaps it to measure it)
        local now, ms, mine, gone = getGameTime():getWorldAgeHours(), getTimestampMs(), false, nil
        for vid, s in pairs(jets) do
            if now < s.at then s.at = now end
            if ms < s.ms then s.ms = ms end
            local v = getVehicleById(vid)
            if (v and v ~= s.v and not still(v, s)) or (now - s.at > F.LIFT_KEEP_H and ms - s.ms > F.JET_KEEP_MS)
                or (not v and ms - s.ms > F.JET_WAIT_MS) then
                gone = gone or {}
                gone[#gone + 1] = vid
            else
                if v ~= s.v then -- here now or gone: afresh
                    s.v, s.x, s.y, s.lv, s.prevWashZ = v, nil, nil, nil, nil
                    if v then s.key = v:getKeyId() end
                end
                if v then
                    if s.mode == "lift" then F.floorAhead(v, s) end
                    local d = v:getDriver()
                    if v:getZ() >= 1 and d and not d:isDead() then
                        if d:isLocalPlayer() then
                            mine = true
                        else
                            -- each frame: IsoPlayer.render sets the target back to 1 (IsoPlayer.java:1939-1945)
                            for pn = 0, 3 do d:setAlphaAndTarget(pn, 0) end
                        end
                    end
                    if ms < (s.wash or 0) - F.WASH_MS then s.wash = ms end -- the computer's clock set back
                    if ms >= (s.wash or 0) then wash(v, s, ms) end
                end
            end
        end
        if gone then for _, vid in ipairs(gone) do jet(vid, nil, nil) end end
        if mine and getNumActivePlayers() == 1 then
            if not hid and getCore():isDisplayPlayerModel() then
                getCore():setDisplayPlayerModel(false)
                hid = true
            end
        else
            unhide() -- also when a second player joins mid-flight
        end
    end
    -- the Core outlives a game: the model back when it ends (quitting saves, SP and MP: IngameState.java:1354-1379; the
    -- server's disconnect notice: GameClient.java:348). A lost connection or a kick fires neither, so the next game's
    -- start puts it back too (only the debug menu turns it off, DebugContextMenu.lua: a debug run keeps its own)
    Events.OnPostSave.Add(unhide)
    Events.OnDisconnect.Add(unhide)
    Events.OnGameStart.Add(function() if not isDebugEnabled() then getCore():setDisplayPlayerModel(true) end end)

    T.ClientCommands = T.ClientCommands or {}
    -- [vid] = the newest seq played for the car (the end too: a late older state is dropped). A client that came near
    -- later has none yet and plays the first it gets. Each state played also sets the models here: a car this client
    -- loads mid-flight comes without them (VehicleFullUpdate is vehicle.save(), VehicleFullUpdatePacket.java:122-130;
    -- the models only go with a change, VehicleUpdatePacket.java:144-145), so the next renewal shows them (r2fxint-mp-2).
    -- A client's own setModelVisible goes nowhere (only the server sends updateFlags, VehicleManager.java:131-158)
    local newest = {}
    T.ClientCommands.thrustFx = function(args)
        if type(args) ~= "table" or not args.vid then return end
        local seq = tonumber(args.seq)
        if seq then
            if newest[args.vid] and seq <= newest[args.vid] then return end
            newest[args.vid] = seq
        end
        local v = getVehicleById(args.vid)
        local part = v and v:getPartById(F.PART)
        if part then show(part, args.mode) end
        if args.fog then fog(args.fog, args.mode) end
        if args.glow then glow(args.glow) end
        sound(args.vid, F.MODELS[args.mode] ~= nil, args.mode == "land")
        jet(args.vid, F.MODELS[args.mode] and args.mode or nil, v)
    end
end
