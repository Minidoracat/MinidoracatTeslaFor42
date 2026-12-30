-- Drive unit (Engine part) repair and salvage on a Tesla use Drive Unit Parts instead of vanilla Base.EngineParts.
-- Vanilla ISRepairEngine / ISTakeEngineParts hardcode "EngineParts" in complete() (shared/Vehicles/TimedActions/), so
-- the two actions below copy their complete() with our item and the same formulas. Vanilla's two actions refuse a
-- Tesla's drive unit. complete() runs on the server or in SP (LuaTimedActionNew.java:164-170); new()'s parameter
-- names stay as vanilla's.
require "Vehicles/TimedActions/ISRepairEngine"
require "Vehicles/TimedActions/ISTakeEngineParts"
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
local DU = {}
T.DriveUnit = DU
DU.ITEM = "Base.MinidoracatTesla_DriveUnitParts"

-- levels over the script's engine repair level (Tesla 6); the menu wants >= 0 (ISVehicleMechanics.lua:325,333)
function DU.skillOver(chr, vehicle)
    return chr:getPerkLevel(Perks.Mechanics) - vehicle:getScript():getEngineRepairLevel()
end

-- loose and one bag deep, as vanilla (ItemContainer.java:492-510); with Pack & Throw the same without its capsules' cargo
function DU.count(chr)
    local inv = chr:getInventory()
    if not MinidoracatPackThrow then return inv:getNumberOfItem(DU.ITEM, false, true) end
    local n, list = 0, T.ownItems(chr, DU.ITEM)
    for i = 0, list:size() - 1 do
        local bag = list:get(i):getContainer():getContainingItem()
        if not bag or bag:getContainer() == inv then n = n + 1 end
    end
    return n
end

function DU.canTake(chr, part, wrench) -- ISVehicleMechanics.lua:325
    return part:getCondition() > 10 and DU.skillOver(chr, part:getVehicle()) >= 0 and wrench ~= nil
end

function DU.canRepair(chr, part, wrench) -- ISVehicleMechanics.lua:333
    return part:getCondition() < 100 and DU.count(chr) > 0 and DU.skillOver(chr, part:getVehicle()) >= 0 and wrench ~= nil
end

-- ISRepairEngine.lua:47-58: each part adds 1 + skill/2 (max 5) until 100; returns the parts used
function DU.repair(part, n, skill)
    local per, done = math.min(1 + skill / 2, 5), 0
    for _ = 1, n do
        part:setCondition(part:getCondition() + per)
        done = done + 1
        if part:getCondition() >= 100 then
            part:setCondition(100)
            break
        end
    end
    return done
end

-- ISTakeEngineParts.lua:43-46: one part per random(c/3, c) condition points, c = max(20 - skill, 5)
function DU.salvage(cond, skill)
    local c = math.max(20 - skill, 5)
    c = ZombRand(c / 3, c)
    return math.floor(cond / c), c
end

-- a kit (server/Armor.lua A.around; not on an MP client) gives back what the car lost before fn and keeps fn's change:
-- otherwise the next minute gives salvaged condition back (parts for free, again) or the pending loss is dropped
local function kept(v, fn)
    local A = T.Armor
    if A and A.around then return A.around(v, fn) end
    return fn()
end

