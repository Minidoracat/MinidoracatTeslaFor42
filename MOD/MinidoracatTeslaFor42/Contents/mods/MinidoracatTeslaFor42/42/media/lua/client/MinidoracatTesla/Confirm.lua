-- Shared localized Yes/No confirmation dialog (F5 phone unpair, F6 drive unit salvage).
-- Defaults safely to NO on joypad and keyboard (ESC/Return), centers inside the player's split-screen viewport, and
-- restores the joypad focus chain cleanly without forcing game speed to 1 (ISModalDialog.lua:42-56,130-140;
-- UIElement.java:2157-2221; JoyPadSetup.lua:546-569).
require "MinidoracatTesla/Core"
require "ISUI/ISModalDialog"

local T = MinidoracatTesla
local C = {}
T.Confirm = C

local dialogs = {}

local function wrap(text, maxW)
    local s, out, i = tostring(text):gsub("\\n", "\n"), {}, 1
    while true do
        local j = s:find("\n", i, true)
        local line = j and s:sub(i, j - 1) or s:sub(i)
        out[#out + 1] = line == "" and "" or T.wrapText(line, maxW, UIFont.Small)
        if not j then break end
        i = j + 1
    end
    return table.concat(out, "\n")
end

local function focus(dlg, idx)
    dlg.joypadIndex = idx
    if dlg.yes then dlg.yes:setJoypadFocused(idx == 1) end
    if dlg.no then dlg.no:setJoypadFocused(idx == 2) end
end

function C.open(pn, text, onYes)
    pn = pn or 0
    if dialogs[pn] then dialogs[pn]:destroy() end
    local sx = getPlayerScreenLeft and getPlayerScreenLeft(pn) or 0
    local sy = getPlayerScreenTop and getPlayerScreenTop(pn) or 0
    local sw = getPlayerScreenWidth and getPlayerScreenWidth(pn) or 800
    local sh = getPlayerScreenHeight and getPlayerScreenHeight(pn) or 600
    local wrapped = wrap(text, math.max(220, math.min(340, sw - 40)))
    local w, h = ISModalDialog.CalcSize(math.min(360, math.max(240, sw - 20)), 0, wrapped)
    h = h + math.max(0, getTextManager():getFontHeight(UIFont.Small) + 6 - 25)
    local jd = JoypadState and JoypadState.players and JoypadState.players[pn + 1] or nil
    local savedFocus, savedPrev, savedPrevPrev
    if jd then savedFocus, savedPrev, savedPrevPrev = jd.focus, jd.prevfocus, jd.prevprevfocus end

    local dialog = ISModalDialog:new(1, 1, w, h, wrapped, true, nil, nil, pn, nil, nil)
    dialog.removeIfJoypadDeactivated = true
    dialog:initialise()
    dialog.yes:enableCancelColor()
    dialog.no:enableAcceptColor()
    dialog.yes:setWidthToTitle(100, false)
    dialog.no:setWidthToTitle(100, jd ~= nil)
    local yesW, noW = dialog.yes:getWidth(), dialog.no:getWidth()
    if yesW + noW + 32 > dialog:getWidth() then dialog:setWidth(yesW + noW + 32) end
    local dw, dh = dialog:getWidth(), dialog:getHeight()
    dialog.yes:setX(math.floor((dw - 10) / 2 - yesW))
    dialog.no:setX(math.floor((dw + 10) / 2))
    local x = math.max(sx, math.min(sx + sw - dw, math.floor(sx + (sw - dw) / 2)))
    local y = math.max(sy, math.min(sy + sh - dh, math.floor(sy + (sh - dh) / 2)))
    dialog:setX(x)
    dialog:setY(y)
    dialog.joypadIndexY, dialog.joypadIndex = 1, 2
    dialog.joypadButtons = { dialog.yes, dialog.no }
    dialog.joypadButtonsY = { dialog.joypadButtons }

    function dialog:destroy()
        if self.mtDestroyed then return end
        self.mtDestroyed = true
        if dialogs[pn] == self then dialogs[pn] = nil end
        self:setVisible(false)
        self:removeFromUIManager()
        local curJd = JoypadState and JoypadState.players and JoypadState.players[pn + 1] or nil
        if not curJd then return end
        if curJd.focus == self then
            local target = savedFocus
            if target and target.getIsVisible and not target:getIsVisible() then target = nil end
            curJd.focus = target
            curJd.prevfocus = target and savedPrev or nil
            curJd.prevprevfocus = target and savedPrevPrev or nil
        else
            if curJd.prevfocus == self then curJd.prevfocus, curJd.prevprevfocus = curJd.prevprevfocus, nil end
            if curJd.prevprevfocus == self then curJd.prevprevfocus = nil end
        end
    end
    function dialog:onClick(button)
        if self.mtDestroyed then return end
        self:destroy()
        if button and button.internal == "YES" then onYes() end
    end
    dialog.yes.onclick, dialog.no.onclick = dialog.onClick, dialog.onClick
    function dialog:onGainJoypadFocus(joypadData)
        ISPanelJoypad.onGainJoypadFocus(self, joypadData)
        self:clearISButtons()
        self:setISButtonForB(self.no)
        self.joypadIndexY = 1
        self.joypadButtons = { self.yes, self.no }
        self.joypadButtonsY = { self.joypadButtons }
        focus(self, 2)
    end
    function dialog:onLoseJoypadFocus(joypadData)
        ISPanelJoypad.onLoseJoypadFocus(self, joypadData)
        self:clearISButtons()
        if self.yes then self.yes:setJoypadFocused(false) end
        if self.no then self.no:setJoypadFocused(false) end
    end
    function dialog:onJoypadDirLeft() focus(self, 1) end
    function dialog:onJoypadDirRight() focus(self, 2) end
    function dialog:onJoypadDirUp() end
    function dialog:onJoypadDirDown() end
    function dialog:onJoypadDown(button)
        if not self:getIsVisible() then return end
        if button == Joypad.BButton then self.no:forceClick()
        elseif button == Joypad.AButton then (self.joypadIndex == 1 and self.yes or self.no):forceClick() end
    end
    if pn == 0 then
        dialog:setWantKeyEvents(true)
        function dialog:isKeyConsumed(key)
            return Keyboard ~= nil and (key == Keyboard.KEY_ESCAPE or key == Keyboard.KEY_RETURN or key == Keyboard.KEY_NUMPADENTER)
        end
        function dialog:onKeyRelease(key)
            if self:getIsVisible() and self:isKeyConsumed(key) then self:onClick(self.no) end
        end
    end

    dialogs[pn] = dialog
    dialog:addToUIManager()
    if jd and setJoypadFocus then setJoypadFocus(pn, dialog) end
    return dialog
end
