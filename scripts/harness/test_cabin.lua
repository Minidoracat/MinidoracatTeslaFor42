-- Model Y 3-D cabin and see-through glass (scripts/blender/skf/convert.py + cabin.py, models.md): the body mesh
-- carries the cabin, each door / the tailgate its window, and the Glass model (part CabinGlass, drawn after every other
-- part model) every window: the body's and a closed copy of each door's; MinidoracatTesla_vehicle draws paint,
-- glass and cabin by UV1 class. Every door/lid anim keeps its script rate (T.DOOR_RATE or Specs doorRate), every seat shows its passenger.
local check = H.check
local media = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/"

local function read(p)
    local f = io.open(media .. p, "rb")
    if not f then return nil end
    local t = f:read("*a")
    f:close()
    return t
end

H.section("cabin and glass")
local veh = read("scripts/vehicles/MinidoracatTesla_ModelY.txt")
local geo = veh:sub((veh:find("---- geometry", 1, true))) -- the generated part (convert.py)
local tpl = read("scripts/vehicles/MinidoracatTesla_template.txt")
local models = read("scripts/models/MinidoracatTesla_vehicles.txt")

-- every Tesla model but the wheels (<car>_Wheel, and <car>_WheelRear for a car with its own rear tyres, TIRE_AXLES, or
-- <car>_WheelAxle for one whose rear tyres are whole axles, PHYS axle), the Viewpoint detail and the armour kit and
-- the livery push bar and the rack (<car>_Armor, skf/armor.py; <car>_PushBar, skf/pushbar.py; _RoofRack..., _HitchRack,
-- skf/roofrack.py: the kits' palette on vehiclewheel) on the merged shader;
-- the cabin glass model, no cabin / window models. The frunk lid only on a car with a frunk (T.hasFrunk: the
-- Cybercab's hood is no model), the rear lid only on one with a trunk (Specs trunk ~= false: the Semi has none)
local semi = read("scripts/vehicles/MinidoracatTesla_Semi.txt")
local cars = { "MinidoracatTesla_ModelY", "MinidoracatTesla_Model3", "MinidoracatTesla_ModelS", "MinidoracatTesla_ModelX",
    "MinidoracatTesla_ModelYL", "MinidoracatTesla_Cybercab", "MinidoracatTesla_Semi" }
for _, car in ipairs(cars) do
    local shaders, names, wheels, armor = {}, {}, 0, 0
    for name, block in models:gmatch("model ([%w_]+)%s*(%b{})") do
        -- the car itself or car_<part> only: "MinidoracatTesla_ModelY" must not take the Model Y L's models
        if name == car or name:sub(1, #car + 1) == car .. "_" then
            names[#names + 1] = name
            if name == car .. "_Wheel" or name == car .. "_WheelRear" or name == car .. "_WheelAxle" then
                wheels = wheels + 1
            elseif name == car .. "_Armor" or name == car .. "_PushBar" or name:find("^_RoofRack", #car + 1)
                or name == car .. "_HitchRack" then
                armor = armor + 1
                check(block:find("shader = vehiclewheel,", 1, true) ~= nil, name .. ": on vehiclewheel")
            elseif name ~= car .. "_Detail" then
                shaders[#shaders + 1] = name .. "=" .. tostring(block:match("shader = ([%w_]+),"))
            end
        end
    end
    local wrong = {}
    for _, s in ipairs(shaders) do
        if not s:find("=MinidoracatTesla_vehicle$") then wrong[#wrong + 1] = s end
    end
    local nd = #(H.carDoors(car:match("_(%w+)$")) or {})   -- side doors by the car's template (4; a two-seater 2)
    local spec = MinidoracatTesla.Specs["Base." .. car]
    local lid, rear = MinidoracatTesla.hasFrunk(spec) and 1 or 0, (spec == nil or spec.trunk ~= false) and 1 or 0
    check(nd > 0 and #shaders == 2 + rear + lid + nd and #wrong == 0, car .. ": body, glass, " .. nd .. " doors"
        .. (rear == 1 and ", rear lid" or "") .. (lid == 1 and ", frunk lid" or "") .. " on MinidoracatTesla_vehicle (off: "
        .. table.concat(wrong, ",") .. ")")
    check(#names == 3 + rear + lid + nd + wheels + armor and wheels >= 1, car .. ": " .. (3 + rear + lid + nd) .. " models and its "
        .. "wheel(s), the cabin glass and the Viewpoint detail but no cabin / window models (" .. table.concat(names, ",") .. ")")
    check(read("models_X/vehicles/" .. car .. "_Cabin.fbx") == nil and read("models_X/vehicles/" .. car .. "_Glass.fbx") ~= nil
        and read("textures/Vehicles/" .. car .. "_cabin.png") == nil, car .. ": the glass FBX, no cabin FBX or cabin palette")
    local block = models:match("model " .. car .. "_Glass%s*(%b{})") or ""
    check(block:find("static = true,", 1, true) and block:find("mesh = vehicles/" .. car .. "_Glass,", 1, true) ~= nil,
        car .. ": the glass model is static, its own FBX")
end
-- the Roadster Rocket's model list is its own: the rear wing (TeslaWing) a moving model on the merged shader like a
-- door, the three thruster plumes on MinidoracatTesla_jet (ThrusterFx.lua), which the loop above does not count
local r2m = {}
for name, block in models:gmatch("model (MinidoracatTesla_Roadster2[%w_]*)%s*(%b{})") do
    r2m[#r2m + 1] = name:sub(#"MinidoracatTesla_Roadster2" + 1) .. "=" .. tostring(block:match("shader = ([%w_]+),"))
end
table.sort(r2m)
check(table.concat(r2m, ",") == "=MinidoracatTesla_vehicle,_Armor=vehiclewheel,_Detail=MinidoracatTesla_viewpoint,"
    .. "_DoorFrontLeft=MinidoracatTesla_vehicle,_DoorFrontRight=MinidoracatTesla_vehicle,_Glass=MinidoracatTesla_vehicle,"
    .. "_JetLift=MinidoracatTesla_jet,_JetRear=MinidoracatTesla_jet,_JetSide=MinidoracatTesla_jet,"
    .. "_RoofRackPod=vehiclewheel,_TeslaWing=MinidoracatTesla_vehicle,_TrunkDoor=MinidoracatTesla_vehicle,_Wheel=vehiclewheel,_WheelRear=vehiclewheel"
    and read("models_X/vehicles/MinidoracatTesla_Roadster2_Cabin.fbx") == nil
    and read("textures/Vehicles/MinidoracatTesla_Roadster2_cabin.png") == nil,
    "Roadster Rocket: body, glass, 2 doors, trunk lid, wing on MinidoracatTesla_vehicle, 3 plumes on MinidoracatTesla_jet, "
    .. "wheels, detail, armour, roof box; no cabin FBX or palette (" .. table.concat(r2m, ",") .. ")")
local r2glass = models:match("model MinidoracatTesla_Roadster2_Glass%s*(%b{})") or ""
check(r2glass:find("static = true,", 1, true) and r2glass:find("mesh = vehicles/MinidoracatTesla_Roadster2_Glass,", 1, true)
    and read("models_X/vehicles/MinidoracatTesla_Roadster2_Glass.fbx") ~= nil, "Roadster Rocket: the glass model is static, its own FBX")
-- the Cybertruck's model list is its own (test_truck); its cabin glass is the same kind
local ctGlass = models:match("model MinidoracatTesla_Cybertruck_Glass%s*(%b{})") or ""
check(ctGlass:find("static = true,", 1, true) and ctGlass:find("mesh = vehicles/MinidoracatTesla_Cybertruck_Glass,", 1, true)
    and read("models_X/vehicles/MinidoracatTesla_Cybertruck_Glass.fbx") ~= nil, "Cybertruck: the glass model is static, its own FBX")
local m3 = read("scripts/vehicles/MinidoracatTesla_Model3.txt")
local ms = read("scripts/vehicles/MinidoracatTesla_ModelS.txt")
local mx = read("scripts/vehicles/MinidoracatTesla_ModelX.txt")
local ct = read("scripts/vehicles/MinidoracatTesla_Cybertruck.txt")
local yl = read("scripts/vehicles/MinidoracatTesla_ModelYL.txt")
local rd = read("scripts/vehicles/MinidoracatTesla_Roadster.txt")
local cc = read("scripts/vehicles/MinidoracatTesla_Cybercab.txt")
local r2 = read("scripts/vehicles/MinidoracatTesla_Roadster2.txt")
local geos = { ModelY = geo, Model3 = m3:sub((m3:find("---- geometry", 1, true))),
    ModelS = ms:sub((ms:find("---- geometry", 1, true))),
    ModelX = mx:sub((mx:find("---- geometry", 1, true))),
    Cybertruck = ct:sub((ct:find("---- geometry", 1, true))),
    ModelYL = yl:sub((yl:find("---- geometry (TeslaModelYL)", 1, true))),
    Roadster = rd:sub((rd:find("---- geometry", 1, true))),
    Cybercab = cc:sub((cc:find("---- geometry", 1, true))),
    Semi = semi:sub((semi:find("---- geometry", 1, true))),
    Roadster2 = r2:sub((r2:find("---- geometry (TeslaRoadster2)", 1, true))) }
for car, g in pairs(geos) do
    check(g:find("part GloveBox", 1, true) == nil and g:find("part Window", 1, true) == nil
        and g:find("part WindshieldRear", 1, true) == nil, car .. ": no models on GloveBox, Window* or WindshieldRear")
    local cg = g:match("part CabinGlass%s*(%b{})") or ""
    check(cg:find("model Glass", 1, true) and cg:find("file = MinidoracatTesla_" .. car .. "_Glass,", 1, true) ~= nil,
        car .. ": part CabinGlass shows the car's glass model")
    -- the cabin detail under Viewpoint (ViewpointCabin.lua): Viewpoint draws it with its texture (a part model whose
    -- shader is not a vehicle shader), the game's shader draws nothing, so the isometric view does not change. The
    -- shared detail texture; the Cybercab its own (cars/cybercab.py DETAIL_TEX: the shared cells and its reds)
    local tex = car == "Cybercab" and "MinidoracatTesla_Cybercab_Detail" or "MinidoracatTesla_Detail"
    local cd = g:match("part CabinDetail%s*(%b{})") or ""
    local m = models:match("model MinidoracatTesla_" .. car .. "_Detail%s*(%b{})") or ""
    check(cd:find("model Detail", 1, true) and cd:find("file = MinidoracatTesla_" .. car .. "_Detail,", 1, true)
        and m:find("shader = MinidoracatTesla_viewpoint,", 1, true) and m:find("static = true,", 1, true)
        and m:find("texture = Vehicles/" .. tex .. ",", 1, true)
        and m:find("mesh = vehicles/MinidoracatTesla_" .. car .. "_Detail,", 1, true)
        and read("models_X/vehicles/MinidoracatTesla_" .. car .. "_Detail.fbx") ~= nil
        and read("textures/Vehicles/" .. tex .. ".png") ~= nil,
        car .. ": part CabinDetail shows its own static FBX on MinidoracatTesla_viewpoint with its detail texture")
end
-- the cabin glass part: no item, so the engine must not tie its model to one (setAllModelsVisible, VehiclePart.java:
-- 148-155); its init shows the model once every part has its item (Liftgate.lua). The detail part: the same, shown by
-- ViewpointCabin.lua alone
local cgt = tpl:match("part CabinGlass%s*(%b{})") or ""
check(cgt:find("setAllModelsVisible = false,", 1, true) and cgt:find("category = nodisplay,", 1, true)
    and cgt:find("init = MinidoracatTesla.Init.CabinGlass,", 1, true) ~= nil,
    "template part CabinGlass: nodisplay, setAllModelsVisible false, init MinidoracatTesla.Init.CabinGlass")
local cdt = tpl:match("part CabinDetail%s*(%b{})") or ""
check(cdt:find("setAllModelsVisible = false,", 1, true) and cdt:find("category = nodisplay,", 1, true)
    and not cdt:find("init", 1, true), "template part CabinDetail: nodisplay, setAllModelsVisible false, no init")

-- rear lid rules: the hatchback's rear glass rides in its liftgate, the sedan's in the body. Per car script (TeslaLogic,
-- above the geometry mark); part tables merge with the template's (VehicleScript.java:973-981).
local function rules(text, part)
    local s = ""
    for block in text:sub(1, (text:find("---- geometry", 1, true))):gmatch("part " .. part .. "%s*(%b{})") do s = s .. block end
    return s
end
check(rules(veh, "TrunkDoor"):find("requireUninstalled = WindshieldRear,", 1, true) ~= nil,
    "Model Y: liftgate comes off only without its rear glass (in the liftgate's mesh)")
check(rules(veh, "WindshieldRear"):find("requireInstalled = TrunkDoor,", 1, true) ~= nil,
    "Model Y: rear glass goes on only with the liftgate")
check(rules(ms, "TrunkDoor"):find("requireUninstalled = WindshieldRear,", 1, true) ~= nil
    and rules(ms, "WindshieldRear"):find("requireInstalled = TrunkDoor,", 1, true) ~= nil,
    "Model S: a liftback like the Model Y: the rear glass rides in the liftgate (off first, on only with it)")
check(rules(mx, "TrunkDoor"):find("requireUninstalled = WindshieldRear,", 1, true) ~= nil
    and rules(mx, "WindshieldRear"):find("requireInstalled = TrunkDoor,", 1, true) ~= nil,
    "Model X: the liftgate carries its rear glass like the Model Y's")
check(rules(yl, "TrunkDoor"):find("requireUninstalled = WindshieldRear,", 1, true) ~= nil
    and rules(yl, "WindshieldRear"):find("requireInstalled = TrunkDoor,", 1, true) ~= nil,
    "Model Y L: the liftgate carries its rear glass like the Model Y's")
check(not (tpl .. m3):find("requireUninstalled = WindshieldRear", 1, true) and not (tpl .. m3):find("requireInstalled = TrunkDoor", 1, true),
    "Model 3 (and the shared template): trunk lid and rear glass come off and go on independently (glass in the body)")

-- door anim rate: every animated part in cars/<car>.py DOORS (side doors, lids, tonneau, soft top, wing) has Open
-- and Close at Specs doorRate[id] or T.DOOR_RATE, matching cars/<car>.py DOOR_RATE and pzveh.py DOOR_RATE
local texts = { ModelY = veh, Model3 = m3, ModelS = ms, ModelX = mx, Cybertruck = ct, ModelYL = yl, Roadster = rd,
    Cybercab = cc, Semi = semi, Roadster2 = r2 }
do
    local pzveh = assert(io.open("scripts/blender/common/pzveh.py", "r")):read("*a")
    local pzRate = tonumber(pzveh:match("\nDOOR_RATE%s*=%s*([%d%.]+)"))
    check(pzRate == MinidoracatTesla.DOOR_RATE,
        "pzveh.py DOOR_RATE (" .. tostring(pzRate) .. ") == Core.lua T.DOOR_RATE (" .. tostring(MinidoracatTesla.DOOR_RATE) .. ")")
    for car, g in pairs(geos) do
        local pyFile = "scripts/blender/skf/cars/" .. car:gsub("^Model", "model_"):lower() .. ".py"
        local py = assert(io.open(pyFile, "r")):read("*a")
        local doorsBlock = py:match("DOORS%s*=%s*(%b{})") or ""
        local rateBlock = py:match("DOOR_RATE%s*=%s*(%b{})") or ""
        local pyRates = {}
        for p, r in rateBlock:gmatch('"([%w_]+)"%s*:%s*([%d%.]+)') do pyRates[p] = tonumber(r) end
        local spec = MinidoracatTesla.Specs["Base.MinidoracatTesla_" .. car]
        local specRates = spec and spec.doorRate or {}
        local sameRates = true
        for p, r in pairs(pyRates) do if specRates[p] ~= r then sameRates = false end end
        for p, r in pairs(specRates) do if pyRates[p] ~= r then sameRates = false end end
        check(sameRates, car .. ": cars/*.py DOOR_RATE == Core.lua Specs doorRate")

        local doors, totalRates, rates, bad = {}, 0, 0, {}
        for d in doorsBlock:gmatch('"([%w_]+)"%s*:%s*%(') do doors[#doors + 1] = d end
        for _ in g:gmatch("rate = [%d%.]+,") do totalRates = totalRates + 1 end
        for _, door in ipairs(doors) do
            local want = specRates[door] or MinidoracatTesla.DOOR_RATE
            local p = g:match("part " .. door .. "%s*(%b{})") or ""
            local partRates = 0
            for r in p:gmatch("rate = ([%d%.]+),") do
                rates = rates + 1
                partRates = partRates + 1
                if tonumber(r) ~= want then bad[#bad + 1] = door .. "=" .. r .. "(want " .. want .. ")" end
            end
            if partRates ~= 2 then bad[#bad + 1] = door .. "#rates=" .. partRates end
        end
        local wantTotal = 2 * #doors
        check(#doors > 0 and rates == wantTotal and totalRates == wantTotal and #bad == 0,
            car .. ": every DOORS part Open/Close rate matches Specs (" .. rates .. "/" .. wantTotal .. ", geo total "
            .. totalRates .. ", off: " .. table.concat(bad, ",") .. ")")
    end
end

local frag = read("shaders/MinidoracatTesla_vehicle.frag") or ""
check(frag:find("texture2D%(TextureRust") ~= nil, "shader samples TextureRust (vehicle path, Shader.java:719-721)")
check(frag:find("discard") ~= nil and frag:find("TextureUninstall1") ~= nil, "glass discards removed / open / smashed panes")
check(frag:find("noDamage = 1.0 - texen2[2][0]", 1, true) ~= nil, "roof glass (LightBar L) takes no damage shell")
check(frag:find("reflectionsOn*ref_en", 1, true) ~= nil and frag:find("reflectionsOn*(1.0-ref_en)", 1, true) ~= nil,
    "both reflection terms scale by reflectionsOn (0 = vehicle_multiuv_noreflect)")
local cells = 0
for _ in (frag:match("const vec3 CABIN%[%d+%] = vec3%[%d+%]%((.-)%);") or ""):gmatch("vec3%(") do cells = cells + 1 end
local declared = tonumber(frag:match("const vec3 CABIN%[(%d+)%]") or "0")
check(cells == 17 and declared == cells, "cabin palette has pzveh.py's 17 CABIN_CELLS (" .. cells .. ", declared "
    .. declared .. ")")
for _, v in ipairs({ "MinidoracatTesla_vehicle_static.vert", "MinidoracatTesla_vehicle.vert" }) do
    local src = read("shaders/" .. v) or ""
    check(src:find("textureSize(TextureReflectionA, 0).x > 1", 1, true) ~= nil and src:find("#if __VERSION__ >= 130", 1, true) ~= nil,
        v .. " reports reflectionsOn, guarded for GL 2.1's #version 120")
end
check((read("shaders/MinidoracatTesla_vehicle.vert") or ""):find("MatrixPalette", 1, true) ~= nil, "skinned vertex shader skins")
check(read("shaders/vehicle_multiuv.vert") == nil, "no vehicle_multiuv.vert override left")

-- every seat shows its passenger; the passengers are the script's seats, the geometry's PassengerSeatN (one seat:
-- MinidoracatTeslaPassengerSeat1, below), and two for a car on MinidoracatTeslaCore or MinidoracatTeslaCoreNoFrunk
-- (front doors only), four or six on MinidoracatTeslaBase
for car, g in pairs(geos) do
    local shown, seats = {}, 0
    for id, block in g:gmatch("passenger (%w+)%s*(%b{})") do
        seats = seats + 1
        if block:find("showPassenger = true", 1, true) then shown[#shown + 1] = id end
    end
    local n, side = tonumber(texts[car]:match("\n        seats = (%d+),")), select(2, H.carDoors(car))
    local ptpl = n == 1 and "MinidoracatTeslaPassengerSeat1" or "PassengerSeat" .. tostring(n)
    check(n ~= nil and seats == n and #shown == n and g:find("template = " .. ptpl .. ",", 1, true) ~= nil
        and (side == "MinidoracatTeslaCore" or side == "MinidoracatTeslaCoreNoFrunk" or side == "MinidoracatTeslaCab") == (n == 2), car .. ": " .. tostring(n) .. " seats (" .. tostring(side)
        .. ", " .. ptpl .. ") show their passenger (" .. table.concat(shown, ",") .. ")")
end

-- the templates (MinidoracatTesla_template.txt): Solo has every shared part block, the driver's seat, the front doors
-- and side windows, and no passenger seat, trunk lid, trunk, glove box, frunk or rear windshield; Cab is the two seat
-- lines, then template! = Solo and nothing else (Semi); SoloNoFrunk is CoreNoFrunk's template lines without the
-- passenger seat, then part TrunkDoor and part WindshieldRear (Solo's blocks do not reach these two), then template! =
-- Solo (Roadster Rocket); CoreNoFrunk is the 21 template lines, then template! = SoloNoFrunk and nothing else
-- (Cybercab); Core is CoreNoFrunk's template lines, then part Frunk, then template! = CoreNoFrunk and nothing
-- else; Base is Core's template lines up to its last pair of front doors, each front pair followed by its rear pair,
-- then template! = Core and nothing else. Each keeps the single template's part order (scripts/vehicle_parts.py
-- --against <rev>: the frunk right after the template parts, the rear three pairs among them)
local function tlines(block)
    local t = {}
    for ln in block:gmatch("\n        (template!? = [^\n]+),") do t[#t + 1] = ln end
    return t
end
local core, base = tpl:match("template vehicle MinidoracatTeslaCore%s*(%b{})") or "", tpl:match("template vehicle MinidoracatTeslaBase%s*(%b{})") or ""
local nf = tpl:match("template vehicle MinidoracatTeslaCoreNoFrunk%s*(%b{})") or ""
local cab = tpl:match("template vehicle MinidoracatTeslaCab%s*(%b{})") or ""
local solo = tpl:match("template vehicle MinidoracatTeslaSolo%s*(%b{})") or ""
local snf = tpl:match("template vehicle MinidoracatTeslaSoloNoFrunk%s*(%b{})") or ""
local cl, bl, nl, sl, want = tlines(core), tlines(base), tlines(nf), tlines(snf), {}
local function at(s, pat) return s:find(pat, 1, true) or -1 end
local function only(block, part)   -- the block holds its template lines and that part block and nothing else
    local r = block:gsub("/%*.-%*/", ""):gsub("\n        template!? = [^\n]+,", ""):gsub("\n        part " .. part .. "%s*%b{}", "")
    return r:match("^{%s*}$") ~= nil
end
local fr, lastTpl = at(core, "\n        part Frunk"), at(core, "\n        template = Headlight,")
local nh = { table.unpack(nl, 1, 21) }
check(#nl == 22 and table.concat(cl, "\n") == table.concat(nh, "\n") .. "\ntemplate! = MinidoracatTeslaCoreNoFrunk"
    and only(core, "Frunk") and fr > lastTpl and lastTpl > 0 and fr < at(core, "template! = ")
    and nh[21] == "template = Headlight",
    "template Core: CoreNoFrunk's 21 template lines, then part Frunk, then template! = CoreNoFrunk, nothing else")
check(nl[22] == "template! = MinidoracatTeslaSoloNoFrunk" and #nl == 22 and only(nf, "NONE")
    and nh[1] == "template = TrunkDoor" and nh[2] == "template = Trunk/part/TruckBed" and nh[5] == "template = GloveBox",
    "template CoreNoFrunk: the 21 template lines, then template! = SoloNoFrunk, nothing else")
local snh = {}
for _, ln in ipairs(nh) do
    if ln ~= "template = Seat/part/SeatFrontRight" then snh[#snh + 1] = ln end
end
local snfRest = snf:gsub("\n        part WindshieldRear%s*%b{}", "")
check(#sl == 21 and table.concat(sl, "\n") == table.concat(snh, "\n") .. "\ntemplate! = MinidoracatTeslaSolo"
    and only(snfRest, "TrunkDoor") and at(snf, "\n        part TrunkDoor") > at(snf, "template = Headlight,")
    and at(snf, "\n        part WindshieldRear") > at(snf, "template = Headlight,") and at(snf, "\n        part WindshieldRear") < at(snf, "template! = "),
    "template SoloNoFrunk: CoreNoFrunk's template lines but the passenger seat, then part TrunkDoor and part WindshieldRear, then template! = Solo")
check(table.concat(tlines(cab), "\n") == "template = Seat/part/SeatFrontLeft\ntemplate = Seat/part/SeatFrontRight\ntemplate! = MinidoracatTeslaSolo"
    and only(cab, "NONE"), "template Cab: the two seat lines, then template! = Solo, nothing else")
-- the upgrade fridge names the trunk lid and the bed in its own rules (fitted through the trunk; the Semi overrides it)
local soloOwn = solo:gsub("\n        part TeslaFridge%s*%b{}", "")
check(not soloOwn:find("Frunk", 1, true) and not soloOwn:find("TrunkDoor", 1, true) and not soloOwn:find("TruckBed", 1, true)
    and not soloOwn:find("GloveBox", 1, true) and not soloOwn:find("WindshieldRear", 1, true) and not semi:find("WindshieldRear", 1, true)
    and not solo:find("SeatFrontRight", 1, true) and solo:find("template = Seat/part/SeatFrontLeft,", 1, true) ~= nil
    and solo:find("part GasTank", 1, true) ~= nil and solo:find("part CabinDetail", 1, true) ~= nil
    and solo:find("part TeslaArmor", 1, true) ~= nil and solo:find("part TeslaFridge", 1, true) ~= nil,
    "template Solo: every shared part block (the upgrades too), the driver's seat; no passenger seat, trunk lid, trunk, glove box, frunk or rear windshield (nor the Semi's own script)")
for _, ln in ipairs(cl) do
    want[#want + 1] = ln
    local pre = ln:match("^(template = %w+/part/%w+)FrontRight$")
    if pre then want[#want + 1], want[#want + 2] = pre .. "RearLeft", pre .. "RearRight" end
    if ln == "template = Door/part/DoorFrontRight" then break end
end
want[#want + 1] = "template! = MinidoracatTeslaCore"
check(table.concat(bl, "\n") == table.concat(want, "\n") and #want == 23 and select(2, base:gsub("\n        [^\n]-,", "")) == #bl
    and not base:sub(2):find("{", 1, true),
    "template Base: Core's template lines through the front doors, each front pair followed by its rear pair, then template! = Core, nothing else")
local function doorsOf(block)
    local t = {}
    for d in block:gmatch("template = Door/part/(%w+),") do t[#t + 1] = d end
    return table.concat(t, ",")
end
-- glob blocks (part WindowRear* in Solo: the vanilla parts of all three types, card #145) add no part
local own = (core .. nf .. snf .. solo):gsub("\n        part %w+%*%s*%b{}", "")
check(doorsOf(core) == table.concat(H.TEMPLATE_DOORS.MinidoracatTeslaCore, ",")
    and doorsOf(nf) == table.concat(H.TEMPLATE_DOORS.MinidoracatTeslaCoreNoFrunk, ",")
    and doorsOf(snf) == table.concat(H.TEMPLATE_DOORS.MinidoracatTeslaSoloNoFrunk, ",")
    and doorsOf(solo) == table.concat(H.TEMPLATE_DOORS.MinidoracatTeslaSolo, ",")
    and doorsOf(base) == table.concat(H.TEMPLATE_DOORS.MinidoracatTeslaBase, ",")
    and not own:find("SeatRear", 1, true) and not own:find("WindowRear", 1, true) and not own:find("DoorRear", 1, true)
    and solo:find("\n        part DoorRear%*") ~= nil,
    "template Core / CoreNoFrunk / SoloNoFrunk / Solo: the front doors only, no rear seat / window / door but a glob; Base all four (H.TEMPLATE_DOORS)")

-- One seat (the Roadster Rocket): seats = 1 on SoloNoFrunk, the geometry's one passenger (FrontLeft) on
-- MinidoracatTeslaPassengerSeat1 (vanilla PassengerSeat2's driver without its switchSeat), and Specs seatless = the
-- template's side doors no passenger gets in through (Liftgate.lua L.seatless)
H.section("Roadster Rocket one seat")
local r2g = r2:sub((r2:find("---- geometry", 1, true) or #r2 + 1))
local p1 = tpl:match("template vehicle MinidoracatTeslaPassengerSeat1%s*(%b{})") or ""
check(p1:find("template = PassengerPosition2/passenger/FrontLeft,", 1, true) and p1:find("door = DoorFrontLeft,", 1, true)
    and p1:find("area = SeatFrontLeft,", 1, true) and p1:find("template! = PassengerCommon,", 1, true)
    and not p1:find("switchSeat", 1, true), "PassengerSeat1: vanilla's driver (door, area), no switchSeat")
local r2pas, r2doors = {}, {}
for id, block in r2g:gmatch("passenger (%w+)%s*(%b{})") do r2pas[#r2pas + 1] = id .. (block:find("showPassenger = true", 1, true) and "+" or "") end
local r2side, r2tpl = H.carDoors("Roadster2")
for _, id in ipairs(r2side or {}) do r2doors[id] = true end
r2doors.DoorFrontLeft = nil -- PassengerSeat1's door
local sl2 = MinidoracatTesla.Specs["Base.MinidoracatTesla_Roadster2"].seatless
local same = true
for id in pairs(r2doors) do same = same and sl2[id] == true end
for id in pairs(sl2) do same = same and r2doors[id] == true end
check(r2:find("\n        seats = 1,", 1, true) and r2tpl == "MinidoracatTeslaSoloNoFrunk"
    and r2g:find("template = MinidoracatTeslaPassengerSeat1,", 1, true) and table.concat(r2pas, ",") == "FrontLeft+",
    "seats = 1 on SoloNoFrunk, one shown passenger on PassengerSeat1 (" .. table.concat(r2pas, ",") .. ")")
check(same, "Specs seatless = the side doors no seat gets in through (DoorFrontRight)")

-- Six seats (template PassengerSeat6): the Model X and the Model Y L. The 2nd row (Middle*) gets in through the rear
-- doors (DoorRear*: the Model X's falcon wings, the Model Y L's ordinary doors); the 3rd row (Rear*) has its own way in
-- at the 2nd row's spot through the same doors, so a full 2nd row never blocks it (plan-sx-1031 engine-feasibility
-- 2.2 B; plan-yl-1111 engine-feasibility 1.2).
for _, pair in ipairs({ { "ModelX", mx }, { "ModelYL", yl } }) do
    local car, text = pair[1], pair[2]
    H.section(car .. " six seats")
    local gx = geos[car]
    check(text:find("\n        seats = 6,", 1, true) ~= nil and gx:find("template = PassengerSeat6,", 1, true) ~= nil
        and text:find("template = Seat/part/SeatMiddleLeft,", 1, true) ~= nil
        and text:find("template = Seat/part/SeatMiddleRight,", 1, true) ~= nil, "seats = 6, PassengerSeat6, SeatMiddleLeft / Right parts")
    local pas, n6 = {}, 0
    for nm, block in gx:gmatch("passenger (%w+)%s*(%b{})") do
        pas[nm], n6 = block, n6 + 1
    end
    check(n6 == 6, "six passengers in the geometry block (" .. n6 .. ")")
    local function outside(nm) return (pas[nm] or ""):match("position outside%s*(%b{})") or "" end
    for _, s in ipairs({ "Left", "Right" }) do
        local mid, rear = outside("Middle" .. s), outside("Rear" .. s)
        check((pas["Middle" .. s] or ""):find("door = DoorRear" .. s .. ",", 1, true) ~= nil
            and mid:match("area = (%w+),") == "SeatMiddle" .. s, "2nd row " .. s .. ": through DoorRear" .. s .. ", outside at SeatMiddle" .. s)
        check(rear:match("area = (%w+),") == "SeatMiddle" .. s and rear:match("offset = ([^,]+),") ~= nil
            and rear:match("offset = ([^,]+),") == mid:match("offset = ([^,]+),"),
            "3rd row " .. s .. ": its own way in, at the 2nd row's spot (" .. tostring(rear:match("offset = ([^,]+),")) .. ")")
        check(gx:find("area SeatMiddle" .. s, 1, true) ~= nil and gx:find("area SeatRear" .. s, 1, true) ~= nil,
            "areas SeatMiddle" .. s .. " / SeatRear" .. s)
        -- card #153: the seat comes from vanilla after the template's Seat* has run, so the car's own SeatMiddle* has to
        -- say what that one says, behind the line that adds the seat (upgrades_check.py resolves the whole chain)
        local _, added = text:find("template = Seat/part/SeatMiddle" .. s .. ",", 1, true)
        local own = text:sub(added or 1):match("part SeatMiddle%*%s*(%b{})") or ""
        for _, op in ipairs({ "install", "uninstall" }) do
            local want = (tpl:match("part Seat%*%s*(%b{})") or ""):match("table " .. op .. "%s*(%b{})")
            check(want ~= nil and want:find("recipes = Advanced Mechanics,", 1, true) ~= nil
                and own:match("table " .. op .. "%s*(%b{})") == want,
                "SeatMiddle" .. s .. " " .. op .. ": the same rules as the car's other seats")
        end
    end
end
-- falcon wing doors whine like vanilla's power window (sounds on the car script's anims, the anims in the geometry)
local falcon = rules(mx, "DoorRear%*")
check(falcon:find("sound = MinidoracatTesla_FalconOpen,", 1, true) ~= nil
    and falcon:find("sound = MinidoracatTesla_FalconClose,", 1, true) ~= nil, "falcon wing doors: power window sounds (raised: MinidoracatTesla_Falcon*)")
check(not yl:find("MinidoracatTesla_Falcon", 1, true), "Model Y L: ordinary rear doors, vanilla door sounds (no falcon wing sound)")
check(geo:find("template = PassengerSeat4,", 1, true) ~= nil and geos.Model3:find("template = PassengerSeat4,", 1, true) ~= nil,
    "Model Y / Model 3 keep PassengerSeat4")
-- the clip lengths the shell waits on (Core.lua Specs doorClip) are the build's (cars/model_x.py DOORS), and every
-- doorWait is a swing fraction strictly between 0 and 1
local cfg = assert(io.open("scripts/blender/skf/cars/model_x.py", "r")):read("*a")
local function clip(part) return tonumber((cfg:match('"' .. part .. '": (%b())') or ""):match("([%d.]+)%)$")) end
local SX = MinidoracatTesla.Specs["Base.MinidoracatTesla_ModelX"]
check(SX.doorClip.TrunkDoor == clip("TrunkDoor") and SX.doorClip.DoorRearLeft == clip("DoorRearLeft")
    and SX.doorClip.DoorRearRight == clip("DoorRearRight"),
    "Model X Specs doorClip = the build's clips (" .. tostring(clip("TrunkDoor")) .. ", " .. tostring(clip("DoorRearLeft")) .. ")")
for name, s in pairs(MinidoracatTesla.Specs) do
    if s.doorWait then
        for id, w in pairs(s.doorWait) do
            check(type(w) == "number" and w > 0 and w < 1, name .. " " .. id .. ": doorWait (" .. tostring(w) .. ") in (0, 1)")
        end
    end
end
