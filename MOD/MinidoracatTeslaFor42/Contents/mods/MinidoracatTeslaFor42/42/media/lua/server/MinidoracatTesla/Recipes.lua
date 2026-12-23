-- The Tesla recipes are AutoLearnAny Electricity or MetalWelding, the high voltage batteries AutoLearnAll Electricity
-- and Mechanics (scripts/recipes/MinidoracatTesla_recipes.txt). On a
-- dedicated server vanilla keeps the two copies of a character's known recipes apart (E2E craft-chargers-mp:
-- tesla-craftmp-1030b, and after a relog tesla-craftmp-relog-1030a):
-- * the client learns them at login (IsoWorld.java:2424 checkAutoLearn on the local player); the server only on a
--   level-up (server/XpSystem/XpUpdate.lua:197-198). A character who had the level before this MOD was added knows
--   them on the client only: the window lets them craft, the action runs, and the server's perform refuses
--   (CraftRecipeManager.java:348, CraftRecipeData.java:490-509): nothing used, nothing made.
-- * a level-up learns them on the server only and nothing sends the list (SyncPlayerFieldsPacket PF_Recipes is sent
--   only by ISResearchRecipe / ISReadABook): the window says "not learned" until the next login.
-- Only this MOD's recipes, one by one (CraftRecipe.checkAutoLearnAnySkills / checkAutoLearnAllSkills: not known yet,
-- skill reached, Inventive one level less; CraftRecipe.java:862-927), as AutoDrive's MDAD_Server.lua onRecipeRescan: the global
-- ScriptManager.checkAutoLearn would also teach other MODs' recipes.
if not isServer() then return end
require "Entity/TimedActions/ISHandcraftAction"
require "MinidoracatTesla/Core"

local T = MinidoracatTesla
local RECIPES = { "MinidoracatTesla_MakeWallConnector", "MinidoracatTesla_MakeMobileConnector", "MinidoracatTesla_MakeDriveUnitParts",
    "MinidoracatTesla_MakeSupercharger", "MinidoracatTesla_MakeArmorInner", "MinidoracatTesla_MakeArmorOuter",
    "MinidoracatTesla_MakeFridge", "MinidoracatTesla_MakeRoofRack", "MinidoracatTesla_MakeRoofRackDeck",
    "MinidoracatTesla_MakeRoofRackBed", "MinidoracatTesla_MakeHitchRack", "MinidoracatTesla_MakeRoofRackCybercab",
    "MinidoracatTesla_MakeRoofRackRoadster", "MinidoracatTesla_MakeRoofRackRoadster2", "MinidoracatTesla_MakeRoofRackSemi",
    "MinidoracatTesla_MakeModelYBattery", "MinidoracatTesla_MakeModel3Battery", "MinidoracatTesla_MakeModelYLBattery",
    "MinidoracatTesla_MakeModelSBattery", "MinidoracatTesla_MakeModelXBattery", "MinidoracatTesla_MakeCybertruckBattery",
    "MinidoracatTesla_MakeRoadsterBattery", "MinidoracatTesla_MakeRoadster2Battery", "MinidoracatTesla_MakeCybercabBattery",
    "MinidoracatTesla_MakeSemiBattery",
    "MinidoracatTesla_ScrapBattery1", "MinidoracatTesla_ScrapBattery2", "MinidoracatTesla_ScrapBattery3",
    "MinidoracatTesla_ScrapBattery4", "MinidoracatTesla_ScrapBattery5" }
local OURS = {} -- exactly these names: a name prefix would also take another MOD's recipe named alike
for _, name in ipairs(RECIPES) do OURS[name] = true end

-- AutoLearnAny and AutoLearnAll: each does nothing on a recipe without that list (CraftRecipe.java:862-887)
local function learn(r, chr) r:checkAutoLearnAnySkills(chr); r:checkAutoLearnAllSkills(chr) end

-- the server half of a craft (NetTimedAction.java:95-104 -> ISHandcraftAction.lua:67-83), before vanilla rebuilds the
-- logic: learn this recipe if the level already gives it. A level too low learns nothing and complete() still refuses.
local serverStart = ISHandcraftAction.serverStart
function ISHandcraftAction:serverStart()
    local r = self.craftRecipe
    if r and OURS[r:getName()] and not self.character:isRecipeActuallyKnown(r) then
        learn(r, self.character)
        if self.character:isRecipeActuallyKnown(r) then T.log("craft " .. r:getName() .. ": learned on the server at use") end
    end
    return serverStart(self)
end

-- an Electricity, MetalWelding or Mechanics level-up (IsoGameCharacter.java:4810-4833): learn ours here too (not relying
-- on vanilla's handler running first) and send the list to that player (LuaManager.java:4273; the client adds what it
-- lacks, SyncPlayerFieldsPacket.java:86-93). Those three skills' levels only: a few packets per character, ever.
-- A recipe script not loaded (renamed in MinidoracatTesla_recipes.txt, replaced by another MOD) is an install problem:
-- logged once per name, not at every level-up.
local warned = {}
Events.LevelPerk.Add(function(owner, perk)
    if perk ~= Perks.Electricity and perk ~= Perks.MetalWelding and perk ~= Perks.Mechanics then return end
    local sm = getScriptManager()
    for _, name in ipairs(RECIPES) do
        local r = sm:getCraftRecipe(name)
        if r then
            learn(r, owner)
        elseif not warned[name] then
            warned[name] = true
            T.log("recipes: craftRecipe not found: " .. name)
        end
    end
    sendSyncPlayerFields(owner, 1)
end)
