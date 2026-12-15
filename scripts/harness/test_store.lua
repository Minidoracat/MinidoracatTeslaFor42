-- Server-only store (server/MinidoracatTesla/Store.lua): an older save's Global ModData tables (offline inbox, Tesla
-- keyId registry) move into the GOS system once and disappear from Global ModData, which any client may request by
-- name (GlobalModDataRequestPacket.java). Real save files and the client request: E2E fix1027-mp.
local check = H.check
local T = MinidoracatTesla
H.require("MinidoracatTesla/Inbox")
H.side(false, true)
T.Store.get("inbox")
local SRC = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/server/MinidoracatTesla/Store.lua"

H.section("store: an older save's Global ModData moves in")
local entry = { kind = "touch", what = "door", by = "thief", x = 1, y = 2, key = 424242 }
H.moddata.MinidoracatTesla_Inbox = { ghost = { entry } }
H.moddata.MinidoracatTesla_KeyIds = { ["424242"] = "MinidoracatTesla_ModelY", ["77"] = "old name" }
local sys = H.gos[T.Store.SYSTEM]
sys.md.keyIds["77"] = "MinidoracatTesla_ModelY" -- already in the store: kept
sys.md.moved = nil -- a store saved by the version before (the app's records only)
local logs0 = #H.logLines
dofile(SRC) -- a fresh server start: the store is opened again
H.fire("OnInitGlobalModData", false) -- IsoWorld.java:2009: GlobalObjectLookup is not set up yet (:2179)
check(H.moddata.MinidoracatTesla_Inbox ~= nil,
    "nothing opens the GOS system at the global data load (a system registered then breaks every chunk load)")
H.fire("OnSGlobalObjectSystemInit") -- SGlobalObjects.initSystems: before any client connects or the world saves
check(H.moddata.MinidoracatTesla_Inbox == nil and H.moddata.MinidoracatTesla_KeyIds == nil,
    "the systems' start moves them, before anything else asks the store")
local St = T.Store
check(St.get("inbox").ghost and St.get("inbox").ghost[1] == entry, "offline inbox moved into the store")
check(St.get("keyIds")["424242"] == "MinidoracatTesla_ModelY", "keyId registry moved into the store")
check(St.get("keyIds")["77"] == "MinidoracatTesla_ModelY", "an entry the store already has wins over the old table")
check(H.moddata.MinidoracatTesla_Inbox == nil and H.moddata.MinidoracatTesla_KeyIds == nil,
    "old Global ModData tables removed: no longer saved, nothing for a client to request")
local moved = 0
for i = logs0 + 1, #H.logLines do if H.logLines[i]:find("moved Global ModData", 1, true) then moved = moved + 1 end end
check(moved == 2, "one log line per moved table")
check(sys.md.getInitialStateForClient() == nil, "the GOS system sends clients nothing")
dofile(SRC) -- next start: nothing left to move
H.fire("OnSGlobalObjectSystemInit")
check(T.Store.get("inbox").ghost[1] == entry and H.moddata.MinidoracatTesla_Inbox == nil, "second start: data kept, nothing recreated")
local savedKeys = {}
for _, k in ipairs(sys.keys) do savedKeys[k] = true end
check(sys.md.moved == true and savedKeys.moved and savedKeys.inbox and savedKeys.keyIds and savedKeys.seen
    and savedKeys.alerts, "the store remembers it has moved them, and saves every key (setModDataKeys)")
-- crash after the store was saved but before global_mod_data.bin: the old tables are on disk again, while the inbox
-- was pulled (and that saved) since
T.Store.get("inbox").ghost = nil
H.moddata.MinidoracatTesla_Inbox = { ghost = { entry } }
dofile(SRC)
H.fire("OnSGlobalObjectSystemInit")
check(T.Store.get("inbox").ghost == nil and H.moddata.MinidoracatTesla_Inbox == nil,
    "old table left by a crash between the two saves: removed, a pulled inbox is not delivered again")

H.section("store: old save round trip without changing ownership or pairings")
local active = T.Store
local function open(md, version)
    H.gos[St.SYSTEM] = { md = md, version = version, registers = 0 }
    dofile(SRC)
    T.Store.get("inbox")
    return H.gos[St.SYSTEM]
end
local saved = { moved = true, ids = { Past = { reserved = true }, Name = { sid = 101 } }, moves = { receipt = { at = 42 } },
    inbox = { Name = { entry }, name = { entry, entry } }, phones = { ["12"] = { 111, 222 } },
    seen = { ["222"] = { x = 45 } }, alerts = { ["222"] = { entry } }, keyIds = { ["222"] = "ModelY" } }
local loaded = open(saved, 253)
local player = H.player({ name = "Name" })
local oldOnline = getOnlinePlayers
function getOnlinePlayers() return { size = function() return 1 end, get = function() return player end } end
local first = #H.sent
T.ServerCommands.inboxPull(player, {})
check(#H.sent == first + 1 and H.sent[#H.sent].command == "inbox" and not saved.inbox.Name, "old owner takes one pending message")
local disk = {}
for _, key in ipairs(loaded.keys) do disk[key] = saved[key] end
open(disk, 253)
T.ServerCommands.inboxPull(player, {})
check(#H.sent == first + 1 and #disk.inbox.name == 2 and disk.inbox.Name == nil, "after reopening: no replay, case-distinct queue intact")
check(disk.phones["12"][1] == 111 and disk.phones["12"][2] == 222 and disk.keyIds["222"] == "ModelY"
    and disk.seen["222"].x == 45 and disk.alerts["222"][1].key == 424242, "phone pair order, car registry, last location and car alerts unchanged")
check(disk.ids.Name.sid == 101 and disk.moves.receipt.at == 42 and not T.Store.usable("Past"), "old records retained; reserved name stays disabled")
for _, key in ipairs({ "ids", "inbox", "phones", "moves" }) do
    local bad = { [key] = "bad" }
    open(bad, 253)
    check(not T.account(player) and bad[key] == "bad" and bad.identityFault, "unreadable " .. key .. " not replaced with an empty table")
end
local failed = { inbox = { Name = { entry } } }
open(failed, -1)
T.ServerCommands.inboxPull(player, {})
check(not T.account(player) and failed.inbox.Name[1] == entry and not failed.moved, "failed file load: no access, queue and migration marker retained")
local fault = {}
for _, k in ipairs(H.gos[St.SYSTEM].keys) do fault[k] = failed[k] end
open(fault, 253)
check(not T.account(player) and fault.inbox.Name[1] == entry and not fault.moved,
    "a successful reload of the failed save does not clear the fault or deliver the partial queue")
H.side(false, false)
local partial = { phones = { ["12"] = { 111, 222 } } }
open(partial, -1)
local _, ready = T.Store.get("phones")
check(ready == false and not partial.moved and partial.phones["12"][2] == 222,
    "SP: a file present but not loaded is not an empty pairing store")
H.side(false, true)
H.gos[St.SYSTEM], T.Store, getOnlinePlayers = sys, active, oldOnline
