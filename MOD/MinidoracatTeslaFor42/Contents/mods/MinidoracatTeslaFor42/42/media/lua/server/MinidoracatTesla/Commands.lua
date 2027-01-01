-- Server side of module "MinidoracatTesla": one OnClientCommand dispatch into MinidoracatTesla.ServerCommands.
-- SP routes sendClientCommand here too (SinglePlayerClient.java:101-123 -> OnClientCommand).
if isClient() then return end
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
T.ServerCommands = T.ServerCommands or {}
T.NEAR = 10 -- tiles between player and car for commands sent from outside

local function isInt(n) return type(n) == "number" and n == n and math.floor(n) == n end

-- getVehicleById(int) casts to short (LuaManager.java:10229-10230), so 65536 + id resolves to id; valid map slots are
-- 0..32766 (VehicleIDMap.java:12,65-67).
function T.vehicleById(vid) return isInt(vid) and vid >= 0 and vid < 32767 and getVehicleById(vid) or nil end

-- Shared validation for handlers: player, Tesla by args.vid, distance. Denies and returns nil on failure; `quiet`:
-- returns nil without the deny (requests a client sends by itself, not on the player's action).
function T.commandVehicle(player, args, ...)
    local maxDist, quiet = ...
    if not player then return nil end
    local vid = args and args.vid
    local v = T.vehicleById(vid)
    if not v or not T.isTesla(v) then
        if not quiet then T.deny(player, "NO_VEHICLE", isInt(vid) and vid or nil) end
        return nil
    end
    -- Remote callers passing explicit maxDist (autoLock, charge card, thrustEnd) work across floors; default T.NEAR stays same-floor.
    if player:getVehicle() ~= v and (player:DistTo(v) > (maxDist or T.NEAR) or (not maxDist and not T.sameFloor(player, v))) then
        if not quiet then T.deny(player, "TOO_FAR", vid) end
        return nil
    end
    return v
end

-- MP server -> the clients with an online player for which near(player) is true: `cmd` once per client, none to
-- `except`'s client. sendServerCommand(player, ...) goes to the player's connection (GameServer.java:3562-3569) and
-- the client runs OnServerCommand once per packet with no player in it (GameClient.java:1055-1071), so one per player
-- near would replay the anim or sound on a split-screen client for each of its players. A client is its online ids'
-- slot: id = slot * 4 + split-screen index (GameServer.java:2686, ConnectCoopPacket.java:125). Returns how many.
function T.sendClients(near, cmd, args, ...)
    local except = ...
    local done, n = {}, 0
    if except then done[math.floor(except:getOnlineID() / 4)] = true end
    local list = getOnlinePlayers()
    for i = 0, list:size() - 1 do
        local p = list:get(i)
        local c = math.floor(p:getOnlineID() / 4)
        if not done[c] and near(p) then
            done[c] = true
            sendServerCommand(p, T.MODULE, cmd, args)
            n = n + 1
        end
    end
    return n
end

-- ---- per-player budget (a modified client can send any command, as often as it likes) ----
-- MP: every command passes a fixed window per player and bucket before its handler (VehicleManager's rateLimited,
-- MinidoracatVehicleManager_Server.lua:535-541): at most `max` per `ms`, the rest dropped and counted in
-- CR.dropped[bucket]; the first drop of a window logs one line. Commands without a row share `default`. SP: no other
-- client, no budget. "legit" below = the real client's busiest window, assuming a person clicks at most twice a
-- second; the harness plays that minute through this dispatch (test_cmd_rate.lua lists where) and every row is at
-- least 1.5 times it, motor exactly it. No reply: past these only a modified client gets, and a reply per drop would
-- grow with the flood. Not played there, one per click or per login, inside `default`: camp, sentry, chargeInfo,
-- phoneUnpair, inboxPull, the radial's bdm and chill,
-- the Cybertruck's radial slices roofLight, psOn, psOff,
-- outletOn and outletOff, fridge (the right-click menu and the radial, Fridge.lua), and the Roadster Rocket's thrust
-- (one per press; the HUD's fall catch asks land once per fall) and thrustEnd (one per action, plus one per handover
-- a helper can't take, Thruster.lua). Also inside `default`,
-- played in test_cmd_rate.lua: fridgeFoodPull, sent by a client whose inventory page shows a switched-off fridge
-- (FridgeUI.lua): once per ten game minutes plus one retry a minute later if unanswered, and once per food
-- instance that shows up in it (one per item moved in, a timed transfer action each); while everyone sleeps the
-- server fast-forwards (GameTime.java:968-971) and the buckets come faster (not measured). A drop only leaves the
-- copy's values stale until the retry or the next bucket.
local CR = { dropped = {} }
CR.LIMITS = {
    default = { max = 40, ms = 10000 },      -- legit 20: one per click (charge card, camp, sentry, pairing), autoLock 2 a
                                             -- second for 3 s, keySweep 1 a second; keyTap / autoLock chirp like the
                                             -- app's lock but are walk-paced (a timed action, 6 tries per exit)
    motor = { max = 10, ms = 5000 },         -- legit 10: a beat per 5 s, +2 per motor stop and start (SoundRelay.lua)
    appStatus = { max = 20, ms = 10000 },    -- legit ~10: a poll per 2 s, one per car picked (App:select) instead; each
                                             -- builds the car's state, VehicleManager's whole ledger with it
    appStatusAll = { max = 15, ms = 10000 }, -- legit 10: the car list sends one a second (PhoneApp LIST_MS) however
                                             -- many cars or opens; each = 16 appStatus
    appAlerts = { max = 20, ms = 10000 },    -- legit ~10: one per car picked or security page opened (2 clicks each)
    appAction = { max = 30, ms = 10000 },    -- legit 20: one per button press (lock and unlock chirp to everyone near)
    liftgate = { max = 30, ms = 10000 },     -- legit 20: one per click on the car picture; each tells the players near
    seat = { max = 45, ms = 10000 },         -- legit 30: into, within or out of a Tesla, or out of any car wearing the
                                             -- hat hider, a click each: two per own enter in MP (OnEnterVehicle at
                                             -- perform and on the server's echo, BaseVehicle.java:2528-2529), one per
                                             -- seat switch or exit; each tells the clients near, again 1 s after a
                                             -- player's last (HatHide.lua)
    trailerDoors = { max = 40, ms = 10000 }, -- legit 21: two trailers side by side, their boxes picked in turn, one a
                                             -- click; a look that lasts is told again every 5 s at most
                                             -- (TrailerDoorView.lua); each tells the players near
    trailerLock = { max = 20, ms = 10000 },  -- legit 10: one a click in a menu that shuts itself; tells the players near
    rackTake = { max = 120, ms = 10000 },    -- legit 100: one a batch off a car's rack (RackTransfer.lua), armed or not, and a
    rackTaken = { max = 120, ms = 10000 },   -- batch of light things takes a round trip, 100 ms here; apart from the
                                             -- default, so a haul never costs a click
    startEngine = { max = 30, ms = 10000 },  -- vanilla's own command, for our search through the bags only (Guard.lua).
                                             -- legit 20: one per press of W on a motor at rest
    towAsk = { max = 120, ms = 10000 },      -- legit 80: one per Tesla or trailer the client builds, and one check per
                                             -- pair it then hooks on the answer (client TowLink.lua); 40 trailers
                                             -- turning up behind tractors already there. A dropped question leaves a
                                             -- missed hitch as vanilla has it, a dropped check a hook the server may
                                             -- no longer have
}
T.CommandRate = CR

-- A short budget per online id, not an account. A respawn or another occupant of this slot
-- uses the rest of the current window (at most 10 s); no name or player object is retained.
local windows = {}
function CR.limited(player, command)
    local b = CR.LIMITS[command] and command or "default"
    local lim, id, t = CR.LIMITS[b], player:getOnlineID(), getTimestampMs() -- IsoPlayer.java:6490 (GameServer.java:2835-2839)
    local mine = windows[id]
    if not mine then mine = {}; windows[id] = mine end
    local w = mine[b]
    if not w then w = {}; mine[b] = w end
    -- t < start: the wall clock was set back (getTimestampMs = System.currentTimeMillis); start over, do not stretch it
    if not w.start or t < w.start or t - w.start >= lim.ms then w.start, w.n = t, 0 end
    w.n = w.n + 1
    if w.n <= lim.max then return false end
    CR.dropped[b] = (CR.dropped[b] or 0) + 1
    if w.n == lim.max + 1 then
        T.log("rate limit: " .. b .. " over " .. lim.max .. " per " .. lim.ms .. " ms, dropping " .. tostring(command)
            .. " from " .. tostring(player:getUsername()) .. " oid=" .. tostring(id))
    end
    return true
end

if not T.serverDispatch then
    T.serverDispatch = true
    Events.OnClientCommand.Add(function(module, command, player, args)
        if module ~= T.MODULE then return end
        local fn = T.ServerCommands[command]
        if not fn or (isServer() and CR.limited(player, command)) then return end
        local ok, err = pcall(fn, player, type(args) == "table" and args or {})
        if not ok then T.log("command " .. tostring(command) .. " failed: " .. tostring(err)) end
    end)
    -- Liftgate.onVehicleCommand (the cabin glass back to the end after an admin repair) wants the parts vanilla's repair
    -- refits, Armor.onVehicleCommand (a new snapshot after setPartCondition / repair / repairPart) the conditions it
    -- set: a mod's server Lua loads after vanilla's (LuaManager.java:1192-1195), so this listener runs after
    -- VehicleCommands'. Looked up per call: the harness loads the files in its own order.
    Events.OnClientCommand.Add(function(...)
        local L = T.Liftgate
        if L and L.onVehicleCommand then L.onVehicleCommand(...) end
        local A = T.Armor
        if A and A.onVehicleCommand then A.onVehicleCommand(...) end
    end)
end
