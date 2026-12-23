-- Model X's hitch rack, this player's side (shared/MinidoracatTesla/HitchRack.lua): where to stand, and why the menu
-- is grey.
require "Vehicles/ISUI/ISVehicleMechanics"
require "Vehicles/TimedActions/ISPathFindAction"
require "MinidoracatTesla/HitchRack"

local T = MinidoracatTesla
local H = T.HitchRack

-- Vanilla walks to an area's centre (PathFindBehavior2.java:546-569). The areas behind this car, TeslaHitch and
-- TruckBed, are one stretch of ground round the tray, its centre under it: go to the nearest of three spots beside and
-- behind the tray instead, all inside both areas. For the trunk only while the rack is on. In the car's own x and z
-- (squares, script area y); the tray is |x| <= 0.532, z -2.672..-1.900 (skf/roofrack.py model_x).
H.SPOTS = { { 0.90, -2.42 }, { -0.90, -2.42 }, { 0, -2.98 } }
local origStart = ISPathFindAction.start
function ISPathFindAction:start()
    local g = self.goal
    if g and g[1] == "VehicleArea" and (g[3] == "TeslaHitch" or g[3] == "TruckBed" and H.fitted(g[2])) then
        local v, spots, w = g[2], {}, Vector3f.new()
        for _, s in ipairs(H.SPOTS) do
            v:getWorldPos(s[1], 0, s[2], w)
            spots[#spots + 1] = w:x(); spots[#spots + 1] = w:y(); spots[#spots + 1] = math.floor(v:getZ())
        end
        self.goal = { "Nearest", spots }
    end
    return origStart(self)
end

-- "Install" is grey while something is on the hitch (T.InstallTest.HitchRack), and vanilla's list of needs has no line
-- for it
local origTooltip = ISVehicleMechanics.doMenuTooltip
function ISVehicleMechanics:doMenuTooltip(part, option, lua, ...)
    origTooltip(self, part, option, lua, ...)
    if lua == "install" and part:getId() == "TeslaHitchRack" and option.toolTip and H.towing(part:getVehicle()) then
        option.toolTip.description = option.toolTip.description .. " " .. ISVehicleMechanics.bhs .. " " .. T.denyText("TOWED") .. " <LINE>"
    end
end
