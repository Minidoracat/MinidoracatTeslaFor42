-- Tesla Semi and its trailers (Livery.lua L.TRAILERS): the hitch slice in the vehicle radial menu.
-- Vanilla's towing slices (ISVehicleMenu.lua:564-592, only called from the outside radial, :356) look for the other
-- vehicle within 6 squares of this one's square (ISVehicleTrailerUtils.lua:3-19); the 53 ft one's centre sits 7.97-8.03
-- squares from the Semi's (proto RESULTS.md:49), so vanilla never offers the pair. Here: the other half from the cell's
-- vehicles, the engine's own test (canAttachTrailer: the two points within 1 m, BaseVehicle.java:10354-10391), then
-- vanilla's walk, timed action and "attachTrailer" command (VehicleCommands.lua:330-341). No command of our own.
-- Unhitching stays vanilla's: the first two branches of doTowingMenu take any towing pair. Both walk through
-- ISVehicleTrailerUtils.walkToTrailer (onDetachTrailer too, ISVehicleMenu.lua:1738-1741), wrapped below for the fifth
-- wheel only: vanilla's spot behind it is inside the trailer. So is the detach action's distance check (SH.NEAR).
-- Wrapped, not replaced: every other vehicle (another MOD's trailers too) gets exactly vanilla's slices.
require "Vehicles/ISUI/ISVehicleMenu"
require "Vehicles/ISVehicleTrailerUtils"
require "Vehicles/TimedActions/ISAttachTrailerToVehicle"
require "Vehicles/TimedActions/ISDetachTrailerFromVehicle"
require "Vehicles/TimedActions/ISPathFindAction"
require "Definitions/ContainerButtonIcons"
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
local SH = {}
T.SemiHitch = SH
SH.TRACTOR = "Base.MinidoracatTesla_Semi"
-- the two sides of the hitch, their liveries too
local function isTractor(v) return T.Livery.baseOf(v) == SH.TRACTOR end
local function isTrailer(v) return T.Livery.isTrailer(v) end
SH.FIFTH_WHEEL, SH.KINGPIN = "mtsemi_fifthwheel", "mtsemi_kingpin"
-- as vanilla (ISVehicleMenu.lua:580-581): the server option only exists in MP
function SH.disabled()
    return isClient() and getServerOptions():getBoolean("DisableTrailerTowing")
end
-- the trailer's cargo part has its own id (the script's comment has why): vanilla's trailer icon for its loot button
ContainerButtonIcons.SemiTrailerCargo = ContainerButtonIcons.TrailerTrunk

-- the Semi and a trailer ready to hitch, from either one; nil when this is neither or no other half is in place.
-- IsoCell.vehicles is a HashSet (IsoCell.java:159,2732): no get(i), walk it with iterator() (HashSet and Iterator are
-- exposed, LuaManager.java:1709,1715). Runs once per menu opening. Same floor only: canAttachTrailer compares x and y
-- alone (BaseVehicle.java:10354-10391); vanilla looks on the vehicle's own level (ISVehicleTrailerUtils.lua:3-10).
local function level(v) return math.floor(v:getZ()) end
function SH.pair(vehicle)
    local tractor = isTractor(vehicle)
    if not (tractor or isTrailer(vehicle)) then return nil end
    local want = tractor and isTrailer or isTractor
    local z = level(vehicle)
    local it = getCell():getVehicles():iterator()
    while it:hasNext() do
        local o = it:next()
        if o ~= vehicle and want(o) and level(o) == z then
            local a, b = vehicle, o
            if not tractor then a, b = o, vehicle end
            if a:canAttachTrailer(b, SH.FIFTH_WHEEL, SH.KINGPIN) then return a, b end
        end
    end
end

