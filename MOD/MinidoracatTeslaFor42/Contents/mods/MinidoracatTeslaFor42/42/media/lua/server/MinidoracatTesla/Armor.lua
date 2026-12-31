-- Protection kits, server side (references/upgrades.md section 4; the part and the sizes are shared/Upgrades.lua T.Armor).
-- The damage lands in Java with no Lua hook before it (crash, zombies, weapons), so the kit pays it back afterwards out
-- of its own condition: a full kit soaks up A.SOAK points, its condition is the share left, and at 0 % it does nothing
-- (it stays on the car, the bull bar too; taken off, it can be welded back: MinidoracatTesla_fixing.txt). Per loaded
-- car with a kit that has some left, in memory only (no save, no modData): the parts A.covers, listed once, and a
-- snapshot of each one's condition and item ID (and a pane's or light's item type). Settling: same item and lower
-- condition -> back to the snapshot while the kit lasts, in part order (the last one perhaps partly); the kit loses
-- the points given back * 100 / its size, randomly rounded. A pane or a light knocked out (the engine drops its item
-- at 0, VehicleWindow.java:86-90, BaseVehicle.java:4968-4979) gets a new item of the snapshot's type at the
-- snapshot's condition when the kit can pay all of it. Anything else -> new snapshot only: a higher condition, an
-- item swapped, or one taken off (vanilla's uninstall keeps the condition, VehiclePart.java:184-221: never refitted).
-- When: every game minute after the sentry scan (required first, so it still sees the loss) and at once on a crash
-- (OnPlayerGetDamage CARCRASHDAMAGE: only for a car with someone in it, BaseVehicle.java:9494-9505). Around anything
-- that changes conditions on purpose (part install / uninstall, drive unit repair / salvage, vanilla engine actions,
-- a player smashing a window, an Armor Glass hit): settle first without refitting, then a new snapshot (A.around),
-- so what was owed is given back and the change itself is kept. After an admin's vanilla vehicle commands
-- setPartCondition / repair / repairPart: tracked again from a new snapshot (a spent kit set back counts again).
-- One exception pays first: Project Crossed's hits on a window (A.soak, at the end).
-- Also the server's half of mechanicRequireKey for the upgrade parts in A.GUARDED (A.mayRemove) and of the install checks.
if isClient() then return end
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Sentry"
require "MinidoracatTesla/Upgrades"
require "MinidoracatTesla/HitchRack"
require "Vehicles/TimedActions/ISInstallVehiclePart"
require "Vehicles/TimedActions/ISUninstallVehiclePart"
require "TimedActions/ISSmashWindow"

local T = MinidoracatTesla
local A = T.Armor

-- vehicle id -> { v = the car, n = its part count when listed, parts = { the covered parts }, glass = { [i] = true for
-- a pane or a light }, c = { [i] = condition }, id = { [i] = item ID or -1 }, ft = { [i] = a pane's or light's item
-- type } }. Ids are given again to other cars (VehicleIDMap.java:49-62), so an entry counts only for the car it was
-- taken from.
A.cars = {}

local function entry(v)
    local e = A.cars[v:getId()]
    return e and e.v == v and e or nil
end

-- n * k as a whole number, rounded up with the chance of its fraction: on average exactly n * k
local function share(n, k)
    local x = n * k
    local f = math.floor(x)
    if ZombRandFloat(0, 1) < x - f then f = f + 1 end
    return f
end

-- the covered parts, listed once per car: they change only with the car's script.
-- shortcut: listed again only when the part count changes, so a script swapped (debug) for one with as many parts
-- keeps the old list until the car reloads; compare the script too if that ever happens outside debug.
local function list(v, e)
    local parts, glass, n = {}, {}, v:getPartCount()
    for i = 0, n - 1 do
        local p = v:getPartByIndex(i)
        if A.covers(p) then
            parts[#parts + 1] = p
            glass[#parts] = p:getWindow() ~= nil or p:getLight() ~= nil
        end
    end
    e.n, e.parts, e.glass, e.c, e.id, e.ft = n, parts, glass, {}, {}, {}
end

-- A player's smash is theirs: the pane it is on is neither paid back nor refitted. SP breaks it mid-swing in Java
-- (SmashWindowState.java:120-125) while the action is queued (T.Sentry.smashing); perform takes the action off the
-- queue before complete runs (IsoGameCharacter.java:9184-9188), so complete names the pane itself (smashed, below).
local smashed
local function beingSmashed(v, p) return p == smashed or T.Sentry.smashing(v, p) end

-- car id -> A.around fns running on that car: the conditions they change on it are on purpose (A.pay leaves them be);
-- another car's (a trailer's part, a tow) still pays
local inside = {}

-- One pass over the listed parts: with a budget, give back what they lost since the snapshot while it lasts (and with
-- refit, a new pane or light for one knocked out), then take the new snapshot. Returns the points used. budget and
-- refit are optional: taken through ... (Kahlua leaves a parameter left out unset, family pitfalls.md).
local function pass(v, e, ...)
    local budget, refit = ...
    if v:getPartCount() ~= e.n then list(v, e); budget, refit = nil, nil end
    local used = 0
    for i = 1, #e.parts do
        local p = e.parts[i]
        local c, it = p:getCondition(), p:getInventoryItem()
        local iid, sc, sid = it and it:getID() or -1, e.c[i], e.id[i]
        local left = budget and sc and budget - used or 0
        -- an empty slot is not paid for: zombies and melee pick empty doors too (BaseVehicle.java:9596-9599); nor a pane
        -- being smashed (a rolled-down one keeps its item at 0, VehicleWindow.java:63-74)
        if left > 0 and sid == iid and c < sc and (iid ~= -1 or not p:isInventoryItemUninstalled())
            and not beingSmashed(v, p) then
            local set = math.min(sc, c + left)
            p:setCondition(set)
            if p:getWindow() then v:transmitPartWindow(p); T.Sentry.mended(v, p) end
            v:transmitPartCondition(p)
            -- a box sized by its condition (the bed) follows it back, as vanilla's own crash does (BaseVehicle.
            -- java:4901-4908), and its item goes to the clients with it; not the drive pack (GasTank's
            -- content is the charge: doInventoryItemStats would set it to the item's)
            if it and p:getItemContainer() then
                p:doInventoryItemStats(it, p:getMechanicSkillInstaller())
                v:transmitPartItem(p)
            end
            used, c = used + set - c, set
        elseif refit and e.glass[i] and iid == -1 and sid ~= -1 and c <= 0 and sc > 0 and sc <= left
            and not beingSmashed(v, p) then
            -- knocked out: a new one of the snapshot's type, not the part's first (it takes several and
            -- VehiclePart.repair picks one at random, VehiclePart.java:955-972), as VehicleManager's parked guard does
            it = instanceItem(e.ft[i])
            if it then
                it:setCondition(sc, false)
                p:setInventoryItem(it)
                p:setCondition(sc)
                v:transmitPartItem(p)
                v:transmitPartCondition(p)
                if p:getWindow() then v:transmitPartWindow(p); T.Sentry.mended(v, p) end
                -- a parked car with the engine off only updates lights already lit (BaseVehicle.java:3540-3544,
                -- 7914-7924), and the one knocked out went dark: the next update runs every part's (Vehicles.Update.Headlight)
                if p:getLight() then v:setNeedPartsUpdate(true) end
                used, c, iid = used + sc, sc, it:getID()
            end
        end
        if iid ~= sid then e.ft[i] = e.glass[i] and it and it:getFullType() or nil end
        e.c[i], e.id[i] = c, iid
    end
    return used
end

-- Every load (OnSpawnVehicleEnd: the id given by now, BaseVehicle.java:799-806,913), a kit's init, install and
-- uninstall (Upgrades.lua), an admin's vanilla vehicle command: a new list and snapshot. A car without a kit, or with
-- a spent one, leaves (an id it holds drops what another car left under it). A car still without an id (a part init
-- on load runs before createPhysics gives one) waits for OnSpawnVehicleEnd.
function A.track(v)
    local id = v:getId()
    if id < 0 or T.newSpawn(v) then return end -- a car being built: Spawned.lua tracks it once it is done
    if not A.pool(v) then A.cars[id] = nil; return end
    local e = { v = v }
    list(v, e)
    pass(v, e)
    A.cars[id] = e
end
Events.OnSpawnVehicleEnd.Add(A.track)

function A.untrack(v)
    if entry(v) then A.cars[v:getId()] = nil end
end

-- new snapshot, no settling
function A.resnap(v)
    local e = entry(v)
    if e then pass(v, e) end
end

-- one part's condition changed on purpose (the pack's electrical wear, Battery.lua B.wear): the snapshot takes that
-- part as it is now; what the kit owes the others waits for its minute, after the sentry scan
function A.keep(v, part)
    local e = entry(v)
    if not e or v:getPartCount() ~= e.n then return end
    for i = 1, #e.parts do
        if e.parts[i] == part then
            e.c[i] = part:getCondition()
            return
        end
    end
end

-- the kit loses the points it gave back * 100 / its size, randomly rounded (a small loss often rounds to 0: nothing to
-- send)
local function bill(v, kit, cap, used)
    local n = used > 0 and share(used, 100 / cap) or 0
    if n > 0 then
        kit:setCondition(kit:getCondition() - n)
        v:transmitPartCondition(kit)
    end
end

-- the points the kit paid, or false for a car not tracked or with its kit spent; refit optional (A.around leaves it out)
function A.settle(v, ...)
    local refit = ...
    local e = entry(v)
    if not e then return false end
    -- an armed sentry looks at the windows first: its minute scan runs before A.minute, an earlier settle (an action,
    -- a crash) would put the loss back unseen; nothing new for it after this minute's scan (Sentry.lua S.look). SP:
    -- the pane a smash is completing (broken by Java before complete) is the smash hook's to report; MP breaks it
    -- inside, after this look, so a loss on it before then is reported here
    local S = T.Sentry
    if S and S.look then S.look(v, not isServer() and smashed or nil) end
    local pool, kit, cap = A.pool(v)
    if not pool then return false end
    local used = pass(v, e, pool, refit)
    bill(v, kit, cap, used)
    return used
end

-- The drive pack's charge is read against its condition (Core.lua B.capacity): a hit the kit still owes the pack cuts
-- what it holds for good once a charge is written against the smaller pack (Battery.lua B.set). So the pack's writers
-- have the kit pay that part back first, that part alone: the rest waits for the minute (the sentry scan still sees
-- its losses). Not inside A.around (its fn changes conditions on purpose). True when the kit paid.
function A.pay(v, part)
    local e = not inside[v:getId()] and entry(v)
    if not e or v:getPartCount() ~= e.n then return false end
    for i = 1, #e.parts do
        if e.parts[i] == part then
            local pool, kit, cap = A.pool(v)
            if not (pool and e.c[i] and part:getCondition() < e.c[i]) then return false end
            local one = { n = e.n, parts = { part }, glass = { e.glass[i] }, c = { e.c[i] }, id = { e.id[i] }, ft = { e.ft[i] } }
            local used = pass(v, one, pool)
            e.c[i], e.id[i], e.ft[i] = one.c[1], one.id[1], one.ft[1]
            bill(v, kit, cap, used)
            return used > 0
        end
    end
    return false
end

-- a car gone, given its id to another car, without its kit or with a spent one leaves the list
function A.minute()
    local gone
    for id in pairs(A.cars) do
        local v = getVehicleById(id)
        if not (v and A.settle(v, true)) then
            gone = gone or {}
            gone[#gone + 1] = id
        end
    end
    if gone then for _, id in ipairs(gone) do A.cars[id] = nil end end
end
Events.EveryOneMinute.Add(A.minute) -- after Sentry's scan (required above): it must see the loss first

function A.onDamage(chr, kind)
    if kind ~= "CARCRASHDAMAGE" then return end
    local v = chr and chr:getVehicle()
    if v then A.settle(v, true) end
end
Events.OnPlayerGetDamage.Add(A.onDamage)

-- vanilla vehicle commands that set conditions; Commands.lua calls this after vanilla's handler ran. Vanilla runs them
-- for UseMechanicsCheat only (VehicleCommands.lua:28-30,261-263,289-291): anyone else's would drop what is owed. The
-- role too, as in A.mayRemove: a connection dropped between vanilla's check and this one reads true here.
local RESNAP = { setPartCondition = true, repair = true, repairPart = true }
function A.onVehicleCommand(module, command, player, args)
    if module ~= "vehicle" or not RESNAP[command] or type(args) ~= "table" then return end
    if isServer() then
        local role = player:getRole()
        if not (role and role:hasCapability(Capability.UseMechanicsCheat) and checkPermissions(player, Capability.UseMechanicsCheat)) then return end
    end
    local v = getVehicleById(tonumber(args.vehicle) or -1)
    if v then A.track(v) end
end

-- ---------------------------------------------------------------- who may take an upgrade off
-- mechanicRequireKey is checked on the client only (VehicleUtils.RequiredKeyNotFound, Vehicles.lua:1380-1389): the
-- server's NetTimedAction.isValid never calls Lua (NetTimedAction.java:118-120) and vanilla's complete only rolls the
-- skill, so a modified client took a kit off a locked car (upgrades.md section 3). The same rule here, server only
-- (SP runs vanilla's own test): an admin's mechanics cheat, or VehicleEasyUse, an unlocked door or open window
-- (VehicleUtils.CheckForUnlockedDoorsWindows), or this car's key on the player (a loose key or this mod's key card /
-- phone key, as T.authorized counts them); then VehicleManager's SALVAGE right when it is there (T.mayUseCable's
-- shape; its own action guard asks the same). requireEmpty is the client's test too (Vehicles.lua:948-949).
-- Not RequiredKeyNotFound itself, nor canUninstallPart: both read ISVehicleMechanics.cheat, which a server lacks.
A.GUARDED = { TeslaArmor = true, TeslaFridge = true, TeslaRoofRack = true, TeslaHitchRack = true }

local function holdsKey(player, v)
    local K = T.Keys
    return player:getInventory():haveThisKeyId(v:getKeyId()) ~= nil or K.card(player, v) ~= nil or K.phoneKey(player, v) ~= nil
end

-- The role and the connection both: checkPermissions alone reads true once the connection is gone (UdpEngine drops it
-- before the main loop removes the player, GameServer.java:931-932,2642-2670), and the role alone can be stale (a
-- split-screen guest keeps the role it joined with when the host's access level changes, GameServer.java:2869,3654-3683).
local function cheats(player)
    local role = player:getRole()
    return role and role:hasCapability(Capability.UseMechanicsCheat)
        and checkPermissions(player, Capability.UseMechanicsCheat) and (not isServer() or T.primaryLogin(player) ~= nil)
end

-- vanilla's key rule for mechanicRequireKey parts, both ways (InstallTest / UninstallTest.Default, Vehicles.lua:914-916,
-- 954-956)
local function opens(player, v)
    return SandboxVars.VehicleEasyUse or VehicleUtils.CheckForUnlockedDoorsWindows(v) or holdsKey(player, v)
end

-- Emptied first (requireEmpty), in SP and with the mechanics cheat too, which skips vanilla's own test: what is left
-- inside, and a transfer the server has taken on already, would end in a slot nobody can open (Upgrades.lua A.box).
local function holdsSomething(part)
    local tbl, box = part:getTable("uninstall"), part:getItemContainer()
    return tbl and tbl.requireEmpty and (part:getContainerContentAmount() >= 0.0005 or box and not box:isEmpty())
end

-- the server's: true, or false and a deny reason
function A.mayRemove(player, v, part)
    if cheats(player) then return true end
    if not opens(player, v) then return false, "CAR_LOCKED" end
    if MinidoracatVehicleManagerAPI and MinidoracatVehicleManagerAPI.canUse then
        local ok, why = T.authorized(player, v, "SALVAGE")
        if not ok then return false, T.VM_REASONS[why] and why or "NOT_OWNER" end
    end
    return true
end

-- install / uninstall complete run on the server in MP (NetTimedAction.java:132-134) and locally in SP. Refused: the
-- part and the item stay as they are; complete returns false (the client gets the action rejected, ActionManager.java:
-- 74-97), its mechanics window flashes red, and the part is sent again. A snapshot error never breaks the action.
local function safely(fn, v, ...)
    local ok, err = pcall(fn, v, ...)
    if not ok then T.log("armor snapshot error " .. tostring(err)) end
end

-- fn changes conditions on purpose: what the kit owes is given back first, fn's own change is kept (new snapshot).
-- refit (optional, through ...): settle as the minute does, a pane or light knocked out put back first; the player
-- actions leave it out (an install into that very slot)
function A.around(v, fn, ...)
    if not v then return fn() end
    safely(A.settle, v, ...)
    local id = v:getId()
    inside[id] = (inside[id] or 0) + 1
    local ok, r, trace = pcall(fn) -- Kahlua: false, message, stack trace (KahluaThread.java:1456-1463)
    inside[id] = inside[id] > 1 and inside[id] - 1 or nil
    safely(A.resnap, v)
    if not ok then error(r, trace or 0) end -- Kahlua's second argument is the trace (BaseLib.java:248-257)
    return r
end

-- why: logged; deny: the reason the player is told (nil: none, the mechanics window still flashes red)
local function refuse(v, part, chr, what, why, ...)
    local deny = ...
    T.log("upgrade " .. what .. " refused vid=" .. v:getId() .. " part=" .. part:getId() .. " by "
        .. tostring(chr:getUsername()) .. " why=" .. tostring(why))
    v:transmitPartItem(part)
    chr:sendObjectChange(IsoObjectChange.MECHANIC_ACTION_DONE, { success = false })
    if deny then T.deny(chr, deny, v:getId()) end
    return false
end

-- vanilla's complete fits self.item over whatever is there and takes it from the main inventory without asking
-- (ISInstallVehiclePart.lua:61-99): two players fitting the same empty slot, the second one's kit replaced the first.
-- So: the slot still empty (SP too: two players on one screen) and nothing on a Model X's hitch by now
-- (T.HitchRack); on the server also the item in the player's main inventory (where vanilla removes it from)
-- and one this part takes (no deny message, no reason key for it: the mechanics window flashes red); then the key
-- rule, as for taking it off (a roof rack forced onto a locked truck would open a rack anyone can load). An admin's
-- mechanics cheat skips the key rule only. VehicleManager's REPAIR right is its own action guard's.
local function installRefusal(self)
    local part, it, chr = self.part, self.item, self.character
    if part:getInventoryItem() then return "taken" end
    if part:getId() == "TeslaHitchRack" and T.HitchRack.towing(self.vehicle) then return "towing", "TOWED" end
    if not isServer() then return nil end
    if not (it and chr:getInventory():contains(it)) then return "item" end
    local types = part:getItemType()
    if not (types and types:contains(it:getFullType())) then return "type" end
    if not (cheats(chr) or opens(chr, self.vehicle)) then return "CAR_LOCKED", "CAR_LOCKED" end
end

local install = ISInstallVehiclePart.complete
ISInstallVehiclePart.complete = function(self)
    local v, part, chr = self.vehicle, self.part, self.character
    if v and part and chr and A.GUARDED[part:getId()] then
        local bad, deny = installRefusal(self)
        if bad then
            if self.item then self.item:setJobDelta(0) end -- as vanilla's complete: no bar left on it in SP
            return refuse(v, part, chr, "install", bad, deny)
        end
    end
    -- a 0% pack is dead: the client's list leaves it out (VehicleUtils.getItems), the server refuses it too
    if isServer() and v and part and chr and self.item and part:getId() == "GasTank" and T.isTesla(v)
        and self.item:getCondition() <= 0 then
        return refuse(v, part, chr, "install", "dead pack", "PACK_DEAD")
    end
    return A.around(v, function() return install(self) end)
end

local uninstall = ISUninstallVehiclePart.complete
ISUninstallVehiclePart.complete = function(self)
    local v, part, chr = self.vehicle, self.part, self.character
    if v and part and chr and A.GUARDED[part:getId()] and part:getInventoryItem() then
        if holdsSomething(part) then return refuse(v, part, chr, "uninstall", "not empty") end
        if isServer() then
            local ok, why = A.mayRemove(chr, v, part)
            if not ok then return refuse(v, part, chr, "uninstall", why, why) end
        end
    end
    return A.around(v, function() return uninstall(self) end)
end

-- A player's own smash (vanilla's right-click action) is kept, never refitted nor paid back: MP breaks the pane in
-- complete on the server (ISSmashWindow.lua:46-60), here inside A.around; SP breaks it in Java mid-swing
-- (SmashWindowState.java:115-120) and runs perform, which takes the action off the queue, before complete
-- (IsoGameCharacter.java:9184-9188), so complete names the pane (smashed) and both settles leave it out; a loss on it
-- from before the smash is not given back either. Loaded last, so this wrap runs first, around Sentry's and Truck.lua's:
-- an Armor Glass hit is Truck's A.around inside this one, and finds that pane already left out and snapshotted.
local smashWindow = ISSmashWindow.complete
ISSmashWindow.complete = function(self)
    local w = self.window
    if not instanceof(w, "VehicleWindow") then return smashWindow(self) end -- a house window
    smashed = w:getPart()
    return A.around(smashed:getVehicle(), function() smashed = nil; return smashWindow(self) end)
