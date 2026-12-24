-- Key card and phone key: CarKey -> key card swap, tap rules and the raw keyTap command, phone pairing, walk-away lock
-- conditions, phone loot injection.
local F = dofile("scripts/harness/park_fakes.lua")
local check = (H and H.check) or function(ok, label) print((ok and "  PASS  " or "  FAIL  ") .. label); if not ok then error(label) end end

require "MinidoracatTesla/Core"
require "MinidoracatTesla/ParkModes"
require "MinidoracatTesla/Battery"
require "MinidoracatTesla/Inbox"
require "MinidoracatTesla/Sentry"
local T = MinidoracatTesla
local S = T.Sentry
local statsBefore = { flashes = S.stats.flashes, tickAdds = S.stats.tickAdds, tickRemoves = S.stats.tickRemoves }

-- ------------------------------------------------------------------ items and containers (vanilla semantics)
local nextItem = 1000
local function item(ft, keyId)
    local it = { ft = ft, keyId = keyId or -1, id = nextItem }
    nextItem = nextItem + 1
    function it:getFullType() return self.ft end
    function it:getType() return (self.ft:gsub("^Base%.", "")) end
    function it:getKeyId() return self.keyId end
    function it:setKeyId(k) self.keyId = k end
    function it:getID() return self.id end
    function it:getDisplayName() return self.name or self.ft end -- unnamed on a dedicated server: the full type (tesla-keys-1026e)
    function it:setName(n) self.name = n end
    function it:isCustomName() return self.custom == true end
    function it:getContainer() return self.cont end
    function it:hasModData() return self.md ~= nil end
    function it:getModData() self.md = self.md or {}; return self.md end
    function it:hasTag() return false end
    function it:getInventory() return self.inv end
    return it
