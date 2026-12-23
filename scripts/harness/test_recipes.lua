-- 專用伺服器補學本 MOD 配方（Recipes.lua）：伺服器開始製作時補學、電工、金屬焊接或機械升級時補學並送配方清單；
-- 只認本 MOD 的配方名稱（腳本裡每一條都認）、等級不夠不學、電池配方兩項都到才學（AutoLearnAll）、其他技能升級不送、
-- 單機與客戶端不包。
-- 升級件戰利品（Charging.lua C.UPGRADE_LOOT）：指定清單各一組、重載不疊加、比行動充電器稀有。
local check = H.check
local SRC = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/server/MinidoracatTesla/Recipes.lua"
local GLOBALS = { "Events", "ISHandcraftAction", "Perks", "getScriptManager", "sendSyncPlayerFields" }
local saved = {}
for _, g in ipairs(GLOBALS) do saved[g] = _G[g] end -- nil ones too: set back to nil at the end
local hooks = {} -- this file's events only: nothing it adds reaches later tests
Events = setmetatable({}, { __index = function(t, name)
    local e = { Add = function(fn) hooks[name] = hooks[name] or {}; table.insert(hooks[name], fn) end, Remove = function() end }
    rawset(t, name, e)
    return e
end })
local function fire(name, ...) for _, fn in ipairs(hooks[name] or {}) do fn(...) end end

local starts, RESULT = 0, {}
local function vanillaStart() starts = starts + 1; return RESULT end
Perks = { Electricity = "Electricity", MetalWelding = "MetalWelding", Mechanics = "Mechanics", Woodwork = "Woodwork" }
-- AutoLearnAny `perk` `need`: learns only once the character's level reaches it (CraftRecipe.java:862-872,890-905)
local asks = 0
local function recipe(name, need, perk)
    return { name = name, need = need, perk = perk or "Electricity", getName = function(self) return self.name end,
        checkAutoLearnAnySkills = function(self, c)
            asks = asks + 1
            if c[self.perk] >= self.need then c.known[self.name] = true end
        end,
        checkAutoLearnAllSkills = function() end } -- no AutoLearnAll list: does nothing (CraftRecipe.java:879)
end
-- AutoLearnAll Electricity 7 and Mechanics 7: learns only once both are reached (CraftRecipe.java:878-887,909-927)
local function packRecipe(name)
    return { name = name, getName = function(self) return self.name end, checkAutoLearnAnySkills = function() end,
        checkAutoLearnAllSkills = function(self, c)
            asks = asks + 1
            if c.Electricity >= 7 and c.Mechanics >= 7 then c.known[self.name] = true end
        end }
end
local byName = {}
for _, r in ipairs({ recipe("MinidoracatTesla_MakeWallConnector", 3), recipe("MinidoracatTesla_MakeMobileConnector", 2),
    recipe("MinidoracatTesla_MakeDriveUnitParts", 4), recipe("MinidoracatTesla_MakeSupercharger", 6),
    recipe("MinidoracatTesla_MakeArmorInner", 3, "MetalWelding"), recipe("MinidoracatTesla_MakeArmorOuter", 5, "MetalWelding"),
    recipe("MinidoracatTesla_MakeFridge", 4), recipe("MinidoracatTesla_MakeRoofRack", 4, "MetalWelding"),
    recipe("MinidoracatTesla_MakeRoofRackDeck", 4, "MetalWelding"),
    recipe("MinidoracatTesla_MakeRoofRackBed", 4, "MetalWelding"), recipe("MinidoracatTesla_MakeHitchRack", 4, "MetalWelding"),
    recipe("MinidoracatTesla_MakeRoofRackCybercab", 4, "MetalWelding"),
    recipe("MinidoracatTesla_MakeRoofRackRoadster", 3, "MetalWelding"),
    recipe("MinidoracatTesla_MakeRoofRackRoadster2", 3, "MetalWelding"),
    recipe("MinidoracatTesla_MakeRoofRackSemi", 4, "MetalWelding") }) do byName[r.name] = r end
