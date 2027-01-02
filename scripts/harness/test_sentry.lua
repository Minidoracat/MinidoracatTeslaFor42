-- 哨兵：開啟條件、兩級觸發、閃燈 OnTick 會移除、事件時結算、離線收件匣。
local F = dofile("scripts/harness/park_fakes.lua")
local check = (H and H.check) or function(ok, label) print((ok and "  PASS  " or "  FAIL  ") .. label); if not ok then error(label) end end

require "MinidoracatTesla/Core"
require "MinidoracatTesla/ParkModes"
require "MinidoracatTesla/Battery"
require "MinidoracatTesla/Inbox"
require "MinidoracatTesla/Sentry"
local T = MinidoracatTesla
local S = T.Sentry
T.Packs["Base.MinidoracatTesla_TestPack"] = 75

local cmds = T.ServerCommands
local function md(v) return v:getPartById("GasTank"):getModData() end

-- ---- arm: rules ----
local v = F.track(F.vehicle({ pct = 80 }))
local owner = F.player("owner", { keys = { [v.keyId] = true } })
local thief = F.player("thief")
F.online = { owner, thief }

cmds.sentryArm(thief, { vid = v:getId() })
check(md(v).sentry == nil and F.lastSent("deny").args.reason == "NOT_OWNER", "sentry: stranger cannot arm (NOT_OWNER)")
v.locked = false
cmds.sentryArm(owner, { vid = v:getId() })
check(md(v).sentry == nil and F.lastSent("deny").args.reason == "UNLOCKED", "sentry: doors must be locked")
v.locked, v.passengers = true, 1
cmds.sentryArm(owner, { vid = v:getId() })
check(md(v).sentry == nil and F.lastSent("deny").args.reason == "OCCUPIED", "sentry: car must be empty")
v.passengers, v.running = 0, true
cmds.sentryArm(owner, { vid = v:getId() })
check(md(v).sentry == nil and F.lastSent("deny").args.reason == "ENGINE_ON", "sentry: engine must be off")
v.running = false
local low = F.track(F.vehicle({ pct = 19 }))
cmds.sentryArm(F.player("owner", { keys = { [low.keyId] = true } }), { vid = low:getId() })
check(md(low).sentry == nil and F.lastSent("deny").args.reason == "LOW_BATTERY", "sentry: needs >= 20%")
cmds.sentryArm(owner, { vid = v:getId() })
local s = md(v).sentry
check(s ~= nil and s.by == "owner" and s.since == F.hours and v.alarmed == false, "sentry: owner arms; vanilla alarmed cleared")
-- armed again (another key holder, the app, a double click): stays as it is, the standby since `at` still gets paid
local friend = F.player("friend", { keys = { [v.keyId] = true } })
local k0 = T.Battery.kwh(v.parts.GasTank)
F.hours = F.hours + 2
cmds.sentryArm(friend, { vid = v:getId() })
check(md(v).sentry == s and s.by == "owner" and s.at == F.hours - 2 and T.Battery.kwh(v.parts.GasTank) == k0,
    "sentry armed again by another key holder: same record, owner and clock kept, nothing settled")
T.Sentry.settle(v)
check(H.near(k0 - T.Battery.kwh(v.parts.GasTank), 2 * T.Sentry.KW, 1e-9) and s.at == F.hours,
    "the next settle charges the whole 2 h standby")

-- VehicleManager says UNCLAIMED / easy use: still not legit
MinidoracatVehicleManagerAPI = { canUse = function() return true, "UNCLAIMED" end }
check(T.legit(thief, v) == false, "legit: UNCLAIMED does not count")
MinidoracatVehicleManagerAPI = { canUse = function() return true, "OWNER" end }
check(T.legit(thief, v) == true, "legit: VehicleManager claimed PASSENGER counts")
MinidoracatVehicleManagerAPI = nil
local easy = SandboxVars.VehicleEasyUse
SandboxVars.VehicleEasyUse = true
check(T.legit(thief, v) == false, "legit: sandbox VehicleEasyUse without VehicleManager does not count")
SandboxVars.VehicleEasyUse = easy
-- VehicleManager decides a claimed car: this car's key, card or phone key is anyone's who picked it up (the found card
-- must not disarm sentry from the right-click menu either, like the card tap: KeyActions keyTap)
local finder = F.player("finder", { keys = { [v.keyId] = true } })
local finderAsk -- the context of the last question to VehicleManager
MinidoracatVehicleManagerAPI = { canUse = function(_, _, _, ctx) finderAsk = ctx; return false, "NOT_SHARED" end }
check(T.legit(finder, v) == false, "legit: this car's key on a car claimed by someone else (VehicleManager says no) does not count")
check(not T.legit(owner, v, "owner"), "a VM refusal beats both a matching sentry owner and the key")
F.sent = {}
cmds.sentryDisarm(finder, { vid = v:getId() })
check(md(v).sentry ~= nil and F.lastSent("deny") and F.lastSent("deny").args.reason == "NOT_OWNER"
    and finderAsk.query == nil,
    "sentryDisarm with a found key on a claimed car: NOT_OWNER, sentry stays armed; the command is no query (VM records it)")
MinidoracatVehicleManagerAPI = { canUse = function() return true, "UNCLAIMED" end }
check(T.legit(finder, v) == true, "legit: on an unclaimed car the key counts")
check(T.legit(thief, v, "thief"), "unclaimed car: the original arming account still counts without the key")
MinidoracatVehicleManagerAPI = nil

-- the owner's key left in the ignition (vanilla moves it there on start): say so, not NOT_OWNER
local parked = F.track(F.vehicle({ pct = 80 }))
parked.ignition = true
cmds.sentryArm(F.player("parker"), { vid = parked:getId() })
check(md(parked).sentry == nil and F.lastSent("deny").args.reason == "KEY_IN_IGNITION",
    "sentry: key left in the ignition -> KEY_IN_IGNITION")

-- ---- touch: stranger -> flash once + alert, OnTick removed afterwards ----
local ticksBefore = F.handlers("OnTick")
F.sent = {}
ISUnlockVehicleDoor.complete({ vehicle = v, character = thief, part = v.parts.GasTank })
ISOpenVehicleDoor.complete({ vehicle = v, character = thief, part = v.parts.GasTank })
check(S.stats.flashes == 1, "touch: unlock+open within one flash = 1 flash")
local alerts = 0
for _, m in ipairs(F.sent) do if m.cmd == "alert" then alerts = alerts + 1 end end
check(alerts == 1 and F.lastSent("alert").to == "owner" and F.lastSent("alert").args.kind == "touch",
    "touch: owner gets exactly one alert")
check(F.handlers("OnTick") == ticksBefore + 1, "flash: OnTick added while flashing")
local n = F.runTicks(100, 100)
check(F.handlers("OnTick") == ticksBefore and S.stats.tickAdds == S.stats.tickRemoves, "flash: OnTick removed after " .. n .. " ticks")
check(v.toggles >= 6 and v.headlights == false and v.parts.HeadlightLeft.lightActive == false,
    "flash: headlights toggled 3x on/off and restored off")
check(md(v).sentry ~= nil, "touch: sentry stays armed")

-- ---- break: stranger -> vanilla alarm, stays armed; owner working on the car -> nothing ----
-- vanilla "Smash Window" is ISSmashWindow(player, window, part) (ISVehiclePartMenu.lua:377); the window says whose car
-- it is. Sentry runs after the inner complete (vanilla's hit, or Armor Glass's third), so it reads the glass after the hit.
local glass = { getVehicle = function() return v end, getId = function() return "WindowFrontLeft" end }
local function window(destroyed, open)
    return { _class = "VehicleWindow", getPart = function() return glass end, isDestroyed = function() return destroyed end,
        isOpen = function() return open == true end }
end
ISSmashWindow.complete({ character = thief, window = { _class = "IsoWindow" } })
check(v.alarmTriggered == 0, "break: a house window (IsoWindow) is not a car's")
ISSmashWindow.complete({ character = thief, window = window(false, true), vehiclePart = v.parts.GasTank })
check(v.alarmTriggered == 0, "break: a window rolled down and whole was not hit (Armor Glass refuses it): no alarm")
ISSmashWindow.complete({ character = thief, window = window(false), vehiclePart = v.parts.GasTank })
check(v.alarmTriggered == 1 and md(v).sentry ~= nil, "break: a smash that leaves the glass in (Armor Glass hit 1) rings, sentry re-armed")
check(F.lastSent("alert").args.kind == "break" and F.lastSent("alert").args.what == "windowHit"
    and F.lastSent("alert").args.part == "WindowFrontLeft", "break: owner alerted (windowHit, the window's own part)")
ISSmashWindow.complete({ character = thief, window = window(true) })
check(v.alarmTriggered == 2 and F.lastSent("alert").args.what == "window", "break: the smash that breaks it rings again (window)")
ISSmashWindow.complete({ character = owner, window = window(true) })
ISUninstallVehiclePart.complete({ vehicle = v, character = owner, part = v.parts.GasTank })
check(v.alarmTriggered == 2, "break: legit user does not trigger alarm")
-- hotwired by a stranger (user 2026-10-28): a hotwired car is "the key in the ignition" for T.authorized, never for
-- T.legit, so the hotwire still rings and the thief cannot disarm sentry; Camp Mode is his once he sits in it
thief.vehicle = v -- the driver's seat (ISHotwireVehicle hooks the actor's car)
v.hotwired = true -- vanilla ISHotwireVehicle:complete has just hotwired it
ISHotwireVehicle.complete({ character = thief })
check(v.alarmTriggered == 3 and md(v).sentry ~= nil, "hotwire by a stranger: alarm rings, sentry stays armed")
check(select(2, T.authorized(thief, v, "PASSENGER")) == "HOTWIRED" and not T.legit(thief, v) and not S.canDisarm(thief, v),
    "hotwired: authorized (HOTWIRED: camp, charging) but not legit, the thief cannot disarm sentry")
check(T.Camp.canEnable(thief, v) == true, "hotwired: the seated stranger may turn Camp Mode on")
v.hotwired = false
check(select(2, T.Camp.canEnable(thief, v)) == "NOT_OWNER", "not hotwired: the seated stranger may not")
thief.vehicle = nil

-- ---- settle: drain by hours, 12V top-up, auto-off below 20% ----
local k0 = T.Battery.kwh(v.parts.GasTank)
v.parts.Battery.item.uses = 0.5
F.hours = F.hours + 10
S.settle(v)
check(math.abs(T.Battery.kwh(v.parts.GasTank) - (k0 - 10 * S.KW) + 0.5 * T.Specs["Base.MinidoracatTesla_ModelY"].v12Kwh) < 1e-6, "settle: 0.25 kW x 10 h + 12V refill charged")
check(v.parts.Battery.item.uses >= 0.99 and md(v).sentry.at == F.hours, "settle: 12V topped up, at advanced")
-- plugged into a powered charger: standby runs on the charger (Battery.onCharger), no low-battery cut-off either.
-- Sentry asks the real Charge.powerUntil when the power ended; the grid shut-off hour is pinned here.
local Charge = T.Charge
assert(Charge and Charge.powerUntil, "server Charging loaded (test_charging runs first)")
local realOff, gridOff = Charge.gridOffHour, math.huge
Charge.gridOffHour = function() return gridOff end
md(v).chg = { x = 1, y = 1, z = 0, power = "grid" }
local kc = T.Battery.kwh(v.parts.GasTank)
F.hours = F.hours + 10
S.settle(v)
check(T.Battery.kwh(v.parts.GasTank) == kc and md(v).sentry.at == F.hours and md(v).chg.fed == nil,
    "settle on a powered charger: 10 h of standby take nothing (grid power: no fuel to bill either)")
T.Battery.set(v, v.parts.GasTank, 75 * 0.1)
F.hours = F.hours + 1
S.settle(v)
check(md(v).sentry ~= nil, "settle on a powered charger: a pack below 20% keeps sentry on")
-- the grid ended inside the stretch (an unloaded car past the shut-off hour; or the link cleared on load, clearChg):
-- free only up to it
local at1 = md(v).sentry.at
T.Battery.set(v, v.parts.GasTank, 60)
local k1 = T.Battery.kwh(v.parts.GasTank)
gridOff = at1 + 4
F.hours = at1 + 10
S.settle(v)
check(math.abs(T.Battery.kwh(v.parts.GasTank) - (k1 - 6 * S.KW)) < 1e-6, "grid ended 4 h into 10 h: the last 6 h come from the pack")
md(v).chg.power = "generator"
F.hours = F.hours + 5
local k2 = T.Battery.kwh(v.parts.GasTank)
S.settle(v)
check(T.Battery.kwh(v.parts.GasTank) == k2 and math.abs((md(v).chg.fed or 0) - 5 * S.KW) < 1e-9,
    "on a generator: free to the pack up to now (past the grid shut-off); its 5 h wait in chg.fed for the generator's fuel")
md(v).chg.fed = nil
-- a sentry event after the shut-off but before the charging settle updates chg.power (still "grid"), a generator
-- powering the charger square, pack below 20%: standby stays free and sentry stays on
md(v).chg.power = "grid"
T.Battery.set(v, v.parts.GasTank, 75 * 0.1)
local realGetCell = getCell
getCell = function() return { getGridSquare = function(_, x, y, z)
    return x == 1 and y == 1 and z == 0 and { haveElectricity = function() return true end } or nil end } end
