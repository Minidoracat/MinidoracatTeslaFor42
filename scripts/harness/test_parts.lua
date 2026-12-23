-- EV parts: motor power, DC-DC at spawn, charge kept across pack uninstall/install, brake wear, frunk access,
-- mechanics-window names. Engine-side behaviour (script merge, item capacity, real UI) is in E2E parts-sp.
local T, B = MinidoracatTesla, MinidoracatTesla.Battery
local check, near = H.check, H.near
H.side(false, true)

H.section("motor power")
local mv = H.vehicle({ kwh = 30 })
T.Create.Motor(mv, mv:getPartById("Engine"))
local np = H.vehicle({})
np.parts.GasTank.item = nil
T.Create.Motor(np, np:getPartById("Engine"))
check(mv.feature[3] == 6260 and np.feature[3] == 6260, "script engineForce 6260 (626 hp), with or without a pack item")

H.section("DC-DC at spawn")
Vehicles.Create = Vehicles.Create or {}
Vehicles.Create.Battery = function(v, part) part:getInventoryItem():setUsedDelta(0.2) end -- an old, drained 12V
local V12Y, V12M3 = T.Specs["Base.MinidoracatTesla_ModelY"], T.Specs["Base.MinidoracatTesla_Model3"]
local sv = H.vehicle({ kwh = 30 })
T.Create.Battery12V(sv, sv:getBattery())
check(near(sv:getBattery():getInventoryItem():getCurrentUsesFloat(), 1) and near(B.kwh(B.part(sv)), 30 - 0.8 * V12Y.v12Kwh),
    "12V created after the pack: topped up from the pack")
local dead = H.vehicle({ kwh = 78.4 * 0.04 })
T.Create.Battery12V(dead, dead:getBattery())
check(near(dead:getBattery():getInventoryItem():getCurrentUsesFloat(), 0.2), "pack below 5%: 12V keeps its vanilla charge")
local early = H.vehicle({ kwh = 0 })
early:getBattery():getInventoryItem():setUsedDelta(0.3)
H.setRand(0.5)
T.Create.Battery(early, B.part(early))
check(near(early:getBattery():getInventoryItem():getCurrentUsesFloat(), 1), "12V created before the pack: pack create tops it up")
check(near(V12Y.v12Kwh, 0.10695) and near(V12M3.v12Kwh, 0.10695),
    "12V is 15.5 V x 6.9 Ah = 0.107 kWh on both cars (Model Y and Model 3 owner's manuals)")
-- each car tops up its own 12V: a Model 3 given another size pays for that size (the same 0.107 both, so plant one)
local keep = V12M3.v12Kwh
V12M3.v12Kwh = 0.2
local m3 = H.vehicle({ script = "Base.MinidoracatTesla_Model3", kwh = 30 })
m3:getBattery():getInventoryItem():setUsedDelta(0.5)
local m3took = B.topUp12V(m3)
V12M3.v12Kwh = keep
check(near(m3took, 0.1), "topUp12V reads the car's own Specs v12Kwh (Model 3 planted 0.2 kWh: pays 0.1 for half)")

H.section("pack uninstall / install keeps the charge")
local rv = H.vehicle({ kwh = 78.4 * 0.5 })
local rp = B.part(rv)
local item = rp:getInventoryItem()
local stored = B.kwh(rp)                       -- ISUninstallVehiclePart: item:setItemCapacity(content)
rp.md.sentKwh = stored                         -- last value sent before the pack came out
rp.item = nil; rp.md.contentAmount = 0         -- setInventoryItem(nil) -> content 0
rp.item = item; rp:setContainerContentAmount(stored) -- install: doInventoryItemStats restores it
local tx = rv.transmits
T.InstallComplete.Battery(rv, rp)
check(near(B.pct(rp), 50) and rv.transmits == tx + 1, "install complete: still 50%, part modData sent")
rp.item = nil; rp.md.contentAmount = 0
rp.item = item; rp:setContainerContentAmount(79) -- a full pack item: engine clamps to the int MaxCapacity 79
T.InstallComplete.Battery(rv, rp)
check(B.kwh(rp) == 78.4, "install complete clamps to the exact 78.4 kWh")

H.section("brake wear x0.5")
local wear = 0
Vehicles.Update.Brakes = function() wear = wear + 1 end
local bv = H.vehicle({})
H.setRand(0.49); T.Update.Brakes(bv, {}, 1)
H.setRand(0.5); T.Update.Brakes(bv, {}, 1)
check(wear == 1 and T.BRAKE_WEAR == 0.5, "vanilla brake wear runs when the 0..1 roll < 0.5 only")
H.setRand(0.5)

