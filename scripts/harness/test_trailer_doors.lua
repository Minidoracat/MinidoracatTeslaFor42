-- The Semi trailers' rear doors (server TrailerDoors.lua, client TrailerDoorView.lua, issue #27): open while anyone
-- looks into the box, shut after the last one stops; who may open them; who is dropped without a word. That the loot
-- window's own functions and event say every change, and that the doors move, is E2E.
local check = H.check
local T = MinidoracatTesla
local realOnline, realSpecific, realPlayer, realPage = getOnlinePlayers, getSpecificPlayer, getPlayer, ISInventoryPage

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
    v.anims, v.sounds = {}, {}
    v.parts.SemiTrailerCargo = { getId = function() return "SemiTrailerCargo" end, getVehicle = function() return v end,
        getArea = function() return "TruckBed" end }
    function v:getAreaCenter(area)
        return area == "TruckBed" and { getX = function() return self.x end, getY = function() return self.y - 8 end } or nil
    end
    function v:playPartAnim(part, anim) self.anims[#self.anims + 1] = part:getId() .. ":" .. anim end
    function v:playPartSound(_, _, anim) self.sounds[#self.sounds + 1] = anim end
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
local function send(p, vid, open)
    local from = #H.sent
    H.advanceMs(1000)
    H.fire("OnClientCommand", T.MODULE, "trailerDoors", p, { vid = vid, open = open })
    return told(from)
end
local function minute()
    local from = #H.sent
    H.fire("EveryOneMinute")
    return told(from)
end
local id = tr:getId()
check(send(alice, id, true) == "alice open, bob open", "the first look: every client near is told, one 200 tiles away is not")
check(send(bob, id, true) == "bob again", "a second one looks: nothing swings, only his client hears they are open")
check(send(alice, id, false) == "", "the first one stops, the second still looks: they stay open")
check(minute() == "alice again, bob again", "each game minute: told again that they are open")
check(send(bob, id, false) == "alice shut, bob shut", "the last one stops: shut")
check(send(bob, id, false) == "" and minute() == "", "a second stop, and a minute with none open: nothing sent")

for _, c in ipairs({
    { "driving", function() tr.speed = 30 end, function() tr.speed = 0 end },
    { "the player far from the back", function() alice.y = alice.y - 4 end, function() alice.y = alice.y + 4 end },
    { "the player in a car", function() alice.vehicle = H.vehicle() end, function() alice.vehicle = nil end },
    { "the player on another floor", function() alice.z = 1 end, function() alice.z = 0 end },
    { "the player dead", function() alice.dead = true end, function() alice.dead = nil end },
}) do
    c[2]()
    local got = send(alice, id, true)
    c[3]()
    check(got == "" and TD.open[id] == nil, "refused: " .. c[1])
end
check(send(alice, H.vehicle({ x = tr.x, y = tr.y }):getId(), true) == "" and send(alice, 987654, true) == ""
    and send(alice, "7", true) == "" and send(alice, nil, true) == "", "a car, an id no car has, a string, none: nothing")
local asked
MinidoracatVehicleManagerAPI = { canUse = function(_, _, code, o) asked = code .. tostring(o.query); return false, "NOT_OWNER" end }
check(send(alice, id, true) == "" and asked == "CARGOtrue", "VehicleManager refuses CARGO: they stay shut, asked without a record")
MinidoracatVehicleManagerAPI = { canUse = function() return true, "UNCLAIMED" end }
check(send(alice, id, true) == "alice open, bob open", "VehicleManager, a trailer with no owner: open")
MinidoracatVehicleManagerAPI = nil

-- gone without a word: dropped at the next minute
local realById = getPlayerByOnlineID
getPlayerByOnlineID = function(oid) if oid ~= alice.oid then return realById(oid) end end
check(minute() == "alice shut, bob shut", "the only viewer disconnected: shut at the next minute")
getPlayerByOnlineID = realById
send(alice, id, true)
tr.y = tr.y + 20
check(minute() == "alice shut, bob shut", "the trailer was driven away from its viewer: shut at the next minute")
tr.y = tr.y - 20
send(alice, id, true)
H.removeVehicle(tr)
check(minute() == "" and TD.open[id] == nil, "the trailer unloaded: forgotten, nothing sent")
H.addVehicle(tr)
send(alice, id, true)
H.removeVehicle(tr)
local other = trailer("Base.MinidoracatTesla_SemiTrailerContainer")
H.removeVehicle(other)
other.id, other.x, other.y = id, tr.x, tr.y
H.addVehicle(other)
check(send(bob, id, true) == "alice open, bob open", "the id is another trailer's now: its doors open, not taken for open")
send(bob, id, false)
H.removeVehicle(other)
H.addVehicle(tr)

H.section("trailer doors: the client")
H.side(true, false)
H.stub("ISUI/ISInventoryPage")
ISInventoryPage = { playContainerOpenSound = function() return "open" end, playContainerCloseSound = function() return "close" end,
    setNewContainer = function(self, c) self.inventoryPane.inventory = c end }
H.require("MinidoracatTesla/TrailerDoorView")
local DV = T.TrailerDoorView
getSpecificPlayer = function(n) return n == 0 and alice or nil end
getPlayer = function() return alice end
local ticks = H.count("OnTick")
local function box(v)
    local c = {}
    function c:getVehiclePart() return v and v.parts.SemiTrailerCargo or nil end
    function c:getOutermostContainer() return self.outer or self end
    return c
end
local cargo, floor, bag = box(tr), box(nil), box(nil)
bag.outer = cargo
local page = setmetatable({ player = 0, isCollapsed = false, shown = true, inventoryPane = { inventory = floor } },
    { __index = ISInventoryPage })
function page:isReallyVisible() return self.shown end
-- what the server is asked after `ms` of ticks
local function wait(ms)
    local from, out = #H.clientSent, {}
    for _ = 1, math.ceil(ms / 50) do H.advanceMs(50); H.fire("OnTick") end
    for i = from + 1, #H.clientSent do
        local m = H.clientSent[i]
        if m.command == "trailerDoors" then out[#out + 1] = (m.args.open and "open " or "shut ") .. m.args.vid end
    end
    return table.concat(out, ", ")
end
local OPEN, SHUT = "open " .. id, "shut " .. id
page:setNewContainer(cargo)
check(H.count("OnTick") == ticks + 1 and wait(300) == "" and wait(200) == OPEN and H.count("OnTick") == ticks,
    "the box picked: asked 0.4 s later, and the tick is gone again")
page:setNewContainer(bag)
check(wait(4000) == "", "a bag inside the box: still looking")
page:setNewContainer(floor)
wait(1000)
page:setNewContainer(cargo)
check(wait(4000) == "", "away for a second and back: nothing")
page.shown = false
page:playContainerCloseSound(cargo)
check(wait(2400) == "" and wait(200) == SHUT, "the window closed: told 2.5 s later")
page.shown = true
page:playContainerOpenSound(cargo)
wait(200)
page:setNewContainer(floor)
check(wait(4000) == "" and H.count("OnTick") == ticks, "passed by in 0.2 s: nothing, no tick left")
page.inventoryPane.inventory = cargo
H.fire("OnRefreshInventoryWindowContainers", page, "begin")
check(wait(1000) == "", "the list being built: not looked at yet")
H.fire("OnRefreshInventoryWindowContainers", page, "end")
check(wait(500) == OPEN, "the list built anew with the box in it: asked")
tr.speed = 20
page:setNewContainer(floor)
check(wait(100) == SHUT, "driven off: told at once")
tr.speed = 0
page.isCollapsed = true
page:setNewContainer(cargo)
check(wait(1000) == "", "the window collapsed to its title bar: not looking")
page.isCollapsed, page.onCharacter = false, true
page:setNewContainer(cargo)
check(wait(1000) == "", "the player's own window: not looking")
page.onCharacter = nil
page:setNewContainer(cargo)
wait(500)
local tr2 = trailer("Base.MinidoracatTesla_SemiTrailerPup")
page:setNewContainer(box(tr2))
check(wait(500) == SHUT .. ", open " .. tr2:getId(), "another trailer's box: the first shut, the second open")

local function got(args)
    tr.anims, tr.sounds = {}, {}
    args.vid = id
    H.fire("OnServerCommand", T.MODULE, "trailerDoors", args)
    return table.concat(tr.anims, ",") .. "|" .. table.concat(tr.sounds, ",")
end
check(got({ open = false }) == "|", "told shut, never shown open here: no swing")
check(got({ open = true }) == "SemiTrailerCargo:Open|Open", "told open: the swing and its sound")
check(got({ open = true, again = true }) == "|", "told again during the swing: it plays on")
H.advanceMs(DV.SWING_MS)
check(got({ open = true, again = true }) == "SemiTrailerCargo:Opened|", "told again later: the open pose, no sound")
check(got({ open = false }) == "SemiTrailerCargo:Close|Close" and got({ open = false }) == "|", "told shut: the swing back, once")
check(got({ open = true, again = true }) == "SemiTrailerCargo:Opened|", "first heard of as open already: the pose alone")
H.fire("OnServerCommand", T.MODULE, "trailerDoors", { vid = tr2:getId(), open = false })
page:setNewContainer(page.inventoryPane.inventory)
check(wait(500) == "open " .. tr2:getId(), "shut by the server with the player still looking: the next look asks again")
H.fire("OnServerCommand", T.MODULE, "trailerDoors", { vid = 987654, open = true })
check(true, "a trailer this client does not have: no error")

H.section("trailer doors: single-player, both halves")
H.side(false, false)
local realSend = sendClientCommand
sendClientCommand = function(p, module, cmd, args) H.fire("OnClientCommand", module, cmd, p, args) end
page:setNewContainer(floor)
wait(3000)
tr.anims = {}
page:setNewContainer(cargo)
wait(500)
page:setNewContainer(floor)
wait(3000)
check(table.concat(tr.anims, ",") == "SemiTrailerCargo:Open,SemiTrailerCargo:Close", "looked in and away: open, shut")

DV.look = function() end -- the fridge tests fire the same event with window fakes of their own
sendClientCommand = realSend
getOnlinePlayers, getSpecificPlayer, getPlayer, ISInventoryPage = realOnline, realSpecific, realPlayer, realPage
H.removeVehicle(tr)
H.removeVehicle(tr2)
