-- Tesla Collection core: names, specs, battery readers, authorization, net helpers.
-- Every other file does require "MinidoracatTesla/Core". Battery writers live in server/MinidoracatTesla/Battery.lua.
MinidoracatTesla = MinidoracatTesla or {}
local T = MinidoracatTesla

T.MOD_ID = "MinidoracatTeslaFor42"
T.MODULE = "MinidoracatTesla"
T.BATTERY_PART = "GasTank"   -- Java requires a part with this id and content > 0 to start (VehiclePartOwner.java:84-95)
T.CONTENT_TYPE = "Electricity"

T.ServerCommands = T.ServerCommands or {}
T.ClientCommands = T.ClientCommands or {}
T.Update = T.Update or {}
T.Create = T.Create or {}
T.CheckEngine = T.CheckEngine or {}
T.CheckOperate = T.CheckOperate or {}
T.Battery = T.Battery or {}
T.ContainerAccess = T.ContainerAccess or {}

-- Energy is in kWh of game time: a kW drawn for one game hour is one kWh.
-- kwPerKmh, idleKw: at vanilla's default Gas Consumption (1) a full pack drives as far as a full vanilla CarNormal
-- tank at 50 km/h: 75.7 km here (references/vehicle-battery.md "續航校正"). MP measurements on the same road:
-- tesla-rangegas-1029-calib-g1 (Gas Consumption 1) 288.7 tiles took 0.1891 L of the 49 L tank (74.8 km a tank);
-- the 2026-10-23 calibration tesla-calib-normal-1023a (0.0189 L for 290.9 tiles, 756 km, which the coefficients were
-- fitted to: 757 km) ran at the E2E server template's Gas Consumption 0.1, and vanilla's burn is proportional to it
-- (Vehicles.lua:485; measured ratio 10.08). Hence DRIVE_SCALE: the 10-23 coefficients (62.5 kWh pack
-- 0.03, 0.00456, x 78.4 / 62.5 for the Performance pack: 0.0376, 0.00572) times 10; at Gas Consumption 0.1 the car
-- drives the 757 km again. The drive and summon draw also follow T.driveMul (sandbox). massKg (Performance curb mass)
-- and regenEff size the regen (Regen.lua scales it by DRIVE_SCALE too, so it keeps its share of the drive draw).
T.DRIVE_SCALE = 10
-- model: the atlas sprite suffix (top view car_<model> on the HUD and the app's maps, wordmark wm_<model>,
-- trim_<model>) and the HUD door zones (HUD.lua). appCar: the app's car picture file prefix
-- (scripts/blender/skf/convert.py appcar, + the paint name). v12Kwh: the low voltage battery (Battery.lua topUp12V).
-- plug: the charge cable's plug segment (client/MinidoracatTesla/Cable.lua): render-only item and its handle height
-- above the floor in units (1 level = 2.44949), measured at the car's chargeport (E2E integration-mp `port`);
-- scripts/blender/props/props_blender.py PLUGS builds one mesh per entry (build.py --check compares the two).
-- plug.rear: the port is in the rear bumper, so the plug comes in from behind the car, not from its flank.
-- hepa: a HEPA filter and Bioweapon Defense Mode (owner's manuals: Model Y p.169, Cybertruck p.165, Model S p.148,
-- Model X p.165; none in the Model 3's), Camp.lua C.filterAir and the radial slice.
-- dcKw: the car's DC fast charging peak (Supercharger, Chargers.lua T.chargerKw; T.DC_KW 250 without one): Model Y P,
-- Model 3 P, Model S / X Plaid 250 kW (tesla.com), Cybertruck (Cyberbeast) 325 kW (Korean spec page footnote).
-- dcKw = false: no DC fast charging (Roadster: Tesla published no DC figure); a DC charger then gives acKw, flat, no
-- curve (no chg.peak). acKw: the car's own AC charging limit, every charger capped at it (Roadster 16.8 kW = 70 A x
-- 240 V, 2.5 owner's manual 5-4); none = the charger's own kW (the other six cars).
-- doorClip: every car's door parts whose clip is not 0.8 s, part id -> Blender clip seconds (= scripts/blender/skf/cars/
-- <car>.py DOORS; harness test_liftgate compares the two).
-- doorRate: door parts whose anim rate differs from T.DOOR_RATE (2.5), part id -> rate (= vehicle script Open / Close
-- anim rate = cars/<car>.py DOOR_RATE). T.doorSwing(vehicle, id) divides clip by rate into T.clipStep's clock.
-- Cybertruck only: tonneau (the app's tonneau cover button), armorGlass (smashes a window takes, Truck.lua),
-- powershare and bedOutlet (Powershare, the bed outlets).
-- Model X only: falcon (the app's falcon wing doors button). Model X, Cybercab and Roadster Rocket: doorWait (share
-- 0-1 of the opening swing T.doorSwing the climb waits before starting, on T.clipStep's clock; EnterDoor.lua, else its
-- E.WAIT).
-- Roadster only: softTop (the soft top part SoftTop, opened and closed like a door: the HUD car picture, the app's
-- soft top button; Liftgate.lua L.PARTS / T.LIDS, Remote.lua ACT.softtop, HatHide.lua). Open = top down.
-- Cybercab only: butterfly (the app's doors button opens both front doors, which swing up and out: rider guide p.5;
-- Remote.lua ACT.butterfly).
-- frunk = false: no front trunk (Cybercab, rider guide: "not equipped with a front trunk. The hood cannot be opened"):
-- its script inherits MinidoracatTeslaCoreNoFrunk (no Frunk part), and the dashboard, the app and the `liftgate`
-- command have no hood (T.hasFrunk). The hood part EngineDoor stays for vanilla's mechanics (E at the hood).
-- Roadster Rocket only: wing (the active rear wing, part TeslaWing, opened and closed like a door, never locked: the
-- HUD car picture, the app's wing button, Remote.lua ACT.wing; raised while a charge cable is in, Liftgate.lua
-- L.chargeWing, since the port is behind it). thruster: the cold-gas thrusters (Thruster.lua). seatless: the cabin
-- doors no seat gets in through (Liftgate.lua L.seatless; the Roadster Rocket's one seat: its script inherits
-- MinidoracatTeslaSoloNoFrunk, no SeatFrontRight); test_cabin checks it against the script's seats.
-- A flag counts only when it is truthy: no field = no such feature (hepa, falcon, tonneau, softTop ...). dcKw is not
-- a flag: a number = the DC peak, nil = T.DC_KW, false = no DC charging (then acKw is a must, Chargers.lua T.chargerKw).
-- Nor is frunk: nil = the car has its front trunk, false = none. trunk the same for the rear trunk (Semi: no TrunkDoor,
-- TruckBed or GloveBox part; T.hasTrunk): the dashboard, the app and the `liftgate` command have no liftgate.
T.Specs = {
    ["Base.MinidoracatTesla_ModelY"] = {
        model = "ModelY",
        appCar = "app_car_",
        plug = { item = "Base.MinidoracatTesla_CablePlug", z = 0.87 }, -- E2E integration-mp tesla-yhn (15dba30 body: port 0.870)
        v12Kwh = 15.5 * 6.9 / 1000, -- lithium-ion 15.5 V, 6.9 Ah (Model Y owner's manual, R10)
        idleKw = 0.0376 * T.DRIVE_SCALE,
        kwPerKmh = 0.00572 * T.DRIVE_SCALE,
        massKg = 2033,
        dcKw = 250,
        regenEff = 0.6,
        hepa = true,
        doorClip = { TrunkDoor = 3.6, EngineDoor = 1.0 }, -- cars/model_y.py DOORS
        -- official Model Y paints (TeslaModelY, references/models.md): entry i = vehicle script skin i-1, and saved
        -- games keep the skin index (BaseVehicle.java:2635/2741), so only append. h/s/v (setColorHSV) tint the
        -- damage overlays to the paint (vehicle_common.frag.glsl:6-15), written by scripts/blender/skf/convert.py build
        -- from each skin's median paint colour; the skins themselves are full colour.
        colors = {
            { name = "StealthGrey", code = "PN01", h = 0.763, s = 0.574, v = 0.227 },
            { name = "PearlWhite", code = "PPSW", h = 0.592, s = 0.491, v = 0.85 },
            { name = "DiamondBlack", code = "PX02", h = 0.923, s = 0.551, v = 0.178 },
            { name = "Quicksilver", code = "PN00", h = 0.799, s = 0.525, v = 0.343 },
            { name = "UltraRed", code = "PR01", h = 0.996, s = 1.0, v = 0.389 },
            { name = "GlacierBlue", code = "PB01", h = 0.606, s = 0.794, v = 0.361 },
            { name = "MarineBlue", code = "PB02", h = 0.615, s = 0.786, v = 0.21 },
            { name = "FrostBlue", code = "PB00", h = 0.611, s = 0.839, v = 0.48 },
        },
    },
    ["Base.MinidoracatTesla_Model3"] = {
        model = "Model3",
        appCar = "app_car_model3_",
        plug = { item = "Base.MinidoracatTesla_CablePlugModel3", z = 0.74 },
        v12Kwh = 15.5 * 6.9 / 1000, -- 15.5 V, 6.9 Ah (tesla.cn Model 3 owner's manual 2026, Battery - Low Voltage, p.179)
        idleKw = 0.0376 * T.DRIVE_SCALE,
        kwPerKmh = 0.00572 * T.DRIVE_SCALE,
        massKg = 1851, -- curb mass, China owner's manual / MIIT filing TSL7000BEVBA5
        dcKw = 250,
        regenEff = 0.6,
        doorClip = { TrunkDoor = 3.0, EngineDoor = 1.0 }, -- cars/model_3.py DOORS
        -- official Model 3 Performance paints (US, DE, TW design studios; references/models.md): same rules as above
        colors = {
            { name = "StealthGrey", code = "PN01", h = 0.691, s = 0.54, v = 0.308 },
            { name = "PearlWhite", code = "PPSW", h = 0.546, s = 0.494, v = 0.822 },
            { name = "DiamondBlack", code = "PX02", h = 0.923, s = 0.555, v = 0.215 },
            { name = "Quicksilver", code = "PN00", h = 0.808, s = 0.484, v = 0.459 },
            { name = "UltraRed", code = "PR01", h = 0.996, s = 1.0, v = 0.474 },
            { name = "DeepBlue", code = "PPSB", h = 0.6, s = 1.0, v = 0.4 },
            { name = "MarineBlue", code = "PB02", h = 0.583, s = 0.761, v = 0.286 },
            { name = "FrostBlue", code = "PB00", h = 0.599, s = 0.77, v = 0.485 },
        },
    },
    ["Base.MinidoracatTesla_Cybertruck"] = {
        model = "Cybertruck",
        appCar = "app_car_cybertruck_",
        -- z: handle height at this car's charge port (E2E tesla-gct-1112a: integration-mp port 0.938,
        -- cybertruck-body-sp 0.943; the rear arch raised in fix/ct-official-1112)
        plug = { item = "Base.MinidoracatTesla_CablePlugCybertruck", z = 0.94 },
        v12Kwh = 48 * 4 / 1000, -- 48 V, 4 Ah (Cybertruck owner's manual p.251)
        -- the Model Y coefficients x 123 / 78.4: a full pack still drives one vanilla tank's distance
        idleKw = 0.0590 * T.DRIVE_SCALE,
        kwPerKmh = 0.00897 * T.DRIVE_SCALE,
        massKg = 3113, -- Cyberbeast curb mass 6,863 lb (tesla.com 2026-10-30)
        dcKw = 325,
        regenEff = 0.6,
        hepa = true,
        doorClip = { TrunkDoor = 2.0, EngineDoor = 1.0, TrunkTonneau = 4.0 }, -- cars/cybertruck.py DOORS
        powershare = true, -- Powershare (owner's manual p.204)
        bedOutlet = { area = "TruckBed", tiles = 2 }, -- bed outlets: a Mobile Connector this near the bed (p.200)
        tonneau = true, -- powered tonneau cover (owner's manual p.60)
        armorGlass = 3, -- Armor Glass: three smashes a window
        -- Cyberbeast is built in stainless only ($PDD, US design studio 2026-07-10); the other 11 are Tesla's Color Paint
        -- Film wraps (shop 2024-06). weight: T.pickColor draws by it, so stainless takes half the spawns. Same order
        -- and append-only rules as above; h/s/v by convert.py build.
        colors = {
            { name = "Stainless", code = "PDD", weight = 11, h = 0.84, s = 0.522, v = 0.406 },
            { name = "SatinStealthBlack", weight = 1, h = 0.062, s = 0.511, v = 0.187 },
            { name = "SatinCeramicWhite", weight = 1, h = 0.677, s = 0.508, v = 0.788 },
            { name = "SatinRoseGold", weight = 1, h = 0.074, s = 0.671, v = 0.43 },
            { name = "SatinTacticalGreen", weight = 1, h = 0.172, s = 0.494, v = 0.308 },
            { name = "SatinDarkGrey", weight = 1, h = 0.831, s = 0.485, v = 0.293 },
            { name = "SatinForestGreen", weight = 1, h = 0.448, s = 0.61, v = 0.312 },
            { name = "SatinAbyssBlue", weight = 1, h = 0.567, s = 1.0, v = 0.318 },
            { name = "CopperTintedClear", weight = 1, h = 0.062, s = 0.836, v = 0.453 },
            { name = "SatinCrimsonRed", weight = 1, h = 0.981, s = 1.0, v = 0.253 },
            { name = "SatinIridescentPurple", weight = 1, h = 0.819, s = 0.561, v = 0.17 },
            { name = "SlipGrey", weight = 1, h = 0.807, s = 0.49, v = 0.603 },
        },
    },
    ["Base.MinidoracatTesla_ModelS"] = {
        model = "ModelS",
        appCar = "app_car_models_",
        -- z: handle height at this car's charge port (E2E integration-mp)
        plug = { item = "Base.MinidoracatTesla_CablePlugModelS", z = 0.72 },
        v12Kwh = 15.5 * 6.9 / 1000, -- 15.5 V, 6.9 Ah (Model S owner's manual, Subsystems 2026-05)
        -- the Model Y coefficients x 100 / 78.4: a full pack still drives one vanilla tank's distance
        idleKw = 0.0480 * T.DRIVE_SCALE,
        kwPerKmh = 0.00730 * T.DRIVE_SCALE,
        massKg = 2178, -- Plaid curb mass 4,802 lb (tesla.com 2026-04-21)
        dcKw = 250,
        regenEff = 0.6,
        doorClip = { TrunkDoor = 3.6, EngineDoor = 1.0 }, -- cars/model_s.py DOORS
        hepa = true, -- HEPA filter and Bioweapon Defense Mode (Model S owner's manual p.148)
        -- the last US design studio's six paints (2026-03-06) and the China pre-refresh Solid Black and Deep Blue
        -- (user 2026-10-31); same order and append-only rules as above, h/s/v by convert.py build
        colors = {
            { name = "StealthGrey", code = "PN01", h = 0.812, s = 0.512, v = 0.35 },
            { name = "LunarSilver", code = "PN02", h = 0.726, s = 0.523, v = 0.556 },
            { name = "PearlWhite", code = "PPSW", h = 0.82, s = 0.475, v = 0.893 },
            { name = "UltraRed", code = "PR01", h = 0.987, s = 1.0, v = 0.416 },
            { name = "DiamondBlack", code = "PX02", h = 0.062, s = 0.58, v = 0.215 },
            { name = "FrostBlue", code = "PB00", h = 0.592, s = 0.976, v = 0.494 },
            { name = "SolidBlack", code = "PBSB", h = 0.032, s = 0.547, v = 0.194 },
            { name = "DeepBlue", code = "PPSB", h = 0.616, s = 1.0, v = 0.399 },
        },
    },
    ["Base.MinidoracatTesla_ModelX"] = {
        model = "ModelX",
        appCar = "app_car_modelx_",
        -- z: handle height at this car's charge port (E2E integration-mp)
        plug = { item = "Base.MinidoracatTesla_CablePlugModelX", z = 0.84 }, -- tesla-mx-1101b (port 0.837)
        v12Kwh = 15.5 * 6.9 / 1000, -- 15.5 V, 6.9 Ah (Model X owner's manual 2025.2, p.226)
        -- the Model Y coefficients x 100 / 78.4: a full pack still drives one vanilla tank's distance
        idleKw = 0.0480 * T.DRIVE_SCALE,
        kwPerKmh = 0.00730 * T.DRIVE_SCALE,
        massKg = 2465, -- Model X Plaid curb mass 5,434 lb (tesla.com 2026-03-09)
        dcKw = 250,
        regenEff = 0.6,
        hepa = true, -- HEPA filtration, Bioweapon Defense Mode (Model X owner's manual)
        falcon = true, -- falcon wing doors: the app's button opens both rear doors (owner's manual p.31-33)
        -- the falcon wing doors swing up in a 2.4 s clip (cars/model_x.py DOORS) at the default rate (1.2 s real, as long
        -- as their motor sound: user 2026-12-02): the climb waits 0.77 of the swing (EnterDoor.lua; modelx-sp CLIMB: 0.767
        -- into the clip, the wing up); the front doors keep E.WAIT
        doorWait = { DoorRearLeft = 0.77, DoorRearRight = 0.77 },
        doorClip = { TrunkDoor = 3.6, DoorRearLeft = 2.4, DoorRearRight = 2.4, EngineDoor = 1.0 }, -- cars/model_x.py DOORS / DOOR_RATE
        -- Model X Plaid paints: the last US design studio's six (Lexicon 2026-03-06) and China's pre-refresh Solid
        -- Black and Deep Blue (2025-03). Same order and append-only rules as above; h/s/v by convert.py build.
        colors = {
            { name = "StealthGrey", code = "PN01", h = 0.768, s = 0.528, v = 0.296 },
            { name = "LunarSilver", code = "PN02", h = 0.667, s = 0.515, v = 0.599 },
            { name = "PearlWhite", code = "PPSW", h = 0.645, s = 0.513, v = 0.91 },
            { name = "UltraRed", code = "PR01", h = 0.988, s = 1.0, v = 0.498 },
            { name = "DiamondBlack", code = "PX02", h = 0.953, s = 0.536, v = 0.232 },
            { name = "FrostBlue", code = "PB00", h = 0.586, s = 0.887, v = 0.494 },
            { name = "SolidBlack", code = "PBSB", h = 0.925, s = 0.519, v = 0.244 },
            { name = "DeepBlue", code = "PPSB", h = 0.587, s = 1.0, v = 0.492 },
        },
    },
    ["Base.MinidoracatTesla_ModelYL"] = {
        model = "ModelYL",
        label = "Model Y L", -- the app's car name (PhoneApp.carLabel; else the model split at its capitals)
        appCar = "app_car_modelyl_",
        -- z: handle height at this car's charge port (E2E integration-mp tesla-ylb-geo, 4a067bd body: port 0.900)
        plug = { item = "Base.MinidoracatTesla_CablePlugModelYL", z = 0.90 },
        v12Kwh = 14.4 * 12 / 1000, -- 14.4 V, 12 Ah (Model Y owner's manual 2026.26, 6-seater, p.208)
        -- the Model Y coefficients x 82 / 78.4: a full pack still drives one vanilla tank's distance
        idleKw = 0.0393 * T.DRIVE_SCALE,
        kwPerKmh = 0.00598 * T.DRIVE_SCALE,
        massKg = 2088, -- curb mass (China owner's manual p.204; MIIT filing TSL6500BEVBA0)
        dcKw = 250,
        regenEff = 0.6,
        hepa = true, -- HEPA filter, Bioweapon Defense Mode (China design studio $MTY87 compare table)
        doorClip = { TrunkDoor = 3.6, EngineDoor = 1.0 }, -- cars/model_yl.py DOORS
        -- Model Y L paints: China's six ($MTY87, Lexicon 2026-10-30) and the US Marine Blue ($MTY83, 2026-07-10).
        -- Same order and append-only rules as above; h/s/v by convert.py build.
        colors = {
            { name = "StealthGrey", code = "PN01", h = 0.725, s = 0.523, v = 0.279 },
            { name = "PearlWhite", code = "PPSW", h = 0.701, s = 0.48, v = 0.884 },
            { name = "DiamondBlack", code = "PX02", h = 0.938, s = 0.516, v = 0.209 },
            { name = "UltraRed", code = "PR01", h = 0.986, s = 1.0, v = 0.491 },
            { name = "CosmicSilver", code = "PN03", h = 0.981, s = 0.504, v = 0.516 },
            { name = "GlacierBlue", code = "PB01", h = 0.603, s = 0.75, v = 0.439 },
            { name = "MarineBlue", code = "PB02", h = 0.599, s = 0.821, v = 0.263 },
        },
    },
    -- Roadster 2.5 Sport (the last of the first-generation Roadster, 2012; references/roadster.md, specs-roadster.md B)
    ["Base.MinidoracatTesla_Roadster"] = {
        model = "Roadster",
        appCar = "app_car_roadster_",
        -- z: estimate from the 2.5 owner's manual 2-2 side view (the port door behind the left door, about 0.95 m of the
        -- 1,127 mm car above the ground) on the other cars' port-to-units ratio; measure it (E2E integration-mp `port`)
        -- once the body is built
        plug = { item = "Base.MinidoracatTesla_CablePlugRoadster", z = 0.78 }, -- body port 0.750 + 0.03 (Y L / X: E2E port = PORT z + 0.03)
        -- the 2.5 owner's manual names a 12V DC system (1-2) but no battery size: the Model Y's 15.5 V, 6.9 Ah
        v12Kwh = 15.5 * 6.9 / 1000,
        -- the Model Y coefficients x 56 / 78.4: a full pack still drives one vanilla tank's distance
        idleKw = 0.0269 * T.DRIVE_SCALE,
        kwPerKmh = 0.00409 * T.DRIVE_SCALE,
        massKg = 1235, -- curb mass (2.5 owner's manual 10-16)
        dcKw = false, -- Tesla published no DC fast charging for it: a Supercharger gives acKw, flat
        acKw = 16.8, -- 70 A x 240 V on the High Power Wall Connector (2.5 owner's manual 5-4)
        -- T.CHILL_FORCE on this light car is still quick; this aims at the other cars' Chill 0-100 km/h (15.8 s):
        -- E2E feel-sp 2100 -> 15.91 s (2880 -> 11.46 s, 1440 -> 23.27 s; 0-100 about 1 / force)
        chillForce = 2100,
        regenEff = 0.6,
        softTop = true, -- the removable soft top (2.5 owner's manual 7-9) as a switch (user 2026-11-14)
        doorClip = { TrunkDoor = 1.0, EngineDoor = 1.0, SoftTop = 4.0 }, -- cars/roadster.py DOORS
        -- the 2013 tesla.com colour chart's 17 paints in its order (Cosmic Black, Galactic Gray, Magma Orange: the 2012
        -- encore colours). The chart gives no paint codes. h/s/v: the chart's door-panel medians by convert.py's formula
        -- (s + 0.47, v + 0.05) as a stand-in; convert.py build writes each skin's own. Same order and append-only rules as
        -- above.
        colors = {
            { name = "VeryOrange", h = 0.08, s = 1.0, v = 0.98 },
            { name = "ElectricBlue", h = 0.561, s = 1.0, v = 0.703 },
            { name = "ArcticWhite", h = 0.362, s = 0.474, v = 0.854 },
            { name = "ThunderGray", h = 0.655, s = 0.554, v = 0.577 },
            { name = "JetBlack", h = 0.076, s = 0.594, v = 0.13 },
            { name = "LightningGreen", h = 0.357, s = 1.0, v = 0.582 },
            { name = "SterlingSilver", h = 0.898, s = 0.494, v = 0.772 },
            { name = "RadiantRed", h = 0.998, s = 1.0, v = 0.841 },
            { name = "GlacierBlue", h = 0.583, s = 0.743, v = 0.668 },
            { name = "TwilightBlue", h = 0.704, s = 0.871, v = 0.349 },
            { name = "BrilliantYellow", h = 0.125, s = 1.0, v = 0.98 },
            { name = "ObsidianBlack", h = 0.118, s = 0.507, v = 0.238 },
            { name = "FusionRed", h = 0.018, s = 1.0, v = 0.866 },
            { name = "RacingGreen", h = 0.456, s = 1.0, v = 0.321 },
            { name = "GalacticGray", h = 0.119, s = 0.576, v = 0.313 },
            { name = "MagmaOrange", h = 0.067, s = 1.0, v = 0.882 },
            { name = "CosmicBlack", h = 0.683, s = 0.731, v = 0.178 },
        },
    },
    -- Cybercab (2026, the production car, gold, 47.6 kWh; references/cybercab.md, temp/plan-next-1114/specs-cybercab.md)
    ["Base.MinidoracatTesla_Cybercab"] = {
        model = "Cybercab",
        appCar = "app_car_cybercab_",
        -- z: handle height at the rear bumper port (E2E integration-mp tesla-cc1, 94f2d6d body: port 0.355)
        plug = { item = "Base.MinidoracatTesla_CablePlugCybercab", z = 0.36, rear = true },
        -- Tesla gives only a 48 V low voltage system (no capacity): the Model Y's 15.5 V, 6.9 Ah
        v12Kwh = 15.5 * 6.9 / 1000,
        -- the Model Y coefficients x 47.6 / 78.4: a full pack still drives one vanilla tank's distance
        idleKw = 0.0228 * T.DRIVE_SCALE,
        kwPerKmh = 0.00347 * T.DRIVE_SCALE,
        massKg = 1412, -- curb mass 3,113 lb (EPA)
        -- Tesla publishes no DC peak: the Model Y's 250 kW x 47.6 / 78.4 on the same curve (user: all152), so a
        -- 10 -> 90 % Supercharge takes the Model Y's time
        dcKw = 152,
        regenEff = 0.6,
        -- Chill by feel (E2E feel-sp with the body): 1800 = 0-100 km/h in 19.99 s against the script's 3800 in
        -- 9.08 s, the user's pick (acceptance page 2026-11-15); T.CHILL_FORCE 3100 would barely slow it
        chillForce = 1800,
        butterfly = true, -- the doors swing up and out (rider guide p.5): the app opens both
        frunk = false, -- no front trunk (rider guide), template MinidoracatTeslaCoreNoFrunk
        doorClip = { DoorFrontLeft = 2.0, DoorFrontRight = 2.0, TrunkDoor = 3.0 }, -- cars/cybercab.py DOORS
        doorRate = { DoorFrontLeft = 4.0, DoorFrontRight = 4.0 }, -- cars/cybercab.py DOOR_RATE
        -- the butterfly door's rear end is 1.75 m up (its lower edge 0.60 m) 0.85 into its 2 s swing (1.7 s at rate 1),
        -- over a ducking passenger's head: climb in then (the Model X's wings wait 0.77 of 2.4 s)
        doorWait = { DoorFrontLeft = 0.85, DoorFrontRight = 0.85 },
        -- the one production colour (rescue sheet; the silver 40 kWh car is not made here). h/s/v: the rider guide's
        -- side view door panel median by convert.py's formula (s + 0.47, v + 0.05) as a stand-in; convert.py build
        -- writes the skin's own. Same order and append-only rules as above.
        colors = {
            { name = "Gold", h = 0.104, s = 0.888, v = 0.869 },
        },
    },
    -- Tesla Semi Long Range (2026; references/semi.md, temp/plan-semi-1117/specs.md). Its trailers
    -- (Livery.lua L.TRAILERS) are no Teslas: not here, so the HUD, battery, sentry and keys leave them alone.
    ["Base.MinidoracatTesla_Semi"] = {
        model = "Semi",
        appCar = "app_car_semi_",
        -- the port on the left flank behind the cab, under the catwalk (ERG p6); z: E2E integration-mp semiA-port-1
        -- (port 0.946 with the truck settled on its suspension, no trailer; the model's 1.10 sat higher)
        plug = { item = "Base.MinidoracatTesla_CablePlugSemi", z = 0.946 },
        -- Tesla gives no low voltage battery size for the Semi: the Model Y's 15.5 V, 6.9 Ah
        v12Kwh = 15.5 * 6.9 / 1000,
        -- the Model Y coefficients x 822 / 78.4: a full pack still drives one vanilla tank's distance
        idleKw = 0.394 * T.DRIVE_SCALE,
        kwPerKmh = 0.0600 * T.DRIVE_SCALE,
        massKg = 10433, -- the real curb mass, shown only; the script's mass is 1250 (the engine's suspension, semi.md 2)
        dcKw = 1200, -- 1.2 MW on MCS (tesla.com/semi "1.2 MW Charge Capable"); no acKw: Tesla publishes no AC figure
        regenEff = 0.6,
        -- half the script's 3920, as the Roadster's first pick: 0-100 km/h 37.2 s alone, 49.7 s with the empty trailer
        chillForce = 1960,
        frunk = false, -- no front trunk, no rear trunk (template MinidoracatTeslaCab: no TrunkDoor, TruckBed, GloveBox)
        trunk = false,
        -- built in white only. h/s/v: the skin's own, written by convert.py build. Same order and append-only rules as
        -- above.
        colors = {
            { name = "White", h = 0.603, s = 0.496, v = 0.941 },
        },
    },
    -- Roadster Rocket (2026, the next-gen Roadster's top trim: one seat, cold-gas thrusters, it flies;
    -- references/roadster2.md, temp/plan-next-1114/specs-roadster.md A1)
    ["Base.MinidoracatTesla_Roadster2"] = {
        model = "Roadster2",
        appCar = "app_car_roadster2_",
        -- the port behind the wing at the left rear corner (Not a Tesla App #4850 "The Charge Port Hides Behind the
        -- Wing"); z: the port measured in game (hud-sp r2b-hud 0ed544c5: 0.692 settled, parked and after the drive)
        plug = { item = "Base.MinidoracatTesla_CablePlugRoadster2", z = 0.69 },
        -- Tesla gives no low voltage battery size: the Model Y's 15.5 V, 6.9 Ah
        v12Kwh = 15.5 * 6.9 / 1000,
        -- the Model Y coefficients x 150 / 78.4: a full pack still drives one vanilla tank's distance
        idleKw = 0.0719 * T.DRIVE_SCALE,
        kwPerKmh = 0.01094 * T.DRIVE_SCALE,
        massKg = 1700, -- "just under 1,700 kilos" (third party, roadster2.md)
        dcKw = 500, -- V4 Supercharger (third party quoting Moravy)
        regenEff = 0.6,
        -- Chill at the other cars' 0-100 km/h (15.8 s): 2900 measured 14.04 s on this body (feel-sp r2int-feel,
        -- 2026-11-24), 0-100 about mass / force, so 2900 x 14.04 / 15.8
        chillForce = 2580,
        butterfly = true, -- butterfly doors like the Cybercab's: the app opens both
        frunk = false, -- "No Frunk, Because the Front Is a Giant Wing" (Not a Tesla App #4850), template SoloNoFrunk
        wing = true, -- the active rear wing (part TeslaWing): app, HUD, radial and the charge port behind it
        -- the cold-gas thrusters (Thruster.lua T.Thruster.DEFAULTS but its own inertia: flight PoC IC segment on this
        -- body, r2int-ic 2026-11-24)
        thruster = { inertia = { f = 0.300, r = 1.134, u = 1.285 } },
        seatless = { DoorFrontRight = true }, -- one seat (a 400 L air tank in the passenger's place)
        -- the clips its build animates (cars/roadster2.py DOORS): butterfly doors 2 s at rate 4.0 (wait 0.85 so the door
        -- clears the rider before climbing), the trunk lid (the rear glass) 1 s, the wing 1.5 s (no shell bit: E2E reads it)
        doorClip = { DoorFrontLeft = 2.0, DoorFrontRight = 2.0, TrunkDoor = 1.0, TeslaWing = 1.5 },
        doorRate = { DoorFrontLeft = 4.0, DoorFrontRight = 4.0 }, -- cars/roadster2.py DOOR_RATE
        doorWait = { DoorFrontLeft = 0.85 },
        -- one colour (tesla.com/roadster: Ano White). h/s/v written by convert.py build (CAR=roadster2) from the skin. Same
        -- order and append-only rules as above.
        colors = {
            { name = "AnoWhite", h = 0.625, s = 0.51, v = 0.867 },
        },
    },
}

-- Index into a colors table, drawn by each entry's weight (none = 1: the Model Y and Model 3 paints stay even)
function T.pickColor(colors)
    local total = 0
    for _, c in ipairs(colors) do total = total + (c.weight or 1) end
    local r = ZombRand(total)
    for i, c in ipairs(colors) do
        r = r - (c.weight or 1)
        if r < 0 then return i end
    end
    return #colors
end

-- Pack items: exact kWh. Item MaxCapacity is an int (Item.java:2502-2503), so it is rounded up and the exact value
-- lives here. Model Y Performance 78.4 kWh and Model 3 Performance (TSL7000BEVBA5) 78.4 kWh are China MIIT filings
-- (Tesla publishes no kWh for them, references/vehicle-battery.md), the latter purchase-tax exemption catalogue batch 6
-- (2024 No. 11); Cyberbeast 123 kWh is Tesla's own figure (tesla.com Cybertruck page 2026-10-30, Powershare).
T.Packs = {
    ["Base.MinidoracatTesla_ModelYBattery"] = 78.4,
    ["Base.MinidoracatTesla_Model3Battery"] = 78.4,
    ["Base.MinidoracatTesla_CybertruckBattery"] = 123,
    -- Model S Plaid: Tesla publishes no kWh; EV Database's nominal 100 kWh (ev-database.org car 3384)
    ["Base.MinidoracatTesla_ModelSBattery"] = 100,
    -- Model X Plaid: EV Database's nominal 100 kWh (Tesla publishes none)
    ["Base.MinidoracatTesla_ModelXBattery"] = 100,
    -- Model Y L: 82.0 kWh, China MIIT filing as reported by the press (Tesla publishes none)
    ["Base.MinidoracatTesla_ModelYLBattery"] = 82,
    -- Roadster 2.5: 56 kWh (tesla.com 2013 battery page)
    ["Base.MinidoracatTesla_RoadsterBattery"] = 56,
    -- Cybercab: 47.6 kWh, the EPA filing's 326 V x 146 Ah
    ["Base.MinidoracatTesla_CybercabBattery"] = 47.6,
    -- Semi Long Range: 822 kWh, the ERG's pack (temp/plan-semi-1117/specs.md 1)
    ["Base.MinidoracatTesla_SemiBattery"] = 822,
    -- Roadster Rocket: 150 kWh (third party: Not a Tesla App; Tesla publishes none)
    ["Base.MinidoracatTesla_Roadster2Battery"] = 150,
}

-- Tesla display names for vanilla text keys: vanilla key -> Tesla key. Read by client/MinidoracatTesla/PartNames.lua
-- (the vanilla mechanics window, radial menu and container buttons, for Teslas only), the HUD and the phone app.
T.PartNames = {
    IGUI_VehiclePartGasTank = "IGUI_MinidoracatTesla_Part_GasTank",
    IGUI_VehiclePartEngine = "IGUI_MinidoracatTesla_Part_Engine",
    IGUI_VehiclePartBattery = "IGUI_MinidoracatTesla_Part_Battery",
    IGUI_VehiclePartHeater = "IGUI_MinidoracatTesla_Part_Heater",
    IGUI_VehiclePartEngineDoor = "IGUI_MinidoracatTesla_Part_EngineDoor",
    IGUI_VehiclePartTruckBed = "IGUI_MinidoracatTesla_Part_TruckBed",
    IGUI_VehiclePartTrunkDoor = "IGUI_MinidoracatTesla_Part_TrunkDoor",
    IGUI_VehiclePartCatengine = "IGUI_MinidoracatTesla_PartCat_engine", -- category header (ISVehicleMechanics.lua:59)
    Tooltip_outoffuel = "IGUI_MinidoracatTesla_OutOfCharge",        -- empty GasTank (:1085, :1265)
    IGUI_EnginePower = "IGUI_MinidoracatTesla_MotorPower",           -- header "Engine Power: N hp" (:1178)
    IGUI_Vehicle_EngineLoudness = "IGUI_MinidoracatTesla_MotorLoudness", -- drive unit detail (:1325-1327)
    IGUI_Vehicle_EngineQuality = "IGUI_MinidoracatTesla_MotorQuality",
    IGUI_OpenHood = "IGUI_MinidoracatTesla_OpenFrunk",               -- outside radial menu (ISVehicleMenu.lua:318-337)
    IGUI_CloseHood = "IGUI_MinidoracatTesla_CloseFrunk",
    IGUI_LockHood = "IGUI_MinidoracatTesla_LockFrunk",
    IGUI_UnlockHood = "IGUI_MinidoracatTesla_UnlockFrunk",
}
-- per car, on top of T.PartNames (vehicle script full name -> vanilla or Tesla key -> this car's key); the phone app's
-- lid texts go through it too (PhoneApp.lua carKey)
T.CarPartNames = {
    -- a sedan's trunk lid, not a liftgate (Model 3 owner's manuals; the Model Y keeps Liftgate)
    ["Base.MinidoracatTesla_Model3"] = {
        IGUI_VehiclePartTrunkDoor = "IGUI_MinidoracatTesla_Part_TrunkLid",
        IGUI_MinidoracatTesla_App_Trunk = "IGUI_MinidoracatTesla_App_TrunkLid",
        IGUI_MinidoracatTesla_App_Done_trunk = "IGUI_MinidoracatTesla_App_Done_trunkLid",
        IGUI_MinidoracatTesla_App_Done_trunk_on = "IGUI_MinidoracatTesla_App_Done_trunkLid_on",
        IGUI_MinidoracatTesla_App_Done_trunk_off = "IGUI_MinidoracatTesla_App_Done_trunkLid_off",
        IGUI_MinidoracatTesla_Tip_AppLock = "IGUI_MinidoracatTesla_Tip_AppLockLid",
        IGUI_MinidoracatTesla_Tip_AppUnlock = "IGUI_MinidoracatTesla_Tip_AppUnlockLid",
        IGUI_MinidoracatTesla_Tip_AppTrunk = "IGUI_MinidoracatTesla_Tip_AppTrunkLid",
        IGUI_MinidoracatTesla_App_ControlsSub = "IGUI_MinidoracatTesla_App_ControlsSubLid",
    },
    -- Cybertruck owner's manual: Tailgate, Cargo Bed (the tonneau cover is its own part, IGUI_VehiclePartTrunkTonneau);
    -- the app's lock texts name the tonneau too (it locks with the car, Core.lua T.LIDS)
    ["Base.MinidoracatTesla_Cybertruck"] = {
        IGUI_VehiclePartTrunkDoor = "IGUI_MinidoracatTesla_Part_Tailgate",
        IGUI_VehiclePartTruckBed = "IGUI_MinidoracatTesla_Part_CargoBed",
        IGUI_MinidoracatTesla_App_Trunk = "IGUI_MinidoracatTesla_App_Tailgate",
        IGUI_MinidoracatTesla_App_Done_trunk = "IGUI_MinidoracatTesla_App_Done_tailgate",
        IGUI_MinidoracatTesla_App_Done_trunk_on = "IGUI_MinidoracatTesla_App_Done_tailgate_on",
        IGUI_MinidoracatTesla_App_Done_trunk_off = "IGUI_MinidoracatTesla_App_Done_tailgate_off",
        IGUI_MinidoracatTesla_Tip_AppLock = "IGUI_MinidoracatTesla_Tip_AppLockCybertruck",
        IGUI_MinidoracatTesla_Tip_AppUnlock = "IGUI_MinidoracatTesla_Tip_AppUnlockCybertruck",
        IGUI_MinidoracatTesla_Tip_AppTrunk = "IGUI_MinidoracatTesla_Tip_AppTailgate",
        IGUI_MinidoracatTesla_App_ControlsSub = "IGUI_MinidoracatTesla_App_ControlsSubCybertruck",
    },
    -- Model X owner's manual: the rear doors are the falcon wing doors (p.31-33)
    ["Base.MinidoracatTesla_ModelX"] = {
        IGUI_VehiclePartDoorRearLeft = "IGUI_MinidoracatTesla_Part_FalconWingLeft",
        IGUI_VehiclePartDoorRearRight = "IGUI_MinidoracatTesla_Part_FalconWingRight",
        IGUI_MinidoracatTesla_App_ControlsSub = "IGUI_MinidoracatTesla_App_ControlsSubModelX",
    },
    -- Roadster 2.5 owner's manual: Trunk (4-6), Hood (8-3), Removable roof (7-9; the part's own name,
    -- IGUI_VehiclePartSoftTop); the app's lock texts name the soft top too (it locks with the car, Core.lua T.LIDS)
    ["Base.MinidoracatTesla_Roadster"] = {
        IGUI_VehiclePartTrunkDoor = "IGUI_MinidoracatTesla_Part_TrunkLid",
        IGUI_MinidoracatTesla_App_Trunk = "IGUI_MinidoracatTesla_App_TrunkLid",
        IGUI_MinidoracatTesla_App_Done_trunk = "IGUI_MinidoracatTesla_App_Done_trunkLid",
        IGUI_MinidoracatTesla_App_Done_trunk_on = "IGUI_MinidoracatTesla_App_Done_trunkLid_on",
        IGUI_MinidoracatTesla_App_Done_trunk_off = "IGUI_MinidoracatTesla_App_Done_trunkLid_off",
        IGUI_MinidoracatTesla_Tip_AppLock = "IGUI_MinidoracatTesla_Tip_AppLockRoadster",
        IGUI_MinidoracatTesla_Tip_AppUnlock = "IGUI_MinidoracatTesla_Tip_AppUnlockRoadster",
        IGUI_MinidoracatTesla_Tip_AppTrunk = "IGUI_MinidoracatTesla_Tip_AppTrunkLid",
        IGUI_MinidoracatTesla_App_ControlsSub = "IGUI_MinidoracatTesla_App_ControlsSubRoadster",
        IGUI_VehiclePartTeslaRoofRack = "IGUI_MinidoracatTesla_Part_LuggageRack",
    },
    -- Cybercab rider guide: Trunk (p.7), Hood (p.4: "not equipped with a front trunk. The hood cannot be opened"), the
    -- doors. The hood keeps vanilla's own words in every language (ours say frunk lid in some); the app has no frunk
    ["Base.MinidoracatTesla_Cybercab"] = {
        IGUI_VehiclePartTrunkDoor = "IGUI_MinidoracatTesla_Part_TrunkLid",
        IGUI_VehiclePartEngineDoor = "IGUI_VehiclePartEngineDoor",
        IGUI_OpenHood = "IGUI_OpenHood",
        IGUI_CloseHood = "IGUI_CloseHood",
        IGUI_LockHood = "IGUI_LockHood",
        IGUI_UnlockHood = "IGUI_UnlockHood",
        IGUI_MinidoracatTesla_App_Trunk = "IGUI_MinidoracatTesla_App_TrunkLid",
        IGUI_MinidoracatTesla_App_Done_trunk = "IGUI_MinidoracatTesla_App_Done_trunkLid",
        IGUI_MinidoracatTesla_App_Done_trunk_on = "IGUI_MinidoracatTesla_App_Done_trunkLid_on",
        IGUI_MinidoracatTesla_App_Done_trunk_off = "IGUI_MinidoracatTesla_App_Done_trunkLid_off",
        IGUI_MinidoracatTesla_Tip_AppLock = "IGUI_MinidoracatTesla_Tip_AppLockLid",
        IGUI_MinidoracatTesla_Tip_AppUnlock = "IGUI_MinidoracatTesla_Tip_AppUnlockLid",
        IGUI_MinidoracatTesla_Tip_AppTrunk = "IGUI_MinidoracatTesla_Tip_AppTrunkLid",
        IGUI_MinidoracatTesla_App_ControlsSub = "IGUI_MinidoracatTesla_App_ControlsSubCybercab",
    },
    -- Roadster Rocket: no front trunk (the front is one big wing), the hood keeps vanilla's words as the Cybercab's;
    -- a trunk lid behind the seat (Not a Tesla App #4850)
    ["Base.MinidoracatTesla_Roadster2"] = {
        IGUI_VehiclePartTrunkDoor = "IGUI_MinidoracatTesla_Part_TrunkLid",
        IGUI_VehiclePartEngineDoor = "IGUI_VehiclePartEngineDoor",
        IGUI_OpenHood = "IGUI_OpenHood",
        IGUI_CloseHood = "IGUI_CloseHood",
        IGUI_LockHood = "IGUI_LockHood",
        IGUI_UnlockHood = "IGUI_UnlockHood",
        IGUI_MinidoracatTesla_App_Trunk = "IGUI_MinidoracatTesla_App_TrunkLid",
        IGUI_MinidoracatTesla_App_Done_trunk = "IGUI_MinidoracatTesla_App_Done_trunkLid",
        IGUI_MinidoracatTesla_App_Done_trunk_on = "IGUI_MinidoracatTesla_App_Done_trunkLid_on",
        IGUI_MinidoracatTesla_App_Done_trunk_off = "IGUI_MinidoracatTesla_App_Done_trunkLid_off",
        IGUI_MinidoracatTesla_Tip_AppLock = "IGUI_MinidoracatTesla_Tip_AppLockLid",
        IGUI_MinidoracatTesla_Tip_AppUnlock = "IGUI_MinidoracatTesla_Tip_AppUnlockLid",
        IGUI_MinidoracatTesla_Tip_AppTrunk = "IGUI_MinidoracatTesla_Tip_AppTrunkLid",
        IGUI_MinidoracatTesla_App_ControlsSub = "IGUI_MinidoracatTesla_App_ControlsSubRoadster2",
        IGUI_VehiclePartTeslaRoofRack = "IGUI_MinidoracatTesla_Part_RoofBox",
    },
    -- Semi: three axles on four physics wheels (references/semi.md 1): the RearLeft wheel's tire, brake and suspension
    -- are the whole middle axle's, the RearRight wheel's the whole rear axle's; SeatFrontLeft the centre driver's seat
    -- (vanilla's key says so), SeatFrontRight the jump seat behind it on the right. No front or rear trunk (Specs
    -- frunk, trunk false): the hood keeps vanilla's own words in every language (ours say frunk lid in some), as the
    -- Cybercab's; the app's lock texts and the controls page name only what it has (two doors; flash and honk,
    -- PhoneApp.lua GRID)
    ["Base.MinidoracatTesla_Semi"] = {
        IGUI_VehiclePartTireRearLeft = "IGUI_MinidoracatTesla_Part_TireMidAxle",
        IGUI_VehiclePartTireRearRight = "IGUI_MinidoracatTesla_Part_TireRearAxle",
        IGUI_VehiclePartBrakeRearLeft = "IGUI_MinidoracatTesla_Part_BrakeMidAxle",
        IGUI_VehiclePartBrakeRearRight = "IGUI_MinidoracatTesla_Part_BrakeRearAxle",
        IGUI_VehiclePartSuspensionRearLeft = "IGUI_MinidoracatTesla_Part_SuspensionMidAxle",
        IGUI_VehiclePartSuspensionRearRight = "IGUI_MinidoracatTesla_Part_SuspensionRearAxle",
        IGUI_VehiclePartSeatFrontRight = "IGUI_MinidoracatTesla_Part_JumpSeat",
        IGUI_VehiclePartEngineDoor = "IGUI_VehiclePartEngineDoor",
        IGUI_OpenHood = "IGUI_OpenHood",
        IGUI_CloseHood = "IGUI_CloseHood",
        IGUI_LockHood = "IGUI_LockHood",
        IGUI_UnlockHood = "IGUI_UnlockHood",
        IGUI_MinidoracatTesla_Tip_AppLock = "IGUI_MinidoracatTesla_Tip_AppLockSemi",
        IGUI_MinidoracatTesla_Tip_AppUnlock = "IGUI_MinidoracatTesla_Tip_AppUnlockSemi",
        IGUI_MinidoracatTesla_App_ControlsSub = "IGUI_MinidoracatTesla_App_ControlsSubSemi",
    },
}
-- the Tesla key for a key on this car (script full name), or nil
function T.partNameKey(script, key)
    local car = T.CarPartNames[script]
    return car and car[key] or T.PartNames[key]
end

local PREFIX = "[" .. T.MOD_ID .. "] "
function T.log(msg)
    print(PREFIX .. tostring(msg))
end

function T.hours()
    return getGameTime():getWorldAgeHours() -- GameTime.java:901
end

local function sandbox(name, default)
    local s = SandboxVars and SandboxVars.MinidoracatTesla
    local v = s and s[name]
    if type(v) ~= "number" then return default end
    return v
end
function T.rangeMul() return math.max(0.25, math.min(10, sandbox("RangeMultiplier", 1))) end
-- electrical wear multiplier on the drive pack (sandbox BatteryWearMultiplier, 0-10, default 1; Battery.lua B.set/B.wear)
function T.wearMul() return math.max(0, math.min(10, sandbox("BatteryWearMultiplier", 1))) end
-- share of nominal pack capacity lost as condition approaches 0% (sandbox BatteryCapacityLoss, 0-1, default 0.5; B.capacity)
function T.capLoss() return math.max(0, math.min(1, sandbox("BatteryCapacityLoss", 0.5))) end
-- vanilla sandbox Gas Consumption (CarGasConsumption 0-100, default 1; SandboxOptions.java:184) multiplies the petrol a
-- running engine burns, idling too (Vehicles.lua:485); the drive and summon draw follow it the same way (user
-- 2026-10-29). Unreadable: 1.
function T.gasMul()
    local v = SandboxVars and SandboxVars.CarGasConsumption
    if type(v) ~= "number" then return 1 end
    return math.max(0, math.min(100, v))
end
-- the drive and summon draw (idle included) as a multiple of the calibration (Battery.lua); 0 = driving is free
function T.driveMul() return T.gasMul() / T.rangeMul() end
function T.chargeMul() return math.max(0.1, math.min(10, sandbox("ChargeSpeedMultiplier", 1))) end
-- generator fuel per kWh as a multiple of the default (sandbox ChargeFuelMultiplier, user 2026-10-29; Chargers.lua
-- T.fuelPerKwh); a PSR or ISA battery bank's Ah per kWh too (server Solar.lua S.ahPerKwh)
function T.chargeFuelMul() return math.max(0, math.min(10, sandbox("ChargeFuelMultiplier", 1))) end
-- % of the long parking lots that get a Semi, and again a trailer at twice it (sandbox SemiSpawnChance, SemiSpawn.lua); 0 = none
function T.semiSpawnPct() return math.max(0, math.min(100, sandbox("SemiSpawnChance", 1.5))) end
-- the same for each of the other trailers (sandbox SemiOtherTrailersSpawnChance); 0 with the Semi's own at 0 too: a
-- server that turned these trucks off before the other trailers existed stays without
function T.semiOtherSpawnPct()
    return T.semiSpawnPct() > 0 and math.max(0, math.min(100, sandbox("SemiOtherTrailersSpawnChance", 1.5))) or 0
end
T.Camp = T.Camp or {}
-- Camp Mode low-battery limit (sandbox CampMinBattery, 10-20 %; Tesla's Low Power Mode setting has the same range)
function T.Camp.minPct() return math.max(10, math.min(20, sandbox("CampMinBattery", 20))) end

function T.spec(vehicle)
    return vehicle and T.Specs[vehicle:getScriptName()] or nil -- BaseVehicle.java:1621 (full name, :1540)
end
function T.isTesla(vehicle) return T.spec(vehicle) ~= nil end
-- a Tesla the engine is building right now (server/Spawned.lua: OnSpawnVehicleStart on a car not created yet): its
-- keyId and part modData are the spawn's own until the caller is done (Pack & Throw writes the saved ones right after,
-- issue #20). In single-player also a car from the save until its chunk is in: its parts may still be swapped (issue
-- #21). The load handlers skip it, but Thruster.onLoad (why: there); Spawned.lua runs them all once on its final state.
-- Always false on a client.
T.justBuilt = {}
function T.newSpawn(v) return T.justBuilt[v] ~= nil end
-- the car has a front trunk (Specs frunk ~= false; spec = a T.Specs entry or nil): the frunk, and the hood on the
-- dashboard's car picture and in the app, are this car's
function T.hasFrunk(spec) return spec == nil or spec.frunk ~= false end
-- the car has a rear trunk (Specs trunk ~= false): the liftgate on the dashboard's car picture, in the app and the
-- `liftgate` command
function T.hasTrunk(spec) return spec == nil or spec.trunk ~= false end
-- reference clip seconds a part anim clock advances this update: 1/60 x 0.8 x the unmodded multiplier
-- (BaseVehicle.java:3932-3938), which carries the game speed (GameTime.java:1018-1022): fast forward runs it sooner,
-- a pause holds it. Timers that wait on a door count on this clock against T.doorSwing(vehicle, id).
T.DOOR_RATE = 2.5 -- default vehicle script anim rate (scripts/blender/common/pzveh.py DOOR_RATE)
function T.clipStep() return 0.8 / 60 * getGameTime():getUnmoddedMultiplier() end
-- swing duration of part `id` on `vehicle` in T.clipStep()'s reference clock (Blender clip / script anim rate)
function T.doorSwing(vehicle, id)
    local s = T.spec(vehicle)
    local clip = s and s.doorClip and s.doorClip[id] or 0.8
    local rate = s and s.doorRate and s.doorRate[id] or T.DOOR_RATE
    return clip / rate
end

-- ---- battery readers (any side) ----
local B = T.Battery
T.DCDC_MIN_PCT = 5   -- the drive pack keeps the 12V topped up while it holds at least this much
B.WEAR_PER_PACK = 1  -- condition points worn per nominal pack's kWh discharged at BatteryWearMultiplier = 1
function B.part(vehicle)
    if not T.isTesla(vehicle) then return nil end
    local part = vehicle:getPartById(T.BATTERY_PART)
    if part and part:getContainerContentType() == T.CONTENT_TYPE then return part end
    return nil
end
-- factory capacity of the fitted pack (kWh, T.Packs); 0 without a pack item
function B.nominal(part)
    local item = part and part:getInventoryItem()
    if not item then return 0 end
    return T.Packs[item:getFullType()] or part:getContainerCapacity() -- VehiclePart.java:349-361
end
function B.usable(part)
    return part ~= nil and part:getInventoryItem() ~= nil and part:getCondition() > 0
end
function B.dead(part)
    return part ~= nil and part:getInventoryItem() ~= nil and part:getCondition() <= 0
end
-- deny code for a pack that failed a level check: PACK_DEAD at 0% condition, else the caller's low-battery code
function B.lowWhy(part, fallback)
    return B.dead(part) and "PACK_DEAD" or fallback
end
-- capped at the effective pack size: vanilla repair() (admin / debug "repair", E2E probe spawns) fills the tank to the
-- item's whole-number MaxCapacity (VehiclePart.java:989-992), 79 for a 78.1 kWh pack, and nothing writes it back
-- until the next Battery.set; uncapped, that first write looked like 0.9 kWh spent on whatever it was for
function B.kwh(part) return part and math.min(part:getContainerContentAmount(), B.capacity(part)) or 0 end -- VehiclePart.java:375
-- effective capacity (kWh): nominal scaled down by condition and BatteryCapacityLoss; 0 when missing or at 0% condition
function B.capacity(part)
    local nom = B.nominal(part)
    if nom <= 0 then return 0 end
    local cond = part:getCondition()
    if cond <= 0 then return 0 end
    return nom * (1 - T.capLoss() * (1 - math.min(100, cond) / 100))
end
function B.pct(part)
    local cap = B.capacity(part)
    if cap <= 0 then return 0 end
    return math.max(0, math.min(100, B.kwh(part) * 100 / cap))
end
-- Plugged in and the charger has power (grid or a running generator, chg.power from the last settle, also while full
-- or stopped): the car's own loads (motor standby, climate, camp, 12V, sentry) run on the charger, not the pack. Model Y
-- owner's manual, Charging Instructions: "when Model Y is parked and plugged in ... it uses energy from the charging
-- equipment instead of the battery". Writers: server Battery.lua B.draw. A dead pack (0% condition) never passes.
function B.onCharger(part)
    if not B.usable(part) then return false end
    local chg = part:getModData().chg
    return chg ~= nil and chg.power ~= nil
end

-- km per kWh at the reference speed. Consumption is per game minute (like vanilla Vehicles.Update.GasTank),
-- so distance per game minute depends on DayLength: real seconds per game minute = minutesPerDay*60/1440
-- (GameTime.java:946). 1 km = 1000 tiles (getCurrentSpeedKmHour is tiles per real second * 3.6).
-- nil = no range limit (Gas Consumption 0, driving takes no charge): the HUD draws "∞ km", texts say "--"
-- (UIFont.Small has no ∞, media/fonts/*.fnt).
T.REF_KMH = 50 -- the calibration speed
function T.secPerGameMin() return getGameTime():getMinutesPerDay() * 60 / 1440 end
function T.kmPerKwh(vehicle)
    local s = T.spec(vehicle)
    if not s then return 0 end
    local mul = T.driveMul()
    if mul <= 0 then return nil end
    local kmPerMin = T.REF_KMH / 3600 * T.secPerGameMin()
    local kwhPerMin = (s.idleKw + s.kwPerKmh * T.REF_KMH * T.towMul(vehicle)) / 60
    return kmPerMin / kwhPerMin / mul
end
-- Towing: the drive term (not idle) costs 1 + 2 x towed mass / own mass, at most 3 (user 2026-10-31, towMul = mass).
-- The manuals only say range "can decrease significantly"; MotorTrend's Model Y with a trailer about half its weight
-- used about 2x the energy. getMass counts parts and cargo (BaseVehicle.java:9046-9063): measured (features-sp
-- tesla-feat-1101b) Model Y 1122, small trailer 277 -> x1.49, CarNormal 1112 -> x2.98. The client has the link
-- (VehicleTowingAttachPacket) and the masses, so the HUD and the app show the same range the server bills. A
-- VirtualVehicle (SP, unloaded) tows nothing.
T.TOW_MAX = 3
function T.towMul(vehicle)
    local t = vehicle.getVehicleTowing and vehicle:getVehicleTowing() -- BaseVehicle.java:9918
    if not t then return 1 end
    return math.min(T.TOW_MAX, 1 + 2 * t:getMass() / math.max(1, vehicle:getMass()))
end
-- Chill (owner's manuals: "Limits acceleration for a smooth and gentle ride"; top speed unchanged): the engine force
-- while on, one value for every car (Chill takes about 7 s to 60 mph on each model, about 2.2x a Model Y Performance's
-- 3.3 s). Calibration knob: E2E feel-sp 0-100 km/h, Model Y 6260 -> 7.19 s, 3300 -> 14.75 s, 2800 -> 17.60 s
-- (tesla-chill-1101a); 3100 -> 15.78 s = 2.19x, Cybertruck at 3100 16.02 s, top speed 122 as before (tesla-chill-1101b).
-- A car whose script force is not above it has its own in Specs chillForce (Battery.lua B.setForce).
T.CHILL_FORCE = 3100
-- DC fast charging curve (Supercharger, plan-chargers-1028 design's 250 kW table normalised): charge % -> share of
-- the peak, linear in between. Model Y 10->90 % 36.4 game minutes, 0->100 % 63.6; Cybertruck at 325 kW 10->90 % 44.0
-- (harness test_charging.lua "DC curve").
T.DC_CURVE = { { 0, 0.80 }, { 5, 1.00 }, { 15, 1.00 }, { 30, 0.78 }, { 40, 0.64 }, { 50, 0.512 }, { 60, 0.408 },
    { 70, 0.32 }, { 80, 0.232 }, { 90, 0.144 }, { 100, 0.032 } }
function B.dcShare(pct)
    local c = T.DC_CURVE
    if pct <= c[1][1] then return c[1][2] end
    for i = 2, #c do
        local a, b = c[i - 1], c[i]
        if pct <= b[1] then return a[2] + (b[2] - a[2]) * (pct - a[1]) / (b[1] - a[1]) end
    end
    return c[#c][2]
end
-- kW flowing into a pack of cap kWh holding kwh, on cable record chg: chg.kw is the source's limit (the charger, or a
-- Cybertruck's share); a DC charger's (chg.peak, Charging.lua C.start) also follows the curve.
function B.chargeKwAt(chg, cap, kwh)
    local kw = chg.kw or 0
    if not chg.peak or cap <= 0 then return kw end
    return math.min(kw, chg.peak * B.dcShare(kwh * 100 / cap))
end
-- Charging from kwh for at most `hours`, never past toKwh: kWh added, hours it took. AC (no chg.peak): chg.kw flat.
-- DC: the kW at the middle of each 1 % step all through it (so a partial step and B.chargeHours agree), at most
-- about 100 steps.
function B.chargeGain(chg, cap, kwh, hours, toKwh)
    local need = math.max(0, toKwh - kwh)
    if hours <= 0 or need <= 0 then return 0, 0 end
    if not chg.peak or cap <= 0 then
        local kw = chg.kw or 0
        if kw <= 0 then return 0, 0 end
        local g = kw * hours
        if g >= need then return need, need / kw end
        return g, hours
    end
    local step, to = cap / 100, math.min(toKwh, cap)
    local k, h = kwh, 0
    while k < to - 1e-9 do
        local i = math.floor(k / step + 1e-9)
        local nxt = math.min(to, (i + 1) * step)
        local kw = B.chargeKwAt(chg, cap, (i + 0.5) * step)
        if kw <= 0 then break end
        local dh = (nxt - k) / kw
        if h + dh >= hours then return k + kw * (hours - h) - kwh, hours end
        k, h = nxt, h + dh
    end
    return k - kwh, h
end
-- hours to charge from kwh to toKwh (0 when nothing flows)
function B.chargeHours(chg, cap, kwh, toKwh)
    local _, h = B.chargeGain(chg, cap, kwh, math.huge, toKwh)
    return h
end

-- Charge projection between server settlements: the charge since chg.last on the same curve the server books
-- (B.chargeGain, Charging.lua C.settle), capped at the target (architecture §4). The HUD, the charge card and the
-- phone app's record (Remote.lua) all show this, so they agree.
function B.chargeEstimate(part, chg, now)
    local cap = B.capacity(part)
    local kwh = B.kwh(part)
    local target = (chg.target or 100) * cap / 100
    local added = chg.added or 0
    if not chg.paused and chg.kw and chg.last and now > chg.last then
        local gain = B.chargeGain(chg, cap, kwh, now - chg.last, target)
        kwh = kwh + gain
        added = added + gain
    end
    return kwh, added, B.chargeHours(chg, cap, kwh, target), cap
end

-- math.huge with charge left when driving takes none (Gas Consumption 0); an empty pack still cannot start
function T.rangeKm(vehicle)
    local part = B.part(vehicle)
    if not part then return 0 end
    local kwh, k = B.kwh(part), T.kmPerKwh(vehicle)
    if not k then return kwh > 0 and math.huge or 0 end
    return kwh * k
end

-- "Stopped" for Park-only actions (plug in, power off, liftgate, camp): |speed| <= 1 km/h; the HUD shows N below
-- 1 km/h too. A remote driver's speed on the server is the client-reported jniSpeed (BaseVehicle.java:4312-4316); a car
-- with no driver has none there, nor on the clients that do not simulate it (:4366-4374), so a towed one asks the car in front as well.
T.STOP_KMH = 1
function T.stopped(vehicle)
    local front = vehicle:getVehicleTowedBy()
    return math.abs(vehicle:getCurrentSpeedKmHour()) <= T.STOP_KMH
        and (front == nil or math.abs(front:getCurrentSpeedKmHour()) <= T.STOP_KMH)
end

-- GasTank checkEngine (shared: isEngineWorking runs on clients too, VehicleParts.java:167-177, e.g. the radial
-- menu's start-engine slice ISVehicleMenu.lua:88-106). Empty pack = cannot start. A plugged-in car may start (powers
-- on in Park, owner's manual "Shifting"); CheckOperate keeps it from driving off. A running engine is checked once a
-- second (VehicleEngine.java:192-238, server / SP), but a start looks only at hasEnoughGasToRun (:310-324): a pack
-- that went to 0% with charge left (driving, or a VehicleManager key's start that skips Keys.lua) has that charge
-- cleared at the check that shuts the motor off, so the next start fails (B.check: server / SP only, once per pack).
function T.CheckEngine.Battery(vehicle, part)
    if B.check and B.dead(part) and part:getContainerContentAmount() > 0 then B.check(vehicle, part) end
    return B.usable(part) and vehicle:hasEnoughGasToRun()
end

-- GasTank checkOperate: the local driver's input reaches the car only while this is true (BaseVehicle.java:4670-4680
-- isOperational -> CarController.updateControls, called each frame for the local driver from IsoPlayer.java:4325-4341;
-- vanilla tires have the same per-frame hook, Vehicles.CheckOperate.Tire). Plugged in = no driving: "Model Y does not
-- shift out of Park while a charge cable is plugged in" (owner's manual, Shifting). MP driving physics run on the
-- driver's client, so this is where it is stopped; the server still unplugs a car that got away (Charging checkCable).
-- Plugged in, T.onPluggedDrive (client ChargerMenu.lua) brakes the car while a pedal is down and says why; with the
-- motor on it holds the input back only on the frames it renews the brake, so the controls stay live (a pedal held
-- since before the plug is braked too) and the brake key works; with it off, all the while unless the car rolls
-- forward over 5 km/h (issue #23). Cruise control presses the accelerator by itself (CarController.java:242-246):
-- switched off. A Roadster Rocket flying with its motor off: client Thruster.lua H.offHold keeps vanilla from starting
-- it again on W.
function T.CheckOperate.Battery(vehicle, part)
    local hold = T.Thruster and T.Thruster.offHold -- nil on a dedicated server
    if hold and hold(vehicle) then return false end
    if part:getModData().chg == nil then return true end
    if vehicle:isRegulator() then vehicle:setRegulator(false) end
    local f = T.onPluggedDrive
    return not (f and f(vehicle))
end

-- Frunk container test (both sides: inventory page on the client, transfers on the server). Same rule as
-- vanilla Vehicles.ContainerAccess.TruckBed (Vehicles.lua:24-34) with the frunk lid (EngineDoor) as the door.
function T.ContainerAccess.Frunk(vehicle, part, chr)
    if chr:getVehicle() then return false end
    if not vehicle:isInArea(part:getArea(), chr) then return false end
    return T.lidOpen(vehicle, "EngineDoor")
end

-- a lid (door part) counts as open when it is open, removed, or the car has none
function T.lidOpen(vehicle, id)
    local lid = vehicle:getPartById(id)
    if lid and lid:getDoor() and lid:getInventoryItem() then return lid:getDoor():isOpen() end
    return true
end
-- door parts that may stay open: the Roadster's soft top (a convertible drives and locks top down), the Roadster
-- Rocket's wing (it is up while charging and when the player raises it). The HUD's "close before driving" and
-- Walk-Away Door Lock (Keys.lua K.canAutoLock) skip them.
T.OPEN_OK = { SoftTop = true, TeslaWing = true }
T.LIDS = { TrunkDoor = true, EngineDoor = true, TrunkTonneau = true, SoftTop = true } -- lock with the car (Liftgate.lua)

-- Locked as the player means it: every cabin door that can lock is locked. A door that stands unlocked with a broken
-- lock cannot lock (K.setLocked skips it), so it does not hold the car at "unlocked" (vanilla areAllDoorsLocked asks
-- isLocked alone, BaseVehicle.java:9381-9390). No cabin door can lock (the Roadster Rocket's one seat door): the lids tell.
-- Returns locked, the first fitted door that cannot lock, the first of those standing open. No table: the HUD asks at 10 Hz.
-- Optional 2nd arg `skip`: the cabin/seatless door currently being closed in L.relock, so we do not count it as
-- unlocked against itself. Lids are never skipped (HUD asks at 10 Hz -> file-level helper, zero allocations).
local function checkDoor(part, skip, locked, any, broken, ajar)
    if not part or part == skip then return locked, any, broken, ajar end
    local door = part:getDoor()
    if door then
        if door:isLocked() then any = true
        elseif not door:isLockBroken() then locked = false
        elseif part:getInventoryItem() then
            broken = broken or part
            if door:isOpen() then ajar = ajar or part end
        end
    end
    return locked, any, broken, ajar
end

function T.lockState(vehicle, ...)
    local skip = ...
    local locked, any, broken, ajar = true, false, nil, nil
    for seat = 0, vehicle:getMaxPassengers() - 1 do
        locked, any, broken, ajar = checkDoor(vehicle:getPassengerDoor(seat), skip, locked, any, broken, ajar)
    end
    local spec = T.spec(vehicle)
    if spec and spec.seatless then
        for id in pairs(spec.seatless) do
            local p = vehicle:getPartById(id)
            if p and p:getInventoryItem() then
                locked, any, broken, ajar = checkDoor(p, skip, locked, any, broken, ajar)
            end
        end
    end
    if locked and not any then
        locked = false
        for id in pairs(T.LIDS) do
            local p = vehicle:getPartById(id)
            local d = p and p:getInventoryItem() and p:getDoor()
            if d and not d:isLockBroken() then
                if not d:isLocked() then return false, broken, ajar end
                locked = true
            end
        end
    end
    return locked, broken, ajar
end

-- Cybertruck bed, the vault (owner's manual p.60-61): from the rear (the bed's area) with the tailgate or the
-- tonneau open; from either side (area BedSide) with the tonneau open.
function T.ContainerAccess.Vault(vehicle, part, chr)
    if chr:getVehicle() then return false end
    if vehicle:isInArea(part:getArea(), chr) then return T.lidOpen(vehicle, "TrunkDoor") or T.lidOpen(vehicle, "TrunkTonneau") end
    return vehicle:isInArea("BedSide", chr) and T.lidOpen(vehicle, "TrunkTonneau")
end

-- roof racks (part TeslaRoofRack) and Model X's hitch rack (TeslaHitchRack): open, reached on foot, never from inside.
-- One over the cabin: from beside the doors (isInArea is false for an area the car lacks, BaseVehicle.java:8335-8339).
-- The Cybertruck's bed rack runs from over the rear doors to the bed's rear: from the rear doors' areas or the bed's
-- flanks (area BedSide, as the bed), not from the front doors. The Roadster's sits on the rear deck: from behind, as its
-- trunk. The Roadster Rocket's box is shut while the thrusters run (`busy`, server Thruster.lua)
function T.thrusting(vehicle)
    local bp = T.Battery.part(vehicle)
    local thr = bp and bp:getModData().thr
    return type(thr) == "table" and thr.busy ~= nil
end
local RACK_SIDES = { "SeatFrontLeft", "SeatFrontRight", "SeatRearLeft", "SeatRearRight" }
local RACK_AREAS = {
    ["Base.MinidoracatTesla_RoofRackBed"] = { "SeatRearLeft", "SeatRearRight", "BedSide" },
    ["Base.MinidoracatTesla_RoofRackRoadster"] = { "TruckBed" },
    ["Base.MinidoracatTesla_HitchRack"] = { "TeslaHitch" },
}
function T.ContainerAccess.RoofRack(vehicle, part, chr)
    if chr:getVehicle() or T.thrusting(vehicle) then return false end
    local item = part:getInventoryItem()
    for _, a in ipairs(item and RACK_AREAS[item:getFullType()] or RACK_SIDES) do
        if vehicle:isInArea(a, chr) then return true end
    end
    return false
end

-- the bull bar kit's roof basket (part TeslaArmor on Model 3 / Y / Y L / S): on foot from beside any door, the Y L's
-- middle row too (isInArea is false for an area the car lacks, BaseVehicle.java:8335-8339). The Inner kit has none, but
-- opens what another MOD left in the slot when it took a full basket off: else that kit never comes off either
-- (requireEmpty)
local BASKET_SIDES = { "SeatFrontLeft", "SeatFrontRight", "SeatMiddleLeft", "SeatMiddleRight", "SeatRearLeft", "SeatRearRight" }
function T.ContainerAccess.RoofBasket(vehicle, part, chr)
    if chr:getVehicle() then return false end
    local box = part:getItemContainer()
    if not T.Armor.outer(vehicle) and (not box or box:isEmpty()) then return false end
    for _, a in ipairs(BASKET_SIDES) do
        if vehicle:isInArea(a, chr) then return true end
    end
    return false
end

-- Semi trailer cargo init (each load, both sides). The box is sized from the part item's MaxCapacity, not the script, on
-- load (VehicleParts.setScript ends in setInventoryItem -> doInventoryItemStats, VehicleParts.java:362-365,
-- VehiclePart.java:184-190) and on a repair or a zombie hit; vanilla writes that MaxCapacity once on spawn
-- (Vehicles.lua:1181-1183) and the save keeps it (InventoryItem.java:1807-1809). Trailers spawned at 300 (through
-- 0.10.1) stayed 300 after the script went to 1000 (semicap-sp-loadA / -mp-checkA), so raise item and box here.
-- VehicleScript.Container has public fields and no getter (VehicleScript.java:2169-2176), hence the copy of the value.
T.SEMI_CARGO_CAP = 1000 -- = MinidoracatTesla_SemiTrailer.txt SemiTrailerCargo capacity (test_battery.lua checks)
T.Init = T.Init or {}
function T.Init.SemiCargo(vehicle, part)
    local item = part:getInventoryItem()
    if item and item:getMaxCapacity() < T.SEMI_CARGO_CAP then
        item:setMaxCapacity(T.SEMI_CARGO_CAP)
        part:setContainerCapacity(T.SEMI_CARGO_CAP)
    end
end

-- Cybertruck bed and glove box (each load, both sides): as SemiCargo above, an older car's item keeps the MaxCapacity it
-- spawned with (bed 110 through 0.14.0, GloveBox3 5 while the truck was type 3). Only that factory value is raised, once
-- (never lowered): any other item keeps its own, as vanilla sizes a fitted part from its item, so a smaller loot bed
-- fitted here is not made 130 by a reload and taken off again. A vanilla pickup's 110 bed counts as one of ours. Then the
-- engine sizes the box from the item and its condition (VehiclePart.doInventoryItemStats, VehiclePart.java:184-190: the
-- bed's conditionAffectsCapacity, the glove box full), as on load (BaseVehicle.java:811, 878).
T.CT_CAP = { TruckBed = 130, GloveBox = 10 } -- = MinidoracatTesla_Cybertruck.txt TruckBed capacity; vanilla GloveBox2
T.CT_OLD = { TruckBed = 110, GloveBox = 5 } -- the same parts through 0.14.0 (bed script 110, GloveBox3)
function T.Init.TruckCap(vehicle, part)
    local item, id = part:getInventoryItem(), part:getId()
    if item and T.CT_CAP[id] and item:getMaxCapacity() == T.CT_OLD[id] then
        item:setMaxCapacity(T.CT_CAP[id])
        part:doInventoryItemStats(item, part:getMechanicSkillInstaller())
    end
end

-- Same Z floor for outside commands: use getDebugZ() + 0.05 (BaseVehicle.java:3398-3410, 4207-4209) instead of getZ() (grounded at 0 even mid-air) or getSquare() (nil mid-air/unloaded).
function T.sameFloor(player, vehicle)
    return math.floor(player:getZ()) == math.floor(vehicle:getDebugZ() + 0.05)
end

-- ---- Pack & Throw (optional) ----
-- A capsule with a packed car, carried on the player, holds that car's cargo as real items: the engine's recursive
-- searches find it like the contents of a bag. It is the car's, not the player's: never counted, used up, moved or
-- swapped (issue #28). Asked at each use, not at load: load order is not guaranteed.
function T.isCargo(item)
    local P = MinidoracatPackThrow
    return P ~= nil and P.inCapsule ~= nil and P.inCapsule(item)
end
local function notCargo(item) return not T.isCargo(item) end
-- The items of this type on the player, bags included, the main inventory's first, without such cargo (Java list): all,
-- or the first `count` (the engine stops looking there).
function T.ownItems(chr, fullType, ...)
    local count = ...
    local inv, P = chr:getInventory(), MinidoracatPackThrow
    if P and P.inCapsule then
        if count then return inv:getSomeTypeEvalRecurse(fullType, notCargo, count) end
        return inv:getAllTypeEvalRecurse(fullType, notCargo)
    end
    if count then return inv:getSomeTypeRecurse(fullType, count) end
    return inv:getAllTypeRecurse(fullType)
end

-- ---- authorization ----
-- VehicleManager present: its canUse (server authoritative, client projection; MinidoracatVehicleManager_API.lua:141).
-- Otherwise: holds this car's key or the key is in the ignition (ISVehicleMenu.lua:96); the key card / phone key also
-- counts from a wallet or bag (Keys.lua; vanilla haveThisKeyId only sees loose keys and keyrings). A hotwired car counts
-- like a key in the ignition ("HOTWIRED", user 2026-10-28, decisions.md keyless rules): vanilla starts it without a key
-- (ISVehicleMenu.lua:100-101), so whoever sits in it already drives it. The flag is saved and synced to clients
-- (BaseVehicle.java:2659,2767,8594; network/fields/vehicle/VehicleProperties.java:19,54).
-- query (true): a pre-check, or sorting out something VehicleManager already decided, not the action itself: it answers
-- the same and records neither a DENY nor an ADMIN_BYPASS (0.15.0 on, its OwnershipSystem.lua O.allowsRecord; older
-- versions ignore it). Pass silent for TRACK polling. A command normally omits query, but without a valid
-- primary login we only query: do not record a DENY or ADMIN_BYPASS under another player's name.
function T.authorized(player, vehicle, perm, ...)
    local query, silent = ...
    if not player or not vehicle then return false, "NO_TARGET" end
    local api = MinidoracatVehicleManagerAPI
    if api and api.canUse then
        local unverified = (isServer() or isClient()) and not T.primaryLogin(player)
        local ok, why = api.canUse(player, vehicle, perm or "DRIVE", { mod = T.MODULE, query = unverified or query, silent = silent })
        if ok and why ~= "UNCLAIMED" and unverified then return false, "NOT_OWNER" end
        return ok, why
    end
    return T.ownRule(player, vehicle)
end
-- the "otherwise" above on its own: also for a car VehicleManager has no owner for ("UNCLAIMED", Upgrades.lua F.canSet)
function T.ownRule(player, vehicle)
    if SandboxVars and SandboxVars.VehicleEasyUse then return true, "EASY_USE" end
    if vehicle:isKeysInIgnition() or player:getInventory():haveThisKeyId(vehicle:getKeyId()) then return true, "KEY" end
    if T.Keys and T.Keys.card and (T.Keys.card(player, vehicle) or T.Keys.phoneKey(player, vehicle)) then return true, "KEY" end
    if vehicle:isHotwired() then return true, "HOTWIRED" end
    return false, "NO_KEY"
end
-- VehicleManager refusals that keep their own reason text (IGUI_MinidoracatTesla_Deny_<reason>); any other is NOT_OWNER
T.VM_REASONS = { RENT_LOCKED = true, FACTION_PAUSED = true, QUARANTINED = true }
-- VehicleManager refuses `player` every one of `codes` on this car: the reason to show (as T.mayUseCable: its rent /
-- faction / quarantine locks keep theirs, any other is NOT_OWNER); nil when one is granted, without VehicleManager, or on
-- an unclaimed car (canUse true, "UNCLAIMED"). MP client: its projection, so a pre-check; its server guard decides.
-- query: as T.authorized.
function T.vmRefusal(player, vehicle, codes, ...)
    local query = ...
    local api = MinidoracatVehicleManagerAPI
    if not (api and api.canUse) then return nil end
    local allow, adminAllow, denyCode, why
    for _, code in ipairs(codes) do
        local ok, w = T.authorized(player, vehicle, code, true)
        if ok then
            -- a grant of its own ends the search, as VehicleManager's canUseAny (ActionGuards.lua:104-118): asking
            -- the rest would log a DENY on a VehicleManager without query (before 0.15.0)
            if w ~= "ADMIN" then
                allow = code
                break
            end
            adminAllow = adminAllow or code
        elseif not why or (T.VM_REASONS[w] and not T.VM_REASONS[why]) then
            denyCode, why = code, w
        end
    end
    local pick = allow or adminAllow
    if pick then
        if not query then T.authorized(player, vehicle, pick) end
        return nil
    end
    if not query and denyCode then T.authorized(player, vehicle, denyCode) end
    return T.VM_REASONS[why] and why or "NOT_OWNER"
end

-- Admin: same capability VehicleManager uses (MinidoracatVehicleManager_OwnershipSystem.lua:192-195), on the role and the
-- connection both (Armor.lua A.mayRemove: either alone can read true for a player who no longer has it).
function T.isAdmin(player)
    if not isServer() or not player or not Capability then return false end
    local role = player:getRole()
    return role ~= nil and role:hasCapability(Capability.ManipulateVehicle)
        and checkPermissions(player, Capability.ManipulateVehicle) == true and T.primaryLogin(player) ~= nil
end

-- ---- server -> client ----
-- SP: sendServerCommand is a no-op off the server (LuaManager.java:8956-8960), so call the handler directly.
function T.send(player, cmd, args)
    if isServer() then
        sendServerCommand(player, T.MODULE, cmd, args or {})
    elseif not isClient() then
        local fn = T.ClientCommands[cmd]
        if fn then fn(args or {}) end
    end
end
-- `pn`: the player's split-screen slot on its machine (IsoPlayer getPlayerNum; on a server the index its client sent
-- when it connected, GameServer.java:2833,2858 <- ConnectPacket.java:43), so the client shows it over that player
function T.deny(player, reason, ...)
    local vid, part = ...
    T.send(player, "deny", { reason = reason, vid = vid, part = part, pn = player:getPlayerNum() })
end
function T.partText(vehicle, id)
    local key = "IGUI_VehiclePart" .. id
    return getTextOrNull(vehicle and T.partNameKey(vehicle:getScriptName(), key) or key) or getText(key)
end
-- Text of IGUI_MinidoracatTesla_Deny_<reason>; CAMP_LOW_BATTERY carries the sandbox limit as %1, NO_LINK the Bluetooth
-- range (Keys.btRange, this side's SandboxVars: the server sends the code only), BROKEN_LOCK the part name. A summon
-- refused by AutoDrive (Remote.lua ACT.summon) carries a whole translation key instead: AutoDrive's
-- "UI_MinidoracatAutoDrive_...", or VehicleManager's "IGUI_MVM_..." from its wrapper around startSummon. Tesla's own
-- reasons are bare CODES.
function T.denyText(reason, ...)
    local arg = ...
    if type(reason) == "string" and (reason:find("UI_", 1, true) == 1 or reason:find("IGUI_", 1, true) == 1) then
        return getText(reason)
    end
    local key = "IGUI_MinidoracatTesla_Deny_" .. tostring(reason)
    if reason == "CAMP_LOW_BATTERY" then return getText(key, tostring(T.Camp.minPct())) end
    if reason == "NO_LINK" then return getText(key, tostring(T.Keys.btRange())) end
    if reason == "BROKEN_LOCK" then return getText(key, arg or "") end
    return getText(key)
end

-- ---- line breaks (client layout: the phone app's wrapped lines, the radial menu's second line) ----
-- The family rules (pitfalls.md "self-written wrapping", "CJK code point ranges", "French punctuation"), copied from
-- MinidoracatUI TextWrap.cut (this mod does not require the UI framework). A line may end at a space or beside a CJK
-- character, not before closing punctuation (Japanese small kana, the long vowel mark) nor after an opening one; the
-- space before French ":;!?" or a middle dot (" · " joins two phrases: the dot ends the line, never starts one) and the
-- one between a number and a CJK unit ("2 マス") hold. Kahlua strings are UTF-16
-- units, the harness's Lua is UTF-8 bytes: cuts land on character boundaries in both. Numbers only (Kahlua cuts
-- non-ASCII literals). The app's old wrap took the last space in the right half: Japanese "...から 2 / マス...".
-- One difference from TextWrap: Hangul syllables break at spaces only, like Korean UIs do (keep-all); breaking them
-- anywhere cut words in two (E2E tesla-ctlang-1031n-ko: "...공급하 / 지 않습니다").
local UTF16 = (function() local ok, c = pcall(string.char, 256); return ok and string.byte(c) == 256 end)()
local ASTRAL = 0x10000
local function codeSet(codes) local t = {}; for _, c in ipairs(codes) do t[c] = true end; return t end
local NO_START = codeSet({ 0x21, 0x29, 0x2C, 0x2E, 0x3A, 0x3B, 0x3F, 0x5D, 0x7D, 0x2019, 0x201D, 0x2026,
    0x3001, 0x3002, 0x3005, 0x3009, 0x300B, 0x300D, 0x300F, 0x3011, 0x3015, 0x3017, 0x3019, 0x301B, 0x301C,
    0x309B, 0x309C, 0x309D, 0x309E, 0x30A0, 0x30FB, 0x30FD, 0x30FE,
    0xFF01, 0xFF05, 0xFF09, 0xFF0C, 0xFF0E, 0xFF1A, 0xFF1B, 0xFF1F, 0xFF3D, 0xFF5D, 0xFF5E, 0xFF61, 0xFF63, 0xFF64,
    0x3041, 0x3043, 0x3045, 0x3047, 0x3049, 0x3063, 0x3083, 0x3085, 0x3087, 0x308E, 0x3095, 0x3096,
    0x30A1, 0x30A3, 0x30A5, 0x30A7, 0x30A9, 0x30C3, 0x30E3, 0x30E5, 0x30E7, 0x30EE, 0x30F5, 0x30F6, 0x30FC })
local NO_END = codeSet({ 0x28, 0x5B, 0x7B, 0x2018, 0x201C, 0x3008, 0x300A, 0x300C, 0x300E, 0x3010, 0x3014, 0x3016,
    0x3018, 0x301A, 0x301C, 0x301D, 0xFF08, 0xFF3B, 0xFF5B, 0xFF5E, 0xFF62 })
-- the space before these holds (French ":;!?", a right guillemet, the middle dot U+00B7), the space after GLUE_AFTER
-- (a left guillemet) too
local GLUE_BEFORE, GLUE_AFTER = codeSet({ 0x21, 0x3A, 0x3B, 0x3F, 0xB7, 0xBB }), 0xAB
-- CJK ideographs and symbols, kana, fullwidth forms, astral characters: a line may break on either side
local function ideographic(c)
    return (c >= 0x2E80 and c <= 0x9FFF) or (c >= 0xF900 and c <= 0xFAFF)
        or (c >= 0xFE30 and c <= 0xFE4F) or (c >= 0xFF00 and c <= 0xFFEF) or c >= ASTRAL
end
-- n moved back onto a character boundary (the first n units never split a character)
local function boundary(s, n)
    if UTF16 then
        local unit = n > 0 and string.byte(s, n) or 0
        return (unit >= 0xD800 and unit <= 0xDBFF) and n - 1 or n
    end
    while n > 0 do
        local unit = string.byte(s, n + 1)
        if not unit or unit < 128 or unit >= 192 then break end
        n = n - 1
    end
    return n
end
local function codeAt(s, i)
    local unit = string.byte(s, i)
    if UTF16 then return (unit >= 0xD800 and unit <= 0xDFFF) and ASTRAL or unit end
    if unit < 0xC0 then return unit end
    if unit < 0xE0 then return (unit - 0xC0) * 64 + ((string.byte(s, i + 1) or 0x80) - 0x80) end
    if unit >= 0xF0 then return ASTRAL end
    local b2, b3 = string.byte(s, i + 1, i + 2)
    return (unit - 0xE0) * 4096 + (b2 - 0x80) * 64 + (b3 - 0x80)
end
-- the spaces around unit n hold both sides: after a left guillemet, before French ":;!?" / a right guillemet / a middle
-- dot, or between an ASCII digit (or digit %) and a CJK character
local function gluedSpace(s, n)
    local i = n
    while i > 0 and string.byte(s, i) == 32 do i = i - 1 end
    if i > 0 and codeAt(s, boundary(s, i - 1) + 1) == GLUE_AFTER then return true end
    local j, len = n + 1, #s
    while j <= len and string.byte(s, j) == 32 do j = j + 1 end
    if i == 0 or j > len then return false end
    local right = codeAt(s, j)
    if GLUE_BEFORE[right] then return true end
    local left = string.byte(s, i)
    if left == 37 and i > 1 then left = string.byte(s, i - 1) end
    return left >= 0x30 and left <= 0x39 and ideographic(right)
end
local function breakable(s, n)
    local left, right = codeAt(s, boundary(s, n - 1) + 1), codeAt(s, n + 1)
    if left == 32 or right == 32 then return not gluedSpace(s, n) end
    return (ideographic(left) or ideographic(right)) and not NO_START[right] and not NO_END[left]
end
-- the head of `s` that fits `maxW` in `font`, ending at a break, and the rest; no break at all: cut where it fits;
-- not one character fits: that character anyway (a caller's loop always moves on)
function T.cutLine(s, maxW, font)
    local tm = getTextManager()
    local low, high, best = 1, #s, 0
    while low <= high do
        local mid = math.floor((low + high) / 2)
        local n = boundary(s, mid)
        if n >= 1 and tm:MeasureStringX(font, s:sub(1, n)) <= maxW then best, low = n, mid + 1 else high = mid - 1 end
    end
    local n = best
    if best == 0 then
        repeat n = n + 1 until boundary(s, n) == n
    else
        while n > 0 and not breakable(s, n) do n = boundary(s, n - 1) end
        if n == 0 then n = best end
    end
    return (s:sub(1, n):gsub("%s+$", "")), (s:sub(n + 1):gsub("^%s+", ""))
end
local function wrapLines(s, maxW, font)
    local tm, out = getTextManager(), {}
    while tm:MeasureStringX(font, s) > maxW do
        local line, rest = T.cutLine(s, maxW, font)
        out[#out + 1] = line
        s = rest
    end
    out[#out + 1] = s
    return out
end
-- `s` broken into lines of at most `maxW` in `font`, joined by "\n" (vanilla's radial menu draws one centre line per
-- "\n", RadialMenu.java:157-198). Balanced: the narrowest width that still needs no more lines, so centred lines come
-- out even ("Powers the home / in a blackout", not "Powers the home in a / blackout"). Menu build time only.
function T.wrapText(s, maxW, font)
    local lines = wrapLines(s, maxW, font)
    if #lines < 2 then return s end
    local lo, hi = 1, maxW
    while lo < hi do
        local mid = math.floor((lo + hi) / 2)
        if #wrapLines(s, mid, font) <= #lines then hi = mid else lo = mid + 1 end
    end
    return table.concat(wrapLines(s, lo, font), "\n")
end

-- Only the ASCII whitespace class is built in (Kahlua StringLib.java:1323). Keep every
-- character, including spaces, when the login has any text.
local function hasText(name)
    local i = type(name) == "string" and name:find("%S")
    while i do
        local c = codeAt(name, i)
        if not (c == 0x85 or c == 0xA0 or c == 0x1680 or (c >= 0x2000 and c <= 0x200A)
            or c == 0x2028 or c == 0x2029 or c == 0x202F or c == 0x205F or c == 0x3000) then return true end
        i = name:find("%S", i + (UTF16 and 1 or c < 0x800 and 2 or 3))
    end
    return false
end

-- SP keeps vanilla names. MP clients only predict the menu; on the server the slot must still
-- point to this object. A replacement object (including a respawn) gets its own first name.
local seats = {}
function T.primaryLogin(player)
    if not player then return nil end
    if not isServer() and not isClient() then return player:getUsername() end
    if not instanceof(player, "IsoPlayer") or instanceof(player, "IsoAnimal") or player:getPlayerNum() ~= 0 then return nil end
    local name = player:getUsername()
    if isServer() then
        local id = player:getOnlineID()
        if id < 0 or getPlayerByOnlineID(id) ~= player then return nil end
        local s = seats[id]
        if not s or s.player ~= player then
            seats[id] = { player = player, name = hasText(name) and name or false }
        elseif s.name ~= name then
            s.name = false -- changing back does not restore this object
        end
        return seats[id].name or nil
    end
    return hasText(name) and name or nil
end

-- The Tesla store controls its own account records, not the game's role or a VM grant.
function T.account(player)
    local name = T.primaryLogin(player)
    if name and isServer() and (not T.Store or not T.Store.usable(name)) then return nil end
    return name
end

Events.EveryOneMinute.Add(function()
    if not isServer() then return end
    local online = getOnlinePlayers()
    for i = 0, online:size() - 1 do T.primaryLogin(online:get(i)) end
    for id, s in pairs(seats) do
        if s.player and getPlayerByOnlineID(id) ~= s.player then s.player, s.name = nil, nil end
    end
end)

-- ---- client -> server ----
function T.request(player, cmd, ...)
    local args = ...
    sendClientCommand(player, T.MODULE, cmd, args or {}) -- SP routes to OnClientCommand too (LuaManager.java:8936-8950)
end

return T