H.section("frunk access")
local lid = { open = false, item = true }
local fv = H.vehicle({})
fv.parts.EngineDoor = { getDoor = function() return { isOpen = function() return lid.open end } end,
    getInventoryItem = function() return lid.item end }
function fv:isInArea(area, chr) return chr.near end
local frunk = { getArea = function() return "Engine" end }
local chr = { near = true, getVehicle = function(self) return self.inCar end }
check(T.ContainerAccess.Frunk(fv, frunk, chr) == false, "lid closed: no access")
lid.open = true
check(T.ContainerAccess.Frunk(fv, frunk, chr) == true, "lid open: access")
lid.open, lid.item = false, nil
check(T.ContainerAccess.Frunk(fv, frunk, chr) == true, "lid removed: access")
chr.near = false
check(T.ContainerAccess.Frunk(fv, frunk, chr) == false, "outside the Engine area: no access")
chr.near, chr.inCar = true, fv
check(T.ContainerAccess.Frunk(fv, frunk, chr) == false, "sitting in a car: no access")

H.section("mechanics window names")
H.stub("Vehicles/ISUI/ISVehicleMechanics")
H.stub("Vehicles/ISUI/ISVehicleMenu")
H.stub("ISUI/ISInventoryPage")
H.stub("Definitions/ContainerButtonIcons")
ISVehicleMechanics = {
    initParts = function(self) self.names = { getText("IGUI_VehiclePartGasTank"), getText("IGUI_VehiclePartGloveBox"),
        getText("IGUI_VehiclePartTrunkDoor") } end,
    render = function(self) if self.boom then error("boom") end return getText("Tooltip_outoffuel") end,
    doMenuTooltip = function(_, part, option) option.text = getText("Tooltip_vehicle_needempty", getText("IGUI_VehiclePart" .. part)) end,
}
ISVehicleMenu = { showRadialMenuOutside = function(p) p.label = getText("IGUI_OpenHood") end,
    getVehicleToInteractWith = function(p) return p.target end }
ISInventoryPage = { addContainerButton = function(self, container, texture, name, tooltip) return { name = name, tooltip = tooltip } end }
local vanillaGetText = getText
require "MinidoracatTesla/PartNames"
check(ContainerButtonIcons.TeslaRoofRack == ContainerButtonIcons.TruckBed and ContainerButtonIcons.TruckBed ~= nil
    and ContainerButtonIcons.TeslaHitchRack == ContainerButtonIcons.TruckBed and ContainerButtonIcons.TeslaArmor == ContainerButtonIcons.TruckBed,
    "the racks and the bull bar kit's basket: the bed's container button picture")
local function button(script, id)
    local part = { getId = function() return id end, getVehicle = function() return H.vehicle({ script = script }) end }
    return ISInventoryPage.addContainerButton({}, { getVehiclePart = function() return part end }, nil, "vanilla", "vanilla").name
end
check(button("Base.MinidoracatTesla_ModelY", "TeslaArmor") == "IGUI_MinidoracatTesla_Part_RoofBasket"
    and button("Base.MinidoracatTesla_Roadster", "TeslaRoofRack") == "IGUI_MinidoracatTesla_Part_LuggageRack"
    and button("Base.MinidoracatTesla_Roadster2", "TeslaRoofRack") == "IGUI_MinidoracatTesla_Part_RoofBox"
    and button("Base.MinidoracatTesla_Semi", "TeslaRoofRack") == "vanilla",
    "container buttons: the kit's basket (not \"Protection\"), the Roadsters' luggage rack and roof box, others as named")
local tw = { vehicle = H.vehicle({}) }
ISVehicleMechanics.initParts(tw)
check(tw.names[1] == "IGUI_MinidoracatTesla_Part_GasTank" and tw.names[2] == "IGUI_VehiclePartGloveBox",
    "Tesla: GasTank shows the EV name, unmapped parts keep vanilla keys")