end

-- Project Crossed (Workshop 3850167515, single player only) breaks a seated player's window within seconds and can pull
-- them out before the minute that would pay it back. So its hits come off the kit first, point for point; the window
-- gets only what the kit cannot pay. Its functions are local and hit from Lua, so the window class's method table is
-- wrapped (as HitchRack.lua's): vanilla zombies, weapons and a player's smash stay inside Java. Other Lua callers
-- (Truck.lua's Armor Glass, another MOD) are told apart by the calling file: only these three of Crossed's hit windows.
local CROSSED = { ["Crossed_VehicleAssault.lua"] = true, ["Crossed_VehicleLatch.lua"] = true, ["Crossed_Firearm_Vehicle.lua"] = true }
local function fromCrossed()
    local co = getCurrentCoroutine()
    for i = getCallframeTop(co) - 1, 0, -1 do
        local file = getFilenameOfCallframe(getCoroutineCallframeStack(co, i)) -- nil for a Java frame
        if file and CROSSED[file:match("[^/\\]*$")] then return true end
    end
    return false
end

-- what is left of a hit for the window
function A.soak(window, amount)
    local v = window:getPart():getVehicle()
    local pool, kit, cap = A.pool(v)
    if not (pool and window:isHittable() and fromCrossed()) then return amount end
    local paid = math.min(amount, pool)
    bill(v, kit, cap, paid)
    return amount - paid
end

if CrossedCore and not isServer() then
    local methods, mark = __classmetatables[VehicleWindow.class].__index, "MinidoracatTesla_Soak"
    if not rawget(methods, mark) then -- wrapped once; a reload of this file changes the function under the mark only
        local damage = methods.damage
        methods.damage = function(self, amount) -- 0: Java does nothing (VehicleWindow.java:77)
            return damage(self, methods[mark](self, amount))
        end
    end
    rawset(methods, mark, A.soak)
end
