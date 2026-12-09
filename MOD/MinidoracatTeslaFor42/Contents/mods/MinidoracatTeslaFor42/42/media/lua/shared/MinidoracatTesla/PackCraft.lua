-- High voltage battery crafting (shared: OnTest runs on both sides; OnCreate on the server, or in single player).
-- Recipes: scripts/recipes/MinidoracatTesla_recipes.txt, MinidoracatTesla_Make<Car>Battery and ..._ScrapBattery<n>.
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
T.PackCraft = T.PackCraft or {}
local P = T.PackCraft

-- levels above the recipes' SkillRequired (Electricity 7 + Mechanics 7), the two skills added up. Never below 0:
-- with a recipe book at hand vanilla lets a character one level short craft (CraftRecipeManager.java:360-375,
-- CraftRecipe.java:1484-1546); no such book exists, this is for another MOD adding one.
local function over(chr)
    return math.max(0, chr:getPerkLevel(Perks.Electricity) + chr:getPerkLevel(Perks.Mechanics) - 14)
end
function P.fail(chr) return math.max(0, 25 - 5 * over(chr)) end   -- % of crafts that end as a 0% battery
function P.cond(chr) return math.min(100, 70 + 5 * over(chr)) end -- condition of one that worked

-- OnTest of the dismantle recipes. Called for every input item, the tools too (CraftRecipeManager.java:782):
-- anything that is not a pack passes, a pack only at 0% condition.
function P.dead(item) return not T.Packs[item:getFullType()] or item:getCondition() <= 0 end

-- OnCreate of the Make<Car>Battery recipes. They carry the tag RemoveResultItems, as vanilla RipClothing
-- (CraftRecipeData.java:1346-1347): the engine makes no output, so the pack is made here and reaches the inventory or
-- the floor already at its final condition. Changing it after vanilla handed it out would need a second packet that
-- may arrive before the item does (ISHandcraftAction.lua:234-237; InventoryItem.setCondition sends nothing).
-- The product is the recipe's name without "Make": MinidoracatTesla_MakeModelYBattery -> Base.MinidoracatTesla_ModelYBattery.
-- The engine caches this function by name (LuaManager.java:1415-1417): swap P.fail, not P.make, to fix the outcome.
function P.make(data, chr)
    local short = data:getRecipe():getName():match("^MinidoracatTesla_Make(%w+)$")
    local full = short and "Base.MinidoracatTesla_" .. short
    if not (chr and full and T.Packs[full]) then return end
    local failed = ZombRand(100) < P.fail(chr)
    local item = instanceItem(full)
    item:setCondition(failed and 0 or P.cond(chr), false)
    item:setItemCapacity(0) -- empty: the tooltip's Capacity line reads 0 (InventoryItem.java:1077-1078)
    Actions.addOrDropItem(chr, item)
    T.log("craft " .. full .. ": " .. tostring(chr:getUsername()) .. " condition " .. item:getCondition())
    if failed then T.send(chr, "packCraft", { pn = chr:getPlayerNum() }) end
end
