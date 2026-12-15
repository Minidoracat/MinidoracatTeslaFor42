-- VehicleManager link: the server's R.mayTrack for a car the server doesn't have loaded (canTrackKeyId, or UNVERIFIED on
-- an older VehicleManager), and the client's VMLink (client/MinidoracatTesla/VMLink.lua): cars() keeps only Teslas,
-- the "Open Tesla App" row only on a Tesla the player carries a phone key for. Runs after test_phone_app (name order).
local F = dofile("scripts/harness/park_fakes.lua")
local check = H.check
local savedWorld = getWorld
getWorld = function() return { isHydroPowerOn = function() return true end } end
-- test_phone_app drops T.Remote when it ends: load a fresh copy, unhooked again at the end
assert(loadfile("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/server/MinidoracatTesla/Remote.lua"))()
local T = MinidoracatTesla
local K, R, cmds = T.Keys, T.Remote, T.ServerCommands

local KEY = 9301 -- never loaded here: R.loadedCar(KEY) is nil
T.Store.get("seen")[tostring(KEY)] = { car = "MinidoracatTesla_ModelY", script = "Base.MinidoracatTesla_ModelY", x = 120, y = 340, z = 0, pct = 61, h = 1 }
-- getID / hasModData: AppMultiCar's v2 K.pairedWith reads the item's pairings by id (server) or modData (MP client)
local nextId = 93000
local function phoneKey(keyId)
    nextId = nextId + 1
    return { ft = K.PHONE_KEY, keyId = keyId, id = nextId, getKeyId = function(self) return self.keyId end,
        getID = function(self) return self.id end, hasModData = function() return false end }
end
local function inv(...)
    local items = { ... }
    return { getFirstTypeEvalArgRecurse = function(_, t, fn, arg)
        for _, it in ipairs(items) do if it.ft == t and fn(it, arg) then return it end end
    end, haveThisKeyId = function() return nil end }
end
local function player(name, ...)
    local p = H.player({ name = name })
    p.inv = inv(...)
    function p:getInventory() return self.inv end
    function p:getX() return 0 end
    function p:getY() return 0 end
    return p
end
local function last(cmd) local m = F.lastSent(cmd); return m and m.args end
local holder = player("holder", phoneKey(KEY))

H.section("VehicleManager link: unloaded car (R.mayTrack)")
check(R.loadedCar(KEY) == nil, "fixture: the car isn't loaded")
MinidoracatVehicleManagerAPI = nil
local st = R.state(holder, KEY)
check(st.deny == nil and st.x == 120, "no VehicleManager: the phone key is enough, last record shown")

local canUses, asked = 0, {}
local answer = { ok = false, why = "NOT_AUTHORIZED" }
MinidoracatVehicleManagerAPI = { canUse = function() canUses = canUses + 1; return true, "OWNER" end }
st = R.state(holder, KEY)
check(st.deny == "UNVERIFIED" and st.x == nil and st.pct == nil and canUses == 0,
    "older VehicleManager without canTrackKeyId: UNVERIFIED, no record (as v1)")

