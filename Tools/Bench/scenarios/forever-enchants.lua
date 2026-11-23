-- Forever has no enchant scrolls: an enchant goes on an item and makes
-- nothing, so Goldsmith waited for a scroll forever and none of 180
-- enchants showed anywhere (user, 2026-11-20). They're saved apart now and
-- listed on the Crafts tab with their material cost: for pricing one in
-- trade, and for the cheapest skill-ups. Not learned yet lists the ones
-- you can learn that still give skill, not only ones that make gold.
local bench = dofile(BENCH_DIR .. "bench.lua")
local CHAR = "Mysticmead"
local db = bench.LoadSaved()
WOW_PROJECT_ID = 18

-- Materials from a saved recipe, so their cost is known
local reagents
for _, r in pairs(db.recipes) do
    if r.reagents and #r.reagents > 0 and r.reagents[1].itemIDs and #r.reagents[1].itemIDs == 1 then
        reagents = r.reagents
        break
    end
end
bench.Check("a recipe's materials to use (what this tests)", reagents)

local LEARNED, UNLEARNED, OUT_OF_REACH, GREY = 990601, 990602, 990603, 990604
local NAMES = { [LEARNED] = "Enchant Bracer - Bench Stamina", [UNLEARNED] = "Enchant Boots - Bench Agility",
    [OUT_OF_REACH] = "Enchant Chest - Bench Health", [GREY] = "Enchant Cloak - Bench Defense" }
-- The level each turns grey: needs ~40, ~40, ~140, ~-10 (Needs = grey less 60)
local GRAY = { [LEARNED] = 100, [UNLEARNED] = 100, [OUT_OF_REACH] = 200, [GREY] = 50 }
C_TradeSkillUI.GetTradeSkillLineForRecipe = function(rid)
    if NAMES[rid] then return 333, "Enchanting", 333 end
end

local addon = bench.Login(CHAR, { db = db })
local c = GoldsmithDB.characters[addon.charKey]
c.professions.Enchanting = { skill = 60, maxSkill = 75 }
local slots = {}
for i, s in ipairs(reagents) do
    local list = {}
    for _, itemID in ipairs(s.itemIDs) do table.insert(list, { itemID = itemID }) end
    table.insert(slots, { required = true, quantityRequired = s.quantity, reagentType = 1,
        dataSlotIndex = i, slotIndex = i, reagents = list })
end
for id, name in pairs(NAMES) do
    bench.world.recipeInfo[id] = { recipeID = id, learned = id == LEARNED, name = name, craftable = true,
        categoryID = 0, maxTrivialLevel = GRAY[id], relativeDifficulty = id == LEARNED and 0 or nil }
    bench.world.schematics[id] = { recipeID = id, name = name, recipeType = Enum.TradeskillRecipeType.Enchant,
        quantityMin = 1, quantityMax = 1, reagentSlotSchematics = slots }
end
bench.OpenProfession("Enchanting")
bench.Advance(10)

