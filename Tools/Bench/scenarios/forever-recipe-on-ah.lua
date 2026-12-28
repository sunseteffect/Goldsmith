-- Forever: Not learned yet's hover says what the recipe costs on the AH and
-- how many sold crafts pay for it (user, 2026-12-27)
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
db.unlearned = { [990001] = { recipeID = 990001, name = "Bench Potion", outputName = "Bench Potion", outputItemID = 990110,
    outputQty = 1, outputMin = 1, outputMax = 1, profession = "Alchemy", skillLine = "Alchemy", grayLevel = 180, learners = {},
    reagents = { { itemIDs = { 990120 }, names = { "Bench Herb" }, quantity = 1 } } } }
local addon = bench.Login("Mysticmead", { db = db })
GoldsmithRecipeData = { items = {}, npcs = {}, quests = {}, teach = { [990001] = 990101, [990002] = 990102 },
    recipes = { [990003] = { items = { 990103, 990104 } } } }
TSM_API = nil
addon.HasTSM = function() return false end
addon.HasAuctionator = function() return false end
addon.GetBlizzardDataTime = function() return nil end
addon:SetSetting("ahScan", true)
db = GoldsmithDB
db.searchPrices = {}
local function Scan(age) db.ownScan = { time = time() - age, prices = {
    [990101] = { 15000, 11995, 3 }, [990103] = { 50000, 50000, 1 }, [990104] = { 40000, 40000, 1 } } } end
local function Text(id, profit) return addon:RecipeOnAHText({ recipeID = id }, profit) end
local M = function(c) return addon:FormatMoney(c) end
Scan(600)
bench.Equal("lowest listing, rounded up", Text(990001, 3715), M(11995) .. ", pays off after 4 sold")
bench.Equal("no profit: price only", Text(990001, -5), M(11995))
bench.Equal("profit not known: price only", Text(990001), M(11995))
bench.Equal("none listed: nothing", Text(990002, 100), nil)
bench.Equal("not sold as an item: nothing", Text(990009, 100), nil)
bench.Equal("two items teach it: the cheaper", Text(990003, 40000), M(40000) .. ", pays off after 1 sold")
db.searchPrices = { [990101] = { price = 9000, time = time() } }
bench.Equal("a fresh search wins", Text(990001, 9000), M(9000) .. ", pays off after 1 sold")
db.searchPrices = {}
Scan(3 * 86400)
bench.Equal("an old scan: nothing", Text(990001, 100), nil)

-- On the hover, under the profit
Scan(600)
db.ownScan.prices[990110], db.ownScan.prices[990120] = { bench.Gold(9), bench.Gold(9), 50 }, { bench.Gold(1), bench.Gold(1), 50 }
bench.AddItem(990110, "Bench Potion", {}) bench.AddItem(990120, "Bench Herb", {})
db.unlearned[990001].learners[addon.charKey] = true
db.trainerSkill = { [990001] = 100 }
local c = db.characters[addon.charKey]
c.professions = c.professions or {}
c.professions.Alchemy = { skill = 100, maxSkill = 150 }
local ui = db.ui2
ui.expansions = {}
for e = 0, 12 do ui.expansions[e] = true end
ui.craftsShow, ui.craftsCanLearn, ui.profession, ui.craftsOnlyMine, ui.craftsGear = "unlearned", nil, "All", nil, nil
addon:DataChanged()
addon:ToggleWindow()
addon:ShowTab("crafts")
bench.Advance(5)
local crafts = addon:GetTabScreen("crafts").view
for _, child in ipairs({ crafts.list:GetChildren() }) do child:SetHeight(600) end
crafts.list:Update()
local lines = {}
GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
GameTooltip.NumLines = function() return #lines end
local profitAt, recipeAt
for _, row in ipairs(crafts.list.rows) do
    if row:IsShown() and row.data and row.data.recipe and row.data.recipe.recipeID == 990001 then
        lines = {}
        row:GetScript("OnEnter")(row)
        for i, l in ipairs(lines) do
            if l:find("^Profit each ") then profitAt = i end
            if l:find("^Recipe on the AH .*pays off after 1 sold") then recipeAt = i end
        end
    end
end
bench.Check("on the hover, right under the profit", profitAt and recipeAt == profitAt + 1, table.concat(lines, " | "))
bench.Done()
