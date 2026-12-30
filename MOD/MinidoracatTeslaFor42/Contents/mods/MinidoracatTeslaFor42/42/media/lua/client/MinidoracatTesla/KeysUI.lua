-- Key card and phone key, client side (rules: shared/MinidoracatTesla/Keys.lua; writes: server KeyActions.lua).
--   * Right-click a Tesla outside with its card on you: "Tap key card: unlock/lock" (walk to the driver door, tap).
--   * Right-click a phone: "Tesla >" (UI.phoneMenu) with the app, "Summon to Me", "Set as phone key" while seated with
--     the card (a phone key in another Tesla: "Add this car") and "Remove from phone >", which lists its cars.
--   * Getting a Tesla CarKey (transfer, grab, a CarKey showing up on you however it came, getting in or out, its key
--     back from the ignition, login) asks the server to swap it for a key card, seated too; a start waits for that swap
--     (UI.swapPending). Admin Get Key: the server.
--   * Key card, phone and phone key names: built here in the player's language, local only (UI.nameOf).
--   * Getting out with a phone key starts a 2 Hz distance check that ends once the car locks or you get back in;
--     players without one never run it. Pulling a locked door's handle with the key on you is vanilla already
--     (ISVehicleMenu.onOpenDoor queues unlock + open; canUnlockDoor accepts any Key with the keyId, BaseVehicle.java:1274).
--   * A phone key vanilla moved into the ignition comes back to its driver once the start has ended (HUD.lua readFast)
--     and before the driver leaves the seat (ISExitVehicle / ISSwitchVehicleSeat waitToStart); the card stays there.
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Keys"
require "MinidoracatTesla/Confirm"
require "MinidoracatTesla/EnterDoor" -- its door wait on ISExitVehicle is wrapped below: this file's wait comes first
require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISTimedActionQueue"
require "TimedActions/ISInventoryTransferAction"
require "TimedActions/ISGrabItemAction"
require "Vehicles/TimedActions/ISExitVehicle"
require "Vehicles/TimedActions/ISStartVehicleEngine"
require "Vehicles/TimedActions/ISSwitchVehicleSeat"
require "ISUI/ISInventoryPane"

local T = MinidoracatTesla
local K = T.Keys
T.ClientCommands = T.ClientCommands or {}
local UI = {}
T.KeysUI = UI
UI.stats = { sweeps = 0, watchAdds = 0, watchRemoves = 0, chirps = 0, chirpStops = 0, names = 0 }

local function denyText(why) return getText("IGUI_MinidoracatTesla_Deny_" .. tostring(why)) end
-- world: an entry of the world menu; else the inventory menu's. Each menu takes back only its own pool's tooltips.
local function tip(option, text, ...)
    local blocked, world = ...
    local tt = (world and ISWorldObjectContextMenu or ISInventoryPaneContextMenu).addToolTip()
    tt.description = text
    option.toolTip = tt
    if blocked then option.notAvailable = true end
end

-- ------------------------------------------------------------------ CarKey -> key card
-- Ask once per CarKey item (force: any CarKey, asked or not); the server knows which keyIds are Tesla keys and swaps
-- what is in the inventory, seated too, never the ignition's key (KeyActions.lua K.sweep).
local asked, sentAt, startAt = {}, nil, {} -- startAt: by player number (split screen)
-- Driving, a start just went out: its Starting state may still move this car's key into the ignition, and a swap
-- meanwhile leaves the client a ghost card (K.sweep). Until when to wait before asking; nil: ask now.
local function startSettles(player)
    local v = player and player:getVehicle()
    local at = v and v:getDriver() == player and startAt[player:getPlayerNum()]
    if at and getTimestampMs() - at < K.START_MS then return at + K.START_MS end
end
function UI.checkKeys(player, ...)
    local force = ...
    if not player then return end
    local inv = player:getInventory()
    if not inv:containsTypeRecurse("Base.CarKey") then return end
    if startSettles(player) then return UI.checkSoon(player, force) end
    local list, fresh = T.ownItems(player, "Base.CarKey"), force
    if list:size() == 0 then return end -- only in a capsule's cargo: K.sweep leaves it
    for i = 0, list:size() - 1 do
        local id = list:get(i):getID()
        if not asked[id] then asked[id], fresh = true, true end
    end
    if fresh then
        UI.stats.sweeps = UI.stats.sweeps + 1
        sentAt = getTimestampMs()
        T.request(player, "keySweep")
    end
end

