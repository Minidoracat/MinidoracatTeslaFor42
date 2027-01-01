-- Upgrades (references/upgrades.md): part TeslaArmor (protection kits) and part TeslaFridge (car fridge), both in
-- template MinidoracatTeslaCab, and the racks: TeslaRoofRack (Cybertruck, Cybercab, both Roadsters, Semi) and Model X's
-- TeslaHitchRack, in each car's script (T.Init.Fridge's zeroing and T.RoofRack's look). Shared, so both sides have the
-- data and the part inits; the install / uninstall
-- completes run where the timed action completes (the server, or SP). The server sides (server/MinidoracatTesla/
-- Armor.lua, Fridge.lua) hook in through T.Armor.track / untrack and T.Fridge.track / untrack, called here only
-- when they exist (never on a client).
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Liftgate"
require "MinidoracatTesla/ParkModes"

local T = MinidoracatTesla
T.Init = T.Init or {}
T.InstallComplete = T.InstallComplete or {}
T.UninstallComplete = T.UninstallComplete or {}

-- ---------------------------------------------------------------- Armor
local A = {}
T.Armor = A

-- the condition points a full kit soaks up before the car takes any; the kit's own condition (0-100) is the share
-- left. Multiples of 100, so one % of a kit is a whole number of points.
A.SOAK = {
    ["Base.MinidoracatTesla_ArmorInner"] = 600,
    ["Base.MinidoracatTesla_ArmorOuter"] = 1200,
}

-- the parts a kit shields, picked the way the engine picks what zombies and melee hit (door / bodywork,
-- BaseVehicle.java:9596-9599) plus windows, lights, the drive unit and the battery: a new car is covered as is.
-- Not tyres, brakes, suspension or seats (tyres wear every minute; covering them would double their life).
function A.covers(part)
    local id, c = part:getId(), part:getCategory()
    if id == "TeslaArmor" then return false end
    return c == "door" or c == "bodywork" or part:getWindow() ~= nil or part:getLight() ~= nil
        or id == "Engine" or id == "GasTank"
end

-- the points the fitted kit can still soak up, its part and its full size; nil with no kit or a spent one (0 %)
function A.pool(vehicle)
    local p = vehicle and vehicle:getPartById("TeslaArmor")
    local it = p and p:getInventoryItem()
    local cap = it and A.SOAK[it:getFullType()]
    local c = cap and p:getCondition() or 0
    if c > 0 then return c * cap / 100, p, cap end
    return nil -- one value, not none: tostring(A.pool(v)) errors on none in Kahlua (BaseLib.tostring)
end

