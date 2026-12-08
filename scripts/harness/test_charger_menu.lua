-- Charger right-click menu (client/MinidoracatTesla/ChargerMenu.lua): plug and unplug rows are greyed with the
-- server's reason (T.mayUseCable's) exactly when the shared cable rule (Chargers.lua) refuses, both charger kinds.
local check = H.check
H.side(true, false)
for _, m in ipairs({ "Map/CGlobalObjectSystem", "Map/CGlobalObject", "TimedActions/ISBaseTimedAction" }) do H.stub(m) end
local function derive(base, name) local c = setmetatable({ Type = name }, { __index = base }); c.__index = c; return c end
CGlobalObject = CGlobalObject or { derive = derive }
CGlobalObjectSystem = CGlobalObjectSystem or { derive = derive, RegisterSystemClass = function() end }
ISBaseTimedAction = ISBaseTimedAction or { derive = derive }
local savedMenu = ISWorldObjectContextMenu
ISWorldObjectContextMenu = { addToolTip = function() return { description = "" } end }
require "MinidoracatTesla/ChargerMenu"
local T = MinidoracatTesla

-- one plugged charger per kind; the client's synced GOS object says which car
local synced = {}
CMinidoracatTeslaChargerSystem.instance = { system = { getObjectAt = function(_, x, y, z)
    local o = synced[x .. "," .. y .. "," .. z]
    return o and { getModData = function() return o end } or nil
end } }
local function charger(x, sprite, vid)
    synced[x .. ",5,0"] = { x = x, y = 5, z = 0, vid = vid }
    local sq = { getX = function() return x end, getY = function() return 5 end, getZ = function() return 0 end,
        isOutside = function() return false end, isNoPower = function() return false end, -- indoors on the grid
        hasGridPower = function() return true end, getRoom = function() return {} end }
    return { getSquare = function() return sq end, getSprite = function() return { getName = function() return sprite end } end }
