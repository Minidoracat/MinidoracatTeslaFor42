-- Tesla app on the phone key (design: plan-phone-app-1027, user answers 2026-10-27; looks after the real Tesla app,
-- decisions.md "手機 App 第一版", mock temp/app-style/restyle.html). Open from the phone key's right-click menu
-- (KeysUI.lua) or the optional OpenApp key. While open it polls every POLL_MS. The server (Remote.lua) answers
-- holders of that phone key only and checks every command again. Players without the app open cost nothing.
-- The car is named by keyId (self.key) in every request.
-- One phone key, several cars (decisions.md "手機 App 第二版"): the car name on the home page opens the car list
-- ("cars" page): every car the phone keys on the player are paired with, then the Teslas VehicleManager lists for this
-- player that no phone here is paired with (MinidoracatTesla.VMLink.cars: last position only; remote buttons dimmed,
-- pressing one says how to add the car). Only the selected car is polled; the list's grey lines come from App.seen,
-- refreshed when the list opens (one appStatusAll per App.BATCH cars, one a LIST_MS).
-- Pages: "home" (name, battery, the car in its paint, four quick icons, three on a car without a front trunk
-- (T.hasFrunk), a list into the sub pages), "controls" (flash, horn, frunk, liftgate and the car's own cells, GRID_NEED;
-- no frunk cell without a front trunk), "location" (arrow, distance, "Show on map", "Navigate to car"
-- with the MiniMap's setNavTarget), "summon", "pick", "security" (Sentry Mode, alerts), "charging", "cars",
-- "powershare" (Cybertruck, plan 4: Powershare, its discharge limit 5-90 %, the bed outlet).
-- "summon" (only with AutoDrive's summon API, App.summonApi; design temp/plan-summon-1027): AutoDrive drives the empty
-- car to the player ("come"), to a point picked on the "pick" page's map ("target"), or straight ahead / back
-- ("dumb"). One tap starts, another stops; the server (Remote.lua ACT.summon) and AutoDrive check everything again.
-- "Show on map" opens the world map on the car and draws a marker after vanilla's map: never saved, gone when the map
-- closes (the app comes back on the location page). While the MiniMap draws that car there itself, its marker
-- (MiniMapBridge.lua) is the marker.
-- Drawing: the dashboard atlas (2x; HUD.spr / HUD.rrect), S scale, HUD.drawTip. Buttons are bare hit areas; the app
-- draws everything. Joypad: the D-pad moves along the page's rows (NAV), A presses, B goes back (home: closes).
-- A page taller than this player's screen scrolls below its header (mouse wheel; joypad focus scrolls itself in).
require "ISUI/ISUIElement"
require "ISUI/ISPanelJoypad"
require "ISUI/ISButton"
require "ISUI/Maps/ISWorldMap"
require "ISUI/Maps/ISMapDefinitions"
require "MinidoracatTesla/Core"
require "MinidoracatTesla/Keys"
require "MinidoracatTesla/Chargers"
require "MinidoracatTesla/HUD"
require "MinidoracatTesla/Units"

local T = MinidoracatTesla
local U = T.Units
local K = T.Keys
local HUD = T.HUD
local App = ISPanelJoypad:derive("MinidoracatTeslaPhoneApp")
T.PhoneApp = App
T.ClientCommands = T.ClientCommands or {}
App.POLL_MS = 2000
App.TOAST_MS = 4000
App.stats = { polls = 0, states = 0, sent = 0, batches = 0 }
local apps = {} -- [playerNum]

local W, PAD = 340, 16
App.NAV_API = 12 -- MinidoracatMiniMapAPI.navApiVersion with setNavTarget (MiniMap docs/addon-api.md)
App.SUMMON_API = 1 -- MinidoracatAutoDriveAPI.summonApiVersion: summon with its three modes
App.SUMMON_MS = 500 -- the summon view (AutoDrive's canSummon / summonState) is read this often, and after each change
local ZOOM_STEP, ZOOM_MIN, ZOOM_MAX = 0.75, -1.5, 3.0
-- the summon map's real zoom limits: PickMap's setMaxZoom(21), and WorldMapRenderer.setZoom clamps below at
-- getBaseZoom (12 or more, WorldMapRenderer.java:412-429)
local MAP_ZMIN, MAP_ZMAX = 12, 21
local EARTH_M = 40075016.68557849 -- a map at zoom z is EARTH_M / 2^z squares tall (MapProjection, getWorldScale)
local LOG2 = math.log(2)
-- the ready / pick map's zoom before the player's delta: the summon range (16 squares at least) and 15 % around it
-- fill the map's height
local function rangeZoom(R) return math.log(EARTH_M / (2.3 * math.max(16, R or 0))) / LOG2 end
-- the client's last view of each car, by keyId: what the car list's grey lines and the MiniMap marker show.
-- ponytail: one table for all split-screen players (only player 0 gets MiniMap markers); key it by playerNum if
-- split-screen phone keys ever matter.
App.seen, App.seenRev = {}, 0
local P = "IGUI_MinidoracatTesla_App_"
local TIP = "IGUI_MinidoracatTesla_Tip_App"
local DIRS = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
local function rgb(hex)
    return { tonumber(hex:sub(2, 3), 16) / 255, tonumber(hex:sub(4, 5), 16) / 255, tonumber(hex:sub(6, 7), 16) / 255 }
end
-- Official Tesla mobile app charcoal palette (official/DESIGN.md): flat surfaces, restrained blue, charging green.
local C = {
    bg = rgb("#161718"), card = rgb("#1B1C1D"), elev = rgb("#222324"),
    line = rgb("#2D2D2D"), border = rgb("#3C3C3C"), weak = rgb("#505152"),
    text = rgb("#F3F3F3"), text2 = rgb("#989999"), text3 = rgb("#8A8B8B"),
    blue = rgb("#3268FE"), accent = rgb("#4371F4"), mapRing = rgb("#668AEC"),
    ok = HUD.C.ok, warn = HUD.C.warn, white = HUD.C.white, pin = rgb("#FF3131"),
}

-- hit areas: id -> { page, server action }; the list rows open the page of their own name. The car list's rows are
-- made on demand (App:pickButton, ids pick1, pick2, ...).
local BTN = {
    close = { "home" }, cars = { "home" }, lock = { "home", "lock" }, qcharge = { "home", "charge" },
    qfrunk = { "home", "frunk" }, qtrunk = { "home", "trunk" }, controls = { "home" }, location = { "home" },
    security = { "home" }, charging = { "home" }, summon = { "home" },
    back = {}, flash = { "controls", "flash" }, horn = { "controls", "horn" }, chirp = { "controls", "chirp" }, frunk = { "controls", "frunk" },
    trunk = { "controls", "trunk" }, tonneau = { "controls", "tonneau" }, falcon = { "controls", "falcon" },
    butterfly = { "controls", "butterfly" }, softtop = { "controls", "softtop" }, wing = { "controls", "wing" },
    kickflip = { "controls", "kickflip" }, backflip = { "controls", "backflip" },
    map = { "location" }, navcar = { "location" },
    sentry = { "security", "sentry" },
    charge = { "charging", "charge" },
    -- Cybertruck (plan 4): the Powershare cell opens its page; Powershare, its discharge limit and the bed outlet
    powershare = { "controls" }, psToggle = { "powershare", "powershare" }, floorDown = { "powershare", "psFloor" },
    floorUp = { "powershare", "psFloor" }, outlet = { "powershare", "outlet" },
    come = { "summon" }, pick = { "summon" }, fwd = { "summon" }, rev = { "summon" }, again = { "summon" },
    finish = { "summon" }, cancel = { "pick" }, go = { "pick" }, zoomIn = { "map" }, zoomOut = { "map" },
}
local BTN_ORDER = { "close", "cars", "lock", "qcharge", "qfrunk", "qtrunk", "controls", "location", "summon", "security",
    "charging", "back", "flash", "horn", "chirp", "frunk", "trunk", "tonneau", "falcon", "butterfly", "softtop", "wing", "map", "navcar", "sentry",
    "charge", "come", "pick", "fwd", "rev", "again", "finish", "cancel", "go", "zoomIn", "zoomOut", "powershare", "psToggle", "floorDown",
    "floorUp", "outlet", "kickflip", "backflip" }
-- the joypad's rows per page, top to bottom (buttons not shown are skipped); "cars" and "controls" are built (layout)
local NAV = {
    home = { { "cars", "close" }, { "lock", "qcharge", "qfrunk", "qtrunk" }, { "controls" }, { "location" }, { "summon" },
        { "security" }, { "charging" } },
    controls = { { "back", "close" } }, -- built per car by layoutControls
    location = { { "back" }, { "map" }, { "navcar" } },
    security = { { "back" }, { "sentry" } },
    charging = { { "back" }, { "charge" } },
    cars = { { "back" } },
    summon = { { "back", "zoomIn", "zoomOut", "close" }, { "come" }, { "pick" }, { "fwd", "rev" }, { "again" }, { "finish" } },
    pick = { { "back", "zoomIn", "zoomOut" }, { "spot" }, { "cancel", "go" } }, -- spot: the map (D-pad moves the pin)
    powershare = { { "back" }, { "floorDown", "floorUp" }, { "psToggle" }, { "outlet" } },
}
-- the server actions: dimmed but pressable for a car this phone is not paired with (they say how to add it)
local REMOTE = { "lock", "qcharge", "qfrunk", "qtrunk", "flash", "horn", "chirp", "frunk", "trunk", "tonneau", "falcon", "butterfly", "softtop", "wing",
    "sentry", "charge", "psToggle", "floorDown", "floorUp", "outlet", "kickflip", "backflip" }
local QUICK = { "lock", "qcharge", "qfrunk", "qtrunk" }
-- a car without a front trunk (Core.lua T.hasFrunk) has no qfrunk, one without a rear trunk (T.hasTrunk) no qtrunk
local LIST = { "controls", "location", "summon", "security", "charging" }
local LIST_ICON = { controls = "i_carfront", location = "i_nav", summon = "i_wheel", security = "i_shield", charging = "i_bolt" }
local TITLE = { controls = "Controls", location = "Location", security = "Security", charging = "ChargingTitle", cars = "Cars",
    summon = "Summon", pick = "SummonPick", powershare = "Powershare" }
-- the summon pages' buttons (blue main, white stop, bordered secondary) and the summon each starts
local SUM_BTNS = { "come", "pick", "fwd", "rev", "again", "finish", "cancel", "go" }
local SUM_ID = { come = "come", target = "pick" } -- a running summon's button (dumb: fwd / rev by dir)
-- car-specific extra controls shown below flash/horn on the controls page (when Specs has their field)
local EXTRA_GRID = { "tonneau", "falcon", "butterfly", "softtop", "wing", "powershare", "kickflip", "backflip" }
-- a control cell only for cars whose Specs entry (Core.lua T.Specs) has this field (read: self.extraCells).
-- The frunk cell: not on a car without a front trunk (T.hasFrunk)
local GRID_NEED = { tonneau = "tonneau", falcon = "falcon", butterfly = "butterfly", softtop = "softTop", wing = "wing",
    powershare = "powershare", kickflip = "thruster", backflip = "thruster" }
local GRID_ICON = { flash = "i_headlight", horn = "i_horn", chirp = "i_chirp", frunk = "i_frunk", trunk = "i_trunk", tonneau = "i_tonneau",
    falcon = "i_falcon", butterfly = "i_butterfly", softtop = "i_softtop", wing = "i_wing", powershare = "i_powershare" }
-- the thruster shows (Thruster.lua H.APP) draw the radial ring's icons (build_atlas.py radial_icons), tinted: no i_*
-- icons of their own in the app's set
local GRID_TEX = { kickflip = "radial_thrust_kickflip", backflip = "radial_thrust_backflip" }
-- the tonneau, the Model X's falcon wing doors (both at once, Remote.lua ACT.falcon), the Cybercab's doors (both,
-- ACT.butterfly), the Roadster's soft top and the Roadster Rocket's wing have no quick button on the home page
local LIDS = { "frunk", "trunk", "tonneau", "falcon", "butterfly", "softtop", "wing" }
local HEAD = { "close", "back" } -- header buttons (never scroll on non-map pages)
local MAP_FLOAT = { "back", "close", "zoomIn", "zoomOut" } -- floating buttons over the summon/pick map
local MAIN = { "map", "charge" } -- the blue main actions

local function txt(key, ...) return getText(P .. key, ...) end
-- T.denyText with NO_LINK's Bluetooth range in this player's unit (NO_LINK is only ever shown in this app). Optional v
-- (`...`): the car loaded here, for the thrusters' reasons said as the ring says them (client Thruster.lua H.whyText)
local function denyText(why, ...)
    if why == "NO_LINK" and U.imperial() then
        return getText("IGUI_MinidoracatTesla_Deny_NO_LINK_Ft", tostring(U.feet(T.Keys.btRange())))
    end
    local v = ...
    return v and T.Thruster.whyText(v, why) or T.denyText(why)
end

-- the longest head of `s` that fits `maxW` in `font`, with "..." when cut. Kahlua strings index UTF-16 units, so sub
-- never splits a CJK character in game.
local function fitText(s, maxW, ...)
    local font = ...
    font = font or UIFont.Small
    local tm = getTextManager()
    if tm:MeasureStringX(font, s) <= maxW then return s end
    local n = #s
    while n > 1 and tm:MeasureStringX(font, s:sub(1, n) .. "...") > maxW do n = n - 1 end
    return s:sub(1, n) .. "..."
end
-- `s` in up to n lines of `maxW` (breaks: Core.lua T.cutLine), the last one ending in "..." if still too long. Returns
-- the lines (layout time only, never per frame).
local function wrapN(s, maxW, n)
    local tm, lines = getTextManager(), {}
    while #lines < n - 1 and tm:MeasureStringX(UIFont.Small, s) > maxW do
        local line, rest = T.cutLine(s, maxW, UIFont.Small)
        lines[#lines + 1] = line
        s = rest
    end
    lines[#lines + 1] = fitText(s, maxW)
    return lines
end
-- a toast's text in up to two lines
local function wrap2(s, maxW)
    local l = wrapN(s, maxW, 2)
    return l[1], l[2]
end

-- the car picture in its paint: scripts/blender/skf/convert.py appcar (480x240, references/models.md), file
-- <spec.appCar><paint name>.png (the Model 3 shares six paint names with the Model Y, so its files carry the model)
local carTex = {}
local function carTexture(file)
    local t = carTex[file]
    if not t then
        t = getTexture("media/textures/MinidoracatTesla/HUD/" .. file .. ".png")
        carTex[file] = t
    end
    return t
end
-- colors[skin + 1] of the car's spec (Core.lua: entry i = script skin i-1), the spec and its script; no skin yet (a
-- record from before the field) or an unknown index: the first paint. script (the server record's full type) wins over
-- car: a livery (Livery.lua) has its own paints, while car is the model it names (carModelName). A car that is not a
-- Tesla script (nil, a removed model): nil, never another car's paint.
function App.paint(car, skin, script)
    local spec = script and T.Specs[script]
    if not spec then
        script = car and "Base." .. car
        spec = script and T.Specs[script]
    end
    if not spec then return nil end
    local colors = spec.colors
    return (type(skin) == "number" and colors[skin + 1]) or colors[1], spec, script
end
-- the official paint names stay as Tesla writes them ("Stealth Grey"), in every language; a livery's name is its
-- author's, shown as written
local function paintLabel(paint, spec) return spec.livery and paint.name or (paint.name:gsub("(%l)(%u)", "%1 %2")) end
-- "Model Y · Pearl White": the car model (the phone key's mirror, else the app's last view) and, once the app has
-- seen the car, its paint. KeysUI's "Remove from phone" entries use it too. The model, not the vehicle name ("Tesla
-- Cybertruck · Satin Iridescent Purple" ran past the car list's row even in English)
function App.carLabel(keyId, car)
    local st = keyId and App.seen[keyId]
    car = car or (st and st.car)
    local paint, spec = App.paint(car, st and st.skin, st and st.script)
    -- Specs label where the split would be wrong (ModelYL -> "Model Y L", not "Model YL"), else ModelY -> Model Y
    local name = spec and (spec.label or spec.model:gsub("(%l)([%u%d])", "%1 %2")) or txt("Title")
    if not (paint and st and st.skin) then return name end
    return name .. getText("IGUI_MinidoracatTesla_Sep") .. paintLabel(paint, spec)
end
-- this car's version of a text key: the Model 3's trunk lid is not a liftgate (Core.lua T.CarPartNames)
local function carKey(script, key) return script and T.partNameKey(script, key) or key end

-- The cars this player's app can show, in order: every car of the phone keys on the player (pairing order), then
-- VehicleManager's Teslas for this player no phone here opens (MinidoracatTesla.VMLink.cars: { oid, keyId, name,
-- script, x, y, z, ageMs }). Entries: { key = keyId, car, oid } or { oid, vm = row, car }. Built on demand only.
function App.cars(playerNum, p)
    local out, byKey = {}, {}
    local list = p:getInventory():getAllTypeRecurse(K.PHONE_KEY)
    for i = 0, list:size() - 1 do
        local item = list:get(i)
        local models = item:hasModData() and item:getModData()[K.PAIRED_CARS]
        for j, id in ipairs(K.pairedIds(item)) do
            if not byKey[id] then
                local e = { key = id, car = type(models) == "table" and models[j] or nil, pairNumber = K.pairNumber(list:size() > 1 and i + 1 or nil, j) }
                out[#out + 1], byKey[id] = e, e
            end
        end
    end
    local VML = T.VMLink
    local rows = VML and VML.cars and VML.cars(playerNum) or {}
    for _, r in ipairs(rows) do
        local e = r.keyId and byKey[r.keyId]
        if e then e.oid = e.oid or r.oid
        elseif r.oid then
            -- car: the model name (a livery's base, Livery.lua), as the server's records; script: the paints
            local base = T.Livery.baseOf(tostring(r.script)) or tostring(r.script)
            out[#out + 1] = { oid = r.oid, vm = r, car = (base:gsub("^Base%.", "")), script = r.script }
        end
    end
    return out
end
-- a VehicleManager-only car as the app shows it: its last position, no battery (the server says nothing about it)
local function vmState(e)
    local r = e.vm
    return { car = e.car, script = e.script, vm = true, x = r.x and math.floor(r.x), y = r.y and math.floor(r.y),
        ageH = (r.ageMs or 0) / 3600000 }
end

function App:new(playerNum)
    local o = ISPanelJoypad.new(self, 0, 0, W, 400)
    o.playerNum = playerNum
    o.background = false
    o.anchorLeft, o.anchorTop = false, false
    o.moveWithMouse = true -- drag it by any spot off its buttons and map (ISPanelJoypad.lua:786-816; App:onMouseUp)
    o.page = "home"
    o.scroll, o.scrollMax, o.dy = 0, 0, 0
    o.L, o.n = {}, 0
    -- rowAlt: a row's shorter grey line, used when the full one does not fit (layout): the multiplayer font (CatLang) draws
    -- Latin text about 1.5 times as wide, so "Southwest, 122 m · updated just now" ran past the row even in English
    o.rowEm, o.rowSub, o.rowAlt = {}, {}, {}
    -- AutoDrive's canSummon options, reused every read (build-1027 §3: mode, and the picked spot's x, y)
    o.optCome, o.optDumb, o.optPin = { mode = "come" }, { mode = "dumb", dir = 1 }, { mode = "target" }
    return o
end

local function makeButton(self, id, act)
    local b = ISButton:new(0, 0, 40, 40, "", self, App.onButton)
    b:initialise()
    b:instantiate()
    -- a bare hit area: the app draws every button (ISButton's own disabled look is an opaque box, ISButton.lua:416-438)
    b.displayBackground = false
    b.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    b.backgroundColorMouseOver = { r = 1, g = 1, b = 1, a = 0 }
    b.borderColor = { r = 1, g = 1, b = 1, a = 0 }
    b.id, b.act, b.enable, b.lit = id, act, true, true
    self:addChild(b)
    self.b[id] = b
    self.buttons[#self.buttons + 1] = b
    return b
end
function App:createChildren()
    self.b, self.buttons = {}, {}
    for _, id in ipairs(BTN_ORDER) do makeButton(self, id, BTN[id][2]) end
end
-- the car list's i-th row (made the first time a list has that many cars)
function App:pickButton(i)
    return self.b["pick" .. i] or makeButton(self, "pick" .. i, nil)
end

-- where this player last dropped the phone, relative to their part of the screen: a client file per split-screen
-- player, kept across games and characters. Not the character's modData: in MP the server saves its
-- own copy of the player (GameServer.java:3040, NetworkPlayerManager.java:27), which a client-side write never reaches.
-- The mod's own storage writes only under mod_storage/<id>; reader/exists fall back to the pre-42.23 Lua/ file until the
-- first drop writes the new one (ModStorage.java:114-124,154-156,217-232).
local function posFile(pn) return "MinidoracatTesla_phone" .. tostring(pn) .. ".txt" end
-- A Java I/O failure returns no values in Kahlua; a normal EOF returns one nil. A returned flag, not error() under
-- pcall: a caught error still lands in the engine's error list the player sees (family pitfalls.md).
local function checked(...) return select("#", ...) == 1, (...) end
local function readPos(pn)
    local name, storage = posFile(pn), getModStorage()
    local r = storage:reader(name)
    if not r and storage:exists(name) == false then return nil end
    if r then
        local ok, line = checked(r:readLine())
        local extra
        if ok then ok, extra = checked(r:readLine()) end
        r:close()
        if ok then
            -- [0-9], not %d: Kahlua's %d is Character.isDigit (full-width digits too), which tonumber cannot parse
            local x, y = (line or ""):match("^(%-?[0-9]+) (%-?[0-9]+)$")
            if x and not extra and #x <= 11 and #y <= 11 then return { x = tonumber(x), y = tonumber(y) } end
            T.log("invalid phone position: " .. name)
            return nil
        end
    end
    T.log("cannot read phone position: " .. name)
    return nil, true -- do not shadow an unreadable file; retry on the next drop
end
local function writePos(pn, pos)
    local name = posFile(pn)
    local w = getModStorage():writer(name)
    if not w then T.log("cannot save phone position: " .. name); return end
    w:write(pos.x .. " " .. pos.y)
    w:close()
end

-- ---------------------------------------------------------------- open / close
-- opts.keyId / opts.oid: the car to show (VehicleManager's menu passes either); none or unknown: the first car.
-- Needs a phone key on the player. Returns the app, or nil.
function App.open(playerNum, opts)
    local p = getSpecificPlayer(playerNum)
    if not p or not p:getInventory():containsTypeRecurse(K.PHONE_KEY) then return nil end
    opts = type(opts) == "table" and opts or {}
    local cars = App.cars(playerNum, p)
    local pick = cars[1]
    for _, e in ipairs(cars) do
        local kid = e.key or (e.vm and e.vm.keyId)
        if (opts.keyId ~= nil and kid == opts.keyId) or (opts.oid ~= nil and e.oid == opts.oid) then pick = e; break end
    end
    if not pick then return nil end
    local a = apps[playerNum]
    if not a then
        a = App:new(playerNum)
        a:initialise()
        a:instantiate()
        apps[playerNum] = a
        a.pos, a.posUnreadable = readPos(playerNum)
    elseif a.posUnreadable and not a.pos then
        a.pos, a.posUnreadable = readPos(playerNum) -- the file was unreadable at first open: try again
    end
    a.player, a.active, a.toast, a.scroll, a.listQ = p, true, nil, 0, nil
    a:select(pick)
    a.page = opts.page or "home"
    a:read()
    a:layout()
    if not a.inUI then a:addToUIManager(); a.inUI = true end
    a:setVisible(true)
    a:bringToTop()
    if JoypadState.players[playerNum + 1] then setJoypadFocus(playerNum, a) end -- JoyPadSetup.lua:546
    T.log("app open key=" .. tostring(a.key) .. " oid=" .. tostring(a.oid))
    return a
end
function App.get(playerNum) return apps[playerNum or 0] end

Events.OnKeyPressed.Add(function(key)
    if key == 0 or not U.appKey or U.appKey:getValue() ~= key then return end
    if not ISUIHandler.allUIVisible or (MainScreen.instance and MainScreen.instance:getIsVisible()) then return end
    for pn = 0, getNumActivePlayers() - 1 do
        local p = getSpecificPlayer(pn)
        if p and not JoypadState.players[pn + 1] then
            if p:isDead() then return end
            local a = apps[pn]
            if a and a.active then
                a:bringToTop() -- keep the current car and page, especially during Summon
            else
                App.open(pn, {})
            end
            return
        end
    end
end)

-- show car `e` (an App.cars entry): its last view at once, then the server's (keyed cars are polled right away)
function App:select(e)
    local same = e.key ~= nil and e.key == self.key
    self.key, self.oid, self.vmEntry = e.key, e.oid, e.vm and e or nil
    self.carHint = e.car -- the phone key's mirror (or VehicleManager's script): the model before the server's record
    if not same then -- another car: forget the old one's state
        self.st = e.key and App.seen[e.key] or (e.vm and vmState(e)) or nil
        self.stAt = getTimestampMs()
        self.alerts, self.alertsWhy, self.distKey = nil, nil, nil
        self.sum, self.pin, self.mapZoomDelta = nil, nil, 0 -- the summon view and the picked spot belong to the old car
        self.stLive, self.sumEndAt = false, nil -- the state above is the client's last copy, not the server's word
    end
    self.nextPoll, self.sig = 0, nil
    if self.key then self:send("appAlerts", {}) end -- the home list's alert count; the security page asks again
end

function App:close()
    local jf = self.joyfocus
    if jf then
        if JoypadState.players[self.playerNum + 1] then setJoypadFocus(self.playerNum, nil) end
        if self.joyfocus then self:onLoseJoypadFocus(jf) end -- focus off even without a pad in the slot
    end
    self.joyfocus = nil
    self:setFocus(nil)
    if self.inUI then self:removeFromUIManager(); self.inUI = false end
    self.key, self.oid, self.vmEntry, self.active, self.listQ = nil, nil, nil, false, nil
    self.moving, self.dragFrom = false, nil -- closed mid-drag (the phone left the inventory): no mouse-up comes
end

function App:onMouseDown(x, y)
    self.dragFrom = { self.x, self.y }
    return ISPanelJoypad.onMouseDown(self, x, y)
end
-- the drop: remembered only when it moved (a click on the background is not a drag), kept on screen by layout
local function dropped(self)
    local from = self.dragFrom
    self.dragFrom = nil
    if not from or (from[1] == self.x and from[2] == self.y) then return end
    local pn = self.playerNum
    self.pos = { x = math.floor(self.x - getPlayerScreenLeft(pn)), y = math.floor(self.y - getPlayerScreenTop(pn)) }
    if self.posUnreadable then
        local _, unreadable = readPos(pn)
        self.posUnreadable = unreadable
    end
    if not self.posUnreadable then writePos(pn, self.pos) end
    self:layout()
end
function App:onMouseUp(x, y)
    ISPanelJoypad.onMouseUp(self, x, y)
    dropped(self)
end
function App:onMouseUpOutside(x, y)
    ISPanelJoypad.onMouseUpOutside(self, x, y)
    dropped(self)
end

function App:setPage(page)
    local from = self.page
    self.page, self.scroll, self.sig = page, 0, nil
    if page ~= "summon" and page ~= "pick" then self.mapZoomDelta = 0 end
    if page == "security" and self.key then self:send("appAlerts", {}) end
    if page == "cars" then self:openList() end
    self:read()
    self:layout()
    -- joypad: back home lands on the row it came from, a sub page starts on its first control (the list: this car)
    if self.joyfocus then
        self:focusFirst(((page == "home" or page == "summon") and from) or (page == "cars" and self.curPick) or nil)
    end
end

-- the car list: built when it opens; appStatusAll for the other paired cars (their grey lines; the selected car is
-- polled anyway), App.BATCH keys a request and one request per LIST_MS (App:update sends the rest of the round), so
-- any number of paired cars, however often the list opens, stays inside the server's appStatusAll budget
-- (Commands.lua CommandRate). Opening it again while a round is still going out starts no second one: it only adds
-- the cars that round does not have yet (another phone picked up, a car added).
function App:openList()
    local cars = App.cars(self.playerNum, self.player)
    self.carList = cars
    if not self.listQ then self.listQ, self.listI, self.listHas = {}, 1, {} end
    local q, has = self.listQ, self.listHas
    for _, e in ipairs(cars) do
        if e.key and e.key ~= self.key and not has[e.key] then q[#q + 1], has[e.key] = e.key, true end
    end
    if self.listI > #q then self.listQ = nil end -- nothing (left) to ask
    self:sendList()
end
App.BATCH = 16 -- = Remote.lua R.MAX_BATCH (the server answers that many per request)
App.LIST_MS = 1000
function App:sendList()
    local q, now, at = self.listQ, getTimestampMs(), self.listAt or 0
    if not q or (now >= at and now < at + App.LIST_MS) then return end -- now < at: the clock was set back, go on
    local i, keys = self.listI, {}
    for k = i, math.min(#q, i + App.BATCH - 1) do keys[#keys + 1] = q[k] end
    self.listI, self.listAt = i + #keys, now
    if self.listI > #q then self.listQ = nil end
    App.stats.batches = App.stats.batches + 1
    T.request(self.player, "appStatusAll", { keys = keys })
end

-- this page's joypad rows: NAV, except the car list's and controls' (built per app by layout)
function App:navRows()
    if self.page == "cars" then return self.navCars end
    if self.page == "controls" then return self.navControls or NAV.controls end
    return NAV[self.page]
end

-- ---------------------------------------------------------------- joypad: own rows (NAV), not ISPanelJoypad's grid
-- the focused control stays in view (layout scrolls to it) until the player scrolls the page by hand
function App:setFocus(b)
    if self.focusB then self.focusB.joypadFocused = false end
    self.focusB, self.freeScroll = b, false
    if not b then return end
    b.joypadFocused = true
    if b.cy >= self.yBody and self.scrollMax > 0 then self:layout() end
end
function App:focusAt(row, col)
    self.fRow, self.fCol = row, col
    self:setFocus(self.b[self:navRows()[row][col]])
end
function App:focusFirst(...)
    local id = ...
    local rows = self:navRows()
    for r, row in ipairs(rows) do
        for c, bid in ipairs(row) do
            if bid == id and self.b[bid] and self.b[bid].shown then return self:focusAt(r, c) end
        end
    end
    for i = 2, #rows + 1 do -- the first control under the header, else the header's close / back
        local r = i <= #rows and i or 1
        for c, bid in ipairs(rows[r]) do
            if self.b[bid] and self.b[bid].shown then return self:focusAt(r, c) end
        end
    end
end
-- up / down: the nearest shown button (by centre x) on the next row that has one; past the last one the page scrolls
-- (the Security page's alerts have no buttons). Left / right: along the row.
function App:move(dr, dc)
    local rows, r, c = self:navRows(), self.fRow or 1, self.fCol or 1
    if not self.focusB then return self:focusFirst() end
    if self.focusB == self.b.spot then return self:nudgePin(dc, dr) end -- the map: the D-pad moves the pin
    if dr ~= 0 then
        local cx = self.focusB.cx + self.focusB.cw / 2
        local i = r + dr
        while rows[i] do
            local best, bd
            for j, bid in ipairs(rows[i]) do
                local b = self.b[bid]
                local d = b and b.shown and math.abs(b.cx + b.cw / 2 - cx)
                if d and (not bd or d < bd) then best, bd = j, d end
            end
            if best then return self:focusAt(i, best) end
            i = i + dr
        end
        if self.scrollMax > 0 then self:onMouseWheel(dr) end
        return
    end
    local row, j = rows[r], c + dc
    while row and row[j] do
        if self.b[row[j]] and self.b[row[j]].shown then return self:focusAt(r, j) end
        j = j + dc
    end
end
function App:onGainJoypadFocus(joypadData)
    ISPanelJoypad.onGainJoypadFocus(self, joypadData)
    self:focusFirst()
end
function App:onLoseJoypadFocus(joypadData)
    ISPanelJoypad.onLoseJoypadFocus(self, joypadData)
    self:setFocus(nil)
end
function App:onJoypadDirUp() self:move(-1, 0) end
function App:onJoypadDirDown() self:move(1, 0) end
function App:onJoypadDirLeft() self:move(0, -1) end
function App:onJoypadDirRight() self:move(0, 1) end
function App:onJoypadDown(button)
    if button == Joypad.AButton then
        local b = self.focusB
        if b and b.shown then b:forceClick() end -- the click sound; nothing when disabled (ISButton.lua forceClick)
    elseif button == Joypad.BButton then
        if self.page == "home" then self:close() else self:setPage(self:upPage()) end
    elseif (self.page == "pick" or self.page == "summon") and self.useWorldMap then
        if Joypad.LBumper and button == Joypad.LBumper then self:zoomMap(-ZOOM_STEP)
        elseif Joypad.RBumper and button == Joypad.RBumper then self:zoomMap(ZOOM_STEP) end
    end
end

-- the zoom delta's limits for this summon range: inside ZOOM_MIN..ZOOM_MAX and where the map really zooms
-- (MAP_ZMIN..MAP_ZMAX), so every press the buttons, the wheel or the bumpers take moves the map
function App:zoomBounds()
    local z = rangeZoom(self.sumR)
    local hi = math.min(ZOOM_MAX, MAP_ZMAX - z)
    return math.min(hi, math.max(ZOOM_MIN, MAP_ZMIN - z)), hi
end
function App:zoomMap(delta)
    if self.page == "summon" and self.sumRun then return end -- a running summon frames its own map (PickMap)
    local lo, hi = self:zoomBounds()
    local cur = self.mapZoomDelta or 0
    local nextZ = math.max(lo, math.min(hi, cur + delta))
    if math.abs(nextZ - cur) < 1e-4 then return end
    self.mapZoomDelta, self.sig = nextZ, nil
    if self.S then self:read(); self:layout() end
end

function App:onMouseWheel(del)
    if self.scrollMax <= 0 then return false end
    self.scroll = self.scroll + del * math.floor(40 * self.S)
    self.freeScroll = true
    self:layout()
    return true
end

-- ---------------------------------------------------------------- actions (the server checks everything)
function App:send(cmd, args)
    args.key = self.key
    T.request(self.player, cmd, args)
end

function App:onButton(b)
    local id = b.id
    if id == "close" then return self:close() end
    if id == "back" then return self:setPage(self:upPage()) end
    if id == "zoomIn" then return self:zoomMap(ZOOM_STEP) end
    if id == "zoomOut" then return self:zoomMap(-ZOOM_STEP) end
    if BTN[id] and (BTN[id][1] == "summon" or BTN[id][1] == "pick") then return self:onSummon(id) end
    if TITLE[id] then return self:setPage(id) end
    if id == "map" then return self:onMap() end
    if id == "navcar" then return self:onNavCar() end
    if b.pick then -- a car list row: show that car
        self:select(b.pick)
        return self:setPage("home")
    end
    if b.hint then return self:showToast(txt("JoinHint"), false) end -- not paired with this phone: how to add it
    local st, act, on = self.st or {}, b.act, nil
    if GRID_TEX[act] then -- the show: what only this machine sees first (the runway: client Thruster.lua H.check)
        local v = self:summonCar()
        if not v then return self:showToast(denyText("NOT_LOADED"), false) end
        local ok, why = T.Thruster.check(self.player, v, act, true)
        if not ok then return self:showToast(denyText(why, v), false) end
        App.stats.sent = App.stats.sent + 1
        return self:send("appAction", { act = act, n = T.Thruster.nextN() }) -- n: client Thruster.lua H.nextN
    end
    if act == "lock" then act = st.locked and "unlock" or "lock"
    elseif act == "sentry" then on = not st.sentry
    elseif act == "chirp" then on = st.chirp == false
    elseif act == "frunk" or act == "trunk" or act == "tonneau" or act == "falcon" or act == "butterfly" or act == "softtop"
        or act == "wing" then on = not st[act]
    elseif act == "charge" then on = st.chg == "stopped"
    elseif act == "powershare" then on = st.ps == "off"
    elseif act == "outlet" then on = st.outlet ~= true
    elseif act == "psFloor" then -- a 5 % step; the server rounds and clamps it again (Powershare.lua PS.set)
        local f = (st.psFloor or T.PS_FLOOR) + (id == "floorUp" and 5 or -5)
        App.stats.sent = App.stats.sent + 1
        return self:send("appAction", { act = act, pct = math.max(T.PS_FLOOR_MIN, math.min(T.PS_FLOOR_MAX, f)) })
    end
    App.stats.sent = App.stats.sent + 1
    self:send("appAction", { act = act, on = on })
end

-- "Show on map": vanilla world map centred on the car (ISWorldMap.lua:1500), marker drawn by App.drawMapCar
function App:onMap()
    local st = self.st
    if not (st and st.x) or not ISWorldMap.IsAllowed() then return end
    App.mapCar = { x = st.x + 0.5, y = st.y + 0.5, name = self.sName, dist = self.sDist, pn = self.playerNum,
        key = self.key, oid = self.oid, spr = self.carSpr }
    self:close()
    ISWorldMap.ShowWorldMap(App.mapCar.pn, App.mapCar.x, App.mapCar.y, 18)
end

-- "Navigate to car": the MiniMap's route to the car's last known square (setNavTarget, navApiVersion 12). It answers
-- true, "ok" (navigating), true, "prompted" (it asks first: the player has a trip with stops), or false, reason.
function App.navApi()
    local api = MinidoracatMiniMapAPI
    if api and type(api.navApiVersion) == "number" and api.navApiVersion >= App.NAV_API
        and type(api.setNavTarget) == "function" then return api end
    return nil
end
function App:onNavCar()
    local api, st = App.navApi(), self.st
    if not (api and st and st.x) then return end
    local ok, why = api.setNavTarget(self.playerNum, st.x + 0.5, st.y + 0.5, self.sName)
    T.log("app navigate to key=" .. tostring(self.key) .. " " .. tostring(ok) .. " " .. tostring(why))
    if ok and why == "prompted" then return self:showToast(txt("NavPrompted"), true) end
    if ok then return self:showToast(txt("NavSet", self.sName), true) end
    local NAV_WHY = { nearby = "NavNearby", notstopped = "NavStopFirst" }
    self:showToast(txt(NAV_WHY[why] or "NavFailed"), false)
end

function App:showToast(text, ok)
    local S = self.S or 1
    local l1, l2 = wrap2(text, self.width - 2 * math.floor(PAD * S) - math.floor(26 * S))
    self.toast = { text = text, l1 = l1, l2 = l2, ok = ok, untilMs = getTimestampMs() + App.TOAST_MS }
    self.sig = nil
end

-- ---------------------------------------------------------------- server -> client
-- pn: only this split-screen player's app
local function each(key, fn, ...)
    local hit, pn = false, ...
    for _, a in pairs(apps) do
        if a.key ~= nil and a.key == key and (pn == nil or a.playerNum == pn) then fn(a); hit = true end
    end
    return hit
end

-- the app's last view of a car (the list's grey lines, the MiniMap marker): seenRev moves only when the place, the
-- car or its paint changes, so the marker table is not rebuilt every 2 s poll
local function remember(st)
    local key = st.key
    if type(key) ~= "number" then return end
    local old = App.seen[key]
    if st.deny then -- refused (VehicleManager): keep why, forget the place (the list shows the reason, no marker)
        if not (old and old.deny) then App.seenRev = App.seenRev + 1 end
        App.seen[key] = { key = key, deny = st.deny, seenAt = getTimestampMs() }
        return
    end
    st.seenAt = getTimestampMs()
    if not (old and old.x == st.x and old.y == st.y and old.car == st.car and old.skin == st.skin) then
        App.seenRev = App.seenRev + 1
    elseif old.seenAt and st.seenAt - old.seenAt > App.FRESH_MS then
        App.seenRev = App.seenRev + 1 -- faded marker comes back
    end
    App.seen[key] = st
end
App.FRESH_MS = 10 * 60 * 1000 -- the MiniMap marker fades when the app's last look is older (user 2026-10-27)

T.ClientCommands.appState = function(args)
    remember(args)
    each(args.key, function(a)
        App.stats.states = App.stats.states + 1
        a.st = args
        a.stAt = getTimestampMs()
        a.stLive, a.stSeq = true, (a.stSeq or 0) + 1 -- the summon view trusts only these (App:summonRead)
    end, args.pn) -- link and summon.mine are the asking player's
end

-- the car list's batch (appStatusAll): the other paired cars' last view; an open list redraws its grey lines
T.ClientCommands.appStates = function(args)
    local list = type(args.list) == "table" and args.list or {}
    for _, st in ipairs(list) do remember(st) end
    for _, a in pairs(apps) do
        if a.active and a.page == "cars" then a.sig = nil end
    end
end

-- act "summonEnd" (Remote.lua R.summonEnded): why is AutoDrive's stop code, ARRIVED the good one
T.ClientCommands.appDone = function(args)
    local text, ok
    local pn = args.pn or 0
    local ended = args.act == "summonEnd"
    local seen = args.key ~= nil and App.seen[args.key]
    local script = seen and seen.car and "Base." .. seen.car -- lid texts name this car's lid (carKey)
    local doneAct = (args.act == "lock" and args.chirp == false) and "lock_quiet" or args.act
    if ended then
        text, ok = App.summonText(args.why), args.why == "ARRIVED"
    elseif args.why then
        text, ok = denyText(args.why), false
    elseif args.on ~= nil then
        text, ok = getText(carKey(script, "IGUI_MinidoracatTesla_App_Done_" .. tostring(doneAct) .. (args.on and "_on" or "_off"))), true
    else
        text, ok = getText(carKey(script, "IGUI_MinidoracatTesla_App_Done_" .. tostring(doneAct))), true
    end
    local shown = args.key ~= nil and each(args.key, function(a)
        if ended then a:summonEnded(args.why)
        elseif args.act == "summon" then a:summonDone(args) end
        if args.why and GRID_TEX[args.act] then text = denyText(args.why, a:summonCar()) end -- the show's: its car here
        a:showToast(text, ok)
    end, pn)
    App.lastDone = args
    T.log("app done " .. tostring(args.act) .. " " .. tostring(args.why or "ok"))
    if not shown then -- no app open (or not a holder): say it over the player's head
        local p = getSpecificPlayer(pn)
        if p then
            if ok then HaloTextHelper.addGoodText(p, text) else HaloTextHelper.addBadText(p, text) end
        end
    end
end

T.ClientCommands.appAlerts = function(args)
    each(args.key, function(a)
        local rows = {}
        local list = type(args.list) == "table" and args.list or {}
        local card = T.ParkUI and T.ParkUI.card
        for i = #list, 1, -1 do -- newest first
            local c = card and card(list[i])
            if c then rows[#rows + 1] = { title = c.title, detail = c.detail or "", time = c.time or "", icon = c.icon } end
        end
        a.alerts = rows
        a.alertsWhy = args.deny and denyText(args.deny) -- VehicleManager said no: say why instead of "no alerts"
        a.sig = nil
        if a.S then a:read(); a:layout() end -- render reads each row's place: lay them out before the next frame
    end)
end

-- ---------------------------------------------------------------- reading
local function ageText(hours)
    local mins = math.floor(math.max(0, hours) * 60)
    if mins < 2 then return txt("AgeNow") end
    if mins < 60 then return txt("MinsAgo", tostring(mins)) end
    if mins < 48 * 60 then return txt("HoursAgo", tostring(math.floor(mins / 60))) end
    return txt("DaysAgo", tostring(math.floor(mins / 1440)))
end

local function distText(d)
    if U.imperial() then return txt(U.dist(d)) end
    if d < 1000 then return txt("Meters", tostring(math.floor(d + 0.5))) end
    local t = math.floor(d / 100 + 0.5)
    return txt("Km", tostring(math.floor(t / 10)) .. "." .. tostring(t % 10))
end

-- lit: drawn as usable. A car this phone is not paired with keeps its remote buttons pressable but dim (hint).
local function enable(b, on, isOn, icon, tip)
    b:setEnable(on == true)
    b.borderColor.a = 0
    b.on, b.icon, b.tipKey, b.lit, b.hint = isOn == true, icon, tip, on == true, nil
end
-- every summon read: the delta inside the range's limits (the range changed: at once) and the -/+ buttons with them
function App:zoomButtons()
    local lo, hi = self:zoomBounds()
    local zd = math.max(lo, math.min(hi, self.mapZoomDelta or 0))
    self.mapZoomDelta = zd
    enable(self.b.zoomIn, zd < hi - 1e-4, false, nil, TIP .. "ZoomIn")
    enable(self.b.zoomOut, zd > lo + 1e-4, false, nil, TIP .. "ZoomOut")
end

-- ---------------------------------------------------------------- summon (AutoDrive's unmanned mode)
-- AutoDrive's summon API in this game (build-1027 §3), or nil: no Summon row, no summon pages
function App.summonApi()
    local api = MinidoracatAutoDriveAPI
    if type(api) == "table" and (tonumber(api.summonApiVersion) or 0) >= App.SUMMON_API
        and type(api.canSummon) == "function" and type(api.summonState) == "function"
        and type(api.summonReach) == "function" then return api end
    return nil
end
-- a stop code's words: AutoDrive's summonReasonText, else the code
function App.summonText(code)
    local api = App.summonApi()
    local f = api and api.summonReasonText
    local s = type(f) == "function" and f(code) or nil
    return type(s) == "string" and s or tostring(code)
end
-- B / back: the pick page goes back to the summon page, Powershare to the controls, every other page home
function App:upPage()
    if self.page == "pick" then return "summon" end
    return self.page == "powershare" and "controls" or "home"
end

-- this car in the player's game (the server sends its vehicle id over a live link), or nil while not loaded here
function App:summonCar()
    local id = self.st and self.st.link and self.st.vid
    local v = id and getVehicleById(id)
    if v and v:getKeyId() == self.key then return v end
    return nil
end

-- self.sum: this app's summon of its car { phase = "starting" | "driving" | "arrived" | "stopped", mode, x, y, dir,
-- code (AutoDrive's stop code) or why (refused before it started: a Tesla code or a translation key) }; nil = ready
local SUM_START = { come = { mode = "come" }, fwd = { mode = "dumb", dir = 1 }, rev = { mode = "dumb", dir = -1 } }
local function running(sum) return sum ~= nil and (sum.phase == "starting" or sum.phase == "driving") end
function App:onSummon(id)
    local sum = self.sum
    if id == "cancel" then return self:setPage("summon") end
    if id == "finish" then
        self.sum = nil
    elseif id == "go" then
        if running(sum) or not self.pin then return end
        self:summonSend(true, { mode = "target", x = self.pin.x, y = self.pin.y })
        return self:setPage("summon")
    elseif running(sum) then -- the running summon's button reads "Stop" (the others are hidden)
        self:summonSend(false)
    elseif id == "pick" then
        return self:setPage("pick")
    elseif id == "again" then -- an adopted summon (sum.adopted) has no button for this: its x, y or dir are unknown
        self:summonSend(true, sum)
    else
        self:summonSend(true, SUM_START[id])
    end
    self.sumNext, self.sig = 0, nil
end
-- the last "target" or "dumb" summon this game asked for, by keyId: an app opened while it runs takes its x, y and dir
-- from here (the server's state says only the mode). ponytail: one table for all split-screen players, like App.seen.
App.sumReq = {}
function App:summonSend(on, ...)
    local m = ...
    App.stats.sent = App.stats.sent + 1
    if not on then
        self.sum.stopAsked = true -- a refusal of the stop leaves the summon as it is
        return self:send("appAction", { act = "summon", on = false })
    end
    self:send("appAction", { act = "summon", on = true, mode = m.mode, x = m.x, y = m.y, dir = m.dir })
    self.sum = { phase = "starting", mode = m.mode, x = m.x, y = m.y, dir = m.dir }
    self.mapZoomDelta = 0 -- the run frames its own map; after it the range's view again
    if m.mode ~= "come" then App.sumReq[self.key] = { mode = m.mode, x = m.x, y = m.y, dir = m.dir } end
end
-- "Summon to Me" in the phone's right-click menu (KeysUI.lua UI.summonOption), the app open or not. Why nothing can be
-- summoned now, whatever the car (text), or nil. The player's own summon is running: stopping it stays in the app.
function App.summonBlocked(player)
    local api, pn = App.summonApi(), player:getPlayerNum()
    if not api then return denyText("NO_AUTODRIVE") end
    local ss, a = api.summonState(pn), apps[pn]
    if ss and ss.phase ~= "ended" or a and a.active and running(a.sum) then return denyText("SUMMON_RUNNING") end
    local ok, why = api.canSummon(pn, nil, SUM_START.come)
    return not ok and denyText(why) or nil
end
-- Why this car can't come (text), or nil. v: this game's copy; nil: not loaded here; false: the server decides. The
-- summon page's checks in its words; TRACK (the page needs the car's state) and DRIVE one by one: T.vmRefusal takes a
-- list as "any of these". No B.dead / isEngineWorking here: in SP they can settle the pack (Core T.CheckEngine).
function App.summonCarWhy(player, v)
    if v == false then return nil end
    if not v then return denyText(getWorld():isHydroPowerOn() and "UI_MinidoracatAutoDrive_SummonTooFar" or "NO_LINK") end
    local why = T.vmRefusal(player, v, { "TRACK" }, true) or not K.appReach(player, v) and "NO_LINK"
        or T.vmRefusal(player, v, { "DRIVE" }, true)
    if why then return denyText(why) end
    local ok, w = App.summonApi().canSummon(player:getPlayerNum(), v, SUM_START.come)
    return not ok and denyText(w) or nil
end
-- The press. The app open on this car shows it (its pick page has no Stop); otherwise the words go over the player's
-- head (appDone) and an app opened later takes the summon over (summonRead).
function App.summonCome(player, keyId)
    local a = apps[player:getPlayerNum()]
    if a and a.active and a.key == keyId then
        a:summonSend(true, SUM_START.come)
        if a.page == "pick" then a:setPage("summon") end
        a.sumNext, a.sig = 0, nil
        return
    end
    App.stats.sent = App.stats.sent + 1
    T.request(player, "appAction", { key = keyId, act = "summon", on = true, mode = "come" })
end
-- the server's answer to a press (appDone act = "summon"): on its way (the states after this one show it), refused,
-- or stopped (on = false). A refused stop leaves the summon as it is, unless the server no longer has the car.
function App:summonDone(args)
    local sum = self.sum
    if args.why == "SUMMON_RUNNING" then -- one is on its way already: the next state brings it (summonRead)
        self.sum, self.nextPoll = nil, 0
    elseif args.why then
        if sum and sum.stopAsked and args.why ~= "NOT_LOADED" then
            sum.stopAsked = nil -- the toast says why
        else
            sum = sum or { adopted = true } -- (a refusal for a start this app no longer knows: no Try again)
            sum.phase, sum.why, sum.code, sum.stopAsked = "stopped", args.why, nil, nil
            self.sum, self.sumEndAt = sum, getTimestampMs()
        end
    elseif args.on == false then
        self.sum, self.sumEndAt = nil, getTimestampMs()
    elseif sum and running(sum) then
        sum.seq = self.stSeq or 0 -- the server took it: a later state without the summon means it ended unheard
    end
    self.sumNext, self.sig = 0, nil
end
-- the summon ended (appDone act = "summonEnd", or AutoDrive's summonState "ended" if that came first): a pressed stop
-- goes back to ready, anything else is shown with its code until "Done" / "Try again" (not for a summon this app knows
-- nothing of: reopened, the end came before any state)
function App:summonEnded(code)
    self.sumEndAt = getTimestampMs()
    if code == "CANCELLED" then
        self.sum = nil
    else
        local sum = self.sum or { adopted = true }
        sum.phase, sum.code, sum.why, sum.stopAsked = code == "ARRIVED" and "arrived" or "stopped", code, nil, nil
        self.sum = sum
    end
    self.sumNext, self.sig = 0, nil
end

-- the picked spot: the middle of a ground square (AutoDrive's target is at z = 0)
function App:setPin(x, y)
    self.pin = self.pin or {}
    self.pin.x, self.pin.y = math.floor(x) + 0.5, math.floor(y) + 0.5
    self.sumNext, self.sig = 0, nil
end
-- joypad on the map: the D-pad moves the pin 2 tiles (the first press starts at the player)
function App:nudgePin(dx, dy)
    local pin = self.pin
    local x, y = pin and pin.x or self.player:getX(), pin and pin.y or self.player:getY()
    self:setPin(x + 2 * dx, y + 2 * dy)
end

-- The summon view, every App.SUMMON_MS while the home, summon or pick page shows (sooner after a press or an answer):
-- the phase, the texts, which buttons work. Phases come from this app's presses and the server's answers; AutoDrive's
-- summonState says when the car is on its way (its "starting" is server-side only) and how far it is; the server's
-- state (st.summon) shows a summon this app did not see start (reopened) or someone else's.
function App:summonRead(api)
    local p, st, pn, sep = self.player, self.st, self.playerNum, getText("IGUI_MinidoracatTesla_Sep")
    local v = self:summonCar()
    local ss = api.summonState(pn) -- this player's own summon, whatever car
    local sum0 = self.sum
    if not v and ss and ss.vid and (ss.phase ~= "ended" or sum0 and (running(sum0) or sum0.code ~= nil)) then
        -- AutoDrive's word that this player is summoning a loaded car with this key: shows the summon and its Stop
        -- with no link (past Bluetooth with the grid down, TRACK taken back; the server takes the stop), and where it
        -- ended until Done. Not for an old result (AutoDrive keeps it all session) nor a refused start (no code): a
        -- live place is for a link or this app's summon only.
        local car = getVehicleById(ss.vid)
        if car and car:getKeyId() == self.key then v = car end
    end
    local vid = v and v:getId() or nil -- only a car with this key (vehicle ids are reused)
    local mine = ss and vid and ss.vid == vid
    -- only a state the server sent since the app opened (stLive): App.seen's copy can be a summon long over
    local srv = self.stLive and st.link and st.summon or nil
    local sum = self.sum
    -- (AutoDrive's word only before this app saw any summon end: its "driving" lags a stop just pressed)
    if not sum and ((srv and srv.mine and (self.stAt or 0) > (self.sumEndAt or 0))
        or (mine and ss.phase == "driving" and not self.sumEndAt)) then
        -- running when the app opened: x, y, dir from this game's last request for the car, else none (no retry)
        local mode, req = srv and srv.mode or ss and ss.mode, App.sumReq[self.key]
        sum = { phase = "starting", mode = mode, seq = self.stSeq }
        if req and req.mode == mode then sum.x, sum.y, sum.dir = req.x, req.y, req.dir
        elseif mode ~= "come" then sum.adopted = true end -- "come" needs none of them
        self.sum = sum
    elseif sum and running(sum) and sum.seq and self.stLive and st.link and not (st.summon and st.summon.mine)
        and self.stSeq > sum.seq then
        sum = nil -- ended while nobody heard it (the app was closed, or the summonEnd was lost): ready
        self.sum, self.sumEndAt = nil, getTimestampMs()
    end
    if mine and sum then
        if sum.phase == "starting" and (ss.phase == "driving" or ss.phase == "stopping") then
            sum.phase = "driving"
        elseif sum.phase == "driving" and ss.phase == "ended" and ss.code then
            self:summonEnded(ss.code)
            sum = self.sum
        end
    end
    local cx, cy
    if v then cx, cy = v:getX(), v:getY()
    elseif self.hasPos and not self.vmOnly then cx, cy = st.x + 0.5, st.y + 0.5 end
    self.sumCarX, self.sumCarY = cx, cy
    local R = tonumber(api.summonReach(pn)) or 0
    -- grid down: the phone talks to the car over Bluetooth only, so the ring and the spot stay within it too
    if not self.grid then R = math.min(R, K.btRange()) end
    self.sumR = R
    self:zoomButtons()
    local d, ci = 0, 1
    if cx then d, ci = K.bearing(p:getX(), p:getY(), cx, cy) end
    local where = cx and (d < 3 and txt("Here") or txt("DirDist", txt("Dir_" .. DIRS[ci]), distText(d))) or nil
    self.sSumCar = where and txt("SummonCarAt", where) or nil
    self.sSumRange = R <= 0 and "" or (U.imperial() and txt("SummonRangeFt", tostring(U.feet(R))) or txt("SummonRange", tostring(R)))
    local phase = sum and sum.phase or "ready"
    local s1, s2, note, why = nil, "", txt("SummonNote"), nil
    self.sumCome, self.sumDumb, self.pinOk, self.sPickNote = false, false, false, txt("SummonPickHint")
    self.sPickSpot, self.pickSpotOk = nil, false
    if phase == "ready" then
        if not (self.rec and st.link and not self.vmOnly) then
            why = self.sSub2 or self.sSub -- can't reach the car / not on this phone / no record yet
        elseif srv and not srv.mine then
            why = getText("UI_MinidoracatAutoDrive_SummonBusy") -- someone else's summon of this car
        elseif not v then
            -- the server has it, this game has not: past what this game keeps loaded, so past summonReach (AutoDrive's
            -- canSummon skips the car checks without a car)
            why = getText("UI_MinidoracatAutoDrive_SummonTooFar")
        else
            local ok, w = api.canSummon(pn, v, self.optCome)
            self.sumCome = ok == true
            why = not self.sumCome and w and getText(w) or nil
            ok, w = api.canSummon(pn, v, self.optDumb)
            self.sumDumb = ok == true
            why = why or (not self.sumDumb and w and getText(w)) or nil
            local pin = self.pin
            if pin and self.sumCome then
                self.optPin.x, self.optPin.y = pin.x, pin.y
                ok, w = api.canSummon(pn, v, self.optPin)
                local pd, pci = K.bearing(p:getX(), p:getY(), pin.x, pin.y)
                if ok == true and pd > R then ok, w = false, "UI_MinidoracatAutoDrive_SummonTooFar" end -- past Bluetooth
                self.pinOk = ok == true
                self.sPickNote = self.pinOk and txt("SummonSpotAt", txt("DirDist", txt("Dir_" .. DIRS[pci]), distText(pd)))
                    or (w and getText(w)) or ""
                self.sPickSpot, self.pickSpotOk = self.sPickNote, self.pinOk
            end
        end
        if not self.sumCome then self.sPickNote = why or "" end -- the pick page says why too
        s1 = self.sSumCar or self.sSub or ""
        s2 = self.sSumRange
        note = why or note
    elseif phase == "starting" then
        s1, s2, note = txt("SummonStarting"), txt("SummonChecking"), getText(TIP .. "SummonStop")
    elseif phase == "driving" then
        s1 = sum.mode == "target" and txt("SummonToSpot") or sum.mode ~= "dumb" and txt("SummonComing")
            or sum.dir == -1 and txt("SummonRevNow") or sum.dir == 1 and txt("SummonFwdNow") or txt("Driving")
        local dist = ss and ss.vid == vid and tonumber(ss.dist) or d
        local kmh = v and math.floor(math.abs(v:getCurrentSpeedKmHour()) + 0.5) or 0
        s2 = distText(dist) .. sep .. txt(U.imperial() and "SummonMph" or "SummonKmh", tostring(U.len(kmh)))
        note = getText(TIP .. "SummonStop")
    elseif phase == "arrived" then
        s1 = txt("SummonArrived")
        s2 = where and (d < 3 and where or txt("SummonParkedAt", where)) or ""
        if v and not v:isEngineRunning() then s2 = s2 .. sep .. txt("SummonEngineOff") end
        note = nil
    elseif sum.why then -- refused before it started: the reason in full under the buttons
        s1, s2, note = txt("SummonRefused"), self.sSumCar or "", denyText(sum.why)
    else -- stopped on the way: the reason under the buttons too (one headline line cuts AutoDrive's longer ones)
        s1, s2, note = txt("Done_summon_off"), self.sSumCar or "", App.summonText(sum.code)
    end
    self.sumPhase, self.sSumState, self.sSumSub, self.sSumNote, self.sumWhy = phase, s1, s2, note, why
    -- the running summon's button (it reads "Stop")
    self.sumRun = running(sum) and (sum.mode == "dumb" and (sum.dir == -1 and "rev" or "fwd") or SUM_ID[sum.mode] or "come") or nil
    -- the home list's row: what the car is doing, else whether it can come (and how far it is); shorter when it does not
    -- fit: "Can't summon" for a reason (AutoDrive's run long; the Summon page has it in full), no distance. A stop on
    -- the way: its reason after the headline when the row has the room
    if phase ~= "ready" then
        local r = phase == "stopped" and not sum.why and note ~= "" and note
        self.rowEm.summon, self.rowSub.summon, self.rowAlt.summon = s1, r and (sep .. r) or "", r and "" or nil
    else
        self.rowEm.summon = nil
        self.rowSub.summon = why or (txt("SummonReady") .. (where and (sep .. where) or ""))
        self.rowAlt.summon = why and txt("SummonRefused") or txt("SummonReady")
    end
    return phase .. "/" .. s1 .. "/" .. s2 .. "/" .. tostring(note) .. "/" .. tostring(self.sumCome) .. tostring(self.sumDumb)
        .. tostring(self.pinOk) .. "/" .. self.sPickNote .. "/" .. tostring(self.sPickSpot) .. "/" .. tostring(self.sSumRange)
end

-- the radar's dots (summon page): the car from the player, north up like the world map, inside the circle. Every
-- update while the page shows (numbers only).
function App:radarPlace()
    local p, r, R = self.player, self.radR, self.sumR or 0
    local cx, cy = self.sumCarX, self.sumCarY
    local v = self:summonCar()
    if v then cx, cy = v:getX(), v:getY() end
    if not (r and cx and p) then self.radCarX = nil; return end
    local dx, dy = cx - p:getX(), cy - p:getY()
    local k = R > 0 and r / R or 0
    local px, py = dx * k, dy * k
    local len = math.sqrt(px * px + py * py)
    if len > r then px, py = px * r / len, py * r / len end -- outside the range: on its edge
    self.radCarX, self.radCarY = self.radCX + px, self.radCY + py
    local pin = self.sum and self.sum.mode == "target" and self.sum.x and self.sum or nil
    if pin then
        self.radPinX, self.radPinY = self.radCX + (pin.x - p:getX()) * k, self.radCY + (pin.y - p:getY()) * k
    else
        self.radPinX = nil
    end
end

-- strings and button states only when something shown changes (10 Hz update; no allocation otherwise)
function App:read()
    local st, p = self.st, self.player
    local gt = getGameTime()
    local hh, mm = gt:getHour(), gt:getMinutes()
    local now = getTimestampMs()
    if self.toast and now >= self.toast.untilMs then self.toast, self.sig = nil, nil end
    local imp = U.imperial() -- the Units option changed: every string again
    if imp ~= self.imp then self.imp, self.sig, self.distKey = imp, nil, nil end
    -- position: every update (the player walks); a new tile or direction redoes the strings that show it
    if st and st.x and p then
        local d, ci, ang = K.bearing(p:getX(), p:getY(), st.x + 0.5, st.y + 0.5)
        self.arrowAngle = ang
        local dk = math.floor(d + 0.5) * 8 + ci
        if dk ~= self.distKey then
            self.distKey = dk
            if self.page == "home" or self.page == "location" then self.sig = nil end -- the pages that show it
            self.sDist = distText(d)
            self.sDir = d < 3 and txt("Here") or txt("Dir_" .. DIRS[ci])
            self.sDirDist = d < 3 and self.sDir or txt("DirDist", self.sDir, self.sDist)
        end
    end
    local alertsN = self.alerts and #self.alerts or -1
    local sig = self.page .. hh .. ":" .. mm .. "/" .. tostring(self.toast and self.toast.text) .. "/" .. alertsN .. "/"
        .. tostring(self.stAt) .. "/" .. tostring(self.alertsWhy) .. "/" .. tostring(self.joyfocus ~= nil) .. "/"
        .. tostring(self.mapZoomDelta or 0) .. (self.page == "cars" and ("/" .. App.seenRev) or "")
    if sig == self.sig then return self:summonTick(now, false) end
    self.sig = sig
    self.sTime = string.format("%02d:%02d", hh, mm)
    local link = st and st.link
    -- status bar: the phone's network (grid up), else Bluetooth while it reaches the car, else no service
    self.grid = st ~= nil and st.grid == true
    self.sNet = self.grid and txt("Net") or (link == "bt" and txt("Bt") or txt("NoService"))
    local rec = st and st.pct ~= nil and not st.deny
    self.rec = rec
    local vmOnly = st ~= nil and st.vm == true -- VehicleManager's car, not on this phone: its last position only
    self.vmOnly = vmOnly
    local hasPos = st ~= nil and st.x ~= nil and not st.deny
    self.hasPos = hasPos
    local ageH = st and (st.ageH or (T.hours() - (st.h or 0))) or 0
    local car = st and st.car or self.carHint -- no record yet (never seen live, or denied): the mirror's model
    self.sName = car and getText("IGUI_VehicleName" .. car) or txt("Title")
    local paint, spec, script = App.paint(car, st and st.skin, st and st.script)
    self.script = script
    self.paintName, self.model = paint and paint.name, spec and spec.model
    self.carSpr = spec and "car_" .. spec.model -- top view glyph on the summon radar and the maps
    -- a livery: its own picture (Livery.lua `picture`); without one, or the file missing, its car's first paint
    local lv = spec and spec.livery
    local pic = spec and (lv and T.Specs[spec.base].colors[1].name or paint.name)
    self.carTex = (lv and type(lv.picture) == "string" and getTexture(lv.picture)) or (pic and carTexture(spec.appCar .. pic))
    -- the controls page's cells for this car (GRID_NEED; no frunk cell without a front trunk, no liftgate cell without
    -- a rear trunk: T.hasFrunk, T.hasTrunk)
    local extra = {}
    local frunk, trunk = T.hasFrunk(spec), T.hasTrunk(spec)
    self.hasFrunk, self.hasTrunk = frunk, trunk
    for _, id in ipairs(EXTRA_GRID) do
        local need = GRID_NEED[id]
        if not need or (spec and spec[need]) then extra[#extra + 1] = id end
    end
    self.extraCells = extra
    self.quick = { "lock", "qcharge", frunk and "qfrunk" or nil }
    if trunk then self.quick[#self.quick + 1] = "qtrunk" end
    local sep = getText("IGUI_MinidoracatTesla_Sep")
    if not st then
        self.sSub = txt("Connecting")
    elseif st.deny then
        self.sSub = denyText(st.deny)
    elseif vmOnly then
        self.sSub = txt("LastSeen", ageText(ageH)) -- VehicleManager's position; the line below says why no controls
    elseif not rec then
        self.sSub = txt("NoRecord")
    elseif link then
        self.sSub = (st.drive and txt("Driving") or txt("Parked")) .. sep .. (st.locked and txt("Locked") or txt("Unlocked"))
    else
        self.sSub = txt("LastSeen", ageText(ageH))
    end
    -- why the controls are grey; with the grid down and the car past Bluetooth, the reason and the range
    -- (Keys.lua K.appReach: generators do not bring the network back; Workshop guide comment 2026-11-07)
    local offGrid = st ~= nil and not st.deny and not self.grid and not link
    self.sSub2 = vmOnly and txt("NotPaired") or (offGrid and denyText("NO_LINK"))
        or (rec and not link and txt("FootOff")) or nil
    self.packDead = rec and st.soh ~= nil and st.soh <= 0
    -- no km: no range limit (Gas Consumption 0, Remote.lua record); the game fonts have no ∞
    local rangeStr = rec and txt(imp and "Miles" or "Km", st.km and tostring(U.len(st.km)) or "--") or ""
    self.sPct = rec and (tostring(st.pct) .. "%") or ""
    self.sRange = rangeStr
    self.sBat = self.packDead and getText("IGUI_MinidoracatTesla_HUD_PackDead")
        or rec and (rangeStr .. sep .. self.sPct) or ""
    self.pct = rec and st.pct or 0
    self.sWhen = hasPos and (link and txt("JustNow") or ageText(ageH)) or ""
    self.sTitle = TITLE[self.page] and txt(TITLE[self.page]) or ""
    -- the home list: a grey line under each title, the state that is on in white first (the mock's <em>)
    local em, sub, alt = self.rowEm, self.rowSub, self.rowAlt
    sub.controls = getText(carKey(self.script, P .. "ControlsSub"))
    -- shorter lines (layout uses them when the full one does not fit): no "updated just now" (the Location page has it),
    -- no "No alerts yet", the charge rate without the time to target (the Charging page has it)
    em.location, sub.location = nil, hasPos and self.sDirDist and (self.sDirDist .. sep .. self.sWhen) or ""
    alt.location = hasPos and self.sDirDist or nil
    local count = self.alerts and #self.alerts > 0 and txt("AlertCount", tostring(#self.alerts)) or nil
    local alerts = self.alertsWhy or count or (self.alerts and txt("NoAlerts"))
    if rec and st.sentry then em.security, sub.security, alt.security = txt("Done_sentry_on"), alerts and (sep .. alerts) or "", ""
    elseif rec then
        em.security, sub.security = nil, txt("Done_sentry_off") .. (alerts and (sep .. alerts) or "")
        alt.security = txt("Done_sentry_off")
    else em.security, sub.security, alt.security = nil, vmOnly and txt("NotPaired") or alerts or "", "" end -- the line above says why
    if count then alt.security = nil end -- an alert count stays
    local chg = rec and st.chg
    self.chg = chg
    local state = chg == "charging" and txt("ChargingNow") or chg == "full" and txt("ChargeFull", tostring(st.target or 90))
        or chg == "nopower" and txt("ChargeNoPower") or chg == "stopped" and txt("ChargeStopped") or (rec and txt("NotPlugged"))
    self.sKw = chg == "charging" and st.kw and txt("Kw", tostring(st.kw)) or nil -- stopped / full: no power flows
    self.sEta = rec and st.atLimit and getText("IGUI_MinidoracatTesla_Tip_CardFull")
        or chg == "charging" and st.mins and txt("ToTarget", tostring(st.target or 90), tostring(st.mins)) or nil
    self.sChgState = state or self.sSub
    if chg == "charging" then
        em.charging, sub.charging = state, sep .. txt("Kw", tostring(st.kw or 0)) .. (self.sEta and (sep .. self.sEta) or "")
        alt.charging = sep .. txt("Kw", tostring(st.kw or 0))
    else
        em.charging, sub.charging, alt.charging = nil, state or "", nil
    end
    -- buttons
    local b = self.b
    local live = rec and link ~= nil
    local locked = rec and st.locked == true
    enable(b.lock, live, locked, locked and "i_lockfill" or "i_unlock",
        carKey(self.script, TIP .. (locked and "Unlock" or "Lock")))
    local plugged = chg == "charging" or (chg == "stopped" and not st.atLimit)
    local chgTip = rec and st.atLimit and "IGUI_MinidoracatTesla_Tip_CardFull"
        or chg == "charging" and (TIP .. "ChargeStop") or chg and (TIP .. "ChargeStart") or (P .. "NotPlugged")
    enable(b.qcharge, live and plugged, chg == "charging", "i_bolt", chgTip)
    enable(b.charge, live and plugged, chg == "charging", nil, chgTip)
    self.sChargeBtn = chg == "charging" and txt("ChargeStop") or txt("ChargeStart")
    for _, id in ipairs(LIDS) do
        local open = rec and st[id] == true
        local tip = carKey(self.script, TIP .. id:sub(1, 1):upper() .. id:sub(2))
        local on = live
        -- the wing stays up while a charge cable is in (Remote.lua wing)
        if id == "wing" and open and chg then on, tip = false, "IGUI_MinidoracatTesla_Deny_CABLE_PLUGGED" end
        if b["q" .. id] then enable(b["q" .. id], on, open, GRID_ICON[id], tip) end
        enable(b[id], on, open, GRID_ICON[id], tip)
        b[id].sub = open and txt("Opened") or txt("TapOpen")
    end
    enable(b.flash, live, false, GRID_ICON.flash, TIP .. "Flash")
    b.flash.sub = txt("FlashSub")
    enable(b.horn, live, false, GRID_ICON.horn, TIP .. "Horn")
    b.horn.sub = txt("HornSub")
    local chirpOn = rec and st.chirp ~= false
    enable(b.chirp, live, chirpOn, GRID_ICON.chirp, TIP .. "Chirp")
    b.chirp.sub = txt(chirpOn and "ChirpOn" or "ChirpOff")
    for id in pairs(GRID_TEX) do -- the thruster shows (Remote.lua ACT.kickflip / backflip)
        enable(b[id], live, false, nil, TIP .. id:sub(1, 1):upper() .. id:sub(2))
        b[id].sub = txt("ShowSub")
    end
    local sentry = rec and st.sentry == true
    enable(b.sentry, live, sentry, nil, TIP .. (sentry and "SentryOff" or "SentryOn"))
    -- Powershare (Cybertruck, plan 4's four states) and the bed outlet, from the record (Remote.lua R.remember)
    local ps = rec and st.ps or "off"
    local floor = rec and st.psFloor or T.PS_FLOOR
    self.ps, self.psFloor, self.psOn = ps, floor, ps ~= "off"
    if ps == "backup" then
        local h = st.psH
        local left = h and (h >= 48 and txt("PsDays", tostring(math.floor(h / 24 + 0.5))) or txt("PsHours", tostring(h)))
        self.sPsState = txt("PsBackup", tostring(st.psKw or 0))
        self.sPsSub = left and txt("PsBackupSub", left) or txt("PsBackupSub", "--")
    else
        self.sPsState = txt("Ps_" .. ps)
        self.sPsSub = ps == "armed" and txt(st.psWall and "PsArmedSub" or "PsArmedNoWall")
            or ps == "stopped" and (st.psStop == "spot" and txt("PsStoppedSpot") or txt("PsStoppedSub", tostring(floor)))
            or txt("PsOffSub")
    end
    self.sPsFloor, self.sPsPct = txt("PsFloor", tostring(floor)), txt("PsCharge", tostring(rec and st.pct or 0))
    enable(b.powershare, rec, ps == "backup", GRID_ICON.powershare, TIP .. "Powershare")
    b.powershare.sub = txt("PsCell_" .. ps)
    enable(b.psToggle, live, self.psOn, nil, TIP .. (self.psOn and "PsOff" or "PsOn"))
    self.sPsBtn = txt(self.psOn and "PsTurnOff" or "PsTurnOn")
    enable(b.floorDown, live and floor > T.PS_FLOOR_MIN, false, nil, TIP .. "PsFloorDown")
    enable(b.floorUp, live and floor < T.PS_FLOOR_MAX, false, nil, TIP .. "PsFloorUp")
    local outletOn = rec and st.outlet == true
    self.hasOutlet = spec ~= nil and spec.bedOutlet ~= nil
    enable(b.outlet, live, outletOn, nil, TIP .. (outletOn and "OutletOff" or "OutletOn"))
    self.sOutletSub = outletOn and txt(st.outletWhy and ("OutletWhy_" .. st.outletWhy) or "OutletLive") or txt("OutletOffSub")
    enable(b.map, hasPos, false, nil, TIP .. "Map")
    enable(b.navcar, hasPos, false, nil, TIP .. "NavCar")
    enable(b.close, true, false, "i_close", TIP .. "Close")
    enable(b.back, true, false, "i_back", TIP .. "Back")
    enable(b.cars, true, false, "i_chevdown", TIP .. "Cars")
    for _, id in ipairs(LIST) do enable(b[id], true, false, LIST_ICON[id], nil) end
    if vmOnly then -- dim, but a press says how to add this car to the phone
        for _, id in ipairs(REMOTE) do
            b[id]:setEnable(true)
            b[id].hint = true
        end
    end
    self:summonTick(now, true) -- after this pass: the summon view reads its record, link and reasons
    return true
end

-- the summon view on the pages that show it: AutoDrive is read every App.SUMMON_MS, or right after a full read; the
-- radar's dots every update. True when what it shows changed (a layout, not another full read).
function App:summonTick(now, force)
    local api = App.summonApi()
    self.sumApi = api ~= nil
    local pg = self.page
    if not (api and (pg == "home" or pg == "summon" or pg == "pick")) then return false end
    local changed = false
    if force or now >= (self.sumNext or 0) then
        self.sumNext = now + App.SUMMON_MS
        local ss = self:summonRead(api)
        changed = ss ~= self.sumSig
        self.sumSig = ss
    end
    if pg == "summon" then self:radarPlace() end
    return changed
end

-- every POLL_MS while open: the selected car only. A paired car asks the server; VehicleManager's car re-reads its
-- last position from VMLink (gone from its list, e.g. a share taken back: the app moves to the first car left).
function App:update()
    ISPanelJoypad.update(self)
    if not self.active then return end
    local p = self.player
    local now = getTimestampMs()
    if now >= self.nextPoll then
        self.nextPoll = now + App.POLL_MS
        -- the phone left the inventory, or the player is gone: close (nothing to poll for)
        if not p or p:isDead() or (self.key and not K.phoneKeyFor(p, self.key))
            or not p:getInventory():containsTypeRecurse(K.PHONE_KEY) then return self:close() end
        App.stats.polls = App.stats.polls + 1
        if self.key then
            self:send("appStatus", {})
        elseif self.vmEntry then
            local cars = App.cars(self.playerNum, p)
            local found = cars[1] -- gone from the list: the first car left
            for _, e in ipairs(cars) do
                if e.oid == self.oid then found = e; break end
            end
            if not found then return self:close() end
            if found.vm and found.oid == self.oid then
                self.vmEntry, self.st, self.stAt = found, vmState(found), now
            else
                self:select(found) -- now paired with a phone here, or another car
            end
        end
    end
    if self.listQ then self:sendList() end
    if self:read() then self:layout() end
end

-- a car list row's grey line: "78% · north 320 m" over a live link, "41% · last seen 2 hours ago" from the record,
-- "VehicleManager · north 320 m · 5 min ago" for its car (App.seen; layout only)
function App:carLine(e)
    local sep, p = getText("IGUI_MinidoracatTesla_Sep"), self.player
    local function where(x, y)
        if not (x and p) then return nil end
        local d, ci = K.bearing(p:getX(), p:getY(), x + 0.5, y + 0.5)
        return d < 3 and txt("Here") or txt("DirDist", txt("Dir_" .. DIRS[ci]), distText(d))
    end
    if e.vm then
        local w = where(e.vm.x and math.floor(e.vm.x), e.vm.y and math.floor(e.vm.y))
        return txt("VmTag") .. (w and (sep .. w) or "") .. sep .. ageText((e.vm.ageMs or 0) / 3600000)
    end
    local st = App.seen[e.key]
    if not st then return txt("Loading") end
    if st.deny then return denyText(st.deny) end
    if st.pct == nil then return txt("NoRecord") end
    local w = st.link and where(st.x, st.y)
    return tostring(st.pct) .. "%" .. sep .. (w or txt("LastSeen", ageText(T.hours() - (st.h or 0))))
end

-- ---------------------------------------------------------------- layout (design units x S; y below the header
-- is in page coordinates, drawn and placed minus self.dy)
local function layoutHome(self, w, y, pad, tw, u, place, tm)
    local FH, FHM = self.FH, self.FHM
    self.yBat = y
    if self.packDead then
        self.sBatFit = fitText(self.sBat, tw)
    else
        local xPct = pad + u(33)
        self.xPct = xPct
        self.sPctFit = fitText(self.sPct or "", math.max(0, tw - u(33)))
        local pctW = tm:MeasureStringX(UIFont.Small, self.sPctFit)
        self.xRange = xPct + pctW + u(6)
        local remW = w - pad - self.xRange
        local minDot = tm:MeasureStringX(UIFont.Small, "...")
        self.sRangeFit = (self.sRange and self.sRange ~= "" and remW >= minDot) and fitText(self.sRange, remW) or ""
        self.sBatFit = fitText(self.sBat, tw - u(33))
    end
    y = y + FH + u(4)
    self.ySub, self.sSubFit = y, fitText(self.sSub, tw)
    y = y + FH
    -- why the controls are grey (not reached: last record shown; not on this phone): two lines at most
    self.sSub2s = self.sSub2 and wrapN(self.sSub2, tw, 2)
    if self.sSub2 then self.ySub2 = y; y = y + FH * #self.sSub2s end
    local cw = math.floor(w * 0.72)
    y = y + u(10)
    self.yCar = y
    y = y + math.floor(cw / 2) + u(12)
    local quick = self.quick or QUICK
    local slot, qw, qh = tw / #quick, u(48), u(44)
    for i, id in ipairs(quick) do place(id, pad + (i - 0.5) * slot - qw / 2, y, qw, qh) end
    y = y + qh + u(14)
    local rh = math.max(FHM + u(2) + FH, u(36)) + u(16)
    local rx = pad + u(36)
    local rw = w - rx - pad - u(20)
    for _, id in ipairs(LIST) do
        if id ~= "summon" or self.sumApi then -- no AutoDrive summon API: no Summon row
            local b = place(id, pad / 2, y, w - pad, rh) -- inset: the focus ring stays inside the phone
            b.sTitle = fitText(txt(TITLE[id]), rw, UIFont.Medium)
            local e = self.rowEm[id]
            b.sEm = e and fitText(e, rw) or nil
            b.emW = b.sEm and tm:MeasureStringX(UIFont.Small, b.sEm) or 0
            local s, alt = self.rowSub[id] or "", self.rowAlt[id]
            if alt and tm:MeasureStringX(UIFont.Small, s) > rw - b.emW then s = alt end
            b.sSub = fitText(s, rw - b.emW)
            y = y + rh
        end
    end
    y = y + u(8)
    self.yLine = y
    y = y + 1 + u(14)
    local A = self.A
    local wm, trim = self.model and A["wm_" .. self.model], self.model and A["trim_" .. self.model]
    self.wmSpr, self.trimSpr = wm, trim
    self.yWm = y
    y = y + (wm and math.floor(wm[4] * self.f) or 0) + u(8)
    self.yTrim = y
    y = y + (trim and math.floor(trim[4] * self.f) or 0) + u(6)
    return y, cw
end

local function layoutControls(self, w, y, pad, tw, u, place, tm)
    local FH, FHM = self.FH, self.FHM
    -- Centered callouts above hood (frunk), roof (lock) and rear (trunk/liftgate) with leader lines
    local lw = u(64)
    local bw = math.floor((tw - lw - u(8)) / 2)
    local callH = FH + u(2) + FH + u(10)
    local yCall = y + u(4)
    local callRow = {}
    if self.hasFrunk ~= false then
        local fb = place("frunk", pad, yCall, bw, callH)
        fb.sTitle = fitText(getText(carKey(self.script, P .. "Frunk")), bw - u(4))
        fb.sSubFit = fitText(fb.sub or "", bw - u(4))
        callRow[#callRow + 1] = "frunk"
    end
    place("lock", math.floor((w - lw) / 2), yCall, lw, callH)
    callRow[#callRow + 1] = "lock"
    if self.hasTrunk ~= false then
        local tb = place("trunk", w - pad - bw, yCall, bw, callH)
        tb.sTitle = fitText(getText(carKey(self.script, P .. "Trunk")), bw - u(4))
        tb.sSubFit = fitText(tb.sub or "", bw - u(4))
        callRow[#callRow + 1] = "trunk"
    end
    local cw = math.floor(w * 0.75)
    local ch = math.floor(cw / 2)
    local yCar = yCall + callH + u(42)
    self.yCar = yCar
    self.ctlLineTop = yCall + callH + u(2)
    self.ctlLineFrunk = yCar + math.floor(ch * 0.42)
    self.ctlLineLock = yCar + math.floor(ch * 0.14)
    self.ctlLineTrunk = yCar + math.floor(ch * 0.28)
    y = yCar + ch + u(12)
    -- Borderless two-column flash & horn strip
    local gap = u(8)
    local half = math.floor((tw - gap) / 2)
    local actH = u(6) + u(24) + u(6) + FHM + u(2) + FH + u(6)
    local fl = place("flash", pad, y, half, actH)
    fl.titleFont = tm:MeasureStringX(UIFont.Medium, txt("Flash")) <= half - u(8) and UIFont.Medium or UIFont.Small
    fl.sTitle = fitText(txt("Flash"), half - u(8), fl.titleFont)
    fl.sSubFit = fitText(fl.sub or "", half - u(8))
    local hn = place("horn", pad + half + gap, y, half, actH)
    hn.titleFont = tm:MeasureStringX(UIFont.Medium, txt("Horn")) <= half - u(8) and UIFont.Medium or UIFont.Small
    hn.sTitle = fitText(txt("Horn"), half - u(8), hn.titleFont)
    hn.sSubFit = fitText(hn.sub or "", half - u(24))
    hn.subW = tm:MeasureStringX(UIFont.Small, hn.sSubFit)
    y = y + actH + u(14)
    local rows = { { "back", "close" }, callRow, { "flash", "horn" } }
    -- Car-specific extra controls (tonneau, falcon, butterfly, softtop, wing, powershare, thruster shows)
    local extras = self.extraCells or {}
    if #extras > 0 then
        local exGap = u(10)
        local exW = math.floor((tw - exGap) / 2)
        local exH = u(12) + u(22) + u(6) + FH + u(2) + FH + u(10)
        local exRowH = math.max(FHM + u(2) + FH, u(36)) + u(16)
        local i = 1
        while i <= #extras do
            if i == #extras then
                local id = extras[i]
                local eb = place(id, pad, y, tw, exRowH)
                eb.exFull = true
                local erw = tw - u(28) - u(32) - (id == "powershare" and u(20) or u(6))
                eb.sTitle = fitText(getText(carKey(self.script, P .. id:sub(1, 1):upper() .. id:sub(2))), erw, UIFont.Medium)
                eb.sSubFit = fitText(eb.sub or "", erw)
                rows[#rows + 1] = { id }
                y = y + exRowH + exGap
                i = i + 1
            else
                local r = {}
                for col = 0, 1 do
                    local id = extras[i + col]
                    local eb = place(id, pad + col * (exW + exGap), y, exW, exH)
                    eb.exFull = false
                    eb.sTitle = fitText(getText(carKey(self.script, P .. id:sub(1, 1):upper() .. id:sub(2))), exW - u(24))
                    eb.sSubFit = fitText(eb.sub or "", exW - u(24))
                    r[#r + 1] = id
                end
                rows[#rows + 1] = r
                y = y + exH + exGap
                i = i + 2
            end
        end
        y = y + u(4)
    else
        y = y + u(14)
    end
    -- Dedicated lock confirmation sound (F7) toggle card
    local crw = tw - u(28) - u(32) - u(52)
    local cb = self.b.chirp
    cb.sTitle = fitText(txt("Chirp"), crw, UIFont.Medium)
    cb.sSubs = wrapN(getText(TIP .. "Chirp"), crw, 3)
    local chH = math.max(FHM + u(2) + FH * #cb.sSubs, u(36)) + u(24)
    place("chirp", pad, y, tw, chH)
    rows[#rows + 1] = { "chirp" }
    self.navControls = rows
    y = y + chH + u(8)
    return y, cw
end

local function layoutSummon(self, w, y, pad, tw, u, place, tm, availH)
    local FH, FHM, FHL = self.FH, self.FHM, self.FHL
    local page = self.page
    local run, phase = self.sumRun, self.sumPhase or "ready"
    local gap = u(8)
    local half = math.floor((tw - gap) / 2)
    local useMap = ISWorldMap.IsAllowed() == true
    self.useWorldMap = useMap
    local function sbtn(id, x, by, bw, bh, label, style, on, tip)
        local b = place(id, x, by, bw, bh)
        local font = style == "stop" and UIFont.Medium or UIFont.Small
        b.sTitle, b.style, b.lit, b.tipKey = fitText(label, bw - (style == "stop" and u(36) or u(16)), font), style, on == true, tip
        b.titleW = style == "stop" and tm:MeasureStringX(font, b.sTitle) or 0
        b:setEnable(on == true)
        b.borderColor.a = 0
        return b
    end
    -- Compute bottom sheet text & required height before sizing the upper 60% map so narrow/split screens never hide the map
    local sheetNeed, sheetTopH, btnH = 0, 0, u(40)
    local mapMin = u(110)
    local top, mid, btm = u(16), u(14), u(10) -- a running summon's sheet: above its state, above and below its Stop
    local stateStr = self.sSumState or ""
    if page == "pick" then
        self.sPickCarFit = self.sSumCar and fitText(self.sSumCar, tw) or nil
        self.sPickSpotFit = self.sPickSpot and fitText(self.sPickSpot, tw) or nil
        local hint = (not self.sumCome and self.sumWhy) or (self.joyfocus and txt("SummonPickHintPad") or txt("SummonPickHint"))
        self.sPickNotes = wrapN(hint or "", tw, 3)
        sheetTopH = u(14) + (self.sPickCarFit and (FH + u(4)) or 0) + (self.sPickSpotFit and (FH + u(4)) or 0)
            + u(4) + FH * math.max(1, #self.sPickNotes) + u(14)
        btnH = u(44)
        sheetNeed = sheetTopH + btnH + u(12)
    elseif run then
        self.sumHeadFont = tm:MeasureStringX(UIFont.Large, stateStr) <= tw and UIFont.Large or UIFont.Medium
        self.sSumStateFit = fitText(stateStr, tw, self.sumHeadFont)
        self.sSumSubFit = fitText(self.sSumSub or "", tw)
        self.sSumNotes = self.sSumNote and wrapN(self.sSumNote, tw, 2) or nil
        local headH = self.sumHeadFont == UIFont.Large and FHL or FHM
        btnH = u(48)
        local function need()
            return top + headH + (self.sSumSubFit ~= "" and (u(4) + FH) or 0) + mid + btnH
                + (self.sSumNotes and (u(8) + FH * #self.sSumNotes) or 0) + btm
        end
        -- a short window (split screen, a big font, a toast): the whole Stop, the state and the map stay on screen
        -- without scrolling; the hint under Stop goes first, then the sheet tightens, then the distance line goes. The
        -- placing below uses the same numbers
        if availH - need() < mapMin then self.sSumNotes = nil end
        if availH - need() < mapMin then top, mid, btm, btnH, mapMin = u(8), u(8), u(6), u(40), u(72) end
        if availH - need() < mapMin then self.sSumSubFit = "" end
        sheetNeed = need()
    else
        self.sumHeadFont = phase == "ready" and UIFont.Medium
            or (tm:MeasureStringX(UIFont.Large, stateStr) <= tw and UIFont.Large or UIFont.Medium)
        self.sSumStateFit = fitText(stateStr, tw, self.sumHeadFont)
        self.sSumSubFit = phase ~= "ready" and fitText(self.sSumSub or "", tw) or ""
        self.sSumNotes = self.sSumNote and wrapN(self.sSumNote, tw, 3) or nil
        local headH = self.sumHeadFont == UIFont.Large and FHL or FHM
        sheetTopH = u(12) + headH + (self.sSumSubFit ~= "" and (u(2) + FH) or 0) + u(8)
        local btnRows = phase == "arrived" and 1 or (phase == "stopped" and ((self.sum and self.sum.adopted) and 1 or 2)
            or (useMap and 3 or 2))
        sheetNeed = sheetTopH + btnRows * (btnH + gap) + (self.sSumNotes and (u(2) + FH * #self.sSumNotes) or 0) + u(8)
    end
    local wantMap = u(360)
    local minSheet = (page == "pick" or run) and u(240) or sheetNeed
    local mh, sheetH
    if wantMap + math.max(sheetNeed, minSheet) <= availH then
        mh, sheetH = wantMap, math.max(sheetNeed, minSheet)
    else
        mh = math.max(mapMin, math.min(wantMap, availH - sheetNeed))
        mh = math.min(mh, math.max(u(72), availH - u(4)))
        sheetH = sheetNeed
    end
    self.mapY, self.mapH = y, mh
    if useMap then
        self:pickMap()
        place("spot", 0, y, w, mh)
    end
    self.radR = math.max(u(24), math.floor(math.min(w - u(32), mh - u(64)) / 2))
    self.radCX, self.radCY = math.floor(w / 2), y + math.floor(mh / 2) + u(12)
    if page == "summon" then self:radarPlace() end
    -- Floating map overlay controls (back, centered status pill, zoom +/- or close)
    local fb = u(34)
    local fPad = u(12)
    place("back", fPad, y + fPad, fb, fb)
    if (page == "summon" and run) or not useMap then
        place("close", w - fPad - fb, y + fPad, fb, fb)
    else
        place("zoomIn", w - fPad - fb, y + fPad, fb, fb)
        place("zoomOut", w - fPad - fb, y + fPad + fb + u(4), fb, fb)
    end
    local pillHead = page == "pick" and txt("SummonPick") or txt("Summon")
    local pillSub = self.sSumRange or ""
    local sep = getText("IGUI_MinidoracatTesla_Sep")
    local maxPW = math.max(u(60), w - 2 * (fPad + fb + u(6)))
    local pillTextMax = math.max(u(24), maxPW - u(20))
    local minDot = tm:MeasureStringX(UIFont.Small, "...")
    local sHead, sRest, hw, rw2
    if pillSub ~= "" then
        sHead = fitText(pillHead, math.floor(pillTextMax * 0.45))
        hw = tm:MeasureStringX(UIFont.Small, sHead)
        local rem = pillTextMax - hw
        if rem >= minDot then
            sRest = fitText(sep .. pillSub, rem)
            rw2 = tm:MeasureStringX(UIFont.Small, sRest)
            if hw + rw2 > pillTextMax then sRest, rw2 = "", 0 end
        else
            sRest, rw2 = "", 0
        end
    else
        sHead = fitText(pillHead, pillTextMax)
        hw = tm:MeasureStringX(UIFont.Small, sHead)
        sRest, rw2 = "", 0
    end
    self.pillHead, self.pillRest, self.pillHW = sHead, sRest, hw
    self.pillW = math.min(maxPW, hw + rw2 + u(20))
    self.pillH = math.max(FH + u(10), u(28))
    self.pillX = math.floor((w - self.pillW) / 2)
    self.pillY = y + fPad + math.floor((fb - self.pillH) / 2)
    self.pillBottom = self.pillY + self.pillH
    -- Bottom control sheet
    local sy = y + mh
    self.ySheet = sy
    local sheetBottom = sy + sheetH
    if page == "pick" then
        local ty = sy + u(14)
        self.yPickCar = self.sPickCarFit and ty or nil
        if self.sPickCarFit then ty = ty + FH + u(4) end
        self.yPickSpot = self.sPickSpotFit and ty or nil
        if self.sPickSpotFit then ty = ty + FH + u(4) end
        self.yPickNote = ty + u(4)
        local by = math.max(self.yPickNote + FH * math.max(1, #self.sPickNotes) + u(10), sheetBottom - u(12) - btnH)
        sbtn("cancel", pad, by, half, btnH, txt("SummonCancel"), "frame", true, nil)
        sbtn("go", pad + half + gap, by, half, btnH, txt("SummonGo"), "main", self.pinOk and not run, TIP .. "SummonGo")
        return by + btnH + u(12)
    elseif run then
        local ty = sy + top
        self.ySumState = ty
        ty = ty + (self.sumHeadFont == UIFont.Large and FHL or FHM)
        if self.sSumSubFit ~= "" then
            self.ySumSub = ty + u(4)
            ty = self.ySumSub + FH
        end
        local noteH = self.sSumNotes and (u(8) + FH * #self.sSumNotes) or 0
        local by = math.max(ty + mid, sheetBottom - btm - noteH - btnH)
        sbtn(run, pad, by, tw, btnH, txt("SummonStop"), "stop", true, TIP .. "SummonStop")
        self.ySumNote = by + btnH + u(8)
        return by + btnH + noteH + btm
    else
        local ty = sy + u(12)
        self.ySumState = ty
        ty = ty + (self.sumHeadFont == UIFont.Large and FHL or FHM) + u(2)
        self.ySumSub = ty
        if self.sSumSubFit ~= "" then ty = ty + FH + u(6) else ty = ty + u(6) end
        if phase == "arrived" then
            sbtn("finish", pad, ty, tw, btnH, txt("SummonDone"), "main", true, nil)
            ty = ty + btnH + gap
        elseif phase == "stopped" then
            local sum = self.sum or { adopted = true }
            if not sum.adopted then
                local tip = sum.mode == "target" and "SummonGo" or sum.mode == "dumb"
                    and (sum.dir == -1 and "SummonRev" or "SummonFwd") or "SummonCome"
                sbtn("again", pad, ty, tw, btnH, txt("SummonAgain"), "main", true, TIP .. tip)
                ty = ty + btnH + gap
            end
            sbtn("finish", pad, ty, tw, btnH, txt("SummonDone"), sum.adopted and "main" or "frame", true, nil)
            ty = ty + btnH + gap
        else
            sbtn("come", pad, ty, tw, btnH, txt("SummonCome"), "main", self.sumCome, TIP .. "SummonCome")
            ty = ty + btnH + gap
            if useMap then
                sbtn("pick", pad, ty, tw, btnH, txt("SummonPick"), "frame", self.sumCome, TIP .. "SummonPick")
                ty = ty + btnH + gap
            end
            sbtn("fwd", pad, ty, half, btnH, txt("SummonFwd"), "frame", self.sumDumb, TIP .. "SummonFwd")
            sbtn("rev", pad + half + gap, ty, half, btnH, txt("SummonRev"), "frame", self.sumDumb, TIP .. "SummonRev")
            ty = ty + btnH + gap
        end
        self.ySumNote = ty + u(2)
        return ty + u(2) + (self.sSumNotes and FH * #self.sSumNotes or 0) + u(8)
    end
end

local function layoutCars(self, w, y, pad, tw, u, place, tm)
    local FH, FHM = self.FH, self.FHM
    -- one row per car (App.cars order = pairing order); append #1/#2 only when identical labels cannot be told apart
    local rows = { { "back" } }
    self.navCars = rows
    local rh = math.max(FHM + u(2) + FH, u(36)) + u(16)
    local rw = tw - u(24) -- room for the current car's check mark
    self.curPick = nil
    local list = self.carList or {}
    local baseLabels, counts = {}, {}
    for i, e in ipairs(list) do
        local lbl = App.carLabel(e.key, e.car)
        baseLabels[i] = lbl
        counts[lbl] = (counts[lbl] or 0) + 1
    end

    for i, e in ipairs(list) do
        local b = self:pickButton(i)
        place(b.id, pad / 2, y, w - pad, rh)
        b.pick = e
        b.cur = (e.key ~= nil and e.key == self.key) or (e.key == nil and e.oid == self.oid)
        if b.cur then self.curPick = b.id end
        local label = baseLabels[i]
        local suffix = counts[label] > 1 and (" " .. (e.pairNumber or ("VM " .. tostring(i)))) or ""
        b.titleFont = tm:MeasureStringX(UIFont.Medium, label .. suffix) <= rw and UIFont.Medium or UIFont.Small -- long paint names
        b.sTitle = fitText(label, rw - tm:MeasureStringX(b.titleFont, suffix), b.titleFont) .. suffix
        b.sSub = fitText(self:carLine(e), rw)
        rows[#rows + 1] = { b.id }
        y = y + rh
    end
    y = y + u(10)
    self.yHint = y
    self.sHints = wrapN(txt("AddCarHint"), tw, 3)
    return y + FH * #self.sHints + u(12)
end

function App:layout()
    local tm = getTextManager()
    self.tipKey = nil
    local pn = self.playerNum
    local S = math.min(tm:getFontHeight(UIFont.Small) / 19, (getPlayerScreenWidth(pn) - 8) / W)
    self.S = S
    local FH, FHM, FHL = tm:getFontHeight(UIFont.Small), tm:getFontHeight(UIFont.Medium), tm:getFontHeight(UIFont.Large)
    self.FH, self.FHM, self.FHL = FH, FHM, FHL
    self.nWidth = tm:MeasureStringX(UIFont.Small, "N")
    self.A = T.HUDAtlas[2] -- 2x at every S: the 24-unit icons and the wordmark stay sharp at S = 1
    self.tex = getTexture(self.A.tex)
    self.f = S / 2
    self.arrowTex = getTexture("media/textures/MinidoracatTesla/HUD/app_arrow" .. (S >= 1.5 and 2 or 1) .. "x.png")
    self.ringTex = getTexture("media/textures/MinidoracatTesla/HUD/app_ring.png") -- the summon range (build_atlas.py)
    self.gridTex = {}
    for id, file in pairs(GRID_TEX) do self.gridTex[id] = getTexture("media/textures/MinidoracatTesla/HUD/" .. file .. ".png") end
    local function u(n) return math.floor(n * S + 0.5) end
    local sw, sh = getPlayerScreenWidth(pn), getPlayerScreenHeight(pn)
    local w = math.min(math.floor(W * S), sw - 8)
    local pad = math.floor(PAD * S)
    self.pad = pad
    for _, b in ipairs(self.buttons) do b.shown = false end
    local function place(id, x, y, bw, bh)
        local b = self.b[id]
        b.shown, b.cx, b.cy, b.cw, b.ch = true, math.floor(x), math.floor(y), math.floor(bw), math.floor(bh)
        return b
    end
    local page = self.page
    local mapPage = page == "summon" or page == "pick"
    local y = mapPage and u(8) or u(14)
    self.yBar = y
    y = y + FH + (mapPage and u(6) or u(8))
    if page == "home" then
        local cs = u(30)
        self.yName = y
        place("close", w - pad - cs + u(4), y + math.floor((FHL - cs) / 2), cs, cs)
        -- the car name + a down chevron: the car list (the real app's vehicle switcher)
        local chev = u(22)
        self.sHead = fitText(self.sName, w - 2 * pad - cs - chev, UIFont.Large)
        local nw = tm:MeasureStringX(UIFont.Large, self.sHead)
        self.xChev = pad + nw + u(4)
        place("cars", pad - u(4), y - u(2), nw + u(8) + chev, FHL + u(4))
        y = y + FHL + u(4)
    elseif not mapPage then
        local bs = u(32)
        place("back", pad - u(6), y, bs, bs)
        local rightReserve = 0
        if page == "controls" then
            place("close", w - pad - bs + u(4), y, bs, bs)
            rightReserve = bs
        end
        self.xTitle = pad - u(6) + bs + u(4)
        self.yName = y + math.floor((bs - FHM) / 2)
        self.sHead = fitText(self.sTitle, w - pad - self.xTitle - rightReserve, UIFont.Medium)
        y = y + bs + u(10)
    end
    self.yBody = y
    -- the toast sits at the bottom, outside the scrolled part
    local toastH = self.toast and (FH * (self.toast.l2 and 2 or 1) + u(16)) or 0
    local bottom = mapPage and u(4) or u(12)
    local availH = math.max(u(96), (sh - 8) - y - toastH - bottom)
    local cw -- the car picture's width
    local tw = w - 2 * pad
    if page == "home" then
        y, cw = layoutHome(self, w, y, pad, tw, u, place, tm)
    elseif page == "controls" then
        y, cw = layoutControls(self, w, y, pad, tw, u, place, tm)
    elseif page == "location" then
        if self.hasPos and self.sDist then
            self.yArrow = y + u(28)
            y = y + u(56) + u(14)
            self.yDist, self.sDistFit = y, fitText(self.sDist, tw, UIFont.Large)
            y = y + FHL + u(2)
            self.yDir, self.sDirFit = y, fitText(self.sDir, tw)
            y = y + FH + u(2)
            self.yWhen, self.sWhenFit = y, fitText(txt("Location") .. getText("IGUI_MinidoracatTesla_Sep") .. self.sWhen, tw)
            y = y + FH + u(18)
        else
            self.yArrow = nil
            self.yMsg, self.sMsg = y, fitText(self.sSub, tw)
            y = y + FH + u(18)
        end
        if ISWorldMap.IsAllowed() then
            local b = place("map", pad, y, tw, u(40))
            b.sTitle = fitText(txt("Map"), tw - u(16))
            y = y + u(40) + u(14)
        end
        if App.navApi() then -- only with a MiniMap that has setNavTarget
            local b = place("navcar", pad, y, tw, u(40))
            b.sTitle = fitText(txt("NavCar"), tw - u(16))
            y = y + u(40) + u(14)
        end
    elseif page == "security" then
        local rh = math.max(FHM + u(2) + FH, u(36)) + u(20)
        local b = place("sentry", pad / 2, y, w - pad, rh)
        local rw = tw - u(52)
        b.sTitle = fitText(txt("SentryMode"), rw, UIFont.Medium)
        b.sSub = fitText(self.rec and txt(self.b.sentry.on and "Done_sentry_on" or "Done_sentry_off") or self.sSub, rw)
        y = y + rh + u(10)
        self.yAlertsHead, self.sAlertsHead = y, fitText(txt("AlertsTitle"), tw)
        y = y + FH + u(10)
        local rows = self.alerts
        local ah = 2 * FH + u(14)
        if rows and #rows > 0 then
            local ax = u(28)
            for _, r in ipairs(rows) do
                r.y = y
                r.sTime = r.time
                r.sTitle = fitText(r.title, tw - ax - tm:MeasureStringX(UIFont.Small, r.time) - u(8))
                r.sDetail = fitText(r.detail, tw - ax)
                y = y + ah
            end
        else
            self.yAlertsMsg = y
            local msg = self.alertsWhy or (self.vmOnly and txt("NotPaired")) or (rows and txt("NoAlerts")) or txt("Loading")
            self.sAlertsMsg = fitText(msg, tw)
            y = y + FH + u(10)
        end
        y = y + u(6)
    elseif page == "charging" then
        self.yState, self.sStateFit = y, fitText(self.sChgState, tw, UIFont.Large)
        y = y + FHL + u(6)
        self.yBat, self.sBatFit = y, fitText(self.sBat, tw - u(33))
        y = y + FH + u(12)
        self.yKw, self.sKwFit = self.sKw and y, self.sKw and fitText(self.sKw, tw)
        if self.sKw then y = y + FH + u(4) end
        self.yEta, self.sEtaFit = self.sEta and y, self.sEta and fitText(self.sEta, tw)
        if self.sEta then y = y + FH + u(4) end
        y = y + u(14)
        if self.chg == "charging" or (self.chg == "stopped" and not self.st.atLimit) then
            local b = place("charge", pad, y, tw, u(40))
            b.sTitle = fitText(self.sChargeBtn, tw - u(16))
            y = y + u(40) + u(14)
        end
    elseif page == "powershare" then
        -- plan 4's mock: the state (large), why, the charge bar with the discharge limit's mark, the two numbers; then
        -- the limit's -/+ (5 %), the switch, and the bed outlet's row (a toggle, like Sentry Mode)
        -- the state keeps its kW: Medium when Large cuts it (CatLang's German "Versorgt das Haus · 0.24 kW" ran past
        -- Large on a server, the kW lost: E2E tesla-ctlayout-1031f-de); render draws it in the same font
        self.psFont = tm:MeasureStringX(UIFont.Large, self.sPsState) <= tw and UIFont.Large or UIFont.Medium
        self.yPsState, self.sPsStateFit = y, fitText(self.sPsState, tw, self.psFont)
        y = y + (self.psFont == UIFont.Large and FHL or FHM) + u(4)
        self.yPsSub = y
        self.sPsSubs = wrapN(self.sPsSub, tw, 3) -- the why (stopped: the limit, no spot) runs long in some languages
        y = y + FH * #self.sPsSubs + u(14)
        self.yPsBar = y
        y = y + u(8) + u(8)
        self.yPsLbl = y
        self.sPsFloorFit, self.sPsPctFit = fitText(self.sPsFloor, math.floor(tw / 2)), fitText(self.sPsPct, math.floor(tw / 2))
        y = y + FH + u(12)
        local bw, bh = u(48), u(32)
        place("floorDown", pad, y, bw, bh).sTitle = "-"
        place("floorUp", w - pad - bw, y, bw, bh).sTitle = "+"
        self.yPsAdj, self.sPsAdj = y + math.floor((bh - FH) / 2), fitText(txt("PsFloorAdjust"), tw - 2 * bw - u(16))
        y = y + bh + u(14)
        local b = place("psToggle", pad, y, tw, u(40))
        b.sTitle = fitText(self.sPsBtn, tw - u(16))
        y = y + u(40) + u(16)
        if self.hasOutlet then
            local rw = tw - u(60)
            -- the how-to sentence: 44 characters in Japanese, 99 in German; four lines leave room for a wider
            -- multiplayer font (CatLang draws German about 1.5 times as wide as zomboidSmall)
            local subs = wrapN(self.sOutletSub, rw, 4)
            local rh = math.max(FHM + u(2) + FH * #subs, u(36)) + u(20)
            local ob = place("outlet", pad / 2, y, w - pad, rh)
            ob.sTitle = fitText(txt("Outlet"), rw, UIFont.Medium)
            ob.sSubs = subs
            y = y + rh + u(10)
        end
    elseif mapPage then
        y = layoutSummon(self, w, y, pad, tw, u, place, tm, availH)
    elseif page == "cars" then
        y = layoutCars(self, w, y, pad, tw, u, place, tm)
    end
    if cw then self.carX, self.carW, self.carH = math.floor((w - cw) / 2), cw, math.floor(cw / 2) end
    local h = math.min(y + toastH + bottom, sh - 8)
    self.yBodyEnd = h - toastH - bottom
    self.yToast = self.toast and (self.yBodyEnd + u(8)) or nil
    self.scrollMax = math.max(0, y - self.yBodyEnd)
    local fb = self.focusB -- the focused control in view (a toast shortens the body, a page grows)
    if fb and fb.shown and fb.cy >= self.yBody and not self.freeScroll then
        if fb.cy - self.scroll < self.yBody then self.scroll = fb.cy - self.yBody end
        if fb.cy + fb.ch - self.scroll > self.yBodyEnd then self.scroll = fb.cy + fb.ch - self.yBodyEnd end
    end
    self.scroll = math.max(0, math.min(self.scroll, self.scrollMax))
    self.dy = self.scroll
    for _, b in ipairs(self.buttons) do
        local show = b.shown
        if show then
            local by = b.cy >= self.yBody and b.cy - self.dy or b.cy
            b:setX(b.cx); b:setY(by); b:setWidth(b.cw); b:setHeight(b.ch)
            -- only when wholly inside the visible body: the stencil clips drawing, not clicks (UIElement.java:1875-1889)
            show = b.cy < self.yBody or (by >= self.yBody and by + b.ch <= self.yBodyEnd)
        end
        b:setVisible(show)
    end
    self:setWidth(w)
    self:setHeight(h)
    -- where the player dropped it (App:onMouseUp), else the right half of this player's screen, centred vertically
    -- like a phone held up; either way inside their screen (resolution or split screen changed, a taller page).
    -- Not while being dragged: a poll's layout would snap it back.
    if not self.moving then
        local p = self.pos
        local x, y = p and p.x or (sw - w - u(40)), p and p.y or math.floor((sh - h) / 2)
        self:setX(getPlayerScreenLeft(pn) + math.max(4, math.min(sw - w - 4, x)))
        self:setY(getPlayerScreenTop(pn) + math.max(4, math.min(sh - h - 4, y)))
    end
    -- the joypad's control went away (a summon ended: its Stop is gone): the page's first control instead
    if self.joyfocus and self.focusB and not self.focusB.shown then self:focusFirst() end
end

Events.OnResolutionChange.Add(function()
    for _, a in pairs(apps) do
        if a.active then a:layout() end
    end
end)

-- ---------------------------------------------------------------- drawing
local function flush(self)
    local jo, tex, L = self.javaObject, self.tex, self.L
    for i = 1, self.n, 12 do
        jo:DrawSubTextureRGBA(tex, L[i], L[i + 1], L[i + 2], L[i + 3], L[i + 4], L[i + 5], L[i + 6], L[i + 7],
            L[i + 8], L[i + 9], L[i + 10], L[i + 11])
    end
    self.n = 0
end

-- a t-px rounded frame; `...` optional interior fill color (default: phone background C.bg)
local function frame(self, x, y, w, h, r, t, c, a, ...)
    local fill = ...
    HUD.rrect(self, x, y, w, h, r, c, a)
    HUD.rrect(self, x + t, y + t, w - 2 * t, h - 2 * t, math.max(0, r - t), fill or C.bg, 1)
end
-- hollow rectangular outline (never paints over card/map interiors)
local function boxOutline(self, x, y, w, h, t, c, a)
    HUD.rect(self, x, y, w, t, c, a)
    HUD.rect(self, x, y + h - t, w, t, c, a)
    HUD.rect(self, x, y + t, t, math.max(0, h - 2 * t), c, a)
    HUD.rect(self, x + w - t, y + t, t, math.max(0, h - 2 * t), c, a)
end
-- joypad focus ring: 2 px accent blue (#4371F4), distinct from active/selected state indicators
local function focusRing(self, b)
    local S = self.S
    local t = math.max(1, math.floor(2 * S))
    if b.id == "spot" then
        boxOutline(self, b.x, b.y, b.width, b.height, t, C.accent, 1)
        return
    end
    local g = math.floor(2 * S)
    local x = math.max(0, b.x - g)
    local y = math.max(0, b.y - g)
    local rw = math.min(self.width - x, b.width + 2 * g)
    local rh = math.min(self.height - y, b.height + 2 * g)
    boxOutline(self, x, y, rw, rh, t, C.accent, 1)
end
-- an 18-unit atlas icon scaled to `size` units, centred on (cx, cy). Falls back from i_chirp to i_horn until atlas rebuild.
local function icon(self, name, cx, cy, size, c, a)
    local spr = self.A[name] or (name == "i_chirp" and self.A.i_horn)
    if not spr then return end
    local S = self.S
    HUD.spr(self, spr, cx - size * S / 2, cy - size * S / 2, c, a, size / 18)
end
-- official app-home/af2 green battery glyph (24x11 rounded shell + 2x5 terminal + green/low-warn fill)
local function batteryBar(self, x, y)
    local S = self.S
    local bw, bh = math.floor(24 * S), math.max(6, math.floor(11 * S))
    local by = y + math.floor((self.FH - bh) / 2)
    local padIn = math.max(1, math.floor(1.5 * S))
    HUD.rrect(self, x, by, bw, bh, 2.5 * S, C.border, 1)
    HUD.rrect(self, x + 1, by + 1, math.max(1, bw - 2), math.max(1, bh - 2), 1.5 * S, C.elev, 1)
    local capW, capH = math.max(2, math.floor(2 * S)), math.max(3, math.floor(5 * S))
    HUD.rect(self, x + bw + 1, by + math.floor((bh - capH) / 2), capW, capH, C.weak, 1)
    local innerW = math.max(0, bw - 2 * padIn)
    local fillW = math.floor(innerW * math.max(0, math.min(100, self.pct or 0)) / 100 + 0.5)
    if fillW > 0 then
        local fc = (self.pct or 0) < 20 and C.warn or C.ok
        HUD.rrect(self, x + padIn, by + padIn, math.max(2, fillW), math.max(2, bh - 2 * padIn), 1.5 * S, fc, 1)
    end
end
-- a row's on / off pill switch at its right end; optional inset from phone edge (cards pass card inset)
local function switchKnob(self, b, o, ...)
    local S = self.S
    local rightInset = ...
    local tw, th = math.floor(40 * S), math.floor(22 * S)
    local tx = rightInset and (b.cx + b.cw - rightInset - tw) or (self.width - self.pad - tw)
    local ty = b.cy - o + math.floor((b.ch - th) / 2)
    local a = b.lit and 1 or 0.4
    HUD.rrect(self, tx, ty, tw, th, th / 2, b.on and C.blue or C.weak, a)
    local k = th - math.floor(4 * S)
    HUD.rrect(self, b.on and (tx + tw - k - 2 * S) or (tx + 2 * S), ty + 2 * S, k, k, k / 2, b.on and C.white or C.text2, a)
end
-- slim 3 px scroll thumb on the right edge when the page scrolls
local function drawScrollBar(self)
    if self.scrollMax <= 0 then return end
    local S = self.S
    local viewH = self.yBodyEnd - self.yBody
    local totalH = viewH + self.scrollMax
    if viewH <= 0 or totalH <= 0 then return end
    local thumbH = math.max(math.floor(20 * S), math.floor(viewH * viewH / totalH))
    local travel = math.max(0, viewH - thumbH)
    local ty = self.yBody + math.floor(travel * (self.scroll / self.scrollMax))
    local tw = math.max(2, math.floor(3 * S))
    HUD.rrect(self, self.width - tw - math.floor(3 * S), ty, tw, thumbH, tw / 2, C.weak, 0.75)
end
-- Liang-Barsky clip of a line segment to [0, maxX] x [0, maxY] (pure numbers, zero allocation): one edge narrows the
-- segment's [t0, t1] (p * t <= q), nil when the segment misses it
local function clipEdge(p, q, t0, t1)
    if p == 0 then
        if q < 0 then return nil end
        return t0, t1
    end
    local r = q / p
    if p < 0 then
        if r > t1 then return nil end
        if r > t0 then t0 = r end
    else
        if r < t0 then return nil end
        if r < t1 then t1 = r end
    end
    return t0, t1
end
local function clipLine(x1, y1, x2, y2, maxX, maxY)
    local dx, dy = x2 - x1, y2 - y1
    local t0, t1 = clipEdge(-dx, x1, 0, 1)
    if t0 then t0, t1 = clipEdge(dx, maxX - x1, t0, t1) end
    if t0 then t0, t1 = clipEdge(-dy, y1, t0, t1) end
    if t0 then t0, t1 = clipEdge(dy, maxY - y1, t0, t1) end
    if not t0 then return nil end
    return x1 + t0 * dx, y1 + t0 * dy, x1 + t1 * dx, y1 + t1 * dy
end

local PS_ADJ = { "floorDown", "floorUp" } -- the Powershare page's discharge limit -/+
local CALLOUTS = { "frunk", "lock", "trunk" }

local function drawHomePre(self, S, w, o, pad)
    if self.rec and not self.packDead then batteryBar(self, pad, self.yBat - o) end
    local uw, uh = math.floor(12 * S), math.max(2, math.floor(2 * S))
    for _, id in ipairs(self.quick or QUICK) do
        local b = self.b[id]
        local active = b.lit and b.on
        local c = not b.lit and C.weak or (id == "qcharge" and active and C.ok or (active and C.white or C.text2))
        local cx, cy = b.cx + b.cw / 2, b.cy - o + b.ch / 2
        icon(self, b.icon, cx, cy - (active and math.floor(2 * S) or 0), 24, c, 1)
        if active then
            local uc = id == "qcharge" and C.ok or C.accent
            HUD.rrect(self, cx - uw / 2, b.cy - o + b.ch - math.floor(5 * S), uw, uh, uh / 2, uc, 1)
        end
    end
    for _, id in ipairs(LIST) do
        local b = self.b[id]
        if b.shown then
            local cy = b.cy - o + b.ch / 2
            icon(self, b.icon, pad + 10 * S, cy, 20, C.text2, 1)
            icon(self, "i_chev", w - pad - 8 * S, cy, 16, C.weak, 1)
        end
    end
    HUD.rect(self, pad, self.yLine - o, w - 2 * pad, 1, C.line, 1)
    if self.wmSpr then HUD.spr(self, self.wmSpr, pad, self.yWm - o, C.white, 1) end
    if self.trimSpr then HUD.spr(self, self.trimSpr, pad, self.yTrim - o, C.text3, 1) end
end

local function drawHomeText(self, S, o, pad, jo, c, c2)
    local Sm = UIFont.Small
    if self.packDead then
        jo:DrawText(Sm, self.sBatFit, pad, self.yBat - o, C.warn[1], C.warn[2], C.warn[3], 1)
    elseif self.rec then
        jo:DrawText(Sm, self.sPctFit, self.xPct, self.yBat - o, c[1], c[2], c[3], 1)
        if self.sRangeFit ~= "" then jo:DrawText(Sm, self.sRangeFit, self.xRange, self.yBat - o, c2[1], c2[2], c2[3], 1) end
    end
    jo:DrawText(Sm, self.sSubFit, pad, self.ySub - o, c2[1], c2[2], c2[3], 1)
    if self.sSub2s then
        for i = 1, #self.sSub2s do jo:DrawText(Sm, self.sSub2s[i], pad, self.ySub2 + (i - 1) * self.FH - o, c2[1], c2[2], c2[3], 1) end
    end
    local rx = pad + math.floor(36 * S + 0.5)
    local cw2 = C.white
    for _, id in ipairs(LIST) do
        local b = self.b[id]
        if b.shown then
            local ty = b.cy - o + math.floor((b.ch - self.FHM - math.floor(2 * S) - self.FH) / 2)
            jo:DrawText(UIFont.Medium, b.sTitle, rx, ty, cw2[1], cw2[2], cw2[3], 1)
            local sy = ty + self.FHM + math.floor(2 * S)
            if b.sEm then jo:DrawText(Sm, b.sEm, rx, sy, cw2[1], cw2[2], cw2[3], 1) end
            jo:DrawText(Sm, b.sSub, rx + b.emW, sy, c2[1], c2[2], c2[3], 1)
        end
    end
end

local function drawControlsPre(self, S, o)
    local uw, uh = math.floor(14 * S), math.max(2, math.floor(2 * S))
    -- Vertical leader lines from centered callouts down to hood, roof and rear (car texture covers the tips)
    local topY = self.ctlLineTop - o
    for _, id in ipairs(CALLOUTS) do
        local b = self.b[id]
        if b.shown then
            local cx = math.floor(b.cx + b.cw / 2)
            local botY = (id == "frunk" and self.ctlLineFrunk or id == "trunk" and self.ctlLineTrunk or self.ctlLineLock) - o
            if botY > topY then HUD.rect(self, cx, topY, 1, botY - topY, C.weak, 0.9) end
            if id == "lock" then
                local lc = not b.lit and C.weak or (b.on and C.white or C.text2)
                icon(self, b.icon, cx, b.cy - o + b.ch / 2 - (b.lit and b.on and math.floor(2 * S) or 0), 24, lc, 1)
                if b.lit and b.on then HUD.rrect(self, cx - uw / 2, b.cy - o + b.ch - math.floor(5 * S), uw, uh, uh / 2, C.accent, 1) end
            elseif b.lit and b.on then
                HUD.rrect(self, cx - uw / 2, b.cy - o + b.ch - math.floor(4 * S), uw, uh, uh / 2, C.accent, 1)
            end
        end
    end
    -- Borderless flash & horn icons (+ yellow warning triangle beside horn subtitle)
    local fl, hn = self.b.flash, self.b.horn
    if fl.shown then icon(self, fl.icon, fl.cx + fl.cw / 2, fl.cy - o + math.floor(18 * S), 24, fl.lit and C.white or C.weak, 1) end
    if hn.shown then
        local hcx = hn.cx + hn.cw / 2
        icon(self, hn.icon, hcx, hn.cy - o + math.floor(18 * S), 24, hn.lit and C.white or C.weak, 1)
        local subY = hn.cy - o + math.floor(36 * S) + self.FHM + math.floor(2 * S)
        local tot = math.floor(16 * S) + (hn.subW or 0)
        icon(self, "i_warn", hcx - tot / 2 + math.floor(6 * S), subY + self.FH / 2, 12, hn.lit and C.warn or C.weak, 1)
    end
    -- Car-specific extra control cards
    local extras = self.extraCells
    if extras then
        local r8 = 8 * S
        for i = 1, #extras do
            local id = extras[i]
            local b = self.b[id]
            if b.shown then
                local by = b.cy - o
                local active = b.lit and b.on
                frame(self, b.cx, by, b.cw, b.ch, r8, 1, active and C.accent or C.line, 1, C.card)
                local ic = not b.lit and C.weak or (active and C.accent or C.white)
                if b.exFull then
                    if b.icon then icon(self, b.icon, b.cx + math.floor(26 * S), by + b.ch / 2, 22, ic, 1) end
                    if id == "powershare" then icon(self, "i_chev", b.cx + b.cw - math.floor(16 * S), by + b.ch / 2, 16, C.weak, 1) end
                else
                    if b.icon then icon(self, b.icon, b.cx + math.floor(24 * S), by + math.floor(23 * S), 22, ic, 1) end
                end
                if active then HUD.rrect(self, b.cx + math.floor(14 * S), by + b.ch - math.floor(4 * S), math.floor(18 * S), uh, uh / 2, C.accent, 1) end
            end
        end
    end
    -- Dedicated lock confirmation sound (F7) toggle card
    local cb = self.b.chirp
    if cb.shown then
        local by = cb.cy - o
        frame(self, cb.cx, by, cb.cw, cb.ch, 8 * S, 1, C.line, 1, C.card)
        icon(self, cb.icon, cb.cx + math.floor(26 * S), by + cb.ch / 2, 22, cb.lit and C.white or C.weak, 1)
        switchKnob(self, cb, o, math.floor(14 * S))
    end
end

local function drawControlsText(self, S, o, jo, c2, cw)
    local Sm, Md = UIFont.Small, UIFont.Medium
    -- Callout labels (frunk & trunk)
    for _, id in ipairs(CALLOUTS) do
        local b = self.b[id]
        if id ~= "lock" and b.shown then
            local cx = b.cx + b.cw / 2
            local ty = b.cy - o + math.floor(2 * S)
            local active = b.lit and b.on
            local tc = not b.lit and cw or (active and C.accent or C.white)
            local sc = not b.lit and cw or (active and C.accent or c2)
            self:drawTextCentre(b.sTitle, cx, ty, tc[1], tc[2], tc[3], 1, Sm)
            self:drawTextCentre(b.sSubFit, cx, ty + self.FH + math.floor(2 * S), sc[1], sc[2], sc[3], 1, Sm)
        end
    end
    -- Flash & horn labels
    local fl, hn = self.b.flash, self.b.horn
    if fl.shown then
        local cx, ty = fl.cx + fl.cw / 2, fl.cy - o + math.floor(36 * S)
        local tc, sc = fl.lit and C.white or cw, fl.lit and c2 or cw
        self:drawTextCentre(fl.sTitle, cx, ty, tc[1], tc[2], tc[3], 1, fl.titleFont)
        self:drawTextCentre(fl.sSubFit, cx, ty + self.FHM + math.floor(2 * S), sc[1], sc[2], sc[3], 1, Sm)
    end
    if hn.shown then
        local cx, ty = hn.cx + hn.cw / 2, hn.cy - o + math.floor(36 * S)
        local tc, sc = hn.lit and C.white or cw, hn.lit and C.warn or cw
        self:drawTextCentre(hn.sTitle, cx, ty, tc[1], tc[2], tc[3], 1, hn.titleFont)
        local tot = math.floor(16 * S) + (hn.subW or 0)
        jo:DrawText(Sm, hn.sSubFit, cx - tot / 2 + math.floor(16 * S), ty + self.FHM + math.floor(2 * S), sc[1], sc[2], sc[3], 1)
    end
    -- Extra car-specific control cards
    local extras = self.extraCells
    if extras then
        for i = 1, #extras do
            local id = extras[i]
            local b = self.b[id]
            if b.shown then
                local by = b.cy - o
                local active = b.lit and b.on
                local tc = not b.lit and cw or (active and C.accent or C.white)
                local sc = not b.lit and cw or (active and C.accent or c2)
                local tex = self.gridTex[id]
                if b.exFull then
                    if tex then self:drawTextureScaled(tex, b.cx + 15 * S, by + (b.ch - 22 * S) / 2, 22 * S, 22 * S, 1, tc[1], tc[2], tc[3]) end
                    local tx = b.cx + math.floor(46 * S)
                    local ty = by + math.floor((b.ch - self.FHM - math.floor(2 * S) - self.FH) / 2)
                    jo:DrawText(Md, b.sTitle, tx, ty, tc[1], tc[2], tc[3], 1)
                    jo:DrawText(Sm, b.sSubFit, tx, ty + self.FHM + math.floor(2 * S), sc[1], sc[2], sc[3], 1)
                else
                    if tex then self:drawTextureScaled(tex, b.cx + 13 * S, by + 12 * S, 22 * S, 22 * S, 1, tc[1], tc[2], tc[3]) end
                    local tx, ty = b.cx + math.floor(12 * S), by + math.floor(40 * S)
                    jo:DrawText(Sm, b.sTitle, tx, ty, tc[1], tc[2], tc[3], 1)
                    jo:DrawText(Sm, b.sSubFit, tx, ty + self.FH + math.floor(2 * S), sc[1], sc[2], sc[3], 1)
                end
            end
        end
    end
    -- Dedicated chirp card text
    local cb = self.b.chirp
    if cb.shown then
        local subs = cb.sSubs
        local tx = cb.cx + math.floor(46 * S)
        local ty = cb.cy - o + math.floor((cb.ch - self.FHM - math.floor(2 * S) - self.FH * #subs) / 2)
        local tc, sc = cb.lit and C.white or cw, cb.lit and c2 or cw
        jo:DrawText(Md, cb.sTitle, tx, ty, tc[1], tc[2], tc[3], 1)
        local sy = ty + self.FHM + math.floor(2 * S)
        for i = 1, #subs do jo:DrawText(Sm, subs[i], tx, sy + (i - 1) * self.FH, sc[1], sc[2], sc[3], 1) end
    end
end

local function drawSummonPre(self, S, w, o, page)
    -- Map fallback surface when world maps are disallowed on this server (no map leakage)
    if not self.useWorldMap and self.mapH then
        HUD.rect(self, 0, self.mapY - o, w, self.mapH, C.elev, 1)
        if self.radR then
            flush(self)
            local r, cx, cy = self.radR, self.radCX, self.radCY - o
            local rc = (self.sumR or 0) > 0 and C.mapRing or C.weak
            self:drawTextureScaled(self.ringTex, cx - r, cy - r, 2 * r, 2 * r, 0.9, rc[1], rc[2], rc[3])
            if self.sumRun and self.radCarX then
                local sum = self.sum
                local tx, ty
                if sum and sum.mode == "target" and self.radPinX then tx, ty = self.radPinX, self.radPinY - o
                elseif sum and sum.mode == "come" then tx, ty = cx, cy end
                if tx then
                    local thick = math.max(2, math.floor(2.5 * S))
                    self.javaObject:DrawLine(nil, self.radCarX, self.radCarY - o, tx, ty, thick, C.mapRing[1], C.mapRing[2], C.mapRing[3], 0.9)
                end
            end
            if self.radPinX then icon(self, "i_pin", self.radPinX, self.radPinY - o - 8 * S, 18, C.pin, 1) end
            if self.radCarX then
                local x, y = self.radCarX, self.radCarY - o
                local dim = self.sumPhase == "ready" and not self.sumCome
                HUD.rrect(self, x - 12 * S, y - 12 * S, 24 * S, 24 * S, 12 * S, C.white, 1)
                HUD.rrect(self, x - 10 * S, y - 10 * S, 20 * S, 20 * S, 10 * S, dim and C.weak or C.blue, 1)
                local car, k = self.carSpr and self.A[self.carSpr], 0.1
                if car then HUD.spr(self, car, x - car[3] * self.f * k / 2, y - car[4] * self.f * k / 2, C.white, 1, k) end
            end
            HUD.rrect(self, cx - 7 * S, cy - 7 * S, 14 * S, 14 * S, 7 * S, C.white, 1)
            HUD.rrect(self, cx - 5 * S, cy - 5 * S, 10 * S, 10 * S, 5 * S, C.blue, 1)
        end
    end
    -- Bottom action sheet + top hairline divider
    if self.ySheet then
        local sy = self.ySheet - o
        HUD.rect(self, 0, sy, w, math.max(0, self.height - sy), C.bg, 1)
        HUD.rect(self, 0, sy, w, 1, C.line, 1)
    end
    local r8 = 8 * S
    for _, id in ipairs(SUM_BTNS) do
        local b = self.b[id]
        if b.shown and BTN[id][1] == page then
            local by = b.cy - o
            if b.style == "main" then
                HUD.rrect(self, b.cx, by, b.cw, b.ch, r8, C.blue, b.lit and 1 or 0.4)
            elseif b.style == "stop" then
                HUD.rrect(self, b.cx, by, b.cw, b.ch, r8, C.white, 1)
                -- Geometric stop square centred alongside the "Stop" label
                local sq = math.max(8, math.floor(11 * S))
                local gap = math.floor(8 * S)
                local sx = b.cx + (b.cw - (sq + gap + (b.titleW or 0))) / 2
                HUD.rrect(self, sx, by + (b.ch - sq) / 2, sq, sq, 2 * S, C.bg, 1)
            else
                frame(self, b.cx, by, b.cw, b.ch, r8, 1, b.lit and C.border or C.line, 1, C.card)
            end
        end
    end
end

local function drawSummonText(self, S, w, o, pad, jo, c, c2, cw, page)
    local Sm, Md = UIFont.Small, UIFont.Medium
    if not self.useWorldMap and self.mapY and self.pillBottom then
        local ny = math.min(self.mapY + self.mapH - self.FH - math.floor(4 * S), self.pillBottom + math.floor(6 * S)) - o
        jo:DrawText(Sm, "N", w / 2 - (self.nWidth or 8) / 2, ny, c2[1], c2[2], c2[3], 0.9)
    end
    if page == "pick" then
        if self.yPickCar and self.sPickCarFit then
            jo:DrawText(Sm, self.sPickCarFit, pad, self.yPickCar - o, c2[1], c2[2], c2[3], 1)
        end
        if self.yPickSpot and self.sPickSpotFit then
            local sc = self.pickSpotOk and C.white or C.warn
            jo:DrawText(Sm, self.sPickSpotFit, pad, self.yPickSpot - o, sc[1], sc[2], sc[3], 1)
        end
        if self.sPickNotes then
            for i = 1, #self.sPickNotes do jo:DrawText(Sm, self.sPickNotes[i], pad, self.yPickNote - o + (i - 1) * self.FH, c2[1], c2[2], c2[3], 1) end
        end
    else
        local headFont = self.sumHeadFont or Md
        local run = self.sumRun ~= nil
        if run then
            self:drawTextCentre(self.sSumStateFit, w / 2, self.ySumState - o, C.white[1], C.white[2], C.white[3], 1, headFont)
            if self.sSumSubFit ~= "" then
                self:drawTextCentre(self.sSumSubFit, w / 2, self.ySumSub - o, c2[1], c2[2], c2[3], 1, Sm)
            end
            if self.sSumNotes then
                for i = 1, #self.sSumNotes do
                    self:drawTextCentre(self.sSumNotes[i], w / 2, self.ySumNote - o + (i - 1) * self.FH, c2[1], c2[2], c2[3], 1, Sm)
                end
            end
        else
            jo:DrawText(headFont, self.sSumStateFit, pad, self.ySumState - o, C.white[1], C.white[2], C.white[3], 1)
            if self.sSumSubFit ~= "" then
                jo:DrawText(Sm, self.sSumSubFit, pad, self.ySumSub - o, c2[1], c2[2], c2[3], 1)
            end
            if self.sSumNotes then
                for i = 1, #self.sSumNotes do jo:DrawText(Sm, self.sSumNotes[i], pad, self.ySumNote - o + (i - 1) * self.FH, c2[1], c2[2], c2[3], 1) end
            end
        end
    end
    for _, id in ipairs(SUM_BTNS) do
        local b = self.b[id]
        if b.shown and BTN[id][1] == page then
            local by = b.cy - o
            if b.style == "stop" then
                local sq = math.max(8, math.floor(11 * S))
                local gap = math.floor(8 * S)
                local sx = b.cx + (b.cw - (sq + gap + (b.titleW or 0))) / 2
                jo:DrawText(Md, b.sTitle, sx + sq + gap, by + math.floor((b.ch - self.FHM) / 2), C.bg[1], C.bg[2], C.bg[3], 1)
            else
                local tc = b.style == "main" and C.white or (b.lit and c or cw)
                local a = (b.style == "main" and not b.lit) and 0.5 or 1
                self:drawTextCentre(b.sTitle, b.cx + b.cw / 2, by + (b.ch - self.FH) / 2, tc[1], tc[2], tc[3], a, Sm)
            end
        end
    end
end

-- Drawn in App:render() so floating map controls and focus outlines always appear above the child UIWorldMap
local function drawMapOverlay(self, S, o, jo, c2)
    self.n = 0
    local r8 = 8 * S
    for _, id in ipairs(MAP_FLOAT) do
        local b = self.b[id]
        if b:isVisible() then
            frame(self, b.x, b.y, b.width, b.height, r8, 1, C.border, 1, C.bg)
            local cx, cy = b.x + b.width / 2, b.y + b.height / 2
            local ic = b.lit and C.white or C.weak
            if id == "zoomIn" or id == "zoomOut" then
                local bar = math.max(8, math.floor(12 * S))
                local t = math.max(2, math.floor(2 * S))
                HUD.rect(self, cx - bar / 2, cy - t / 2, bar, t, ic, 1)
                if id == "zoomIn" then HUD.rect(self, cx - t / 2, cy - bar / 2, t, bar, ic, 1) end
            else
                icon(self, b.icon, cx, cy, 18, ic, 1)
            end
        end
    end
    -- Centered status pill over the upper map
    local py = self.pillY - o
    local showPill = self.pillW and py >= self.yBody and py + self.pillH <= self.yBodyEnd
    if showPill then
        frame(self, self.pillX, py, self.pillW, self.pillH, self.pillH / 2, 1, C.border, 1, C.bg)
    end
    -- Focus outline for map and floating controls
    local fb = self.focusB
    if fb and fb:isVisible() and (fb.id == "spot" or fb.id == "back" or fb.id == "close" or fb.id == "zoomIn" or fb.id == "zoomOut") then
        focusRing(self, fb)
    end
    flush(self)
    if showPill then
        local ty = py + math.floor((self.pillH - self.FH) / 2)
        local tx = self.pillX + math.floor(10 * S)
        jo:DrawText(UIFont.Small, self.pillHead, tx, ty, C.white[1], C.white[2], C.white[3], 1)
        if self.pillRest ~= "" then
            jo:DrawText(UIFont.Small, self.pillRest, tx + self.pillHW, ty, c2[1], c2[2], c2[3], 1)
        end
    end
end

function App:prerender()
    if not self.S then return end
    self.n = 0
    local S, w, o, pad = self.S, self.width, self.dy, self.pad
    local page = self.page
    local mapPage = page == "summon" or page == "pick"
    HUD.rrect(self, 0, 0, w, self.height, 24 * S, C.bg, 0.98)
    if self.grid then -- signal bars
        local bx = w - pad - math.floor(16 * S)
        local by = self.yBar + (self.FH - 12 * S) / 2
        for i = 0, 3 do
            local hh = (4 + i * 2.7) * S
            HUD.rect(self, bx + i * 4.3 * S, by + 12 * S - hh, 3 * S, hh, C.text2, 1)
        end
    end
    if not mapPage then
        for _, id in ipairs(HEAD) do
            local b = self.b[id]
            if b:isVisible() then
                icon(self, b.icon, b.x + b.width / 2, b.y + b.height / 2, 20, id == "close" and C.text2 or C.white, 1)
                if b.joypadFocused then focusRing(self, b) end
            end
        end
    end
    local nb = self.b.cars -- the home header: car name + down chevron (the car list)
    if nb:isVisible() then
        icon(self, "i_chevdown", self.xChev + 9 * S, self.yName + self.FHL / 2, 18, C.text2, 1)
        if nb.joypadFocused then focusRing(self, nb) end
    end
    flush(self)
    local clip = self.scrollMax > 0
    if clip then self:setStencilRect(0, self.yBody, w, self.yBodyEnd - self.yBody) end
    if page == "home" then
        drawHomePre(self, S, w, o, pad)
    elseif page == "controls" then
        drawControlsPre(self, S, o)
    elseif page == "security" then
        switchKnob(self, self.b.sentry, o)
    elseif page == "charging" then
        if self.rec then batteryBar(self, pad, self.yBat - o) end
    elseif page == "powershare" then
        local by, bh, tw = self.yPsBar - o, math.max(3, math.floor(8 * S)), w - 2 * pad
        HUD.rrect(self, pad, by, tw, bh, bh / 2, C.weak, 1)
        HUD.rrect(self, pad, by, math.max(bh, tw * self.pct / 100), bh, bh / 2, self.ps == "backup" and C.ok or C.text2, 1)
        local mw = math.max(2, math.floor(2 * S)) -- the discharge limit's mark
        HUD.rect(self, pad + math.floor(tw * self.psFloor / 100) - mw / 2, by - math.floor(3 * S), mw, bh + math.floor(6 * S), C.warn, 1)
        for _, id in ipairs(PS_ADJ) do
            local fb = self.b[id]
            if fb.shown then frame(self, fb.cx, fb.cy - o, fb.cw, fb.ch, 6 * S, 1, fb.lit and C.border or C.line, 1) end
        end
        local tb = self.b.psToggle
        if self.psOn then frame(self, tb.cx, tb.cy - o, tb.cw, tb.ch, 6 * S, 1, tb.lit and C.border or C.line, 1)
        else HUD.rrect(self, tb.cx, tb.cy - o, tb.cw, tb.ch, 6 * S, C.blue, tb.lit and 1 or 0.4) end
        if self.b.outlet.shown then switchKnob(self, self.b.outlet, o) end
    elseif page == "location" then
        local b = self.b.navcar -- the second action: a frame, not blue
        if b.shown then frame(self, b.cx, b.cy - o, b.cw, b.ch, 6 * S, 1, b.lit and C.border or C.line, 1) end
    elseif mapPage then
        drawSummonPre(self, S, w, o, page)
    elseif page == "cars" then
        local i = 1
        local b = self.b.pick1
        while b and b.shown do
            if b.cur then icon(self, "i_check", w - pad - 10 * S, b.cy - o + b.ch / 2, 18, C.accent, 1) end
            i = i + 1
            b = self.b["pick" .. i]
        end
    end
    for _, id in ipairs(MAIN) do -- the main actions: blue
        local b = self.b[id]
        if b.shown and BTN[id][1] == page then HUD.rrect(self, b.cx, b.cy - o, b.cw, b.ch, 8 * S, C.blue, b.enable and 1 or 0.4) end
    end
    -- Hollow blue focus outline on body controls (map & floating buttons draw theirs in App:render() above the map)
    local fb = self.focusB
    if fb and fb:isVisible() and fb.cy >= self.yBody
        and not (mapPage and (fb.id == "spot" or fb.id == "back" or fb.id == "close" or fb.id == "zoomIn" or fb.id == "zoomOut")) then
        focusRing(self, fb)
    end
    flush(self)
    if self.carW and (page == "home" or page == "controls") and self.carTex then
        self.javaObject:DrawTextureScaled(self.carTex, self.carX, self.yCar - o, self.carW, self.carH, (self.rec or self.vmOnly) and 1 or 0.5)
    end
    if clip then
        drawScrollBar(self)
        flush(self)
        self:clearStencilRect()
    end
    if self.yToast then
        local t = self.toast
        icon(self, t.ok and "i_check" or "i_warn", pad + 9 * S, self.yToast + (t.l2 and self.FH or self.FH / 2), 18, t.ok and C.ok or C.warn, 1)
        flush(self)
    end
end

function App:render()
    if not self.S then return end
    local S, w, o, pad = self.S, self.width, self.dy, self.pad
    local jo, c, c2, c3, cw = self.javaObject, C.text, C.text2, C.text3, C.weak
    local Sm = UIFont.Small
    local page = self.page
    local mapPage = page == "summon" or page == "pick"
    jo:DrawText(Sm, self.sTime, pad, self.yBar, c3[1], c3[2], c3[3], 1)
    self:drawTextRight(self.sNet, w - pad - (self.grid and math.floor(22 * S) or 0), self.yBar, c3[1], c3[2], c3[3], 1, Sm)
    if page == "home" then
        jo:DrawText(UIFont.Large, self.sHead, pad, self.yName, C.white[1], C.white[2], C.white[3], 1)
    elseif not mapPage then
        jo:DrawText(UIFont.Medium, self.sHead, self.xTitle, self.yName, C.white[1], C.white[2], C.white[3], 1)
    end
    local clip = self.scrollMax > 0
    if clip then self:setStencilRect(0, self.yBody, w, self.yBodyEnd - self.yBody) end
    if page == "home" then
        drawHomeText(self, S, o, pad, jo, c, c2)
    elseif page == "controls" then
        drawControlsText(self, S, o, jo, c2, cw)
    elseif page == "location" then
        if self.yArrow then
            jo:DrawTextureAngle(self.arrowTex, w / 2, self.yArrow - o, self.arrowAngle or 0, c[1], c[2], c[3], 1)
            self:drawTextCentre(self.sDistFit, w / 2, self.yDist - o, C.white[1], C.white[2], C.white[3], 1, UIFont.Large)
            self:drawTextCentre(self.sDirFit, w / 2, self.yDir - o, c2[1], c2[2], c2[3], 1, Sm)
            self:drawTextCentre(self.sWhenFit, w / 2, self.yWhen - o, c2[1], c2[2], c2[3], 1, Sm)
        else
            self:drawTextCentre(self.sMsg, w / 2, self.yMsg - o, c2[1], c2[2], c2[3], 1, Sm)
        end
        local b = self.b.navcar
        if b.shown then
            self:drawTextCentre(b.sTitle, b.cx + b.cw / 2, b.cy - o + (b.ch - self.FH) / 2, c[1], c[2], c[3], b.lit and 1 or 0.5, Sm)
        end
    elseif page == "security" then
        local b = self.b.sentry
        local ty = b.cy - o + math.floor((b.ch - self.FHM - math.floor(2 * S) - self.FH) / 2)
        jo:DrawText(UIFont.Medium, b.sTitle, pad, ty, C.white[1], C.white[2], C.white[3], 1)
        jo:DrawText(Sm, b.sSub, pad, ty + self.FHM + math.floor(2 * S), c2[1], c2[2], c2[3], 1)
        jo:DrawText(Sm, self.sAlertsHead, pad, self.yAlertsHead - o, c2[1], c2[2], c2[3], 1)
        local rows = self.alerts
        if rows and #rows > 0 then
            local ax = pad + math.floor(28 * S)
            for _, r in ipairs(rows) do
                local ry = r.y - o + math.floor(7 * S)
                if r.icon then self:drawTextureScaled(r.icon, pad, ry, 18 * S, 18 * S, 1, 1, 1, 1) end
                jo:DrawText(Sm, r.sTitle, ax, ry, c[1], c[2], c[3], 1)
                self:drawTextRight(r.sTime, w - pad, ry, c2[1], c2[2], c2[3], 1, Sm)
                jo:DrawText(Sm, r.sDetail, ax, ry + self.FH, c2[1], c2[2], c2[3], 1)
            end
        else
            jo:DrawText(Sm, self.sAlertsMsg, pad, self.yAlertsMsg - o, c2[1], c2[2], c2[3], 1)
        end
    elseif page == "powershare" then
        local ps = self.ps
        local tc = (ps == "armed" or ps == "backup") and C.ok or (ps == "stopped" and C.warn or C.white)
        jo:DrawText(self.psFont, self.sPsStateFit, pad, self.yPsState - o, tc[1], tc[2], tc[3], 1)
        for i = 1, #self.sPsSubs do
            jo:DrawText(Sm, self.sPsSubs[i], pad, self.yPsSub + (i - 1) * self.FH - o, c2[1], c2[2], c2[3], 1)
        end
        jo:DrawText(Sm, self.sPsFloorFit, pad, self.yPsLbl - o, c2[1], c2[2], c2[3], 1)
        self:drawTextRight(self.sPsPctFit, w - pad, self.yPsLbl - o, c2[1], c2[2], c2[3], 1, Sm)
        self:drawTextCentre(self.sPsAdj, w / 2, self.yPsAdj - o, c2[1], c2[2], c2[3], 1, Sm)
        for _, id in ipairs(PS_ADJ) do
            local fb = self.b[id]
            if fb.shown then
                self:drawTextCentre(fb.sTitle, fb.cx + fb.cw / 2, fb.cy - o + (fb.ch - self.FHM) / 2, c[1], c[2], c[3],
                    fb.lit and 1 or 0.4, UIFont.Medium)
            end
        end
        local tb = self.b.psToggle
        local bc = self.psOn and c or C.white
        self:drawTextCentre(tb.sTitle, tb.cx + tb.cw / 2, tb.cy - o + (tb.ch - self.FH) / 2, bc[1], bc[2], bc[3],
            tb.lit and 1 or 0.5, Sm)
        local ob = self.b.outlet
        if ob.shown then
            local subs = ob.sSubs
            local ty = ob.cy - o + math.floor((ob.ch - self.FHM - math.floor(2 * S) - self.FH * #subs) / 2)
            jo:DrawText(UIFont.Medium, ob.sTitle, pad, ty, C.white[1], C.white[2], C.white[3], 1)
            local sy = ty + self.FHM + math.floor(2 * S)
            for i = 1, #subs do jo:DrawText(Sm, subs[i], pad, sy + (i - 1) * self.FH, c2[1], c2[2], c2[3], 1) end
        end
    elseif page == "charging" then
        jo:DrawText(UIFont.Large, self.sStateFit, pad, self.yState - o, C.white[1], C.white[2], C.white[3], 1)
        jo:DrawText(Sm, self.sBatFit, pad + math.floor(33 * S), self.yBat - o, c2[1], c2[2], c2[3], 1)
        if self.sKwFit then jo:DrawText(Sm, self.sKwFit, pad, self.yKw - o, c[1], c[2], c[3], 1) end
        if self.sEtaFit then jo:DrawText(Sm, self.sEtaFit, pad, self.yEta - o, c2[1], c2[2], c2[3], 1) end
    elseif mapPage then
        drawSummonText(self, S, w, o, pad, jo, c, c2, cw, page)
        drawMapOverlay(self, S, o, jo, c2)
    elseif page == "cars" then
        local i, rx = 1, pad
        local b = self.b.pick1
        while b and b.shown do
            local ty = b.cy - o + math.floor((b.ch - self.FHM - math.floor(2 * S) - self.FH) / 2)
            jo:DrawText(b.titleFont, b.sTitle, rx, ty, C.white[1], C.white[2], C.white[3], 1)
            jo:DrawText(Sm, b.sSub, rx, ty + self.FHM + math.floor(2 * S), c2[1], c2[2], c2[3], 1)
            i = i + 1
            b = self.b["pick" .. i]
        end
        for j = 1, #self.sHints do jo:DrawText(Sm, self.sHints[j], pad, self.yHint - o + (j - 1) * self.FH, c2[1], c2[2], c2[3], 1) end
    end
    for _, id in ipairs(MAIN) do
        local b = self.b[id]
        if b.shown and BTN[id][1] == page then
            self:drawTextCentre(b.sTitle, b.cx + b.cw / 2, b.cy - o + (b.ch - self.FH) / 2, 1, 1, 1, b.enable and 1 or 0.5, Sm)
        end
    end
    if clip then self:clearStencilRect() end
    if self.yToast then
        local t = self.toast
        local tc = t.ok and c or C.warn
        local tx = pad + math.floor(26 * S)
        jo:DrawText(Sm, t.l1, tx, self.yToast, tc[1], tc[2], tc[3], 1)
        if t.l2 then jo:DrawText(Sm, t.l2, tx, self.yToast + self.FH, tc[1], tc[2], tc[3], 1) end
    end
    -- hover help: the button under the mouse, or the joypad-focused one
    for _, b in ipairs(self.buttons) do
        if b:isVisible() and b.tipKey and (b.joypadFocused or b:isMouseOver()) then
            HUD.drawTip(self, b.tipKey, b.x, b.y, b.width, b.height)
            break
        end
    end
end

-- ---------------------------------------------------------------- the summon / pick map
-- A vanilla UIWorldMap built like the mini map's (ISMiniMap.lua ISMiniMapInner:instantiate, InitPlayer: the same
-- worldmap.xml data, default style, what the player has seen), held on the player with the summon range filling its
-- height. Shared by "summon" (ready & running) and "pick" (pin drop): a click drops the pin on "pick" only; joypad on
-- "pick": D-pad moves it (App:move), A moves on to "Go" (or "Cancel"), LB/RB zoom. Made the first time a map page opens.
local PickMap = ISUIElement:derive("MinidoracatTeslaPickMap")
App.PickMap = PickMap
function PickMap:instantiate()
    local jo = UIWorldMap.new(self)
    self.javaObject = jo
    local api = jo:getAPIv3()
    self.mapAPI = api
    api:setMapItem(MapItem.getSingleton())
    api:setMaxZoom(21)
    jo:setX(self.x); jo:setY(self.y); jo:setWidth(self.width); jo:setHeight(self.height)
    jo:setAnchorLeft(true); jo:setAnchorTop(true)
    local dirs = getLotDirectories()
    for i = 1, dirs:size() do
        local dir = "media/maps/" .. dirs:get(i - 1)
        if fileExists(dir .. "/worldmap.xml") then api:addData(dir .. "/worldmap.xml") end
        api:endDirectoryData()
        api:addImages(dir)
    end
    api:setBoundsFromWorld()
    api:setBoolean("HideUnvisited", true)
    api:setBoolean("Players", false) -- the app draws the player
    api:setBoolean("Symbols", false)
    api:setBoolean("MiniMapSymbols", false)
    api:setBoolean("ImagePyramid", false)
    -- top-down (the renderer's default is isometric, WorldMapRenderer.java:145, 185-193): the range is then a circle
    -- and the D-pad moves the pin along the world's axes, like the radar (vanilla ISMap.lua:39 does the same)
    api:setBoolean("Isometric", false)
    MapUtils.initDefaultStyleV1(self)
end
-- where the map shows the car: the car loaded here, else the summon view's last place of it
local function carAt(app)
    local v = app:summonCar()
    if v then return v:getX(), v:getY() end
    return app.sumCarX, app.sumCarY
end
-- Ready and pick: the player in the middle, the range filling the map's height (rangeZoom) plus the player's delta
-- (App:zoomBounds). A running summon: the player, the car and its spot (target) all in view under the status pill,
-- without the ready page's zoom (no zoom buttons while it runs).
function PickMap:prerender()
    local app = self.app
    local p = app.player
    if not p then return end
    local api, px, py = self.mapAPI, p:getX(), p:getY()
    if not (app.page == "summon" and app.sumRun) then
        api:centerOn(px, py)
        api:setZoom(math.max(MAP_ZMIN, math.min(MAP_ZMAX, rangeZoom(app.sumR) + (app.mapZoomDelta or 0))))
        return
    end
    local x0, y0, x1, y1 = px, py, px, py
    local cx, cy = carAt(app)
    if cx then x0, y0, x1, y1 = math.min(x0, cx), math.min(y0, cy), math.max(x1, cx), math.max(y1, cy) end
    local sum = app.sum
    if sum and sum.mode == "target" and sum.x then
        x0, y0, x1, y1 = math.min(x0, sum.x), math.min(y0, sum.y), math.max(x1, sum.x), math.max(y1, sum.y)
    end
    -- their room: below the status pill, a marker's radius in from the edges
    local mw, mh, edge = self.width, self.height, 13 * app.S
    local top = math.min(mh * 0.4, (app.pillBottom or app.mapY) - app.mapY + edge)
    local aw, ah = math.max(8, mw - 2 * edge), math.max(8, mh - top - edge)
    -- squares to pixels at zoom z: 2^z * height / EARTH_M (WorldMapRenderer.getWorldScale)
    local k = math.min(aw / math.max(1, x1 - x0), ah / math.max(1, y1 - y0))
    local z = math.max(MAP_ZMIN, math.min(MAP_ZMAX, math.log(k * EARTH_M / mh) / LOG2))
    k = 2 ^ z * mh / EARTH_M
    api:centerOn((x0 + x1) / 2, (y0 + y1) / 2 - (top - edge) / 2 / k)
    api:setZoom(z)
end
local function disc(jo, tex, e, x, y, d, c)
    jo:DrawSubTextureRGBA(tex, e[1], e[2], e[3], e[4], x - d / 2, y - d / 2, d, d, c[1], c[2], c[3], 1)
end
function PickMap:render()
    local app = self.app
    local api, p, A, tex = self.mapAPI, app.player, app.A, app.tex
    if not (p and A) then return end
    local jo, S = self.javaObject, app.S
    local mw, mh = self.width, self.height
    self:setStencilRect(0, 0, mw, mh)
    local px, py = p:getX(), p:getY()
    local ux, uy = api:worldToUIX(px, py), api:worldToUIY(px, py)
    local R = app.sumR or 0
    if R > 0 then -- stroke-only blue range ring (no fill)
        local r = math.abs(api:worldToUIX(px + R, py) - ux)
        local rc = C.mapRing
        self:drawTextureScaled(app.ringTex, ux - r, uy - r, 2 * r, 2 * r, 0.9, rc[1], rc[2], rc[3])
    end
    -- North indicator below the centered status pill
    local ny = (app.pillBottom and (app.pillBottom - app.mapY) or math.floor(46 * S)) + math.floor(6 * S)
    ny = math.max(math.floor(4 * S), math.min(mh - app.FH - math.floor(4 * S), ny))
    jo:DrawText(UIFont.Small, "N", mw / 2 - (app.nWidth or 8) / 2, ny, C.text2[1], C.text2[2], C.text2[3], 0.9)
    -- Target pin: picked spot on "pick", or active target summon destination on "summon"
    local pin, pinCol
    if app.page == "pick" and app.pin then
        pin, pinCol = app.pin, app.pinOk and C.pin or C.text2
    elseif app.page == "summon" and app.sum and app.sum.mode == "target" and app.sum.x then
        pin, pinCol = app.sum, C.pin
    end
    -- Live car position (from loaded vehicle when available, else record)
    local cx, cy = carAt(app)
    -- Straight guidance line during an active summon (car -> target pin or car -> player)
    if app.page == "summon" and app.sumRun and cx then
        local tx, ty
        if pin then tx, ty = api:worldToUIX(pin.x, pin.y), api:worldToUIY(pin.x, pin.y)
        elseif app.sum and app.sum.mode == "come" then tx, ty = ux, uy end
        if tx then
            local x1, y1, x2, y2 = clipLine(api:worldToUIX(cx, cy), api:worldToUIY(cx, cy), tx, ty, mw, mh)
            if x1 then
                local thick = math.max(2, math.floor(2.5 * S))
                jo:DrawLine(nil, x1, y1, x2, y2, thick, C.mapRing[1], C.mapRing[2], C.mapRing[3], 0.9)
            end
        end
    end
    local e = A.round
    if cx then -- the car: a blue disc with the dashboard's top view
        local x, y = api:worldToUIX(cx, cy), api:worldToUIY(cx, cy)
        if x >= 0 and y >= 0 and x <= mw and y <= mh then
            local dim = app.page == "summon" and app.sumPhase == "ready" and not app.sumCome
            disc(jo, tex, e, x, y, 22 * S, C.white)
            disc(jo, tex, e, x, y, 18 * S, dim and C.weak or C.blue)
            local car = app.carSpr and A[app.carSpr]
            if car then
                jo:DrawSubTextureRGBA(tex, car[1], car[2], car[3], car[4], x - 7 * S, y - 4 * S, 14 * S, 8 * S, 1, 1, 1, 1)
            end
        end
    end
    if pin then
        local x, y = api:worldToUIX(pin.x, pin.y), api:worldToUIY(pin.x, pin.y)
        if x >= 0 and y >= 0 and x <= mw and y <= mh then
            local i = A.i_pin
            jo:DrawSubTextureRGBA(tex, i[1], i[2], i[3], i[4], x - 11 * S, y - 22 * S, 22 * S, 22 * S, pinCol[1], pinCol[2], pinCol[3], 1)
        end
    end
    disc(jo, tex, e, ux, uy, 14 * S, C.white) -- the player
    disc(jo, tex, e, ux, uy, 10 * S, C.blue)
    self:clearStencilRect()
end
function PickMap:onMouseDown() return self.app.page == "pick" end
function PickMap:onMouseUp(x, y)
    if self.app.page ~= "pick" then return false end
    self.app:setPin(self.mapAPI:uiToWorldX(x, y), self.mapAPI:uiToWorldY(x, y))
    return true
end
function PickMap:onMouseWheel(del)
    if self.app.scrollMax > 0 then return false end -- split screen: let the page scroll
    if self.app.page == "summon" and self.app.sumRun then return true end
    self.app:zoomMap(del < 0 and ZOOM_STEP or -ZOOM_STEP)
    return true
end
function PickMap:forceClick() -- joypad A on the map: on to "Go here" (or "Cancel" when Go is disabled)
    local app = self.app
    if app.b.go.shown and app.b.go.enable then app:focusFirst("go")
    elseif app.b.cancel.shown then app:focusFirst("cancel") end
end
function App:pickMap()
    local m = self.b.spot
    if m then return m end
    m = PickMap:new(0, 0, 100, 100)
    m.app, m.id = self, "spot"
    m:initialise()
    m:instantiate()
    self:addChild(m)
    -- Keep floating map controls on top of the map in child z-order so their clicks win over PickMap (UIElement.java:1231)
    for _, id in ipairs(MAP_FLOAT) do
        local fb = self.b[id]
        if fb then
            self:removeChild(fb)
            self:addChild(fb)
        end
    end
    m:setVisible(false)
    self.b.spot = m
    self.buttons[#self.buttons + 1] = m
    return m
end

-- ---------------------------------------------------------------- world map marker (temporary, never saved)
-- Drawn after vanilla's map (ISWorldMap.lua:384) with the dashboard atlas; worldToUIX/Y as vanilla's print media
-- markers (:478-479). Cleared when the map closes; the app comes back then. Left out only while the MiniMap draws
-- this car on this map itself (MiniMapBridge.drawsWorld: player 0, its world map layers on, a marker for this car).
function App.drawMapCar(map, m)
    local api = map.mapAPI
    if not api then return end
    local x, y = api:worldToUIX(m.x, m.y), api:worldToUIY(m.x, m.y)
    local A = T.HUDAtlas[1]
    local tex = getTexture(A.tex)
    local e = A.round
    local jo = map.javaObject
    jo:DrawSubTextureRGBA(tex, e[1], e[2], e[3], e[4], x - 15, y - 15, 30, 30, 1, 1, 1, 1)
    local b = C.blue
    jo:DrawSubTextureRGBA(tex, e[1], e[2], e[3], e[4], x - 13, y - 13, 26, 26, b[1], b[2], b[3], 1)
    local car = m.spr and A[m.spr] -- the dashboard's top view of this car, small, as the car glyph
    if car then jo:DrawSubTextureRGBA(tex, car[1], car[2], car[3], car[4], x - 10, y - 6, 20, 11, 1, 1, 1, 1) end
    local tm = getTextManager()
    local tw = math.max(tm:MeasureStringX(UIFont.Medium, m.name or ""), tm:MeasureStringX(UIFont.Small, m.dist or ""))
    local fm, fs = tm:getFontHeight(UIFont.Medium), tm:getFontHeight(UIFont.Small)
    map:drawRect(x + 18, y - fm, tw + 12, fm + fs + 4, 0.85, 1, 1, 1)
    map:drawText(m.name or "", x + 24, y - fm + 1, 0.12, 0.13, 0.15, 1, UIFont.Medium)
    map:drawText(m.dist or "", x + 24, y + 2, 0.29, 0.32, 0.36, 1, UIFont.Small)
    App.mapDrawn = (App.mapDrawn or 0) + 1
end

local mapRender, mapClose = ISWorldMap.render, ISWorldMap.close
function ISWorldMap:render(...)
    local r = mapRender(self, ...)
    local m = App.mapCar
    local bridge = T.MiniMapBridge
    if m and not (bridge and bridge.drawsWorld(m.pn, m.key)) then App.drawMapCar(self, m) end
    return r
end
function ISWorldMap:close(...)
    local m = App.mapCar
    App.mapCar = nil
    local r = mapClose(self, ...)
    if m then App.open(m.pn, { keyId = m.key, oid = m.oid, page = "location" }) end -- back to the page that opened the map
    return r
end

return App
