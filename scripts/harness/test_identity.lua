-- Real Tesla account and inbox handlers; only the engine's live player registry and GOS are in memory.
local check = H.check
local T = MinidoracatTesla
H.require("MinidoracatTesla/Store")
H.require("MinidoracatTesla/Inbox")
H.side(false, true)
T.Store.get("inbox")
local md = H.gos[T.Store.SYSTEM].md
local oldIds, oldBox = md.ids, md.inbox
local ids = { Login = { sid = 123, src = "LOGIN" }, Retired = { reserved = true }, Unclear = "bad" }
local inbox = { Login = { { kind = "touch", key = 1 } }, login = { { kind = "touch", key = 2 } },
    Retired = { { kind = "touch", key = 3 } }, Broken = { [2] = { kind = "touch" } } }
md.ids, md.inbox = ids, inbox
local savedOnline = getOnlinePlayers
local online = {}
function getOnlinePlayers() return { size = function() return #online end, get = function(_, i) return online[i + 1] end } end
local function sentSince(n, cmd)
    for i = n + 1, #H.sent do if H.sent[i].command == cmd then return H.sent[i] end end
end
local scene = { getScript = function() return nil end, getX = function() return 1 end, getY = function() return 2 end,
    getKeyId = function() return 7 end }
local function pull(p, args)
    local before = #H.sent
    T.ServerCommands.inboxPull(p, args or {})
    return sentSince(before, "inbox"), sentSince(before, "deny")
end

H.section("identity: registered primary player, exact login and object lifetime")
local owner = H.player({ name = "Login" })
function owner:getDisplayName() return "login" end
function owner:getSteamID() error("not an account key") end
local guest = H.player({ name = "Login", num = 1 })
online = { owner, guest }
check(T.account(owner) == "Login" and T.account(guest) == nil, "primary login, not display name, split-screen name or old binding")
check(T.Inbox.entry(scene, "touch", "door", guest).by == false and T.Inbox.entry(scene, "touch", "door", owner).by == "Login",
    "alerts identify the primary player only")
check(not pull(guest) and #inbox.Login == 1, "a second seat cannot take owner mail")
for _, name in ipairs({ "", "  \t", "　", " 　", "Retired", "Unclear" }) do
    local p = H.player({ name = name })
    local msg, denied = pull(p, { name = "Login" })
    check(not msg and denied and denied.args.reason == "IDENTITY_UNVERIFIED" and T.account(p) == nil and #inbox.Retired == 1,
        "reject blank, reserved or unreadable records without clearing: [" .. name .. "]")
end
local animal = H.player({ name = "Login" })
animal._class = "IsoAnimal"
local animalMail, animalDeny = pull(animal)
check(T.account(animal) == nil and not animalMail and not animalDeny, "animals receive neither mail nor a player denial")
local bob = H.player({ name = "Bob", oid = 1 })
local temporary = H.player({ name = "Bob" })
temporary.oid = 1
check(not T.account(temporary) and T.account(bob) == "Bob", "temporary Bob with online ID 1 is not the registered Bob")
local wide = H.player({ name = "　李　" })
check(T.account(wide) == "　李　", "whitespace inside a real login is significant")
local other = H.player({ name = "Login" })
online = { owner, other }
local n = #H.sent
T.Inbox.notify("Login", { kind = "touch", what = "door" })
check(not sentSince(n, "alert") and not pull(owner) and #inbox.Login == 2, "two primary objects with one name: wait for a unique recipient")
online = { owner, guest }
local delivered = pull(owner, { username = "login", name = "Retired" })
check(delivered and delivered.player == owner and #delivered.args.list == 2 and delivered.args.list[1].key == 1
    and not inbox.Login and #inbox.login == 1 and #inbox.Retired == 1, "login case preserved, request names ignored, old mail delivered only to its owner")
check(not pull(owner) and ids.Login.sid == 123, "read mail stays read; no legacy binding update")
owner.name = "login"
check(not T.account(owner) and not pull(owner) and #inbox.login == 1, "a renamed object cannot read the other login")
owner.name = "Login"
check(not T.account(owner), "changing back does not re-enable this object")
local nextPlayer = H.player({ name = "login", oid = owner.oid })
online = { nextPlayer }
check(not T.account(owner) and T.account(nextPlayer) == "login", "new object on the same slot is evaluated independently; stale object refused")
delivered = pull(nextPlayer)
check(delivered and delivered.args.list[1].key == 2 and not inbox.login and ids.login == nil,
    "a legacy inbox with no binding can be read; no binding created")
local respawn = H.player({ name = "login", oid = nextPlayer.oid })
online = { respawn }
check(T.account(respawn) == "login" and not pull(respawn) and not T.account(nextPlayer), "respawn with same login: no replay, old object invalid")
n = #H.sent
T.Inbox.notify("login", { kind = "touch", what = "door" })
local alert = sentSince(n, "alert")
check(alert and alert.player == respawn and inbox.login == nil, "online notification goes to the current player, not the old occupant")
local broken = H.player({ name = "Broken" })
check(not pull(broken) and not T.Inbox.store("Broken", { kind = "touch" }) and inbox.Broken[2].kind == "touch" and not inbox.Broken[1],
    "sparse mail is neither overwritten nor delivered")
local admin = H.player({ name = "Manager", admin = true })
local reserved = H.player({ name = "Retired", admin = true })
check(T.isAdmin(reserved) and not T.account(reserved) and not pull(reserved) and #inbox.Retired == 1,
    "game role cannot reopen a reserved Tesla account or take its mail")
online = { admin }
H.fire("EveryOneMinute") -- no Tesla command yet, as after a respawn
admin.name = "Login"
check(not T.isAdmin(admin) and not T.account(admin), "minute scan observed the primary name before the first command")
admin.name = "Manager"
H.fire("EveryOneMinute")
check(not T.isAdmin(admin), "changing back does not restore admin actions")
local replacement = H.player({ name = "Manager", admin = true, oid = admin.oid })
online = { replacement }
H.fire("EveryOneMinute")
check(T.isAdmin(replacement) and not T.isAdmin(admin) and not T.isAdmin(H.player({ admin = true, num = 1 })),
    "the active primary admin only, not an old object or secondary seat")
replacement.name = "Changed"
H.fire("EveryOneMinute")
replacement.name = "Manager"
check(not T.isAdmin(replacement), "minute scan catches a name change between commands")
H.side(true, false)
check(not T.account(guest) and T.account(respawn) == "login", "MP client: primary menu hint only")
H.side(false, false)
check(T.account(guest) == "Login" and T.account(H.player({ name = "Bob Smith", num = 2 })) == "Bob Smith", "SP keeps the local username")
-- SP, split screen: whoever armed the sentry is told at once, sitting at any pad; one who is not there gets mail
do
    local real, clientCmds, shown = getSpecificPlayer, T.ClientCommands, {}
    local seats = { [0] = H.player({ name = "AnnLee" }), [1] = H.player({ name = "BoRay", num = 1 }), [3] = H.player({ name = "CyOh", num = 3 }) }
    online = {}
    function getSpecificPlayer(pn) return seats[pn] end
    T.ClientCommands = { alert = function(e) shown[#shown + 1] = e.n end, inbox = function(a) shown[#shown + 1] = #a.list end }
    for n, who in ipairs({ "AnnLee", "BoRay", "CyOh", "DiFoe" }) do T.Inbox.notify(who, { kind = "break", what = "rack", n = n }) end
    check(table.concat(shown, " ") == "1 2 3" and not inbox.BoRay and not inbox.CyOh and #inbox.DiFoe == 1,
        "SP: players 1, 2 and 4 of a split screen are told, the absent one has mail (" .. table.concat(shown, " ") .. ")")
    seats[2] = H.player({ name = "DiFoe", num = 2 })
    T.ServerCommands.inboxPull(seats[2], {})
    check(shown[4] == 1 and not inbox.DiFoe, "...and reads it once back")
    getSpecificPlayer, T.ClientCommands = real, clientCmds
end
H.side(false, true)
md.ids, md.inbox, getOnlinePlayers = oldIds, oldBox, savedOnline