bench.Check("learned enchant saved", GoldsmithDB.enchants[LEARNED] ~= nil)
bench.Check("not learned enchant saved", GoldsmithDB.enchants[UNLEARNED] ~= nil)
bench.Equal("no longer waits for a scroll", GoldsmithDB.pendingEnchants[LEARNED], nil)
bench.Equal("not a craft (those need an item)", GoldsmithDB.recipes[LEARNED], nil)
bench.Equal("its materials", GoldsmithDB.enchants[LEARNED] and #GoldsmithDB.enchants[LEARNED].reagents, #reagents)
bench.Equal("known by you", c.knownRecipes[LEARNED], true)
bench.Equal("skill-up color saved", c.skillUps and c.skillUps[LEARNED], 0)
bench.Check("who could learn it", GoldsmithDB.enchants[UNLEARNED].learners[addon.charKey])

local function Find(rows, id)
    for _, row in ipairs(rows) do if row.recipe.recipeID == id then return row end end
end
local learnedRow = Find(addon:GetEnchantRows("Enchanting", {}), LEARNED)
bench.Check("learned enchant is a row", learnedRow)
bench.Check("with its cost", learnedRow and learnedRow.info.cost and learnedRow.info.cost > 0)
bench.Equal("no profit (no AH price)", learnedRow and learnedRow.info.profit, nil)
bench.Check("never recommended", learnedRow and learnedRow.whyNot)
bench.Check("has its skill-up arrow", learnedRow and addon:SkillUpLabel(learnedRow) ~= "")
bench.Equal("not learned isn't in your crafts", Find(addon:GetEnchantRows("Enchanting", {}), UNLEARNED), nil)
local unlearnedRows = addon:GetEnchantRows("Enchanting", {}, true)
bench.Check("not learned is in Not learned yet", Find(unlearnedRows, UNLEARNED))
bench.Equal("learned isn't in Not learned yet", Find(unlearnedRows, LEARNED), nil)

-- Not learned yet keeps what you can learn now that still gives skill
local kept = addon:KeepWorthLearning(unlearnedRows)
bench.Check("learnable, gives skill: kept", Find(kept, UNLEARNED))
bench.Equal("needs more skill: left out", Find(kept, OUT_OF_REACH), nil)
bench.Equal("already grey: left out", Find(kept, GREY), nil)

-- The guess runs high for enchants, so every one was left out (user,
-- 2026-11-21). A trainer's number is saved by name: an enchant makes no item.
IsTradeskillTrainer = function() return true end
GetNumTrainerServices = function() return 1 end
GetTrainerServiceItemLink = function() return nil end
GetTrainerServiceInfo = function() return NAMES[OUT_OF_REACH], "", "available" end
GetTrainerServiceSkillReq = function() return "Enchanting", 70, true end
GetTrainerServiceCost = function() return 1200 end
UnitName = function(unit) if unit == "npc" then return "Bench Trainer" end return CHAR end
bench.Fire("TRAINER_SHOW")
bench.Equal("trainer's number saved by name", GoldsmithDB.trainerSkillByName[NAMES[OUT_OF_REACH]], 70)
local outRow = Find(unlearnedRows, OUT_OF_REACH)
bench.Has("row says the trainer's number", addon:SkillNeededLabel(outRow), "Needs 70", true)
bench.Equal("where to learn it", #addon:GetRecipeSources(outRow.recipe), 1)
bench.Check("10 more than you have: kept, coming up", Find(addon:KeepWorthLearning(unlearnedRows), OUT_OF_REACH))
GoldsmithDB.trainerSkillByName[NAMES[OUT_OF_REACH]] = 90
bench.Equal("30 more: left out", Find(addon:KeepWorthLearning(unlearnedRows), OUT_OF_REACH), nil)

-- The Crafts tab: All crafts lists it, its hover has the cost and no click
bench.CloseProfession()
local ui = GoldsmithDB.ui2
ui.craftsShow, ui.craftsOnlyMine, ui.profession, ui.craftsGear, ui.craftsSkillUp = "all", true, "Enchanting", nil, nil
ui.expansions = {}
for e = 0, 12 do ui.expansions[e] = true end
addon:ToggleWindow()
addon:ShowTab("crafts")
bench.Advance(3)
local view = addon:GetTabScreen("crafts").view
for _, child in ipairs({ view.list:GetChildren() }) do child:SetHeight(4000) end
view.list:Update()
local row
for _, r in ipairs(view.list.rows) do
    if r:IsShown() and r.data and r.data.recipe and r.data.recipe.recipeID == LEARNED then row = r end
end
bench.Check("listed under All crafts", row)
bench.Has("named", bench.Screen(), NAMES[LEARNED], true)
if row then
    local lines = {}
    local addLine, addDouble = GameTooltip.AddLine, GameTooltip.AddDoubleLine
    GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
    GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
    row:GetScript("OnEnter")(row)
    GameTooltip.AddLine, GameTooltip.AddDoubleLine = addLine, addDouble
    local tip = table.concat(lines, " | ")
    bench.Has("hover says it can't go on the AH", tip, "can't go on the AH", true)
    bench.Has("hover has its cost", tip, "Cost ", true)
    bench.Has("hover lists a material", tip, "    " .. (C_Item.GetItemNameByID(reagents[1].itemIDs[1]) or "?"), true)
    -- No page, plan or queue to open (Lua errors fail the scenario)
    row:Click("LeftButton")
    row:Click("RightButton")
    bench.Advance(1)
end

-- Recommended leaves it out
ui.craftsShow = "recommended"
addon.RefreshWindow()
bench.Advance(3)
bench.HasNot("not under Recommended", bench.Screen(), NAMES[LEARNED], true)
bench.Done()
