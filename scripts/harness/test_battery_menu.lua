-- Mechanics window, Tesla batteries:
--   - Install submenu: 0% packs are NOT listed (negative assertion; vanilla skips 0% items).
--   - Repair option: greyed out with PackInfo_Dead tooltip when the fitted pack is at 0% condition; untouched at 1%+.
--   - Part Info: dynamically assembled from live condition/capacity and server sandbox settings (capLoss, wearMul).
local T = MinidoracatTesla
local check = H.check

local faked = { "ISVehicleMechanics", "ISContextMenu", "ISVehiclePartMenu", "VehicleUtils", "ISToolTip",
    "getItemName", "getItemDisplayName", "getSpecificPlayer", "getText" }
local saved = {}
for _, k in ipairs(faked) do saved[k] = rawget(_G, k) end
local savedLoss = SandboxVars.MinidoracatTesla.BatteryCapacityLoss
local savedWear = SandboxVars.MinidoracatTesla.BatteryWearMultiplier

local subs = {}
local Menu = {}
Menu.__index = Menu
local function menu()
    local m = setmetatable({ options = {} }, Menu)
    subs[#subs + 1] = m
    m.subOptionNums = #subs
    return m
end
function Menu:addOption(name, target, onSelect, param1, param2)
    local o = { name = name, target = target, onSelect = onSelect, param1 = param1, param2 = param2 }
    self.options[#self.options + 1] = o
    return o
end
function Menu:getOptionFromName(name)
    for _, o in ipairs(self.options) do if o.name == name then return o end end
end
function Menu:addSubMenu(o, m) o.subOption = m.subOptionNums end
function Menu:getSubMenu(n) return subs[n] end
ISContextMenu = { getNew = function() return menu() end }
ISVehiclePartMenu = { onInstallPart = function() end }
ISToolTip = { new = function() return { description = "", initialise = function() end } end }
function getItemName(t) return "name:" .. t end
function getItemDisplayName(t) return t end
function getSpecificPlayer(n) return "player" .. n end
function getText(key, ...)
    local n = select("#", ...)
    if n == 0 then return key end
    local args = { ... }
    return key .. "(" .. table.concat(args, ",") .. ")"
end

local function list(t) return { size = function() return #t end, get = function(_, i) return t[i + 1] end } end
local function pack(ft, cond)
    return { getFullType = function() return ft end, getCondition = function() return cond end,
        getDisplayName = function() return "pack" end }
end
local floor, bag = {}, {}
local function each(fn) for _, c in ipairs({ floor, bag }) do for _, it in ipairs(c) do fn(it) end end end
VehicleUtils = {
    getContainers = function()
        return { { getItems = function() return list(floor) end }, { getItems = function() return list(bag) end } }
    end,
    getItems = function() -- Vehicles.lua:1026-1053: above 0 only
        local byType = {}
        each(function(it)
            if it:getCondition() > 0 then
                local ft = it:getFullType()
                byType[ft] = byType[ft] or {}
                table.insert(byType[ft], it)
            end
        end)
        return byType
    end,
}

H.stub("Vehicles/ISUI/ISVehicleMechanics")
ISVehicleMechanics = { ghs = "<G>", bhs = "<B>" }
function ISVehicleMechanics:doMenuTooltip(part, option, lua, name)
    option.toolTip = { description = "vanilla-tip" }
end
function ISVehicleMechanics:doPartContextMenu(part)
    if self.paused then return end
    self.context = menu()
    if part:getInventoryItem() then
        local fix = self.context:addOption(getText("ContextMenu_Repair"), nil, nil)
        local sub = ISContextMenu:getNew(self.context)
        self.context:addSubMenu(fix, sub)
    else
        local install = self.context:addOption(getText("IGUI_Install"), self.chr)
        local sub = ISContextMenu:getNew(self.context)
        self.context:addSubMenu(install, sub)
        local typeToItem = VehicleUtils.getItems()
        local types = part:getItemType()
        for i = 0, types:size() - 1 do
            local t = types:get(i)
            local row = sub:addOption(getItemName(t), self.chr)
            if not typeToItem[t] then
                row.notAvailable = true
            else
                local items = ISContextMenu:getNew(sub)
                self.context:addSubMenu(row, items)
                for _, it in ipairs(typeToItem[t]) do
                    items:addOption(it:getDisplayName() .. " (" .. it:getCondition() .. "%)", self.chr,
                        ISVehiclePartMenu.onInstallPart, part, it)
                end
            end
        end
    end
    self.context:addOption(getText("ContextMenu_PartInfo"), self.chr).toolTip = { description = "vanilla" }
end
require "MinidoracatTesla/BatteryMenu"

local SEMI = "Base.MinidoracatTesla_SemiBattery"
local function car(script, noPack)
    local v = H.vehicle({ script = script, noPack = noPack })
    v.parts.GasTank.getItemType = function() return list({ SEMI }) end
    return v
end
local function open(part)
    local win = setmetatable({ chr = "player0", playerNum = 0 }, { __index = ISVehicleMechanics })
    ISVehicleMechanics.doPartContextMenu(win, part, 0, 0)
    return win
end
local function installRow(win)
    local install = win.context:getOptionFromName("IGUI_Install")
    local sub = install and install.subOption and subs[install.subOption]
    return sub and sub:getOptionFromName("name:" .. SEMI), install
end
local function picks(row) return row and row.subOption and subs[row.subOption].options or {} end

H.section("BatteryMenu: Install does not list 0% packs")
local semi = car("Base.MinidoracatTesla_Semi", true)
local gas = semi.parts.GasTank
local worn = pack(SEMI, 0)
floor, bag = { worn }, { pack(SEMI, 0) }
local row = installRow(open(gas))
check(row and row.notAvailable == true and row.subOption == nil and #picks(row) == 0,
    "only 0% packs around (floor and bag): Install row stays greyed, no 0% pack listed")

local good = pack(SEMI, 40)
floor, bag = { good, worn }, {}
local p = picks(installRow(open(gas)))
check(#p == 1 and p[1].param2 == good and p[1].name == "pack (40%)",
    "40% and 0% packs: only the 40% pack is listed; 0% is excluded")

local win = open(gas)
win.paused = true
ISVehicleMechanics.doPartContextMenu(win, gas, 0, 0)
check(win.context == nil, "vanilla builds nothing (paused): the last menu is not kept or changed")

H.section("BatteryMenu: Repair option at 0% vs 1%+")
local semiFit = car("Base.MinidoracatTesla_Semi", false)
local fgas = semiFit.parts.GasTank
fgas:setCondition(1)
local w1 = open(fgas)
local r1 = w1.context:getOptionFromName("ContextMenu_Repair")
check(r1 and not r1.notAvailable and r1.subOption ~= nil, "1% pack: Repair stays available with submenu")

fgas:getInventoryItem():setCondition(0, false)
local pending = open(fgas).context:getOptionFromName("ContextMenu_Repair")
check(fgas:getCondition() == 1 and pending.notAvailable and not pending.subOption,
    "item at 0% while the part still shows 1%: do not offer a repair the server refuses")
fgas:setCondition(0)
local w0 = open(fgas)
local r0 = w0.context:getOptionFromName("ContextMenu_Repair")
check(r0 and r0.notAvailable == true and r0.subOption == nil
    and r0.toolTip and r0.toolTip.description == "IGUI_MinidoracatTesla_PackInfo_Dead",
    "0% pack: Repair greyed out, submenu cleared, tooltip explains PackInfo_Dead")

local cn = car("Base.CarNormal", false)
cn.parts.GasTank:setCondition(0)
local rc = open(cn.parts.GasTank).context:getOptionFromName("ContextMenu_Repair")
check(rc and not rc.notAvailable and rc.subOption ~= nil, "vanilla car at 0%: Repair untouched")

H.section("BatteryMenu: dynamic Part Info")
local function info(part) return open(part).context:getOptionFromName("ContextMenu_PartInfo").toolTip.description end

SandboxVars.MinidoracatTesla.BatteryCapacityLoss = 0.5
SandboxVars.MinidoracatTesla.BatteryWearMultiplier = 1.0
fgas:setCondition(37)
local s37 = info(fgas)
check(s37:find("IGUI_MinidoracatTesla_PackInfo_Intro", 1, true) ~= nil
    and s37:find("IGUI_MinidoracatTesla_PackInfo_Now(37,563,822)", 1, true) ~= nil
    and s37:find("IGUI_MinidoracatTesla_PackInfo_Cap(75,50)", 1, true) ~= nil -- 1%: 1 - 0.99 x 0.5 = 50.5%, down
    and s37:find("IGUI_MinidoracatTesla_PackInfo_Wear<LINE>", 1, true) ~= nil
    and s37:find("IGUI_MinidoracatTesla_PackInfo_Damage", 1, true) ~= nil
    and s37:find("IGUI_MinidoracatTesla_PackInfo_Dead", 1, true) ~= nil
    and s37:find("IGUI_MinidoracatTesla_PackInfo_Repair", 1, true) ~= nil,
    "Semi 37% default sandbox: Now(37,563,822), Cap(75,50), Wear (1x), Damage, Dead, Repair")

SandboxVars.MinidoracatTesla.BatteryCapacityLoss = 0
SandboxVars.MinidoracatTesla.BatteryWearMultiplier = 0
local soff = info(fgas)
check(soff:find("IGUI_MinidoracatTesla_PackInfo_Now(37,822,822)", 1, true) ~= nil
    and soff:find("IGUI_MinidoracatTesla_PackInfo_CapOff", 1, true) ~= nil
    and soff:find("IGUI_MinidoracatTesla_PackInfo_WearOff", 1, true) ~= nil,
    "capLoss=0 and wearMul=0: CapOff, WearOff, full nominal usable capacity")

SandboxVars.MinidoracatTesla.BatteryCapacityLoss = 1.0
SandboxVars.MinidoracatTesla.BatteryWearMultiplier = 2.0
local s2 = info(fgas)
check(s2:find("IGUI_MinidoracatTesla_PackInfo_Now(37,304,822)", 1, true) ~= nil
    and s2:find("IGUI_MinidoracatTesla_PackInfo_Cap(50,1)", 1, true) ~= nil
    and s2:find("IGUI_MinidoracatTesla_PackInfo_WearN(0.5)", 1, true) ~= nil,
    "capLoss=1 and wearMul=2: Now(37,304,822), Cap(50,1), WearN(0.5)")

SandboxVars.MinidoracatTesla.BatteryWearMultiplier = 0.5
local s05 = info(fgas)
check(s05:find("IGUI_MinidoracatTesla_PackInfo_WearN(2)", 1, true) ~= nil,
    "wearMul=0.5: WearN(2) trims trailing .0")

local sempty = info(gas)
check(sempty:find("IGUI_MinidoracatTesla_PackInfo_Intro", 1, true) ~= nil
    and not sempty:find("IGUI_MinidoracatTesla_PackInfo_Now", 1, true),
    "empty pack slot: omits live Now line, keeps rules")

check(info(semiFit.parts.Battery) == "IGUI_MinidoracatTesla_CondInfoBattery", "12V: keeps CondInfoBattery")
check(info(cn.parts.GasTank) == "vanilla" and info(cn.parts.Battery) == "vanilla", "not a Tesla: vanilla's texts")

SandboxVars.MinidoracatTesla.BatteryCapacityLoss = savedLoss
SandboxVars.MinidoracatTesla.BatteryWearMultiplier = savedWear
for _, k in ipairs(faked) do rawset(_G, k, saved[k]) end
H.removeVehicle(semi)
H.removeVehicle(semiFit)
H.removeVehicle(cn)
