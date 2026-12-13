-- Charging status card: opened from the radial menu (and by other menus via MinidoracatTesla.ChargeCard.open).
-- Reads battery-part modData `chg` (architecture.md §4) and projects kw * (now - last) itself, so it never
-- waits for a packet; asks the server once for a fresh settlement (`chargeInfo`) when opened.
require "ISUI/ISPanelJoypad"
require "ISUI/ISButton"
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Chargers"
require "MinidoracatTesla/HUD"
require "MinidoracatTesla/Units"

local T = MinidoracatTesla
local HUD = T.HUD
local U = T.Units
local C = HUD.C
local Card = ISPanelJoypad:derive("MinidoracatTeslaChargeCard")
T.ChargeCard = Card
local cards = {} -- [playerNum]

local W, PAD = 420, 20
local DAILY_LO, DAILY_HI, TRIP_HI = 50, 90, 100
local MIN_T, MAX_T, STEP_T = 50, 100, 10
local FAR = 12 -- tiles: walking away closes the card
-- chg.src (Charging.lua) -> IGUI_MinidoracatTesla_Card_Src<…>: powershare / outlet are a Cybertruck's (Powershare.lua),
-- solar a PSR or ISA battery bank (Solar.lua), livewire a Live Wire network (LiveWire.lua)
local SRC = { grid = "Grid", generator = "Generator", solar = "Solar", powershare = "Powershare", outlet = "Outlet",
    livewire = "LiveWire" }
local TITLES = {
    none = "IGUI_MinidoracatTesla_Card_NotPlugged", charging = "IGUI_MinidoracatTesla_Card_Charging",
    full = "IGUI_MinidoracatTesla_Card_Full", nopower = "IGUI_MinidoracatTesla_Card_NoPower",
    stopped = "IGUI_MinidoracatTesla_Card_Stopped",
}

local function hmm(mins)
    local m = mins % 60
    return tostring(math.floor(mins / 60)) .. (m < 10 and ":0" or ":") .. tostring(m)
end

local function fmt1(x)
    local t = math.floor(x * 10 + 0.5)
    return tostring(math.floor(t / 10)) .. "." .. tostring(t % 10)
end

function Card:new(playerNum)
    local o = ISPanelJoypad.new(self, 0, 0, W, 200)
    o.playerNum = playerNum
    o.background = false
    o.anchorLeft, o.anchorTop = false, false
    o.key = ""
    o.scroll, o.scrollMax, o.singleRow = 0, 0, false
    return o
end

local function styleButton(b)
    b.displayBackground = false -- ISButton would give disabled buttons an opaque black box with a red border
    b.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    b.backgroundColorMouseOver = { r = 1, g = 1, b = 1, a = 0.08 }
    b.borderColor = { r = 1, g = 1, b = 1, a = 0 }
    b.textColor = { r = C.text[1], g = C.text[2], b = C.text[3], a = 1 }
end

local function setBtnEnable(b, on)
    b:setEnable(on == true)
    b.borderColor.a = 0 -- vanilla ISButton:setEnable(false) sets borderColor.a = 0.7 (red rect border when joypadFocused)
end

local function placeBtn(b, x, y, w, h)
    b:setX(x); b:setY(y); b:setWidth(w); b:setHeight(h)
end

local function measureX(tm, t, ...)
    local font = ...
    return tm:MeasureStringX(font or UIFont.Small, t)
end

