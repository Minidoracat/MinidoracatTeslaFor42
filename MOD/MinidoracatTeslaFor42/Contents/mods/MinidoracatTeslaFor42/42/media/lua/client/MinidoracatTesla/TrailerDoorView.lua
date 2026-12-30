-- The Semi trailers' rear doors stand open while anyone looks into the box (issue #27): this machine's half. It tells
-- the server which trailer each of its players looks into (server TrailerDoors.lua) and swings the doors when the
-- server says so. Looking = the loot window is shown, its container is the box, or a bag in it, and he stands behind it.
-- Commands are RELIABLE, not ordered (PacketTypes.java:518, RakNetPeerInterface.java:43): both ways carry a number and
-- an older one is dropped.
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Net"
require "MinidoracatTesla/Livery"
require "ISUI/ISInventoryPage"

local T = MinidoracatTesla
local DV = {}
T.TrailerDoorView = DV
-- walking up to the back selects the box by itself, so passing by does not open the doors, and turning away for a
-- moment does not shut them
DV.OPEN_MS, DV.CLOSE_MS = 400, 2500
DV.RENEW_MS = 5000 -- a look still on is told again at a game minute, at most this often
DV.SWING = 1.1 -- a swing on T.clipStep's clock: the clip / the anims' rate in the trailers' scripts, a few frames more
DV.SOUNDS = { Open = "VehicleTrunkOpenVan", Close = "VehicleTrunkCloseVan" }

-- [player number] = { page = his loot window, v = the trailer he looks into or nil, sent = the one last told, at =
-- when, due = when to tell v }
local looks = {}
local told = {} -- [vehicle id] = the server's last number
-- [vehicle id] = { v = the trailer, open = its doors stand or swing so, want = what the server said last, left = of the
-- swing }: open or swinging here, none for shut ones
local shown = {}

local function loaded(v) return getVehicleById(v:getId()) == v end

-- the trailer this loot window shows the box of, or nil
function DV.trailerIn(page)
    local c = page.inventoryPane and page.inventoryPane.inventory
    c = c and (c:getOutermostContainer() or c)
    local part = c and c:getVehiclePart()
    if not part or part:getId() ~= "SemiTrailerCargo" or page.isCollapsed or not page:isReallyVisible() then return nil end
    local v, p = part:getVehicle(), getSpecificPlayer(page.player)
    -- the list is not built anew while he stands still and the trailer leaves (ISInventoryPage.lua:499-507)
    return v and p and loaded(v) and T.Livery.isTrailer(v) and v:isInArea(part:getArea(), p) and v or nil
end

local seq = 0
local function ask(p, w, now)
    seq = math.max(seq + 1, now)
    w.sent, w.at = w.v, now
    T.request(p, "trailerDoors", { vid = w.v and w.v:getId(), key = w.v and w.v:getKeyId(), seq = seq })
end

-- the doors to what the server said last
local function swing(s)
    s.open, s.left = s.want, DV.SWING
    local part, anim = s.v:getPartById("SemiTrailerCargo"), s.want and "Open" or "Close"
    s.v:playPartAnim(part, anim)
    -- at the doors, on this client only: playPartSound tells the other clients too, and each of them plays its own. Three
    -- arguments: with two, a nil fits IsoGridSquare as well as IsoObject (FMODSoundEmitter.java:435-448)
    local c = s.v:getAreaCenter(part:getArea())
    if c then getWorld():getFreeEmitter(c:getX(), c:getY(), s.v:getZ()):playSoundImpl(DV.SOUNDS[anim], false, nil) end
end

local ticking = false
local function tick()
    local now, step, left = getTimestampMs(), T.clipStep(), false
    for pn, w in pairs(looks) do
        if w.due and now >= w.due then
            w.due = nil
            local p = getSpecificPlayer(pn)
            if p then ask(p, w, now) else looks[pn] = nil end -- a split-screen player who left
        end
        left = left or w.due ~= nil
    end
    for vid, s in pairs(shown) do
        if s.left > 0 then
            s.left = s.left - step
            -- only now: a swing starts at its own first frame, not at the angle the doors have (AnimationTrack)
            if s.left <= 0 and s.open ~= s.want and loaded(s.v) then swing(s) end
            if s.left > 0 then left = true elseif not s.open then shown[vid] = nil end
        end
    end
    if left then return end
    ticking = false
    Events.OnTick.Remove(tick)
end
local function wait()
    if ticking then return end
    ticking = true
    Events.OnTick.Add(tick)
end

function DV.look(page)
    if page.onCharacter then return end -- his own window, the same player number
    local v = DV.trailerIn(page)
    local w = looks[page.player]
    if not w then
        if not v then return end
        w = {}
        looks[page.player] = w
    end
    w.page = page
    if v == w.sent then
        w.v, w.due = v, nil
        return
    end
    if w.due and v == w.v then return end
    w.v = v
    w.due = getTimestampMs() + (v and DV.OPEN_MS or w.sent and not T.stopped(w.sent) and 0 or DV.CLOSE_MS)
    wait()
end

-- Every way the window changes what it shows goes through one of these: opened, collapsed or closed (the sounds:
-- ISInventoryPage.lua:728, 1072-1086), another container (setNewContainer), the list built anew, as he turns or
-- walks (the event)
for _, name in ipairs({ "playContainerOpenSound", "playContainerCloseSound", "setNewContainer" }) do
    local orig = ISInventoryPage[name]
    ISInventoryPage[name] = function(self, ...)
        local r = orig(self, ...)
        DV.look(self)
        return r
    end
end
Events.OnRefreshInventoryWindowContainers.Add(function(page, step) if step == "end" then DV.look(page) end end)
-- Told again while it lasts: the server may have refused it for a moment (the trailer still rolling, his position there
-- behind his own) or dropped it
Events.EveryOneMinute.Add(function()
    local now = getTimestampMs()
    for pn, w in pairs(looks) do
        DV.look(w.page)
        local p = w.sent and not w.due and now - w.at >= DV.RENEW_MS and getSpecificPlayer(pn)
        if p then ask(p, w, now) end
    end
    for vid, s in pairs(shown) do if not loaded(s.v) then shown[vid] = nil end end
end)
-- a new character starts with nothing told; the server drops the dead one itself
Events.OnPlayerDeath.Add(function(p) if p:isLocalPlayer() then looks[p:getPlayerNum()] = nil end end)

-- { vid, key, seq, open, again }; key: the trailer's key id, the vehicle id may be another one's by now. again: they
-- were open already, for a client that shows them shut (model built anew, trailer loaded since): the open pose, no
-- swing and no sound
T.ClientCommands.trailerDoors = function(args)
    local vid = args.vid
    if args.seq <= (told[vid] or 0) then return end
    told[vid] = args.seq
    local v, s = getVehicleById(vid), shown[vid]
    if not v or v:getKeyId() ~= args.key or not T.Livery.isTrailer(v) then return end
    if not s or s.v ~= v then
        if not args.open then return end -- shut here already
        s = { v = v, open = false, left = 0 }
        shown[vid] = s
    end
    s.want = args.open
    if s.left > 0 then return end -- tick
    if args.again then
        s.open = true
        v:playPartAnim(v:getPartById("SemiTrailerCargo"), "Opened")
    elseif s.open ~= s.want then
        swing(s)
        wait()
    end
end
