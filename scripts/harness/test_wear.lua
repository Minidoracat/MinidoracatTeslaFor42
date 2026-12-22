-- High voltage battery durability (spec §1-9):
--   - Effective capacity matrix (capLoss 0 / 0.5 / 1 x condition 100 / 50 / 1 / 0), B.nominal, API.battery
--   - 0% lockouts: B.set, CheckEngine, B.check, Guard vehicle/startEngine, Keys ISStartVehicleEngine, no duplicate tx
--   - Wear: proportional across pack sizes (Cybercab vs Semi), fractional accumulation, 1% floor, 0x / 2x,
--     deep-discharge penalty once until 10% recharge, charging/clamping/onCharger exempt, bed outlet counts
--   - Protection kit interaction: wear pays the kit's debt to the pack, then touches the pack's snapshot alone (A.keep)
--   - 0% with forged chg.power="grid" / "generator": DC-DC, 12V topUp, Sentry, Camp, Camp outlet, Fridge, Thruster,
--     Powershare/psAbove all refuse / shut off without writing chg.fed
--   - Charging: C.plug PACK_DEAD, mid-charge 0% -> C.stop("pack") (not "full") and PSR Solar bank Ah untouched
--   - Migration: unmarked 0% lifted to 1% with charge preserved, marked once; marked car dropping to 0% stays 0%
--   - Repair: in-car (ISFixVehiclePartAction) and inventory (ISFixAction) refuse 0%, floor failed 1% at 1%, clamp charge
--   - Remote.remember records r.soh (condition, 0, nil)
local T, B = MinidoracatTesla, MinidoracatTesla.Battery
local check, near = H.check, H.near
H.side(false, true)

local savedSB = {
    wear = SandboxVars.MinidoracatTesla.BatteryWearMultiplier,
    loss = SandboxVars.MinidoracatTesla.BatteryCapacityLoss,
    elec = SandboxVars.ElecShutModifier,
    gfc = SandboxVars.GeneratorFuelConsumption,
}
local savedG = {
    getCell = getCell, getWorld = getWorld, getOnlinePlayers = getOnlinePlayers,
    getSandboxOptions = getSandboxOptions,
    onFix = FixingManager.onFix,
}
local function resetSB()
    SandboxVars.MinidoracatTesla.BatteryWearMultiplier = 1.0
    SandboxVars.MinidoracatTesla.BatteryCapacityLoss = 0.5
end
resetSB()

-- ============================================================================ 1. Capacity & Sandbox
H.section("battery wear: capacity matrix, nominal, API.battery, sandbox clamp")
do
    local v = H.vehicle({ script = "Base.MinidoracatTesla_ModelS", kwh = 100 }) -- nominal 100 kWh
    local p = B.part(v)
    local cases = {
        { 0.0, 100, 100.0 }, { 0.0, 50, 100.0 }, { 0.0, 1, 100.0 }, { 0.0, 0, 0.0 },
        { 0.5, 100, 100.0 }, { 0.5, 50,  75.0 }, { 0.5, 1,  50.5 }, { 0.5, 0, 0.0 },
        { 1.0, 100, 100.0 }, { 1.0, 50,  50.0 }, { 1.0, 1,   1.0 }, { 1.0, 0, 0.0 },
    }
    local allOk = true
    for _, c in ipairs(cases) do
        SandboxVars.MinidoracatTesla.BatteryCapacityLoss = c[1]
        p:setCondition(c[2])
        if not near(B.capacity(p), c[3], 1e-6) then allOk = false end
        if B.nominal(p) ~= 100 then allOk = false end
    end
    check(allOk, "capacity matrix: loss 0/0.5/1 x cond 100/50/1/0 exact, B.nominal stays 100")

    SandboxVars.MinidoracatTesla.BatteryCapacityLoss = 0.5
    p:setCondition(37)
    p:setContainerContentAmount(80) -- exceeds 68.5 effective cap
    local pct, kwh, cap = MinidoracatTeslaAPI.battery(v)
    check(near(cap, 68.5, 1e-6) and near(kwh, 68.5, 1e-6) and near(pct, 100, 1e-6),
        "MinidoracatTeslaAPI.battery() returns effective capacity (68.5) and clamps kwh")

    SandboxVars.MinidoracatTesla.BatteryWearMultiplier = -3
    local wLow = T.wearMul()
    SandboxVars.MinidoracatTesla.BatteryWearMultiplier = 99
    local wHigh = T.wearMul()
    SandboxVars.MinidoracatTesla.BatteryWearMultiplier = "bad"
    local wDef = T.wearMul()
    SandboxVars.MinidoracatTesla.BatteryCapacityLoss = -1
    local lLow = T.capLoss()
    SandboxVars.MinidoracatTesla.BatteryCapacityLoss = 5
    local lHigh = T.capLoss()
    SandboxVars.MinidoracatTesla.BatteryCapacityLoss = nil
    local lDef = T.capLoss()
    check(wLow == 0 and wHigh == 10 and wDef == 1 and lLow == 0 and lHigh == 1 and lDef == 0.5,
        "sandbox clamp: wearMul [0,10] default 1, capLoss [0,1] default 0.5")

    resetSB()
    H.removeVehicle(v)
end

-- ============================================================================ 2. 0% lockouts & B.check
H.section("battery wear: 0% B.set, CheckEngine, B.check, Guard startEngine, Keys start")
do
    local v = H.vehicle({ kwh = 40 })
    local p = B.part(v)
    p:setCondition(0)
    -- raw content is still 40: CheckEngine refuses and clears it (the once-a-second check that shuts a running motor
    -- off, card #214 items 2-3), so the next start finds no charge; a second call sends nothing more
    local ce0 = v.transmits
    check(v:hasEnoughGasToRun() and T.CheckEngine.Battery(v, p) == false and p:getContainerContentAmount() == 0
        and not v:hasEnoughGasToRun() and v.transmits == ce0 + 1,
        "CheckEngine.Battery at 0% with charge left: false, and the charge is cleared (hasEnoughGasToRun false)")
    T.CheckEngine.Battery(v, p)
    check(v.transmits == ce0 + 1, "CheckEngine.Battery on the cleared 0% pack: nothing more sent")
    -- an MP client has no B.check (server/ Battery.lua): it only refuses
    local bc0 = B.check
    B.check = nil
    p:setContainerContentAmount(40)
    local ceClient = T.CheckEngine.Battery(v, p)
    B.check = bc0
    check(ceClient == false and p:getContainerContentAmount() == 40, "CheckEngine.Battery without B.check (MP client): false, charge untouched")
    p:setCondition(1)
    check(T.CheckEngine.Battery(v, p) == true, "CheckEngine.Battery returns true at 1% with charge")

    -- B.set at 0%: clamps to 0, transmits once, never duplicates
    p:setCondition(0)
    p:getModData().sentKwh = 40
    local tx0 = v.transmits
    local r1 = B.set(v, p, 50)
    local tx1 = v.transmits
    local r2 = B.set(v, p, 50)
    local r3 = B.set(v, p, 0)
    check(r1 == 0 and r2 == 0 and r3 == 0 and p:getContainerContentAmount() == 0
        and tx1 == tx0 + 1 and v.transmits == tx1,
        "0% B.set zeroes raw content, transmits once when sentKwh ~= 0, never repeats")

    -- B.check on marked 0% car with leftover raw content: zeroes once, no repeat
    p:setContainerContentAmount(30)
    p:getModData().sentKwh = 30
    local btx = v.transmits
    B.check(v)
    local btx1 = v.transmits
    B.check(v)
    check(p:getContainerContentAmount() == 0 and not v:hasEnoughGasToRun()
        and btx1 == btx + 1 and v.transmits == btx1,
        "B.check zeroes marked 0% pack and transmits once")

    -- Guard vehicle/startEngine (MP W-key, no args.vehicle) zeroes 0% pack without neutralizing
    local drv = H.player({ name = "wdrv" })
    drv.vehicle, v.driver = v, drv
    p:setContainerContentAmount(25)
    p:getModData().sentKwh = 25
    local args = {}
    local blocked = T.guardCommand("vehicle", "startEngine", drv, args)
    check(blocked == false and args.vehicle == nil and p:getContainerContentAmount() == 0 and not v:hasEnoughGasToRun(),
        "Guard vehicle/startEngine zeroes 0% Tesla pack before vanilla runs and returns false")

    -- SP drive key (no startEngine command there): the forward key clears a 0% pack's charge, another key leaves it.
    -- Either key of a binding counts, and its key with the binding's modifier not yet held (Ctrl+W: W first, then
    -- Ctrl; the controller reads all held keys, the event the one pressed): isKey would refuse it, getKey does not
    local core0, nap0, gsp0 = getCore, getNumActivePlayers, getSpecificPlayer
    local binds = { Forward = { 17, 200, ctrl = true }, Backward = { 31, 208 } }
    getCore = function()
        return {
            getKey = function(_, n) return binds[n] and binds[n][1] or 0 end,
            getAltKey = function(_, n) return binds[n] and binds[n][2] or 0 end,
            isKey = function(_, n, k) local b = binds[n]; return b ~= nil and not b.ctrl and (b[1] == k or b[2] == k) end,
        }
    end
    getNumActivePlayers = function() return 1 end
    getSpecificPlayer = function(i) return i == 0 and drv or nil end
    v.isKeyboardControlled = function() return false end -- the start with a bagged key is test_keys' (issue #22)
    p:setContainerContentAmount(25)
    p:getModData().sentKwh = 25
    T.onDriveKey(30)
    local kept = p:getContainerContentAmount()
    T.onDriveKey(17)
    local byKey = p:getContainerContentAmount()
    p:setContainerContentAmount(25)
    p:getModData().sentKwh = 25
    T.onDriveKey(200)
    check(kept == 25 and byKey == 0 and p:getContainerContentAmount() == 0 and not v:hasEnoughGasToRun(),
        "SP forward key (W of a Ctrl+W binding before Ctrl, or its second key) in a 0% Tesla clears the pack's charge; another key leaves it")
    getCore, getNumActivePlayers, getSpecificPlayer = core0, nap0, gsp0

    H.removeVehicle(v)
