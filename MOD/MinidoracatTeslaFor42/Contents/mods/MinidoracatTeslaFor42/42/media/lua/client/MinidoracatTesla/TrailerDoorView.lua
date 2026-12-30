-- The Semi trailers' rear doors stand open while anyone looks into the box (issue #27): this machine's half. It tells
-- the server when one of its players starts or stops looking (server TrailerDoors.lua) and swings the doors when the
-- server says so. Looking = the loot window is shown and its container is the box, or a bag in it.
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Net"
require "MinidoracatTesla/Livery"
require "ISUI/ISInventoryPage"

local T = MinidoracatTesla
local DV = {}
T.TrailerDoorView = DV
-- walking up to the back selects the box by itself, so passing by does not open the doors, and turning away for a
-- moment does not shut them
DV.OPEN_MS, DV.CLOSE_MS = 400, 2500
DV.SWING_MS = 1500 -- the swing (1.25 s, the anims' rate in the trailers' scripts) and a little more

-- [player number] = { vid = the trailer he looks into or nil, told = the one the server was told, due = when to tell }
local looks = {}

-- the id of the trailer this loot window shows the box of, or nil
function DV.trailerIn(page)
    if page.onCharacter or not page:isReallyVisible() or page.isCollapsed then return nil end
    local c = page.inventoryPane and page.inventoryPane.inventory
    c = c and (c:getOutermostContainer() or c)
    local part = c and c:getVehiclePart()
    if not part or part:getId() ~= "SemiTrailerCargo" then return nil end
    local v = part:getVehicle()
    return v and T.Livery.isTrailer(v) and v:getId() or nil
end

local ticking = false
local function tick()
    local now, left = getTimestampMs(), false
    for pn, w in pairs(looks) do
        if w.due and now >= w.due then
            w.due = nil
            local p = getSpecificPlayer(pn)
            if p then
                if w.told then T.request(p, "trailerDoors", { vid = w.told, open = false }) end
                if w.vid then T.request(p, "trailerDoors", { vid = w.vid, open = true }) end
            end
            w.told = w.vid
        end
        left = left or w.due ~= nil
    end
    if left then return end
    ticking = false
    Events.OnTick.Remove(tick)
end

function DV.look(page)
    local pn = page.player
    local w = looks[pn]
    local vid = DV.trailerIn(page)
    if not w then
        if not vid then return end
        w = {}
        looks[pn] = w
    end
    if vid == w.told then
        w.vid, w.due = vid, nil
        return
    end
    if w.due and vid == w.vid then return end
    w.vid = vid
    local was = not vid and getVehicleById(w.told)
    w.due = getTimestampMs() + (vid and DV.OPEN_MS or was and not T.stopped(was) and 0 or DV.CLOSE_MS)
    if ticking then return end
    ticking = true
    Events.OnTick.Add(tick)
end

-- Every way the window changes what it shows goes through one of these: opened, collapsed or closed (the sounds:
-- ISInventoryPage.lua:728, 1072-1086), another container (setNewContainer), the list built anew as the player or the
-- trailer moves (the event)
for _, name in ipairs({ "playContainerOpenSound", "playContainerCloseSound", "setNewContainer" }) do
    local orig = ISInventoryPage[name]
    ISInventoryPage[name] = function(self, ...)
        local r = orig(self, ...)
        DV.look(self)
        return r
    end
end
Events.OnRefreshInventoryWindowContainers.Add(function(page, step) if step == "end" then DV.look(page) end end)
-- a new character starts with nothing told; the server drops the dead one itself
Events.OnPlayerDeath.Add(function(p) if p:isLocalPlayer() then looks[p:getPlayerNum()] = nil end end)

-- { vid, open, again }; again: they were open already, for a client that shows them shut (model built anew, trailer
-- loaded since): the open pose, no swing and no sound
local swung = {} -- [vehicle id] = when its doors opened here, nil once shut
T.ClientCommands.trailerDoors = function(args)
    local vid = args.vid
    if not args.open then
        -- shut by the server with the player still there: the next look asks again
        for _, w in pairs(looks) do if w.told == vid then w.told = nil end end
    end
    local v = getVehicleById(vid)
    local part = v and T.Livery.isTrailer(v) and v:getPartById("SemiTrailerCargo")
    if not part then return end
    local now = getTimestampMs()
    if args.open and args.again then
        if swung[vid] and now - swung[vid] < DV.SWING_MS then return end
        swung[vid] = swung[vid] or now
        v:playPartAnim(part, "Opened")
        return
    end
    if not args.open and not swung[vid] then return end -- never shown open here
    swung[vid] = args.open and now or nil
    local anim = args.open and "Open" or "Close"
    v:playPartAnim(part, anim)
    v:playPartSound(part, getPlayer(), anim)
end
