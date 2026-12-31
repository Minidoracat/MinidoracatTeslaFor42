-- Tesla HUD (client): vanilla dashboard hand-over, hudRect contract, zero-allocation redraw, read model, radial menu.
-- Engine-only behaviour (real drawing, focus, screenshots) is covered by E2E hud-sp / hud-mp.
local check = H.check

-- ---------------------------------------------------------------- client fakes (only what HUD*.lua touches)
H.side(true, false)
local SCREEN_W, SCREEN_H = 1920, 1080
function getPlayerScreenLeft() return 0 end
function getPlayerScreenTop() return 0 end
function getPlayerScreenWidth() return SCREEN_W end
function getPlayerScreenHeight() return SCREEN_H end
UIFont = { Small = "Small", Medium = "Medium", Large = "Large" }
local fontH = 19
function getTextManager()
    return { getFontHeight = function() return fontH end, MeasureStringX = function(_, _, s) return #s * 8 end }
end
function getTexture(path) return { path = path } end
BaseVehicle = { getFakeSpeedModifier = function() return 1.0 end }
local sounds = {}
function getSpecificPlayer() return { playSound = function(_, s) sounds[#sounds + 1] = s end } end
HaloTextHelper = { addBadText = function() end }
UIManager = { getSpeedControls = function() return { getCurrentGameSpeed = function() return 1 end } end }

local drawCalls = 0
ISUIElement = {}
ISUIElement.__index = ISUIElement
function ISUIElement:derive(name) local t = { Type = name }; setmetatable(t, { __index = self }); t.__index = t; return t end
function ISUIElement:new(x, y, w, h)
    local o = { x = x, y = y, width = w, height = h, visible = true }
    setmetatable(o, self); self.__index = self
    return o
end
function ISUIElement:initialise() end
function ISUIElement:instantiate()
    self.javaObject = {
        DrawSubTextureRGBA = function() drawCalls = drawCalls + 1 end,
        DrawText = function(_, font, text, x, y)
            drawCalls = drawCalls + 1
            lastText = text
            if type(x) ~= "number" or type(y) ~= "number" then badText = (badText or 0) + 1 end -- Java NPEs on nil
        end,
    }
end
function ISUIElement:setWidth(w) self.width = w end
function ISUIElement:setHeight(h) self.height = h end
function ISUIElement:setX(x) self.x = x end
function ISUIElement:setY(y) self.y = y end
function ISUIElement:setVisible(v) self.visible = v end
function ISUIElement:isVisible() return self.visible end
function ISUIElement:addToUIManager() self.inManager = true end
function ISUIElement:removeFromUIManager() self.inManager = false end

-- vanilla dashboard: setVehicle mirrors ISVehicleDashboard.lua:180-229 (visible + add, or remove; out again while all UI
-- is hidden)
local vdashes = {}
function getPlayerVehicleDashboard(pn) return vdashes[pn] end
ISUIHandler = { allUIVisible = true }
function ISUIHandler.setVisibleAllUI() end -- restores only what was visible when hidden (ISUIHandler.lua:16-25): no dashboard
function ISUIHandler.toggleUI() -- ISUIHandler.lua:30-33
    ISUIHandler.allUIVisible = not ISUIHandler.allUIVisible
    ISUIHandler.setVisibleAllUI(ISUIHandler.allUIVisible)
end
ISVehicleDashboard = ISUIElement:derive("ISVehicleDashboard")
function ISVehicleDashboard:setVehicle(vehicle)
    vdashes[self.playerNum] = self
    self.vehicle = vehicle
    if not vehicle then self:removeFromUIManager(); return end
    self:setVisible(true)
    self:addToUIManager()
    if not ISUIHandler.allUIVisible then self:removeFromUIManager() end
end
local vanillaSetVehicle = ISVehicleDashboard.setVehicle
H.stub("ISUI/ISUIElement")
H.stub("Vehicles/ISUI/ISVehicleDashboard")

-- radial menu: vanilla's ISRadialMenu (ISRadialMenu.lua:37-53 clear/addSlice, :78-89 center, :117-126 undisplay) and its
-- toggle (ISVehicleMenu.lua:57-79,225-241): cleared first, a press while shown hides it; else vanilla's slices and its
-- own "Sleep" (:225), shown, a controller's focus on it. `hotwireSlice` set = vanilla's hotwire slice for a keyless
-- driver (:109-121) before Sleep. A pick hides the ring BEFORE its command runs (onMouseDown :18-26,
-- onJoypadButtonReleased :106-115): `pick` below. UIManager adds and removes at its next update (UIManager.java:112-123,
-- 494-503) and isReallyVisible = visible and in its list (UIElement.java:1782-1790): a command run by a pick still sees
-- the ring shown, a ring just added is not shown yet; `frame()` is that update
local menu, hotwireSlice = { slices = {}, inUI = false, visible = true, playerNum = 0 }, nil
function menu:isReallyVisible() return self.visible and self.inUI end
function menu:setVisible(v) self.visible = v end
function menu:addSlice(text, tex, fn, a1, a2, a3, a4, a5, a6)
    self.slices[#self.slices + 1] = { text = text, tex = tex, fn = fn, a1 = a1, a2 = a2, a3 = a3,
        command = { fn, a1, a2, a3, a4, a5, a6 } }
end
function menu:setSliceText(i, text) self.slices[i].text = text end -- ISRadialMenu.lua:55
function menu:setSliceTexture(i, tex) self.slices[i].tex = tex end
function menu:clear() self.slices = {} end
function menu:getWidth() return 400 end
function menu:getHeight() return 400 end
function menu:setX(x) self.x = x end
function menu:setY(y) self.y = y end
function menu:center() self:setX(SCREEN_W / 2 - 200); self:setY(SCREEN_H / 2 - 200) end
function menu:addToUIManager() self.pending = "add" end
function menu:removeFromUIManager() self.pending = "remove" end
function menu:setHideWhenButtonReleased(b) self.hideWhenButtonReleased = b end
function menu:undisplay() self:removeFromUIManager(); if self.joyfocus then self.joyfocus.focus = nil end end
function setJoypadFocus(_, el) menu.focusTo = el end -- what took the controller's focus
Joypad = Joypad or { DPadUp = "DPadUp" }
function getPlayerRadialMenu() return menu end
ISVehicleMenu = { onSleep = function() end, onHotwire = function() end, onStartEngine = function() end,
    showRadialMenuOutside = function() end }
ISVehicleMenu.showRadialMenu = function(pl)
    if not pl:getVehicle() then ISVehicleMenu.showRadialMenuOutside(pl); return end -- :61-65
    menu:clear()
    if menu:isReallyVisible() then menu:undisplay(); return end
    menu:addSlice("vanilla")
    if hotwireSlice then menu:addSlice(hotwireSlice.text, nil, hotwireSlice.fn) end
    menu:addSlice("Sleep", nil, ISVehicleMenu.onSleep)
    menu:addToUIManager()
    if JoypadState and JoypadState.players[pl:getPlayerNum() + 1] then
        menu:setHideWhenButtonReleased(Joypad.DPadUp)
        setJoypadFocus(pl:getPlayerNum(), menu)
        pl:setJoypadIgnoreAimUntilCentered(true)
    end
end
H.stub("Vehicles/ISUI/ISVehicleMenu")
ISWorldObjectContextMenu = { getBedQuality = function() return "badBed" end } -- vanilla: any car seat (ISWorldObjectContextMenu.lua:2923-2934)
H.stub("ISUI/ISWorldObjectContextMenu")

require "MinidoracatTesla/ParkModes"
require "MinidoracatTesla/HUD"
require "MinidoracatTesla/HUDRadial"
require "MinidoracatTesla/Thruster" -- shared (in game every shared file loads before the client's)
local T = MinidoracatTesla
local HUD = T.HUD

-- vehicle fake on top of H.vehicle (doors, transmission, throttle)
local function car(o)
    local v = H.vehicle(o)
    v.gear, v.throttle, v.lights, v.locked = 0, 0, false, false
    for _, id in ipairs({ "DoorFrontLeft", "DoorFrontRight", "DoorRearLeft", "DoorRearRight", "TrunkDoor" }) do
        local d = { open = false }
        function d:isOpen() return self.open end
        v.parts[id] = { door = d, getDoor = function(self) return self.door end, getModData = function() return {} end,
            getInventoryItem = function() return {} end }
    end
    function v:getTransmissionNumber() return self.gear end
    function v:getThrottle() return self.throttle end
    function v:getHeadlightsOn() return self.lights end
    function v:areAllDoorsLocked() return self.locked end
    function v:isStarting() return false end
    function v:isHotwired() return false end
    return v
end

-- ---------------------------------------------------------------- hand-over
H.section("dashboard hand-over")
local dash = ISVehicleDashboard:new(0, 0, 552, 121)
dash.playerNum = 0
local _, _, _, _, vis0 = MinidoracatTeslaAPI.hudRect(0)
check(vis0 == false, "hudRect: no HUD yet -> visible=false")

local tesla = car({ kwh = 39.2 }) -- 50% of the 78.4 kWh pack
dash:setVehicle(tesla)
local h = HUD.get(0)
check(dash.inManager == true and dash.visible == false, "tesla: vanilla stays in UIManager but invisible")
check(h.inManager == true and h.vehicle == tesla, "tesla: HUD shown and attached")
local x, y, w, hh, vis = MinidoracatTeslaAPI.hudRect(0)
check(vis == true and w == 506 and hh == 162 and h.dockY == 122 and y + hh == SCREEN_H and x == (SCREEN_W - 506) / 2,
    "hudRect: 506x162 at S=1 (122 main + 40 black dock), bottom-centre of the player screen (" .. w .. "x" .. hh .. ")")
-- shared HUD.C official palette contract (existing keys updated + black / disabled / control added)
local function hexEq(c, r, g, b)
    return c ~= nil and math.abs(c[1] - r / 255) < 1e-4 and math.abs(c[2] - g / 255) < 1e-4 and math.abs(c[3] - b / 255) < 1e-4
end
check(hexEq(HUD.C.bg, 0x17, 0x17, 0x17) and hexEq(HUD.C.surface, 0x1F, 0x20, 0x23)
    and hexEq(HUD.C.track, 0x2A, 0x2B, 0x2E) and hexEq(HUD.C.text, 0xF3, 0xF3, 0xF3)
    and hexEq(HUD.C.text2, 0x98, 0x99, 0x99) and hexEq(HUD.C.text3, 0x8A, 0x8B, 0x8B)
    and hexEq(HUD.C.accent, 0x43, 0x71, 0xF4) and hexEq(HUD.C.accentFill, 0x32, 0x68, 0xFE)
    and hexEq(HUD.C.ok, 0x33, 0xC7, 0x58) and hexEq(HUD.C.warn, 0xFD, 0xE4, 0x4A)
    and hexEq(HUD.C.danger, 0xFF, 0x4D, 0x4F) and hexEq(HUD.C.red, 0xFF, 0x31, 0x31)
    and hexEq(HUD.C.black, 0x00, 0x00, 0x00) and hexEq(HUD.C.disabled, 0x50, 0x51, 0x52)
    and hexEq(HUD.C.control, 0x35, 0x35, 0x35),
    "HUD.C matches official DESIGN.md palette tokens")

dash:removeFromUIManager() -- joypad inventory opens (ISInventoryPage.lua:774)
check(h.inManager == false and select(5, MinidoracatTeslaAPI.hudRect(0)) == false, "joypad inventory: HUD hidden, hudRect not visible")
dash:addToUIManager() -- and closes (:759)
check(h.inManager == true and dash.visible == false, "joypad inventory closed: HUD back, vanilla still hidden")

local gas = car({ script = "Base.CarNormal" })
dash:setVehicle(gas)
check(dash.visible == true and h.inManager == false, "normal car: vanilla visible, HUD hidden")
dash:setVehicle(nil)
dash:setVehicle(nil) -- damageChecker calls this every tick on foot
check(h.inManager == false and h.vehicle == nil, "on foot: HUD stays hidden (repeated nil is harmless)")

-- card #233-6: another mod turns the vanilla dashboard back on, or replaces setVehicle without chaining ours
dash:setVehicle(tesla)
dash:setVisible(true) -- e.g. its OnEnterVehicle handler
h:update()
check(dash.visible == false and h.visible == true, "another mod shows the vanilla dashboard: the next update hides it again")
dash:setVehicle(nil)
local ownSetVehicle = ISVehicleDashboard.setVehicle
ISVehicleDashboard.setVehicle = vanillaSetVehicle
dash:setVehicle(tesla)
check(dash.visible == false and h.inManager == true and h.vehicle == tesla,
    "setVehicle replaced by a vanilla copy: the Tesla HUD still takes over")
dash:setVehicle(nil)
ISVehicleDashboard.setVehicle = ownSetVehicle
-- all UI hidden while getting in: vanilla takes the dashboard out (ISVehicleDashboard.lua:226-228)
ISUIHandler.toggleUI()
dash:setVehicle(tesla)
check(dash.inManager == false and h.inManager == false, "UI hidden while getting in: neither dashboard shown")
ISUIHandler.setVisibleAllUI(true) -- closing ESC with the UI still toggled off (MainScreen.lua:1718)
check(dash.inManager == false and h.inManager == false, "... ESC closed, UI still off: still nothing")
ISUIHandler.toggleUI()
check(h.inManager == true and h.visible == true and h.vehicle == tesla and dash.inManager == true and dash.visible == false,
    "... UI shown again: Tesla HUD back, vanilla in UIManager but hidden")
ISUIHandler.toggleUI(); ISUIHandler.toggleUI()
check(h.visible == true and dash.inManager == true, "... a later toggle seated: unchanged (flag spent)")
dash:setVehicle(nil)

-- split screen (4 players at 1280x720 = 640 wide) and big fonts: the strip shrinks to fit its quarter
SCREEN_W, fontH = 640, 33
dash:setVehicle(tesla)
local xq, _, wq, _, visq = MinidoracatTeslaAPI.hudRect(0)
check(visq and wq <= 632 and xq >= 0 and xq + wq <= 640, "640 px wide split view at font 4x: fits (" .. wq .. " px)")
SCREEN_W, fontH = 1920, 19
dash:setVehicle(nil)

-- ---------------------------------------------------------------- a start's phone key comes back (KeysUI.phoneBack)
H.section("phone key back from the ignition once the start ends")
do
    local keysUI, backs = T.KeysUI, 0
    T.KeysUI = { phoneBack = function() backs = backs + 1 end, checkSoon = function() end }
    local c = car({ kwh = 30 })
    dash:setVehicle(c)
    h:update()
    check(backs == 0, "getting in: nothing asked (a phone key lying in the ignition stays)")
    c.starting = true
    h:update()
    check(backs == 0, "starting: not yet (StartingSuccess would put the key back)")
    c.starting, c.running = false, true
    h:update(); h:update()
    check(backs == 1, "running: asked once")
    c.starting, c.running = true, false
    h:update()
    dash:setVehicle(tesla)
    h:update()
    check(backs == 1, "another car: the last car's start is forgotten")
    dash:setVehicle(c)
    check(backs == 1, "back in mid-start: not yet")
    c.starting = false
    h:update()
    check(backs == 2, "the start failed (back to idle): asked too")
    -- hidden over the end of the start (gamepad inventory: ISInventoryPage.lua:759,774), nobody known in the seat
    -- (this fake has no driver): asked once it is shown again, same car and seat
    c.starting = true
    h:update()
    dash:removeFromUIManager()
    check(h.inManager == false, "hidden, no driver in the seat: out of UIManager")
    c.starting, c.running = false, true
    dash:addToUIManager()
    h:update()
    check(backs == 3, "HUD hidden while the start ended: asked once when it is back")
    c.running = false
    -- hidden with its driver seated: stays in UIManager unseen and still sees the start end
    c.driver = h.character
    dash:removeFromUIManager()
    check(h.inManager == true and h.visible == false and h.vehicle == nil and select(5, MinidoracatTeslaAPI.hudRect(0)) == false,
        "hidden, its driver seated: unseen, still in UIManager, hudRect not visible")
    c.starting = true
    h:update()
    c.starting, c.running = false, true
    h:update(); h:update()
    check(backs == 4, "... a whole start while hidden: asked once")
    dash:addToUIManager()
    c.driver = h.character
    h:update()
    check(backs == 4 and h.visible == true and h.vehicle == c, "... shown again: nothing asked twice")
    c.running = false
    -- all UI hidden before getting in: vanilla adds, then removes the dashboard (ISVehicleDashboard.lua:219-228)
    c.driver = nil
    dash:setVehicle(nil)
    dash:setVehicle(c)
    c.driver = h.character
    dash:removeFromUIManager()
    c.starting = true
    h:update()
    c.starting, c.running = false, true
    h:update()
    check(backs == 5 and h.visible == false, "UI hidden before getting in: the start is still seen")
    c.driver = nil
    h:update()
    check(h.inManager == false and h.dark == nil, "... the driver left: out of UIManager")
    c.running = false
    dash:setVehicle(nil)
    T.KeysUI = keysUI
end

-- ---------------------------------------------------------------- D1: the soft landing's watch with the dashboard dark
H.section("thrusters: a fall still watched with all UI hidden")
do
    local c = car({ kwh = 30 })
    local spec = T.spec(c)
    local watch, seen = T.Thruster.watch, {}
    T.Thruster.watch = function(_, v) seen[#seen + 1] = v end
    dash:setVehicle(c)
    c.driver = h.character
    dash:removeFromUIManager()
    h:update()
    check(h.vehicle == nil and h.dark == c and #seen == 0, "dark, a car without thrusters: nothing watched")
    spec.thruster = {}
    h:update()
    check(#seen == 1 and seen[1] == c, "D1: dark, a car with thrusters: its fall still watched (Thruster.watch)")
    spec.thruster = nil
    T.Thruster.watch = watch
    c.driver = nil
    h:update()
    dash:setVehicle(nil)
end

-- ---------------------------------------------------------------- read model
H.section("read model")
dash:setVehicle(tesla)
check(h.st.gear == 1 and h.st.kmh == 0 and h.st.pct == 50, "parked: P, 0 km/h, 50%")
tesla.running, tesla.gear, tesla.throttle, tesla.speed = true, 1, 0.6, 40
h:update()
check(h.st.gear == 4 and h.st.use == 6 and h.st.kmh == 40, "driving: D, throttle 0.6 -> use 6, 40 km/h")
check(sounds[#sounds] == "VehicleInsertIgnitionKey", "ignition sound kept from vanilla prerender")
tesla.gear, tesla.throttle, tesla.speed = 0, 0, 39.5
h:update()
check(h.st.gear == 4 and h.st.regen == 5 and h.st.use == 0, "coasting in N: still D, 0.5 km/h per 0.1 s -> regen 5")
tesla.speed = 0
h:update()
h:update()
check(h.st.gear == 3, "standing with motor on in N: N")
tesla.parts.DoorFrontLeft.door.open = true
h:update(); h:update(); h:update()
check(h.st.doors == 1 and h.msgId == 1 and h.msgH > 0, "open door: bit set, door pill on")
local _, y2, _, h2 = MinidoracatTeslaAPI.hudRect(0)
check(h2 > hh and y2 + h2 == SCREEN_H, "pill grows the HUD upward; bottom stays at the screen bottom")
-- getting in with an alert already up: the engine can call prerender before the first update()
-- (a fresh HUD: player 1's first seat-in, no earlier build to reuse)
local dash1 = ISVehicleDashboard:new(0, 0, 552, 121)
dash1.playerNum = 1
badText = 0
dash1:setVehicle(tesla)
local h1 = HUD.get(1)
h1:prerender()
check(h1.msgTitle ~= nil and badText == 0 and h1.n > 0, "first prerender after seating: quads built, pill text has a position")
dash1:setVehicle(nil)
tesla.parts.DoorFrontLeft.door.open = false

-- ---------------------------------------------------------------- charge projection
H.section("charge projection")
local part = T.Battery.part(tesla)
local chg = { kw = 10, last = H.hours() - 0.5, added = 1, target = 60 }
local kwh, added, hours = T.Battery.chargeEstimate(part, chg, H.hours())
check(H.near(kwh, 44.2) and H.near(added, 6) and H.near(hours, (47.04 - 44.2) / 10), "kw * (now - last) added on top of the synced kWh")
chg.last = H.hours() - 5
kwh = T.Battery.chargeEstimate(part, chg, H.hours())
check(H.near(kwh, 47.04), "projection capped at the target")
chg.paused = "nopower"
kwh = T.Battery.chargeEstimate(part, chg, H.hours())
check(H.near(kwh, 39.2), "paused: no projection")
part:getModData().chg = { kw = 11.5, last = H.hours(), added = 0, target = 90 }
h:update(); h:update(); h:update()
check(h.st.chg == 1 and h.msgId == 4 and h.msgClick == true, "charging state and clickable charging pill")
-- hud/af single-line alert height = 200 at S=1 (122 main + 30 pill + 8 gap + 40 dock)
do
    local realGT = getText
    getText = function(k)
        if k == "IGUI_MinidoracatTesla_HUD_Charging" then return "Charging" end
        if k == "IGUI_MinidoracatTesla_HUD_ChargingSub" then return "+7 km, 1:08 to 90%" end
        return realGT(k)
    end
    h:setMessage()
    local _, hyChg, hwChg, hhChg = MinidoracatTeslaAPI.hudRect(0)
    getText = realGT
    h:setMessage()
    check(hwChg == 506 and hhChg == 200 and hyChg + hhChg == SCREEN_H,
        "hud/af: single-line charging pill grows HUD to 506x200 (" .. hwChg .. "x" .. hhChg .. ")")
end
-- clicking the battery readout or a charging alert pill opens ChargeCard
do
    local realCC, opened = T.ChargeCard, 0
    T.ChargeCard = { open = function(pn, v) if pn == 0 and v == tesla then opened = opened + 1 end end }
    local bx, by = h.batX + h.batW / 2, h.batY + h.batH / 2
    local mxp, myp = 16 * h.S + 10, h.msgY + h.msgH / 2
    check(h:onMouseDown(bx, by) and h:onMouseUp(bx, by) and opened == 1, "battery readout click opens ChargeCard")
    check(h:onMouseDown(mxp, myp) and h:onMouseUp(mxp, myp) and opened == 2, "charging pill click opens ChargeCard")
    T.ChargeCard = realCC
end
-- F2: manual stop charging is distinct from charger no-power
part:getModData().chg = { kw = 0, last = H.hours(), added = 0, target = 90, paused = "stopped" }
h:update(); h:update(); h:update()
check(h.st.chg == 4 and h.msgId == 11 and h.msgTitle == "IGUI_MinidoracatTesla_Card_Stopped"
    and h.msgSub == "IGUI_MinidoracatTesla_HUD_ChargeStoppedSub"
    and h.msgIcon == "i_plug" and h.msgColor == HUD.C.text2 and h.msgClick == true,
    "F2: paused='stopped' -> msgId 11 (Card_Stopped / ChargeStoppedSub, i_plug, text2), not NoPower")
part:getModData().chg.target = 50
h:update(); h:update(); h:update()
check(h.msgId == 11 and h.msgSub == "IGUI_MinidoracatTesla_Tip_CardFull", "manual stop at the limit: raise it first")
part:getModData().chg = { kw = 0, last = H.hours(), added = 0, target = 90, paused = "nopower" }
h:update(); h:update(); h:update()
check(h.st.chg == 3 and h.msgId == 2 and h.msgTitle == "IGUI_MinidoracatTesla_HUD_NoPower"
    and h.msgIcon == "i_warn" and h.msgColor == HUD.C.warn,
    "F2: paused='nopower' still -> msgId 2 (HUD_NoPower, i_warn, warn)")
part:getModData().chg = nil

-- ---------------------------------------------------------------- redraw cost
H.section("redraw")
h:update(); h:update(); h:update()
local quads = h.n / 12
drawCalls = 0
collectgarbage("collect")
collectgarbage("stop")
local before = collectgarbage("count")
for _ = 1, 1000 do h:prerender() end
local grew = collectgarbage("count") - before
collectgarbage("restart")
check(grew == 0, "prerender x1000 allocates nothing (" .. grew .. " KB)")
check(drawCalls == 1000 * quads, "prerender: one draw call per cached quad, no text without a pill (" .. quads .. " quads)")
check(quads <= 60, "quad budget <= 60 (" .. quads .. ")")
local n0 = h.n
h:update()
check(h.n == n0, "no state change: list not rebuilt into a different size")

-- ---------------------------------------------------------------- hover help (render)
H.section("hover help")
local mx, my
local function hoverAt(el) -- the E2E trick: instance methods instead of the engine mouse
    el.isMouseOver = function() return mx ~= nil end
    el.getMouseX = function() return mx end
    el.getMouseY = function() return my end
    el.getAbsoluteX = function(self) return self.x end
    el.getAbsoluteY = function(self) return self.y end
end
hoverAt(h)
drawCalls = 0
h:render()
check(drawCalls == 0, "no hover: render draws nothing")
local function tipOk(el, i)
    local ax = el.keyX + (i - 1) * el.keyStep
    mx, my = ax + el.keyS / 2, el.keyY + el.keyS / 2
    el:render()
    local r = el.tipRect
    local over = r.x < ax + el.keyS and r.x + r.w > ax and r.y < el.keyY + el.keyS and r.y + r.h > el.keyY
    return not over and el.x + r.x >= 0 and el.x + r.x + r.w <= SCREEN_W and el.y + r.y >= 0
end
local allOk = true
for i = 1, 4 do allOk = allOk and tipOk(h, i) end
check(allOk, "each of the 4 keys: tip on screen and not over the key")
local function partName(id) local k = "IGUI_VehiclePart" .. id; return T.partNameKey(tesla:getScriptName(), k) or k end
mx, my = h.keyX + 3 * h.keyStep + h.keyS + 4, h.keyY + h.keyS / 2 -- right of the camp key: no fifth key in dock
drawCalls = 0
h:render()
check(h:keyAt(mx, my) == nil and drawCalls == 0 and h.keyY >= h.dockY
    and h.keyX == 73 and (506 - (h.keyX + 3 * h.keyStep + h.keyS)) == 73,
    "four bare dock keys evenly centred in bottom black dock, nothing right of camp key")
mx, my = h.keyX - 5, h.keyY + 2
drawCalls = 0
h:render()
check(drawCalls == 0, "mouse on the HUD but not on a key: no tip")
tipOk(h, 4)
collectgarbage("collect")
collectgarbage("stop")
h:render() -- the collect above frees Lua call frames; let the deeper render->drawTip->quad chain re-grow them first
before = collectgarbage("count")
for _ = 1, 1000 do h:render() end
grew = collectgarbage("count") - before
collectgarbage("restart")
check(grew == 0, "hovered render x1000 allocates nothing (" .. grew .. " KB)")
-- 640 px split view, big font: the last key sits near the right edge; the tip is pushed back inside
SCREEN_W, fontH = 640, 33
h:layout()
check(tipOk(h, 4) and tipOk(h, 1), "640 px split view at font 4x: tips stay inside the screen")
-- a translation wider than that view: two lines, still inside
local realGetText = getText
getText = function(key) return key:find("Tip_", 1, true) and string.rep("wide words ", 9) .. "end" or key end -- 102 chars, 816 px
h:layout()
local twoOk = tipOk(h, 1)
getText = realGetText
check(twoOk and h.tipText2 ~= nil and h.tipRect.w <= 640 - 8, "tip wider than the 640 px view: broken into two lines that fit")
getText = function(key) return key:find("Tip_", 1, true) and string.rep("\233\155\187", 40) or key end -- 40 CJK chars, no spaces
h:layout()
twoOk = tipOk(h, 1)
getText = realGetText
check(twoOk and h.tipText2 ~= nil and #h.tipText % 3 == 0 and #h.tipText2 % 3 == 0, "no spaces: split on a character boundary")
SCREEN_W, fontH = 1920, 19
h:layout()
mx = nil

-- ---------------------------------------------------------------- car picture: click a door to open / close it
H.section("car picture doors")
local lid = { open = false }
function lid:isOpen() return self.open end
tesla.parts.EngineDoor = { door = lid, getDoor = function(self) return self.door end, getModData = function() return {} end,
    getInventoryItem = function() return {} end }
dash:setVehicle(tesla) -- re-attach: the frunk lid is a door now
-- a point inside each zone, design units from the car sprite's top-left (HUD.lua ZONES), and the part it toggles
local ZC = { { 22, 42, "TrunkDoor" }, { 57, 20, "DoorRearLeft" }, { 57, 64, "DoorRearRight" },
    { 83, 20, "DoorFrontLeft" }, { 83, 64, "DoorFrontRight" }, { 118, 42, "EngineDoor" } }
local toggled = {}
local realToggle = T.Liftgate.toggle
T.Liftgate.toggle = function(_, _, id) toggled[#toggled + 1] = id; return true end
local function at(ux, uy) return (172 + ux) * h.S, (14 + uy) * h.S end
local function clickAt(ux, uy)
    local x, y = at(ux, uy)
    local down = h:onMouseDown(x, y)
    return down, h:onMouseUp(x, y)
end
local function allZones()
    toggled = {}
    local ok = true
    for i, z in ipairs(ZC) do
        local down, up = clickAt(z[1], z[2])
        ok = ok and down == true and up == true and toggled[i] == z[3]
    end
    return ok and #toggled == #ZC
end
check(allZones(), "S=1: each of the 6 zones (liftgate, 4 doors, frunk lid) toggles its own part")
toggled = {}
check(h:onMouseDown(4, 4) == false and h:onMouseUp(4, 4) == false and select(1, clickAt(142, 30)) == false
    and #toggled == 0, "off the car picture and the keys: the click passes through")
check(h.keyY >= h.dockY and h.dockY > (14 + 85) * h.S, "dock keys sit below the car picture (no overlap)")
fontH = 38
h:layout()
check(h.S == 2 and allZones(), "S=2: the zones scale with S")
fontH = 19
h:layout()
-- hover: zone tinted + door drawn in accent, tip "Open / Close <name>" above the zone
mx, my = at(83, 20)
drawCalls = 0
h:render()
local r = h.tipRect
check(drawCalls > 2 and lastText == "IGUI_MinidoracatTesla_Tip_DoorOpen" and h.tipArg == partName("DoorFrontLeft")
    and r.y + r.h <= 14 * h.S, "hover front-left door: highlight, tip 'open' + its name above the picture")
tesla.parts.DoorFrontLeft.door.open = true
h:update(); h:update(); h:update()
h:render()
check(lastText == "IGUI_MinidoracatTesla_Tip_DoorClose", "front-left door open: tip says close")
mx, my = at(118, 42)
h:render()
check(lastText == "IGUI_MinidoracatTesla_Tip_DoorOpen" and h.tipArg == partName("EngineDoor"), "hover frunk lid: open + its name")
collectgarbage("collect")
collectgarbage("stop")
h:render()
before = collectgarbage("count")
for _ = 1, 1000 do h:render() end
grew = collectgarbage("count") - before
collectgarbage("restart")
check(grew == 0, "hovered door render x1000 allocates nothing (" .. grew .. " KB)")
-- a removed door: its zone darkened, no highlight or tip, the click passes through
tesla.parts.DoorFrontLeft.door.open = false
h:update(); h:update(); h:update()
local n1 = h.n
tesla.parts.DoorRearRight.getInventoryItem = function() return nil end
h:update(); h:update(); h:update()
check(h.n == n1 + 12, "rear right door removed: one dimming quad over its zone")
toggled = {}
mx, my = at(57, 64)
drawCalls = 0
h:render()
check(select(1, clickAt(57, 64)) == false and #toggled == 0 and drawCalls == 0, "removed door: not clickable, no highlight")
tesla.parts.DoorRearRight.getInventoryItem = function() return {} end
h:update(); h:update(); h:update()
-- each car its own top view and zones (HUD.ZONES[Specs model]): the Model Y's liftgate carries the rear glass, the
-- Model 3's trunk lid ends at its seam (x 35) and its rear doors start at their outline (x 49), so the rear glass
-- between opens nothing; the tail is named per car
toggled = {}
mx, my = at(22, 42)
h:render()
check(h.carSpr == "car_ModelY" and h.zones == HUD.ZONES.ModelY and h.tipArg == "IGUI_MinidoracatTesla_Part_TrunkDoor"
    and select(1, clickAt(41, 42)) == true and toggled[1] == "TrunkDoor",
    "Model Y: car_ModelY and its zones; x 41 (the liftgate's glass) opens the liftgate, named liftgate")
local m3 = car({ script = "Base.MinidoracatTesla_Model3", kwh = 39.2 })
m3.parts.EngineDoor = tesla.parts.EngineDoor
dash:setVehicle(m3)
check(h.carSpr == "car_Model3" and h.zones == HUD.ZONES.Model3 and T.HUDAtlas[1].car_Model3 ~= nil
    and T.HUDAtlas[2].car_Model3 ~= nil and allZones(), "Model 3: car_Model3 (both scales), its zones, all 6 toggle their part")
toggled = {}
check(select(1, clickAt(41, 42)) == false and select(1, clickAt(47, 20)) == false and select(1, clickAt(47, 64)) == false
    and #toggled == 0, "Model 3: x 41 and 47 are the rear glass, neither the trunk lid nor a rear door: passes through")
mx, my = at(22, 42)
h:render()
check(h.tipArg == "IGUI_MinidoracatTesla_Part_TrunkLid", "Model 3: hovering the tail names the trunk lid")
-- the open-door message names this car's lid, also when the last car had the same door bits open (message cache)
local realGT = getText
getText = function(k, a) return a and (k .. "|" .. a) or k end
tesla.parts.TrunkDoor.door.open, m3.parts.TrunkDoor.door.open = true, true
dash:setVehicle(tesla)
local yTitle = h.msgTitle
dash:setVehicle(m3)
local m3Title = h.msgTitle
getText = realGT
tesla.parts.TrunkDoor.door.open, m3.parts.TrunkDoor.door.open = false, false
check(yTitle == "IGUI_MinidoracatTesla_HUD_DoorOpen|IGUI_MinidoracatTesla_Part_TrunkDoor"
    and m3Title == "IGUI_MinidoracatTesla_HUD_DoorOpen|IGUI_MinidoracatTesla_Part_TrunkLid",
    "open-door message: Model Y 'liftgate open', then the Model 3 with the same bits 'trunk lid open' (" .. tostring(m3Title) .. ")")
-- Cybertruck: its own top view, door overlays (door_<kind>_Cybertruck) and zones: tailgate x 0-14, tonneau over the
-- bed x 14-51, the rear glass x 51-55 opens nothing; the tonneau has its own zone and message name
local ct = car({ script = "Base.MinidoracatTesla_Cybertruck", kwh = 61.5 })
ct.parts.EngineDoor = tesla.parts.EngineDoor
local tn = { open = false }
function tn:isOpen() return self.open end
ct.parts.TrunkTonneau = { door = tn, getDoor = function(self) return self.door end, getModData = function() return {} end,
    getInventoryItem = function() return {} end }
dash:setVehicle(ct)
local own = true
for _, d in ipairs(h.doors) do own = own and d.spr:find("_Cybertruck", 1, true) ~= nil and T.HUDAtlas[2][d.spr] ~= nil end
check(h.carSpr == "car_Cybertruck" and h.zones == HUD.ZONES.Cybertruck and #h.doors == 7 and own,
    "Cybertruck: car_Cybertruck, its zones, 7 doors each with its own overlay sprite at both scales")
toggled = {}
local hits = { { 7, 42, "TrunkDoor" }, { 30, 42, "TrunkTonneau" }, { 60, 20, "DoorRearLeft" }, { 60, 64, "DoorRearRight" },
    { 90, 20, "DoorFrontLeft" }, { 90, 64, "DoorFrontRight" }, { 120, 42, "EngineDoor" } }
local allOk = true
for i, z in ipairs(hits) do allOk = allOk and select(1, clickAt(z[1], z[2])) == true and toggled[i] == z[3] end
check(allOk and #toggled == 7, "Cybertruck: tailgate, tonneau, 4 doors and the frunk lid each toggle their part")
toggled = {}
check(select(1, clickAt(53, 42)) == false and #toggled == 0, "Cybertruck: x 53 is the rear glass: passes through")
mx, my = at(30, 42)
h:render()
check(h.tipArg == "IGUI_VehiclePartTrunkTonneau", "hovering the bed names the tonneau cover")
mx, my = at(7, 42)
h:render()
check(h.tipArg == "IGUI_MinidoracatTesla_Part_Tailgate", "hovering the tail names the tailgate")
tn.open = true
h:update(); h:update(); h:update()
check(h.st.doors == 128, "tonneau open: door bit 128 (DOORS[8])")
tn.open = false
-- Model S: its own top view and overlays; the liftgate (rear glass with it) x 0-42, rear doors 42-67, front doors 67-93,
-- the frunk lid 93-140; past x 140 (the quick keys) is not the car; the tail is the liftgate (Model Y's name)
local ms = car({ script = "Base.MinidoracatTesla_ModelS", kwh = 50 })
ms.parts.EngineDoor = tesla.parts.EngineDoor
dash:setVehicle(ms)
own = true
for _, d in ipairs(h.doors) do own = own and d.spr:find("_ModelS", 1, true) ~= nil and T.HUDAtlas[1][d.spr] ~= nil end
check(h.carSpr == "car_ModelS" and h.zones == HUD.ZONES.ModelS and T.HUDAtlas[2].car_ModelS ~= nil and #h.doors == 6
    and own and allZones(), "Model S: car_ModelS, its zones, 6 doors with their own overlays, all 6 toggle their part")
toggled = {}
hits = { { 38, 42, "TrunkDoor" }, { 50, 20, "DoorRearLeft" }, { 50, 64, "DoorRearRight" }, { 80, 20, "DoorFrontLeft" },
    { 80, 64, "DoorFrontRight" }, { 110, 42, "EngineDoor" } }
allOk = true
for i, z in ipairs(hits) do allOk = allOk and select(1, clickAt(z[1], z[2])) == true and toggled[i] == z[3] end
check(allOk and #toggled == 6, "Model S: x 38 (the liftgate's glass) opens the liftgate, each door and the frunk its own")
toggled = {}
check(select(1, clickAt(145, 42)) == false and #toggled == 0, "Model S: x 145 is past the car (quick keys): passes through")
mx, my = at(20, 42)
h:render()
check(h.tipArg == "IGUI_MinidoracatTesla_Part_TrunkDoor", "Model S: hovering the tail names the liftgate")
-- Model X: its own top view and overlays (door_<kind>_ModelX; an open falcon wing is drawn raised, door_RL/RR_ModelX)
-- and zones: the liftgate x 0-44, the falcon wings (DoorRearLeft / DoorRearRight) x 44-75 split at the roof's spine,
-- the front doors x 75-106, the frunk lid x 106-140; hovering a wing names the falcon wing door
do
local mxc = car({ script = "Base.MinidoracatTesla_ModelX", kwh = 80 })
mxc.parts.EngineDoor = tesla.parts.EngineDoor
dash:setVehicle(mxc)
local mine, sprs = true, {}
for _, d in ipairs(h.doors) do
    mine = mine and d.spr:find("_ModelX", 1, true) ~= nil and T.HUDAtlas[1][d.spr] ~= nil and T.HUDAtlas[2][d.spr] ~= nil
    sprs[d.name] = d.spr
end
check(h.carSpr == "car_ModelX" and h.zones == HUD.ZONES.ModelX and T.HUDAtlas[1].car_ModelX ~= nil
    and T.HUDAtlas[2].car_ModelX ~= nil and #h.doors == 6 and mine and sprs.DoorRearLeft == "door_RL_ModelX"
    and sprs.DoorRearRight == "door_RR_ModelX", "Model X: car_ModelX, its zones, 6 doors each with its own overlay at both scales")
toggled = {}
local xh = { { 20, 42, "TrunkDoor" }, { 60, 20, "DoorRearLeft" }, { 60, 64, "DoorRearRight" },
    { 90, 20, "DoorFrontLeft" }, { 90, 64, "DoorFrontRight" }, { 120, 42, "EngineDoor" } }
local xOk = true
for i, z in ipairs(xh) do xOk = xOk and select(1, clickAt(z[1], z[2])) == true and toggled[i] == z[3] end
check(xOk and #toggled == 6, "Model X: liftgate, both falcon wings, both front doors and the frunk lid each toggle their part")
toggled = {}
check(select(1, clickAt(43, 20)) == true and toggled[1] == "TrunkDoor" and select(1, clickAt(45, 20)) == true
    and toggled[2] == "DoorRearLeft" and select(1, clickAt(74, 64)) == true and toggled[3] == "DoorRearRight"
    and select(1, clickAt(76, 64)) == true and toggled[4] == "DoorFrontRight", "Model X: the seams at x 44 and 75 split the zones")
mx, my = at(60, 20)
h:render()
check(h.tipArg == "IGUI_MinidoracatTesla_Part_FalconWingLeft", "Model X: hovering the left wing names the falcon wing door")
mx, my = at(60, 64)
h:render()
check(h.tipArg == "IGUI_MinidoracatTesla_Part_FalconWingRight", "...and the right one")
mxc.parts.DoorRearLeft.door.open = true
h:update(); h:update(); h:update()
check(h.st.doors == 4, "Model X: left falcon wing open -> door bit 4 (drawn with door_RL_ModelX)")
mxc.parts.DoorRearLeft.door.open = false
-- Model Y L: its own top view (the longer tail), the Model Y's front doors and frunk overlays (door_FL / FR / HD), its
-- own rear doors and liftgate (door_RL / RR / TR_ModelYL); the liftgate x 0-41, rear doors 41-69, the rest the Model Y's
local ylc = car({ script = "Base.MinidoracatTesla_ModelYL", kwh = 60 })
ylc.parts.EngineDoor = tesla.parts.EngineDoor
dash:setVehicle(ylc)
local ylSpr = {}
for _, d in ipairs(h.doors) do ylSpr[d.name] = T.HUDAtlas[1][d.spr] and T.HUDAtlas[2][d.spr] and d.spr end
check(h.carSpr == "car_ModelYL" and h.zones == HUD.ZONES.ModelYL and T.HUDAtlas[1].car_ModelYL ~= nil
    and T.HUDAtlas[2].car_ModelYL ~= nil and #h.doors == 6 and ylSpr.DoorRearLeft == "door_RL_ModelYL"
    and ylSpr.DoorRearRight == "door_RR_ModelYL" and ylSpr.TrunkDoor == "door_TR_ModelYL" and ylSpr.DoorFrontLeft == "door_FL"
    and ylSpr.DoorFrontRight == "door_FR" and ylSpr.EngineDoor == "door_HD",
    "Model Y L: car_ModelYL, its zones, its own rear door and liftgate overlays, the Model Y's front ones, at both scales")
toggled = {}
local ylh = { { 20, 42, "TrunkDoor" }, { 55, 20, "DoorRearLeft" }, { 55, 64, "DoorRearRight" },
    { 80, 20, "DoorFrontLeft" }, { 80, 64, "DoorFrontRight" }, { 120, 42, "EngineDoor" } }
local ylOk = true
for i, z in ipairs(ylh) do ylOk = ylOk and select(1, clickAt(z[1], z[2])) == true and toggled[i] == z[3] end
check(ylOk and #toggled == 6, "Model Y L: liftgate, 4 doors and the frunk lid each toggle their part")
toggled = {}
check(select(1, clickAt(40, 20)) == true and toggled[1] == "TrunkDoor" and select(1, clickAt(42, 20)) == true
    and toggled[2] == "DoorRearLeft", "Model Y L: the liftgate glass's front edge at x 41 splits liftgate and rear door")
mx, my = at(55, 20)
h:render()
check(h.tipArg == "IGUI_VehiclePartDoorRearLeft", "Model Y L: hovering a rear door names an ordinary rear door")
mx, my = at(20, 42)
h:render()
check(h.tipArg == "IGUI_MinidoracatTesla_Part_TrunkDoor", "Model Y L: hovering the tail names the liftgate")
ylc.parts.DoorRearLeft.door.open = true
h:update(); h:update(); h:update()
check(h.st.doors == 4, "Model Y L: left rear door open -> door bit 4 (drawn with door_RL_ModelYL)")
ylc.parts.DoorRearLeft.door.open = false
-- Roadster: its own top view, two doors, the trunk lid, the soft top (DOORS[9], door_ST_Roadster) between the doors
-- over the seats; the rear deck x 53-67 opens nothing. An open soft top is drawn but asks nobody to close it
local rdc = car({ script = "Base.MinidoracatTesla_Roadster", kwh = 28 })
rdc.parts.DoorRearLeft, rdc.parts.DoorRearRight = nil, nil
rdc.parts.EngineDoor = tesla.parts.EngineDoor
local st = { open = false }
function st:isOpen() return self.open end
rdc.parts.SoftTop = { door = st, getDoor = function(self) return self.door end, getModData = function() return {} end,
    getInventoryItem = function() return {} end }
dash:setVehicle(rdc)
local rdSpr = {}
for _, d in ipairs(h.doors) do rdSpr[d.name] = T.HUDAtlas[1][d.spr] and T.HUDAtlas[2][d.spr] and d.spr end
check(h.carSpr == "car_Roadster" and h.zones == HUD.ZONES.Roadster and T.HUDAtlas[1].car_Roadster ~= nil
    and T.HUDAtlas[2].car_Roadster ~= nil and #h.doors == 5 and rdSpr.SoftTop == "door_ST_Roadster"
    and rdSpr.DoorFrontLeft == "door_FL_Roadster" and rdSpr.TrunkDoor == "door_TR_Roadster" and rdSpr.EngineDoor == "door_HD",
    "Roadster: car_Roadster, its zones, two doors, trunk lid and soft top with their own overlays, the Model Y's hood")
toggled = {}
local rdh = { { 20, 42, "TrunkDoor" }, { 80, 15, "DoorFrontLeft" }, { 80, 42, "SoftTop" }, { 80, 70, "DoorFrontRight" },
    { 120, 42, "EngineDoor" } }
local rdOk = true
for i, z in ipairs(rdh) do rdOk = rdOk and select(1, clickAt(z[1], z[2])) == true and toggled[i] == z[3] end
check(rdOk and #toggled == 5, "Roadster: trunk lid, both doors, the soft top and the hood each toggle their part")
toggled = {}
check(select(1, clickAt(60, 42)) == false and #toggled == 0, "Roadster: x 60 is the rear deck: passes through")
mx, my = at(80, 42)
h:render()
check(h.tipArg == "IGUI_VehiclePartSoftTop", "Roadster: hovering the roof names the soft top")
mx, my = at(20, 42)
h:render()
check(h.tipArg == "IGUI_MinidoracatTesla_Part_TrunkLid", "Roadster: hovering the tail names the trunk lid (owner's manual: Trunk)")
st.open = true
h:update(); h:update(); h:update()
check(h.st.doors == 256 and h.msgId == 0, "soft top open: door bit 256 (DOORS[9]) drawn, no 'close before driving' message")
rdc.parts.DoorFrontLeft.door.open = true
h:update(); h:update(); h:update()
check(h.st.doors == 257 and h.msgId == 1 and h.msgA1 == 1, "soft top and a door open: the message counts only the door")
st.open, rdc.parts.DoorFrontLeft.door.open = false, false
h:update(); h:update(); h:update()
-- the shared rule behind the click and the server's liftgate command (Liftgate.check): driver only, stopped only
local rdDrv, rdPas = H.player({ name = "rdDrv" }), H.player({ name = "rdPas" })
rdc.driver = rdDrv
local _, why1 = T.Liftgate.check(rdPas, rdc, "SoftTop")
rdc.speed = 20
local _, why2 = T.Liftgate.check(rdDrv, rdc, "SoftTop")
rdc.speed = 0
local teslaDrv = tesla.driver
tesla.driver = rdDrv
check(why1 == "NOT_DRIVER" and why2 == "MOVING" and T.Liftgate.check(rdDrv, rdc, "SoftTop") == rdc.parts.SoftTop
    and select(2, T.Liftgate.check(rdDrv, tesla, "SoftTop")) == "NO_DOOR",
    "soft top: a passenger -> NOT_DRIVER, moving -> MOVING, the stopped driver -> the part; a car without one -> NO_DOOR")
rdc.driver, tesla.driver = nil, teslaDrv
mx = nil
do -- Cybercab: its own top view, two doors and the trunk lid; no front trunk, so its hood (the part is there, vanilla's
-- mechanics open it) is no lid here: no zone, no overlay, no "close before driving" message
local ccc = car({ script = "Base.MinidoracatTesla_Cybercab", kwh = 28 })
ccc.parts.DoorRearLeft, ccc.parts.DoorRearRight = nil, nil
ccc.parts.EngineDoor = tesla.parts.EngineDoor
dash:setVehicle(ccc)
local ccSpr = {}
for _, d in ipairs(h.doors) do ccSpr[d.name] = T.HUDAtlas[1][d.spr] and T.HUDAtlas[2][d.spr] and d.spr end
check(h.carSpr == "car_Cybercab" and h.zones == HUD.ZONES.Cybercab and T.HUDAtlas[1].car_Cybercab ~= nil
    and T.HUDAtlas[2].car_Cybercab ~= nil and #h.doors == 3 and ccSpr.EngineDoor == nil
    and ccSpr.DoorFrontLeft == "door_FL_Cybercab" and ccSpr.DoorFrontRight == "door_FR_Cybercab"
    and ccSpr.TrunkDoor == "door_TR_Cybercab" and T.HUDAtlas[2].door_HD_Cybercab == nil,
    "Cybercab: car_Cybercab, its zones, two butterfly doors and the trunk lid with their own overlays, no hood")
toggled = {}
local cch = { { 20, 42, "TrunkDoor" }, { 85, 20, "DoorFrontLeft" }, { 85, 64, "DoorFrontRight" } }
local ccOk = true
for i, z in ipairs(cch) do ccOk = ccOk and select(1, clickAt(z[1], z[2])) == true and toggled[i] == z[3] end
check(ccOk and #toggled == 3, "Cybercab: trunk lid and both doors each toggle their part")
toggled = {}
check(select(1, clickAt(120, 42)) == false and select(1, clickAt(66, 42)) == false and #toggled == 0,
    "Cybercab: the hood (x 120) and the rear quarter (x 66) pass through")
mx, my = at(20, 42)
h:render()
check(h.tipArg == "IGUI_MinidoracatTesla_Part_TrunkLid", "Cybercab: hovering the tail names the trunk lid (rider guide: Trunk)")
ccc.parts.EngineDoor.door.open = true
h:update(); h:update(); h:update()
check(h.st.doors == 0 and h.msgId == 0, "Cybercab: the hood opened by hand (vanilla mechanics): not drawn, no message")
ccc.parts.EngineDoor.door.open = false
ccc.parts.DoorFrontLeft.door.open = true
h:update(); h:update(); h:update()
check(h.st.doors == 1 and h.msgId == 1, "Cybercab: a door open: bit 1, 'close before driving'")
ccc.parts.DoorFrontLeft.door.open = false
h:update(); h:update(); h:update()
mx = nil
end
do -- Semi: its own top view and two cab doors hinged at their rear edge; the trailer drawn over it while one is hitched
-- (read with the doors in readSlow, every third 10 Hz update: no poll of its own); the charge bolt over its port, on
-- the left side behind the cab (the cars' at their tail)
local smc = car({ script = "Base.MinidoracatTesla_Semi", kwh = 822 })
smc.parts.DoorRearLeft, smc.parts.DoorRearRight, smc.parts.TrunkDoor = nil, nil, nil
local asks = 0
function smc:getVehicleTowing() asks = asks + 1; return self.towing end
function smc:getMass() return 9000 end
dash:setVehicle(smc)
local smSpr = {}
for _, d in ipairs(h.doors) do smSpr[d.name] = T.HUDAtlas[1][d.spr] and T.HUDAtlas[2][d.spr] and d.spr end
check(h.carSpr == "car_Semi" and h.zones == HUD.ZONES.Semi and T.HUDAtlas[1].car_Semi ~= nil
    and T.HUDAtlas[2].car_Semi ~= nil and #h.doors == 2 and smSpr.DoorFrontLeft == "door_FL_Semi"
    and smSpr.DoorFrontRight == "door_FR_Semi" and h.towSpr == "tow_Semi" and T.HUDAtlas[2].tow_Semi ~= nil,
    "Semi: car_Semi, its zones, two doors with their own overlays, the trailer's sprite, at both scales")
toggled = {}
local smOk = select(1, clickAt(92, 20)) == true and select(1, clickAt(112, 64)) == true
check(smOk and toggled[1] == "DoorFrontLeft" and toggled[2] == "DoorFrontRight" and #toggled == 2,
    "Semi: both cab doors toggle their part")
toggled = {}
check(select(1, clickAt(128, 42)) == false and select(1, clickAt(84, 20)) == false and select(1, clickAt(40, 42)) == false
    and #toggled == 0, "Semi: the windscreen (x 128), the cab's side behind the doors (x 84) and the drive axles (x 40) pass through")
-- index of the sprite's quad in the list (the first at x, y when given), or nil
local function drawn(name, x, y)
    local e, L = h.A[name], h.L
    for i = 1, h.n, 12 do
        if L[i] == e[1] and L[i + 1] == e[2] and L[i + 2] == e[3] and L[i + 3] == e[4]
            and (not x or L[i + 4] == math.floor(x + 0.5) and L[i + 5] == math.floor(y + 0.5)) then return i end
    end
end
local builds, realBuild = 0, h.build
h.build = function(self) builds = builds + 1; return realBuild(self) end
h:update(); h:update(); h:update()
asks, builds = 0, 0
for _ = 1, 9 do h:update() end
check(h.st.tow == false and drawn("tow_Semi") == nil and asks == 6 and builds == 0,
    "no trailer: none drawn; asked only in readSlow (3 of 9 updates, its range's tow factor and the trailer), nothing rebuilt")
smc.towing = { getScriptName = function() return "Base.Trailer" end, getMass = function() return 600 end }
h:update(); h:update(); h:update()
check(h.st.tow == false and drawn("tow_Semi") == nil, "a vanilla trailer: not drawn")
smc.towing = { getScriptName = function() return "Base.MinidoracatTesla_SemiTrailer" end, getMass = function() return 6000 end }
builds = 0
h:update(); h:update(); h:update()
local ti, ci = drawn("tow_Semi"), drawn("car_Semi")
check(h.st.tow == true and builds == 1 and ti == ci + 12 and drawn("tow_Semi", 172 * h.S + h.A.tow_Semi[5] * h.f,
    14 * h.S + h.A.tow_Semi[6] * h.f) == ti,
    "the Semi trailer hitched: one rebuild, its quad on the car picture right after the car's (under the doors)")
smc.parts.DoorFrontLeft.door.open = true
h:update(); h:update(); h:update()
check(drawn(smSpr.DoorFrontLeft) > ti, "an open door drawn over the trailer")
smc.parts.DoorFrontLeft.door.open = false
smc.towing = nil
h:update(); h:update(); h:update()
check(h.st.tow == false and drawn("tow_Semi") == nil, "unhitched: the trailer gone")
for _, script in ipairs({ "Base.MinidoracatTesla_SemiTrailerPup", "Base.MinidoracatTesla_SemiTrailerContainer" }) do
    smc.towing = { getScriptName = function() return script end, getMass = function() return 800 end }
    h:update(); h:update(); h:update()
    check(h.st.tow == true and drawn("tow_Semi") ~= nil, script .. " hitched: the same picture")
    smc.towing = nil
    h:update(); h:update(); h:update()
end
local smPart = T.Battery.part(smc)
smPart:getModData().chg = { kw = 0, last = H.hours(), added = 0, target = 100, paused = "full" }
h:update(); h:update(); h:update()
check(drawn("i_bolt", (172 + 50) * h.S, (14 + 1) * h.S) ~= nil,
    "Semi charged: the bolt over its port behind the cab (x 50, y 1 on the picture)")
smPart:getModData().chg = nil
h.build = nil
dash:setVehicle(tesla)
part:getModData().chg = { kw = 0, last = H.hours(), added = 0, target = 100, paused = "full" }
h:update(); h:update(); h:update()
check(h.towSpr == nil and h.st.tow == false and drawn("i_bolt", (172 + 2) * h.S, (14 - 4) * h.S) ~= nil,
    "a car: no trailer sprite, the trailer never read (its fake has no getVehicleTowing); its bolt at the tail")
part:getModData().chg = nil
h:update(); h:update(); h:update()
mx = nil
end
-- every car's zones: inside the picture before the quick keys (x <= 140, 0 <= y <= 85), none overlapping
local zOk = true
for model, zs in pairs(HUD.ZONES) do
    for i, a in ipairs(zs) do
        zOk = zOk and a[2] >= 0 and a[3] >= 0 and a[4] <= 140 and a[5] <= 85 and a[2] < a[4] and a[3] < a[5]
        for j = i + 1, #zs do
            local b = zs[j]
            if a[2] < b[4] and b[2] < a[4] and a[3] < b[5] and b[3] < a[5] then zOk = false; print("overlap " .. model) end
        end
    end
end
check(zOk, "every car's zones inside x 0-140, y 0-85, none overlapping")
end
dash:setVehicle(tesla)
T.Liftgate.toggle = realToggle
mx = nil

-- ---------------------------------------------------------------- power key (user 2026-10-27)
H.section("power key")
local started, shut, halo = 0, 0, nil
ISVehicleMenu.onStartEngine = function() started = started + 1 end
ISVehicleMenu.onShutOff = function() shut = shut + 1 end
local realBad = HaloTextHelper.addBadText
HaloTextHelper.addBadText = function(_, t) halo = t end
local drv = H.player({ name = "drv" })
drv.playSound = function() end
tesla.driver, tesla.running, tesla.speed = drv, false, 0
dash:setVehicle(tesla)
h.character = drv
local px, py = h.pwrX + h.pwrS / 2, h.pwrY + h.pwrS / 2
check(h.pwrX == 108 and h.pwrS == 28 and h.pwrY + h.pwrS < 36 and h.pwrX + h.pwrS + 8 <= 172 and h.pwrX > 95,
    "power key: after the gear row, left of the car picture, above the speed digits")
check(select(3, MinidoracatTeslaAPI.hudRect(0)) == 506, "power key fits: the strip stays 506 wide (AutoDrive FSD card)")
check(h:onMouseDown(px, py) == true and h:onMouseUp(px, py) == true and started == 1 and shut == 0,
    "motor off: click starts the car the vanilla way (ISVehicleMenu.onStartEngine)")
tesla.running, tesla.speed = true, 30
h:update()
h:onMouseUp(px, py)
check(shut == 0 and halo == "IGUI_MinidoracatTesla_Deny_MOVING", "driving at 30 km/h: no power off, red 'stop the car first'")
tesla.speed = -1
h:update()
h:onMouseUp(px, py)
check(shut == 1, "stopped (1 km/h): click powers off (ISVehicleMenu.onShutOff)")
h.character = H.player({ name = "pax" })
h:onMouseUp(px, py)
check(shut == 1 and started == 1, "not the driver: the power key does nothing")
h.character = drv
check(h:onMouseDown(h.pwrX - 3, py) == false and h:onMouseDown(px, h.pwrY + h.pwrS + 3) == false,
    "just outside the power key: the click passes through")
mx, my = px, py
h:render()
local pr = h.tipRect
check(lastText == "IGUI_MinidoracatTesla_Tip_PowerOff" and (pr.y + pr.h <= h.pwrY or pr.y >= h.pwrY + h.pwrS),
    "hover, motor on: 'power off' help, not covering the key")
tesla.running = false
h:update()
h:render()
check(lastText == "IGUI_MinidoracatTesla_Tip_PowerOn", "hover, motor off: 'start' help")
local nOff = h.n
tesla.running = true
h:update()
check(h.n == nOff + 12, "motor on: the power key gets its blue underline (one more quad)")
-- ---------------------------------------------------------------- padlock (user 2026-12-31)
H.section("padlock")
do
    local seat = { [0] = false, false, false, false } -- the four cabin locks
    local realDoor, realCC, realMenu, asked, cards, speed = tesla.getPassengerDoor, T.ChargeCard, ISVehiclePartMenu, {}, 0, 1
    getGameSpeed, setGameSpeed = function() return speed end, function(n) speed = n end
    tesla.getPassengerDoor = function(_, i)
        local d = { isLocked = function() return seat[i] end, isLockBroken = function() return false end, isOpen = function() return false end }
        return { getDoor = function() return d end, getInventoryItem = function() return {} end, getId = function() return "Door" .. i end }
    end
    T.ChargeCard = { open = function() cards = cards + 1 end }
    ISVehiclePartMenu = { onLockDoors = function(pl, v, lock) asked[#asked + 1] = { pl == drv and v == tesla, lock } end }
    local function click(x, y) return h:onMouseDown(x, y) and h:onMouseUp(x, y) end
    -- the n-th request was for this driver and car and says `lock`; then vanilla's action finishes: the doors are set
    local function done(n, lock)
        local a = asked[n]
        if #asked ~= n or not a[1] or a[2] ~= lock then return false end
        for i = 0, 3 do seat[i] = lock end
        return true
    end
    local function tip(x, y) h:update(); h:update(); h:update(); mx, my = x, y; h:render(); return lastText end
    local function drawn(name) -- centre of the padlock as drawn, not as the click zone has it
        local e = h.A[name]
        for i = 1, h.n, 12 do
            if h.L[i] == e[1] and h.L[i + 1] == e[2] then return h.L[i + 4] + h.L[i + 6] / 2, h.L[i + 5] + h.L[i + 7] / 2 end
        end
    end
    h:update(); h:update(); h:update()
    local lx, ly = drawn("i_unlock")
    check(tip(lx, ly) == "ContextMenu_Lock_Doors" and click(lx, ly) and done(1, true), "all unlocked: tip 'lock', a click locks the car")
    check(tip(lx, ly) == "ContextMenu_Unlock_Doors" and drawn("i_lock") ~= nil and click(lx, ly) and done(2, false),
        "all locked: tip 'unlock', a click unlocks it")
    for i = 0, 3 do seat[i] = i ~= 2 end -- one door unlocked by hand; the dashboard has not re-read the doors yet
    check(click(lx, ly) and done(3, true), "one door unlocked: one click locks all (vanilla's button unlocks first)")
    for i = 0, 3 do seat[i] = i == 0 end
    check(tip(lx, ly) == "ContextMenu_Lock_Doors" and click(lx, ly) and done(4, true), "only one door locked: still one click to lock all")
    speed = 0
    check(click(lx, ly) and #asked == 4, "paused: the click does nothing (as vanilla's button)")
    speed = 3
    check(click(lx, ly) and speed == 1 and done(5, false), "fast forward: back to normal speed, then the action (as vanilla's button)")
    check(h:onMouseUp(lx, ly) and #asked == 5, "pressed off the dashboard, let go on the padlock right after a padlock click: nothing")
    check(cards == 0, "the padlock never opens the charge card")
    local px2 = h.lockX + h.lockW + 1
    check(tip(px2, ly) == "IGUI_MinidoracatTesla_Tip_ChargeStatus" and click(px2, ly) and click(h.batX + h.batW - 1, ly)
        and cards == 2 and #asked == 5, "right of the padlock (percent, battery): the charge card as before")
    -- the percent gets shorter while the button is held on it: the padlock is under the mouse at the release
    check(h:onMouseDown(px2, ly) and h:onMouseUp(lx, ly) and #asked == 5 and cards == 2, "pressed on the charge, let go on the padlock: nothing")
    h:onMouseDown(lx, ly); h:onMouseUpOutside(4, -50)
    check(h:onMouseUp(lx, ly) and #asked == 5, "pressed on the padlock, let go off the dashboard: that press is over")
    check(h:onMouseDown(h.lockX - 2, ly) == false, "just left of the padlock: the click passes through")
    tesla.getPassengerDoor, T.ChargeCard, ISVehiclePartMenu, mx, getGameSpeed, setGameSpeed = realDoor, realCC, realMenu, nil, nil, nil
    h:update()
end
-- The air readout shows how much is left and
-- when it is full again; full: no "full in"; a car without thrusters: no such tip
local realAir, realWatch = T.Thruster.air, T.Thruster.watch
T.Thruster.air, T.Thruster.watch = function() return 0.65 end, function() end
h:update(); h:update(); h:update()
mx, my = h.batX + h.batW / 2, h.batY + h.batH / 2
h:render()
check(h.batY + h.batH <= h.airY and lastText == "IGUI_MinidoracatTesla_Tip_ChargeStatus",
    "Rocket: the battery tip describes its click action above the air gauge")
mx, my = h.airX + 1, h.airY + 2
h:render()
local airLow = lastText
mx = h.airX + h.airW - 1
h:render()
check(airLow == "IGUI_MinidoracatTesla_Tip_ThrustTankRefill" and lastText == airLow and h.airPct == 65,
    "hover either end of the air readout: air 65%, with the time to refill")
collectgarbage("collect")
collectgarbage("stop")
h:render()
before = collectgarbage("count")
for _ = 1, 1000 do h:render() end
grew = collectgarbage("count") - before
collectgarbage("restart")
check(grew == 0, "hovered air tip render x1000 allocates nothing (" .. grew .. " KB)")
T.Thruster.air = function() return 1 end
h:update(); h:update(); h:update()
h:render()
check(lastText == "IGUI_MinidoracatTesla_Tip_ThrustTank", "air full: the tip without a refill time")
-- T7: the pack can't pay the refill (Thruster.lua H.refillShort): no "full in N min", "charge the battery" in its
-- place; the tip made again when that alone changes (the same %)
do
    local realShort, gt0 = T.Thruster.refillShort, getText
    local short = true
    T.Thruster.refillShort = function(car) return car == h.vehicle and short end
    getText = function(k, ...) return table.concat({ k, ... }, "|") end
    T.Thruster.air = function() return 0.65 end
    h:update(); h:update(); h:update()
    mx, my = h.airX + 1, h.airY + 2
    h:render()
    local low = "IGUI_MinidoracatTesla_Tip_ThrustTankRefill|65|IGUI_MinidoracatTesla_Thrust_RefillLow"
    check(lastText == low, "T7: air 65 %, the pack at its floor: the tip says charge the battery, no minutes (" .. tostring(lastText) .. ")")
    short = false
    h:update(); h:update(); h:update()
    h:render()
    check(lastText == "IGUI_MinidoracatTesla_Tip_ThrustTankRefill|65|IGUI_MinidoracatTesla_Thrust_Refill|"
        .. T.Thruster.minutesToFull(0.65), "T7: the pack can pay again, the same %: the minutes back (" .. tostring(lastText) .. ")")
    short = true
    h:update(); h:update(); h:update()
    T.Thruster.air = function() return 1 end
    h:update(); h:update(); h:update()
    h:render()
    check(lastText == "IGUI_MinidoracatTesla_Tip_ThrustTank|100", "T7: a full tank: no refill line, short or not")
    -- Codex residual: the air tip's text is its own cache key (drawTip key nil); a new scale (a resolution or font
    -- change) with the same text must measure it again
    T.Thruster.air = function() return 0.65 end
    h:update(); h:update(); h:update()
    h:render()
    check(lastText == low and h.tipText2 == nil, "residual: 1920 px wide, the air tip on one line")
    SCREEN_W = 640
    h:layout()
    mx, my = h.airX + 1, h.airY + 2
    h:render()
    check(h.tipText2 ~= nil and h.tipRect.x + h.tipRect.w <= 640,
        "residual: 640 px wide after a new scale, the same text: measured again, two lines inside the view")
    SCREEN_W = 1920
    h:layout()
    mx, my = h.airX + 1, h.airY + 2
    h:render()
    check(h.tipText2 == nil, "residual: back to 1920 px: one line again")
    T.Thruster.refillShort, getText = realShort, gt0
    T.Thruster.air = function() return 1 end
    h:update(); h:update(); h:update()
end
-- flying (Thruster.lua H.flight) + hud/c + F4: true horizontal speed, no P highlight, blue flight tag, altitude m/ft,
-- air bar label, countdown bar and live keycaps (keyboard, rebound, unbound, gamepad)
local realFlight, realGT, realTip, realKeysFn, realKeysTbl = T.Thruster.flight, getText, T.Thruster.flyTip, T.Thruster.flyKeys, T.Thruster.KEYS
local fl, flHm, flFrac
local kUp, kDown, kExit = 57, 46, 18
T.Thruster.flight = function(p, car) if p == h.character and car == h.vehicle then return fl, flHm, flFrac end end
T.Thruster.KEYS = { up = { getValue = function() return kUp end }, down = { getValue = function() return kDown end } }
local keyMap = { [57] = "Space", [46] = "C", [18] = "E", [19] = "R", [33] = "F", [34] = "G" }
T.Thruster.flyKeys = function(p)
    if p:getJoypadBind() ~= -1 then return true, getText("IGUI_MinidoracatTesla_HUD_FlyStick"), nil, "A" end
    local function nm(k) return keyMap[k] or getText("IGUI_MinidoracatTesla_KeyUnbound") end
    return false, nm(kUp), nm(kDown), nm(kExit)
end
local function drawsSpr(e)
    for i = 1, h.n, 12 do
        if h.L[i] == e[1] and h.L[i + 1] == e[2] and h.L[i + 2] == e[3] and h.L[i + 3] == e[4] then return true end
    end
    return false
end
getText = function(k, a) return a and (k .. "|" .. a) or k end
-- the keys line is Thruster.lua H.flyTip's (test_thruster.lua: the keys bound now, the controller's words)
T.Thruster.flyTip = function(p, key) return key .. (p:getJoypadBind() ~= -1 and "Pad" or "") end
h.character.getJoypadBind = function() return -1 end
local function slow() h:update(); h:update(); h:update() end
slow()
local id0, title0 = h.msgId, h.msgTitle
-- F4: engine off in flight, speed2D = 24 km/h while getCurrentSpeedKmHour = 0 (or inflated by fake modifier)
local realSpd2D, realFake = tesla.getSpeed2D, h.fake
local spd2d = 24 / 3.6
tesla.getSpeed2D = function() return spd2d end
tesla.running, tesla.speed = false, 0
h.fake = 2.0
fl, flHm, flFrac = 8, 3.0, 1.0
T.Thruster.air = function() return 0.95 end -- the takeoff used air; update the cached label
slow()
check(h.msgId == 8 and h.msgTitle == "IGUI_MinidoracatTesla_HUD_Flying|8" and h.msgIcon == "i_wing"
    and h.msgColor == HUD.C.accent and h.msgSub == "IGUI_MinidoracatTesla_HUD_FlyKeys",
    "flying: 'Flying, 8 s left', the wing icon in accent, msgSub kept (" .. tostring(h.msgSub) .. ")")
check(h.st.kmh == 24 and h.st.gear == 1 and not drawsSpr(h.A.smb_P) and drawsSpr(h.A.sm_P)
    and h.flyTagX ~= nil and h.flyTagText == "IGUI_MinidoracatTesla_HUD_FlyingFree"
    and h.pwrX > h.flyTagX and h.altX ~= nil and h.altText == "IGUI_MinidoracatTesla_HUD_AltM|3.0"
    and h.airLblX ~= nil and h.airLabel == "IGUI_MinidoracatTesla_Tip_ThrustAir|95"
    and h.flyBarWIdx ~= nil and h.flyCapN == 5 and h.flyCaps[1].text == "Space"
    and h.flyCaps[2].text == "C" and h.flyCaps[4].text == "E",
    "F4 / hud/c: true 24 km/h, P not bold, blue flight tag, 3.0 m altitude, air label, countdown bar, Space/C/E keycaps")
do -- the padlock keeps its click in flight; the charge card does not
    local e, x, y = h.A[h.st.locked and "i_lock" or "i_unlock"], nil, nil
    for i = 1, h.n, 12 do
        if h.L[i] == e[1] and h.L[i + 1] == e[2] then x, y = h.L[i + 4] + h.L[i + 6] / 2, h.L[i + 5] + h.L[i + 7] / 2 end
    end
    check(x ~= nil and h:lockAt(x, y) and h:onMouseDown(x, y) and h.batX == nil and not h:batAt(h.lockX + h.lockW + 5, y),
        "flying: the padlock still takes the click, the charge does not")
    h:onMouseUpOutside()
end
-- hud/c single-line height = 224 at S=1 (144 main + 32 pill + 8 gap + 40 dock)
do
    local gtSave = getText
    getText = function(k, a)
        if k == "IGUI_MinidoracatTesla_HUD_Flying" then return "Fly " .. tostring(a) .. "s" end
        if k == "IGUI_MinidoracatTesla_HUD_FlyHeight" then return "Alt" end
        if k == "IGUI_MinidoracatTesla_HUD_FlyLand" then return "Land" end
        return gtSave(k, a)
    end
    h:setMessage()
    local _, hyFly, hwFly, hhFly = MinidoracatTeslaAPI.hudRect(0)
    local msgTwoFly = h.msgTwo
    getText = gtSave
    h:setMessage()
    check(hwFly == 506 and hhFly == 224 and hyFly + hhFly == SCREEN_H and msgTwoFly == false,
        "hud/c: single-line flying HUD is 506x224 (" .. hwFly .. "x" .. hhFly .. ")")
end
-- 10 Hz live flight updates (single update): altitude, speed, countdown bar in-place, and rebound/unbound keys
fl, flHm, flFrac = 7, 4.2, 0.875
spd2d = 36 / 3.6
h:update()
local barW1 = h.L[h.flyBarWIdx]
check(h.msgTitle == "IGUI_MinidoracatTesla_HUD_Flying|7" and h.msgIcon == "i_wing"
    and h.st.kmh == 36 and h.altText == "IGUI_MinidoracatTesla_HUD_AltM|4.2",
    "10 Hz flight update: 7 s left, 36 km/h, 4.2 m on one update")
-- countdown fraction shrinks in place without rebuilding quads
local builds0, realBuild0 = 0, h.build
h.build = function(self) builds0 = builds0 + 1; return realBuild0(self) end
flFrac = 0.5
h:update()
h.build = realBuild0
check(builds0 == 0 and h.L[h.flyBarWIdx] < barW1, "countdown bar shrinks in place at 10 Hz without quad rebuild")
-- rebound and unbound keys refresh keycaps
kUp, kDown, kExit = 19, 0, 34
slow()
check(h.flyCaps[1].text == "R" and h.flyCaps[2].text == "IGUI_MinidoracatTesla_KeyUnbound" and h.flyCaps[4].text == "G",
    "rebound / unbound keys update live keycaps (R / unbound / G)")
kUp, kDown, kExit = 57, 46, 18
fl, flFrac = 3, 0.375
slow()
check(h.msgTitle == "IGUI_MinidoracatTesla_HUD_Flying|3" and h.msgIcon == "i_warn" and h.msgColor == HUD.C.warn,
    "3 s left: the warning icon and colour (the pill's own warning level)")
fl, flFrac = true, nil
slow()
check(h.msgId == 8 and h.msgTitle == "IGUI_MinidoracatTesla_HUD_FlyingFree" and h.msgIcon == "i_wing"
    and h.flyBarWIdx == nil,
    "FreeFlight: 'Flying', no seconds, no warning, no fake countdown bar")
h.character.getJoypadBind = function() return 1 end
slow()
check(h.msgSub == "IGUI_MinidoracatTesla_HUD_FlyKeysPad" and h.flyCapN == 4
    and h.flyCaps[1].text == "IGUI_MinidoracatTesla_HUD_FlyStick" and h.flyCaps[3].text == "A",
    "a controller's driver: gamepad keycaps (Right stick + A) and msgSub")
-- narrow split-screen + big font: keycap pill wraps cleanly inside view width
SCREEN_W, fontH = 640, 33
h:layout()
check(h.msgW <= 632 and h.width <= 632, "640 px split view at font 4x: flying keycap pill fits (" .. h.msgW .. " px)")
SCREEN_W, fontH = 1920, 19
h:layout()
collectgarbage("collect")
collectgarbage("stop")
before = collectgarbage("count")
for _ = 1, 1000 do h:prerender() end
grew = collectgarbage("count") - before
collectgarbage("restart")
check(grew == 0, "flying pill + altitude + keycaps prerender x1000 allocates nothing (" .. grew .. " KB)")
fl, flHm, flFrac = "land", 1.5, nil
slow()
check(h.msgId == 9 and h.msgTitle == "IGUI_MinidoracatTesla_HUD_FlyLanding" and h.msgSub == nil
    and h.msgIcon == "i_chevdown" and h.flyCapN == 0 and h.flyBarWIdx == nil
    and h.flyTagText == "IGUI_MinidoracatTesla_HUD_FlyLanding"
    and h.altText == "IGUI_MinidoracatTesla_HUD_AltM|1.5",
    "coming down: 'Landing', landing tag, live 1.5 m altitude, no keys or countdown bar")
tesla.parts.DoorFrontLeft.door.open = true -- a door open too: flying first, the door's pill once it is down
slow()
local flyFirst = h.msgId
fl, flHm, flFrac = nil, nil, nil
slow()
check(flyFirst == 9 and h.msgId == 1 and h.flyTagX == nil and h.altX == nil and h.carY == 14,
    "a door open while landing: landing first, door pill and ground layout restored after touchdown")
tesla.parts.DoorFrontLeft.door.open = false
slow()
check(h.msgId == id0 and h.msgTitle == title0 and select(4, MinidoracatTeslaAPI.hudRect(0)) == 162,
    "landed, door shut: ground 162 px height and pill restored (" .. tostring(h.msgTitle) .. ")")
tesla.getSpeed2D, h.fake, tesla.running = realSpd2D, realFake, true
-- dead pack (0% condition): msgId 10 beats door open / low battery, but flying still goes first
tesla.parts.GasTank:setCondition(0)
tesla.parts.DoorFrontLeft.door.open = true
slow()
local deadOverDoor = h.msgId
local deadTitle, deadSub, deadIcon = h.msgTitle, h.msgSub, h.msgIcon
fl = "land"
slow()
local flyOverDead = h.msgId
fl = nil
tesla.parts.DoorFrontLeft.door.open = false
tesla.parts.GasTank:setCondition(100)
slow()
check(deadOverDoor == 10 and deadTitle == "IGUI_MinidoracatTesla_HUD_PackDead"
    and deadSub == "IGUI_MinidoracatTesla_HUD_PackDeadSub" and deadIcon == "i_warn"
    and flyOverDead == 9 and h.msgId == id0,
    "0% pack: msgId 10 (HUD_PackDead / HUD_PackDeadSub, i_warn) beats door open, flying still beats it")
local realAir2 = T.Thruster.air
T.Thruster.air = function() return nil end -- a car without thrusters: H.flight never asked
local asked = false
T.Thruster.flight = function() asked = true end
slow()
check(not asked, "no thrusters: the flight is never asked for")
T.Thruster.air = realAir2
T.Thruster.flight, getText, T.Thruster.flyTip, T.Thruster.flyKeys, T.Thruster.KEYS, h.character.getJoypadBind =
    realFlight, realGT, realTip, realKeysFn, realKeysTbl, nil
T.Thruster.air = realAir
h:update(); h:update(); h:update()
T.Thruster.watch = realWatch -- (after: the dashboard asks it while it still shows the air)
mx, my = h.batX + h.batW / 2, h.batY + h.batH / 2
h:render()
check(h.airX == nil and lastText == "IGUI_MinidoracatTesla_Tip_ChargeStatus",
    "without thrusters the battery offers charge status, not the air tip")
-- the Roadster Rocket's wing (DOORS' 10th) is raised and lowered, not opened
local doors0 = h.st.doors
h.st.doors = 0
h:doorTip(10, 0, 100, 10, 10)
local wingUp = lastText
h.st.doors = 512
h:doorTip(10, 0, 100, 10, 10)
check(wingUp == "IGUI_MinidoracatTesla_Tip_WingUp" and lastText == "IGUI_MinidoracatTesla_Tip_WingDown" and h.tipArg == nil,
    "the wing's tip: raise it / lower it (no part name)")
h.st.doors = doors0
mx = nil
-- plugged in: Park, whatever the transmission says (owner's manual, Shifting)
tesla.speed, tesla.gear = 0, 0
T.Battery.part(tesla):getModData().chg = { kw = 11.5, last = H.hours(), added = 0, target = 90 }
h:update(); h:update(); h:update(); h:update()
check(h.st.gear == 1 and h.st.on == true, "plugged in with the motor on: gear shows P")
-- the pedal hint (ChargerMenu.lua T.onPluggedDrive, run from CheckOperate while plugged in)
for _, m in ipairs({ "Map/CGlobalObjectSystem", "Map/CGlobalObject", "TimedActions/ISBaseTimedAction" }) do H.stub(m) end
local function derive(base, name) local c = setmetatable({ Type = name }, { __index = base }); c.__index = c; return c end
CGlobalObject = CGlobalObject or { derive = derive }
CGlobalObjectSystem = CGlobalObjectSystem or { derive = derive, RegisterSystemClass = function() end }
ISBaseTimedAction = ISBaseTimedAction or { derive = derive }
require "MinidoracatTesla/ChargerMenu"
local keys = {}
KeybindId = { FORWARD = "fwd", BACKWARD = "back" }
function isKeyDown(k) return keys[k] == true end
function isJoypadRTPressed() return false end
function isJoypadLTPressed() return false end
drv.isLocalPlayer = function() return true end
drv.getJoypadBind = function() return -1 end
drv.getPlayerNum = function() return 0 end
tesla.isRegulator = function() return false end
local brakes, C = 0, T.Charge
tesla.setForceBrake = function() brakes = brakes + 1 end
local part = T.Battery.part(tesla)
halo = nil
check(T.CheckOperate.Battery(tesla, part) == true and halo == nil and brakes == 0, "plugged in, no pedal: controls live, no brake, no hint")
keys.fwd = true
check(T.CheckOperate.Battery(tesla, part) == false and brakes == 1 and halo == "IGUI_MinidoracatTesla_Deny_CABLE_PLUGGED",
    "plugged in, accelerator down: forced brake set (its own frame held back), red 'unplug the charge cable first'")
halo = nil
check(T.CheckOperate.Battery(tesla, part) == true and brakes == 1 and halo == nil,
    "still held next frame: controls live (the forced brake beats the accelerator), hint at most every 3 s")
H.advanceMs(C.BRAKE_MS)
check(T.CheckOperate.Battery(tesla, part) == false and brakes == 2, "still held BRAKE_MS later: forced brake renewed (1 s window)")
check(T.CheckOperate.Battery(tesla, part) == true and brakes == 2, "never two held-back calls in a row: the next one updates")
H.advanceMs(3001)
T.CheckOperate.Battery(tesla, part)
check(halo == "IGUI_MinidoracatTesla_Deny_CABLE_PLUGGED", "still on the pedal 3 s later: hint again")
keys.fwd, keys.back = nil, true
T.CheckOperate.Battery(tesla, part)
H.advanceMs(C.BRAKE_MS)
check(T.CheckOperate.Battery(tesla, part) == false and brakes == 4, "reverse held: braked too")
keys.back = nil
check(T.CheckOperate.Battery(tesla, part) == true, "pedal released: controls live (a pedal held since before the plug clears)")
drv.getPlayerNum = function() return 1 end -- split screen: player 0's keyboard is not this driver's pedal
keys.fwd = true
H.advanceMs(C.BRAKE_MS)
local b0 = brakes
check(T.CheckOperate.Battery(tesla, part) == true and brakes == b0, "split-screen driver 2: player 0's W key does not count")
drv.getJoypadBind = function() return 2 end
function isJoypadRTPressed(pad) return pad == 2 end
check(T.CheckOperate.Battery(tesla, part) == false and brakes == b0 + 1, "split-screen driver 2: their joypad trigger does")
keys.fwd = nil
-- updateControls as the engine runs it (CarController.java:936-980, brake beats gas :174-178), the accelerator held
-- since before the plug (forward already true, no forced brake yet), at 60 fps and at 600 ms frames: never gas while
-- held past the first frame, clears on release
local fbAt = 0
tesla.setForceBrake = function() fbAt = getTimestampMs() end
drv.getPlayerNum, drv.getJoypadBind = function() return 0 end, function() return -1 end
local function drive(frameMs, frames)
    local ctl, gas = { forward = true, brake = false }, 0
    keys.fwd = nil
    T.CheckOperate.Battery(tesla, part) -- no pedal: nothing pending
    H.advanceMs(1000)
    keys.fwd = true
    for _ = 1, frames do
        H.advanceMs(frameMs)
        if T.CheckOperate.Battery(tesla, part) then -- isOperational -> updateControls
            ctl.forward = keys.fwd == true
            local dt = getTimestampMs() - fbAt
            ctl.brake = dt > 0 and dt < 1000
        end
        if ctl.forward and not ctl.brake then gas = gas + 1 end
    end
    keys.fwd = nil
    H.advanceMs(frameMs)
    if T.CheckOperate.Battery(tesla, part) then ctl.forward = keys.fwd == true end
    return gas, ctl.forward
end
for _, ms in ipairs({ 16, 600 }) do
    local gas, fwd = drive(ms, 60)
    check(gas <= 1 and fwd == false, ms .. " ms frames, accelerator held since before the plug: at most the first frame on gas ("
        .. gas .. "), released -> forward clears")
end
-- the motor off (issue #23): a frame held back now and then made the controller try the start again, 2.5% of the 12V each
do
    local b1, speed, set = 0, 1, 0
    getGameSpeed = function() return speed end
    setGameSpeed = function(n) speed, set = n, set + 1 end
    tesla.setForceBrake = function() b1 = b1 + 1 end
    local function held(frames) -- how many frames' input reached the car
        local through = 0
        for _ = 1, frames do
            H.advanceMs(16)
            if T.CheckOperate.Battery(tesla, part) then through = through + 1 end
        end
        return through
    end
    H.advanceMs(3001)
    tesla.running, halo, keys.fwd = false, nil, true
    check(held(375) == 0 and b1 == 0 and set == 0 and halo == "IGUI_MinidoracatTesla_Deny_CABLE_PLUGGED",
        "motor off, W held 6 s: no frame reaches the car, so no start is tried; the hint says why")
    keys.fwd, keys.back = nil, true
    check(held(60) == 0, "motor off, reverse held: held back too")
    keys.back = nil
    check(held(3) == 3, "motor off, no pedal: controls live")
    keys.fwd, speed = true, 3
    check(held(2) == 0 and speed == 1 and set == 1, "fast forward: the pedal still ends it, once, and is held back")
    speed = 0
    check(held(2) == 0 and set == 1, "paused: stays paused")
    keys.fwd, keys.back = nil, true
    speed, drv.isBlockMovement = 3, function() return true end
    check(held(2) == 0 and speed == 3, "fast forward under the world map (S works its legend): left alone")
    speed, drv.isBlockMovement, keys.fwd, keys.back = 1, function() return false end, true, nil
    for _, kmh in ipairs({ 5, -10 }) do -- the game parks these every update (CarController.java:349, signed)
        tesla.speed = kmh
        check(held(60) == 0 and b1 == 0, "motor off, " .. kmh .. " km/h: held back")
    end
    tesla.speed = 0
    tesla.running = true
    check(held(1) == 0 and b1 == 1, "motor switched on with W still down: braked from the first frame")
    tesla.running = false
    held(1)
    tesla.running = true
    check(held(1) == 0 and b1 == 2, "off and on again within BRAKE_MS: a new brake, the old one went with the motor")
    tesla.running, tesla.speed = false, 5.1
    held(1) -- the frame after a renewal always goes through
    H.advanceMs(C.BRAKE_MS)
    check(held(1) == 0 and held(1) == 1 and b1 == 3, "motor off, rolling over 5 km/h: braked as before")
    tesla.speed, keys.fwd = 0, true
    part:getModData().chg = nil
    check(held(1) == 1, "unplugged with W still down: the pedal reaches the car on the next frame")
    keys.fwd, tesla.running = nil, true
    getGameSpeed, setGameSpeed = nil, nil
end
T.Battery.part(tesla):getModData().chg = nil
tesla.driver, tesla.running = nil, false
h:update(); h:update(); h:update()
HaloTextHelper.addBadText = realBad

-- ---------------------------------------------------------------- chargeCardRect (AutoDrive stacks its FSD card on it)
H.section("chargeCardRect")
ISPanelJoypad = ISUIElement:derive("ISPanelJoypad")
function ISPanelJoypad:instantiate()
    ISUIElement.instantiate(self)
    self.joypadButtonsY, self.allJoypadButtons = {}, {}
    self.joypadIndex, self.joypadIndexY = 1, 1
    if self.createChildren then self:createChildren() end
end
function ISPanelJoypad:update() end
function ISPanelJoypad:addChild() end
function ISPanelJoypad:clearJoypadButtonsList()
    self.joypadIndex, self.joypadIndexY = 1, 1
    self.joypadButtons, self.joypadButtonsY, self.allJoypadButtons = {}, {}, {}
end
function ISPanelJoypad:insertNewLineOfButtons(...)
    local row = {}
    for i = 1, select("#", ...) do
        local b = select(i, ...)
        if b then row[#row + 1] = b; self.allJoypadButtons[#self.allJoypadButtons + 1] = b end
    end
    self.joypadButtons = row
    self.joypadButtonsY[#self.joypadButtonsY + 1] = row
    return row
end
function ISPanelJoypad:getVisibleChildren(y)
    local out, row = {}, self.joypadButtonsY[y]
    if row then for i = 1, #row do if row[i]:isVisible() then out[#out + 1] = row[i] end end end
    return out
end
function ISPanelJoypad:getMinVisibleRow()
    for i = 1, #self.joypadButtonsY do if #self:getVisibleChildren(i) > 0 then return i end end
    return -1
end
function ISPanelJoypad:getMaxVisibleRow()
    for i = #self.joypadButtonsY, 1, -1 do if #self:getVisibleChildren(i) > 0 then return i end end
    return -1
end
function ISPanelJoypad:getJoypadFocus() return self:getVisibleChildren(self.joypadIndexY)[self.joypadIndex] end
function ISPanelJoypad:clearJoypadFocus()
    for _, row in ipairs(self.joypadButtonsY) do
        for _, b in ipairs(row) do if b.joypadFocused then b:setJoypadFocused(false) end end
    end
end
function ISPanelJoypad:setJoypadFocus(child)
    for iy, row in ipairs(self.joypadButtonsY) do
        for ix, b in ipairs(self:getVisibleChildren(iy)) do
            if b == child then
                self:clearJoypadFocus()
                self.joypadIndexY, self.joypadIndex, self.joypadButtons = iy, ix, row
                child:setJoypadFocused(true)
                return true
            end
        end
    end
    return false
end
function ISPanelJoypad:onGainJoypadFocus(jd) self.joyfocus = jd end
function ISPanelJoypad:onLoseJoypadFocus() self.joyfocus = nil end
function ISPanelJoypad:setISButtonForB(b) self.ISButtonB = b; b:setJoypadButton("B") end
function ISPanelJoypad:clearISButtonB() if self.ISButtonB then self.ISButtonB:clearJoypadButton(); self.ISButtonB = nil end end
function ISPanelJoypad:onJoypadDirUp(jd)
    if self.joypadIndexY > self:getMinVisibleRow() then
        local c = self:getVisibleChildren(self.joypadIndexY - 1)[1]
        if c then self:setJoypadFocus(c, jd) end
    end
end
function ISPanelJoypad:onJoypadDirDown(jd)
    if self.joypadIndexY < self:getMaxVisibleRow() then
        local c = self:getVisibleChildren(self.joypadIndexY + 1)[1]
        if c then self:setJoypadFocus(c, jd) end
    end
end
function ISPanelJoypad:drawTextRight(str, x, y)
    drawCalls = drawCalls + 1
    if type(x) ~= "number" or type(y) ~= "number" then badText = (badText or 0) + 1 end
end
function ISPanelJoypad:drawTextCentre(str, x, y)
    drawCalls = drawCalls + 1
    if type(x) ~= "number" or type(y) ~= "number" then badText = (badText or 0) + 1 end
end
function ISPanelJoypad:setStencilRect(x, y, w, hh)
    self.stencilDepth = (self.stencilDepth or 0) + 1
    self.stencilRect = { x = x, y = y, w = w, h = hh }
end
function ISPanelJoypad:clearStencilRect() self.stencilDepth = (self.stencilDepth or 0) - 1 end
function ISPanelJoypad:getAbsoluteX() return self.x end
function ISPanelJoypad:getAbsoluteY() return self.y end
function ISPanelJoypad:bringToTop() end
ISButton = ISUIElement:derive("ISButton")
function ISButton:new(x, y, w, hh, title)
    local o = ISUIElement.new(self, x, y, w, hh)
    o.title, o.enable, o.joypadTextureWH = title, true, 32
    o.borderColor = { r = 0.7, g = 0.7, b = 0.7, a = 1 }
    o.backgroundColor = { r = 0, g = 0, b = 0, a = 1 }
    return o
end
function ISButton:setTitle(t) self.title = t end
function ISButton:isMouseOver() return false end
function ISButton:setJoypadFocused(f) self.joypadFocused = f end
function ISButton:setJoypadButton(tex) self.isJoypad, self.joypadTexture = true, tex end
function ISButton:clearJoypadButton() self.isJoypad, self.joypadTexture = false, nil end
-- mirrors vanilla ISButton.lua:416-439 (disabled sets red borderColor.a = 0.7) and :144-146 (joypadFocused draws it)
function ISButton:setEnable(e)
    self.enable = e
    if not self.borderColorEnabled then
        self.borderColorEnabled = { r = self.borderColor.r, g = self.borderColor.g, b = self.borderColor.b, a = self.borderColor.a }
        self.backgroundColorEnabled = { r = self.backgroundColor.r, g = self.backgroundColor.g, b = self.backgroundColor.b, a = self.backgroundColor.a }
    end
    if e then
        local bc, bg = self.borderColorEnabled, self.backgroundColorEnabled
        self.borderColor.r, self.borderColor.g, self.borderColor.b, self.borderColor.a = bc.r, bc.g, bc.b, bc.a
        self.backgroundColor.r, self.backgroundColor.g, self.backgroundColor.b, self.backgroundColor.a = bg.r, bg.g, bg.b, bg.a
    else
        self.borderColor.r, self.borderColor.g, self.borderColor.b, self.borderColor.a = 0.7, 0.1, 0.1, 0.7
        self.backgroundColor.r, self.backgroundColor.g, self.backgroundColor.b, self.backgroundColor.a = 0, 0, 0, 1
    end
end
function ISButton:prerender()
    if self.joypadFocused and self.borderColor.a > 0 then self.rectBorders = (self.rectBorders or 0) + 1 end
end
JoypadState = { players = {} }
H.stub("ISUI/ISPanelJoypad")
H.stub("ISUI/ISButton")
require "MinidoracatTesla/HUDChargeCard"
local cardPlayer = { _class = "IsoPlayer", isDead = function() return false end, getVehicle = function() return tesla end,
    getZ = function() return 0 end,
    DistTo = function() return 0 end, getPlayerNum = function() return 0 end }
local realGetSpecific = getSpecificPlayer
getSpecificPlayer = function() return cardPlayer end
dash:setVehicle(tesla)
local _, _, _, _, cv0 = MinidoracatTeslaAPI.chargeCardRect(0)
check(cv0 == false and select(3, MinidoracatTeslaAPI.chargeCardRect(0)) == 0, "card not open: 0, 0, 0, 0, false")
local card = T.ChargeCard.open(0, tesla)
local function cardAboveHud()
    local cx, cy, cw, ch, cvis = MinidoracatTeslaAPI.chargeCardRect(0)
    local _, hy = MinidoracatTeslaAPI.hudRect(0)
    return cvis == true and cw > 0 and ch > 0 and cy + ch == hy - math.floor(8 * card.S)
        and cx == math.floor((SCREEN_W - cw) / 2), cy + ch
end
local ok1, bottom1 = cardAboveHud()
check(ok1, "card open: rect is the drawn card, centred, bottom 8*S above hudRect")
tesla.parts.DoorFrontLeft.door.open = true -- door pill: the HUD grows upward
h:update(); h:update(); h:update()
card:update()
local ok2, bottom2 = cardAboveHud()
check(ok2 and bottom2 < bottom1, "HUD grew (pill): card and its rect moved up with it (" .. bottom1 .. " -> " .. bottom2 .. ")")
tesla.parts.DoorFrontLeft.door.open = false
h:update(); h:update(); h:update()
card:update()
check((cardAboveHud()), "pill gone: card back down, still 8*S above the HUD")
card:setVisible(false) -- ESC / UI toggled off
local _, _, cw3, _, cv3 = MinidoracatTeslaAPI.chargeCardRect(0)
check(cw3 > 0 and cv3 == false, "UI hidden: rect kept, visible=false (like hudRect)")
card:setVisible(true)
collectgarbage("collect"); collectgarbage("stop")
MinidoracatTeslaAPI.chargeCardRect(0)
local kb = collectgarbage("count")
for _ = 1, 1000 do MinidoracatTeslaAPI.chargeCardRect(0) end
local cgrew = collectgarbage("count") - kb
collectgarbage("restart")
check(cgrew == 0, "chargeCardRect x1000 allocates nothing (" .. cgrew .. " KB)")
-- nopower line by charger kind: a Mobile Connector says where it works (it may sit 5 tiles from a running generator)
local tmd = T.Battery.part(tesla):getModData()
local savedChg, savedItemName, savedPlayer = tmd.chg, getItemName, card.player
card.player = nil -- the cable rule's pre-check (keyless rules, below) needs an inventory; this checks only the line
getItemName = savedItemName or function(t) return t end -- the card names the charger kind (LuaManager.java:8745-8763)
for _, e in ipairs({ { "MobileConnector", "ContextMenu_MinidoracatTesla_MobileNoPower" },
    { "Supercharger", "ContextMenu_MinidoracatTesla_SuperchargerNoPower" },
    { "WallConnector", "IGUI_MinidoracatTesla_Card_NoPowerHint" } }) do
    tmd.chg = { kind = e[1], paused = "nopower", kw = T.Chargers[e[1]].kw, last = T.hours(), target = 90, added = 0 }
    card.key = ""
    card:read()
    check(card.state == "nopower" and card.sAlert == e[2], "card nopower line for the " .. e[1] .. ": " .. tostring(card.sAlert))
end
-- a Supercharger charging: its own title, the kW on the DC curve right now (Core.lua B.chargeKwAt), as the app's
local tpart = T.Battery.part(tesla)
for _, e in ipairs({ { "Supercharger", 250, "IGUI_MinidoracatTesla_Card_Supercharging" },
    { "WallConnector", nil, "IGUI_MinidoracatTesla_Card_Charging" } }) do
    tmd.chg = { kind = e[1], kw = e[2] or 11.5, peak = e[2], last = T.hours(), target = 90, added = 0, src = "grid" }
    card.key = ""
    card:read()
    local want = T.Battery.chargeKwAt(tmd.chg, T.Battery.capacity(tpart), T.Battery.kwh(tpart))
    local t = math.floor(want * 10 + 0.5)
    check(card.state == "charging" and card.sTitle == e[3] and card.sKw == math.floor(t / 10) .. "." .. t % 10 .. " kW"
        and (e[2] == nil or want < e[2]), string.format("%s charging: title %s, %s at %.0f %%", e[1], card.sTitle,
            card.sKw, T.Battery.pct(tpart)))
end
tmd.chg, card.kind, card.key, card.player = savedChg, nil, "", savedPlayer
card:read()
getItemName = savedItemName
-- vanilla Gas Consumption (CarGasConsumption): 2 halves the range; 0 = driving takes no charge, no range limit
-- (Core.lua T.kmPerKwh nil). The dashboard's Inter atlas draws "∞ km"; the game's UIFont.Small has no ∞
-- (media/fonts/*.fnt), so the texts say "--"
local realGT0, savedChg0, savedPlayer0 = getText, tmd.chg, card.player
getItemName = function(t) return t end -- LuaManager.java:8745-8763 (the charger's name on the card)
getText = function(k, a) return a and (k .. "|" .. a) or k end
dash:setVehicle(nil); dash:setVehicle(tesla)
local range1 = h.st.range
-- no re-attach below: an admin's sandbox window changes these mid-drive (drive-range-ui-mp saw the range stay put)
SandboxVars.MinidoracatTesla = SandboxVars.MinidoracatTesla or {}
local savedRange = SandboxVars.MinidoracatTesla.RangeMultiplier
SandboxVars.MinidoracatTesla.RangeMultiplier = 10
h:update(); h:update(); h:update()
check(math.abs(h.st.range - range1 * 10) <= 10, "RangeMultiplier 10 set while seated: the dashboard range x 10 (" .. range1 .. " -> " .. h.st.range .. ")")
SandboxVars.MinidoracatTesla.RangeMultiplier = savedRange
SandboxVars.CarGasConsumption = 2
h:update(); h:update(); h:update()
check(math.abs(h.st.range - range1 / 2) <= 1, "Gas Consumption 2: the dashboard range halves (" .. range1 .. " -> " .. h.st.range .. ")")
SandboxVars.CarGasConsumption = 0
dash:setVehicle(nil); dash:setVehicle(tesla)
local inf = T.HUDAtlas[1].inf
local function drawsInf()
    if not inf then return false end
    for i = 1, h.n, 12 do
        if h.L[i] == inf[1] and h.L[i + 1] == inf[2] and h.L[i + 2] == inf[3] then return true end
    end
    return false
end
check(h.st.range == nil and drawsInf(), "Gas Consumption 0: the dashboard range is the atlas ∞ before km")
tmd.chg = { kind = "WallConnector", x = 0, y = 0, z = 0, kw = 11.5, target = 90, last = T.hours() - 0.5, added = 0 }
h:update(); h:update(); h:update()
card.player, card.key = nil, ""
card:read()
check(h.msgId == 4 and h.msgSub == "IGUI_MinidoracatTesla_HUD_ChargingSub|--" and card.sAddKm == "+-- km",
    "Gas Consumption 0, charging: the pill and the card say +-- km (" .. tostring(h.msgSub) .. ", " .. tostring(card.sAddKm) .. ")")
tmd.chg = nil
local tpart = T.Battery.part(tesla)
tpart:setContainerContentAmount(7.84) -- 10 %
h:update(); h:update(); h:update()
check(h.msgId == 3 and h.msgSub == "IGUI_MinidoracatTesla_HUD_LowBatterySub|--", "Gas Consumption 0, low battery: -- km left (" .. tostring(h.msgSub) .. ")")
tpart:setContainerContentAmount(0)
h:update(); h:update(); h:update()
check(h.st.range == 0 and not drawsInf(), "Gas Consumption 0, empty pack: 0 km (it cannot start), not ∞")
tpart:setContainerContentAmount(39.2)
SandboxVars.CarGasConsumption = nil
getText, tmd.chg, card.player, card.key = realGT0, savedChg0, savedPlayer0, ""
dash:setVehicle(nil); dash:setVehicle(tesla)
check(h.st.range == range1, "Gas Consumption unset: the range as before (" .. tostring(h.st.range) .. ")")
card:read()
getItemName = savedItemName

-- ---------------------------------------------------------------- units (Units.lua)
-- Imperial is display only: the read model stays km and km/h; the unit words, the digits and the strings change
H.section("units")
do
    local U, A, MI = T.Units, h.A, 0.621371
    local function draws(e) -- the atlas sprite is in the quad list
        for i = 1, h.n, 12 do
            if h.L[i] == e[1] and h.L[i + 1] == e[2] and h.L[i + 2] == e[3] then return true end
        end
        return false
    end
    local function number(set) -- the digits of `set` in the quad list, in draw order
        local s = ""
        for i = 1, h.n, 12 do
            for d = 0, 9 do
                local e = set[d]
                if h.L[i] == e[1] and h.L[i + 1] == e[2] and h.L[i + 2] == e[3] then s = s .. d end
            end
        end
        return s
    end
    local function mi(km) return math.floor(km * MI + 0.5) end
    local function three() h:update(); h:update(); h:update() end
    local unit, speed0, realGT, cardPlayer0 = 1, tesla.speed, getText, card.player
    getText = function(k, a) return a and (k .. "|" .. a) or k end
    getItemName = function(t) return t end
    card.player = nil
    tesla.speed = 70 -- the speed shows with the motor off too (a towed or rolling car)
    three()
    local _, _, w0 = MinidoracatTeslaAPI.hudRect(0)
    local function metric()
        return h.st.kmh == 70 and number(A.big) == "70" and number(A.sm) == tostring(range1) and draws(A.kmh)
            and draws(A.km) and not draws(A.mph) and not draws(A.mi)
    end
    check(metric(), "no option (the harness has no PZAPI): 70 km/h, the range in km")
    U.opt = { getValue = function() return unit end }
    h:update()
    check(metric(), "the option on Metric: the same")
    unit = 2
    h:update()
    check(h.st.kmh == 70 and number(A.big) == "43" and draws(A.mph) and not draws(A.kmh),
        "Imperial, one update later: 70 km/h reads 43 mph (AutoDrive's card at a 70 limit); the read model stays 70 (" .. number(A.big) .. ")")
    check(h.st.range == range1 and number(A.sm) == tostring(mi(range1)) and draws(A.mi) and not draws(A.km),
        "... the range in mi, right of its digits (" .. range1 .. " km -> " .. number(A.sm) .. ")")
    local steady = true
    for i = 1, 20 do -- 43.47 and 43.52 mph: rounding the mph itself would flip 43 / 44
        tesla.speed = i % 2 == 0 and 69.96 or 70.04
        h:update()
        steady = steady and number(A.big) == "43"
    end
    check(steady, "a cruise wobbling around 70 km/h: 43 mph every update")
    tesla.speed = 0.4
    h:update()
    local slow = number(A.big)
    tesla.speed = -30
    h:update()
    check(slow == "0" and number(A.big) == "19", "0.4 km/h reads 0; reversing at 30 km/h reads 19 mph")
    tesla.speed = 0
    three()
    local _, _, w1 = MinidoracatTeslaAPI.hudRect(0)
    check(w1 == w0, "hudRect: the same width in mph (AutoDrive places its HUD by it)")

    -- the pill and the charge card
    unit = 1
    tmd.chg = { kind = "WallConnector", x = 0, y = 0, z = 0, kw = 11.5, target = 90, last = T.hours() - 0.5, added = 0 }
    three()
    card.key = ""
    card:read()
    local km = tonumber(tostring(h.msgSub):match("ChargingSub|(%d+)$"))
    local cardKm = tonumber(card.sAddKm:match("^%+(%d+) km$"))
    check(h.msgId == 4 and (km or 0) > 0 and (cardKm or 0) > 0, "Metric, charging: +N km on the pill and the card ("
        .. tostring(h.msgSub) .. ", " .. card.sAddKm .. ")")
    unit = 2
    h:update()
    card:read() -- its key holds the unit: the strings again with nothing else changed
    check(h.msgSub == "IGUI_MinidoracatTesla_HUD_ChargingSubMi|" .. mi(km or 0),
        "Imperial, one update later: the pill's own key with the miles (" .. tostring(h.msgSub) .. ")")
    check(card.sAddKm == "+" .. mi(cardKm or 0) .. " mi", "... the card's next read: " .. card.sAddKm)
    tmd.chg = nil
    unit = 1
    tpart:setContainerContentAmount(7.84) -- 10 %
    three()
    local left = tonumber(tostring(h.msgSub):match("LowBatterySub|(%d+)$"))
    unit = 2
    h:update()
    check(h.msgId == 3 and left ~= nil and h.msgSub == "IGUI_MinidoracatTesla_HUD_LowBatterySubMi|" .. mi(left or 0),
        "low battery: " .. tostring(left) .. " km left -> " .. tostring(h.msgSub))
    -- no range limit (Gas Consumption 0): the unit words still follow, with no number to convert
    SandboxVars.CarGasConsumption = 0
    dash:setVehicle(nil); dash:setVehicle(tesla)
    three()
    check(h.st.range == nil and draws(A.inf) and draws(A.mi) and not draws(A.km)
        and h.msgSub == "IGUI_MinidoracatTesla_HUD_LowBatterySubMi|--", "no range limit: ∞ before mi, -- mi left")
    tmd.chg = { kind = "WallConnector", x = 0, y = 0, z = 0, kw = 11.5, target = 90, last = T.hours() - 0.5, added = 0 }
    three()
    card.key = ""
    card:read()
    check(h.msgSub == "IGUI_MinidoracatTesla_HUD_ChargingSubMi|--" and card.sAddKm == "+-- mi",
        "no range limit, charging: +-- mi (" .. tostring(h.msgSub) .. ", " .. card.sAddKm .. ")")
    unit = 1
    h:update()
    card:read()
    check(card.sAddKm == "+-- km" and h.msgSub == "IGUI_MinidoracatTesla_HUD_ChargingSub|--"
        and draws(A.km) and not draws(A.mi), "back on Metric with no number to change: every unit word follows")
    tmd.chg = nil
    tpart:setContainerContentAmount(39.2)
    SandboxVars.CarGasConsumption = nil
    dash:setVehicle(nil); dash:setVehicle(tesla)

    -- the Chill badge sits beside the unit word: not moved by the narrower mph, which must not be the wider one
    tmd.chill = true
    unit = 2
    three()
    local chillX = h.chillX
    collectgarbage("collect")
    collectgarbage("stop")
    local kb0 = collectgarbage("count")
    for _ = 1, 1000 do h:prerender() end
    local kbGrew = collectgarbage("count") - kb0
    collectgarbage("restart")
    check(kbGrew == 0, "Imperial: prerender x1000 allocates nothing (" .. kbGrew .. " KB)")
    unit = 1
    three()
    check(chillX ~= nil and h.chillX == chillX, "the Chill badge: the same place in both units")
    for k = 1, 2 do
        local a = T.HUDAtlas[k]
        check(a.mph[7] <= a.kmh[7], "atlas " .. k .. "x: mph is no wider than km/h (" .. a.mph[7] .. " <= " .. a.kmh[7] .. ")")
    end
    tmd.chill = nil

    -- flying altitude switches between m and ft with the Units option (3.0 m <-> 10 ft)
    do
        local rAir, rFl, rTip, rW, rS2 = T.Thruster.air, T.Thruster.flight, T.Thruster.flyTip, T.Thruster.watch, tesla.getSpeed2D
        local flU = 6
        T.Thruster.air = function() return 0.65 end
        T.Thruster.flight = function(p, c) if p == h.character and c == h.vehicle then return flU, 3.0, 0.75 end end
        T.Thruster.flyTip = function(_, k) return k end
        T.Thruster.watch = function() end
        tesla.getSpeed2D = function() return 24 / 3.6 end
        unit = 1
        three()
        local mAlt, mSpd = h.altText, number(A.big)
        unit = 2
        h:update()
        local fAlt, fSpd, fMph = h.altText, number(A.big), draws(A.mph)
        unit = 1
        h:update()
        local backM = h.altText
        flU = nil
        T.Thruster.air, T.Thruster.flight, T.Thruster.flyTip, T.Thruster.watch, tesla.getSpeed2D = rAir, rFl, rTip, rW, rS2
        three()
        check(mAlt == "IGUI_MinidoracatTesla_HUD_AltM|3.0" and mSpd == "24"
            and fAlt == "IGUI_MinidoracatTesla_HUD_AltFt|10" and fSpd == "15" and fMph
            and backM == "IGUI_MinidoracatTesla_HUD_AltM|3.0",
            "flying altitude & speed switch m/ft and km/h/mph in one update (" .. tostring(mAlt) .. " -> " .. tostring(fAlt) .. ")")
    end

    U.opt = nil
    tesla.speed, getText, card.player = speed0, realGT, cardPlayer0
    card.key = ""
    card:read()
    getItemName = savedItemName
    three()
    check(h.st.range == range1 and number(A.sm) == tostring(range1) and draws(A.km) and h.st.chill == false,
        "the option gone: as before")
end
-- the cable rule on the card (Chargers.lua T.mayUseCable, as the server's chargeTarget / chargeStop / unplug): no key
-- and a locked car = target %, stop and unplug greyed, the hover help says why; unlocked or with the key they work
local realItemName = getItemName
getItemName = function(t) return t end -- LuaManager.java:8745-8763 (the charger's name on the card)
local cmd = T.Battery.part(tesla):getModData()
cardPlayer.getInventory = function()
    return { haveThisKeyId = function(_, id) return cardPlayer.key == id and {} or nil end,
        getFirstTypeEvalArgRecurse = function() return nil end }
end
-- the driver on the charge card's buttons twice a second for a minute (+, -, stop, start), each request through the
-- server's dispatch (Commands.lua CommandRate, the `default` budget the camp key and the rest share): none dropped,
-- and the busiest 10 s keeps half its budget again to spare
tesla.locked = false
cardPlayer.getOnlineID, cardPlayer.getUsername = function() return 9300 end, function() return "driver" end
local CR = T.CommandRate
local press = { card.onPlus, card.onMinus, card.onToggle, card.onToggle }
local dropped0, from, reached, times = CR.dropped.default or 0, #H.clientSent, 0, {}
for i = 0, 119 do
    H.side(true, false)
    local n = i % #press + 1
    cmd.chg = { kind = "WallConnector", x = 0, y = 0, z = 0, kw = 11.5, target = n == 2 and 100 or 90,
        last = T.hours(), paused = n == 4 and "stopped" or nil }
    card:read()
    press[n](card)
    for _ = from + 1, #H.clientSent do times[#times + 1] = i * 500 end
    local got
    got, from = H.serve(from)
    for _, n in pairs(got) do reached = reached + n end
    H.advanceMs(500)
end
H.side(true, false)
local busiest = H.busiest(times, CR.LIMITS.default.ms)
check(#times == 120 and reached == 120 and (CR.dropped.default or 0) == dropped0 and busiest * 1.5 <= CR.LIMITS.default.max,
    "a minute on the charge card, 2 clicks a second (" .. busiest .. " in the busiest 10 s): all " .. reached .. " of "
    .. #times .. " reach the server's handler")
cmd.chg = { kind = "WallConnector", x = 0, y = 0, z = 0, kw = 11.5, target = 90, last = T.hours() }
local cardBtns = { card.btnToggle, card.btnUnplug, card.btnMinus, card.btnPlus }
local function cardState()
    card.key = ""
    card:read()
    local on, tips = 0, {}
    for _, b in ipairs(cardBtns) do
        if b.enable then on = on + 1 end
        tips[b.tipKey] = true
    end
    return on, tips
end
tesla.locked = true
local on, tips = cardState()
check(on == 0 and tips["IGUI_MinidoracatTesla_Deny_CAR_LOCKED"] and next(tips, next(tips)) == nil,
    "card, no key, car locked: all four charging buttons greyed, the help says CAR_LOCKED")
tesla.locked = false
on, tips = cardState()
check(on == 4 and tips["IGUI_MinidoracatTesla_Tip_CardStop"] and tips["IGUI_MinidoracatTesla_Tip_CardUnplug"],
    "card, no key, car unlocked: the buttons work, their own help")
tesla.locked, cardPlayer.key = true, tesla.keyId
on = cardState()
check(on == 4, "card, the key on you, car locked: the buttons work")
do
    local from = #H.clientSent
    cmd.chg.paused = "full"
    cardState()
    card:onToggle()
    check(not card.btnToggle.enable and #H.clientSent == from and card:target() == 90,
        "card: Start at target cannot silently raise the limit")
    cmd.chg.paused = "stopped"
    cardState()
    card:layout()
    check(card.btnToggle.enable and card.btnMinus.y + card.btnMinus.height < card.btnToggle.y
        and card.btnPlus.x > card.btnMinus.x and card.btnUnplug.x + card.btnUnplug.width < card.btnClose.x,
        "card: target controls above the switch, unplug clear of close")
    card:onMinus()
    card:read()
    card:onToggle()
    check(#H.clientSent == from + 1 and H.clientSent[from + 1].command == "chargeTarget"
        and H.clientSent[from + 1].args.pct == 80 and not card.btnToggle.enable,
        "card: wait for the new limit before enabling Start")
    H.advanceMs(2100)
    card:read()
    check(card:target() == 90 and card.btnToggle.enable, "card: a refused change reverts to the server limit")
    card:onPlus()
    cmd.chg.target = 100
    card:read()
    card:onToggle()
    local last = H.clientSent[#H.clientSent]
    check(last.command == "chargeStart" and last.args.pct == nil and not card.btnPlus.enable,
        "card: confirmed 100% limit, Start sends no pct, plus disabled")
    cmd.chg.paused, cmd.chg.target = nil, 90
end
-- the charger's owner (T.chargerOwner, the synced `owner`): no key, car locked -> stop (while charging) and unplug,
-- not the target nor resuming
T.Charge = T.Charge or {}
local realChargerAt = T.Charge.chargerAt
T.Charge.chargerAt = function(x, y, z) return x == 0 and y == 0 and z == 0 and { owner = cardPlayer:getUsername() } or nil end
cardPlayer.key = nil
cardState()
check(card.btnToggle.enable and card.btnUnplug.enable and not card.btnMinus.enable and not card.btnPlus.enable
    and card.btnMinus.tipKey == "IGUI_MinidoracatTesla_Deny_CAR_LOCKED" and card.btnUnplug.tipKey == "IGUI_MinidoracatTesla_Tip_CardUnplug",
    "card, the charger's owner, car locked, charging: stop and unplug work, the target % is greyed (CAR_LOCKED)")
cmd.chg.paused = "stopped"
cardState()
check(not card.btnToggle.enable and card.btnUnplug.enable, "card, the charger's owner, stopped: resuming is the target's rule, greyed; unplug works")
cmd.chg.paused = nil
T.Charge.chargerAt = realChargerAt
-- paused kW must display 0.0 kW even while chg.kw keeps the charger's nominal rating; stopped + reached blocks Start
;(function()
    local partB = T.Battery.part(tesla)
    local savedAmt, savedLocked = partB:getContainerContentAmount(), tesla.locked
    tesla.locked = false
    for _, pstate in ipairs({ "stopped", "full", "nopower" }) do
        cmd.chg = { kind = "Supercharger", x = 0, y = 0, z = 0, kw = 250, peak = 250, target = 90, last = T.hours(), paused = pstate }
        card.key = ""
        card:read()
        check(card.sKw == "0.0 kW", "card paused (" .. pstate .. "): displayed kW is 0.0 kW, not charger peak (" .. tostring(card.sKw) .. ")")
    end
    local cap50 = T.Battery.capacity(partB) * 0.5
    partB:setContainerContentAmount(cap50)
    cmd.chg = { kind = "WallConnector", x = 0, y = 0, z = 0, kw = 11.5, target = 50, last = T.hours(), paused = "stopped" }
    local from = #H.clientSent
    card.key = ""
    card:read()
    card:onToggle()
    check(not card.btnToggle.enable and card.btnToggle.tip == "IGUI_MinidoracatTesla_Tip_CardFull" and #H.clientSent == from,
        "card stopped + reached: Start disabled with CardFull tip and sends nothing")
    cmd.chg.target = 60
    card.key = ""
    card:read()
    check(card.btnToggle.enable and card.btnToggle.tip == "IGUI_MinidoracatTesla_Tip_CardStart",
        "card stopped + target raised above charge: Start re-enabled")
    partB:setContainerContentAmount(savedAmt)
    tesla.locked = savedLocked
end)()
-- vanilla ISButton:setEnable(false) reset + joypad focus: no red rectangular border, rounded focus ring kept
;(function()
    local probe = ISButton:new(0, 0, 40, 40, "x")
    probe.borderColor = { r = 1, g = 1, b = 1, a = 0 }
    probe:setEnable(false)
    probe:setJoypadFocused(true)
    probe:prerender()
    check(probe.borderColor.a == 0.7 and probe.rectBorders == 1, "vanilla ISButton fake: disabled + joypadFocused draws red rect border")
    local jd = { id = 0 }
    cmd.chg = { kind = "WallConnector", x = 0, y = 0, z = 0, kw = 11.5, target = 100, last = T.hours(), paused = "full" }
    tesla.locked, cardPlayer.key = false, nil
    card.key = ""
    card:read()
    card:layout()
    card:onGainJoypadFocus(jd)
    local allZero, redBorders, accentQuad = true, 0, false
    for _, b in ipairs(card.buttons) do
        if b.borderColor.a ~= 0 then allZero = false end
        b.rectBorders = 0
    end
    local realDrawSub = card.javaObject.DrawSubTextureRGBA
    card.javaObject.DrawSubTextureRGBA = function(jo, tex, sx, sy, sw, sh, dx, dy, dw, dh, r, g, b, a)
        local ac = HUD.C.accent
        if math.abs(r - ac[1]) < 1e-4 and math.abs(g - ac[2]) < 1e-4 and math.abs(b - ac[3]) < 1e-4 then accentQuad = true end
        return realDrawSub(jo, tex, sx, sy, sw, sh, dx, dy, dw, dh, r, g, b, a)
    end
    card:prerender(); card:render()
    for _, b in ipairs(card.buttons) do if b:isVisible() then b:prerender(); redBorders = redBorders + (b.rectBorders or 0) end end
    card:setJoypadFocus(card.btnPlus, jd)
    card:prerender()
    for _, b in ipairs(card.buttons) do if b:isVisible() then b:prerender(); redBorders = redBorders + (b.rectBorders or 0) end end
    card.javaObject.DrawSubTextureRGBA = realDrawSub
    cmd.chg.paused, cmd.chg.target = nil, 90
    card.key = ""; card:read()
    cmd.chg.paused, cmd.chg.target = "full", 100
    card.key = ""; card:read()
    for _, b in ipairs(card.buttons) do if b.borderColor.a ~= 0 then allZero = false end end
    card:onLoseJoypadFocus(jd)
    check(allZero and redBorders == 0 and accentQuad and not card.btnClose.isJoypad,
        "card joypad focus on disabled buttons: borderColor.a cleared after every setEnable, no red rect border, rounded accent focus kept")
end)()
-- split-screen 960x504 regression (Small 26, Medium >= 26, HUD + 1-line alert -> avail ~223): never overlaps HUD
;(function()
    local realTM, realGT, realIN = getTextManager, getText, getItemName
    local savedUnplug, savedClose, savedLimit = card.btnUnplug.label, card.btnClose.title, card.sLimit
    local fSm, fMd, fLg = 26, 26, 32
    local fontSizes = { Small = function() return fSm end, Medium = function() return fMd end, Large = function() return fLg end }
    getTextManager = function()
        return {
            getFontHeight = function(_, f) return (fontSizes[f] and fontSizes[f]()) or fSm end,
            MeasureStringX = function(_, f, s)
                local fh = (fontSizes[f] and fontSizes[f]()) or fSm
                return math.floor(#s * fh * 0.42 + 0.5)
            end,
        }
    end
    getItemName = function() return "Wall Connector" end
    local shortWords = {
        IGUI_MinidoracatTesla_HUD_Charging = "Charging",
        IGUI_MinidoracatTesla_HUD_ChargingSub = "+7 km, 1:08 to 90%",
        IGUI_MinidoracatTesla_HUD_NoPower = "No Power",
        IGUI_MinidoracatTesla_HUD_NoPowerSub = "Check charger",
        IGUI_MinidoracatTesla_Card_Charging = "Charging",
        IGUI_MinidoracatTesla_Card_NoPower = "No Power",
        IGUI_MinidoracatTesla_Card_NotPlugged = "Not Plugged In",
        IGUI_MinidoracatTesla_Card_Stop = "Stop",
        IGUI_MinidoracatTesla_Card_Start = "Start",
        IGUI_MinidoracatTesla_Card_Unplug = "Unplug",
        IGUI_MinidoracatTesla_Card_Close = "Close",
        IGUI_MinidoracatTesla_Card_Limit = "Limit",
        IGUI_MinidoracatTesla_Card_Target = "Target 90%",
        IGUI_MinidoracatTesla_Card_Daily = "Daily",
        IGUI_MinidoracatTesla_Card_Trip = "Trip",
        IGUI_MinidoracatTesla_Card_AddedKwh = "+1.2 kWh",
        IGUI_MinidoracatTesla_Card_ToTarget = "to 90%",
        IGUI_MinidoracatTesla_Card_SrcGrid = "Grid",
        IGUI_MinidoracatTesla_Card_NoPowerHint = "No power reaches this charger right now. Turn on a nearby generator or wait for grid power to return before charging.",
        IGUI_MinidoracatTesla_Card_NotPluggedHint = "Park next to a Wall Connector, Mobile Connector, or V4 Supercharger and plug in the charge cable from the charger menu.",
    }
    getText = function(k) return shortWords[k] or k end
    card.btnUnplug.label, card.btnClose.title, card.sLimit = "Unplug", "Close", "Limit"
    local function buttonsOk(c)
        local vis = {}
        for _, b in ipairs(c.buttons) do
            if b:isVisible() then
                if b.x < 0 or b.y < 0 or b.x + b.width > c.width or b.y + b.height > c.height or b.width <= 0 or b.height <= 0 then
                    return false, "button out of bounds"
                end
                vis[#vis + 1] = b
            end
        end
        for i = 1, #vis do
            for j = i + 1, #vis do
                local a, b = vis[i], vis[j]
                if a.x < b.x + b.width and b.x < a.x + a.width and a.y < b.y + b.height and b.y < a.y + a.height then
                    return false, "buttons overlap"
                end
            end
        end
        return true
    end
    SCREEN_W, SCREEN_H = 960, 504
    cmd.chg = { kind = "WallConnector", x = 0, y = 0, z = 0, kw = 11.5, target = 90, last = T.hours(), src = "grid" }
    h:layout(); h:update(); h:update(); h:update()
    local _, hy960, _, _, hv960 = MinidoracatTeslaAPI.hudRect(0)
    card.key = ""; card:read(); card:layout()
    local cx1, cy1, cw1, ch1, cv1 = MinidoracatTeslaAPI.chargeCardRect(0)
    local bOk1, bErr1 = buttonsOk(card)
    badText = 0
    card.stencilDepth = 0
    card:prerender(); card:render()
    check(hv960 and cv1 and card.slim and card.singleRow and cy1 >= 0 and cy1 + ch1 == hy960 - math.floor(8 * card.S)
        and cy1 + ch1 <= hy960 and cx1 == math.floor((960 - cw1) / 2) and bOk1 and badText == 0 and card.stencilDepth == 0,
        "960x504 Small=26 Medium=26 plugged: single-row slim fits above HUD (" .. ch1 .. " px, y=" .. cy1 .. ", hy=" .. hy960 .. ", " .. tostring(bErr1) .. ")")

    -- plugged + multi-line warning + taller Medium=34 -> detail area scrolls, controls stay usable and clear of HUD
    fMd, fLg = 34, 40
    shortWords.IGUI_MinidoracatTesla_Card_NoPowerHint = string.rep("No power reaches this charger right now. ", 6)
    cmd.chg = { kind = "WallConnector", x = 0, y = 0, z = 0, kw = 11.5, target = 90, last = T.hours(), paused = "nopower" }
    h:layout(); h:update(); h:update(); h:update()
    local _, hyWarn = MinidoracatTeslaAPI.hudRect(0)
    card.key = ""; card:read(); card:layout()
    local _, cy2, _, ch2 = MinidoracatTeslaAPI.chargeCardRect(0)
    local bOk2, bErr2 = buttonsOk(card)
    local smax = card.scrollMax
    card:onMouseWheel(1)
    local sAfterWheel = card.scroll
    card:onJoypadDirUp({ id = 0 })
    local sAfterUp = card.scroll
    card:onJoypadDirDown({ id = 0 })
    local sAfterDown = card.scroll
    card.stencilDepth = 0
    badText = 0
    card:prerender(); card:render()
    check(card.slim and card.singleRow and cy2 >= 0 and cy2 + ch2 == hyWarn - math.floor(8 * card.S) and smax > 0 and sAfterWheel > 0
        and sAfterUp < sAfterWheel and sAfterDown > sAfterUp and bOk2 and card.stencilDepth == 0 and badText == 0,
        "960x504 Medium=34 multi-line warning: scrolls detail only (scrollMax=" .. smax .. "), bottom flush above HUD (" .. cy2 .. "+" .. ch2 .. "==" .. (hyWarn - math.floor(8 * card.S)) .. ", " .. tostring(bErr2) .. ")")

    -- long button strings forcing two-row controls in 960x504: still fits above HUD with no button overlap
    shortWords.IGUI_MinidoracatTesla_Card_Stop = "Stop Charging Right Now Long Label"
    card.btnUnplug.label = "Unplug Charge Cable Long Label"
    cmd.chg = { kind = "WallConnector", x = 0, y = 0, z = 0, kw = 11.5, target = 90, last = T.hours() }
    card.key = ""; card:read(); card:layout()
    local _, cy2r, _, ch2r = MinidoracatTeslaAPI.chargeCardRect(0)
    local _, hy2r = MinidoracatTeslaAPI.hudRect(0)
    local bOk2r, bErr2r = buttonsOk(card)
    check(card.slim and not card.singleRow and cy2r >= 0 and cy2r + ch2r == hy2r - math.floor(8 * card.S) and bOk2r,
        "960x504 long buttons (2-row fallback): fits above HUD, no overlap (" .. tostring(bErr2r) .. ")")

    -- unplugged with multi-line hint in 960x504
    card.btnUnplug.label = "Unplug"
    cmd.chg = nil
    shortWords.IGUI_MinidoracatTesla_Card_NotPluggedHint = string.rep("Park next to a charger to plug in the cable. ", 5)
    h:layout(); h:update(); h:update(); h:update()
    local _, hyNone = MinidoracatTeslaAPI.hudRect(0)
    card.key = ""; card:read(); card:layout()
    local _, cy3, _, ch3 = MinidoracatTeslaAPI.chargeCardRect(0)
    local bOk3, bErr3 = buttonsOk(card)
    card.stencilDepth = 0
    card:prerender(); card:render()
    check(cy3 >= 0 and cy3 + ch3 == hyNone - math.floor(8 * card.S) and card.btnClose:isVisible() and not card.btnToggle:isVisible()
        and bOk3 and card.stencilDepth == 0,
        "960x504 unplugged multi-line hint: fits above HUD, close usable (" .. tostring(bErr3) .. ")")

    -- restore wide screen 1920x1080 Small=19 -> full wide-screen (a) layout restored
    card.btnUnplug.label, card.btnClose.title, card.sLimit = savedUnplug, savedClose, savedLimit
    getTextManager, getText, getItemName = realTM, realGT, realIN
    SCREEN_W, SCREEN_H, fontH = 1920, 1080, 19
    cmd.chg = { kind = "WallConnector", x = 0, y = 0, z = 0, kw = 11.5, target = 90, last = T.hours(), src = "grid" }
    h:layout(); h:update(); h:update(); h:update()
    card.key = ""; card:read(); card:layout()
    local _, cyW, _, chW = MinidoracatTeslaAPI.chargeCardRect(0)
    local _, hyW = MinidoracatTeslaAPI.hudRect(0)
    check(not card.slim and card.showScale and not card.singleRow and card.scrollMax == 0
        and cyW + chW == hyW - math.floor(8 * card.S) and card.btnMinus.y + card.btnMinus.height < card.btnToggle.y,
        "1920x1080 wide screen restored: original (a) layout, no scroll, bottom 8*S above HUD")
end)()
tesla.locked, cardPlayer.key, cardPlayer.getInventory, cmd.chg = false, nil, nil, nil
card.key = ""
card:read()
getItemName = realItemName
card:close()
check(select(5, MinidoracatTeslaAPI.chargeCardRect(0)) == false, "card closed: visible=false")
getSpecificPlayer = realGetSpecific

-- ---------------------------------------------------------------- radial menu
H.section("radial menu")
;(function() -- its own function: the file's main chunk is at Lua's 200 locals
-- V's main ring keeps vanilla's slices (Sleep, the ignition), the Roadster Rocket's thrusters and one "Tesla Controls"
-- slice (radial_tesla.png, its line naming the switches running now); picking it opens the Tesla switches as a ring of
-- their own with one slice back to the main ring (user 2026-12-14)
-- UIManager's next update (the menu fake above)
local function frame()
    if menu.pending then menu.inUI, menu.pending = menu.pending == "add", nil end
end
-- the ring gone, nothing pending (a test starting from a closed ring)
local function hideMenu() menu.inUI, menu.pending, menu.visible = false, nil, true end
-- a pick, mouse or controller: the ring hidden, then the slice's command, then the frame
local function pick(s)
    menu:undisplay()
    local c = s.command
    if c[1] then c[1](c[2], c[3], c[4], c[5], c[6], c[7]) end
    frame()
end
local p = H.player({ keys = { [tesla.keyId] = true } })
p.vehicle = tesla
p.getPlayerNum = function() return 0 end
function p:setJoypadIgnoreAimUntilCentered(b) self.ignoreAim = b end
tesla.running = false
local CONTROLS, ACTIVE = "IGUI_MinidoracatTesla_Radial_Controls", "IGUI_MinidoracatTesla_Radial_Active"
-- the harness's getText drops arguments; the running list ("On: %1") keeps its names
local plainText = getText
getText = function(k, ...)
    if k == ACTIVE then return k .. ": " .. tostring((...)) end
    return plainText(k, ...)
end
-- the Tesla switches by icon and title key: none of them on the main ring
local GENERAL_ICON = { "camp", "charge", "powershare", "outlet", "lightbar", "bdm", "chill", "fridge" }
local GENERAL_KEY = { "Camp", "ChargeStatus", "Powershare", "Outlet", "RoofLight", "Bdm", "Chill", "Fridge" }
local ACTIVE_IDS = { "Camp", "Powershare", "Outlet", "RoofLight", "Bdm", "Chill", "Fridge" }
local function texIs(s, name) return s.tex ~= nil and s.tex.path:find("/" .. name .. ".png", 1, true) ~= nil end
local function isGeneral(s)
    local text = s.text:gsub("\n", "")
    for _, k in ipairs(GENERAL_KEY) do if text:find("IGUI_MinidoracatTesla_Radial_" .. k, 1, true) == 1 then return true end end
    for _, icon in ipairs(GENERAL_ICON) do if s.tex and s.tex.path:find("/radial_" .. icon .. "[_%.]") then return true end end
    return false
end
local function refersTo(s, v) for i = 2, 7 do if s.command[i] == v then return true end end return false end
-- the switches the Tesla Controls slice names as running (ACTIVE_IDS order)
local function active(e)
    local text, on = e and e.text:gsub("\n", "") or "", {}
    for _, id in ipairs(ACTIVE_IDS) do if text:find(ACTIVE .. id, 1, true) then on[#on + 1] = id end end
    return table.concat(on, ",")
end
local function entryOf()
    local e, n = nil, 0
    for _, s in ipairs(menu.slices) do if texIs(s, "radial_tesla") then e, n = s, n + 1 end end
    return e, n
end
-- every main ring and Tesla ring opened below: what is wrong with one is kept here, checked once at the end
local ringFaults = {}
local function checkMain(who)
    local e, n = entryOf()
    if n > 1 then ringFaults[#ringFaults + 1] = who .. ": " .. n .. " Tesla Controls slices" end
    for _, s in ipairs(menu.slices) do
        if isGeneral(s) then ringFaults[#ringFaults + 1] = who .. ": a Tesla switch on the main ring (" .. s.text .. ")" end
    end
    return e
end
local function checkSub(who, v)
    local backs = 0
    if not menu:isReallyVisible() then ringFaults[#ringFaults + 1] = who .. ": the Tesla ring not shown" end
    for _, s in ipairs(menu.slices) do
        if texIs(s, "radial_back") then
            backs = backs + 1
        elseif texIs(s, "radial_tesla") or s.command[1] == ISVehicleMenu.onSleep or s.text == "vanilla" then
            ringFaults[#ringFaults + 1] = who .. ": a main-ring slice on the Tesla ring (" .. s.text .. ")"
        elseif s.command[1] and not refersTo(s, v) then
            ringFaults[#ringFaults + 1] = who .. ": a slice not for this car (" .. s.text .. ")"
        end
    end
    if backs ~= 1 then ringFaults[#ringFaults + 1] = who .. ": " .. backs .. " back slices" end
end
-- V pressed on a closed ring, then the frame it shows in -> the Tesla Controls slice or nil
local function openMain(pl, who)
    hideMenu()
    ISVehicleMenu.showRadialMenu(pl)
    frame()
    return checkMain(who)
end
-- the main ring, then its Tesla Controls slice picked -> that slice (the Tesla ring now in `menu`)
local function openControls(pl, who)
    local e = openMain(pl, who)
    if not e then ringFaults[#ringFaults + 1] = who .. ": no Tesla Controls slice"; return nil end
    pick(e)
    checkSub(who, pl:getVehicle())
    return e
end
-- the main ring: vanilla's slices, vanilla's Sleep with the bed quality line, one Tesla Controls slice
local entry = openMain(p, "Model Y passenger")
check(entry ~= nil and entry.command[1] ~= nil and entry.text:gsub("\n", ""):find(CONTROLS, 1, true) == 1
    and active(entry) == "" and menu.slices[1].text == "vanilla",
    "radial main ring: vanilla's slices and one Tesla Controls slice (radial_tesla.png); nothing running, nothing listed")
local sleep = menu.slices[2]
check(sleep.text == "Sleep\nTooltip_BedType" and sleep.fn == ISVehicleMenu.onSleep, "radial: vanilla Sleep slice gets the bed quality line")
pick(entry)
checkSub("Model Y passenger", tesla)
check(menu:isReallyVisible() and menu.visible and entryOf() == nil,
    "Tesla Controls picked (the ring hidden first, as vanilla does): the Tesla ring shown in its place")
-- a slice's text with its second line's breaks taken out (HUDRadial.lua line2 breaks it to the icon ring's 220 px;
-- this harness's getText returns the long keys, cut where they reach it)
local function flat(text) local head, rest = text:match("^([^\n]*)\n(.*)$"); return head and (head .. "|" .. rest:gsub("\n", "")) or text end
local camp, status
for _, s in ipairs(menu.slices) do
    local text = s.text:gsub("\n", "")
    if text:find("Radial_CampOn", 1, true) and text:find("Radial_StateOff", 1, true)
        and text:find("HUD_CampSub", 1, true) then camp = s end
    if flat(s.text) == "IGUI_MinidoracatTesla_Radial_ChargeStatus|IGUI_MinidoracatTesla_Tip_ChargeStatus" then status = s end
end
check(camp ~= nil and camp.fn ~= nil and status ~= nil, "radial: camp (enabled) and charging status, each with a what-it-does line")
-- a long second line breaks into lines inside the ring, nothing lost (E2E tesla-ctlang-1031m-ko: Korean ran over icons)
local realGetText = getText
getText = function(k, ...)
    if k == "IGUI_MinidoracatTesla_Tip_ChargeStatus" then return "Charge level, power and time to target, all in one card" end
    return realGetText(k, ...)
end
ISVehicleMenu.showRadialMenu(p) -- V on the Tesla ring
frame()
check(not menu:isReallyVisible() and #menu.slices == 0, "V on the Tesla ring closes it, nothing re-added")
openControls(p, "Model Y passenger")
getText = realGetText
local tipLines, tipOk = {}, true
for _, s in ipairs(menu.slices) do
    if s.text:find("Radial_ChargeStatus", 1, true) then
        for l in s.text:gmatch("[^\n]+") do tipLines[#tipLines + 1] = l end
    end
end
for i = 2, #tipLines do if getTextManager():MeasureStringX(UIFont.Medium, tipLines[i]) > 220 then tipOk = false end end
check(#tipLines >= 3 and tipOk and table.concat(tipLines, " ", 2) == "Charge level, power and time to target, all in one card",
    "radial: a long second line in lines of at most 220 px, words kept (" .. table.concat(tipLines, "|") .. ")")
-- balanced lines (Core.lua T.wrapText): the greedy "Powers the home in a / blackout" comes out even
check(T.wrapText("Powers the home in a blackout", 220, UIFont.Medium) == "Powers the home\nin a blackout",
    "radial: two lines come out even, not a long line and one word")
-- " · " (U+00B7, the thrusters' whyText join): the space before the dot holds, the one after breaks (8 px a byte, the
-- dot 2 bytes): room up to the dot ends the line before the word ahead of it, never a line starting with the dot
do
    local s = "aa word \194\183 next"
    local l1, rest = T.cutLine(s, 8 * 8, UIFont.Medium) -- "aa word " fits, "aa word ·" does not
    check(l1 == "aa" and rest == "word \194\183 next", "cutLine: the room ends before the dot: the line breaks before its word ("
        .. l1 .. "|" .. rest .. ")")
    l1, rest = T.cutLine(s, 10 * 8, UIFont.Medium)
    check(l1 == "aa word \194\183" and rest == "next", "cutLine: room for the dot: broken after it (" .. l1 .. "|" .. rest .. ")")
end
check(ISWorldObjectContextMenu.getBedQuality(p, nil) == "badBed", "bed: not camping -> vanilla bad bed")
T.Battery.part(tesla):getModData().camp = { by = "x" }
p.getPrimaryHandItem = function() return nil end
p.getSecondaryHandItem = function() return nil end
tesla.getSeat = function() return 0 end
tesla.getPartForSeatContainer = function() return { getItemContainer = function() return { containsTag = function() return false end } end } end
check(ISWorldObjectContextMenu.getBedQuality(p, nil) == "averageBed", "bed: camping -> average bed (wrapped getBedQuality)")
local campEntry = openControls(p, "camping")
for _, s in ipairs(menu.slices) do
    if s.text:gsub("\n", ""):find("Radial_CampOff", 1, true) then
        camp = s
    end
end
check(camp.tex.path:find("radial_camp_on.png", 1, true) and camp.text:gsub("\n", ""):find("HUD_CampSub", 1, true),
    "camping: underlined switch keeps the climate explanation")
check(active(campEntry) == "Camp", "Tesla Controls while camping: its line names Camp mode (" .. active(campEntry) .. ")")
T.Battery.part(tesla):getModData().camp = nil
ISVehicleMenu.showRadialMenu(p)
frame()
check(#menu.slices == 0 and not menu:isReallyVisible(), "radial: second press closes, nothing re-added")
tesla.running, tesla.speed = true, 30
openControls(p, "Model Y passenger, moving")
local grey
for _, s in ipairs(menu.slices) do
    if s.text:gsub("\n", ""):find("Radial_CampOn", 1, true) then grey = s end
end
check(grey ~= nil and grey.fn == nil and grey.text:gsub("\n", ""):find("Deny_MOVING", 1, true) ~= nil,
    "radial: camp greyed with the deny reason while driving")

-- key in a bag (Keys.lua bagKeyStarts): vanilla's hotwire slice, either kind, becomes Start Engine in place
local realKeys, bagKey = T.Keys, true
T.Keys = { bagKeyStarts = function(pl, v) return bagKey and pl == p and v == tesla end }
tesla.driver, tesla.running, tesla.speed = p, false, 0
function tesla:isEngineWorking() return true end
local function startSlices()
    local starts, hotwire, at = 0, false, nil
    for i, s in ipairs(menu.slices) do
        if s.command[1] == ISVehicleMenu.onStartEngine then starts, at = starts + 1, i end
        if s.command[1] == ISVehicleMenu.onHotwire or s.text == "ContextMenu_VehicleHotwireSkill" then hotwire = true end
    end
    return starts, hotwire, at
end
for _, c in ipairs({
    { name = "can hotwire", slice = { text = "ContextMenu_VehicleHotwire", fn = ISVehicleMenu.onHotwire } },
    { name = "greyed hotwire (no skill)", slice = { text = "ContextMenu_VehicleHotwireSkill" } },
    { name = "no hotwire slice" },
}) do
    hotwireSlice = c.slice
    openMain(p, "Model Y driver, key in a bag")
    local starts, hotwire, at = startSlices()
    local s = menu.slices[at or 0]
    -- added: after vanilla's own slices (its Sleep is 2nd here); where among the Tesla slices is HUDRadial's to choose
    check(starts == 1 and not hotwire and s.text == "ContextMenu_VehicleStartEngine" and s.command[2] == p
        and (s.tex or {}).path == "media/ui/vehicles/vehicle_ignitionON.png" and (c.slice and at == 2 or not c.slice and at > 2),
        "radial, key in a bag, " .. c.name .. ": one Start Engine " .. (c.slice and "in that slot" or "added") .. ", no hotwiring")
end
bagKey, hotwireSlice = false, { text = "ContextMenu_VehicleHotwire", fn = ISVehicleMenu.onHotwire }
openMain(p, "Model Y driver, no key")
local starts, hotwire = startSlices()
check(starts == 0 and hotwire and menu.slices[2].command[1] == ISVehicleMenu.onHotwire and entryOf() ~= nil,
    "radial, no key: vanilla hotwiring stays, no Start Engine; Tesla Controls beside it")
T.Keys, hotwireSlice, tesla.driver, tesla.isEngineWorking = realKeys, nil, nil, nil
hideMenu()

-- Bioweapon Defense Mode (Specs hepa: anyone inside) and Chill (the driver). The official French name stands in for the
-- long ones (fr_fr owner's manual): the title breaks inside the ring like the second line
local FR_ON, FR_OFF = "Activer le mode de défense contre les armes biologiques", "Désactiver le mode de défense contre les armes biologiques"
local textOf = getText
getText = function(k, ...)
    if k == "IGUI_MinidoracatTesla_Radial_BdmOn" then return FR_ON end
    if k == "IGUI_MinidoracatTesla_Radial_BdmOff" then return FR_OFF end
    return textOf(k, ...)
end
local function sliceOf(key)
    local sep = key:find(" ", 1, true) and " " or ""
    for _, s in ipairs(menu.slices) do if s.text:gsub("\n", sep):find(key, 1, true) == 1 then return s end end
end
-- every line inside the ring's 220 px but the harness's untranslated tip key (no space to break at)
local function fits(s, nLines)
    local n = 0
    for l in s.text:gmatch("[^\n]+") do
        n = n + 1
        if not l:find("IGUI_", 1, true) and getTextManager():MeasureStringX(UIFont.Medium, l) > 220 then return false end
    end
    return n >= nLines
end
tesla.driver, tesla.isEngineWorking = nil, nil
openControls(p, "Model Y passenger")
local bdmSlice = sliceOf(FR_ON)
check(bdmSlice and bdmSlice.text:gsub("\n", " "):find(FR_ON .. " ", 1, true) == 1 and bdmSlice.text:gsub("\n", ""):find("IGUI_MinidoracatTesla_Tip_Bdm", 1, true) and fits(bdmSlice, 3)
    and bdmSlice.tex.path:find("radial_bdm.png", 1, true) and sliceOf("IGUI_MinidoracatTesla_Radial_Chill") == nil,
    "radial, Model Y passenger: Bioweapon Defense Mode, its long title in lines inside the ring, its line; no Chill (driver only)")
local sent0 = #H.clientSent
pick(bdmSlice)
check(#H.clientSent == sent0 + 1 and H.clientSent[#H.clientSent].command == "bdm"
    and H.clientSent[#H.clientSent].args.vid == tesla:getId(), "radial: the slice sends bdm { vid }")
hideMenu()
tesla.driver, tesla.isEngineWorking = p, function() return false end -- no Start Engine slice in the way
T.Battery.part(tesla):getModData().bdm = true
local bdmEntry = openControls(p, "Model Y driver, BDM on")
local chillSlice = sliceOf("IGUI_MinidoracatTesla_Radial_ChillOn")
local offSlice = sliceOf(FR_OFF)
check(offSlice and fits(offSlice, 3) and offSlice.tex.path:find("radial_bdm_on.png", 1, true)
    and offSlice.text:gsub("\n", ""):find("Radial_StateOn", 1, true) and offSlice.text:gsub("\n", ""):find("Tip_Bdm", 1, true)
    and chillSlice and chillSlice.text:gsub("\n", ""):find("Radial_StateOff", 1, true)
    and chillSlice.text:gsub("\n", ""):find("Tip_Chill", 1, true),
    "radial: BDM active, Chill inactive; both explain the effect and show the next action")
check(active(bdmEntry) == "Bdm", "Tesla Controls, BDM on and Chill off: its line names BDM only (" .. active(bdmEntry) .. ")")
getText = textOf
pick(chillSlice)
check(H.clientSent[#H.clientSent].command == "chill" and H.clientSent[#H.clientSent].args.vid == tesla:getId(),
    "radial: the Chill slice sends chill { vid }")
hideMenu()
T.Battery.part(tesla):getModData().bdm = nil
local m3car = car({ script = "Base.MinidoracatTesla_Model3", kwh = 30 })
local p3 = H.player({ keys = { [m3car.keyId] = true } })
p3.vehicle, p3.getPlayerNum, m3car.driver = m3car, function() return 0 end, p3
m3car.isEngineWorking = function() return false end
openControls(p3, "Model 3 driver")
check(sliceOf("IGUI_MinidoracatTesla_Radial_Bdm") == nil and sliceOf("IGUI_MinidoracatTesla_Radial_ChillOn") ~= nil,
    "radial, Model 3 (no HEPA in its manuals): no Bioweapon Defense Mode slice; Chill for its driver")
hideMenu()

;(function()
    local truck = car({ script = "Base.MinidoracatTesla_Cybertruck", kwh = 80 })
    local md = T.Battery.part(truck):getModData()
    local oldTruck, oldFridge, may, ps, out = T.Truck, T.Fridge, T.mayUseCable, T.psStopWhy, T.outletWhy
    local lit, denied, stopped, fridge = false, false, false, {}
    truck.driver, truck.isEngineWorking, truck.parts.RoofLight = p, function() return false end, {}
    T.Truck = { roofLightOn = function() return lit end }
    T.mayUseCable = function() return not denied, "MOVING" end
    T.psStopWhy = function() return stopped and "spot" or nil end
    T.outletWhy = function() return stopped and "Gate" or nil end
    T.Fridge = { part = function() return { getModData = function() return fridge end } end, canSet = T.mayUseCable }
    local function toggle(id, icon, state, tip, action)
        local s = sliceOf("IGUI_MinidoracatTesla_Radial_" .. id)
        local txt = s and s.text:gsub("\n", "") or ""
        check(s and s.tex.path:find("radial_" .. icon .. ".png", 1, true) and (s.fn ~= nil) == action
            and (not state or txt:find("Radial_State" .. state, 1, true)) and (not tip or txt:find(tip, 1, true)),
            "radial: " .. id .. " shows " .. (state or tip) .. " with " .. icon)
        return s
    end
    local function show() return openControls(p, "Cybertruck driver") end
    local function fridgeAction(id, icon, state, mode)
        local s = toggle(id, icon, state, nil, true)
        pick(s)
        local req = H.clientSent[#H.clientSent]
        check(req.command == "fridge" and req.args.mode == mode, "radial: fridge requests " .. tostring(mode))
    end
    p.vehicle = truck
    local e = show()
    check(active(e) == "", "Tesla Controls, Cybertruck, all off: nothing listed (" .. active(e) .. ")")
    toggle("PowershareOn", "powershare", "Off", "HUD_PowershareSub", true)
    toggle("OutletOn", "outlet", "Off", "HUD_OutletSub", true)
    toggle("RoofLightOn", "lightbar", "Off", "Tip_RoofLight", true)
    fridgeAction("FridgeCool", "fridge", "Off", "cool")
    lit, md.chill, md.ps, md.outlet, fridge.fridge = true, true, { on = true }, true, { mode = "cool" }
    e = show()
    check(active(e) == "Powershare,Outlet,RoofLight,Chill,Fridge",
        "Tesla Controls, Cybertruck, all on: its line names each running switch (" .. active(e) .. ")")
    toggle("ChillOff", "chill_on", "On", "Tip_Chill", true)
    toggle("RoofLightOff", "lightbar_on", "On", "Tip_RoofLight", true)
    toggle("PowershareOff", "powershare_on", "On", "HUD_PowershareSub", true)
    toggle("OutletOff", "outlet_on", "On", "HUD_OutletSub", true)
    fridgeAction("FridgeFreeze", "fridge_on", "Cool", "freeze")
    stopped, fridge.fridge.mode = true, "freeze"
    e = show()
    check(active(e) == "RoofLight,Chill,Fridge",
        "Tesla Controls: Powershare and the outlet on but giving nothing are not listed (" .. active(e) .. ")")
    toggle("PowershareOff", "powershare", nil, "PsStoppedSpot", true)
    toggle("OutletOff", "outlet", nil, "OutletWhy_Gate", true)
    fridgeAction("FridgeOff", "fridge_on", "Freeze", false)
    denied = true
    show()
    toggle("PowershareOff", "powershare_off", nil, "Deny_MOVING", false)
    toggle("OutletOff", "outlet_off", nil, "Deny_MOVING", false)
    toggle("FridgeOff", "fridge_off", "Freeze", "Deny_MOVING", false)
    T.Truck, T.Fridge, T.mayUseCable, T.psStopWhy, T.outletWhy = oldTruck, oldFridge, may, ps, out
    p.vehicle = tesla
end)()
hideMenu()

-- back from the Tesla ring: picked like any slice, its removal still waiting for UIManager's update, so vanilla's toggle
-- must not take the ring as shown and close it; the main ring comes back, its Tesla Controls slice opens the Tesla ring
-- again
do
    tesla.driver, tesla.isEngineWorking = p, function() return false end
    openControls(p, "Model Y driver")
    local back
    for _, s in ipairs(menu.slices) do if texIs(s, "radial_back") then back = s end end
    if back then pick(back) end
    local e = checkMain("Model Y driver, back")
    local sleepOn = false
    for _, s in ipairs(menu.slices) do if s.command[1] == ISVehicleMenu.onSleep then sleepOn = true end end
    check(back ~= nil and back.command[1] ~= nil and menu:isReallyVisible() and menu.visible and e ~= nil and sleepOn
        and menu.slices[1].text == "vanilla",
        "back (radial_back.png): the main ring again (vanilla's, Sleep, Tesla Controls), shown, not toggled shut")
    if e then pick(e) end
    checkSub("Model Y driver, again", tesla)
    check(e ~= nil and menu:isReallyVisible() and sliceOf("IGUI_MinidoracatTesla_Radial_ChillOn") ~= nil,
        "back, then Tesla Controls again: the Tesla ring again, the driver's Chill on it")
    hideMenu()
end
-- a controller: the Tesla ring takes its focus as vanilla's own ring does (ISVehicleMenu.lua:237-241)
do
    JoypadState.players[1] = { id = 0 }
    local e = openMain(p, "Model Y driver, controller")
    menu.hideWhenButtonReleased, menu.focusTo, p.ignoreAim = nil, nil, nil -- vanilla's, for the main ring
    if e then pick(e) end
    check(e ~= nil and menu:isReallyVisible() and menu.hideWhenButtonReleased ~= nil and menu.focusTo == menu and p.ignoreAim == true,
        "a controller: the Tesla ring hides on release, holds its focus, aim ignored until centred")
    JoypadState.players[1] = nil
    hideMenu()
end
-- a Tesla Controls slice picked after its player left that car, or sat in another: never that car's ring
do
    local e = openMain(p, "Model Y driver")
    local sent = #H.clientSent
    local function shownFor(v)
        if not menu:isReallyVisible() then return false end
        for _, s in ipairs(menu.slices) do if refersTo(s, v) then return true end end
        return false
    end
    p.vehicle = nil
    if e then pick(e) end
    check(e ~= nil and not shownFor(tesla) and #H.clientSent == sent, "out of the car, then Tesla Controls: no ring for that car, nothing sent")
    p.vehicle = tesla
    e = openMain(p, "Model Y driver")
    p.vehicle = m3car
    if e then pick(e) end
    check(e ~= nil and not shownFor(tesla) and #H.clientSent == sent, "in another car, then the first car's Tesla Controls: not the first car's ring")
    p.vehicle = tesla
    hideMenu()
end
-- a vanilla car: vanilla's ring only
do
    local van = car({ script = "Base.CarNormal" })
    local pv = H.player({})
    pv.vehicle, pv.getPlayerNum = van, function() return 0 end
    openMain(pv, "vanilla car")
    check(#menu.slices == 2 and menu.slices[1].text == "vanilla" and menu.slices[2].text == "Sleep" and entryOf() == nil,
        "a vanilla car: vanilla's ring, no Tesla Controls, Sleep without the bed line")
    hideMenu()
end
-- Roadster Rocket: the thrusters keep their own main-ring slice (client Thruster.lua H.radialSlice, its own text and
-- ring in test_thruster; only the shared Thruster.lua loads here, so a stand-in adds it), not in Tesla Controls
do
    local realThr = T.Thruster.radialSlice
    T.Thruster.radialSlice = function(m, pl, v)
        if v:isDriver(pl) then m:addSlice("Thrusters", getTexture("media/textures/MinidoracatTesla/HUD/radial_thrust.png"), function() end, pl, v) end
    end
    local rr = car({ script = "Base.MinidoracatTesla_Roadster2", kwh = 50 })
    local pr = H.player({ keys = { [rr.keyId] = true } })
    pr.vehicle, pr.getPlayerNum, rr.driver, rr.isEngineWorking = rr, function() return 0 end, pr, function() return false end
    local function thrusters()
        local n = 0
        for _, s in ipairs(menu.slices) do if s.tex and s.tex.path:find("/radial_thrust", 1, true) then n = n + 1 end end
        return n
    end
    local e = openMain(pr, "Roadster Rocket driver")
    local onMain = thrusters()
    if e then pick(e) end
    checkSub("Roadster Rocket driver", rr)
    check(onMain == 1 and e ~= nil and thrusters() == 0,
        "Roadster Rocket driver: Thrusters stays one slice of its own on the main ring, none in Tesla Controls")
    T.Thruster.radialSlice = realThr
    hideMenu()
end
check(#ringFaults == 0, "every ring above: one Tesla Controls slice and no Tesla switch on the main ring; on the Tesla ring "
    .. "one back and only that car's slices" .. (#ringFaults > 0 and (" (" .. table.concat(ringFaults, "; ") .. ")") or ""))
tesla.driver, tesla.isEngineWorking = nil, nil
getText = plainText
end)()

-- the HUD's Chill badge: shown while md.chill, its text drawn in prerender
dash:setVehicle(tesla)
T.Battery.part(tesla):getModData().chill = true
h:update(); h:update(); h:update()
lastText = nil
h:prerender()
check(h.st.chill == true and h.chillX ~= nil and h.chillText == "IGUI_MinidoracatTesla_HUD_Chill" and lastText == h.chillText,
    "HUD: Chill on -> badge beside km/h, its text drawn")
T.Battery.part(tesla):getModData().chill = nil
h:update(); h:update(); h:update()
check(h.st.chill == false and h.chillX == nil, "HUD: Chill off -> no badge")
dash:setVehicle(nil)
H.side(false, true)