-- A start waits while a sweep sent in the last SWAP_WAIT_MS may still swap this Tesla's CarKey: the start would put
-- the client's old CarKey into the ignition and the server, swapped first, takes out the card instead (K.sweep).
-- Done once the swap has removed the CarKey here; no swap in time (dropped, a slow server): the start goes.
-- ponytail: a swap later than SWAP_WAIT_MS still loses to the start; the server then removes the card left here
-- (KeyActions.lua ghost guard) and the CarKey swaps once it is back from the ignition.
function UI.swapPending(player, vehicle)
    if not sentAt or getTimestampMs() - sentAt >= K.SWAP_WAIT_MS or not T.isTesla(vehicle) then return false end
    local kid, list = vehicle:getKeyId(), T.ownItems(player, "Base.CarKey")
    for i = 0, list:size() - 1 do
        if list:get(i):getKeyId() == kid then return true end
    end
    return false
end
local startWait = ISStartVehicleEngine.waitToStart
function ISStartVehicleEngine:waitToStart()
    local v = self.character:getVehicle()
    if v and UI.swapPending(self.character, v) then return true end
    startAt[self.character:getPlayerNum()] = getTimestampMs()
    return startWait(self)
end

-- Ask a second later, through a one-shot tick: in MP a grab's perform runs on the server's Done (ItemTransactionPacket,
-- ISGrabItemAction.lua:34-35), before the grabbed item reaches the inventory (tesla-keygrab-1029-diag4..6: no CarKey at
-- perform, there a second later). A CarKey later still (a busy client: 3.3 s in, tesla-recal-1029-m3 keys-mp-m3) or
-- with no client action at all (/additem, other mods) is asked about when it shows up (the list refresh wrapper and
-- EveryOneMinute below).
local laterP, laterAt, laterForce
local function laterTick()
    if getTimestampMs() < laterAt then return end
    local settles = startSettles(laterP) -- wait here: no Remove / Add of this hook inside its own dispatch
    if settles then laterAt = settles; return end
    Events.OnTick.Remove(laterTick)
    local force = laterForce
    laterAt, laterForce = nil, nil
    UI.checkKeys(laterP, force)
end
function UI.checkSoon(player, ...)
    local force = ...
    if not laterAt then Events.OnTick.Add(laterTick) end
    laterP, laterAt, laterForce = player, getTimestampMs() + 1000, laterForce or force
end

local function after(cls, name, fn)
    local orig = cls and cls[name]
    if not orig then return T.log("keys: missing " .. name) end
    cls[name] = function(self, ...)
        local r = orig(self, ...)
        fn(self)
        return r
    end
end
after(ISInventoryTransferAction, "perform", function(a)
    if a.destContainer and a.destContainer:isInCharacterInventory(a.character) then UI.checkSoon(a.character) end
end)
after(ISGrabItemAction, "perform", function(a) UI.checkSoon(a.character) end)
-- force: a CarKey asked outside may have been dropped (rate limit); ISEnterVehicle:perform, and in MP the engine too
Events.OnEnterVehicle.Add(function(p) UI.checkSoon(p, true) end)

-- First tick after login (not OnGameStart itself: ParkModesUI.lua pullInbox), forced: the inventory window's first list
-- refresh (OnCreatePlayer, GameLoadingState.java:428-429) already asked about every CarKey here, before
-- GameClient.ingame, so that keySweep went to the local SinglePlayerClient, never the server (LuaManager.java:8940-8947).
local function loginCheck()
    Events.OnTick.Remove(loginCheck)
    UI.checkKeys(getSpecificPlayer(0), true)
end
Events.OnGameStart.Add(function() Events.OnTick.Add(loginCheck) end)

-- ------------------------------------------------------------------ item names in the player's language
-- The server leaves the key card, the phone and the phone key unnamed (KeyActions.lua replace), so the client builds
-- them from its own scripts, in its own language; the car comes from the item's teslaCars (K.PAIRED_CARS). Items from
-- before carry a name fixed in the server's language (saved and sent as it is, InventoryItem.java:1711-1714): the car
-- model is read back from it (every language's IGUI_VehicleName has the model's name: "Model Y", "Model Y L", "Model 3",
-- "Cybertruck", ...). A name the player gave (vanilla rename: setCustomName) stays. setName here is local only, never
-- synced: what the server sends is named again at the next list refresh.
local NAMED = { K.CARD, K.PHONE, K.PHONE_KEY }
-- in order: a name that holds another ("Model Y L" holds "Model Y", "Roadster Rocket" holds "Roadster") comes first.
-- "Cybercab" and "Cybertruck" share only "Cyber": either order (a later "Cybercab ..." name must go before "Cybercab")
local MODELS = { { "Model Y L", "MinidoracatTesla_ModelYL" }, { "ModelYL", "MinidoracatTesla_ModelYL" },
    { "Model Y", "MinidoracatTesla_ModelY" }, { "ModelY", "MinidoracatTesla_ModelY" },
    { "Model 3", "MinidoracatTesla_Model3" }, { "Model3", "MinidoracatTesla_Model3" },
    { "Cybertruck", "MinidoracatTesla_Cybertruck" },
    { "Model S", "MinidoracatTesla_ModelS" }, { "ModelS", "MinidoracatTesla_ModelS" },
    { "Model X", "MinidoracatTesla_ModelX" }, { "ModelX", "MinidoracatTesla_ModelX" },
    { "Roadster Rocket", "MinidoracatTesla_Roadster2" }, { "Roadster2", "MinidoracatTesla_Roadster2" },
    { "Roadster", "MinidoracatTesla_Roadster" }, { "Cybercab", "MinidoracatTesla_Cybercab" } }