-- Where the player stands to work the fifth wheel. Vanilla's spot is 0.35 past the towing car's box behind its hitch
-- (getPlayerTrailerLocalPos, BaseVehicle.java:10031-10045), and walkToTrailer drops it when that spot is not clear
-- (getPlayerTrailerWorldPos :10047-10058: lineClearCollide, whose end must not be in another car's polyPlusRadius,
-- LineClearCollideMain.java:213-219). The fifth wheel is under the trailer's nose: that spot is inside the trailer, so
-- vanilla finds no way to it, hitching or unhitching (semiA-hitch-2). Here: beside the fifth wheel, across the Semi,
-- each side stepping out until clear of the trailer's box by the same 0.35 (its polyPlusRadius is the box plus 0.15,
-- VehiclePoly.java:52-66, BaseVehicle.java:4224), within SH.REACH of the hitch (the detach action does nothing past
-- 4, ISDetachTrailerFromVehicle.lua:34). A flat list x, y, z per spot for ISPathFindAction:pathToNearest; nil: none.
SH.CLEAR, SH.STEP, SH.REACH = 0.35, 0.25, 3.5
local function clearOf(v, x, y)
    local l = v:getLocalPos(x, y, 0, Vector3f.new())
    local s = v:getScript()
    local e, c = s:getExtents(), s:getCenterOfMassOffset()
    return math.abs(l:x() - c:x()) > e:x() / 2 + SH.CLEAR or math.abs(l:z() - c:z()) > e:z() / 2 + SH.CLEAR
