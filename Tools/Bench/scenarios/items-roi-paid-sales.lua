-- Best ROI counts only sales that cost something (user, 2026-12-27: Light
-- Feather at 25,922%, 13 sold, nearly all looted: a looted sale counts at
-- no cost since 2026-12-25, and mixed in it made ROI huge). Checked on
-- the user's Forever data.
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Kaelith Deepthorn", { db = db })
-- Forever mode on the bench keeps retail's expansion: everything is "old"
addon.GetCurrentExpansion = function() return 0 end
addon.GetItemExpansion = function() return 0 end
addon.GetRecipeExpansion = function() return 0 end
addon:DataChanged()
local boards = addon:GetItemBoards("All", "all")
local list = boards and boards.roi or {}
bench.Check("Best ROI has items", #list > 0)
local lines = {}
for i, item in ipairs(list) do
    table.insert(lines, string.format("%d %s %.0f%% (%d paid of %d)", i, item.name, item.roi or 0, item.paidCount or 0, item.salesCount or 0))
end
bench.Log("%s", table.concat(lines, "\n"))
for _, item in ipairs(list) do
    if item.name == "Light Feather" then
        bench.Check("Light Feather not in the thousands", (item.roi or 0) < 2000, string.format("%.0f%%", item.roi or 0))
    end
end
bench.Check("every ranked item has 2+ sales that cost something", (function()
    for _, item in ipairs(list) do if (item.paidCount or 0) < 2 then return false end end
    return true
end)())
bench.Check("no row without a name", (function()
    for _, item in ipairs(list) do if item.name == "" then return false end end
    return true
end)())
bench.Done()
