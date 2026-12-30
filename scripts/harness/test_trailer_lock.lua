-- shared/TrailerLock.lua, server/TrailerDoors.lua trailerLock and client/TrailerLockUI.lua (issue #27): the Semi trailers'
-- box opens to whoever carries the key of the Semi it was locked behind; who may lock and unlock it, VehicleManager and
-- the sandbox beside it, what a lock ends (looks, transfers, corpses), what the menus show. That the loot window, a
-- crafting panel and the real corpse actions ask these is E2E.
local check = H.check
local T = MinidoracatTesla
local K = T.Keys
local saved = { getOnlinePlayers, getSpecificPlayer, getNumActivePlayers, ISInventoryPage, ISVehicleMenu, corpseStorageCheck,
    ISInventoryTransferAction, ISInventoryPaneContextMenu, ISWorldObjectContextMenu, HaloTextHelper, UIFont, getTexture, Capability,
    LuaTableUtil, getPlayerLoot, getTextManager }

H.side(false, true)
H.require("MinidoracatTesla/TrailerDoors")
local TL, TD = T.TrailerLock, T.TrailerDoors
Capability = { ManipulateVehicle = "ManipulateVehicle" }

-- inventories: a list of items, an item with a list of its own is a bag
local scans, asks = 0, 0 -- every fitting key listed; one looked for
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
    function c:containsEvalArgRecurse(fn, arg)
        asks = asks + 1
        return #walk(self, fn, arg, {}) > 0
    end
    function c:getAllEvalArgRecurse(fn, arg)
        scans = scans + 1
        local out = walk(self, fn, arg, {})
        return { size = function() return #out end, get = function(_, i) return out[i + 1] end, contains = function(_, it)
            for _, o in ipairs(out) do if o == it then return true end end
            return false
        end }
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
    function it:IsInventoryContainer() return self.bag ~= nil end
    function it:getInventory() return self.bag end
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
local n = md.lockSeq
check(n and H.sent[#H.sent].args.lockSeq == n, "...numbered, the clients hear the number the box keeps")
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
local realPT = MinidoracatPackThrow
for _, c in ipairs({ { "key", item("Base.CarKey", 501), true }, { "key card", item(K.CARD, 501) }, { "paired phone", item(K.PHONE_KEY, 501) } }) do
    local capsule = bag(c[2])
    bob.inv = container({ capsule })
    MinidoracatPackThrow = { inCapsule = function(it) return it.at == capsule.bag end }
    check(access(bob) == not c[3], "...Pack & Throw, that Semi's " .. c[1] .. " in a capsule's cargo: " .. (c[3] and "not his" or "counts, as for a car"))
    bob.inv:add(item("Base.CarKey", 501))
    check(access(bob), "...and a key of his own beside it: open to him")
    MinidoracatPackThrow = realPT
end
bob.inv = container()
check(ask(alice, true) == "locked 501" and tr.transmits == sentTx + 1, "locked again: nothing changes, her clients hear the state")
check(md.lockSeq == n and H.sent[#H.sent].args.lockSeq == n, "...by the same number")
check(ask(alice, false) == "unlocked 501" and md.locked == nil and access(bob), "unlocked: open to all again")
md.lockSeq = 9e15
ask(alice, true)
check(md.lockSeq == 9e15 + 1 and ask(alice, false) == "unlocked 501" and md.lockSeq == 9e15 + 2, "...each change numbered higher, the server's clock set back or not")
md.lockSeq = nil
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
for _, c in ipairs({ { ISGrabCorpseItem, "a corpse out" }, { ISEquipHeavyItem, "a generator out" }, { ISDropCorpseIntoContainer, "a corpse in" },
    { ISItemSlotAddAction, "into a crafting station's slot" } }) do
    local function run(p, it)
        local a = { character = p, item = it, targetContainer = it.at }
        return c[1].complete(a) == true and a.done == true
    end
    check(not run(bob, inBox) and run(alice, inBox) and run(bob, elsewhere.items[1]),
        c[2] .. ": refused before anything moves; with the key, or another box, vanilla's")
    check(c[1].isValid({ character = bob, item = inBox, targetContainer = part.box }) == false, "...on his client too")
    local written = 0
    MinidoracatVehicleManagerAPI = { canUse = function(p, _, _, how)
        if not how.query then written = written + 1 end
        return p == alice, p == alice and "ADMIN" or "NOT_AUTHORIZED"
    end }
    bob.inv, bob.num = container({ item("Base.CarKey", 501) }), 0 -- a screen's second player it never writes down
    check(c[1].isValid({ character = bob, item = inBox, targetContainer = part.box }) == false and written == 0 and not run(bob, inBox) and written == 1
        and run(alice, inBox) and written == 2, "...claimed since: the key without VehicleManager's CARGO is not enough; it writes the deeds down, not the looks")
    MinidoracatVehicleManagerAPI, bob.inv, bob.num = realVM, container(), 1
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
local refreshed, halo = 0, {}
ISInventoryPage = { dirtyUI = function() refreshed = refreshed + 1 end }
-- vanilla's own refusals: no container (a menu whose item is gone), other boxes than the first's
ISInventoryTransferAction = {
    isValid = function(self) return self.item ~= nil and self.srcContainer ~= nil and self.destContainer ~= nil end,
    canMergeAction = function(self, action) return action.srcContainer == self.srcContainer and action.destContainer == self.destContainer end,
    -- vanilla's too (:712-744): from the front of the queue, up to the first it may not take
    checkQueueList = function(self)
        while self.queue[1] and self:canMergeAction(self.queue[1]) do self.list[#self.list + 1] = table.remove(self.queue, 1).item end
    end,
}
ISVehicleMenu = { FillMenuOutsideVehicle = function() end, doTowingMenu = function(_, _, menu) menu:addSlice("vanilla") end }
LuaTableUtil = { insertUnique = function(_, list, c) list[#list + 1] = c; return list end }
local insertUnique = LuaTableUtil.insertUnique
corpseStorageCheck = { canPlayerAccessContainer = function() return true end, getContainerToolTip = function() return "vanilla" end,
    doContextGrabCorpsesFromContainers = function(_, menu, boxes)
        for _, c in ipairs(boxes) do LuaTableUtil:insertUnique(menu, c) end
        if boxes.fail then error("vanilla's") end
    end }
local pages = {}
getPlayerLoot = function(n) return pages[n] end
ISInventoryPaneContextMenu = { addToolTip = function() return {} end }
ISWorldObjectContextMenu = { addToolTip = function() return {} end }
HaloTextHelper = { addBadText = function(p, s) halo[#halo + 1] = p.name .. " " .. s end, addGoodText = function(p, s) halo[#halo + 1] = p.name .. " " .. s end }
getSpecificPlayer = function(n) return n == 0 and alice or n == 1 and bob or nil end
getNumActivePlayers = function() return 2 end
getTexture = function(p) return p end
UIFont = { Medium = "Medium" }
getTextManager = function() return { MeasureStringX = function(_, _, s) return #s * 10 end } end
H.require("MinidoracatTesla/TrailerLockUI")
local UI = T.TrailerLockUI

local floor, deep = container(), bag(item("Base.Nails"))
part.box:add(bag(deep))
local function transfer(p, it, src, dest)
    return ISInventoryTransferAction.isValid({ character = p, item = it, srcContainer = src, destContainer = dest })
end
-- what a running transfer takes over from the queue behind it, to the server without isValid
local function takes(p, src, dest, ...)
    local run = setmetatable({ character = p, srcContainer = src, destContainer = dest, list = {}, queue = {} }, { __index = ISInventoryTransferAction })
    for i, it in ipairs({ ... }) do run.queue[i] = { character = p, item = it, srcContainer = src, destContainer = dest } end
    run:checkQueueList()
    return #run.list
end
local nails, his = deep.bag.items[1], bob.inv:add(item("Base.Apple"))
check(not transfer(bob, inBox, part.box, bob.inv) and not transfer(bob, his, bob.inv, part.box), "locked: he moves nothing out of the box or into it")
check(not transfer(bob, nails, deep.bag, bob.inv) and not transfer(bob, his, bob.inv, deep.bag), "...nor with a bag in a bag in it")
check(transfer(bob, his, bob.inv, floor) and transfer(alice, inBox, part.box, alice.inv) and transfer(alice, nails, deep.bag, alice.inv),
    "...any other boxes, and she with the key: vanilla's answer")
check(takes(bob, part.box, bob.inv, inBox) == 0 and takes(bob, bob.inv, part.box, his) == 0 and takes(bob, bob.inv, floor, his, his) == 2
    and takes(alice, part.box, alice.inv, inBox, inBox) == 2, "...nor does a running one take more along; she and other boxes: vanilla's")
asks = 0
check(takes(alice, part.box, alice.inv, inBox, inBox, inBox, inBox) == 4 and asks == 1, "...her key looked for once, however many go along")
halo = {}
check(not transfer(alice, key, nil, part.box) and not transfer(alice, key, alice.inv, nil) and not transfer(alice, nil, alice.inv, part.box) and #halo == 0,
    "the item or a container gone: vanilla's no, no error and no word")
halo = {}
check(not transfer(alice, key, alice.inv, part.box) and #halo == 1 and halo[1]:find("TRAILER_LAST_KEY", 1, true), "her only key into the box: refused, and why")
check(transfer(alice, key, alice.inv, floor), "...onto the floor: fine")
local apple = alice.inv:add(item("Base.Apple"))
scans, asks = 0, 0
check(transfer(alice, apple, alice.inv, part.box) and scans == 0 and asks == 1, "...anything else into the box: fine, one look for her key, her others not listed")
check(transfer(alice, bag(item("Base.Nails")), alice.inv, part.box) and scans == 1, "...a bag without a key: that bag only")
local card = alice.inv:add(item(K.CARD, 501))
check(transfer(alice, key, alice.inv, part.box), "she has the card as well: the key may go in")
local other = item(K.CARD, 77)
local function queued() return takes(alice, alice.inv, part.box, apple, key, card), takes(alice, alice.inv, part.box, apple, other, key),
    takes(alice, alice.inv, part.box, bag(card)), takes(alice, alice.inv, floor, apple, key, bag(card)) end
local function each(what)
    local two, foreign, bagged, down = queued()
    check(two == 1 and foreign == 1 and bagged == 0 and down == 3, what)
end
each("...both in one queue, or in a bag: each by itself, so the last is asked about; onto the floor as vanilla")
md.locked = nil
each("...the box still unlocked too: it may be locked before their turn")
md.locked = true
table.remove(alice.inv.items, 1)
part.box:add(key)
halo = {}
check(transfer(alice, key, alice.inv, part.box) and #halo == 0 and not transfer(alice, card, alice.inv, part.box) and #halo == 1,
    "...the key through: no word on it, the card refused")
table.remove(part.box.items)
alice.inv = container()
local pack = alice.inv:add(bag(key, bag(card)))
check(not transfer(alice, pack, alice.inv, part.box), "...both in the bag she puts in: refused")
local deepest = card
for _ = 1, 20 do deepest = bag(deepest) end
alice.inv = container({ deepest })
check(not transfer(alice, deepest, alice.inv, part.box), "...20 bags deep too")
local lone, capsule = item(K.CARD, 501), bag(item("Base.CarKey", 501))
alice.inv = container({ lone, capsule })
MinidoracatPackThrow = { inCapsule = function(it) return it.at == capsule.bag end }
check(not transfer(alice, lone, alice.inv, part.box), "...Pack & Throw, a key in a capsule's cargo is no spare: her only card refused")
capsule.bag:add(table.remove(alice.inv.items, 1))
check(not transfer(alice, capsule, alice.inv, part.box), "...that card in the cargo: the capsule refused")
MinidoracatPackThrow = realPT
alice.inv = container({ pack })
check(transfer(alice, bag(item("Base.CarKey", 501)), floor, part.box), "...a bag with another of its keys off the floor: fine")
check(transfer(alice, item("Base.Nails"), floor, part.box), "something off the floor: fine")
md.locked = nil
check(transfer(alice, pack, alice.inv, part.box) and transfer(bob, his, bob.inv, part.box), "unlocked: anything goes")

local function menus(p, num)
    local out = {}
    ISVehicleMenu.FillMenuOutsideVehicle(num, { addOption = function(_, text, a, fn, v, lock)
        out.opt = { text = text, fn = fn, run = function() fn(a, v, lock) end }
        return out.opt
    end }, tr, false)
    ISVehicleMenu.doTowingMenu(p, tr, { addSlice = function(_, text, icon, fn, a, v, lock)
        out.n = (out.n or 0) + 1
        for line in (text .. "\n"):gmatch("(.-)\n") do
            if getTextManager():MeasureStringX(UIFont.Medium, line) > 220 then out.wide = line end
        end
        out.slice = { text = (text:gsub("\n", "")), icon = icon, fn = fn, run = function() fn(a, v, lock) end }
    end })
    return out
end
-- both menus: the same text key, live or grey, and the reason; what a click asks the server
local function shows(p, num, text, why, lock)
    local m, from = menus(p, num), #H.clientSent
    if not text then return m.opt == nil and m.n == 1 end
    local grey = lock == nil or why ~= nil
    local ok = m.wide == nil and m.opt and m.opt.text:find(text, 1, true) and m.slice.text:find(text, 1, true) and (m.opt.notAvailable == true) == grey
        and (m.slice.fn == nil) == grey and (m.slice.icon:find("_off", 1, true) ~= nil) == grey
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
bob._admin, bob.num = true, 0
check(shows(bob, 1, "TrailerUnlockAdmin", nil, false), "...an admin: his own Unlock")
bob.num = 1
check(shows(bob, 1, "TrailerUnlock", "TRAILER_NO_KEY", false), "...a second player on the admin's screen: the server refuses him, so grey")
bob._admin = false
MinidoracatVehicleManagerAPI = { canUse = function() return true, "OWNER" end }
check(shows(alice, 0, "TrailerUnlock", nil, false), "locked and claimed since: Unlock")
md.locked = nil
check(shows(alice, 0, "TRAILER_VM", nil, nil), "claimed, not locked: one grey line, VehicleManager's")
check(menus(alice, 0).slice.icon:find("radial_lock_off", 1, true), "...grey on the radial too")
MinidoracatVehicleManagerAPI = realVM
alice.x = alice.x + 3
check(shows(alice, 0, nil), "not at the back: nothing")
alice.x, alice.z = alice.x - 3, 1
check(shows(alice, 0, nil), "a floor above it: nothing")
alice.z = 0
SandboxVars.VehicleEasyUse = true
check(shows(alice, 0, nil), "easy vehicle use: nothing")
SandboxVars.VehicleEasyUse = false

halo = {}
local function told(a) H.fire("OnServerCommand", T.MODULE, "trailerLock", a) end
md.lockKey, md.lockSeq = nil, nil
told({ vid = id, key = 900, locked = true, lockKey = 501, lockSeq = 10, by = alice.oid })
check(TL.keyId(tr) == 501 and refreshed == 1 and #halo == 1 and halo[1]:find("alice", 1, true) and halo[1]:find("App_Locked", 1, true),
    "locked by her: so here before the box's own data comes, every window lists anew, she alone is told")
check(corpseStorageCheck.canPlayerAccessContainer(1, part.box) == false and corpseStorageCheck.canPlayerAccessContainer(0, part.box)
    and corpseStorageCheck.canPlayerAccessContainer(1, floor), "the corpse menus: grey for him on this box alone")
check(corpseStorageCheck.getContainerToolTip(1, part.box).description:find("TRAILER_NO_KEY", 1, true)
    and corpseStorageCheck.getContainerToolTip(0, part.box) == "vanilla", "...and why")
local function corpsesFor(n, fail)
    local menu = {}
    local ok = pcall(corpseStorageCheck.doContextGrabCorpsesFromContainers, n, menu, { part.box, floor, fail = fail })
    return #menu, ok
end
check(corpsesFor(1) == 1 and corpsesFor(0) == 2, "...a corpse to take out: this box is not listed for him, it is for her")
MinidoracatVehicleManagerAPI = { canUse = function() return false, "NOT_AUTHORIZED" end }
check(corpseStorageCheck.canPlayerAccessContainer(0, part.box) == false and corpsesFor(0) == 1
    and corpseStorageCheck.getContainerToolTip(0, part.box).description:find("TRAILER_VM", 1, true), "...nor for her without VehicleManager's right, and why")
MinidoracatVehicleManagerAPI = realVM
check(select(2, corpsesFor(1, true)) == false and LuaTableUtil.insertUnique == insertUnique, "...vanilla's error goes on, its list function put back")
local function minute(n, inventory)
    pages, refreshed = { [n] = { backpacks = { { inventory = floor }, { inventory = inventory } } } }, 0
    UI.check()
    return refreshed
end
check(minute(1, part.box) == 1 and minute(1, deep.bag) == 1 and minute(1, floor) == 0 and minute(0, part.box) == 0,
    "the locked box or a bag in it still on a tab of his, his last key gone: listed anew within the minute; hers and other boxes are left")
refreshed = 1
told({ vid = id, key = 900, lockKey = 501, lockSeq = 12, by = 12345 })
check(TL.keyId(tr) == nil and refreshed == 2 and #halo == 1, "unlocked by someone else: windows only")
told({ vid = id, key = 900, locked = true, lockKey = 501, lockSeq = 11, by = 12345 })
check(TL.keyId(tr) == nil and refreshed == 2, "a word from before that one comes after it: dropped")
md.locked, md.lockKey, md.lockSeq = true, 502, 11
check(TL.keyId(tr) == nil, "...the box's data from before it: does not count")
check(shows(alice, 0, "TrailerLock", nil, true) and TL.keyToLock(alice, tr) == 501, "...nor for the menus: Lock")
local own = { locked = true, lockKey = 7, lockSeq = 3 }
local function twin(vid, keyId)
    return { getPartById = function() return { getModData = function() return own end } end, getId = function() return vid end,
        getKeyId = function() return keyId end }
end
check(TL.data(twin(id + 1, 900)) == own and TL.data(twin(id, 5)) == own, "...nor for another trailer, one with the same key id or with its id by now")
md.lockKey, md.lockSeq = 502, 13
check(TL.keyId(tr) == 502, "...newer data counts")
told({ vid = id, key = 900, lockKey = 501, lockSeq = 12, by = 12345 })
check(TL.keyId(tr) == 502 and refreshed == 2, "...and an older word after that does not")
told({ vid = id, key = 900, locked = true, lockKey = 502, lockSeq = 13, by = alice.oid })
check(refreshed == 3 and #halo == 2, "asked for what is so already: she is told")
told({ vid = id, key = 5, locked = nil, lockKey = 1, lockSeq = 99, by = 1 })
told({ vid = 98765, key = 5, locked = nil, lockKey = 1, lockSeq = 99, by = 1 })
check(TL.keyId(tr) == 502 and refreshed == 3, "another car's by now, or not loaded here: nothing")
md.locked, md.lockSeq, TL.told[id] = nil, nil, nil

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
    ISInventoryPaneContextMenu, ISWorldObjectContextMenu, HaloTextHelper, UIFont, getTexture, Capability,
    LuaTableUtil, getPlayerLoot, getTextManager = table.unpack(saved, 1, 16)
H.side(false, true)
