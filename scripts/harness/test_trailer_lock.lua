-- shared/TrailerLock.lua, server/TrailerDoors.lua trailerLock and client/TrailerLockUI.lua (issue #27): the Semi trailers'
-- box opens to whoever carries the key of the Semi it was locked behind; who may lock and unlock it, VehicleManager and
-- the sandbox beside it, what a lock ends (looks, transfers, corpses), what the menus show. That the loot window, a
-- crafting panel and the real corpse actions ask these is E2E.
local check = H.check
local T = MinidoracatTesla
local K = T.Keys
local saved = { getOnlinePlayers, getSpecificPlayer, getNumActivePlayers, ISInventoryPage, ISVehicleMenu, corpseStorageCheck,
    ISInventoryTransferAction, ISInventoryPaneContextMenu, ISWorldObjectContextMenu, HaloTextHelper, UIFont, getTexture, Capability }

H.side(false, true)
H.require("MinidoracatTesla/TrailerDoors")
local TL, TD = T.TrailerLock, T.TrailerDoors
Capability = { ManipulateVehicle = "ManipulateVehicle" }

-- inventories: a list of items, an item with a list of its own is a bag
local function container(items, inItem, part)
    local c = { items = {}, inItem = inItem, part = part }
    function c:add(it) self.items[#self.items + 1] = it; it.at = self; return it end
    local function walk(self, fn, arg, out)
        for _, it in ipairs(self.items) do
            if fn(it, arg) then out[#out + 1] = it end
            if it.bag then walk(it.bag, fn, arg, out) end
        end
        return out
    end
    function c:containsEvalArgRecurse(fn, arg) return #walk(self, fn, arg, {}) > 0 end
    function c:getAllEvalArgRecurse(fn, arg)
        local out = walk(self, fn, arg, {})
        return { size = function() return #out end, get = function(_, i) return out[i + 1] end }
    end
    function c:isInside(it)
        local k = self
        while k and k.inItem do
            if k.inItem == it then return true end
            k = k.inItem.at
        end
        return false
    end
    function c:getOutermostContainer()
        local k = self
        while k.inItem and k.inItem.at do k = k.inItem.at end
        return k
    end
    function c:getVehiclePart() return self.part end
    for _, it in ipairs(items or {}) do c:add(it) end
    return c
end
local ids = 0
local function item(ft, keyId)
    ids = ids + 1
    local it, n = {}, ids
    function it:getKeyId() return keyId or -1 end
    function it:getFullType() return ft end
    function it:getID() return n end
    function it:getContainer() return self.at end
    return it
end
local function bag(...)
    local it = item("Base.Bag")
    it.bag = container({ ... }, it)
    return it
end
local function car(script, y, keyId)
    local v = H.vehicle({ script = script, y = y })
    v.keyId = keyId
    function v:getKeyId() return self.keyId end
    return v
end
local semi, semi2 = car("Base.MinidoracatTesla_Semi", 80, 501), car("Base.MinidoracatTesla_Semi", 60, 502)
local tr = car("Base.MinidoracatTesla_SemiTrailerPup", 100, 900)
local md = {}
local part = { getId = function() return "SemiTrailerCargo" end, getVehicle = function() return tr end,
    getArea = function() return "TruckBed" end, getModData = function() return md end }
part.box = container({}, nil, part)
tr.parts.SemiTrailerCargo = part
function tr:getAreaCenter() return { getX = function() return tr.x end, getY = function() return tr.y - 8 end } end
function tr:isInArea(_, p) return math.abs(p:getX() - tr.x) < 1 and math.abs(p:getY() - tr.y + 8) < 1 end
function tr:playPartAnim() end
local online = {}
getOnlinePlayers = function()
    return { size = function() return #online end, get = function(_, i) return online[i + 1] end }
end
local function player(name, num, ...)
    local p = H.player({ name = name, x = tr.x, y = tr.y - 8, num = num })
    p.inv = container({ ... })
    function p:getInventory() return self.inv end
    online[#online + 1] = p
    return p
end
local key = item("Base.CarKey", 501)
local alice, bob = player("alice", 0, key), player("bob", 1)
local id = tr:getId()
-- one command: "deny <reason>" or the state the clients near hear, "locked 501" / "unlocked 501"; nothing: ""
local function ask(p, lock, args)
    local from, out = #H.sent, {}
    H.advanceMs(1000)
    H.fire("OnClientCommand", T.MODULE, "trailerLock", p, args or { vid = id, key = 900, lock = lock })
    for i = from + 1, #H.sent do
        local m = H.sent[i]
        if m.command == "deny" then out[#out + 1] = "deny " .. m.args.reason
        elseif m.command == "trailerLock" and m.player == bob then
            out[#out + 1] = (m.args.locked and "locked " or "unlocked ") .. tostring(m.args.lockKey)
        elseif m.command == "trailerDoors" and m.player == bob then out[#out + 1] = m.args.open and "open" or "shut" end
    end
    return table.concat(out, ", ")
end
local function access(p) return T.ContainerAccess.SemiCargo(tr, part, p) end

H.section("trailer lock: the server")
check(access(alice) and access(bob) and TL.keyId(tr) == nil, "a trailer from before the lock: open to all")
bob.x = bob.x + 3
check(not access(bob), "...from its back only, as before")
bob.x = bob.x - 3
check(ask(alice, true) == "deny TRAILER_HITCH" and not md.locked, "never locked, not hitched: which Semi's key? refused")
tr.towedBy = car("Base.PickUpTruck", 80, 501)
check(ask(alice, true) == "deny TRAILER_HITCH", "hitched to something else: refused")
tr.towedBy = semi
check(ask(bob, true) == "deny TRAILER_NO_KEY", "hitched to a Semi he has no key of: refused")
local sentTx = tr.transmits
check(ask(alice, true) == "locked 501" and md.locked == true and md.lockKey == 501 and tr.transmits == sentTx + 1,
    "hitched, she has that Semi's key: locked to it, sent and saved with the box")
check(access(alice) and not access(bob), "locked: open to her, not there for him")
tr.towedBy = nil
check(access(alice) and not access(bob) and ask(bob, false) == "deny TRAILER_NO_KEY" and md.locked, "unhitched: the same key counts")
for _, c in ipairs({ { "the key in a bag", bag(item("Base.CarKey", 501)) }, { "that Semi's key card", item(K.CARD, 501) },
    { "a phone paired with it", item(K.PHONE_KEY, 501) }, { "another car's key", item("Base.CarKey", 77), true } }) do
    bob.inv = container({ c[2] })
    check(access(bob) == not c[3], "...he carries " .. c[1] .. (c[3] and ": not his" or ": open to him too"))
end
local phone = item(K.PHONE_KEY, 777)
bob.inv = container({ phone })
T.Store.get("phones")[tostring(phone:getID())] = { 501, 777 }
check(access(bob), "...a phone paired with it, and with another car after: open to him too")
T.Store.get("phones")[tostring(phone:getID())] = nil
bob.inv = container()
check(ask(alice, true) == "locked 501" and tr.transmits == sentTx + 1, "locked again: nothing changes, her clients hear the state")
check(ask(alice, false) == "unlocked 501" and md.locked == nil and access(bob), "unlocked: open to all again")
check(ask(bob, true) == "deny TRAILER_NO_KEY" and ask(alice, true) == "locked 501", "not hitched: only the old key locks it again")
tr.towedBy = semi2
alice.inv:add(item("Base.CarKey", 502))
check(ask(alice, true) == "locked 501", "locked and behind another Semi she has the key of: the lock keeps its key")
ask(alice, false)
check(ask(alice, true) == "locked 502", "...unlocked first: it takes that one's")
table.remove(alice.inv.items)
check(not access(alice) and ask(alice, false) == "deny TRAILER_NO_KEY", "...and the first one's opens it no more")
md.lockKey = 501
tr.towedBy = nil

for _, c in ipairs({
    { "3 squares off", "deny TOO_FAR", function() alice.x = alice.x + 3 end, function() alice.x = alice.x - 3 end },
    { "in a car", "deny TOO_FAR", function() alice.vehicle = semi end, function() alice.vehicle = nil end },
    { "on another floor", "deny TOO_FAR", function() alice.z = 1 end, function() alice.z = 0 end },
    { "the trailer rolling", "deny TOO_FAR", function() tr.speed = 9 end, function() tr.speed = 0 end },
    { "the id is another car's by now", "", function() tr.keyId = 901 end, function() tr.keyId = 900 end },
    { "no trailer", "", function() tr.script = "Base.MinidoracatTesla_ModelY" end,
        function() tr.script = "Base.MinidoracatTesla_SemiTrailerPup" end },
}) do
    c[3]()
    local got = ask(alice, false)
    c[4]()
    check(got == c[2] and md.locked, "refused: " .. c[1])
end
check(ask(alice, nil, {}) == "" and ask(alice, nil, { vid = "7", key = 900 }) == "" and md.locked, "no id, a bad one: nothing")

bob._admin, bob.primary = true, true
local realAdmin = T.isAdmin
T.isAdmin = function(p) return p._admin end
check(not access(bob) and ask(bob, false) == "unlocked 501", "an admin without the key: unlocks it, does not get in while it is locked")
check(ask(bob, true) == "deny TRAILER_NO_KEY", "...and cannot lock it")
T.isAdmin, bob._admin = realAdmin, false

local realVM = MinidoracatVehicleManagerAPI
local verdict
MinidoracatVehicleManagerAPI = { canUse = function(p, _, code) return verdict[1] and code == "CARGO", verdict[2] end }
verdict = { true, "UNCLAIMED" }
check(ask(alice, true) == "locked 501", "VehicleManager, no owner on record: locks as without it")
verdict = { true, "OWNER" }
check(not access(bob) and access(alice), "claimed after it was locked: the key counts still")
check(ask(alice, false) == "unlocked 501" and access(bob), "...until unlocked once: then VehicleManager alone")
check(ask(alice, true) == "deny TRAILER_VM", "claimed: no lock is put on")
verdict = { false, "NOT_AUTHORIZED" }
check(ask(alice, true) == "deny TRAILER_VM", "...by someone it refuses either")
MinidoracatVehicleManagerAPI = realVM

H.section("trailer lock: the doors and the corpse actions")
local seq = 0
local function look(p, vid)
    local from = #H.sent
    seq = seq + 1
    H.advanceMs(1000)
    H.fire("OnClientCommand", T.MODULE, "trailerDoors", p, { vid = vid, key = vid and 900, seq = seq })
    return #H.sent > from
end
look(bob, id)
check(TD.open[id] == tr, "unlocked: he looks in, the doors open")
check(ask(alice, true) == "shut, locked 501" and TD.open[id] == nil, "locked while he looks: they shut at once")
check(not look(bob, id) and TD.open[id] == nil and look(alice, id) and TD.open[id] == tr, "...they stay shut for him, open for her")
check(ask(alice, true) == "locked 501" and TD.open[id] == tr, "...and stay open while she looks")
look(alice, nil)
local inBox = item("Base.CorpseMale")
part.box:add(inBox)
local elsewhere = container({ item("Base.Generator") })
for _, c in ipairs({ { ISGrabCorpseItem, "a corpse out" }, { ISEquipHeavyItem, "a generator out" }, { ISDropCorpseIntoContainer, "a corpse in" } }) do
    local function run(p, it)
        local a = { character = p, item = it, targetContainer = it.at }
        return c[1].complete(a) == true and a.done == true
    end
    check(not run(bob, inBox) and run(alice, inBox) and run(bob, elsewhere.items[1]),
        c[2] .. ": refused before anything moves; with the key, or another box, vanilla's")
    check(c[1].isValid({ character = bob, item = inBox, targetContainer = part.box }) == false, "...on his client too")
end
SandboxVars.VehicleEasyUse = true
check(access(bob) and ask(alice, false) == "" and md.locked, "the sandbox's easy vehicle use: no lock, and none to work")
SandboxVars.VehicleEasyUse = false
check(not access(bob), "...off again: locked as it was")
H.side(false, false)
check(access(bob), "single player, a save from a server: open")
H.side(false, true)

H.section("trailer lock: the client")
H.side(true, false)
for _, m in ipairs({ "TimedActions/ISInventoryTransferAction", "BodyDragging/corpseStorageCheck", "Vehicles/ISUI/ISVehicleMenu",
    "ISUI/ISInventoryPage", "ISUI/ISWorldObjectContextMenu" }) do H.stub(m) end
local refreshed, halo, asked = 0, {}, 0
ISInventoryPage = { dirtyUI = function() refreshed = refreshed + 1 end }
ISInventoryTransferAction = { isValid = function() asked = asked + 1; return true end }
ISVehicleMenu = { FillMenuOutsideVehicle = function() end, doTowingMenu = function(_, _, menu) menu:addSlice("vanilla") end }
corpseStorageCheck = { canPlayerAccessContainer = function() return true end, getContainerToolTip = function() return "vanilla" end }
ISInventoryPaneContextMenu = { addToolTip = function() return {} end }
ISWorldObjectContextMenu = { addToolTip = function() return {} end }
HaloTextHelper = { addBadText = function(p, s) halo[#halo + 1] = p.name .. " " .. s end, addGoodText = function(p, s) halo[#halo + 1] = p.name .. " " .. s end }
getSpecificPlayer = function(n) return n == 0 and alice or n == 1 and bob or nil end
getNumActivePlayers = function() return 2 end
getTexture = function(p) return p end
UIFont = UIFont or {}
H.require("MinidoracatTesla/TrailerLockUI")
local UI = T.TrailerLockUI

local floor, deep = container(), bag(item("Base.Nails"))
part.box:add(bag(deep))
local function transfer(p, it, src, dest, more)
    return ISInventoryTransferAction.isValid({ character = p, item = it, srcContainer = src, destContainer = dest,
        queueList = more or { { items = { it } } } })
end
local nails, his = deep.bag.items[1], bob.inv:add(item("Base.Apple"))
check(not transfer(bob, inBox, part.box, bob.inv) and not transfer(bob, his, bob.inv, part.box), "locked: he moves nothing out of the box or into it")
check(not transfer(bob, nails, deep.bag, bob.inv) and not transfer(bob, his, bob.inv, deep.bag), "...nor with a bag in a bag in it")
check(transfer(bob, his, bob.inv, floor) and transfer(alice, inBox, part.box, alice.inv) and transfer(alice, nails, deep.bag, alice.inv),
    "...any other boxes, and she with the key: vanilla's answer")
part.box.items, asked = {}, 0
check(not transfer(bob, inBox, part.box, bob.inv) and asked == 0, "...the item through already: the rest of his queue ends too")
halo = {}
check(not transfer(alice, key, alice.inv, part.box) and #halo == 1 and halo[1]:find("TRAILER_LAST_KEY", 1, true), "her only key into the box: refused, and why")
check(transfer(alice, key, alice.inv, floor), "...onto the floor: fine")
local apple = alice.inv:add(item("Base.Apple"))
check(transfer(alice, apple, alice.inv, part.box), "...anything else into the box: fine")
local card = alice.inv:add(item(K.CARD, 501))
check(transfer(alice, key, alice.inv, part.box), "she has the card as well: the key may go in")
check(not transfer(alice, key, alice.inv, part.box, { { items = { apple } }, { items = { key, card } } }), "...both in one queue: refused")
alice.inv = container()
local pack = alice.inv:add(bag(key, bag(card)))
check(not transfer(alice, pack, alice.inv, part.box), "...both in the bag she puts in: refused")
check(transfer(alice, item("Base.Nails"), floor, part.box), "something off the floor: fine")
md.locked = nil
check(transfer(alice, pack, alice.inv, part.box) and transfer(bob, his, bob.inv, part.box), "unlocked: anything goes")

local function menus(p, num)
    local out = {}
    ISVehicleMenu.FillMenuOutsideVehicle(num, { addOption = function(_, text, a, fn, v, lock)
        out.opt = { text = text, fn = fn, run = function() fn(a, v, lock) end }
        return out.opt
    end }, tr, false)
    ISVehicleMenu.doTowingMenu(p, tr, { addSlice = function(_, text, _, fn, a, v, lock)
        out.n = (out.n or 0) + 1
        out.slice = { text = text, fn = fn, run = function() fn(a, v, lock) end }
    end })
    return out
end
-- both menus: the same text key, live or grey, and the reason; what a click asks the server
local function shows(p, num, text, why, lock)
    local m, from = menus(p, num), #H.clientSent
    if not text then return m.opt == nil and m.n == 1 end
    local grey = lock == nil or why ~= nil
    local ok = m.opt and m.opt.text:find(text, 1, true) and m.slice.text:find(text, 1, true) and (m.opt.notAvailable == true) == grey
        and (m.slice.fn == nil) == grey
    if why then ok = ok and m.opt.toolTip.description:find(why, 1, true) and m.slice.text:find(why, 1, true) end
    if ok and not grey then
        m.opt.run(); m.slice.run()
        for i = from + 1, from + 2 do
            local a = H.clientSent[i]
            ok = ok and a.command == "trailerLock" and a.player == p and a.args.vid == id and a.args.key == 900 and a.args.lock == lock
        end
    end
    return ok and true or false
end
check(shows(alice, 0, "TrailerLock", nil, true), "unlocked, she has the key it had: Lock")
check(shows(bob, 1, "TrailerLock", "TRAILER_NO_KEY", true), "...he has none: grey, and why")
md.lockKey = nil
check(shows(alice, 0, "TrailerLock", "TRAILER_HITCH", true), "never locked, not hitched: grey, and why")
md.lockKey, md.locked = 501, true
check(shows(alice, 0, "TrailerUnlock", nil, false), "locked, with the key: Unlock")
check(shows(bob, 1, "TrailerUnlock", "TRAILER_NO_KEY", false), "...without: grey, so he sees that it is locked")
bob._admin = true
check(shows(bob, 1, "TrailerUnlockAdmin", nil, false), "...an admin: his own Unlock")
bob._admin = false
MinidoracatVehicleManagerAPI = { canUse = function() return true, "OWNER" end }
check(shows(alice, 0, "TrailerUnlock", nil, false), "locked and claimed since: Unlock")
md.locked = nil
check(shows(alice, 0, "TRAILER_VM", nil, nil), "claimed, not locked: one grey line, VehicleManager's")
MinidoracatVehicleManagerAPI = realVM
alice.x = alice.x + 3
check(shows(alice, 0, nil), "not at the back: nothing")
alice.x = alice.x - 3
SandboxVars.VehicleEasyUse = true
check(shows(alice, 0, nil), "easy vehicle use: nothing")
SandboxVars.VehicleEasyUse = false

halo = {}
local function told(a) H.fire("OnServerCommand", T.MODULE, "trailerLock", a) end
told({ vid = id, key = 900, locked = true, lockKey = 501, by = alice.oid })
check(md.locked and md.lockKey == 501 and refreshed == 1 and #halo == 1 and halo[1]:find("alice", 1, true) and halo[1]:find("App_Locked", 1, true),
    "locked by her: the box says so here before its own data comes, every window lists anew, she alone is told")
check(corpseStorageCheck.canPlayerAccessContainer(1, part.box) == false and corpseStorageCheck.canPlayerAccessContainer(0, part.box)
    and corpseStorageCheck.canPlayerAccessContainer(1, floor), "the corpse menus: grey for him on this box alone")
check(corpseStorageCheck.getContainerToolTip(1, part.box).description:find("TRAILER_NO_KEY", 1, true)
    and corpseStorageCheck.getContainerToolTip(0, part.box) == "vanilla", "...and why")
told({ vid = id, key = 900, lockKey = 501, by = 12345 })
check(not md.locked and refreshed == 2 and #halo == 1, "unlocked by someone else: windows only")
told({ vid = id, key = 5, locked = true, lockKey = 1, by = 1 })
told({ vid = 98765, key = 5, locked = true, lockKey = 1, by = 1 })
check(not md.locked and refreshed == 2, "another car's by now, or not loaded here: nothing")

-- one click a second for a minute through the server's dispatch: none dropped, twice as many to spare
local CR = T.CommandRate
local dropped, from, reached, times = CR.dropped.trailerLock or 0, #H.clientSent, 0, {}
for i = 1, 60 do
    menus(alice, 0).opt.run()
    H.advanceMs(1000)
    times[i] = i * 1000
    local got
    got, from = H.serve(from)
    reached = reached + (got.trailerLock or 0)
end
check(reached == 60 and (CR.dropped.trailerLock or 0) == dropped and H.busiest(times, CR.LIMITS.trailerLock.ms) * 2 <= CR.LIMITS.trailerLock.max,
    "a click a second for a minute: all reach the server")

for _, v in ipairs({ semi, semi2, tr }) do H.removeVehicle(v) end
getOnlinePlayers, getSpecificPlayer, getNumActivePlayers, ISInventoryPage, ISVehicleMenu, corpseStorageCheck, ISInventoryTransferAction,
    ISInventoryPaneContextMenu, ISWorldObjectContextMenu, HaloTextHelper, UIFont, getTexture, Capability = table.unpack(saved, 1, 13)
H.side(false, true)
