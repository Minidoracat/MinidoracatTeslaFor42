-- HitchRack.lua (shared) and HitchRackUI.lua (client), references/upgrades.md: Model X's hitch rack or something on the
-- rear hitch, never both -- asked by the menus (canAttachTrailer), done by the server or SP (addPointConstraint,
-- positionTrailer), either car of the pair, any hitch but `trailerfront`; the install test and an admin's repair; the
-- arguments handed on as they came; where a player stands to reach round the tray. Armor.lua's check when the work is
-- done is in test_armor.
local check = H.check
local T = MinidoracatTesla
local MEDIA = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua"
local saved = { BaseVehicle, __classmetatables, Vehicles, ISPathFindAction, ISVehicleMechanics, Vector3f, T.Init.RoofRack,
    T.Init.HitchRack, T.InstallTest, T.HitchRack }

-- the engine's method table; each call records its arguments with their number
local calls = {}
local function record(name, result)
    return function(self, ...) calls[#calls + 1] = { name = name, self = self, n = select("#", ...), ... } return result end
end
local methods
-- the two files run here without marking anything loaded: a real require of Upgrades.lua now would replace the T.Armor
-- that Armor.lua has filled (test_armor), which later tests use
local function load(path)
    local real = require
    require = function() return true end
    dofile(MEDIA .. path)
    require = real
end
local function reload(client, server)
    methods = { canAttachTrailer = record("can", true), addPointConstraint = record("add"), positionTrailer = record("pos") }
    BaseVehicle = { class = "BaseVehicle.class" }
    __classmetatables = { [BaseVehicle.class] = { __index = methods } }
    H.side(client, server)
    load("/shared/MinidoracatTesla/HitchRack.lua")
end
local function vehicle(rack)
    local v = { tx = 0, part = { item = rack and {} or nil } }
    function v.part:getInventoryItem() return self.item end
    function v.part:setInventoryItem(it) self.item = it end
    function v:getPartById(id) return rack ~= nil and id == "TeslaHitchRack" and self.part or nil end
    function v:getVehicleTowing() return self.towing end
    function v:getVehicleTowedBy() return self.towedBy end
    function v:getTowAttachmentSelf() return self.at end
    function v:isWaitingToReattachTowingPartner() return self.waiting == true end -- a saved pair, half of it loaded
    function v:transmitPartItem() self.tx = self.tx + 1 end
    return setmetatable(v, { __index = function(_, k) return methods[k] end })
end
local with, without, other = vehicle(true), vehicle(false), vehicle(nil) -- Model X with / without the rack, another car

H.section("hitch rack: no trailer on it")
reload(false, true)
local function can(a, b, x, y) calls = {}; return a:canAttachTrailer(b, x, y) and #calls == 1 end
check(not can(with, other, "trailer", "trailer") and not can(with, other, "trailer", "trailerfront") and #calls == 0,
    "with the rack: tows nothing, the engine not asked")
check(not can(other, with, "trailerfront", "trailer"), "with the rack: not towed backwards by its rear hitch, the other car asking")
check(can(other, with, "trailer", "trailerfront") and can(with, other, "trailerfront", "trailer"),
    "with the rack: its front hitch is free, both ways")
check(can(without, other, "trailer", "trailer") and can(other, without, "trailer", "trailer") and can(other, vehicle(nil), "trailer", "trailer"),
    "no rack fitted, or no such part: the engine's answer")
calls = {}
check(with:canAttachTrailer(nil, "trailerfront", "trailer") == true and calls[1].n == 3, "no other vehicle: the engine's business")

H.section("hitch rack: hitching itself (the server, SP)")
calls = {}
with:addPointConstraint({}, other, "trailer", "trailer")
other:addPointConstraint({}, with, "trailer", "trailer")
with:positionTrailer(other)
check(#calls == 0, "a hitch-on that raced the rack, either car, or a MOD's positionTrailer (it moves the trailer first): refused")
other:addPointConstraint(nil, without, "trailer", "trailer")
local c = calls[1]
check(#calls == 1 and c.self == other and c.n == 4 and c[1] == nil and c[2] == without and c[3] == "trailer" and c[4] == "trailer",
    "no rack: passed on as it came (a nil player, four arguments)")
other:addPointConstraint(nil, without, "trailer", "trailer", false)
without:positionTrailer(other)
without:positionTrailer(nil)
check(calls[2].n == 5 and calls[2][5] == false and calls[3].name == "pos" and calls[3].n == 1 and calls[4].n == 1,
    "...the five-argument overload and positionTrailer too")
calls = {}
load("/shared/MinidoracatTesla/HitchRack.lua") -- a Lua reload on the same method table
other:addPointConstraint(nil, without, "trailer", "trailer")
other:canAttachTrailer(without, "trailer", "trailer")
check(#calls == 2, "Lua reloaded: wrapped once, one engine call each")
local ours, asked = methods.canAttachTrailer, 0
methods.canAttachTrailer = function(...) asked = asked + 1; return ours(...) end -- another MOD, round our wrapper
load("/shared/MinidoracatTesla/HitchRack.lua")
calls = {}
check(other:canAttachTrailer(without, "trailer", "trailer") == true and asked == 1 and #calls == 1
    and not with:canAttachTrailer(other, "trailer", "trailer") and asked == 2,
    "...another MOD's wrapper on top stays through a reload, ours still says no under it")
reload(true, false)
calls = {}
with:addPointConstraint(nil, other, "trailer", "trailer")
check(#calls == 1 and not can(with, other, "trailer", "trailer"),
    "an MP client: repeats the hitch the server made (TowLink), but offers none")

H.section("hitch rack: fitting it while something is hitched")
reload(false, false)
local vanillaTest = true
Vehicles = { InstallTest = { Default = function() return vanillaTest end } }
local function installs(tows, towedBy, at)
    without.towing, without.towedBy, without.at = tows, towedBy, at
    return T.InstallTest.HitchRack(without, without.part, {}) == true
end
check(installs(nil, nil, nil) and installs(nil, other, "trailerfront"), "nothing hitched, or towed by the front: vanilla's test")
check(not installs(other, nil, "trailer") and not installs(nil, other, "trailer"), "towing, or towed by the rear hitch: grey")
without.waiting = true
check(not installs(nil, nil, "trailer") and not installs(nil, nil, nil), "a saved pair, the other half not loaded yet (the towed car saves no hitch): grey")
check(installs(nil, nil, "trailerfront") and installs(nil, other, "trailerfront"),
    "...hitched to the front one, or a dedicated server's live pair (always \"waiting\", it has no constraint): vanilla's test")
without.waiting = nil
vanillaTest = false
check(not installs(nil, nil, nil), "vanilla's test says no: no")
local synced
T.Init.RoofRack = function(_, p) synced = p.item ~= nil end
local function repaired(tows)
    local v = vehicle(true)
    v.towing, v.at = tows, "trailer"
    T.Init.HitchRack(v, v.part)
    return v
end
local r = repaired(other)
check(r.part.item == nil and r.tx == 1 and synced == false, "an admin's repair fits it on a car that tows: off again, sent, the look follows")
r = repaired(nil)
check(r.part.item ~= nil and r.tx == 0 and synced == true, "...on any other, or a load (nothing hitched yet): stays")
local loaded = vehicle(true)
loaded.waiting = true
T.Init.HitchRack(loaded, loaded.part)
check(loaded.part.item ~= nil and loaded.tx == 0, "...loaded before the car that tows it by the front hitch: the rack is not lost")
H.side(true, false)
r = repaired(other)
check(r.part.item ~= nil and r.tx == 0, "...an MP client decides nothing")

H.section("hitch rack: where a player stands")
ISPathFindAction = { start = function(self) self.engineGoal = self.goal end }
ISVehicleMechanics = { bhs = "<B>", doMenuTooltip = function(_, _, option) option.toolTip = { description = "vanilla" } end }
Vector3f = { new = function()
    local v = {}
    function v:x() return self._x end
    function v:y() return self._y end
    return v
end }
load("/client/MinidoracatTesla/HitchRackUI.lua")
local function goal(v, area)
    function v:getWorldPos(lx, _, lz, w) w._x, w._y = 100 + lx, 200 + lz end
    function v:getZ() return 1.4 end
    local a = setmetatable({ goal = { "VehicleArea", v, area } }, { __index = ISPathFindAction })
    a:start()
    return a.engineGoal
end
local function spots(g) return g[1] == "Nearest" and #g[2] == 9 and g[2] end
local s = spots(goal(with, "TruckBed"))
check(s and s[1] == 100.9 and s[2] == 197.58 and s[3] == 1 and s[4] == 99.1 and s[7] == 100 and s[8] == 197.02,
    "the trunk, rack fitted: the nearest of beside the tray (left, right) and behind it, on the car's floor")
check(spots(goal(without, "TeslaHitch")), "fitting the rack: the same spots (it will stand there)")
check(goal(without, "TruckBed")[1] == "VehicleArea" and goal(other, "TruckBed")[1] == "VehicleArea"
    and goal(with, "SeatFrontLeft")[1] == "VehicleArea", "no rack, another car, another area: vanilla's walk")
local MX = io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/scripts/vehicles/MinidoracatTesla_ModelX.txt"):read("*a")
local okIn = true
for _, area in ipairs({ "TruckBed", "TeslaHitch" }) do
    local x, y, w, h = MX:match("area " .. area .. "%s*{%s*xywh = ([%d%.%-]+) ([%d%.%-]+) ([%d%.%-]+) ([%d%.%-]+),")
    x, y, w, h = x * 1.82, y * 1.82, w * 1.82, h * 1.82
    for _, p in ipairs(T.HitchRack.SPOTS) do
        okIn = okIn and math.abs(p[1] - x) < w / 2 - 0.05 and math.abs(p[2] - y) < h / 2 - 0.05
    end
end
check(okIn, "every spot at least 0.05 inside both areas of Model X's script")
local function tip(v, id, lua)
    local option = {}
    ISVehicleMechanics:doMenuTooltip({ getId = function() return id end, getVehicle = function() return v end }, option, lua)
    return option.toolTip.description
end
without.towing, without.towedBy, without.at = other, nil, "trailer"
check(tip(without, "TeslaHitchRack", "install"):find(T.denyText("TOWED"), 1, true), "the grey Install says why: something is hitched")
check(tip(without, "TeslaHitchRack", "uninstall") == "vanilla" and tip(without, "TeslaArmor", "install") == "vanilla"
    and tip(with, "TeslaHitchRack", "install") == "vanilla", "...no other line gets it")

BaseVehicle, __classmetatables, Vehicles, ISPathFindAction, ISVehicleMechanics, Vector3f, T.Init.RoofRack,
    T.Init.HitchRack, T.InstallTest, T.HitchRack = table.unpack(saved, 1, 10)
H.side(false, true)
