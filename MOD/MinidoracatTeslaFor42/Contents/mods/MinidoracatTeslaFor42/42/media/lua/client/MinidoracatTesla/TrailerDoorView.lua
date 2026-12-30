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
DV.SWING_MS = 1500 -- the swing (1.25 s, the anims' rate in the trailers' scripts) and a little more
DV.SOUNDS = { Open = "VehicleTrunkOpenVan", Close = "VehicleTrunkCloseVan" }

-- [player number] = { page = his loot window, vid = the trailer he looks into or nil, sent = the one last told, at =
-- when, due = when to tell vid }
local looks = {}
-- [vehicle id] = { v = the trailer, seq = the server's last number, open = shown so, want = what the server said last,
-- till = when its swing ends }
local shown = {}

-- the id of the trailer this loot window shows the box of, or nil
function DV.trailerIn(page)
    local c = page.inventoryPane and page.inventoryPane.inventory
    c = c and (c:getOutermostContainer() or c)
    local part = c and c:getVehiclePart()
    if not part or part:getId() ~= "SemiTrailerCargo" or page.isCollapsed or not page:isReallyVisible() then return nil end
    local v, p = part:getVehicle(), getSpecificPlayer(page.player)
    -- the list is not built anew while he stands still and the trailer leaves (ISInventoryPage.lua:499-507)
    return v and p and T.Livery.isTrailer(v) and v:isInArea(part:getArea(), p) and v:getId() or nil
end

local seq = 0
local function ask(p, w, now)
    seq = math.max(seq + 1, now)
    w.sent, w.at = w.vid, now
    T.request(p, "trailerDoors", { vid = w.vid, seq = seq })
end

-- the doors towards what the server said last; true while the swing before it still runs: the reverse one starts at
-- its own first frame, not at the angle the doors have (AnimationTrack)
local function swing(vid, s, now)
    if s.open == s.want or getVehicleById(vid) ~= s.v then return false end
    if now < s.till then return true end
    s.open, s.till = s.want, now + DV.SWING_MS
    local part, anim = s.v:getPartById("SemiTrailerCargo"), s.want and "Open" or "Close"
    s.v:playPartAnim(part, anim)
    -- at the doors, on this client only: playPartSound tells the other clients too, and each of them plays its own
    local c = s.v:getAreaCenter(part:getArea())
    if c then getWorld():getFreeEmitter(c:getX(), c:getY(), s.v:getZ()):playSoundImpl(DV.SOUNDS[anim], nil) end
    return false
end

local ticking = false
local function tick()
    local now, left = getTimestampMs(), false
    for pn, w in pairs(looks) do
        if w.due and now >= w.due then
            w.due = nil
            local p = getSpecificPlayer(pn)
            if p then ask(p, w, now) end
        end
        left = left or w.due ~= nil
    end
    for vid, s in pairs(shown) do left = swing(vid, s, now) or left end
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
    local vid = DV.trailerIn(page)
    local w = looks[page.player]
    if not w then
        if not vid then return end
        w = {}
        looks[page.player] = w
    end
    w.page = page
    if vid == w.sent then
        w.vid, w.due = vid, nil
        return
    end
    if w.due and vid == w.vid then return end
    w.vid = vid
    local was = not vid and getVehicleById(w.sent)
    w.due = getTimestampMs() + (vid and DV.OPEN_MS or was and not T.stopped(was) and 0 or DV.CLOSE_MS)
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
end)
-- a new character starts with nothing told; the server drops the dead one itself
Events.OnPlayerDeath.Add(function(p) if p:isLocalPlayer() then looks[p:getPlayerNum()] = nil end end)

-- { vid, key, seq, open, again }; key: the trailer's key id, the vehicle id may be another one's by now. again: they
-- were open already, for a client that shows them shut (model built anew, trailer loaded since): the open pose, no
-- swing and no sound
T.ClientCommands.trailerDoors = function(args)
    local vid, now = args.vid, getTimestampMs()
    local s = shown[vid]
    if s and args.seq <= s.seq then return end
    local v = getVehicleById(vid)
    if not s or s.v ~= v then
        s = { v = v, open = false, want = false, till = 0 }
        shown[vid] = s
    end
    s.seq = args.seq
    if not v or v:getKeyId() ~= args.key or not T.Livery.isTrailer(v) then return end
    s.want = args.open
    if args.again and now >= s.till then
        s.open = true
        v:playPartAnim(v:getPartById("SemiTrailerCargo"), "Opened")
    elseif swing(vid, s, now) then
        wait()
    end
end
