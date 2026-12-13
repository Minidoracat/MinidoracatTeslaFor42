-- Charging status card: opened from the radial menu (and by other menus via MinidoracatTesla.ChargeCard.open).
-- Reads battery-part modData `chg` (architecture.md §4) and projects kw * (now - last) itself, so it never
-- waits for a packet; asks the server once for a fresh settlement (`chargeInfo`) when opened.
require "ISUI/ISPanelJoypad"
require "ISUI/ISButton"
require "MinidoracatTesla/Core"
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
    return o
end

local function styleButton(b)
    b.displayBackground = false -- ISButton would give disabled buttons an opaque black box with a red border
    b.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    b.backgroundColorMouseOver = { r = 1, g = 1, b = 1, a = 0.08 }
    b.borderColor = { r = 1, g = 1, b = 1, a = 0 }
    b.textColor = { r = C.text[1], g = C.text[2], b = C.text[3], a = 1 }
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
        kw = math.floor(T.Battery.chargeKwAt(chg, cap, kwh) * 10 + 0.5) -- a Supercharger's on its DC curve now
        target = chg.target or 90
        reached = cap * target / 100 - kwh <= T.KWH_EPS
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
    self.btnToggle:setEnable((stopping and (not deny or own)) or (not deny and canStart))
    self.btnUnplug:setEnable(not deny or own)
    self.btnMinus:setEnable(not deny and self:target() > MIN_T)
    self.btnPlus:setEnable(not deny and self:target() < MAX_T)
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
function Card:layout()
    local tm = getTextManager()
    self.tipKey = nil -- re-measure the hover help at the new scale
    local S = tm:getFontHeight(UIFont.Small) / 19
    local pn = self.playerNum
    S = math.min(S, (getPlayerScreenWidth(pn) - 8) / W)
    self.S = S
    self.FH, self.FHM, self.FHL = tm:getFontHeight(UIFont.Small), tm:getFontHeight(UIFont.Medium), tm:getFontHeight(UIFont.Large)
    local k = S >= 1.5 and 2 or 1
    self.A = T.HUDAtlas[k]
    self.tex = getTexture(self.A.tex)
    self.f = S / k
    local pad, gap = math.floor(PAD * S), math.floor(8 * S)
    local plugged = self.state ~= "none"
    local function width(t, ...)
        local font = ...
        return tm:MeasureStringX(font or UIFont.Small, t)
    end
    local function wrap(s, maxW)
        local lines = {}
        while width(s) > maxW do
            local line, tail = T.cutLine(s, maxW, UIFont.Small)
            lines[#lines + 1], s = line, tail
        end
        lines[#lines + 1] = s
        return lines
    end
    local function place(b, x, y, w, h)
        b:setX(x); b:setY(y); b:setWidth(w); b:setHeight(h)
    end
    local close = self.btnClose
    local closeW = width(close.title) + 2 * gap
    if close.isJoypad and close.joypadTexture then closeW = closeW + 5 + close.joypadTextureWH end
    local toggleW = width(self.btnToggle.label) + 6 * gap
    local unplugW = width(self.btnUnplug.label) + 6 * gap
    local step = math.max(self.FH + gap, math.floor(32 * S))
    local bh = math.max(self.FH + 2 * gap, math.floor(38 * S))
    self.headH = math.max(self.FHL, self.FHM, math.floor(28 * S))
    self.srcW = self.sSrc and width(self.sSrc) + 2 * gap or 0
    self.srcX = pad + 4 * gap + width(self.sTitle, UIFont.Medium)
    local need = math.max(W * S, self.srcX + self.srcW + width("100%", UIFont.Large) + pad + gap)
    local tw = width(getText("IGUI_MinidoracatTesla_Card_Target", "100")) + 3 * gap
    if plugged then
        local column = math.max(width(self.sKw, UIFont.Medium), width(self.sAddKm, UIFont.Medium),
            width(self.sTime, UIFont.Medium), width(self.sAddKwh), width(self.sToTarget), width(self.sKind) / 2)
        need = math.max(need, 2 * pad + math.max(toggleW + unplugW + closeW + 2 * gap,
            width(self.sLimit) + tw + 2 * step + gap, 3 * (column + 2 * gap)))
    end
    local w = math.min(math.ceil(need), getPlayerScreenWidth(pn) - 8)
    local inner = w - 2 * pad
    local top = getPlayerScreenTop(pn)
    local _, hy, _, _, hv = MinidoracatTeslaAPI.hudRect(pn)
    self.hudY, self.hudV = hy, hv
    local bottom = hv and (hy - gap) or (top + getPlayerScreenHeight(pn) - math.floor(130 * S))
    local compact = bottom - top < (self.sAlert and 395 or 348) * S
    local space = compact and math.floor(4 * S) or gap * 2
    local y = compact and gap or pad
    self.yHead = y
    self.ySrc = y + (self.headH - self.FH) / 2
    y = y + self.headH + gap
    if self.sSrc and self.srcX + self.srcW > w - pad - width("100%", UIFont.Large) - gap then
        self.srcX, self.ySrc = pad, y
        y = y + self.FH + gap
    end
    self.yLimit = y
    self.yBar = y + self.FH + gap
    self.tripX = w - pad - width(self.sTrip)
    self.dailyX = math.min(pad + inner * (DAILY_LO + DAILY_HI) / 200, self.tripX - gap - width(self.sDaily) / 2)
    self.yRange = self.yBar + 2 * gap
    y = self.yRange + self.FH + gap + space
    self.yTiles, self.yAlert = nil, nil
    if plugged then
        self.yTiles, self.tileW = y, math.floor(inner / 3)
        self.kindLines = wrap(self.sKind, self.tileW - 2 * gap)
        self.tileH = self.FHM + self.FH * #self.kindLines + math.floor(4 * S)
        y = y + self.tileH + space
    end
    if self.sAlert then
        self.yAlert, self.alertLines = y, wrap(self.sAlert, inner - 5 * gap)
        y = y + self.FH * #self.alertLines + gap + space
    end
    self.btnToggle:setVisible(plugged)
    self.btnUnplug:setVisible(plugged)
    self.btnMinus:setVisible(plugged)
    self.btnPlus:setVisible(plugged)
    if plugged then
        self.dividerY = y
        y = y + space
        local px = w - pad - step
        place(self.btnPlus, px, y, step, step)
        self.xTarget = px - tw
        place(self.btnMinus, self.xTarget - step, y, step, step)
        y = y + step + space
    end
    place(self.btnToggle, pad, y, toggleW, bh)
    place(self.btnUnplug, pad + toggleW + gap, y, unplugW, bh)
    place(close, w - pad - closeW, y, closeW, bh)
    y = y + bh + (compact and gap or pad)
    self:setWidth(w)
    self:setHeight(y)
    self:setX(getPlayerScreenLeft(pn) + math.floor((getPlayerScreenWidth(pn) - w) / 2))
    self:setY(math.max(top, bottom - y))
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

function Card:prerender()
    if not self.S then return end
    self.L = self.L or {}
    self.n = 0
    local S, w, h = self.S, self.width, self.height
    local pad = math.floor(PAD * S)
    local gap = math.floor(8 * S)
    HUD.rrect(self, 0, 0, w, h, 16 * S, C.bg, 1)
    HUD.spr(self, self.A.i_bolt, pad, self.yHead + self.headH / 2 - 9 * S, self.state == "charging" and C.ok or C.text2, 1)
    if self.sSrc then HUD.pill(self, self.srcX, self.ySrc - 3 * S, self.srcW, self.FH + 6 * S, C.surface, 1) end
    local bw, by = w - 2 * pad, self.yBar
    HUD.pill(self, pad, by, bw, gap, C.track, 1)
    local fill = math.floor(bw * self.pct / 100)
    if fill >= gap then HUD.pill(self, pad, by, fill, gap, C.ok, 1)
    elseif fill > 0 then HUD.rect(self, pad, by, fill, gap, C.ok, 1) end
    local tx = pad + bw * self:target() / 100
    self.markerX = tx
    HUD.spr(self, self.A.round, tx - 8 * S, by + gap / 2 - 8 * S, C.bg, 1, 0.5)
    HUD.spr(self, self.A.round, tx - 5 * S, by + gap / 2 - 5 * S, C.white, 1, 0.3125)
    local ry, tick = self.yRange, math.max(1, S)
    local x1, x2, x3 = pad + bw * DAILY_LO / 100, pad + bw * DAILY_HI / 100, pad + bw * TRIP_HI / 100
    HUD.rect(self, x1, ry, x3 - x1, tick, C.text3, 1)
    HUD.rect(self, x1, ry - 4 * S, tick, 4 * S, C.text3, 1)
    HUD.rect(self, x2, ry - 4 * S, tick, 4 * S, C.text3, 1)
    HUD.rect(self, x3 - tick, ry - 4 * S, tick, 4 * S, C.text3, 1)
    if self.yTiles then
        for i = 1, 2 do HUD.rect(self, pad + i * self.tileW, self.yTiles, tick, self.tileH, C.track, 1) end
        HUD.rect(self, pad, self.dividerY, bw, tick, C.track, 1)
    end
    if self.yAlert then
        HUD.spr(self, self.state == "full" and self.A.i_check or self.A.i_warn, pad, self.yAlert, self.alertColor, 1)
    end
    local bs = self.buttons
    for i = 1, #bs do
        local b = bs[i]
        if b:isVisible() then
            if b.joypadFocused then
                HUD.rrect(self, b.x - 4 * S, b.y - 4 * S, b.width + 8 * S, b.height + 8 * S, 10 * S, C.accent, 1)
                HUD.rrect(self, b.x - 2 * S, b.y - 2 * S, b.width + 4 * S, b.height + 4 * S, 8 * S, C.bg, 1)
            end
            if b ~= self.btnClose or b.mouseOver then
                HUD.rrect(self, b.x, b.y, b.width, b.height, 6 * S, b.mouseOver and C.control or C.track, b.enable and 1 or 0.5)
            end
            if b.label then
                local icon = b == self.btnUnplug and self.A.i_unplug or self.state == "charging" and self.A.i_pause or self.A.i_bolt
                HUD.spr(self, icon, b.x + 1.5 * gap, b.y + b.height / 2 - 8 * S, b.enable and C.text or C.disabled, 1)
            end
        end
    end
    flush(self)
end

function Card:render()
    if not self.S then return end
    local S, w = self.S, self.width
    local pad, gap = math.floor(PAD * S), math.floor(8 * S)
    local jo, c, c2 = self.javaObject, C.text, C.text2
    jo:DrawText(UIFont.Medium, self.sTitle, pad + 3 * gap, self.yHead + (self.headH - self.FHM) / 2, c[1], c[2], c[3], 1)
    self:drawTextRight(self.sPct, w - pad, self.yHead, c[1], c[2], c[3], 1, UIFont.Large)
    if self.sSrc then jo:DrawText(UIFont.Small, self.sSrc, self.srcX + gap, self.ySrc, c2[1], c2[2], c2[3], 1) end
    local tx = math.min(w - pad - self.targetW, self.markerX - self.targetW / 2)
    jo:DrawText(UIFont.Small, self.sTarget, tx, self.yLimit, c[1], c[2], c[3], 1)
    local ry = self.yRange + math.floor(4 * S)
    self:drawTextCentre(self.sDaily, self.dailyX, ry, c2[1], c2[2], c2[3], 1, UIFont.Small)
    jo:DrawText(UIFont.Small, self.sTrip, self.tripX, ry, c2[1], c2[2], c2[3], 1)
    if self.yTiles then
        local tw, ty = self.tileW, self.yTiles
        local ty2 = ty + self.FHM + math.floor(4 * S)
        jo:DrawText(UIFont.Medium, self.sKw, pad, ty, c[1], c[2], c[3], 1)
        for i, line in ipairs(self.kindLines) do
            jo:DrawText(UIFont.Small, line, pad, ty2 + (i - 1) * self.FH, c2[1], c2[2], c2[3], 1)
        end
        jo:DrawText(UIFont.Medium, self.sAddKm, pad + tw + gap, ty, c[1], c[2], c[3], 1)
        jo:DrawText(UIFont.Small, self.sAddKwh, pad + tw + gap, ty2, c2[1], c2[2], c2[3], 1)
        jo:DrawText(UIFont.Medium, self.sTime, pad + 2 * tw + gap, ty, c[1], c[2], c[3], 1)
        jo:DrawText(UIFont.Small, self.sToTarget, pad + 2 * tw + gap, ty2, c2[1], c2[2], c2[3], 1)
        local y = self.btnPlus.y + (self.btnPlus.height - self.FH) / 2
        jo:DrawText(UIFont.Small, self.sLimit, pad, y, c2[1], c2[2], c2[3], 1)
        self:drawTextCentre(self.sTarget, (self.xTarget + self.btnPlus.x) / 2, y, c[1], c[2], c[3], 1, UIFont.Small)
    end
    if self.yAlert then
        for i, line in ipairs(self.alertLines) do
            jo:DrawText(UIFont.Small, line, pad + 4 * gap, self.yAlert + (i - 1) * self.FH, c[1], c[2], c[3], 1)
        end
    end
    for i = 1, 2 do
        local b = self.buttons[i]
        if b:isVisible() then
            local col = b.enable and c or C.disabled
            jo:DrawText(UIFont.Small, b.label, b.x + 4.5 * gap, b.y + (b.height - self.FH) / 2, col[1], col[2], col[3], 1)
        end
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
