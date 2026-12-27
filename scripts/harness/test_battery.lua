-- Drive battery: readers, drain and transmit throttle, regen, start check, command guard, spawns.
local T, B = MinidoracatTesla, MinidoracatTesla.Battery
local check, near = H.check, H.near
H.side(false, true)

H.section("readers")
local v = H.vehicle({ kwh = 39.2 })
local part = B.part(v)
check(T.isTesla(v) and part ~= nil, "Model Y is a Tesla with a battery part")
check(B.capacity(part) == 78.4, "Performance pack capacity is the exact 78.4 kWh, not the int MaxCapacity 79")
check(near(B.pct(part), 50), "pct = kwh / exact capacity")
check(math.ceil(T.Packs["Base.MinidoracatTesla_ModelYBattery"]) == H.scriptValue("items/MinidoracatTesla_items.txt",
    "MaxCapacity", "item MinidoracatTesla_ModelYBattery"), "pack item MaxCapacity is the exact kWh rounded up")
check(math.ceil(T.Packs["Base.MinidoracatTesla_Model3Battery"]) == H.scriptValue("items/MinidoracatTesla_items.txt",
    "MaxCapacity", "item MinidoracatTesla_Model3Battery"), "Model 3 pack item MaxCapacity is the exact kWh rounded up")
local m3 = H.vehicle({ script = "Base.MinidoracatTesla_Model3", kwh = 39.2 })
check(T.isTesla(m3) and B.part(m3):getInventoryItem():getFullType() == "Base.MinidoracatTesla_Model3Battery"
    and B.capacity(B.part(m3)) == 78.4, "Model 3 is a Tesla with its own pack, exact 78.4 kWh (MIIT TSL7000BEVBA5)")
check(near(78.4 * T.kmPerKwh(m3), 75.7, 0.1), "Model 3: a full pack at 50 km/h = one vanilla CarNormal tank too (75.7 km, Gas Consumption 1)")
check(T.spec(m3).massKg == 1851, "Model 3 regen mass = Performance curb mass 1851 kg")
H.removeVehicle(m3)
-- Model S Plaid: EV Database's nominal 100 kWh (Tesla publishes none), an int, so the item holds it exactly
local ms = H.vehicle({ script = "Base.MinidoracatTesla_ModelS", kwh = 50 })
check(T.isTesla(ms) and B.part(ms):getInventoryItem():getFullType() == "Base.MinidoracatTesla_ModelSBattery"
    and B.capacity(B.part(ms)) == 100 and near(B.pct(B.part(ms)), 50)
    and H.scriptValue("items/MinidoracatTesla_items.txt", "MaxCapacity", "item MinidoracatTesla_ModelSBattery") == 100,
    "Model S is a Tesla with its own 100 kWh pack (item MaxCapacity 100)")
check(near(100 * T.kmPerKwh(ms), 75.7, 0.1), "Model S: a full pack at 50 km/h = one vanilla CarNormal tank too (75.7 km)")
check(T.spec(ms).massKg == 2178 and T.spec(ms).hepa == true and T.spec(m3).hepa == nil,
    "Model S: regen mass = Plaid curb mass 2178 kg; HEPA (owner's manual), the Model 3 none")
check(H.scriptValue("vehicles/MinidoracatTesla_ModelS.txt", "engineForce") == 10200, "Model S engineForce = 1,020 hp x 10")
H.removeVehicle(ms)
-- Model Y L: MIIT's 82.0 kWh as reported by the press (Tesla publishes none), an int like the Model S's
local yl = H.vehicle({ script = "Base.MinidoracatTesla_ModelYL", kwh = 41 })
check(T.isTesla(yl) and B.part(yl):getInventoryItem():getFullType() == "Base.MinidoracatTesla_ModelYLBattery"
    and B.capacity(B.part(yl)) == 82 and near(B.pct(B.part(yl)), 50)
    and H.scriptValue("items/MinidoracatTesla_items.txt", "MaxCapacity", "item MinidoracatTesla_ModelYLBattery") == 82,
    "Model Y L is a Tesla with its own 82 kWh pack (item MaxCapacity 82)")
check(near(82 * T.kmPerKwh(yl), 75.7, 0.1), "Model Y L: a full pack at 50 km/h = one vanilla CarNormal tank too (75.7 km)")
check(T.spec(yl).massKg == 2088 and T.spec(yl).hepa == true and T.spec(yl).falcon == nil and T.spec(yl).doorWait == nil,
    "Model Y L: regen mass = curb mass 2088 kg; HEPA; ordinary rear doors (no falcon, no doorWait)")
check(H.scriptValue("vehicles/MinidoracatTesla_ModelYL.txt", "engineForce") == 5020
    and H.scriptValue("vehicles/MinidoracatTesla_ModelYL.txt", "mass") == 824,
    "Model Y L engineForce = (176 + 198 kW) 502 hp x 10, mass 824 (800 x 2,088 / 2,027)")
H.removeVehicle(yl)
-- Roadster 2.5: 56 kWh (tesla.com 2013), an int item; the Model Y coefficients x 56 / 78.4
local rd = H.vehicle({ script = "Base.MinidoracatTesla_Roadster", kwh = 28 })
check(T.isTesla(rd) and B.part(rd):getInventoryItem():getFullType() == "Base.MinidoracatTesla_RoadsterBattery"
    and B.capacity(B.part(rd)) == 56 and near(B.pct(B.part(rd)), 50)
    and H.scriptValue("items/MinidoracatTesla_items.txt", "MaxCapacity", "item MinidoracatTesla_RoadsterBattery") == 56,
    "Roadster is a Tesla with its own 56 kWh pack (item MaxCapacity 56)")
check(near(56 * T.kmPerKwh(rd), 75.7, 0.1), "Roadster: a full pack at 50 km/h = one vanilla CarNormal tank too (75.7 km)")
local rs = T.spec(rd)
check(rs.massKg == 1235 and rs.hepa == nil and rs.falcon == nil and rs.tonneau == nil and rs.powershare == nil
    and rs.softTop == true and rs.dcKw == false and rs.acKw == 16.8,
    "Roadster: regen mass 1235 kg (manual 10-16); soft top; no HEPA, falcon, tonneau, Powershare; AC 16.8 kW only")
check(T.Specs["Base.MinidoracatTesla_ModelY"].softTop == nil and T.Specs["Base.MinidoracatTesla_ModelY"].acKw == nil,
    "the other cars: no softTop, no acKw (their chargers' own kW)")
for name, s in pairs(T.Specs) do
    check(s.dcKw ~= false or type(s.acKw) == "number", name .. ": no DC charging (dcKw false) needs acKw, else 250 kW flat")
end
check(H.scriptValue("vehicles/MinidoracatTesla_Roadster.txt", "engineForce") == 4000
    and H.scriptValue("vehicles/MinidoracatTesla_Roadster.txt", "mass") == 486,
    "Roadster engineForce 4000 (by feel: 0-100 km/h 7.8 s; 215 kW x 10 = 2880 took 11.5 s), mass 486 (800 x 1,235 / 2,033)")
