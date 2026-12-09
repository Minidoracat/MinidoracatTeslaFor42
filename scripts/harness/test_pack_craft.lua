-- 高電壓電池製作（shared PackCraft.lua、scripts/recipes/MinidoracatTesla_recipes.txt）：失敗率與成品耐久的公式、
-- 拆解只收 0% 的電池、成品在發放之前就是最終耐久與 0 電量、失敗送一次 packCraft；腳本裡十款各一條製作、五條拆解、
-- 退料正好是材料的一半（向下取整、螺絲不退、退回的 12V 沒電）、OnCreate／OnTest 名稱解析得到函式。
local check = H.check
local T = MinidoracatTesla
local P = T.PackCraft
local RECIPES = "MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/scripts/recipes/MinidoracatTesla_recipes.txt"

local savedPerks, savedInstance, savedActions, savedSend = Perks, instanceItem, Actions, T.send
Perks = { Electricity = "Electricity", Mechanics = "Mechanics" }
local function chr(elec, mech, name)
    return { lv = { Electricity = elec, Mechanics = mech }, name = name or "crafter",
        getPerkLevel = function(self, p) return self.lv[p] end, getUsername = function(self) return self.name end,
        getPlayerNum = function() return 2 end }
end

H.section("pack craft: failure chance and condition by the levels above 7/7")
local okFormula = true
for _, c in ipairs({ { 7, 7, 25, 70 }, { 8, 8, 15, 80 }, { 9, 9, 5, 90 }, { 10, 9, 0, 95 }, { 10, 10, 0, 100 },
    { 10, 7, 10, 85 }, { 6, 6, 25, 70 } }) do
    local x = chr(c[1], c[2])
    if P.fail(x) ~= c[3] or P.cond(x) ~= c[4] then
        okFormula = false
        io.write("    ", c[1], "/", c[2], ": fail ", P.fail(x), " cond ", P.cond(x), "\n")
    end
end
check(okFormula, "7/7 25%/70, 8/8 15/80, 9/9 5/90, 10/9 0/95, 10/10 0/100, 10/7 10/85; 6/6 (a recipe book) as 7/7")

H.section("pack craft: dismantling takes a pack at 0% only, any other input passes")
local function item(full, cond) return { getFullType = function() return full end, getCondition = function() return cond end } end
check(P.dead(item("Base.Screwdriver", 100)) == true and P.dead(item("Base.MinidoracatTesla_ModelYBattery", 0)) == true
    and P.dead(item("Base.MinidoracatTesla_ModelYBattery", 1)) == false
    and P.dead(item("Base.MinidoracatTesla_SemiBattery", 80)) == false,
    "screwdriver passes, a 0% pack passes, 1% and 80% packs do not")

H.section("pack craft: the pack reaches the player already at its final condition, empty")
local handed, sent = {}, {}
local built = 0
instanceItem = function(full)
    built = built + 1
    local it = { full = full, cond = 100, cap = -1 }
    function it:setCondition(v) self.cond = v end
    function it:setItemCapacity(v) self.cap = v end
    function it:getCondition() return self.cond end
    return it
