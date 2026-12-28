-- Forever: where to learn a recipe, from the Goldsmith Recipes addon
-- (RecipeSources.lua; user, 2026-12-27: "i really like the recipes and skill
-- up info. add that to main"), and nothing about it without that addon
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
db.skillColors, db.skillSeen = nil, nil
db.lab = { skillColors = { [990001] = { yellow = 77 } }, skill = {} }
CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(self) return self.x, self.y end } end
C_Map.GetMapPosFromWorldPos = function(map, _, uiMapID)
    return uiMapID or (map == 1 and 1414 or 1415), uiMapID and CreateVector2D(0.66, 0.22) or CreateVector2D(0.5, 0.5)
end
C_Map.GetMapInfoAtPosition = function() return { mapID = 1446, name = "Tanaris" } end
local pinned
C_Map.SetUserWaypoint = function(point) pinned = point end
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end }
UnitFactionGroup = function() return "Horde" end
local addon = bench.Login("Mysticmead", { db = db })
local function Tip()
    local t = { lines = {} }
    function t:AddLine(text) table.insert(self.lines, text or "") end
    function t:AddDoubleLine(l, r) table.insert(self.lines, (l or "") .. " | " .. (r or "")) end
    return t
end
local recipe = { recipeID = 990001, name = "Bench Fish", profession = "Cooking", grayLevel = 300 }
local trained = { recipeID = 990002, name = "Bench Axe", profession = "Blacksmithing" }

GoldsmithRecipeData = nil
local loads = {}
C_AddOns = C_AddOns or {}
C_AddOns.LoadAddOn = function(name) table.insert(loads, name) end
local t = Tip()
bench.Check("no data addon: says nothing", not addon:RecipeWhereToLearn(t, recipe, false) and #t.lines == 0)
bench.Check("nor for a Forever recipe", not addon:RecipeWhereToLearn(t, { recipeID = 1249064 }, false) and #t.lines == 0)
bench.Equal("nor after the name", addon:RecipeSourceShort(recipe), nil)
bench.Check("nothing to pin", not addon:CanPinRecipe(recipe))
bench.Equal("skill: the guess", (addon:SkillNeeded({ unlearned = true, recipe = recipe })), "~240")
table.sort(loads)
bench.Equal("each data addon asked for once", table.concat(loads, " "), "GoldsmithRecipes WhatsTraining_RecipeSources")

GoldsmithRecipeData = {
    recipes = { [990001] = { items = { 1 } }, [990002] = { skill = 110, trainers = { { 11, 500 }, { 12, 400 } } } },
    items = { [1] = { name = "Recipe: Bench Fish", rank = 225, price = 16000, vendors = { { 10 } }, world = { 9, 27 } } },
    npcs = { [10] = { "Gikkix", "", 40, 40, 1, 100, 200 }, [11] = { "Hordie", "", 40, 40, 1, 100, 200, "H" },
        [12] = { "Allie", "", 40, 40, 0, 100, 200, "A" } },
    quests = {}, colors = { [990001] = { 260, 300 } } }
local _, needed, exact = addon:SkillNeeded({ unlearned = true, recipe = recipe })
bench.Equal("exact skill", needed, 225)
bench.Check("marked exact", exact == true)
bench.Check("says where", addon:RecipeWhereToLearn(t, recipe, false))
bench.Has("vendor, place and price", t.lines, "Vendor: Gikkix, Tanaris 66, 22 | 1g 60s", true)
bench.Has("world drop range", t.lines, "World drop, from mobs level 9-27", true)
bench.Equal("after the name", addon:RecipeSourceShort(recipe), "vendor in Tanaris")
t = Tip()
addon:RecipeWhereToLearn(t, trained, false)
bench.Has("your side's trainer", t.lines, "Trainer: Hordie", true)
bench.HasNot("not the other side's", t.lines, "Allie", true)
bench.Check("pins it", addon:PinRecipe(recipe) and pinned and pinned.m == 1446)
local L = addon:SkillLevels(recipe)
bench.Equal("yellow seen in the lab carries over", L.yellow, 77)
bench.Equal("grey", L.grey, 300)
bench.Done()