check(tw.names[3] == "IGUI_MinidoracatTesla_Part_TrunkDoor", "Model Y: TrunkDoor shows the liftgate")
local m3w = { vehicle = H.vehicle({ script = "Base.MinidoracatTesla_Model3" }) }
ISVehicleMechanics.initParts(m3w)
do -- "needs to be empty" on the grey Uninstall names the part as the list does
    local shown, realText = {}, getText
    getText = function(key, arg) return arg and key .. ":" .. arg or key end
    for car, script in pairs({ box = "Base.MinidoracatTesla_Roadster2", luggage = "Base.MinidoracatTesla_Roadster", semi = "Base.MinidoracatTesla_Semi" }) do
        local option = {}
        ISVehicleMechanics.doMenuTooltip({ vehicle = H.vehicle({ script = script }) }, "TeslaRoofRack", option)
        shown[car] = option.text
    end
    getText = realText
    check(shown.box == "Tooltip_vehicle_needempty:IGUI_MinidoracatTesla_Part_RoofBox"
        and shown.luggage == "Tooltip_vehicle_needempty:IGUI_MinidoracatTesla_Part_LuggageRack"
        and shown.semi == "Tooltip_vehicle_needempty:IGUI_VehiclePartTeslaRoofRack",
        "the Uninstall tooltip: the Roadsters' roof box and luggage rack, others as named")
end
check(m3w.names[1] == "IGUI_MinidoracatTesla_Part_GasTank" and m3w.names[3] == "IGUI_MinidoracatTesla_Part_TrunkLid",
    "Model 3: the shared EV names, and TrunkDoor shows the trunk lid (T.CarPartNames)")
local rdw = { vehicle = H.vehicle({ script = "Base.MinidoracatTesla_Roadster" }) }
ISVehicleMechanics.initParts(rdw)
check(rdw.names[1] == "IGUI_MinidoracatTesla_Part_GasTank" and rdw.names[3] == "IGUI_MinidoracatTesla_Part_TrunkLid"
    and T.partNameKey("Base.MinidoracatTesla_Roadster", "IGUI_VehiclePartEngineDoor") == "IGUI_MinidoracatTesla_Part_EngineDoor"
    and T.partNameKey("Base.MinidoracatTesla_Roadster", "IGUI_VehiclePartSoftTop") == nil,
    "Roadster (2.5 owner's manual): Trunk = the trunk lid, Hood, the soft top keeps its own key IGUI_VehiclePartSoftTop")
do -- Cybercab (rider guide): Trunk = the trunk lid; the hood keeps vanilla's own words (ours say frunk lid in CN, PL, PTBR,
-- RU), the outside menu's hood entries too; the lock tip names the doors and the trunk
local CC = "Base.MinidoracatTesla_Cybercab"
local ccw = { vehicle = H.vehicle({ script = CC }) }
ISVehicleMechanics.initParts(ccw)
local same = true
for _, k in ipairs({ "IGUI_VehiclePartEngineDoor", "IGUI_OpenHood", "IGUI_CloseHood", "IGUI_LockHood", "IGUI_UnlockHood" }) do
    same = same and T.partNameKey(CC, k) == k
end
check(ccw.names[1] == "IGUI_MinidoracatTesla_Part_GasTank" and ccw.names[3] == "IGUI_MinidoracatTesla_Part_TrunkLid" and same
    and T.partNameKey(CC, "IGUI_MinidoracatTesla_Tip_AppLock") == "IGUI_MinidoracatTesla_Tip_AppLockLid"
    and T.partNameKey("Base.MinidoracatTesla_ModelY", "IGUI_OpenHood") == "IGUI_MinidoracatTesla_OpenFrunk",
    "Cybercab: the trunk lid, vanilla's hood words (no front trunk); the Model Y still opens its frunk")
end
do -- Semi (no front or rear trunk): the hood in vanilla's words too, the app's texts its own; the axles and jump seat
local SM = "Base.MinidoracatTesla_Semi"
local same = true
for _, k in ipairs({ "IGUI_VehiclePartEngineDoor", "IGUI_OpenHood", "IGUI_CloseHood", "IGUI_LockHood", "IGUI_UnlockHood" }) do
    same = same and T.partNameKey(SM, k) == k