local function carText(car) return type(car) == "string" and getTextOrNull("IGUI_VehicleName" .. car) or nil end
local function modelIn(name)
    for _, m in ipairs(MODELS) do
        if name:find(m[1], 1, true) then return m[2] end
    end
end
-- "Key Card - Tesla Model Y", "Phone Key - 2 Teslas", "Smartphone" in this client's language
function UI.nameOf(item)
    local ft = item:getFullType()
    local name = getItemName(ft) -- LuaManager.java:8745-8763: the script's DisplayName in this client's language
    if ft == K.PHONE then return name end
    local n = ft == K.PHONE_KEY and #K.pairedIds(item) or 1
    if n > 1 then return name .. " - " .. getText("IGUI_MinidoracatTesla_PhoneCars", tostring(n)) end
    local cars = item:hasModData() and item:getModData()[K.PAIRED_CARS]
    local car = carText(type(cars) == "table" and cars[1]) or carText(modelIn(item:getDisplayName() or ""))
    return car and name .. " - " .. car or name
end
-- every key card, phone and phone key in container c, bags inside too
function UI.nameAll(c)
    if not c then return end
    for _, ft in ipairs(NAMED) do
        local list = c:getAllTypeRecurse(ft)
        for i = 0, list:size() - 1 do
            local it = list:get(i)
            if not it:isCustomName() then
                local name = UI.nameOf(it)
                if name ~= it:getDisplayName() then it:setName(name); UI.stats.names = UI.stats.names + 1 end
            end
        end
    end
end
-- No event fires when an item packet adds to a container on the client (AddInventoryItemToContainerPacket.processClient
-- only sets drawDirty). Each inventory or loot list refresh (a container picked, the container list rebuilt, drawDirty:
-- ISInventoryPage.lua:1125,1891, ISInventoryPane.lua:2211) names what it is about to list, and on the player's own
-- window asks about a CarKey that has just shown up.
local refresh = ISInventoryPane.refreshContainer
function ISInventoryPane:refreshContainer(...)
    UI.nameAll(self.inventory)
    if self.parent and self.parent.onCharacter then UI.checkKeys(getSpecificPlayer(self.player)) end
    return refresh(self, ...)
end
-- no list is drawn with the inventory window closed: a CarKey that came meanwhile is asked about within a game minute
Events.EveryOneMinute.Add(function()
    for pn = 0, 3 do UI.checkKeys(getSpecificPlayer(pn)) end
end)

-- ------------------------------------------------------------------ walk-away lock
-- Asks again every WATCH_MS until the car shows locked, at most LOCK_TRIES times: the server may still place the
-- player a few steps back (tesla-keys-1026m: a jump of 9 tiles reached the server after the first request).
local watching = {} -- { p, vid, at, tries }
local function watchTick()
    local now = getTimestampMs()
    for i = #watching, 1, -1 do
        local w = watching[i]
        if now >= w.at then
            w.at = now + K.WATCH_MS
            local v = getVehicleById(w.vid)
            if not v or w.p:getVehicle() or w.p:isDead() or T.lockState(v) or w.tries >= K.LOCK_TRIES then
                table.remove(watching, i)
            elseif w.p:DistTo(v) >= K.LOCK_DIST then
                w.tries = w.tries + 1
                T.request(w.p, "autoLock", { vid = w.vid })
            end
        end
    end
    if #watching == 0 then
        Events.OnTick.Remove(watchTick)
        UI.stats.watchRemoves = UI.stats.watchRemoves + 1
    end
end