end
function SH.standPoints(semi, trailer)
    local hitch = semi:getTowingLocalPos(SH.FIFTH_WHEEL, Vector3f.new())
    if not hitch then return nil end
    local s = semi:getScript()
    local half = s:getExtents():x() / 2 + SH.CLEAR
    local cx, z = s:getCenterOfMassOffset():x(), level(semi)
    local out, w = {}, Vector3f.new()
    for side = 1, -1, -2 do -- local +x first: vanilla's "left"
        local x = cx + side * half
        while math.abs(x - hitch:x()) <= SH.REACH do
            semi:getWorldPos(x, 0, hitch:z(), w)
            if not trailer or clearOf(trailer, w:x(), w:y()) then
                out[#out + 1] = w:x(); out[#out + 1] = w:y(); out[#out + 1] = z
                break
            end
            x = x + side * SH.STEP
        end
    end
    if #out > 0 then return out end
end

-- vanilla's walk (ISVehicleTrailerUtils.lua:27-61) for every other car and hitch and for ISVehicleMechanics.cheat; for
-- the fifth wheel its own steps with our spots (and the fail callback vanilla meant: it names
-- ISVehicleMenu.onTrailerPathFail, which does not exist)
local origWalk = ISVehicleTrailerUtils.walkToTrailer
function ISVehicleTrailerUtils.walkToTrailer(playerObj, vehicle, attachment, nextAction)
    if ISVehicleMechanics.cheat or attachment ~= SH.FIFTH_WHEEL or not isTractor(vehicle) then
        return origWalk(playerObj, vehicle, attachment, nextAction)
    end
    local spots = SH.standPoints(vehicle, vehicle:getVehicleTowing() or nextAction and nextAction.vehicleB)
    if not spots then
        ISVehicleTrailerUtils.onTrailerPathFail(playerObj)
        return false
    end
    local action = ISPathFindAction:pathToNearest(playerObj, spots)
    action:setOnFail(ISVehicleTrailerUtils.onTrailerPathFail, playerObj)
    ISTimedActionQueue.add(action)
    if nextAction then ISTimedActionQueue.add(nextAction) end
    return true
end

-- Vehicle Mechanics on the Semi's trailers (the numbers are the 53 ft one's). No hood: ISVehicleMenu.onMechanic walks
-- pathToVehicleAdjacent (ISVehicleMenu.lua:1002-1005). The engine walks to the nearest of four spots 0.3 off each side and each end of the box
-- (PathFindBehavior2.java:497-546); the trailer's nose end is ~9.9 from its origin, and the window closes itself past 6
-- of the origin, Manhattan on the truncated position (ISVehicleMechanics.lua:20-22, IsoMovingObject.java:601), the
-- frame it opens in: from the nose end nothing happened (semimech-repro-a strl/front, DistTo 10.64); the tail end
-- (5.53 there) kept it open. Here: beside the box at its origin and 1.5 either way, each <= 2.1 straight from it (<= 5
-- that way), near the tyres and the cargo door (the script's areas), plus vanilla's two sides and tail inside the
-- window's reach (SH.WINDOW: the tail end when the heading lets it), so a trailer with both sides blocked still opens
-- from its tail; never the nose end: the 28 ft one's is 5.82 from its origin, and the walk may stop 0.23 short (perform
-- below). Worked out when the walk starts, as vanilla does (ISPathFindAction.lua:54-56): the trailer may have been
-- towed away while the walk waited in the queue. Every other vehicle: vanilla's spots.
SH.BESIDE, SH.WINDOW = { 0, -1.5, 1.5 }, 5.9
function SH.mechSpots(v)
    local s = v:getScript()
    local e, c = s:getExtents(), s:getCenterOfMassOffset()
    local half, cx, cz, z = e:x() / 2 + SH.CLEAR, c:x(), c:z(), level(v)
    local fx, fy = math.floor(v:getX()), math.floor(v:getY())
    local out, w = {}, Vector3f.new()
    local function add(lx, lz, ...)
        local reach = ...
        v:getWorldPos(lx, 0, lz, w)
        if not reach or math.abs(w:x() - fx) + math.abs(w:y() - fy) <= SH.WINDOW then
            out[#out + 1] = w:x(); out[#out + 1] = w:y(); out[#out + 1] = z
        end
    end
    for _, lz in ipairs(SH.BESIDE) do
        for side = 1, -1, -2 do add(cx + side * half, lz) end
    end
    local vx, vz = e:x() / 2 + 0.3, e:z() / 2 + 0.3
    add(cx - vx, cz, true); add(cx + vx, cz, true); add(cx, cz - vz, true)
    return out
end
-- no spot reachable: vanilla's walk stops without a word (ISPathFindAction.lua:16-33); vanilla's own spots would not
-- help (the sides and the tail are among these, the nose end is out of the window's reach), so say why instead
function SH.noSpot(chr)
    HaloTextHelper.addBadText(chr, T.denyText("SEMI_NO_SPOT"))
end
local origStart, origPerform = ISPathFindAction.start, ISPathFindAction.perform
function ISPathFindAction:start()
    local g = self.goal
    if g and g[1] == "VehicleAdjacent" and isTrailer(g[2]) then
        self.semiTrailer = g[2]
        self.goal = { "Nearest", SH.mechSpots(g[2]) }
        if not self.onFailFunc then self.onFailFunc, self.onFailArgs = SH.noSpot, { self.character } end
    end
    return origStart(self)
end
-- The engine's path ends where it could get to, not always on the spot asked for (PathFindBehavior2.java:1471-1481;
-- reach-f: 0.23 off), and the trailer may have moved meanwhile: past the window's own reach (ISVehicleMechanics.lua:20-22)
-- it would open and shut at once, so end as a failed walk does (ISPathFindAction.lua:23-33)
function ISPathFindAction:perform()
    local t = self.semiTrailer
    if t and self.character:DistTo(t:getX(), t:getY()) > 6 then
        local args = self.onFailArgs
        self.onFailFunc(args[1], args[2], args[3], args[4])
        return self:stop()
    end
    return origPerform(self)
end

-- Vanilla's action looks for the trailer again within 6 squares when it starts (ISAttachTrailerToVehicle.lua:42-48);
-- this one asks the engine about its own trailer, on the same floor (SH.pair)
SH.Attach = ISAttachTrailerToVehicle:derive("MinidoracatTeslaSemiAttach")
function SH.Attach:attachTrailer()
    local a, b = self.vehicleA, self.vehicleB
    if level(a) == level(b) and a:canAttachTrailer(b, self.attachmentA, self.attachmentB) then
        sendClientCommand(self.character, "vehicle", "attachTrailer", { vehicleA = a:getId(),
            vehicleB = b:getId(), attachmentA = self.attachmentA, attachmentB = self.attachmentB })
    end
end

-- Vanilla's detach gives up, silently, past 4 of the hitch, measured with DistTo(x, y): the int overload, Manhattan
-- on truncated coordinates (ISDetachTrailerFromVehicle.lua:34, IsoMovingObject.java:601-603). With the Semi on a
-- diagonal the driver's seat (3.47 straight) reads about 5 (semiE-incar-3), and a stand spot SH.REACH out can too.
-- For the fifth wheel: anyone in this Semi's cab once it stands (T.stopped: the slice may have been picked before it
-- moved off, and nothing stops a seated action), or the same 4 measured straight. Every other hitch: vanilla's.
SH.NEAR = 4
local origDetach = ISDetachTrailerFromVehicle.perform
function ISDetachTrailerFromVehicle:perform()
    local v, c, h = self.vehicle, self.character, self.hitchPos
    if self.attachment ~= SH.FIFTH_WHEEL or not isTractor(v) then return origDetach(self) end
    self:stopSound()
    local dx, dy = c:getX() - h:x(), c:getY() - h:y()
    local seated = c:getVehicle() == v
    if seated and T.stopped(v) or not seated and dx * dx + dy * dy <= SH.NEAR * SH.NEAR then
        sendClientCommand(c, "vehicle", "detachTrailer", { vehicle = v:getId() })
    end
    ISBaseTimedAction.perform(self)
