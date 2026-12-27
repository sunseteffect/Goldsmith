-- A material made on another character has to be worth the trip (user,
-- 2026-12-27: Liliana made 1 Bolt of Woolen Cloth a few silver under the
-- AH, and the queue sat on "Made on Liliana"). It needs ALT_CRAFT_MARGIN
-- each and ALT_CRAFT_MIN over the plan; else it's bought, the row says
-- "cheaper on Liliana", and a pick still makes it there.
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
db.foreverTest = true
db.materialPicks = nil
local BOLT = 2997
local pants
for id, r in pairs(db.recipes) do if r.name == "Fine Leather Pants" then pants = id end end
local addon = bench.Login("Kaelith Deepthorn", { db = db })
addon.GetCurrentExpansion = function() return 0 end
addon.GetItemExpansion = function() return 0 end
addon.GetRecipeExpansion = function() return 0 end
if not pants or addon:KnowsRecipe(3865) then
    bench.Log("no Fine Leather Pants, or Kaelith tailors: nothing to test")
    bench.Done() return
end
-- Bolt prices: the craft on another character from its materials; set the
-- AH price around it
local function BoltNode(n)
    addon:DataChanged()
    local plan = addon:BuildPlan(GoldsmithDB.recipes[pants], n or 1, false)
    for _, node in ipairs(plan.nodes) do if node.itemID == BOLT then return node end end
end
local node = BoltNode()
local craft = node and node.options.craft
bench.Check("bolt can be crafted elsewhere", craft ~= nil and craft.maker ~= nil, craft and tostring(craft.maker))
if not (craft and craft.maker) then bench.Done() return end
local cost = craft.unit
local function SetAH(copper)
    GoldsmithDB.ownScan.prices[BOLT] = { copper, copper, 500 }
    GoldsmithDB.searchPrices, GoldsmithDB.orderBooks = {}, {}
end
-- 15% cheaper there: over the 10% for your own crafts, under the 25%
SetAH(math.floor(cost * 1.15))
node = BoltNode()
bench.Equal("15% cheaper elsewhere: bought", node.best.method, "Buy")
-- 40% cheaper but a few silver: still bought (under 1g over the plan)
SetAH(math.floor(cost * 1.4))
node = BoltNode()
local saving = (node.options.buy.unit - cost)
bench.Check("small saving", saving < 10000, tostring(saving))
bench.Equal("40% but under 1g: bought", node.best.method, "Buy")
bench.Check("the row knows it's cheaper there", node.altTooLittle == true)
-- Enough of them: the plan saves over 1g, so it's made there
local n = math.ceil(10000 / math.max(saving, 1)) + 1
node = BoltNode(n)
bench.Equal("40% and over 1g: made there", node.best.method, "Craft")
bench.Check("made on the other character", node.madeBy ~= nil)
-- Your pick wins
addon:RememberMaterialPick(BOLT, "Craft")
node = BoltNode()
bench.Equal("picked: made there", node.best.method, "Craft")
addon:RememberMaterialPick(BOLT, nil)
bench.Done()
