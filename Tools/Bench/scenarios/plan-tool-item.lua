-- An item the recipe needs placed nearby is in the plan once for the
-- whole batch: Viridian Dye needs a Fermenter, bought or made, that its
-- cost and Buy next left out (user, Forever, 2026-12-18).
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")

-- The tool: something a saved recipe makes and the plan can price.
-- The craft: another one-item recipe.
local toolRecipe, recipe
for _, r in pairs(GoldsmithDB.recipes) do
    if not toolRecipe and r.outputName and r.outputItemID then
        local probe = addon:BuildPlan(r, 1, false)
        if probe and probe.complete and probe.cost > 0 then toolRecipe = r end
    end
end
for _, r in pairs(GoldsmithDB.recipes) do
    if not recipe and toolRecipe and r ~= toolRecipe and r.outputName ~= toolRecipe.outputName
        and (r.outputQty or 1) == 1 then
        local probe = addon:BuildPlan(r, 5, false)
        if probe and probe.complete then recipe = r end
    end
end
if not (toolRecipe and recipe) then
    bench.Log("no two priced recipes: nothing to test")
    return bench.Done()
end
local toolID = addon:FindRecipeByOutput(toolRecipe.outputName).outputItemID

local function ToolNode(plan)
    for _, node in ipairs(plan.nodes) do
        if node.tool then return node end
    end
end

local plain = addon:BuildPlan(recipe, 5, false)
bench.Equal("no tools saved: nothing extra", ToolNode(plain), nil)

recipe.tools = { toolRecipe.outputName, "Bench Anvil" }
local five = addon:BuildPlan(recipe, 5, false)
local node = ToolNode(five)
bench.Check("the tool is a row", node ~= nil)
bench.Equal("it's the item that name makes", node and node.itemID, toolID)
bench.Equal("one for 5 crafts", node and node.need, 1)
bench.Check("in the cost", five.cost > plain.cost, string.format("%s vs %s", five.cost, plain.cost))
local ten = addon:BuildPlan(recipe, 10, false)
bench.Equal("still one for 10 crafts", ToolNode(ten) and ToolNode(ten).need, 1)
local others = 0
for _, n in ipairs(five.nodes) do if n.tool then others = others + 1 end end
bench.Equal("an Anvil (no item makes it) adds nothing", others, 1)

-- A queue: the first entry gets it, the next one doesn't
local pool = {}
local first = addon:BuildPlan(recipe, 5, false, nil, pool)
local second = addon:BuildPlan(recipe, 5, false, nil, pool)
bench.Check("queue: first entry has it", ToolNode(first) ~= nil)
bench.Equal("queue: second entry doesn't", ToolNode(second), nil)

-- One placed nearby: the game says it's met, nothing to get
local realRequirements = C_TradeSkillUI.GetRecipeRequirements
C_TradeSkillUI.GetRecipeRequirements = function(recipeID)
    if recipeID == recipe.recipeID then return { { name = toolRecipe.outputName, met = true } } end
    return realRequirements and realRequirements(recipeID) or {}
end
bench.Equal("placed nearby: not in the plan", ToolNode(addon:BuildPlan(recipe, 5, false)), nil)

-- Not saved yet, but the game says so with the profession open
recipe.tools = nil
C_TradeSkillUI.GetRecipeRequirements = function(recipeID)
    if recipeID == recipe.recipeID then return { { name = toolRecipe.outputName, met = false } } end
    return realRequirements and realRequirements(recipeID) or {}
end
bench.Check("not saved yet: the game's word counts", ToolNode(addon:BuildPlan(recipe, 5, false)) ~= nil)

C_TradeSkillUI.GetRecipeRequirements = realRequirements

-- Its name before the game has loaded the item: from a recipe you haven't
-- learned that makes it (the old-prices line said "item 279970", 2026-12-19)
GoldsmithDB.unlearned = GoldsmithDB.unlearned or {}
GoldsmithDB.unlearned[990002] = { outputItemID = 990001, outputName = "Bench Fermenter" }
addon.recipesVersion = (addon.recipesVersion or 0) + 1
bench.Equal("name from an unlearned recipe", addon:KnownItemName(990001), "Bench Fermenter")

-- Forever's Blacksmithing makes an item called "Anvil", but every town has
-- one: still a place to stand, never bought (user, 2026-12-23)
GoldsmithDB.unlearned[990004] = { outputItemID = 990003, outputName = "Anvil" }
addon.recipesVersion = (addon.recipesVersion or 0) + 1
recipe.tools = { "Anvil" }
bench.Equal("an Anvil some recipe makes: still nothing to buy", ToolNode(addon:BuildPlan(recipe, 5, false)), nil)
recipe.tools = nil
return bench.Done()
