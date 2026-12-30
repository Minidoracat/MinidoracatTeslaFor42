-- The Semi trailers' rear doors stand open while anyone looks into the box (issue #27): the server keeps who does and
-- tells the clients near when the first one starts and the last one stops. The doors are looks only: a model on the
-- box's own part, no door of the engine's, so who may take what out is not asked here, and nothing is saved (a trailer
-- loads with its doors shut). The client's half: client TrailerDoorView.lua.
if isClient() then return end
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Commands"
require "MinidoracatTesla/Livery"

local T = MinidoracatTesla
local TD = {}
T.TrailerDoors = TD
TD.REACH = 3 -- tiles from the middle of the box's area, either axis: the area is half as deep and at most 1.4 to a side

local open = {} -- [vehicle id] = { v = the trailer, by = { [viewer's key] = player } }
TD.open = open

local function keyOf(player) return isServer() and player:getOnlineID() or player:getPlayerNum() end
local function playerOf(key)
    if isServer() then return getPlayerByOnlineID(key) end
    return getSpecificPlayer(key)
end

-- SP: sendServerCommand does nothing there, so the handler runs here (as T.send)
local function tell(v, args)
    args.vid = v:getId()
    if isServer() then T.Liftgate.sendNear(v, "trailerDoors", args) else T.ClientCommands.trailerDoors(args) end
end

-- on foot behind the trailer: the part's own test asks for the area itself (Vehicles.lua:37-41); looser here, the
-- server's position of a player trails his own
local function atBox(player, v)
    if player:isDead() or player:getVehicle() or not T.sameFloor(player, v) then return false end
    local part = v:getPartById("SemiTrailerCargo")
    local c = part and v:getAreaCenter(part:getArea())
    return c ~= nil and math.abs(player:getX() - c:getX()) <= TD.REACH and math.abs(player:getY() - c:getY()) <= TD.REACH
end

local function shutIfLeft(vid, o)
    for _ in pairs(o.by) do return false end
    open[vid] = nil
    tell(o.v, { open = false })
    return true
end

-- { vid, open }: the player started / stopped looking into the trailer's box. No reply to a refusal: a player without
-- VehicleManager's CARGO right never sees the box in his window, so his client does not ask
T.ServerCommands.trailerDoors = function(player, args)
    local v = T.vehicleById(args.vid)
    if not player or not v or not T.Livery.isTrailer(v) then return end
    local vid, key = v:getId(), keyOf(player)
    local o = open[vid]
    if o and o.v ~= v then o, open[vid] = nil, nil end -- the id is another trailer's now
    if args.open ~= true then
        if o and o.by[key] then
            o.by[key] = nil
            shutIfLeft(vid, o)
        end
        return
    end
    if not T.stopped(v) or not atBox(player, v) or T.vmRefusal(player, v, { "CARGO" }, true) then return end
    if o then
        o.by[key] = player
        T.send(player, "trailerDoors", { vid = vid, open = true, again = true }) -- maybe loaded after they opened
        return
    end
    open[vid] = { v = v, by = { [key] = player } }
    tell(v, { open = true })
end

-- Each game minute, the open ones only: whoever left without his client saying so (disconnected, died, drove off) is
-- dropped, and the clients near hear again that the rest are open. A client that loaded the trailer meanwhile, or
-- built its model anew after it was off screen, shows them shut until then.
function TD.check()
    for vid, o in pairs(open) do
        if getVehicleById(vid) ~= o.v then
            open[vid] = nil -- unloaded
        else
            for key, p in pairs(o.by) do
                if playerOf(key) ~= p or not atBox(p, o.v) then o.by[key] = nil end
            end
            if not shutIfLeft(vid, o) then tell(o.v, { open = true, again = true }) end
        end
    end
end
Events.EveryOneMinute.Add(TD.check)