H.removeVehicle(rd)
do -- Cybercab: 47.6 kWh (EPA 326 V x 146 Ah), an int item rounded up; the Model Y coefficients x 47.6 / 78.4
local CC = "Base.MinidoracatTesla_Cybercab"
local cc = H.vehicle({ script = CC, kwh = 23.8 })
check(T.isTesla(cc) and B.part(cc):getInventoryItem():getFullType() == "Base.MinidoracatTesla_CybercabBattery"
    and B.capacity(B.part(cc)) == 47.6 and near(B.pct(B.part(cc)), 50)
    and H.scriptValue("items/MinidoracatTesla_items.txt", "MaxCapacity", "item MinidoracatTesla_CybercabBattery") == 48,
    "Cybercab is a Tesla with its own 47.6 kWh pack (item MaxCapacity 48)")
check(near(47.6 * T.kmPerKwh(cc), 75.7, 0.1), string.format("Cybercab: a full pack at 50 km/h = one vanilla CarNormal tank too (%.2f km)", 47.6 * T.kmPerKwh(cc)))
local cs, ys = T.spec(cc), T.Specs["Base.MinidoracatTesla_ModelY"]
check(cs.massKg == 1412 and cs.dcKw == 152 and cs.acKw == nil and cs.regenEff == 0.6 and cs.v12Kwh == ys.v12Kwh
    and cs.butterfly == true and cs.frunk == false and not T.hasFrunk(cs) and cs.hepa == nil and cs.falcon == nil
    and cs.softTop == nil and cs.tonneau == nil and cs.powershare == nil and #cs.colors == 1 and cs.colors[1].name == "Gold",
    "Cybercab: regen mass 1412 kg (EPA), DC 152 kW, butterfly doors, no front trunk; no HEPA, falcon, soft top, tonneau; Gold only")
check(cs.chillForce == 1800, "Cybercab: its own Chill force 1800 (E2E feel-sp 19.99 s to 100 km/h, the user's pick)")
local R2 = "Base.MinidoracatTesla_Roadster2"
local rs = T.Specs[R2]
check(rs.butterfly == true and rs.frunk == false and not T.hasFrunk(rs) and T.hasTrunk(rs) and rs.wing == true
    and rs.seatless.DoorFrontRight == true and rs.massKg == 1700 and rs.dcKw == 500 and T.Packs[R2 .. "Battery"] == 150,
    "Roadster Rocket: butterfly doors, no front trunk, a rear trunk, the wing, the right door seatless; 1700 kg, DC 500 kW, 150 kWh")