local k3 = T.Battery.kwh(v.parts.GasTank)
F.hours = F.hours + 2
S.settle(v)
getCell = realGetCell
check(md(v).sentry ~= nil and T.Battery.kwh(v.parts.GasTank) == k3,
    "grid off, chg not yet updated, generator powering the charger: sentry at 10% stays on, nothing taken")
Charge.gridOffHour = realOff
T.Battery.set(v, v.parts.GasTank, 75 * 0.1)
md(v).chg.power = nil
F.hours = F.hours + 1
S.settle(v)
check(md(v).sentry == nil, "charger without power: the pack pays again and the 20% cut-off applies")
-- arming below 20% on a powered charger: allowed (the pack does not drain); without power: LOW_BATTERY
cmds.sentryArm(owner, { vid = v:getId() })
check(md(v).sentry == nil and F.lastSent("deny").args.reason == "LOW_BATTERY", "arm at 10% on an unpowered charger: LOW_BATTERY")
md(v).chg.power = "grid"
cmds.sentryArm(owner, { vid = v:getId() })
check(md(v).sentry ~= nil, "arm at 10% on a powered charger: armed")
md(v).chg = nil
T.Battery.set(v, v.parts.GasTank, kc)
cmds.sentryArm(owner, { vid = v:getId() })
check(md(v).sentry ~= nil, "re-armed for the next cases")