-- ---- complete() checks the same conditions as the mechanics menu (ISVehicleMechanics.lua:324-333 as DU.canTake /
-- DU.canRepair, DriveUnitMenu.lua queue): the drive unit, a wrench with some condition left in the mechanic's inventory
-- (bags in it included, a capsule's cargo not), a Drive Unit Part for a repair, and the mechanic on foot at the Engine
-- area the menu walks to (the menu gets out of the car first). The take's "above 10" is checked inside kept, on the
-- condition the parts are counted from. On an MP server; in SP the menu has checked them. nil, or why not.
local REACH = 2 -- tiles past the Engine area's half diagonal: the menu's walk (pathToVehicleArea) ends at its centre
local function refusal(a, take)
    if not isServer() then return nil end
    local part, item, chr, v = a.part, a.item, a.character, a.vehicle
    if not instanceof(part, "VehiclePart") or part:getId() ~= "Engine" then return "part" end
    local box = instanceof(item, "InventoryItem") and item:getOutermostContainer() -- through bags (InventoryItem.java:2256-2278)
    if box ~= chr:getInventory() or T.isCargo(item) or not item:hasTag(ItemTag.WRENCH) or item:getCondition() <= 0 then
        return "wrench"
    end
    if not take and DU.count(chr) <= 0 then return "parts" end
    if chr:getVehicle() then return "seated" end
    -- the area's size has the model scale in it (VehicleScript.java:481-486); a car without one fails the menu's walk
    local area = v:getScript():getAreaById(part:getArea())
    local c = area and v:getAreaCenter(part:getArea())
    if not c then return "area" end
    local w, h, dx, dy = area:getW(), area:getH(), chr:getX() - c:getX(), chr:getY() - c:getY()
    local reach = math.sqrt(w * w + h * h) / 2 + REACH
    if dx * dx + dy * dy > reach * reach then return "far" end
    return nil
end

-- a refusal on the server: one log line, as server/Armor.lua refuse
local function refuse(a, what, why)
    local part = a.part
    T.log("drive unit " .. what .. " refused vid=" .. a.vehicle:getId() .. " part="
        .. tostring(instanceof(part, "VehiclePart") and part:getId() or part) .. " by "
        .. tostring(a.character:getUsername()) .. " why=" .. why)
    return false
end

-- ---- vanilla actions refuse a Tesla
-- only on the drive unit: a job on any other part (another mod's heater repair) is not refused here, only kept
local function onDriveUnit(a) return T.isTesla(a.vehicle) and a.part:getId() == "Engine" end
for _, cls in ipairs({ ISRepairEngine, ISTakeEngineParts }) do
    local isValid, complete = cls.isValid, cls.complete
    function cls:isValid() return not onDriveUnit(self) and isValid(self) end
    function cls:complete()
        if onDriveUnit(self) then return false end
        return kept(self.vehicle, function() return complete(self) end)
    end
end

-- ---- repair: ISRepairEngine with Drive Unit Parts
ISMinidoracatTeslaRepairDriveUnit = ISRepairEngine:derive("ISMinidoracatTeslaRepairDriveUnit")

function ISMinidoracatTeslaRepairDriveUnit:isValid() return T.isTesla(self.vehicle) end

function ISMinidoracatTeslaRepairDriveUnit:start()
    self.item:setJobType(getText("IGUI_MinidoracatTesla_RepairDriveUnit"))
    self:setActionAnim("VehicleWorkOnMid")
end

-- ISRepairEngine.lua:37-89; also refuses a non-Tesla, a mechanic under the repair level and, on a server, what
-- refusal() asks; on a server the level and refusal() ones are logged by refuse.
-- A drive unit already at 100 once the kit has given back what it owed (snapshot 100, 99 now) is refused like the
-- menu refuses it (ISVehicleMechanics.lua:333, condition < 100): no part used, no XP, no mechanics item, complete
-- false and, unlike the refusals above, no line: a second mechanic finishing first gets here in normal play. The
-- kit's settle has already sent the condition.
function ISMinidoracatTeslaRepairDriveUnit:complete()
    local v, part, chr = self.vehicle, self.part, self.character
    if not part or not self.item or not T.isTesla(v) then return false end
    local skill = DU.skillOver(chr, v)
    if skill < 0 then return isServer() and refuse(self, "repair", "level") end
    local why = refusal(self, false)
    if why then return refuse(self, "repair", why) end
    local giveXP = chr:getMechanicsItem(v:getMechanicalID() .. "2") == nil
    local full
    local done = kept(v, function()
        if part:getCondition() >= 100 then full = true return 0 end
        return DU.repair(part, DU.count(chr), skill)
    end)
    if full then return false end
    if done > 0 then
        if giveXP then addXp(chr, Perks.Mechanics, done) end
        local used = T.ownItems(chr, DU.ITEM, done)
        for i = 0, used:size() - 1 do
            local item = used:get(i)
            local container = item:getContainer()
            if container then
                container:DoRemoveItem(item)
                sendRemoveItemFromContainer(container, item)
            end
        end
        v:transmitPartCondition(part)
    else
        addXp(chr, Perks.Mechanics, 1)
    end
    chr:sendObjectChange(IsoObjectChange.MECHANIC_ACTION_DONE, { success = (done > 0) })
    if done > 0 then
        chr:addMechanicsItem(self.item:getID() .. v:getMechanicalID() .. "1", part, getGameTime():getCalender():getTimeInMillis())
    else
        addXp(chr, Perks.Mechanics, 1)
    end
    chr:addMechanicsItem(v:getMechanicalID() .. "2", part, getGameTime():getCalender():getTimeInMillis())
    return true
end

function ISMinidoracatTeslaRepairDriveUnit:new(character, part, item, maxTimeInit)
    local o = ISRepairEngine.new(self, character, part, item, maxTimeInit)
    o.jobType = getText("IGUI_MinidoracatTesla_RepairDriveUnit")
    return o
end

-- ---- salvage: ISTakeEngineParts giving Drive Unit Parts
ISMinidoracatTeslaTakeDriveUnitParts = ISTakeEngineParts:derive("ISMinidoracatTeslaTakeDriveUnitParts")

function ISMinidoracatTeslaTakeDriveUnitParts:isValid() return T.isTesla(self.vehicle) end

function ISMinidoracatTeslaTakeDriveUnitParts:start()
    self.item:setJobType(getText("IGUI_MinidoracatTesla_TakeDriveUnitParts"))
end

-- ISTakeEngineParts.lua:31-71; same extra refusals as the repair. The parts are counted from the condition after the
-- kit has given back what it owed (inside kept, with the zeroing), not from the condition before it; on a server the
-- menu's "above 10" is asked of that same condition (a give-back counts there as it does for the parts).
function ISMinidoracatTeslaTakeDriveUnitParts:complete()
    local v, part, chr = self.vehicle, self.part, self.character
    if not part or not self.item or not T.isTesla(v) then return false end
    local skill = DU.skillOver(chr, v)
    if skill < 0 then return isServer() and refuse(self, "take", "level") end
    local why = refusal(self, true)
    if why then return refuse(self, "take", why) end
    local numParts = kept(v, function()
        if isServer() and part:getCondition() <= 10 then return nil end
        local n = DU.salvage(part:getCondition(), skill)
        part:setCondition(0)
        return n
    end)
    if not numParts then return refuse(self, "take", "condition") end
    if numParts > 0 then
        local items = chr:getInventory():AddItems(DU.ITEM, numParts)
        sendAddItemsToContainer(chr:getInventory(), items)
    else
        addXp(chr, Perks.Mechanics, 1)
    end
    v:transmitPartCondition(part)
    chr:sendObjectChange(IsoObjectChange.MECHANIC_ACTION_DONE, { success = (numParts > 0) })
    if numParts > 0 then
        chr:addMechanicsItem(self.item:getID() .. v:getMechanicalID() .. "1", part, getGameTime():getCalender():getTimeInMillis())
    else
        addXp(chr, Perks.Mechanics, 1)
    end
    if not chr:getMechanicsItem(v:getMechanicalID() .. "3") then
        addXp(chr, Perks.Mechanics, numParts / 2)
    end
    chr:addMechanicsItem(v:getMechanicalID() .. "3", part, getGameTime():getCalender():getTimeInMillis())
    return true
end

function ISMinidoracatTeslaTakeDriveUnitParts:new(character, part, item, maxTimeInit)
    local o = ISTakeEngineParts.new(self, character, part, item, maxTimeInit)
    o.jobType = getText("IGUI_MinidoracatTesla_TakeDriveUnitParts")
    return o
end

-- VehicleManager guards actions by exact class name (its Actions.lua:155-166, ActionGuards.lua G.install): ours run their
-- own complete(), so its guard on ISRepairEngine / ISTakeEngineParts never sees them. The same spec on both sides: the
-- client sends the intent its server guard asks for (its ClientGuards.lua:26-47). Before its install (OnServerStarted on
-- a server, OnGameStart elsewhere, its ActionGuards.lua:349-350): this shared file adds its handler first.
local function registerVM()
    local api = MinidoracatVehicleManagerAPI
    if not (api and api.registerActionAdapter) then return end
    for class, action in pairs({ ISMinidoracatTeslaRepairDriveUnit = "REPAIR", ISMinidoracatTeslaTakeDriveUnitParts = "SALVAGE" }) do
        api.registerActionAdapter({ class = class, action = action, stages = { "complete" }, push = { "condition" },
            vehicleOf = function(a) return a.part and a.part:getVehicle() end, partOf = function(a) return a.part end })
    end
end
if Events.OnServerStarted then Events.OnServerStarted.Add(registerVM) end
Events.OnGameStart.Add(registerVM)