end
check(same and T.partNameKey(SM, "IGUI_MinidoracatTesla_Tip_AppLock") == "IGUI_MinidoracatTesla_Tip_AppLockSemi"
    and T.partNameKey(SM, "IGUI_MinidoracatTesla_Tip_AppUnlock") == "IGUI_MinidoracatTesla_Tip_AppUnlockSemi"
    and T.partNameKey(SM, "IGUI_MinidoracatTesla_App_ControlsSub") == "IGUI_MinidoracatTesla_App_ControlsSubSemi"
    and T.partNameKey(SM, "IGUI_VehiclePartTireRearLeft") == "IGUI_MinidoracatTesla_Part_TireMidAxle"
    and T.partNameKey(SM, "IGUI_VehiclePartBrakeRearLeft") == "IGUI_MinidoracatTesla_Part_BrakeMidAxle"
    and T.partNameKey(SM, "IGUI_VehiclePartSuspensionRearRight") == "IGUI_MinidoracatTesla_Part_SuspensionRearAxle"
    and T.partNameKey(SM, "IGUI_VehiclePartBrakeFrontLeft") == T.PartNames.IGUI_VehiclePartBrakeFrontLeft,
    "Semi: vanilla's hood words, its own lock tips and controls line (two doors, flash and honk), the axles' tires, "
    .. "brakes and suspension (the front ones as on every Tesla)")
end
check(ISVehicleMechanics.render(tw) == "IGUI_MinidoracatTesla_OutOfCharge", "Tesla: empty pack says out of charge")
do -- PartNames also rewrites the denominator of getTextOrNull("IGUI_Vehicle_ContainerCapacity_Electricity", ...)
    local savedNull = getTextOrNull
    local got = {}
    local customNull = function(k, a1) got[#got + 1] = { k, a1 }; return tostring(k) .. ":" .. tostring(a1) end
    getTextOrNull = customNull
    local capCar = H.vehicle({ script = "Base.MinidoracatTesla_Semi", kwh = 400 })
    capCar.parts.GasTank:setCondition(37)
    local fakeWin = { vehicle = capCar, draw = function()
        return getTextOrNull("IGUI_Vehicle_ContainerCapacity_Electricity", "400 / 822"),
            getTextOrNull("IGUI_Vehicle_ContainerCapacity_Other", "10 / 20")
    end }
    T.withPartNames(fakeWin, "draw", function(self) return self.vehicle end)
    local a, b = fakeWin:draw()
    check(a == "IGUI_Vehicle_ContainerCapacity_Electricity:400 / 563.07"
        and b == "IGUI_Vehicle_ContainerCapacity_Other:10 / 20"
        and getTextOrNull == customNull and got[1][2] == "400 / 563.07" and got[2][2] == "10 / 20",
        "PartNames: Electricity capacity denominator replaced by effective capacity (563.07), other keys untouched")
    check(getTextOrNull("IGUI_Vehicle_ContainerCapacity_Electricity", "400 / 822") == "IGUI_Vehicle_ContainerCapacity_Electricity:400 / 822",
        "PartNames: getTextOrNull restored after wrapped call")
    -- Cybercab at 1% with the full capacity loss: 0.476 kWh, never shown as 0; raw charge above it reads full
    local sb = SandboxVars.MinidoracatTesla
    local loss0 = sb.BatteryCapacityLoss
    sb.BatteryCapacityLoss = 1
    local cc = H.vehicle({ script = "Base.MinidoracatTesla_Cybercab", kwh = 10 })
    cc.parts.GasTank:setCondition(1)
    local ccWin = { vehicle = cc, draw = function() return getTextOrNull("IGUI_Vehicle_ContainerCapacity_Electricity", "10 / 48") end }
    T.withPartNames(ccWin, "draw", function(self) return self.vehicle end)
    check(ccWin:draw() == "IGUI_Vehicle_ContainerCapacity_Electricity:0.476 / 0.476",
        "PartNames: Cybercab 1% at full loss reads 0.476 / 0.476 (charge above the worn pack reads full)")
    sb.BatteryCapacityLoss = loss0
    getTextOrNull = savedNull
    H.removeVehicle(capCar)
    H.removeVehicle(cc)
end
local vw = { vehicle = H.vehicle({ script = "Base.CarNormal" }) }
ISVehicleMechanics.initParts(vw)
check(vw.names[1] == "IGUI_VehiclePartGasTank" and getText == vanillaGetText, "vanilla car: vanilla names, getText restored")
tw.boom = true
check(not pcall(ISVehicleMechanics.render, tw) and getText == vanillaGetText, "error inside: getText still restored")
local p = { target = H.vehicle({}), getVehicle = function() return nil end }
ISVehicleMenu.showRadialMenuOutside(p)
check(p.label == "IGUI_MinidoracatTesla_OpenFrunk", "outside radial: Open Frunk on a Tesla")
local function container(v, id)
    local part = { getId = function() return id end, getVehicle = function() return v end }
    return { getVehiclePart = function() return part end }
end
local function button(c, name) return ISInventoryPage.addContainerButton({}, c, nil, name, name) end
local b = button(container(H.vehicle({}), "TruckBed"), "IGUI_VehiclePartTruckBed")
check(b.name == "IGUI_MinidoracatTesla_Part_TruckBed" and b.tooltip == b.name, "inventory window: a Tesla's trunk button says Rear Trunk")
b = button(container(H.vehicle({ script = "Base.CarNormal" }), "TruckBed"), "IGUI_VehiclePartTruckBed")
check(b.name == "IGUI_VehiclePartTruckBed", "inventory window: a vanilla car's trunk keeps its name")
b = button(container(H.vehicle({}), "SeatFrontLeft"), "IGUI_VehiclePartSeatFrontLeft")
check(b.name == "IGUI_VehiclePartSeatFrontLeft", "inventory window: unmapped Tesla parts (seats) keep their name")
b = button({ getVehiclePart = function() return nil end }, "bag")
check(b.name == "bag", "inventory window: non-vehicle containers untouched")
local mapped = 0
for _ in pairs(T.PartNames) do mapped = mapped + 1 end
check(mapped == 16, "16 vanilla keys mapped (7 parts, category, out of charge, 3 engine labels, 4 hood actions)")

H.section("cargo capacities (each car script)")
-- trunk anchored to the vanilla class (Model Y: SUV NormalTrunk2 85; Model 3: sedan NormalTrunk3 45), frunk by the
-- owner's manual ratio (Model Y 114 / 835 L, Model 3 88 / 594 L, Model S 89 / 709 L: a liftback, the sedan's 45)
-- Model X: SUV class like the Model Y; frunk 183 L against the 6-seat car's 935 L behind the 2nd row. Model Y L: the SUV
-- class too; its frunk is the Model Y's 116 L (China owner's manual p.202-203, both tables), so the Model Y's capacity
-- and ratio (user 2026-11-11)
for _, c in ipairs({ { "ModelY", 85, 12, 114 / 835 }, { "Model3", 45, 7, 88 / 594 }, { "ModelS", 45, 6, 89 / 709 }, { "ModelX", 85, 17, 183 / 935 },
    { "ModelYL", 85, 12, 114 / 835 } }) do
    local f = assert(io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/scripts/vehicles/MinidoracatTesla_"
        .. c[1] .. ".txt", "r"))
    local script = f:read("*a")
    f:close()
    local function partCapacity(id)
        local body = script:match("\n        part " .. id .. "\n        {(.-)\n        }")
        return body and tonumber(body:match("capacity%s*=%s*(%d+)"))
    end
    local trunk, frunkCap = partCapacity("TruckBed"), partCapacity("Frunk")
    check(trunk == c[2] and frunkCap == c[3], c[1] .. ": TruckBed " .. tostring(trunk) .. ", Frunk " .. tostring(frunkCap))
    check(trunk and frunkCap and math.abs(frunkCap - trunk * c[4]) < 0.5, c[1] .. ": frunk / trunk follows the manual's litres")
