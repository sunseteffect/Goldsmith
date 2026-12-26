-- Forever has no multicraft or resourcefulness: no hover mentions them
-- (user, 2026-12-26: Viridian Dye's item tooltip with Ctrl said "Base
-- recipe numbers (older recipes have no multicraft or resourcefulness)").
local bench = dofile(BENCH_DIR .. "bench.lua")
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })
addon:SetSetting("tooltips", "full")
local lines = {}
GameTooltip.AddDoubleLine = function(_, l, r) table.insert(lines, tostring(l) .. " " .. tostring(r)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
GameTooltip.NumLines = function() return #lines end
local checked = 0
for _, recipe in pairs(GoldsmithDB.recipes) do
    local id = recipe.outputItemID
    if checked < 5 and id and C_Item.GetItemNameByID(id) and addon:GetRecipeProfit(recipe, id) then
        lines = {}
        bench.world.modifiers.ctrl = true
        for _, fn in ipairs(callbacks) do fn(GameTooltip, { id = id }) end
        bench.world.modifiers.ctrl = nil
        local text = table.concat(lines, "\n")
        if text:lower():find("cost to craft now") then
            checked = checked + 1
            bench.HasNot("no multicraft text: " .. recipe.outputName, text:lower(), "multicraft", true)
        end
    end
end
bench.Check("item tooltips checked (what this tests)", checked > 0, tostring(checked))
bench.Done()
