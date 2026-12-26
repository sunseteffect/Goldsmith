-- A cooldown craft that isn't ready isn't a to-do (user, Forever,
-- 2026-12-21: "this is saying that mooncloth is a todo? but the cooldown is
-- next in 19h?"). Mordraxia's Mooncloth came in as a best craft, without the
-- "cd" mark ready cooldowns get. Waiting: off Best crafts, Worth a try and
-- the to-do. Ready: on the to-do as a cooldown craft.
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
db.foreverTest = true
-- Forever's expansion: the bench's retail one prunes vanilla cooldowns as older
GetServerExpansionLevel = function() return 0 end
GetExpansionLevel = function() return 0 end
local MOONCLOTH = 18560
local MORDRAXIA = "Mordraxia Deepgrave-CAMWOW US1 Realm 3 PvE"
local c = db.characters[MORDRAXIA]
if not (c and db.recipes[MOONCLOTH]) then
    bench.Log("no Mordraxia or Mooncloth in the saved data: nothing to test")
    return bench.Done()
end
c.cooldowns = c.cooldowns or {}
c.cooldowns[MOONCLOTH] = { profession = "Tailoring", skillLine = "Tailoring", duration = 342000 }
-- On Liliana, as in the report: an alt's cooldown
local addon = bench.Login("Liliana Deepveil", { db = db })
local entry = GoldsmithDB.characters[MORDRAXIA].cooldowns[MOONCLOTH]

local function OnTodo()
    local t = addon:GetCharacterTodo("All")[MORDRAXIA]
    for _, item in ipairs(t and t.items or {}) do
        if item.recipe and item.recipe.recipeID == MOONCLOTH then return true, item.cooldown ~= nil end
    end
    return false, false
end
local function InList(list)
    for _, e in ipairs(list) do if e.recipe and e.recipe.recipeID == MOONCLOTH then return true end end
    return false
end
bench.Check("Mooncloth makes a profit", ((addon:GetRecipeProfit(GoldsmithDB.recipes[MOONCLOTH]) or {}).profit or 0) > 0)

-- 19 hours to go
entry.readyAt = time() + 19 * 3600
addon:DataChanged()
bench.Equal("waiting: not a best craft", InList(addon:GetBestCrafts("All", math.huge)), false)
bench.Equal("waiting: not worth a try", InList(addon:GetWorthATry("All")), false)
bench.Equal("waiting: not on the to-do", (OnTodo()), false)

-- Ready: on the to-do once, as a cooldown craft
entry.readyAt = time() - 60
addon:DataChanged()
local found, cd = OnTodo()
bench.Equal("ready: on the to-do", found, true)
bench.Equal("ready: as a cooldown craft", cd, true)
bench.Done()
