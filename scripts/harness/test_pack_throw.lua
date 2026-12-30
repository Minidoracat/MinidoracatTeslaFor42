-- Pack & Throw (optional) carried capsule: its cargo is real items the engine's recursive searches find (issue #28).
-- The same body twice: without Pack & Throw the engine calls and the results are the ones before the fix (the "capsule"
-- is a bag like any other); with it the cargo is never counted, used up, moved or swapped. Real game: E2E capsule-cargo.
local T = MinidoracatTesla
local check = H.check
require "MinidoracatTesla/DriveUnit" -- with its vanilla classes from test_drive_unit
local DU, K = T.DriveUnit, T.Keys
local MEDIA = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/"

-- ---- containers as ItemContainer.java searches them: a container's own items first, then its bags one by one
local nextId, calls = 90000, {}
local function container(holder)
    local c = { items = {}, holder = holder }
    local function list(t) return { size = function() return #t end, get = function(_, i) return assert(t[i + 1]) end } end
    local function all(from, fn, out, limit) -- with a limit: getSomeRecurse (:1315-1348), done at the last one
        for _, it in ipairs(from.items) do
            calls.looked = (calls.looked or 0) + 1
            if fn(it) then out[#out + 1] = it end
            if limit and #out >= limit then return out end
        end
        for _, it in ipairs(from.items) do
            if it.inv then all(it.inv, fn, out, limit) end
            if limit and #out >= limit then return out end
        end
        return out
    end
    local function first(fn) return all(c, fn, {}, 1)[1] end
    local function calledFor(name) calls[name] = (calls[name] or 0) + 1 end
    function c:getContainingItem() return self.holder end
    function c:getItems() return list(self.items) end
    function c:AddItem(it) it.cont = self; self.items[#self.items + 1] = it; return it end
    function c:Remove(it)
        for i, x in ipairs(self.items) do if x == it then table.remove(self.items, i); it.cont = nil; return end end
    end
    c.DoRemoveItem = c.Remove
    function c:getNumberOfItem(t, _, inside) -- one bag deep (:492-510)
        calledFor("getNumberOfItem")
        local n = 0
        for _, it in ipairs(self.items) do
            if it.ft == t then n = n + 1
            elseif inside and it.inv then n = n + it.inv:getNumberOfItem(t) end
        end
        return n
    end
    function c:getAllTypeRecurse(t)
        calledFor("getAllTypeRecurse")
        return list(all(self, function(it) return it.ft == t end, {}))
    end
    function c:getAllTypeEvalRecurse(t, fn) -- the predicate has to answer true, not only something (:4120-4122)
        calledFor("getAllTypeEvalRecurse")
        return list(all(self, function(it) return it.ft == t and fn(it) == true end, {}))
    end
    function c:getSomeTypeRecurse(t, n)
        calledFor("getSomeTypeRecurse")
        return list(all(self, function(it) return it.ft == t end, {}, n))
    end
    function c:getSomeTypeEvalRecurse(t, fn, n)
        calledFor("getSomeTypeEvalRecurse")
        return list(all(self, function(it) return it.ft == t and fn(it) == true end, {}, n))
    end
    function c:getFirstTypeEvalArgRecurse(t, fn, arg)
        return first(function(it) return it.ft == t and fn(it, arg) == true end)
    end
    function c:getItemWithIDRecursiv(id) return first(function(it) return it.id == id end) end
    function c:containsTypeRecurse(t) return first(function(it) return it.ft == t end) ~= nil end
    function c:haveThisKeyId() return nil end
    return c
end
local function item(ft, o)
    nextId = nextId + 1
    local it = { _class = "InventoryItem", ft = ft, id = nextId, md = {} }
    for k, v in pairs(o or {}) do it[k] = v end
    function it:getFullType() return self.ft end
    function it:getType() return (self.ft:gsub("^Base%.", "")) end
    function it:getID() return self.id end
    function it:getContainer() return self.cont end
    function it:getInventory() return self.inv end
    function it:getOutermostContainer()
        local c = self.cont
        while c and c.holder and c.holder.cont do c = c.holder.cont end
        return c
    end
    function it:hasTag(t) return self.tag ~= nil and self.tag == t end
    function it:getCondition() return 5 end
    function it:getKeyId() return self.keyId or -1 end
    function it:setKeyId(k) self.keyId = k end
    function it:hasModData() return true end
    function it:getModData() return self.md end
    return it
end
local function bag(ft, ...)
    local b = item(ft)
    b.inv = container(b)
    for _, it in ipairs({ ... }) do b.inv:AddItem(it) end
    return b
end
local CAPSULE = "MinidoracatPackThrow.LoadedCapsuleCartoon"
local function count(c, t)
    local n = 0
    for _, it in ipairs(c.items) do if it.ft == t then n = n + 1 end end
    return n
end
local function parts(n)
    local out = {}
    for i = 1, n do out[i] = item(DU.ITEM) end
    return table.unpack(out)
end

-- ---- globals the code under test asks for, put back at the end
local GLOBALS = { "MinidoracatPackThrow", "ItemTag", "sendRemoveItemFromContainer", "sendAddItemToContainer", "instanceItem",
    "VehicleUtils", "ISVehiclePartMenu", "ISTimedActionQueue", "ISPathFindAction", "ISVehicleMenu", "HaloTextHelper",
    "MinidoracatVehicleManagerAPI", "ISStartVehicleEngine", "ISExitVehicle", "ISSwitchVehicleSeat", "ISGrabItemAction",
    "ISInventoryTransferAction", "ISInventoryPane", "ISBaseTimedAction", "getSpecificPlayer", "Events",
    "ISInventoryPaneContextMenu", "ISContextMenu", "ISToolTip", "getItemDisplayName", "ISVehicleMechanics",
    "ISMinidoracatTeslaKeyTap", "ISMinidoracatTeslaPairPhone" }
local before = {}
for _, g in ipairs(GLOBALS) do before[g] = rawget(_G, g) end
MinidoracatPackThrow, MinidoracatVehicleManagerAPI = nil, nil
ItemTag = { WRENCH = "WRENCH", KEY_RING = "KEY_RING" }
sendRemoveItemFromContainer, sendAddItemToContainer = function() end, function() end
instanceItem = function(ft) return item(ft) end
local moved, queued = {}, {}
ISVehiclePartMenu = { toPlayerInventory = function(_, it) moved[#moved + 1] = it end }
ISTimedActionQueue = { add = function(a) queued[#queued + 1] = a end }
getGameTime().getCalender = getGameTime().getCalender or function() return { getTimeInMillis = function() return 0 end } end
ISPathFindAction = { pathToVehicleArea = function() return { Type = "path" } end }
ISVehicleMenu = { onExit = function() end }
-- the client's key checks, loaded into a sink: its events and wraps stay out of later tests
local keysUI, handlers = T.KeysUI, T.ClientCommands
T.ClientCommands = {}
Events = setmetatable({}, { __index = function() return { Add = function() end, Remove = function() end } end })
local function timed(cls) cls.isValid = function() return true end; cls.waitToStart = function() return false end; return cls end
ISBaseTimedAction = { derive = function() return {} end, new = function(cls) return setmetatable({}, { __index = cls }) end }
ISStartVehicleEngine, ISExitVehicle, ISSwitchVehicleSeat = timed({}), timed({ perform = function() end }), timed({})
ISInventoryTransferAction, ISGrabItemAction = { perform = function() end }, { perform = function() end }
ISInventoryPane = { refreshContainer = function() end }
dofile(MEDIA .. "client/MinidoracatTesla/KeysUI.lua")
local UI = T.KeysUI
T.KeysUI, T.ClientCommands = keysUI, handlers

local car = H.vehicle({ x = 100.5, y = 100.5 })
local engine, area = car.parts.Engine, { getW = function() return 1.6 end, getH = function() return 0.86 end }
engine._class = "VehiclePart"
function engine:getArea() return "Engine" end
function car:getMechanicalID() return "M" end
function car:getScript()
    return { getEngineRepairLevel = function() return 6 end, getAreaById = function() return area end,
        getCarModelName = function() return "Tesla Model Y" end }
end
function car:getAreaCenter() return { getX = function() return 100.5 end, getY = function() return 98.5 end } end
car.keyId = 990077
local KEY = "Base.CarKey"

local function mechanic(...)
    local p = H.player({ name = "mech", x = 100.5, y = 98.5 })
    p.inv, p.mech, p.xp = container(), {}, 0
    for _, it in ipairs({ ... }) do p.inv:AddItem(it) end
    function p:getInventory() return self.inv end
    function p:getPerkLevel() return 6 end
    function p:getMechanicsItem(id) return self.mech[id] end
    function p:addMechanicsItem(id) self.mech[id] = true end
    function p:sendObjectChange() end
    return p
end
local function wrench() return item("Base.Wrench", { tag = "WRENCH" }) end
local function repair(p, tool)
    engine.cond = 50
    return ISMinidoracatTeslaRepairDriveUnit:new(p, engine, tool, 300):complete()
end
-- the mechanics window's option clicked: vanilla lists every wrench it finds, the capsule's too before Pack & Throw 0.5.26
local function click(p, ...)
    local wrenches = { ... }
    VehicleUtils = { getItems = function() return nil, { WRENCH = wrenches } end }
    moved, queued = {}, {}
    H.side(true, false)
    DU.onRepair(p, engine)
    H.side(false, true)
    local last = queued[#queued]
    return last and last.item
end
-- the menu itself on `found`, the wrench vanilla's getWrench returns: take and repair offered or not, the repair's tooltip
local function menu(p, found, ...)
    local wrenches = { ... }
    VehicleUtils = { getItems = function() return nil, { WRENCH = wrenches } end }
    p.wrench = found
    local win = { chr = p, playerNum = 0 }
    ISVehicleMechanics.doPartContextMenu(win, engine, 0, 0)
    local o = win.context.options
    return not o[2].notAvailable, not o[3].notAvailable, o[3].toolTip.description
end
ISToolTip = { new = function() return { initialise = function() end, setVisible = function() end } end }
getItemDisplayName = function(t) return t end
-- a phone's menu entry (UI.phoneOption, UI.unpairOption)
ISInventoryPaneContextMenu = { addToolTip = function() return {} end,
    transferIfNeeded = function(_, it) queued[#queued + 1] = { Type = "transfer", item = it } end }
local function menuList()
    return { options = {}, addSubMenu = function() end, addOption = function(self, name, target, fn, a, b)
        local o = { name = name, click = fn and function() return fn(target, a, b) end }
        self.options[#self.options + 1] = o
        return o
    end }
end
ISContextMenu = { getNew = menuList }
local function denied(cmd, p, args)
    local from = #H.sent
    T.ServerCommands[cmd](p, args)
    local m = H.sent[from + 1]
    return m and m.command == "deny" and m.args.reason or nil
end
local function sweepsAsked(p, force)
    local from, n = #H.clientSent, 0
    H.side(true, false)
    UI.checkKeys(p, force)
    H.side(false, true)
    for i = from + 1, #H.clientSent do if H.clientSent[i].command == "keySweep" then n = n + 1 end end
    return n
end
local armor, regBefore = T.Armor, T.Store.get("keyIds")[tostring(car.keyId)]
T.Armor = nil
T.Store.get("keyIds")[tostring(car.keyId)] = "MinidoracatTesla_ModelY"

local ok, err = pcall(function()
    H.side(false, true)
    H.section("a carried capsule without Pack & Throw: a bag like any other, the engine calls as before")
    do
        local box, tool = bag(CAPSULE, parts(5)), wrench()
        local p = mechanic(box, tool, parts(2))
        calls = {}
        check(DU.count(p) == 7 and calls.getNumberOfItem == 2 and not calls.getAllTypeRecurse and not calls.getAllTypeEvalRecurse,
            "count: vanilla's own getNumberOfItem(type, false, true), 2 + 5")
        check(repair(p, tool) == true and engine.cond == 57 and count(p.inv, DU.ITEM) == 0 and count(box.inv, DU.ITEM) == 0,
            "repair: 50 -> 57 with all seven")
        check(calls.getSomeTypeRecurse == 1 and not calls.getAllTypeRecurse and not calls.getAllTypeEvalRecurse
            and not calls.getSomeTypeEvalRecurse, "... taken with vanilla's own getSomeTypeRecurse(type, 7), no Lua filter over the items")
        p = mechanic(parts(1))
        for _ = 1, 20 do p.inv:AddItem(bag("Base.Bag_Schoolbag", parts(3))) end
        calls = {}
        check(click(p, tool) == tool and #moved == 2 and calls.looked == 1 and calls.getSomeTypeRecurse == 1,
            "the click stops at the first part, the 20 bags behind it not searched")
        p = mechanic(bag("Base.Bag_Schoolbag", bag("Base.Bag_Schoolbag", parts(1))), tool)
        check(DU.count(p) == 0, "a part in a bag in a bag: not counted, as vanilla")
        check(select(2, menu(mechanic(tool, parts(1)), tool)) == true, "the menu takes the wrench vanilla found")
        local mine, theirs = item(KEY, { keyId = car.keyId }), item(KEY, { keyId = car.keyId })
        p = mechanic(bag("Base.Bag_Schoolbag", theirs), mine)
        check(sweepsAsked(p) == 1 and UI.swapPending(p, car) == true and K.sweep(p) == 2 and mine.cont == nil and theirs.cont == nil
            and UI.swapPending(p, car) == false, "car keys: loose and in a bag both asked about, waited for and swapped")
    end

    -- set only now, after every file of the MOD: whether it is there is asked at each use, not at load
    MinidoracatPackThrow = { inCapsule = function(it)
        local c = it and it:getContainer()
        while c and c.holder do
            if c.holder.ft == CAPSULE then return true end
            c = c.holder:getContainer()
        end
        return false
    end }
    H.section("a carried capsule with Pack & Throw: its cargo is left alone")
    do
        local function cargo() return bag(CAPSULE, bag("Base.Bag_DuffelBag", parts(2)), parts(3)) end
        local function left(box) return count(box.inv, DU.ITEM) + count(box.inv.items[1].inv, DU.ITEM) end
        local box, tool = cargo(), wrench()
        local p = mechanic(box, tool)
        check(DU.count(p) == 0 and not DU.canRepair(p, engine, tool), "only the capsule has parts: none counted, the repair not offered")
        check(repair(p, tool) == false and engine.cond == 50 and left(box) == 5 and H.logLines[#H.logLines]:find("why=parts", 1, true),
            "... and the server refuses it (why=parts), 50 stays 50, cargo 5 of 5")
        p = mechanic(box, tool, parts(2))
        check(DU.count(p) == 2 and repair(p, tool) == true and engine.cond == 52 and count(p.inv, DU.ITEM) == 0 and left(box) == 5,
            "two of one's own, loose: 50 -> 52, both used, cargo 5 of 5")
        local pouch = bag("Base.Bag_Schoolbag", parts(2))
        p = mechanic(bag("Base.Bag_Hiking", box), tool, pouch) -- the capsule in a bag, ahead of one's own in another
        local own = pouch.inv.items[1]
        check(click(p, tool) == tool and #moved == 2 and moved[2] == own, "two in a bag behind the capsule: the click carries one's own part")
        check(repair(p, tool) == true and engine.cond == 52 and count(pouch.inv, DU.ITEM) == 0 and left(box) == 5,
            "... 50 -> 52, both used, cargo 5 of 5")
        p = mechanic(cargo(), tool, bag("Base.Bag_Schoolbag", bag("Base.Bag_Schoolbag", parts(1))))
        check(DU.count(p) == 0, "one's own part in a bag in a bag: not counted, as without Pack & Throw")
        box = cargo()
        p = mechanic(box, tool, parts(3))
        engine.cond = 99
        check(ISMinidoracatTeslaRepairDriveUnit:new(p, engine, tool, 300):complete() == true and engine.cond == 100
            and count(p.inv, DU.ITEM) == 2 and left(box) == 5, "99 -> 100 with one of three: two left, cargo 5 of 5")
        H.side(false, false) -- single player: no server check, the menu's numbers only
        p = mechanic(box, tool)
        repair(p, tool)
        check(engine.cond == 50 and left(box) == 5, "single player, only the capsule has parts: 50 stays 50, cargo 5 of 5")
        H.side(false, true)
        local theirs = wrench()
        box = bag(CAPSULE, theirs)
        p = mechanic(box, parts(1))
        local take, fix, text = menu(p, theirs, theirs)
        check(not take and not fix and text:find("Base.Wrench 0/1", 1, true) ~= nil,
            "only the capsule has a wrench: take and repair greyed, the tooltip says 0/1")
        p = mechanic(box, tool, parts(1))
        take, fix, text = menu(p, theirs, theirs, tool)
        check(take and fix and text:find("Base.Wrench 1/1", 1, true) ~= nil, "... one's own behind it: both offered, 1/1")
        engine.cond = 90
        check(ISMinidoracatTeslaTakeDriveUnitParts:new(p, engine, theirs, 300):complete() == false and engine.cond == 90
            and H.logLines[#H.logLines]:find("why=wrench", 1, true), "the server refuses a take with the capsule's wrench")
        check(click(p, theirs, tool) == tool and moved[1] == tool, "the capsule's wrench listed first: one's own is taken")
        check(click(p, theirs) == nil and #moved == 0, "only the capsule has a wrench: nothing queued")
        check(repair(p, theirs) == false and engine.cond == 50 and count(p.inv, DU.ITEM) == 1
            and H.logLines[#H.logLines]:find("why=wrench", 1, true), "... and the server refuses it (why=wrench), no part used")
    end
    do
        local theirs = item(KEY, { keyId = car.keyId })
        local box = bag(CAPSULE, theirs)
        local p = mechanic(box)
        check(sweepsAsked(p, true) == 0 and K.sweep(p) == 0 and box.inv.items[1] == theirs,
            "a car key only in the cargo: not asked about, not swapped, the same item")
        local mine = p.inv:AddItem(item(KEY, { keyId = car.keyId }))
        check(sweepsAsked(p) == 1 and UI.swapPending(p, car) == true, "one's own too: asked about, a start waits for it")
        check(K.sweep(p) == 1 and mine.cont == nil and count(p.inv, K.CARD) == 1 and box.inv.items[1] == theirs,
            "... swapped for a key card, the cargo's key the same item")
        check(UI.swapPending(p, car) == false, "... and the start goes: the cargo's key, never swapped, does not hold it")
        p.inv:Remove(box) -- unpacked; the key taken out of the car
        box.inv:Remove(theirs)
        p.inv:AddItem(theirs)
        check(sweepsAsked(p) == 1 and K.sweep(p) == 1 and count(p.inv, K.CARD) == 2 and theirs.cont == nil,
            "the car unpacked, its key taken: asked about and swapped as any other")
    end
    do -- pairing and unpairing put a new item in the old one's place
        local card, theirs = item(K.CARD, { keyId = car.keyId }), item(K.PHONE)
        local box = bag(CAPSULE, theirs)
        local p = mechanic(card, box)
        local function pair(phone)
            local ctx = menuList()
            queued = {}
            local from = #H.clientSent
            H.side(true, false)
            UI.phoneOption(p, ctx, phone).click()
            H.side(false, true)
            local m = H.clientSent[from + 1]
            return m and m.command, queued[1]
        end
        p.vehicle = car
        local sent, first = pair(theirs)
        check(sent == nil and first and first.Type == "transfer" and first.item == theirs,
            "a phone in the cargo: pairing takes it out first (Pack & Throw refuses that, or lets it)")
        check(denied("phonePair", p, { vid = car:getId(), id = theirs.id }) == "NO_PHONE" and box.inv.items[1] == theirs,
            "... asked anyway: the server refuses it (NO_PHONE), the same item")
        local mine = p.inv:AddItem(item(K.PHONE))
        sent, first = pair(mine)
        check(sent == "phonePair" and first == nil and denied("phonePair", p, { vid = car:getId(), id = mine.id }) == nil
            and mine.cont == nil and count(p.inv, K.PHONE_KEY) == 1, "one's own phone: paired as before")
        p.vehicle = nil
        local key = item(K.PHONE_KEY, { keyId = car.keyId })
        box.inv:Remove(theirs)
        box.inv:AddItem(key)
        check(UI.unpairOption(p, menuList(), key).notAvailable == true
            and denied("phoneUnpair", p, { id = key.id, key = car.keyId }) == "NO_PHONE_KEY" and box.inv.items[1] == key,
            "a phone key in the cargo: Remove from phone greyed, the server refuses it, the same item")
        local own = p.inv.items[#p.inv.items]
        p.inv:Remove(own)
        check(K.phoneKeyFor(p, car.keyId) == key, "... and it still counts as carried (unchanged)")
        p.inv:AddItem(own)
        check(own.ft == K.PHONE_KEY and not UI.unpairOption(p, menuList(), own).notAvailable
            and denied("phoneUnpair", p, { id = own.id, key = car.keyId }) == nil and count(p.inv, K.PHONE) == 1,
            "one's own phone key: removed as before")
    end
end)
T.Armor = armor
T.Store.get("keyIds")[tostring(car.keyId)] = regBefore
H.removeVehicle(car)
for _, g in ipairs(GLOBALS) do rawset(_G, g, before[g]) end
if not ok then error(err, 0) end
