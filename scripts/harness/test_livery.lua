-- Livery packs (shared/MinidoracatTesla/Livery.lua, API.lua): a pack's variant vehicle id registered as its car with
-- its own paints; the four refusals (unknown base, duplicate id, api newer than ours, no colors) each with one log line;
-- the global queue read when Livery.lua loads (a pack whose Lua ran first) and again on OnGameBoot (a pack after us);
-- the Cybertruck script split into its body template and its paints (vehicle_parts.py --against main checks the
-- resolved script; here the layout a pack relies on).
local T = MinidoracatTesla
local L, API = T.Livery, MinidoracatTeslaAPI
local check = H.check
H.side(false, true)

local CT = "Base.MinidoracatTesla_Cybertruck"
local LIVERY = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/shared/MinidoracatTesla/Livery.lua"
local function def(id, t)
    local d = { api = 1, id = id, base = "MinidoracatTesla_Cybertruck", uv = 1, name = "Test Mark",
        colors = { { h = 0.1, s = 0.6, v = 0.5 } } }
    for k, v in pairs(t or {}) do d[k] = v end
    return d
end
local function logs(from, text)
    local n = 0
    for i = from + 1, #H.logLines do
        if H.logLines[i]:find("[MinidoracatTeslaFor42] ", 1, true) == 1 and H.logLines[i]:find(text, 1, true) then n = n + 1 end
    end
    return n
end
local mine = {}
local function forget(key) -- the test's own registrations only (later files walk T.Specs)
    T.Specs[key], T.CarPartNames[key], L.byId[key] = nil, nil, nil
end
local function specCount() local n = 0 for _ in pairs(T.Specs) do n = n + 1 end return n end