end
local function menu(playerObj, iso)
    local rows = {}
    local ctx = { addOption = function(_, text, target, fn, a, b)
        local opt = { name = text, target = target, onSelect = fn, param1 = a, param2 = b }
        rows[#rows + 1] = opt
        return opt
    end }
    local savedPlayer = getSpecificPlayer
    getSpecificPlayer = function() return playerObj end
    H.fire("OnFillWorldObjectContextMenu", 0, ctx, { iso }, false)
    getSpecificPlayer = savedPlayer
    for _, r in ipairs(rows) do
        if r.name == "ContextMenu_MinidoracatTesla_Unplug" then return r end
    end
end

local v = H.vehicle({ kwh = 20 })
for _, k in ipairs({ { "WallConnector", "minidoracat_tesla_01_0", 10 }, { "MobileConnector", "minidoracat_tesla_01_8", 20 } }) do
    local iso = charger(k[3], k[2], v:getId())
    T.Battery.part(v):getModData().chg = { x = k[3], y = 5, z = 0 } -- the car's side of the cable (T.chargerCar)
    v.locked = true
    local own = menu(H.player({ name = "own", keys = { [77] = true } }), iso)
    check(own ~= nil and not own.notAvailable, k[1] .. ": the key holder's Unplug row is live (car locked)")
    local mal = menu(H.player({ name = "mal" }), iso)
    check(mal ~= nil and mal.notAvailable == true and mal.toolTip.description == "IGUI_MinidoracatTesla_Deny_CAR_LOCKED",
        k[1] .. ": no key, car locked -> Unplug greyed with the server's CAR_LOCKED reason, no code appended")
    synced[k[3] .. ",5,0"].owner = "mal" -- mal placed this charger (synced from the server, ChargerSystem.lua)
    mal = menu(H.player({ name = "mal" }), iso)
    check(mal ~= nil and not mal.notAvailable, k[1] .. ": the charger's owner, no key, car locked -> Unplug live (T.mayUnplug)")
    synced[k[3] .. ",5,0"].owner = nil
    v.locked = false
    mal = menu(H.player({ name = "mal" }), iso)
    check(mal ~= nil and not mal.notAvailable, k[1] .. ": no key, car unlocked -> Unplug live")
end
local calls = 0
local rule = T.mayUseCable
T.mayUseCable = function(...) calls = calls + 1; return rule(...) end
T.Battery.part(v):getModData().chg = { x = 30, y = 5, z = 0 }
menu(H.player({ name = "mal" }), charger(30, "minidoracat_tesla_01_9", v:getId()))
T.mayUseCable = rule
check(calls == 1, "the menu asks the shared cable rule (T.mayUseCable), not a copy of it")

-- Mobile Connector without power (decisions.md 2026-10-28): one greyed row says where it works; with power, none
local function fakeSq(x, y, f)
    return { getX = function() return x end, getY = function() return y end, getZ = function() return 0 end,
        getVehicleContainer = function() return nil end, isNoPower = function() return false end,
        hasGridPower = function() return f.grid == true end, getRoom = function() return f.room end,
        getAdjacentSquare = function() return nil end, isOutside = function() return f.room == nil end,
        haveElectricity = function() return f.elec == true end, getGenerator = function() return f.gen end }
end
local function hintRow(f, genNext, sprite, vid)
    local here = fakeSq(40, 5, f)
    local running = { isActivated = function() return true end, getFuel = function() return 5 end,
        getSprite = function() return { getName = function() return "appliances_misc_01_0" end } end }
    local gsq = genNext and fakeSq(41, 6, { gen = running })
    local savedCell, savedPlayer = getCell, getSpecificPlayer
    getCell = function() return { getGridSquare = function(_, x, y)
        if x == 40 and y == 5 then return here elseif gsq and x == 41 and y == 6 then return gsq end
    end } end
    getSpecificPlayer = function() return H.player({ name = "own" }) end
    synced["40,5,0"] = { x = 40, y = 5, z = 0, vid = vid or false }
    local iso = { getSquare = function() return here end,
        getSprite = function() return { getName = function() return sprite or "minidoracat_tesla_01_8" end } end }
    local rows = {}
    local ctx = { addOption = function(_, text) local o = { name = text }; rows[#rows + 1] = o; return o end }
    H.fire("OnFillWorldObjectContextMenu", 0, ctx, { iso }, false)
    getCell, getSpecificPlayer = savedCell, savedPlayer
    for _, r in ipairs(rows) do
        if r.name == "ContextMenu_MinidoracatTesla_MobileNoPower" or r.name == "ContextMenu_MinidoracatTesla_SuperchargerNoPower" then return r end
    end
end
local noPow = hintRow({ elec = true })
check(noPow ~= nil and noPow.notAvailable == true, "Mobile Connector outdoors, only in a generator's range: a greyed 'no power here' row")
check(hintRow({ elec = true }, true) == nil, "running generator next to it: no hint")
check(hintRow({ room = {}, grid = true }) == nil, "indoors on the grid: no hint")
check(hintRow({ room = {}, elec = true }) == nil, "indoors on a generator's power: no hint")
check(hintRow({}, false, "minidoracat_tesla_01_0") == nil, "Wall Connector: no such row")
-- Supercharger (a gas pump's power rule): outdoors on the grid it has power; with none, its own row
local SCS = "minidoracat_tesla_01_16"
check(hintRow({ grid = true }, false, SCS) == nil, "Supercharger outdoors on the grid, no room near: no hint")
check(hintRow({ elec = true }, false, SCS) == nil, "Supercharger outdoors in a generator's range: no hint")
local scRow = hintRow({}, false, SCS)
check(scRow ~= nil and scRow.name == "ContextMenu_MinidoracatTesla_SuperchargerNoPower" and scRow.notAvailable == true,
    "Supercharger with no grid and no generator: its own greyed 'no power here' row")
T.Battery.part(v):getModData().chg = { x = 40, y = 5, z = 0 }
check(hintRow({ elec = true }, false, nil, v:getId()) ~= nil, "plugged in with no power: the row is there too (the card says nopower)")
T.Battery.part(v):getModData().chg = { x = 50, y = 5, z = 0 } -- the id now names a car plugged in elsewhere
local savedCell = getCell
getCell = function() return { getGridSquare = function() return nil end } end -- no Tesla near: just the plug placeholder
local reused = menu(H.player({ name = "own", keys = { [77] = true } }), charger(51, "minidoracat_tesla_01_8", v:getId()))
getCell = savedCell
check(reused == nil, "the charger's id names a car whose cable is elsewhere (reused id): no Unplug row for that car")
ISWorldObjectContextMenu = savedMenu
H.side(false, true)