end
-- Roadster (the body's vehicle script): the trunk the vanilla sports car class, a front space the smallest the body
-- holds (the 2.5 has none under the hood; the user chose every feature, roadster.md); the soft top a door part
do
    local f = assert(io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/scripts/vehicles/MinidoracatTesla_Roadster.txt", "r"))
    local script = f:read("*a")
    f:close()
    local function block(id) return script:match("\n        part " .. id .. "\n        {(.-)\n        }") end
    local trunk = tonumber((block("TruckBed") or ""):match("capacity%s*=%s*(%d+)"))
    local frunkCap = tonumber((block("Frunk") or ""):match("capacity%s*=%s*(%d+)"))
    check(trunk and frunkCap and frunkCap > 0 and frunkCap < trunk, "Roadster: TruckBed " .. tostring(trunk) .. ", a smaller Frunk " .. tostring(frunkCap))
    local top = block("SoftTop") or ""
    check(top:find("door", 1, true) and top:find("anim Open", 1, true) and top:find("anim Close", 1, true),
        "Roadster: part SoftTop is a door with Open / Close anims (RoadsterLua-needs.md)")
    check(top:find("\n%s*area%s*=%s*SeatFrontLeft,") and not top:find("use%s*=", 1),
        "Roadster: SoftTop has an area (vanilla fit / take off / repair walk to it) and no use (nothing on foot opens it)")
    check(not script:find("part DoorRear", 1, true) and not script:find("part SeatRear", 1, true), "Roadster: two doors, two seats")
end