-- the bull bar (model Armor, in each car's script) shows with the Outer kit only, and moves a livery car's parts: the
-- push bar gives way to it; a light bar or taxi sign whose template has a model Raised (the cars whose kit has a roof
-- basket where it stands: MinidoracatTesla_Lightbar.txt, MinidoracatTesla_TaxiSign.txt) moves up onto the basket (the
-- Cybercab's onto its roof rack, `lifted`); a light bar without one stays. None of the parts is setAllModelsVisible, so
-- the engine never toggles them
-- (VehiclePart.java:148-162); a car without the model ignores the call (:467-472). On the server it reaches every
-- client (PartModels, VehiclePartModels.java:23-60).
local OUTER = "Base.MinidoracatTesla_ArmorOuter"
-- is the Outer kit (bull bar, roof basket) fitted? MinidoracatTeslaAPI.outerKit; a spent kit still shows
function A.outer(vehicle)
    local p = vehicle and vehicle:getPartById("TeslaArmor")
    local it = p and p:getInventoryItem()
    return it ~= nil and it:getFullType() == OUTER
end
local LIVERY_PARTS = { TeslaPushBar = "PushBar", lightbar = "Default", TeslaTaxiSign = "Default" } -- part id -> its model
-- is what a model Raised stands on fitted? A car with a roof rack part: its rack (its kit has no basket); else the
-- Outer kit's basket
local function lifted(vehicle)
    if vehicle:getPartById("TeslaRoofRack") then return T.RoofRack.look(vehicle) ~= nil end
    return A.outer(vehicle)
end
local function place(vehicle, part)
    local raised, away = part:getScriptPart():getModelById("Raised") ~= nil, false
    if raised then
        away = lifted(vehicle)
    elseif part:getId() == "TeslaPushBar" then
        away = A.outer(vehicle)
    end
    part:setModelVisible(LIVERY_PARTS[part:getId()] or "Default", not away)
    if raised then part:setModelVisible("Raised", away) end
end
-- only the parts from this MOD's templates (their init is one of ours, below): a pack's own hand-written `lightbar`,
-- shown by its item (setAllModelsVisible), stays the engine's to show and hide
local OURS = { ["MinidoracatTesla.Init.PushBar"] = true, ["MinidoracatTesla.Init.TaxiSign"] = true,
    ["MinidoracatTesla.Init.Lightbar"] = true }
local function liveryPart(vehicle, id)
    local p = vehicle:getPartById(id)
    if p and OURS[p:getLuaFunction("init") or ""] then return p end
    return nil
end
local function placeAll(vehicle)
    for id in pairs(LIVERY_PARTS) do
        local p = liveryPart(vehicle, id)
        if p then place(vehicle, p) end
    end
end
local function hasLiveryPart(vehicle)
    for id in pairs(LIVERY_PARTS) do if liveryPart(vehicle, id) then return true end end
    return false
end
-- The boxes of the Outer kit's roof basket (Model 3 / Y / Y L / S) and of the racks. On a server a slot with nothing to
-- hold things has no box at all: a transfer the server took on while the rack was fitted falls due after it is off, and
-- would end in a box nobody can open (E2E basket-swap-mp); without one the server drops the transfer and the thing stays
-- where it was (Transaction.java:239-240; it looks the box up again then, ContainerID.java:422). A box that still holds
-- something stays as it is. A load builds an empty box again (VehicleParts.java:307-317), so every init comes here too.
-- A client's own box stays (vanilla's Lua and the loot window hold on to it); MP looks at the server's.
-- The accept test alone is not enough: the server never asks it for a thing off the ground (ItemTransactionPacket.java
-- processServer sends no world item, id -1).
-- shortcut: a request for a bag inside the rack that reaches the server after the bag and the rack are gone throws in
-- the engine (ContainerID.java:436, no null check): logged, nothing moves; upgrade when the engine checks it.
A.ACCEPT = "MinidoracatTesla.Armor.accepts" -- found by its dotted name (ItemContainer.java:299-307)
local function holds(part) -- the Inner kit has no basket
    local it = part:getInventoryItem()
    return it ~= nil and (part:getId() ~= "TeslaArmor" or it:getFullType() == OUTER)
end
-- nothing goes into a box without its rack ("Organized" makes room for 1 of a size of 0, ItemContainer.java:202-214), nor
-- into a flying Roadster Rocket's: a transfer never asks T.ContainerAccess again
function A.accepts(box)
    local part = box:getVehiclePart()
    return part ~= nil and holds(part) and not T.thrusting(part:getVehicle())
end
function A.box(part)
    if not part:isContainer() then return end
    local box, open = part:getItemContainer(), holds(part)
    if isServer() then
        if open and not box then
            box = ItemContainer.new(0, part:getId(), nil, part:getVehicle())
            box:setExplored(true) -- else the next load clears it to roll its loot (BaseVehicle.java:8883-8920)
            part:setItemContainer(box)
        elseif box and not open and box:isEmpty() then
            part:setItemContainer(nil)
            return
        end
    end
    if box then box:setAcceptItemFunction(A.ACCEPT) end
    part:setContainerCapacity(open and part:getInventoryItem():getMaxCapacity() or 0)
end
-- the rack or roof basket a container is, or lies in (a bag in a bag too), and its outer box; nil: some other box.
-- Known by the accept test A.box gives each of them, so a new rack counts with no list to add it to
function A.rackOf(container)
    local box = container and (container:getOutermostContainer() or container) -- ItemContainer.java:3633-3651
    if box and box:getAcceptItemFunction() == A.ACCEPT then return box:getVehiclePart(), box end
end

-- Model 3 / Y / Y L / S: the bar's roof basket holds things. Their scripts give TeslaArmor a container of 0: an empty
-- slot stays shut and sizes to 0 on both sides (BaseVehicle.java:8439-8453, VehiclePart.java:208-213). The Outer kit
-- carries the size while fitted, as the Semi's cargo (Core.lua T.Init.SemiCargo): a kit from an older save has no
-- MaxCapacity, so it is given here (load, repair, fitted) and reaches the clients with the item. Not in the item's
-- script: on the other cars the same kit holds nothing. The Inner kit gets 0: without a box the part reads the item's
-- (VehiclePart.java:349-361), and that is -1 when unset.
A.BASKET_CAP = 40
function A.sync(vehicle, part)
    local it = part:getInventoryItem()
    local show = it ~= nil and it:getFullType() == OUTER
    if it and part:isContainer() then it:setMaxCapacity(show and A.BASKET_CAP or 0) end
    A.box(part)
    part:setModelVisible("Armor", show)
    placeAll(vehicle)
    return show
end

-- A livery pack's own parts (ids TeslaLivery*, architecture.md 13): their init again, so one that gives way to the
-- Outer kit (MinidoracatTeslaAPI.outerKit) follows it; what it shows or hides on the server reaches every client
-- (PartModels). The function is found by its dotted name with rawget, as the engine finds a part's init
-- (LuaManager.java:1418-1437: no __index runs), and called with the engine's two arguments (VehicleParts.java:446;
-- vanilla's VehicleUtils.callLua passes four). Both under one pcall per part (Kahlua's rawget still walks the
-- metatables, KahluaTableImpl.java:83-101): UninstallComplete runs before the kit's item is handed over
-- (ISUninstallVehiclePart.lua:66-71), an error here would lose it, so the log line formats no error value but a
-- string (tostring may run the pack's code). -> whether the car has such a part
local PACK = "TeslaLivery"
local function runInit(name, vehicle, part) -- -> false: no such function
    local f = _G
    for key in string.gmatch(name, "[^%.]+") do
        if type(f) ~= "table" then return false end
        f = rawget(f, key)
    end
    if type(f) ~= "function" then return false end
    f(vehicle, part)
    return true
end
function A.packInits(vehicle)
    local any = false
    for i = 0, vehicle:getPartCount() - 1 do
        local part = vehicle:getPartByIndex(i)
        local id = part:getId()
        if type(id) == "string" and string.sub(id, 1, #PACK) == PACK then
            any = true
            local init = part:getLuaFunction("init")
            if init then
                local ok, res = pcall(runInit, init, vehicle, part)
                if not (ok and res) then
                    T.log("livery part " .. id .. ": init " .. init .. " failed: "
                        .. (ok and "not found" or type(res) == "string" and res or type(res)))
                end
            end
        end
    end
    return any
end

-- every load (both sides) and an admin repair (VehiclePart.java:955-972). CabinGlass inits earlier in the part order
-- and the window glass must draw last (Liftgate.lua Init.CabinGlass), so it goes behind the bar again.
function T.Init.Armor(vehicle, part)
    if A.sync(vehicle, part) then T.Liftgate.glassLast(vehicle) end
    if part:getInventoryItem() and A.track then A.track(vehicle) end
end

-- the livery parts' init (push bar, taxi sign, light bar: template vehicles MinidoracatTesla_<PushBar|TaxiSign|
-- Lightbar>_<Car>), every load on each side: no item hides the model (setAllModelsVisible false,
-- VehiclePart.java:153-155), so place it for the kit on now (either init order), then the cabin glass last again
-- (Liftgate.lua glassLast: a translucent pane drawn before the part would hide it). The bar's lights, siren, sync and
-- save are vanilla's (BaseVehicle.java:3503-3538, 5936-5958); its and the sign's glow are the shader's.
local function initLivery(vehicle, part)
    place(vehicle, part)
    T.Liftgate.glassLast(vehicle)
end
T.Init.PushBar, T.Init.TaxiSign, T.Init.Lightbar = initLivery, initLivery, initLivery

-- fitted: Liftgate.lua's install wrapper moves the glass behind the bar after this (glassAfter)
function T.InstallComplete.Armor(vehicle, part)
    A.sync(vehicle, part)
    A.packInits(vehicle)
    if A.track then A.track(vehicle) end
end

-- removed: the part has no item any more (ISUninstallVehiclePart.complete takes it before calling this). A livery
-- part shown again lands after the glass: the glass back to the end, on each client once the kit is gone there too.
-- glassAfter is on the server side only (Liftgate.lua), where this runs. The loose kit (the third argument, left out by
-- an admin tool) drops the basket's capacity: its tooltip would read "0 / 40" (InventoryItem.java:1083-1092).
function T.UninstallComplete.Armor(vehicle, part, ...)
    local kit = ...
    if kit then kit:setMaxCapacity(-1) end
    A.sync(vehicle, part)
    local pack = A.packInits(vehicle)
    if (pack or hasLiveryPart(vehicle)) and T.Liftgate.glassAfter then T.Liftgate.glassAfter(vehicle, { part }) end
    if A.untrack then A.untrack(vehicle) end
end

-- ---------------------------------------------------------------- Fridge
-- part modData `fridge` = { mode = "cool" | "freeze", at, by, full, items = { ["<item id>"] = { age, ft, fr } } }
-- (server only writes it; items is keyed by tostring(getID()), which survives reloads and restarts,
-- references/upgrades.md); command `fridge` { vid, mode = "cool" | "freeze" | false }. Off = no `fridge` table; a
-- client showing it then asks the server for the food's values (`fridgeFoodPull` -> `fridgeFood`, Fridge.lua).
local F = {}
T.Fridge = F

F.KW = 0.06            -- draw while on: 60 W
-- food tracked per fridge, in container order: fridge.items rides in the part's modData (length unsigned 16-bit,
-- VehiclePartModData.java:23-29) inside the car's update packet (total a signed short, 32,767,
-- VehicleUpdatePacket.java:82); ~54 bytes an entry. The off answer (fridgeFood) sends as many.
F.MAX_ITEMS = 400
F.FREEZE_HOURS = 4     -- freezing time 0 -> 100 in a powered freezer (Food.java:835,839)
F.THAW_HOURS = 1.5     -- 100 -> 0 anywhere else; twice that in a powered fridge (Food.java:836,843-846)
-- vanilla's fridge slow-down and rot speed by the sandbox values; any other value is the default 3 (Food.java:713-732)
F.FRIDGE_FACTOR = { 0.4, 0.3, 0.2, 0.1, 0.03, 0 }
F.ROT_SPEED = { 1.7, 1.4, 1.0, 0.7, 0.4 }
function F.fridgeFactor() return F.FRIDGE_FACTOR[SandboxVars.FridgeFactor] or F.FRIDGE_FACTOR[3] end
function F.rotSpeed() return F.ROT_SPEED[SandboxVars.FoodRotSpeed] or F.ROT_SPEED[3] end

