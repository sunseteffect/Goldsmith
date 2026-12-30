-- Crafts worth making to disenchant: judged by the dust, not by whether the
-- gear sells; tagged DE, with a filter; your own sales over TSM's sale rate
-- (user, 2026-12-29)
local bench = dofile(BENCH_DIR .. "bench.lua")
local BAR, HELM, BOOTS, CRAFT_HELM, CRAFT_BOOTS = 990701, 990702, 990703, 990801, 990802
local SOUL, ASTRAL, SHARD = 11083, 11082, 11084
local db = bench.LoadSaved()
db.foreverTest = true
db.disenchant, db.dealBuys, db.kept, db.lab, db.ignored = nil, nil, nil, nil, nil
db.settings = db.settings or {}
for _, k in ipairs({ "salvager", "disenchantEverywhere", "craftDisenchant", "minROI", "minLine" }) do db.settings[k] = nil end
local function Recipe(id, name, out)
    db.recipes[id] = { recipeID = id, name = name, outputName = name, outputItemID = out, outputQty = 1, outputMin = 1, outputMax = 1,
        profession = "Blacksmithing", skillLine = "Blacksmithing", reagents = { { itemIDs = { BAR }, names = { "Bench Bar" }, quantity = 1 } } }
    db.characters["Mysticmead-Sargeras"].knownRecipes[id] = true
end
Recipe(CRAFT_HELM, "Bench Leveling Helm", HELM)
Recipe(CRAFT_BOOTS, "Bench Fine Boots", BOOTS)
bench.AddItem(BAR, "Bench Bar", { stack = 20 })
bench.AddItem(HELM, "Bench Leveling Helm", { quality = 2, level = 28, classID = 4, sellPrice = 10, stack = 1 })
bench.AddItem(BOOTS, "Bench Fine Boots", { quality = 2, level = 28, classID = 4, sellPrice = 10, stack = 1 })
local addon = bench.Login("Mysticmead", { db = db, bags = {} })
addon:DisenchantDB()
GoldsmithDB.ownScan.prices[BAR] = { 500 }
local me = addon:CharKey()
GoldsmithDB.characters[me].professions = GoldsmithDB.characters[me].professions or {}
GoldsmithDB.characters[me].professions.Enchanting = { skill = 1 }
-- Boots sell for 50s; the helm hardly sells. 9s 85c disenchanted, 5s to make
local prices = { [BAR] = 500, [SOUL] = 433, [ASTRAL] = 1300, [SHARD] = 3200, [HELM] = 400, [BOOTS] = 5000 }
local rates = { [HELM] = 0.02, [BOOTS] = 0.6 }
local region, market, ah, rate = addon.GetRegionPrices, addon.GetMarketPrice, addon.GetAHPrice, addon.GetSaleRate
addon.GetRegionPrices = function(s, id) if prices[id] then return { sold = prices[id] } end return region(s, id) end
addon.GetMarketPrice = function(s, id) return prices[id] or market(s, id) end
addon.GetAHPrice = function(s, id) return prices[id] or ah(s, id) end
addon.GetSaleRate = function(s, id) if prices[id] then return rates[id] or 0.8 end return rate(s, id) end
addon.IsExpansionShown = function() return true end
addon.GetItemExpansion = function(s) return s:GetCurrentExpansion() end
addon.GetRecipeExpansion = addon.GetItemExpansion
addon:DataChanged()

local function Row(name)
    for _, item in ipairs(addon:GetCraftRows("All", { onlyMine = true, shownExpansions = true })) do
        if item.recipe.outputName == name then return item end
    end
end
local helm, boots = Row("Bench Leveling Helm"), Row("Bench Fine Boots")
bench.Check("both listed", helm ~= nil and boots ~= nil)
bench.Equal("the helm: to disenchant", helm and helm.info.exit and helm.info.exit.kind, "disenchant")
bench.Near("its profit counts that", helm and helm.info.profit, 985 - 500, 1)
bench.Equal("the helm: recommended, though it hardly sells", helm and helm.whyNot, nil)
bench.Equal("the boots: for the AH", boots and boots.info.exit, nil)
local make, why = addon:SuggestedBatch(GoldsmithDB.recipes[CRAFT_HELM], HELM, me)
bench.Equal("a batch of 20", make, 20)
bench.Has("and why", why, "disenchant", true)

