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
-- the pack's vehicle script of an id: carModelName `model` (false: a script that names no car; nil: no script)
local stubbed = {}
local function script(id, model, skins)
    stubbed[#stubbed + 1] = "Base." .. id
    H.vehicleScripts["Base." .. id] = model ~= nil and { getCarModelName = function() return model or nil end,
        getSkinCount = function() return skins or 1 end } or nil
end
local function def(id, t)
    local d = { api = 1, id = id, base = "MinidoracatTesla_Cybertruck", uv = 1, name = "Test Mark",
        colors = { { h = 0.1, s = 0.6, v = 0.5 } } }
    for k, v in pairs(t or {}) do d[k] = v end
    if type(d.id) == "string" and type(d.base) == "string" and not T.Specs["Base." .. d.id] and not L.UV["Base." .. d.id] then
        script(d.id, (d.base:gsub("^Base%.", "")), type(d.colors) == "table" and #d.colors or 1) -- as the pack tool writes it
    end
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
local wd = def("TestLiv_Weighted", { colors = { { h = 0.1, s = 0.6, v = 0.5, weight = 3 }, { h = 0.2, s = 0.6, v = 0.5 } } })
check(API.addLivery(wd) == true and T.pickColor(T.Specs["Base.TestLiv_Weighted"].colors) == 1,
    "weights (whole numbers from 1) reach T.pickColor: 3 + 1, the middle draw is the first paint")
forget("Base.TestLiv_Weighted")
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
refused(def("TestLiv_Van", { base = "Base.StepVan" }), "UNKNOWN_BASE", "a vanilla car")
refused(def("TestLiv_OnLivery", { base = "TestLiv_Cybertruck_Mark" }), "UNKNOWN_BASE", "a livery's livery")
for _, t in ipairs({ "SemiTrailer", "SemiTrailerPup", "SemiTrailerContainer" }) do
    refused(def("TestLiv_Box", { base = "MinidoracatTesla_" .. t }), "BAD_ID", "a " .. t .. " livery whose id lacks Trailer")
end
refused(def("TestLiv_TrailerPark_Mark"), "BAD_ID", "a car's id with Trailer in it (the engine would tow it as a trailer)")
refused(def("TestLiv_BurntOrange"), "BAD_ID", "an id with Burnt in it (the engine would take it for a wreck)")
refused(def("TestLiv_SemiTrailer_Smashed", { base = "MinidoracatTesla_SemiTrailer" }), "BAD_ID", "Smashed, a trailer's id too")
refused(def("TestLiv_burnt_look"), "BAD_ID", "burnt in any case (IsoChunk and getRandomVehicleScript lower-case the name)")
refused(def("TestLiv_Heavy", { colors = { { h = 0.1, s = 0.6, v = 0.5, weight = "2" } } }), "BAD_COLOR", "a weight that is no number")
refused(def("TestLiv_Half", { colors = { { h = 0.1, s = 0.6, v = 0.5, weight = 0.5 } } }), "BAD_COLOR", "a weight below 1")
refused(def("TestLiv_Hue1", { colors = { { h = 0.99999999, s = 0.6, v = 0.5 } } }), "BAD_COLOR", "a hue above 0.999 (1 as a float: its whole part is the doors' bits)")
refused(def("TestLiv_Sum", { colors = { { h = 0.1, s = 0.6, v = 0.5, weight = 1073741824 }, { h = 0.2, s = 0.6, v = 0.5, weight = 1073741824 } } }),
    "BAD_COLOR", "weights that add up past ZombRand's 32-bit bound")
do
    local two = def("TestLiv_TwoOne", { colors = { { h = 0.1, s = 0.6, v = 0.5 }, { h = 0.2, s = 0.6, v = 0.5 } } })
    script("TestLiv_TwoOne", "MinidoracatTesla_Cybertruck", 1)
    refused(two, "BAD_COLOR", "two colours for a script with one skin")
end
refused(def("TestLiv_NaN", { colors = { { h = 0 / 0, s = 0.6, v = 0.5 } } }), "BAD_COLOR", "a hue that is no number")
refused(def("TestLiv_Bright", { colors = { { h = 0.1, s = 0.6, v = 1.5 } } }), "BAD_COLOR", "a value above 1")
local ghost = def("TestLiv_Ghost")
script("TestLiv_Ghost", nil)
refused(ghost, "NO_SCRIPT", "an id with no vehicle script (a typo between the Lua and the script)")
local van = def("TestLiv_VanLike")
script("TestLiv_VanLike", false)
refused(van, "NO_SCRIPT", "an id whose script is somebody else's car (no carModelName)")
local other = def("TestLiv_OnModelY")
script("TestLiv_OnModelY", "MinidoracatTesla_ModelY")
refused(other, "NO_SCRIPT", "an id whose script is on another body than its base")
refused(def("TestLiv_Cybertruck_Mark", { name = "Other" }), "DUPLICATE_ID", "an id taken by another pack's livery")
check(T.Specs[KEY].livery == d, "...the first one stays")
refused(def("MinidoracatTesla_ModelY"), "DUPLICATE_ID", "an id of a factory car")
refused(def("MinidoracatTesla_SemiTrailer", { base = "MinidoracatTesla_SemiTrailer" }), "DUPLICATE_ID", "the factory trailer's id")
refused(def("TestLiv_New", { api = 2 }), "API_TOO_NEW", "api newer than ours")
refused(def("TestLiv_NoColors", { colors = {} }), "NO_COLORS", "colors empty")
refused(def("TestLiv_NoColors2", { colors = false }), "NO_COLORS", "colors missing")
refused(def("TestLiv_BadColor", { colors = { { h = 0.1, s = 0.2 } } }), "BAD_COLOR", "a colour without v")
refused(def("TestLiv_NoApi", { api = false }), "NO_API", "no api")
refused(def("Bad Id"), "BAD_ID", "an id with a space")
refused("x", "NOT_A_TABLE", "not a table")

H.section("livery: every car's script is a body template plus its paints; the UV table names them all")
local VEH = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/scripts/vehicles/"
local nUV = 0
for base in pairs(L.UV) do
    nUV = nUV + 1
    local name = base:sub(6)
    local fh = io.open(VEH .. name .. ".txt")
    local txt = fh and fh:read("*a") or ""
    if fh then fh:close() end
    local bodyName = "MinidoracatTesla_Body_" .. name:sub(#"MinidoracatTesla_" + 1)
    local tb = txt:match("\n    template vehicle " .. bodyName .. "%s*(%b{})") or ""
    local vb = (txt:match("\n    vehicle " .. name .. "%s*(%b{})") or ""):gsub("/%*.-%*/", "")
    check(tb ~= "" and not tb:find("\n%s*skin%s*\n") and vb:find("template! = " .. bodyName .. ",", 1, true)
        and vb:find("\n%s*skin%s*\n") and (T.Specs[base] ~= nil) == (L.TRAILERS[base] == nil),
        name .. ": template vehicle " .. bodyName .. " without skins, the car takes it and has the skins")
end
local nSpecs = 0
for key, sp in pairs(T.Specs) do
    if not sp.livery then
        nSpecs = nSpecs + 1
        check(L.UV[key] ~= nil, key .. " has a UV revision (a body a livery can take)")
    end
end
local nTrailers = 0
for key in pairs(L.TRAILERS) do nTrailers = nTrailers + (L.UV[key] == 1 and 1 or 0) end
check(nTrailers == 3 and nUV == nSpecs + nTrailers, "the UV table: every Tesla and the Semi's trailers (" .. nUV .. ")")
check(L.isTrailer("Base.MinidoracatTesla_SemiTrailerPup") and L.isTrailer("Base.MinidoracatTesla_SemiTrailerContainer")
    and not L.isTrailer("Base.MinidoracatTesla_Semi")
    and not L.isTrailer("Base.Trailer"), "isTrailer: the Semi's own trailers only")

H.section("livery: a UV revision other than the car's is a warning, the livery still registers")
local nU = #H.logLines
check(API.addLivery(def("TestLiv_OldUv", { base = "MinidoracatTesla_ModelY", uv = 0 })) == true
    and T.Specs["Base.TestLiv_OldUv"].model == "ModelY" and logs(nU, "made for UV 0 of its car, now 2") == 1
    and #H.logLines == nU + 2, "uv 0 on a car at 2: registered (a Model Y), one warning besides its line")
mine[#mine + 1] = "Base.TestLiv_OldUv"
nU = #H.logLines
check(API.addLivery(def("TestLiv_NoUv", { uv = false })) == true and logs(nU, "made for UV false") == 1, "no uv: the warning too")
mine[#mine + 1] = "Base.TestLiv_NoUv"

H.section("livery: the trailer's (no Tesla: no spec, only its base)")
local TR = "Base.MinidoracatTesla_SemiTrailer"
local nT, cntT = #H.logLines, specCount()
local td = def("TestLiv_SemiTrailer_Snack", { base = "MinidoracatTesla_SemiTrailer", colors = false })
check(API.addLivery(td) == true and specCount() == cntT and T.Specs["Base.TestLiv_SemiTrailer_Snack"] == nil
    and logs(nT, "livery Base.TestLiv_SemiTrailer_Snack on " .. TR) == 1 and #H.logLines == nT + 1,
    "registered without colors: no Specs entry (the trailer is no Tesla), one log line")
mine[#mine + 1] = "Base.TestLiv_SemiTrailer_Snack"
local tv = H.vehicle({ script = "Base.TestLiv_SemiTrailer_Snack" })
check(not T.isTesla(tv) and API.liveryOf(tv) == td and API.baseOf(tv) == TR and API.baseOf(TR) == TR,
    "a livery trailer: no Tesla, liveryOf its def, baseOf the trailer (the factory trailer's too)")
H.removeVehicle(tv)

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
-- the API's functions go to T.Livery at call time: they follow the reloaded module (which registered Early itself)
check(API.baseOf("TestLiv_Early") == CT and API.liveryOf("TestLiv_Early") == early, "API follows the reloaded Livery module")
T.Livery = savedL

H.section("livery: the light bar part (T2) a pack takes with template = MinidoracatTesla_Lightbar_Cybertruck/part/lightbar")
local function readAll(path)
    local fh = io.open(path)
    if not fh then return nil end
    local s = fh:read("*a")
    fh:close()
    return s
end
local MEDIA = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/"
local lbTxt = readAll(MEDIA .. "scripts/vehicles/MinidoracatTesla_Lightbar.txt") or ""
local lbTpl = lbTxt:match("\n    template vehicle MinidoracatTesla_Lightbar_Cybertruck%s*(%b{})") or ""
local lbPart = lbTpl:match("\n        part lightbar%s*(%b{})") or ""
local lbBare = lbPart:gsub("/%*.-%*/", "")
check(lbPart ~= "" and select(2, lbTpl:gsub("\n        part ", "")) == 1 and not lbBare:find("itemType", 1, true)
    and not lbBare:find("category", 1, true) and lbBare:find("setAllModelsVisible = false,", 1, true)
    and lbBare:find("init = MinidoracatTesla.Init.Lightbar,", 1, true) and not lbTpl:find("\n%s*physics")
    and not lbTpl:find("\n%s*lightbar%s*\n"), "the template: one part, id lightbar, no item (nothing to uninstall), "
    .. "vanilla's Other category, its model shown by the init; no physics, no lightbar block (the pack's own)")
local lbFile = lbBare:match("model Default%s*{%s*file = ([%w_]+),")
local lbOff = lbBare:match("offset = ([%d%.%- ]+),")
local models = readAll(MEDIA .. "scripts/models/MinidoracatTesla_vehicles.txt") or ""
local lbModel = lbFile and models:match("\n    model " .. lbFile .. "%s*(%b{})") or ""
check(lbFile == "MinidoracatTesla_Lightbar" and lbOff == "0.0000 0.3466 0.2418"
    and lbModel:find("mesh = vehicles/MinidoracatTesla_Lightbar,", 1, true)
    and lbModel:find("shader = MinidoracatTesla_vehicle,", 1, true) and lbModel:find("static = true,", 1, true)
    and not lbModel:find("texture", 1, true) and readAll(MEDIA .. "models_X/vehicles/MinidoracatTesla_Lightbar.fbx") ~= nil,
    "its model: the vehicle shader (the engine's light bar slots), no texture of its own, the FBX shipped, the "
    .. "Cybertruck mount (skf/lightbar.py) " .. tostring(lbOff))
local frag = readAll(MEDIA .. "shaders/MinidoracatTesla_vehicle.frag") or ""
check(frag:find("const float LB_U = 64.0;", 1, true) and frag:find("if (texCoords1.x < 0.5 - LB_U)", 1, true)
    and frag:find("TextureLightsEnables2[2][0] : TextureLightsEnables2[1][3]", 1, true)
    and frag:find("lightsEn2[2][0] = 0.0;", 1, true) and frag:find("lightsEn2[1][3] = 0.0;", 1, true)
    and frag:find("dommat4(texen2, lightsEn2)", 1, true) and not frag:find("dommat4(texen2, TextureLightsEnables2)", 1, true)
    and frag:find("noDamage = 1.0 - texen2[2][0]", 1, true),
    "the frag: the bar's lenses read slots 2 (L) / 13 (R); the body's lamps never take those slots (colZone25 is the "
    .. "roof glass); the roof glass branch untouched")
-- model Raised (the bar or sign lifted onto the Outer kit's roof basket, Upgrades.lua A.sync): on the cars whose kit
-- has one where the part stands (the Cybercab: on its roof rack), the same file, x and z as Default, higher; none elsewhere
local BASKET = { Model3 = true, ModelY = true, ModelYL = true, ModelS = true, Cybercab = true }
local function raisedOk(bare, file, want)
    local function mount(id)
        return { bare:match("model " .. id .. "%s*{%s*file = " .. file .. ",%s*offset = ([%d%.%-]+) ([%d%.%-]+) ([%d%.%-]+),") }
    end
    local d, r = mount("Default"), mount("Raised")
    if not want then return #d == 3 and not bare:find("model Raised", 1, true) end
    return #d == 3 and #r == 3 and r[1] == d[1] and r[3] == d[3] and tonumber(r[2]) > tonumber(d[2])
end
-- one template per car that takes the bar, each the same part with its own mount; the pack tool offers the bar for
-- exactly these (scripts/livery/packgen.js LIGHTBAR_CARS, keys = lower-case car names with _ after "model")
local lbCars, lbBad = {}, {}
for car, tpl in lbTxt:gmatch("\n    template vehicle MinidoracatTesla_Lightbar_([%w]+)%s*(%b{})") do
    local bare = tpl:gsub("/%*.-%*/", "")
    lbCars[#lbCars + 1] = (car:lower():gsub("^model", "model_"))
    if not (L.UV["Base.MinidoracatTesla_" .. car] and T.Specs["Base.MinidoracatTesla_" .. car]
        and select(2, bare:gsub("\n        part ", "")) == 1 and bare:find("\n        part lightbar%s")
        and raisedOk(bare, "MinidoracatTesla_Lightbar", BASKET[car])
        and bare:find("setAllModelsVisible = false,", 1, true) and bare:find("init = MinidoracatTesla.Init.Lightbar,", 1, true)
        and not bare:find("itemType", 1, true)) then lbBad[#lbBad + 1] = car end
end
table.sort(lbCars)
local toolCars = {}
for c in ((readAll("scripts/livery/packgen.js") or ""):match("const LIGHTBAR_CARS = %[(.-)%]") or ""):gmatch('"([%w_]+)"') do
    toolCars[#toolCars + 1] = c
end
table.sort(toolCars)
check(#lbCars == 8 and #lbBad == 0, "eight cars take the bar, each template the same one part on a Tesla's body, a "
    .. "model Raised on Model 3 / Y / YL / S / Cybercab (" .. table.concat(lbCars, ",") .. "; bad: " .. table.concat(lbBad, ",") .. ")")
check(table.concat(toolCars, ",") == table.concat(lbCars, ","), "the pack tool offers the bar for the same cars (" .. table.concat(toolCars, ",") .. ")")
-- the same bar with both lenses red / blue (MinidoracatTesla_LightbarColors.txt; packgen.js LIGHTBAR_COLORS): for each
-- car above, a template taking that car's red / blue part (its mounts, init) and swapping only the model file; Raised
-- exactly where the car has one
local lbCarSet = {}
for _, c in ipairs(lbCars) do lbCarSet[c] = true end
local colTxt = (readAll(MEDIA .. "scripts/vehicles/MinidoracatTesla_LightbarColors.txt") or ""):gsub("/%*.-%*/", "")
local colBad, colN = {}, 0
for _, col in ipairs({ "Red", "Blue" }) do
    local file = "MinidoracatTesla_Lightbar" .. col
    local ms = models:match("\n    model " .. file .. "%s*(%b{})") or ""
    if not (ms:find("mesh = vehicles/" .. file .. ",", 1, true) and ms:find("shader = MinidoracatTesla_vehicle,", 1, true)
        and ms:find("static = true,", 1, true) and not ms:find("texture", 1, true)
        and readAll(MEDIA .. "models_X/vehicles/" .. file .. ".fbx") ~= nil) then colBad[#colBad + 1] = file end
    for car, tpl in colTxt:gmatch("\n    template vehicle MinidoracatTesla_Lightbar" .. col .. "_([%w]+)%s*(%b{})") do
        colN = colN + 1
        local d = tpl:match("model Default%s*{%s*file = ([%w_]+),%s*}")
        local r = tpl:match("model Raised%s*{%s*file = ([%w_]+),%s*}")
        if not (lbCarSet[(car:lower():gsub("^model", "model_"))]
            and tpl:find("\n        template = MinidoracatTesla_Lightbar_" .. car .. "/part/lightbar,", 1, true)
            and select(2, tpl:gsub("\n        part ", "")) == 1 and tpl:find("\n        part lightbar%s")
            and d == file and (BASKET[car] and r == file or not BASKET[car] and r == nil)
            and not tpl:find("offset", 1, true) and not tpl:find("lua", 1, true)) then
            colBad[#colBad + 1] = col .. "_" .. car
        end
    end
end
check(colN == 2 * #lbCars and #colBad == 0, "red / red and blue / blue: a template per bar car (" .. colN .. ") on its "
    .. "red / blue part, only the model file swapped, Raised where the car has one; their model scripts and FBX (bad: "
    .. table.concat(colBad, ",") .. ")")

H.section("livery: the push bar (TeslaPushBar) and taxi sign (TeslaTaxiSign) parts a pack takes with template = .../part/<id>")
-- the pack tool's car list for a part (packgen.js const <name> = [...]), sorted
local function toolList(name)
    local out = {}
    for c in ((readAll("scripts/livery/packgen.js") or ""):match("const " .. name .. " = %[(.-)%]") or ""):gmatch('"([%w_]+)"') do
        out[#out + 1] = c
    end
    table.sort(out)
    return table.concat(out, ",")
end
-- every template in a file: one part `id`, nodisplay, no item (nothing to fit), its model shown by `init`; no physics
-- and no lightbar block; its model script and FBX as `model` says -> sorted car keys, bad cars
local function partTemplates(file, prefix, id, init, model)
    local txt = readAll(MEDIA .. "scripts/vehicles/" .. file) or ""
    local cars, bad = {}, {}
    for car, tpl in txt:gmatch("\n    template vehicle " .. prefix .. "([%w]+)%s*(%b{})") do
        local bare = tpl:gsub("/%*.-%*/", "")
        cars[#cars + 1] = (car:lower():gsub("^model", "model_"))
        local mid, mfile = bare:match("\n            model ([%w_]+)%s*{%s*file = ([%w_]+),")
        local ms = mfile and models:match("\n    model " .. mfile .. "%s*(%b{})") or ""
        if not (T.Specs["Base.MinidoracatTesla_" .. car] and select(2, bare:gsub("\n        part ", "")) == 1
            and bare:find("\n        part " .. id .. "%s") and bare:find("category = nodisplay,", 1, true)
            and bare:find("setAllModelsVisible = false,", 1, true) and bare:find("init = " .. init .. ",", 1, true)
            and not bare:find("itemType", 1, true) and not bare:find("\n%s*physics") and not bare:find("\n%s*lightbar%s*\n")
            and model(car, mid, mfile, bare, ms) and readAll(MEDIA .. "models_X/vehicles/" .. tostring(mfile) .. ".fbx") ~= nil) then
            bad[#bad + 1] = car
        end
    end
    table.sort(cars)
    return table.concat(cars, ","), table.concat(bad, ",")
end
local pbCars, pbBad = partTemplates("MinidoracatTesla_PushBar.txt", "MinidoracatTesla_PushBar_", "TeslaPushBar",
    "MinidoracatTesla.Init.PushBar", function(car, mid, mfile, bare, ms)
        return mid == "PushBar" and mfile == "MinidoracatTesla_" .. car .. "_PushBar" and not bare:find("offset", 1, true)
            and ms:find("mesh = vehicles/" .. mfile .. ",", 1, true) and ms:find("shader = vehiclewheel,", 1, true)
            and ms:find("texture = Vehicles/MinidoracatTesla_Armor,", 1, true)
    end)
check(pbCars == "cybertruck,model_3,model_x,model_y" and pbBad == "", "push bar: Cybertruck, Model 3 / Y / X, each one "
    .. "nodisplay part, model PushBar in the car's frame on the kits' palette (" .. pbCars .. "; bad: " .. pbBad .. ")")
check(toolList("PUSHBAR_CARS") == pbCars, "the pack tool offers the push bar for the same cars (" .. toolList("PUSHBAR_CARS") .. ")")
local txCars, txBad = partTemplates("MinidoracatTesla_TaxiSign.txt", "MinidoracatTesla_TaxiSign_", "TeslaTaxiSign",
    "MinidoracatTesla.Init.TaxiSign", function(_, mid, mfile, bare, ms)
        return mid == "Default" and mfile == "MinidoracatTesla_TaxiSign" and raisedOk(bare, mfile, true)
            and ms:find("mesh = vehicles/MinidoracatTesla_TaxiSign,", 1, true)
            and ms:find("shader = MinidoracatTesla_vehicle,", 1, true) and not ms:find("texture", 1, true)
    end)
check(txCars == "model_3" and txBad == "", "taxi sign: Model 3, one nodisplay part, model Default on the light bar's "
    .. "palette (the vehicle shader), a roof mount (" .. txCars .. "; bad: " .. txBad .. ")")
check(toolList("TAXISIGN_CARS") == txCars, "the pack tool offers the taxi sign for the same cars (" .. toolList("TAXISIGN_CARS") .. ")")
local iSign, iLens = frag:find("if (cell == LB_SIGN)", 1, true), frag:find("if (cell < LB_LENS0)", 1, true)
check(frag:find("const int LB_SIGN = 16;", 1, true) and iSign and iLens and iSign < iLens
    and frag:find("max(TextureLightsEnables2[0][1], TextureLightsEnables2[0][2])", 1, true),
    "the frag: the sign's face (cell 16) reads the headlight slots 4 / 8, ahead of the lens branch (LB_LIT has 4 colours)")
local iLamp = frag:find("if (cell > LB_SIGN)", 1, true)
check(API.SHADER_API == 1 and frag:find("const int LB_LAMP = 17;", 1, true)
    and iSign and iLamp and iLens and iSign < iLamp and iLamp < iLens
    and frag:find("LB_CELL[cell < 3 ? cell : 2]", 1, true),
    "the frag and API: SHADER_API 1, lamp face (cell 17, 18+ fallback) between LB_SIGN and LB_LENS0, low cells clamped to LB_CELL")

H.section("livery: the E2E fixture's Patrol (T2), Unit (T3) and Cruiser (T4) register, their script layout")
-- the family E2E fixture (testmods/TeslaLiveryT1) when the family repo sits beside this one; else the same defs here
local FIX = "../pz-family-docs/e2e/MinidoracatTeslaFor42/testmods/TeslaLiveryT1/42/media/"
local fixLua = readAll(FIX .. "lua/shared/TeslaLiveryT1.lua")
local fixTxt = readAll(FIX .. "scripts/vehicles/TeslaLiveryT1.txt")
local savedQ = MinidoracatTeslaLiveries
MinidoracatTeslaLiveries = nil
script("TeslaLivT1_Cybertruck_Mark", "MinidoracatTesla_Cybertruck")
script("TeslaLivT1_Cybertruck_Patrol", "MinidoracatTesla_Cybertruck")
script("TeslaLivT1_Cybertruck_Unit", "MinidoracatTesla_Cybertruck")
script("TeslaLivT1_Model3_Cruiser", "MinidoracatTesla_Model3")
-- T5 (the third batch, phase=batch3): the red / red and blue / blue bars, the pack's own part; T6 (phase=lamp): its lamp face
local T5 = { TeslaLivT1_Model3_Red = "MinidoracatTesla_Model3", TeslaLivT1_ModelX_Blue = "MinidoracatTesla_ModelX",
    TeslaLivT1_Cybertruck_Own = "MinidoracatTesla_Cybertruck", TeslaLivT1_Cybertruck_OwnRaw = "MinidoracatTesla_Cybertruck",
    TeslaLivT1_Cybertruck_Lamp = "MinidoracatTesla_Cybertruck" }
for id, base in pairs(T5) do script(id, base) end
if fixLua then
    assert(load(fixLua, "TeslaLiveryT1.lua"))()
else
    MinidoracatTeslaLiveries = { def("TeslaLivT1_Cybertruck_Mark", { name = "T1 Mark" }),
        def("TeslaLivT1_Cybertruck_Patrol", { name = "T2 Patrol", colors = { { h = 0.667, s = 0.529, v = 0.183 } } }),
        def("TeslaLivT1_Cybertruck_Unit", { name = "T3 Unit", colors = { { h = 0.667, s = 0.529, v = 0.183 } } }),
        def("TeslaLivT1_Model3_Cruiser", { name = "T4 Cruiser", base = "MinidoracatTesla_Model3" }) }
end
-- the fixture's later batches (T7 yield, T8 Semi and trailer): their scripts as the pack tool writes them
for _, d in ipairs(MinidoracatTeslaLiveries) do
    if not H.vehicleScripts["Base." .. d.id] then
        script(d.id, d.base)
        mine[#mine + 1] = "Base." .. d.id
    end
end
check(true, fixLua and "(the family fixture's own Lua and script read)" or "(no family fixture beside the repo: its four defs inline)")
local q = MinidoracatTeslaLiveries
local nF, cntF = #H.logLines, specCount()
L.drain()
local PATROL, MARK, UNIT = "Base.TeslaLivT1_Cybertruck_Patrol", "Base.TeslaLivT1_Cybertruck_Mark", "Base.TeslaLivT1_Cybertruck_Unit"
local CRUISER, M3 = "Base.TeslaLivT1_Model3_Cruiser", "Base.MinidoracatTesla_Model3"
mine[#mine + 1] = PATROL
mine[#mine + 1] = MARK
mine[#mine + 1] = UNIT
mine[#mine + 1] = CRUISER
local t5ok = true
if fixLua then
    for id, base in pairs(T5) do
        mine[#mine + 1] = "Base." .. id
        local s = T.Specs["Base." .. id]
        t5ok = t5ok and s ~= nil and s.base == "Base." .. base and logs(nF, "livery Base." .. id .. " on Base." .. base) == 1
    end
end
local sp = T.Specs[PATROL]
local nTrailer = 0 -- trailer liveries go to L.byId only, no spec (not a Tesla)
for _, d in ipairs(type(q) == "table" and q or {}) do
    if L.TRAILERS["Base." .. d.base] then nTrailer = nTrailer + 1 end
end
check(type(q) == "table" and #q >= 4 and sp and sp.livery == q[2] and sp.base == CT and sp.model == "Cybertruck"
    and T.Specs[MARK] and T.Specs[UNIT] and T.Specs[UNIT].livery == q[3] and specCount() == cntF + #q - nTrailer
    and T.Specs[CRUISER] and T.Specs[CRUISER].livery == q[4] and T.Specs[CRUISER].base == M3
    and logs(nF, "livery " .. PATROL .. " on " .. CT) == 1 and logs(nF, "livery " .. UNIT .. " on " .. CT) == 1
    and logs(nF, "livery " .. CRUISER .. " on " .. M3) == 1 and t5ok,
    "the fixture's queue: Mark, Patrol and Unit on the Cybertruck, Cruiser on the Model 3 (and T5's Red, Blue, Own, "
        .. "OwnRaw, T6's Lamp on theirs), one line each")
check(sp and #sp.colors == 1 and sp.colors[1].name == "T2 Patrol" and sp.colors[1].h == 0.667 and sp.colors[1].v == 0.183,
    "Patrol: its paint (bake.js's damage tint) under its own name")
local pv = H.vehicle({ script = PATROL, pack = "Base.MinidoracatTesla_CybertruckBattery", kwh = 61.5 })
check(T.isTesla(pv) and API.liveryOf(pv) == q[2] and API.baseOf(pv) == CT, "a Patrol car is a Cybertruck (spec, liveryOf, baseOf)")
H.removeVehicle(pv)
if fixTxt then
    local blk = fixTxt:gsub("/%*.-%*/", ""):match("\n%s*vehicle TeslaLivT1_Cybertruck_Patrol%s*(%b{})") or ""
    local iBody = blk:find("template! = MinidoracatTesla_Body_Cybertruck,", 1, true)
    local iBar = blk:find("template = MinidoracatTesla_Lightbar_Cybertruck/part/lightbar,", 1, true)
    local bar = blk:match("\n%s*lightbar%s*(%b{})") or ""
    check(iBody and iBar and iBody < iBar and blk:find("carModelName = MinidoracatTesla_Cybertruck,", 1, true)
        and bar:find("soundSiren = VehicleSiren,", 1, true) and bar:find("leftCol = 1;0;0,", 1, true)
        and bar:find("rightCol = 0;0;1,", 1, true) and blk:find("texture = Vehicles/TeslaLivT1_Cybertruck_Patrol,", 1, true),
        "the fixture script: template! first, then only the light bar part (it goes last), lightbar red / blue, its skin")
    local mk = fixTxt:gsub("/%*.-%*/", ""):match("\n%s*vehicle TeslaLivT1_Cybertruck_Mark%s*(%b{})") or ""
    check(mk ~= "" and not mk:find("lightbar", 1, true) and not mk:find("PushBar", 1, true),
        "the fixture's Mark stays without a light bar or push bar (the control)")
    local un = fixTxt:gsub("/%*.-%*/", ""):match("\n%s*vehicle TeslaLivT1_Cybertruck_Unit%s*(%b{})") or ""
    local uBody = un:find("template! = MinidoracatTesla_Body_Cybertruck,", 1, true)
    local uBar = un:find("template = MinidoracatTesla_PushBar_Cybertruck/part/TeslaPushBar,", 1, true)
    check(uBody and uBar and uBody < uBar and un:find("carModelName = MinidoracatTesla_Cybertruck,", 1, true)
        and not un:find("lightbar", 1, true) and un:find("texture = Vehicles/TeslaLivT1_Cybertruck_Patrol,", 1, true),
        "the fixture's Unit: template! first, then the push bar part (it goes last), the Patrol's skin")
    -- the Cruiser as bake.js writes it: light bar template and block, then the push bar template, then the skin
    local cr = fixTxt:gsub("/%*.-%*/", ""):match("\n%s*vehicle TeslaLivT1_Model3_Cruiser%s*(%b{})") or ""
    local last, inOrder = 0, true
    for _, s in ipairs({ "template! = MinidoracatTesla_Body_Model3,", "carModelName = MinidoracatTesla_Model3,",
        "template = MinidoracatTesla_Lightbar_Model3/part/lightbar,", "rightCol = 0;0;1,",
        "template = MinidoracatTesla_PushBar_Model3/part/TeslaPushBar,", "texture = Vehicles/MinidoracatTesla_Model3_StealthGrey," }) do
        local k = inOrder and cr:find(s, last + 1, true) or nil
        inOrder, last = k ~= nil, k or last
    end
    check(inOrder and not cr:find("TaxiSign", 1, true),
        "the fixture's Cruiser: in bake.js order (body, light bar and its block, push bar, the factory skin), no taxi sign")
end
-- refused as before: a Patrol-style def missing a field
local function refusedP(field, want)
    local dd = def("TestLiv_Patrol_No_" .. field)
    dd[field] = nil
    local before, cnt = #H.logLines, specCount()
    local okR, whyR = API.addLivery(dd)
    check(okR == false and whyR == want and specCount() == cnt and logs(before, "refused: " .. want) == 1,
        "Patrol-style def without " .. field .. ": " .. want .. " (" .. tostring(whyR) .. ")")
end
refusedP("colors", "NO_COLORS")
refusedP("base", "UNKNOWN_BASE")
refusedP("api", "NO_API")
refusedP("id", "BAD_ID")
MinidoracatTeslaLiveries = savedQ

for _, key in ipairs(mine) do forget(key) end
for _, key in ipairs(stubbed) do H.vehicleScripts[key] = nil end
H.removeVehicle(v)
H.removeVehicle(ct)
check(specCount() == specs0 and next(L.byId) == nil, "cleanup: Specs and the registry as before")
