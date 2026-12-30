-- Forever: a recipe with no known place says the What's Training? addon
-- lists more, only while it isn't running (user, 2026-12-30)
local bench = dofile(BENCH_DIR .. "bench.lua")
local HINT = "Download the What's Training? addon for more places."
local db = bench.LoadSaved()
db.foreverTest = true
db.unlearned = { [990301] = { recipeID = 990301, name = "Bench Mystery", outputName = "Bench Mystery", outputItemID = 990302,
    outputQty = 1, outputMin = 1, outputMax = 1, profession = "Blacksmithing", skillLine = "Blacksmithing", reagents = {} } }
db.recipeSources, db.trainerSkills = nil, nil
GoldsmithRecipeData, WhatsTraining_RecipeSourcesData = nil, nil
bench.AddItem(990302, "Bench Mystery")
local addon = bench.Login("Mysticmead", { db = db })
local function Lines()
    local t = { lines = {} }
    setmetatable(t, { __index = function() return function() end end })
    function t:AddLine(text) table.insert(self.lines, text or "") end
    function t:AddDoubleLine(l, r) table.insert(self.lines, (l or "") .. " | " .. (r or "")) end
    addon.WhereToLearnLines(t, db.unlearned[990301])
    return t.lines
end
bench.Has("no place known: says so", Lines(), "Not seen at a trainer or vendor", true)
bench.Has("and names the addon", Lines(), HINT, true)
WhatsTraining_RecipeSourcesData = { sources = {}, recipes = {} }
bench.HasNot("running: no hint", Lines(), HINT, true)
WhatsTraining_RecipeSourcesData = nil
addon.isForever = false
bench.HasNot("retail: no hint", Lines(), HINT, true)
bench.Done()