end

local function onAttach(player, a, b, seated)
    local action = SH.Attach:new(player, a, b, SH.FIFTH_WHEEL, SH.KINGPIN)
    if seated then ISTimedActionQueue.add(action) else ISVehicleTrailerUtils.walkToTrailer(player, a, SH.FIFTH_WHEEL, action) end
end

local function onDetach(player, a)
    ISTimedActionQueue.add(ISDetachTrailerFromVehicle:new(player, a, SH.FIFTH_WHEEL))
end

-- vanilla's slice text and icon (ISVehicleMenu.lua:557-561)
local function addAttach(player, vehicle, menu, seated)
    if SH.disabled() then return end
    local a, b = SH.pair(vehicle)
    if not a then return end
    menu:addSlice(getText("ContextMenu_Vehicle_AttachTrailer", ISVehicleMenu.getVehicleDisplayName(b),
        ISVehicleMenu.getVehicleDisplayName(a)), getTexture("media/ui/ZoomIn.png"), onAttach, player, a, b, seated)
end

local origTowing = ISVehicleMenu.doTowingMenu
function ISVehicleMenu.doTowingMenu(playerObj, vehicle, menu)
    origTowing(playerObj, vehicle, menu)
    if not vehicle:getVehicleTowing() and not vehicle:getVehicleTowedBy() then addAttach(playerObj, vehicle, menu, false) end
end

-- On a stand spot with the trailer on (or still over the fifth wheel), V finds no car and toggles the UI instead
-- (ISUIHandler.lua:43-53): getNearVehicle wants a clear line from the player to where he faces the Semi, and the
-- trailer's nose (its box plus 0.15) lies across it (IsoPlayer.java:4302-4330; semiB-ssp-EN, semiF-ssp1
-- `vehicle=nil`). Vanilla's pick first; with none, the nearest Semi on this floor with a trailer at its fifth wheel
-- and the player within the spots' reach of it. One pass over the cell's cars per key released on foot away from
-- any car vanilla can pick (ISVehicleMenu.lua:1652).
local origPick = ISVehicleMenu.getVehicleToInteractWith
local hitchW
function ISVehicleMenu.getVehicleToInteractWith(playerObj)
    local v = origPick(playerObj)
    if v then return v end
    local px, py, z = playerObj:getX(), playerObj:getY(), math.floor(playerObj:getZ())
    local best = SH.REACH * SH.REACH
    local it = getCell():getVehicles():iterator()
    while it:hasNext() do
        local o = it:next()
        if isTractor(o) and level(o) == z then
            hitchW = hitchW or Vector3f.new()
            local h = o:getTowingLocalPos(SH.FIFTH_WHEEL, hitchW)
            if h then
                o:getWorldPos(h:x(), 0, h:z(), h)
                local dx, dy = h:x() - px, h:y() - py
                local d = dx * dx + dy * dy
                if d <= best and (o:getVehicleTowing() or SH.pair(o)) then v, best = o, d end
            end
        end
    end
    return v
end

-- the driver's radial: vanilla has no towing slices there; the toggle and paused-game returns as HUDRadial.lua.
-- Seated works: MP play gave the driver both cars' authority after the hitch (semiE-incar-1); the detach from the
-- seat goes through the wrapped perform above. Standing still only, like every Park-only action (T.stopped): vanilla
-- unhitches from outside, and a trailer this long let go at speed is a weapon.
local origRadial = ISVehicleMenu.showRadialMenu
function ISVehicleMenu.showRadialMenu(playerObj)
    local menu = getPlayerRadialMenu(playerObj:getPlayerNum())
    local wasOpen = menu:isReallyVisible()
    origRadial(playerObj)
    if wasOpen then return end
    local sc = UIManager.getSpeedControls()
    if sc and sc:getCurrentGameSpeed() == 0 then return end
    local v = playerObj:getVehicle()
    if not v or not isTractor(v) or not v:isDriver(playerObj) or not T.stopped(v) then return end
    local towed = v:getVehicleTowing()
    if towed then
        menu:addSlice(getText("ContextMenu_Vehicle_DetachTrailer", ISVehicleMenu.getVehicleDisplayName(towed)),
            getTexture("media/ui/ZoomOut.png"), onDetach, playerObj, v)
    else
        addAttach(playerObj, v, menu, true)
    end
end