MinidoracatVehicleManagerAPI.canTrackKeyId = function(p, keyId, script)
    asked[#asked + 1] = { p = p, keyId = keyId, script = script }
    return answer.ok, answer.why
end
answer.ok, answer.why = true, "OWNER"
st = R.state(holder, KEY)
check(st.deny == nil and st.x == 120 and st.pct == 61 and asked[#asked].keyId == KEY and asked[#asked].p == holder and canUses == 0
    and asked[#asked].script == "Base.MinidoracatTesla_ModelY",
    "own car (VehicleManager OWNER by keyId): last record shown; asked by keyId and the record's model, not canUse")
local changed = player("before", phoneKey(KEY))
check(R.state(changed, KEY).x == 120, "VM TRACK grant for active primary login")
changed.name = "holder"
check(R.state(changed, KEY).x == nil, "even a positive VM result cannot show a renamed object the car record")
answer.ok, answer.why = true, "MEMBER"
check(R.state(holder, KEY).x == 120, "shared with TRACK (MEMBER): last record shown")
answer.ok, answer.why = false, "NOT_AUTHORIZED"
st = R.state(holder, KEY)
check(st.deny == "NOT_OWNER" and st.x == nil and st.pct == nil, "share taken back / someone else's car: NOT_OWNER, no record")
F.sent = {}
cmds.appAlerts(holder, { key = KEY })
check(last("appAlerts") and last("appAlerts").deny == "NOT_OWNER" and last("appAlerts").list == nil, "...and no alerts, told why")
answer.why = "RENT_LOCKED"
check(R.state(holder, KEY).deny == "RENT_LOCKED", "rental lock passes through (RENT_LOCKED)")
answer.ok, answer.why = true, "UNCLAIMED"
check(R.state(holder, KEY).x == 120, "unclaimed car (UNCLAIMED): the phone key is enough")
local split = player("holder", phoneKey(KEY))
split.num = 1
local carNow = { getScriptName = function() return "Base.MinidoracatTesla_ModelY" end }
local vm = MinidoracatVehicleManagerAPI
local oldUse = vm.canUse
local logged
vm.canUse = function(p, car, code, ctx)
    logged = not ctx.query
    return answer.ok, answer.why
end
check(R.state(split, KEY).x == 120 and R.mayTrack(split, carNow, KEY), "unclaimed, loaded or not: a secondary seat with the phone key can track")
answer.why = "MEMBER"
local accountData = H.gos[T.Store.SYSTEM].md
local previousIds = accountData.ids
accountData.ids = { holder = { reserved = true } }
check(not T.account(holder) and R.mayTrack(holder, carNow, KEY), "a VM share is not a grant to open a reserved Tesla account")
accountData.ids = previousIds
accountData.identityFault = true
check(not T.account(holder) and T.authorized(holder, carNow, "TRACK"), "VM still decides vehicle rights during a Tesla store fault")
accountData.identityFault = nil
check(R.state(split, KEY).deny == "NOT_OWNER" and not R.mayTrack(split, carNow, KEY) and not logged,
    "a same-name secondary seat cannot inherit TRACK, nor log a successful VM override")
answer.ok, answer.why = false, "RENT_LOCKED"
check(R.state(split, KEY).deny == "RENT_LOCKED", "an unloaded car keeps VM's actual lock reason")
answer.ok, answer.why = true, "UNCLAIMED"
vm.canUse = oldUse
local n = #asked
F.sent = {}
cmds.appStatus(player("stranger"), { key = KEY })
check(last("appState") == nil and #asked == n, "no phone key: no answer, VehicleManager not even asked")
answer.ok, answer.why = false, "NOT_AUTHORIZED"
F.sent = {}
cmds.appStatus(holder, { key = KEY })
check(last("appState") and last("appState").deny == "NOT_OWNER", "appStatus (the 2 s poll) goes the same way")
local rec = T.Store.get("seen")[tostring(KEY)]
rec.script = nil -- a record from before r.script: the model from r.car (the app's paint lookup), never a guess
R.state(holder, KEY)
local fromCar = asked[#asked].script
rec.car = "SomethingElse"
R.state(holder, KEY)
check(fromCar == "Base.MinidoracatTesla_ModelY" and asked[#asked].script == nil,
    "older record without script: the model from car when it is a Tesla script, else no model (keyId only)")
local reg = T.Store.get("keyIds")
T.Store.get("seen")[tostring(KEY)] = nil -- no record yet (alerts don't need one): the Tesla keyId registry names the model
reg[tostring(KEY)] = "MinidoracatTesla_ModelY"
cmds.appAlerts(holder, { key = KEY })
local fromReg = asked[#asked].script
reg[tostring(KEY)] = nil
cmds.appAlerts(holder, { key = KEY })
check(fromReg == "Base.MinidoracatTesla_ModelY" and asked[#asked].script == nil, "no record: the model from the keyId registry, else keyId only")
-- a livery (Livery.lua) is named by its car in the registry (carModelName) and by its own script in "livs" (KeyActions
-- K.register): that script is asked, never the factory car's (whose records would not be this car's)
reg[tostring(KEY)] = "MinidoracatTesla_Cybertruck"
cmds.appAlerts(holder, { key = KEY })
local noLivery = asked[#asked].script
local LKEY = "Base.TestLivVM_Cybertruck_Mark"
T.Store.get("livs")[tostring(KEY)] = LKEY -- its pack may be gone by now: nothing is looked up
cmds.appAlerts(holder, { key = KEY })
local withLivery = asked[#asked].script
T.Store.get("seen")[tostring(KEY)] = { car = "MinidoracatTesla_Cybertruck", script = "Base.Other", x = 1, y = 2, z = 0, pct = 50, h = 1 }
R.state(holder, KEY)
local fromRecord = asked[#asked].script
check(noLivery == "Base.MinidoracatTesla_Cybertruck" and withLivery == LKEY and fromRecord == "Base.Other",
    "registry says Cybertruck: its records only; the keyId was a livery: that livery's; a record: its own script")
-- two Tesla models drew this keyId (K.register "dups"): the record is the last one's only, both models' records count
T.Store.get("dups")[tostring(KEY)] = { ["Base.MinidoracatTesla_Cybertruck"] = true, [LKEY] = true }
answer.ok, answer.why = true, "OWNER"
local n0 = #asked
local both = R.state(holder, KEY)
local scripts = {}
for i = n0 + 1, #asked do scripts[asked[i].script] = true end
local refuse = MinidoracatVehicleManagerAPI.canTrackKeyId
MinidoracatVehicleManagerAPI.canTrackKeyId = function(p, keyId, script) return script ~= LKEY, "NOT_AUTHORIZED" end
local oneRefuses = R.state(holder, KEY)
MinidoracatVehicleManagerAPI.canTrackKeyId = function(p, keyId, script) return true, script == LKEY and "MEMBER" or "UNCLAIMED" end
check(R.state(split, KEY).deny == "NOT_OWNER", "an unclaimed model cannot mask a claimed one with the same keyId")
MinidoracatVehicleManagerAPI.canTrackKeyId = refuse
check(both.deny == nil and #asked - n0 == 2 and scripts["Base.MinidoracatTesla_Cybertruck"] and scripts[LKEY] and oneRefuses.deny == "NOT_OWNER",
    "a keyId two Tesla models share: each model's records are asked, one refusal is enough")
reg[tostring(KEY)], T.Store.get("livs")[tostring(KEY)], T.Store.get("dups")[tostring(KEY)] = nil, nil, nil
T.Store.get("seen")[tostring(KEY)] = rec
rec.car, rec.script = "MinidoracatTesla_ModelY", "Base.MinidoracatTesla_ModelY"

H.section("VehicleManager link: client (VMLink)")
local V = require "MinidoracatTesla/VMLink" and T.VMLink
local owned = nil
MinidoracatVehicleManagerAPI.listOwned = function() return owned end
check(#V.cars(0) == 0, "listOwned not ready (nil): no cars")
owned = {
    { oid = "a", script = "Base.MinidoracatTesla_ModelY", keyId = KEY, name = "Blue", x = 1, y = 2, z = 0, ageMs = 5, mine = true },
    { oid = "b", script = "Base.CarNormal", keyId = 77, mine = true },
    { oid = "c", script = "Base.MinidoracatTesla_ModelY", keyId = 88, mine = false },
}
local cars = V.cars(0)
check(#cars == 2 and cars[1].oid == "a" and cars[1].keyId == KEY and cars[1].x == 1 and cars[2].oid == "c" and not cars[2].mine,
    "only Teslas, fields as VehicleManager gave them (own and shared)")
MinidoracatVehicleManagerAPI = nil
check(#V.cars(0) == 0, "no VehicleManager: {}")

local function car(script, keyId) return { getScriptName = function() return script end, getKeyId = function() return keyId end } end
local function menu() local m = { rows = {} }; function m:addOption(name, t, fn, a) self.rows[#self.rows + 1] = { name = name, t = t, fn = fn, a = a } end; return m end
local sub = menu()
V.menuHook(holder, sub, car("Base.MinidoracatTesla_ModelY", KEY))
check(#sub.rows == 1 and sub.rows[1].name == "ContextMenu_MinidoracatTesla_OpenApp" and sub.rows[1].a == KEY,
    "paired Tesla: \"Open Tesla App\" on this car's keyId")
sub = menu()
V.menuHook(holder, sub, car("Base.MinidoracatTesla_ModelY", 4444))
V.menuHook(holder, sub, car("Base.CarNormal", KEY))
V.menuHook(player("nokey"), sub, car("Base.MinidoracatTesla_ModelY", KEY))
check(#sub.rows == 0, "not shown: a Tesla this phone isn't paired with, not a Tesla, no phone key")

MinidoracatVehicleManager = nil
V.install()
check(not V.installed, "no VehicleManager: no menu hook")
MinidoracatVehicleManager = { clientMenuHooks = { function() end } }
V.install(); V.install()
check(#MinidoracatVehicleManager.clientMenuHooks == 2 and MinidoracatVehicleManager.clientMenuHooks[2] == V.menuHook,
    "VehicleManager present: hooked once, after its own rows")
MinidoracatVehicleManager, V.installed = nil, nil
T.Store.get("seen")[tostring(KEY)] = nil
Events.OnSpawnVehicleEnd.Remove(R.onLoad)
T.Remote, getWorld = nil, savedWorld
F.done()