local others = {}
for name, s in pairs(T.Specs) do
    if name ~= CC and name ~= R2 and name ~= "Base.MinidoracatTesla_Semi"
        and (s.butterfly ~= nil or s.frunk ~= nil or not T.hasFrunk(s)) then
        others[#others + 1] = name
    end
end
check(#others == 0 and T.hasFrunk(nil), "the other seven: no butterfly, a front trunk (no frunk field) (" .. table.concat(others, ",") .. ")")
local notrunk = {}
for name, s in pairs(T.Specs) do
    if s.trunk ~= nil or not T.hasTrunk(s) then notrunk[#notrunk + 1] = name end
end
check(#notrunk == 1 and notrunk[1] == "Base.MinidoracatTesla_Semi" and T.hasTrunk(nil),
    "only the Semi has trunk = false; every other car a rear trunk (" .. table.concat(notrunk, ",") .. ")")
local f = assert(io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/scripts/vehicles/MinidoracatTesla_Cybercab.txt", "r"))
local txt = f:read("*a")
f:close()
check(H.scriptValue("vehicles/MinidoracatTesla_Cybercab.txt", "engineForce") == 3800
    and H.scriptValue("vehicles/MinidoracatTesla_Cybercab.txt", "mass") == 556
    and txt:find("\n        template! = MinidoracatTeslaCoreNoFrunk,", 1, true) ~= nil and not txt:find("Frunk%s*{"),
    "Cybercab script: engineForce 3800 (E2E feel-sp 9.08 s to 100 km/h, the user's pick), mass 556 (800 x 1,412 / 2,033), CoreNoFrunk, no Frunk part")
H.removeVehicle(cc)
end
-- Semi and its trailer: the user's picks on the acceptance pages (2026-11-18; trailer cargo 1000, 2026-11-21); Chill is
-- half the script's force
check(H.scriptValue("vehicles/MinidoracatTesla_Semi.txt", "engineForce") == 3920
    and H.scriptValue("vehicles/MinidoracatTesla_Semi.txt", "maxSpeed") == 86
    and T.Specs["Base.MinidoracatTesla_Semi"].chillForce == 1960
    and H.scriptValue("vehicles/MinidoracatTesla_SemiTrailer.txt", "capacity", "part SemiTrailerCargo") == T.SEMI_CARGO_CAP
    and T.SEMI_CARGO_CAP == 1000,
    "Semi script: engineForce 3920, maxSpeed 86, chillForce 1960 (half); its trailer's cargo part 1000 = T.SEMI_CARGO_CAP")
do -- the engine sets a part called TrailerTrunk to max(80, condition) on every setCondition (VehiclePart.java:893-895)
    local tf = assert(io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/scripts/vehicles/MinidoracatTesla_SemiTrailer.txt", "r"))
    local tr = tf:read("*a")
    tf:close()
    check(not tr:find("\n%s*part TrailerTrunk") and not tr:find("\n%s*template%s*=%s*Trunk/part/TrailerTrunk"),
        "the trailer has no part called TrailerTrunk (the engine would hold it at 80-100)")
    -- VehicleManager keeps its ownership record on part 0 of a car with no Engine, Battery, TrailerTrunk or TruckBed
    check(tr:find("\n%s*part SemiTrailerCargo") < tr:find("\n%s*template%s*="),
        "the trailer's cargo part comes before every template line: it is part 0")
    -- the other trailers: their own capacity, part 0 as well, never the init that raises old 53 ft ones to 1000
    for name, cap in pairs({ SemiTrailerPup = 500, SemiTrailerContainer = 700 }) do
        local path = "vehicles/MinidoracatTesla_" .. name .. ".txt"
        local f = assert(io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/scripts/" .. path))
        local txt = f:read("*a")
        f:close()
        check(H.scriptValue(path, "capacity", "part SemiTrailerCargo") == cap and not txt:find("Init.SemiCargo", 1, true)
            and not txt:find("\n%s*part TrailerTrunk") and txt:find("\n%s*part SemiTrailerCargo") < txt:find("\n%s*template%s*="),
            name .. ": cargo part " .. cap .. ", part 0, no init")
        -- four braked wheels overshoot each other and skid: the parked rig slides 1.4 tiles a minute on a ramp (semi.md 6)
        local _, braked = txt:gsub("\n%s*front = false,", "")
        check(braked == 2, name .. ": the parking brake holds two wheels (" .. braked .. ")")
    end
    check(select(2, tr:gsub("\n%s*front = false,", "")) == 2, "SemiTrailer: the parking brake holds two wheels")
    -- a trailer saved at 300 keeps it in the item and loads its box from it: init raises both to 1000
    check(tr:find("\n%s*init = MinidoracatTesla.Init.SemiCargo,") ~= nil, "the trailer's cargo part runs T.Init.SemiCargo")
    local max, box = 300, 300
    local item = { getMaxCapacity = function() return max end, setMaxCapacity = function(_, n) max = n end }
    local part = { getInventoryItem = function() return item end, setContainerCapacity = function(_, n) box = n end }
    T.Init.SemiCargo(nil, part)
    check(max == 1000 and box == 1000, "T.Init.SemiCargo: an old trailer's item and box 300 -> 1000 (" .. max .. ", " .. box .. ")")
    box = 7
    T.Init.SemiCargo(nil, part)
    check(box == 7, "T.Init.SemiCargo: a trailer already at 1000 is left alone")
    T.Init.SemiCargo(nil, { getInventoryItem = function() return nil end })
end
local full = H.vehicle({ kwh = 78.4 })
-- vanilla repair() fills the tank to the item's int MaxCapacity (VehiclePart.java:989-992): 79 for the 78.4 kWh pack
B.part(full):setContainerContentAmount(79)
check(B.kwh(B.part(full)) == 78.4 and near(B.pct(B.part(full)), 100), "after repair() (tank 79): reads the exact 78.4 kWh")
full.running, full.speed = true, 0
T.Update.Battery(full, B.part(full), 1)
check(near(78.4 - B.kwh(B.part(full)), T.spec(full).idleKw / 60, 1e-6),
    "after repair(): the first drain takes only its own use, not the 0.6 kWh above the pack size")
full.running = false
local other = H.vehicle({ script = "Base.CarNormal" })
check(not T.isTesla(other) and B.part(other) == nil, "vanilla car is not a Tesla")
check(T.kmPerKwh(v) > 0 and near(T.rangeKm(v), 39.2 * T.kmPerKwh(v)), "range = kwh * km/kWh")
-- 2026-10-29 recalibration (Core.lua DRIVE_SCALE): vanilla CarNormal's 49 L at 50 km/h is about 75.7 km at the default
-- Gas Consumption 1 (tesla-rangegas-1029-calib-g1) and 757 km at the E2E server template's 0.1 (tesla-calib-normal-1023a)
check(T.DRIVE_SCALE == 10 and near(T.spec(v).idleKw, 0.376, 1e-12) and near(T.spec(v).kwPerKmh, 0.0572, 1e-12),
    "coefficients: 10 x the 10-23 fit (idleKw 0.376, kwPerKmh 0.0572)")
check(near(78.4 * T.kmPerKwh(v), 75.7, 0.1), "a full pack at 50 km/h = one vanilla CarNormal tank (75.7 km at Gas Consumption 1, 90-minute day)")
SandboxVars.CarGasConsumption = 0.1
check(near(78.4 * T.kmPerKwh(v), 757, 1), "Gas Consumption 0.1 (E2E MP template): the 757 km of the 10-23 calibration")
SandboxVars.CarGasConsumption = nil
SandboxVars.MinidoracatTesla.RangeMultiplier = 2
local k2 = T.kmPerKwh(v)
SandboxVars.MinidoracatTesla.RangeMultiplier = 10
local k10 = T.kmPerKwh(v)
SandboxVars.MinidoracatTesla.RangeMultiplier = 11
local k11 = T.kmPerKwh(v)
SandboxVars.MinidoracatTesla.RangeMultiplier = 0.1
local kLow = T.kmPerKwh(v)
SandboxVars.MinidoracatTesla.RangeMultiplier = 1
check(near(k2, 2 * T.kmPerKwh(v)), "RangeMultiplier 2 doubles km/kWh")
check(near(k10, 10 * T.kmPerKwh(v)) and k11 == k10 and near(78.4 * k10, 757, 1),
    "RangeMultiplier 10 (the sandbox max): 10 x, 757 km at Gas Consumption 1; 11 is clamped to 10")
check(near(kLow, 0.25 * T.kmPerKwh(v)), "RangeMultiplier below 0.25 is clamped to 0.25")
local sbf = assert(io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/sandbox-options.txt", "r"))
local sbText = sbf:read("*a")
sbf:close()
local rangeOpt = sbText:sub((assert(sbText:find("option MinidoracatTesla.RangeMultiplier", 1, true))))
check(tonumber(rangeOpt:match("min%s*=%s*([%d%.]+)")) == 0.25 and tonumber(rangeOpt:match("max%s*=%s*([%d%.]+)")) == 10,
    "sandbox-options.txt RangeMultiplier 0.25-10 (= T.rangeMul's clamp)")
-- vanilla sandbox Gas Consumption (CarGasConsumption, 0-100) scales the drive draw like petrol (user 2026-10-29)
local k1 = T.kmPerKwh(v)
SandboxVars.CarGasConsumption = 1
check(T.kmPerKwh(v) == k1, "Gas Consumption 1 (vanilla default) = unset: the calibration km/kWh")
SandboxVars.CarGasConsumption = 2
check(near(T.kmPerKwh(v), k1 / 2), "Gas Consumption 2 halves km/kWh")
SandboxVars.CarGasConsumption = 0
check(T.kmPerKwh(v) == nil and T.rangeKm(v) == math.huge, "Gas Consumption 0: no range limit (km/kWh nil, range math.huge)")
SandboxVars.CarGasConsumption = "x"
check(T.kmPerKwh(v) == k1, "Gas Consumption unreadable: 1")
SandboxVars.CarGasConsumption = nil

H.section("drain")
local s = T.spec(v)
v.running, v.speed = true, 60
local before = B.kwh(part)
T.Update.Battery(v, part, 1)
local used = (s.idleKw + s.kwPerKmh * 60) / 60
check(near(before - B.kwh(part), used, 1e-5), "one game minute at 60 km/h drains (idle + k*60)/60 kWh")
check(v.transmits == 1, "first write transmits (no sentKwh yet)")
local tx = v.transmits
T.Update.Battery(v, part, 1)
check(v.transmits == tx, "a drain below 1% of capacity does not transmit")
for _ = 1, math.ceil(B.capacity(part) / 100 / used) do T.Update.Battery(v, part, 1) end -- just past 1%
check(v.transmits == tx + 1, "transmits once the change since the last send reaches 1%")
local k0 = B.kwh(part)
T.Update.Battery(v, part, 600)
check(near(k0 - B.kwh(part), used * T.MAX_ELAPSED, 1e-5), "elapsedMinutes is capped at 10")
v.running = false
k0 = B.kwh(part)
T.Update.Battery(v, part, 5)
check(B.kwh(part) == k0, "no drain with the motor off")
SandboxVars.MinidoracatTesla.RangeMultiplier = 2
v.running = true
k0 = B.kwh(part)
T.Update.Battery(v, part, 1)
check(near(k0 - B.kwh(part), used / 2, 1e-5), "RangeMultiplier 2 halves the drain")
SandboxVars.MinidoracatTesla.RangeMultiplier = 1
SandboxVars.CarGasConsumption = 2
k0 = B.kwh(part)
T.Update.Battery(v, part, 1)
check(near(k0 - B.kwh(part), used * 2, 1e-5), "Gas Consumption 2 doubles the drain (idle included)")
SandboxVars.CarGasConsumption = 0
k0 = B.kwh(part)
T.Update.Battery(v, part, 1)
check(B.kwh(part) == k0, "Gas Consumption 0: driving takes no charge")
SandboxVars.CarGasConsumption = 1
k0 = B.kwh(part)
T.Update.Battery(v, part, 1)
check(near(k0 - B.kwh(part), used, 1e-5), "Gas Consumption 1: the calibration drain")
-- the car's own loads (climate, camp socket, 12V, sentry: B.draw) keep their kWh whatever the Gas Consumption
local drew = {}
for _, g in ipairs({ 0, 2 }) do
    SandboxVars.CarGasConsumption = g
    drew[#drew + 1] = B.draw(v, part, 0.5)
end
check(drew[1] == 0.5 and drew[2] == 0.5, "Gas Consumption 0 and 2: B.draw (climate, camp, sentry) takes the same 0.5 kWh")
SandboxVars.CarGasConsumption = nil
local empty = H.vehicle({ kwh = 0.01, running = true, speed = 80 })
T.Update.Battery(empty, B.part(empty), 10)
check(B.kwh(B.part(empty)) == 0 and empty.transmits == 1, "drain clamps at 0 and transmits the empty state")

H.section("towing (user 2026-10-31: 1 + 2 x towed mass / own mass, at most 3)")
local tv = H.vehicle({ kwh = 50, running = true, speed = 60 })
check(T.towMul(tv) == 1, "a car with no getVehicleTowing (SP VirtualVehicle): x1")
function tv:getMass() return 1000 end
function tv:getVehicleTowing() return self.towing end
check(T.towMul(tv) == 1, "towing nothing: x1")
tv.towing = { getMass = function() return 250 end } -- a small trailer (script 200) and a little cargo
check(near(T.towMul(tv), 1.5), "small trailer 250 behind 1000: x1.5")
local tp = B.part(tv)
local t0 = B.kwh(tp)
T.Update.Battery(tv, tp, 1)
check(near(t0 - B.kwh(tp), (s.idleKw + s.kwPerKmh * 60 * 1.5) / 60, 1e-5), "small trailer: the drive term x1.5, idle as before")
local kTow = T.kmPerKwh(tv)
check(near(kTow, T.kmPerKwh(v) * (s.idleKw + s.kwPerKmh * 50) / (s.idleKw + s.kwPerKmh * 50 * 1.5)),
    "small trailer: the HUD / app km per kWh shrinks by the same drive multiplier")
tv.towing = { getMass = function() return 1160 end } -- another car
check(T.towMul(tv) == T.TOW_MAX and T.TOW_MAX == 3, "towing a car (1160 behind 1000): capped at x3")
t0 = B.kwh(tp)
T.Update.Battery(tv, tp, 1)
check(near(t0 - B.kwh(tp), (s.idleKw + s.kwPerKmh * 60 * 3) / 60, 1e-5), "towing a car: the drive term x3")
tv.speed = 0
t0 = B.kwh(tp)
T.Update.Battery(tv, tp, 1)
check(near(t0 - B.kwh(tp), s.idleKw / 60, 1e-5), "towing but standing: idle only (towing is not charged at 0 km/h)")

H.section("summon: drain by distance")
-- AutoDrive's summon (Remote.lua ACT.summon): the server reads 0 km/h for an unmanned car, so the drive term comes from
-- the distance moved. Same energy as the speed formula for the same path, whatever speed the server reads.
local sv = H.vehicle({ kwh = 50, running = true, speed = 0 })
sv._class = "BaseVehicle"
local spart = B.part(sv)
local summoned = {}
local realRemote = T.Remote
T.Remote = { summonApi = function() return { summonInfo = function(car) return summoned[car] end } end }
summoned[sv] = { by = "own", phase = "driving" }
local k0 = B.kwh(spart)
T.Update.Battery(sv, spart, 1) -- the summon's first update: where it starts, idle only
check(near(k0 - B.kwh(spart), s.idleKw / 60, 1e-9), "summon, first update: idle only (no earlier position)")
local secPerMin = T.secPerGameMin()
local function step(dx, readKmh)
    sv.x, sv.speed = sv.x + dx, readKmh
    local before = B.kwh(spart)
    T.Update.Battery(sv, spart, 1)
    return before - B.kwh(spart)
end
local got = step(50, 0) -- 50 tiles in one game minute (3.75 s): 48 km/h
local kmh = 0.05 / (secPerMin / 3600)
check(near(got, (s.idleKw + s.kwPerKmh * kmh) / 60, 1e-9), "50 tiles in a game minute, server reads 0 km/h: = the speed formula at 48 km/h")
check(near(step(50, 60), got, 1e-12), "the same path with the server reading 60 km/h: the same energy")
check(near(step(0, 30), s.idleKw / 60, 1e-12), "summoned but standing: idle only, whatever the speed read")
summoned[sv] = nil
check(near(step(50, 60), (s.idleKw + s.kwPerKmh * 60) / 60, 1e-9), "summon over: back to the speed read")
summoned[sv] = { by = "own", phase = "driving", startedMs = 1000 }
check(near(step(500, 0), s.idleKw / 60, 1e-12), "a new summon starts from where the car is (not from the last one's end)")
summoned[sv] = { by = "own", phase = "driving", startedMs = 2000 } -- ended and summoned again between two updates
check(near(step(500, 0), s.idleKw / 60, 1e-12), "back to back, no update between: the second summon starts fresh too")
check(near(step(50, 0), got, 1e-9), "...then counts its own path")
summoned[sv] = nil
step(0, 0)
-- recorded at the start (Remote.lua ACT.summon), charged at the end (R.summonEnded): a summon shorter than one
-- game minute (most of them) is over before the pack's first update
local drive = got - s.idleKw / 60 -- 50 tiles' drive term
B.summonStart(sv, 3000)
summoned[sv] = { by = "own", phase = "driving", startedMs = 3000 }
sv.x = sv.x + 50
summoned[sv] = nil
local before = B.kwh(spart)
B.summonEnd(sv)
check(near(before - B.kwh(spart), drive, 1e-9), "start and end with no update between: the whole path charged at the end")
B.summonStart(sv, 4000)
summoned[sv] = { by = "own", phase = "driving", startedMs = 4000 }
check(near(step(50, 0), got, 1e-9), "an update during it: the path from the start (not 0)")
sv.x = sv.x + 50
summoned[sv] = nil
before = B.kwh(spart)
B.summonEnd(sv)
check(near(before - B.kwh(spart), drive, 1e-9), "...and the end charges only the leg after that update")
before = B.kwh(spart)
B.summonEnd(sv)
check(B.kwh(spart) == before, "an end with nothing kept: no charge")
SandboxVars.CarGasConsumption = 2
B.summonStart(sv, 5000)
summoned[sv] = { by = "own", phase = "driving", startedMs = 5000 }
sv.x = sv.x + 50
summoned[sv] = nil
before = B.kwh(spart)
B.summonEnd(sv)
check(near(before - B.kwh(spart), 2 * drive, 1e-9), "Gas Consumption 2: a summon's path takes twice the charge")
SandboxVars.CarGasConsumption = 0
B.summonStart(sv, 6000)
summoned[sv] = { by = "own", phase = "driving", startedMs = 6000 }
sv.x = sv.x + 50
summoned[sv] = nil
before = B.kwh(spart)
B.summonEnd(sv)
check(B.kwh(spart) == before, "Gas Consumption 0: a summon takes no charge")
SandboxVars.CarGasConsumption = nil
T.Remote = realRemote

H.section("regen")
local R = T.Regen
local rv = H.vehicle({ kwh = 30, running = true, speed = 60 })
rv._class = "BaseVehicle" -- loaded: a VirtualVehicle gets no regen (Regen.lua slot)
local rp = B.part(rv)
local ke60 = 0.6 * 0.5 * 2033 * (60 / 3.6) ^ 2 / 3600000 -- the physical kinetic energy, kWh
check(near(R.kwh(s, 60, 0), ke60 * T.DRIVE_SCALE), "regen kWh = eff * 1/2 m (v1^2 - v2^2) x DRIVE_SCALE (the drive draw's calibration)")
check(R.kwh(s, 20, 40) == 0, "no regen when speeding up")
SandboxVars.CarGasConsumption = 2
local ke2 = R.kwh(s, 60, 0)
SandboxVars.CarGasConsumption = 0.1
local ke01 = R.kwh(s, 60, 0)
SandboxVars.CarGasConsumption = nil
check(near(ke2, 2 * ke60 * T.DRIVE_SCALE) and near(ke01, ke60), "regen follows T.driveMul: x2 at Gas Consumption 2; at 0.1 the 10-23 value")
-- the share of the drive draw braking gives back is the same at any Gas Consumption (2026-10-29 recalibration: the
-- drive draw went x10; unscaled, regen would have fallen to a tenth of its share). SP path, 5 min at 60 then 20 -> 0
-- (small enough to stay under the 30% budget).
H.side(false, false)
local function regenShare(gas)
    SandboxVars.CarGasConsumption = gas
    local car = H.vehicle({ kwh = 50, running = true, speed = 60 })
    car._class = "BaseVehicle"
    local cp = B.part(car)
    local k0 = B.kwh(cp)
    for _ = 1, 5 do T.Update.Battery(car, cp, 1) end
    local used = k0 - B.kwh(cp)
    car.running, car.speed, car.brakeSpeed = false, 0, 20
    local k1 = B.kwh(cp)
    T.Update.Battery(car, cp, 1)
    SandboxVars.CarGasConsumption = nil
    H.removeVehicle(car)
    return (B.kwh(cp) - k1) / used
end
local sh1, sh01, sh2 = regenShare(1), regenShare(0.1), regenShare(2)
check(sh1 > 0.1 and sh1 < R.SHARE and near(sh01, sh1, 1e-9) and near(sh2, sh1, 1e-9),
    string.format("regen share of the drive draw: %.4f at Gas Consumption 1, the same at 0.1 and 2", sh1))
-- the unspent budget's cap scales too (R.BUDGET_MAX x R.scale(), 5 kWh at Gas Consumption 1): an hour at 60 km/h
-- banks 6 x 0.3 x (0.376 + 0.0572 x 60) x 10/60 = 1.142 kWh, and a stop from 120 km/h (1.88 kWh) takes all of it
local bc = H.vehicle({ kwh = 50, running = true, speed = 60 })
bc._class = "BaseVehicle"
local bp = B.part(bc)
for _ = 1, 6 do T.Update.Battery(bc, bp, 10) end
bc.running, bc.speed, bc.brakeSpeed = false, 0, 120
local bk = B.kwh(bp)
T.Update.Battery(bc, bp, 1)
local banked = 6 * R.SHARE * (s.idleKw + s.kwPerKmh * 60) * 10 / 60
check(near(B.kwh(bp) - bk, banked, 1e-9) and banked > 1.1,
    string.format("budget cap scales with the drive draw: an hour's budget %.3f kWh is credited, not capped at 0.5", banked))
H.removeVehicle(bc)
H.side(false, true)
-- MP: drive 5 minutes to build budget, then brake 60 -> 0
for _ = 1, 5 do T.Update.Battery(rv, rp, 1) end
local driver = H.player({ name = "drv" })
driver.vehicle, rv.driver = rv, driver
H.fire("OnClientCommand", "vehicle", "setStoplightsOn", driver, { on = true })
rv.speed = 0
H.fire("OnClientCommand", "vehicle", "setStoplightsOn", driver, { on = false })
rv.running = false -- coasting stopped: next update only credits regen
local k1 = B.kwh(rp)
T.Update.Battery(rv, rp, 1)
local gained = B.kwh(rp) - k1
check(gained > 0, "MP brake edge credits regen at the next battery update")
check(gained <= math.min(R.kwh(s, 60, 0), R.BUDGET_MAX * R.scale()) + 1e-9, "credit never exceeds the kinetic energy or the budget")
-- accelerate/brake loop: net energy must still go down
rv.running = true
local loopStart = B.kwh(rp)
for _ = 1, 30 do
    rv.speed = 60
    T.Update.Battery(rv, rp, 1)
    H.fire("OnClientCommand", "vehicle", "setStoplightsOn", driver, { on = true })
    rv.speed = 0
    H.fire("OnClientCommand", "vehicle", "setStoplightsOn", driver, { on = false })
end
T.Update.Battery(rv, rp, 1)
check(B.kwh(rp) < loopStart, "accelerate/brake loops cannot create energy (budget cap)")
-- a passenger's or other car's stoplight command does nothing
local p2 = H.player({ name = "pax" })
p2.vehicle = rv
rv.speed = 60
H.fire("OnClientCommand", "vehicle", "setStoplightsOn", p2, { on = true })
rv.speed = 0
H.fire("OnClientCommand", "vehicle", "setStoplightsOn", p2, { on = false })
rv.running = false
k1 = B.kwh(rp)
T.Update.Battery(rv, rp, 1)
check(B.kwh(rp) == k1, "stoplight edges from a non-driver are ignored")
-- vehicle ids go to other cars (BaseVehicle.java:793-801): a car that gets a gone car's id gets none of its regen
local function idCar(id, keyId)
    local c = H.vehicle({ id = id, kwh = 30, running = true, speed = 60 })
    c._class, c.keyId = "BaseVehicle", keyId
    local d = H.player({ name = "drv" .. keyId })
    d.vehicle, c.driver = c, d
    return c, B.part(c), d
end
local function brake(c, d)
    H.fire("OnClientCommand", "vehicle", "setStoplightsOn", d, { on = true })
    c.speed = 0
    H.fire("OnClientCommand", "vehicle", "setStoplightsOn", d, { on = false })
    c.running = false
end
local ida, iap, iad = idCar(900, 501)
for _ = 1, 5 do T.Update.Battery(ida, iap, 1) end -- budget
brake(ida, iad) -- pending, not yet credited
H.removeVehicle(ida)
local idb, ibp = idCar(900, 502)
idb.running, idb.speed = false, 0
local ib0 = B.kwh(ibp)
T.Update.Battery(idb, ibp, 1)
check(B.kwh(ibp) == ib0, "id reused by another car (keyId differs): the gone car's pending regen and budget are not credited")
H.removeVehicle(idb)
local idc, icp = idCar(901, 503)
for _ = 1, 5 do T.Update.Battery(idc, icp, 1) end -- budget only
H.removeVehicle(idc)
local idd, idp, idd2 = idCar(901, 504)
brake(idd, idd2) -- its own brake from 60, no budget of its own
local id0 = B.kwh(idp)
T.Update.Battery(idd, idp, 1)
check(B.kwh(idp) == id0, "id reused: the new car's own brake gets no budget from the gone car")
idd.running, idd.speed = true, 60
for _ = 1, 5 do T.Update.Battery(idd, idp, 1) end
brake(idd, idd2)
id0 = B.kwh(idp)
T.Update.Battery(idd, idp, 1)
check(B.kwh(idp) > id0, "...and once it has driven, its own budget pays its regen")
H.removeVehicle(idd)
-- SP: an unloaded car (VirtualVehicle) keeps the id its car had, already another car's: it leaves that car's regen be
local ide, iep, ide2 = idCar(902, 505)
for _ = 1, 5 do T.Update.Battery(ide, iep, 1) end -- budget
brake(ide, ide2) -- pending
local gone = { _class = "VirtualVehicle", getId = function() return 902 end }
check(R.take(gone, s, 1) == 0, "a VirtualVehicle on a loaded car's id: no regen of its own")
local ie0 = B.kwh(iep)
T.Update.Battery(ide, iep, 1)
check(B.kwh(iep) > ie0, "... and the loaded car still gets its own pending regen and budget")
H.removeVehicle(ide)
-- SP: engine-recorded brake start speed
H.side(false, false)
local sv = H.vehicle({ kwh = 30, running = true, speed = 60 })
sv._class = "BaseVehicle"
local sp = B.part(sv)
for _ = 1, 5 do T.Update.Battery(sv, sp, 1) end
sv.running, sv.speed, sv.brakeSpeed = false, 0, 60
k1 = B.kwh(sp)
T.Update.Battery(sv, sp, 1)
check(B.kwh(sp) > k1, "SP: getBrakeSpeedBetweenUpdate drives regen")
H.side(false, true)

H.section("start check and plugged-in driving")
local cv = H.vehicle({ kwh = 10 })
function cv:isRegulator() return self.cruise == true end
function cv:setRegulator(on) self.cruise = on end
local cp = B.part(cv)
check(T.CheckEngine.Battery(cv, cp) == true, "can start with charge and no cable")
cv.cruise = true
check(T.CheckOperate.Battery(cv, cp) == true and cv.cruise == true, "no cable: the driver's input reaches the car, cruise untouched")
cp:getModData().chg = { x = 1, y = 1, z = 0 }
check(T.CheckEngine.Battery(cv, cp) == true, "plugged in: the car still powers on (Park, owner's manual Shifting)")
local pedal, asked = false, 0
T.onPluggedDrive = function(veh) if veh == cv then asked = asked + 1 end return pedal end
check(T.CheckOperate.Battery(cv, cp) == true and asked == 1 and cv.cruise == false,
    "plugged in, no pedal: controls refresh (a held pedal clears on release), cruise control switched off")
pedal = true
check(T.CheckOperate.Battery(cv, cp) == false, "plugged in, accelerator down: the input is held back")
T.onPluggedDrive = nil
check(T.CheckOperate.Battery(cv, cp) == true, "dedicated server (no client hint): controls are not read there anyway")
cp:getModData().chg = nil
cp:setContainerContentAmount(0)
check(T.CheckEngine.Battery(cv, cp) == false, "cannot start with an empty pack")
local nopack = H.vehicle({ noPack = true })
check(B.part(nopack):getInventoryItem() == nil, "noPack fixture: the GasTank slot is empty")
-- charge left in the part's mod data still reads back with no item (VehiclePart.java:375-381), so only the
-- missing pack can refuse the start here
B.part(nopack):getModData().contentAmount = 50
check(nopack:hasEnoughGasToRun() and T.CheckEngine.Battery(nopack, B.part(nopack)) == false, "cannot start without a pack")
local tf = assert(io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/scripts/vehicles/MinidoracatTesla_template.txt"))
local tpl = tf:read("*a")
tf:close()
local gasTank = tpl:sub((tpl:find("part GasTank", 1, true)))
gasTank = gasTank:sub(1, (gasTank:find("table install", 1, true)))
check(gasTank:find("checkOperate = MinidoracatTesla.CheckOperate.Battery,", 1, true) ~= nil,
    "vehicle template: GasTank lua block wires checkOperate")
v.speed = 1
check(T.stopped(v) == true, "1 km/h counts as stopped")
v.speed = -1.5
check(T.stopped(v) == false, "1.5 km/h in reverse is moving")
v.speed = 0

H.section("writers")
local wv = H.vehicle({ kwh = 10 })
local wp = B.part(wv)
local added = B.add(wv, 100, 50)
check(near(B.kwh(wp), 39.2) and near(added, 29.2), "add stops at the target percent and returns what was added")
check(B.add(wv, 5, 50) == 0, "add at target adds nothing")
wv:getBattery():getInventoryItem():setUsedDelta(0.5)
local took = B.topUp12V(wv)
check(near(took, 0.5 * T.Specs["Base.MinidoracatTesla_ModelY"].v12Kwh) and near(wv:getBattery():getInventoryItem():getCurrentUsesFloat(), 1), "topUp12V fills 12V from the pack")
check(B.topUp12V(wv) == 0, "topUp12V on a full 12V does nothing")
do -- a livery pack's car whose def was refused: our parts, no Specs entry (Livery.lua L.add)
    local script0 = wv.script
    wv.script = "Base.RefusedPack_ModelY_Mark"
    wv:getBattery():getInventoryItem():setUsedDelta(0.5)
    check(B.topUp12V(wv) == 0 and near(wv:getBattery():getInventoryItem():getCurrentUsesFloat(), 0.5),
        "topUp12V on a car that is no Tesla (a refused livery): nothing, no error")
    wv.script = script0
    wv:getBattery():getInventoryItem():setUsedDelta(1)
end
check(B.set(wv, wp, 0 / 0) == 0, "set turns NaN into 0")

H.section("on a powered charger: the car's own loads skip the pack")
local ov = H.vehicle({ kwh = 30, running = true, speed = 0 })
local op = B.part(ov)
op:getModData().chg = { x = 1, y = 1, z = 0, power = nil }
check(B.onCharger(op) == false, "plugged in, charger without power: loads stay on the pack")
local o0 = B.kwh(op)
T.Update.Battery(ov, op, 10)
check(near(o0 - B.kwh(op), T.spec(ov).idleKw * 10 / 60, 1e-6), "unpowered charger: running motor drains the pack as before")
op:getModData().chg.power = "grid"
check(B.onCharger(op) == true, "plugged in with grid: on the charger")
o0 = B.kwh(op)
T.Update.Battery(ov, op, 10)
check(B.kwh(op) == o0, "powered charger: the running motor's standby takes nothing from the pack")
check(B.draw(ov, op, 1.5) == 0 and B.kwh(op) == o0, "powered charger: B.draw takes nothing")
ov:getBattery():getInventoryItem():setUsedDelta(0.2)
check(B.topUp12V(ov) == 0 and near(ov:getBattery():getInventoryItem():getCurrentUsesFloat(), 1) and B.kwh(op) == o0,
    "powered charger: the 12V is topped up without touching the pack")
B.set(ov, op, B.capacity(op) * 0.02)
ov:getBattery():getInventoryItem():setUsedDelta(0.5)
B.dcdc(ov)
check(near(ov:getBattery():getInventoryItem():getCurrentUsesFloat(), 1), "powered charger: DC-DC works below its 5% pack floor")
op:getModData().chg.power = "generator"
check(B.onCharger(op) == true, "generator power counts too")
op:getModData().chg = nil
o0 = B.kwh(op)
check(near(B.draw(ov, op, 0.5), 0.5) and near(o0 - B.kwh(op), 0.5), "unplugged: B.draw takes from the pack")
check(near(B.draw(ov, op, 99), o0 - 0.5) and B.kwh(op) == 0, "B.draw stops at empty and returns what it took")

H.section("create")
H.setRand(0.5)
local nv = H.vehicle({})
T.Create.Battery(nv, B.part(nv))
check(near(B.pct(B.part(nv)), (0.05 + 0.55 * 0.5) * 100), "create: normal car starts at 5-60%")
nv.good = true
T.Create.Battery(nv, B.part(nv))
check(near(B.pct(B.part(nv)), 80), "create: good car starts at 60-100%")
T.Create.Motor(nv, nv:getPartById("Engine"))
check(nv.feature and nv.feature[1] == 100 and nv.feature[2] == 20 and nv.feature[3] == 6260,
    "motor: quality 100, script loudness, script engineForce 6260 (626 hp, Performance)")
local nm3 = H.vehicle({ script = "Base.MinidoracatTesla_Model3" })
T.Create.Motor(nm3, nm3:getPartById("Engine"))
check(nm3.feature and nm3.feature[3] == 6180, "Model 3 motor: its own script engineForce 6180 (461 kW = 618 hp)")
H.removeVehicle(nm3)
H.setRand(0.5)
local pal = T.spec(nv).colors[5] -- ZombRand(8) with rand 0.5 = 4 -> colors[5], skin 4
check(nv.skin == 4 and nv.hsv and nv.hsv[1] == pal.h and nv.hsv[2] == pal.s and nv.hsv[3] == pal.v
    and nv.colorTx == 1 and nv.skinTx == 1, "new car gets a factory paint (skin + damage tint) and transmits it")
T.Update.Engine(nv, nv:getPartById("Engine"), 1)
check(nv.vanillaEngine == 1, "Update.Engine runs the vanilla engine update")

H.section("Chill (limits acceleration: the engine force; top speed untouched)")
local cv = H.vehicle({ kwh = 50, running = true })
cv._class = "BaseVehicle"
cv.feature = { 87, 10, 6260 } -- worn engine: quality 87, stored loudness 10, the script force
function cv:getEnginePower() return self.feature[3] end
function cv:getEngineQuality() return self.feature[1] end
function cv:getEngineLoudness() return self.feature[2] end
-- VehicleEngine.setFeatures stores (int)(loudness * 0.37037036F) (VehicleEngine.java:83-86); the getter returns that
local K = 0.37037035822868347 -- the float 0.37037036F
function cv:setEngineFeature(q, l, f) self.feature = { math.max(0, math.min(100, q)), math.floor(l * K), f } end
function cv:transmitEngine() self.engineTx = (self.engineTx or 0) + 1 end
function cv:setMaxSpeed() self.maxSpeedSet = true end
local drv, pas = H.player({ name = "drv" }), H.player({ name = "pas" })
drv.vehicle, pas.vehicle, cv.driver = cv, cv, drv
local savedRemote = T.Remote -- chill asks Remote.vmAllows (test_phone_app loads the real Remote.lua): its rule here
T.Remote = { vmAllows = function(p, veh, codes)
    local api = MinidoracatVehicleManagerAPI
    if not (api and api.canUse) then return true end
    if api.canUse(p, veh, codes[1]) then return true end
    return false, "NOT_OWNER"
end }
local cmd = T.ServerCommands
local cmd0 = cv.transmits
H.sent = {}
cmd.chill(pas, { vid = cv:getId() })
check(B.part(cv):getModData().chill == nil and cv.feature[3] == 6260 and H.sent[1] and H.sent[1].args.reason == "NOT_DRIVER",
    "chill from a passenger: NOT_DRIVER, force unchanged")
MinidoracatVehicleManagerAPI = { canUse = function(_, _, code) return code ~= "DRIVE", "NOT_SHARED" end }
H.sent = {}
cmd.chill(drv, { vid = cv:getId() })
check(B.part(cv):getModData().chill == nil and H.sent[1] and H.sent[1].args.reason == "NOT_OWNER",
    "chill with VehicleManager refusing DRIVE: NOT_OWNER")
MinidoracatVehicleManagerAPI = nil
cmd.chill(drv, { vid = cv:getId() })
check(B.part(cv):getModData().chill == true and cv.feature[1] == 87 and cv.feature[2] == 10 and cv.feature[3] == T.CHILL_FORCE
    and cv.engineTx == 1 and cv.transmits == cmd0 + 1, "chill by the driver: force CHILL_FORCE (quality, loudness kept), engine and modData sent")
check(cv.maxSpeedSet == nil, "Chill: top speed never touched")
for name, s in pairs(T.Specs) do -- Chill must slow the car: a new car below T.CHILL_FORCE needs Specs chillForce
    local force = H.scriptValue("vehicles/MinidoracatTesla_" .. s.model .. ".txt", "engineForce") -- the car's vehicle script
    check((s.chillForce or T.CHILL_FORCE) < force, name .. ": Chill force below its script force " .. tostring(force))
end
local tx = cv.engineTx -- the same fake car as a Roadster, then back as it was (Model Y, Chill on)
cv.script = "Base.MinidoracatTesla_Roadster"
B.setForce(cv, true)
check(cv.feature[3] == 2100, "Roadster: Chill sets its own force (Specs chillForce), not T.CHILL_FORCE")
B.setForce(cv, false)
check(cv.feature[3] == 4000, "Roadster: Chill off, its script force again")
cv.script = "Base.MinidoracatTesla_ModelY"
B.setForce(cv, true)
cv.engineTx = tx
cv:setEngineFeature(100, 20, 6260) -- an admin repair: vanilla repair() sets the script's values (VehiclePart.java:999-1005)
local repaired = cv.feature[2]
T.Update.Engine(cv, cv:getPartById("Engine"), 1)
check(cv.feature[3] == T.CHILL_FORCE and cv.feature[2] == repaired and cv.engineTx == 2,
    "after a repair: the next Engine update puts Chill's force back, the repaired loudness kept")
T.Update.Engine(cv, cv:getPartById("Engine"), 1)
check(cv.engineTx == 2, "Engine update with Chill's force in place: nothing sent")
cmd.chill(drv, { vid = cv:getId() })
check(B.part(cv):getModData().chill == nil and cv.feature[3] == 6260 and cv.engineTx == 3, "chill again: off, the script force back")
for _ = 1, 3 do cmd.chill(drv, { vid = cv:getId() }); cmd.chill(drv, { vid = cv:getId() }) end
local keeps = cv.feature[2] == repaired
for l = 0, 60 do -- every stored loudness floors back to itself through one switch
    cv.feature = { 100, l, 6260 }
    B.setForce(cv, true)
    keeps = keeps and cv.feature[2] == l
end
check(keeps and B.part(cv):getModData().chill == nil, "chill on and off 3 more times, and stored loudness 0-60: the engine's loudness (its zombie noise) never shrinks")
cv.feature = { 100, 20, 5000 } -- someone else's force (another mod): Chill off leaves it alone
T.Update.Engine(cv, cv:getPartById("Engine"), 1)
check(cv.feature[3] == 5000, "Chill off: the Engine update does not touch the force")
local virtual = H.vehicle({ kwh = 10 }) -- SP VirtualVehicle (no _class BaseVehicle): no engine to set
B.part(virtual):getModData().chill = true
T.Update.Engine(virtual, virtual:getPartById("Engine"), 1)
check(virtual.feature == nil, "an unloaded SP car (VirtualVehicle): left alone")
T.Remote = savedRemote

H.section("MP: driver left on Server physics authority (a trailer's hand-back) gets it back")
local av = H.vehicle({ running = true })
av._class = "BaseVehicle"
local adrv = H.player({ name = "adrv" })
av.driver = adrv
T.Update.Engine(av, av:getPartById("Engine"), 1)
check(av.grants == 1 and av.npid == adrv:getOnlineID(), "driver seated, motor running, Server authority: granted to the driver")
T.Update.Engine(av, av:getPartById("Engine"), 1)
check(av.grants == 1, "the driver's already: nothing")
av.npid, av.running = -1, false
T.Update.Engine(av, av:getPartById("Engine"), 1)
av.running, av.driver = true, nil
T.Update.Engine(av, av:getPartById("Engine"), 1)
av.driver = adrv
H.side(false, false)
T.Update.Engine(av, av:getPartById("Engine"), 1)
H.side(false, true)
check(av.grants == 1, "motor off, no driver, or single player: nothing")
av.towedBy = H.vehicle({})
T.Update.Engine(av, av:getPartById("Engine"), 1)
check(av.grants == 1, "being towed: nothing (the engine would hook it up the other way round)")

H.section("command guard")
local gv = H.vehicle({ kwh = 5 })
local cheat = H.player({ name = "mallory" })
local args = { vehicle = gv:getId(), part = "GasTank", amount = 62 }
H.fire("OnClientCommand", "vehicle", "setContainerContentAmount", cheat, args)
check(args.vehicle == -1 and args.amount == nil and args.part == nil, "non-admin setContainerContentAmount on a Tesla pack is neutralized")
local admin = H.player({ name = "root", admin = true })
args = { vehicle = gv:getId(), part = "GasTank", amount = 62 }
H.fire("OnClientCommand", "vehicle", "setContainerContentAmount", admin, args)
check(args.vehicle == gv:getId() and args.amount == 62, "admin passes")
args = { vehicle = other:getId(), part = "GasTank", amount = 10 }
H.fire("OnClientCommand", "vehicle", "setContainerContentAmount", cheat, args)
check(args.vehicle == other:getId(), "vanilla cars are untouched")
args = { vehicle = gv:getId(), part = "TireFrontLeft", amount = 10 }
H.fire("OnClientCommand", "vehicle", "setContainerContentAmount", cheat, args)
check(args.part == "TireFrontLeft", "other Tesla parts (tire air) are untouched")

H.section("authorized and spawns")
local owner = H.player({ name = "own", keys = { [77] = true } })
check(T.authorized(owner, gv) == true and T.authorized(cheat, gv) == false, "no VehicleManager: key decides")
local vmCtx
MinidoracatVehicleManagerAPI = { canUse = function(p, veh, perm, ctx) vmCtx = ctx; return p == cheat, "VM" end }
check(T.authorized(cheat, gv, "FUEL") == true and T.authorized(owner, gv, "FUEL") == false and vmCtx.mod == T.MODULE
    and vmCtx.query == nil, "VehicleManager present: canUse decides, asked as Tesla, no query (a refusal is recorded)")
T.authorized(owner, gv, "FUEL", true)
check(vmCtx.mod == T.MODULE and vmCtx.query == true, "a pre-check asks VehicleManager as a query")
MinidoracatVehicleManagerAPI = nil
local Z = VehicleZoneDistribution
check(Z.parkingstall.vehicles["Base.MinidoracatTesla_ModelY"].spawnChance == 3
    and Z.good.vehicles["Base.MinidoracatTesla_ModelY"].spawnChance == 4, "spawn table Model Y: parkingstall 3, good 4")
check(Z.parkingstall.vehicles["Base.MinidoracatTesla_Model3"].spawnChance == 3
    and Z.good.vehicles["Base.MinidoracatTesla_Model3"] == nil, "spawn table Model 3: parkingstall 3, not in good")
for _, s in ipairs({ "ModelS", "ModelX", "Cybertruck", "Roadster" }) do
    check(Z.good.vehicles["Base.MinidoracatTesla_" .. s].spawnChance == 2
        and Z.parkingstall.vehicles["Base.MinidoracatTesla_" .. s].spawnChance == 0.02,
        "spawn table " .. s .. ": good 2, parking stalls 0.02 (a small chance outside upscale areas)")
end
check(Z.good.vehicles["Base.MinidoracatTesla_Roadster2"].spawnChance == 1
    and Z.parkingstall.vehicles["Base.MinidoracatTesla_Roadster2"].spawnChance == 0.01,
    "spawn table Roadster Rocket: good 1, parking stalls 0.01 (half the other rare cars: stays the rarest)")
check(Z.parkingstall.vehicles["Base.MinidoracatTesla_ModelYL"].spawnChance == 3
    and Z.good.vehicles["Base.MinidoracatTesla_ModelYL"].spawnChance == 4, "spawn table Model Y L: parkingstall 3, good 4")
check(Z.parkingstall.vehicles["Base.MinidoracatTesla_Cybercab"].spawnChance == 1
    and Z.good.vehicles["Base.MinidoracatTesla_Cybercab"] == nil, "spawn table Cybercab: parkingstall 1, not in good (a fleet car)")
for _, s in ipairs({ "Base.MinidoracatTesla_Semi", "Base.MinidoracatTesla_SemiTrailer", "Base.MinidoracatTesla_SemiTrailerPup",
    "Base.MinidoracatTesla_SemiTrailerContainer" }) do
    check(Z.delivery.vehicles[s] == nil and Z.good.vehicles[s] == nil and Z.parkingstall.vehicles[s] == nil,
        "spawn table " .. s .. ": in no zone table (SemiSpawn.lua puts it down)")
end

H.section("dispatch")
local hits = 0
T.ServerCommands.harnessPing = function(p, a) hits = hits + 1; error("boom") end
H.fire("OnClientCommand", "MinidoracatTesla", "harnessPing", cheat, nil)
check(hits == 1, "server dispatch calls the handler and survives its error")
T.ServerCommands.harnessPing = nil
H.sent = {}
local far = H.player({ x = 500, y = 500 })
check(T.commandVehicle(far, { vid = gv:getId() }) == nil and H.sent[1] and H.sent[1].args.reason == "TOO_FAR", "commandVehicle denies far players")
check(T.commandVehicle(cheat, { vid = gv:getId() + 0.5 }) == nil, "commandVehicle rejects fractional ids")
check(T.commandVehicle(cheat, { vid = gv:getId() }) == gv, "commandVehicle returns the car for a near player")
