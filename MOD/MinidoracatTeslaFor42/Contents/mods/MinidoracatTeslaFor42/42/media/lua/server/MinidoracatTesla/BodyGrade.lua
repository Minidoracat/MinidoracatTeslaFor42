-- Body parts (doors, hood, tailgate, seats, windows; card #145 A) list all three grades with specificItem = false
-- (MinidoracatTesla_template.txt), so a part of any grade fits. Vanilla's create then picks one entry of such a list at
-- random (VehicleUtils.createPartInventoryItem, Vehicles.lua:1158-1176: about 33 / 22 / 45 %): a type 3 car would spawn
-- with Standard and Heavy-Duty doors and seats. With specificItem = true the list held only the car's own grade
-- (VehicleScript.java:926-927). So for a new Tesla the choice for a <name>1;<name>2;<name>3 list is set to its own
-- mechanicType first, under the key vanilla reads (getChoosenParts: one choice per list per car, so all four doors
-- still match). Lists of another shape (tyres, brakes: three kinds of one grade) stay vanilla's random pick.
-- In server/ because Vehicles.lua is (vanilla files load before mods; PartKeys.lua's note).
local T = MinidoracatTesla
local create = VehicleUtils.createPartInventoryItem

-- the <name>n entry when the list is exactly <name>1;<name>2;<name>3, else nil
local function ownGrade(types, n)
    if types:size() ~= 3 or n < 1 or n > 3 then return nil end
    local base = types:get(0):sub(1, -2)
    for i = 0, 2 do
        if types:get(i) ~= base .. (i + 1) then return nil end
    end
    return base .. n
end

function VehicleUtils.createPartInventoryItem(part)
    local v, types = part:getVehicle(), part:getItemType()
    if v and types and not part:getInventoryItem() and T.isTesla(v) then
        local own = ownGrade(types, v:getScript():getMechanicType())
        if own then
            local key = types:get(0) .. ";" .. types:get(1) .. ";" .. types:get(2) .. ";" -- Vehicles.lua:1159-1162
            local chosen = v:getChoosenParts()
            if not chosen:get(key) then chosen:put(key, own) end
        end
    end
    return create(part)
end
