-- A Tesla the engine builds (server/MinidoracatTesla/Spawned.lua, issue #20): Pack & Throw's unpack builds the car with
-- a random keyId and writes the saved one right after (Unpack.spawn -> Snapshot.restore). The load handlers must not
-- file the spawn's keyId; they run once on the final state: on Pack & Throw's restored event, or on the next tick when
-- an older Pack & Throw fires none. A car loaded from the save is not deferred; one removed before the tick gets nothing.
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
require "MinidoracatTesla/Spawned"
LuaEventManager = savedLEM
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

-- 4. loaded from the save (created): not deferred; the restored event on it does nothing
local d = built(880004, true)
H.fire("OnSpawnVehicleStart", d)
check(not T.newSpawn(d) and H.count("OnTick") == ticks0, "4: a car loaded from the save is not deferred, no OnTick")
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

-- restore
for i = #saved, 1, -1 do -- backwards: Powershare is listed twice
    local s = saved[i]
    if s[4] then T[s[1]] = nil else T[s[1]][s[2]] = s[3] end
end
for _, k in ipairs({ "770001", "770002", "880006", "880007", "880008", "880009", "880010" }) do keyIds()[k] = nil end
Events.OnSpawnVehicleEnd.Remove(realRemoteLoad)
T.Remote = nil
F.done()