end
Actions = { addOrDropItem = function(c, it) handed[#handed + 1] = { c = c, it = it, cond = it.cond, cap = it.cap } end }
T.send = function(p, cmd, args) sent[#sent + 1] = { p = p, cmd = cmd, args = args } end
local function craft(name, c)
    handed, sent, built = {}, {}, 0
    P.make({ getRecipe = function() return { getName = function() return name end } end }, c)
end
local c77 = chr(7, 7)
H.setRand(0) -- ZombRand(100) = 0: fails at any chance above 0
craft("MinidoracatTesla_MakeModelYBattery", c77)
check(#handed == 1 and handed[1].it.full == "Base.MinidoracatTesla_ModelYBattery" and handed[1].c == c77
    and handed[1].cond == 0 and handed[1].cap == 0, "7/7 failed: one Model Y pack handed out at 0%, capacity 0")
check(#sent == 1 and sent[1].p == c77 and sent[1].cmd == "packCraft" and sent[1].args.pn == 2,
    "... and packCraft sent once to that player with its slot")
H.setRand(0.25) -- 25: not below 25
craft("MinidoracatTesla_MakeSemiBattery", c77)
check(#handed == 1 and handed[1].it.full == "Base.MinidoracatTesla_SemiBattery" and handed[1].cond == 70
    and handed[1].cap == 0 and #sent == 0, "7/7 roll 25: Semi pack at 70%, capacity 0, nothing sent")
H.setRand(0)
craft("MinidoracatTesla_MakeRoadster2Battery", chr(10, 10))
check(#handed == 1 and handed[1].cond == 100 and #sent == 0, "10/10 never fails, even on a roll of 0: 100%")
local none = true
for _, case in ipairs({ { "MinidoracatTesla_MakeWallConnector", c77 }, { "MinidoracatTesla_ScrapBattery2", c77 },
    { "MinidoracatTesla_MakeModelYBattery", nil } }) do
    craft(case[1], case[2])
    if built + #handed + #sent > 0 then none = false; io.write("    made something for ", case[1], "\n") end
end
check(none, "another recipe's name, or no character: nothing built, nothing handed out, nothing sent")
H.setRand(0.5)
Perks, instanceItem, Actions, T.send = savedPerks, savedInstance, savedActions, savedSend

H.section("pack craft: the client shows the failure over the player it is for")
do
    local dispatch = T.clientDispatch
    T.clientDispatch = true -- Net.lua: its handlers only, no second dispatcher
    dofile("MOD/MinidoracatTeslaFor42/Contents/mods/MinidoracatTeslaFor42/42/media/lua/client/MinidoracatTesla/Net.lua")
    T.clientDispatch = dispatch
    local function pl() return { sounds = {}, playSound = function(self, s) self.sounds[#self.sounds + 1] = s end } end
    local p0, p2, lines = pl(), pl(), {}
    local gsp, halo, gt = getSpecificPlayer, HaloTextHelper, getText
    getSpecificPlayer = function(n) return ({ [0] = p0, [2] = p2 })[n] end
    HaloTextHelper = { addBadText = function(p, t) lines[#lines + 1] = { p = p, t = t } end }
    getText = function(k) return k end
    T.ClientCommands.packCraft({ pn = 2 })
    check(#lines == 1 and lines[1].p == p2 and lines[1].t == "IGUI_MinidoracatTesla_PackCraftFail"
        and #p2.sounds == 1 and p2.sounds[1] == "FixingItemFailed" and #p0.sounds == 0,
        "slot 2: the red line and the failed-repair sound on player 3, none on player 1")
    lines = {}
    T.ClientCommands.packCraft({})
    check(#lines == 1 and lines[1].p == p0 and #p0.sounds == 1, "no slot: on player 1")
    lines = {}
    getSpecificPlayer = function() return nil end
    T.ClientCommands.packCraft({ pn = 1 })
    check(#lines == 0, "no such player: nothing shown, no error")
    getSpecificPlayer, HaloTextHelper, getText = gsp, halo, gt
end

H.section("pack craft: the recipe script")
local f = assert(io.open(RECIPES, "r"))
local src = f:read("*a"):gsub("/%*.-%*/", "")
f:close()
local blocks = {}
for name, body in src:gmatch("craftRecipe%s+([%w_]+)%s*(%b{})") do blocks[name] = body end
local function field(body, key) return body:match("\n%s*" .. key .. "%s*=%s*([^,\n]+)") end
local function amounts(part)
    local t = {}
    for n, it in part:gmatch("item%s+(%d+)%s+%[([%w%._]+)%]") do t[it] = tonumber(n) end -- inputs
    for n, it in part:gmatch("item%s+(%d+)%s+([%w%._]+)") do t[it] = t[it] or tonumber(n) end -- outputs
    local cb = part:match("item%s+(%d+)%s+tags%[base:carbattery%]")
    if cb then t["Base.CarBattery1"] = tonumber(cb) end
    return t
end
local okMake, okScrap, okHalf = true, true, true
local makeIn, scrapOf = {}, {}
-- the real packs: items with the pack tooltip (other tests add a fake one to T.Packs)
local packs, okPacks = {}, true
local fi = assert(io.open(RECIPES:gsub("recipes/MinidoracatTesla_recipes", "items/MinidoracatTesla_items"), "r"))
for short, body in fi:read("*a"):gmatch("item%s+MinidoracatTesla_(%w+)%s*(%b{})") do
    if body:find("Tooltip_MinidoracatTesla_Pack", 1, true) then
        packs[#packs + 1] = "Base.MinidoracatTesla_" .. short
        if not T.Packs[packs[#packs]] then okPacks = false end
    end
end
fi:close()
check(#packs == 10 and okPacks, "ten pack items, each with its kWh in T.Packs")
for _, full in ipairs(packs) do
    local short = full:sub(#"Base.MinidoracatTesla_" + 1)
    local b = blocks["MinidoracatTesla_Make" .. short]
    local ins = b and b:match("inputs%s*(%b{})")
    local outs = b and b:match("outputs%s*(%b{})")
    local skill = b and field(b, "SkillRequired")
    if not (b and outs and outs:find("item 1 " .. full, 1, true) and field(b, "Tags"):find("RemoveResultItems", 1, true)
        and field(b, "Tags"):find("CanBeDoneFromFloor", 1, true)
        and field(b, "OnCreate") == "MinidoracatTesla.PackCraft.make" and field(b, "AllowBatchCraft") == "false"
        and skill == "Electricity:7;Mechanics:7" and field(b, "AutoLearnAll") == skill and field(b, "NeedToBeLearn") == "true"
        and field(b, "Tooltip") == "Tooltip_MinidoracatTesla_MakePack"
        and ins:find("tags%[base:carbattery%] mode:destroy flags%[ItemCount%]")) then
        okMake = false
        io.write("    make recipe wrong: ", short, "\n")
    else
        makeIn[full] = amounts(ins)
    end
    local hits = 0
    for name, body in pairs(blocks) do
        local bi = name:match("^MinidoracatTesla_ScrapBattery%d$") and body:match("inputs%s*(%b{})")
        local line = bi and bi:match("[^\n]*" .. full:gsub("%p", "%%%0") .. "[;%]][^\n]*")
        if line then
            hits = hits + 1
            scrapOf[full] = body
            if not (line:find("mode:destroy flags%[AllowDestroyedItem%]") and field(body, "OnTest") == "MinidoracatTesla.PackCraft.dead"
                and field(body, "SkillRequired") == "Electricity:4" and field(body, "AutoLearnAny") == "Electricity:4"
                and field(body, "AllowBatchCraft") == "false" and field(body, "Tags"):find("CanBeDoneFromFloor", 1, true)
                and not field(body, "Tags"):find("RemoveResultItems", 1, true)) then okScrap = false end
        end
    end
    if hits ~= 1 then okScrap = false; io.write("    ", short, " in ", hits, " dismantle recipes\n") end
end
check(okMake, "each pack has one Make<pack> recipe: that output, RemoveResultItems + CanBeDoneFromFloor, OnCreate, no batch, 12V by count, 7/7 required = learned, tooltip")
check(okScrap, "each pack is in exactly one dismantle recipe, destroy + AllowDestroyedItem, OnTest dead, Electricity 4 required = learned, floor, no batch, no RemoveResultItems")
-- each dismantle gives back exactly floor(half) of every material the pack took except screws, summed over lines,
-- 12V as CarBattery1, and every CarBattery1 it gives is empty (HasNoUses)
for full, body in pairs(scrapOf) do
    local made, outs = makeIn[full], body:match("outputs%s*(%b{})")
    local got = {}
    for n, it in outs:gmatch("item%s+(%d+)%s+([%w%._]+)") do got[it] = (got[it] or 0) + tonumber(n) end
    local want = {}
    for it, n in pairs(made or {}) do
        if it ~= "Base.Screws" and n >= 2 then want[it] = math.floor(n / 2) end
    end
    for it in pairs(want) do got[it] = got[it] or 0 end
    for it, n in pairs(got) do
        if want[it] ~= n then
            okHalf = false
            io.write("    ", full, " gives back ", n, " ", it, ", want ", tostring(want[it]), "\n")
        end
    end
    for line in outs:gmatch("[^\n]*Base%.CarBattery1[^\n]*") do
        if not line:find("flags%[HasNoUses%]") then okHalf = false; io.write("    ", full, " gives back a charged 12V\n") end
    end
end
check(okHalf, "dismantling gives back half of each material its pack took, rounded down (12V as CarBattery1, empty; no screws)")
local okNames = true
for name, body in pairs(blocks) do
    for _, key in ipairs({ "OnCreate", "OnTest" }) do
        local fn = field(body, key)
        if fn then -- resolved as the engine does, table by table from the globals (LuaManager.java:1413-1445)
            local v = _G
            for part in fn:gmatch("[^%.]+") do v = type(v) == "table" and v[part] or nil end
            if type(v) ~= "function" then okNames = false; io.write("    ", name, " ", key, " ", fn, " unresolved\n") end
        end
    end
end
check(okNames, "every OnCreate / OnTest in the recipe script resolves to a function")
