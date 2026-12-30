-- The Semi trailers' rear doors stand open while anyone looks into the box (issue #27): the server keeps who looks into
-- which one and tells the clients near when the first one starts and the last one stops. The doors are looks only: a
-- model on the box's own part, no door of the engine's, so who may take what out is not asked here, and nothing is saved
-- (a trailer loads with its doors shut). The client's half: client TrailerDoorView.lua.
if isClient() then return end
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Commands"
require "MinidoracatTesla/Livery"

local T = MinidoracatTesla
local TD = {}
T.TrailerDoors = TD
TD.REACH = 2 -- tiles from the middle of the box's area, either axis: the area's corners are at most 1.3 from it

local looks = {} -- [viewer's key] = { p = player, seq = his last command's number, v = the trailer he looks into or nil }
local open = {} -- [vehicle id] = the trailer the clients were told is open
TD.open = open

local function keyOf(player) return isServer() and player:getOnlineID() or player:getPlayerNum() end
local function playerOf(key)
    if isServer() then return getPlayerByOnlineID(key) end
    return getSpecificPlayer(key)
end

-- Numbered, commands are not ordered (TrailerDoorView.lua); from the clock, so a restarted server's are higher too
local seq = 0
local function message(vid, v, isOpen, again)
    seq = math.max(seq + 1, getTimestampMs())
    return { vid = vid, key = v:getKeyId(), seq = seq, open = isOpen, again = again }
end
-- SP: sendServerCommand does nothing there, so the handler runs here (as T.send)
local function tell(vid, v, isOpen, again)
    local a = message(vid, v, isOpen, again)
    if isServer() then T.Liftgate.sendNear(v, "trailerDoors", a) else T.ClientCommands.trailerDoors(a) end
end

function TD.viewers(v)
    local out = {}
    for _, w in pairs(looks) do if w.v == v then out[#out + 1] = w.p end end
    return out
end

-- on foot behind the trailer (this one, not another with its id by now) while it stands, and VehicleManager lets him at
-- the goods. The part's own test asks for the area itself (Vehicles.lua:37-41); looser here, the server's position of a
-- player trails his own
local function mayLook(player, v)
    if getVehicleById(v:getId()) ~= v or player:isDead() or player:getVehicle() or not T.stopped(v)
        or not T.sameFloor(player, v) then return false end
    local part = v:getPartById("SemiTrailerCargo")
    local c = part and v:getAreaCenter(part:getArea())
    return c ~= nil and math.abs(player:getX() - c:getX()) <= TD.REACH and math.abs(player:getY() - c:getY()) <= TD.REACH
        and not T.vmRefusal(player, v, { "CARGO" }, true)
end

local function shutIfLeft(vid, v)
    if open[vid] ~= v or #TD.viewers(v) > 0 then return end
    open[vid] = nil
    tell(vid, v, false, nil)
end

-- { vid, key, seq }: the trailer the player looks into now, vid nil = none; key: its key id, vid may be another one's by
-- now. No reply to a refusal: a player without VehicleManager's CARGO right never sees the box in his window, so his
-- client does not ask
T.ServerCommands.trailerDoors = function(player, a)
    if not player or type(a.seq) ~= "number" then return end
    local key = keyOf(player)
    local w = looks[key]
    if not w or w.p ~= player then
        w = { p = player, seq = 0 }
        looks[key] = w
    end
    if a.seq <= w.seq then return end
    local old, v = w.v, T.vehicleById(a.vid)
    if v and not (a.key == v:getKeyId() and T.Livery.isTrailer(v) and mayLook(player, v)) then v = nil end
    w.seq, w.v = a.seq, v
    if old and old ~= v then shutIfLeft(old:getId(), old) end
    if not v or old == v and open[a.vid] == v then return end
    if open[a.vid] == v then
        T.send(player, "trailerDoors", message(a.vid, v, true, true)) -- maybe loaded after they opened
        return
    end
    open[a.vid] = v
    tell(a.vid, v, true, nil)
end

-- Each game minute, the open ones only: whoever left without his client saying so (disconnected, died, driven off) is
-- dropped, and the clients near hear again that the rest are open. A client that loaded the trailer meanwhile, or
-- built its model anew after it was off screen, shows them shut until then.
function TD.check()
    for key, w in pairs(looks) do
        if playerOf(key) ~= w.p then
            looks[key] = nil
        elseif w.v and not mayLook(w.p, w.v) then
            w.v = nil
        end
    end
    for vid, v in pairs(open) do
        if getVehicleById(vid) ~= v then
            open[vid] = nil -- unloaded
        elseif #TD.viewers(v) > 0 then
            tell(vid, v, true, true)
        else
            shutIfLeft(vid, v)
        end
    end
end
Events.EveryOneMinute.Add(TD.check)