-- Only pays with a Salvager: fine, and its cost isn't counted here
GoldsmithDB.settings.salvager = true
prices[BAR], GoldsmithDB.ownScan.prices[BAR] = 1100, { 1100 }
addon:DataChanged()
helm = Row("Bench Leveling Helm")
bench.Check("pays at a Salvager", helm and helm.info.profit and helm.info.profit > 0, helm and helm.info.profit)
local left = helm.info.profit
prices[279985] = math.floor(left * 30)
addon:DataChanged()
helm = Row("Bench Leveling Helm")
bench.Equal("recommended, whatever a Salvager costs", helm and helm.whyNot, nil)
bench.Near("and the profit is the same", helm and helm.info.profit, left, 0.01)
prices[279985] = nil
GoldsmithDB.settings.salvager = nil
prices[BAR], GoldsmithDB.ownScan.prices[BAR] = 500, { 500 }
addon:DataChanged()

-- The Crafts tab: the tag and the filter
local ui = GoldsmithDB.ui2
ui.craftsOnlyMine, ui.craftsGear, ui.profession, ui.craftsShow, ui.craftsSkillUp = true, "hide", "All", "all", nil
ui.craftsDisenchant = true
addon:ToggleWindow()
addon:ShowTab("crafts")
bench.Advance(5)
local text = table.concat(bench.Screen(), "\n")
bench.Has("filter: the box", text, "To disenchant", true)
bench.Has("filter: just the helm, even with Hide gear on", text, "\n1 craft\n", true)
ui.craftsDisenchant, ui.craftsGear = nil, nil
addon.RefreshWindow() bench.Advance(4)
bench.HasNot("unticked: not Filtered by it", table.concat(bench.Screen(), "\n"), "Filtered: To disenchant", true)

-- Settings > Suggestions > Crafts to disenchant off: crafts go by the AH
-- (user, 2026-12-30)
bench.Equal("on to start with", addon:Setting("craftDisenchant"), true)
ui.craftsDisenchant = true
GoldsmithDB.ownScan.prices[HELM] = { 400 }
addon:SetSetting("craftDisenchant", false)
bench.Advance(4)
helm = Row("Bench Leveling Helm")
bench.Equal("off: the helm isn't one to disenchant", helm and helm.info.exit, nil)
bench.Near("off: its profit is the AH's", helm and helm.info.profit, 400 * 0.95 - 500, 1)
local plan = addon:BuildPlan(GoldsmithDB.recipes[CRAFT_HELM], 1)
bench.Check("off: a plan too", plan and not plan.exit and (plan.profit or 0) < 0, plan and tostring(plan.profit))
bench.Check("off: a green still has its disenchant value", ((addon:DisenchantValue(HELM) or {}).value or 0) > 900)
text = table.concat(bench.Screen(), "\n")
bench.HasNot("off: no box, and a ticked one hides nothing", text, "To disenchant", true)
bench.HasNot("off: more than the helm shows", text, "\n1 craft\n", true)
addon:SetSetting("craftDisenchant", true)
bench.Advance(4)
helm = Row("Bench Leveling Helm")
bench.Equal("on again: to disenchant", helm and helm.info.exit and helm.info.exit.kind, "disenchant")
ui.craftsDisenchant = nil

-- Your own sales over TSM's rate
rates[SOUL] = 0.1
addon:DataChanged()
local full = prices[SOUL] * 0.95
bench.Near("TSM says it rarely sells: half", (addon:DisenchantMaterialValue(SOUL)), full / 2, 1)
bench.AddItem(SOUL, "Soul Dust", { stack = 20 })
for i = #GoldsmithDB.entries, 1, -1 do if GoldsmithDB.entries[i].item == "Soul Dust" then table.remove(GoldsmithDB.entries, i) end end
table.insert(GoldsmithDB.entries, { type = "REVENUE", item = "Soul Dust", itemID = SOUL, quantity = 2, totalCopper = 800, timestamp = time() - 100, id = 99990201 })
addon:DataChanged()
bench.Near("two sold: not proof yet", (addon:DisenchantMaterialValue(SOUL)), full / 2, 1)
table.insert(GoldsmithDB.entries, { type = "REVENUE", item = "Soul Dust", itemID = SOUL, quantity = 20, totalCopper = 8000, timestamp = time() - 90, id = 99990202 })
addon:DataChanged()
bench.Near("22 sold: full price", (addon:DisenchantMaterialValue(SOUL)), full, 1)
table.insert(GoldsmithDB.entries, { type = "COST", kind = "DEPOSIT", item = "Soul Dust", quantity = 60, totalCopper = 1, timestamp = time() - 80, id = 99990203 })
addon:DataChanged()
bench.Near("listed 60 for 22 sold: TSM's word again", (addon:DisenchantMaterialValue(SOUL)), full / 2, 1)
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
