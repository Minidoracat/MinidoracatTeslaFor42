-- Upgrades.lua (references/upgrades.md): which parts the protection kits shield, what each kit can still soak up, the bull bar's
-- visibility with the glass drawn after it, the fridge's zeroed content amount and its state dropped on removal,
-- the roof rack's three looks (one model shown, the fitted item's) and a pack's own parts following it, and the server
-- hooks called only when they exist.
-- The part and item contract is scripts/upgrades_check.py.
local check = H.check
local T = MinidoracatTesla
H.require("MinidoracatTesla/Upgrades")
local A, F = T.Armor, T.Fridge

-- o.init: the part's script init (getLuaFunction); the livery parts default to this MOD's, false for none
local INIT = { TeslaPushBar = "MinidoracatTesla.Init.PushBar", TeslaTaxiSign = "MinidoracatTesla.Init.TaxiSign",
    lightbar = "MinidoracatTesla.Init.Lightbar" }
local function part(id, o)
    o = o or {}
    local p = { id = id, cat = o.cat, item = o.item, window = o.window, light = o.light, cond = 100, md = {}, shown = {}, log = {} }
    local script = { getModelById = function(_, m) return m == "Raised" and o.raised and {} or nil end }
    local init = o.init == nil and INIT[id] or o.init or nil
    function p:getScriptPart() return script end
    function p:getLuaFunction(name) return name == "init" and init or nil end
    function p:getId() return self.id end
    function p:getCategory() return self.cat end
    function p:getWindow() return self.window end
    function p:getLight() return self.light end
    function p:getInventoryItem() return self.item end
    function p:getCondition() return self.cond end
    function p:getModData() return self.md end
    function p:setModelVisible(m, b) self.shown[m] = b; self.log[#self.log + 1] = m .. "=" .. tostring(b) end
    function p:setContainerContentAmount(v) self.content = v end
    function p:isContainer() return self.slot ~= nil end -- by the script (VehiclePart.java:340-342); `slot` = holds(p)
    function p:getVehicle() return self.car end
    function p:getItemContainer() return self.box end
    function p:setItemContainer(b) self.box = b; if b then b.part = self end end -- VehiclePart.java:90-97
    function p:setContainerCapacity(n) if self.slot and self.box then self.box.cap = n end end -- VehiclePart.java:363-369
    return p
end
-- ItemContainer.java:126-135; things: what is in it
local function container(...)
    local a = { ... }
    local b = { id = a[1], kind = a[2], sq = a[3], parent = a[4], cap = 50, things = {} } -- 50: Java's default size
    function b:isEmpty() return #self.things == 0 end
    function b:setExplored(on) self.explored = on end
    function b:setAcceptItemFunction(f) self.accept = f end
    function b:getAcceptItemFunction() return self.accept end
    function b:getVehiclePart() return self.part end
    return b
end
ItemContainer = { new = container }
local function holding(p) p.slot = true; p:setItemContainer(container(0, p.id)); p.box.cap = 0; return p end -- as a load builds it
local function item(full)
    local it = { full = full, cap = 12 }
    function it:getFullType() return self.full end
    function it:setItemCapacity(c) self.cap = c end
    function it:setMaxCapacity(c) self.max = c end
    function it:getMaxCapacity() return self.max or -1 end
    return it
end
local function car(parts)
    local v = { parts = {}, list = parts, tx = 0 }
    for _, p in ipairs(parts) do v.parts[p.id], p.car = p, v end
    function v:getPartById(id) return self.parts[id] end
    function v:getPartCount() return #self.list end
    function v:getPartByIndex(i) return self.list[i + 1] end
    function v:transmitPartModData() self.tx = self.tx + 1 end
    function v:getScriptName() return "Base.MinidoracatTesla_Roadster2" end
    for _, n in ipairs({ "getVehicleTowing", "getVehicleTowedBy", "getTowAttachmentSelf" }) do v[n] = function() end end -- hitched to nothing
    return v
end

H.section("Upgrades: armor")
local shielded = { part("DoorFrontLeft", { cat = "door" }), part("EngineDoor", { cat = "bodywork" }),
    part("WindowFrontLeft", { window = {} }), part("HeadlightLeft", { light = {} }), part("Engine"), part("GasTank") }
local bare = { part("TireFrontLeft", { cat = "tire" }), part("BrakeFrontLeft", { cat = "brakes" }),
    part("SeatFrontLeft", { cat = "seat" }), part("TeslaArmor", { cat = "upgrade" }) }
local okIn, okOut = true, true
for _, p in ipairs(shielded) do okIn = okIn and A.covers(p) end
for _, p in ipairs(bare) do okOut = okOut and not A.covers(p) end
check(okIn and okOut, "covers: door / bodywork, windows, lights, Engine, GasTank; not tyres, brakes, seats or itself")

local glass, armor = part("CabinGlass"), part("TeslaArmor")
local v = car({ glass, armor })
check(A.pool(v) == nil and A.pool(car({})) == nil, "no kit (or no part): no pool")
armor.item = item("Base.MinidoracatTesla_ArmorInner")
local pts, kp, size = A.pool(v)
check(pts == 600 and kp == armor and size == 600, "Inner kit at 100 %: 600 points, its part, its size")
armor.cond = 25
check(A.pool(v) == 150, "Inner at 25 %: 150 points left")
armor.cond = 0
check(A.pool(v) == nil, "a spent kit (0 %): no pool")
armor.cond = 100
local tracked, untracked = 0, 0
A.track, A.untrack = function() tracked = tracked + 1 end, function() untracked = untracked + 1 end
T.Init.Armor(v, armor)
check(armor.shown.Armor == false and #glass.log == 0 and tracked == 1, "Inner fitted: no bull bar, glass untouched, tracked")
armor.item = item("Base.MinidoracatTesla_ArmorOuter")
T.Init.Armor(v, armor)
check(A.pool(v) == 1200 and armor.shown.Armor == true and table.concat(glass.log, ",") == "Glass=false,Glass=true" and tracked == 2,
    "Outer fitted: 1200 points, bull bar shown, glass drawn after it, tracked")
T.InstallComplete.Armor(v, armor)
check(armor.shown.Armor == true and tracked == 3, "install complete: bull bar shown, tracked")
armor.item = nil
T.UninstallComplete.Armor(v, armor)
check(armor.shown.Armor == false and untracked == 1, "uninstall complete (item already gone): bull bar hidden, untracked")
A.track, A.untrack = nil, nil
armor.item = item("Base.MinidoracatTesla_ArmorOuter")
T.Init.Armor(v, armor)
check(armor.shown.Armor == true, "no server hooks (a client): init still syncs the bull bar")

H.section("Upgrades: the Outer kit's roof basket holds 40 (card #578)")
-- a car whose script gives TeslaArmor a container (capacity 0); a kit from an older save has no MaxCapacity (nil here)
do
    H.side(true, false) -- a client: its own box stays; the server's is below
    local kit = holding(part("TeslaArmor", { item = item("Base.MinidoracatTesla_ArmorOuter") }))
    local bv = car({ part("CabinGlass"), kit })
    T.Init.Armor(bv, kit)
    check(kit.box.cap == 40 and kit.item.max == 40, "an old save's Outer kit on load: the box and the item 40, nothing refitted")
    kit.cond = 0
    T.Init.Armor(bv, kit)
    check(kit.box.cap == 40, "a spent Outer kit: its basket still holds 40")
    kit.cond = 100
    local off = kit.item
    kit.item = nil
    T.UninstallComplete.Armor(bv, kit, off)
    check(kit.box.cap == 0 and off.max == -1, "taken off: box 0, the loose kit without a capacity again (InventoryItem.java:1083)")
    kit.item, kit.box.cap = item("Base.MinidoracatTesla_ArmorInner"), 40
    T.InstallComplete.Armor(bv, kit)
    check(kit.box.cap == 0 and kit.item.max == 0,
        "Inner fitted: box 0, the item 0 (without a box the part reads the item's, -1 when unset: VehiclePart.java:349-361)")
    local inner = kit.item
    kit.item = nil
    T.UninstallComplete.Armor(bv, kit, inner)
    check(inner.max == -1, "...taken off: the loose Inner kit without a capacity again")
    kit.item = inner
    kit.box.cap = 40
    T.Init.Armor(bv, kit)
    check(kit.box.cap == 0, "Inner on load: box 0")
    kit.item = off
    T.InstallComplete.Armor(bv, kit)
    check(kit.box.cap == 40 and off.max == 40, "Outer fitted again: 40")
    local plain = part("TeslaArmor", { item = item("Base.MinidoracatTesla_ArmorOuter") })
    T.Init.Armor(car({ part("CabinGlass"), plain }), plain)
    check(plain.item.max == nil, "a car whose kit has no basket (no container): the kit gets no capacity")

    local reach, spots = T.ContainerAccess.RoofBasket, { "SeatFrontLeft", "SeatFrontRight", "SeatMiddleLeft",
        "SeatMiddleRight", "SeatRearLeft", "SeatRearRight" }
    local function at(area, inside) return { area = area, getVehicle = function() return inside end } end
    function bv:isInArea(a, chr) return chr.area == a end
    local all = reach ~= nil
    for _, a in ipairs(spots) do all = all and reach(bv, kit, at(a)) == true end
    check(all, "Outer fitted: reached from beside any door, the Y L's middle row too")
    check(all and not reach(bv, kit, at("Engine")) and not reach(bv, kit, at("TruckBed")) and not reach(bv, kit, at(nil))
        and not reach(bv, kit, at("SeatFrontLeft", bv)), "...not from the nose, the tail, afar or a seat")
    kit.item = item("Base.MinidoracatTesla_ArmorInner")
    local shut = reach and reach(bv, kit, at("SeatFrontLeft"))
    kit.item = nil
    check(shut == false and reach(bv, kit, at("SeatFrontLeft")) == false, "Inner kit or no kit: never opens")
    kit.item = item("Base.MinidoracatTesla_ArmorInner")
    kit.box.things = { "left by another MOD" }
    local left = reach(bv, kit, at("SeatFrontLeft"))
    kit.box.things = {}
    check(left == true and reach(bv, kit, at("SeatFrontLeft")) == false,
        "the Inner kit over something left in the slot: it opens until that is out (else the kit never comes off)")
end

H.section("Upgrades: no rack, no box (card #578)")
-- what a transfer finds when it falls due (Transaction.java:239-240): the server's box, gone with the rack
-- each part by its own script functions; the racks' sizes are the items' (upgrades_check.py), the kit's is ours to give
for _, c in ipairs({ { "TeslaArmor", "Base.MinidoracatTesla_ArmorOuter", 40, T.InstallComplete.Armor, T.UninstallComplete.Armor, T.Init.Armor },
    { "TeslaRoofRack", "Base.MinidoracatTesla_RoofRackSemi", 60, T.InstallComplete.RoofRack, T.UninstallComplete.RoofRack, T.Init.RoofRack },
    { "TeslaRoofRack", "Base.MinidoracatTesla_RoofRackRoadster2", 20, T.InstallComplete.RoofRack, T.UninstallComplete.RoofRack, T.Init.RoofRack },
    { "TeslaHitchRack", "Base.MinidoracatTesla_HitchRack", 40, T.InstallComplete.RoofRack, T.UninstallComplete.RoofRack, T.Init.HitchRack } }) do
    local id, full, size, fit, off, init = table.unpack(c)
    local function rack() local it = item(full); if id ~= "TeslaArmor" then it.max = size end; return it end
    H.side(false, true)
    local p = holding(part(id, { item = rack() }))
    local bv = car({ part("CabinGlass"), p })
    init(bv, p)
    local first = p.box
    check(first and first.cap == size and first.accept == A.ACCEPT and A.accepts(first), id .. ": on, its box of " .. size)
    p.item = nil
    off(bv, p)
    check(p.box == nil and not A.accepts(first), id .. ": off, the server's box is gone, the old one takes nothing")
    p.item = rack()
    fit(bv, p)
    check(p.box and p.box ~= first and p.box.cap == size and p.box.explored == true and p.box.id == 0 and p.box.kind == id
        and p.box.parent == bv and p.box.accept == A.ACCEPT, id .. ": on again, a new box, its size, not to be filled with loot")
    p.box.things, p.item = { "chain" }, nil
    first = p.box
    off(bv, p)
    check(p.box == first and #first.things == 1 and first.cap == 0 and not A.accepts(first),
        id .. ": forced off with something in it: the box and the thing stay, nothing more goes in")
    p.item = rack()
    fit(bv, p)
    check(p.box == first and #first.things == 1 and first.cap == size, id .. ": on again: the thing is still there")
    holding(p).item = nil
    init(bv, p)
    check(p.box == nil, id .. ": a load builds an empty slot's box again: its init drops it")
    H.side(false, false)
    p.item = rack()
    holding(p)
    init(bv, p)
    p.item = nil
    off(bv, p)
    check(p.box and p.box.cap == 0 and not A.accepts(p.box), id .. ", SP: the box stays and takes nothing (vanilla asks it every tick)")
end
do -- the Inner kit in place of the Outer one: no basket either
    H.side(false, true)
    local p = holding(part("TeslaArmor", { item = item("Base.MinidoracatTesla_ArmorInner") }))
    local bv = car({ part("CabinGlass"), p })
    T.Init.Armor(bv, p)
    check(p.box == nil, "Inner kit: no box on the server")
    H.side(true, false)
    holding(p)
    T.Init.Armor(bv, p)
    check(p.box and p.box.cap == 0 and not A.accepts(p.box), "...a client's own box takes nothing")
end
do -- client/RackTransfer.lua: a started transfer ends when the rack is gone
    local vanilla, saved, createWas, removeWas = true, ISInventoryTransferAction, createItemTransaction, removeItemTransaction
    local fitsWas, noWas, doneWas = isItemTransactionConsistent, isItemTransactionRejected, isItemTransactionDone
    ISInventoryTransferAction = { isValid = function(self) return vanilla end }
    local file = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/client/MinidoracatTesla/RackTransfer.lua"
    local real, before = require, ISInventoryTransferAction.isValid
    require = function() return true end -- as test_hitch_rack
    H.side(false, false); dofile(file)
    check(ISInventoryTransferAction.isValid == before, "SP: vanilla's test alone")
    H.side(true, false); dofile(file)
    require = real
    local p = holding(part("TeslaHitchRack", { item = item("Base.MinidoracatTesla_HitchRack") }))
    function p.box:isItemAllowed() return A.accepts(self) end
    A.box(p)
    local function valid(o) return ISInventoryTransferAction.isValid(o) end
    local act, bag = { destContainer = p.box, item = {} }, container(1, "bag")
    function bag:isItemAllowed() error("not ours to ask") end
    car({ p })
    check(valid(act) == true, "MP client, into a fitted rack: goes on")
    local fly = T.thrusting
    T.thrusting = function(v) return v == p.car end
    check(valid(act) == false, "...the car flies off meanwhile (Roadster Rocket): ends")
    T.thrusting = fly
    p.item = nil
    check(valid(act) == false, "...the rack taken off meanwhile: ends")
    act.dontAdd = true
    check(valid(act) == true, "...but not one that is through already (dontAdd)")
    check(valid({ destContainer = bag, item = {} }) == true, "any other box: vanilla's answer")
    vanilla = false
    check(valid({ item = {} }) == false, "vanilla refuses (no destination): refused")

    -- a thing off a rack (card #154): the taker's client tells the server before which things it asks for and
    -- after that it is over, whatever became of it; the server looks for itself (test_sentry.lua)
    local holdWas, checkWas = T.Sentry.rackHold, T.Sentry.rackCheck
    local calls, nextId = {}, 0
    local state, fits = {}, true -- transaction id -> as the client last heard; none, or let go of: yes to both (TransactionManager.java:362-368)
    isItemTransactionConsistent = function(it, src, dest, extra, p) assert(it and src and dest and p and extra == nil); return fits end
    isItemTransactionRejected = function(id) return state[id] == nil or state[id] == "reject" end
    isItemTransactionDone = function(id) return state[id] == nil or state[id] == "done" end
    local function fresh()
        createItemTransaction = function(p, items, src, dest)
            calls[#calls + 1] = { "create", p, items, src, dest, sent = #H.clientSent }
            if nextId ~= 0 then state[nextId] = "done" end
            return nextId
        end
        removeItemTransaction = function(id, cancelled) state[id] = nil; calls[#calls + 1] = { "remove", id, cancelled, sent = #H.clientSent } end
        ISInventoryTransferAction = { isValid = function() return true end, transferItem = function(self, it) calls[#calls + 1] = { "move", self, it } return "vanilla" end }
        require = function() return true end
        dofile(file)
        require = real
    end
    local function boxOf(pt, outer)
        local b = container(1, "box")
        b.part = pt
        function b:getOutermostContainer() return outer or self end
        return b
    end
    local function thing(id, box) return { getID = function() return id end, getContainer = function() return box end } end
    local nextCar = 700
    local function carrying(id)
        local pt = part(id)
        pt.slot, pt.box = true, boxOf(pt)
        pt.box.accept = A.ACCEPT
        local c = car({ pt })
        nextCar = nextCar + 1
        local vid = nextCar
        function c:getId() return vid end
        return c, pt.box
    end
    local robber = H.player({ name = "robber", num = 1 })
    local pocket, floor = boxOf(), boxOf()
    local n
    local function sent() local m = #H.clientSent - n; n = #H.clientSent; return m end

    H.side(true, false)
    fresh()
    n = #H.clientSent
    local last
    for _, id in ipairs({ "TeslaRoofRack", "TeslaArmor", "TeslaHitchRack", "TeslaNextYearsRack" }) do
        local c, rack = carrying(id)
        for _, cancelled in ipairs({ false, true }) do
            nextId = -7 -- ids are signed bytes (Transaction.java:34,110-114)
            local items = { thing(31), thing(32) }
            local from = #H.clientSent
            check(createItemTransaction(robber, items, rack, pocket) == -7 and sent() == 1, id .. ": about to take: one word, vanilla's id passed on")
            local m, v = H.clientSent[#H.clientSent], calls[#calls]
            check(m.command == "rackTake" and m.player == robber and m.args.vid == c:getId() and m.args.part == id and #m.args.ids == 2
                and m.args.ids[1] == 31 and m.args.ids[2] == 32, "...rackTake: the car, the rack, the things, by the player who takes (split-screen)")
            local batch = m.args.n
            check(v[2] == robber and v[3] == items and v[4] == rack and v[5] == pocket and v.sent == from + 1, "...before vanilla's own request, which goes out as it was")
            removeItemTransaction(-7, cancelled)
            m, v = H.clientSent[#H.clientSent], calls[#calls]
            check(type(batch) == "number" and batch ~= last, "...a number of its own")
            last = batch
            check(sent() == 1 and m.command == "rackTaken" and m.args.n == batch and m.player == robber and v[2] == -7 and v[3] == cancelled and v.sent == from + 1,
                "..." .. (cancelled and "stopped" or "over") .. ": rackTaken, after vanilla's own word to the server")
            removeItemTransaction(-7, true)
            check(sent() == 0, "...once")
        end
    end
    local _, rack = carrying("TeslaRoofRack")
    local bag, trunk = boxOf(nil, rack), boxOf(part("TruckBed"))
    local function go(src, dest, items)
        createItemTransaction(robber, items or { thing(1) }, src, dest)
        removeItemTransaction(nextId, false)
        return sent()
    end
    for _, q in ipairs({ { pocket, rack, "put in" }, { rack, bag, "into a bag on the same rack" }, { bag, rack, "out of that bag onto the rack" },
        { trunk, pocket, "out of the trunk" }, { floor, pocket, "off the ground" }, { nil, pocket, "a moveable, no box" } }) do
        check(go(q[1], q[2]) == 0, q[3] .. ": no word")
    end
    for _, q in ipairs({ { rack, floor, "onto the ground" }, { rack, trunk, "into the same car's trunk" }, { bag, pocket, "out of a bag on it" },
        { rack, select(2, carrying("TeslaRoofRack")), "onto another car's rack" } }) do
        check(go(q[1], q[2]) == 2, "off the rack " .. q[3] .. ": told")
    end
    nextId, fits = 0, false
    for _ = 1, 200 do createItemTransaction(robber, { thing(1) }, rack, pocket); removeItemTransaction(0, false) end
    check(calls[#calls - 1][1] == "create" and sent() == 0, "no room: vanilla's client tries the next thing each frame (id 0): no word")
    nextId, fits = 5, true
    for s, q in pairs({ reject = { true, "the server says no (somebody was quicker): refused" }, request = { false, "stopped before any answer: over" },
        accept = { false, "stopped halfway: over" }, done = { false, "done: over" }, gone = { false, "timed out, off the client's list: over" } }) do
        createItemTransaction(robber, { thing(1) }, rack, pocket)
        state[5] = s ~= "gone" and s or nil
        removeItemTransaction(5, s ~= "done")
        check(sent() == 2 and H.clientSent[#H.clientSent].args.refused == q[1], q[2])
    end
    local function batchOf(who) createItemTransaction(who, { thing(1) }, rack, pocket); return H.clientSent[#H.clientSent].args.n end
    local mate, n1 = H.player({ name = "mate", num = 0 }), batchOf(robber)
    for _ = 1, 3 do batchOf(mate) end
    check(batchOf(robber) == n1 + 1, "split screen: each player's batches counted apart (the server keeps four of each)")
    sent()
    local broken, was = A.rackOf, #calls
    A.rackOf = function() error("boom") end
    check(createItemTransaction(robber, { thing(1) }, rack, pocket) == 5 and #calls == was + 1, "an error in here never stops vanilla's transfer")
    removeItemTransaction(5, false)
    A.rackOf = broken
    sent()
    -- the busiest the real client gets: a rack emptied, every thing another kind, a batch every 100 ms
    for _, k in ipairs({ "rackTake", "rackTaken" }) do
        local from, times, got = #H.clientSent, {}, 0
        for i = 1, 300 do
            go(rack, pocket)
            times[i] = i * 100
            got = got + (H.serve(from)[k] or 0)
            from = #H.clientSent
            H.advanceMs(100)
        end
        local lim = T.CommandRate.LIMITS[k]
        local most = H.busiest(times, lim.ms)
        check(most * 1.15 <= lim.max and got == 300, "a rack emptied a batch every 100 ms: no " .. k .. " cut by the budget (busiest "
            .. lim.ms / 1000 .. " s: " .. most .. " of " .. lim.max .. ")")
        H.advanceMs(20000)
    end

    H.side(false, false) -- SP: no word, the server's own functions around vanilla's move
    fresh()
    n = #H.clientSent
    local held, seen = {}, nil
    T.Sentry.rackHold = function(who, box, items) calls[#calls + 1] = { "hold", who, box, items } return seen end
    T.Sentry.rackCheck = function(h) calls[#calls + 1] = { "check", h } end
    local it = thing(9, rack)
    for _, h in ipairs({ false, held }) do
        calls, seen = {}, h or nil
        check(ISInventoryTransferAction.transferItem({ character = robber, srcContainer = rack, destContainer = pocket }, it) == "vanilla", "SP: vanilla's answer passed on")
        check(calls[1][1] == "hold" and calls[1][2] == robber and calls[1][3] == rack and calls[1][4][1] == it and calls[2][1] == "move"
            and calls[2][3] == it and (h and calls[3][1] == "check" and calls[3][2] == held or not h and calls[3] == nil),
            h and "SP: looked at before and after the move" or "SP: nothing to watch: only vanilla's move")
    end
    T.Sentry.rackHold = function() error("boom") end
    check(ISInventoryTransferAction.transferItem({ character = robber, srcContainer = rack }, it) == "vanilla" and sent() == 0, "SP: an error in here never stops vanilla's move")
    createItemTransaction, removeItemTransaction, T.Sentry.rackHold, T.Sentry.rackCheck = createWas, removeWas, holdWas, checkWas
    isItemTransactionConsistent, isItemTransactionRejected, isItemTransactionDone = fitsWas, noWas, doneWas
    ISInventoryTransferAction = saved
    H.side(false, true)
end

H.section("Upgrades: a livery car's push bar gives way to the bull bar")
-- part TeslaPushBar (MinidoracatTesla_PushBar.txt): no item, model PushBar shown unless the Outer kit's bull bar is
local glassP, armorP, bar = part("CabinGlass"), part("TeslaArmor"), part("TeslaPushBar")
local pbv = car({ glassP, armorP, bar })
T.Init.PushBar(pbv, bar)
check(bar.shown.PushBar == true and armorP.shown.Armor == nil and table.concat(glassP.log, ",") == "Glass=false,Glass=true",
    "Init.PushBar, no kit: push bar shown (the bull bar is the kit's own init), the glass drawn after it")
armorP.item = item("Base.MinidoracatTesla_ArmorInner")
T.Init.PushBar(pbv, bar)
T.Init.Armor(pbv, armorP)
check(bar.shown.PushBar == true and armorP.shown.Armor == false, "Inner kit (no look): the push bar stays")
armorP.item = item("Base.MinidoracatTesla_ArmorOuter")
T.Init.PushBar(pbv, bar)
check(bar.shown.PushBar == false, "Outer kit, the push bar's init: push bar hidden")
bar.shown.PushBar = nil
T.Init.Armor(pbv, armorP)
check(bar.shown.PushBar == false, "Outer kit, the kit's init (either order on load): push bar hidden")
local after = {}
local savedAfter = T.Liftgate.glassAfter
T.Liftgate.glassAfter = function(veh, parts) after[#after + 1] = { veh, parts } end
armorP.item = nil
T.UninstallComplete.Armor(pbv, armorP)
check(bar.shown.PushBar == true and armorP.shown.Armor == false and #after == 1 and after[1][1] == pbv
    and #after[1][2] == 1 and after[1][2][1] == armorP,
    "Outer taken off: push bar shown again, glassAfter with the kit's part (the clients wait until its item is gone)")
armorP.item = item("Base.MinidoracatTesla_ArmorOuter")
T.InstallComplete.Armor(pbv, armorP)
check(bar.shown.PushBar == false and armorP.shown.Armor == true, "Outer fitted: push bar hidden, bull bar shown")
armor.item = nil
T.UninstallComplete.Armor(v, armor)
check(#after == 1, "a car without a push bar: a kit taken off calls no glassAfter")
T.Liftgate.glassAfter = savedAfter
local lone = part("TeslaPushBar")
T.Init.PushBar(car({ lone }), lone)
check(lone.shown.PushBar == true, "no TeslaArmor part at all: push bar shown")

H.section("Upgrades: a livery car's taxi sign and light bar move up onto the Outer kit's roof basket")
-- part TeslaTaxiSign / lightbar with a model Raised (MinidoracatTesla_TaxiSign.txt; MinidoracatTesla_Lightbar.txt on
-- Model 3 / Y / YL / S): Default without the Outer kit, Raised with it
local glassT, armorT, sign = part("CabinGlass"), part("TeslaArmor"), part("TeslaTaxiSign", { raised = true })
local tv = car({ glassT, armorT, sign })
T.Init.TaxiSign(tv, sign)
check(sign.shown.Default == true and sign.shown.Raised == false and table.concat(glassT.log, ",") == "Glass=false,Glass=true",
    "Init.TaxiSign, no kit: Default shown, Raised hidden, the glass drawn after it")
armorT.item = item("Base.MinidoracatTesla_ArmorInner")
T.Init.Armor(tv, armorT)
check(sign.shown.Default == true and sign.shown.Raised == false, "Inner kit (no basket): the sign stays down")
armorT.item = item("Base.MinidoracatTesla_ArmorOuter")
T.InstallComplete.Armor(tv, armorT)
check(sign.shown.Default == false and sign.shown.Raised == true and armorT.shown.Armor == true, "Outer fitted: the sign up on the basket")
sign.shown = {}
T.Init.TaxiSign(tv, sign)
check(sign.shown.Default == false and sign.shown.Raised == true, "Outer kit, the sign's init on load: up")
after = {}
T.Liftgate.glassAfter = function(veh, parts) after[#after + 1] = { veh, parts } end
armorT.item = nil
T.UninstallComplete.Armor(tv, armorT)
check(sign.shown.Default == true and sign.shown.Raised == false and #after == 1 and after[1][2][1] == armorT,
    "Outer taken off: the sign back down, glassAfter with the kit's part")
local up, flat, armorL = part("lightbar", { raised = true }), part("lightbar"), part("TeslaArmor")
local upv, flatv = car({ part("TeslaArmor", { item = item("Base.MinidoracatTesla_ArmorOuter") }), up }), car({ armorL, flat })
T.Init.Lightbar(upv, up)
check(up.shown.Default == false and up.shown.Raised == true, "light bar with a Raised mount, Outer kit on load: up on the basket")
T.Init.Lightbar(flatv, flat)
armorL.item = item("Base.MinidoracatTesla_ArmorOuter")
T.InstallComplete.Armor(flatv, armorL)
check(flat.shown.Default == true and flat.shown.Raised == nil and #after == 1,
    "light bar without one (no basket there): stays shown with the Outer kit, nothing else toggled")
armorL.item = nil
T.UninstallComplete.Armor(flatv, armorL)
check(flat.shown.Default == true and #after == 2, "its kit taken off: still shown, the glass last again (glassAfter)")
local own, armorO = part("lightbar", { init = false }), part("TeslaArmor")
local ownv = car({ armorO, own })
armorO.item = item("Base.MinidoracatTesla_ArmorOuter")
T.InstallComplete.Armor(ownv, armorO)
armorO.item = nil
T.UninstallComplete.Armor(ownv, armorO)
check(next(own.shown) == nil and #after == 2,
    "a pack's own light bar (no init of ours): never toggled by the kit, no glassAfter for it")
-- the Cybercab: its kit has no basket, its roof rack is what the bar stands on
local cbar, cAr = part("lightbar", { raised = true }), part("TeslaArmor", { item = item("Base.MinidoracatTesla_ArmorOuter") })
local cRk = part("TeslaRoofRack")
local cbv = car({ cAr, cRk, cbar })
T.Init.Lightbar(cbv, cbar)
check(cbar.shown.Default == true and cbar.shown.Raised == false, "Cybercab, Outer kit, no rack: the light bar stays down")
cRk.item = item("Base.MinidoracatTesla_RoofRackCybercab")
T.InstallComplete.RoofRack(cbv, cRk)
check(cbar.shown.Default == false and cbar.shown.Raised == true, "...its roof rack fitted: up on the rack")
cAr.item = nil
T.UninstallComplete.Armor(cbv, cAr)
check(cbar.shown.Raised == true, "...the kit off, the rack still on: stays up")
after = {}
cRk.item = nil
T.UninstallComplete.RoofRack(cbv, cRk)
check(cbar.shown.Default == true and cbar.shown.Raised == false and #after == 1 and after[1][2][1] == cRk,
    "...the rack off: down again, glassAfter with the rack's part")
T.Liftgate.glassAfter = savedAfter
local loneS = part("TeslaTaxiSign", { raised = true })
T.Init.TaxiSign(car({ loneS }), loneS)
check(loneS.shown.Default == true and loneS.shown.Raised == false, "no TeslaArmor part at all: the sign down")

H.section("Upgrades: fridge")
local fr = part("TeslaFridge", { item = item("Base.MinidoracatTesla_Fridge") })
local fv = car({ fr })
check(F.part(fv) == fr and F.part(car({ part("TeslaFridge") })) == nil and F.part(car({})) == nil, "part: the fitted fridge only")
T.Init.Fridge(fv, fr)
check(fr.content == 0 and fr.item.cap == 0, "init: content amount and item capacity zeroed (requireEmpty reads them)")
fr.md.fridge = { mode = "cool", items = {} }
local dropped = 0
F.untrack = function() dropped = dropped + 1 end
fr.item = nil
T.UninstallComplete.Fridge(fv, fr)
check(fr.md.fridge == nil and fv.tx == 1 and dropped == 1, "uninstall complete: state dropped and sent, untracked")
F.untrack = nil
T.UninstallComplete.Fridge(fv, fr)
check(fv.tx == 2, "no server hook: uninstall complete still clears")
local sv = SandboxVars
SandboxVars = { FridgeFactor = 5, FoodRotSpeed = 1 }
local a, b = F.fridgeFactor(), F.rotSpeed()
SandboxVars = {}
check(a == 0.03 and b == 1.7 and F.fridgeFactor() == 0.2 and F.rotSpeed() == 1.0,
    "sandbox tables: FridgeFactor 5 = 0.03, FoodRotSpeed 1 = 1.7, unset = the default 3")
SandboxVars = sv

H.section("Upgrades: roof rack")
local rglass = part("CabinGlass")
local rk = part("TeslaRoofRack", { item = item("Base.MinidoracatTesla_RoofRack") })
local rv = car({ rglass, rk })
rk.content, rk.item.cap = 60, 60 -- an admin repair filled both (VehiclePart.java:964-966)
T.Init.RoofRack(rv, rk)
check(rk.content == 0 and rk.item.cap == 0 and rk.shown.RoofRack == true and rk.shown.RoofRackDeck == false
    and rk.shown.RoofRackBed == false and table.concat(rglass.log, ",") == "Glass=false,Glass=true",
    "basket on load: zeroed as the fridge (requireEmpty), basket shown, others hidden, glass drawn after it")
rk.item = item("Base.MinidoracatTesla_RoofRackDeck")
T.InstallComplete.RoofRack(rv, rk)
check(rk.shown.RoofRack == false and rk.shown.RoofRackDeck == true and rk.shown.RoofRackBed == false,
    "platform fitted: platform shown, others hidden")
rk.item = item("Base.MinidoracatTesla_RoofRackBed")
T.InstallComplete.RoofRack(rv, rk)
check(rk.shown.RoofRack == false and rk.shown.RoofRackDeck == false and rk.shown.RoofRackBed == true,
    "bed rack fitted: bed rack shown, others hidden")
for full, id in pairs({ RoofRackCybercab = "RoofRackDeck", RoofRackSemi = "RoofRackDeck", RoofRackRoadster = "RoofRack",
    RoofRackRoadster2 = "RoofRackPod", HitchRack = "HitchRack" }) do
    rk.item, rk.shown = item("Base.MinidoracatTesla_" .. full), {}
    T.InstallComplete.RoofRack(rv, rk)
    local on = {}
    for m, s in pairs(rk.shown) do if s then on[#on + 1] = m end end
    check(#on == 1 and on[1] == id, full .. " fitted: only model " .. id .. " shown (two items share RoofRackDeck)")
end
rk.item = nil
T.UninstallComplete.RoofRack(rv, rk)
check(rk.shown.RoofRack == false and rk.shown.RoofRackDeck == false and rk.shown.RoofRackBed == false,
    "removed (the item already gone): all hidden")
rglass.log = {}
T.Init.RoofRack(rv, rk)
check(rk.content == 0 and #rglass.log == 0 and not rk.shown.RoofRack and not rk.shown.RoofRackDeck
    and not rk.shown.RoofRackBed,
    "no rack on load: nothing shown, glass untouched")

H.section("Upgrades: outerKit and livery pack own parts (R6)")
H.require("MinidoracatTesla/API")
local API = MinidoracatTeslaAPI
-- 1: A.outer and API.outerKit across no part, empty, Inner, Outer, Outer 0%, nil
do
    local pSpent = part("TeslaArmor", { item = item("Base.MinidoracatTesla_ArmorOuter") })
    pSpent.cond = 0
    local cases = {
        { car({}), false },
        { car({ part("TeslaArmor") }), false },
        { car({ part("TeslaArmor", { item = item("Base.MinidoracatTesla_ArmorInner") }) }), false },
        { car({ part("TeslaArmor", { item = item("Base.MinidoracatTesla_ArmorOuter") }) }), true },
        { car({ pSpent }), true },
        { nil, false },
    }
    local ok = true
    for _, c in ipairs(cases) do
        ok = ok and A.outer(c[1]) == c[2] and API.outerKit(c[1]) == c[2]
    end
    check(ok and A.pool(cases[5][1]) == nil,
        "A.outer and API.outerKit: no part / empty / Inner / Outer / Outer 0% / nil -> false, false, false, true, true, false")
end
-- 2-4, 9: TeslaLiveryBumper (init as the pack draft) on Outer fit/remove, Inner fit/remove, and T.Init.Armor
local r6Calls, r6Good, r6Watch = {}, 0, 0
TestUpgR6 = {
    InitBumper = function(veh, p, ...)
        r6Calls[#r6Calls + 1] = { veh, p, select("#", ...) } -- the engine passes exactly (vehicle, part)
        local api = MinidoracatTeslaAPI
        local show = not (api and api.outerKit and api.outerKit(veh))
        p:setModelVisible("Default", show)
        if show and api and api.glassLast then api.glassLast(veh) end
    end,
    InitBad = function() error("pack init boom") end,
    -- an error value whose tostring fails: logging it must not throw out of UninstallComplete
    InitBadObj = function() error(setmetatable({}, { __tostring = function() error("format failed") end })) end,
    InitGood = function(veh, p)
        r6Good = r6Good + 1
        p:setModelVisible("Default", not MinidoracatTeslaAPI.outerKit(veh))
    end,
    InitWatch = function() r6Watch = r6Watch + 1 end,
}
local r6Glass, r6Armor, r6Bumper = part("CabinGlass"), part("TeslaArmor"), part("TeslaLiveryBumper", { init = "TestUpgR6.InitBumper" })
local r6v = car({ r6Glass, r6Armor, r6Bumper })
r6Armor.item = item("Base.MinidoracatTesla_ArmorOuter")
T.InstallComplete.Armor(r6v, r6Armor)
check(#r6Calls == 1 and r6Calls[1][1] == r6v and r6Calls[1][2] == r6Bumper and r6Calls[1][3] == 0
    and r6Bumper.shown.Default == false,
    "Outer fitted with TeslaLiveryBumper: init runs once with exactly (vehicle, part), Default hidden")
local r6After = {}
T.Liftgate.glassAfter = function(veh, parts) r6After[#r6After + 1] = { veh, parts } end
r6Armor.item = nil
T.UninstallComplete.Armor(r6v, r6Armor)
check(#r6Calls == 2 and r6Calls[2][1] == r6v and r6Calls[2][2] == r6Bumper and r6Bumper.shown.Default == true
    and #r6After == 1 and r6After[1][1] == r6v and #r6After[1][2] == 1 and r6After[1][2][1] == r6Armor,
    "Outer removed with TeslaLiveryBumper: init runs again, Default shown, glassAfter once with the kit's part")
r6Armor.item = item("Base.MinidoracatTesla_ArmorInner")
T.InstallComplete.Armor(r6v, r6Armor)
local innerFitOk = #r6Calls == 3 and r6Bumper.shown.Default == true
r6Armor.item = nil
T.UninstallComplete.Armor(r6v, r6Armor)
check(innerFitOk and #r6Calls == 4 and r6Bumper.shown.Default == true,
    "Inner fitted and removed: pack init runs both times, Default stays shown")
-- 5: car with only TeslaLivery* (none of the main MOD's three livery parts) still calls glassAfter on remove
r6After = {}
local onlyArmor, onlyPack = part("TeslaArmor"), part("TeslaLiveryBumper", { init = "TestUpgR6.InitBumper" })
local onlyv = car({ part("CabinGlass"), onlyArmor, onlyPack })
onlyArmor.item = nil
T.UninstallComplete.Armor(onlyv, onlyArmor)
check(#r6After == 1 and r6After[1][1] == onlyv and r6After[1][2][1] == onlyArmor,
    "car with only TeslaLivery* (no main MOD livery part): uninstall still calls glassAfter once")
-- 6: erroring inits (a message, an error object whose tostring fails) before a working one: neither install nor
-- uninstall throws, track/untrack & second init & glassAfter run, each logged
do
    local ea, eb, eo, eg = part("TeslaArmor"), part("TeslaLiveryBroken", { init = "TestUpgR6.InitBad" }),
        part("TeslaLiveryBrokenObj", { init = "TestUpgR6.InitBadObj" }), part("TeslaLiveryGood", { init = "TestUpgR6.InitGood" })
    local ev = car({ part("CabinGlass"), ea, eb, eo, eg })
    local tr, untr = 0, 0
    A.track, A.untrack = function() tr = tr + 1 end, function() untr = untr + 1 end
    local function failLogs(from)
        local c = 0
        for i = from + 1, #H.logLines do
            local ln = H.logLines[i]
            if ln:find("livery part TeslaLiveryBroken: init TestUpgR6.InitBad failed:", 1, true)
                and ln:find("pack init boom", 1, true)
                or ln:find("livery part TeslaLiveryBrokenObj: init TestUpgR6.InitBadObj failed: table", 1, true) then
                c = c + 1
            end
        end
        return c
    end
    ea.item = item("Base.MinidoracatTesla_ArmorOuter")
    local log0 = #H.logLines
    local okIn = pcall(T.InstallComplete.Armor, ev, ea)
    local inOk = okIn and tr == 1 and r6Good == 1 and eg.shown.Default == false and failLogs(log0) == 2
    r6After = {}
    ea.item = nil
    local log1 = #H.logLines
    local okOut = pcall(T.UninstallComplete.Armor, ev, ea)
    A.track, A.untrack = nil, nil
    check(inOk and okOut and untr == 1 and r6Good == 2 and eg.shown.Default == true and #r6After == 1 and failLogs(log1) == 2,
        "erroring pack inits (message, unprintable error object) before a good one: install and uninstall do not throw, track/untrack + second init + glassAfter run, each logged")
end
-- 7: missing init function name and part with no init: neither throws; part without init still counts as a pack part
do
    local ma, mp = part("TeslaArmor"), part("TeslaLiveryMissing", { init = "TestUpgR6.NoSuchFn" })
    local mv = car({ ma, mp })
    local log0 = #H.logLines
    local okM, hasM = pcall(A.packInits, mv)
    local loggedM = #H.logLines == log0 + 1 and H.logLines[#H.logLines]:find("livery part TeslaLiveryMissing: init TestUpgR6.NoSuchFn failed: not found", 1, true) ~= nil
    local na, np = part("TeslaArmor"), part("TeslaLiveryNoInit", { init = false })
    local nv = car({ na, np })
    local log1 = #H.logLines
    local okN, hasN = pcall(A.packInits, nv)
    r6After = {}
    T.UninstallComplete.Armor(nv, na)
    check(okM and hasM == true and loggedM and okN and hasN == true and #H.logLines == log1 and #r6After == 1,
        "missing init function and part without init: no error, both count as pack parts (glassAfter runs), missing function logged")
end
-- 7b: the init's namespace has an __index that throws on unknown keys: found as the engine finds it (rawget), so the
-- lookup runs none of the pack's code; and the lookup itself throwing (Kahlua's rawget walks metatables and can
-- overflow on a loop, KahluaTableImpl.java:83-101) stays inside the pcall. Either way removing the kit does not throw
-- and the good part after it still runs
do
    TestUpgR6Strict = setmetatable({}, { __index = function(_, k) error("no member " .. tostring(k)) end })
    local function remove(name)
        local sa, sp, sg = part("TeslaArmor"), part("TeslaLiveryStrict", { init = name }),
            part("TeslaLiveryGood", { init = "TestUpgR6.InitGood" })
        local sv = car({ part("CabinGlass"), sa, sp, sg })
        local good0, log0 = r6Good, #H.logLines
        r6After = {}
        local okOut = pcall(T.UninstallComplete.Armor, sv, sa)
        local ln = #H.logLines == log0 + 1 and H.logLines[#H.logLines] or ""
        return okOut and r6Good == good0 + 1 and #r6After == 1, ln
    end
    local okIdx, lnIdx = remove("TestUpgR6Strict.InitMissing")
    local keepRawget = rawget
    rawget = function(t, k)
        if t == TestUpgR6Strict then error("stack overflow") end
        return keepRawget(t, k)
    end
    local okRaw, lnRaw = remove("TestUpgR6Strict.InitMissing")
    rawget = keepRawget
    TestUpgR6Strict = nil
    check(okIdx and lnIdx:find("livery part TeslaLiveryStrict: init TestUpgR6Strict.InitMissing failed: not found", 1, true)
        and okRaw and lnRaw:find("failed:", 1, true) and lnRaw:find("stack overflow", 1, true),
        "init namespace whose __index throws, or whose lookup throws: kit removal does not throw, logged once, the next pack part's init runs")
end
-- 8: XTeslaLiveryY and TeslaPushBar are not called by packInits
do
    local ov = car({ part("XTeslaLiveryY", { init = "TestUpgR6.InitWatch" }), part("TeslaPushBar", { init = "TestUpgR6.InitWatch" }) })
    local has = A.packInits(ov)
    check(has == false and r6Watch == 0, "XTeslaLiveryY and TeslaPushBar are not called by packInits")
end
-- 9: T.Init.Armor does not run pack inits
do
    local before = #r6Calls
    r6Armor.item = item("Base.MinidoracatTesla_ArmorOuter")
    T.Init.Armor(r6v, r6Armor)
    check(#r6Calls == before, "T.Init.Armor does not run pack inits (engine runs each part's own init on load)")
end
-- 10: the Cybertruck's roof rack: API.roofRack's three looks and nil; fitting and removing one reruns a pack's own
-- part inits (a plating whose Rack model gives way to the bed rack, as the pack's Init.Plating); removed with such a
-- part: glassAfter once with the rack's part, none without one, none on fitting (Liftgate.lua's install wrapper sends
-- it); an erroring init throws out of neither
do
    local looks = {}
    for _, full in ipairs({ "Base.MinidoracatTesla_RoofRack", "Base.MinidoracatTesla_RoofRackDeck", "Base.MinidoracatTesla_RoofRackBed" }) do
        looks[#looks + 1] = tostring(API.roofRack(car({ part("TeslaRoofRack", { item = item(full) }) })))
    end
    looks[#looks + 1] = tostring(API.roofRack(car({ part("TeslaRoofRack") })))
    looks[#looks + 1] = tostring(API.roofRack(car({ part("TeslaArmor") })))
    looks[#looks + 1] = tostring(API.roofRack(nil))
    check(table.concat(looks, ",") == "RoofRack,RoofRackDeck,RoofRackBed,nil,nil,nil",
        "API.roofRack: basket / platform / bed rack -> their model ids; empty part, no part, nil -> nil")

    local plating = 0
    TestUpgR6.InitPlating = function(veh, p)
        plating = plating + 1
        local api = MinidoracatTeslaAPI
        p:setModelVisible("Rack", not (api.roofRack and api.roofRack(veh) == "RoofRackBed"))
    end
    local rr, pl = part("TeslaRoofRack"), part("TeslaLiveryPlating", { init = "TestUpgR6.InitPlating" })
    local pv = car({ part("CabinGlass"), rr, pl })
    r6After = {}
    rr.item = item("Base.MinidoracatTesla_RoofRack")
    T.InstallComplete.RoofRack(pv, rr)
    local basketOk = plating == 1 and pl.shown.Rack == true and rr.shown.RoofRack == true
    rr.item = item("Base.MinidoracatTesla_RoofRackBed")
    T.InstallComplete.RoofRack(pv, rr)
    local bedOk = plating == 2 and pl.shown.Rack == false and rr.shown.RoofRackBed == true and #r6After == 0
    rr.item = nil
    T.UninstallComplete.RoofRack(pv, rr)
    check(basketOk and bedOk and plating == 3 and pl.shown.Rack == true and rr.shown.RoofRackBed == false
        and #r6After == 1 and r6After[1][1] == pv and #r6After[1][2] == 1 and r6After[1][2][1] == rr,
        "rack fitted (basket, then bed rack) and removed: the pack's init reruns each time, Rack hidden only under the bed rack, glassAfter only on removal, with the rack's part")

    local lone = part("TeslaRoofRack")
    r6After = {}
    T.UninstallComplete.RoofRack(car({ part("CabinGlass"), lone }), lone)
    check(#r6After == 0, "rack removed from a car without a pack part: no glassAfter")

    local br, bb, bp = part("TeslaRoofRack"), part("TeslaLiveryBroken", { init = "TestUpgR6.InitBad" }),
        part("TeslaLiveryPlating", { init = "TestUpgR6.InitPlating" })
    local bv = car({ part("CabinGlass"), br, bb, bp })
    br.item = item("Base.MinidoracatTesla_RoofRackBed")
    local okIn = pcall(T.InstallComplete.RoofRack, bv, br)
    local inOk = okIn and plating == 4 and bp.shown.Rack == false
    r6After = {}
    br.item = nil
    local okOut = pcall(T.UninstallComplete.RoofRack, bv, br)
    check(inOk and okOut and plating == 5 and bp.shown.Rack == true and #r6After == 1,
        "an erroring pack init before a good one: rack fit and removal do not throw, the good init and glassAfter still run")
end
T.Liftgate.glassAfter = savedAfter
TestUpgR6 = nil
