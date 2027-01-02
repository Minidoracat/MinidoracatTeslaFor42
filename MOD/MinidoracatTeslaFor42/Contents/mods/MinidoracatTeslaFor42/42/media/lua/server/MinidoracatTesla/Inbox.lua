-- Owner notifications for sentry and camp. Online owner: immediate "alert". Offline owner: kept in the server-only
-- store (Store.lua "inbox"; never Global ModData, which any client can fetch), at most MAX entries per
-- account, delivered and cleared when the client sends "inboxPull" after login (first OnTick after OnGameStart).
if isClient() then return end
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Store"

local T = MinidoracatTesla
T.Inbox = T.Inbox or {}
T.ServerCommands = T.ServerCommands or {}
local I = T.Inbox

I.MAX = 20

-- Online player by account name. getOnlinePlayers is empty in SP (LuaManager.java:4457-4463), where every player of a
-- split screen has a name of its own (T.account; IsoPlayer.java:6465-6468).
function I.online(username)
    if not username then return nil end
    local list, owner = getOnlinePlayers(), nil
    for i = 0, list:size() - 1 do
        local p = list:get(i)
        if T.account(p) == username then
            if owner then return nil, true end -- ambiguous: keep the queue
            owner = p
        end
    end
    if owner then return owner end
    if not isServer() then
        for pn = 0, 3 do
            local p = getSpecificPlayer(pn)
            if p and p:getUsername() == username then return p end
        end
    end
    return nil
end

-- One event record; plain strings, numbers and booleans only (sent as-is, stored as-is; TableNetworkUtils.java:159).
-- `key` = the car's keyId: the phone app's alert list (Remote.lua) is per car. `by` = the intruder's account
-- (T.account), false for a player without one.
function I.entry(vehicle, kind, what, ...)
    local actor, partId = ...
    local gt = getGameTime()
    local script = vehicle:getScript()
    return {
        at = gt:getWorldAgeHours(), hh = gt:getHour(), mm = gt:getMinutes(),
        car = script and (script:getCarModelName() or script:getName()) or "",
        kind = kind, what = what, part = partId,
        by = actor and (T.account(actor) or false), -- nil without an actor (low battery)
        x = math.floor(vehicle:getX()), y = math.floor(vehicle:getY()), key = vehicle:getKeyId(),
    }
end

-- Never truncate or clear a malformed old queue.
local function valid(list)
    if list == nil then return true end
    if type(list) ~= "table" then return false end
    local n = 0
    for i, entry in pairs(list) do
        n = n + 1
        if type(i) ~= "number" or i < 1 or i > I.MAX or i ~= math.floor(i) or type(entry) ~= "table" then return false end
    end
    for i = 1, n do if not list[i] then return false end end
    return true
end

function I.store(username, e)
    local data, ready = T.Store.get("inbox")
    local list = data[username]
    if ready == false or not valid(list) then return false end
    if not list then
        list = {}
        data[username] = list
    end
    list[#list + 1] = e
    while #list > I.MAX do table.remove(list, 1) end
    return true
end

-- username nil (sentry armed by a split-screen guest, T.account): nobody to tell, but the car's own alert list
-- (the phone app's, Remote.logAlert) still gets it
function I.notify(username, e)
    local log = T.Remote and T.Remote.logAlert
    if log then log(e) end
    if not username then return end
    local p = I.online(username)
    if p then
        T.send(p, "alert", e)
    elseif not I.store(username, e) then
        T.log("invalid inbox; restore the matching world backup")
        return
    end
    T.log("notify " .. tostring(username) .. " " .. tostring(e.kind) .. " " .. tostring(e.what)
        .. (p and " online" or " stored"))
end

-- onlineID -> { who, at, n }: "not verified" log lines, one an hour per slot and name with the count since (a modified
-- client may send inboxPull as often as the dispatcher's budget allows; conventions.md, player identity: aggregate them)
local refused = {}
T.ServerCommands.inboxPull = function(player, args)
    if isServer() and (not player or not instanceof(player, "IsoPlayer") or instanceof(player, "IsoAnimal")
        or player:getPlayerNum() ~= 0) then return end
    local name = T.account(player)
    local data = T.Store.get("inbox")
    if name and isServer() then
        local owner, ambiguous = I.online(name)
        if ambiguous or (owner and owner ~= player) then name = nil end
    end
    if not name or not valid(data[name]) then
        if isServer() then
            local id, who, t = player:getOnlineID(), tostring(player:getUsername()), getTimestampMs()
            local r = refused[id]
            if r and r.who ~= who then r = nil end
            if not r or t - r.at >= 3600000 or t < r.at then
                T.log("inbox refused: account " .. who .. " not verified (IDENTITY_UNVERIFIED x" .. (r and r.n + 1 or 1) .. ")")
                refused[id] = { who = who, at = t, n = 0 }
            else
                r.n = r.n + 1
            end
            T.deny(player, "IDENTITY_UNVERIFIED")
        end
        return
    end
    local list = data[name]
    if not list or #list == 0 then return end
    data[name] = nil
    T.send(player, "inbox", { list = list })
    T.log("inbox delivered " .. #list .. " to " .. tostring(name))
end
