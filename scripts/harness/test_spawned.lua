-- A Tesla the engine builds (server/MinidoracatTesla/Spawned.lua, issue #20): Pack & Throw's unpack builds the car with
-- a random keyId and writes the saved one right after (Unpack.spawn -> Snapshot.restore). The load handlers must not
-- file the spawn's keyId; they run once on the final state: on Pack & Throw's restored event, or on the next tick when
-- an older Pack & Throw fires none. A car loaded from the save is not deferred on the MP server; in SP it waits for its
-- chunk to be in (LoadChunk, issue #21). One removed before the tick gets nothing.
local F = dofile("scripts/harness/park_fakes.lua")
local check = (H and H.check) or function(ok, label) print((ok and "  PASS  " or "  FAIL  ") .. label); if not ok then error(label) end end

require "MinidoracatTesla/Core"
require "MinidoracatTesla/KeyActions"
-- a fresh server Remote (test_phone_app took its handler and T.Remote away): its real OnSpawnVehicleEnd handler
assert(loadfile("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/server/MinidoracatTesla/Remote.lua"))()
local R = MinidoracatTesla.Remote
local realRemoteLoad = R.onLoad
local savedLEM = LuaEventManager
LuaEventManager = { AddEvent = function() end }
local chunks0, serverSide = H.count("LoadChunk"), isServer -- park_fakes.lua's own, not H.side's
isServer = function() return false end -- SP: it listens to LoadChunk too (cases 10 to 15)
require "MinidoracatTesla/Spawned"
isServer = serverSide
LuaEventManager = savedLEM
local function loadChunk() H.fire("LoadChunk", { getGridSquare = function() end }) end -- SemiSpawn.lua's handler asks it
local T = MinidoracatTesla
local SP = T.Spawned

-- every handler Spawned.lua runs, but K.register (the real one: Store keyIds) and a recording Remote
local calls, saved = {}, {}
local HANDLERS = { { "Liftgate", "onLoad" }, { "Armor", "track" }, { "Battery", "onLoad" }, { "Camp", "onLoad" },
    { "Charge", "onLoad" }, { "Fridge", "onLoad" }, { "Powershare", "onLoad" }, { "Sentry", "onLoad" }, { "Thruster", "onLoad" },
    { "Remote", "onLoad" }, { "Powershare", "broke", "PSbroke" } }
for _, h in ipairs(HANDLERS) do
    saved[#saved + 1] = { h[1], h[2], T[h[1]] and T[h[1]][h[2]], T[h[1]] == nil }
    T[h[1]] = T[h[1]] or {}
    T[h[1]][h[2]] = function(v) calls[#calls + 1] = (h[3] or h[1]) .. "@" .. v:getKeyId() end
end
local function count(name)
    local n = 0
    for _, c in ipairs(calls) do if c:find("^" .. name .. "@") then n = n + 1 end end
    return n
end

local nextId = 88001
local function built(key, created)
    local v = F.track(F.vehicle({ keyId = key }))
    F.vehicles[v.id] = nil
    v.id, nextId = nextId, nextId + 1
    F.vehicles[v.id] = v
    function v:isCreated() return created == true end
    function v:isRemovedFromWorld() return self.removed == true end
    return v
end
local function keyIds() return T.Store.get("keyIds") end
local ticks0 = H.count("OnTick")

-- 1. Pack & Throw with the restored event: nothing under the spawn's keyId, everything once under the saved one
local a = built(880001)
H.fire("OnSpawnVehicleStart", a)
check(T.newSpawn(a), "1: a Tesla the engine builds (not created yet) waits")
H.fire("OnSpawnVehicleEnd", a)
check(keyIds()["880001"] == nil and R.loadedCar(880001) == nil and #calls == 0,
    "1: OnSpawnVehicleEnd files nothing under the spawn's keyId (real Keys and Remote handlers)")
a.keyId = 770001 -- Snapshot.restore
H.fire("OnMinidoracatPackThrowVehicleRestored", a, 880001)
check(keyIds()["770001"] ~= nil and keyIds()["880001"] == nil, "1: the restored event files the saved keyId, not the spawn's")
local want = "Liftgate@770001 Armor@770001 Battery@770001 Camp@770001 Charge@770001 Fridge@770001 Powershare@770001 "
    .. "Sentry@770001 Thruster@770001 Remote@770001"
check(table.concat(calls, " ") == want,
    "1: each handler ran once on the final keyId, Charge before Fridge, Remote last (" .. table.concat(calls, " ") .. ")")
check(not T.newSpawn(a), "1: settled")
local n1 = #calls
H.fire("OnTick")
check(#calls == n1 and H.count("OnTick") == ticks0, "1: the next tick runs nothing again and removes itself")

-- 2. an older Pack & Throw (no event): the next tick settles it
calls = {}
local b = built(880002)
H.fire("OnSpawnVehicleStart", b)
H.fire("OnSpawnVehicleEnd", b)
b.keyId = 770002
check(H.count("OnTick") == ticks0 + 1, "2: one OnTick waits for the build to finish")
H.fire("OnTick")
check(keyIds()["770002"] ~= nil and keyIds()["880002"] == nil and count("Remote") == 1 and calls[#calls] == "Remote@770002",
    "2: without the event the next tick files the saved keyId, once")
check(H.count("OnTick") == ticks0, "2: and the OnTick is gone")

-- 3. removed before the tick (a spawner that deletes it at once): nothing
calls = {}
local c = built(880003)
H.fire("OnSpawnVehicleStart", c)
H.fire("OnSpawnVehicleEnd", c)
c.removed = true
H.fire("OnTick")
check(#calls == 0 and keyIds()["880003"] == nil and not T.newSpawn(c), "3: a car removed before the tick gets no handlers")

-- 4. loaded from the save (created) on the MP server: not deferred; the restored event on it does nothing
local d = built(880004, true)
H.fire("OnSpawnVehicleStart", d)
check(not T.newSpawn(d) and H.count("OnTick") == ticks0, "4: MP server: a car loaded from the save is not deferred, no OnTick")
calls = {}
H.fire("OnMinidoracatPackThrowVehicleRestored", d, 1)
check(#calls == 0, "4: the restored event on a car nobody deferred runs nothing")

-- 5. a vanilla car built: not ours
local e = built(880005)
e.script = "Base.CarNormal"
H.fire("OnSpawnVehicleStart", e)
check(not T.newSpawn(e) and H.count("OnTick") == ticks0, "5: a vanilla car is not deferred")

-- 6. a handler that throws does not stop the rest
calls = {}
local throwing = T.Camp.onLoad
T.Camp.onLoad = function() error("boom") end
local g = built(880006)
H.fire("OnSpawnVehicleStart", g)
SP.settle(g)
T.Camp.onLoad = throwing
check(count("Remote") == 1 and keyIds()["880006"] ~= nil, "6: Camp throwing, Keys and Remote still ran")
H.fire("OnTick")
check(H.count("OnTick") == ticks0 and count("Remote") == 1, "6: the tick after finds it settled and goes")

-- 7. a Cybertruck put back: its outlet's supply counts as broken before Powershare registers it again
calls = {}
local ct = built(880007)
ct.script = "Base.MinidoracatTesla_Cybertruck"
H.fire("OnSpawnVehicleStart", ct)
SP.settle(ct)
check(calls[1] == "PSbroke@880007" and count("PSbroke") == 1 and count("Powershare") == 1,
    "7: a Cybertruck's supply is marked broken first, then Powershare loads it (" .. table.concat(calls, " ") .. ")")
H.fire("OnTick")
check(H.count("OnTick") == ticks0, "7: its waiting OnTick goes")

-- 8. only the event waits: a direct K.register (phonePair) on a car being built files it now
local k8 = built(880008)
H.fire("OnSpawnVehicleStart", k8)
T.Keys.onLoad(k8)
local viaEvent = keyIds()["880008"]
T.Keys.register(k8)
check(viaEvent == nil and keyIds()["880008"] ~= nil, "8: K.onLoad waits for a car being built, a direct K.register does not")
SP.settle(k8)
H.fire("OnTick")

-- 9. a Tesla built while the tick settles another waits for the next tick (H.fire does not model Event.java skipping
-- the hook after one removed and added in the same pass; that part is read from Spawned.lua's tick)
calls = {}
local first, second = built(880009), built(880010)
local remoteLoad = T.Remote.onLoad
T.Remote.onLoad = function(v)
    remoteLoad(v)
    if v == first then H.fire("OnSpawnVehicleStart", second) end
end
H.fire("OnSpawnVehicleStart", first)
H.fire("OnTick")
check(T.newSpawn(second) and H.count("OnTick") == ticks0 + 1, "9: built during the tick's settle: waits, one hook left")
H.fire("OnTick")
T.Remote.onLoad = remoteLoad
check(not T.newSpawn(second) and count("Remote") == 2 and H.count("OnTick") == ticks0, "9: the next tick settles it and goes")

-- 10. SP, loaded from the save, its parts swapped after OnSpawnVehicleEnd (BaseVehicle.adoptParts, a car left with its
-- motor on; issue #21): the handlers run once, when the chunk is in, and what they write is on the parts the car keeps
isServer = function() return false end
check(H.count("LoadChunk") == chunks0 + 1, "10: SP listens to LoadChunk")
calls = {}
-- one real handler, on the event too (Charging.lua's C.onLoad; the others here are stand-ins): it writes on a part
local charge, relink = T.Charge.onLoad, T.Charge.relink
local realCharge
for _, h in ipairs(saved) do if h[1] == "Charge" then realCharge = h[3] end end
T.Charge.onLoad = function(v) charge(v); realCharge(v) end
T.Charge.relink = function(v) v.part.writes = (v.part.writes or 0) + 1 end
local s = built(880011, true)
local first = {}
s.part = first
H.fire("OnSpawnVehicleStart", s)
H.fire("OnSpawnVehicleEnd", s)
check(T.newSpawn(s) and #calls == 0 and first.writes == nil and keyIds()["880011"] == nil and R.loadedCar(880011) == nil,
    "10: a car from the save waits, nothing on its first parts")
s.part = {} -- adoptParts
loadChunk()
T.Charge.onLoad, T.Charge.relink = charge, relink
check(s.part.writes == 1 and first.writes == nil, "10: written once, on the swapped parts")
check(table.concat(calls, " ") == (want:gsub("770001", "880011")) and keyIds()["880011"] ~= nil,
    "10: each ran once, in the same order (" .. table.concat(calls, " ") .. ")")
local n10 = #calls
loadChunk()
H.fire("OnTick")
check(#calls == n10 and not T.newSpawn(s) and H.count("OnTick") == ticks0,
    "10: the next chunk and the next tick run nothing again, the OnTick goes")

-- 11. SP, rebuilt with no chunk loading (scriptReloaded): the next tick settles it
calls = {}
local r = built(880012, true)
H.fire("OnSpawnVehicleStart", r)
H.fire("OnSpawnVehicleEnd", r)
H.fire("OnTick")
check(#calls == n10 and not T.newSpawn(r) and H.count("OnTick") == ticks0, "11: without LoadChunk the next tick settles it, once")

-- 12. SP start: a car that goes straight on out of the world (VehiclesDB2.java:584) gets nothing until it really loads
calls = {}
local m = built(880013, true)
H.fire("OnSpawnVehicleStart", m)
H.fire("OnSpawnVehicleEnd", m)
m.removed = true
H.fire("OnTick")
check(#calls == 0 and not T.newSpawn(m) and H.count("OnTick") == ticks0, "12: added and removed at once: not settled")
m.removed = nil
H.fire("OnSpawnVehicleStart", m)
H.fire("OnSpawnVehicleEnd", m)
loadChunk()
check(#calls == n10, "12: they run when it loads")
H.fire("OnTick")

-- 13. SP: a car being built while a chunk loads (Pack & Throw is not done with it) still waits for the tick
local w, wl = built(880014), built(880018, true)
for _, v in ipairs({ w, wl }) do
    H.fire("OnSpawnVehicleStart", v)
    H.fire("OnSpawnVehicleEnd", v)
end
calls = {}
loadChunk()
check(not T.newSpawn(wl) and #calls == n10 and T.newSpawn(w) and keyIds()["880014"] == nil and H.count("OnTick") == ticks0 + 1,
    "13: LoadChunk settles the car from the save, leaves the one being built and its tick alone")
w.keyId = 770014
H.fire("OnTick")
check(keyIds()["770014"] ~= nil and keyIds()["880014"] == nil and #calls == 2 * n10, "13: the tick settles it on the saved keyId")

-- 14. SP: a Cybertruck from the save kept its supply: not marked broken. One being built and rebuilt before the tick
-- (created by now) still is
calls = {}
local cs, cn = built(880015, true), built(880016)
cs.script, cn.script = "Base.MinidoracatTesla_Cybertruck", "Base.MinidoracatTesla_Cybertruck"
H.fire("OnSpawnVehicleStart", cs)
loadChunk()
check(count("PSbroke") == 0 and count("Powershare") == 1, "14: a Cybertruck from the save: its supply is not marked broken")
H.fire("OnSpawnVehicleStart", cn)
function cn:isCreated() return true end
H.fire("OnSpawnVehicleStart", cn)
loadChunk()
check(T.newSpawn(cn) and count("PSbroke") == 0, "14: one being built, rebuilt: still waits as a new one")
H.fire("OnTick")
check(count("PSbroke") == 1 and count("Powershare") == 2 and H.count("OnTick") == ticks0, "14: and is marked broken at the tick")

-- 15. SP: a vanilla car from the save is not ours
local van = built(880017, true)
van.script = "Base.CarNormal"
H.fire("OnSpawnVehicleStart", van)
check(not T.newSpawn(van) and H.count("OnTick") == ticks0, "15: a vanilla car from the save is not deferred")

-- 16. the lights nobody can see or repair (issue #26), worn after their inits ran: SP, a car from the save whose parts
-- are swapped (adoptParts)
local function lamp(v, id, cond)
    local p = { cond = cond }
    function p:getCondition() return self.cond end
    function p:setCondition(c) self.cond = c end
    v.parts[id] = p
    return p
end
local sl = built(880019, true)
H.fire("OnSpawnVehicleStart", sl)
lamp(sl, "CabinLight", 100)
H.fire("OnSpawnVehicleEnd", sl)
local kept = lamp(sl, "CabinLight", 50) -- adoptParts
loadChunk()
check(kept.cond == 100, "16: SP, from the save: the light on the parts the car keeps is full")
H.fire("OnTick")
isServer = serverSide

-- 17. MP server: a story car rolled again after its inits: full before Armor's snapshot, only what changed is sent,
-- other parts keep their wear
local sc = built(880020)
sc.script = "Base.MinidoracatTesla_Cybertruck"
H.fire("OnSpawnVehicleStart", sc)
H.fire("OnSpawnVehicleEnd", sc)
local roof, bed, cabin = lamp(sc, "RoofLight", 12), lamp(sc, "BedLight", 14), lamp(sc, "CabinLight", 100)
sc.parts.HeadlightLeft:setCondition(40)
local track, atSnapshot = T.Armor.track, nil
T.Armor.track = function() atSnapshot = roof.cond .. "/" .. bed.cond .. "/" .. cabin.cond end
H.fire("OnTick")
T.Armor.track = track
check(atSnapshot == "100/100/100" and sc.condTx == 2, "17: three lights full at Armor's snapshot, the two changed are sent")
check(sc.parts.HeadlightLeft.cond == 40, "17: a headlight keeps its wear")

-- restore
for i = #saved, 1, -1 do -- backwards: Powershare is listed twice
    local s = saved[i]
    if s[4] then T[s[1]] = nil else T[s[1]][s[2]] = s[3] end
end
for _, k in ipairs({ "770001", "770002", "880006", "880007", "880008", "880009", "880010", "880011", "880012", "880013",
    "770014", "880015", "880016", "880018", "880019", "880020" }) do keyIds()[k] = nil end
Events.OnSpawnVehicleEnd.Remove(realRemoteLoad)
T.Remote = nil
F.done()