end
local function typeIs(it, t) return it.ft == t or it:getType() == t end
local function jlist(t) return { size = function() return #t end, get = function(_, i) return t[i + 1] end } end

local container
local function walk(c, fn)
    for _, it in ipairs(c.items) do
        if fn(it) then return it end
        if it.inv then local r = walk(it.inv, fn); if r then return r end end
    end
end
container = function(...)
    local c = { items = {} }
    function c:AddItem(it) it.cont = self; self.items[#self.items + 1] = it; return it end
    function c:Remove(it)
        for i, x in ipairs(self.items) do if x == it then table.remove(self.items, i); it.cont = nil; return end end
    end
    function c:getFirstTypeEvalArgRecurse(t, fn, arg) return walk(self, function(it) return typeIs(it, t) and fn(it, arg) end) end
    function c:containsTypeRecurse(t) return walk(self, function(it) return typeIs(it, t) end) ~= nil end
    function c:getAllTypeRecurse(t)
        local out = {}
        walk(self, function(it) if typeIs(it, t) then out[#out + 1] = it end end)
        return jlist(out)
    end
    function c:getItemWithIDRecursiv(id) return walk(self, function(it) return it.id == id end) end
    function c:getItemWithID(id) for _, it in ipairs(self.items) do if it.id == id then return it end end end
    function c:getItems() return jlist(self.items) end
    -- ItemContainer.java:3302-3316: loose keys and keyrings only, not wallets or bags
    function c:haveThisKeyId(id)
        for _, it in ipairs(self.items) do
            if it.keyId == id and it.isKey then return it end
            if it.ft == "Base.KeyRing" and it.inv then local r = it.inv:haveThisKeyId(id); if r then return r end end
        end
    end
    for _, it in ipairs({ ... }) do c:AddItem(it) end
    return c
end
local function bag(ft, ...)
    local b = item(ft)
    b.inv = container(...)
    return b
end
local function key(ft, keyId) local k = item(ft, keyId); k.isKey = true; return k end

ItemTag = ItemTag or { KEY_RING = "KeyRing" }
local sentPackets = { add = 0, remove = 0 }
getItemNameFromFullType = function(ft) return "ItemName_" .. ft end
instanceItem = function(ft) return key(ft) end
sendAddItemToContainer = function() sentPackets.add = sentPackets.add + 1 end
sendRemoveItemFromContainer = function(c, it) sentPackets.remove = sentPackets.remove + 1; sentPackets.lastRemove = { c, it } end
local sounds = {}
playServerSound = function(name) sounds[#sounds + 1] = name end

-- ------------------------------------------------------------------ vehicle with doors, players with positions
local function door(id)
    local p = { id = id, d = { locked = false, open = false, broken = false } }
    function p:getId() return self.id end
    function p:getArea() return self.area end
    function p:getDoor() return self.doorObj end
    function p:getInventoryItem() return {} end
    local d = p.d
    p.doorObj = {
        isLocked = function() return d.locked end, setLocked = function(_, b) d.locked = b end,
        isOpen = function() return d.open end, setOpen = function(_, b) d.open = b end,
        isLockBroken = function() return d.broken end,
    }
    return p
end
local function tesla(o)
    local v = F.track(F.vehicle(o))
    v.doors = { door("DoorFrontLeft"), door("DoorFrontRight"), door("DoorRearLeft"), door("DoorRearRight") }
    v.doors[1].area = "SeatFrontLeft"
    v.trunk, v.frunk = door("TrunkDoor"), door("EngineDoor")
    v.parts.TrunkDoor, v.parts.EngineDoor = v.trunk, v.frunk
    v.doorTx = 0
    local all = {}
    for _, p in pairs(v.parts) do all[#all + 1] = p end
    for _, d in ipairs(v.doors) do all[#all + 1] = d end
    for _, p in ipairs(all) do p.getVehicle = p.getVehicle or function() return v end end
    function v:getPassengerDoor(seat) return self.doors[seat + 1] end
    function v:getMaxPassengers() return 4 end
    function v:getPartCount() return #all end
    function v:getPartByIndex(i) local p = all[i + 1]; p.getDoor = p.getDoor or function() return nil end; return p end
    function v:areAllDoorsLocked()
        for _, d in ipairs(self.doors) do if not d.d.locked then return false end end
        return true
    end
    function v:transmitPartDoor() self.doorTx = self.doorTx + 1 end
    function v:canUnlockDoor(part, chr) -- BaseVehicle.java:1287-1314 (child window left out): seated, or the key in hand
        return part.d.locked and not part.d.broken
            and (self:getSeat(chr) ~= -1 or chr:getInventory():haveThisKeyId(self.keyId) ~= nil)
    end
    function v:toggleLockedDoor(part, chr, locked) -- BaseVehicle.java:1242-1256 (unlocking only here)
        if not locked and self:canUnlockDoor(part, chr) then part:getDoor():setLocked(false) end
    end
    function v:getColorHue() return 0.6 end -- Liftgate's shell bits: no door open in these checks
    function v:getColorSaturation() return 0.5 end
    function v:getColorValue() return 0.5 end
    function v:setColorHSV() end
    function v:getAreaCenter(area)
        if area ~= "SeatFrontLeft" then return nil end
        return { getX = function() return self.x - 1 end, getY = function() return self.y end }
    end
    function v:getCurrentKey() return self.ignitionKey end
    function v:isEngineStarted() return self.starting == true end -- Starting..StartingSuccess (VehicleEngine.java:365-370)
    function v:getZ() return self.z or 0 end
    function v:getDebugZ() return self.dz or self.z or 0 end
    function v:getSquare() return { getZ = function() return self.z or 0 end } end
    return v
end

local function player(name, inv, x, y, num)
    local p = H.player({ name = name, x = x, y = y, num = num })
    p.inv = inv
    function p:getInventory() return self.inv end
    return p
end

H.stub("Vehicles/TimedActions/ISUnlockVehicleDoor") -- park_fakes made the class; Keys.lua wraps new(), start() and complete()
local unlockBefore = { new = ISUnlockVehicleDoor.new, start = ISUnlockVehicleDoor.start, complete = ISUnlockVehicleDoor.complete,
    stop = ISUnlockVehicleDoor.stop } -- restored at the end
-- vanilla's unlock (ISUnlockVehicleDoor.lua:22-96): SP toggles the lock in start() and stops when it stays locked
-- (forceStop -> stop()); complete() toggles it (the server in MP, SP again after start) and says whether it unlocked.
-- Under it whatever an earlier test's load put there (Sentry's hook).
local unlockUnder = ISUnlockVehicleDoor.complete
function ISUnlockVehicleDoor.new(cls, character, part)
    return setmetatable({ character = character, part = part, vehicle = part and part:getVehicle() }, { __index = cls })
end
function ISUnlockVehicleDoor.start(self)
    if isClient() or isServer() then return end
    self.vehicle:toggleLockedDoor(self.part, self.character, false)
    if self.part:getDoor():isLocked() then self:stop() end
end
local function vanillaUnlockStop(self) self.stopped = true end -- vanilla: the lock sound, then the queue dropped
ISUnlockVehicleDoor.stop = vanillaUnlockStop
function ISUnlockVehicleDoor.complete(self)
    unlockUnder(self)
    self.vehicle:toggleLockedDoor(self.part, self.character, false)
    self.vehicle:transmitPartDoor(self.part)
    return not self.part:getDoor():isLocked()
end
-- vanilla's open (ISOpenVehicleDoor.lua:61-154): opens an unlocked door (the harness's fake under Sentry's hook), then
-- the alarm of a never-entered car unless the opener holds the key it sees or the key is in the ignition, and the car
-- counts as entered. new() and isValidStart() (ISBaseTimedAction's: true) for Keys.lua to wrap. Off after this test.
local vanillaOpen, openUnder = true, ISOpenVehicleDoor.complete
function ISOpenVehicleDoor.complete(self)
    local r = openUnder(self)
    if not vanillaOpen then return r end
    local veh = self.vehicle
    if not veh:isPreviouslyEntered() then
        if not (self.character:getInventory():haveThisKeyId(veh:getKeyId()) or veh:isKeysInIgnition()) and veh:isAlarmed() then
            veh:triggerAlarm()
        end
        veh:setPreviouslyEntered(true)
    end
    return true
end
function ISOpenVehicleDoor.new(cls, character, vehicle, part)
    return setmetatable({ character = character, vehicle = vehicle, part = part }, { __index = cls })
end
function ISOpenVehicleDoor.isValidStart() return true end
-- vanilla ISStartVehicleEngine:complete (ISStartVehicleEngine.lua:26-44): haveKey from haveThisKeyId only
H.stub("Vehicles/TimedActions/ISStartVehicleEngine")
ISStartVehicleEngine = { waitToStart = function() return false end, complete = function(self) -- (ISBaseTimedAction's)
    local veh = self.character:getVehicle()
    veh:tryStartEngine(self.character:getInventory():haveThisKeyId(veh:getKeyId()) ~= nil)
    return true
end }
require "MinidoracatTesla/Keys"
-- server side of Liftgate.lua (lockLids, relock, the vanilla lock wraps): an earlier test may have loaded it as a client.
-- It wraps the harness's vanilla actions; the plain ones go back at the end for the tests after this one.
local ACTIONS = { "ISOpenVehicleDoor", "ISCloseVehicleDoor", "ISLockDoors", "ISLockVehicleDoor" }
local plain = {}
for _, n in ipairs(ACTIONS) do plain[n] = _G[n].complete end
dofile("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/shared/MinidoracatTesla/Liftgate.lua")
require "MinidoracatTesla/KeyActions"
local K = T.Keys
local cmds = T.ServerCommands
local function lastDeny() local m = F.lastSent("deny"); return m and m.args.reason end

-- ------------------------------------------------------------------ registry and the CarKey swap
local v = tesla({ pct = 80 })
local other = F.track(F.vehicle({}))
function other:getScriptName() return "Base.CarNormal" end
F.fire("OnSpawnVehicleEnd", v)
F.fire("OnSpawnVehicleEnd", other)
local reg = T.Store.get("keyIds")
check(reg[tostring(v.keyId)] == "MinidoracatTesla_ModelY", "registry: a loaded Tesla's keyId is recorded with its model name")
check(reg[tostring(other.keyId)] == nil, "registry: other cars are not recorded")
check(H.moddata.MinidoracatTesla_KeyIds == nil and H.gos[T.Store.SYSTEM].md.keyIds == reg,
    "registry: in the server-only store, no Global ModData table a client could request")

local served = {} -- items the server made, named by the client further down (KeysUI UI.nameOf)
local teslaKey, plainKey = key("Base.CarKey", v.keyId), key("Base.CarKey", other.keyId)
local wallet = bag("Base.Wallet", teslaKey)
local ownerInv = container(wallet, plainKey)
local owner = player("owner", ownerInv, v.x - 1, v.y)
-- seated, driving: the inventory's key swaps, except this car's while its motor starts with the ignition empty (the
-- client moves its own copy in when the Starting state arrives, KeyActions K.sweep)
owner.vehicle, v.driver, v.starting = v, owner, true
cmds.keySweep(owner, {})
check(teslaKey.cont == wallet.inv, "sweep: the driver's key waits while the motor starts with the ignition empty")
v.starting = false
cmds.keySweep(owner, {})
local card = wallet.inv.items[1]
check(card and card.ft == K.CARD and card.keyId == v.keyId, "sweep: seated, motor off: the Tesla key became a key card with the same keyId")
check(card and card.cont == wallet.inv and teslaKey.cont == nil, "sweep: swapped in place (still in the wallet)")
check(card and card.name == nil and card.md[K.PAIRED_CARS][1] == "MinidoracatTesla_ModelY",
    "sweep: left unnamed (the client names it in its language), the car model in teslaCars")
served.card = card
check(plainKey.cont == ownerInv and plainKey.ft == "Base.CarKey", "sweep: other cars' keys untouched")
check(sentPackets.add == 1 and sentPackets.remove == 1, "sweep: one remove and one add packet")
cmds.keySweep(owner, {})
check(sentPackets.add == 1, "sweep: nothing left to swap the second time")
owner.vehicle, v.driver = nil, nil
-- what the wait leaves alone: another Tesla's key, and this car's once its key cannot go in
do
    local v2 = tesla({ pct = 50 })
    F.fire("OnSpawnVehicleEnd", v2)
    local theirs = key("Base.CarKey", v2.keyId)
    local inv = container(theirs)
    local p = player("driver2", inv, v.x, v.y)
    p.vehicle, v.driver, v.starting = v, p, true
    local mine = inv:AddItem(key("Base.CarKey", v.keyId))
    cmds.keySweep(p, {})
    check(mine.cont == inv and theirs.cont == nil, "sweep wait: only this car's key waits, another Tesla's becomes a card")
    inv:Remove(mine)
    local cases = {
        { "the ignition already holds a key", function() v.ignition = true end },
        { "a hotwired car (no key goes in)", function() v.hotwired = true end },
        { "a passenger", function() v.driver = nil end },
        { "the motor running", function() v.starting, v.running = false, true end },
    }
    for _, c in ipairs(cases) do
        v.driver, v.starting, v.ignition, v.hotwired, v.running = p, true, false, false, false
        c[2]()
        local k = inv:AddItem(key("Base.CarKey", v.keyId))
        cmds.keySweep(p, {})
        check(k.cont == nil, "sweep wait: " .. c[1] .. " -> swapped")
    end
    v.driver, v.starting, v.ignition, v.hotwired, v.running = nil, false, false, false, false
end

-- vanilla "vehicle" commands, looked at a tick later (after vanilla's own handler)
do
    local inv = container()
    local p = player("admin", inv, v.x, v.y)
    inv:AddItem(key("Base.CarKey", v.keyId)) -- what vanilla getKey adds (VehicleCommands.lua:317-327)
    H.fire("OnClientCommand", "vehicle", "getKey", p, { vehicle = v:getId() })
    H.fire("OnTick")
    check(inv.items[1].ft == "Base.CarKey", "admin Get Key without the cheat right: no sweep (vanilla gave nothing)")
    p._admin = true
    H.fire("OnClientCommand", "vehicle", "getKey", p, { vehicle = v:getId() })
    check(inv.items[1].ft == "Base.CarKey", "admin Get Key: nothing inside vanilla's dispatch")
    H.fire("OnTick")
    check(inv.items[1].ft == K.CARD, "admin Get Key: swapped a tick later (no client action asks)")
    -- ghost guard: the client's start beat the swap; vanilla putKeyInIgnition took the first key with the keyId out
    -- of the inventory (haveThisKeyId: loose keys, then key rings) and put the client's old CarKey in
    -- (BaseVehicle.java:8726-8727); the client still holds the key vanilla took
    local function vanillaPut(sender, old)
        local taken = sender:getInventory():haveThisKeyId(old.keyId)
        taken.cont:Remove(taken)
        H.fire("OnClientCommand", "vehicle", "putKeyInIgnition", sender, { key = old, container = -1 })
        H.fire("OnTick")
        return taken
    end
    local getKeyCard = inv.items[1]
    inv:Remove(getKeyCard) -- (one key of the car first: vanilla takes our new card)
    local old = inv:AddItem(key("Base.CarKey", v.keyId))
    old._class = "Key"
    cmds.keySweep(p, {})
    local card = inv.items[#inv.items]
    local removes, ghosts = sentPackets.remove, K.stats.ghosts
    local other = player("other", container(), v.x, v.y)
    H.fire("OnClientCommand", "vehicle", "putKeyInIgnition", other, { key = old, container = -1 })
    H.fire("OnTick")
    check(sentPackets.remove == removes, "ghost guard: another player naming my old key's id -> nothing")
    local taken = vanillaPut(p, old)
    local last = sentPackets.lastRemove
    check(taken == card and sentPackets.remove == removes + 1 and K.stats.ghosts == ghosts + 1 and last[1] == inv
        and last[2] == card, "ghost guard: the card vanilla took out is removed on the client too (that card, its container)")
    H.fire("OnClientCommand", "vehicle", "putKeyInIgnition", p, { key = old, container = -1 })
    H.fire("OnTick")
    check(sentPackets.remove == removes + 1, "ghost guard: once per swap")
    -- two keys of the car (order: card, CarKey): the new card goes last, vanilla takes the other one
    inv:AddItem(getKeyCard)
    local old2 = inv:AddItem(key("Base.CarKey", v.keyId))
    old2._class = "Key"
    cmds.keySweep(p, {})
    local card2 = inv.items[#inv.items]
    removes = sentPackets.remove
    taken = vanillaPut(p, old2)
    last = sentPackets.lastRemove
    check(taken == getKeyCard and sentPackets.remove == removes + 1 and last[2] == getKeyCard and card2.cont == inv,
        "ghost guard: vanilla took the car's other card -> that one is removed on the client, the new card stays")
    -- in a key ring: vanilla takes it from the ring, the remove names the ring
    inv:Remove(card2)
    local ring = bag("Base.KeyRing", key("Base.CarKey", v.keyId))
    local old3 = ring.inv.items[1]
    old3._class = "Key"
    inv:AddItem(ring)
    cmds.keySweep(p, {})
    local card3 = ring.inv.items[1]
    removes = sentPackets.remove
    taken = vanillaPut(p, old3)
    last = sentPackets.lastRemove
    check(taken == card3 and sentPackets.remove == removes + 1 and last[1] == ring.inv and last[2] == card3,
        "ghost guard: a card in a key ring -> removed from that ring on the client")
    -- any Key with the keyId (a vanilla Base.Key1 here), first in the order: vanilla takes it
    ring.inv:Remove(card3)
    inv:Remove(ring)
    local house = key("Base.Key1", v.keyId)
    inv:AddItem(house)
    local old4 = inv:AddItem(key("Base.CarKey", v.keyId))
    old4._class = "Key"
    cmds.keySweep(p, {})
    removes = sentPackets.remove
    taken = vanillaPut(p, old4)
    last = sentPackets.lastRemove
    check(taken == house and sentPackets.remove == removes + 1 and last[2] == house,
        "ghost guard: vanilla took another Key type with the keyId -> removed on the client too")
    local plain = key("Base.CarKey", v.keyId)
    plain._class = "Key"
    removes = sentPackets.remove
    H.fire("OnClientCommand", "vehicle", "putKeyInIgnition", p, { key = plain, container = -1 })
    H.fire("OnTick")
    check(sentPackets.remove == removes, "ghost guard: a key we never swapped -> nothing")
end

-- ------------------------------------------------------------------ tap rules (card in the wallet counts)
local ok, why = K.canTap(owner, v)
check(ok == true, "tap: card in the wallet, at the driver door -> ok (" .. tostring(why) .. ")")
owner.x = v.x - 4
ok, why = K.canTap(owner, v)
check(not ok and why == "TOO_FAR", "tap: 3 tiles from the reader -> TOO_FAR")
owner.x = v.x - 1
owner.vehicle = v
ok, why = K.canTap(owner, v)
check(not ok and why == "NOT_OUTSIDE", "tap: from the seat -> NOT_OUTSIDE")
owner.vehicle = nil
local thief = player("thief", container(key("Base.CarKey", v.keyId)), v.x - 1, v.y)
ok, why = K.canTap(thief, v)
check(not ok and why == "NO_KEY_CARD", "tap: a plain CarKey is not a card -> NO_KEY_CARD")

-- raw keyTap from a player without the card: denied, doors unchanged, no flash
F.sent = {}
local flashes0 = S.stats.flashes
cmds.keyTap(player("stranger", container(), v.x - 1, v.y), { vid = v:getId() })
check(lastDeny() == "NO_KEY_CARD" and not v.doors[1].d.locked and S.stats.flashes == flashes0,
    "keyTap raw command without a card: denied, nothing locked, no flash")
cmds.keyTap(owner, { vid = v:getId() + 0.5 })
check(lastDeny() == "NO_VEHICLE", "keyTap: fractional vid -> NO_VEHICLE")

-- owner taps: lock all four doors and the trunk, one flash (2 toggles), beep; tap again: unlock, two flashes
v.doors[3].d.broken = true
local onlineBefore = F.online
local farAway = player("faraway", container(), v.x + K.CHIRP_TILES + 1, v.y)
-- the owner's split-screen guest beside it: the same client (online id slot * 4 + 1), which plays a chirp per packet
local guest = player("guest", container(), v.x - 1, v.y + 1, 1)
guest.oid = owner.oid + 1
F.online = { owner, guest, farAway }
F.sent = {}
local beeps0 = #sounds
cmds.keyTap(owner, { vid = v:getId() })
local lockedAll = v.doors[1].d.locked and v.doors[2].d.locked and v.doors[4].d.locked and v.trunk.d.locked
check(lockedAll and not v.doors[3].d.locked, "keyTap: locks every door and the trunk, skips a broken lock")
check(v.frunk.d.locked, "keyTap: the frunk lid locks with the car (a stranger's vanilla Open Hood stays shut)")
local chirp = F.lastSent("keyChirp")
local chirpsTo = 0
for _, m in ipairs(F.sent) do if m.cmd == "keyChirp" then chirpsTo = chirpsTo + 1 end end
check(S.stats.flashes == flashes0 + 1 and chirp and chirp.to == "owner" and chirp.args.vid == v:getId() and chirpsTo == 1
    and #sounds == beeps0, "keyTap lock: flash + horn chirp once per client within CHIRP_TILES (not again for the "
    .. "split-screen guest on the owner's client), no playServerSound")
v.headlights = false
v.toggles = 0
F.runTicks(50, 450)
check(v.toggles == 2 and v.headlights == false and F.handlers("OnTick") == 0, "keyTap lock: one flash (2 toggles), lights restored, OnTick removed")
v.doors[3].d.broken = false
v.doors[3].d.locked = true
v.parts.GasTank:getModData().sentry = { by = "owner", at = F.hours, kwh = 50, since = F.hours }
cmds.keyTap(owner, { vid = v:getId() })
check(not v.doors[1].d.locked and not v.trunk.d.locked and not v.frunk.d.locked, "keyTap again: unlocks, the frunk lid too")
check(sounds[#sounds] == K.SOUND and #sounds == beeps0 + 1, "keyTap unlock: KeyAlert beep (playServerSound), no chirp")
F.online = onlineBefore
v.toggles = 0
F.runTicks(50, 450)
check(v.toggles == 4, "keyTap unlock: two flashes (4 toggles)")
check(v.parts.GasTank:getModData().sentry == nil, "keyTap unlock: the owner's card disarms sentry")

-- VehicleManager present: the tap also needs its PASSENGER right, like the app's lock / unlock (Remote.lua VM_CODES):
-- a card picked up off the floor does not open a car claimed by someone else, nor disarm its sentry
local asked = {}
MinidoracatVehicleManagerAPI = { canUse = function(p, _, code, ctx)
    asked[#asked + 1] = code .. "/" .. tostring(ctx and ctx.mod)
    if p == owner and code == "PASSENGER" then return true, "OWNER" end
    return false, "NOT_SHARED"
end }
cmds.keyTap(owner, { vid = v:getId() }) -- lock it again, the owner's right
check(v.doors[1].d.locked and asked[1] == "PASSENGER/" .. T.MODULE, "VehicleManager: the owner's tap asks PASSENGER and locks")
v.parts.GasTank:getModData().sentry = { by = "owner", at = F.hours, kwh = 50, since = F.hours }
local finder = player("finder", container(item(K.CARD, v.keyId)), v.x - 1, v.y)
local f0 = S.stats.flashes
F.sent = {}
cmds.keyTap(finder, { vid = v:getId() })
check(lastDeny() == "NOT_OWNER" and v.doors[1].d.locked and v.trunk.d.locked and v.frunk.d.locked
    and S.stats.flashes == f0 and v.parts.GasTank:getModData().sentry ~= nil,
    "VehicleManager: a found card on a car claimed by someone else -> NOT_OWNER, still locked, no flash, sentry kept")
MinidoracatVehicleManagerAPI.canUse = function() return false, "RENT_LOCKED" end
cmds.keyTap(finder, { vid = v:getId() })
check(lastDeny() == "RENT_LOCKED" and v.doors[1].d.locked, "VehicleManager: its own reason (rent locked) passes through")
MinidoracatVehicleManagerAPI.canUse = function() return true, "UNCLAIMED" end
cmds.keyTap(finder, { vid = v:getId() })
check(not v.doors[1].d.locked, "VehicleManager: an unclaimed car -> the card is enough, as without VehicleManager")
MinidoracatVehicleManagerAPI = nil
v.parts.GasTank:getModData().sentry = nil
F.runTicks(50, 450)

-- ------------------------------------------------------------------ the lids lock with the car, every way it locks
H.section("frunk lid and liftgate follow the car lock")
local function allDoors(b) for _, d in ipairs(v.doors) do d.d.locked = b end end
v.frunk.d.broken = true
K.setLocked(v, true)
check(not v.frunk.d.locked and v.trunk.d.locked, "a broken frunk lock is never locked (it could not open again)")
v.frunk.d.broken = false
K.setLocked(v, false)
v.trunk.d.locked, v.trunk.d.broken = true, true -- a world-spawn liftgate jammed locked (Vehicles.Create.TrunkDoor)
K.setLocked(v, false)
check(not v.trunk.d.locked, "a liftgate jammed locked still unlocks with the car (as setTrunkLocked did)")
v.trunk.d.broken = false
ISLockDoors.complete({ vehicle = v, locked = true, character = owner }) -- inside: vanilla "Lock Doors"
check(v:areAllDoorsLocked() and v.frunk.d.locked and v.trunk.d.locked, "vanilla Lock Doors inside: the lids lock too")
ISLockDoors.complete({ vehicle = v, locked = false, character = owner })
check(not v.frunk.d.locked and not v.trunk.d.locked, "vanilla Unlock Doors inside: the lids unlock too")
allDoors(true)
v.doors[2].d.locked = false
ISLockVehicleDoor.complete({ vehicle = v, part = v.doors[1], character = owner })
check(not v.frunk.d.locked, "one door locked with the key, another still open: lids stay unlocked")
ISLockVehicleDoor.complete({ vehicle = v, part = v.doors[2], character = owner })
check(v.frunk.d.locked and v.trunk.d.locked, "the last door locked with the key: the car is locked, lids too")
K.setLocked(v, false)
allDoors(true) -- an older save or a world spawn: cabin locked, lids not (vanilla never locks the hood)
local tx0 = v.doorTx
F.fire("OnSpawnVehicleEnd", v)
check(v.frunk.d.locked and v.trunk.d.locked and v.doorTx == tx0 + 2, "loaded locked: the shut lids lock and sync")
allDoors(false)
v.frunk.d.locked, v.trunk.d.locked = false, false
v.frunk.d.open = true
allDoors(true)
F.fire("OnSpawnVehicleEnd", v)
check(not v.frunk.d.locked, "loaded locked with the lid up: left open and unlocked (locks when it shuts)")
ISCloseVehicleDoor.complete({ vehicle = v, part = v.frunk, character = owner })
check(not v.frunk.d.open and v.frunk.d.locked, "lid shut by hand on a locked car: locked again")
K.setLocked(v, false)

-- Each side: SP (neither client nor server), an MP client, the server.
local function as(cli, srv, fn)
    local c, s = isClient, isServer
    isClient, isServer = function() return cli end, function() return srv end
    local ok, r = pcall(fn)
    isClient, isServer = c, s
    assert(ok, r)
    return r
end

-- ------------------------------------------------------------------ phone pairing
local phone = item(K.PHONE)
ownerInv:AddItem(phone)
ok, why = K.canPair(owner, v, phone)
check(not ok and why == "NOT_INSIDE", "pair: outside -> NOT_INSIDE")
owner.vehicle = v
local noCard = player("nocard", container(item(K.PHONE)), v.x, v.y)
noCard.vehicle = v
ok, why = K.canPair(noCard, v, noCard.inv.items[1])
check(not ok and why == "NO_KEY_CARD_HOTWIRE", "pair: seated without the card, no VehicleManager -> NO_KEY_CARD_HOTWIRE (says hotwiring works)")
v.ignitionKey = item(K.CARD, v.keyId)
ok = K.canPair(noCard, v, noCard.inv.items[1])
check(ok == true, "pair: the card on the console reader (in the ignition) counts")
v.ignitionKey = nil
check(K.canPair(owner, v, item("Base.Pager")) == false, "pair: not a phone -> refused")
local gloved = container(item(K.PHONE)) -- a new car's glove box phone, not taken yet (Battery.lua)
ok = K.canPair(owner, v, gloved.items[1])
check(ok == true, "pair: a phone in the glove box -> the menu is live (one click carries it first, KeysUI onPair)")
F.sent = {}
cmds.phonePair(owner, { vid = v:getId(), id = gloved.items[1]:getID() })
check(lastDeny() == "NO_PHONE" and gloved.items[1].ft == K.PHONE and F.lastSent("phonePaired") == nil,
    "phonePair for a phone not on the player (still in the glove box): denied NO_PHONE, phone unchanged")
F.sent = {}
do
    local spare = item(K.PHONE)
    local bag = container(key(K.CARD, v.keyId), spare)
    local guest = player(owner.name, bag, v.x, v.y, 1)
    guest.vehicle = v
    local db = H.gos[T.Store.SYSTEM].md
    db.identityFault = true
    as(false, false, function()
        cmds.phonePair(guest, { vid = v:getId(), id = spare:getID() })
        check(not isServer() and spare.cont == bag, "SP: do not replace a phone when the store cannot be read")
    end)
    cmds.phonePair(guest, { vid = v:getId(), id = spare:getID() })
    check(lastDeny() == "PAIRING_UNAVAILABLE" and spare.cont == bag, "store failure: do not consume a phone or write new pairings")
    db.identityFault = nil
    cmds.phonePair(guest, { vid = v:getId(), id = spare:getID() })
    local paired = bag.items[#bag.items]
    check(paired.ft == K.PHONE_KEY and paired.keyId == v.keyId and spare.cont == nil,
        "pairing with the physical card does not require an account")
    guest.vehicle = nil
    cmds.phoneUnpair(guest, { id = paired:getID(), key = v.keyId })
    check(bag.items[#bag.items].ft == K.PHONE and paired.cont == nil, "unpairing follows the phone, not the login")
    F.sent = {}
end
cmds.phonePair(owner, { vid = v:getId(), id = phone:getID() })
local pk = ownerInv.items[#ownerInv.items]
check(pk.ft == K.PHONE_KEY and pk.keyId == v.keyId and phone.cont == nil, "pair: the phone became this car's phone key")
check(F.lastSent("phonePaired") ~= nil, "pair: client told (halo)")
cmds.phonePair(owner, { vid = v:getId(), id = pk:getID() })
check(lastDeny() == "ALREADY_PAIRED", "pair: same car again -> ALREADY_PAIRED")
ownerInv:Remove(pk); gloved:AddItem(pk) -- this car's phone key left in the glove box: the menu still says why
ok, why = K.canPair(owner, v, pk)
check(not ok and why == "ALREADY_PAIRED", "pair: this car's phone key in the glove box -> ALREADY_PAIRED")
gloved:Remove(pk); ownerInv:AddItem(pk)
cmds.phonePair(noCard, { vid = v:getId(), id = noCard.inv.items[1]:getID() })
check(lastDeny() == "NO_KEY_CARD_HOTWIRE" and noCard.inv.items[1].ft == K.PHONE, "phonePair raw command without the card: denied, phone unchanged")
-- Lost card (user 2026-10-28): VehicleManager's owner of this car (MANAGE, never shareable) pairs without it. Fake VM:
-- the owner gets every code (VM O.allowsRecord "OWNER"), a DRIVE share gets DRIVE/PASSENGER only.
local vmOwner = player("vmowner", container(item(K.PHONE)), v.x, v.y)
local vmDriver = player("vmdriver", container(item(K.PHONE)), v.x, v.y)
vmOwner.vehicle, vmDriver.vehicle = v, v
local vmAsked = {}
local function fakeVM(adminFor)
    return { canUse = function(p, car, code, ctx)
        vmAsked[#vmAsked + 1] = { code = code, mod = ctx and ctx.mod, silent = ctx and ctx.silent, query = ctx and ctx.query }
        if car ~= v then return false, "NOT_AUTHORIZED" end
        if p == vmOwner then return true, "OWNER" end
        if p == vmDriver and (code == "DRIVE" or code == "PASSENGER") then return true, "MEMBER" end
        if p == adminFor then return true, "ADMIN" end
        return false, "NOT_AUTHORIZED"
    end }
end
MinidoracatVehicleManagerAPI = fakeVM()
vmOwner.num = 1
check(not K.canPair(vmOwner, v, vmOwner.inv.items[1]), "a secondary seat cannot use the VM owner grant instead of a card")
check(not as(true, false, function() return K.canPair(vmOwner, v, vmOwner.inv.items[1], true) end),
    "MP client: the same secondary seat cannot select pairing without the card")
vmOwner.num = 0
ok, why = K.canPair(vmOwner, v, vmOwner.inv.items[1])
check(ok == true and why == "VM", "pair: VehicleManager owner without the card -> allowed (tooltip says why)")
check(vmAsked[#vmAsked].code == "MANAGE" and vmAsked[#vmAsked].mod == T.MODULE and vmAsked[#vmAsked].silent == nil
    and vmAsked[#vmAsked].query == nil,
    "pair: asks VehicleManager MANAGE, as Tesla, not silent and no query (an admin's override is audited)")
local asked0 = #vmAsked
local spare = item(K.PHONE)
ownerInv:AddItem(spare)
check(K.canPair(owner, v, spare) == true and #vmAsked == asked0, "pair: the card on you -> VehicleManager not asked")
ownerInv:Remove(spare)
ok, why = K.canPair(vmDriver, v, vmDriver.inv.items[1])
check(not ok and why == "NO_KEY_CARD", "pair: a DRIVE share without the card -> NO_KEY_CARD")
ok, why = K.canPair(noCard, v, noCard.inv.items[1])
check(not ok and why == "NO_KEY_CARD", "pair: VehicleManager says no -> NO_KEY_CARD")
MinidoracatVehicleManagerAPI = fakeVM(noCard)
ok, why = K.canPair(noCard, v, noCard.inv.items[1])
check(ok == true and why == "VM", "pair: an admin with VehicleManager's override on -> allowed (VM audits it)")
MinidoracatVehicleManagerAPI = { canUse = function() return true, "UNCLAIMED" end }
ok, why = K.canPair(noCard, v, noCard.inv.items[1])
check(not ok and why == "NO_KEY_CARD", "pair: an unclaimed car is nobody's -> NO_KEY_CARD")
MinidoracatVehicleManagerAPI = fakeVM()
SandboxVars.MinidoracatVehicleManager = { VirtualKey = false } -- the server wants vanilla key rules
ok, why = K.canPair(vmOwner, v, vmOwner.inv.items[1])
check(not ok and why == "NO_KEY_CARD", "pair: VehicleManager VirtualKey off -> the owner needs the card too")
SandboxVars.MinidoracatVehicleManager = nil
F.sent = {}
cmds.phonePair(vmDriver, { vid = v:getId(), id = vmDriver.inv.items[1]:getID() })
check(lastDeny() == "NO_KEY_CARD" and vmDriver.inv.items[1].ft == K.PHONE, "phonePair: a DRIVE share without the card -> denied")
F.sent = {}
cmds.phonePair(vmOwner, { vid = v:getId(), id = vmOwner.inv.items[1]:getID() })
local ownerPk = vmOwner.inv.items[#vmOwner.inv.items]
check(ownerPk.ft == K.PHONE_KEY and ownerPk.keyId == v.keyId and F.lastSent("phonePaired") ~= nil,
    "phonePair: the VehicleManager owner without the card -> a phone key for this car")
MinidoracatVehicleManagerAPI = nil
local fresh = item(K.PHONE)
vmOwner.inv:AddItem(fresh)
ok, why = K.canPair(vmOwner, v, fresh)
check(not ok and why == "NO_KEY_CARD_HOTWIRE", "pair: no VehicleManager, not hotwired -> the card")
SandboxVars.VehicleEasyUse = true -- T.authorized says yes to everyone then; vmGrants must still need VehicleManager
ok, why = K.canPair(vmOwner, v, fresh)
check(not ok and why == "NO_KEY_CARD_HOTWIRE", "pair: no VehicleManager, VehicleEasyUse on -> still the card")
vmOwner.inv:Remove(fresh)
SandboxVars.VehicleEasyUse = nil
-- hotwired (user 2026-10-28, decisions.md keyless rules): without VehicleManager, seated in a hotwired car pairs
v.hotwired = true
ok, why = K.canPair(noCard, v, noCard.inv.items[1])
check(ok == true and why == "HOTWIRED", "pair: no VehicleManager, seated in a hotwired car -> allowed (HOTWIRED, tooltip says why)")
MinidoracatVehicleManagerAPI = fakeVM()
ok, why = K.canPair(noCard, v, noCard.inv.items[1])
check(not ok and why == "NO_KEY_CARD", "pair: VehicleManager installed, hotwired car -> still the card or its MANAGE")
MinidoracatVehicleManagerAPI = nil
F.sent = {}
cmds.phonePair(noCard, { vid = v:getId(), id = noCard.inv.items[1]:getID() })
local hotPk = noCard.inv.items[#noCard.inv.items]
check(hotPk.ft == K.PHONE_KEY and hotPk.keyId == v.keyId and F.lastSent("phonePaired") ~= nil,
    "phonePair in a hotwired car without the card -> a phone key for it")
v.hotwired = nil

-- ------------------------------------------------------------------ walk-away lock
owner.vehicle = nil
owner.x = v.x - 3
ok, why = K.canAutoLock(owner, v)
check(not ok and why == nil, "auto-lock: 3 tiles away -> not yet, nothing said")
owner.x = v.x - K.LOCK_DIST
local function autoLockReason() local a, b = K.canAutoLock(owner, v); return a, b end
v.parts.GasTank:getModData().camp = { by = "owner", at = F.hours }
v.passengers = 1
check(select(2, autoLockReason()) == "AUTOLOCK_CAMP", "auto-lock: camp on, someone inside -> AUTOLOCK_CAMP")
v.passengers = 0
check(autoLockReason() == true, "auto-lock: camp on but nobody inside -> lock (camp stops itself, Camp.lua 'left')")
v.parts.GasTank:getModData().camp = nil
v.passengers = 1
check(select(2, autoLockReason()) == "AUTOLOCK_OCCUPIED", "auto-lock: someone inside -> AUTOLOCK_OCCUPIED")
v.passengers = 0
v.trunk.d.open = true
check(select(2, autoLockReason()) == "AUTOLOCK_DOOR_OPEN", "auto-lock: trunk open -> AUTOLOCK_DOOR_OPEN")
v.trunk.d.open = false
v.trunk.id, v.trunk.d.open = "SoftTop", true -- stands in for the Roadster's soft top (Core.lua T.OPEN_OK)
check(autoLockReason() == true, "auto-lock: only the soft top open -> lock (a convertible locks top down)")
v.trunk.id, v.trunk.d.open = "TrunkDoor", false
check(autoLockReason() == true, "auto-lock: away, empty, closed -> lock")
check(K.canAutoLock(player("cardonly", container(item(K.CARD, v.keyId)), owner.x, owner.y), v) == false,
    "auto-lock: a key card alone never auto-locks (manual: key card has no walk-away lock)")
F.sent = {}
v.parts.GasTank:getModData().camp = { by = "owner", at = F.hours }
v.passengers = 1
cmds.autoLock(owner, { vid = v:getId() })
local skip = F.lastSent("autoLockSkip")
check(skip and skip.args.reason == "AUTOLOCK_CAMP" and F.lastSent("deny") == nil and not v:areAllDoorsLocked(),
    "autoLock command, camp on with someone inside: autoLockSkip with the reason (client says it, stops asking), nothing locked")
v.parts.GasTank:getModData().camp, v.passengers = nil, 0
owner.x = v.x - 4
F.sent = {}
cmds.autoLock(owner, { vid = v:getId() })
skip = F.lastSent("autoLockSkip")
check(skip and skip.args.reason == nil and not v:areAllDoorsLocked(), "autoLock command, server sees 4 tiles: skip without a reason (client asks again)")
owner.x = v.x - K.LOCK_DIST
F.sent = {}
cmds.autoLock(owner, { vid = v:getId() })
check(v:areAllDoorsLocked() and v.trunk.d.locked and F.lastSent("autoLocked") ~= nil, "autoLock command: locked, client told")
F.runTicks(50, 450)
F.sent = {}
cmds.autoLock(owner, { vid = v:getId() })
check(F.lastSent("autoLocked") == nil and F.lastSent("autoLockSkip").args.reason == nil, "autoLock again: already locked, silent skip")
-- F2: autoLock passes maxDist explicitly, so an owner upstairs (z=1, within 30 tiles) still locks cleanly
K.setLocked(v, false)
owner.x, owner.z = v.x - K.LOCK_DIST, 1
F.sent = {}
cmds.autoLock(owner, { vid = v:getId() })
check(v:areAllDoorsLocked() and F.lastSent("autoLocked") ~= nil and F.lastSent("deny") == nil,
    "autoLock command: owner upstairs (z=1) within range -> autoLocked, no deny")
owner.z = 0
K.setLocked(v, true)

do -- #8 broken lock: server rules, autoLock no repeat chirp, keyTap direction + warnBroken, K.setLocked missing door
    local bv = tesla({ pct = 80 })
    bv.doors[1].d.locked, bv.doors[3].d.locked, bv.doors[4].d.locked = true, true, true
    bv.doors[2].d.broken = true -- DoorFrontRight broken & unlocked
    bv.trunk.d.locked, bv.frunk.d.locked = true, true
    local p = player("brk", container(item(K.CARD, bv.keyId), key(K.PHONE_KEY, bv.keyId)), bv.x - K.LOCK_DIST, bv.y)
    F.online = { p }
    check(K.canAutoLock(p, bv) == false, "broken lock, rest locked: K.canAutoLock is false")
    local ch0 = K.stats.chirps
    F.sent = {}
    for _ = 1, 6 do cmds.autoLock(p, { vid = bv:getId() }) end
    check(K.stats.chirps == ch0 and F.lastSent("autoLocked") == nil, "broken lock, already locked otherwise: autoLock x6 chirps 0 times")
    bv.doors[1].d.locked, bv.doors[3].d.locked, bv.doors[4].d.locked, bv.trunk.d.locked, bv.frunk.d.locked = false, false, false, false, false
    F.sent = {}
    cmds.autoLock(p, { vid = bv:getId() })
    check(K.stats.chirps == ch0 + 1 and F.lastSent("autoLocked") ~= nil and lastDeny() == "BROKEN_LOCK"
        and F.lastSent("deny").args.part == "DoorFrontRight",
        "broken lock, unlocked -> autoLock locks the rest (1 chirp) and warns BROKEN_LOCK DoorFrontRight")
    for _ = 1, 5 do cmds.autoLock(p, { vid = bv:getId() }) end
    check(K.stats.chirps == ch0 + 1, "broken lock: 5 more autoLock requests do not chirp again (1 total, not 6)")
    p.x = bv.x - 1
    F.sent = {}
    cmds.keyTap(p, { vid = bv:getId() }) -- locked (except broken door): taps unlock
    check(not bv.doors[1].d.locked and not bv.trunk.d.locked and not bv.frunk.d.locked and lastDeny() == nil,
        "broken lock: keyTap on locked-except-broken unlocks, no BROKEN_LOCK warn")
    F.runTicks(50, 450)
    F.sent = {}
    cmds.keyTap(p, { vid = bv:getId() }) -- unlocked: taps lock, warns BROKEN_LOCK
    check(bv.doors[1].d.locked and bv.trunk.d.locked and bv.frunk.d.locked and not bv.doors[2].d.locked
        and lastDeny() == "BROKEN_LOCK" and F.lastSent("deny").args.part == "DoorFrontRight",
        "broken lock: keyTap lock locks the rest and warns BROKEN_LOCK with part DoorFrontRight")
    -- K.setLocked: missing door still locks flag (matches vanilla ISLockDoors), broken door untouched & no transmit
    K.setLocked(bv, false)
    local origItem = bv.doors[4].getInventoryItem
    bv.doors[4].getInventoryItem = function() return nil end
    local txBefore = bv.doorTx
    K.setLocked(bv, true)
    check(bv.doors[4].d.locked == true and not bv.doors[2].d.locked and bv.doorTx == txBefore + 5,
        "K.setLocked: missing door still locks flag, broken door untouched & not transmitted")
    -- Commit 3: K.setLocked / keyTap unlock checks VM per lid (query == true)
    local vmSeen = {}
    MinidoracatVehicleManagerAPI = { canUse = function(_, _, perm, ctx)
        vmSeen[#vmSeen + 1] = { perm = perm, query = ctx and ctx.query }
        if perm == "PASSENGER" then return true, "MEMBER" end
        return false, "NOT_SHARED"
    end }
    bv.doors[2].d.broken = false
    K.setLocked(bv, true)
    check(bv.doors[1].d.locked and bv.trunk.d.locked and bv.frunk.d.locked, "VM lock: all doors & lids lock")
    vmSeen = {}
    K.setLocked(bv, false, p)
    local onlyQuery = #vmSeen > 0
    for _, e in ipairs(vmSeen) do if e.query ~= true then onlyQuery = false end end
    check(not bv.doors[1].d.locked and bv.trunk.d.locked and bv.frunk.d.locked and onlyQuery,
        "K.setLocked unlock PASSENGER-only: cabin unlocked, trunk/frunk stay locked, lid checks use query")
    K.setLocked(bv, true)
    vmSeen = {}
    cmds.keyTap(p, { vid = bv:getId() })
    check(not bv.doors[1].d.locked and bv.trunk.d.locked and bv.frunk.d.locked,
        "keyTap unlock PASSENGER-only: cabin unlocked, lids stay locked")
    MinidoracatVehicleManagerAPI = nil
    bv.doors[4].getInventoryItem = origItem
    F.runTicks(50, 450)
    F.online = onlineBefore
    -- T.lockState truth table
    check(type(T.lockState) == "function", "T.lockState exists")
    local tv = tesla({ pct = 80 })
    local function setAll(b)
        for _, d in ipairs(tv.doors) do d.d.locked = b; d.d.broken = false; d.d.open = false end
        tv.trunk.d.locked, tv.frunk.d.locked = b, b
        tv.trunk.d.broken, tv.frunk.d.broken = false, false
    end
    setAll(true)
    local lk, br, aj = T.lockState(tv)
    check(lk == true and br == nil and aj == nil, "lockState: all locked -> true, nil, nil")
    tv.doors[2].d.locked = false
    lk, br, aj = T.lockState(tv)
    check(lk == false and br == nil and aj == nil, "lockState: one unlocked unbroken -> false, nil, nil")
    tv.doors[2].d.broken = true
    lk, br, aj = T.lockState(tv)
    check(lk == true and br == tv.doors[2] and aj == nil, "lockState: broken closed -> true, broken, nil")
    tv.doors[2].d.open = true
    lk, br, aj = T.lockState(tv)
    check(lk == true and br == tv.doors[2] and aj == tv.doors[2], "lockState: broken open -> true, broken, ajar")
    tv.doors[2].d.locked, tv.doors[2].d.open = true, false
    lk, br, aj = T.lockState(tv)
    check(lk == true and br == nil and aj == nil, "lockState: jammed locked (broken+locked) -> true, nil, nil")
    tv.doors[2].d.locked = false
    local invFn = tv.doors[2].getInventoryItem
    tv.doors[2].getInventoryItem = function() return nil end
    lk, br, aj = T.lockState(tv)
    check(lk == true and br == nil and aj == nil, "lockState: missing broken door -> true, nil, nil")
    tv.doors[2].getInventoryItem = invFn
    setAll(false)
    for _, d in ipairs(tv.doors) do d.d.broken = true end
    tv.trunk.d.locked, tv.frunk.d.locked = true, true
    lk, br = T.lockState(tv)
    check(lk == true and br == tv.doors[1], "lockState: all cabin broken, lids locked -> true (lids fallback)")
    tv.trunk.d.locked = false
    lk = T.lockState(tv)
    check(lk == false, "lockState: all cabin broken, a lid unlocked -> false")
    -- Commit 5: noChirp suppresses lock chirp while keeping headlight flash
    local savedOnline = F.online
    F.online = { player("nearChirp", container(), tv.x + 1, tv.y) }
    local chBase, flBase = K.stats.chirps, S.stats.flashes
    tv.parts.GasTank:getModData().noChirp = true
    K.signal(tv, true)
    check(K.stats.chirps == chBase and S.stats.flashes == flBase + 1, "noChirp: lock flashes lights, no chirp")
    F.runTicks(50, 450)
    tv.parts.GasTank:getModData().noChirp = nil
    K.signal(tv, true)
    check(K.stats.chirps == chBase + 1 and S.stats.flashes == flBase + 2, "chirp restored: lock chirps again")
    F.runTicks(50, 450)
    F.online = savedOnline
end

-- ------------------------------------------------------------------ pulling the handle with the phone key in a bag
ownerInv:Remove(pk)
local backpack = bag("Base.Bag_Schoolbag", pk)
ownerInv:AddItem(backpack)
check(ownerInv:haveThisKeyId(v.keyId) == nil and K.phoneKey(owner, v) == pk, "handle: phone key in a bag, vanilla key lookup misses it")
owner.x = v.x - 1
v.parts.GasTank:getModData().sentry = { by = "someoneElse", at = F.hours, kwh = 50, since = F.hours }
local tx, fl = v.doorTx, S.stats.flashes
local unlock = { vehicle = v, part = v.doors[1], character = owner }
ISUnlockVehicleDoor.complete(unlock)
check(not v.doors[1].d.locked and v.doors[2].d.locked and v.doorTx == tx + 2,
    "handle unlock only: pulled door unlocked and synced")
check(v.parts.GasTank:getModData().sentry == nil and S.stats.flashes == fl, "handle: phone key in a bag counts as the owner -> sentry disarmed, no flash")
ISOpenVehicleDoor.complete({ vehicle = v, part = v.doors[1], character = owner })
check(not v.doors[1].d.locked and not v.doors[2].d.locked and not v.doors[3].d.locked and not v.doors[4].d.locked
    and not v.trunk.d.locked and not v.frunk.d.locked and v.doorTx == tx + 8,
    "handle (server open after unlock, outside): phone key in a bag unlocks whole car and syncs")
v.doors[1].d.open = false
K.setLocked(v, true)
local stranger = player("stranger", container(), v.x - 1, v.y)
ISUnlockVehicleDoor.complete({ vehicle = v, part = v.doors[1], character = stranger })
check(v.doors[1].d.locked, "handle: no key -> stays locked")
-- the frunk lid locks with the car; vanilla's hood entries (Use.EngineDoor, the Mechanics radial) queue no unlock for
-- a key holder, so opening it has to unlock it for whoever may (Keys.lua K.lidKey)
check(v:areAllDoorsLocked() and v.frunk.d.locked, "frunk: locked with the car (walk-away lock above)")
ISOpenVehicleDoor.complete({ vehicle = v, part = v.frunk, character = stranger })
check(v.frunk.d.locked and not v.frunk.d.open, "frunk: a stranger's open leaves it shut and locked")
ISOpenVehicleDoor.complete({ vehicle = v, part = v.frunk, character = owner })
check(not v.frunk.d.locked and v.frunk.d.open, "frunk: the owner (phone key in a bag) opens it straight away, no unlock step")
ISCloseVehicleDoor.complete({ vehicle = v, part = v.frunk, character = owner })
check(not v.frunk.d.open and v.frunk.d.locked, "frunk: shut again on the locked car -> locked")
local loose = player("loosekey", container(key("Base.CarKey", v.keyId)), v.x - 1, v.y)
ISOpenVehicleDoor.complete({ vehicle = v, part = v.frunk, character = loose })
check(v.frunk.d.open, "frunk: a key in hand opens it too (vanilla canUnlockDoor)")
ISCloseVehicleDoor.complete({ vehicle = v, part = v.frunk, character = owner })
check(T.authorized(owner, v, "PASSENGER") == true and T.authorized(stranger, v, "PASSENGER") == false,
    "authorized (camp, charging): phone key in a bag counts, no key does not")
local walletOnly = player("walletonly", container(bag("Base.Wallet", item(K.CARD, v.keyId))), v.x - 1, v.y)
ISUnlockVehicleDoor.complete({ vehicle = v, part = v.doors[1], character = walletOnly })
check(v.doors[1].d.locked, "handle: key card in the wallet -> stays locked (tap the reader)")
-- the hood takes this car's card anywhere on the player, as the start does (K.bagKeyStarts), and only as it opens:
-- vanilla's unlock stays out of the queue for the lid for a key vanilla cannot see and for VehicleManager's refusals
-- (Keys.lua ISUnlockVehicleDoor:new); queued, it failed for a card in a bag and dropped the queue (semimech-repro-e).
-- Keys.lua's phone-key unlock is its own (a local): seen as the server's complete() runs it, by its transmit on top of
-- vanilla's. The wrap is kept here: the class gets its earlier methods back further down.
local phoneUnlocks
do
    local complete = ISUnlockVehicleDoor.complete
    phoneUnlocks = function(car, part, chr)
        return as(false, true, function()
            local n = car.doorTx
            complete({ vehicle = car, part = part, character = chr })
            return car.doorTx > n + 1
        end)
    end
end
local function ignored(chr, part) return ISUnlockVehicleDoor:new(chr, part).ignoreAction == true end
local function openLid(chr) -- locked and shut first; what the open leaves
    v.frunk.d.locked, v.frunk.d.open = true, false
    ISOpenVehicleDoor.complete({ vehicle = v, part = v.frunk, character = chr })
    local open, locked = v.frunk.d.open, v.frunk.d.locked
    if open then ISCloseVehicleDoor.complete({ vehicle = v, part = v.frunk, character = chr }) end
    return open, locked
end
for _, side in ipairs({ { "SP", false, false }, { "MP client", true, false } }) do
    local name, cli, srv = side[1], side[2], side[3]
    as(cli, srv, function()
        check(ignored(walletOnly, v.frunk) and ignored(owner, v.frunk),
            "A1 " .. name .. ": the lid's unlock stays out of the queue for a card or phone key in a bag")
        check(not ignored(loose, v.frunk) and not ignored(walletOnly, v.doors[1]) and not ignored(owner, v.doors[1]),
            "A1 " .. name .. ": queued for the key in hand (vanilla unlocks it) and for every cabin door")
        check(not ignored(stranger, v.frunk),
            "A1 " .. name .. ": queued for no key at all: vanilla's unlock fails and drops the queue (no mechanics window)")
    end)
end
as(false, true, function()
    check(not ignored(walletOnly, v.frunk), "A1 server: never drops an unlock (the client queues them)")
end)
as(false, false, function()
    local o1 = openLid(walletOnly)
    local o2, l2 = openLid(stranger)
    check(o1 and not o2 and l2, "SP: the open with the card in a wallet opens the lid; a stranger's leaves it locked")
end)
as(true, false, function()
    local o, l = openLid(walletOnly)
    check(not o and l, "MP client: the open's complete never unlocks locally (the server's does)")
end)
local o3 = openLid(walletOnly)
local o4, l4 = openLid(stranger)
check(o3 and not o4 and l4, "server: the card in a wallet opens the lid; a stranger's leaves it locked")
v.frunk.d.locked = true
ISUnlockVehicleDoor.complete({ vehicle = v, part = v.frunk, character = owner })
ISUnlockVehicleDoor.start({ vehicle = v, part = v.frunk, character = owner })
check(v.frunk.d.locked, "frunk: an unlock that still comes (an older client): the phone key in a bag leaves the lid locked")
ISOpenVehicleDoor.complete({ vehicle = v, part = v.frunk, character = walletOnly })
check(v.frunk.d.open, "frunk: the key card in a wallet opens it (the hood, not the doors: those want the reader)")
ISCloseVehicleDoor.complete({ vehicle = v, part = v.frunk, character = walletOnly })
check(v.frunk.d.locked and v.doors[1].d.locked, "frunk: shut on the locked car -> locked again, the door untouched")
-- the mechanics window's "key required" (PartKeys.lua): this Tesla's card or phone key anywhere on the player counts,
-- as for the start; vanilla (a loose key, Vehicles.lua:1380-1389 without the sandbox and open-door outs) for the rest
VehicleUtils.RequiredKeyNotFound = function(part, chr)
    return not (chr and chr:getInventory():haveThisKeyId(part:getVehicle():getKeyId()))
end
require "MinidoracatTesla/PartKeys"
local otherPart = { getVehicle = function() return other end }
local otherCard = player("othercard", container(bag("Base.Bag_Schoolbag", item(K.CARD, other.keyId))), v.x - 1, v.y)
local needKey = VehicleUtils.RequiredKeyNotFound
check(not needKey(v.frunk, walletOnly) and not needKey(v.frunk, owner) and not needKey(v.frunk, loose),
    "part key: card in a wallet, phone key in a bag, a loose key -> no key missing")
check(needKey(v.frunk, stranger) and needKey(v.frunk, nil), "part key: no key, or no one -> still missing")
check(needKey(otherPart, otherCard), "part key: another car keeps vanilla (a card in a bag is not its key)")
MinidoracatVehicleManagerAPI = { canUse = function(p, _, code) return code == "PASSENGER" and p == stranger, "SHARED" end }
ISOpenVehicleDoor.complete({ vehicle = v, part = v.frunk, character = stranger })
check(v.frunk.d.locked and not v.frunk.d.open, "frunk: a VehicleManager rider only (PASSENGER) is not the hood's right")
MinidoracatVehicleManagerAPI = { canUse = function(p, _, code) return code == "REPAIR" and p == stranger, "SHARED" end }
ISOpenVehicleDoor.complete({ vehicle = v, part = v.frunk, character = stranger })
check(v.frunk.d.open, "frunk: a VehicleManager mechanic (REPAIR shared, virtual key, no item) opens it")
ISCloseVehicleDoor.complete({ vehicle = v, part = v.frunk, character = stranger })
MinidoracatVehicleManagerAPI = { canUse = function(p, _, code) return code == "SALVAGE" and p == stranger, "SHARED" end }
ISOpenVehicleDoor.complete({ vehicle = v, part = v.frunk, character = stranger })
check(v.frunk.d.open, "frunk: a VehicleManager salvager (SALVAGE shared) opens it too (VM's own hood rule)")
ISCloseVehicleDoor.complete({ vehicle = v, part = v.frunk, character = stranger })
SandboxVars.MinidoracatVehicleManager = { VirtualKey = false } -- its "Off keeps the vanilla key rules"
ISOpenVehicleDoor.complete({ vehicle = v, part = v.frunk, character = stranger })
check(v.frunk.d.locked and not v.frunk.d.open, "frunk: VehicleManager VirtualKey off -> a rider without a key stays out")
SandboxVars.MinidoracatVehicleManager = nil
MinidoracatVehicleManagerAPI = { canUse = function() return true, "UNCLAIMED" end }
ISOpenVehicleDoor.complete({ vehicle = v, part = v.frunk, character = stranger })
check(v.frunk.d.locked and not v.frunk.d.open, "frunk: VehicleManager UNCLAIMED is nobody's key")
MinidoracatVehicleManagerAPI = nil
do -- its own scope: the main chunk's 200-local limit
-- ---- the hood's entries end to end. VehicleManager's guard (0.15.0 on) sits outside every mod's wrap, on complete()
-- and on the unlock's start() (its ActionGuards.lua makeWrapper, SPECIAL): canUse for the door's codes (its Actions.lua
-- doorAction: the hood REPAIR or SALVAGE, a trunk CARGO, any other door PASSENGER; unlock and open alike). Refused, ours
-- is never called: complete() is false, and SP stops the action or drops the queue itself (its haltLocal). Its virtual
-- key (VirtualKey not off, a claimed car) unlocks by itself and marks the car entered on an open. Left out: its pass
-- for someone seated at their own seat's door (ownSeatDoor); nobody here unlocks from a seat.
local vmQ = {} -- our own questions in this block (as Tesla: ctx.mod), each: was it a query?
local function vm(codes, reason) -- grants these codes, refuses the rest
    MinidoracatVehicleManagerAPI = { canUse = function(_, _, code, ctx)
        if ctx and ctx.mod then vmQ[#vmQ + 1] = ctx.query == true end
        if codes[code] then return true, reason or "SHARED" end
        return false, reason or "NOT_AUTHORIZED"
    end }
end
local function vmDecides(a) -- allowed, and whether its virtual key acts
    local api = MinidoracatVehicleManagerAPI
    if not api then return true, false end
    local id = a.part:getId()
    local codes = id == "EngineDoor" and { "REPAIR", "SALVAGE" }
        or (id:find("Trunk", 1, true) or id == "DoorRear") and { "CARGO" } or { "PASSENGER" }
    local ok, why
    for _, code in ipairs(codes) do
        ok, why = api.canUse(a.character, a.vehicle, code)
        if ok then break end
    end
    if why == "NOT_READY" then return true, false end -- its ledger not loaded yet: its guard judges nothing (G.decide)
    local page = SandboxVars and SandboxVars.MinidoracatVehicleManager
    return ok, ok and not (page and page.VirtualKey == false) and why ~= "UNCLAIMED"
end
local function guarded(a)
    local ok, virtual = vmDecides(a)
    if not ok then a.vmRefused = true; return false end
    if virtual then
        if a.kind == "unlock" then a.part:getDoor():setLocked(false); return true end
        a.vehicle:setPreviouslyEntered(true)
    end
    return a:complete()
end
local function guardedStart(a) -- SP: the unlock's start()
    local ok, virtual = vmDecides(a)
    if not ok then a.stopped = true; return end -- its forceStop: the queue drops
    if virtual then a.part:getDoor():setLocked(false) end
    a:start()
end
-- every "lid locked" a player would see: a halo line, SP's deny handler, the server's deny command
local said = {}
local haloBefore, denyBefore = HaloTextHelper, T.ClientCommands.deny
HaloTextHelper = { addBadText = function(_, t) said[#said + 1] = t end }
T.ClientCommands.deny = function(args) said[#said + 1] = T.denyText(args.reason) end
local function heard()
    local n = 0
    for _, t in ipairs(said) do if t == T.denyText("LID_LOCKED") then n = n + 1 end end
    for _, m in ipairs(F.sent) do if m.cmd == "deny" and m.args.reason == "LID_LOCKED" then n = n + 1 end end
    return n
end
-- the queue as vanilla runs it (ISTimedActionQueue.lua): an ignoreAction never starts; isValidStart false or a stopped
-- action drops the rest. SP: start() then complete() here, its engine ignoring complete's result
-- (IsoGameCharacter.java:9185-9187), so only VehicleManager's refusal ends the queue there. MP: the client's start(),
-- the server's complete(); false rejects the client's action (its stop(), LuaTimedActionNew.java:99-100) and drops the
-- queue. true: the queue ran out (the window opens).
local function run(sp, q)
    for _, a in ipairs(q) do
        if not a.ignoreAction then
            if not as(not sp, false, function()
                if a.isValidStart and not a:isValidStart() then return false end
                if a.kind == "unlock" then
                    if sp then guardedStart(a) else a:start() end
                end
                return not a.stopped
            end) then return false end
            if not as(false, not sp, function() return guarded(a) end) and (a.vmRefused or not sp) then
                if not sp and a.stop then as(true, false, function() a:stop() end) end
                return false
            end
        end
    end
    return true
end
local function unlockAct(chr, part) local a = ISUnlockVehicleDoor:new(chr, part or v.frunk); a.kind = "unlock"; return a end
local function openAct(chr) local a = ISOpenVehicleDoor:new(chr, v, v.frunk); a.kind = "open"; return a end
local ENTRY = { -- what each queues for the locked lid (ISVehicleMenu.lua; PartKeys.lua decides "the key is found")
    mechanics = function(chr) -- onMechanic :975-1006
        local q = {}
        if VehicleUtils.RequiredKeyNotFound(v.frunk, chr) then q[1] = unlockAct(chr) end
        q[#q + 1] = openAct(chr)
        return q
    end,
    openHood = function(chr) -- the radial's Open Hood, onOpenDoor :1227-1237
        local q = {}
        if not VehicleUtils.RequiredKeyNotFound(v.frunk, chr) then q[1] = unlockAct(chr) end
        q[#q + 1] = openAct(chr)
        return q
    end,
    unlockHood = function(chr) return { unlockAct(chr) } end, -- the radial's Unlock Hood, onUnlockDoor :1248-1250
}
-- locked, shut, alarmed, never entered. `seated`: queued from the seat, run once out of it (onMechanic gets out first,
-- :976-978). `walk(chr)`: what happens on the walk to the hood.
local seat0 = v.seats[0]
local function scenario(sp, entry, chr, seated, walk)
    v.frunk.d.locked, v.frunk.d.open, v.frunk.d.broken = true, false, false
    v.alarmed, v.entered, v.alarmTriggered = true, false, 0
    said, F.sent = {}, {}
    if seated then v.seats[0] = chr end
    local q = as(not sp, false, function() return ENTRY[entry](chr) end)
    v.seats[0] = seat0
    if walk then walk(chr) end
    local r = { win = run(sp, q) }
    r.open, r.locked, r.alarms, r.entered, r.said = v.frunk.d.open, v.frunk.d.locked, v.alarmTriggered, v.entered == true, heard()
    v.frunk.d.open = false
    return r
end
local function kept(r) return r.locked and not r.open and r.alarms == 0 and not r.entered end -- the lid as it was
local function bothSides(entry, chr, seated) -- kept on SP and in MP
    return kept(scenario(true, entry, chr, seated)) and kept(scenario(false, entry, chr, seated))
end

-- A2: the seat is no key: queued from it, the unlock runs outside (onMechanic gets out first)
v.frunk.d.locked = true
for _, side in ipairs({ { "SP", false }, { "MP client", true } }) do
    as(side[2], false, function()
        v.seats[0] = stranger
        check(not ignored(stranger, v.frunk), "A2 " .. side[1] .. ": a stranger seated: vanilla's unlock stays queued (it fails outside)")
        vm({ PASSENGER = true })
        check(not ignored(stranger, v.frunk), "A2 " .. side[1] .. ": a rider seated (PASSENGER only, no key): vanilla's unlock stays queued, VM refuses it")
        vm({ REPAIR = true })
        check(ignored(stranger, v.frunk), "A2 " .. side[1] .. ": a VM mechanic seated, its virtual key only: left out, the open unlocks")
        MinidoracatVehicleManagerAPI = nil
        v.seats[0] = seat0
    end)
end
-- A3: VehicleManager refuses the hood, the key in hand: vanilla's unlock is queued like a door's; VM's guard refuses it
for _, refuse in ipairs({ { "PASSENGER only", { PASSENGER = true } }, { "RENT_LOCKED", {}, "RENT_LOCKED" } }) do
    as(true, false, function()
        vm(refuse[2], refuse[3])
        check(not ignored(loose, v.frunk) and not ignored(loose, v.doors[1]),
            "A3 VM " .. refuse[1] .. ", the key in hand: the lid's unlock is queued (VM's to refuse), the door's too")
    end)
end
-- A4: VirtualKey off, REPAIR only, no key: VehicleManager does not refuse the hood, no key opens it: vanilla's unlock
SandboxVars.MinidoracatVehicleManager = { VirtualKey = false }
vm({ REPAIR = true })
check(as(true, false, function() return not ignored(stranger, v.frunk) end), "A4 VM VirtualKey off, REPAIR only, no key: unlock queued")
SandboxVars.MinidoracatVehicleManager = nil
MinidoracatVehicleManagerAPI = nil

-- A5: end to end
vm({ PASSENGER = true })
check(bothSides("openHood", loose), "A5a Open Hood, PASSENGER only, the key in hand (VirtualKey on): locked, shut, no alarm, not entered")
SandboxVars.MinidoracatVehicleManager = { VirtualKey = false }
check(bothSides("openHood", loose), "A5a Open Hood, PASSENGER only, the key in hand (VirtualKey off): the same")
SandboxVars.MinidoracatVehicleManager = nil
local r5 = scenario(false, "mechanics", stranger, true)
check(kept(r5) and bothSides("mechanics", stranger, true) and r5.said == 0 and not r5.win,
    "A5b Vehicle Mechanics from the seat, PASSENGER only, no key: the lid as it was, no line of ours, MP no window")
vm({ REPAIR = true })
local r5c, r5s = scenario(false, "mechanics", stranger), scenario(true, "mechanics", stranger)
check(r5c.open and r5c.alarms == 0 and r5c.win and r5s.open and r5s.alarms == 0,
    "A5c Vehicle Mechanics, REPAIR only, no key (VirtualKey on): opens, no alarm")
MinidoracatVehicleManagerAPI = nil
local r5d, r5ds = scenario(false, "unlockHood", loose), scenario(true, "unlockHood", loose)
check(not r5d.locked and not r5d.open and not r5ds.locked and not r5ds.open, "A5d Unlock Hood, the key in hand, no VM: unlocked, shut")
vm({ PASSENGER = true })
local r5e, r5es = scenario(false, "unlockHood", loose), scenario(true, "unlockHood", loose)
check(r5e.locked and r5es.locked and not r5e.win and not r5es.win and r5e.said == 0,
    "A5e Unlock Hood, PASSENGER only, the key in hand: VM's guard stops the unlock (not left out), still locked")
MinidoracatVehicleManagerAPI = nil

-- A6: "lid locked" comes from the side that ran vanilla's failed unlock, once; never for a cancel or VM's refusal
local nonTeslaLid = door("EngineDoor")
nonTeslaLid.getVehicle = function() return other end
function other:toggleLockedDoor() end -- no key here: stays locked
local function startSaid(chr, part)
    part.d.locked = true
    said, F.sent = {}, {}
    as(false, false, function() ISUnlockVehicleDoor:new(chr, part):start() end)
    return heard()
end
check(startSaid(stranger, v.frunk) == 1, "A6a SP: no key, the lid's unlock fails in start(): one 'lid locked'")
check(startSaid(loose, v.frunk) + startSaid(stranger, v.doors[1]) + startSaid(stranger, nonTeslaLid) == 0,
    "A6a SP: the key in hand, a cabin door, another car's hood: nothing")
v.frunk.d.broken = true
check(startSaid(stranger, v.frunk) == 0, "A6a SP: a broken lock: vanilla's own text, not ours")
v.frunk.d.broken, v.doors[1].d.locked = false, true
as(false, true, function()
    v.frunk.d.locked = true
    said, F.sent = {}, {}
    local ok = ISUnlockVehicleDoor:new(stranger, v.frunk):complete()
    check(ok == false and heard() == 1 and F.lastSent("deny").args.reason == "LID_LOCKED",
        "A6b server: no key, the lid's unlock fails in complete(): false, one deny LID_LOCKED sent")
end)
as(true, false, function()
    said, F.sent = {}, {}
    local a = ISUnlockVehicleDoor:new(stranger, v.frunk)
    a:start(); a:stop()
    check(heard() == 0, "A6c MP client: start() and stop() (a cancel, a reject) say nothing")
end)
check(ISUnlockVehicleDoor.stop == vanillaUnlockStop and startSaid(loose, v.frunk) == 0,
    "A6d stop() is vanilla's, unwrapped")
-- A6f split screen: the line goes over the player who ran the unlock (T.deny's pn -> Net.lua's handler), not slot 0
do
    local deny, dispatch = T.ClientCommands.deny, T.clientDispatch
    T.ClientCommands.deny, T.clientDispatch = nil, true -- Net.lua: its handler only if none, no second dispatcher
    dofile("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/client/MinidoracatTesla/Net.lua")
    local netDeny = T.ClientCommands.deny
    T.ClientCommands.deny, T.clientDispatch = deny, dispatch
    local second = player("second", container(), v.x - 1, v.y, 1) -- slot 1, no key
    local slots, getBefore, over = { [0] = stranger, [1] = second }, getSpecificPlayer, {}
    getSpecificPlayer = function(n) return slots[n] end
    local function heardBy(fn)
        over = { [stranger] = 0, [second] = 0 }
        local halo, ours = HaloTextHelper, T.ClientCommands.deny
        HaloTextHelper = { addBadText = function(chr, t) if t == T.denyText("LID_LOCKED") then over[chr] = (over[chr] or 0) + 1 end end }
        T.ClientCommands.deny = netDeny
        fn()
        HaloTextHelper, T.ClientCommands.deny = halo, ours
        return over[second] == 1 and over[stranger] == 0
    end
    check(heardBy(function()
        v.frunk.d.locked = true
        as(false, false, function() ISUnlockVehicleDoor:new(second, v.frunk):start() end)
    end), "A6f SP: player 2's unlock fails on the lid: the line over player 2 once, none over player 1")
    check(heardBy(function()
        v.frunk.d.locked, F.sent = true, {}
        as(false, true, function() ISUnlockVehicleDoor:new(second, v.frunk):complete() end)
        local m = F.lastSent("deny")
        as(true, false, function() netDeny(m.args) end) -- its client (one connection, both players)
    end), "A6f MP: the server's deny for player 2 shows over player 2 once, none over player 1")
    getSpecificPlayer = getBefore
end
SandboxVars.MinidoracatVehicleManager = { VirtualKey = false }
vm({ REPAIR = true })
local r6 = scenario(false, "mechanics", stranger)
check(kept(r6) and r6.said == 1 and not r6.win,
    "A6e VM lets the hood's unlock through (VirtualKey off, REPAIR only), no key: vanilla's fails, one 'lid locked'")
SandboxVars.MinidoracatVehicleManager = nil
MinidoracatVehicleManagerAPI = nil

-- A7: let in as the open was queued (no unlock ahead of it), the key gone by its turn (the bag put down): isValidStart
local bagCard = player("bagcard", container(bag("Base.Bag_Schoolbag", key(K.CARD, v.keyId))), v.x - 1, v.y)
local cardBag = bagCard.inv.items[1]
local theCard = cardBag.inv.items[1]
local function dropCard() cardBag.inv:Remove(theCard) end
local function giveCard() cardBag.inv:AddItem(theCard) end
local function validStart(chr, change) -- queued on a locked, shut lid; `change` before its turn
    v.frunk.d.locked, v.frunk.d.open, v.frunk.d.broken = true, false, false
    said, F.sent = {}, {}
    local a = openAct(chr)
    if change then change() end
    local ok = a:isValidStart()
    v.frunk.d.broken = false
    return a, ok, heard()
end
for _, side in ipairs({ { "SP", false }, { "MP client", true } }) do
    as(side[2], false, function()
        local a, ok, n = validStart(bagCard, dropCard)
        giveCard()
        check(a.lidKeyed == true and ok == false and n == 1, "A7a " .. side[1] .. ": the card in a bag, dropped on the walk: not started, one 'lid locked'")
        a, ok, n = validStart(bagCard)
        check(ok == true and n == 0, "A7b " .. side[1] .. ": the card still there: starts, nothing said")
        a, ok = validStart(stranger)
        check(not a.lidKeyed and ok == true, "A7c " .. side[1] .. ": a stranger: no mark, vanilla's start")
        a, ok, n = validStart(bagCard, function() dropCard(); vm({}) end)
        giveCard()
        MinidoracatVehicleManagerAPI = nil
        check(ok == true and n == 0, "A7d " .. side[1] .. ": VM refuses by its turn: starts, VM's guard speaks")
        -- marked as queued with the card held; the card dropped on the walk and the lid changed by its turn: starts
        for _, e in ipairs({ { "unlocked", function() v.frunk.d.locked = false end },
            { "open", function() v.frunk.d.open = true end },
            { "with its lock broken", function() v.frunk.d.broken = true end } }) do
            local ea, eok, en = validStart(bagCard, function() dropCard(); e[2]() end)
            giveCard()
            v.frunk.d.locked, v.frunk.d.open, v.frunk.d.broken = true, false, false
            check(ea.lidKeyed == true and eok == true and en == 0,
                "A7e " .. side[1] .. ": marked with the card, the card dropped, the lid " .. e[1] .. " by then: starts, nothing said")
        end
    end)
end
as(false, true, function() check(not openAct(bagCard).lidKeyed, "A7f server: new() leaves no mark") end)
local r7 = scenario(false, "mechanics", bagCard, false, dropCard)
giveCard()
check(kept(r7) and r7.said == 1 and not r7.win, "A7a MP end to end: the bag put down on the walk: locked, no alarm, one line, no window")

-- A8: vanilla's open sets off a never-entered alarmed car unless the opener holds the key it sees (haveThisKeyId) or
-- the key is in the ignition, and marks it entered (ISOpenVehicleDoor.lua:83-93). The server's open, VM's guard outside.
local function serverOpen(chr)
    v.frunk.d.locked, v.frunk.d.open = true, false
    v.alarmed, v.entered, v.alarmTriggered = true, false, 0
    local ok = as(false, true, function() return guarded(openAct(chr)) end)
    local r = { ok = ok, open = v.frunk.d.open, locked = v.frunk.d.locked, alarms = v.alarmTriggered, entered = v.entered == true }
    v.frunk.d.open = false
    return r
end
local looseCard = player("loosecard", container(key(K.CARD, v.keyId)), v.x - 1, v.y)
local a8 = true
for _, chr in ipairs({ looseCard, bagCard, owner, loose }) do
    local r = serverOpen(chr)
    a8 = a8 and r.open and r.alarms == 0
end
check(a8, "A8a the card loose or in a bag, the phone key in a bag, the key in hand: opens, no alarm")
local r8 = serverOpen(stranger)
check(not r8.open and r8.locked and r8.alarms == 1 and r8.entered and r8.ok == true, "A8b a stranger: vanilla's (shut, locked, the alarm goes, entered)")
vm({})
r8 = serverOpen(bagCard)
check(r8.ok == false and r8.locked and r8.alarms == 0 and not r8.entered, "A8c VM refuses the card holder: its guard stops it, no alarm, not entered")
MinidoracatVehicleManagerAPI = nil

-- A9: K.lidKey
v.seats[0] = stranger
check(not K.lidKey(v, v.frunk, stranger), "A9 seated, no key: not the lid's key")
v.seats[0] = seat0
v.frunk.d.locked = false
check(K.lidKey(v, v.frunk, loose), "A9 the key in hand, the lid already unlocked: still the lid's key")
v.frunk.d.locked = true

-- VehicleManager refuses the hood to someone holding this car's key (a share without REPAIR or SALVAGE, VirtualKey
-- off, a rental lock that stops the owner too, not ready yet): every entry leaves the lock as it was, on both sides
local function lidRefused(chr, label)
    check(bothSides("mechanics", chr) and bothSides("openHood", chr) and not K.lidKey(v, v.frunk, chr), label)
end
vm({ PASSENGER = true })
lidRefused(walletOnly, "VM share without the hood (PASSENGER only), key card in a wallet: the lid stays locked")
lidRefused(owner, "VM share without the hood, phone key in a bag: the lid stays locked")
lidRefused(loose, "VM share without the hood, the key in hand: the lid stays locked")
SandboxVars.MinidoracatVehicleManager = { VirtualKey = false }
lidRefused(walletOnly, "VM VirtualKey off, PASSENGER only, key card in a wallet: the lid stays locked")
for _, sp in ipairs({ true, false }) do
    v.doors[1].d.locked = true
    check(run(sp, { unlockAct(owner, v.doors[1]) }) and not v.doors[1].d.locked,
        "VM PASSENGER share (VirtualKey off), phone key in a bag, " .. (sp and "SP" or "MP") .. ": past its guard the cabin door's handle unlocks")
end
SandboxVars.MinidoracatVehicleManager = nil
v.doors[1].d.locked = true
vm({}, "RENT_LOCKED")
lidRefused(owner, "VM rental lock: the owner's phone key in a bag leaves the lid locked")
lidRefused(walletOnly, "VM rental lock: the key card in a wallet leaves the lid locked")
for _, sp in ipairs({ true, false }) do
    v.doors[1].d.locked = true
    check(not run(sp, { unlockAct(owner, v.doors[1]) }) and v.doors[1].d.locked,
        "VM rental lock, phone key in a bag, " .. (sp and "SP" or "MP") .. ": its guard stops the cabin door's unlock, still locked")
end
-- past VM's guard our own rule is not asked again: its door codes are its own (a trunk is CARGO, not PASSENGER)
SandboxVars.MinidoracatVehicleManager = { VirtualKey = false }
vm({ CARGO = true })
for _, sp in ipairs({ true, false }) do
    v.trunk.d.locked = true
    check(run(sp, { unlockAct(owner, v.trunk) }) and not v.trunk.d.locked,
        "VM CARGO share only (VirtualKey off), phone key in a bag, " .. (sp and "SP" or "MP") .. ": the liftgate's handle unlocks")
end
v.trunk.d.locked = false
SandboxVars.MinidoracatVehicleManager = nil
-- not ready yet: VehicleManager's guard judges nothing (its G.decide). The lid's rule (K.lidKey) fails closed; the
-- handle's phone key does not. Only the lock is held to here: the open itself runs vanilla's, alarm and all, in that gap.
vm({}, "NOT_READY")
local nr = scenario(false, "openHood", owner)
check(nr.locked and not nr.open and not K.lidKey(v, v.frunk, owner), "VM not ready: a phone key in a bag leaves the lid locked")
v.doors[1].d.locked = true
check(run(false, { unlockAct(owner, v.doors[1]) }) and not v.doors[1].d.locked,
    "VM not ready: a phone key in a bag unlocks the cabin door, as the key in hand would")
K.setLocked(v, true)
vm({})
local r10 = scenario(false, "mechanics", stranger)
check(as(true, false, function() return not ignored(stranger, v.frunk) end) and kept(r10) and r10.said == 0 and not r10.win,
    "VM claimed car, no share: the unlock is queued, VM's refusal of it speaks, not us")
local queries = #vmQ > 0
for _, q in ipairs(vmQ) do queries = queries and q end
check(queries, "the hood: every question of ours to VehicleManager is a query (its guard records the action itself)")
MinidoracatVehicleManagerAPI = nil
v.frunk.d.locked, v.frunk.d.open = true, false
do -- #3 phone key handle pull unlocks whole car on open complete (F1: 4-matrix VM VirtualKey on/off x SP/MP + bounds)
    local function openDoorAct(car, part, chr) local a = ISOpenVehicleDoor:new(chr, car, part); a.kind = "open"; return a end
    local pv = tesla({ pct = 80 })
    local pBag = player("p3bag", container(bag("Base.Bag_Schoolbag", key(K.PHONE_KEY, pv.keyId))), pv.x - 1, pv.y)
    local pLoose = player("p3loose", container(key(K.PHONE_KEY, pv.keyId)), pv.x - 1, pv.y)
    local pCard = player("p3card", container(key(K.CARD, pv.keyId)), pv.x - 1, pv.y)
    local function resetLocks(car)
        K.setLocked(car, true)
        for _, d in ipairs(car.doors) do d.d.open = false end
        car.trunk.d.open, car.frunk.d.open = false, false
    end
    local function allLocked(car)
        return car.doors[1].d.locked and car.doors[2].d.locked and car.doors[3].d.locked
            and car.doors[4].d.locked and car.trunk.d.locked and car.frunk.d.locked
    end
    local function allUnlocked(car)
        return not car.doors[1].d.locked and not car.doors[2].d.locked and not car.doors[3].d.locked
            and not car.doors[4].d.locked and not car.trunk.d.locked and not car.frunk.d.locked
    end
    local function pull(sp, part, chr)
        local q = as(not sp, false, function()
            local u = ISUnlockVehicleDoor:new(chr, part); u.kind = "unlock"
            return { u, openDoorAct(pv, part, chr) }
        end)
        return run(sp, q)
    end
    for _, mode in ipairs({ { "SP", true }, { "MP", false } }) do
        local label, sp = mode[1], mode[2]
        resetLocks(pv)
        pull(sp, pv.doors[1], pBag)
        check(allUnlocked(pv), "#3 " .. label .. " (no VM): bag phone key outside unlocks cabin + trunk + frunk")

        resetLocks(pv)
        pull(sp, pv.doors[1], pLoose)
        check(allUnlocked(pv), "#3 " .. label .. " (no VM): loose phone key outside unlocks cabin + trunk + frunk")

        resetLocks(pv)
        pBag.vehicle = pv
        pull(sp, pv.doors[1], pBag)
        check(not pv.doors[1].d.locked and pv.doors[2].d.locked and pv.trunk.d.locked and pv.frunk.d.locked,
            "#3 " .. label .. ": seated inside unlocks only pulled door")
        pBag.vehicle = nil

        resetLocks(pv)
        pBag.x = pv.x - 12
        pull(sp, pv.doors[1], pBag)
        check(not pv.doors[1].d.locked and pv.doors[2].d.locked and pv.trunk.d.locked and pv.frunk.d.locked,
            "#3 " .. label .. ": beyond T.NEAR (>10 tiles) does not unlock whole car")
        pBag.x = pv.x - 1

        resetLocks(pv)
        pBag.z = 1
        pull(sp, pv.doors[1], pBag)
        check(not pv.doors[1].d.locked and pv.doors[2].d.locked and pv.trunk.d.locked and pv.frunk.d.locked,
            "#3 " .. label .. ": different floor (z=1) does not unlock whole car")
        pBag.z = 0

        resetLocks(pv)
        pull(sp, pv.doors[1], pCard)
        check(pv.doors[1].d.open and not pv.doors[1].d.locked
            and pv.doors[2].d.locked and pv.doors[3].d.locked and pv.doors[4].d.locked
            and pv.trunk.d.locked and pv.frunk.d.locked,
            "#3 " .. label .. ": loose key card (no phone) opens pulled door only; other cabin doors and lids stay locked")

        resetLocks(pv)
        pull(sp, pv.frunk, pBag)
        check(pv.doors[1].d.locked and not pv.frunk.d.locked, "#3 " .. label .. ": frunk open unlocks only frunk (K.lidKey)")
    end

    -- F1 4-matrix: VirtualKey (on=nil/true, off=false) x (SP, MP server) via guardedStart / guarded
    for _, vk in ipairs({ true, false }) do
        SandboxVars.MinidoracatVehicleManager = { VirtualKey = vk }
        for _, mode in ipairs({ { "SP", true }, { "MP", false } }) do
            local label, sp = (vk and "VK on " or "VK off ") .. mode[1], mode[2]
            local grant = { PASSENGER = true }
            local asked = {}
            MinidoracatVehicleManagerAPI = { canUse = function(_, _, perm, ctx)
                asked[#asked + 1] = ctx and ctx.query == true
                if grant[perm] then return true, "SHARED" end
                return false, "NOT_AUTHORIZED"
            end }

            resetLocks(pv)
            asked = {}
            pull(sp, pv.doors[1], pBag)
            local allQ = #asked > 0
            for _, q in ipairs(asked) do if not q then allQ = false end end
            check(not pv.doors[1].d.locked and not pv.doors[2].d.locked and not pv.doors[3].d.locked and not pv.doors[4].d.locked
                and pv.trunk.d.locked and pv.frunk.d.locked and allQ,
                "#3 VM " .. label .. " PASSENGER-only: cabin unlocked on open, trunk & frunk kept locked")

            grant = { PASSENGER = true, CARGO = true }
            resetLocks(pv)
            pull(sp, pv.doors[1], pBag)
            check(not pv.doors[2].d.locked and not pv.trunk.d.locked and pv.frunk.d.locked,
                "#3 VM " .. label .. " PASSENGER+CARGO: cabin & trunk unlocked, frunk kept locked")

            grant = { PASSENGER = true, REPAIR = true }
            resetLocks(pv)
            pull(sp, pv.doors[1], pBag)
            check(not pv.doors[2].d.locked and pv.trunk.d.locked and not pv.frunk.d.locked,
                "#3 VM " .. label .. " PASSENGER+REPAIR: cabin & frunk unlocked, trunk kept locked")

            -- distance > T.NEAR, different floor, seated -> pulled door opens, other doors stay locked
            resetLocks(pv)
            pBag.x = pv.x - 12
            pull(sp, pv.doors[1], pBag)
            check(not pv.doors[1].d.locked and pv.doors[2].d.locked and pv.trunk.d.locked,
                "#3 VM " .. label .. " too far (>T.NEAR): no whole-car unlock")
            pBag.x = pv.x - 1

            resetLocks(pv)
            pBag.z = 1
            pull(sp, pv.doors[1], pBag)
            check(not pv.doors[1].d.locked and pv.doors[2].d.locked and pv.trunk.d.locked,
                "#3 VM " .. label .. " different floor (z=1): no whole-car unlock")
            pBag.z = 0

            resetLocks(pv)
            pBag.vehicle = pv
            pull(sp, pv.doors[1], pBag)
            check(not pv.doors[1].d.locked and pv.doors[2].d.locked and pv.trunk.d.locked,
                "#3 VM " .. label .. " seated inside: no whole-car unlock")
            pBag.vehicle = nil

            -- pulling trunk lid with CARGO: trunk unlocks & opens, cabin stays locked
            grant = { CARGO = true }
            resetLocks(pv)
            pull(sp, pv.trunk, pBag)
            check(pv.doors[1].d.locked and not pv.trunk.d.locked and pv.frunk.d.locked,
                "#3 VM " .. label .. " CARGO-only pulling trunk: trunk unlocked, cabin & frunk kept locked")
            MinidoracatVehicleManagerAPI = nil
        end
    end
    SandboxVars.MinidoracatVehicleManager = nil
end
HaloTextHelper, T.ClientCommands.deny = haloBefore, denyBefore
end
-- the action's vehicle and part are separate arguments: this car's key must not unlock another car's lid or door
local otherLid, otherDoor = door("EngineDoor"), door("DoorFrontLeft")
otherLid.d.locked, otherDoor.d.locked = true, true
otherLid.getVehicle = function() return {} end
otherDoor.getVehicle = otherLid.getVehicle
ISOpenVehicleDoor.complete({ vehicle = v, part = otherLid, character = loose })
check(otherLid.d.locked and not otherLid.d.open, "frunk: a key for car A does not unlock car B's lid (vehicle/part mismatch)")
check(not phoneUnlocks(v, otherDoor, owner) and otherDoor.d.locked, "handle: phone key for car A leaves car B's door locked")
otherLid.d.locked, otherLid.d.open = false, true -- car B's lid, unlocked and open
ISCloseVehicleDoor.complete({ vehicle = v, part = otherLid, character = loose })
check(v:areAllDoorsLocked() and not otherLid.d.open and not otherLid.d.locked,
    "frunk: shutting car B's lid in an action naming locked car A does not lock B's lid")
v.doors[1].d.broken = true
ISUnlockVehicleDoor.complete(unlock)
check(v.doors[1].d.locked, "handle: broken lock -> stays locked")
v.doors[1].d.broken = false
local srv = isServer
isServer = function() return false end
ISUnlockVehicleDoor.complete(unlock)
check(v.doors[1].d.locked, "handle: complete() off the server (SP runs it in start) -> no unlock there")
ISUnlockVehicleDoor.start(unlock)
check(not v.doors[1].d.locked, "handle (SP start): phone key in a bag unlocks before the vanilla lock check")
isServer = srv
v.doors[1].d.locked = true
local cli = isClient
isClient = function() return true end
isServer = function() return false end
ISUnlockVehicleDoor.start(unlock)
check(v.doors[1].d.locked, "handle (MP client start): never unlocks locally")
isClient, isServer = cli, srv
ISUnlockVehicleDoor.new, ISUnlockVehicleDoor.start, ISUnlockVehicleDoor.complete, ISUnlockVehicleDoor.stop =
    unlockBefore.new, unlockBefore.start, unlockBefore.complete, unlockBefore.stop -- other tests' fake parts have no getDoor
vanillaOpen = false

-- ------------------------------------------------------------------ starting with the phone key or key card in a bag
local starts = {}
function v:tryStartEngine(haveKey) starts[#starts + 1] = haveKey end
function v:isDriver(p) return p.vehicle == self end
function v:isHotwired() return self.hotwired == true end
local function start(p) starts = {}; ISStartVehicleEngine.complete({ character = p }); return starts[1] end
local otherCard = player("othercard", container(bag("Base.Wallet", item(K.CARD, v.keyId + 1))), v.x, v.y)
-- each start with one key only (the owner carries both: the card in the wallet would hide a broken phone-key branch)
local phoneOnly = player("phoneonly", container(bag("Base.Bag_Schoolbag", key(K.PHONE_KEY, v.keyId))), v.x, v.y)
walletOnly.vehicle, stranger.vehicle, otherCard.vehicle, phoneOnly.vehicle = v, v, v, v
check(start(phoneOnly) == true, "start: phone key in a bag (no card) -> tryStartEngine(true) (vanilla would pass false)")
check(start(walletOnly) == true, "start: key card in the wallet -> tryStartEngine(true) (vanilla would pass false)")
check(start(stranger) == false, "start: no key -> vanilla haveKey false")
check(start(otherCard) == false, "start: another car's key card in the wallet -> vanilla haveKey false")
local cardLoose = player("cardloose", container(key(K.CARD, v.keyId)), v.x, v.y)
cardLoose.vehicle = v
check(start(cardLoose) == true and K.bagKeyStarts(cardLoose, v) == false, "start: loose key card -> vanilla path (goes into the ignition)")
v.hotwired = true
check(K.bagKeyStarts(phoneOnly, v) == false and K.bagKeyStarts(walletOnly, v) == false, "start: hotwired -> vanilla path")
v.hotwired, walletOnly.vehicle, stranger.vehicle, otherCard.vehicle, phoneOnly.vehicle = nil, nil, nil, nil, nil

-- ------------------------------------------------------------------ the accelerator: same keys as the power key (issue #22)
H.section("W with the key in a bag (issue #22)")
do
    local names = { "getCore", "getNumActivePlayers", "getSpecificPlayer", "isKeyDown", "MinidoracatVehicleManagerAPI" }
    local save = {}
    for _, n in ipairs(names) do save[n] = rawget(_G, n) end
    local events = { "OnPlayerUpdate", "OnTick", "OnSave" }
    local passedOn, before = true, {}
    for _, e in ipairs(events) do before[e] = H.count(e) end
    local car, other = tesla({ pct = 70 }), tesla({ pct = 70 })
    car.keyId, other.keyId = v.keyId + 50, v.keyId + 51
    local engine = { id = "Engine" }
    car.parts.Engine = engine
    local cond, quality, keyboard, volts, empty = 100, 100, true, 1, false
    engine.getCondition = function() return cond end
    function car:getEngineQuality() return quality end
    function car:isKeyboardControlled() return keyboard end
    function car:isDriver(p) return p.vehicle == self and p.seat ~= 1 end
    function car:getDriver() return self.drv end
    function car:isEngineRunning() return self.running == true end
    function car:getBatteryCharge() return self.v12 end
    function car:hasEnoughGasToRun() return not empty end
    local denied, deny = {}, T.deny
    T.deny = function(p, why) denied[#denied + 1] = p == car.drv and why end
    local lent -- something saved with the car, or that holds the player, was touched
    for _, f in ipairs({ "setHotwired", "setKeysInIgnition", "setKeyId" }) do car[f] = function() lent = true end end
    -- BaseVehicle.java:7586-7628: from Idle only, the 12V charged before the key is looked at; a dead 12V fails the start,
    -- a drive unit at 0 is refused without a charge
    function car:tryStartEngine(haveKey)
        self.tries = self.tries + 1
        local allowed = haveKey or self:isHotwired()
        if cond > 0 and quality > 0 then
            if self.running or self:isEngineStarted() or self.stopping then return end
            local was = self.v12
            self.charged, self.v12 = self.charged + 1, math.max(was - 0.025, 0)
            if was <= 0.1 then self.failing = 4 return end
            if allowed then self.starting = true return end
        elseif allowed then return end
        self.noKey = self.noKey + 1
        if self.drv then self.drv.icon = true end
    end
    function car:engineDoStarting() self.starting, self.begun = true, self.begun + 1 end -- VehicleEngine.java:348-353
    function car:isEngineStarted() return self.starting == true or self.failing ~= nil end -- :365-370
    local function vanilla(p) -- VehicleCommands.lua:10-26; SP CarController.java:334-337
        local w = p:getVehicle()
        if w and w:isDriver(p) then w:tryStartEngine(p:getInventory():haveThisKeyId(w:getKeyId()) ~= nil) end
    end
    local function reset(p)
        car.starting, car.running, car.stopping, car.failing = nil, nil, nil, nil
        car.tries, car.charged, car.noKey, car.begun, car.v12, denied = 0, 0, 0, 0, volts, {}
        car.drv, p.vehicle, p.icon = p.seat ~= 1 and p or nil, car, nil
    end
    local function onRecord(log)
        local n = 0
        for _, e in ipairs(log) do if e[3] == "DRIVE" and not e[4] then n = n + 1 end end
        return n
    end
    local drawn -- SP: the missing-key icon was still up when a frame was drawn
    local function mpW(p)
        reset(p)
        passedOn = T.guardCommand("vehicle", "startEngine", p, {}) == false and passedOn
        vanilla(p)
        drawn = car.noKey > 0
        return car.starting == true
    end
    local W, ALT, S = 17, 200, 31
    local held = {}
    isKeyDown = function(k) return held[k] == true end
    getCore = function()
        return { getKey = function(_, n) return n == "Forward" and W or S end,
            getAltKey = function(_, n) return n == "Forward" and ALT or 208 end }
    end
    getNumActivePlayers = function() return 1 end
    -- SP, a frame after the key events: the driver's OnPlayerUpdate; the controller on the pedals read the frame before, one
    -- try per press (its mark clears on a frame without force); a motor at rest parks the car, the pedals forgotten;
    -- the pedals read again; the player's actions (inFrame); OnTick; the picture (IsoPlayer.java:2286,4325-4341,
    -- CarController.java:127-360,985-993, BaseVehicle.java:4670-4677, IngameState.java:1527,1644). A drunk driver's pedals
    -- are dropped, now and then in the game, always here, while the motor is not Idle (:188-195)
    local takesInput, drunk, inFrame, ctrlW, pedal, tried = true, false, nil, false, false, false
    local other1 = { getPlayerNum = function() return 1 end }
    local function frames(p, count)
        for _ = 1, count do
            if not H.paused then
                H.fire("OnPlayerUpdate", other1) -- split screen: must not count as the driver's
                H.fire("OnPlayerUpdate", p)
                if p.vehicle == car and car.drv == p then -- isKeyboardControlled
                    local idle = not (car.running or car:isEngineStarted() or car.stopping)
                    if drunk and not idle then pedal = false end
                    if pedal and not tried and idle then
                        tried = true
                        vanilla(p)
                    end
                    if not pedal then tried = false end
                    pedal = pedal and car.running == true
                    if takesInput then
                        pedal = (held[W] or held[ALT]) and (not ctrlW or held.ctrl) and not held[S] and not held.brake or false
                    end
                end
                -- the motor: a failed start is back to Idle 1.5 s later (VehicleEngine.java:196-225), so is one shut off
                for _, s in ipairs({ "failing", "stopping" }) do car[s] = car[s] and car[s] > 1 and car[s] - 1 or nil end
                if car.starting and (empty or car.v12 <= 0.1) then car.starting, car.failing = nil, 4 end
                if inFrame then inFrame() end
                H.fire("OnTick")
                drawn = drawn or p.icon == true
            end
        end
    end
    local function settled()
        for _, e in ipairs(events) do if H.count(e) ~= before[e] then return false end end
        return not lent
    end
    local function sit(p, keys)
        reset(p)
        pedal, tried, drawn, lent, held = false, false, false, false, keys
        getSpecificPlayer = function(i) return i == 0 and p or nil end
    end
    local function spW(p, ...)
        local keys, k = ...
        sit(p, keys or { [W] = true })
        T.onDriveKey(k or W)
        frames(p, 12)
        held = {}
        frames(p, 3)
        check(settled(), "SP: nothing saved with the car touched, no handler left once W is up")
        return car.starting == true
    end
    local n = 0
    local function driver(...)
        n = n + 1
        local p = player("wdrv" .. n, container(...), car.x, car.y)
        function p:SayDebug(text) self.icon = text ~= "" end
        function p:setBlockMovement() lent = true end
        return p
    end
    local phoneTwo = key(K.PHONE_KEY, other.keyId) -- paired with car, then with other: vanilla sees other's keyId only
    T.Store.get("phones")[tostring(phoneTwo.id)] = { car.keyId, other.keyId }
    local bagged = {
        { "card in a wallet", driver(bag("Base.Wallet", key(K.CARD, car.keyId))) },
        { "card in a bag", driver(bag("Base.Bag_Schoolbag", key(K.CARD, car.keyId))) },
        { "phone key in a bag", driver(bag("Base.Bag_Schoolbag", key(K.PHONE_KEY, car.keyId))) },
        { "loose phone paired last with another car", driver(phoneTwo) },
    }
    local wallet = bagged[1][2]
    local loose, ring = driver(key(K.CARD, car.keyId)), driver(bag("Base.KeyRing", key(K.CARD, car.keyId)))
    local none, wrong = driver(), driver(bag("Base.Wallet", key(K.CARD, car.keyId + 7)))
    local rider = driver(bag("Base.Wallet", key(K.CARD, car.keyId)))
    rider.seat = 1

    local function asked() -- a VehicleManager that lets `yes` drive
        local log = {}
        return log, function(yes, why)
            MinidoracatVehicleManagerAPI = { canUse = function(p, w, code, ctx)
                log[#log + 1] = { p, w, code, ctx.query == true }
                return p == yes, p == yes and (why or "OWNER") or "NOT_AUTHORIZED"
            end }
        end
    end
    for _, side in ipairs({ "MP", "SP" }) do
        local sp = side == "SP"
        H.side(false, not sp)
        local press = sp and spW or mpW
        for _, vm in ipairs({ "no VehicleManager", "VehicleManager" }) do
            local at = side .. ", " .. vm .. ": "
            for _, c in ipairs(bagged) do
                MinidoracatVehicleManagerAPI = nil
                if vm == "VehicleManager" then local _, allow = asked(); allow(c[2]) end
                check(press(c[2]) and car.charged == 1 and not drawn, at .. c[1] .. ": starts, 12V charged once, no missing-key icon")
            end
            MinidoracatVehicleManagerAPI = nil
            if vm == "VehicleManager" then local _, allow = asked(); allow(none) end
            check(not press(none) and car.charged == 1 and drawn, at .. "no key: vanilla's refusal, as before")
            check(not press(wrong) and car.charged == 1 and drawn, at .. "another car's card in the wallet: does not start")
        end
        MinidoracatVehicleManagerAPI = nil
        check(press(loose) and car.tries == 1 and press(ring) and car.tries == 1 and car.begun == 0,
            side .. ": loose card or keyring: vanilla's start alone")
        car.hotwired = true
        check(press(wallet) and car.tries == 1 and car.begun == 0, side .. ": hotwired: vanilla's start alone")
        car.hotwired = nil
        check(not press(rider) and car.begun == 0 and car.tries == 0, side .. ": a passenger's card: nothing")
        cond = 0
        check(not press(wallet) and car.tries == 1 and car.charged == 0, side .. ": drive unit at 0% condition: vanilla's try alone")
        cond, quality = 100, 0
        check(not press(wallet) and car.tries == 1 and car.charged == 0, side .. ": drive unit at quality 0: vanilla's try alone")
        quality = 100
        local pack = T.Battery.part(car):getModData()
        pack.chg = { kind = "WallConnector" }
        check(not press(wallet) and car.charged == 1 and drawn, side .. ": plugged in as W goes down (then held back, test_hud.lua): vanilla's try alone")
        pack.chg = nil
        -- VehicleManager: refused = no start from us; UNCLAIMED and an admin override start. A real use, on its record
        local log, allow = asked()
        allow(nil)
        check(not press(wallet) and car.charged == 1 and drawn and onRecord(log) == 1,
            side .. ": VehicleManager refuses DRIVE: the bagged card does not start it, the refusal goes on its record once")
        allow(wallet, "UNCLAIMED")
        check(press(wallet), side .. ": VehicleManager, nobody's car: starts")
        allow(wallet, "ADMIN")
        check(press(wallet) and log[#log][4] == false, side .. ": VehicleManager admin override: starts, on its record")
        -- W while the motor runs or is starting asks nobody
        local log2, allow2 = asked()
        allow2(wallet)
        for _, state in ipairs({ "running", "starting" }) do
            sit(wallet, { [W] = true })
            car[state] = true
            if sp then T.onDriveKey(W); frames(wallet, 12); held = {}; frames(wallet, 3)
            else T.guardCommand("vehicle", "startEngine", wallet, {}) end
            check(car.charged == 0 and car.begun == 0 and #log2 == 0 and settled(),
                side .. ": motor " .. state .. ": no try, VehicleManager not asked")
        end
        MinidoracatVehicleManagerAPI = nil
    end
    -- MP: VehicleManager after 0.20.1 guards tryStartEngine itself (its ActionGuards.lua mayStart): one entry a press, its own
    H.side(false, true)
    local try, mvm = car.tryStartEngine, rawget(_G, "MinidoracatVehicleManager")
    MinidoracatVehicleManager = { Guards = { R = { wrapped = { tryStartEngine = true } } } }
    function car:tryStartEngine(haveKey)
        if MinidoracatVehicleManagerAPI.canUse(self.drv, self, "DRIVE", { query = self:isEngineStarted() }) then try(self, haveKey) end
    end
    local log1, allow1 = asked()
    allow1(nil)
    check(not mpW(wallet) and car.charged == 0 and onRecord(log1) == 1, "MP, VehicleManager guarding tryStartEngine: refused, on its record once")
    log1, allow1 = asked()
    allow1(wallet, "ADMIN")
    check(mpW(wallet) and car.charged == 1 and onRecord(log1) == 1, "MP, VehicleManager guarding tryStartEngine: admin override starts, on its record once")
    -- one that could not put its guard on, or has none (0.20.1): the entry is ours
    car.tryStartEngine, MinidoracatVehicleManager = try, { Guards = { R = { wrapped = {} } } }
    log1, allow1 = asked()
    allow1(nil)
    check(not mpW(wallet) and onRecord(log1) == 1, "MP, VehicleManager without that guard: refused, on its record once")
    MinidoracatVehicleManager, MinidoracatVehicleManagerAPI = mvm, nil
    -- a start sure to fail is left to vanilla's one try, the driver told why
    local sure = { { "empty pack", true, 1, "CANT_START" }, { "12V at 12%", false, 0.12, "NO_12V" },
        { "12V at 12.5%", false, 0.125, "NO_12V" } }
    for _, c in ipairs(sure) do
        empty, volts = c[2], c[3]
        check(not mpW(wallet) and not car:isEngineStarted() and car.charged == 1 and #denied == 1 and denied[1] == c[4],
            "MP, " .. c[1] .. ": not begun, 12V charged once, " .. c[4])
        mpW(none)
        check(#denied == 0, "MP, " .. c[1] .. ", no key: only vanilla's refusal")
    end
    empty, volts = false, 0.12501
    check(mpW(wallet) and #denied == 0, "MP, 12V just over 12.5%: starts")
    volts = 1
    -- the command again while the first start is on its way, then failed
    check(mpW(wallet), "MP: starts")
    for _, state in ipairs({ "starting", "failing" }) do
        car.starting, car.failing = nil, nil
        car[state] = 4
        if state == "starting" then car.starting = true end
        T.guardCommand("vehicle", "startEngine", wallet, {})
        vanilla(wallet)
        check(car.charged == 1 and car.noKey == 0, "MP: startEngine again while " .. state .. ": no second 12V charge, no icon")
    end
    check(passedOn, "MP: the command always goes on to vanilla")

    -- SP: whether and when a press starts the motor is the controller's to say
    H.side(false, false)
    for _, c in ipairs(sure) do
        for _, d in ipairs({ false, true }) do
            empty, volts, drunk = c[2], c[3], d
            check(not spW(wallet) and car.begun == 0 and car.charged == 1 and not drawn and #denied == 1 and denied[1] == c[4],
                "SP, " .. c[1] .. (d and ", drunk" or "") .. ", W held: not begun, 12V charged once, " .. c[4])
            spW(none)
            check(#denied == 0 and car.charged == 1, "SP, " .. c[1] .. (d and ", drunk" or "") .. ", no key: only vanilla's refusal")
        end
    end
    empty, volts, drunk = true, 1, true
    spW(loose)
    check(car.charged > 1, "the model: drunk, empty pack, a loose card, W held: vanilla itself charges again")
    empty = false
    check(spW(wallet) and car.charged == 1 and not drawn, "SP, drunk: starts, 12V charged once")
    drunk, volts = false, 0.12501
    check(spW(wallet) and #denied == 0, "SP, 12V just over 12.5%: starts")
    empty, volts = true, 1
    -- let go and pressed again: a new press, a charge of its own
    sit(wallet, { [W] = true })
    T.onDriveKey(W)
    frames(wallet, 3)
    held = {}
    frames(wallet, 1)
    held = { [W] = true }
    T.onDriveKey(W)
    frames(wallet, 12)
    check(car.begun == 0 and car.charged == 2 and #denied == 2 and not drawn, "SP, empty pack: W again: told again, on its own charge")
    held = {}
    frames(wallet, 3)
    check(settled(), "SP: and no handler left")
    empty, volts = false, 0.08
    spW(wallet)
    check(car.begun == 0 and car.charged == 1, "SP: a flat 12V: vanilla's failed start alone")
    volts = 1
    check(spW(wallet, { [ALT] = true }, ALT), "SP: the binding's second key starts it too")
    check(not spW(wallet, { [S] = true }, S) and car.tries == 0, "SP: reverse: no")
    check(not spW(wallet, { [W] = true, [S] = true }, S) and car.tries == 0, "SP: reverse pressed with W held: no")
    check(not spW(wallet, { [30] = true }, 30) and car.tries == 0, "SP: another key: no")
    keyboard = false
    spW(wallet)
    check(car.begun == 0, "SP: split screen, another player's car: vanilla's try alone")
    keyboard = true
    -- a press the controller does not act on: no start, VehicleManager not asked
    local log3, allow3 = asked()
    allow3(nil)
    check(not spW(wallet, { [W] = true, brake = true }) and car.tries == 0 and #log3 == 0, "SP: W with the brake held: nothing, VehicleManager not asked")
    takesInput = false
    check(not spW(wallet) and car.tries == 0 and #log3 == 0, "SP: the controller takes no input (thruster, aiming, a tire missing): nothing")
    takesInput = true
    MinidoracatVehicleManagerAPI = nil
    -- the controller acts later than the second update: W stays held, the try is seen whenever it comes
    local function later(keys, change, what)
        sit(wallet, keys)
        T.onDriveKey(W)
        frames(wallet, 5)
        check(car.tries == 0, "SP: " .. what .. ": not yet")
        change()
        frames(wallet, 8)
        check(car.starting and car.charged == 1 and car.begun == 1 and not drawn, "SP: " .. what .. ": starts, 12V charged once")
        held = {}
        frames(wallet, 3)
        check(settled(), "SP: " .. what .. ": no handler left")
    end
    later({ [W] = true, brake = true }, function() held.brake = nil end, "the brake let go with W held")
    ctrlW = true
    later({ [W] = true }, function() held.ctrl = true end, "W then Ctrl of a Ctrl+W binding")
    ctrlW = false
    later({ [W] = true, [S] = true }, function() held[S] = nil end, "S let go with W held")
    later({ [W] = true, [ALT] = true, brake = true }, function()
        T.onDriveKey(ALT)
        held[ALT] = nil
        frames(wallet, 2)
        held.brake = nil
    end, "the binding's second key tapped with W and the brake held")
    -- W already down as he takes the driver's seat: no key event. The 12V reads one charge less than the last press saw
    spW(none)
    sit(wallet, { [W] = true })
    wallet.seat, car.drv, car.v12 = 1, nil, 0.975
    T.onDriveKey(W)
    frames(wallet, 3)
    check(settled() and car.tries == 0, "SP: W held in the passenger seat: nothing")
    inFrame = function() inFrame, wallet.seat, car.drv = nil, nil, wallet; T.onDriveSeat() end
    frames(wallet, 8)
    check(car.starting and car.charged == 1 and not drawn, "SP: over to the driver's seat with W held: starts, 12V charged once")
    held = {}
    frames(wallet, 3)
    sit(wallet, {})
    T.onDriveSeat()
    check(settled(), "SP: takes the seat with no key down: nothing watched")
    -- S tapped with W held must not end the watch on W
    sit(wallet, { [W] = true, brake = true })
    T.onDriveKey(W)
    frames(wallet, 2)
    held[S] = true
    T.onDriveKey(S)
    frames(wallet, 2)
    held[S] = nil
    frames(wallet, 2)
    held.brake = nil
    frames(wallet, 4)
    check(car.starting and car.charged == 1 and not drawn, "SP: S tapped while W is held: W still starts it")
    -- W stays down, there is nothing left to wait for: the handlers go at once, not when it is let go
    for _, c in ipairs({ { "refused (no key)", none, function() end },
        { "got out", wallet, function() wallet.vehicle, car.drv = nil, nil end },
        { "moved to another seat", wallet, function() wallet.seat = 1 end },
        { "started with the power key", wallet, function() car.running = true end } }) do
        sit(c[2], { [W] = true, brake = c[2] ~= none or nil })
        T.onDriveKey(W)
        frames(c[2], 3)
        c[3]()
        frames(c[2], 1)
        check(settled(), "SP: " .. c[1] .. " with W held: no handler left")
        wallet.seat = nil
    end
    -- W while the motor is being shut off
    sit(wallet, { [W] = true })
    car.stopping = 6
    T.onDriveKey(W)
    frames(wallet, 12)
    check(car.starting and car.charged == 1 and not drawn, "SP: W held while the motor shuts off: starts once it is at rest")
    -- a tap: up again by the time the controller acts on it, or never read
    sit(wallet, { [W] = true })
    T.onDriveKey(W)
    frames(wallet, 1)
    held = {}
    frames(wallet, 3)
    check(car.starting and not drawn and settled(), "SP: a tap of one frame: starts")
    sit(wallet, {})
    T.onDriveKey(W)
    frames(wallet, 3)
    check(car.tries == 0 and settled(), "SP: a tap too short to be read: nothing, no handler left")
    -- a second press within a few frames of one that started nothing
    for gap = 1, 5 do
        sit(wallet, { [W] = true, brake = true })
        T.onDriveKey(W)
        frames(wallet, gap)
        held = { [W] = true }
        T.onDriveKey(W)
        check(H.count("OnTick") == before.OnTick + 1 and H.count("OnPlayerUpdate") == before.OnPlayerUpdate + 1,
            "SP: W again " .. gap .. " frames after: watched once")
        frames(wallet, 12)
        check(car.starting and car.charged == 1 and not drawn, "SP: W again " .. gap .. " frames after a press that started nothing: starts")
        held = {}
        frames(wallet, 3)
    end
    H.paused = true
    sit(wallet, { [W] = true })
    T.onDriveKey(W)
    frames(wallet, 5)
    check(car.tries == 0, "SP: paused: nothing")
    H.paused = false
    frames(wallet, 3)
    check(car.starting and not drawn, "SP: W still held after the pause: starts")
    held = {}
    frames(wallet, 3)
    -- split screen: the other player takes the 12V out while W is held with the brake on
    for _, left in ipairs({ 1, 0.025 }) do
        sit(wallet, { [W] = true, brake = true })
        car.v12 = left
        T.onDriveKey(W)
        frames(wallet, 2)
        inFrame = function() inFrame, car.v12 = nil, 0 end
        frames(wallet, 2)
        check(car.begun == 0 and car.tries == 0 and car.v12 == 0 and #denied == 0,
            "SP: a 12V at " .. left * 100 .. "% taken out: not the controller's try, nothing")
        held = {}
        frames(wallet, 3)
    end
    -- in the very frame of the controller's try: out of the car, or the key handed away
    for _, c in ipairs({ { "got out", function() wallet.vehicle, car.drv = nil, nil end },
        { "the card gone from the wallet", function() car.keyId = car.keyId + 9 end } }) do
        local id = car.keyId
        sit(wallet, { [W] = true })
        inFrame = function() if car.tries == 1 then c[2]() end end
        T.onDriveKey(W)
        frames(wallet, 3)
        inFrame, held, car.keyId = nil, {}, id
        frames(wallet, 3)
        check(car.tries == 1 and car.begun == 0 and settled(), "SP: " .. c[1] .. " in the frame of the try: no start, no handler left")
    end
    check(spW(wallet), "SP: and with all of that gone it starts")
    -- MP: past the budget only vanilla looks, a modified client can't make the server search the bags on end
    H.side(false, true)
    local CR, flood = T.CommandRate, driver(bag("Base.Wallet", key(K.CARD, car.keyId)))
    local real, looks = K.bagKeyStarts, 0
    K.bagKeyStarts = function(...) looks = looks + 1; return real(...) end
    for _ = 1, 100 do mpW(flood) end
    check(looks == CR.LIMITS.startEngine.max and car.noKey == 1, "MP: startEngine flood: " .. CR.LIMITS.startEngine.max .. " searches, the rest vanilla's own")
    check(mpW(wallet) == true, "MP: another driver's budget is his own")
    K.bagKeyStarts = real

    T.deny = deny
    T.Store.get("phones")[tostring(phoneTwo.id)] = nil
    for _, name in ipairs(names) do rawset(_G, name, save[name]) end
    H.side(false, true)
end

-- ------------------------------------------------------------------ one phone key, several cars (app v2)
H.section("one phone key, several cars")
local carA, carB = tesla({ pct = 70 }), tesla({ pct = 60 })
carB.x, carB.y = carA.x + 40, carA.y
F.fire("OnSpawnVehicleEnd", carA)
F.fire("OnSpawnVehicleEnd", carB)
local phones = T.Store.get("phones")
local mInv = container(key(K.CARD, carA.keyId), key(K.CARD, carB.keyId), item(K.PHONE))
local multi = player("multi", mInv, carA.x, carA.y)
local function phoneOf(inv) return inv:getFirstTypeEvalArgRecurse(K.PHONE_KEY, function() return true end) end
multi.vehicle = carA
cmds.phonePair(multi, { vid = carA:getId(), id = mInv.items[3]:getID() })
local ph = phoneOf(mInv)
local r1 = phones[tostring(ph.id)]
check(ph and ph.keyId == carA.keyId and r1 and #r1 == 1 and r1[1] == carA.keyId and ph.md[K.PAIRED][1] == carA.keyId,
    "first pairing: keyId = car A, recorded { A } (every phone key: no two share an item id), modData mirror { A }")
-- an unrelated plain phone on the same item id (ids are random) pairs: that phone key's record stays
local stray = item(K.PHONE)
stray.id = ph.id
local strayInv = container(key(K.CARD, carB.keyId), stray)
local strayP = player("stray", strayInv, carB.x, carB.y)
strayP.vehicle = carB
cmds.phonePair(strayP, { vid = carB:getId(), id = stray.id })
local strayKey = phoneOf(strayInv)
check(strayKey and strayKey.id ~= ph.id and phones[tostring(ph.id)] == r1 and not K.pairedWith(ph, carB.keyId),
    "a plain phone sharing the item id pairs elsewhere: a new id, the first phone's record untouched")
phones[tostring(strayKey.id)] = nil
check(ph.name == nil and ph.md[K.PAIRED_CARS][1] == "MinidoracatTesla_ModelY", "one car: unnamed, its model in the mirror")
served.one = ph
multi.vehicle = carB
check(K.canPair(multi, carB, ph) == true, "a phone key for A, seated in B with B's card: may add B")
local oldId = ph.id
F.sent = {}
cmds.phonePair(multi, { vid = carB:getId(), id = ph.id })
ph = phoneOf(mInv)
local rec = phones[tostring(ph.id)]
check(ph.keyId == carB.keyId and rec and rec[1] == carA.keyId and rec[2] == carB.keyId and phones[tostring(oldId)] == nil,
    "add B: the item's keyId = B (paired last), the server record { A, B } follows the new item id")
check(ph.name == nil and #ph.md[K.PAIRED_CARS] == 2, "two cars: unnamed, both models in the mirror")
served.two = ph
check(F.lastSent("phonePaired").args.n == 2, "client told: now 2 cars")
cmds.phonePair(multi, { vid = carB:getId(), id = ph.id })
check(lastDeny() == "ALREADY_PAIRED", "B again -> ALREADY_PAIRED")
multi.vehicle = carA
check(select(2, K.canPair(multi, carA, ph)) == "ALREADY_PAIRED", "A (paired first, not the item's keyId) -> ALREADY_PAIRED too")
-- car A, the one vanilla no longer knows (the item carries B's keyId): handle, start, walk-away lock, T.authorized
mInv:Remove(mInv.items[1]); mInv:Remove(mInv.items[1]) -- the cards go: only the phone key counts from here
multi.vehicle = nil
multi.x = carA.x - 1
check(mInv:haveThisKeyId(carA.keyId) == nil and K.phoneKey(multi, carA) == ph and K.phoneKey(multi, carB) == ph,
    "loose phone key: vanilla lookup misses A, Keys.phoneKey finds it for A and B")
carA.doors[1].d.locked = true
check(phoneUnlocks(carA, carA.doors[1], multi) and not carA.doors[1].d.locked, "handle on A with the loose two-car phone: unlocked")
K.setLocked(carB, true)
multi.x = carB.x - 1
local unlockedB = phoneUnlocks(carB, carB.doors[1], multi)
ISOpenVehicleDoor.complete({ vehicle = carB, part = carB.doors[1], character = multi })
check(unlockedB and not carB.doors[1].d.locked and not carB.doors[2].d.locked
    and not carB.trunk.d.locked and not carB.frunk.d.locked,
    "handle on B with the loose phone key: whole car unlocked after door open")
carB.doors[1].d.open = false
carB.doors[1].d.locked = false
local startsA = {}
function carA:tryStartEngine(h) startsA[#startsA + 1] = h end
function carA:isDriver(p) return p.vehicle == self end
function carA:isHotwired() return false end
multi.vehicle = carA
ISStartVehicleEngine.complete({ character = multi })
check(startsA[1] == true, "start A with the loose phone key carrying B's keyId: tryStartEngine(true)")
do -- dead pack (0% condition): ISStartVehicleEngine:complete calls B.check and zeroes leftover raw content before starting
    local deadCar = H.vehicle({ kwh = 30 })
    local dp = T.Battery.part(deadCar)
    dp:setCondition(0)
    dp:setContainerContentAmount(30)
    function deadCar:tryStartEngine() end
    local drv = player("deaddrv", container(), deadCar.x, deadCar.y)
    drv.vehicle, deadCar.driver = deadCar, drv
    ISStartVehicleEngine.complete({ character = drv })
    check(dp:getContainerContentAmount() == 0 and not deadCar:hasEnoughGasToRun(),
        "ISStartVehicleEngine:complete zeroes a marked 0% pack before starting")
    H.removeVehicle(deadCar)
end
multi.vehicle = nil
multi.x = carA.x - K.LOCK_DIST
check(K.canAutoLock(multi, carA) == true, "walk away from A: auto-lock")
check(T.authorized(multi, carA, "PASSENGER") == true and T.legit(multi, carA) == true, "A: authorized and legit (sentry)")
-- a phone paired with A only does nothing at B
local onlyA = player("onlyA", container(key(K.PHONE_KEY, carA.keyId)), carB.x - 1, carB.y)
carB.doors[1].d.locked = true
check(K.phoneKey(onlyA, carB) == nil and not phoneUnlocks(carB, carB.doors[1], onlyA) and carB.doors[1].d.locked,
    "a phone key for A only: B's handle stays locked")
function carB:tryStartEngine(h) self.startArg = h end
function carB:isDriver(p) return p.vehicle == self end
function carB:isHotwired() return false end
onlyA.vehicle = carB
ISStartVehicleEngine.complete({ character = onlyA })
check(carB.startArg == false and not K.bagKeyStarts(onlyA, carB), "a phone key for A only: B does not start")
onlyA.vehicle, onlyA.x = nil, carB.x - K.LOCK_DIST
check(K.canAutoLock(onlyA, carB) == false and T.authorized(onlyA, carB, "PASSENGER") == false and not T.legit(onlyA, carB),
    "a phone key for A only: no walk-away lock, not authorized, not legit at B")
-- a client cannot pair itself by writing the modData mirror (SyncItemModDataPacket): the server reads its own record
local forged = onlyA.inv.items[1]
forged:getModData()[K.PAIRED] = { carB.keyId, carA.keyId } -- (the item's keyId last, as a real mirror)
check(not K.pairedWith(forged, carB.keyId) and K.phoneKey(onlyA, carB) == nil, "forged modData list: the server still says no for B")
local cliSide, srvSide = isClient, isServer
isClient, isServer = function() return true end, function() return false end
check(K.pairedWith(forged, carB.keyId) == true, "(an MP client reads the mirror: menus only, the server checks again)")
isClient, isServer = cliSide, srvSide
-- item ids are random, not unique (InventoryItemFactory.java:139): another phone key on a recorded id inherits nothing
local twin = key(K.PHONE_KEY, carA.keyId)
twin.id = ph.id -- ph: { A, B } on the server, keyId B
check(phones[tostring(ph.id)] ~= nil and not K.pairedWith(twin, carB.keyId) and K.pairedWith(ph, carA.keyId),
    "a phone key on the same item id with another keyId: not paired with B (the record is only its own phone's)")
-- handed over (trade, dropped and picked up): the same item, the same id, so its cars go with it, like a vanilla key
local taker = player("taker", container(), carA.x - 1, carA.y)
mInv:Remove(ph); taker.inv:AddItem(ph)
check(K.phoneKey(taker, carA) == ph and K.phoneKey(taker, carB) == ph and K.phoneKey(multi, carA) == nil
    and K.phoneKey(multi, carB) == nil, "the phone key handed over: the new holder opens A and B, the old one neither")
taker.inv:Remove(ph); mInv:AddItem(ph)
-- remove from phone
F.sent = {}
multi.vehicle = carA
cmds.phoneUnpair(multi, { id = ph.id, key = carB.keyId })
check(lastDeny() == "NOT_OUTSIDE" and phoneOf(mInv) == ph, "remove from phone while in a car: NOT_OUTSIDE (no swap near the ignition)")
multi.vehicle = nil
cmds.phoneUnpair(onlyA, { id = ph.id, key = carA.keyId })
check(lastDeny() == "NO_PHONE_KEY" and phoneOf(mInv) == ph, "unpair someone else's phone: NO_PHONE_KEY, unchanged")
do
    local db = H.gos[T.Store.SYSTEM].md
    db.identityFault = true
    for _, server in ipairs({ false, true }) do
        as(false, server, function()
            cmds.phoneUnpair(multi, { id = ph.id, key = ph.keyId })
            check(isServer() == server and phoneOf(mInv) == ph and #phones[tostring(ph.id)] == 2,
                "store failure leaves the multi-car phone intact, server=" .. tostring(server))
        end)
    end
    db.identityFault = nil
    local id = tostring(ph.id)
    phones[id] = { [2] = carB.keyId }
    cmds.phoneUnpair(multi, { id = ph.id, key = carB.keyId })
    check(lastDeny() == "PAIRING_UNAVAILABLE" and phoneOf(mInv) == ph and phones[id][2] == carB.keyId,
        "a sparse phone record is left intact; no item swap")
    phones[id] = rec
end
cmds.phoneUnpair(multi, { id = ph.id, key = carB.keyId })
ph = phoneOf(mInv)
local r2 = phones[tostring(ph.id)]
check(ph.keyId == carA.keyId and r2 and #r2 == 1 and ph.name == nil and ph.md[K.PAIRED_CARS][1] == "MinidoracatTesla_ModelY"
    and F.lastSent("phoneUnpaired").args.n == 1, "remove B (the item's keyId): keyId back to A, record { A }, A's model again")
served.back = ph
check(K.phoneKey(multi, carB) == nil, "removed: B no longer opens")
multi.vehicle = carB
cmds.phonePair(multi, { vid = carB:getId(), id = ph.id })
check(lastDeny() == "NO_KEY_CARD_HOTWIRE" and phoneOf(mInv).keyId == carA.keyId, "adding B again needs B's card: NO_KEY_CARD_HOTWIRE, still one car")
multi.vehicle = nil -- (removing is done outside a car)
cmds.phoneUnpair(multi, { id = ph.id, key = carA.keyId })
local plainPhone = mInv.items[#mInv.items]
check(phoneOf(mInv) == nil and plainPhone.ft == K.PHONE and plainPhone.keyId == -1 and not plainPhone.md
    and plainPhone.name == nil, "remove the last car: a plain phone again (no keyId, no mirror, unnamed)")
served.plain = plainPhone
-- removing a car that is not the item's keyId leaves the keyId alone
mInv:AddItem(key(K.CARD, carA.keyId)); mInv:AddItem(key(K.CARD, carB.keyId))
multi.vehicle = carA
cmds.phonePair(multi, { vid = carA:getId(), id = plainPhone.id })
multi.vehicle = carB
local planted, plantedId = { 4242, 4343 }, tostring(nextItem) -- another phone's record already on the next item id
phones[plantedId] = planted
cmds.phonePair(multi, { vid = carB:getId(), id = phoneOf(mInv).id })
check(tostring(phoneOf(mInv).id) ~= plantedId and phones[plantedId] == planted and #K.pairedIds(phoneOf(mInv)) == 2,
    "pairing never takes an item id another phone's record has (new instance), that record untouched")
phones[plantedId] = nil
multi.vehicle = nil
cmds.phoneUnpair(multi, { id = phoneOf(mInv).id, key = carA.keyId })
ph = phoneOf(mInv)
check(ph.keyId == carB.keyId and not K.pairedWith(ph, carA.keyId) and #K.pairedIds(ph) == 1,
    "remove A (paired first): keyId stays B, one car left")
multi.vehicle = nil
-- a Model 3 joins a phone whose car B dropped out of the keyId registry (a store from before it): every car keeps its
-- own model or none, never the Model Y's (KeyActions carsOf; the menus and the halo name an unknown one "Tesla")
local carC = tesla({ pct = 50, script = "Base.MinidoracatTesla_Model3" })
carC.x, carC.y = carB.x, carB.y
local reg = T.Store.get("keyIds")
reg[tostring(carB.keyId)] = nil
mInv:AddItem(key(K.CARD, carC.keyId))
multi.vehicle = carC
cmds.phonePair(multi, { vid = carC:getId(), id = ph.id })
ph = phoneOf(mInv)
local cars = ph.md[K.PAIRED_CARS]
check(reg[tostring(carC.keyId)] == "MinidoracatTesla_Model3" and cars[1] == nil and cars[2] == "MinidoracatTesla_Model3",
    "Model 3 added: registered on pairing, its model in the mirror; the unregistered car stays nil, not the Model Y")
multi.vehicle = nil
F.sent = {}
cmds.phoneUnpair(multi, { id = ph.id, key = carB.keyId })
ph = phoneOf(mInv)
check(F.lastSent("phoneUnpaired").args.car == nil and ph.name == nil and #ph.md[K.PAIRED_CARS] == 1
    and ph.md[K.PAIRED_CARS][1] == "MinidoracatTesla_Model3",
    "removing the unregistered car: told with no model (client says 'Tesla'); the Model 3 left is the mirror's one car")
served.m3 = ph
reg[tostring(carB.keyId)] = "MinidoracatTesla_ModelY"
cmds.phoneUnpair(multi, { id = ph.id, key = carC.keyId })
ph = mInv.items[#mInv.items]
check(ph.ft == K.PHONE, "remove the Model 3: a plain phone again")

do -- F6 Roadster Rocket: seatless cabin door (DoorFrontRight) in T.lockState
    local rocket = tesla({ pct = 80, script = "Base.MinidoracatTesla_Roadster2" })
    function rocket:getMaxPassengers() return 1 end
    rocket.parts.DoorFrontRight = rocket.doors[2]
    rocket.doors[1].d.broken, rocket.doors[1].d.locked = true, false
    rocket.doors[2].d.broken, rocket.doors[2].d.open, rocket.doors[2].d.locked = true, true, false
    rocket.trunk.d.locked, rocket.frunk.d.locked = true, true
    local ro = F.player("ro", { keys = { [rocket.keyId] = true } })
    local ok, why = T.Sentry.canArm(ro, rocket)
    check(not ok and why == "BROKEN_LOCK_OPEN",
        "F6 Rocket: seatless DoorFrontRight broken lock open -> Sentry.canArm BROKEN_LOCK_OPEN")

    rocket.doors[2].d.broken, rocket.doors[2].d.open, rocket.doors[2].d.locked = false, false, true
    local rPass = F.player("rpass")
    MinidoracatVehicleManagerAPI = { canUse = function(who, _, perm)
        if who == rPass and perm == "PASSENGER" then return true, "MEMBER" end
        return false, "NOT_SHARED"
    end }
    check(T.lockState(rocket) == true, "F6 Rocket: DoorFrontLeft broken, seatless DoorFrontRight & lids locked -> locked")
    K.setLocked(rocket, false, rPass)
    check(not rocket.doors[2].d.locked and rocket.trunk.d.locked and rocket.frunk.d.locked and T.lockState(rocket) == false,
        "F6 Rocket PASSENGER-only unlock: DoorFrontRight unlocked, lids still locked -> lockState false")
    MinidoracatVehicleManagerAPI = nil
    F.vehicles[rocket.id] = nil
end

-- ------------------------------------------------------------------ phone loot
ProceduralDistributions = { list = { ElectronicStorePhones = { items = { "CordlessPhone", 50 } } } }
F.fire("OnPostDistributionMerge")
F.fire("OnPostDistributionMerge")
local items = ProceduralDistributions.list.ElectronicStorePhones.items
check(#items == 4 and items[3] == K.PHONE and items[4] == K.LOOT.ElectronicStorePhones, "loot: phone added once even when the merge runs twice")

-- ------------------------------------------------------------------ a busy minute against the server's budget
-- The real client (KeysUI.lua) for a minute, a cycle every 10 s (as fast as getting out, walking off and back can go):
-- out of the car with a phone key (the walk-away lock asks 6 times, 2 a second) and a CarKey back from the ignition
-- (keySweep a second later), two key card taps, "Add this car" on the phone, back in. Every request through the
-- server's dispatch (Commands.lua CommandRate, the `default` budget): none dropped.
H.section("keys: a busy minute within the server's budget")
local ticks, hooks = {}, {}
local sink = setmetatable({}, { __index = function(t, name) -- KeysUI's events stay out of later tests
    local e = { Add = function(fn)
            if name == "OnTick" then ticks[fn] = true else hooks[name] = hooks[name] or {}; table.insert(hooks[name], fn) end
        end,
        Remove = function(fn) if name == "OnTick" then ticks[fn] = nil end end }
    rawset(t, name, e)
    return e
end })
local realEvents = Events
local stubs = { "TimedActions/ISBaseTimedAction", "TimedActions/ISTimedActionQueue", "TimedActions/ISInventoryTransferAction",
    "TimedActions/ISGrabItemAction", "Vehicles/TimedActions/ISEnterVehicle", "Vehicles/TimedActions/ISExitVehicle",
    "Vehicles/TimedActions/ISSwitchVehicleSeat", "ISUI/ISInventoryPane", "ISUI/ISModalDialog" }
for _, m in ipairs(stubs) do H.stub(m) end
local GLOBALS = { "ISBaseTimedAction", "ISTimedActionQueue", "ISInventoryTransferAction", "ISGrabItemAction", "ISEnterVehicle",
    "ISExitVehicle", "ISSwitchVehicleSeat", "ISWorldObjectContextMenu", "ISMinidoracatTeslaKeyTap", "ISMinidoracatTeslaPairPhone",
    "ISInventoryPane", "ISInventoryPaneContextMenu", "getSpecificPlayer" }
local before = {}
for _, g in ipairs(GLOBALS) do before[g] = _G[g] end
ISBaseTimedAction = { perform = function() end }
function ISBaseTimedAction:derive(name) local c = setmetatable({ Type = name }, { __index = self }); c.__index = c; return c end
function ISBaseTimedAction:new(ch) return setmetatable({ character = ch }, self) end
ISTimedActionQueue = { add = function() end }
ISInventoryTransferAction = { perform = function() end }
ISGrabItemAction = { start = function() end, perform = function(self) table.remove(self.queueList, 1) end }
ISEnterVehicle = { start = function() end, waitToStart = function() return false end }
ISExitVehicle = { perform = function(self) self.character.vehicle = nil end, waitToStart = function(self) return self.doorWait == true end,
    isValid = function() return true end }
ISSwitchVehicleSeat = { waitToStart = function() return false end, isValid = function() return true end }
ISWorldObjectContextMenu = { addToolTip = function() return { world = true } end }
ISInventoryPaneContextMenu = { addToolTip = function() return {} end }
ISInventoryPane = { refreshContainer = function(self) self.refreshed = (self.refreshed or 0) + 1 end } -- vanilla lists
local function pane(inv, onCharacter) -- an inventory window's list: the player's own, or loot (floor, glove box)
    return setmetatable({ inventory = inv, player = 0, parent = { onCharacter = onCharacter } }, { __index = ISInventoryPane })
end
Events = sink
H.side(true, false)
require "MinidoracatTesla/KeysUI"
local UI = T.KeysUI
do -- the pairing menu tells a VehicleManager owner without the card why it is allowed (KeysUI.phoneOption)
    local tipMenu = { addOption = function() return {} end }
    local lost = player("lostcard", container(item(K.PHONE)), v.x, v.y)
    lost.vehicle = v
    MinidoracatVehicleManagerAPI = { canUse = function(p) return p == lost, p == lost and "OWNER" or "NOT_AUTHORIZED" end }
    local opt = UI.phoneOption(lost, tipMenu, lost.inv.items[1])
    check(not opt.notAvailable and opt.toolTip.description == "Tooltip_MinidoracatTesla_PairPhoneOwner",
        "pair menu: VehicleManager owner without the card -> enabled, owner tooltip")
    lost.inv:AddItem(item(K.CARD, v.keyId))
    opt = UI.phoneOption(lost, tipMenu, lost.inv.items[1])
    check(not opt.notAvailable and opt.toolTip.description == "Tooltip_MinidoracatTesla_PairPhone",
        "pair menu: the same owner with the card -> the card tooltip")
    lost.vehicle = nil
    MinidoracatVehicleManagerAPI = nil
end
do -- one click on a phone that is not on the player (KeysUI onPair, user 2026-10-31): vanilla carries it first and the
   -- request waits behind the transfer; a phone on the player, a bag too, goes at once and stays where it is
    local queued, carried = {}, {}
    ISTimedActionQueue.add = function(a) queued[#queued + 1] = a end
    ISInventoryPaneContextMenu.transferIfNeeded = function(_, it) carried[#carried + 1] = it; queued[#queued + 1] = "transfer" end
    local pick = { addOption = function(self, _, target, fn, a1, a2)
        self.last = { target = target, fn = fn, a1 = a1, a2 = a2 }
        return {}
    end }
    local bagged, gloved2 = item(K.PHONE), item(K.PHONE)
    local seat = player("seated", container(item(K.CARD, v.keyId), bag("Base.Bag_Schoolbag", bagged)), v.x, v.y)
    local box = container(gloved2)
    seat.vehicle = v
    local from = #H.clientSent
    UI.phoneOption(seat, pick, bagged)
    pick.last.fn(pick.last.target, pick.last.a1, pick.last.a2)
    local m = H.clientSent[#H.clientSent]
    check(#H.clientSent == from + 1 and m.command == "phonePair" and m.args.id == bagged:getID() and #queued == 0,
        "pair menu: a phone in a bag on the player -> the request goes at once, nothing carried")
    from = #H.clientSent
    UI.phoneOption(seat, pick, gloved2)
    pick.last.fn(pick.last.target, pick.last.a1, pick.last.a2)
    local pair = queued[2]
    check(#H.clientSent == from and queued[1] == "transfer" and carried[1] == gloved2
        and pair and pair.Type == "ISMinidoracatTeslaPairPhone",
        "pair menu: a phone in the glove box -> carried first (vanilla transfer), the request queued behind it, nothing sent yet")
    box:Remove(gloved2); seat.inv:AddItem(gloved2) -- the transfer done
    check(pair:isValid(), "pair menu: still seated when the transfer is done -> the queued request runs")
    pair:perform()
    m = H.clientSent[#H.clientSent]
    check(#H.clientSent == from + 1 and m.command == "phonePair" and m.args.id == gloved2:getID(),
        "pair menu: after the transfer the queued action sends phonePair for that phone")
    seat.vehicle = nil
    check(not pair:isValid(), "pair menu: out of the car before it runs -> the queued request is dropped")
    ISTimedActionQueue.add = function() end
end

-- The lock chirp stays on this client (KeysUI keyChirp; user 2026-11-03 playtest: the horn kept sounding after a
-- walk-away lock with a second player near). On an MP client the engine's emitter:playSound also sends PlayWorldSound
-- for a car's emitter (no parent), the server relays it to every other client within 500 tiles and no stop follows
-- (FMODSoundEmitter.java:389-400,1004-1007; PlayWorldSoundPacket.java:57-75); the fake emitter does the same.
H.section("keys: the lock chirp stays on this client")
do
    local playing, relayed, nextRef = {}, {}, 1
    local function start(name) local r = nextRef; nextRef = r + 1; playing[r] = name; return r end
    local emitter = {
        playSound = function(_, name) relayed[#relayed + 1] = name; return start(name) end,
        playSoundLoopedImpl = function(_, name) return start(name) end,
        stopSound = function(_, r) playing[r] = nil end,
    }
    local chirpCar = tesla({ pct = 80 })
    function chirpCar:getEmitter() return emitter end
    T.ClientCommands.keyChirp({ vid = chirpCar:getId() })
    local heard = next(playing) ~= nil
    H.advanceMs(K.CHIRP_MS + 50)
    for fn in pairs(ticks) do fn() end
    check(heard and next(playing) == nil and UI.chirpCount() == 0, "lock chirp: played here and stopped after CHIRP_MS")
    check(#relayed == 0, "lock chirp: nothing relayed to the other players' clients (no stop ever reaches a relayed copy)")
end

-- Names in the player's language (KeysUI UI.nameOf / nameAll): the server leaves these items unnamed (KeyActions
-- replace); the client adds the car from teslaCars, reads it back from a name fixed in the server's language before,
-- and keeps a name the player gave.
H.section("keys: item names in the player's language (client)")
do
    local realGT, realGTN, realName, realCli = getText, getTextOrNull, getItemName, isClient
    isClient = function() return true end -- an MP client: phone keys read the modData mirror (Keys.lua extraIds)
    local function speak(items, cars, many) -- this client's language
        getItemName = function(ft) return items[ft] or ft end
        getTextOrNull = function(k) return cars[k] end
        getText = function(k, a) if k == "IGUI_MinidoracatTesla_PhoneCars" then return many(a) end return cars[k] or k end
    end
    speak({ [K.CARD] = "卡片鑰匙", [K.PHONE] = "智慧型手機", [K.PHONE_KEY] = "手機鑰匙" },
        { IGUI_VehicleNameMinidoracatTesla_ModelY = "特斯拉 Model Y", IGUI_VehicleNameMinidoracatTesla_Model3 = "特斯拉 Model 3",
            IGUI_VehicleNameMinidoracatTesla_ModelYL = "特斯拉 Model Y L",
            IGUI_VehicleNameMinidoracatTesla_Roadster = "特斯拉 Roadster",
            IGUI_VehicleNameMinidoracatTesla_Cybertruck = "特斯拉 Cybertruck",
            IGUI_VehicleNameMinidoracatTesla_Cybercab = "特斯拉 Cybercab" },
        function(n) return n .. " 台特斯拉" end)
    check(UI.nameOf(served.card) == "卡片鑰匙 - 特斯拉 Model Y", "name: the swapped key card, in the client's language")
    check(UI.nameOf(served.one) == "手機鑰匙 - 特斯拉 Model Y", "name: a phone key for one car")
    check(UI.nameOf(served.two) == "手機鑰匙 - 2 台特斯拉", "name: a phone key for two cars")
    check(UI.nameOf(served.back) == "手機鑰匙 - 特斯拉 Model Y", "name: back to one car after removing the other")
    check(UI.nameOf(served.m3) == "手機鑰匙 - 特斯拉 Model 3", "name: the Model 3 left on the phone")
    check(UI.nameOf(served.plain) == "智慧型手機", "name: unpaired, a plain smartphone")
    local function fixed(ft, name) local it = key(ft); it.name = name; return it end -- named by the server before
    local oldCard, oldM3 = fixed(K.CARD, "Key Card - Tesla Model Y"), fixed(K.CARD, "Key Card - Tesla Model3")
    local oldPk, oldPhone = fixed(K.PHONE_KEY, "Phone Key - Tesla ModelY"), fixed(K.PHONE, "Smartphone")
    local custom = fixed(K.CARD, "Bob's car")
    custom.custom = true -- vanilla rename (ISInventoryPaneContextMenu: setName + setCustomName(true))
    local bogus = key(K.CARD)
    bogus.md = { [K.PAIRED_CARS] = { "Bogus" } } -- a mirror the client rewrote: no such car
    local carKey = key("Base.CarKey", 77)
    carKey.name = "Vehicle Key - Dash Elite"
    local inv = container(oldCard, bag("Base.Bag_Schoolbag", oldPk, oldPhone), oldM3, custom, bogus, carKey)
    UI.nameAll(inv)
    check(oldCard.name == "卡片鑰匙 - 特斯拉 Model Y" and oldM3.name == "卡片鑰匙 - 特斯拉 Model 3",
        "old names fixed in the server's language: the model read back ('Model Y', 'Model3')")
    check(oldPk.name == "手機鑰匙 - 特斯拉 Model Y" and oldPhone.name == "智慧型手機",
        "old names inside a bag: the phone key, and the unpaired 'Smartphone' too")
    check(custom.name == "Bob's car", "a name the player gave stays")
    check(bogus.name == "卡片鑰匙", "an unknown model in the mirror: the plain item name, never a raw key")
    check(carKey.name == "Vehicle Key - Dash Elite", "other items untouched (vanilla CarKey)")
    local n = UI.stats.names
    UI.nameAll(inv)
    check(UI.stats.names == n, "a second pass renames nothing")
    local yl, ylBare, y = fixed(K.CARD, "Key Card - Tesla Model Y L"), fixed(K.CARD, "Key Card - Tesla ModelYL"),
        fixed(K.CARD, "Key Card - Tesla Model Y")
    UI.nameAll(container(yl, ylBare, y))
    check(yl.name == "卡片鑰匙 - 特斯拉 Model Y L" and ylBare.name == "卡片鑰匙 - 特斯拉 Model Y L"
        and y.name == "卡片鑰匙 - 特斯拉 Model Y", "'Model Y L' / 'ModelYL' read back as the Model Y L, 'Model Y' still the Model Y")
    local rdCard, rdPk = fixed(K.CARD, "Key Card - Tesla Roadster"), fixed(K.PHONE_KEY, "Phone Key - Tesla Roadster")
    UI.nameAll(container(rdCard, rdPk))
    check(rdCard.name == "卡片鑰匙 - 特斯拉 Roadster" and rdPk.name == "手機鑰匙 - 特斯拉 Roadster",
        "'Roadster' read back as the Roadster (key card and phone key)")
    local ccCard, ctCard = fixed(K.CARD, "Key Card - Tesla Cybercab"), fixed(K.CARD, "Key Card - Tesla Cybertruck")
    UI.nameAll(container(ccCard, ctCard))
    check(ccCard.name == "卡片鑰匙 - 特斯拉 Cybercab" and ctCard.name == "卡片鑰匙 - 特斯拉 Cybertruck",
        "'Cybercab' read back as the Cybercab, 'Cybertruck' still the Cybertruck (they share only 'Cyber')")
    -- read back needs the model in every language's car name (KeysUI MODELS is the English model name)
    for _, model in ipairs({ "Roadster", "Cybercab" }) do
        local miss = {}
        for _, lang in ipairs({ "AR", "CH", "CN", "DE", "EN", "ES", "ES_CL", "ES_MX", "FR", "JP", "KO", "PL", "PT", "PTBR", "RU", "TR" }) do
            local f = io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/shared/Translate/" .. lang .. "/IG_UI.json", "r")
            local s = f and f:read("*a") or ""
            if f then f:close() end
            local name = s:match('"IGUI_VehicleNameMinidoracatTesla_' .. model .. '": "([^"]*)"')
            if not (name and name:find(model, 1, true)) then miss[#miss + 1] = lang end
        end
        check(#miss == 0, "every language's " .. model .. " name holds '" .. model .. "' (" .. table.concat(miss, ",") .. ")")
    end
    local loot = pane(container(fixed(K.CARD, "Key Card - Tesla Model Y")), false)
    loot:refreshContainer()
    check(loot.inventory.items[1].name == "卡片鑰匙 - 特斯拉 Model Y" and loot.refreshed == 1,
        "a loot list refresh (floor, glove box) names what it lists, then vanilla's refresh runs")
    speak({ [K.CARD] = "Key Card", [K.PHONE] = "Smartphone", [K.PHONE_KEY] = "Phone Key" },
        { IGUI_VehicleNameMinidoracatTesla_ModelY = "Tesla Model Y", IGUI_VehicleNameMinidoracatTesla_Model3 = "Tesla Model 3" },
        function(n) return n .. " Teslas" end)
    UI.nameAll(inv)
    check(UI.nameOf(served.two) == "Phone Key - 2 Teslas" and oldCard.name == "Key Card - Tesla Model Y"
        and oldPhone.name == "Smartphone", "an English client: the same items in English")
    getText, getTextOrNull, getItemName, isClient = realGT, realGTN, realName, realCli
end
local car = tesla({ pct = 80 })
local wInv = container(key(K.CARD, car.keyId), key(K.PHONE_KEY, car.keyId), item(K.PHONE))
local walker = player("walker", wInv, car.x - 1, car.y)
function walker:getOnlineID() return 9200 end
function walker:isDead() return false end
function walker:isTimedActionInstant() return false end
local menu = { addOption = function(self, _, target, fn, a1, a2)
    self.last = { target = target, fn = fn, a1 = a1, a2 = a2 }
    return self.last
end }
local dropped0, from, sentN, gotN, times = T.CommandRate.dropped.default or 0, #H.clientSent, {}, {}, {}
for tick = 0, 599 do
    H.side(true, false)
    local s = tick % 100 -- 100 ms ticks, a 10 s cycle
    if s == 0 then
        walker.vehicle = car
        wInv:AddItem(key("Base.CarKey", car.keyId)) -- the spawn-time key, back from the ignition
        ISExitVehicle.perform(setmetatable({ character = walker }, { __index = ISExitVehicle }))
        walker.x = car.x - (K.LOCK_DIST + 2)
    elseif s == 40 or s == 50 then
        walker.x = car.x - 1
        ISMinidoracatTeslaKeyTap:new(walker, car):perform()
    elseif s == 70 then
        walker.vehicle = car
        UI.phoneOption(walker, menu, wInv.items[3])
        menu.last.fn(menu.last.target, menu.last.a1, menu.last.a2)
    end
    for fn in pairs(ticks) do fn() end
    for i = from + 1, #H.clientSent do
        local c = H.clientSent[i].command
        sentN[c] = (sentN[c] or 0) + 1
        times[#times + 1] = tick * 100 -- all four share `default`
    end
    local got
    got, from = H.serve(from)
    for c, n in pairs(got) do gotN[c] = (gotN[c] or 0) + n end
    H.advanceMs(100)
end

-- Seated in a Tesla: CarKeys on the player swap too; a start waits for a sweep that may still swap this car's key, and
-- a sweep waits for a start whose Starting state may still move the key into the ignition (KeysUI.lua, K.sweep).
H.section("keys: CarKey -> key card while seated (client)")
do
    local function tickFor(ms)
        for _ = 0, ms / 100 do
            for fn in pairs(ticks) do fn() end
            H.advanceMs(100)
        end
    end
    local function sweeps(from)
        local n = 0
        for i = from + 1, #H.clientSent do if H.clientSent[i].command == "keySweep" then n = n + 1 end end
        return n
    end
    local sc = tesla({ pct = 60 })
    local sInv = container()
    local sp = player("seated", sInv, sc.x, sc.y)
    sp.vehicle, sc.driver = sc, sp
    local k1 = sInv:AddItem(key("Base.CarKey", sc.keyId))
    local from = #H.clientSent
    for _, fn in ipairs(hooks.OnEnterVehicle or {}) do fn(sp) end
    tickFor(1000)
    check(sweeps(from) == 1, "seated: getting in with a CarKey asks for the swap a second later, still in the seat")
    local start = setmetatable({ character = sp }, { __index = ISStartVehicleEngine })
    check(start:waitToStart() == true, "start waits while the sweep may still swap this car's key")
    sInv:Remove(k1)
    sInv:AddItem(key(K.CARD, sc.keyId)) -- the swap arrives
    check(start:waitToStart() == false, "start goes once this car's CarKey is gone")
    from = #H.clientSent
    sInv:AddItem(key("Base.CarKey", sc.keyId))
    UI.checkKeys(sp)
    check(sweeps(from) == 0, "a CarKey right after a start: not asked yet (the Starting state may still move it in)")
    tickFor(K.START_MS + 1000)
    check(sweeps(from) == 1, "... asked once the start has settled")
    check(start:waitToStart() == true, "start waits for that sweep too")
    H.advanceMs(K.SWAP_WAIT_MS)
    check(start:waitToStart() == false, "no swap within SWAP_WAIT_MS (dropped, lost): the start goes with the CarKey")
    from = #H.clientSent
    ISExitVehicle.perform(setmetatable({ character = sp }, { __index = ISExitVehicle }))
    tickFor(1000)
    check(sweeps(from) == 1, "getting out asks again for a CarKey asked before (the seated ask may have been refused)")
    sc.driver = nil
end

-- A phone key loose or on a key ring goes into the ignition with the start like any key (vanilla); the driver's client
-- takes it back when the start has ended and before leaving the driver seat (KeysUI.lua phoneBack; Discord 2026-11-19).
H.section("keys: the phone key never stays in the ignition (client)")
do
    local pc = tesla({ pct = 60 })
    local backs = 0
    function pc:setKeysInIgnition(on) -- vanilla (BaseVehicle.java:8727-8750): the ignition's key to the driver
        if on or not self.ignitionKey or self.hotwired then return end -- :8695: nothing on a hotwired car
        backs = backs + 1
        self.driver.inv:AddItem(self.ignitionKey)
        self.ignitionKey = nil
    end
    local drv = player("phonedriver", container(), pc.x, pc.y)
    local rider = player("rider", container(), pc.x, pc.y)
    drv.vehicle, rider.vehicle, pc.driver = pc, pc, drv
    local phone = key(K.PHONE_KEY, pc.keyId)
    local function leave(cls, p) return setmetatable({ character = p or drv }, { __index = cls }):waitToStart() end
    H.advanceMs(K.START_MS) -- the start asked in the section above has settled
    pc.ignitionKey, pc.starting = phone, true
    check(leave(ISExitVehicle) == true and leave(ISSwitchVehicleSeat) == true and backs == 0 and pc.ignitionKey == phone,
        "driver leaving mid-start, phone key in the ignition: waits, nothing moved (StartingSuccess would put it back)")
    check(leave(ISExitVehicle, rider) == false and backs == 0, "a passenger leaving mid-start: no wait, the phone stays")
    pc.starting = false
    check(leave(ISExitVehicle, rider) == false and backs == 0 and pc.ignitionKey == phone, "a passenger leaving: the phone stays in the ignition")
    check(leave(ISExitVehicle) == false and backs == 1 and pc.ignitionKey == nil and drv.inv.items[1] == phone,
        "start over, driver getting out: the phone key is back on the driver first, then the action goes")
    pc.ignitionKey = phone
    drv.inv:Remove(phone)
    check(leave(ISSwitchVehicleSeat) == false and backs == 2 and drv.inv.items[1] == phone, "... changing seat too")
    check(leave(ISExitVehicle) == false and backs == 2, "nothing in the ignition: goes, nothing asked")
    -- the start action went a moment ago; its Starting state is not here yet (SP: the next tick, MP: a round trip)
    setmetatable({ character = drv }, { __index = ISStartVehicleEngine }):waitToStart()
    check(leave(ISExitVehicle) == true and leave(ISSwitchVehicleSeat) == true and backs == 2,
        "a start asked a moment ago, not Starting here yet, the phone key still on the driver: waits")
    pc.running = true
    check(leave(ISExitVehicle) == false, "... the motor runs already (nothing will move the key now): goes")
    pc.running = false
    drv.inv:Remove(phone)
    check(leave(ISExitVehicle) == false, "... no phone key on the driver (card, CarKey): goes")
    drv.inv:AddItem(phone)
    H.advanceMs(K.START_MS)
    check(leave(ISExitVehicle) == false and backs == 2, "... no Starting within START_MS (the start was refused): goes")
    -- only the key vanilla would move (haveThisKeyId): a phone key in a bag never reaches the ignition
    setmetatable({ character = drv }, { __index = ISStartVehicleEngine }):waitToStart()
    drv.inv:Remove(phone)
    local sack = bag("Base.Bag_Schoolbag", phone)
    drv.inv:AddItem(sack)
    check(K.phoneKey(drv, pc) == phone and leave(ISExitVehicle) == false, "a start asked a moment ago, the phone key in a bag: goes")
    drv.inv:Remove(sack)
    -- on a key ring vanilla does take it (ItemContainer.java:3302-3316 returns the key, not the ring)
    local ring = bag("Base.KeyRing", phone)
    drv.inv:AddItem(ring)
    check(leave(ISExitVehicle) == true, "... on a key ring: waits")
    drv.inv:Remove(ring)
    local carRing = bag("Base.KeyRing", key("Base.CarKey", pc.keyId))
    drv.inv:AddItem(carRing)
    check(leave(ISExitVehicle) == false, "... a CarKey on the ring: goes")
    drv.inv:Remove(carRing)
    drv.inv:AddItem(phone)
    check(leave(ISExitVehicle) == true, "... loose again: waits")
    H.advanceMs(K.START_MS)
    -- split screen: the other local player's start is not this driver's
    local p2car = tesla({ pct = 60 })
    local p2 = player("second", container(), p2car.x, p2car.y, 1)
    p2.vehicle, p2car.driver = p2car, p2
    setmetatable({ character = p2 }, { __index = ISStartVehicleEngine }):waitToStart()
    check(leave(ISExitVehicle) == false and backs == 2, "split screen: player 2 asked a start, player 1 leaving its own car does not wait")
    p2.vehicle, p2car.driver = nil, nil
    H.advanceMs(K.START_MS)
    -- a start that never ends here (engine state stuck) does not keep the driver seated
    drv.inv:Remove(phone)
    pc.ignitionKey, pc.starting = phone, true
    local stuck = setmetatable({ character = drv }, { __index = ISExitVehicle })
    check(stuck:waitToStart() == true, "mid-start: waits ...")
    H.advanceMs(4999)
    check(stuck:waitToStart() == true and backs == 2, "... still at 4.999 s")
    H.advanceMs(1)
    check(stuck:waitToStart() == false and backs == 3 and pc.ignitionKey == nil and drv.inv.items[1] == phone,
        "... 5 s: goes, the phone key taken back anyway")
    -- the phone key back in the ignition after the action went (the start retried; a pedal start; a late Starting)
    check(stuck:isValid() == true, "... gone, the ignition empty: the action stays valid")
    drv.inv:Remove(phone)
    pc.ignitionKey = phone
    check(stuck:isValid() == false and backs == 3, "... the phone key in the ignition again before the seat is left: the action stops")
    check(setmetatable({ character = rider, mtLeft = true }, { __index = ISSwitchVehicleSeat }):isValid() == true,
        "... a passenger's action: not stopped")
    local again = setmetatable({ character = drv }, { __index = ISExitVehicle })
    check(again:isValid() == true and again:waitToStart() == true and again:isValid() == true,
        "asked again mid-start: waits, never stopped while it waits")
    pc.starting = false
    check(again:waitToStart() == false and again:isValid() == true and backs == 4 and drv.inv.items[1] == phone,
        "... the start over: the phone key back on the driver, the action goes")
    -- the PC clock set back while waiting: counts as over, no longer wait
    drv.inv:Remove(phone)
    pc.ignitionKey, pc.starting = phone, true
    local clock = setmetatable({ character = drv }, { __index = ISExitVehicle })
    check(clock:waitToStart() == true, "mid-start: waits ...")
    H.advanceMs(-60000)
    check(clock:waitToStart() == false and backs == 5 and drv.inv.items[1] == phone, "... the clock set back a minute: goes, the phone key taken back")
    H.advanceMs(60000)
    pc.starting = false
    -- the wrapped wait still counts (EnterDoor.lua's door wait on ISExitVehicle)
    local door = setmetatable({ character = drv, doorWait = true }, { __index = ISExitVehicle })
    check(door:waitToStart() == true, "nothing to wait for here, the door still swinging: the wrapped waitToStart decides")
    door.doorWait = false
    check(door:waitToStart() == false, "... door open: goes")
    for _, ft in ipairs({ K.CARD, "Base.CarKey" }) do
        pc.ignitionKey, pc.starting = key(ft, pc.keyId), true
        local mid = leave(ISExitVehicle)
        pc.starting = false
        check(mid == false and leave(ISExitVehicle) == false and leave(ISSwitchVehicleSeat) == false and backs == 5
            and pc.ignitionKey ~= nil, ft .. " in the ignition: no wait, stays (vanilla)")
        UI.phoneBack(pc)
        check(backs == 5 and pc.ignitionKey ~= nil, "phoneBack: " .. ft .. " stays")
    end
    -- a key already in the ignition (here the CarKey): vanilla takes no second one (BaseVehicle.java:8696)
    function pc:isKeysInIgnition() return self.ignitionKey ~= nil end
    setmetatable({ character = drv }, { __index = ISStartVehicleEngine }):waitToStart()
    check(leave(ISExitVehicle) == false, "a start asked a moment ago, a CarKey in the ignition, the phone key loose: goes")
    H.advanceMs(K.START_MS)
    -- hotwired with a phone key in the ignition (an admin's Hotwire on a car an older build left the phone in): vanilla
    -- can neither put nor take one (:8695), so no wait and no stop: the driver must still get out
    drv.inv:Remove(phone)
    pc.ignitionKey, pc.hotwired, pc.starting = phone, true, true
    local hot = setmetatable({ character = drv }, { __index = ISExitVehicle })
    check(hot:waitToStart() == false and hot:isValid() == true and backs == 5 and pc.ignitionKey == phone,
        "hotwired, a phone key in the ignition, mid-start: no wait, the action stays valid, nothing asked")
    pc.starting = false
    hot = setmetatable({ character = drv }, { __index = ISSwitchVehicleSeat })
    check(hot:waitToStart() == false and hot:isValid() == true, "... the start over, changing seat: goes too")
    pc.ignitionKey, pc.hotwired = nil, false
    drv.inv:AddItem(phone)
    local other = H.vehicle({ script = "Base.CarNormal" })
    function other:getCurrentKey() return phone end
    function other:setKeysInIgnition() backs = backs + 1 end
    drv.vehicle, other.driver = other, drv
    check(leave(ISExitVehicle) == false and backs == 5, "not a Tesla: vanilla, the key stays")
    drv.vehicle, rider.vehicle, pc.driver = nil, nil, nil
    H.removeVehicle(other)
end

-- A CarKey later than the grab's perform (a busy MP client: seconds; keys-mp latekey) or with no client action at all
-- (/additem, other mods): the inventory list refresh that shows it asks, or with the window closed the next game minute.
-- No polling in between (KeysUI.lua refreshContainer, EveryOneMinute).
H.section("keys: a CarKey that shows up late or on its own (client)")
do
    local function tickFor(ms)
        for _ = 1, ms / 100 do
            for fn in pairs(ticks) do fn() end
            H.advanceMs(100)
        end
    end
    local function sweeps(from)
        local n = 0
        for i = from + 1, #H.clientSent do if H.clientSent[i].command == "keySweep" then n = n + 1 end end
        return n
    end
    local function nTicks() local n = 0; for _ in pairs(ticks) do n = n + 1 end; return n end
    local gInv = container()
    local gp = player("grabber", gInv, car.x + 3, car.y)
    getSpecificPlayer = function(n) return n == 0 and gp or nil end
    local mine = pane(gInv, true)
    local base, from = nTicks(), #H.clientSent
    local a = setmetatable({ character = gp, queueList = { { type = "Base.CarKey", items = {} } } }, { __index = ISGrabItemAction })
    a:start()
    tickFor(1000)
    a:perform() -- the server's Done: no CarKey here yet
    tickFor(12000)
    check(sweeps(from) == 0 and nTicks() == base, "late grab: nothing asked while the CarKey is not here, no tick hook left")
    gInv:AddItem(key("Base.CarKey", car.keyId)) -- 13 s after the grab began (the old retry gave up after 10)
    mine:refreshContainer() -- drawDirty after the item packet
    check(sweeps(from) == 1, "a CarKey 13 s late: the inventory list refresh that shows it asks at once")
    mine:refreshContainer()
    check(sweeps(from) == 1 and mine.refreshed == 2, "... once: refreshes with only asked CarKeys send nothing")
    from = #H.clientSent
    gInv:AddItem(key("Base.CarKey", car.keyId)) -- the server added it (/additem), the window is closed: no refresh
    for _, fn in ipairs(hooks.EveryOneMinute or {}) do fn() end
    check(sweeps(from) == 1, "a CarKey with no client action and no list drawn: asked at the next game minute")
    for _, fn in ipairs(hooks.EveryOneMinute or {}) do fn() end
    check(sweeps(from) == 1, "... and not again the minute after")
    from = #H.clientSent
    pane(container(key("Base.CarKey", car.keyId)), false):refreshContainer()
    check(sweeps(from) == 0, "a CarKey in a loot list (floor, glove box) is not asked about")
    -- Login: the window's first refresh (OnCreatePlayer) runs before GameClient.ingame, so its keySweep never reaches
    -- the server (LuaManager.java:8940-8947); the first tick after OnGameStart asks again for the same CarKey.
    gInv = container(key("Base.CarKey", car.keyId)) -- a CarKey never swapped (0.1.0's late pickup), there at login
    gp = player("relogin", gInv, car.x + 3, car.y)
    mine = pane(gInv, true)
    from = #H.clientSent
    mine:refreshContainer() -- OnCreatePlayer: asked, and lost
    for _, fn in ipairs(hooks.OnGameStart or {}) do fn() end
    tickFor(100)
    check(sweeps(from) == 2, "login: the first tick asks again for a CarKey the pre-ingame list refresh already asked about")
end
do -- #8 broken lock client: watchTick stops, autoLocked stops watch, TapUnlock label, Net deny BROKEN_LOCK part text
    local realGT, realGTN, realHalo = getText, getTextOrNull, HaloTextHelper
    local halos = {}
    HaloTextHelper = { addBadText = function(_, txt) halos[#halos + 1] = txt end, addGoodText = function() end }
    local bv = tesla({ pct = 80 })
    bv.doors[1].d.locked, bv.doors[3].d.locked, bv.doors[4].d.locked = true, true, true
    bv.doors[2].d.broken = true
    local p = player("brkcli", container(item(K.CARD, bv.keyId), key(K.PHONE_KEY, bv.keyId)), bv.x - K.LOCK_DIST - 1, bv.y)
    function p:isDead() return false end
    getSpecificPlayer = function(n) return n == 0 and p or nil end
    local menu = { addOption = function(self, label) self.last = label; return {} end }
    local tap = UI.vehicleOptions(p, menu, bv)
    check(menu.last == "ContextMenu_MinidoracatTesla_TapUnlock", "broken lock client: menu says TapUnlock")
    check(tap.toolTip.world and not tap.notAvailable, "the world menu's entry: a tooltip from the world menu's pool")
    local from = #H.clientSent
    UI.watch(p, bv)
    for fn in pairs(ticks) do fn() end
    check(#H.clientSent == from and UI.watchCount() == 0, "broken lock client: watchTick stops on T.lockState without asking")
    bv.doors[1].d.locked = false
    UI.watch(p, bv)
    for fn in pairs(ticks) do fn() end
    check(#H.clientSent == from + 1, "unlocked broken-lock car: watchTick asks once")
    T.ClientCommands.autoLocked({ vid = bv:getId(), car = "MinidoracatTesla_ModelY" })
    H.advanceMs(K.WATCH_MS + 10)
    for fn in pairs(ticks) do fn() end
    check(#H.clientSent == from + 1 and UI.watchCount() == 0, "autoLocked stops watchTick without further requests")
    local deny0, disp0 = T.ClientCommands.deny, T.clientDispatch
    T.ClientCommands.deny, T.clientDispatch = nil, true
    dofile("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/client/MinidoracatTesla/Net.lua")
    local netDeny = T.ClientCommands.deny
    T.ClientCommands.deny, T.clientDispatch = deny0, disp0
    getTextOrNull = function(k) if k == "IGUI_VehiclePartDoorFrontRight" then return "Front Right Door" end return nil end
    getText = function(k, a) return a and (k .. ":" .. a) or k end
    netDeny({ reason = "BROKEN_LOCK", vid = bv:getId(), part = "DoorFrontRight", pn = 0 })
    check(halos[1] == "IGUI_MinidoracatTesla_Deny_BROKEN_LOCK:Front Right Door", "Net deny BROKEN_LOCK names the broken door")
    getText, getTextOrNull, HaloTextHelper = realGT, realGTN, realHalo
end
do -- #4 key card tap unreachable: path setOnFail + perform range check
    local realHalo, realPF, realAdd = HaloTextHelper, ISPathFindAction, ISTimedActionQueue.add
    local halos, failFn, failArg, q = {}, nil, nil, {}
    HaloTextHelper = { addBadText = function(_, txt) halos[#halos + 1] = txt end }
    ISPathFindAction = { pathToVehicleArea = function(_, _, _, area)
        return { area = area, setOnFail = function(_, fn, arg) failFn, failArg = fn, arg end }
    end }
    ISTimedActionQueue.add = function(a) q[#q + 1] = a end
    local tv = tesla({ pct = 80 })
    local p = player("farTap", container(item(K.CARD, tv.keyId)), tv.x - 1 - 3, tv.y)
    function p:isTimedActionInstant() return false end
    UI.tap(p, tv)
    check(type(failFn) == "function" and failArg == p and #q == 2 and q[2].Type == "ISMinidoracatTeslaKeyTap",
        "UI.tap: queued walk with setOnFail(unreachable, player) and tap action")
    failFn(failArg)
    check(halos[1] == "IGUI_MinidoracatTesla_Deny_TAP_UNREACHABLE",
        "path failure callback emits TAP_UNREACHABLE halo")
    local sent0 = #H.clientSent
    local act = ISMinidoracatTeslaKeyTap:new(p, tv)
    act:perform()
    check(#H.clientSent == sent0 and halos[2] == "IGUI_MinidoracatTesla_Deny_TAP_UNREACHABLE",
        "keyTap perform beyond TAP_RANGE -> TAP_UNREACHABLE halo, no request sent")
    p.x = tv.x - 1.5
    act:perform()
    check(#H.clientSent == sent0 + 1 and H.clientSent[#H.clientSent].command == "keyTap",
        "keyTap perform within TAP_RANGE -> sends keyTap request")
    HaloTextHelper, ISPathFindAction, ISTimedActionQueue.add = realHalo, realPF, realAdd
end
-- F5: phone key unpair confirmation, #1/#2 pairing-order labels (never keyId), safe cancel, joypad, split-screen, YES re-validation
H.section("keys: F5 phone unpair confirmation, #1/#2 labels, joypad & split-screen")
;(function()
    local saveNames = { "ISModalDialog", "ISPanelJoypad", "ISContextMenu", "JoypadState", "Joypad", "setJoypadFocus",
        "Keyboard", "getPlayerScreenLeft", "getPlayerScreenTop", "getPlayerScreenWidth", "getPlayerScreenHeight",
        "getTextManager", "UIFont", "HaloTextHelper", "getText", "getTextOrNull", "getSpecificPlayer",
        "isClient", "isServer", "getCell" }
    local saved = {}
    for _, name in ipairs(saveNames) do saved[name] = rawget(_G, name) end
    local savedApp = T.PhoneApp
    local ok, err = pcall(function()
    isClient = function() return true end -- park_fakes.lua replaces isClient; MP client reads modData mirror (Keys.lua extraIds)
    isServer = function() return false end

    local uiList, opened, halos = {}, {}, {}
    local viewports = { [0] = { 0, 0, 960, 1080 }, [1] = { 960, 0, 960, 1080 } }
    getPlayerScreenLeft = function(pn) return (viewports[pn] or viewports[0])[1] end
    getPlayerScreenTop = function(pn) return (viewports[pn] or viewports[0])[2] end
    getPlayerScreenWidth = function(pn) return (viewports[pn] or viewports[0])[3] end
    getPlayerScreenHeight = function(pn) return (viewports[pn] or viewports[0])[4] end
    UIFont = { Small = "Small" }
    getTextManager = function()
        return {
            getFontHeight = function() return 18 end,
            MeasureStringX = function(_, _, s) return #tostring(s) * 7 end,
        }
    end
    Keyboard = { KEY_ESCAPE = 1, KEY_RETURN = 28, KEY_NUMPADENTER = 156, KEY_SPACE = 57 }
    Joypad = { AButton = 0, BButton = 1, Texture = { AButton = "texA", BButton = "texB" } }
    JoypadState = { players = {} }
    setJoypadFocus = function(pn, ctrl)
        local jd = JoypadState.players[pn + 1]
        if not jd then return end
        if ctrl ~= nil and ctrl ~= jd.focus then
            jd.prevprevfocus = jd.prevfocus
            jd.prevfocus = jd.focus
        end
        jd.focus = ctrl
    end
    ISPanelJoypad = {
        onGainJoypadFocus = function(self, jd) self.joyfocus = jd end,
        onLoseJoypadFocus = function(self) self.joyfocus = nil end,
    }
    local function fakeButton(dlg, internal, title)
        local b = { target = dlg, internal = internal, title = title, x = 0, width = 100, height = 24,
            visible = true, enable = true, onclick = ISModalDialog.onClick }
        function b:enableAcceptColor() self.color = "accept" end
        function b:enableCancelColor() self.color = "cancel" end
        function b:setWidthToTitle(minW, isJ) self.width = math.max(minW or 0, #self.title * 7 + 10 + (isJ and 37 or 0)); self.isJoypadWidth = isJ end
        function b:getWidth() return self.width end
        function b:setX(nx) self.x = nx end
        function b:getIsVisible() return self.visible and self.target.visible end
        function b:setJoypadFocused(v) self.joypadFocused = v end
        function b:setJoypadButton(tex) self.isJoypad = true; self.joypadTexture = tex end
        function b:clearJoypadButton() self.isJoypad = false; self.joypadTexture = nil end
        function b:forceClick()
            if not self:getIsVisible() or not self.enable then return end
            self.onclick(self.target, self)
        end
        return b
    end
    ISModalDialog = {}
    ISModalDialog.__index = ISModalDialog
    function ISModalDialog.CalcSize(w, h, text)
        local n = 1
        for _ in tostring(text):gmatch("\n") do n = n + 1 end
        return math.max(w, 240), math.max(h, 75 + n * 18)
    end
    function ISModalDialog:new(x, y, w, h, text, yesno, target, onclick, pn, p1, p2)
        local cw, ch = ISModalDialog.CalcSize(w, h, text)
        local d = setmetatable({ x = x, y = y, width = cw, height = ch, text = text, yesno = yesno,
            target = target, onclick = onclick, player = pn, param1 = p1, param2 = p2,
            visible = true, wantKeyEvents = false, inUI = false }, self)
        opened[#opened + 1] = d
        return d
    end
    function ISModalDialog:initialise()
        self.yes = fakeButton(self, "YES", "Yes")
        self.no = fakeButton(self, "NO", "No")
    end
    function ISModalDialog:getWidth() return self.width end
    function ISModalDialog:getHeight() return self.height end
    function ISModalDialog:setWidth(w) self.width = w end
    function ISModalDialog:setX(x) self.x = x end
    function ISModalDialog:setY(y) self.y = y end
    function ISModalDialog:setVisible(v) self.visible = v end
    function ISModalDialog:getIsVisible() return self.visible end
    function ISModalDialog:addToUIManager() self.inUI = true; uiList[#uiList + 1] = self end
    function ISModalDialog:removeFromUIManager() self.inUI = false end
    function ISModalDialog:setWantKeyEvents(v) self.wantKeyEvents = v end
    function ISModalDialog:clearISButtons()
        if self.ISButtonA then self.ISButtonA:clearJoypadButton(); self.ISButtonA = nil end
        if self.ISButtonB then self.ISButtonB:clearJoypadButton(); self.ISButtonB = nil end
    end
    function ISModalDialog:setISButtonForA(b) self.ISButtonA = b; b:setJoypadButton(Joypad.Texture.AButton) end
    function ISModalDialog:setISButtonForB(b) self.ISButtonB = b; b:setJoypadButton(Joypad.Texture.BButton) end
    function ISModalDialog:onClick(button)
        self:destroy()
        if self.onclick then self.onclick(self.target, button, self.param1, self.param2) end
    end
    function ISModalDialog:onJoypadBeforeDeactivate()
        if self.removeIfJoypadDeactivated then self:destroy() end
    end
    ISContextMenu = {
        getNew = function()
            local m = { options = {} }
            function m:addOption(label, target, fn, a1, a2, a3)
                local o = { label = label, target = target, fn = fn, a1 = a1, a2 = a2, a3 = a3 }
                self.options[#self.options + 1] = o
                return o
            end
            function m:addSubMenu(opt, sub) opt.sub = sub end
            return m
        end,
    }
    -- mirrors UIElement.java:2211-2213: onKeyRelease runs BEFORE isKeyConsumed
    local function pressKey(dlg, k)
        if dlg.onKeyRelease then dlg:onKeyRelease(k) end
        return dlg.isKeyConsumed and dlg:isKeyConsumed(k) or false
    end
    local function unpairCount(from)
        local n = 0
        for i = from + 1, #H.clientSent do
            if H.clientSent[i].command == "phoneUnpair" then n = n + 1 end
        end
        return n
    end
    HaloTextHelper = { addBadText = function(p, txt) halos[#halos + 1] = { p = p, txt = txt } end }
    getText = function(k, a1)
        if k == "IGUI_MinidoracatTesla_ConfirmUnpair" then return "CONFIRM_UNPAIR:" .. tostring(a1) end
        if k == "IGUI_MinidoracatTesla_App_Title" then return "Tesla" end
        return k
    end
    getTextOrNull = function(k)
        if k == "IGUI_VehicleNameMinidoracatTesla_ModelY" then return "Tesla Model Y" end
        return nil
    end

    local k1, k2 = 9101, 9102
    local function makePhone(ids, cars)
        local ph = key(K.PHONE_KEY, ids[#ids])
        ph.md = { [K.PAIRED] = ids, [K.PAIRED_CARS] = cars }
        return ph
    end
    local phone1 = makePhone({ k1, k2 }, { "MinidoracatTesla_ModelY", "MinidoracatTesla_ModelY" })
    local p1 = player("f5p1", container(phone1), 10, 10, 0)
    function p1:isDead() return self.dead == true end
    local phone2 = makePhone({ k1 }, { "MinidoracatTesla_ModelY" })
    local p2 = player("f5p2", container(phone2), 12, 12, 1)
    function p2:isDead() return self.dead == true end
    local activePlayers = { [0] = p1, [1] = p2 }
    getSpecificPlayer = function(pn) return activePlayers[pn] end

    -- 1. #1/#2 pairing-order labels distinguish identical model + paint without leaking keyId
    T.PhoneApp = { carLabel = function() return "Model Y · Pearl White" end }
    local ctx = ISContextMenu:getNew()
    local opt, sub = UI.unpairOption(p1, ctx, phone1)
    check(not opt.notAvailable and sub and #sub.options == 2 and sub.options[2].a2 == k2 and sub.options[2].a3 == nil,
        "F5: outside car -> submenu has both paired cars, param2=keyId, no extra param3")
    check(sub.options[1].label == "#1 Model Y · Pearl White" and sub.options[2].label == "#2 Model Y · Pearl White",
        "F5: same-model same-paint cars labeled #1 / #2 in pairing order")
    check(not sub.options[1].label:find(tostring(k1), 1, true) and not sub.options[2].label:find(tostring(k2), 1, true),
        "F5: submenu labels never expose keyId")

    do
        local other = makePhone({ 9103 }, { "MinidoracatTesla_ModelY" })
        local inv = p1.inv
        p1.inv = container(other, phone1)
        local _, two = UI.unpairOption(p1, ISContextMenu:getNew(), phone1)
        local pick = two.options[1]
        local dialog = pick.fn(pick.target, pick.a1, pick.a2)
        check(pick.label == "#2.1 Model Y · Pearl White" and dialog.text == "CONFIRM_UNPAIR:" .. pick.label,
            "same colour on two phones: phone 2 slot 1 matches both the list and confirmation")
        dialog.yes:forceClick()
        local req = H.clientSent[#H.clientSent]
        check(req.command == "phoneUnpair" and req.args.id == phone1:getID() and req.args.key == k1,
            "phone 2 slot 1 removes that precise pairing, not slot 2")
        p1.inv, phone1.cont = inv, inv
    end

    -- fallback when PhoneApp is absent (known model vs unknown/nil model)
    T.PhoneApp = nil
    local phFb, invFb = makePhone({ k1, k2 }, { "MinidoracatTesla_ModelY", "UnknownModel" }), p1.inv
    p1.inv = container(phFb)
    local _, subFb = UI.unpairOption(p1, ISContextMenu:getNew(), phFb)
    p1.inv = invFb
    check(subFb.options[1].label == "#1 Tesla Model Y" and subFb.options[2].label == "#2 Tesla"
        and not subFb.options[2].label:find(tostring(k2), 1, true),
        "F5: fallback without PhoneApp uses #i + car name or App_Title, never raw keyId")
    T.PhoneApp = { carLabel = function() return "Model Y · Pearl White" end }

    -- seated in car: still greyed with NOT_OUTSIDE, no submenu
    p1.vehicle = car
    local optSeat, subSeat = UI.unpairOption(p1, ISContextMenu:getNew(), phone1)
    check(optSeat.notAvailable and subSeat == nil and optSeat.toolTip.description == "IGUI_MinidoracatTesla_Deny_NOT_OUTSIDE",
        "F5: seated in car -> unpair option still greyed with NOT_OUTSIDE and no submenu")
    p1.vehicle = nil

    -- 2. Confirmation modal & safe cancel paths (NO, ESC, Return, NumpadEnter, supersede) -> zero requests
    local from = #H.clientSent
    local e2 = sub.options[2]
    local dlg = e2.fn(e2.target, e2.a1, e2.a2)
    check(dlg ~= nil and dlg == opened[#opened] and dlg.yesno == true and dlg.inUI
        and dlg.text == "CONFIRM_UNPAIR:#2 Model Y · Pearl White"
        and not dlg.text:find(tostring(k2), 1, true),
        "F5: clicking submenu entry returns opened ISModalDialog with IGUI_MinidoracatTesla_ConfirmUnpair (%1 = #2 label, no keyId)")
    p1.vehicle = car
    local blockedDlg = e2.fn(e2.target, e2.a1, e2.a2)
    p1.vehicle = nil
    check(blockedDlg == nil and dlg.inUI, "F5: invalid onUnpair returns nil without opening or replacing dialog")
    check(dlg.yes.color == "cancel" and dlg.no.color == "accept" and dlg.wantKeyEvents == true,
        "F5: destructive color swap (YES cancel, NO accept) and P0 keyboard events enabled")
    check(unpairCount(from) == 0, "F5: opening modal sends zero phoneUnpair requests")
    dlg.no:forceClick()
    check(not dlg.inUI and not dlg.visible and unpairCount(from) == 0, "F5: NO click cancels with zero requests")

    for _, kcode in ipairs({ Keyboard.KEY_ESCAPE, Keyboard.KEY_RETURN, Keyboard.KEY_NUMPADENTER }) do
        e2.fn(e2.target, e2.a1, e2.a2)
        local kd = opened[#opened]
        local consumed = pressKey(kd, kcode)
        check(consumed == true and not kd.inUI and unpairCount(from) == 0,
            "F5: key " .. kcode .. " cancels safely, consumes release even after destroy, zero requests")
    end
    -- superseding first modal with second: first is destroyed, stale YES click does nothing
    e2.fn(e2.target, e2.a1, e2.a2)
    local dOld = opened[#opened]
    sub.options[1].fn(sub.options[1].target, sub.options[1].a1, sub.options[1].a2)
    local dNew = opened[#opened]
    check(not dOld.inUI and dNew.inUI and dNew.text == "CONFIRM_UNPAIR:#1 Model Y · Pearl White",
        "F5: opening second confirm destroys previous dialog for same player")
    dOld:onClick(dOld.yes)
    dNew.no:forceClick()
    check(unpairCount(from) == 0, "F5: stale YES on superseded modal sends zero requests")

    -- 3. Joypad: default focus NO, A cancels, B cancels, Left->YES + A confirms, focus chain restored without dead modal
    local rootWin = { visible = true, getIsVisible = function(self) return self.visible end }
    local parentWin = { visible = true, getIsVisible = function(self) return self.visible end }
    local invWin = { visible = true, getIsVisible = function(self) return self.visible end }
    local jd1 = { focus = invWin, prevfocus = parentWin, prevprevfocus = rootWin }
    JoypadState.players[1] = jd1
    e2.fn(e2.target, e2.a1, e2.a2)
    local jdlg = opened[#opened]
    check(jd1.focus == jdlg, "F5 joypad: modal takes joypad focus")
    jdlg:onGainJoypadFocus(jd1)
    check(jdlg.joypadIndex == 2 and jdlg.no.joypadFocused == true and jdlg.yes.joypadFocused == false
        and jdlg.ISButtonA == nil and jdlg.ISButtonB == jdlg.no,
        "F5 joypad: default focus is NO (safe cancel), A not bound to YES, B bound to NO")
    jdlg:onJoypadDown(Joypad.AButton)
    check(not jdlg.inUI and unpairCount(from) == 0
        and jd1.focus == invWin and jd1.prevfocus == parentWin and jd1.prevprevfocus == rootWin,
        "F5 joypad: immediate A cancels safely and restores exact focus chain without dead modal")

    e2.fn(e2.target, e2.a1, e2.a2)
    jdlg = opened[#opened]
    jdlg:onGainJoypadFocus(jd1)
    jdlg:onJoypadDirLeft()
    check(jdlg.joypadIndex == 1 and jdlg.yes.joypadFocused == true and jdlg.no.joypadFocused == false,
        "F5 joypad: D-pad Left moves focus to YES")
    jdlg:onJoypadDown(Joypad.BButton)
    check(unpairCount(from) == 0 and jd1.focus == invWin and jd1.prevfocus ~= jdlg,
        "F5 joypad: B while focused on YES still cancels safely")

    e2.fn(e2.target, e2.a1, e2.a2)
    jdlg = opened[#opened]
    jdlg:onGainJoypadFocus(jd1)
    jdlg:onJoypadDirLeft()
    jdlg:onJoypadDirRight()
    check(jdlg.joypadIndex == 2 and jdlg.no.joypadFocused == true, "F5 joypad: D-pad Right returns focus to NO")
    jdlg:onJoypadDown(Joypad.AButton)
    check(unpairCount(from) == 0 and jd1.focus == invWin, "F5 joypad: Right -> A cancels safely")

    -- joypad disconnect destroys safely
    e2.fn(e2.target, e2.a1, e2.a2)
    jdlg = opened[#opened]
    jdlg:onGainJoypadFocus(jd1)
    jdlg:onJoypadBeforeDeactivate(jd1)
    jdlg:onClick(jdlg.yes)
    check(not jdlg.inUI and unpairCount(from) == 0 and jd1.focus == invWin,
        "F5 joypad: controller deactivate cancels safely and ignores stale YES")

    -- hidden previous focus is not restored; external focus is not stolen and dead modal is scrubbed
    invWin.visible = false
    e2.fn(e2.target, e2.a1, e2.a2)
    jdlg = opened[#opened]
    jdlg.no:forceClick()
    check(jd1.focus == nil and jd1.prevfocus == nil and jd1.prevprevfocus == nil,
        "F5 joypad: hidden saved focus clears chain instead of focusing hidden window or dead modal")
    invWin.visible = true
    jd1.focus, jd1.prevfocus, jd1.prevprevfocus = invWin, parentWin, rootWin
    e2.fn(e2.target, e2.a1, e2.a2)
    jdlg = opened[#opened]
    local otherWin = { visible = true, getIsVisible = function() return true end }
    setJoypadFocus(0, otherWin) -- jd1.focus = otherWin, jd1.prevfocus = jdlg
    jdlg:destroy()
    check(jd1.focus == otherWin and jd1.prevfocus == invWin and jd1.prevprevfocus == nil,
        "F5 joypad: external focus preserved and destroyed modal scrubbed from prevfocus")

    -- Left -> A confirms YES and sends phoneUnpair
    jd1.focus, jd1.prevfocus, jd1.prevprevfocus = invWin, parentWin, rootWin
    e2.fn(e2.target, e2.a1, e2.a2)
    jdlg = opened[#opened]
    jdlg:onGainJoypadFocus(jd1)
    jdlg:onJoypadDirLeft()
    jdlg:onJoypadDown(Joypad.AButton)
    local sent = H.clientSent[#H.clientSent]
    check(unpairCount(from) == 1 and sent.player == p1 and sent.command == "phoneUnpair"
        and sent.args.id == phone1:getID() and sent.args.key == k2 and jd1.focus == invWin,
        "F5 joypad: Left -> A confirms YES, sends exact phoneUnpair command, and restores focus")
    JoypadState.players[1] = nil

    -- 4. Split-screen: independent slots, viewport centering, P2 does not capture P1 keyboard
    local _, sub2 = UI.unpairOption(p2, ISContextMenu:getNew(), phone2)
    e2.fn(e2.target, e2.a1, e2.a2)
    local dp1 = opened[#opened]
    sub2.options[1].fn(sub2.options[1].target, sub2.options[1].a1, sub2.options[1].a2)
    local dp2 = opened[#opened]
    check(dp1.inUI and dp2.inUI and dp1.x >= 0 and dp1.x + dp1.width <= 960
        and dp2.x >= 960 and dp2.x + dp2.width <= 1920 and dp1.wantKeyEvents == true and dp2.wantKeyEvents == false,
        "F5 split-screen: P1 and P2 modals independent, centered in own viewports, P2 skips keyboard hook")
    pressKey(dp1, Keyboard.KEY_ESCAPE)
    check(not dp1.inUI and dp2.inUI, "F5 split-screen: P1 ESC closes P1 only")
    from = #H.clientSent
    dp2.yes:forceClick()
    sent = H.clientSent[#H.clientSent]
    check(unpairCount(from) == 1 and sent.player == p2 and sent.args.id == phone2:getID() and sent.args.key == k1,
        "F5 split-screen: P2 YES sends phoneUnpair as P2")

    -- 5. YES re-validation failures (all send zero requests) & bag phone success + double-click idempotency
    from = #H.clientSent
    -- entered car before YES
    halos = {}
    e2.fn(e2.target, e2.a1, e2.a2)
    dlg = opened[#opened]
    p1.vehicle = car
    dlg.yes:forceClick()
    check(unpairCount(from) == 0 and #halos == 1 and halos[1].p == p1
        and halos[1].txt == "IGUI_MinidoracatTesla_Deny_NOT_OUTSIDE",
        "F5 re-verify: entered car before YES -> zero requests, NOT_OUTSIDE halo on that player")
    p1.vehicle = nil

    -- phone dropped before YES
    halos = {}
    e2.fn(e2.target, e2.a1, e2.a2)
    dlg = opened[#opened]
    p1.inv:Remove(phone1)
    dlg.yes:forceClick()
    check(unpairCount(from) == 0 and #halos == 1 and halos[1].txt == "IGUI_MinidoracatTesla_Deny_NO_PHONE_KEY",
        "F5 re-verify: phone dropped before YES -> zero requests, NO_PHONE_KEY halo")
    p1.inv:AddItem(phone1)

    -- keyId already removed from phone before YES
    halos = {}
    e2.fn(e2.target, e2.a1, e2.a2)
    dlg = opened[#opened]
    phone1.md[K.PAIRED] = { k1 }
    phone1.keyId = k1
    dlg.yes:forceClick()
    check(unpairCount(from) == 0 and #halos == 1 and halos[1].txt == "IGUI_MinidoracatTesla_Deny_NO_PHONE_KEY",
        "F5 re-verify: car already unpaired before YES -> zero requests, NO_PHONE_KEY halo")
    phone1.md[K.PAIRED] = { k1, k2 }
    phone1.keyId = k2

    -- phone downgraded to plain phone before YES
    halos = {}
    e2.fn(e2.target, e2.a1, e2.a2)
    dlg = opened[#opened]
    phone1.ft = K.PHONE
    dlg.yes:forceClick()
    check(unpairCount(from) == 0 and #halos == 1 and halos[1].txt == "IGUI_MinidoracatTesla_Deny_NO_PHONE_KEY",
        "F5 re-verify: phone no longer PHONE_KEY before YES -> zero requests, NO_PHONE_KEY halo")
    phone1.ft = K.PHONE_KEY

    -- player died before YES
    halos = {}
    e2.fn(e2.target, e2.a1, e2.a2)
    dlg = opened[#opened]
    p1.dead = true
    dlg.yes:forceClick()
    check(unpairCount(from) == 0 and #halos == 0, "F5 re-verify: player died before YES -> zero requests, silent")
    p1.dead = false

    -- player slot replaced or nil before YES
    e2.fn(e2.target, e2.a1, e2.a2)
    dlg = opened[#opened]
    activePlayers[0] = nil
    dlg.yes:forceClick()
    check(unpairCount(from) == 0, "F5 re-verify: player slot nil before YES -> zero requests")
    activePlayers[0] = p1
    e2.fn(e2.target, e2.a1, e2.a2)
    dlg = opened[#opened]
    activePlayers[0] = player("other", container(), 10, 10, 0)
    dlg.yes:forceClick()
    check(unpairCount(from) == 0, "F5 re-verify: player slot replaced before YES -> zero requests")
    activePlayers[0] = p1

    -- phone in bag: YES succeeds once; double-click YES sends nothing extra
    local bagPhone = makePhone({ k1 }, { "MinidoracatTesla_ModelY" })
    p1.inv:AddItem(bag("Base.Bag_Schoolbag", bagPhone))
    local _, subBag = UI.unpairOption(p1, ISContextMenu:getNew(), bagPhone)
    subBag.options[1].fn(subBag.options[1].target, subBag.options[1].a1, subBag.options[1].a2)
    dlg = opened[#opened]
    dlg.yes:forceClick()
    dlg:onClick(dlg.yes)
    sent = H.clientSent[#H.clientSent]
    check(unpairCount(from) == 1 and sent.args.id == bagPhone:getID() and sent.args.key == k1,
        "F5: phone in bag confirms cleanly once; second YES click is idempotent")

    -- issue #19: one first-level "Tesla" on a phone: app, Summon to Me, pairing, removing (PhoneApp.lua's half of the
    -- summon: test_phone_app.lua)
    H.section("keys: the phone's right-click menu, with Summon to Me")
    local CM, D = "ContextMenu_MinidoracatTesla_", "IGUI_MinidoracatTesla_Deny_"
    local app = { carLabel = function() return "Model Y · Pearl White" end, asked = {}, came = {} }
    function app.summonBlocked() return app.blocked end
    function app.summonCarWhy(_, veh) app.asked[#app.asked + 1] = veh == nil and "unloaded" or veh; return veh and app.no and app.no[veh] or nil end
    function app.summonCome(p, keyId) app.came[#app.came + 1] = { p = p, key = keyId } end
    T.PhoneApp = app
    local here1, here2 = tesla({ keyId = k1 }), tesla({ keyId = k2 })
    local near = { here1, here2 }
    local scans = 0
    getCell = function()
        return { getVehicles = function()
            local i = 0
            scans = scans + 1
            return { iterator = function() return { hasNext = function() return i < #near end, next = function() i = i + 1; return near[i] end } end }
        end }
    end
    p1.inv = container(phone1)
    local function open(pn, phone)
        app.asked = {}
        local first = ISContextMenu:getNew()
        hooks.OnFillInventoryObjectContextMenu[1](pn, first, { { items = { phone } } })
        local o = first.options[1]
        return o and o.sub and o.sub.options or {}, first.options
    end
    local function labels(list)
        local out = {}
        for i, o in ipairs(list) do out[i] = o.label:gsub(CM, "") end
        return table.concat(out, " ")
    end
    local function why(o) return o.notAvailable and o.toolTip.description or nil end

    app.no = { [here2] = "TOO_FAR" }
    local sub4, top = open(0, phone1)
    check(#top == 1 and top[1].label == CM .. "PhoneMenu" and top[1].fn == nil
        and labels(sub4) == "OpenApp SummonCome PairPhone Unpair", "one first-level entry; under it app, summon, pair, remove (" .. labels(sub4) .. ")")
    local cars = sub4[2].sub.options
    check(not sub4[2].notAvailable and #cars == 2 and cars[1].label == "#1 Model Y · Pearl White" and cars[2].label == "#2 Model Y · Pearl White"
        and cars[1].label == sub4[4].sub.options[1].label, "two cars: Summon to Me lists them, numbered as in Remove from phone")
    check(why(cars[1]) == nil and cars[1].toolTip.description == "IGUI_MinidoracatTesla_Tip_AppSummonCome" and why(cars[2]) == "TOO_FAR"
        and scans == 1, "each car greys by its own reason, the list stays open; vehicles scanned once")
    cars[1].fn(cars[1].target, cars[1].a1, cars[1].a2)
    check(#app.came == 1 and app.came[1].p == p1 and app.came[1].key == k1, "a car's entry summons that car")
    near = { here1 }
    open(0, phone1)
    check(app.asked[1] == here1 and app.asked[2] == "unloaded", "a car this game hasn't loaded is asked as none")
    near = { here1, tesla({ keyId = k1 }), here2 }
    open(0, phone1)
    check(app.asked[1] == false and app.asked[2] == here2, "two loaded cars with one keyId: neither is guessed, the server picks")

    local one = open(1, phone2)[2]
    check(one.sub == nil and why(one) == nil and one.toolTip.name == "#1 Model Y · Pearl White", "one car: a click, the tooltip names the car")
    one.fn(one.target, one.a1, one.a2)
    check(#app.came == 2 and app.came[2].p == p2 and app.came[2].key == k1, "one car: the click summons it, for that player")
    -- the press checks again: the menu may be older than the state
    local function press(o) halos = {}; o.fn(o.target, o.a1, o.a2); return halos[1] and halos[1].p == p2 and halos[1].txt end
    p2.vehicle = car
    check(press(one) == D .. "NOT_OUTSIDE", "pressed in a car: refused over the head")
    p2.vehicle = nil
    app.blocked = "RUNNING"
    check(press(one) == "RUNNING" and #app.came == 2, "a summon started since the menu opened: refused, nothing sent")
    app.blocked = nil
    check(not one.toolTip.world and not cars[1].toolTip.world, "phone tooltips: from the inventory menu's own pool")
    p2.inv:Remove(phone2)
    check(press(one) == D .. "NO_PHONE_KEY" and #app.came == 2, "pressed with the phone gone: refused, nothing sent")

    app.blocked = "ON_FOOT" -- the same for every car: greyed without a list
    local flat = open(0, phone1)[2]
    check(why(flat) == "ON_FOOT" and flat.sub == nil, "nothing can be summoned now: greyed, no list to open")
    app.blocked = nil
    local loose = open(0, phone2)
    check(why(loose[1]) == D .. "NO_PHONE" and why(loose[2]) == D .. "NO_PHONE" and why(loose[4]) == D .. "NO_PHONE" and loose[4].sub == nil,
        "a phone in a glove box: app, summon and remove greyed (take it first)")
    p2.inv:AddItem(phone2)
    local bare = open(0, p1.inv:AddItem(item(K.PHONE)))
    check(labels(bare) == "OpenApp SummonCome PairPhone" and why(bare[1]) == "Tooltip_MinidoracatTesla_AppNotPaired" and why(bare[2]) == why(bare[1]),
        "a phone not set up: app and summon greyed with how to pair, no Remove")
    local _, none = open(0, item("Base.Apple"))
    check(#none == 0, "another item: nothing added")
    end)
    T.PhoneApp = savedApp
    for _, name in ipairs(saveNames) do rawset(_G, name, saved[name]) end
    if not ok then error(err, 0) end
end)()
Events = realEvents
H.side(false, true)
for _, g in ipairs(GLOBALS) do _G[g] = before[g] end
T.KeysUI = nil -- its hooks went to the sink; the HUD's key-out call (HUD.lua readFast) must not reach it in later tests
local same, line = true, {}
for c, n in pairs(sentN) do
    if gotN[c] ~= n then same = false end
    line[#line + 1] = c .. " " .. n
end
table.sort(line)
local busiest = H.busiest(times, T.CommandRate.LIMITS.default.ms)
check(same and sentN.autoLock == 36 and sentN.keySweep == 6 and sentN.keyTap == 12 and sentN.phonePair == 6
    and (T.CommandRate.dropped.default or 0) == dropped0 and busiest * 1.5 <= T.CommandRate.LIMITS.default.max,
    "every request reached its handler (" .. busiest .. " in the busiest 10 s): " .. table.concat(line, ", "))

for k, n in pairs(statsBefore) do S.stats[k] = n end -- test_sentry counts flashes from zero
instanceItem, playServerSound, sendAddItemToContainer, sendRemoveItemFromContainer, ProceduralDistributions, getItemNameFromFullType = nil, nil, nil, nil, nil, nil
ISStartVehicleEngine = nil
for _, n in ipairs(ACTIONS) do _G[n].complete = plain[n] end
F.done()