function UI.watch(player, vehicle)
    for _, w in ipairs(watching) do
        if w.p == player then w.vid, w.at, w.tries = vehicle:getId(), 0, 0; return end
    end
    watching[#watching + 1] = { p = player, vid = vehicle:getId(), at = 0, tries = 0 }
    if #watching == 1 then
        Events.OnTick.Add(watchTick)
        UI.stats.watchAdds = UI.stats.watchAdds + 1
    end
end
function UI.watchCount() return #watching end

-- the server said why it will not lock: show it, stop asking (watchTick removes the hook on its next pass)
T.ClientCommands.autoLockSkip = function(args)
    if not args.reason then return end
    for _, w in ipairs(watching) do
        if w.vid == args.vid then w.tries = K.LOCK_TRIES end
    end
    local p = getSpecificPlayer(0)
    if p then HaloTextHelper.addBadText(p, getText("IGUI_MinidoracatTesla_Deny_" .. tostring(args.reason))) end
end

-- the car is gone from getVehicle() once perform has run, so read it first
local exitPerform = ISExitVehicle.perform
function ISExitVehicle:perform(...)
    local p, v = self.character, self.character:getVehicle()
    local r = exitPerform(self, ...)
    if v and T.isTesla(v) then
        -- a CarKey asked while seated may have been refused (rate limit) or not swapped yet: ask again for any
        if p:getInventory():containsTypeRecurse("Base.CarKey") then UI.checkSoon(p, true) end
        if K.phoneKey(p, v) then UI.watch(p, v) end
    end
    return r
end

-- ------------------------------------------------------------------ the phone key never stays in the ignition
-- A phone key loose or on a key ring is a vanilla key: a start moves it into the ignition (BaseVehicle.java:7525,7544 ->
-- setKeysInIgnition :8690-8724) and only a shut-off by a seated driver brings it back (:7597, off with the "leave key in
-- ignition" option). This HUD shows no ignition, so a driver who got out with the motor on lost the phone to the car
-- (Discord 2026-11-19). Here the driver's client takes it back with vanilla's own call (local move + the
-- removeKeyFromIgnition command, SP: local only) once the start has ended (HUD.lua readFast) and before leaving the
-- driver seat; the motor keeps running, as with the phone in a bag (Keys.lua K.bagKeyStarts). Never during a start:
-- StartingSuccess would put it back (:7544). The key card stays on the console reader.
-- Not on a hotwired car: vanilla neither puts nor takes a key there (:8695), so there is nothing to wait for or to
-- stop a driver over; a phone an older build left in that ignition stays until the hotwire is undone.
local function phoneIn(vehicle)
    if vehicle:isHotwired() then return false end
    local key = vehicle:getCurrentKey()
    return key ~= nil and key:getFullType() == K.PHONE_KEY
end
function UI.phoneBack(vehicle)
    if phoneIn(vehicle) then vehicle:setKeysInIgnition(false) end
end

-- Getting out or changing seat as the driver: waits while a start still holds the phone key, then takes it back.
-- Always a boolean: nil would keep the action from ever starting (LuaTimedActionNew.java:84-89). At most
-- LEAVE_WAIT_MS per action (a clock set back counts as over): an engine state stuck in a start must not keep the
-- driver seated. Before the door wait (EnterDoor.lua), not after: the removeKeyFromIgnition command and the exit /
-- seat packet are not ordered against each other, and a command that lands after the seat change is refused
-- (VehicleCommands.lua:186-192).
-- shortcut: that command resent until it lands after the seat packet leaves the phone in the car on the server and a
-- phone only this client sees (gone at the next login); back with the next start, or after a login when a driver
-- next leaves the seat. Have the server hand it back on leaving if reported.
local LEAVE_WAIT_MS = 5000
local function leavingSeat(action)
    local p = action.character
    local v = p:getVehicle()
    if not v or v:getDriver() ~= p or not T.isTesla(v) then return false end
    local held
    if v:isEngineStarted() then
        held = phoneIn(v)
    else
        -- a start asked a moment ago does not show as Starting yet (SP: the next tick, phoneign-1121e-ring quickSwitch;
        -- MP: a round trip) and would move the key after this action went. Only the key vanilla would take
        -- (haveThisKeyId: loose or on a key ring, not a phone in a bag), and only where it takes one (:8695-8696)
        local key = startSettles(p) and not v:isEngineRunning() and not v:isHotwired() and not v:isKeysInIgnition()
            and p:getInventory():haveThisKeyId(v:getKeyId())
        held = key and key:getFullType() == K.PHONE_KEY
    end
    local now = getTimestampMs()
    action.mtLeaveAt = action.mtLeaveAt or now
    local waited = now - action.mtLeaveAt
    if held and waited >= 0 and waited < LEAVE_WAIT_MS then return true end
    UI.phoneBack(v)
    return false
end
for _, cls in ipairs({ ISExitVehicle, ISSwitchVehicleSeat }) do
    local wait = cls.waitToStart -- ISExitVehicle: EnterDoor.lua's door wait; ISSwitchVehicleSeat: ISBaseTimedAction's
    cls.waitToStart = function(self)
        local waits = leavingSeat(self) or wait(self)
        self.mtLeft = not waits
        return waits
    end
    -- The phone key reached the ignition after the action went (a pedal start in MP sets no startAt,
    -- CarController.java:329-331; a Starting later than K.START_MS; a retry after LEAVE_WAIT_MS): the action stops
    -- (isValid runs every tick, IsoGameCharacter.java:9177-9186) instead of leaving the phone behind; asked again, it
    -- waits above. Not taken back in perform: that command would race the seat packet of the same tick.
    local valid = cls.isValid
    cls.isValid = function(self)
        if self.mtLeft then
            local p = self.character
            local v = p:getVehicle()
            if v and v:getDriver() == p and T.isTesla(v) and phoneIn(v) then return false end
        end
        return valid(self)
    end
end

-- ------------------------------------------------------------------ key card tap (client-only action: no
-- complete(), so it is not a NetTimedAction, LuaTimedActionNew.java:78-80; the server checks the keyTap command)
local function unreachable(player) HaloTextHelper.addBadText(player, T.denyText("TAP_UNREACHABLE")) end

ISMinidoracatTeslaKeyTap = ISBaseTimedAction:derive("ISMinidoracatTeslaKeyTap")

function ISMinidoracatTeslaKeyTap:isValid()
    return not self.character:getVehicle() and K.card(self.character, self.vehicle) ~= nil
end
function ISMinidoracatTeslaKeyTap:start()
    self.character:faceThisObject(self.vehicle)
end
function ISMinidoracatTeslaKeyTap:perform()
    if K.readerDist(self.character, self.vehicle) > K.TAP_RANGE then unreachable(self.character) -- the walk ended short
    else T.request(self.character, "keyTap", { vid = self.vehicle:getId() }) end
    ISBaseTimedAction.perform(self)
end
function ISMinidoracatTeslaKeyTap:new(character, vehicle)
    local o = ISBaseTimedAction.new(self, character)
    o.vehicle = vehicle
    o.maxTime = character:isTimedActionInstant() and 1 or 20
    return o
end

function UI.tap(player, vehicle)
    local door = vehicle:getPassengerDoor(0)
    local area = door and door:getArea()
    if area and K.readerDist(player, vehicle) > K.TAP_RANGE then
        local walk = ISPathFindAction:pathToVehicleArea(player, vehicle, area)
        walk:setOnFail(unreachable, player, nil, nil, nil) -- a failed path stops the queue without a word (ISPathFindAction.lua:22-33)
        ISTimedActionQueue.add(walk)
    end
    ISTimedActionQueue.add(ISMinidoracatTeslaKeyTap:new(player, vehicle))
end

function UI.vehicleOptions(player, context, vehicle)
    if not K.card(player, vehicle) then return end -- strangers see nothing
    local key = T.lockState(vehicle) and "ContextMenu_MinidoracatTesla_TapUnlock" or "ContextMenu_MinidoracatTesla_TapLock"
    local opt = context:addOption(getText(key), player, UI.tap, vehicle)
    tip(opt, getText("Tooltip_MinidoracatTesla_TapCard"), false, true)
    return opt
end

function UI.fillMenu(playerNum, context, worldobjects, test)
    if test then return end
    local player = getSpecificPlayer(playerNum)
    if not player or player:getVehicle() then return end
    -- same pick as vanilla ISVehicleMenu.OnFillWorldObjectContextMenu (ISVehicleMenu.lua:49)
    local vehicle = IsoObjectPicker.Instance:PickVehicle(getMouseXScaled(), getMouseYScaled())
    if vehicle and T.isTesla(vehicle) then UI.vehicleOptions(player, context, vehicle) end
end
Events.OnFillWorldObjectContextMenu.Add(UI.fillMenu)

-- ------------------------------------------------------------------ phone pairing (one phone key, several cars)
-- The server pairs only a phone on the player (KeyActions phonePair). One in the glove box (Battery.lua gives new cars
-- one) or another container is carried first, the vanilla right-click way (ISInventoryPaneContextMenu.transferIfNeeded),
-- and the request waits behind it in the queue: a client-only action like the key tap (no complete()). In MP the
-- transfer normally ends once the server's item transaction is done (ISInventoryTransferAction:update), so the phone
-- is on the server's player by then; if vanilla gives up on the transaction first, the server refuses with NO_PHONE
-- ("take the phone first"). A cancelled or refused transfer clears the queue, request included (no message: vanilla).
ISMinidoracatTeslaPairPhone = ISBaseTimedAction:derive("ISMinidoracatTeslaPairPhone")

function ISMinidoracatTeslaPairPhone:isValid()
    return self.character:getVehicle() == self.vehicle
end
function ISMinidoracatTeslaPairPhone:perform()
    T.request(self.character, "phonePair", { vid = self.vehicle:getId(), id = self.phone:getID() })
    ISBaseTimedAction.perform(self)
end
function ISMinidoracatTeslaPairPhone:new(character, vehicle, phone)
    local o = ISBaseTimedAction.new(self, character)
    o.vehicle, o.phone, o.maxTime = vehicle, phone, 1
    return o
end

local function onPair(player, vehicle, phone)
    -- on the player, bags too: as before; a capsule's cargo has to come out first (Pack & Throw refuses that, or lets it)
    if player:getInventory():getItemWithIDRecursiv(phone:getID()) and not T.isCargo(phone) then
        return T.request(player, "phonePair", { vid = vehicle:getId(), id = phone:getID() })
    end
    ISInventoryPaneContextMenu.transferIfNeeded(player, phone)
    ISTimedActionQueue.add(ISMinidoracatTeslaPairPhone:new(player, vehicle, phone))
end

-- first pairing: "Set as phone key"; a phone key seated in a Tesla it does not open yet: "Add this car (N paired)"
function UI.phoneOption(player, context, phone)
    local v = player:getVehicle()
    local label = getText("ContextMenu_MinidoracatTesla_PairPhone")
    if phone:getFullType() == K.PHONE_KEY and v and T.isTesla(v) and not K.pairedWith(phone, v:getKeyId()) then
        label = getText("ContextMenu_MinidoracatTesla_AddCar", tostring(#K.pairedIds(phone)))
    end
    local opt = context:addOption(label, player, onPair, v, phone)
    -- MP client: VehicleManager's fleet projection says who owns the car (UX only; the server asks it again)
    local ok, why = K.canPair(player, v, phone, true)
    local okTip = why == "VM" and "Tooltip_MinidoracatTesla_PairPhoneOwner"
        or (why == "HOTWIRED" and "Tooltip_MinidoracatTesla_PairPhoneHotwired" or "Tooltip_MinidoracatTesla_PairPhone")
    tip(opt, ok and getText(okTip) or denyText(why), not ok)
    return opt
end

local function phoneIndex(player, phone)
    local list = player:getInventory():getAllTypeRecurse(K.PHONE_KEY)
    if list:size() > 1 then
        for i = 0, list:size() - 1 do if list:get(i) == phone then return i + 1 end end
    end
    return nil
end
local function carLabelAt(keyId, cars, i, index)
    local App = T.PhoneApp
    local car = type(cars) == "table" and cars[i] or nil
    local base = (App and App.carLabel(keyId, car)) or carText(car) or getText("IGUI_MinidoracatTesla_App_Title")
    return K.pairNumber(index, i) .. " " .. base
end
local function labelFor(player, item, keyId)
    local ids = K.pairedIds(item)
    local cars = item:hasModData() and item:getModData()[K.PAIRED_CARS] or nil
    for i, id in ipairs(ids) do
        if id == keyId then return carLabelAt(keyId, cars, i, phoneIndex(player, item)) end
    end
    return getText("IGUI_MinidoracatTesla_App_Title")
end
-- a menu entry pressed later: the same player, alive, outside, still with this phone paired with this car
local function validPhone(player, phone, phoneId, keyId)
    if not player or not phone or not phoneId or not keyId then return nil, nil, nil end
    local pn = player:getPlayerNum()
    local cur = getSpecificPlayer(pn)
    if cur ~= player or (cur.isDead and cur:isDead()) then return nil, nil, nil end
    if cur:getVehicle() then return cur, nil, "NOT_OUTSIDE" end
    local inv = cur:getInventory()
    local item = inv and inv:getItemWithIDRecursiv(phoneId) or nil
    if item ~= phone or item:getFullType() ~= K.PHONE_KEY or not K.pairedWith(item, keyId) then
        return cur, nil, "NO_PHONE_KEY"
    end
    return cur, item, nil
end
local function onUnpair(player, phone, keyId)
    local phoneId = phone and phone:getID() or nil
    local cur, item, why = validPhone(player, phone, phoneId, keyId)
    if not item then
        if cur and why and HaloTextHelper then HaloTextHelper.addBadText(cur, denyText(why)) end
        return
    end
    local text = getText("IGUI_MinidoracatTesla_ConfirmUnpair", labelFor(cur, item, keyId))
    return T.Confirm.open(cur:getPlayerNum(), text, function()
        local now, still, reason = validPhone(player, phone, phoneId, keyId)
        if not still then
            if now and reason and HaloTextHelper then HaloTextHelper.addBadText(now, denyText(reason)) end
            return
        end
        T.request(now, "phoneUnpair", { id = still:getID(), key = keyId })
    end)
end
-- on the player, bags too: where the server and the app look for a phone key (K.phoneKeyFor)
local function onPlayer(player, phone)
    return player:getInventory():getItemWithIDRecursiv(phone:getID()) == phone
end
-- "Remove from phone >": one entry per car, in pairing order with #1, #2, ... so same-model same-paint cars stay
-- distinct without exposing keyId (the car names come from the item's mirror; the paint from PhoneApp.carLabel).
-- Greyed in a car, off the player and in a capsule's cargo: the server refuses there (KeyActions phoneUnpair).
function UI.unpairOption(player, context, phone)
    local ids = K.pairedIds(phone)
    local cars = phone:hasModData() and phone:getModData()[K.PAIRED_CARS] or nil
    local opt = context:addOption(getText("ContextMenu_MinidoracatTesla_Unpair"))
    local why = player:getVehicle() and "NOT_OUTSIDE"
        or (not onPlayer(player, phone) or T.isCargo(phone)) and "NO_PHONE" or nil
    if why then
        tip(opt, denyText(why), true)
        return opt
    end
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    local index = phoneIndex(player, phone)
    for i, keyId in ipairs(ids) do
        sub:addOption(carLabelAt(keyId, cars, i, index), player, onUnpair, phone, keyId)
    end
    return opt, sub
end

-- "Open Tesla App" (plan-phone-app-1027): a paired phone key opens the app on its car
-- (client/MinidoracatTesla/PhoneApp.lua); an unpaired phone shows it greyed with how to pair.
local function onApp(playerNum, phone)
    local App = T.PhoneApp
    if App then App.open(playerNum, { keyId = phone:getKeyId() }) end
end
function UI.appOption(playerNum, context, phone)
    local opt = context:addOption(getText("ContextMenu_MinidoracatTesla_OpenApp"), playerNum, onApp, phone)
    if phone:getFullType() ~= K.PHONE_KEY then tip(opt, getText("Tooltip_MinidoracatTesla_AppNotPaired"), true)
    elseif not onPlayer(getSpecificPlayer(playerNum), phone) then tip(opt, denyText("NO_PHONE"), true) end
    return opt
end

-- "Summon to Me": the app's own summon without opening it (PhoneApp.lua App.summonCome; the server checks the same).
-- Greyed with the summon page's reason. One car: a click; several: one entry each, numbered as in "Remove from phone".
local function onSummon(player, phone, keyId)
    local App = T.PhoneApp
    local cur, item, why = validPhone(player, phone, phone:getID(), keyId)
    local text = why and denyText(why) or item and App.summonBlocked(cur) -- a summon started while the menu was open
    if text then HaloTextHelper.addBadText(cur, text)
    elseif item then App.summonCome(cur, keyId) end
end
-- the Teslas this game has loaded, by keyId. Two with one keyId: false, only the server knows which it takes
-- (Remote.lua R.loadedCar)
local function loadedTeslas()
    local out, it = {}, getCell():getVehicles():iterator()
    while it:hasNext() do
        local v = it:next()
        if T.isTesla(v) then out[v:getKeyId()] = out[v:getKeyId()] == nil and v end
    end
    return out
end
function UI.summonOption(player, context, phone)
    local App, label = T.PhoneApp, getText("ContextMenu_MinidoracatTesla_SummonCome")
    local ids = phone:getFullType() == K.PHONE_KEY and K.pairedIds(phone) or {}
    local why = #ids == 0 and getText("Tooltip_MinidoracatTesla_AppNotPaired")
        or not onPlayer(player, phone) and denyText("NO_PHONE") or App.summonBlocked(player)
    if why then -- the same for every car: no list to open (a greyed parent would still open it)
        local opt = context:addOption(label)
        tip(opt, why, true)
        return opt
    end
    local cars = phone:hasModData() and phone:getModData()[K.PAIRED_CARS] or nil
    local index, loaded = phoneIndex(player, phone), loadedTeslas()
    local opt, sub
    if #ids > 1 then
        opt = context:addOption(label)
        sub = ISContextMenu:getNew(context)
        context:addSubMenu(opt, sub)
    end
    for i, keyId in ipairs(ids) do
        local name, no = carLabelAt(keyId, cars, i, index), App.summonCarWhy(player, loaded[keyId])
        local o = (sub or context):addOption(sub and name or label, player, onSummon, phone, keyId)
        tip(o, no or getText("IGUI_MinidoracatTesla_Tip_AppSummonCome"), no ~= nil)
        if not sub then -- which car: phones with one car each share a name and stack
            o.toolTip.name = name
            opt = o
        end
    end
    return opt, sub
end

-- everything of ours on a phone, under one first-level entry (issue #19)
function UI.phoneMenu(playerNum, context, phone)
    local player = getSpecificPlayer(playerNum)
    local opt = context:addOption(getText("ContextMenu_MinidoracatTesla_PhoneMenu"))
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    UI.appOption(playerNum, sub, phone)
    UI.summonOption(player, sub, phone)
    UI.phoneOption(player, sub, phone)
    if phone:getFullType() == K.PHONE_KEY then UI.unpairOption(player, sub, phone) end
    return opt, sub
end

Events.OnFillInventoryObjectContextMenu.Add(function(playerNum, context, items)
    for _, entry in ipairs(items) do
        local item = entry
        if type(entry) == "table" then item = entry.items and entry.items[1] end
        local ft = item and item:getFullType()
        if ft == K.PHONE or ft == K.PHONE_KEY then return UI.phoneMenu(playerNum, context, item) end
    end
end)

-- ------------------------------------------------------------------ server -> client
local function good(key, args)
    local p = getSpecificPlayer(0)
    local car = args.car and getText("IGUI_VehicleName" .. args.car) or getText("IGUI_MinidoracatTesla_App_Title")
    local text = getText(key, car, tostring(args.n))
    T.log("halo " .. key .. " vid=" .. tostring(args.vid))
    if p then HaloTextHelper.addGoodText(p, text) end
end
T.ClientCommands.autoLocked = function(args)
    for _, w in ipairs(watching) do
        if w.vid == args.vid then w.tries = K.LOCK_TRIES end
    end
    good("IGUI_MinidoracatTesla_AutoLocked", args)
end
T.ClientCommands.phonePaired = function(args)
    good((args.n or 1) > 1 and "IGUI_MinidoracatTesla_PhoneAdded" or "IGUI_MinidoracatTesla_PhonePaired", args)
end
T.ClientCommands.phoneUnpaired = function(args)
    good("IGUI_MinidoracatTesla_PhoneRemoved", args)
    local App = T.PhoneApp -- the MiniMap drops the removed car's marker now, not at its next 10 s check
    if App then App.seenRev = App.seenRev + 1 end
end

-- Lock confirmation chirp (Keys.lua K.CHIRP): the vanilla standard horn on the car's emitter (FMODSoundEmitter, no
-- WorldSoundManager: zombies do not hear it), stopped after K.CHIRP_MS by a one-shot OnTick removed when empty.
-- playSoundLoopedImpl plays it on this client only, as vanilla HornSound does. emitter:playSound on an MP client also
-- sends PlayWorldSound (a car's emitter has no parent), the server relays it to every other client within 500 tiles
-- and no stop ever follows, so the looping horn never ended there (FMODSoundEmitter.java:389-400,1004-1007;
-- PlayWorldSoundPacket.java:57-75; user 2026-11-03 playtest). Every client plays its own chirp anyway.
local chirps = {}
local function chirpTick()
    local now = getTimestampMs()
    for i = #chirps, 1, -1 do
        local c = chirps[i]
        if now - c.at >= K.CHIRP_MS then
            c.emitter:stopSound(c.id)
            table.remove(chirps, i)
            UI.stats.chirpStops = UI.stats.chirpStops + 1
        end
    end
    if #chirps == 0 then Events.OnTick.Remove(chirpTick) end
end
T.ClientCommands.keyChirp = function(args)
    local v = args and args.vid and getVehicleById(args.vid)
    if not v then return end
    local emitter = v:getEmitter()
    local id = emitter:playSoundLoopedImpl(K.CHIRP)
    if not id or id == 0 then return end
    if #chirps == 0 then Events.OnTick.Add(chirpTick) end
    chirps[#chirps + 1] = { emitter = emitter, id = id, at = getTimestampMs() }
    UI.stats.chirps = UI.stats.chirps + 1
    T.log("key chirp vid=" .. v:getId())
end
function UI.chirpCount() return #chirps end