end

-- ============================================================================ 3. Wear proportionality, accumulation, floor, multipliers, deep discharge
H.section("battery wear: proportionality (Cybercab vs Semi), accumulation, 1% floor, 0x/2x, deep penalty")
do
    resetSB()
    -- Cybercab (47.6 kWh) vs Semi (822 kWh): discharging 2 nominal packs each (in 0.5-pack chunks, never hitting 0)
    local cc = H.vehicle({ script = "Base.MinidoracatTesla_Cybercab", kwh = 47.6 })
    local sm = H.vehicle({ script = "Base.MinidoracatTesla_Semi", kwh = 822 })
    local cp, sp = B.part(cc), B.part(sm)
    local savedMVM, touched = MinidoracatVehicleManager, {}
    MinidoracatVehicleManager = { Parked = { touch = function(v) touched[v] = (touched[v] or 0) + 1 end } }
    for _ = 1, 4 do
        B.set(cc, cp, B.capacity(cp))
        B.set(cc, cp, B.kwh(cp) - B.nominal(cp) * 0.5)
        B.set(sm, sp, B.capacity(sp))
        B.set(sm, sp, B.kwh(sp) - B.nominal(sp) * 0.5)
    end
    MinidoracatVehicleManager = savedMVM
    check(cp:getCondition() == 98 and sp:getCondition() == 98 and cc.condTx == 2 and sm.condTx == 2,
        "Cybercab (47.6) and Semi (822): discharging 2 nominal packs each wears both 100 -> 98")
    check(touched[cc] == 2 and touched[sm] == 2,
        "each whole point of wear tells VehicleManager's parked guard (MVM.Parked.touch), so it keeps the new condition")
    -- a VehicleManager with Parked.adjust: only the pack's baseline moves, by the points worn (no whole-car touch,
    -- which took other parts' unrestored losses as the new baseline; card #214 item 4)
    local adj, tch = {}, 0
    MinidoracatVehicleManager = { Parked = { touch = function() tch = tch + 1 end,
        adjust = function(car, id, d) adj[#adj + 1] = { car, id, d } end } }
    for _ = 1, 2 do
        B.set(cc, cp, B.capacity(cp))
        B.set(cc, cp, B.kwh(cp) - B.nominal(cp) * 0.5)
    end
    MinidoracatVehicleManager = savedMVM
    check(cp:getCondition() == 97 and #adj == 1 and adj[1][1] == cc and adj[1][2] == "GasTank" and adj[1][3] == -1 and tch == 0,
        "with Parked.adjust: one point worn moves the pack's baseline by -1 (adjust), no touch")
    H.removeVehicle(cc)
    H.removeVehicle(sm)

    -- Fractional accumulation: <1 does not drop/transmit; >=1 drops & transmits; remainder carries
    local v = H.vehicle({ script = "Base.MinidoracatTesla_ModelS", kwh = 100 })
    local p = B.part(v)
    B.set(v, p, 60) -- 0.4 pack -> 0.4 pts
    local c1, t1 = p:getCondition(), v.condTx
    B.set(v, p, 10) -- +0.5 pack -> 0.9 pts
    local c2, t2 = p:getCondition(), v.condTx
    B.set(v, p, 100) -- charging does not wear
    B.set(v, p, 80) -- +0.2 pack -> 1.1 pts -> drops 1, remainder 0.1
    check(c1 == 100 and t1 == 0 and c2 == 100 and t2 == 0
        and p:getCondition() == 99 and v.condTx == 1
        and near(p:getInventoryItem():getModData().wear, 0.1, 1e-6),
        "fractional wear accumulates silently until >= 1, then drops 1, transmits once, keeps 0.1 remainder")

    -- Clamping (B.set to B.kwh) and charging (B.add) and onCharger (B.draw) do not wear, nor a thruster refill a
    -- charging charger pays back (H.applyRefill's free); a refill while charging is stopped is the pack's own
    local wBefore = p:getInventoryItem():getModData().wear
    B.set(v, p, B.kwh(p))
    B.add(v, 50, 100)
    p:getModData().chg = { x = 1, y = 1, z = 0, power = "grid" }
    B.draw(v, p, 50)
    T.Thruster.applyRefill(v, p, { thr = { gas = 0 }, pack = 30, gas = 1, now = 0 })
    local wFree = p:getInventoryItem():getModData().wear
    p:getModData().chg.paused = "stopped"
    T.Thruster.applyRefill(v, p, { thr = { gas = 0 }, pack = 30, gas = 1, now = 0 })
    local wStopped = p:getInventoryItem():getModData().wear
    -- plugged in, any other draw off the pack (a source that ran short, an unplug's generator bill) wears
    p:getModData().chg.paused = nil
    B.set(v, p, B.kwh(p) - 30)
    local wPlain = p:getInventoryItem():getModData().wear
    -- a Cybertruck share at 0 (paused nopower, power kept) or a target below the charge charges nothing back: wears
    -- (round 3 Codex); a target the refill drops below is charged back up to it only
    B.set(v, p, B.capacity(p) * 0.9) -- the draws above left it near empty: a charge, no wear
    p:getModData().chg.paused = "nopower"
    T.Thruster.applyRefill(v, p, { thr = { gas = 0 }, pack = 10, gas = 1, now = 0 })
    local wNoPower = p:getInventoryItem():getModData().wear
    p:getModData().chg.paused = nil
    p:getModData().chg.target = (B.kwh(p) - 5) / B.capacity(p) * 100 -- 5 kWh of the next 10 come back
    T.Thruster.applyRefill(v, p, { thr = { gas = 0 }, pack = 10, gas = 1, now = 0 })
    local wTarget = p:getInventoryItem():getModData().wear
    p:getModData().chg = nil
    local step, nom = 30 / B.nominal(p), B.nominal(p)
    check(near(wFree, wBefore, 1e-9) and near(wStopped, wBefore + step, 1e-6) and near(wPlain, wBefore + 2 * step, 1e-6)
        and near(wNoPower, wPlain + 10 / nom, 1e-6) and near(wTarget, wNoPower + 5 / nom, 1e-6) and p:getCondition() == 99,
        "charging, clamping, powered-charger B.draw and a refill the charger charges back cause zero wear; a refill while "
            .. "stopped or shut out (nopower), the part above the target, and a plain pack draw while plugged in wear")
    -- a Cybertruck's feed while full holds no share (chg.kw 0): the refill is charged back from the next settle while
    -- the truck has some left (C.supplyLeft), else (the others hold it all) it wears; with a share held, no wear
    -- (rounds 4, 5)
    local sl0, left = T.Charge.supplyLeft, 0
    T.Charge.supplyLeft = function(c) return c.sup == 9907 and left or 0 end
    p:getInventoryItem():getModData().wear = 0
    B.set(v, p, B.capacity(p) * 0.9)
    p:getModData().chg = { x = 1, y = 1, z = 0, power = "powershare", sup = 9907, kw = 0, paused = "full", target = 100 }
    T.Thruster.applyRefill(v, p, { thr = { gas = 0 }, pack = 10, gas = 1, now = 0 })
    local wFull0 = p:getInventoryItem():getModData().wear
    left = 11
    T.Thruster.applyRefill(v, p, { thr = { gas = 0 }, pack = 10, gas = 1, now = 0 })
    local wFullLeft = p:getInventoryItem():getModData().wear
    p:getModData().chg.kw, p:getModData().chg.paused, left = 11, nil, 0
    T.Thruster.applyRefill(v, p, { thr = { gas = 0 }, pack = 10, gas = 1, now = 0 })
    T.Charge.supplyLeft = sl0
    check(near(wFull0, 10 / nom, 1e-6) and near(wFullLeft, wFull0, 1e-9) and near(p:getInventoryItem():getModData().wear, wFull0, 1e-9),
        "a refill on a full car fed by a Cybertruck: wears with nothing left to take, not with some left; nor with a share held")
    p:getModData().chg = nil
    -- C.supplyLeft itself: the truck's whole supply with nobody drawing on it, 0 at its discharge limit or not loaded
    local cbk0, ps0, avail = T.Charge.carByKey, T.Powershare, 5
    T.Charge.carByKey = function(k) return k == 9907 and {} or nil end
    T.Powershare = { avail = function() return avail end }
    local sOn = T.Charge.supplyLeft({ sup = 9907, power = "outlet" })
    avail = 0
    local sDry = T.Charge.supplyLeft({ sup = 9907, power = "outlet" })
    avail = 5
    local sGone = T.Charge.supplyLeft({ sup = 9908, power = "outlet" })
    T.Charge.carByKey, T.Powershare = cbk0, ps0
    check(near(sOn, T.OUTLET_KW * T.chargeMul(), 1e-9) and sDry == 0 and sGone == 0,
        "C.supplyLeft: a truck's whole outlet with no draws; 0 at its discharge limit or not loaded")

    -- 1% floor: electrical wear never reaches 0%
    p:setCondition(2)
    p:getInventoryItem():getModData().wear = 0
    for _ = 1, 5 do
        B.set(v, p, B.capacity(p))
        B.set(v, p, 1)
    end
    local txAtFloor = v.condTx
    B.set(v, p, B.capacity(p))
    B.set(v, p, 0) -- even deep discharge at 1% stays at 1%
    check(p:getCondition() == 1 and p:getInventoryItem():getCondition() == 1
        and p:getInventoryItem():getModData().wear == 0 and v.condTx == txAtFloor,
        "electrical wear stops at 1% floor, clears remainder, never hits 0%")

    -- Multiplier 0: neither discharge nor deep discharge wears
    SandboxVars.MinidoracatTesla.BatteryWearMultiplier = 0
    p:setCondition(80)
    p:getInventoryItem():getModData().wear = 0
    p:getInventoryItem():getModData().deep = nil
    B.set(v, p, B.capacity(p))
    B.set(v, p, 0)
    check(p:getCondition() == 80 and p:getInventoryItem():getModData().wear == 0
        and p:getInventoryItem():getModData().deep == nil,
        "BatteryWearMultiplier = 0: no discharge wear and no deep-discharge penalty")

    -- Multiplier 2: doubles discharge wear and deep-discharge penalty
    SandboxVars.MinidoracatTesla.BatteryWearMultiplier = 2
    p:setCondition(80)
    B.set(v, p, 60)
    B.set(v, p, 10) -- 0.5 nominal * 2 = 1.0 pt -> 79
    local afterHalf = p:getCondition()
    B.set(v, p, 0) -- 0.1 * 2 = 0.2 + deep penalty (1 * 2 = 2.0) = 2.2 pts -> 77, rem 0.2
    check(afterHalf == 79 and p:getCondition() == 77 and p:getInventoryItem():getModData().deep == true,
        "BatteryWearMultiplier = 2: 0.5 nominal drops 1, deep discharge adds 2")

    -- Deep discharge penalty fires once until recharged to >= 10% of effective capacity
    SandboxVars.MinidoracatTesla.BatteryWearMultiplier = 1
    p:setCondition(50) -- effective cap = 75 kWh, 10% = 7.5 kWh
    p:getInventoryItem():getModData().wear = 0
    p:getInventoryItem():getModData().deep = nil
    B.set(v, p, 5)
    B.set(v, p, 0) -- 0.05 + 1.0 = 1.05 -> drops 1 (49), rem 0.05, deep=true
    local cDeep1 = p:getCondition()
    local dFlag1 = p:getInventoryItem():getModData().deep
    B.set(v, p, 7) -- 7 < 7.45 (10% of cap at 49%): deep stays true
    local dStill = p:getInventoryItem():getModData().deep
    B.set(v, p, 0) -- +0.07 -> 0.12, NO second deep penalty
    local cDeep2 = p:getCondition()
    B.set(v, p, B.capacity(p) * 0.1) -- 10% clears deep
    local dCleared = p:getInventoryItem():getModData().deep
    B.set(v, p, 0) -- triggers deep penalty again (+0.0745 + 1.0 -> drops 1 to 48)
    check(cDeep1 == 49 and dFlag1 == true and dStill == true and cDeep2 == 49
        and dCleared == nil and p:getCondition() == 48 and p:getInventoryItem():getModData().deep == true,
        "deep-discharge penalty fires once, ignores <10% top-up, resets at >=10% and fires again")

    resetSB()
    H.removeVehicle(v)
end

-- ============================================================================ 4. Protection kit A.minute negative assertion
H.section("battery wear: protection kit does not absorb or restore wear (A.keep)")
do
    resetSB()
    if not (T.Armor and T.Armor.track) then
        if not ISSmashWindow then ISSmashWindow = { complete = function() return true end } end
        H.stub("Vehicles/TimedActions/ISSmashWindow")
        if not IsoObjectChange then IsoObjectChange = { MECHANIC_ACTION_DONE = "MECHANIC_ACTION_DONE" } end
        if not Capability.UseMechanicsCheat then Capability.UseMechanicsCheat = "UseMechanicsCheat" end
        require "MinidoracatTesla/Armor"
    end
    local v = H.vehicle({ script = "Base.MinidoracatTesla_ModelS", kwh = 100 })
    local order = {}
    local function addPart(id, cat, item)
        local p = { id = id, cat = cat, item = item, cond = 100, md = {}, veh = v }
        function p:getId() return self.id end
        function p:getCategory() return self.cat end
        function p:getInventoryItem() return self.item end
        function p:isInventoryItemUninstalled() return self.item == nil end
        function p:getCondition() return self.cond end
        function p:setCondition(c)
            self.cond = math.max(0, math.min(100, math.floor(c)))
            if self.item and self.item.setCondition then self.item:setCondition(self.cond, false) end
        end
        function p:getWindow() return nil end
        function p:getLight() return nil end
        function p:getItemContainer() return nil end
        function p:setModelVisible() end
        v.parts[id] = p
        order[#order + 1] = p
        return p
    end
    local door = addPart("DoorFrontLeft", "door", H.newItem("Base.FrontCarDoor2", 0))
    local armorItem = H.newItem("Base.MinidoracatTesla_ArmorInner", 0)
    local armorPart = addPart("TeslaArmor", "upgrade", armorItem)
    local gas = v.parts.GasTank
    gas.cat = "engine"
    function gas:getCategory() return "engine" end
    function gas:isInventoryItemUninstalled() return self.item == nil end
    function gas:getWindow() return nil end
    function gas:getLight() return nil end
    function gas:getItemContainer() return nil end
    order[#order + 1] = gas
    function v:getPartCount() return #order end
    function v:getPartByIndex(i) return order[i + 1] end
    function v:transmitPartWindow() end
    function v:setNeedPartsUpdate() end
    -- item IDs needed by Armor.lua pass()
    for idx, p in ipairs(order) do
        if p.item then p.item.getID = function() return 7000 + idx end end
    end

    T.Armor.track(v)
    -- Wear 2 full packs -> battery 100 -> 98
    for _ = 1, 4 do
        B.set(v, gas, B.capacity(gas))
        B.set(v, gas, B.kwh(gas) - 50)
    end
    check(gas:getCondition() == 98 and armorPart:getCondition() == 100,
        "after 2 full packs discharged with Inner kit fitted: battery 98, kit untouched at 100")
    T.Armor.minute()
    check(gas:getCondition() == 98 and armorPart:getCondition() == 100,
        "after A.minute(): kit NOT charged and battery NOT restored back to 100")

    -- Pending exterior crash on door + electrical wear: the wear point touches the pack's snapshot alone (A.keep), the
    -- door waits for the kit's minute (after the sentry scan), which heals it and keeps the battery's wear
    door:setCondition(80) -- 20 pts exterior hit not yet settled
    B.set(v, gas, B.capacity(gas))
    B.set(v, gas, B.kwh(gas) - 50)
    B.set(v, gas, B.capacity(gas))
    B.set(v, gas, B.kwh(gas) - 50) -- 1 more point -> 97
    local doorAt, kitAt = door:getCondition(), armorPart:getCondition()
    T.Armor.minute()
    local kitAfter = armorPart:getCondition()
    T.Armor.minute()
    check(gas:getCondition() == 97 and doorAt == 80 and kitAt == 100 and door:getCondition() == 100 and kitAfter < 100
        and armorPart:getCondition() == kitAfter,
        "wear 98 -> 97 with a door hit pending: the door waits for the kit's minute, then healed; the wear is not restored")

    -- A hit takes the pack to 0% before the kit's minute: B.check lets the kit pay first, the charge stays
    B.set(v, gas, 60)
    local kitBefore = armorPart:getCondition()
    gas:setCondition(0)
    B.check(v, gas)
    local kitPaid = armorPart:getCondition()
    check(gas:getCondition() == 97 and near(B.kwh(gas), 60, 1e-6) and kitPaid < kitBefore,
        "pack hit to 0% before the kit settled: B.check has the kit pay the pack, condition back to 97, charge kept, kit paid")
    T.Armor.minute()
    check(armorPart:getCondition() == kitPaid and gas:getCondition() == 97, "the next A.minute does not charge the kit twice")

    -- the kit paid back to a full condition for these (the hits below cost it), put back after them
    local kitSave = armorPart:getCondition()
    armorPart:setCondition(100)
    -- the same through the engine's once-a-second check (CheckEngine.Battery) with a door hit pending: the kit pays the
    -- pack alone, the motor runs; the door waits for the kit's minute (no whole-car settle before the sentry scan)
    B.set(v, gas, 60)
    door:setCondition(80)
    gas:setCondition(0)
    local kitE = armorPart:getCondition()
    local runs = T.CheckEngine.Battery(v, gas)
    check(runs == true and gas:getCondition() == 97 and near(B.kwh(gas), 60, 1e-6) and door:getCondition() == 80
        and armorPart:getCondition() < kitE,
        "CheckEngine on a pack hit to 0% the kit owes: paid back to 97, charge kept, runs; the door hit not settled yet")
    T.Armor.minute()
    check(door:getCondition() == 100 and gas:getCondition() == 97, "the kit's minute puts the door back, the pack stays 97")
    -- a wear point on a pack hit to 1% the kit owes (a refill's loan worn at the cable, Charging.lua clearChg): the kit
    -- pays first and the point counts on the condition it pays back to
    gas:setCondition(1)
    gas:getInventoryItem():getModData().wear = 0.999
    local wornK = B.wearKwh(v, gas, B.nominal(gas) * 0.01)
    check(wornK == 1 and gas:getCondition() == 96, "a wear point on a pack hit to 1% the kit owes: paid back to 97, then 96")
    T.Armor.minute()
    check(gas:getCondition() == 96, "the next A.minute does not put the worn point back")
    gas:setCondition(97)
    T.Armor.keep(v, gas)
    armorPart:setCondition(kitSave)

    -- A hit the kit still owes, then a drain writes the charge before the kit's minute: B.set has the kit pay the pack
    -- back first, the charge is not cut to the smaller pack (round 2 Codex)
    B.set(v, gas, 95) -- nominal 100, 97% -> 98.5 kWh
    local kitPre = armorPart:getCondition()
    gas:setCondition(40) -- 70 kWh while the kit owes it
    B.set(v, gas, B.kwh(gas) - 1)
    local kitHit = armorPart:getCondition()
    check(gas:getCondition() == 97 and near(B.kwh(gas), 94, 1e-6) and kitHit < kitPre,
        "a drain right after a hit the kit owes: the kit pays the pack back first, 95 - 1 = 94 kWh kept, kit paid")
    -- the same at 0% through B.draw (a summon's last leg) and B.add: the charge survives, the draw is counted
    gas:setCondition(0)
    local took = B.draw(v, gas, 2)
    check(gas:getCondition() == 97 and near(took, 2, 1e-6) and near(B.kwh(gas), 92, 1e-6),
        "B.draw on a pack hit to 0% the kit owes: kit pays first, 2 kWh taken off the 94 kept")
    gas:setCondition(50)
    local added = B.add(v, 3, 100)
    check(gas:getCondition() == 97 and near(added, 3, 1e-6) and near(B.kwh(gas), 95, 1e-6),
        "B.add on a pack hit the kit owes: kit pays first, 3 kWh added on the 92 kept")
    T.Armor.minute()
    local kitNow = armorPart:getCondition()
    T.Armor.minute()
    check(armorPart:getCondition() == kitNow and gas:getCondition() == 97, "after A.pay the minute does not pay twice")

    -- another car's A.around (a trailer's part coming off) does not stop this pack being paid; this car's own does:
    -- its fn changes the condition on purpose (round 3 Codex)
    local other = H.vehicle({ script = "Base.MinidoracatTesla_ModelS" })
    gas:setCondition(40)
    T.Armor.around(other, function() B.set(v, gas, B.kwh(gas) - 1) end)
    check(gas:getCondition() == 97 and near(B.kwh(gas), 94, 1e-6), "a drain inside another car's A.around: the kit pays first, 94 kept")
    T.Armor.around(v, function() gas:setCondition(60); B.set(v, gas, B.kwh(gas)) end)
    check(gas:getCondition() == 60 and near(B.kwh(gas), 80, 1e-6), "inside this car's own A.around: its change stands, nothing paid")
    H.removeVehicle(other)
    -- an error in fn: the snapshot is still taken, the guard let go, the error passed on
    local okE = pcall(T.Armor.around, v, function() gas:setCondition(70); error("boom") end)
    gas:setCondition(50)
    B.set(v, gas, B.kwh(gas))
    check(not okE and gas:getCondition() == 70, "fn errors: error passed on, snapshot taken (70), the next drain pays back to it")

    -- A repair finishing on a hit the kit pays back to full: nothing left to repair, no fixItem
    gas:setCondition(100)
    T.Armor.resnap(v)
    gas:setCondition(90)
    local chr = H.player({ name = "kitmech" })
    local bag = {}
    for _ = 1, 3 do bag[#bag + 1] = H.newItem("Base.ElectronicsScrap", 0) end
    local items = { size = function() return #bag end, get = function(_, i) return bag[i + 1] end }
    chr.getInventory = function() return { getItems = function() return items end } end
    local fixer = { getNumberOfUse = function() return 3 end, getFixerName = function() return "Base.ElectronicsScrap" end }
    local calls = 0
    FixingManager.onFix = function() calls = calls + 1 end
    local rep = ISFixVehiclePartAction.complete({ character = chr, vehiclePart = gas, item = gas:getInventoryItem(), fixer = fixer })
    FixingManager.onFix = nil
    check(rep == false and calls == 0 and gas:getCondition() == 100,
        "in-car repair on a hit the kit pays back to full: refused after the kit settles, fixItem not called")

    T.Armor.cars[v:getId()] = nil
    H.removeVehicle(v)
end

-- ============================================================================ 5. 0% + forged chg.power="grid" / "generator" all refused
H.section("battery wear: 0% with forged chg.power='grid' refuses all loads & never writes chg.fed")
do
    resetSB()
    local v = H.vehicle({ script = "Base.MinidoracatTesla_Cybertruck", kwh = 0 })
    function v:getScript() return { getCarModelName = function() return nil end, getName = function() return "MinidoracatTesla_Cybertruck" end } end
    getOnlinePlayers = function() return { size = function() return 0 end } end
    local p = B.part(v)
    p:setCondition(0)
    local md = p:getModData()
    md.chg = { x = 50, y = 50, z = 0, kind = "WallConnector", power = "grid", kw = 11.5, last = H.hours(), target = 100 }
    local owner = H.player({ name = "own0", keys = { [77] = true }, x = 100, y = 100 })
    owner.vehicle, v.driver = nil, nil
    function v:hasPassenger() return self.pax == true end
    function v:getCharacter() return nil end
    function v:setNeedPartsUpdate() end
    function v:shutOff() self.running = false end
    local fridgeItem = H.newItem("Base.MinidoracatTesla_Fridge", 0)
    local food = { _class = "Food", id = 881, age = 1, ft = 0, fr = false, fert = true }
    function food:getID() return self.id end
    function food:getOffAgeMax() return 10 end
    function food:canBeFrozen() return true end
    function food:updateAge() end
    function food:getAge() return self.age end
    function food:setAge(a) self.age = a end
    function food:getFreezingTime() return self.ft end
    function food:setFreezingTime(x) self.ft = x end
    function food:isFrozen() return self.fr end
    function food:setFrozen(b) self.fr = b end
    function food:isFertilized() return self.fert end
    function food:setFertilized(b) self.fert = b end
    local fridgeBox = { getItems = function() return { size = function() return 1 end, get = function() return food end } end }
    v.parts.TeslaFridge = {
        md = {}, item = fridgeItem,
        getId = function() return "TeslaFridge" end,
        getModData = function(s) return s.md end,
        getInventoryItem = function(s) return s.item end,
        getItemContainer = function() return fridgeBox end,
    }
    v.parts.CabinLight = { setLightActive = function() end }
    v.locked = true

    -- onCharger & DC-DC & 12V topUp & B.draw & psAbove
    check(B.onCharger(p) == false, "0% + forged chg.power='grid': B.onCharger is false")
    v:getBattery():getInventoryItem():setUsedDelta(0.2)
    check(B.dcdc(v) == 0 and B.topUp12V(v) == 0 and near(v:getBattery():getInventoryItem():getCurrentUsesFloat(), 0.2),
        "0% + forged grid: DC-DC and topUp12V do nothing")
    check(B.draw(v, p, 5) == 0 and md.chg.fed == nil, "0% + forged grid: B.draw takes 0 and leaves chg.fed nil")
    check(T.psAbove(p) == 0, "0% + forged grid: Cybertruck T.psAbove is 0")

    -- Sentry canArm -> PACK_DEAD; Sentry settle (even with forged generator + explicit freeUntil) turns off without chg.fed
    local okS, whyS = T.Sentry.canArm(owner, v)
    check(not okS and whyS == "PACK_DEAD", "0% + forged grid: Sentry.canArm -> PACK_DEAD")
    md.chg.power = "generator"
    md.sentry = { by = "own0", at = H.hours() - 2, kwh = 0 }
    local inbox0 = #(T.Store.get("inbox").own0 or {})
    T.Sentry.settle(v, H.hours(), H.hours()) -- explicit freeUntil = now
    local inbox1 = #(T.Store.get("inbox").own0 or {})
    check(md.sentry == nil and md.chg.fed == nil and inbox1 == inbox0 + 1,
        "0% + forged generator + freeUntil: Sentry.settle shuts sentry off, notifies owner, chg.fed nil")

    -- Camp canEnable -> PACK_DEAD; active camp shuts off on engine update
    md.chg.power = "grid"
    owner.vehicle, v.driver, v.pax = v, owner, true
    local okC, whyC = T.Camp.canEnable(owner, v)
    check(not okC and whyC == "PACK_DEAD", "0% + forged grid: Camp.canEnable -> PACK_DEAD")
    md.camp = { by = "own0", at = H.hours() }
    T.Camp.onEngineUpdate(v, v.parts.Engine, 1)
    check(md.camp == nil, "0% + forged grid: Camp.onEngineUpdate shuts camp off")

    -- Camp outlet canChargeItem -> PACK_DEAD; chargeItem does nothing & no chg.fed
    md.camp = { by = "own0", at = H.hours() }
    local cell = H.newItem("Base.Battery", 0)
    cell:setUsedDelta(0.2)
    local okO, whyO = T.Camp.canChargeItem(owner, v, cell)
    check(not okO and whyO == "PACK_DEAD", "0% + forged grid: Camp.canChargeItem -> PACK_DEAD")
    md.chg.power = "generator"
    local moved = T.Camp.chargeItem(owner, v, cell, 1)
    check(moved == 0 and near(cell:getCurrentUsesFloat(), 0.2) and md.chg.fed == nil,
        "0% + forged generator: Camp.chargeItem moves 0, item unchanged, chg.fed nil")
    md.camp = nil

    -- Fridge canSet -> PACK_DEAD; active fridge settles off with room-rate aging, egg stays fertilized, no chg.fed
    md.chg.power = "grid"
    local okF, whyF = T.Fridge.canSet(owner, v, "cool")
    check(not okF and whyF == "PACK_DEAD", "0% + forged grid: Fridge.canSet -> PACK_DEAD")
    md.chg.power = "generator"
    v.parts.TeslaFridge.md.fridge = { mode = "freeze", by = "own0", at = H.hours() - 2, items = { ["881"] = { age = 1, ft = 0, fr = false } } }
    local inbox2 = #(T.Store.get("inbox").own0 or {})
    T.Fridge.settle(v, H.hours(), H.hours()) -- explicit freeUntil = now
    local inbox3 = #(T.Store.get("inbox").own0 or {})
    check(v.parts.TeslaFridge.md.fridge == nil and md.chg.fed == nil and inbox3 == inbox2 + 1
        and food.age > 1 and food.fert == true,
        "0% + forged generator + freeUntil: Fridge.settle shuts off, ages at room rate, egg unfrozen, chg.fed nil")
    -- the 20% floor is read after a protection kit pays the pack back (B.repay stands in): 22% of the whole pack less
    -- 3% of running is below 20% of it, though not below 20% of the damaged pack's capacity (as Sentry, round 4 Codex)
    local repayF = B.repay
    B.repay = function(_, q) if q == p and q:getCondition() < 100 then q:setCondition(100); return true end return false end
    md.chg = nil
    local nomF = B.nominal(p)
    p:setCondition(1)
    p:setContainerContentAmount(nomF * 0.22)
    v.parts.TeslaFridge.md.fridge = { mode = "cool", by = "own0", at = H.hours() - nomF * 0.03 / T.Fridge.KW, items = {} }
    T.Fridge.settle(v, H.hours())
    B.repay = repayF
    check(p:getCondition() == 100 and v.parts.TeslaFridge.md.fridge == nil and near(B.kwh(p), nomF * 0.2, 1e-6),
        "Fridge.settle on a pack the kit owes: paid first, the 20% floor on the whole pack switches the fridge off at it")
    p:setCondition(0)
    md.chg = { x = 50, y = 50, z = 0, kind = "WallConnector", power = "generator", kw = 11.5, last = H.hours(), target = 100 }

    -- Thruster H.can -> PACK_DEAD
    local r2 = H.vehicle({ script = "Base.MinidoracatTesla_Roadster2", kwh = 0, running = true })
    function r2:getVehicleTowing() return nil end
    r2.parts.GasTank:setCondition(0)
    r2.driver = owner
    owner.vehicle = r2
    local okH, whyH = T.Thruster.can(owner, r2, "kickflip")
    check(not okH and whyH == "PACK_DEAD", "0% Roadster Rocket: Thruster.can -> PACK_DEAD")

    H.removeVehicle(r2)
    H.removeVehicle(v)
end

-- ============================================================================ 6. Charging: C.plug PACK_DEAD, mid-charge 0% stop + Solar untouched
H.section("battery wear: C.plug PACK_DEAD, mid-charge 0% -> stop (not full), Solar bank untouched")
do
    resetSB()
    local C = T.Charge
    local SYS = SMinidoracatTeslaChargerSystem.instance
    local sqs = {}
    local function k3(x, y, z) return x .. "," .. y .. "," .. z end
    local function mkSq(x, y, z, room)
        local sq = { x = x, y = y, z = z or 0, room = room, objs = {} }
        function sq:getX() return self.x end
        function sq:getY() return self.y end
        function sq:getZ() return self.z end
        function sq:getRoom() return self.room end
        function sq:getBuilding() return self.room and { getDef = function() return self.room end } or nil end
        function sq:isOutside() return self.room == nil end
        function sq:isNoPower() return false end
        function sq:hasGridPower() return false end
        function sq:haveElectricity() return false end
        function sq:getObjects() return { size = function() return #self.objs end, get = function(_, i) return self.objs[i + 1] end } end
        sqs[k3(x, y, z or 0)] = sq
        return sq
    end
    getCell = function() return { getGridSquare = function(_, x, y, z) return sqs[k3(x, y, z or 0)] end } end
    getWorld = function() return { isHydroPowerOn = function() return false end, getWorldAgeDays = function() return 50 end } end
    getOnlinePlayers = function() return { size = function() return 0 end } end
    SandboxVars.ElecShutModifier = 14

    local sq = mkSq(810, 810, 0, {})
    local iso = { sq = sq, sprite = "minidoracat_tesla_01_0" }
    function iso:getSquare() return self.sq end
    function iso:getSprite() local n = self.sprite; return { getName = function() return n end } end
    function iso:setSpriteFromName(n) self.sprite = n end
    function iso:transmitUpdatedSpriteToClients() end
    local lo = SMinidoracatTeslaCharger:new(SYS, { gx_ = 810, gy_ = 810, gz_ = 0 })
    lo:stateFromIsoObject(iso)
    lo.iso = iso
    SYS.objs[k3(810, 810, 0)] = lo

    -- PSR Solar bank fake powering this room's building
    local bankAh = 500
    local origSolar = T.Solar.find
    local origSolarTake = T.Solar.take
    local solarTakes = 0
    T.Solar.find = function()
        return { getModData = function() return { charge = bankAh, maxCapacity = 1000 } end }, { charge = bankAh }
    end
    T.Solar.take = function(_, _, ah) solarTakes = solarTakes + 1; bankAh = bankAh - ah; return ah end

    local v = H.vehicle({ kwh = 10, x = 811.5, y = 811.5 })
    v._class = "BaseVehicle"
    function v:getAttachmentWorldPos(_, out) out._x, out._y = self.x, self.y; return out end
    local p = B.part(v)
    local owner = H.player({ name = "cown", keys = { [77] = true }, x = 811, y = 811 })
    H.setHours(1200)

    -- 0% pack -> C.plug denies PACK_DEAD
    p:setCondition(0)
    H.sent = {}
    C.plug(owner, v, iso)
    check(p:getModData().chg == nil and H.sent[#H.sent] and H.sent[#H.sent].args.reason == "PACK_DEAD",
        "C.plug on 0% pack denies PACK_DEAD and does not plug in")

    -- Plug in healthy pack (50%), then smash to 0% mid-charge -> settle stops ("pack"), NOT "full", Solar bank untouched
    p:setCondition(50)
    B.set(v, p, 10)
    C.plug(owner, v, iso)
    check(p:getModData().chg ~= nil and lo.vid == v:getId(), "healthy 50% pack plugs in cleanly")
    local takesBefore = solarTakes
    local ahBefore = bankAh
    p:setCondition(0) -- damaged mid-charge
    H.setHours(1202)
    C.settle(lo, H.hours())
    check(p:getModData().chg == nil and lo.vid == false and solarTakes == takesBefore and bankAh == ahBefore,
        "pack damaged to 0% mid-charge: C.settle unplugs via C.stop('pack') (not 'full') and PSR Solar bank loses 0 Ah")

    -- C.setStopped when pack hits 0% before command: settles -> unplugs -> returns false, PACK_DEAD cleanly
    p:setCondition(50)
    B.set(v, p, 10)
    C.plug(owner, v, iso)
    p:setCondition(0)
    local okStop, whyStop = C.setStopped(v, true)
    check(not okStop and whyStop == "PACK_DEAD" and p:getModData().chg == nil,
        "C.setStopped on a pack that dropped to 0%: unplugs cleanly and returns false, PACK_DEAD cleanly")

    -- A protection kit paying a hit back (B.repay stood in for) is paid before the settle reads the capacity: the
    -- charge goes up to the target on the whole pack, not to the target on the smaller one (round 3 Codex)
    local repay0 = B.repay
    B.repay = function(_, q) if q == p and q:getCondition() < 100 then q:setCondition(100); return true end return false end
    local gr0, go0 = T.gridReaches, C.gridOffHour -- the grid on for the stretch (its shut-off far off)
    T.gridReaches, C.gridOffHour = function() return true end, function() return 1e9 end
    p:setCondition(100)
    local nom = B.nominal(p)
    B.set(v, p, nom * 0.6)
    C.plug(owner, v, iso)
    p:getModData().chg.target = 90
    p:setCondition(40)
    H.setHours(1212)
    C.settle(lo, H.hours())
    check(p:getCondition() == 100 and near(B.kwh(p), nom * 0.9, 1e-3) and p:getModData().chg.paused == "full",
        "C.settle on a pack the kit owes: paid first, charged to 90% of the whole pack, then full")
    -- a refill that wears a point in the same settle (settleAir) shrinks the target with the pack: read after it, the
    -- charge stops at the new target and reads full (round 4 Codex)
    local repayStub = B.repay
    B.repay = repay0
    local hs0, hc0 = T.Thruster.settle, T.Thruster.conf
    T.Thruster.conf = function() return true end
    T.Thruster.settle = function(_, q) q:setCondition(q:getCondition() - 1) end
    p:setContainerContentAmount(nom * 0.85)
    H.setHours(1214)
    C.settle(lo, H.hours())
    T.Thruster.settle, T.Thruster.conf, B.repay = hs0, hc0, repayStub
    check(p:getCondition() == 99 and near(B.kwh(p), B.capacity(p) * 0.9, 1e-3) and p:getModData().chg.paused == "full",
        "C.settle with a refill wearing a point: the target read after it, charged to 90% of the smaller pack, full")
    -- a wear point booked after the charge (the standby, the loads: settleSentry stands in) shrinks the target too: a
    -- charge between the new and the old target reads full (round 5 Grok)
    local fr0 = T.Fridge
    B.repay = repay0
    T.Fridge = { settleAll = function(car) local q = B.part(car); q:setCondition(q:getCondition() - 1) end }
    local c99, c98 = B.capacity(p), B.nominal(p) * (1 - T.capLoss() * 0.02)
    p:setContainerContentAmount(0.9 * (c99 + c98) / 2)
    C.settle(lo, H.hours()) -- no time since the last settle: nothing charged
    T.Fridge, B.repay = fr0, repayStub
    check(p:getCondition() == 98 and p:getModData().chg.paused == "full",
        "C.settle with a wear point booked after the charge: between the new and the old target reads full")
    -- a thruster refill's loan (chg.loan, card #214 item 1): the charge pays it off and it wears nothing; what the
    -- charger does not charge back (no power at the next settle, the cable gone) is worn then
    B.repay = repay0
    local sf0 = T.Solar.find
    T.Solar.find = function() return nil end
    local function wearNow() return p:getInventoryItem():getModData().wear or 0 end
    local function refill(kwh) T.Thruster.applyRefill(v, p, { thr = { gas = 0 }, pack = kwh, gas = 1, now = 0 }) end
    local nomL, chgL = B.nominal(p), p:getModData().chg
    B.set(v, p, B.capacity(p) * 0.9) -- at its 90% target
    p:getInventoryItem():getModData().wear = 0 -- that write was a discharge: start from no wear
    refill(4)
    local loanFull = chgL.loan
    H.setHours(1216)
    C.settle(lo, H.hours())
    check(near(loanFull, 4, 1e-6) and chgL.loan == nil and near(B.kwh(p), B.capacity(p) * 0.9, 1e-3) and near(wearNow(), 0, 1e-9),
        "a refill on a full car on the grid: 4 kWh lent (chg.loan), charged back at the next settle, no wear")
    B.set(v, p, B.capacity(p) * 0.5)
    p:getInventoryItem():getModData().wear = 0
    C.settle(lo, H.hours()) -- no time passed: charging from now on
    refill(4)
    H.setHours(1216.1)
    C.settle(lo, H.hours())
    local loanLeft = chgL.loan
    check(loanLeft and loanLeft > 0 and loanLeft < 4 and chgL.paused == nil and near(wearNow(), 0, 1e-9),
        "a loan partly charged back while charging goes on: the rest stays lent (" .. tostring(loanLeft) .. "), no wear")
    T.gridReaches = function() return false end
    H.setHours(1216.2)
    C.settle(lo, H.hours())
    check(chgL.loan == nil and chgL.paused == "nopower" and near(wearNow(), (loanLeft or 0) / nomL, 1e-6),
        "the power gone at the next settle (nopower): what was not charged back is worn as a discharge")
    T.gridReaches = function() return true end
    H.setHours(1216.3)
    C.settle(lo, H.hours())
    p:getInventoryItem():getModData().wear = 0
    refill(3)
    C.stop(lo, v, "tooFar")
    check(p:getModData().chg == nil and near(wearNow(), 3 / nomL, 1e-6), "a loan still owed when the cable goes (tooFar): worn")
    -- the rest of the loan's paths, each on a fresh plug at 50% on the grid (charging)
    local function plugAt(frac)
        B.set(v, p, B.capacity(p) * frac)
        C.plug(owner, v, iso)
        local chg = p:getModData().chg
        chg.target = 90
        C.settle(lo, H.hours())
        p:getInventoryItem():getModData().wear = 0
        return chg
    end
    H.setHours(1220)
    local chgA = plugAt(0.5)
    refill(2)
    refill(3)
    local twoRefills = chgA.loan
    C.setStopped(v, true)
    check(near(twoRefills, 5, 1e-6) and chgA.loan == nil and chgA.paused == "stopped" and near(wearNow(), 5 / nomL, 1e-6),
        "two refills add up (5 kWh lent); the charge stopped: the loan worn at once")
    C.setStopped(v, false)
    H.setHours(1240)
    C.settle(lo, H.hours())
    check(chgA.loan == nil and near(wearNow(), 5 / nomL, 1e-6), "the charge resumed: nothing more worn")
    p:getInventoryItem():getModData().wear = 0
    refill(4) -- at the 90% target
    C.settle(lo, H.hours())
    local stillLent = chgA.loan
    chgA.target, chgA.paused = 50, nil
    C.settle(lo, H.hours())
    check(near(stillLent, 4, 1e-6) and chgA.loan == nil and chgA.paused == "full" and near(wearNow(), 4 / nomL, 1e-6),
        "a refill at the target, then the target lowered below the charge: full, the loan worn")
    C.stop(lo, v, "unplug")
    H.setHours(1241)
    plugAt(0.5)
    refill(4)
    C.stop(lo, v, "unplug")
    check(p:getModData().chg == nil and near(wearNow(), 4 / nomL, 1e-6), "unplugged right after a refill: the loan worn once")
    H.setHours(1242)
    plugAt(0.5)
    refill(4)
    H.setHours(1245)
    C.stop(lo, v, "unplug")
    check(p:getModData().chg == nil and near(wearNow(), 0, 1e-9), "unplugged 3 h after a refill: charged back, nothing worn")
    -- the sentry booking throws at the cable: the loan is booked on its own and still worn
    H.setHours(1246)
    plugAt(0.5)
    refill(4)
    local frT, seT = T.Fridge, T.Sentry
    T.Fridge, T.Sentry = nil, { settle = function() error("sentry boom") end }
    C.stop(lo, v, "tooFar")
    T.Fridge, T.Sentry = frT, seT
    check(p:getModData().chg == nil and near(wearNow(), 4 / nomL, 1e-6), "the sentry booking throws at the cable: the loan still worn")
    -- wear off (multiplier 0) at the refill: nothing lent, so turning it on before the cable goes wears nothing
    H.setHours(1247)
    plugAt(0.5)
    local wm0 = T.wearMul
    T.wearMul = function() return 0 end
    refill(4)
    local lentOff = p:getModData().chg.loan
    T.wearMul = wm0
    C.stop(lo, v, "tooFar")
    check(lentOff == nil and near(wearNow(), 0, 1e-9), "a refill with wear off: nothing lent, wear turned on before the cable goes: none")
    -- the loan worn on no power crosses a point: the target on the smaller pack is met, so full (not no power)
    H.setHours(1248)
    local chgX = plugAt(0.9)
    B.set(v, p, B.capacity(p) * 0.9 - 0.05)
    p:getInventoryItem():getModData().wear = 0.999
    chgX.loan = 0.2
    local cX = p:getCondition()
    T.gridReaches = function() return false end
    C.settle(lo, H.hours())
    T.gridReaches = function() return true end
    check(p:getCondition() == cX - 1 and chgX.loan == nil and chgX.paused == "full",
        "a loan worn on no power that wears a point: the lower target is met, full")
    C.stop(lo, v, "unplug")
    -- the booking throws (a VehicleManager adjust error, say): the loan is cleared first, so it is not worn again
    H.setHours(1249)
    local chgE = plugAt(0.5)
    chgE.loan = 4
    local wk0 = B.wearKwh
    B.wearKwh = function() error("wear boom") end
    T.gridReaches = function() return false end
    local okE = pcall(C.settle, lo, H.hours())
    B.wearKwh = wk0
    T.gridReaches = function() return true end
    local loanE, wE = chgE.loan, wearNow()
    C.settle(lo, H.hours())
    C.stop(lo, v, "unplug")
    check(not okE and loanE == nil and near(wearNow(), wE, 1e-9),
        "the loan booking throws in the settle: the loan already cleared, the next settle and the cable wear nothing more")
    -- the real path: a Roadster Rocket's tank refilled in the charge settle (C.settle -> settleAir -> Thruster.lua)
    local r = H.vehicle({ script = "Base.MinidoracatTesla_Roadster2", kwh = 10, x = 811.5, y = 811.5 })
    r._class = "BaseVehicle"
    function r:getAttachmentWorldPos(_, out) out._x, out._y = self.x, self.y; return out end
    function r:getVehicleTowing() return nil end
    local rp = B.part(r)
    local nomR = B.nominal(rp)
    local function rWear() return rp:getInventoryItem():getModData().wear or 0 end
    B.set(r, rp, B.capacity(rp) * 0.9)
    H.setHours(1300)
    C.plug(owner, r, iso)
    local chgR = rp:getModData().chg
    C.settle(lo, H.hours())
    rp:getInventoryItem():getModData().wear = 0
    rp:getModData().thr = { gas = 0, at = H.hours() }
    H.setHours(1301)
    C.settle(lo, H.hours())
    local lentR = chgR.loan
    H.setHours(1311)
    C.settle(lo, H.hours())
    check(lentR and lentR > 0 and chgR.loan == nil and near(B.pct(rp), 90, 0.01) and near(rWear(), 0, 1e-9),
        "a Roadster Rocket refilling at the charger (settleAir): " .. tostring(lentR) .. " kWh lent, charged back to 90%, no wear")
    rp:getModData().thr = { gas = 0, at = H.hours() }
    T.gridReaches = function() return false end
    H.setHours(1312)
    C.settle(lo, H.hours())
    T.gridReaches = function() return true end
    check(chgR.loan == nil and chgR.paused == "nopower" and near(rWear(), 40 / nomR, 1e-3),
        "the power gone before the next refill: that refill worn when the settle finds no power (" .. rWear() .. ")")
    C.stop(lo, r, "unplug")
    H.removeVehicle(r)
    T.Solar.find, B.repay = sf0, repayStub
    -- the car's loads a source could not pay come off a pack the kit owes (here a hit to 0%: it reads 0 kWh) with the
    -- debt below 0 kept for B.set to move (C.payFed unclamped)
    p:getModData().chg = nil
    B.set(v, p, 10)
    p:setCondition(0)
    local chgF = { fed = 2 }
    C.payFed(v, p, chgF, nil, nil, 1)
    check(p:getCondition() == 100 and near(B.kwh(p), 8, 1e-6) and chgF.fed == nil,
        "C.payFed on a pack hit to 0% the kit owes: paid first, 10 - 2 = 8 kept (not 10)")
    B.repay, T.gridReaches, C.gridOffHour = repay0, gr0, go0

    T.Solar.find, T.Solar.take = origSolar, origSolarTake
    SYS.objs[k3(810, 810, 0)] = nil
    H.removeVehicle(v)
end

-- ============================================================================ 7. Pre-durability save migration
H.section("battery wear: pre-durability migration (md.dur = 1)")
do
    resetSB()
    -- Legacy save with 0% pack and 40 kWh charge: lifted to 1%, charge survives, marked dur = 1
    local old0 = H.vehicle({ legacy = true, kwh = 40 })
    local p0 = B.part(old0)
    p0:setCondition(0)
    old0.condTx, old0.transmits = 0, 0
    H.fire("OnSpawnVehicleEnd", old0)
    check(p0:getCondition() == 1 and p0:getContainerContentAmount() == 40
        and p0:getModData().dur == 1 and old0.condTx == 1 and old0.transmits == 1,
        "legacy 0% pack on load: lifted to 1%, 40 kWh charge preserved, md.dur = 1, synced once")

    -- Reloading again: migration does NOT re-run or re-transmit
    H.fire("OnSpawnVehicleEnd", old0)
    check(old0.condTx == 1 and old0.transmits == 1, "marked car reloaded: no second migration or transmit")

    -- Once marked, dropping to 0% later is NOT lifted back; charge is zeroed
    p0:setCondition(0)
    p0:getModData().sentKwh = 40
    H.fire("OnSpawnVehicleEnd", old0)
    check(p0:getCondition() == 0 and p0:getContainerContentAmount() == 0 and old0.condTx == 1,
        "marked car dropping to 0% later: stays 0%, charge zeroed")

    -- Legacy healthy pack (50%): marked without lifting or condTx
    local old50 = H.vehicle({ legacy = true, kwh = 30 })
    local p50 = B.part(old50)
    p50:setCondition(50)
    old50.condTx, old50.transmits = 0, 0
    H.fire("OnSpawnVehicleEnd", old50)
    check(p50:getCondition() == 50 and p50:getModData().dur == 1 and old50.condTx == 0 and old50.transmits == 1,
        "legacy 50% pack: marked dur = 1, condition untouched, no condTx")

    H.removeVehicle(old0)
    H.removeVehicle(old50)
end

-- ============================================================================ 8. Repair: in-car (ISFixVehiclePartAction) & inventory (ISFixAction)
H.section("battery wear: repair (in-car ISFixVehiclePartAction & inventory ISFixAction)")
do
    resetSB()
    local chr = H.player({ name = "mech" })
    -- MinidoracatTesla_FixPack's first fixer (3 electronics scrap), in the main inventory
    local fixer = { getNumberOfUse = function() return 3 end, getFixerName = function() return "Base.ElectronicsScrap" end }
    local bag = {}
    for _ = 1, 3 do bag[#bag + 1] = H.newItem("Base.ElectronicsScrap", 0) end
    local items = { size = function() return #bag end, get = function(_, i) return bag[i + 1] end }
    chr.getInventory = function() return { getItems = function() return items end } end
    local v = H.vehicle({ script = "Base.MinidoracatTesla_ModelS", kwh = 50 }) -- nominal 100
    local p = B.part(v)
    local it = p:getInventoryItem()

    -- In-car: 0% refused, FixingManager.fixItem not called
    local fixCalls = 0
    FixingManager.onFix = function(item) fixCalls = fixCalls + 1; item:setCondition(item:getCondition() + 20, false) end
    p:setCondition(0)
    local a0 = { character = chr, vehiclePart = p, item = it, fixer = fixer }
    check(ISFixVehiclePartAction.complete(a0) == false and fixCalls == 0 and p:getCondition() == 0,
        "in-car repair at 0%: returns false, fixItem not called")

    -- In-car: 1% failure drops item to 0 + broken -> floored back to 1, broken cleared, synced
    FixingManager.onFix = function(item) fixCalls = fixCalls + 1; item:setCondition(item:getCondition() - 1, false) end
    p:setCondition(1)
    v.condTx, v.itemTx, v.partStats, v.bulletStats = 0, 0, 0, 0
    local a1 = { character = chr, vehiclePart = p, item = it, fixer = fixer }
    check(ISFixVehiclePartAction.complete(a1) == true and fixCalls == 1
        and p:getCondition() == 1 and it:getCondition() == 1 and it.broken == false
        and v.condTx == 1 and v.itemTx == 1 and v.partStats == 1 and v.bulletStats == 1 and a1.vanillaDone == nil,
        "in-car repair failure at 1%: floors at 1%, clears broken, updates & transmits part/item")

    -- In-car: success (50% -> 70%) clamps oversized raw content to new effective capacity (85 kWh) with zero wear
    FixingManager.onFix = function(item) fixCalls = fixCalls + 1; item:setCondition(70, false) end
    p:setCondition(50)
    p:setContainerContentAmount(95) -- above 70%'s effective 85 kWh
    it:getModData().wear = 0
    local a2 = { character = chr, vehiclePart = p, item = it, fixer = fixer }
    check(ISFixVehiclePartAction.complete(a2) == true and p:getCondition() == 70 and it:getCondition() == 70
        and near(p:getContainerContentAmount(), 85, 1e-6) and it:getModData().wear == 0,
        "in-car repair success (50 -> 70%): clamps content to new effective capacity (85 kWh), zero wear")

    -- In-car refusals before fixItem: full condition, another pack swapped in mid-action, materials gone mid-action
    fixCalls = 0
    p:setCondition(100)
    local full = ISFixVehiclePartAction.complete({ character = chr, vehiclePart = p, item = it, fixer = fixer })
    p:setCondition(60)
    local swapped = ISFixVehiclePartAction.complete({ character = chr, vehiclePart = p,
        item = H.newItem("Base.MinidoracatTesla_ModelSBattery", 100), fixer = fixer })
    table.remove(bag)
    local short = ISFixVehiclePartAction.complete({ character = chr, vehiclePart = p, item = it, fixer = fixer })
    check(full == false and swapped == false and short == false and fixCalls == 0 and p:getCondition() == 60,
        "in-car repair refused at 100%, on a pack swapped in, and with 2 of 3 scrap left: fixItem not called")
    bag[#bag + 1] = H.newItem("Base.ElectronicsScrap", 0)

    -- In-car: non-Tesla GasTank passes through to vanilla
    local van = H.vehicle({ script = "Base.CarNormal" })
    local av = { character = chr, vehiclePart = van.parts.GasTank, item = van.parts.GasTank:getInventoryItem() }
    check(ISFixVehiclePartAction.complete(av) == true and av.vanillaDone == true,
        "in-car repair on non-Tesla GasTank runs vanilla complete")

    -- Inventory repair (ISFixAction): 0% refused
    local loose = H.newItem("Base.MinidoracatTesla_SemiBattery", 822)
    fixCalls = 0
    FixingManager.onFix = function(item) fixCalls = fixCalls + 1; item:setCondition(item:getCondition() - 1, false) end
    loose:setCondition(0, false)
    check(ISFixAction.complete({ character = chr, item = loose, fixer = fixer }) == false and fixCalls == 0,
        "inventory repair of 0% Tesla pack: returns false, fixItem not called")

    -- Inventory repair: 1% failure floored back to 1% + synced
    loose:setCondition(1, false)
    loose.syncs = 0
    check(ISFixAction.complete({ character = chr, item = loose, fixer = fixer }) == true
        and loose:getCondition() == 1 and loose.broken == false and loose.syncs == 1,
        "inventory repair failure at 1%: floors at 1%, clears broken, calls syncItemFields")

    -- Inventory repair: materials gone mid-action refused before fixItem
    table.remove(bag)
    fixCalls = 0
    check(ISFixAction.complete({ character = chr, item = loose, fixer = fixer }) == false and fixCalls == 0,
        "inventory repair with 2 of 3 scrap left: returns false, fixItem not called")
    bag[#bag + 1] = H.newItem("Base.ElectronicsScrap", 0)

    -- Inventory repair: non-Tesla item at 1% failure is NOT floored (vanilla behavior)
    local axe = H.newItem("Base.Axe", 0)
    axe:setCondition(1, false)
    local axAct = { character = chr, item = axe }
    check(ISFixAction.complete(axAct) == true and axe:getCondition() == 0 and axe.broken == true and axAct.vanillaDone == true,
        "inventory repair on non-Tesla item runs vanilla untouched (1% failure -> 0%)")

    FixingManager.onFix = savedG.onFix
    H.removeVehicle(van)
    H.removeVehicle(v)
end

-- Restore globals & sandbox
SandboxVars.MinidoracatTesla.BatteryWearMultiplier = savedSB.wear
SandboxVars.MinidoracatTesla.BatteryCapacityLoss = savedSB.loss
SandboxVars.ElecShutModifier = savedSB.elec
SandboxVars.GeneratorFuelConsumption = savedSB.gfc
getCell = savedG.getCell
getWorld = savedG.getWorld
getOnlinePlayers = savedG.getOnlinePlayers
getSandboxOptions = savedG.getSandboxOptions
FixingManager.onFix = savedG.onFix
