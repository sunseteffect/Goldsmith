-- Forever: a recipe item's hover shows what crafting it pays today (user,
-- 2026-11-28, browsing Recipes at the AH: "when i hover a recipe can it
-- also show the profit to craft now?"). Plans: Heavy Mithril Helm (7990)
-- teaches 9970, saved under Not learned yet with its materials.
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local db = bench.LoadSaved()
db.foreverTest = true
local PLANS, HELM, LINEN = 7990, 7934, 2589
bench.AddItem(PLANS, "Plans: Heavy Mithril Helm", { stack = 1 })
bench.AddItem(HELM, "Heavy Mithril Helm", { stack = 1 })
bench.AddItem(LINEN, "Linen Cloth", {})
GoldsmithRecipeData = { recipes = { [9970] = { items = { PLANS } } }, items = {}, npcs = {}, quests = {} }
local addon = bench.Login("Mahdaxi Deeproot", { db = db })
addon:SetSetting("tooltips", "full")
bench.Check("the recipe is saved", (GoldsmithDB.recipes[9970] or GoldsmithDB.unlearned[9970]) ~= nil)

local lines = {}
GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
GameTooltip.NumLines = function() return #lines + 1 end
local function Hover(id)
    lines = {}
    for _, fn in ipairs(callbacks) do fn(GameTooltip, { id = id }) end
    return table.concat(lines, "\n")
end

local text = Hover(PLANS)
bench.Has("plans: cost to craft", text, "Cost to craft", true)
bench.Has("plans: profit", text, "Profit ", true)
local headers = 0
for _, l in ipairs(lines) do if l == "Goldsmith" then headers = headers + 1 end end
bench.Equal("one Goldsmith header", headers, 1)
bench.HasNot("not on an item that isn't a recipe", Hover(LINEN), "craft", true)
addon:SetSetting("tooltips", "off")
bench.HasNot("tooltips off: nothing", Hover(PLANS), "craft", true)
bench.Done()