-- one food's { age, ft, fr } after h hours with the fridge powered in `mode` ("cool" / "freeze"), or with no power
-- (mode nil: room rate). Vanilla's freezer and fridge rules in exact pieces, so step(step(b, x), y) == step(b, x + y):
-- frozen food does not age (Food.java:757-758) and stays frozen until thawed to 0 (setFreezingTime, :2156-2163);
-- a powered freezer raises ft 100 per 4 h (:837-839), unfrozen food ageing at the fridge factor meanwhile
-- (:759-761); anywhere else ft falls 100 per 1.5 h, 3 h in a powered fridge (:842-852; its /6 is for a container
-- above 1.0, a stove: a powered fridge reads 0.2, a car's 1.0, ItemContainer.java:2442-2462). A food that cannot
-- freeze keeps its ft (:2189-2199).
function F.step(b, h, mode, canFreeze)
    local ft, fr = b.ft, b.fr
    local still = fr and h or 0 -- the hours of h spent frozen
    if canFreeze and mode == "freeze" then
        if not fr then still = math.max(0, h - (100 - ft) / 100 * F.FREEZE_HOURS) end
        ft = math.min(100, ft + h * 100 / F.FREEZE_HOURS)
        fr = fr or ft >= 100
    elseif canFreeze and ft > 0 then
        local th = mode == "cool" and 2 * F.THAW_HOURS or F.THAW_HOURS
        if fr then still = math.min(h, ft / 100 * th) end
        ft = math.max(0, ft - h * 100 / th)
        fr = fr and ft > 0
    end
    local rate = (mode and F.fridgeFactor() or 1) * F.rotSpeed() / 24 -- age is in days (Food.java:773)
    return { age = b.age + (h - still) * rate, ft = ft, fr = fr }
end

-- the fitted fridge part, or nil
function F.part(vehicle)
    local p = vehicle and vehicle:getPartById("TeslaFridge")
    return p and p:getInventoryItem() and p or nil
end

-- may player switch the fridge to `mode`? The server's `fridge` command and the menus' greying. VehicleManager's
-- CARGO decides a car it has an owner for; otherwise (none installed, or the car "UNCLAIMED") this MOD's own rule
-- (Core.lua T.ownRule: a key, the card or phone key, hotwired, VehicleEasyUse) or an unlocked car, as the guide says
-- (STEAM_GUIDE.md "車沒綁定"). Switching on needs sentry's 20 % or a charger.
-- Returns true, or false and the deny reason (nil for a mode no client sends).
F.MODES = { cool = true, freeze = true }
function F.canSet(player, vehicle, mode, ...)
    local query = ...
    if mode ~= false and not F.MODES[mode] then return false end
    if not F.part(vehicle) then return false, "NO_FRIDGE" end
    local ok, why = T.authorized(player, vehicle, "CARGO", query)
    local api = MinidoracatVehicleManagerAPI
    local vm = api and api.canUse and why ~= "UNCLAIMED"
    if why == "UNCLAIMED" then ok = T.ownRule(player, vehicle) end
    if not ok then
        if vm then return false, T.VM_REASONS[why] and why or "NOT_OWNER" end
        if vehicle:isAnyDoorLocked() then return false, "CAR_LOCKED" end
    end
    if mode then
        local bp = T.Battery.part(vehicle)
        if not bp or T.Battery.pct(bp) < T.Sentry.MIN_PCT and not T.Battery.onCharger(bp) then return false, T.Battery.lowWhy(bp, "LOW_BATTERY") end
    end
    return true
end

-- every load (both sides) and an admin repair, for TeslaFridge (and TeslaRoofRack, through Init.RoofRack). repair()
-- fills the item's capacity (VehiclePart.java:964-966) and a fitted item copies it into the part's content amount
-- (:185-193), which requireEmpty reads (Vehicles.lua:948-949): an empty fridge or rack would never come off. Zero both.
function T.Init.Fridge(vehicle, part)
    part:setContainerContentAmount(0)
    local it = part:getInventoryItem()
    if it then it:setItemCapacity(0) end
end

-- removed (empty, requireEmpty): forget its state; transmitPartModData reaches the clients from the server only
-- (BaseVehicle.java:8274-8281)
function T.UninstallComplete.Fridge(vehicle, part)
    part:getModData().fridge = nil
    vehicle:transmitPartModData(part)
    if F.untrack then F.untrack(vehicle) end
end

-- ---------------------------------------------------------------- Roof rack
-- item -> the model it shows, in its car's geometry block (convert.py ROOF_RACK): the Cybertruck's TeslaRoofRack in
-- three looks, the others' one each (Model X: part TeslaHitchRack). Not setAllModelsVisible (it would show all three),
-- so the fitted item's model is shown here and the others hidden, as A.sync; on the server it reaches every client
-- (PartModels). The calls are no-ops when nothing changes or the car lacks the model (BaseVehicle.java:1719-1766).
local R = { MODEL = { ["Base.MinidoracatTesla_RoofRack"] = "RoofRack",
    ["Base.MinidoracatTesla_RoofRackDeck"] = "RoofRackDeck", ["Base.MinidoracatTesla_RoofRackBed"] = "RoofRackBed",
    ["Base.MinidoracatTesla_RoofRackCybercab"] = "RoofRackDeck", ["Base.MinidoracatTesla_RoofRackRoadster"] = "RoofRack",
    ["Base.MinidoracatTesla_RoofRackRoadster2"] = "RoofRackPod", ["Base.MinidoracatTesla_RoofRackSemi"] = "RoofRackDeck",
    ["Base.MinidoracatTesla_HitchRack"] = "HitchRack" } }
T.RoofRack = R
function R.sync(vehicle, part)
    local it = part:getInventoryItem()
    local show = it and R.MODEL[it:getFullType()]
    A.box(part)
    for _, id in pairs(R.MODEL) do part:setModelVisible(id, id == show) end
    placeAll(vehicle)
    return show ~= nil
end

-- every load and an admin repair (its item may be any look): Init.Fridge's zeroing, the look, the glass after it
function T.Init.RoofRack(vehicle, part)
    T.Init.Fridge(vehicle, part)
    if R.sync(vehicle, part) then T.Liftgate.glassLast(vehicle) end
end

-- the fitted roof rack's model id, or nil (Model X's is on the hitch, not the roof): MinidoracatTeslaAPI.roofRack
function R.look(vehicle)
    local p = vehicle and vehicle:getPartById("TeslaRoofRack")
    local it = p and p:getInventoryItem()
    return it and R.MODEL[it:getFullType()] or nil
end

-- fitted or removed: a pack's own parts that give way to a rack (MinidoracatTeslaAPI.roofRack) follow it, as the
-- Outer kit's (A.packInits). Fitted: Liftgate.lua's install wrapper moves the glass behind it after this. Removed: the
-- item is already gone and not yet handed to the player, so only the pcalled packInits runs; a pack part shown again
-- lands after the glass, so the glass back to the end, as T.UninstallComplete.Armor (server only).
function T.InstallComplete.RoofRack(vehicle, part)
    R.sync(vehicle, part)
    A.packInits(vehicle)
end
function T.UninstallComplete.RoofRack(vehicle, part)
    R.sync(vehicle, part)
    local pack = A.packInits(vehicle)
    if (pack or hasLiveryPart(vehicle)) and T.Liftgate.glassAfter then T.Liftgate.glassAfter(vehicle, { part }) end
end