-- owner offline -> stored, pulled on login, 20 cap
F.online = { thief }
F.hours = F.hours + 1000
ISOpenVehicleDoor.complete({ vehicle = v, character = thief, part = v.parts.GasTank })
check(md(v).sentry == nil and math.abs(T.Battery.pct(v.parts.GasTank) - 20) < 1e-6, "settle: below 20% turns sentry off at the floor")
local inbox = T.Store.get("inbox")
local box = inbox.owner
check(box ~= nil and box[#box].kind == "lowBattery", "inbox: offline owner gets lowBattery stored")
check(H.moddata.MinidoracatTesla_Inbox == nil and H.gos[T.Store.SYSTEM].md.inbox == inbox,
    "inbox: in the server-only store, no Global ModData table a client could request")
for i = 1, 30 do T.Inbox.notify("owner", { kind = "touch", what = "door", i = i }) end
check(#inbox.owner == 20 and inbox.owner[20].i == 30, "inbox: keeps newest 20")
-- a split-screen guest picks its name on its own client (ConnectCoopPacket.java): it is nobody's account
local guest = F.player("owner", { num = 1 })
F.online = { thief, guest }
F.sent = {}
T.Inbox.notify("owner", { kind = "touch", what = "door", i = 31 })
check(F.lastSent("alert") == nil and #inbox.owner == 20 and inbox.owner[20].i == 31,
    "split-screen guest named like the offline owner: no live alert, the event is stored for the owner")
cmds.inboxPull(guest, {})
check(F.lastSent("inbox") == nil and #inbox.owner == 20, "split-screen guest: inboxPull gets nothing, the inbox stays")
check(T.legit(guest, v, "owner") == false, "split-screen guest: the sentry owner's name does not make it legit")
-- a guest with the key arms sentry: nobody's account to tell, but the car's alert list (the app's) still gets events
local logged, savedRemote = {}, T.Remote
T.Remote = { logAlert = function(e) logged[#logged + 1] = e end }
local gcar = F.track(F.vehicle({ pct = 80 }))
gcar.locked = true
local keyGuest = F.player("guest2", { num = 1, keys = { [gcar.keyId] = true } })
cmds.sentryArm(keyGuest, { vid = gcar:getId() })
check(md(gcar).sentry ~= nil and md(gcar).sentry.by == nil, "split-screen guest with the key arms sentry: armed, no owner account")
local boxes0 = 0
for _ in pairs(inbox) do boxes0 = boxes0 + 1 end
F.sent = {}
ISOpenVehicleDoor.complete({ vehicle = gcar, character = thief, part = gcar.parts.GasTank })
local boxes1 = 0
for _ in pairs(inbox) do boxes1 = boxes1 + 1 end
check(#logged == 1 and logged[1].kind == "touch" and F.lastSent("alert") == nil and boxes1 == boxes0,
    "...a stranger's touch: in the car's alert list, nobody notified, no inbox")
check(logged[1].by == "thief", "...naming the stranger by its account (Sentry onTouch -> Inbox.entry)")
F.runTicks(50, 450)
ISOpenVehicleDoor.complete({ vehicle = gcar, character = F.player("thief", { num = 1 }), part = gcar.parts.GasTank })
check(#logged == 2 and logged[2].by == false,
    "...a split-screen guest calling itself thief touches it: the alert says unverified, not thief's name")
T.Remote = savedRemote
F.runTicks(50, 450)
F.online = { thief }
F.sent = {}
cmds.inboxPull(owner, {})
check(F.lastSent("inbox") ~= nil and #F.lastSent("inbox").args.list == 20 and inbox.owner == nil,
    "inbox: pull delivers and clears")

-- ---- owner disarms by opening with the key ----
F.online = { owner, thief }
T.Battery.set(v, v.parts.GasTank, 75 * 0.19)
cmds.sentryArm(owner, { vid = v:getId() })
check(F.lastSent("deny").args.reason == "LOW_BATTERY", "sentry: re-arm denied below 20%")
T.Battery.set(v, v.parts.GasTank, 60)
cmds.sentryArm(owner, { vid = v:getId() })
ISOpenVehicleDoor.complete({ vehicle = v, character = owner, part = v.parts.GasTank })
check(md(v).sentry == nil, "touch: key holder opening disarms")

-- ---- windows with no event (weapons in SP, zombies, crashes): one look a game minute at the armed, loaded cars ----
local function alertsTo(name)
    local n = 0
    for _, m in ipairs(F.sent) do if m.cmd == "alert" and m.to == name then n = n + 1 end end
    return n
end
local wc = F.track(F.vehicle({ pct = 80 }))
local wOwner = F.player("wowner", { keys = { [wc.keyId] = true } })
F.online = { wOwner, thief }
cmds.sentryArm(wOwner, { vid = wc:getId() })
local ws = md(wc).sentry
check(ws ~= nil and ws.win and ws.win.Windshield == 100 and ws.win.WindowFrontLeft == 100 and ws.win.GasTank == nil
    and S.armed[wc:getId()] == true, "arm: window baseline taken (windows only), car on the scan list")
F.sent = {}
local a0 = wc.alarmTriggered
wc.parts.Windshield.cond = 60 -- a zombie or a crash took some glass: no Lua event
F.fire("EveryOneMinute")
local al = F.lastSent("alert")
check(wc.alarmTriggered == a0 + 1 and al and al.to == "wowner" and al.args.what == "windowHit"
    and al.args.part == "Windshield" and al.args.by == nil, "scan: a window lost condition -> alarm, owner alerted, nobody named")
check(ws.win.Windshield == 60, "scan: the hit is the new baseline")
F.fire("EveryOneMinute")
check(wc.alarmTriggered == a0 + 1 and alertsTo("wowner") == 1, "scan: the same damage is not reported twice")
wc.parts.Windshield.cond, wc.parts.WindowFrontLeft.cond = 50, 0 -- a crash: two windows at once
F.fire("EveryOneMinute")
check(wc.alarmTriggered == a0 + 2 and alertsTo("wowner") == 2 and F.lastSent("alert").args.what == "window"
    and F.lastSent("alert").args.part == "WindowFrontLeft", "scan: two windows at once -> one alert, the broken one (window)")
wc.parts.WindowFrontLeft.cond = 100 -- new glass fitted
F.fire("EveryOneMinute")
check(wc.alarmTriggered == a0 + 2 and ws.win.WindowFrontLeft == 100, "scan: a repaired window only moves the baseline")
-- a car that is not armed is never looked at
local bare = F.track(F.vehicle({ pct = 80 }))
bare.parts.Windshield.cond = 10
F.fire("EveryOneMinute")
check(bare.alarmTriggered == 0 and S.armed[bare:getId()] == nil, "scan: an unarmed car is not on the list, no alarm")
-- a protection kit about to put windows back before the minute's scan looks first (S.look, from Armor.lua A.settle):
-- the loss is reported once, the scan after it does not count it again
do
    local lc = F.track(F.vehicle({ pct = 80 }))
    local lOwner = F.player("lowner", { keys = { [lc.keyId] = true } })
    local online0 = F.online
    F.online = { lOwner }
    cmds.sentryArm(lOwner, { vid = lc:getId() })
    F.sent = {}
    lc.parts.WindowFrontLeft.cond = 0
    S.look(lc)
    F.fire("EveryOneMinute")
    check(lc.alarmTriggered == 1 and alertsTo("lowner") == 1 and F.lastSent("alert").args.what == "window",
        "S.look before a kit's early settle: the knocked-out window is reported once, the next scan stays quiet")
    S.look(bare)
    check(bare.alarmTriggered == 0, "S.look on a car that is not armed: nothing")
    S.disarm(lc, "lowner")
    F.online = online0
end
-- a pack write inside that settle has the kit pay the pack back first, which can look again (Battery.lua B.set ->
-- B.repay -> Armor.lua A.pay stands in): no second settle of the same stretch, no second alert
do
    local rc = F.track(F.vehicle({ pct = 80 }))
    local rOwner = F.player("rowner", { keys = { [rc.keyId] = true } })
    local online0, armor0, h0 = F.online, T.Armor, F.hours
    F.online = { rOwner }
    cmds.sentryArm(rOwner, { vid = rc:getId() })
    F.sent = {}
    local k0, looks = T.Battery.kwh(rc.parts.GasTank), 0
    T.Armor = { pay = function(car) looks = looks + 1; S.look(car); return false end }
    F.hours = F.hours + 2
    rc.parts.WindowFrontLeft.cond = 0
    local ok = pcall(F.fire, "EveryOneMinute")
    T.Armor, F.hours = armor0, h0
    check(ok and looks >= 1 and rc.alarmTriggered == 1 and alertsTo("rowner") == 1
        and math.abs(T.Battery.kwh(rc.parts.GasTank) - (k0 - 2 * S.KW)) < 0.2,
        "a look from inside the standby settle (a kit paying the pack back): the 2 h settled once, one alert")
    S.disarm(rc, "rowner")
    F.online = online0
end
-- a wear point booked in that settle touches the pack's kit snapshot alone (Battery.lua B.wear -> Armor.lua A.keep):
-- no early whole-car kit settle that would put another hit window back before the minute's scan saw it (card #214).
-- The real kit (Armor.lua) on the car
do
    local kc = F.track(F.vehicle({ pct = 80 }))
    local nid = 9000
    local function item(full)
        local it = { full = full, cond = 100, md = {} }
        function it:getFullType() return self.full end
        function it:getCondition() return self.cond end
        function it:setCondition(c) self.cond = c end
        function it:getModData() return self.md end
        nid = nid + 1
        local id = nid
        function it:getID() return id end
        return it
    end
    kc.parts.Windshield.item = item("Base.Windshield1")
    kc.parts.WindowFrontLeft.item = item("Base.FrontWindow1")
    local g = kc.parts.GasTank
    local gi = g:getInventoryItem()
    nid = nid + 1
    local gid = nid
    function gi:getID() return gid end
    local kit = { id = "TeslaArmor", md = {}, cond = 100, item = item("Base.MinidoracatTesla_ArmorInner"), veh = kc }
    function kit:getId() return self.id end
    function kit:getVehicle() return self.veh end
    function kit:getModData() return self.md end
    function kit:getInventoryItem() return self.item end
    function kit:getCondition() return self.cond end
    function kit:setCondition(c) self.cond = math.max(0, math.min(100, math.floor(c))) end
    function kit:getWindow() return nil end
    function kit:getContainerContentType() return nil end
    kc.parts.TeslaArmor = kit
    kc.order[#kc.order + 1] = kit
    for _, q in ipairs(kc.order) do
        function q:getCategory() return self.id == "GasTank" and "engine" or "x" end
        function q:getLight() return nil end
        function q:isInventoryItemUninstalled() return self.item == nil end
        function q:getItemContainer() return nil end
    end
    function kc:transmitPartWindow() end
    function kc:transmitPartItem() end
    local kOwner = F.player("kowner", { keys = { [kc.keyId] = true } })
    local online0, h0 = F.online, F.hours
    F.online = { kOwner }
    cmds.sentryArm(kOwner, { vid = kc:getId() })
    T.Armor.track(kc)
    F.sent = {}
    gi:getModData().wear = 0.999
    kc.parts.Windshield:setCondition(60)
    F.hours = F.hours + 2
    local c0 = g:getCondition()
    S.settle(kc)
    local cWorn, shield, rang = g:getCondition(), kc.parts.Windshield:getCondition(), kc.alarmTriggered
    S.scan() -- the sentry's own scan first: it must see the hit before the kit's settle runs
    local rang1, alerts1, what = kc.alarmTriggered, alertsTo("kowner"), F.lastSent("alert") and F.lastSent("alert").args.what
    local shieldScan = kc.parts.Windshield:getCondition()
    T.Armor.minute()
    local shield1, kit1, c1 = kc.parts.Windshield:getCondition(), kit:getCondition(), g:getCondition()
    F.fire("EveryOneMinute")
    F.hours = h0
    check(cWorn == c0 - 1 and shield == 60 and rang == 0,
        "a wear point in the standby settle (real kit): the pack worn, the hit window not put back yet, no alarm yet")
    check(rang1 == 1 and alerts1 == 1 and what == "windowHit" and shieldScan == 60,
        "S.scan rings for the hit window while it is still at 60 (the kit has not put it back)")
    check(shield1 == 100 and kit1 < 100 and c1 == cWorn and kc.alarmTriggered == 1,
        "then A.minute: the kit puts the window back, the worn point stays, no second alarm")
    check(kc.alarmTriggered == 1 and alertsTo("kowner") == 1, "the next minute: the window not reported again")
    S.disarm(kc, "kowner")
    T.Armor.untrack(kc)
    F.online = online0
end
-- the low-battery floor is read after the kit pays the pack back: 22% of the whole pack less 3% of standby is below
-- 20% of it, though not below 20% of the damaged pack's capacity (round 4 Codex)
do
    local fc = F.track(F.vehicle({ pct = 80 }))
    local fOwner = F.player("fowner", { keys = { [fc.keyId] = true } })
    local online0, armor0, h0 = F.online, T.Armor, F.hours
    F.online = { fOwner }
    cmds.sentryArm(fOwner, { vid = fc:getId() })
    local g = fc.parts.GasTank
    local nom = T.Battery.nominal(g)
    g:setContainerContentAmount(nom * 0.22)
    g:setCondition(1)
    T.Armor = { pay = function(_, q) if q == g and q:getCondition() < 100 then q:setCondition(100); return true end return false end }
    F.hours = F.hours + nom * 0.03 / S.KW
    S.settle(fc)
    T.Armor, F.hours = armor0, h0
    check(md(fc).sentry == nil and g:getCondition() == 100 and math.abs(T.Battery.kwh(g) - nom * 0.2) < 1e-6,
        "settle on a pack the kit owes: paid first, the 20% floor on the whole pack turns sentry off at it")
    F.online = online0
end
-- Vanilla's damageWindow handler runs between the two listeners: the shared snapshot (ParkModes.lua, before vanilla),
-- then vanilla (VehicleCommands.lua:169-185), then Sentry. Here F.vanillaCond is the condition vanilla leaves the window
-- at; hit() sends one packet that way.
local before0 = S.beforeVehicleCommand
S.beforeVehicleCommand = function(m, c, p, args)
    before0(m, c, p, args)
    local v = F.vanillaCond and c == "damageWindow" and type(args) == "table" and getVehicleById(tonumber(args.vehicle) or -1)
    if v and v.parts[args.part] then v.parts[args.part].cond = F.vanillaCond end
    F.vanillaCond = nil
end
local function hit(p, cond, amount, partId)
    F.vanillaCond = cond
    F.fire("OnClientCommand", "vehicle", "damageWindow", p, { vehicle = wc:getId(), part = partId or "Windshield", amount = amount })
end
-- MP weapon hit: a client sends vanilla damageWindow, vanilla applied it before us. Named (and a legit sender kept
-- quiet) only when trusted: the one player on its connection, on foot within reach, nobody else or no zombie near.
F.sent = {}
thief.dist, wOwner.dist = 2, 50
hit(thief, 30, 20)
check(wc.alarmTriggered == a0 + 3 and F.lastSent("alert").args.by == "thief" and F.lastSent("alert").args.what == "windowHit",
    "MP damageWindow from a stranger alone at the car: alarm at once, the alert names the attacker")
check(S.lastHit[wc:getId()] and S.lastHit[wc:getId()].account == "thief" and S.lastHit[wc:getId()].p == nil
    and S.lastHit[wc:getId()].name == nil, "the trusted hit is kept by account (T.account), not a username or the player object")
wc.parts.Windshield.cond = 20 -- the server's own PlayerHitVehicle pass takes more glass, no event
F.fire("EveryOneMinute")
check(wc.alarmTriggered == a0 + 4 and F.lastSent("alert").args.by == "thief", "scan within 2 game minutes: blamed on the same attacker")
F.hours = F.hours + 3 / 60
wc.parts.Windshield.cond = 10
F.fire("EveryOneMinute")
check(wc.alarmTriggered == a0 + 5 and F.lastSent("alert").args.by == nil, "scan after 2 game minutes: nobody named again")
thief.dist, wOwner.dist = 50, 2
hit(wOwner, 5, 5)
check(wc.alarmTriggered == a0 + 5 and ws.win.Windshield == 5 and md(wc).sentry ~= nil,
    "MP damageWindow from the owner (key) alone at the car: no alarm, only the baseline moves")
F.fire("OnClientCommand", "vehicle", "damageWindow", thief, {}) -- VehicleManager's gate refused it: args emptied
F.fire("OnClientCommand", "vehicle", "damageWindow", thief, { vehicle = -1 }) -- ...and the id set to -1 (CommandGate.lua:271-279)
F.fire("OnClientCommand", "vehicle", "damageWindow", thief, { vehicle = bare:getId(), part = "Windshield", amount = 5 })
check(wc.alarmTriggered == a0 + 5 and bare.alarmTriggered == 0, "damageWindow refused by VehicleManager or on an unarmed car: nothing")
F.hours = F.hours + 3 / 60
F.fire("EveryOneMinute") -- the owner's trusted hit above is older than 2 game minutes now: forgotten
-- a send that took nothing (amount 0: vanilla ignores it, VehicleWindow.java:77) names nobody and silences nothing
F.fire("OnClientCommand", "vehicle", "damageWindow", wOwner, { vehicle = wc:getId(), part = "Windshield", amount = 0 })
check(S.lastHit[wc:getId()] == nil, "zero-damage damageWindow from the owner: not kept as the last hitter")
wc.parts.Windshield.cond = 4 -- a zombie or a crash right after
F.fire("EveryOneMinute")
check(wc.alarmTriggered == a0 + 6 and F.lastSent("alert").args.by == nil,
    "...the next window loss: alarm, nobody named (the owner's empty packet does not keep it quiet)")
-- the owner's send with a zombie at the car: may be the zombie's hit (AttackVehicleState.java:158-159) -> rings, unnamed
F.zombies[(wc.x + 1) .. "," .. wc.y] = true
hit(wOwner, 3, 1)
check(wc.alarmTriggered == a0 + 7 and F.lastSent("alert").args.by == nil, "damageWindow from the owner with a zombie at the car: alarm, nobody named")
F.zombies = {}
-- a split-screen pair on one connection: the server hands any send to the first player (GameServer.java:2280-2283)
local coop = F.player("coop", { num = 1 })
coop.oid, coop.dist, thief.dist, wOwner.dist = thief.oid + 1, 50, 2, 50
F.online = { wOwner, thief, coop }
hit(thief, 2, 1)
check(wc.alarmTriggered == a0 + 8 and F.lastSent("alert").args.by == nil and S.lastHit[wc:getId()] == nil,
    "damageWindow from a connection with a split-screen partner: alarm, nobody named")
F.online = { wOwner, thief }
thief.dist = 30
hit(thief, 1, 1)
check(wc.alarmTriggered == a0 + 9 and F.lastSent("alert").args.by == nil, "damageWindow from a sender out of reach (a gun, or not the hitter): alarm, nobody named")
-- the kit puts a hit window back after the scan (Armor.lua, same minute): S.mended moves that window's baseline only, so
-- the same hit next minute rings again (without it the scan reads 70 against a baseline of 70)
F.hours = F.hours + 3 / 60
wc.parts.Windshield.cond, wc.parts.WindowFrontLeft.cond = 100, 100
F.fire("EveryOneMinute")
local m0 = wc.alarmTriggered
wc.parts.Windshield.cond = 70
F.fire("EveryOneMinute")
wc.parts.Windshield.cond, wc.parts.WindowFrontLeft.cond = 100, 80 -- the kit puts it back; another window lost glass unseen
S.mended(wc, wc.parts.Windshield)
check(ws.win.Windshield == 100 and ws.win.WindowFrontLeft == 100, "S.mended: that window's baseline only (another's loss stays owed)")
wc.parts.Windshield.cond = 70
F.fire("EveryOneMinute")
check(wc.alarmTriggered == m0 + 2 and F.lastSent("alert").args.part == "Windshield",
    "scan: a window the kit put back (S.mended) rings again for the same hit")
wc.parts.Windshield.cond, wc.parts.WindowFrontLeft.cond = 100, 100
F.hours = F.hours + 3 / 60
F.fire("EveryOneMinute") -- both windows have their glass back: both baselines at 100 again
local m1 = wc.alarmTriggered
wc.parts.Windshield.cond = 62 -- hit to 50, then partly given back (the kit ran dry) before the scan
S.mended(wc, wc.parts.Windshield)
check(ws.win.Windshield == 100, "S.mended never lowers a baseline (a partial give-back before the scan)")
F.hours = F.hours + 3 / 60
F.fire("EveryOneMinute")
check(wc.alarmTriggered == m1 + 1 and F.lastSent("alert").args.part == "Windshield", "...so the scan still rings for what is left")
wc.parts.Windshield.cond = 100
-- R2: the packet speaks for its own drop only; the hitter is an account; reach is a straight line on the car's floor
local wid = wc:getId()
local function freshGlass() wc.parts.Windshield.cond = 100; F.hours = F.hours + 3 / 60; F.fire("EveryOneMinute") end
local function hitBy(p, drop, amount)
    local n0 = wc.alarmTriggered
    hit(p, math.max(0, wc.parts.Windshield.cond - drop), amount)
    return wc.alarmTriggered - n0
end
F.online = { wOwner, thief }
thief.dist, wOwner.dist = 50, 2
freshGlass()
wc.parts.Windshield.cond = 80 -- a loss the scan has not seen yet (a zombie), then the trusted owner's empty packet
local r0 = wc.alarmTriggered
F.fire("OnClientCommand", "vehicle", "damageWindow", wOwner, { vehicle = wid, part = "Windshield", amount = 0 })
check(wc.alarmTriggered == r0 and S.lastHit[wid] == nil and ws.win.Windshield == 100,
    "unseen loss, then the trusted owner's amount-0 packet: ignored, the baseline stays, not the last hitter")
F.fire("EveryOneMinute")
check(wc.alarmTriggered == r0 + 1 and F.lastSent("alert").args.by == nil, "...the scan still rings for that loss, nobody named")
freshGlass()
wc.parts.Windshield.cond = 92 -- 8 gone unseen, then the trusted owner's packet for 2
check(hitBy(wOwner, 2, 2) == 1 and F.lastSent("alert").args.by == nil and S.lastHit[wid] == nil,
    "an unseen loss, then the trusted owner's packet: alarm, nobody named, not the last hitter")
freshGlass()
wc.parts.Windshield.cond = 20 -- 80 gone unseen; the owner's packet for 100 clamps at 0: the total drop is 100 = amount
check(hitBy(wOwner, 100, 100) == 1 and F.lastSent("alert").args.by == nil and S.lastHit[wid] == nil and ws.win.Windshield == 0,
    "overkill (amount 100 on glass already at 20, clamped to 0): the earlier 80 is not absorbed (alarm, nobody named)")
freshGlass()
wc.parts.WindowFrontLeft.cond = 70 -- another window lost glass unseen; the owner's packet only touches the windshield
check(hitBy(wOwner, 2, 2) == 1 and F.lastSent("alert").args.by == nil and S.lastHit[wid] == nil,
    "another window down as well when the trusted owner's packet lands: alarm, nobody named")
wc.parts.WindowFrontLeft.cond = 100
freshGlass()
wc.parts.Windshield.cond = 98 -- no snapshot (another listener order): the post handler alone cannot tell, so unnamed
local r1 = wc.alarmTriggered
S.preHit = nil
S.onDamageWindow(wOwner, { vehicle = wid, part = "Windshield", amount = 2 })
check(wc.alarmTriggered == r1 + 1 and F.lastSent("alert").args.by == nil, "no snapshot from before vanilla: alarm, nobody named")
freshGlass()
check(hitBy(wOwner, 2, 2) == 0 and S.lastHit[wid] and S.lastHit[wid].account == "wowner",
    "the trusted owner's packet explaining its whole drop: quiet, kept by account")
-- right after (no freshGlass, inside the 2 game minutes): another source takes the rest of that glass, then a packet
-- for 1 lands on glass already at 0 and takes nothing. The snapshot shows the loss: ring now, unnamed, and the
-- owner's hit must not claim it on the next scan (a legit actor = silence)
wc.parts.Windshield.cond = 0
r0 = wc.alarmTriggered
hit(wOwner, 0, 1)
check(wc.alarmTriggered == r0 + 1 and F.lastSent("alert").args.by == nil and S.lastHit[wid] == nil and ws.win.Windshield == 0,
    "trusted owner's hit, then glass lost elsewhere, then a packet that takes nothing: alarm now, nobody named, the old hit dropped")
F.fire("EveryOneMinute")
check(wc.alarmTriggered == r0 + 1, "...the next scan adds nothing")
-- A second seat with the owner's name is not the owner.
local impostor = F.player("wowner", { num = 1 })
F.online, impostor.dist = { impostor, thief }, 2
-- the owner is offline, so the alert waits in the inbox (no live send): read the stored entry; a named one would carry
-- by = false (an actor without an account), nobody named is by = nil
local function stored() local box = T.Store.get("inbox").wowner; return box and box[#box] end
wc.parts.Windshield.cond = wc.parts.Windshield.cond - 5 -- within the owner's 2 game minutes, the owner offline
r0 = wc.alarmTriggered
F.fire("EveryOneMinute")
check(wc.alarmTriggered == r0 + 1 and stored() and stored().by == nil,
    "same name, not the owner's account, online: the owner's last hit is not handed to it (alarm, nobody named)")
freshGlass()
check(hitBy(impostor, 2, 2) == 1 and stored().by == nil and S.lastHit[wid] == nil,
    "same name, no verified account: its own packet is not trusted (alarm, nobody named)")
F.online = { wOwner, thief }
freshGlass()
wOwner.x, wOwner.y = 1000 + 2.8, 2000 + 2.8 -- 45 degrees off the centre: 3.96 straight, 5.6 Manhattan
check(hitBy(wOwner, 2, 2) == 0, "the owner 45 degrees off, 3.96 tiles in a straight line (5.6 Manhattan): trusted, quiet")
freshGlass()
wOwner.z = 1
check(hitBy(wOwner, 2, 2) == 1 and F.lastSent("alert").args.by == nil, "...one floor up: not trusted (alarm, nobody named)")
wOwner.z = nil
freshGlass()
wOwner.vehicle = wc
check(hitBy(wOwner, 2, 2) == 1 and F.lastSent("alert").args.by == nil, "...sitting in the car: not trusted")
wOwner.vehicle = nil
freshGlass()
thief.x, thief.y = 1000 - 2, 2000 + 2
check(hitBy(wOwner, 2, 2) == 1 and F.lastSent("alert").args.by == nil, "...another player within reach: not trusted")
thief.x, thief.y, wOwner.x, wOwner.y = nil, nil, nil, nil
F.hours = F.hours + 3 / 60
thief.dist, wOwner.dist = 2, 2
wc.parts.Windshield.cond = 50 -- new glass for the next cases (a higher reading only moves the baseline)
F.fire("EveryOneMinute")
a0 = wc.alarmTriggered - 5 -- the cases below count from here
S.beforeVehicleCommand = before0
-- SP: vanilla's smash breaks the glass mid-swing, our named complete comes after: a scan in between waits for it
local realServer, realGSP, realN = isServer, getSpecificPlayer, getNumActivePlayers
isServer = function() return false end
local wglass = { getVehicle = function() return wc end, getId = function() return "Windshield" end }
local smashWin = { _class = "VehicleWindow", getPart = function() return wglass end, isDestroyed = function() return true end,
    isOpen = function() return false end }
getSpecificPlayer, getNumActivePlayers = function() return thief end, function() return 1 end
F.sent = {}
H.spAction(ISSmashWindow, { Type = "ISSmashWindow", character = thief, window = smashWin }, function()
    wc.parts.Windshield.cond = 0
    F.fire("EveryOneMinute")
    check(wc.alarmTriggered == a0 + 5 and alertsTo("wowner") == 0, "SP smash in progress: the scan waits (no nameless alert)")
    isServer = realServer -- the alert is caught on the MP send path
end)
F.fire("EveryOneMinute")
check(wc.alarmTriggered == a0 + 6 and alertsTo("wowner") == 1 and F.lastSent("alert").args.by == "thief",
    "SP smash complete: one alert naming the smasher, the next scan adds none")
isServer, getSpecificPlayer, getNumActivePlayers = realServer, realGSP, realN
-- off the list: unloaded, disarmed, or the id now names another car (VehicleIDMap.java:49-62)
F.vehicles[wc:getId()] = nil
F.fire("EveryOneMinute")
check(S.armed[wc:getId()] == nil, "scan: an unloaded car leaves the list")
F.track(wc)
F.fire("OnSpawnVehicleEnd", wc)
check(S.armed[wc:getId()] == true, "loaded again with sentry on (OnSpawnVehicleEnd): back on the list")
local reused = F.vehicle({ pct = 80 })
reused.id = wc:getId()
F.vehicles[wc:getId()] = reused
F.fire("EveryOneMinute")
check(S.armed[wc:getId()] == nil and reused.alarmTriggered == 0, "scan: the id reused by an unarmed car: dropped, no alarm")
F.track(wc)

-- ---- towing: vanilla attachTrailer (the only way to hook up), after vanilla linked the two ----
local trailer = { id = 9001, getId = function(self) return self.id end, getScriptName = function() return "Base.TrailerCover" end }
function trailer:getVehicleTowing() return self.towing end
function trailer:getVehicleTowedBy() return nil end
F.vehicles[trailer.id] = trailer
F.sent = {}
local t0 = wc.alarmTriggered
F.fire("OnClientCommand", "vehicle", "attachTrailer", thief, { vehicleA = wc:getId(), vehicleB = trailer.id })
check(wc.alarmTriggered == t0, "attachTrailer that vanilla did not link (too far, no hitch): nothing")
wc.towing = trailer
F.fire("OnClientCommand", "vehicle", "attachTrailer", thief, { vehicleA = wc:getId(), vehicleB = trailer.id })
check(wc.alarmTriggered == t0 + 1 and F.lastSent("alert").to == "wowner" and F.lastSent("alert").args.what == "tow"
    and F.lastSent("alert").args.by == "thief" and md(wc).sentry ~= nil, "a stranger hooks the Tesla (A) to a trailer: alarm, owner alerted (tow)")
F.fire("OnClientCommand", "vehicle", "attachTrailer", thief, { vehicleA = wc:getId(), vehicleB = trailer.id })
check(wc.alarmTriggered == t0 + 1, "the same hook-up sent again (vanilla unhooks and hooks again, BaseVehicle.java:10047-10062): no second alarm")
local trailer2 = { id = 9002, getId = function(self) return self.id end, getScriptName = function() return "Base.Trailer" end,
    getVehicleTowing = function() return nil end, getVehicleTowedBy = function() return nil end }
F.vehicles[trailer2.id] = trailer2
wc.towing = trailer2 -- moved to another trailer (B-C), then back to the first (A-B), all inside the window
F.fire("OnClientCommand", "vehicle", "attachTrailer", thief, { vehicleA = wc:getId(), vehicleB = trailer2.id })
wc.towing = trailer
F.fire("OnClientCommand", "vehicle", "attachTrailer", thief, { vehicleA = wc:getId(), vehicleB = trailer.id })
check(wc.alarmTriggered == t0 + 1, "another trailer, then the first again, inside S.towHours(): still one alarm")
for _ = 1, 5 do -- attach / detach in a loop (the vehicle module skips CmdRate): one alert per window
    F.fire("OnClientCommand", "vehicle", "detachTrailer", thief, { vehicle = wc:getId() })
    F.fire("OnClientCommand", "vehicle", "attachTrailer", thief, { vehicleA = wc:getId(), vehicleB = trailer.id })
end
check(wc.alarmTriggered == t0 + 1 and alertsTo("wowner") == 1, "attach / detach 5 times inside the window: one alarm, one alert")
F.hours = F.hours + S.towHours() + 1 / 60
F.fire("OnClientCommand", "vehicle", "attachTrailer", thief, { vehicleA = wc:getId(), vehicleB = trailer.id })
check(wc.alarmTriggered == t0 + 2 and F.lastSent("alert").args.what == "tow", "past the window (vanilla's alarm length): the next tow rings again")
check(math.abs(S.towHours() - 0.66 * 30 / 90) < 1e-9, "the window is vanilla's alarm length, 0.66 x getDeltaMinutesPerDay() hours (VehicleAlarm.java:85)")
F.hours = F.hours + S.towHours() + 1 / 60
wc.towing = nil
trailer.towing = wc -- the menu swaps A and B by hitch: here the trailer side is A and pulls the Tesla
F.fire("OnClientCommand", "vehicle", "attachTrailer", thief, { vehicleA = trailer.id, vehicleB = wc:getId() })
check(wc.alarmTriggered == t0 + 3, "a stranger hooks it as B (towed): alarm too")
F.fire("OnClientCommand", "vehicle", "attachTrailer", thief, {})
F.fire("OnClientCommand", "vehicle", "attachTrailer", thief, { vehicleA = -1, vehicleB = -1 })
check(wc.alarmTriggered == t0 + 3, "attachTrailer refused by VehicleManager (args emptied, ids -1): nothing")
F.fire("OnClientCommand", "vehicle", "attachTrailer", wOwner, { vehicleA = trailer.id, vehicleB = wc:getId() })
check(wc.alarmTriggered == t0 + 3 and md(wc).sentry == nil and S.tow[wc:getId()] == nil,
    "the owner hooks it up inside the stranger's window: sentry off all the same, no alarm, the window forgotten")
cmds.sentryArm(wOwner, { vid = wc:getId() })
local sharer = F.player("sharer")
local vmAsked = {} -- each question to VehicleManager: was it a query?
MinidoracatVehicleManagerAPI = { canUse = function(p, _, _, ctx) vmAsked[#vmAsked + 1] = ctx.query == true; return p == sharer, "SHARED" end }
S.onTouch(wc, thief, "door")
S.onBreak(wc, thief, "window")
local t1 = wc.alarmTriggered
F.fire("OnClientCommand", "vehicle", "attachTrailer", sharer, { vehicleA = trailer.id, vehicleB = wc:getId() })
check(wc.alarmTriggered == t1 and md(wc).sentry == nil, "someone with VehicleManager's PASSENGER right hooks it up: sentry off")
local queries = #vmAsked == 3
for _, q in ipairs(vmAsked) do queries = queries and q end
check(queries, "sorting out a touch, a break, a tow: VehicleManager is asked as a query (the action was its to record)")
MinidoracatVehicleManagerAPI = nil
cmds.sentryArm(wOwner, { vid = wc:getId() })
local override = {} -- each question: is it the one VehicleManager records as this car's PASSENGER override?
MinidoracatVehicleManagerAPI = { canUse = function(p, car, code, ctx)
    override[#override + 1] = p == thief and car == wc and code == "PASSENGER" and ctx.mod == T.MODULE
        and ctx.query ~= true and ctx.silent ~= true
    return true, "ADMIN"
end }
S.onTouch(wc, thief, "door")
check(md(wc).sentry == nil and #override == 2 and not override[1] and override[2],
    "an admin's override decides the touch (sentry off): asked again as Tesla, PASSENGER, no query, not silent (on VM's record)")
MinidoracatVehicleManagerAPI = nil
trailer.towing = nil
-- the Semi and its 53 ft trailer (client SemiHitch.lua sends the same vanilla attachTrailer, Semi = A)
do
    local semi = F.track(F.vehicle({ pct = 80, script = "Base.MinidoracatTesla_Semi" }))
    local semiOwner = F.player("sowner", { keys = { [semi.keyId] = true } })
    local online0 = F.online
    F.online = { semiOwner, thief }
    local st = { id = 9003, getId = function(self) return self.id end, getScriptName = function() return "Base.MinidoracatTesla_SemiTrailer" end }
    function st:getVehicleTowing() return self.towing end
    function st:getVehicleTowedBy() return nil end
    F.vehicles[st.id] = st
    cmds.sentryArm(semiOwner, { vid = semi:getId() })
    local armed, a0 = md(semi).sentry ~= nil, semi.alarmTriggered
    semi.towing = st
    F.fire("OnClientCommand", "vehicle", "attachTrailer", semiOwner, { vehicleA = semi:getId(), vehicleB = st.id })
    check(armed and semi.alarmTriggered == a0 and md(semi).sentry == nil and alertsTo("sowner") == 0,
        "the owner hitches his own trailer to his armed Semi: no alarm, no alert, sentry off")
    cmds.sentryArm(semiOwner, { vid = semi:getId() })
    F.fire("OnClientCommand", "vehicle", "attachTrailer", thief, { vehicleA = semi:getId(), vehicleB = st.id })
    check(semi.alarmTriggered == a0 + 1 and F.lastSent("alert").to == "sowner" and F.lastSent("alert").args.what == "tow",
        "a stranger hitches a trailer to the armed Semi: alarm, owner alerted (tow)")
    semi.towing, F.online = nil, online0
    F.vehicles[st.id] = nil
end
-- unhitching is the touch tier. Vanilla breaks the link between the two listeners: the shared note (ParkModes.lua
-- S.preTow, before vanilla), then vanilla (detachTrailer VehicleCommands.lua:344-351; attachTrailer unhooks A and B,
-- BaseVehicle.java:10108-10109, then hooks them), then Sentry. F.vanillaTow is what vanilla does to the links.
do
    local semi = F.track(F.vehicle({ pct = 80, script = "Base.MinidoracatTesla_Semi" }))
    local hOwner = F.player("howner", { keys = { [semi.keyId] = true } })
    local online0 = F.online
    F.online = { hOwner, thief }
    local function car(id)
        local c = { id = id, getId = function(self) return self.id end,
            getScriptName = function() return "Base.MinidoracatTesla_SemiTrailer" end }
        function c:getVehicleTowing() return self.towing end
        function c:getVehicleTowedBy() return self.towedBy end
        F.vehicles[id] = c
        return c
    end
    local st, third = car(9004), car(9005)
    local function hook(a, b) a.towing, b.towedBy = b, a end
    local function unhook(a)
        if a.towing then a.towing.towedBy = nil end
        if a.towedBy then a.towedBy.towing = nil end
        a.towing, a.towedBy = nil, nil
    end
    local before0 = S.beforeVehicleCommand
    S.beforeVehicleCommand = function(...)
        before0(...)
        local f = F.vanillaTow
        F.vanillaTow = nil
        if f then f() end
    end
    local function send(p, cmd, args, vanilla)
        F.vanillaTow = vanilla
        F.fire("OnClientCommand", "vehicle", cmd, p, args)
    end
    local function hitches()
        local n, last = 0, nil
        for _, m in ipairs(F.sent) do
            if m.cmd == "alert" and m.to == "howner" and m.args.what == "hitch" then n, last = n + 1, m.args end
        end
        return n, last
    end
    hook(semi, st)
    cmds.sentryArm(hOwner, { vid = semi:getId() })
    F.sent = {}
    local a0, f0 = semi.alarmTriggered, S.stats.flashes
    send(thief, "detachTrailer", { vehicle = semi:getId() }, function() unhook(semi) end)
    local n, last = hitches()
    check(n == 1 and last.kind == "touch" and last.by == "thief" and S.stats.flashes == f0 + 1
        and semi.alarmTriggered == a0 and md(semi).sentry ~= nil and S.preTow == nil,
        "a stranger unhitches the armed Semi's trailer (detach sent for the Semi): flash, owner told (hitch), no alarm, still armed")
    F.runTicks(100, 100)
    hook(semi, st)
    send(thief, "detachTrailer", { vehicle = semi:getId() }, function() unhook(semi) end)
    check(hitches() == 1 and S.stats.flashes == f0 + 1,
        "...hooked up and unhitched again inside S.towHours() (a loop of vanilla's commands): nothing more")
    F.hours = F.hours + S.towHours() + 1 / 60
    hook(semi, st)
    send(thief, "detachTrailer", { vehicle = st.id }, function() unhook(st) end)
    n, last = hitches()
    check(n == 2 and last.by == "thief" and S.stats.flashes == f0 + 2 and semi.alarmTriggered == a0 and md(semi).sentry ~= nil,
        "...past the window, detach sent for the trailer: the same")
    F.runTicks(100, 100)
    hook(semi, st)
    send(hOwner, "detachTrailer", { vehicle = semi:getId() }, function() unhook(semi) end)
    check(hitches() == 2 and S.stats.flashes == f0 + 2 and md(semi).sentry ~= nil,
        "the owner unhitches his own trailer: nothing, sentry stays on")
    hook(semi, st)
    local asked = {} -- with VehicleManager: was the unhitch question a query?
    MinidoracatVehicleManagerAPI = { canUse = function(_, _, _, ctx) asked[#asked + 1] = ctx.query == true; return false, "NOT_AUTHORIZED" end }
    send(thief, "detachTrailer", { vehicle = semi:getId() }, function() unhook(semi) end)
    MinidoracatVehicleManagerAPI = nil
    check(#asked == 1 and asked[1] and hitches() == 2,
        "sorting out an unhitch: VehicleManager is asked once, as a query (inside the window: nothing more)")
    F.hours = F.hours + S.towHours() + 1 / 60
    hook(semi, st)
    send(thief, "attachTrailer", { vehicleA = third.id, vehicleB = st.id }, function() unhook(third); unhook(st); hook(third, st) end)
    n, last = hitches()
    check(n == 3 and last.by == "thief" and semi.alarmTriggered == a0 and md(semi).sentry ~= nil,
        "a stranger hooks the Semi's trailer to a third car (vanilla unhooks it from the Semi first): the Semi's owner told (hitch)")
    F.runTicks(100, 100)
    unhook(third)
    hook(semi, st)
    send(thief, "attachTrailer", { vehicleA = semi:getId(), vehicleB = st.id }, function() unhook(semi); unhook(st); hook(semi, st) end)
    check(hitches() == 3 and semi.alarmTriggered == a0 + 1 and F.lastSent("alert").args.what == "tow",
        "a stranger sends the hook-up already in place again (vanilla unhooks and hooks again): no hitch, the tow as before")
    F.runTicks(100, 100)
    cmds.sentryArm(hOwner, { vid = semi:getId() })
    send(thief, "detachTrailer", {}, nil) -- VehicleManager's gate refused it: args emptied
    send(thief, "detachTrailer", { vehicle = -1 }, nil) -- ...and the id set to -1 (CommandGate.lua:271-279)
    send(thief, "detachTrailer", { vehicle = semi:getId() }, nil) -- vanilla did not unhook it
    check(hitches() == 3 and semi:getVehicleTowing() == st and md(semi).sentry ~= nil,
        "detachTrailer refused by VehicleManager or not carried out by vanilla: nothing")
    S.beforeVehicleCommand = before0
    unhook(semi)
    F.online = online0
    F.vehicles[st.id], F.vehicles[third.id] = nil, nil
end
-- a part off the trailer an armed Tesla has hitched rings that Tesla (user 2026-11-18, the acceptance page's "parts")
do
    local semi = F.track(F.vehicle({ pct = 80, script = "Base.MinidoracatTesla_Semi" }))
    local pOwner = F.player("powner", { keys = { [semi.keyId] = true } })
    local online0 = F.online
    F.online = { pOwner, thief }
    local st = { getScriptName = function() return "Base.MinidoracatTesla_SemiTrailer" end }
    function st:getVehicleTowedBy() return self.towedBy end
    local tyre = { getId = function() return "TireRearLeft" end }
    cmds.sentryArm(pOwner, { vid = semi:getId() })
    F.sent = {}
    local a0 = semi.alarmTriggered
    ISUninstallVehiclePart.complete({ vehicle = st, character = thief, part = tyre })
    check(semi.alarmTriggered == a0 and alertsTo("powner") == 0, "a part off a trailer standing free: nothing")
    st.towedBy = semi
    ISUninstallVehiclePart.complete({ vehicle = st, character = pOwner, part = tyre })
    check(semi.alarmTriggered == a0 and alertsTo("powner") == 0 and md(semi).sentry ~= nil,
        "the owner takes a part off the trailer on his armed Semi: nothing, sentry stays on")
    ISUninstallVehiclePart.complete({ vehicle = st, character = thief, part = tyre })
    local last = F.lastSent("alert")
    check(semi.alarmTriggered == a0 + 1 and alertsTo("powner") == 1 and last.args.kind == "break"
        and last.args.what == "trailerPart" and last.args.part == "TireRearLeft" and md(semi).sentry ~= nil,
        "a stranger takes a part off the trailer on the armed Semi: the Semi's alarm, its owner told (trailerPart), still armed")
    cmds.sentryDisarm(pOwner, { vid = semi:getId() })
    ISUninstallVehiclePart.complete({ vehicle = st, character = thief, part = tyre })
    check(semi.alarmTriggered == a0 + 1 and alertsTo("powner") == 1, "sentry off: nothing")
    -- what it tows armed itself: that car's own break, the Semi silent
    cmds.sentryArm(pOwner, { vid = semi:getId() })
    local my = F.track(F.vehicle({ pct = 80 }))
    local tOwner = F.player("towner", { keys = { [my.keyId] = true } })
    F.online = { pOwner, tOwner, thief }
    my.towedBy = semi
    cmds.sentryArm(tOwner, { vid = my:getId() })
    F.sent = {}
    local s0, m0 = semi.alarmTriggered, my.alarmTriggered
    ISUninstallVehiclePart.complete({ vehicle = my, character = thief, part = tyre })
    check(my.alarmTriggered == m0 + 1 and semi.alarmTriggered == s0 and alertsTo("towner") == 1 and alertsTo("powner") == 0
        and F.lastSent("alert").args.what == "part", "a part off a towed Tesla armed itself: its own alarm and owner, the Semi silent")
    my.towedBy = nil
    F.online = online0
end
-- fitting glass: the part takes the item's condition (VehiclePart.java:202), a worse pane is no hit
wc.parts.Windshield.cond = 100
cmds.sentryArm(wOwner, { vid = wc:getId() })
local i0 = wc.alarmTriggered
ISUninstallVehiclePart.complete({ vehicle = wc, character = wOwner, part = wc.parts.Windshield })
local pane = { full = "Base.Windshield1" }
wc.parts.Windshield.cond, wc.parts.Windshield.item = 60, pane
ISInstallVehiclePart.complete({ vehicle = wc, character = wOwner, part = wc.parts.Windshield, item = pane })
F.fire("EveryOneMinute")
check(md(wc).sentry ~= nil and wc.alarmTriggered == i0 and md(wc).sentry.win.Windshield == 60,
    "the owner takes the windshield out and fits a 60% one: the next scan does not ring, 60 is the baseline")
-- a failed install still returns true from complete (ISInstallVehiclePart.lua:102-114,120): the baseline stays
wc.parts.Windshield.cond = 30 -- a loss the scan has not seen yet
ISInstallVehiclePart.complete({ vehicle = wc, character = wOwner, part = wc.parts.Windshield, item = { full = "Base.Windshield1" } })
check(md(wc).sentry.win.Windshield == 60, "a failed install (the part still holds another item): the baseline stays")
F.fire("EveryOneMinute")
check(wc.alarmTriggered == i0 + 1, "...and the unseen loss still rings on the next scan")
wc.parts.Windshield.item = nil

do -- ---- things off a rack (card #154): the client's two words (rackTake, rackTaken) and what the server's own actions take ----
    local A = T.Armor
    local armed0 = F.online
    local own, shared, robber = F.player("rown"), F.player("rshared"), F.player("robber")
    F.online = { own, shared, robber }
    local things = 0
    local function put(it, box) -- out of its box, into `box` (nil: nowhere, used up)
        if it.box then for i, o in ipairs(it.box.list) do if o == it then table.remove(it.box.list, i) break end end end
        it.box = box
        if box then box.list[#box.list + 1] = it end
    end
    local function thing(box)
        things = things + 1
        local it = { id = things }
        function it:getContainer() return self.box end
        put(it, box)
        return it
    end
    local function drop(it) put(it, nil) end
    local function box(part, outer, who) -- outer: the box this bag lies in
        local b = { list = {} }
        function b:getOutermostContainer() return outer or self end
        function b:getVehiclePart() return part end
        function b:getAcceptItemFunction() return self.accept end
        function b:getItems() return F.list(self.list) end
        function b:getCharacter() if outer then return outer:getCharacter() end return who end
        function b:getItemWithIDRecursiv(id)
            assert(type(id) == "number", "Java takes an int")
            for _, o in ipairs(self.list) do
                if o.id == id then return o end
                local it = o.inner and o.inner:getItemWithIDRecursiv(id)
                if it then return it end
            end
        end
        return b
    end
    -- a car with a rack in `id`, armed by own; a plain trunk next to it
    local function racked(id)
        local c = F.track(F.vehicle({ pct = 80 }))
        for _, n in ipairs({ id, "TruckBed" }) do
            local p = { md = {} }
            function p:getId() return n end
            function p:getVehicle() return c end
            function p:getWindow() return nil end
            function p:getCondition() return 100 end
            function p:getModData() return self.md end
            function p:getItemContainer() return self.box end
            p.box = box(p)
            c.parts[n] = p
            c.order[#c.order + 1] = p
        end
        c.parts[id].box.accept = A.ACCEPT
        own.keys[c:getKeyId()] = {}
        cmds.sentryArm(own, { vid = c:getId() })
        check(md(c).sentry ~= nil, "rack " .. id .. ": armed")
        return c, c.parts[id].box
    end
    local function alerts() local n = 0 for _, m in ipairs(F.sent) do if m.cmd == "alert" then n = n + 1 end end return n end
    local pocket = { [own] = box(nil, nil, own), [shared] = box(nil, nil, shared), [robber] = box(nil, nil, robber) }
    -- one transfer as MP does it: the client's word, Java moves `got` of the things (default: all) to `to`, the client's second
    local function take(who, c, id, list, got, to)
        local ids = {}
        for i, it in ipairs(list) do ids[i] = it.id end
        cmds.rackTake(who, { vid = c:getId(), part = id, ids = ids })
        for i, it in ipairs(list) do if i <= (got or #list) then put(it, to or pocket[who]) end end
        cmds.rackTaken(who, {})
    end

    for _, id in ipairs({ "TeslaRoofRack", "TeslaArmor", "TeslaHitchRack", "TeslaNextYearsRack" }) do
        local c, rack = racked(id)
        F.sent = {}
        take(own, c, id, { thing(rack) })
        check(c.alarmTriggered == 0 and #F.sent == 0 and md(c).sentry ~= nil and S.rack[c:getId()] == nil,
            id .. ": the owner takes: quiet, sentry stays on, the stranger's turn not used up")
        take(robber, c, id, { thing(rack) })
        local a = F.lastSent("alert")
        check(c.alarmTriggered == 1 and a and a.to == "rown" and a.args.kind == "break" and a.args.what == "rack"
            and a.args.part == id and a.args.by == T.account(robber) and md(c).sentry ~= nil,
            id .. ": a stranger takes the last thing: the alarm, the owner told who and from where, sentry stays on")
        for _ = 1, 30 do take(robber, c, id, { thing(rack) }) end
        check(c.alarmTriggered == 1 and alerts() == 1, id .. ": 30 more things while it rings: the same one alert")
        F.hours = F.hours + S.towHours() - 0.001
        take(robber, c, id, { thing(rack) })
        F.hours = F.hours + 0.002
        take(robber, c, id, { thing(rack) })
        check(c.alarmTriggered == 2 and alerts() == 2, id .. ": quiet again: the next one rings again, one just before it or not")
        F.vehicles[c.id] = nil
    end

    local c, rack = racked("TeslaRoofRack")
    local vid = c:getId()
    local trunk = c.parts.TruckBed.box
    local id = "TeslaRoofRack"
    local function reset() S.forget(vid); c.alarmTriggered, F.sent = 0, {} end
    local function quiet(label) check(c.alarmTriggered == 0 and alerts() == 0 and md(c).sentry ~= nil, label) end
    local function rang(label)
        check(c.alarmTriggered == 1 and alerts() == 1 and F.lastSent("alert").args.part == id, label)
        reset()
    end
    reset()
    take(robber, c, id, { thing(rack), thing(rack) }, 0)
    quiet("refused, or stopped in time: everything still lies there: nothing")
    take(robber, c, id, { thing(rack), thing(rack) }, 1)
    rang("a batch refused halfway: the first is gone: rings")
    take(robber, c, id, { thing(rack) }, 1, trunk)
    rang("into the same car's trunk: rings")
    take(robber, c, id, { thing(rack) }, 1, box())
    rang("onto the ground: rings")
    take(robber, c, id, { thing(rack) }, 1, box(nil, pocket[robber]))
    rang("into a bag he carries: rings")
    take(robber, c, id, { thing(rack) }, 1, box(nil, rack))
    quiet("into a bag on the same rack: nothing")
    take(robber, c, id, { thing(rack) }, 1, pocket[own])
    take(robber, c, id, { thing(rack) }, 1, box(nil, pocket[own]))
    quiet("the owner was quicker, it is in his pocket or his bag: nothing")
    local bagIt = thing(rack)
    bagIt.inner = box(nil, rack)
    take(robber, c, id, { thing(bagIt.inner) })
    rang("out of a bag on the rack: rings")
    local second = racked("TeslaArmor")
    take(robber, c, id, { thing(rack) }, 1, second.parts.TeslaArmor.box)
    rang("onto another car's rack: rings for the one it left")
    check(second.alarmTriggered == 0, "...and not for the one it came to")
    F.vehicles[second:getId()] = nil
    -- the car's own spare key off its rack: not his leave to take it
    local key = thing(rack)
    cmds.rackTake(robber, { vid = vid, part = id, ids = { key.id } })
    put(key, pocket[robber])
    robber.keys[c:getKeyId()] = {}
    cmds.rackTaken(robber, {})
    rang("a stranger takes the spare key off the rack: rings")
    take(robber, c, id, { thing(rack) })
    quiet("...with that key he is one of the car's own from then on")
    robber.keys[c:getKeyId()] = nil
    -- words with nothing behind them
    local lies = thing(rack)
    cmds.rackTaken(robber, {})
    cmds.rackTake(robber, { vid = vid, part = id })
    cmds.rackTake(robber, { vid = vid, part = id, ids = 7 })
    cmds.rackTaken(robber, {})
    cmds.rackTake(robber, { vid = vid, part = id, ids = { 999, "x", {}, thing(trunk).id } })
    cmds.rackTaken(robber, {})
    for _, a in ipairs({ { vid = vid, part = "TruckBed" }, { vid = vid, part = "NoSuchPart" }, { vid = vid, part = 7 }, { vid = vid }, { part = id } }) do
        a.ids = { lies.id }
        cmds.rackTake(robber, a)
        drop(lies); lies = thing(rack)
        cmds.rackTaken(robber, {})
    end
    quiet("no things named, things that do not lie there, no rack, no car: nothing")
    for _, o in ipairs({ { 11, nil }, { 2, 1 } }) do
        robber.dist, robber.z = o[1], o[2]
        take(robber, c, id, { thing(rack) })
    end
    robber.dist, robber.z = 2, nil
    quiet("11 tiles off, or a floor up: nothing")
    check(#F.sent == 0, "...and no answer to a request the client sends by itself")
    lies = thing(rack)
    cmds.rackTake(robber, { vid = vid, part = id, ids = { lies.id } })
    drop(lies)
    local heir = F.player("heir")
    function heir:getOnlineID() return robber:getOnlineID() end
    cmds.rackTaken(heir, {})
    cmds.rackTaken(robber, {})
    quiet("another player's second word (he has the id now): nothing, and the first is used up")
    local many = {}
    for i = 1, 21 do many[i] = thing(rack) end
    take(robber, c, id, many)
    rang("21 named at once: rings once")
    -- each second word speaks for its own first: one batch's end and the next one's start can come in crossed
    local function first(who, n, it) cmds.rackTake(who, { vid = vid, part = id, ids = { it.id }, n = n }) return it end
    local a = first(robber, 1, thing(rack))
    put(a, pocket[robber])
    local b = first(robber, 2, thing(rack))
    cmds.rackTaken(robber, { n = 1 })
    rang("the first batch's end comes in after the second's start: the first rings")
    put(b, pocket[robber])
    cmds.rackTaken(robber, { n = 2 })
    rang("...and the second one's own")
    a = first(robber, 3, thing(rack))
    put(a, trunk)
    for _, n in ipairs({ 4, 7, "3", 3.5 }) do cmds.rackTaken(robber, { n = n }) end
    cmds.rackTaken(robber, {})
    quiet("an end whose start never came: nothing, and not another batch's")
    cmds.rackTaken(robber, { n = 3 })
    rang("...whose own still counts")
    a = first(robber, 5, thing(rack))
    put(a, trunk) -- as the owner's transfer does
    cmds.rackTaken(robber, { n = 5, refused = true })
    quiet("refused, the owner was quicker and put it into the trunk: nothing")
    cmds.rackTaken(robber, { n = 5 })
    quiet("...over and done with")
    -- sentry switched while a thing is on its way
    local function switch(n, before, after, on)
        cmds.sentryDisarm(own, { vid = vid })
        if on then cmds.sentryArm(own, { vid = vid }) end
        local it = first(robber, n, thing(rack))
        for _, cmd in ipairs(before) do cmds[cmd](own, { vid = vid }) end
        put(it, pocket[robber])
        for _, cmd in ipairs(after) do cmds[cmd](own, { vid = vid }) end
        cmds.rackTaken(robber, { n = n })
        check(c.alarmTriggered == 0 and alerts() == 0, "sentry " .. (on and "on" or "off") .. " as he starts, "
            .. table.concat(before, ", ") .. " [it leaves the rack] " .. table.concat(after, ", ") .. ": nothing")
        reset()
    end
    switch(8, { "sentryArm" }, {}, false)
    switch(9, {}, { "sentryArm" }, false)
    switch(10, {}, { "sentryDisarm" }, true)
    switch(11, {}, { "sentryDisarm", "sentryArm" }, true)

    -- SP (client/RackTransfer.lua): the same two functions around vanilla's move
    local real, saved = require, ISInventoryTransferAction
    ISInventoryTransferAction = { transferItem = function(self, it)
        if it.box == self.srcContainer then put(it, self.destContainer) end
        return "vanilla"
    end }
    require = function() return true end
    dofile("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/client/MinidoracatTesla/RackTransfer.lua")
    require = real
    local onIt = box(nil, rack)
    for _, q in ipairs({ { robber, rack, pocket[robber], true, "a stranger takes" }, { own, rack, pocket[own], false, "the owner takes" },
        { robber, pocket[robber], rack, false, "a stranger puts in" }, { robber, rack, onIt, false, "into a bag on the same rack" },
        { robber, onIt, rack, false, "out of that bag onto the rack" }, { robber, onIt, pocket[robber], true, "out of that bag into the pocket" } }) do
        local it = thing(q[2])
        check(ISInventoryTransferAction.transferItem({ character = q[1], srcContainer = q[2], destContainer = q[3] }, it) == "vanilla" and it.box == q[3], "SP, " .. q[5] .. ": moved")
        if q[4] then rang("...rings") else quiet("...nothing") end
    end
    ISInventoryTransferAction.transferItem({ character = robber, srcContainer = rack, destContainer = pocket[robber] }, thing(trunk))
    quiet("SP: gone from the rack before his turn came (the other player of a split screen): nothing")
    ISInventoryTransferAction = saved

    -- VehicleManager: whoever may use the trunk may use the rack (CARGO); an unclaimed car's "yes" is nobody's leave
    local grant = { CARGO = true }
    MinidoracatVehicleManagerAPI = { canUse = function(p, _, code)
        if p == own then return true, "OWNER" end
        return p == shared and grant[code] == true, "MEMBER"
    end }
    take(shared, c, id, { thing(rack) })
    quiet("shared CARGO: quiet")
    grant = { TOW = true, REPAIR = true, SALVAGE = true }
    take(shared, c, id, { thing(rack) })
    check(F.lastSent("alert") and F.lastSent("alert").args.by == T.account(shared), "shared TOW, REPAIR, SALVAGE only...")
    rang("...rings")
    MinidoracatVehicleManagerAPI = { canUse = function() return true, "UNCLAIMED" end }
    take(robber, c, id, { thing(rack) })
    rang("VehicleManager, unclaimed car: a stranger rings")
    MinidoracatVehicleManagerAPI = nil

    -- a window broken with no event, not scanned yet: neither the owner's nor the stranger's haul swallows it
    c.parts.Windshield:setCondition(40)
    take(own, c, id, { thing(rack) })
    take(robber, c, id, { thing(rack) })
    check(c.alarmTriggered == 1, "windshield hit, not scanned: the haul rings for itself")
    F.fire("EveryOneMinute")
    check(c.alarmTriggered == 2 and F.lastSent("alert").args.part == "Windshield", "...and the next scan still finds the windshield")

    -- the server's own actions (ISEquipHeavyItem.lua:59-64 and the like)
    local function run(cls, name, a) return cls[name](setmetatable(a, { __index = cls })) end
    local bag = box(nil, rack) -- a bag on the rack
    for _, k in ipairs({ { ISEquipHeavyItem, "a generator into the hands" }, { ISGrabCorpseItem, "a corpse into the hands" },
        { ISItemSlotAddAction, "into a crafting station's slot" } }) do
        reset()
        run(k[1], "complete", { character = robber, item = thing(rack) })
        quiet(k[2] .. ": refused, it still lies there: nothing")
        run(k[1], "complete", { character = robber, item = thing(trunk), taken = drop })
        quiet(k[2] .. " out of the trunk: nothing")
        run(k[1], "complete", { character = own, item = thing(rack), taken = drop })
        quiet(k[2] .. " by the owner: nothing")
        check(run(k[1], "complete", { character = robber, item = thing(bag), taken = drop }) == true, k[2] .. ": vanilla's answer passed on")
        rang(k[2] .. " out of a bag on the rack, by a stranger: rings")
    end
    for _, k in ipairs({ { ISHandcraftAction, "performRecipe", "crafting" }, { ISCraftAction, "complete", "an old-style recipe" },
        { ISBuildIsoEntity, "create", "building" } }) do
        reset()
        local lists = F.list({ trunk, rack, bag })
        local logic = { getContainers = function() return lists end }
        local function act(who, used)
            local a = { character = who, containers = lists, used = used, taken = drop }
            if k[1] == ISBuildIsoEntity then a.containers, a.buildPanelLogic = nil, logic end
            if k[1] == ISHandcraftAction then a.containers, a.logic = F.list({}), logic end -- SP: the window's list, emptied since
            return run(k[1], k[2], a)
        end
        for _ = 1, 200 do thing(rack) end
        act(robber, { thing(trunk) })
        quiet(k[3] .. " beside an open rack, with things from the trunk: nothing")
        local sand = thing(rack)
        sand.uses = 2
        local function use(it) -- ItemUser.java:49-116: the last use leaves an empty one in its place
            it.uses = it.uses - 1
            if it.uses == 0 then thing(it.box); put(it, nil) end
        end
        local function act2(who) run(k[1], k[2], { character = who, containers = lists, buildPanelLogic = logic, used = { sand }, taken = use }) end
        act2(robber)
        check(sand.uses == 1 and sand.box == rack, "a sandbag used in part")
        quiet(k[3] .. " with a thing on the rack used in part, it still lies there: nothing")
        local many0 = #rack.list
        act2(robber)
        check(sand.box == nil and #rack.list == many0, "its last use: an empty one lies there instead")
        rang(k[3] .. " with the last of it: rings")
        run(k[1], k[2], { character = robber, containers = lists, buildPanelLogic = logic, used = { 1 }, taken = function() thing(rack) end })
        quiet(k[3] .. " that leaves a thing more on the rack: nothing")
        act(own, { thing(rack) })
        quiet(k[3] .. " with the rack's things, by the owner: nothing")
        act(robber, { thing(rack), thing(bag) })
        rang(k[3] .. " with two of the rack's things, by a stranger: rings once")
    end
    run(ISHandcraftAction, "performRecipe", { character = robber })
    quiet("crafting with no boxes: nothing")
    run(ISHandcraftAction, "performRecipe", { character = robber, containers = F.list({ rack }), used = { thing(rack) }, taken = drop })
    rang("crafting without a logic (a mod's own call): its boxes: rings")
    local other, rack2 = racked("TeslaArmor")
    run(ISHandcraftAction, "performRecipe", { character = robber, containers = F.list({ rack, rack2 }), used = { thing(rack), thing(rack2) }, taken = drop })
    check(c.alarmTriggered == 1 and other.alarmTriggered == 1 and alerts() == 2, "one recipe with things off two cars: each rings once")
    F.vehicles[other:getId()] = nil
    reset()
    md(c).sentry = nil
    run(ISEquipHeavyItem, "complete", { character = robber, item = thing(rack), taken = drop })
    take(robber, c, id, { thing(rack) })
    check(c.alarmTriggered == 0 and #F.sent == 0, "sentry off: a stranger takes: nothing")
    F.vehicles[vid] = nil
    F.online = armed0
end

-- ---- client: inbox pull goes out on the first OnTick, not inside OnGameStart (family pitfalls.md
-- "MP client 不可在 OnGameStart 直接送 sendClientCommand"; tesla-sentry-1023b lost the pull this way) ----
if H and H.stub and H.clientSent then
    H.stub("ISUI/ISPanel")
    ISPanel = ISPanel or { derive = function(self) return setmetatable({}, { __index = self }) end }
    UIFont = UIFont or { Medium = 1, Small = 0 }
    local me = F.player("owner")
    local oldGSP = getSpecificPlayer
    getSpecificPlayer = function() return me end
    require "MinidoracatTesla/ParkModesUI"
    local n0 = #H.clientSent
    H.fire("OnGameStart")
    check(#H.clientSent == n0, "client: OnGameStart itself sends nothing")
    H.fire("OnTick")
    check(#H.clientSent == n0 + 1 and H.clientSent[#H.clientSent].command == "inboxPull", "client: first OnTick sends inboxPull")
    H.fire("OnTick")
    check(#H.clientSent == n0 + 1, "client: pull hook removed itself after one send")
    local mate = F.player("mate", { num = 1 })
    for _, s in ipairs({ { false, 0, me, 0, "the first player (OnGameStart asks for him)" }, { true, 1, mate, 0, "in MP (no account of his own)" }, { false, 1, mate, 1, "in SP" } }) do
        local n = #H.clientSent
        local was = isClient
        isClient = function() return s[1] end
        H.fire("OnCreatePlayer", s[2], s[3])
        isClient = was
        check(#H.clientSent == n + s[4] and (s[4] == 0 or H.clientSent[n + 1].command == "inboxPull" and H.clientSent[n + 1].player == mate),
            "split screen, joining: " .. s[5] .. ": " .. s[4] .. " inboxPull")
    end
    -- the intruder line of a card: the account the server named (Inbox.entry `by`), or "unverified" for false
    local oldTM, oldTex = getTextManager, getTexture
    getTextManager = function() return { getFontHeight = function() return 18 end, MeasureStringX = function(_, _, s) return #s end } end
    getTexture = function() return nil end
    local named = T.ParkUI.card({ kind = "touch", what = "door", by = "thief" }).detail
    local anon = T.ParkUI.card({ kind = "touch", what = "door", by = false }).detail
    local nobody = T.ParkUI.card({ kind = "lowBattery", what = "sentry" }).detail
    check(named:find("Sentry_ByPlayer", 1, true) and anon:find("Sentry_ByUnverified", 1, true)
        and not anon:find("Sentry_ByPlayer", 1, true) and nobody == nil,
        "client card: the intruder's account, \"unverified\" when the server had none, no line without an intruder")
    local tow = T.ParkUI.card({ kind = "break", what = "tow", by = "thief" })
    local scanned = T.ParkUI.card({ kind = "break", what = "windowHit", part = "Windshield" })
    check(tow and tow.title:find("Sentry_BreakTow", 1, true) and scanned
        and not (scanned.detail or ""):find("Sentry_By", 1, true),
        "client card: tow has its title; a window found by the scan names nobody")
    local hitch = T.ParkUI.card({ kind = "touch", what = "hitch", by = "thief", car = "MinidoracatTesla_Semi" })
    check(hitch and hitch.title:find("Sentry_TouchHitch", 1, true) and hitch.detail:find("Sentry_ByPlayer", 1, true)
        and hitch.detail:find("Sentry_Flashed", 1, true), "client card: an unhitch has its title, the intruder and the flash")
    -- a trailer's part off an armed Semi: its own title; the part by vanilla's name, not the Semi's name for that id
    local tp = T.ParkUI.card({ kind = "break", what = "trailerPart", part = "TireRearLeft", by = "thief",
        car = "MinidoracatTesla_Semi" })
    local sp = T.ParkUI.card({ kind = "break", what = "part", part = "TireRearLeft", car = "MinidoracatTesla_Semi" })
    check(tp and tp.title:find("Sentry_BreakTrailerPart", 1, true) and tp.detail:find("IGUI_VehiclePartTireRearLeft", 1, true)
        and tp.detail:find("Sentry_ByPlayer", 1, true) and sp and sp.title:find("Sentry_BreakPart", 1, true),
        "client card: a trailer's part has its title, vanilla's part name and the intruder")
    local bcard = T.ParkUI.card({ kind = "break", what = "door", part = "DoorFrontRight", by = "thief",
        car = "MinidoracatTesla_ModelY" })
    check(bcard and bcard.title:find("Sentry_BreakDoor", 1, true),
        "client card: broken cabin door pulled open has Sentry_BreakDoor title")
    local rk = T.ParkUI.card({ kind = "break", what = "rack", part = "TeslaRoofRack", by = "thief", car = "MinidoracatTesla_Cybercab" })
    local bk = T.ParkUI.card({ kind = "break", what = "rack", part = "TeslaArmor", by = "thief", car = "MinidoracatTesla_ModelY" })
    local kit = T.ParkUI.card({ kind = "break", what = "part", part = "TeslaArmor", car = "MinidoracatTesla_ModelY" })
    check(rk and rk.title:find("Sentry_BreakRack", 1, true) and rk.detail:find("IGUI_VehiclePartTeslaRoofRack", 1, true)
        and rk.detail:find("Sentry_ByPlayer", 1, true) and bk.detail:find("Part_RoofBasket", 1, true)
        and kit.detail:find("IGUI_VehiclePartTeslaArmor", 1, true),
        "client card: off a rack has its title, the rack and the taker; the bull bar kit's box is the roof basket there only")
    getTextManager, getTexture = oldTM, oldTex
    getSpecificPlayer = oldGSP
end

do -- #8 broken lock door + sentry: canArm / arm warnBroken / break/door upgrade
    local bv = F.track(F.vehicle({ pct = 80 }))
    local d1 = { open = false, locked = true, broken = false }
    local d2 = { open = false, locked = false, broken = true }
    local function mkDoor(id, st)
        local obj = {
            isLocked = function() return st.locked end,
            setLocked = function(_, b) st.locked = b end,
            isLockBroken = function() return st.broken end,
            isOpen = function() return st.open end,
            setOpen = function(_, b) st.open = b end,
        }
        return { getId = function() return id end, getVehicle = function() return bv end,
            getDoor = function() return obj end, getInventoryItem = function() return {} end }
    end
    local p1, p2 = mkDoor("DoorFrontLeft", d1), mkDoor("DoorFrontRight", d2)
    local dt = { open = false, locked = false, broken = false }
    local trunk = mkDoor("TrunkDoor", dt)
    bv.parts.DoorFrontLeft, bv.parts.DoorFrontRight, bv.parts.TrunkDoor = p1, p2, trunk
    function bv:getMaxPassengers() return 2 end
    function bv:getPassengerDoor(seat) return seat == 0 and p1 or (seat == 1 and p2 or nil) end
    local own = F.player("bown", { keys = { [bv.keyId] = true } })
    local str = F.player("bstr")
    local savedOnline = F.online
    F.online = { own, str }

    d1.locked, d2.locked, d2.open = false, false, false
    local ok1, w1 = S.canArm(own, bv)
    check(not ok1 and w1 == "UNLOCKED", "sentry canArm: unbroken unlocked + broken closed -> UNLOCKED")

    d1.locked, d2.open = true, true
    local ok2, w2 = S.canArm(own, bv)
    check(not ok2 and w2 == "BROKEN_LOCK_OPEN", "sentry canArm: broken lock door standing open -> BROKEN_LOCK_OPEN")

    d2.open = false
    check(S.canArm(own, bv) == true, "sentry canArm: all unbroken locked + broken closed -> allowed")

    -- arm emits BROKEN_LOCK warning (uses T.Keys.warnBroken when loaded, spy in standalone)
    local warned
    local hadWarn = T.Keys and T.Keys.warnBroken
    if not hadWarn then
        T.Keys = T.Keys or {}
        T.Keys.warnBroken = function(pl, car)
            local _, brk = T.lockState(car)
            if brk then T.deny(pl, "BROKEN_LOCK", car:getId(), brk:getId()); warned = true end
        end
    end
    F.sent = {}
    cmds.sentryArm(own, { vid = bv:getId() })
    local den = F.lastSent("deny")
    check(md(bv).sentry ~= nil and den and den.args.reason == "BROKEN_LOCK" and den.args.part == "DoorFrontRight",
        "sentry arm with broken closed door: armed + BROKEN_LOCK DoorFrontRight warning")
    if not hadWarn then T.Keys.warnBroken = nil end

    -- stranger pulls locked unbroken door -> still touch (flash, no alarm)
    F.sent = {}
    local a0, f0 = bv.alarmTriggered, S.stats.flashes
    ISOpenVehicleDoor.complete({ vehicle = bv, character = str, part = p1 })
    check(bv.alarmTriggered == a0 and S.stats.flashes == f0 + 1 and F.lastSent("alert").args.kind == "touch",
        "sentry: locked door open fails -> stays touch flash")
    F.runTicks(100, 100)

    -- stranger opens unlocked trunk lid -> stays touch (not T.LIDS upgrade)
    F.sent = {}
    ISOpenVehicleDoor.complete({ vehicle = bv, character = str, part = trunk })
    check(bv.alarmTriggered == a0 and S.stats.flashes == f0 + 2 and F.lastSent("alert").args.kind == "touch",
        "sentry: unlocked trunk lid opened by stranger -> stays touch (not cabin door)")
    F.runTicks(100, 100)

    -- stranger pulls open the broken cabin door -> upgrades to break/door alarm
    F.sent = {}
    ISOpenVehicleDoor.complete({ vehicle = bv, character = str, part = p2 })
    local al = F.lastSent("alert")
    check(bv.alarmTriggered == a0 + 1 and al and al.args.kind == "break" and al.args.what == "door"
        and al.args.part == "DoorFrontRight" and md(bv).sentry ~= nil,
        "sentry: broken cabin door pulled open by stranger -> break/door alarm, sentry stays armed")

    -- F5: pulling an already-open broken door again -> no upgrade, no duplicate alert
    F.runTicks(100, 100)
    F.sent = {}
    local a1, f1 = bv.alarmTriggered, S.stats.flashes
    ISOpenVehicleDoor.complete({ vehicle = bv, character = str, part = p2 })
    check(bv.alarmTriggered == a1 and S.stats.flashes == f1 and #F.sent == 0,
        "F5 sentry: pulling already-open broken door again -> no upgrade, no duplicate alert")

    -- F5: action whose part belongs to another car -> zero events
    local otherCar = F.vehicle({ pct = 80 })
    local foreignOpen = false
    local foreignPart = {
        getId = function() return "DoorFrontRight" end,
        getVehicle = function() return otherCar end,
        getDoor = function() return {
            isLocked = function() return false end, setLocked = function() end,
            isLockBroken = function() return true end,
            isOpen = function() return foreignOpen end,
            setOpen = function(_, b) foreignOpen = b end,
        } end,
    }
    ISOpenVehicleDoor.complete({ vehicle = bv, character = str, part = foreignPart })
    check(bv.alarmTriggered == a1 and S.stats.flashes == f1 and #F.sent == 0,
        "F5 sentry: part:getVehicle() ~= a.vehicle -> zero events")

    -- legit owner pulls open the broken cabin door -> disarms sentry cleanly, no alarm
    d2.open = false
    ISOpenVehicleDoor.complete({ vehicle = bv, character = own, part = p2 })
    check(bv.alarmTriggered == a0 + 1 and md(bv).sentry == nil,
        "sentry: broken cabin door pulled open by legit owner -> disarms, no alarm")

    F.online = savedOnline
    F.vehicles[bv.id] = nil
end

do -- Commit 8: sentryArm / sentryDisarm short truncation id + cross-floor TOO_FAR
    local realById = getVehicleById
    local hv = F.track(F.vehicle({ pct = 80 }))
    local ho = F.player("howner", { keys = { [hv.keyId] = true } })
    local savedOnline = F.online
    F.online = { ho }
    getVehicleById = function(id)
        if type(id) == "number" then return realById(id % 65536) end
    end
    F.sent = {}
    cmds.sentryArm(ho, { vid = 65536 + hv:getId() })
    check(md(hv).sentry == nil and #F.sent == 0, "sentryArm ignores 65536 + id (short truncation)")
    ho.z = 1
    F.sent = {}
    cmds.sentryArm(ho, { vid = hv:getId() })
    check(md(hv).sentry == nil and F.lastSent("deny").args.reason == "TOO_FAR",
        "sentryArm: upstairs (z=1 vs z=0) -> TOO_FAR")
    ho.z = 0
    cmds.sentryArm(ho, { vid = hv:getId() })
    check(md(hv).sentry ~= nil, "sentryArm: same floor arms")
    ho.z = 1
    F.sent = {}
    cmds.sentryDisarm(ho, { vid = hv:getId() })
    check(md(hv).sentry ~= nil and F.lastSent("deny").args.reason == "TOO_FAR",
        "sentryDisarm: upstairs -> TOO_FAR")
    ho.z = 0
    F.vehicles[hv.id] = nil
    F.online = savedOnline
    getVehicleById = realById
end

do -- Commit 9 rulings (i), (ii), (iii): VM shared touch quiet + UI query=true / no admin audit + no outside CampOn
    local sv = F.track(F.vehicle({ pct = 80 }))
    local sOwn = F.player("sown", { keys = { [sv.keyId] = true } })
    local sCargo = F.player("scargo")
    local sSalvage = F.player("ssalv")
    local savedOnline = F.online
    F.online = { sOwn, sCargo, sSalvage, thief }
    sv.locked = true
    cmds.sentryArm(sOwn, { vid = sv:getId() })
    check(md(sv).sentry ~= nil, "ruling (i): sentry armed")

    local asked, grants = {}, { CARGO = true, REPAIR = true, TOW = true }
    MinidoracatVehicleManagerAPI = { canUse = function(p, _, code, ctx)
        asked[#asked + 1] = { who = p, code = code, query = ctx and ctx.query }
        if p == sOwn then return true, "OWNER" end
        if p == sCargo and grants[code] then return true, "MEMBER" end
        if p == sSalvage and code == "SALVAGE" then return true, "MEMBER" end
        return false, "NOT_AUTHORIZED"
    end }

    F.sent = {}
    local fl0 = S.stats.flashes
    S.onTouch(sv, sCargo, "door", "TrunkDoor", false)
    check(S.stats.flashes == fl0 and #F.sent == 0 and md(sv).sentry ~= nil,
        "ruling (i): VM CARGO share opening TrunkDoor -> no flash, no alert, sentry stays armed")
    S.onTouch(sv, sCargo, "unlock", "TrunkDoor")
    check(S.stats.flashes == fl0 and #F.sent == 0 and md(sv).sentry ~= nil,
        "ruling (i) M21: VM CARGO share unlocking TrunkDoor -> no flash, no alert, sentry stays armed")
    S.onTouch(sv, sCargo, "door", "EngineDoor", false)
    check(S.stats.flashes == fl0 and #F.sent == 0 and md(sv).sentry ~= nil,
        "ruling (i): VM REPAIR share opening EngineDoor -> no flash, no alert, sentry stays armed")

    -- Path without VM outer ActionGuards: in real MP/SP with VM installed, VM blocks cabin door touches before sentry sees them (sentry-camp.md:28)
    S.onTouch(sv, sCargo, "door", "DoorFrontLeft", false)
    check(S.stats.flashes == fl0 + 1 and F.lastSent("alert") and F.lastSent("alert").args.part == "DoorFrontLeft"
        and md(sv).sentry ~= nil,
        "ruling (i): without VM outer guard, CARGO/REPAIR share touching cabin DoorFrontLeft -> still flashes & alerts")
    F.runTicks(100, 100)

    -- Stranger touching TrunkDoor when VM grants nothing -> flashes
    F.sent = {}
    fl0 = S.stats.flashes
    S.onTouch(sv, thief, "door", "TrunkDoor", false)
    check(S.stats.flashes == fl0 + 1 and F.lastSent("alert") ~= nil,
        "ruling (i): VM stranger touching TrunkDoor -> flashes & alerts")
    F.runTicks(100, 100)

    -- TOW share unhitching trailer -> quiet, sentry armed, and does not eat cooldown before a stranger unhooks
    local trailer = F.track(F.vehicle({ pct = 80 }))
    local function hook(a, b) a.towing, b.towedBy = b, a end
    local function unhook(a) local b = a.towing; a.towing = nil; if b then b.towedBy = nil end end
    local before0 = S.beforeVehicleCommand
    S.beforeVehicleCommand = function(...)
        before0(...)
        if F.vanillaTow then local f = F.vanillaTow; F.vanillaTow = nil; f() end
    end
    hook(sv, trailer)
    F.sent = {}
    fl0 = S.stats.flashes
    F.vanillaTow = function() unhook(sv) end
    F.fire("OnClientCommand", "vehicle", "detachTrailer", sCargo, { vehicle = sv:getId() })
    check(S.stats.flashes == fl0 and #F.sent == 0 and md(sv).sentry ~= nil,
        "ruling (i): VM TOW share unhitching -> no flash, no alert, sentry stays armed")
    hook(sv, trailer)
    F.vanillaTow = function() unhook(sv) end
    F.fire("OnClientCommand", "vehicle", "detachTrailer", thief, { vehicle = sv:getId() })
    check(S.stats.flashes == fl0 + 1 and F.lastSent("alert") and F.lastSent("alert").args.what == "hitch",
        "ruling (i): stranger unhitching immediately after TOW sharer -> still flashes & alerts")
    F.runTicks(100, 100)

    -- F3: TOW share attaching trailer -> quiet, sentry stays armed, no cooldown eaten before stranger hitch
    unhook(sv)
    F.sent = {}
    local ta0 = sv.alarmTriggered
    F.vanillaTow = function() hook(sv, trailer) end
    F.fire("OnClientCommand", "vehicle", "attachTrailer", sCargo, { vehicleA = sv:getId(), vehicleB = trailer:getId() })
    check(sv.alarmTriggered == ta0 and #F.sent == 0 and md(sv).sentry ~= nil,
        "F3 ruling (i): VM TOW share attaching trailer -> no alarm, no alert, sentry stays armed")
    unhook(sv)
    F.vanillaTow = function() hook(sv, trailer) end
    F.fire("OnClientCommand", "vehicle", "attachTrailer", thief, { vehicleA = sv:getId(), vehicleB = trailer:getId() })
    check(sv.alarmTriggered == ta0 + 1 and F.lastSent("alert") and F.lastSent("alert").args.what == "tow",
        "F3 ruling (i): stranger attaching trailer immediately after TOW sharer -> alarm & tow alert")
    unhook(sv)
    S.beforeVehicleCommand = before0

    -- F4: SALVAGE share uninstalling part -> quiet, sentry stays armed; stranger uninstall -> alarm & part alert
    F.sent = {}
    local ua0 = sv.alarmTriggered
    ISUninstallVehiclePart.complete({ vehicle = sv, character = sSalvage, part = sv.parts.Battery })
    check(sv.alarmTriggered == ua0 and #F.sent == 0 and md(sv).sentry ~= nil,
        "F4 ruling (i): VM SALVAGE share uninstalling part -> no alarm, no alert, sentry stays armed")
    ISUninstallVehiclePart.complete({ vehicle = sv, character = thief, part = sv.parts.Battery })
    check(sv.alarmTriggered == ua0 + 1 and F.lastSent("alert") and F.lastSent("alert").args.kind == "break"
        and F.lastSent("alert").args.what == "part",
        "F4 ruling (i): stranger uninstalling part -> break/part alarm & alert")

    -- G3: SALVAGE share failed glass uninstall drops condition (100 -> 85): deduct only that drop from s.win[id], no scan alarm; subsequent real hit (85 -> 60) still rings
    F.sent = {}
    local ga0 = sv.alarmTriggered
    ISUninstallVehiclePart.complete({ vehicle = sv, character = sSalvage, part = sv.parts.Windshield,
        onComplete = function(self) self.part.cond = self.part.cond - 15 end })
    S.scan()
    check(sv.alarmTriggered == ga0 and #F.sent == 0 and md(sv).sentry.win.Windshield == 85,
        "G3 SALVAGE sharer failed glass uninstall (100 -> 85): next S.scan does not ring")
    sv.parts.Windshield.cond = 60
    S.scan()
    check(sv.alarmTriggered == ga0 + 1 and F.lastSent("alert") and F.lastSent("alert").args.what == "windowHit"
        and F.lastSent("alert").args.part == "Windshield",
        "G3 real hit after failed uninstall (85 -> 60): S.scan rings windowHit")
    sv.parts.Windshield.cond = 100
    S.markWindows(sv)

    -- UNCLAIMED and no-VM -> strangers still flash
    MinidoracatVehicleManagerAPI = { canUse = function(_, _, _, ctx)
        asked[#asked + 1] = { query = ctx and ctx.query }
        return true, "UNCLAIMED"
    end }
    F.sent = {}
    fl0 = S.stats.flashes
    S.onTouch(sv, thief, "door", "TrunkDoor", false)
    check(S.stats.flashes == fl0 + 1, "ruling (i): VM UNCLAIMED stranger on TrunkDoor -> still flashes")
    F.runTicks(100, 100)

    MinidoracatVehicleManagerAPI = nil
    F.sent = {}
    fl0 = S.stats.flashes
    S.onTouch(sv, thief, "door", "TrunkDoor", false)
    check(S.stats.flashes == fl0 + 1, "ruling (i): no VM stranger on TrunkDoor -> still flashes")
    F.runTicks(100, 100)

    -- Verify every vmSharedTouch VM call used query = true
    local allQ = #asked > 0
    for _, a in ipairs(asked) do if a.query ~= true then allQ = false end end
    check(allQ, "ruling (i): vmSharedTouch checks VM with query = true")

    -- (ii) & (iii) ParkModesUI.fillMenu pre-checks use query=true, trigger no ADMIN_BYPASS audit, and omit CampOn
    if T.ParkUI and T.ParkUI.fillMenu then
        local nonQueryCalls, queryCalls = 0, 0
        local adm = F.player("adminP")
        MinidoracatVehicleManagerAPI = { canUse = function(_, _, _, ctx)
            if ctx and ctx.query == true then queryCalls = queryCalls + 1
            else nonQueryCalls = nonQueryCalls + 1 end
            return true, "ADMIN"
        end }
        local opts = {}
        local fakeCtx = {
            addOption = function(_, label) local o = { label = label }; opts[#opts + 1] = o; return o end,
            getNew = function() return { addOption = function() return {} end, setOptionChecked = function() end } end,
            addSubMenu = function() end,
        }
        local oldPick = IsoObjectPicker
        local oldTooltip = ISWorldObjectContextMenu
        local oldMX, oldMY, oldGSP = getMouseXScaled, getMouseYScaled, getSpecificPlayer
        local oldGT, oldTFridge = getText, T.Fridge
        IsoObjectPicker = { Instance = { PickVehicle = function() return sv end } }
        ISWorldObjectContextMenu = { addToolTip = function() return {} end }
        getMouseXScaled, getMouseYScaled = function() return 0 end, function() return 0 end
        getSpecificPlayer = function() return adm end
        getText = function(k) return k end
        T.Fridge = nil
        T.ParkUI.fillMenu(0, fakeCtx, {}, false)
        check(queryCalls > 0 and nonQueryCalls == 0,
            "ruling (ii): ParkModesUI.fillMenu queries VM with query=true and zero ADMIN audit calls")
        local hasCamp = false
        for _, o in ipairs(opts) do if o.label == "ContextMenu_MinidoracatTesla_CampOn" then hasCamp = true end end
        check(not hasCamp and #opts == 1 and opts[1].label == "ContextMenu_MinidoracatTesla_SentryOff",
            "ruling (iii): ParkModesUI.fillMenu outside omits CampOn row (SentryOff only)")

        -- Verify each shared helper pre-check asks its exact permission with query=true (and 0 non-query calls)
        local calls = {}
        MinidoracatVehicleManagerAPI = { canUse = function(_, _, perm, ctx)
            calls[#calls + 1] = { perm = perm, query = ctx and ctx.query }
            return true, "ADMIN"
        end }
        md(sv).sentry = nil
        adm.vehicle = nil
        T.Sentry.canArm(adm, sv, false, true)
        check(#calls == 1 and calls[1].perm == "PASSENGER" and calls[1].query == true,
            "ruling (ii): Sentry.canArm pre-check asks PASSENGER with query=true (1 call)")
        calls = {}
        md(sv).sentry = { by = "sown", at = F.hours }
        T.Sentry.canDisarm(adm, sv, false, true)
        check(#calls == 1 and calls[1].perm == "PASSENGER" and calls[1].query == true,
            "ruling (ii): Sentry.canDisarm pre-check asks PASSENGER with query=true (1 call)")
        calls = {}
        adm.vehicle = sv
        md(sv).camp = nil
        T.Camp.canEnable(adm, sv, true)
        check(#calls == 1 and calls[1].perm == "PASSENGER" and calls[1].query == true,
            "ruling (ii): Camp.canEnable pre-check (seated, camp off) asks PASSENGER with query=true (1 call)")
        calls = {}
        adm.vehicle = nil
        md(sv).camp = { by = "sown", at = F.hours }
        T.Camp.canDisable(adm, sv, true)
        check(#calls == 1 and calls[1].perm == "PASSENGER" and calls[1].query == true,
            "ruling (ii): Camp.canDisable pre-check (outside, camp on) asks PASSENGER with query=true (1 call)")
        calls = {}
        adm.vehicle = sv
        local disIn = T.Camp.canDisable(adm, sv, true)
        check(disIn == true and #calls == 0,
            "ruling (ii): Camp.canDisable while seated returns true without asking VM")
        calls = {}
        adm.vehicle = nil
        md(sv).camp = nil
        T.mayUseCable(adm, sv, true)
        check(#calls == 1 and calls[1].perm == "FUEL" and calls[1].query == true,
            "ruling (ii): mayUseCable pre-check asks FUEL with query=true (1 call)")
        calls = {}
        T.mayUseCable(adm, sv)
        check(#calls == 1 and calls[1].perm == "FUEL" and calls[1].query == nil,
            "ruling (ii): server mayUseCable without query asks FUEL with query=nil (1 call)")

        IsoObjectPicker, ISWorldObjectContextMenu = oldPick, oldTooltip
        getMouseXScaled, getMouseYScaled, getSpecificPlayer = oldMX, oldMY, oldGSP
        getText, T.Fridge = oldGT, oldTFridge
    end

    MinidoracatVehicleManagerAPI = nil
    F.vehicles[sv.id], F.vehicles[trailer.id] = nil, nil
    F.online = savedOnline
end

F.done()
