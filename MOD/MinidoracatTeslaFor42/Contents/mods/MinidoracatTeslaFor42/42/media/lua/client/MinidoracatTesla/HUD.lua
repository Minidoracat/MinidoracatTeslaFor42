-- Tesla-style dashboard strip. Replaces the vanilla ISVehicleDashboard while the local driver sits in a Tesla.
-- Design and sources: .claude/skills/tesla-dev/references/hud.md
--   update()    10 Hz (UIManager.java:515-520): reads the car into self.st, rebuilds the quad list only on change.
--   prerender() no game reads, no allocation: one atlas texture, one DrawSubTextureRGBA per quad, then <=3 texts
--               (the pill's two lines, the Chill badge).
--   render()    only while the mouse is over a quick key, the power key or a door on the car picture: highlight + help.
require "ISUI/ISUIElement"
require "Vehicles/ISUI/ISVehicleDashboard"
require "MinidoracatTesla/Core"
require "MinidoracatTesla/HUDAtlas"
require "MinidoracatTesla/Liftgate"
require "MinidoracatTesla/Units"

local T = MinidoracatTesla
local U = T.Units
local HUD = ISUIElement:derive("MinidoracatTeslaHUD")
T.HUD = HUD
local huds = {} -- [playerNum] = HUD

-- design units at S = 1 (font size 1x: Small = 19 px). Four quick keys right-aligned at R_EDGE; their left edge (312)
-- is where the car picture's clickable zones end, so the strip is exactly as wide as that needs (2026-10-26: the
-- liftgate key went, the car picture's tail opens the liftgate; 552 -> 506).
local W, PADX, R_EDGE = 506, 16, 490
local GEAR_X, GEAR_Y, SPD_Y = 33, 12, 36
local PM_X, PM_W, PM_H = 18, 4, 62
local CAR_X, CAR_Y = 172, 14
-- power key (2026-10-27): after the gear row, 8 left of the car picture, centred on the gear row; above the speed
-- digits (y >= 36), so the strip keeps its 506 width (AutoDrive's FSD card lines up with it)
local PWR_X, PWR_Y, PWR = 136, 5, 28
local KEY, KEY_GAP = 40, 6
local KEYS_Y = 60
local MSG_Y, MSG_H, MSG_MINW, MSG_MAXW = 108, 30, 312, 474
local H_NOMSG = 112
local LOW_PCT = 20
local DOORS = { "DoorFrontLeft", "DoorFrontRight", "DoorRearLeft", "DoorRearRight", "TrunkDoor", "DoorRear", "EngineDoor",
    "TrunkTonneau", "SoftTop", "TeslaWing" }
-- door overlay sprites; a car whose doors sit elsewhere has its own, door_<kind>_<model> (build_atlas.py DOOR_GEOM)
local DOOR_SPR = { "door_FL", "door_FR", "door_RL", "door_RR", "door_TR", "door_TR", "door_HD", "door_TN", "door_ST",
    "door_WG" }
local POW2 = { 1, 2, 4, 8, 16, 32, 64, 128, 256, 512 }
-- clickable car picture, per car model (Core.lua Specs model; sprite car_<model>, scripts/hud/build_atlas.py):
-- { DOORS index, x0, y0, x1, y1 } in design units from the car sprite's top-left (150x85, nose right, left side up;
-- build_atlas.py draws at 150/170 px per viewBox unit). Rear doors end at the B-pillar seam (x 69), the front doors
-- and the frunk lid split the windscreen; x 140 is where the quick keys start. The Model Y's liftgate carries the rear
-- glass (x 0-45). The Model 3's trunk lid ends at its seam (viewBox 40 = x 35), its rear doors start where their
-- outline is drawn (viewBox 56 = x 49), and the rear glass between (viewBox 43-56, fixed in the body) opens nothing.
-- The Cybertruck: the tailgate behind the bed (x 0-14), the tonneau over the bed (to its front wall, viewBox 56.4 =
-- x 51), the rear glass (x 51-55) opens nothing, the doors split at viewBox 87 (x 77), the front doors end at the
-- frunk lid (viewBox 118 = x 104). The Model S: the liftgate with the rear glass back from its roof hinge (viewBox
-- 48.4 = x 42), the doors split at viewBox 76.4 (x 67), the front doors end at the windscreen's foot (viewBox 105.3 = x 93).
-- The Model X: the liftgate with its rear glass (x 0-44, its seam at viewBox 49.9), the falcon wing doors (DoorRearLeft
-- / DoorRearRight) from that seam to the B-pillar (viewBox 85 = x 75), split at the roof's spine like the other cars'
-- rear doors (an open one is drawn raised, door_RL_ModelX / door_RR_ModelX), the front doors to the windscreen's foot
-- at the frunk lid (viewBox 120 = x 106). The Model Y L: the Model Y's front, its longer tail's liftgate with the rear
-- glass back from viewBox 46.4 (x 41), the rear doors from there to the B-pillar (x 69).
-- The Roadster (a shorter car at the same scale, nose on the Model Y's): the trunk lid back from viewBox 51.2 (x 45),
-- the doors from viewBox 80.3 to 110.2 (x 71-97) on the car's sides, the soft top between them over the seats (its
-- roof viewBox y 34-62.3 = y 30-55, along the doors), the hood from the doors' front edge (x 97, the windscreen split
-- as on the Model Y). The rear deck between the trunk lid and the doors (x 45-71) opens nothing.
-- The Cybercab (build_atlas.py car_cybercab, on the built body): the trunk lid from the roof's end (viewBox 65.2 =
-- x 57.1), the doors from viewBox 77.0 to 115.0 (x 67.4-100.6), split at the roof's spine like the other cars' doors;
-- the rear quarter (x 57.1-67.4) and the hood (no front trunk, T.hasFrunk) open nothing.
-- The Semi (build_atlas.py car_semi, on the built body; a tractor: its cab and the drive axles behind it fill the
-- picture at 19.6 viewBox units per metre): its two cab doors from their rear seam (viewBox 100.7 = x 88.9), where
-- they hinge, to the windscreen's corners (viewBox 131.2 = x 115.8), split at the roof's spine like the other cars'
-- doors; nothing else opens (no frunk, no trunk: T.hasTrunk). Its seats and wheels are no zones (zones are doors).
-- The Roadster Rocket (build_atlas.py car_roadster2, on the built body):
-- the wing over the tail to its front edge (viewBox 48.5 = x 43), the trunk lid behind the seat from there to the
-- doors (x 71), the doors as the Roadster's (x 71-97) split at the spine like the other cars' doors; the hood (no front
-- trunk, T.hasFrunk) opens nothing.
local ZONES = {
    ModelY = {
        { 5, 0, 0, 45, 85 }, { 3, 45, 0, 69, 42.5 }, { 4, 45, 42.5, 69, 85 },
        { 1, 69, 0, 97, 42.5 }, { 2, 69, 42.5, 97, 85 }, { 7, 97, 0, 140, 85 },
    },
    Model3 = {
        { 5, 0, 0, 35, 85 }, { 3, 49, 0, 69, 42.5 }, { 4, 49, 42.5, 69, 85 },
        { 1, 69, 0, 97, 42.5 }, { 2, 69, 42.5, 97, 85 }, { 7, 97, 0, 140, 85 },
    },
    Cybertruck = {
        { 5, 0, 0, 14, 85 }, { 8, 14, 0, 51, 85 }, { 3, 55, 0, 77, 42.5 }, { 4, 55, 42.5, 77, 85 },
        { 1, 77, 0, 104, 42.5 }, { 2, 77, 42.5, 104, 85 }, { 7, 104, 0, 140, 85 },
    },
    ModelS = {
        { 5, 0, 0, 42, 85 }, { 3, 42, 0, 67, 42.5 }, { 4, 42, 42.5, 67, 85 },
        { 1, 67, 0, 93, 42.5 }, { 2, 67, 42.5, 93, 85 }, { 7, 93, 0, 140, 85 },
    },
    ModelX = {
        { 5, 0, 0, 44, 85 }, { 3, 44, 0, 75, 42.5 }, { 4, 44, 42.5, 75, 85 },
        { 1, 75, 0, 106, 42.5 }, { 2, 75, 42.5, 106, 85 }, { 7, 106, 0, 140, 85 },
    },
    ModelYL = {
        { 5, 0, 0, 41, 85 }, { 3, 41, 0, 69, 42.5 }, { 4, 41, 42.5, 69, 85 },
        { 1, 69, 0, 97, 42.5 }, { 2, 69, 42.5, 97, 85 }, { 7, 97, 0, 140, 85 },
    },
    Roadster = {
        { 5, 0, 0, 45, 85 }, { 1, 71, 0, 97, 30 }, { 9, 71, 30, 97, 55 }, { 2, 71, 55, 97, 85 },
        { 7, 97, 0, 140, 85 },
    },
    Cybercab = {
        { 5, 0, 0, 57.1, 85 }, { 1, 67.4, 0, 100.6, 42.5 }, { 2, 67.4, 42.5, 100.6, 85 },
    },
    Roadster2 = {
        { 10, 0, 0, 49.5, 85 }, { 5, 49.5, 0, 72.7, 85 }, { 1, 72.7, 0, 99.2, 42.5 }, { 2, 72.7, 42.5, 99.2, 85 },
    },
    Semi = {
        { 1, 88.9, 0, 115.8, 42.5 }, { 2, 88.9, 42.5, 115.8, 85 },
    },
}
-- where the charge bolt sits on the car picture (design units from its top-left): over the charge port, the Semi's on
-- its left side behind the cab (build_atlas.py car_semi, viewBox 67.0 = x 59.1); the cars' ports are at their tail
local BOLT_AT = { Semi = { 50, 1 } }
local BOLT_TAIL = { 2, -4 }
-- what a tractor tows, drawn over its top view while hitched (tow_<model>, build_atlas.py), by the trailer's script
local TOWS = { Semi = "Base.MinidoracatTesla_SemiTrailer" }
HUD.ZONES = ZONES
local PART_KEY = {} -- vanilla part-name keys; the tip maps them through T.partNameKey (this car's Tesla names)
for i = 1, #DOORS do PART_KEY[i] = "IGUI_VehiclePart" .. DOORS[i] end

local function rgb(hex)
    return { tonumber(hex:sub(2, 3), 16) / 255, tonumber(hex:sub(4, 5), 16) / 255, tonumber(hex:sub(6, 7), 16) / 255 }
end
local C = {
    bg = rgb("#121417"), surface = rgb("#1E2227"), track = rgb("#2E343B"), text = rgb("#F3F5F7"),
    text2 = rgb("#AEB6BF"), text3 = rgb("#8E98A3"), accent = rgb("#5B8CFF"), accentFill = rgb("#3E6AE1"),
    ok = rgb("#3DD68C"), warn = rgb("#F5B544"), danger = rgb("#FF6B6B"), red = rgb("#EC1C24"), white = { 1, 1, 1 },
}
HUD.C = C
-- digit sets as 0-based arrays (built once at load; the generated file stores flat names)
for _, A in pairs(T.HUDAtlas) do
    for _, set in ipairs({ "big", "mid", "sm" }) do
        local t = {}
        for d = 0, 9 do t[d] = A[set .. "_" .. d] end
        A[set] = t
    end
end
local GEARS = { "P", "R", "N", "D" }
local KEYS = { "headlight", "heater", "radio", "tent" }
local NKEYS = #KEYS
-- hover help per quick key (translation keys); camp depends on its state
local TIPS = { "IGUI_MinidoracatTesla_Tip_Headlight", "IGUI_MinidoracatTesla_Tip_Heater", "IGUI_MinidoracatTesla_Tip_Radio" }
local TIP_OPEN, TIP_CLOSE = "IGUI_MinidoracatTesla_Tip_DoorOpen", "IGUI_MinidoracatTesla_Tip_DoorClose" -- %1 = part name
local TIP_WING_UP, TIP_WING_DOWN = "IGUI_MinidoracatTesla_Tip_WingUp", "IGUI_MinidoracatTesla_Tip_WingDown" -- raised, not opened
local TIP_ON, TIP_OFF = "IGUI_MinidoracatTesla_Tip_PowerOn", "IGUI_MinidoracatTesla_Tip_PowerOff"

-- ---------------------------------------------------------------- quad list helpers
local function quad(self, sx, sy, sw, sh, x, y, w, h, c, a)
    local L, n = self.L, self.n
    L[n + 1] = sx; L[n + 2] = sy; L[n + 3] = sw; L[n + 4] = sh
    L[n + 5] = math.floor(x + 0.5); L[n + 6] = math.floor(y + 0.5); L[n + 7] = w; L[n + 8] = h
    L[n + 9] = c[1]; L[n + 10] = c[2]; L[n + 11] = c[3]; L[n + 12] = a
    self.n = n + 12
    return n + 12 -- index of the alpha slot (for pulses)
end
local function spr(self, e, x, y, c, a, ...)
    local scale = ...
    local f = self.f * (scale or 1)
    return quad(self, e[1], e[2], e[3], e[4], x + e[5] * f, y + e[6] * f, e[3] * f, e[4] * f, c, a or 1)
end
local function rect(self, x, y, w, h, c, a)
    local e = self.A.solid
    quad(self, e[1], e[2], e[3], e[4], x, y, w, h, c, a or 1)
end
local function rrect(self, x, y, w, h, r, c, a)
    local e = self.A.round
    local hx = e[3] / 2
    r = math.floor(r + 0.5); x = math.floor(x + 0.5); y = math.floor(y + 0.5)
    w = math.floor(w + 0.5); h = math.floor(h + 0.5)
    quad(self, e[1], e[2], hx, hx, x, y, r, r, c, a)
    quad(self, e[1] + hx, e[2], hx, hx, x + w - r, y, r, r, c, a)
    quad(self, e[1], e[2] + hx, hx, hx, x, y + h - r, r, r, c, a)
    quad(self, e[1] + hx, e[2] + hx, hx, hx, x + w - r, y + h - r, r, r, c, a)
    rect(self, x + r, y, w - 2 * r, r, c, a)
    rect(self, x, y + r, w, h - 2 * r, c, a)
    rect(self, x + r, y + h - r, w - 2 * r, r, c, a)
end
local function pill(self, x, y, w, h, c, a)
    local e = self.A.round
    local hx = e[3] / 2
    local r = math.floor(h / 2 + 0.5)
    quad(self, e[1], e[2], hx, e[4], x, y, r, h, c, a)
    rect(self, x + r, y, w - 2 * r, h, c, a)
    quad(self, e[1] + hx, e[2], hx, e[4], x + w - r, y, r, h, c, a)
end
-- digits of a non-negative integer, left to right from x; returns the end x
local function digits(self, set, value, x, y, c, a)
    local f = self.f
    local adv = set[0][7] * f
    local div = 1
    while div * 10 <= value do div = div * 10 end
    while div >= 1 do
        local d = math.floor(value / div) % 10
        spr(self, set[d], x, y, c, a)
        x = x + adv
        div = div / 10
    end
    return x
end
local function digitsWidth(self, set, value)
    local n = 1
    while value >= 10 do value = math.floor(value / 10); n = n + 1 end
    return n * set[0][7] * self.f
end
HUD.quad, HUD.spr, HUD.rect, HUD.rrect, HUD.pill = quad, spr, rect, rrect, pill

-- ---------------------------------------------------------------- hover help (HUD keys, charge card buttons)
-- One line in the dashboard style (UIFont.Small, scale S), centred above the anchor rect (element-local) and kept
-- inside this player's screen; below the anchor when there is no room above, so it never covers the anchor.
-- Wider than the player's screen (split view + big font): two lines, broken at the space nearest the middle.
-- The string is fetched and measured only when the key (or `arg`, a translation key for %1) changes (layout resets
-- el.tipKey); drawing allocates nothing.
-- `el` needs S, FH, A, f, tex, playerNum (the HUD and the card both have them).
local tipQ = { L = {}, n = 0 }
local function drawQ(el, q)
    local jo, tex, L = el.javaObject, el.tex, q.L
    for i = 1, q.n, 12 do
        jo:DrawSubTextureRGBA(tex, L[i], L[i + 1], L[i + 2], L[i + 3], L[i + 4], L[i + 5], L[i + 6], L[i + 7],
            L[i + 8], L[i + 9], L[i + 10], L[i + 11])
    end
end
-- key: a translation key (arg: a part's, its %1); nil: arg is the text itself, made already (HUD:readSlow's airTip).
-- arg is optional: taken from `...` (most callers leave it out; family pitfalls.md)
function HUD.drawTip(el, key, ax, ay, aw, ah, ...)
    local arg = ...
    local S, pn = el.S, el.playerNum
    local padX, padY, gap = math.floor(10 * S), math.floor(5 * S), math.floor(6 * S)
    if key ~= el.tipKey or arg ~= el.tipArg then
        el.tipKey, el.tipArg = key, arg
        local tm, s = getTextManager(), not key and arg or (arg and getText(key, getText(arg)) or getText(key))
        local tw = tm:MeasureStringX(UIFont.Small, s)
        el.tipText, el.tipText2 = s, nil
        if tw > getPlayerScreenWidth(pn) - 8 - 2 * padX then
            local mid, cut = #s / 2, nil
            local i = s:find(" ", 1, true)
            while i do
                if not cut or math.abs(i - mid) < math.abs(cut - mid) then cut = i end
                i = s:find(" ", i + 1, true)
            end
            if cut then
                el.tipText, el.tipText2 = s:sub(1, cut - 1), s:sub(cut + 1)
            else -- no spaces (CJK): split in the middle (Kahlua indexes UTF-16 chars; the byte step is for plain Lua)
                local j = math.max(2, math.floor(mid))
                while j > 2 and s:byte(j) >= 128 and s:byte(j) < 192 do j = j - 1 end
                el.tipText, el.tipText2 = s:sub(1, j - 1), s:sub(j)
            end
            tw = math.max(tm:MeasureStringX(UIFont.Small, el.tipText), tm:MeasureStringX(UIFont.Small, el.tipText2))
        end
        el.tipW = tw
    end
    local w, h = el.tipW + 2 * padX, (el.tipText2 and 2 or 1) * el.FH + 2 * padY
    local left = getPlayerScreenLeft(pn) - el:getAbsoluteX()
    local top = getPlayerScreenTop(pn) - el:getAbsoluteY()
    local x = math.max(left + 4, math.min(math.floor(ax + (aw - w) / 2), left + getPlayerScreenWidth(pn) - 4 - w))
    local y = ay - gap - h
    if y < top + 4 then y = ay + ah + gap end
    tipQ.A, tipQ.f, tipQ.n = el.A, el.f, 0
    rrect(tipQ, x, y, w, h, 8 * S, C.track, 0.97)
    drawQ(el, tipQ)
    local jo = el.javaObject
    local c = C.text
    jo:DrawText(UIFont.Small, el.tipText, x + padX, y + padY, c[1], c[2], c[3], 1)
    if el.tipText2 then jo:DrawText(UIFont.Small, el.tipText2, x + padX, y + padY + el.FH, c[1], c[2], c[3], 1) end
    el.tipRect = el.tipRect or {}
    el.tipRect.x, el.tipRect.y, el.tipRect.w, el.tipRect.h = x, y, w, h -- E2E and tests read where it went
end

-- ---------------------------------------------------------------- life cycle
function HUD:new(playerNum)
    local o = ISUIElement:new(0, 0, W, H_NOMSG)
    setmetatable(o, self)
    self.__index = self
    o.playerNum = playerNum
    o.anchorLeft, o.anchorTop = false, false
    o.L, o.n = {}, 0
    o.st = {}
    o.tick = 0
    o.msgH = 0
    return o
end

function HUD:attach(vehicle)
    self.vehicle = vehicle
    self.character = getSpecificPlayer(self.playerNum)
    self.battery = T.Battery.part(vehicle)
    self.heaterPart = vehicle:getPartById("Heater")
    self.radioPart = vehicle:getPartById("Radio")
    local spec = T.spec(vehicle)
    local model = spec.model -- this car's top view and door zones (attach runs for Teslas only)
    local hood = T.hasFrunk(spec) -- no front trunk: the hood is not a lid here (no overlay, no "close it" message)
    self.doors, self.doorSpr = {}, {}
    for i = 1, #DOORS do
        local own = DOOR_SPR[i] .. "_" .. model
        self.doorSpr[i] = T.HUDAtlas[1][own] and own or DOOR_SPR[i]
        local p = (hood or DOORS[i] ~= "EngineDoor") and vehicle:getPartById(DOORS[i])
        if p and p:getDoor() then self.doors[#self.doors + 1] = { part = p, bit = POW2[i], spr = self.doorSpr[i], name = DOORS[i] } end
    end
    self.fake = BaseVehicle.getFakeSpeedModifier() -- BaseVehicle.java:666; vanilla :256 multiplies the gauge too
    self.script, self.carSpr, self.zones = vehicle:getScriptName(), "car_" .. model, ZONES[model]
    self.bolt = BOLT_AT[model] or BOLT_TAIL
    -- the trailer this tractor tows, drawn while one is hitched (readSlow); nil for the cars
    self.towScript = TOWS[model]
    self.towSpr = self.towScript and T.HUDAtlas[1]["tow_" .. model] and "tow_" .. model or nil
    self.msgId = nil -- the message names this car's doors: rebuild it even when the door bits match the last car's
    local st = self.st
    for k in pairs(st) do st[k] = nil end
    self.tick = 0
    self.prevKmh = nil
    self:scale()
    self:readFast()
    self:readSlow()
    self:place()
    -- prerender can run before the first update(): the quad list and text positions must exist now
    self:build()
end

function HUD:show(vehicle)
    self:attach(vehicle)
    if not self.inUI then
        self:addToUIManager()
        self.inUI = true
    end
    self.dark = nil
    self:setVisible(true)
end

function HUD:hide()
    local v = self.vehicle
    self.vehicle = nil
    -- its driver still seated (all UI hidden before getting in, ISVehicleDashboard.lua:226-228; the gamepad inventory,
    -- ISInventoryPage.lua:774): stays in UIManager unseen, update() only watches for the end of a start (startEdge)
    self.dark = v and v:getDriver() == self.character and v or nil
    if self.dark then return self:setVisible(false) end
    if self.inUI then
        self:removeFromUIManager()
        self.inUI = false
    end
end

-- A start just ended (Running, or failed back to Idle): the phone key vanilla put into the ignition comes back to the
-- driver (KeysUI.phoneBack). On that edge only: a phone already lying in the ignition stays when someone gets in
-- (ISVehicleDashboard:setVehicle below resets wasStart; hiding and showing the HUD keeps it).
function HUD:startEdge(v)
    local starting = v:isEngineStarted()
    if self.wasStart and not starting and T.KeysUI then T.KeysUI.phoneBack(v) end
    self.wasStart = starting
end

function HUD.get(playerNum)
    local h = huds[playerNum]
    if not h then
        h = HUD:new(playerNum)
        h:initialise()
        h:instantiate()
        h:setVisible(false)
        huds[playerNum] = h
    end
    return h
end

-- ---------------------------------------------------------------- reading the car
function HUD:readFast()
    local v, st = self.vehicle, self.st
    local running = v:isEngineRunning()
    st.on = running
    local imp = U.imperial()
    if imp ~= st.imp then -- the Units option changed: redraw, and the pill's distance line again
        st.imp, self.dirty = imp, true
        if self.msgId then self:setMessage() end
    end
    local raw = math.abs(v:getCurrentSpeedKmHour()) * self.fake
    st.kmh = math.floor(raw + 0.5)
    local gear = 1
    if running and (st.chg or 0) == 0 then -- plugged in = Park (owner's manual, Shifting)
        -- -1 R, 0 N, >=1 D (TransmissionNumber.java). PZ drops to N while coasting; a Tesla stays in D.
        local t = v:getTransmissionNumber()
        gear = t < 0 and 2 or ((t == 0 and raw < 1) and 3 or 4)
    end
    st.gear = gear
    -- power meter, 0..10 each way: throttle (CarController.java:226-248) up, measured deceleration down
    local use, regen = 0, 0
    if running then
        local thr = v:getThrottle() -- BaseVehicle.java:11587
        local drop = (self.prevKmh or raw) - raw
        if thr > 0.02 then
            use = math.min(10, math.floor(thr * 10 + 0.5))
        elseif drop > 0.05 and raw > 3 then -- >= 0.5 km/h per second of slowing down
            regen = math.max(1, math.min(10, math.floor(drop * 10 + 0.5)))
        end
    end
    self.prevKmh = raw
    st.use, st.regen = use, regen
    st.lights = v:getHeadlightsOn()
    self:startEdge(v)
    -- vanilla plays the ignition-key sounds from its prerender (ISVehicleDashboard.lua:313-327); keep them
    local keyOn = (v:isKeysInIgnition() or running or v:isStarting()) and not v:isHotwired()
    if keyOn ~= (self.wasKey or false) then
        self.wasKey = keyOn
        if self.character then self.character:playSound(keyOn and "VehicleInsertIgnitionKey" or "VehicleRemoveIgnitionKey") end
        -- the key is back in the inventory (any shut-off: the action, camp, a flat battery): ask now, seated, for any
        -- CarKey (one asked while driving may have waited for the ignition, K.sweep)
        if not keyOn and T.KeysUI then T.KeysUI.checkSoon(self.character, true) end
    end
end

function HUD:readSlow()
    local v, st, part = self.vehicle, self.st, self.battery
    local kwh = part and T.Battery.kwh(part) or 0
    st.pct = part and math.floor(T.Battery.pct(part) + 0.5) or 0
    -- nil: no range limit (Gas Consumption 0, Core.lua T.kmPerKwh) = "∞ km"; an empty pack is still 0 (T.rangeKm).
    -- Read every time, not once per car: an admin's sandbox window changes it mid-drive (drive-range-ui-mp).
    local kpk = T.kmPerKwh(v)
    st.range = kpk and math.floor(kwh * kpk + 0.5) or (kwh <= 0 and 0 or nil)
    st.locked = T.lockState(v)
    local bits, avail, warn = 0, 0, 0 -- open doors; installed doors (a car-picture zone dims without one); open, to close
    for i = 1, #self.doors do
        local d = self.doors[i]
        if d.part:getDoor():isOpen() then
            bits = bits + d.bit
            if not T.OPEN_OK[d.name] then warn = warn + d.bit end
        end
        if d.part:getInventoryItem() then avail = avail + d.bit end
    end
    st.avail = avail
    st.doors = bits
    local hp = self.heaterPart
    st.heater = hp ~= nil and hp:getModData().active == true
    local rp = self.radioPart
    local dd = rp and rp:getDeviceData()
    st.radio = dd ~= nil and dd:getIsTurnedOn()
    local tw = self.towSpr and v:getVehicleTowing() -- a tractor only: the cars never ask
    st.tow = tw and T.Livery.baseOf(tw) == self.towScript or false -- a livery of the trailer too
    local md = part and part:getModData()
    st.camp = md ~= nil and md.camp ~= nil
    -- thrusters: the air tank in 5 % steps (Thruster.lua H.air), nil on a car without them
    local air = T.Thruster and T.Thruster.air and T.Thruster.air(v)
    st.air = air and math.floor(air * 20 + 1e-6) * 5
    if st.air then -- its hover tip (render), made again only when the numbers in it change: "Air 65% · full in N min";
        -- the pack can't pay to fill it (Thruster.lua H.refillShort): mins -1, "charge the battery" in their place
        local mins = st.air < 100 and T.Thruster.minutesToFull(air) or 0
        if mins > 0 and T.Thruster.refillShort(v) then mins = -1 end
        if st.air ~= self.airPct or mins ~= self.airMins then
            self.airPct, self.airMins = st.air, mins
            local p = tostring(st.air)
            self.airTip = mins ~= 0 and getText("IGUI_MinidoracatTesla_Tip_ThrustTankRefill", p, mins < 0
                and getText("IGUI_MinidoracatTesla_Thrust_RefillLow") or getText("IGUI_MinidoracatTesla_Thrust_Refill", tostring(mins)))
                or getText("IGUI_MinidoracatTesla_Tip_ThrustTank", p)
        end
    end
    st.sentry = md ~= nil and md.sentry ~= nil
    st.chill = md ~= nil and md.chill == true
    local chg = md and md.chg
    local cs, added, mins = 0, 0, 0
    if chg then
        if chg.paused == "full" then cs = 2
        elseif chg.paused then cs = 3
        else
            cs = 1
            local k2, add, hrs = T.Battery.chargeEstimate(part, chg, T.hours())
            local cap = T.Battery.capacity(part) -- a worn pack can hold under 1 kWh
            st.pct = cap > 0 and math.min(100, math.floor(T.Battery.pct(part) + (k2 - kwh) * 100 / cap + 0.5)) or 0
            st.range = kpk and math.floor(k2 * kpk + 0.5) or (k2 <= 0 and 0 or nil)
            added = kpk and math.floor(add * kpk + 0.5)
            mins = math.floor(hrs * 60 + 0.5)
        end
        st.target = chg.target or 100
    end
    st.chg = cs
    -- message: priority flying > pack dead > door > no power > low battery > charging > charged > camp > sentry. Flying
    -- (this player at the wheel, Thruster.lua H.flight) first: its seconds decide when the car comes down; the rest is
    -- back once it has landed. A car without thrusters never asks (st.air nil).
    local fl = st.air and T.Thruster.flight and T.Thruster.flight(self.character, v)
    local id, a1, a2 = 0, 0, 0
    if fl == "land" then id = 9
    elseif fl then id, a1, a2 = 8, fl, self.character:getJoypadBind() ~= -1
    elseif T.Battery.dead(part) then id = 10
    elseif warn > 0 then id, a1 = 1, warn
    elseif cs == 3 then id = 2
    elseif st.pct < LOW_PCT and cs == 0 then id, a1 = 3, st.range
    elseif cs == 1 then id, a1, a2 = 4, added, mins
    elseif cs == 2 then id, a1 = 5, st.target
    elseif st.camp then id = 6
    elseif st.sentry then id = 7
    end
    if id ~= self.msgId or a1 ~= self.msgA1 or a2 ~= self.msgA2 then
        self.msgId, self.msgA1, self.msgA2 = id, a1, a2
        self:setMessage()
    end
end

local function hmm(mins)
    local m = mins % 60
    return tostring(math.floor(mins / 60)) .. (m < 10 and ":0" or ":") .. tostring(m)
end

-- Only runs when the message or its numbers change: builds the strings, measures them, re-lays out.
function HUD:setMessage()
    local id, a1, a2, imp = self.msgId, self.msgA1, self.msgA2, U.imperial()
    local title, sub, icon, color
    if id == 1 then
        local n, first = 0, nil
        for i = 1, #self.doors do
            local d = self.doors[i]
            if math.floor(a1 / d.bit) % 2 == 1 then n = n + 1; first = first or d.name end
        end
        local pk = "IGUI_VehiclePart" .. tostring(first)
        pk = T.partNameKey(self.script, pk) or pk -- this car's Tesla part names (Core.lua): EngineDoor = frunk lid
        title = n == 1 and getText("IGUI_MinidoracatTesla_HUD_DoorOpen", getText(pk))
            or getText("IGUI_MinidoracatTesla_HUD_DoorsOpen", tostring(n))
        sub, icon, color = getText("IGUI_MinidoracatTesla_HUD_DoorOpenSub"), "i_warn", C.warn
    elseif id == 2 then
        title, sub, icon, color = getText("IGUI_MinidoracatTesla_HUD_NoPower"), getText("IGUI_MinidoracatTesla_HUD_NoPowerSub"), "i_warn", C.warn
    elseif id == 3 then
        title, sub, icon, color = getText("IGUI_MinidoracatTesla_HUD_LowBattery"),
            getText(imp and "IGUI_MinidoracatTesla_HUD_LowBatterySubMi" or "IGUI_MinidoracatTesla_HUD_LowBatterySub",
                a1 and tostring(U.len(a1)) or "--"), "i_warn", C.warn
    elseif id == 4 then
        title, sub, icon, color = getText("IGUI_MinidoracatTesla_HUD_Charging"),
            getText(imp and "IGUI_MinidoracatTesla_HUD_ChargingSubMi" or "IGUI_MinidoracatTesla_HUD_ChargingSub",
                a1 and tostring(U.len(a1)) or "--", hmm(a2), tostring(self.st.target or 100)), "i_bolt", C.ok
    elseif id == 5 then
        title, sub, icon, color = getText("IGUI_MinidoracatTesla_HUD_Charged", tostring(a1)),
            getText("IGUI_MinidoracatTesla_HUD_ChargedSub"), "i_check", C.ok
    elseif id == 6 then
        title, sub, icon, color = getText("IGUI_MinidoracatTesla_HUD_Camp"), getText("IGUI_MinidoracatTesla_HUD_CampSub"), "i_tent", C.text2
    elseif id == 7 then
        title, sub, icon, color = getText("IGUI_MinidoracatTesla_HUD_Sentry"), getText("IGUI_MinidoracatTesla_HUD_SentrySub"), "i_ring", C.text2
    elseif id == 8 then -- flying: the seconds left (FreeFlight: none), the last 3 as a warning; the keys bound now
        local free = a1 == true
        title = free and getText("IGUI_MinidoracatTesla_HUD_FlyingFree") or getText("IGUI_MinidoracatTesla_HUD_Flying", tostring(a1))
        sub = T.Thruster.flyTip(self.character, "IGUI_MinidoracatTesla_HUD_FlyKeys")
        if not free and a1 <= 3 then icon, color = "i_warn", C.warn else icon, color = "i_wing", C.accent end
    elseif id == 9 then
        title, icon, color = getText("IGUI_MinidoracatTesla_HUD_FlyLanding"), "i_chevdown", C.accent
    elseif id == 10 then
        title, sub, icon, color = getText("IGUI_MinidoracatTesla_HUD_PackDead"),
            getText("IGUI_MinidoracatTesla_HUD_PackDeadSub"), "i_warn", C.warn
    end
    self.msgTitle, self.msgSub, self.msgIcon, self.msgColor = title, sub, icon, color
    self:measureMessage()
end

function HUD:measureMessage()
    local oldH = self.msgH
    if not self.msgTitle then
        self.msgH = 0
    else
        local S, tm = self.S, getTextManager()
        local tw = tm:MeasureStringX(UIFont.Small, self.msgTitle)
        local sw = self.msgSub and tm:MeasureStringX(UIFont.Small, self.msgSub) or 0
        local lead = math.floor(14 * S + 18 * S + 8 * S) -- left pad + icon + gap
        local gap = math.floor(10 * S)
        local one = lead + tw + gap + sw + math.floor(16 * S)
        local maxW = math.min(math.floor(MSG_MAXW * S), self.width - math.floor(2 * PADX * S))
        local h1 = math.max(math.floor(MSG_H * S), self.FH + math.floor(10 * S))
        if one <= maxW then
            self.msgW, self.msgH, self.msgTwo = math.max(math.floor(MSG_MINW * S), one), h1, false
        else
            self.msgW = math.min(maxW, lead + math.max(tw, sw) + math.floor(16 * S))
            self.msgH, self.msgTwo = h1 + self.FH, true
        end
        self.msgTX = math.floor(PADX * S) + lead
        self.msgTX2 = self.msgTwo and self.msgTX or (self.msgTX + tw + gap)
    end
    if self.msgH ~= oldH then self:place() end
    self.dirty = true
end

-- ---------------------------------------------------------------- layout
function HUD:scale()
    self.FH = getTextManager():getFontHeight(UIFont.Small)
    local pn = self.playerNum
    -- vanilla new-UI scale (ISWidgetCraftLogicControl.lua:5); shrink to fit narrow split-screen views
    local S = math.min(self.FH / 19, (getPlayerScreenWidth(pn) - 8) / W)
    self.S = S
    local k = S >= 1.5 and 2 or 1
    self.A = T.HUDAtlas[k]
    self.tex = getTexture(self.A.tex)
    self.f = S / k
    self:setWidth(math.floor(W * S))
    self.tipKey, self.tipArg = nil, nil -- re-measure the hover help at the new scale (the air tip: key nil, its text arg)
    self.chillText = getText("IGUI_MinidoracatTesla_HUD_Chill")
    self.chillW = getTextManager():MeasureStringX(UIFont.Small, self.chillText)
end

function HUD:layout()
    self:scale()
    self:measureMessage()
    self:place()
    self:build()
end

function HUD:place()
    local S, pn = self.S, self.playerNum
    local h = self.msgH > 0 and (math.floor(MSG_Y * S) + self.msgH + math.floor(12 * S)) or math.floor(H_NOMSG * S)
    self:setHeight(h)
    -- bottom centre of this player's screen, like vanilla (ISVehicleDashboard.lua:422-433)
    self:setX(getPlayerScreenLeft(pn) + math.floor((getPlayerScreenWidth(pn) - self.width) / 2))
    self:setY(getPlayerScreenTop(pn) + getPlayerScreenHeight(pn) - h)
    self.dirty = true
end

-- ---------------------------------------------------------------- build the quad list (state changes only)
function HUD:build()
    local S, A, st = self.S, self.A, self.st
    self.n = 0
    self.pulseIdx = nil
    local w, h = self.width, self.height
    rrect(self, 0, 0, w, h, 16 * S, C.bg, 0.94)

    -- gear row: current gear bold white, others regular grey
    local x = GEAR_X * S
    local gy = GEAR_Y * S
    for i = 1, 4 do
        local g = GEARS[i]
        local cur = st.gear == i
        local e = cur and A["smb_" .. g] or A["sm_" .. g]
        spr(self, e, x, gy, cur and C.text or C.text3, 1)
        x = x + A["sm_" .. g][7] * self.f + 9 * S
    end

    -- power meter: track, zero tick, white use up / green regen down
    local py, ph = SPD_Y * S, PM_H * S
    local mid = py + ph / 2
    local pw = math.max(2, PM_W * S)
    rrect(self, PM_X * S, py, pw, ph, pw / 2, C.track, 1)
    if st.use > 0 then rect(self, PM_X * S, mid - ph / 2 * st.use / 10, pw, ph / 2 * st.use / 10, C.text, 1) end
    if st.regen > 0 then rect(self, PM_X * S, mid, pw, ph / 2 * st.regen / 10, C.ok, 1) end
    rect(self, PM_X * S - 3 * S, mid, pw + 6 * S, math.max(1, S), C.text3, 1)

    -- speed + unit
    digits(self, A.big, U.len(st.kmh), GEAR_X * S - 2 * S, py + 2 * S, C.text, 1)
    spr(self, U.imperial() and A.mph or A.kmh, GEAR_X * S, py + 48 * S, C.text2, 1)
    -- Chill (owner's manuals: "Chill displays ... above the driving speed"): an accent outline badge beside km/h (it
    -- stays there beside the narrower mph), the gear row having no room; text drawn in prerender
    self.chillX = nil
    if st.chill then
        local bh = self.FH + 2 * S
        local bx = GEAR_X * S + A.kmh[7] * self.f + 8 * S
        local by = py + 48 * S + A.kmh[4] * self.f / 2 - bh / 2
        local bw = self.chillW + 12 * S
        local o = math.max(1, math.floor(S + 0.5))
        pill(self, bx, by, bw, bh, C.accent, 1)
        pill(self, bx + o, by + o, bw - 2 * o, bh - 2 * o, C.bg, 1)
        self.chillX, self.chillY = math.floor(bx + 6 * S + 0.5), math.floor(by + (bh - self.FH) / 2 + 0.5)
    end

    -- car, the trailer it tows, open doors, charge indicator
    local cx, cy = CAR_X * S, CAR_Y * S
    spr(self, A[self.carSpr], cx, cy, C.white, 1)
    if st.tow then spr(self, A[self.towSpr], cx, cy, C.white, 1) end
    for i = 1, #self.doors do
        local d = self.doors[i]
        if math.floor(st.doors / d.bit) % 2 == 1 then -- a top that is down is a state, not a warning
            spr(self, A[d.spr], cx, cy, T.OPEN_OK[d.name] and C.accent or C.warn, 1)
        end
    end
    local zones = self.zones
    for i = 1, #zones do -- door removed: its zone darkened, not clickable
        local z = zones[i]
        if math.floor(st.avail / POW2[z[1]]) % 2 == 0 then
            rect(self, cx + z[2] * S, cy + z[3] * S, (z[4] - z[2]) * S, (z[5] - z[3]) * S, C.bg, 0.6)
        end
    end
    if st.chg > 0 then
        local col = st.chg == 3 and C.accent or C.ok
        local b = self.bolt
        local idx = spr(self, A.i_bolt, cx + b[1] * S, cy + b[2] * S, col, 1)
        if st.chg == 1 then self.pulseIdx = idx end
    end

    -- right column: lock / tent / sentry / pct / cell
    local R = R_EDGE * S
    local ry = GEAR_Y * S
    local cell = A.cell
    local cw = cell[3] * self.f
    local cellX = R - cw
    spr(self, cell, cellX, ry + 4 * S, C.text2, 1)
    local fillW = 17.2 * S * st.pct / 100
    if fillW > 0 then rect(self, cellX + 2.4 * S, ry + 4 * S + 2.4 * S, fillW, 7.2 * S, st.chg == 1 and C.ok or C.text, 1) end
    if st.air then -- the thrusters' air under the cell: accent once full
        local bh = math.max(1, 2 * S)
        rect(self, cellX, ry + 19 * S, cw, bh, C.track, 1)
        if st.air > 0 then rect(self, cellX, ry + 19 * S, cw * st.air / 100, bh, st.air >= 100 and C.accent or C.text2, 1) end
    end
    local pctW = digitsWidth(self, A.mid, st.pct) + A.mid_pct[7] * self.f
    -- the cell's area (its % to the right edge, the air bar under it): hovered, the air tip (render)
    self.airX = st.air and cellX - 6 * S - pctW or nil
    self.airY, self.airW, self.airH = ry, R - (self.airX or R), 19 * S + math.max(1, 2 * S)
    x = cellX - 6 * S - pctW
    x = digits(self, A.mid, st.pct, x, ry + 2 * S, C.text, 1)
    spr(self, A.mid_pct, x, ry + 2 * S, C.text, 1)
    x = cellX - 6 * S - pctW - 10 * S
    local icon = 18 * S
    if st.sentry then
        x = x - icon
        spr(self, A.i_ring, x, ry + 1 * S, C.text2, 1)
        spr(self, A.i_dot, x, ry + 1 * S, C.red, 1)
        x = x - 8 * S
    end
    if st.camp then
        x = x - icon
        spr(self, A.i_tent, x, ry + 1 * S, C.accent, 1)
        x = x - 8 * S
    end
    x = x - icon
    if st.locked then spr(self, A.i_lock, x, ry + 1 * S, C.text2, 1) else spr(self, A.i_unlock, x, ry + 1 * S, C.text3, 1) end

    -- range
    local unit = U.imperial() and A.mi or A.km
    local kmW = unit[3] * self.f
    if st.range then
        local range = U.len(st.range)
        local rx = R - kmW - digitsWidth(self, A.sm, range) - 4 * S
        digits(self, A.sm, range, rx, SPD_Y * S, C.text2, 1)
    else -- no range limit: the atlas "∞" (Inter; the game fonts have none)
        spr(self, A.inf, R - kmW - A.inf[7] * self.f - 4 * S, SPD_Y * S, C.text2, 1)
    end
    spr(self, unit, R - kmW, SPD_Y * S, C.text2, 1)

    -- power key: same look as the quick keys, smaller (icon blue + underline while on)
    local ps = PWR * S
    local pwx, pwy = PWR_X * S, PWR_Y * S
    self.pwrX, self.pwrY, self.pwrS = pwx, pwy, ps
    rrect(self, pwx, pwy, ps, ps, 7 * S, C.surface, 1)
    spr(self, A.i_power, pwx + 5 * S, pwy + 4 * S, st.on and C.accent or C.text2, 1)
    if st.on then rect(self, pwx + 8 * S, pwy + 24 * S, 12 * S, math.max(1, 2 * S), C.accent, 1) end

    -- quick keys: icon turns blue and gets an underline when on
    local ks = KEY * S
    local kx = R - (NKEYS * KEY + (NKEYS - 1) * KEY_GAP) * S
    local ky = KEYS_Y * S
    self.keyX, self.keyY, self.keyStep, self.keyS = kx, ky, (KEY + KEY_GAP) * S, ks
    for i = 1, NKEYS do
        local on = self:keyOn(i)
        spr(self, A.keybg, kx, ky, C.surface, 1)
        spr(self, A["i_" .. KEYS[i]], kx + 11 * S, ky + 10 * S, on and C.accent or C.text2, 1)
        if on then rect(self, kx + 12 * S, ky + 33 * S, 16 * S, math.max(1, 2 * S), C.accent, 1) end
        kx = kx + (KEY + KEY_GAP) * S
    end

    -- alert pill
    if self.msgTitle then
        local my = MSG_Y * S
        pill(self, PADX * S, my, self.msgW, self.msgH, C.surface, 1)
        local iy = self.msgTwo and (my + 6 * S) or (my + (self.msgH - 18 * S) / 2)
        spr(self, A[self.msgIcon], PADX * S + 14 * S, iy, self.msgColor, 1)
        self.msgTY = math.floor(self.msgTwo and (my + 5 * S) or (my + (self.msgH - self.FH) / 2))
        self.msgTY2 = self.msgTwo and (self.msgTY + self.FH) or self.msgTY
    end
    self.dirty = false
end

-- ---------------------------------------------------------------- UI callbacks
function HUD:update()
    local v = self.vehicle
    if not v then
        local d = self.dark
        if d then
            if d:getDriver() ~= self.character then return self:hide() end
            self:startEdge(d)
            -- a fall to catch with the dashboard dark too (the soft landing needs no screen: Thruster.lua H.watch)
            if T.Thruster.conf(d) then T.Thruster.watch(self.character, d) end
        end
        return
    end
    -- another mod may turn the vanilla dashboard back on over this one (card #233-6): hide it again in this 10 Hz update,
    -- no OnTick (rule 2). mdadHidden stays AutoDrive's (references/hud.md "hudRect")
    local vd = getPlayerVehicleDashboard(self.playerNum)
    if vd and vd:isVisible() then vd:setVisible(false) end
    local st = self.st
    local kmh, gear, use, regen, lights, on = st.kmh, st.gear, st.use, st.regen, st.lights, st.on
    self:readFast()
    local changed = kmh ~= st.kmh or gear ~= st.gear or use ~= st.use or regen ~= st.regen or lights ~= st.lights
        or on ~= st.on
    self.tick = self.tick + 1
    if self.tick % 3 == 0 then
        local pct, range, locked, doors, avail, heater, radio, camp, sentry, chg, chill, tow, air =
            st.pct, st.range, st.locked, st.doors, st.avail, st.heater, st.radio, st.camp, st.sentry, st.chg, st.chill,
            st.tow, st.air
        self:readSlow()
        changed = changed or pct ~= st.pct or range ~= st.range or locked ~= st.locked or doors ~= st.doors
            or avail ~= st.avail or heater ~= st.heater or radio ~= st.radio or camp ~= st.camp or sentry ~= st.sentry
            or chg ~= st.chg or chill ~= st.chill or tow ~= st.tow or air ~= st.air
    end
    if st.air then T.Thruster.watch(self.character, v) end -- a fall to catch (Thruster.lua H.watch)
    if changed or self.dirty then self:build() end
    if self.pulseIdx then -- charging: slow green pulse (owner's manual charge-port light), 10 Hz steps
        self.L[self.pulseIdx] = 0.55 + 0.45 * math.abs(math.sin(getTimestampMs() / 600))
    end
end

function HUD:prerender()
    local jo, tex, L = self.javaObject, self.tex, self.L
    for i = 1, self.n, 12 do
        jo:DrawSubTextureRGBA(tex, L[i], L[i + 1], L[i + 2], L[i + 3], L[i + 4], L[i + 5], L[i + 6], L[i + 7],
            L[i + 8], L[i + 9], L[i + 10], L[i + 11])
    end
    local t = self.msgTitle
    if t then
        local c, c2 = C.text, C.text2
        jo:DrawText(UIFont.Small, t, self.msgTX, self.msgTY, c[1], c[2], c[3], 1)
        if self.msgSub then jo:DrawText(UIFont.Small, self.msgSub, self.msgTX2, self.msgTY2, c2[1], c2[2], c2[3], 1) end
    end
    if self.chillX then
        local a = C.accent
        jo:DrawText(UIFont.Small, self.chillText, self.chillX, self.chillY, a[1], a[2], a[3], 1)
    end
end

-- hover help over a quick key or a door zone of the car picture (render runs every UI redraw; the hit tests are a few
-- comparisons); a door zone is also highlighted: tinted, its door drawn swung out in accent
function HUD:render()
    if not self.keyX or not self:isMouseOver() then return end
    local mx, my = self:getMouseX(), self:getMouseY()
    local i = self:keyAt(mx, my)
    if i then
        local key = TIPS[i]
        if i == 4 then key = self.st.camp and "IGUI_MinidoracatTesla_Radial_CampOff" or "IGUI_MinidoracatTesla_Tip_Camp" end
        return HUD.drawTip(self, key, self.keyX + (i - 1) * self.keyStep, self.keyY, self.keyS, self.keyS)
    end
    if self:powerAt(mx, my) then
        return HUD.drawTip(self, self.st.on and TIP_OFF or TIP_ON, self.pwrX, self.pwrY, self.pwrS, self.pwrS)
    end
    local ax = self.airX
    if ax and mx >= ax and mx < ax + self.airW and my >= self.airY and my < self.airY + self.airH then
        return HUD.drawTip(self, nil, ax, self.airY, self.airW, self.airH, self.airTip)
    end
    local z = self:zoneAt(mx, my)
    if not z then return end
    local S = self.S
    local cx, cy = CAR_X * S, CAR_Y * S
    local zx, zy, zw, zh = cx + z[2] * S, cy + z[3] * S, (z[4] - z[2]) * S, (z[5] - z[3]) * S
    tipQ.A, tipQ.f, tipQ.n = self.A, self.f, 0
    rrect(tipQ, zx, zy, zw, zh, 6 * S, C.accent, 0.18)
    spr(tipQ, self.A[self.doorSpr[z[1]]], cx, cy, C.accent, 1)
    drawQ(self, tipQ)
    self:doorTip(z[1], zx, zy, zw, zh)
end

-- "Open / Close <Tesla part name>" for DOORS[k]; the Roadster Rocket's wing rises and lowers
function HUD:doorTip(k, ax, ay, aw, ah)
    local open = math.floor(self.st.doors / POW2[k]) % 2 == 1
    if DOORS[k] == "TeslaWing" then return HUD.drawTip(self, open and TIP_WING_DOWN or TIP_WING_UP, ax, ay, aw, ah) end
    local name = PART_KEY[k]
    HUD.drawTip(self, open and TIP_CLOSE or TIP_OPEN, ax, ay, aw, ah, T.partNameKey(self.script, name) or name)
end

function HUD:keyOn(i)
    local st = self.st
    if i == 1 then return st.lights end
    if i == 2 then return st.heater end
    if i == 3 then return st.radio end
    return st.camp
end

-- quick keys are clickable like the vanilla dashboard icons; everything else lets clicks through
function HUD:keyAt(x, y)
    if not self.keyX or y < self.keyY or y > self.keyY + self.keyS then return nil end
    local i = math.floor((x - self.keyX) / self.keyStep) + 1
    if i < 1 or i > NKEYS or x > self.keyX + (i - 1) * self.keyStep + self.keyS then return nil end
    return i
end

-- car picture: this car's zone under (x, y), nil when that door is not installed (the click goes through)
function HUD:zoneAt(x, y)
    if not self.keyX then return nil end
    local lx, ly = x / self.S - CAR_X, y / self.S - CAR_Y
    local zones = self.zones
    for i = 1, #zones do
        local z = zones[i]
        if lx >= z[2] and lx < z[4] and ly >= z[3] and ly < z[5] then
            return math.floor(self.st.avail / POW2[z[1]]) % 2 == 1 and z or nil
        end
    end
    return nil
end

function HUD:powerAt(x, y)
    return self.pwrX ~= nil and x >= self.pwrX and x <= self.pwrX + self.pwrS and y >= self.pwrY and y <= self.pwrY + self.pwrS
end

function HUD:onMouseDown(x, y)
    return self:keyAt(x, y) ~= nil or self:powerAt(x, y) or self:zoneAt(x, y) ~= nil
end

function HUD:onMouseUp(x, y)
    local p, v = self.character, self.vehicle
    if not p or not v then return false end
    local i = self:keyAt(x, y)
    if not i then
        if self:powerAt(x, y) then
            HUD.togglePower(p, v)
            return true
        end
        local z = self:zoneAt(x, y)
        if not z then return false end
        T.Liftgate.toggle(p, v, DOORS[z[1]])
        return true
    end
    if i == 1 then ISVehicleMenu.onToggleHeadlights(p)          -- ISVehicleMenu.lua:1114
    elseif i == 2 then ISVehicleMenu.onToggleHeater(p)          -- ISVehicleMenu.lua:1133
    elseif i == 3 then
        local rp = self.radioPart
        if rp and rp:getDeviceData() and rp:getInventoryItem() then ISVehicleMenu.onSignalDevice(p, rp) end -- :151-157
    else T.HUD.toggleCamp(p, v)
    end
    return true
end

-- camp toggle shared by the quick key and the radial menu (rules: shared/MinidoracatTesla/ParkModes.lua)
function HUD.toggleCamp(player, vehicle)
    local Camp = T.Camp
    local part = T.Battery.part(vehicle)
    local on = part and part:getModData().camp ~= nil
    local ok, why
    if Camp and Camp.canEnable then
        if on then ok, why = Camp.canDisable(player, vehicle, true) else ok, why = Camp.canEnable(player, vehicle, true) end
    else
        ok = true
    end
    if not ok then
        if why then HaloTextHelper.addBadText(player, T.denyText(why)) end -- HaloTextHelper.lua
        return
    end
    T.request(player, on and "campOff" or "campOn", { vid = vehicle:getId() })
end

-- power key (user 2026-10-27: the dashboard needs an on/off switch, else only Camp Mode turns the motor off).
-- On: the vanilla start action, same as the start-engine key (ISVehicleMenu.lua:1660-1664), so the key card, a bag
-- phone key (Keys.lua), the ignition key and hotwiring all work as before. Off: only stopped, like the real car
-- powering off in Park (owner's manual, Controls > Safety > Power Off); then the vanilla shut-off action.
function HUD.togglePower(player, vehicle)
    if not vehicle:isDriver(player) then return end
    if not vehicle:isEngineRunning() then return ISVehicleMenu.onStartEngine(player) end -- ISVehicleMenu.lua:1164
    if not T.stopped(vehicle) then
        HaloTextHelper.addBadText(player, T.denyText("MOVING"))
        return
    end
    ISVehicleMenu.onShutOff(player) -- ISVehicleMenu.lua:1176
end

-- ---------------------------------------------------------------- vanilla dashboard hooks
-- Tesla: the vanilla dashboard stays in UIManager but invisible, so its whole tree stops rendering
-- (UIElement.java:1605) while every other mod's wrappers on it keep working.
local origSetVehicle = ISVehicleDashboard.setVehicle
function ISVehicleDashboard:setVehicle(vehicle)
    local h = huds[self.playerNum]
    if h then h.wasStart = nil end -- got in, out or changed seat (ISVehicleDashboard.lua:601-622): no start edge carried over
    origSetVehicle(self, vehicle) -- calls add/removeFromUIManager below (ISVehicleDashboard.lua:180-229)
    -- seated with all UI hidden: vanilla took the dashboard out of UIManager (:226-228) and showing the UI again only
    -- restores what was visible before (ISUIHandler.lua:16-25); setVisibleAllUI below puts it back
    self.mtHiddenIn = vehicle ~= nil and not ISUIHandler.allUIVisible or nil
end

-- asks the car itself, not a field our setVehicle wrapper set: a later mod may replace setVehicle without chaining
local origAdd = ISVehicleDashboard.addToUIManager
function ISVehicleDashboard:addToUIManager()
    origAdd(self)
    local v = self.vehicle
    if v and T.isTesla(v) then
        self:setVisible(false)
        HUD.get(self.playerNum):show(v)
    else
        local h = huds[self.playerNum]
        if h and h.vehicle then h:hide() end
    end
end

local origSetAllUI = ISUIHandler.setVisibleAllUI
ISUIHandler.setVisibleAllUI = function(visible)
    origSetAllUI(visible)
    -- closing ESC also calls this with true while the UI stays toggled off (MainScreen.lua:1718): wait for the toggle
    if not visible or not ISUIHandler.allUIVisible then return end
    for pn in pairs(huds) do
        local vd = getPlayerVehicleDashboard(pn)
        if vd and vd.mtHiddenIn then
            vd.mtHiddenIn = nil
            if vd.vehicle and T.isTesla(vd.vehicle) then vd:addToUIManager() end
        end
    end
end

-- also fires every tick for walking player 0 (damageChecker, ISVehicleDashboard.lua:659-664): keep it O(1)
local origRemove = ISVehicleDashboard.removeFromUIManager
function ISVehicleDashboard:removeFromUIManager()
    origRemove(self)
    local h = huds[self.playerNum]
    if h and h.vehicle then h:hide() end
end

Events.OnResolutionChange.Add(function()
    for _, h in pairs(huds) do
        if h.vehicle then h:layout() end
    end
end)

-- ---------------------------------------------------------------- public API for other mods (AutoDrive)
-- Contract: references/hud.md "hudRect". Absolute screen pixels, top-left origin.
MinidoracatTeslaAPI = MinidoracatTeslaAPI or {}
function MinidoracatTeslaAPI.hudRect(playerNum)
    local h = huds[playerNum or 0]
    if not h or not h.vehicle or not h.inUI then return 0, 0, 0, 0, false end
    return h.x, h.y, h.width, h.height, h:isVisible()
end

return HUD