H.section("livery: the Cybertruck script is its body template plus its paints")
local f = assert(io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/scripts/vehicles/MinidoracatTesla_Cybertruck.txt"))
local ctTxt = f:read("*a")
f:close()
local body = ctTxt:match("\n    template vehicle MinidoracatTesla_Body_Cybertruck%s*(%b{})") or ""
local car = ctTxt:match("\n    vehicle MinidoracatTesla_Cybertruck%s*(%b{})") or ""
local carLines = {}
for ln in car:gsub("/%*.-%*/", ""):gmatch("[^\n]+") do
    if not ln:match("^%s*$") and not ln:match("^%s*[{}]%s*$") then carLines[#carLines + 1] = ln:match("^%s*(.-)%s*$") end
end
local skins = select(2, car:gsub("\n%s*skin%s*\n", ""))
check(carLines[1] == "template! = MinidoracatTesla_Body_Cybertruck," and skins == 12 and #T.Specs[CT].colors == 12
    and #carLines == 1 + 12 * 2, "the car: template! = the body, then its 12 skins (one per Core.lua colour) and nothing else")
check(body:find("\n        template! = MinidoracatTeslaBase,", 1, true) and not body:find("\n%s*skin%s*\n")
    and body:find("textureMask = Vehicles/MinidoracatTesla_Cybertruck_mask,", 1, true)
    and body:find("part TeslaRoofRack", 1, true), "the body: the Base template, mask, lights, parts and geometry, no skin")
check(H.carDoors("Cybertruck") and #H.carDoors("Cybertruck") == 4, "the harness reads the Cybertruck's doors through its body")

H.section("livery: registered as its car")
local n0, specs0 = #H.logLines, specCount()
local d = def("TestLiv_Cybertruck_Mark")
local ok, why = API.addLivery(d)
local KEY = "Base.TestLiv_Cybertruck_Mark"
mine[#mine + 1] = KEY
local s = T.Specs[KEY]
check(ok == true and why == nil and API.LIVERY_API == 1 and s ~= nil and specCount() == specs0 + 1,
    "addLivery: true, one more Specs entry (LIVERY_API 1)")
check(s and s.model == "Cybertruck" and s.plug == T.Specs[CT].plug and s.tonneau and s.powershare and s.dcKw == 325
    and s.base == CT and s.livery == d and T.CarPartNames[KEY] == T.CarPartNames[CT],
    "the Cybertruck's spec (model, plug, tonneau, Powershare, DC peak) and part names, base and livery set")
check(s and #s.colors == 1 and s.colors[1].name == "Test Mark" and s.colors[1].h == 0.1 and s.colors[1].v == 0.5
    and T.Specs[CT].colors[1].name == "Stainless", "its own paints (named after the livery), the Cybertruck's untouched")
check(logs(n0, "livery " .. KEY .. " on " .. CT) == 1, "one log line")
local v = H.vehicle({ script = KEY, pack = "Base.MinidoracatTesla_CybertruckBattery", kwh = 61.5 })
local ct = H.vehicle({ script = CT, kwh = 61.5 })
check(T.isTesla(v) and API.isTesla(v) and T.Battery.capacity(T.Battery.part(v)) == 123
    and T.kmPerKwh(v) == T.kmPerKwh(ct) and T.doorSwing(v, "TrunkTonneau") == T.doorSwing(ct, "TrunkTonneau"),
    "a livery car is a Tesla: the Cybertruck's pack, range and door clocks")
check(T.partNameKey(KEY, "IGUI_VehiclePartTrunkDoor") == "IGUI_MinidoracatTesla_Part_Tailgate"
    and T.partText(v, "TrunkDoor") == "IGUI_MinidoracatTesla_Part_Tailgate", "the Cybertruck's part names (tailgate)")
H.setRand(0.99)
T.Create.Motor(v, T.Battery.part(v))
check(v.skin == 0 and v.hsv[1] == 0.1 and v.hsv[3] == 0.5 and v.skinTx == 1 and v.colorTx == 1,
    "a new livery car takes its own paint: skin 0, its h/s/v, both sent")
H.setRand(0.5)
local vanilla = H.vehicle({ script = "Base.CarNormal" })
check(API.liveryOf(v) == d and API.liveryOf(KEY) == d and API.liveryOf("TestLiv_Cybertruck_Mark") == d
    and API.liveryOf(ct) == nil and API.liveryOf(vanilla) == nil,
    "liveryOf: its def (car, full or short script name); nil for the factory car and a vanilla car")
H.removeVehicle(vanilla)
check(API.baseOf(v) == CT and API.baseOf(KEY) == CT and API.baseOf(ct) == CT and API.baseOf("MinidoracatTesla_Cybertruck") == CT
    and API.baseOf("Base.CarNormal") == nil and API.baseOf(nil) == nil, "baseOf: the Cybertruck for both; nil for others")
check(L.hasLiveries(CT) and not L.hasLiveries("Base.MinidoracatTesla_ModelY"), "hasLiveries: the Cybertruck's only")
local n1 = #H.logLines
check(API.addLivery(d) == true and #H.logLines == n1 and specCount() == specs0 + 1,
    "the same def again (queue read twice, a reload): true, nothing new, no log")

H.section("livery: refused")
local function refused(dd, want, label)
    local before, cnt = #H.logLines, specCount()
    local okR, whyR = API.addLivery(dd)
    check(okR == false and whyR == want and specCount() == cnt and logs(before, "refused: " .. want) == 1
        and #H.logLines == before + 1, label .. ": false, " .. want .. ", one log line, no entry (" .. tostring(whyR) .. ")")
end
refused(def("TestLiv_Nope", { base = "MinidoracatTesla_Nope" }), "UNKNOWN_BASE", "unknown base")
refused(def("TestLiv_Y", { base = "MinidoracatTesla_ModelY" }), "UNKNOWN_BASE", "a car with no body template yet")
refused(def("TestLiv_OnLivery", { base = "TestLiv_Cybertruck_Mark" }), "UNKNOWN_BASE", "a livery's livery")
refused(def("TestLiv_Cybertruck_Mark", { name = "Other" }), "DUPLICATE_ID", "an id taken by another pack's livery")
check(T.Specs[KEY].livery == d, "...the first one stays")
refused(def("MinidoracatTesla_ModelY"), "DUPLICATE_ID", "an id of a factory car")
refused(def("TestLiv_New", { api = 2 }), "API_TOO_NEW", "api newer than ours")
refused(def("TestLiv_NoColors", { colors = {} }), "NO_COLORS", "colors empty")
refused(def("TestLiv_NoColors2", { colors = false }), "NO_COLORS", "colors missing")
refused(def("TestLiv_BadColor", { colors = { { h = 0.1, s = 0.2 } } }), "BAD_COLOR", "a colour without v")
refused(def("TestLiv_NoApi", { api = false }), "NO_API", "no api")
refused(def("Bad Id"), "BAD_ID", "an id with a space")
refused("x", "NOT_A_TABLE", "not a table")

H.section("livery: the queue (a pack's Lua before or after ours)")
local savedL = T.Livery
T.Livery = nil -- Livery.lua loading again as on a fresh Lua state
local early = def("TestLiv_Early")
MinidoracatTeslaLiveries = { early, def("TestLiv_EarlyBad", { colors = {} }) }
local n2 = #H.logLines
assert(loadfile(LIVERY))()
local L2 = T.Livery
mine[#mine + 1] = "Base.TestLiv_Early"
check(L2 ~= savedL and T.Specs["Base.TestLiv_Early"] and T.Specs["Base.TestLiv_Early"].livery == early
    and logs(n2, "refused: NO_COLORS") == 1, "queued before Livery.lua loaded: registered when it loads; a bad one refused once")
local late = def("TestLiv_Late")
MinidoracatTeslaLiveries[#MinidoracatTeslaLiveries + 1] = late
mine[#mine + 1] = "Base.TestLiv_Late"
check(T.Specs["Base.TestLiv_Late"] == nil, "queued after it loaded: not yet")
H.fire("OnGameBoot")
check(T.Specs["Base.TestLiv_Late"] and T.Specs["Base.TestLiv_Late"].livery == late, "...registered on OnGameBoot")
local n3 = #H.logLines
H.fire("OnGameBoot")
L2.drain()
check(#H.logLines == n3, "read again: nothing new, the bad one not logged again")
MinidoracatTeslaLiveries = nil
L2.drain()
check(true, "no queue: nothing, no error")
Events.OnGameBoot.Remove(L2.drain)
-- the API's functions go to T.Livery at call time: they follow the reloaded module
check(API.baseOf("TestLiv_Late") == CT, "API follows the reloaded Livery module")
T.Livery = savedL

for _, key in ipairs(mine) do forget(key) end
H.removeVehicle(v)
H.removeVehicle(ct)
check(specCount() == specs0 and not L.hasLiveries(CT), "cleanup: Specs as before")
