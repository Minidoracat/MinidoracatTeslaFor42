-- The Semi trailers' rear doors (server TrailerDoors.lua, client TrailerDoorView.lua, issue #27): open while anyone
-- looks into the box, shut after the last one stops; who may open them; who is dropped without a word; commands that
-- arrive out of order. That the loot window's own functions and event say every change, and that the doors move, is E2E.
local check = H.check
local T = MinidoracatTesla
local realOnline, realSpecific, realWorld, realPage = getOnlinePlayers, getSpecificPlayer, getWorld, ISInventoryPage

H.section("trailer doors: the server")
H.side(false, true)
H.require("MinidoracatTesla/Livery")
H.require("MinidoracatTesla/TrailerDoors")
local TD = T.TrailerDoors
local online = {}
getOnlinePlayers = function()
    return { size = function() return #online end, get = function(_, i) return online[i + 1] end }
end
local function trailer(script)
    local v = H.vehicle({ script = script or "Base.MinidoracatTesla_SemiTrailer" })
    v.anims, v.keyId = {}, v:getId() + 5000
    v.parts.SemiTrailerCargo = { getId = function() return "SemiTrailerCargo" end, getVehicle = function() return v end,
        getArea = function() return "TruckBed" end, getModData = function() return {} end } -- unlocked (test_trailer_lock)
    function v:getAreaCenter(area)
        return area == "TruckBed" and { getX = function() return self.x end, getY = function() return self.y - 8 end } or nil
    end
    function v:getKeyId() return self.keyId end
    function v:isInArea(area, p)
        local c = self:getAreaCenter(area)
        return math.abs(p:getX() - c:getX()) < 1 and math.abs(p:getY() - c:getY()) < 1
    end
    function v:playPartAnim(part, anim) self.anims[#self.anims + 1] = part:getId() .. ":" .. anim end
    return v
end
local tr = trailer()
local function at(name, dx, dy)
    local p = H.player({ name = name, x = tr.x + (dx or 0), y = tr.y - 8 + (dy or 0) })
    online[#online + 1] = p
    return p
end
local alice, bob = at("alice"), at("bob", 1)
local far = at("far", 200)
-- what the server sends for one command: "alice open", "bob shut", "bob again"
local function told(from)
    local out = {}
    for i = from + 1, #H.sent do
        local m = H.sent[i]
        if m.command == "trailerDoors" then
            out[#out + 1] = m.player.name .. (m.args.again and " again" or m.args.open and " open" or " shut")
        end
    end
    table.sort(out)
    return table.concat(out, ", ")
end
local seq = 0
-- p looks into trailer `vid` now, nil = into none; n: the command's number, default the next; key: default that car's
local function send(p, vid, n, key)
    local from = #H.sent
    H.advanceMs(1000)
    seq = seq + 1
    local v = type(vid) == "number" and getVehicleById(vid)
    H.fire("OnClientCommand", T.MODULE, "trailerDoors", p, { vid = vid, key = key or v and v.keyId, seq = n or seq })
    return told(from)
end
local function minute()
    local from = #H.sent
    H.fire("EveryOneMinute")
    return told(from)
end
local id = tr:getId()
check(send(alice, id) == "alice open, bob open", "the first look: every client near is told, one 200 tiles away is not")
check(send(alice, id) == "", "told again that she looks: nothing sent")
check(send(bob, id) == "bob again", "a second one looks: nothing swings, only his client hears they are open")
check(send(alice, nil) == "", "the first one stops, the second still looks: they stay open")
check(minute() == "alice again, bob again", "each game minute: told again that they are open")
check(send(bob, nil) == "alice shut, bob shut", "the last one stops: shut")
check(send(bob, nil) == "" and minute() == "", "a second stop, and a minute with none open: nothing sent")
local all = H.sent[#H.sent].args
check(all.vid == id and all.key == tr:getKeyId() and all.seq > 0, "each message names the trailer's key and has a number")
send(alice, id)
send(alice, nil, seq + 3)
check(send(alice, id, seq + 1) == "" and TD.open[id] == nil and send(alice, id, "9") == "",
    "an older look arriving after the stop, and one with no number: dropped, they stay shut")
seq = seq + 3
send(alice, id, seq + 3)
check(send(alice, nil, seq + 1) == "" and TD.open[id] == tr, "an older stop arriving after the look: dropped, they stay open")
seq = seq + 3
send(alice, nil)
local two = trailer("Base.MinidoracatTesla_SemiTrailerContainer")
two.x = tr.x + 1
send(alice, id)
check(send(alice, two:getId()) == "alice open, alice shut, bob open, bob shut" and TD.open[id] == nil,
    "straight to the box of the trailer beside it: the first shuts, the second opens")
send(alice, nil)
H.removeVehicle(two)
local tractor = H.vehicle({ x = tr.x, y = tr.y + 8, speed = 30 })
local parked = H.vehicle({ x = tr.x, y = tr.y + 8 })

for _, c in ipairs({
    { "towed off (a trailer has no driver, so no speed of its own on a server)", function() tr.towedBy = tractor end,
        function() tr.towedBy = nil end },
    { "still rolling behind a tractor that stands", function() tr.towedBy, tr.speed = parked, 3 end,
        function() tr.towedBy, tr.speed = nil, 0 end },
    { "the player far from the back", function() alice.y = alice.y - 4 end, function() alice.y = alice.y + 4 end },
    { "the player in a car", function() alice.vehicle = H.vehicle() end, function() alice.vehicle = nil end },
    { "the player on another floor", function() alice.z = 1 end, function() alice.z = 0 end },
    { "the player dead", function() alice.dead = true end, function() alice.dead = nil end },
}) do
    c[2]()
    local got = send(alice, id)
    c[3]()
    check(got == "" and TD.open[id] == nil, "refused: " .. c[1])
    send(alice, id)
    c[2]()
    got = minute()
    c[3]()
    check(got == "alice shut, bob shut", "shut at the next minute: " .. c[1])
end
check(send(alice, H.vehicle({ x = tr.x, y = tr.y }):getId()) == "" and send(alice, 987654) == ""
    and send(alice, "7") == "", "a car, an id no car has, a string: nothing")
local asked
MinidoracatVehicleManagerAPI = { canUse = function(_, _, code, o) asked = code .. tostring(o.query); return false, "NOT_OWNER" end }
check(send(alice, id) == "" and asked == "CARGOtrue", "VehicleManager refuses CARGO: they stay shut, asked without a record")
local refuse = MinidoracatVehicleManagerAPI
MinidoracatVehicleManagerAPI = { canUse = function() return true, "UNCLAIMED" end }
check(send(alice, id) == "alice open, bob open", "VehicleManager, a trailer with no owner: open")
MinidoracatVehicleManagerAPI = refuse
check(minute() == "alice shut, bob shut", "the right taken from her while she looks: shut at the next minute")
MinidoracatVehicleManagerAPI = nil
send(alice, id)

-- gone without a word: dropped at the next minute
local realById = getPlayerByOnlineID
getPlayerByOnlineID = function(oid) if oid ~= alice.oid then return realById(oid) end end
check(minute() == "alice shut, bob shut", "the only viewer disconnected: shut at the next minute")
getPlayerByOnlineID = realById
send(alice, id)
tr.y = tr.y + 20
check(minute() == "alice shut, bob shut", "the trailer stands away from its viewer: shut at the next minute")
tr.y = tr.y - 20
send(alice, id)
H.removeVehicle(tr)
check(minute() == "" and TD.open[id] == nil and #TD.viewers(tr) == 0, "the trailer unloaded: forgotten, nothing sent")
H.addVehicle(tr)
send(alice, id)
H.removeVehicle(tr)
local other = trailer("Base.MinidoracatTesla_SemiTrailerContainer")
H.removeVehicle(other)
other.id, other.x, other.y = id, tr.x, tr.y
H.addVehicle(other)
check(send(bob, id, nil, tr.keyId) == "" and TD.open[id] ~= other, "a look into the old one arriving now: the new one stays shut")
check(send(bob, id) == "alice open, bob open", "the id is another trailer's now: its doors open, not taken for open")
send(bob, nil)
H.removeVehicle(other)
H.addVehicle(tr)

H.section("trailer doors: the client")
H.side(true, false)
H.stub("ISUI/ISInventoryPage")
ISInventoryPage = { playContainerOpenSound = function() return "open" end, playContainerCloseSound = function() return "close" end,
    setNewContainer = function(self, c) self.inventoryPane.inventory = c end }
H.require("MinidoracatTesla/TrailerDoorView")
local DV = T.TrailerDoorView
online = {} -- the other files' game minute asks them for more than they have
function alice:isLocalPlayer() return true end
function alice:getPlayerNum() return 0 end
local bobHere -- bob plays on this machine too (split screen)
function bob:getPlayerNum() return 1 end
getSpecificPlayer = function(n) return n == 0 and alice or n == 1 and bobHere and bob or nil end
local sounds = {} -- "<name> <y>": what this client played, and where
getWorld = function()
    return { getFreeEmitter = function(_, _, y)
        -- two arguments with a nil: the engine may take the IsoGridSquare form and fail (FMODSoundEmitter.java:435-448)
        return { playSoundImpl = function(_, name, ...)
            sounds[#sounds + 1] = name .. " " .. y .. (select("#", ...) == 2 and "" or " ambiguous")
        end }
    end }
end
H.setMultiplier(3) -- wait()'s 20 frames a second
local ticks = H.count("OnTick")
local function box(v)
    local c = {}
    function c:getVehiclePart() return v and v.parts.SemiTrailerCargo or nil end
    function c:getOutermostContainer() return self.outer or self end
    return c
end
local cargo, floor, bag = box(tr), box(nil), box(nil)
bag.outer = cargo
local function window(container, own, pn)
    local p = setmetatable({ player = pn or 0, isCollapsed = false, shown = true, onCharacter = own,
        inventoryPane = { inventory = container } }, { __index = ISInventoryPage })
    function p:isReallyVisible() return self.shown end
    return p
end
local page = window(floor)
local last -- the number of the last command
-- what the server is asked after `ms` of ticks: the trailer looked into, or "none"
local function wait(ms)
    local from, out = #H.clientSent, {}
    for _ = 1, math.ceil(ms / 50) do H.advanceMs(50); H.fire("OnTick") end
    for i = from + 1, #H.clientSent do
        local m = H.clientSent[i]
        if m.command == "trailerDoors" then
            out[#out + 1] = m.args.vid and "look " .. m.args.vid or "none"
            if m.args.vid and m.args.key ~= getVehicleById(m.args.vid).keyId then out[#out + 1] = "wrong key" end
            if last and m.args.seq <= last then out[#out + 1] = "old number" end
            last = m.args.seq
        end
    end
    return table.concat(out, ", ")
end
local OPEN, SHUT = "look " .. id, "none"
page:setNewContainer(cargo)
check(H.count("OnTick") == ticks + 1 and wait(300) == "" and wait(200) == OPEN and H.count("OnTick") == ticks,
    "the box picked: asked 0.4 s later, and the tick is gone again")
page:setNewContainer(bag)
check(wait(4000) == "", "a bag inside the box: still looking")
page:setNewContainer(floor)
wait(1000)
page:setNewContainer(cargo)
check(wait(4000) == "", "away for a second and back: nothing")
local own = window(floor, true)
own:setNewContainer(bag)
H.fire("OnRefreshInventoryWindowContainers", own, "end")
check(wait(4000) == "", "his own window built anew or on another bag: he still looks into the box")
page.shown = false
page:playContainerCloseSound(cargo)
check(wait(2400) == "" and wait(200) == SHUT, "the window closed: told 2.5 s later")
page.shown = true
page:playContainerOpenSound(cargo)
wait(200)
own:setNewContainer(floor)
check(wait(300) == OPEN, "his own window while the look waits its 0.4 s: asked all the same")
page:setNewContainer(floor)
wait(3000)
page:setNewContainer(cargo)
wait(200)
page:setNewContainer(floor)
check(wait(4000) == "" and H.count("OnTick") == ticks, "passed by in 0.2 s: nothing, no tick left")
page.inventoryPane.inventory = cargo
H.fire("OnRefreshInventoryWindowContainers", page, "begin")
check(wait(1000) == "", "the list being built: not looked at yet")
H.fire("OnRefreshInventoryWindowContainers", page, "end")
check(wait(500) == OPEN, "the list built anew with the box in it: asked")
tr.towedBy = tractor
page:setNewContainer(floor)
check(wait(100) == SHUT, "towed off: told at once")
tr.towedBy = nil
page.isCollapsed = true
page:setNewContainer(cargo)
check(wait(1000) == "", "the window collapsed to its title bar: not looking")
page.isCollapsed = false
page:setNewContainer(cargo)
wait(500)
-- H.clientSent grows in the minute's own handler, before wait() looks
local function minuteAsks()
    local from = #H.clientSent
    H.fire("EveryOneMinute")
    local n = 0
    for i = from + 1, #H.clientSent do if H.clientSent[i].command == "trailerDoors" then n = n + 1; last = H.clientSent[i].args.seq end end
    return n
end
check(minuteAsks() == 0, "a game minute soon after: not told again")
wait(DV.RENEW_MS)
check(minuteAsks() == 1 and H.clientSent[#H.clientSent].args.vid == id, "a later one: told again that he looks")
tr.y = tr.y + 5
check(minuteAsks() == 0 and wait(4000) == SHUT, "the trailer gone from in front of him, the window as it was: told at the minute")
tr.y = tr.y - 5
wait(DV.RENEW_MS)
check(minuteAsks() == 0 and wait(500) == OPEN, "it is back: looked into again")
local tr2 = trailer("Base.MinidoracatTesla_SemiTrailerPup")
local cargo2 = box(tr2)
page:setNewContainer(cargo2)
check(wait(500) == "look " .. tr2:getId(), "another trailer's box: one command for both")
-- the busiest client: the two boxes picked in turn, two clicks a second for a minute, each request through the server's
-- dispatch: none dropped, the busiest 10 s keeps half its budget again to spare
local CR = T.CommandRate
local dropped, from, reached, times = CR.dropped.trailerDoors or 0, #H.clientSent, 0, {}
for i = 1, 120 do
    page:setNewContainer(i % 2 == 0 and cargo2 or cargo)
    wait(500)
    for _ = from + 1, #H.clientSent do times[#times + 1] = i * 500 end
    local got
    got, from = H.serve(from)
    reached = reached + (got.trailerDoors or 0)
end
local busiest = H.busiest(times, CR.LIMITS.trailerDoors.ms)
check(reached == 120 and #times == 120 and (CR.dropped.trailerDoors or 0) == dropped and busiest * 1.5 <= CR.LIMITS.trailerDoors.max,
    "two clicks a second between them for a minute (" .. busiest .. " in the busiest 10 s): all " .. reached .. " reach the handler")
page:setNewContainer(cargo)
wait(DV.RENEW_MS)
-- the trailer gone, another one with its id in the same place, the window as it was
H.removeVehicle(tr)
local new = trailer()
H.removeVehicle(new)
new.id = id
H.addVehicle(new)
check(minuteAsks() == 0 and wait(3000) == SHUT, "another trailer has its id now: not told that he looks into that one")
H.removeVehicle(new)
H.addVehicle(tr)
page:setNewContainer(cargo)
wait(500)
-- split screen: bob looks as well
bobHere, bob.x = true, tr.x
local page2 = window(cargo, nil, 1)
page2:setNewContainer(cargo)
wait(100)
H.fire("OnServerCommand", T.MODULE, "trailerDoors", { vid = id, key = tr.keyId, seq = 1, open = true })
H.fire("OnServerCommand", T.MODULE, "trailerDoors", { vid = id, key = tr.keyId, seq = 2, open = false })
check(wait(400) == OPEN and H.clientSent[#H.clientSent].player == bob, "split screen, the second one looks: his own command, shut or not")
H.fire("OnServerCommand", T.MODULE, "trailerDoors", { vid = id, key = tr.keyId, seq = 3, open = false }) -- alice's, late
page2:setNewContainer(floor)
check(wait(3000) == SHUT and H.clientSent[#H.clientSent].player == bob, "he stops: told for him alone")
page2:setNewContainer(cargo)
wait(500)
bobHere = false
local before = #H.clientSent
H.fire("EveryOneMinute")
wait(3000)
H.fire("EveryOneMinute")
local his = 0
for i = before + 1, #H.clientSent do if H.clientSent[i].player ~= alice then his = his + 1 end end
check(his == 0 and H.count("OnTick") == ticks, "he left the split screen while looking: nothing told, no tick left behind")
H.fire("OnPlayerDeath", alice)
wait(DV.RENEW_MS)
check(minuteAsks() == 0, "he died: nothing told for him any more")
page:setNewContainer(floor)

local n = 10
-- what this client plays for one message; its number: the next, or `at`
local function got(args, at)
    tr.anims, sounds = {}, {}
    n = at or n + 1
    args.vid, args.key, args.seq = args.vid or id, args.key or tr:getKeyId(), n
    H.fire("OnServerCommand", T.MODULE, "trailerDoors", args)
    return table.concat(tr.anims, ",") .. "|" .. table.concat(sounds, ",")
end
-- ... and for `ms` of ticks
local function later(ms)
    tr.anims, sounds = {}, {}
    wait(ms)
    return table.concat(tr.anims, ",") .. "|" .. table.concat(sounds, ",")
end
-- whether this client still holds the trailer for its doors
local function held()
    for i = 1, math.huge do
        local name, value = debug.getupvalue(T.ClientCommands.trailerDoors, i)
        if name == "shown" then return value[id] ~= nil end
        assert(name, "TrailerDoorView.lua has no table named shown")
    end
end
local doorsY = " " .. tr.y - 8
local OPENS, SHUTS = "SemiTrailerCargo:Open|VehicleTrunkOpenVan" .. doorsY, "SemiTrailerCargo:Close|VehicleTrunkCloseVan" .. doorsY
check(got({ open = false }) == "|" and not held(), "told shut, never shown open here: no swing, not kept")
check(got({ open = true }) == OPENS, "told open: the swing and its sound, at the doors")
check(got({ open = true, again = true }) == "|" and later(3000) == "|", "told again during the swing: it plays on")
check(got({ open = true, again = true }) == "SemiTrailerCargo:Opened|", "told again later: the open pose, no sound")
check(got({ open = false }) == SHUTS and got({ open = false }) == "|" and held(), "told shut: the swing back, once")
check(got({ open = true }) == "|" and later(1000) == "|" and later(1000) == OPENS and later(1000) == "|" and H.count("OnTick") == ticks,
    "told open while they swing shut: they swing open after it, and the tick is gone again")
got({ open = false })
later(3000)
check(not held(), "swung shut: not kept")
got({ open = true })
check(got({ open = false }) == "|" and got({ open = true }) == "|" and later(3000) == "|", "shut and open again during one swing: it plays on")
got({ open = false })
later(3000)
got({ open = true })
later(3000)
got({ open = false })
check(got({ open = true }) == "|", "told open as they start to swing shut")
H.advanceMs(5000) -- the game paused: no tick, the clip stands still
check(later(1000) == "|" and later(1000) == OPENS, "paused meanwhile: the swing is waited out in game time")
got({ open = false })
later(3000)
check(got({ open = true, again = true }, n - 1) == "|", "an older \"still open\" arriving after the shut: dropped")
n = n + 1
check(got({ open = true, again = true }) == "SemiTrailerCargo:Opened|", "first heard of as open already: the pose alone")
got({ open = false })
later(3000)
check(got({ open = true, key = 1 }) == "|", "the message is about another trailer that had this id: nothing")
got({ open = true })
later(3000)
H.removeVehicle(tr)
local tr3 = trailer()
H.removeVehicle(tr3)
tr3.id = id
H.addVehicle(tr3)
check(got({ open = false, key = tr3:getKeyId() }) == "|" and #tr3.anims == 0, "loaded anew since it was open here: shut already, no swing")
H.removeVehicle(tr3)
check(held(), "unloaded with the doors open: kept until the next minute")
H.fire("EveryOneMinute")
check(not held(), "... and no longer")
H.addVehicle(tr)
got({ open = true })
later(3000)
check(got({ open = false }) == SHUTS and got({ open = true }) == "|", "told open as they swing shut, and then")
H.removeVehicle(tr)
check(later(3000) == "|" and H.count("OnTick") == ticks, "unloaded while that swing waits: dropped, no error")
H.addVehicle(tr)
got({ open = false })
later(3000)
got({ open = true, vid = 987654 })
check(true, "a trailer this client does not have: no error")

H.section("trailer doors: single-player, both halves")
H.side(false, false)
local realSend = sendClientCommand
sendClientCommand = function(p, module, cmd, args) H.fire("OnClientCommand", module, cmd, p, args) end
wait(3000)
tr.anims = {}
page:setNewContainer(cargo)
wait(500)
page:setNewContainer(floor)
wait(3000)
check(table.concat(tr.anims, ",") == "SemiTrailerCargo:Open,SemiTrailerCargo:Close", "looked in and away: open, shut")

-- split screen, each looks into another trailer
bobHere = true
local theirs = trailer()
theirs.x, theirs.y, tr.anims = tr.x, tr.y, {}
local function swings() return #tr.anims .. " " .. #theirs.anims end -- 1 = open, 2 = shut again
page:setNewContainer(cargo)
page2:setNewContainer(box(theirs))
wait(1000) -- hers is still swinging shut from the look before
check(swings() == "1 1", "two players, two trailers: both open")
page2:setNewContainer(cargo)
wait(3000)
check(swings() == "1 2", "the second one turns to the first one's trailer: his own shuts, hers stays open")
page:setNewContainer(floor)
wait(3000)
check(swings() == "1 2", "she stops: still open for him")
page2:setNewContainer(floor)
wait(3000)
check(swings() == "2 2", "he stops too: shut")
bobHere = false
H.removeVehicle(theirs)

H.fire("OnPlayerDeath", alice)
sendClientCommand = realSend
H.setMultiplier(1)
getOnlinePlayers, getSpecificPlayer, getWorld, ISInventoryPage = realOnline, realSpecific, realWorld, realPage
H.removeVehicle(tr)
H.removeVehicle(tr2)
