-- Mechanics window, Tesla batteries: an empty pack slot's Install submenu also lists this car's packs at 0 condition
-- (vanilla lists only items above 0), Part Info shows our texts. Real menu and install: E2E battery-menu-sp.
local T = MinidoracatTesla
local check = H.check

local faked = { "ISVehicleMechanics", "ISContextMenu", "ISVehiclePartMenu", "VehicleUtils", "getItemName",
    "getItemDisplayName", "getSpecificPlayer" }
local saved = {}
for _, k in ipairs(faked) do saved[k] = rawget(_G, k) end

-- ---- fakes: vanilla's context menu (ISContextMenu.lua: addOption :873, getOptionFromName :889, addSubMenu :1075,
-- getNew :1199, getSubMenu :1226), item lists, and the part menu vanilla builds (ISVehicleMechanics.lua:241-271, 314-321)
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
function getItemName(t) return "name:" .. t end
function getItemDisplayName(t) return t end
function getSpecificPlayer(n) return "player" .. n end

local function list(t) return { size = function() return #t end, get = function(_, i) return t[i + 1] end } end
local function pack(ft, cond)
    return { getFullType = function() return ft end, getCondition = function() return cond end,
        getDisplayName = function() return "pack" end }
end
local floor, bag = {}, {} -- what VehicleUtils.getContainers finds around the player: the floor and a bag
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
local canInstall = true -- vanilla's canInstallPart: tools, recipe, key
ISVehicleMechanics = { ghs = "<G>", bhs = "<B>" }
function ISVehicleMechanics:doMenuTooltip(part, option, lua, name)
    local d = "Needs : <LINE>"
    if name then
        d = d .. " " .. (VehicleUtils.getItems()[name] and "<G>" .. name .. " 1/1" or "<B>" .. name .. " 0/1") .. " <LINE>"
    end
    option.toolTip = { description = d .. " <G>Wrench <LINE>" }
end
function ISVehicleMechanics:doPartContextMenu(part)
    if self.paused then return end -- vanilla's early return (paused, or seated without admin): nothing built
    self.context = menu()
    if not part:getInventoryItem() then
        local install = self.context:addOption("IGUI_Install", self.chr)
        if not canInstall then
            install.notAvailable = true
            self:doMenuTooltip(part, install, "install", nil)
        else
            local sub = ISContextMenu:getNew(self.context)
            self.context:addSubMenu(install, sub)
            local typeToItem = VehicleUtils.getItems()
            local types = part:getItemType()
            for i = 0, types:size() - 1 do
                local t = types:get(i)
                local row = sub:addOption(getItemName(t), self.chr)
                self:doMenuTooltip(part, row, "install", t)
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
    end
    self.context:addOption("ContextMenu_PartInfo", self.chr).toolTip = { description = "vanilla" }
end
require "MinidoracatTesla/BatteryMenu"

local SEMI = "Base.MinidoracatTesla_SemiBattery"
local function car(script)
    local v = H.vehicle({ script = script, noPack = true })
    for _, p in pairs(v.parts) do p.getVehicle = function() return v end end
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
local function found(o) return o.toolTip.description:find("<G>" .. SEMI .. " 1/1 <LINE>", 1, true) ~= nil
    and not o.toolTip.description:find(" 0/1", 1, true) end

H.section("BatteryMenu: Install lists packs at 0")
local semi = car("Base.MinidoracatTesla_Semi")
local gas = semi.parts.GasTank
local worn = pack(SEMI, 0)
floor = { worn }
local row = installRow(open(gas))
local p = picks(row)
check(row and row.notAvailable == false and #p == 1 and p[1].name == "pack (0%)" and p[1].onSelect ==
    ISVehiclePartMenu.onInstallPart and p[1].param1 == gas and p[1].param2 == worn and p[1].target == "player0"
    and p[1].itemForTexture == worn, "only a 0% pack: the greyed row opens, the pack installs like vanilla's")
check(found(row) and found(p[1]), "...the row and the pack's tooltips show the pack as found (1/1)")

local good = pack(SEMI, 40)
floor = { good, worn }
p = picks(installRow(open(gas)))
check(#p == 2 and p[1].param2 == good and p[2].param2 == worn and p[2].name == "pack (0%)" and p[2].onSelect ==
    ISVehiclePartMenu.onInstallPart and p[2].itemForTexture == worn and found(p[2]),
    "a 40% and a 0% pack: vanilla's 40% first, the 0% added once after it")

floor = { pack("Base.MinidoracatTesla_ModelYBattery", 0), pack(SEMI, 3) }
p = picks(installRow(open(gas)))
check(#p == 1 and p[1].name == "pack (3%)", "another car's pack at 0 and a pack above 0: neither added")

local worn2 = pack(SEMI, 0)
floor, bag = { worn }, { worn2 }
p = picks(installRow(open(gas)))
check(#p == 2 and p[1].param2 == worn and p[2].param2 == worn2, "a 0% pack on the floor and one in a bag: both listed")
bag = {}

floor = { worn }
canInstall = false
local _, install = installRow(open(gas))
check(install.notAvailable == true and install.subOption == nil, "Install greyed by vanilla (tools, key): left greyed")
canInstall = true

local win = open(gas)
win.paused = true
ISVehicleMechanics.doPartContextMenu(win, gas, 0, 0)
check(win.context == nil, "vanilla builds nothing (paused): the last menu is not kept or changed")

local cn = car("Base.CarNormal")
row = installRow(open(cn.parts.GasTank))
check(row and row.notAvailable == true and row.subOption == nil, "not a Tesla: a 0% item is not added")

H.section("BatteryMenu: Part Info")
local function info(part) return open(part).context:getOptionFromName("ContextMenu_PartInfo").toolTip.description end
check(info(gas) == "IGUI_MinidoracatTesla_CondInfoGasTank", "empty pack slot: our text")
gas.item = good
check(info(gas) == "IGUI_MinidoracatTesla_CondInfoGasTank", "pack fitted: our text")
check(open(gas).context:getOptionFromName("IGUI_Install") == nil, "...and no Install row added")
check(info(semi.parts.Battery) == "IGUI_MinidoracatTesla_CondInfoBattery", "12V: our text")
check(info(cn.parts.GasTank) == "vanilla" and info(cn.parts.Battery) == "vanilla", "not a Tesla: vanilla's texts")

for _, k in ipairs(faked) do rawset(_G, k, saved[k]) end -- a global that was nil goes back to nil
H.removeVehicle(semi)
H.removeVehicle(cn)