local function wrapTextLines(tm, s, maxW)
    local lim = math.max(16, maxW)
    local lines = {}
    while tm:MeasureStringX(UIFont.Small, s) > lim do
        local line, tail = T.cutLine(s, lim, UIFont.Small)
        lines[#lines + 1], s = line, tail
    end
    lines[#lines + 1] = s
    return lines
end

local function syncJoypadRows(self, singleRow)
    local want = singleRow == true
    if self.singleRow == want then return end
    self.singleRow = want
    if not self.clearJoypadButtonsList then return end
    local focused = self.getJoypadFocus and self:getJoypadFocus()
    self:clearJoypadButtonsList()
    if want then
        self:insertNewLineOfButtons(self.btnToggle, self.btnUnplug, self.btnMinus, self.btnPlus, self.btnClose)
    else
        self:insertNewLineOfButtons(self.btnMinus, self.btnPlus)
        self:insertNewLineOfButtons(self.btnToggle, self.btnUnplug, self.btnClose)
    end
    if self.joyfocus and focused and focused:isVisible() then
        self:setJoypadFocus(focused, self.joyfocus)
    end
end

function Card:createChildren()
    local function mk(title, fn, tip)
        local b = ISButton:new(0, 0, 40, 40, title, self, fn)
        b:initialise()
        b:instantiate()
        styleButton(b)
        b.tipKey, b.tip = tip, tip -- hover help (HUD.drawTip in render); b.tip = the help while the cable rule allows
        self:addChild(b)
        return b
    end
    self.btnToggle = mk("", Card.onToggle, "IGUI_MinidoracatTesla_Tip_CardStart")
    self.btnUnplug = mk("", Card.onUnplug, "IGUI_MinidoracatTesla_Tip_CardUnplug")
    self.btnUnplug.label = getText("IGUI_MinidoracatTesla_Card_Unplug")
    self.sLimit = getText("IGUI_MinidoracatTesla_Card_Limit")
    self.btnMinus = mk("-", Card.onMinus, "IGUI_MinidoracatTesla_Tip_CardMinus")
    self.btnPlus = mk("+", Card.onPlus, "IGUI_MinidoracatTesla_Tip_CardPlus")
    self.btnClose = mk(getText("IGUI_MinidoracatTesla_Card_Close"), Card.close, "IGUI_MinidoracatTesla_Tip_CardClose")
    self:insertNewLineOfButtons(self.btnMinus, self.btnPlus)
    self:insertNewLineOfButtons(self.btnToggle, self.btnUnplug, self.btnClose)
    self.buttons = { self.btnToggle, self.btnUnplug, self.btnMinus, self.btnPlus, self.btnClose }
end

-- ---------------------------------------------------------------- open / close
function Card.open(playerNum, vehicle)
    local c = cards[playerNum]
    if not c then
        c = Card:new(playerNum)
        c:initialise()
        c:instantiate()
        cards[playerNum] = c
    end
    c.vehicle = vehicle
    c.vid = vehicle:getId()
    c.player = getSpecificPlayer(playerNum)
    c.pendingTarget = nil
    c.scroll = 0
    c.key = ""
    c:read()
    c:layout()
    if not c.inUI then c:addToUIManager(); c.inUI = true end
    c:setVisible(true)
    c:bringToTop()
    if c.state ~= "none" then -- plugged in: the server settles now and syncs the part modData
        T.request(c.player, "chargeInfo", { vid = c.vid })
    end
    if JoypadState.players[playerNum + 1] then setJoypadFocus(playerNum, c) end -- JoyPadSetup.lua:546
    return c
end

function Card:close()
    if self.joyfocus and JoypadState.players[self.playerNum + 1] then setJoypadFocus(self.playerNum, nil) end
    self.joyfocus = nil
    if self.inUI then self:removeFromUIManager(); self.inUI = false end
    self.vehicle = nil
end

function Card:onGainJoypadFocus(joypadData)
    ISPanelJoypad.onGainJoypadFocus(self, joypadData)
    self:setISButtonForB(self.btnClose)
    self:layout() -- the B glyph widens the close button (fit below)
    self:setJoypadFocus(self.btnToggle:isVisible() and self.btnToggle or self.btnClose, joypadData)
end

function Card:onLoseJoypadFocus(joypadData)
    ISPanelJoypad.onLoseJoypadFocus(self, joypadData)
    self:clearJoypadFocus(joypadData)
    self:clearISButtonB() -- ISPanelJoypad.lua:303-306
    if self.inUI then self:layout() end
end

function Card:ensureVisible() end -- all interactive buttons sit outside the scrolled detail region

function Card:onMouseWheel(del)
    if not self.scrollMax or self.scrollMax <= 0 then return false end
    local step = math.max(12, math.floor(32 * (self.S or 1)))
    self.scroll = math.max(0, math.min(self.scrollMax, (self.scroll or 0) + del * step))
    return true
end

function Card:onJoypadDirUp(joypadData)
    if self.scrollMax > 0 and (self.singleRow or not self.getMinVisibleRow or (self.joypadIndexY or 1) <= self:getMinVisibleRow()) then
        self:onMouseWheel(-1)
        return
    end
    ISPanelJoypad.onJoypadDirUp(self, joypadData)
end

function Card:onJoypadDirDown(joypadData)
    if self.scrollMax > 0 and (self.singleRow or not self.getMaxVisibleRow or (self.joypadIndexY or 1) >= self:getMaxVisibleRow()) then
        self:onMouseWheel(1)
        return
    end
    ISPanelJoypad.onJoypadDirDown(self, joypadData)
end

-- ---------------------------------------------------------------- actions (server validates everything)
function Card:target()
    return self.pendingTarget or self.st_target or 90
end

function Card:sendTarget(pct)
    if pct == self:target() then return end
    self.pendingTarget, self.sentAt = pct, getTimestampMs()
    T.request(self.player, "chargeTarget", { vid = self.vid, pct = pct })
    self.key = ""
end

function Card:onMinus() self:sendTarget(math.max(MIN_T, self:target() - STEP_T)) end
function Card:onPlus() self:sendTarget(math.min(MAX_T, self:target() + STEP_T)) end

function Card:onToggle()
    if not self.btnToggle.enable then return end
    if self.state == "charging" then
        T.request(self.player, "chargeStop", { vid = self.vid })
    elseif self.state == "stopped" and not self.pendingTarget then
        T.request(self.player, "chargeStart", { vid = self.vid })
    end
end

function Card:onUnplug()
    local Charge = T.Charge
    if Charge and Charge.queueUnplug and self.vehicle then Charge.queueUnplug(self.player, self.vehicle) end
    self:close()
end

-- ---------------------------------------------------------------- reading (10 Hz, strings only on change)
function Card:read()
    local v = self.vehicle
    local part = v and T.Battery.part(v)
    local chg = part and part:getModData().chg
    local state, pct, kw, addKm, addKwh, mins, target, src = "none", 0, 0, 0, 0, 0, 90, ""
    if part then pct = math.floor(T.Battery.pct(part) + 0.5) end
    local reached = false
    if chg then
        local kwh, added, hours, cap = T.Battery.chargeEstimate(part, chg, T.hours())
        pct = cap > 0 and math.min(100, math.floor(kwh * 100 / cap + 0.5)) or 0 -- a worn pack can hold under 1 kWh
        local kmk = T.kmPerKwh(v) -- nil: no range limit (Gas Consumption 0): "+-- km", the game fonts have no ∞
        addKm = kmk and U.len(math.floor(added * kmk + 0.5)) or "--"
        addKwh = math.floor(added * 10 + 0.5)
        mins = math.floor(hours * 60 + 0.5)
        kw = chg.paused and 0 or math.floor(T.Battery.chargeKwAt(chg, cap, kwh) * 10 + 0.5) -- a Supercharger's on its DC curve now; 0 while paused
        target = chg.target or 90
        reached = T.atChargeLimit(cap, kwh, target)
        src = chg.src or ""
        if chg.paused == "full" then state = "full"
        elseif chg.paused == "nopower" then state = "nopower"
        elseif chg.paused then state = "stopped"
        else state = "charging" end
        self.kind = chg.kind
    end
    -- A refused edit has no matching part update. Don't keep showing that target or block Start indefinitely.
    if self.pendingTarget then
        local age = getTimestampMs() - self.sentAt
        if not chg or self.pendingTarget == target or age < 0 or age >= 2000 then self.pendingTarget = nil end
    end
    self.st_target = target
    self.pct = pct
    -- The charger owner may stop and unplug, not start or change the target.
    local deny, own = nil, false
    if chg and self.player then
        local ok, why = T.mayUseCable(self.player, v, true)
        if not ok then deny, own = why, T.chargerOwner(self.player, chg.x, chg.y, chg.z) end
    end
    local imp = U.imperial()
    local key = state .. pct .. "/" .. kw .. "/" .. addKm .. "/" .. addKwh .. "/" .. mins .. "/" .. self:target() .. src
        .. (deny or "") .. (own and "o" or "") .. (imp and "i" or "") .. (self.pendingTarget and "p" or "") .. (reached and "f" or "") .. (self.kind or "")
    if key == self.key then return false end
    self.key = key
    local relayout = self.state ~= state or self.src ~= src or self.displayKind ~= self.kind or self.imp ~= imp
    self.src, self.displayKind, self.imp = src, self.kind, imp
    self.state = state
    local tgt = tostring(self:target())
    local dev = T.Chargers[self.kind]
    self.sTitle = getText(state == "charging" and dev and dev.dc and "IGUI_MinidoracatTesla_Card_Supercharging" or TITLES[state])
    self.sPct = tostring(pct) .. "%"
    self.sDaily, self.sTrip = getText("IGUI_MinidoracatTesla_Card_Daily"), getText("IGUI_MinidoracatTesla_Card_Trip")
    self.sKw = fmt1(kw / 10) .. " kW"
    self.sKind = self.kind and getItemName("Base.MinidoracatTesla_" .. self.kind) or "" -- LuaManager.java:8745-8763
    self.sAddKm = "+" .. tostring(addKm) .. (imp and " mi" or " km")
    self.sAddKwh = getText("IGUI_MinidoracatTesla_Card_AddedKwh", fmt1(addKwh / 10))
    self.sTime = state == "charging" and hmm(mins) or "--"
    self.sToTarget = getText("IGUI_MinidoracatTesla_Card_ToTarget", tgt)
    self.sTarget = getText("IGUI_MinidoracatTesla_Card_Target", tgt)
    self.targetW = getTextManager():MeasureStringX(UIFont.Small, self.sTarget)
    self.sSrc = SRC[src] and getText("IGUI_MinidoracatTesla_Card_Src" .. SRC[src]) or nil
    self.sAlert = (state == "full" and getText("IGUI_MinidoracatTesla_Card_FullHint"))
        or (state == "nopower" and getText(dev and dev.noPower or "IGUI_MinidoracatTesla_Card_NoPowerHint")) -- where it works
        or (state == "none" and getText("IGUI_MinidoracatTesla_Card_NotPluggedHint")) or nil
    self.alertColor = state == "full" and C.ok or (state == "nopower" and C.warn or C.text2)
    local stopping = state == "charging"
    self.btnToggle.label = getText(stopping and "IGUI_MinidoracatTesla_Card_Stop" or "IGUI_MinidoracatTesla_Card_Start")
    self.btnToggle.tip = stopping and "IGUI_MinidoracatTesla_Tip_CardStop"
        or (state == "full" or (state == "stopped" and reached)) and "IGUI_MinidoracatTesla_Tip_CardFull"
        or "IGUI_MinidoracatTesla_Tip_CardStart"
    local canStart = state == "stopped" and not self.pendingTarget and not reached
    setBtnEnable(self.btnToggle, (stopping and (not deny or own)) or (not deny and canStart))
    setBtnEnable(self.btnUnplug, not deny or own)
    setBtnEnable(self.btnMinus, not deny and self:target() > MIN_T)
    setBtnEnable(self.btnPlus, not deny and self:target() < MAX_T)
    for i = 1, 4 do
        local b = self.buttons[i]
        local free = not deny or (own and (b == self.btnUnplug or (b == self.btnToggle and stopping)))
        b.tipKey = free and b.tip or ("IGUI_MinidoracatTesla_Deny_" .. deny)
    end
    return relayout
end

function Card:update()
    ISPanelJoypad.update(self)
    local v = self.vehicle
    if not v then return end
    local p = self.player
    if getVehicleById(self.vid) ~= v or not p or p:isDead() or (p:getVehicle() ~= v and p:DistTo(v) > FAR) then
        self:close()
        return
    end
    local _, hy, _, _, hv = MinidoracatTeslaAPI.hudRect(self.playerNum)
    if self:read() or hy ~= self.hudY or hv ~= self.hudV then self:layout() end -- HUD grew/shrank: stay above it
end

-- ---------------------------------------------------------------- layout and drawing
local function layoutStandard(self, tm, S, screenW, pad, gap, plugged, compact, avail)
    local close = self.btnClose
    local closeW = measureX(tm, close.title) + 2 * gap
    if close.isJoypad and close.joypadTexture then closeW = closeW + 5 + close.joypadTextureWH end
    local toggleW = measureX(tm, self.btnToggle.label) + 6 * gap
    local unplugW = measureX(tm, self.btnUnplug.label) + 6 * gap
    local step = math.max(self.FH + gap, math.floor(32 * S))
    local bh = math.max(self.FH + 2 * gap, math.floor(38 * S))
    local headH = math.max(self.FHL, self.FHM, math.floor(28 * S))
    local srcW = self.sSrc and measureX(tm, self.sSrc) + 2 * gap or 0
    local srcX = pad + 4 * gap + measureX(tm, self.sTitle, UIFont.Medium)
    local pctW = measureX(tm, "100%", UIFont.Large)
    local need = math.max(W * S, srcX + srcW + pctW + pad + gap)
    local tw = measureX(tm, getText("IGUI_MinidoracatTesla_Card_Target", "100")) + 3 * gap
    if plugged then
        local column = math.max(measureX(tm, self.sKw, UIFont.Medium), measureX(tm, self.sAddKm, UIFont.Medium),
            measureX(tm, self.sTime, UIFont.Medium), measureX(tm, self.sAddKwh), measureX(tm, self.sToTarget), measureX(tm, self.sKind) / 2)
        need = math.max(need, 2 * pad + math.max(toggleW + unplugW + closeW + 2 * gap,
            measureX(tm, self.sLimit) + tw + 2 * step + gap, 3 * (column + 2 * gap)))
    end
    local w = math.min(math.ceil(need), screenW - 8)
    local inner = w - 2 * pad
    local space = compact and math.floor(4 * S) or gap * 2
    local y = compact and gap or pad
    local yHead = y
    local ySrc = y + (headH - self.FH) / 2
    y = y + headH + gap
    if self.sSrc and srcX + srcW > w - pad - pctW - gap then
        srcX, ySrc = pad, y
        y = y + self.FH + gap
    end
    local yLimit = y
    local yBar = y + self.FH + gap
    local yRange = yBar + 2 * gap
    y = yRange + self.FH + gap + space
    local yTiles, tileW, kindLines, tileH = nil, nil, nil, nil
    if plugged then
        yTiles, tileW = y, math.floor(inner / 3)
        kindLines = wrapTextLines(tm, self.sKind, tileW - 2 * gap)
        tileH = self.FHM + self.FH * #kindLines + math.floor(4 * S)
        y = y + tileH + space
    end
    local yAlert, alertLines = nil, nil
    if self.sAlert then
        yAlert, alertLines = y, wrapTextLines(tm, self.sAlert, inner - 5 * gap)
        y = y + self.FH * #alertLines + gap + space
    end
    local dividerY, yStep = nil, nil
    if plugged then
        dividerY = y
        y = y + space
        yStep = y
        y = y + step + space
    end
    local yAct = y
    local totalH = y + bh + (compact and gap or pad)
    if totalH > avail then return false, 0, 0 end
    self.slim, self.showBar, self.showScale, self.srcInBody = false, true, true, false
    self.showLimitLabel = plugged
    self.pctFont = UIFont.Large
    self.padX, self.tileGap, self.titleOff, self.srcTextPad, self.alertTextX = pad, gap, 3 * gap, gap, 4 * gap
    self.barH, self.dotOuter, self.dotInner, self.dotS1, self.dotS2 = gap, 8 * S, 5 * S, 0.5, 0.3125
    self.btnIconX, self.btnTextX = 1.5 * gap, 4.5 * gap
    self.scroll, self.scrollMax, self.yBody, self.yBodyEnd = 0, 0, 0, 0
    self.headH, self.yHead, self.srcW, self.srcX, self.ySrc = headH, yHead, srcW, srcX, ySrc
    self.yLimit, self.yBar, self.yRange = yLimit, yBar, yRange
    self.tripX = w - pad - measureX(tm, self.sTrip)
    self.dailyX = math.min(pad + inner * (DAILY_LO + DAILY_HI) / 200, self.tripX - gap - measureX(tm, self.sDaily) / 2)
    self.markerX = pad + inner * self:target() / 100
    self.yTiles, self.tileW, self.kindLines, self.tileH = yTiles, tileW, kindLines, tileH
    self.yAlert, self.alertLines = yAlert, alertLines
    self.dividerY = dividerY
    if plugged then
        local px = w - pad - step
        placeBtn(self.btnPlus, px, yStep, step, step)
        self.xTarget = px - tw
        placeBtn(self.btnMinus, self.xTarget - step, yStep, step, step)
    end
    placeBtn(self.btnToggle, pad, yAct, toggleW, bh)
    placeBtn(self.btnUnplug, pad + toggleW + gap, yAct, unplugW, bh)
    placeBtn(close, w - pad - closeW, yAct, closeW, bh)
    syncJoypadRows(self, false)
    return true, w, totalH
end

-- Tight split-screen / short-viewport layout: trims secondary scale chrome, merges controls onto one row when width
-- allows, and scrolls only the middle detail region so the bottom always stays flush above the HUD.
local function layoutSlim(self, tm, S, screenW, plugged, avail)
    local maxW = screenW - 8
    local vgap = math.max(3, math.floor(4 * S))
    local hgap = math.max(4, math.floor(6 * S))
    local padX = math.max(math.floor(12 * S), math.ceil(5 * S))
    local padY = math.max(4, math.floor(6 * S))
    local iconOff = hgap
    local textOff = iconOff + math.floor(16 * S) + hgap
    local close = self.btnClose
    local closeW = measureX(tm, close.title) + 2 * hgap
    if close.isJoypad and close.joypadTexture then closeW = closeW + 5 + close.joypadTextureWH end
    local toggleW = measureX(tm, self.btnToggle.label) + textOff + hgap
    local unplugW = measureX(tm, self.btnUnplug.label) + textOff + hgap
    local bh = self.FH + 2 * math.max(2, math.floor(4 * S))
    local step = bh
    local twCtrl = measureX(tm, getText("IGUI_MinidoracatTesla_Card_Target", "100")) + 2 * hgap
    local headH = math.max(self.FHM, self.FH, math.floor(24 * S))
    local titleOff = math.floor(20 * S) + hgap
    local titleW = measureX(tm, self.sTitle, UIFont.Medium)
    local pctW = measureX(tm, "100%", UIFont.Medium)
    local srcW = self.sSrc and (measureX(tm, self.sSrc) + 2 * hgap) or 0
    local alertIconW = math.floor(22 * S)
    local headNeed = padX + titleOff + titleW + (self.sSrc and (hgap + srcW) or 0) + hgap + pctW + padX
    local singleCtrlW = toggleW + hgap + unplugW + hgap + step + twCtrl + step + hgap + closeW
    local need = math.max(W * S, headNeed, closeW + 2 * padX)
    if plugged then
        local colW = math.max(measureX(tm, self.sKw, UIFont.Medium), measureX(tm, self.sAddKm, UIFont.Medium),
            measureX(tm, self.sTime, UIFont.Medium), measureX(tm, self.sAddKwh), measureX(tm, self.sToTarget), measureX(tm, self.sKind) / 2)
        need = math.max(need, 2 * padX + math.max(singleCtrlW, 3 * (colW + 2 * hgap)))
    end
    if self.sAlert then need = math.max(need, 2 * padX + alertIconW + measureX(tm, self.sAlert)) end
    local w = math.min(math.ceil(need), maxW)
    local inner = w - 2 * padX
    local singleRow = plugged and (singleCtrlW <= inner)
    local srcX = padX + titleOff + titleW + hgap
    local srcInHeader = self.sSrc ~= nil and (srcX + srcW <= w - padX - pctW - hgap)
    local srcInBody = self.sSrc ~= nil and not srcInHeader
    local barH = math.max(6, math.floor(6 * S))
    local dotOuter = math.max(4, math.floor(5 * S))
    local dotInner = math.max(2, math.floor(3 * S))
    local barBlockH = math.max(barH, dotOuter * 2)
    local tick = math.max(1, math.floor(S))
    local rows = (plugged and not singleRow) and 2 or 1
    local ctrlH = rows == 2 and (step + vgap + bh) or bh
    local divGap = plugged and (vgap + tick + vgap) or vgap
    local showBar = true
    local fixedH = padY + headH + vgap + barBlockH + vgap + divGap + ctrlH + padY
    if fixedH > avail then
        showBar = false
        fixedH = padY + headH + vgap + divGap + ctrlH + padY
    end
    if fixedH > avail then
        padY, vgap = math.max(2, math.floor(2 * S)), 2
        divGap = plugged and (vgap + tick + vgap) or vgap
        local maxBtnH = math.floor((avail - padY * 2 - headH - vgap - divGap - (rows - 1) * vgap) / rows)
        bh = math.max(12, math.min(bh, maxBtnH))
        step = bh
        ctrlH = rows == 2 and (step + vgap + bh) or bh
        fixedH = padY + headH + vgap + divGap + ctrlH + padY
    end
    local yHead = padY
    local yBar, yBody
    if showBar then
        local yBarTop = padY + headH + vgap
        yBar = yBarTop + math.floor((barBlockH - barH) / 2)
        yBody = yBarTop + barBlockH + vgap
    else
        yBody = padY + headH + vgap
    end
    local function measureBody(bw)
        local cy, sY, tY, tW, kLines, tH, aY, aLines = 0, nil, nil, nil, nil, nil, nil, nil
        if srcInBody then
            local sp = math.floor(2 * S)
            sY = yBody + cy + sp
            cy = cy + self.FH + 2 * sp + vgap
        end
        if plugged then
            tW = math.floor(bw / 3)
            kLines = wrapTextLines(tm, self.sKind, tW - hgap)
            tH = self.FHM + self.FH * #kLines + math.floor(2 * S)
            tY = yBody + cy
            cy = cy + tH
        end
        if self.sAlert then
            if cy > 0 then cy = cy + vgap end
            aY = yBody + cy
            aLines = wrapTextLines(tm, self.sAlert, bw - alertIconW)
            cy = cy + self.FH * #aLines
        end
        return cy, sY, tY, tW, kLines, tH, aY, aLines
    end
    local maxBodyH = math.max(0, avail - fixedH)
    local contentH, sY, tY, tW, kLines, tH, aY, aLines = measureBody(inner)
    if contentH > maxBodyH and maxBodyH > 0 then
        contentH, sY, tY, tW, kLines, tH, aY, aLines = measureBody(math.max(40, inner - math.floor(8 * S)))
    end
    local bodyH = math.min(contentH, maxBodyH)
    local yBodyEnd = yBody + bodyH
    local scrollMax = bodyH > 0 and math.max(0, contentH - bodyH) or 0
    local dividerY = plugged and (yBodyEnd + vgap) or nil
    local ctrlY = plugged and (dividerY + tick + vgap) or (yBodyEnd + vgap)
    local totalH = ctrlY + ctrlH + padY
    if avail > 0 and totalH > avail then
        totalH = avail
        ctrlY = math.max(padY, totalH - padY - ctrlH)
        if dividerY then dividerY = ctrlY - tick - vgap end
        yBodyEnd = math.max(yBody, (dividerY or ctrlY) - vgap)
        if yBodyEnd <= yBody then scrollMax = 0 end
    end
    local showLimitLabel = false
    if not plugged then
        local cw = math.min(closeW, inner)
        placeBtn(close, w - padX - cw, ctrlY, cw, bh)
    elseif singleRow then
        placeBtn(self.btnToggle, padX, ctrlY, toggleW, bh)
        placeBtn(self.btnUnplug, padX + toggleW + hgap, ctrlY, unplugW, bh)
        local closeX = w - padX - closeW
        placeBtn(close, closeX, ctrlY, closeW, bh)
        local px = closeX - hgap - step
        placeBtn(self.btnPlus, px, ctrlY, step, bh)
        self.xTarget = px - twCtrl
        placeBtn(self.btnMinus, self.xTarget - step, ctrlY, step, bh)
    else
        local twUse = math.min(twCtrl, math.max(0, inner - 2 * step))
        local px = w - padX - step
        placeBtn(self.btnPlus, px, ctrlY, step, step)
        self.xTarget = px - twUse
        placeBtn(self.btnMinus, self.xTarget - step, ctrlY, step, step)
        showLimitLabel = padX + measureX(tm, self.sLimit) + hgap <= self.btnMinus.x
        local row2Y = ctrlY + step + vgap
        local cw = math.min(closeW, math.max(1, math.floor(inner / 2)))
        local rem = inner - cw - 2 * hgap
        local tw2, uw2 = toggleW, unplugW
        if tw2 + uw2 > rem and rem > 0 then
            local sum = tw2 + uw2
            tw2 = math.max(1, math.floor(rem * tw2 / sum))
            uw2 = math.max(1, rem - tw2)
        end
        placeBtn(self.btnToggle, padX, row2Y, tw2, bh)
        placeBtn(self.btnUnplug, padX + tw2 + hgap, row2Y, uw2, bh)
        placeBtn(close, w - padX - cw, row2Y, cw, bh)
    end
    self.slim, self.showBar, self.showScale, self.srcInBody = true, showBar, false, srcInBody
    self.showLimitLabel = showLimitLabel
    self.pctFont = UIFont.Medium
    self.padX, self.tileGap, self.titleOff, self.srcTextPad, self.alertTextX = padX, hgap, titleOff, hgap, alertIconW
    self.barH, self.dotOuter, self.dotInner, self.dotS1, self.dotS2 = barH, dotOuter, dotInner, dotOuter / (16 * S), dotInner / (16 * S)
    self.btnIconX, self.btnTextX = iconOff, textOff
    self.yBody, self.yBodyEnd, self.scrollMax = yBody, yBodyEnd, scrollMax
    self.scroll = math.max(0, math.min(self.scroll or 0, scrollMax))
    self.headH, self.yHead, self.srcW = headH, yHead, srcW
    self.srcX = srcInBody and padX or srcX
    self.ySrc = srcInBody and sY or (yHead + (headH - self.FH) / 2)
    self.yBar, self.yLimit, self.yRange = yBar, nil, nil
    self.markerX = padX + inner * self:target() / 100
    self.yTiles, self.tileW, self.kindLines, self.tileH = tY, tW, kLines, tH
    self.yAlert, self.alertLines = aY, aLines
    self.dividerY = dividerY
    syncJoypadRows(self, singleRow)
    return w, totalH
end

function Card:layout()
    local tm = getTextManager()
    self.tipKey = nil -- re-measure the hover help at the new scale
    local pn = self.playerNum
    local screenW = getPlayerScreenWidth(pn)
    local S = math.min(tm:getFontHeight(UIFont.Small) / 19, (screenW - 8) / W)
    self.S = S
    self.FH, self.FHM, self.FHL = tm:getFontHeight(UIFont.Small), tm:getFontHeight(UIFont.Medium), tm:getFontHeight(UIFont.Large)
    local k = S >= 1.5 and 2 or 1
    self.A = T.HUDAtlas[k]
    self.tex = getTexture(self.A.tex)
    self.f = S / k
    local pad, gap = math.floor(PAD * S), math.floor(8 * S)
    local plugged = self.state ~= "none"
    self.btnToggle:setVisible(plugged)
    self.btnUnplug:setVisible(plugged)
    self.btnMinus:setVisible(plugged)
    self.btnPlus:setVisible(plugged)
    local top = getPlayerScreenTop(pn)
    local _, hy, _, _, hv = MinidoracatTeslaAPI.hudRect(pn)
    self.hudY, self.hudV = hy, hv
    local bottom = hv and (hy - gap) or (top + getPlayerScreenHeight(pn) - math.floor(130 * S))
    local avail = math.max(0, bottom - top)
    local ok, w, h = layoutStandard(self, tm, S, screenW, pad, gap, plugged, false, avail)
    if not ok then ok, w, h = layoutStandard(self, tm, S, screenW, pad, gap, plugged, true, avail) end
    if not ok then w, h = layoutSlim(self, tm, S, screenW, plugged, avail) end
    self:setWidth(w)
    self:setHeight(h)
    self:setX(getPlayerScreenLeft(pn) + math.floor((screenW - w) / 2))
    self:setY(math.max(top, bottom - h))
end

-- immediate-mode drawing with the HUD helpers (the card is open rarely; no quad cache needed)
local function flush(self)
    local jo, tex, L = self.javaObject, self.tex, self.L
    for i = 1, self.n, 12 do
        jo:DrawSubTextureRGBA(tex, L[i], L[i + 1], L[i + 2], L[i + 3], L[i + 4], L[i + 5], L[i + 6], L[i + 7],
            L[i + 8], L[i + 9], L[i + 10], L[i + 11])
    end
    self.n = 0
end

local function drawScrollBar(self, S, w)
    local viewH = self.yBodyEnd - self.yBody
    if viewH <= 0 or self.scrollMax <= 0 then return end
    local totalH = viewH + self.scrollMax
    local bw = math.max(2, math.floor(3 * S))
    local thumbH = math.min(viewH, math.max(math.floor(14 * S), math.floor(viewH * viewH / totalH)))
    local travel = viewH - thumbH
    local ty = self.yBody + (travel > 0 and math.floor(travel * (self.scroll / self.scrollMax)) or 0)
    local bx = w - math.max(bw + 2, math.floor(6 * S))
    HUD.rect(self, bx, self.yBody, bw, viewH, C.track, 0.7)
    HUD.rect(self, bx, ty, bw, thumbH, C.text3, 1)
end

function Card:prerender()
    if not self.S then return end
    self.L = self.L or {}
    self.n = 0
    local S, w, h = self.S, self.width, self.height
    local pad = self.padX
    local tick = math.max(1, S)
    local bw = w - 2 * pad
    HUD.rrect(self, 0, 0, w, h, math.min(16 * S, math.floor(h / 2)), C.bg, 1)
    HUD.spr(self, self.A.i_bolt, pad, self.yHead + self.headH / 2 - 9 * S, self.state == "charging" and C.ok or C.text2, 1)
    if self.sSrc and not self.srcInBody then
        local sp = self.slim and math.floor(2 * S) or math.floor(3 * S)
        HUD.pill(self, self.srcX, math.max(0, self.ySrc - sp), self.srcW, self.FH + 2 * sp, C.surface, 1)
    end
    if self.showBar and self.yBar then
        local by, bh = self.yBar, self.barH
        HUD.pill(self, pad, by, bw, bh, C.track, 1)
        local fill = math.floor(bw * self.pct / 100)
        if fill >= bh then HUD.pill(self, pad, by, fill, bh, C.ok, 1)
        elseif fill > 0 then HUD.rect(self, pad, by, fill, bh, C.ok, 1) end
        local tx = pad + bw * self:target() / 100
        self.markerX = tx
        HUD.spr(self, self.A.round, tx - self.dotOuter, by + bh / 2 - self.dotOuter, C.bg, 1, self.dotS1)
        HUD.spr(self, self.A.round, tx - self.dotInner, by + bh / 2 - self.dotInner, C.white, 1, self.dotS2)
        if self.showScale then
            local ry = self.yRange
            local x1, x2, x3 = pad + bw * DAILY_LO / 100, pad + bw * DAILY_HI / 100, pad + bw * TRIP_HI / 100
            HUD.rect(self, x1, ry, x3 - x1, tick, C.text3, 1)
            HUD.rect(self, x1, ry - 4 * S, tick, 4 * S, C.text3, 1)
            HUD.rect(self, x2, ry - 4 * S, tick, 4 * S, C.text3, 1)
            HUD.rect(self, x3 - tick, ry - 4 * S, tick, 4 * S, C.text3, 1)
        end
    end
    if self.dividerY then HUD.rect(self, pad, self.dividerY, bw, tick, C.track, 1) end
    local bs = self.buttons
    for i = 1, #bs do
        local b = bs[i]
        if b:isVisible() then
            if b.joypadFocused then
                HUD.rrect(self, b.x - 4 * S, b.y - 4 * S, b.width + 8 * S, b.height + 8 * S, math.min(10 * S, math.floor((b.height + 8 * S) / 2)), C.accent, 1)
                HUD.rrect(self, b.x - 2 * S, b.y - 2 * S, b.width + 4 * S, b.height + 4 * S, math.min(8 * S, math.floor((b.height + 4 * S) / 2)), C.bg, 1)
            end
            if b ~= self.btnClose or b.mouseOver then
                HUD.rrect(self, b.x, b.y, b.width, b.height, math.min(6 * S, math.floor(b.height / 2)), b.mouseOver and C.control or C.track, b.enable and 1 or 0.5)
            end
            if b.label then
                local icon = b == self.btnUnplug and self.A.i_unplug or self.state == "charging" and self.A.i_pause or self.A.i_bolt
                HUD.spr(self, icon, b.x + self.btnIconX, b.y + b.height / 2 - 8 * S, b.enable and C.text or C.disabled, 1)
            end
        end
    end
    local drawBody = not self.slim or self.yBodyEnd > self.yBody
    local clip = drawBody and self.scrollMax > 0
    if clip then
        flush(self)
        self:setStencilRect(0, self.yBody, w, self.yBodyEnd - self.yBody)
    end
    if drawBody then
        local o = clip and self.scroll or 0
        if self.srcInBody and self.sSrc then
            HUD.pill(self, self.srcX, self.ySrc - o - 2 * S, self.srcW, self.FH + 4 * S, C.surface, 1)
        end
        if self.yTiles then
            for i = 1, 2 do HUD.rect(self, pad + i * self.tileW, self.yTiles - o, tick, self.tileH, C.track, 1) end
        end
        if self.yAlert then
            HUD.spr(self, self.state == "full" and self.A.i_check or self.A.i_warn, pad, self.yAlert - o, self.alertColor, 1)
        end
        if clip then drawScrollBar(self, S, w) end
    end
    flush(self)
    if clip then self:clearStencilRect() end
end

function Card:render()
    if not self.S then return end
    local S, w = self.S, self.width
    local pad = self.padX
    local jo, c, c2 = self.javaObject, C.text, C.text2
    jo:DrawText(UIFont.Medium, self.sTitle, pad + self.titleOff, self.yHead + (self.headH - self.FHM) / 2, c[1], c[2], c[3], 1)
    local pctY = self.slim and (self.yHead + (self.headH - self.FHM) / 2) or self.yHead
    self:drawTextRight(self.sPct, w - pad, pctY, c[1], c[2], c[3], 1, self.pctFont)
    if self.sSrc and not self.srcInBody then
        jo:DrawText(UIFont.Small, self.sSrc, self.srcX + self.srcTextPad, self.ySrc, c2[1], c2[2], c2[3], 1)
    end
    if self.showScale then
        local tx = math.min(w - pad - self.targetW, self.markerX - self.targetW / 2)
        jo:DrawText(UIFont.Small, self.sTarget, tx, self.yLimit, c[1], c[2], c[3], 1)
        local ry = self.yRange + math.floor(4 * S)
        self:drawTextCentre(self.sDaily, self.dailyX, ry, c2[1], c2[2], c2[3], 1, UIFont.Small)
        jo:DrawText(UIFont.Small, self.sTrip, self.tripX, ry, c2[1], c2[2], c2[3], 1)
    end
    if self.btnPlus:isVisible() then
        local y = self.btnPlus.y + (self.btnPlus.height - self.FH) / 2
        if self.showLimitLabel then jo:DrawText(UIFont.Small, self.sLimit, pad, y, c2[1], c2[2], c2[3], 1) end
        self:drawTextCentre(self.sTarget, (self.xTarget + self.btnPlus.x) / 2, y, c[1], c[2], c[3], 1, UIFont.Small)
    end
    for i = 1, 2 do
        local b = self.buttons[i]
        if b:isVisible() then
            local col = b.enable and c or C.disabled
            jo:DrawText(UIFont.Small, b.label, b.x + self.btnTextX, b.y + (b.height - self.FH) / 2, col[1], col[2], col[3], 1)
        end
    end
    local drawBody = not self.slim or self.yBodyEnd > self.yBody
    if drawBody then
        local clip = self.scrollMax > 0
        local o = clip and self.scroll or 0
        if clip then self:setStencilRect(0, self.yBody, w, self.yBodyEnd - self.yBody) end
        if self.srcInBody and self.sSrc then
            jo:DrawText(UIFont.Small, self.sSrc, self.srcX + self.srcTextPad, self.ySrc - o, c2[1], c2[2], c2[3], 1)
        end
        if self.yTiles then
            local tw, ty, tg = self.tileW, self.yTiles - o, self.tileGap
            local ty2 = ty + self.FHM + math.floor((self.slim and 2 or 4) * S)
            jo:DrawText(UIFont.Medium, self.sKw, pad, ty, c[1], c[2], c[3], 1)
            for i, line in ipairs(self.kindLines) do
                jo:DrawText(UIFont.Small, line, pad, ty2 + (i - 1) * self.FH, c2[1], c2[2], c2[3], 1)
            end
            jo:DrawText(UIFont.Medium, self.sAddKm, pad + tw + tg, ty, c[1], c[2], c[3], 1)
            jo:DrawText(UIFont.Small, self.sAddKwh, pad + tw + tg, ty2, c2[1], c2[2], c2[3], 1)
            jo:DrawText(UIFont.Medium, self.sTime, pad + 2 * tw + tg, ty, c[1], c[2], c[3], 1)
            jo:DrawText(UIFont.Small, self.sToTarget, pad + 2 * tw + tg, ty2, c2[1], c2[2], c2[3], 1)
        end
        if self.yAlert then
            for i, line in ipairs(self.alertLines) do
                jo:DrawText(UIFont.Small, line, pad + self.alertTextX, self.yAlert - o + (i - 1) * self.FH, c[1], c[2], c[3], 1)
            end
        end
        if clip then self:clearStencilRect() end
    end
    -- hover help: the button under the mouse, or the joypad-focused one
    local bs = self.buttons
    for i = 1, #bs do
        local b = bs[i]
        if b:isVisible() and (b.joypadFocused or b:isMouseOver()) then
            HUD.drawTip(self, b.tipKey, b.x, b.y, b.width, b.height)
            break
        end
    end
end

Events.OnResolutionChange.Add(function()
    for _, c in pairs(cards) do
        if c.vehicle then c:layout() end
    end
end)

-- ---------------------------------------------------------------- public API for other mods (AutoDrive FSD card)
-- Contract: references/hud.md "chargeCardRect". Same coordinates and cost rules as hudRect: where the card is drawn now.
MinidoracatTeslaAPI = MinidoracatTeslaAPI or {}
function MinidoracatTeslaAPI.chargeCardRect(playerNum)
    local c = cards[playerNum or 0]
    if not c or not c.vehicle or not c.inUI then return 0, 0, 0, 0, false end
    return c.x, c.y, c.width, c.height, c:isVisible()
end

return Card