for full in pairs(MinidoracatTesla.Packs) do
    local r = packRecipe("MinidoracatTesla_Make" .. full:sub(#"Base.MinidoracatTesla_" + 1))
    byName[r.name] = r
end
for i = 1, 5 do local r = recipe("MinidoracatTesla_ScrapBattery" .. i, 4); byName[r.name] = r end
getScriptManager = function() return { getCraftRecipe = function(_, n) return byName[n] end } end
local syncs = {}
sendSyncPlayerFields = function(p, flags) syncs[#syncs + 1] = { p = p, flags = flags } end
local function character(elec, weld, mech)
    return { Electricity = elec, MetalWelding = weld or 0, Mechanics = mech or 0, known = {},
        isRecipeActuallyKnown = function(self, r) return self.known[r:getName()] == true end }
end
local function start(c, r) return ISHandcraftAction.serverStart({ character = c, craftRecipe = r }) end
local wall, mobile, sc = byName.MinidoracatTesla_MakeWallConnector, byName.MinidoracatTesla_MakeMobileConnector,
    byName.MinidoracatTesla_MakeSupercharger
local inner, outer, fridge, rack, deck, bed = byName.MinidoracatTesla_MakeArmorInner, byName.MinidoracatTesla_MakeArmorOuter,
    byName.MinidoracatTesla_MakeFridge, byName.MinidoracatTesla_MakeRoofRack, byName.MinidoracatTesla_MakeRoofRackDeck,
    byName.MinidoracatTesla_MakeRoofRackBed
local packY, scrap2 = byName.MinidoracatTesla_MakeModelYBattery, byName.MinidoracatTesla_ScrapBattery2

H.section("recipes: the server learns this MOD's recipes its client already knows (dedicated server)")
H.stub("Entity/TimedActions/ISHandcraftAction")
ISHandcraftAction = { serverStart = vanillaStart }
H.side(false, true)
dofile(SRC)
local c, logs = character(3), #H.logLines
check(start(c, wall) == RESULT and starts == 1 and c.known[wall.name] == true,
    "a craft of ours the server has not learned, level reached: learned, then vanilla's serverStart (its result kept)")
check(#H.logLines == logs + 1 and H.logLines[#H.logLines]:find("learned on the server at use", 1, true) ~= nil,
    "... and logged once")
local low = character(1)
start(low, wall)
check(starts == 2 and not low.known[wall.name], "level too low: nothing learned, vanilla still runs (and refuses)")
local five = character(5)
start(five, sc)
check(starts == 3 and not five.known[sc.name], "Supercharger at Electricity 5: nothing learned (it needs 6)")
local six = character(6)
start(six, sc)
check(starts == 4 and six.known[sc.name] == true, "... at 6: learned, then vanilla's serverStart")
local n = asks
start(c, wall)
check(asks == n and starts == 5, "already learned: no learning asked")
local alike = recipe("MinidoracatTesla_MakeSomethingElse", 0) -- named like ours, not in the list
local other = recipe("Base.MakeSpearCrafted", 0)
start(c, alike)
start(c, other)
check(asks == n and not c.known[alike.name] and not c.known[other.name] and starts == 7,
    "another recipe, even one named like ours: never learned here")
check(start(c, nil) == RESULT and starts == 8, "no recipe: straight to vanilla")
local welder = character(0, 4)
start(welder, inner)
start(welder, outer)
start(welder, rack)
check(starts == 11 and welder.known[inner.name] == true and not welder.known[outer.name] and welder.known[rack.name] == true,
    "upgrade kits at Metal Welding 4: Reinforcement Kit and the roof rack learned at use, Bull Bar Kit (5) not")
local sparky = character(4)
start(sparky, fridge)
check(starts == 12 and sparky.known[fridge.name] == true, "Car Fridge at Electricity 4: learned at use")
local m6 = character(7, 0, 6)
start(m6, packY)
local m7 = character(7, 0, 7)
start(m7, packY)
check(starts == 14 and not m6.known[packY.name] and m7.known[packY.name] == true,
    "battery recipe (AutoLearnAll): Electricity 7 Mechanics 6 learns nothing, 7/7 learned at use")
local e4 = character(4)
start(e4, scrap2)
check(starts == 15 and e4.known[scrap2.name] == true, "dismantling a battery at Electricity 4: learned at use")

local p = character(2)
fire("LevelPerk", p, Perks.Woodwork)
check(#syncs == 0 and not p.known[mobile.name], "another skill's level-up: nothing learned here, nothing sent")
fire("LevelPerk", p, Perks.Electricity)
check(p.known[mobile.name] == true and not p.known[wall.name] and #syncs == 1 and syncs[1].p == p and syncs[1].flags == 1,
    "Electricity level-up: ours up to the level learned, the recipe list sent to that player")
local w = character(0, 5)
fire("LevelPerk", w, Perks.MetalWelding)
check(w.known[inner.name] == true and w.known[outer.name] == true and w.known[rack.name] == true
    and w.known[deck.name] == true and w.known[bed.name] == true and w.known.MinidoracatTesla_MakeHitchRack == true
    and w.known.MinidoracatTesla_MakeRoofRackCybercab == true and w.known.MinidoracatTesla_MakeRoofRackRoadster == true
    and w.known.MinidoracatTesla_MakeRoofRackRoadster2 == true and w.known.MinidoracatTesla_MakeRoofRackSemi == true
    and not w.known[fridge.name] and #syncs == 2 and syncs[2].p == w,
    "Metal Welding level-up: both armour kits and every car's racks learned, the list sent")
local m = character(7, 0, 7)
fire("LevelPerk", m, Perks.Mechanics)
check(m.known[packY.name] == true and m.known[byName.MinidoracatTesla_MakeSemiBattery.name] == true and #syncs == 3
    and syncs[3].p == m, "Mechanics level-up to 7 with Electricity 7: the battery recipes learned, the list sent")
local e76, e77 = character(7, 0, 6), character(7, 0, 7)
fire("LevelPerk", e76, Perks.Electricity)
fire("LevelPerk", e77, Perks.Electricity)
check(not e76.known[packY.name] and e77.known[packY.name] == true and #syncs == 5,
    "Electricity level-up: battery recipes learned at 7/7, not at Mechanics 6")
-- every craftRecipe of ours in the script is one Recipes.lua learns: a name left out of its list fails here
local f = assert(io.open("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/scripts/recipes/MinidoracatTesla_recipes.txt", "r"))
local okAll, nScript = true, 0
for name in f:read("*a"):gsub("/%*.-%*/", ""):gmatch("craftRecipe%s+(MinidoracatTesla_[%w_]+)") do
    nScript = nScript + 1
    local asked = false
    local probe = { getName = function() return name end, checkAutoLearnAnySkills = function() asked = true end,
        checkAutoLearnAllSkills = function() asked = true end }
    start(character(0), probe)
    if not asked then okAll = false; io.write("    not learned by Recipes.lua: ", name, "\n") end
end
f:close()
check(okAll and nScript == 30, "all 30 recipes in the script are learned on the server at use")
syncs = {}
byName.MinidoracatTesla_MakeDriveUnitParts = nil -- its script missing
logs = #H.logLines
fire("LevelPerk", p, Perks.Electricity)
fire("LevelPerk", p, Perks.Electricity)
check(#H.logLines == logs + 1 and #syncs == 2, "a recipe script not loaded: logged once, the list still sent")

H.section("recipes: SP and the MP client leave crafting alone")
for _, s in ipairs({ { false, false }, { true, false } }) do
    hooks.LevelPerk = nil
    ISHandcraftAction = { serverStart = vanillaStart }
    H.side(s[1], s[2])
    dofile(SRC)
    check(ISHandcraftAction.serverStart == vanillaStart and hooks.LevelPerk == nil,
        (s[1] and "MP client" or "SP") .. ": serverStart not wrapped, no LevelPerk hook")
end

H.side(false, true)
for _, g in ipairs(GLOBALS) do _G[g] = saved[g] end

H.section("upgrade kit loot")
local C = MinidoracatTesla.Charge
local INNER, OUTER, FRIDGE = "Base.MinidoracatTesla_ArmorInner", "Base.MinidoracatTesla_ArmorOuter", "Base.MinidoracatTesla_Fridge"
local RACK, DECK, BED = "Base.MinidoracatTesla_RoofRack", "Base.MinidoracatTesla_RoofRackDeck", "Base.MinidoracatTesla_RoofRackBed"
ProceduralDistributions = { list = {
    GarageMechanics = { items = { "CarBatteryCharger", 4, "Wrench", 10 } },
    MechanicSpecial = { items = { "ModernTire3", 0.5 } },
    CampingStoreCases = { items = { "Cooler", 20 } },
    CrateElectronics = { rolls = 4, items = {} },
    KitchenCutlery = { items = { "Fork", 10 } },
} }
H.fire("OnPostDistributionMerge")
H.fire("OnPostDistributionMerge") -- a reload must not stack our pairs
local L = ProceduralDistributions.list
local function weight(items, item)
    local n, wt = 0, nil
    for i = 1, #items - 1, 2 do if items[i] == item then n, wt = n + 1, items[i + 1] end end
    return n, wt
end
local gm = L.GarageMechanics.items
local ni, wi = weight(gm, INNER)
local no, wo = weight(gm, OUTER)
local nf, wf = weight(gm, FRIDGE)
local _, wm = weight(gm, C.LOOT_ITEM)
check(ni == 1 and no == 1 and nf == 1 and wi == 0.2 and wo == 0.1 and wf == 0.2 and wm == 2,
    "a garage: one pair of each kit, also after a reload, beside the Mobile Connector")
check(select(2, weight(L.MechanicSpecial.items, INNER)) == 0.5 and select(2, weight(L.MechanicSpecial.items, OUTER)) == 0.2
    and weight(L.MechanicSpecial.items, FRIDGE) == 0, "a mechanic's special shelf: armour only, the bull bar rarer")
check(select(2, weight(L.MechanicSpecial.items, RACK)) == 0.2 and select(2, weight(L.GarageMechanics.items, RACK)) == 0.1
    and weight(L.MechanicSpecial.items, DECK) == 0 and weight(L.GarageMechanics.items, DECK) == 0
    and weight(L.MechanicSpecial.items, BED) == 0 and weight(L.GarageMechanics.items, BED) == 0
    and weight(L.KitchenCutlery.items, RACK) == 0 and C.UPGRADE_LOOT[DECK] == nil and C.UPGRADE_LOOT[BED] == nil,
    "roof racks: one listed look (listed looks would each roll and each get the zombie-density bonus), mechanics and garages")
local HITCH = "Base.MinidoracatTesla_HitchRack"
local OTHERS = { "Base.MinidoracatTesla_RoofRackCybercab", "Base.MinidoracatTesla_RoofRackRoadster",
    "Base.MinidoracatTesla_RoofRackRoadster2", "Base.MinidoracatTesla_RoofRackSemi" }
local okOthers = select(2, weight(L.MechanicSpecial.items, HITCH)) == 0.2 and select(2, weight(L.GarageMechanics.items, HITCH)) == 0.1
for _, it in ipairs(OTHERS) do okOthers = okOthers and C.UPGRADE_LOOT[it] == nil and weight(L.MechanicSpecial.items, it) == 0 end
check(okOthers, "the other cars' racks: one more roll, only the hitch rack listed")
check(select(2, weight(L.CampingStoreCases.items, FRIDGE)) == 1 and weight(L.CampingStoreCases.items, INNER) == 0
    and select(2, weight(L.CrateElectronics.items, FRIDGE)) == 0.1, "camping and electronics: the fridge, no armour")
check(#L.KitchenCutlery.items == 2, "lists not chosen stay as they are")
local okRack = true
for name, wt in pairs(C.UPGRADE_LOOT[RACK]) do
    if C.UPGRADE_LOOT[FRIDGE][name] and wt > C.UPGRADE_LOOT[FRIDGE][name] then okRack = false end
end
check(okRack, "a rack (each fits one car) never above the fridge in a list both are in")

-- a fill's baskets: a third become platforms, a third become bed racks (ZombRand(3)), condition kept, nothing else touched
local savedInst = instanceof
instanceof = function(o, cls) return type(o) == "table" and rawget(o, "_class") == cls end -- Java isInstance, no Lua index
local function box(types, looted)
    local c = { _class = "ItemContainer", items = {} }
    local function add(t, cond) local it = { t = t, c = cond or 100 }
        function it:getCondition() return self.c end
        function it:setCondition(v, sound) self.c, self.sound = v, sound end
        table.insert(c.items, it); return it end
    for i, t in ipairs(types) do add(t, 40 + i) end
    function c:isHasBeenLooted() return looted == true end
    function c:contains(t) for _, it in ipairs(self.items) do if it.t == t then return true end end return false end
    function c:getAllType(t) local l = {}
        for _, it in ipairs(self.items) do if it.t == t then l[#l + 1] = it end end
        return { size = function() return #l end, get = function(_, i) return l[i + 1] end } end
    function c:DoRemoveItem(x) for i, it in ipairs(self.items) do if it == x then table.remove(self.items, i) return end end end
    function c:AddItem(t) return add(t) end
    return c
end
local function kinds(c) local n = {} for _, it in ipairs(c.items) do n[it.t] = (n[it.t] or 0) + 1 end return n end
H.setRand(0.5) -- ZombRand(3) = 1: every basket turns into a platform
local c = box({ RACK, "Base.Wrench", RACK })
H.fire("OnFillContainer", "garage", "crate", c)
local k = kinds(c)
check(k[DECK] == 2 and k[RACK] == nil and k["Base.Wrench"] == 1 and c.items[2].c == 41 and c.items[3].c == 43,
    "a fill's baskets turn into platforms on 1 with their condition, the wrench stays")
H.setRand(0.75) -- ZombRand(3) = 2: every basket turns into a bed rack
c = box({ RACK, RACK })
H.fire("OnFillContainer", "garage", "crate", c)
k = kinds(c)
check(k[BED] == 2 and k[RACK] == nil and c.items[1].c == 41 and c.items[2].c == 42,
    "on 2 a fill's baskets turn into bed racks with their condition")
H.setRand(0.25) -- ZombRand(3) = 0: kept
c = box({ RACK, RACK })
H.fire("OnFillContainer", "garage", "crate", c)
check(kinds(c)[RACK] == 2, "on 0 a basket stays a basket")
local okEven = true
for i = 0, 4 do -- ZombRand(5) = i: the hitch rack stays on 0, then each of the other four
    H.setRand((i + 0.5) / 5)
    c = box({ HITCH, RACK })
    H.fire("OnFillContainer", "garage", "crate", c)
    k = kinds(c)
    okEven = okEven and k[OTHERS[i] or HITCH] == 1 and (k[RACK] or 0) + (k[DECK] or 0) + (k[BED] or 0) == 1
end
check(okEven, "a fill's hitch rack turns evenly into any of the five other cars' racks, never into a Cybertruck's")
H.setRand(0.75) -- would swap to bed rack if not guarded
c = box({ RACK }, true)
H.fire("OnFillContainer", "garage", "crate", c)
check(kinds(c)[RACK] == 1, "loot respawn (hasBeenLooted): stored baskets stay as they are")
local hostile = setmetatable({}, { __index = function() error("indexed a distribution") end })
check(pcall(H.fire, "OnFillContainer", "Zombie Bag", "Bag_Schoolbag", hostile), "a distribution passed as the container is left alone")
instanceof = savedInst
H.setRand(0.5)
local okRare = true
for item, where in pairs(C.UPGRADE_LOOT) do
    for name, wt in pairs(where) do
        if wt >= 2 or (item == OUTER and wt > C.UPGRADE_LOOT[INNER][name]) then okRare = false end
    end
end
check(okRare, "every kit under the Mobile Connector's lowest store weight (2); the bull bar never above the inner kit")
ProceduralDistributions = nil
