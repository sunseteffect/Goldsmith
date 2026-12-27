-- Items declutter (user, 2026-12-27): S21 In stock's AH price column
-- hidden (Worth each is it after the cut; the hover gives it). S22 the item
-- page: two cost lines, the rest in the box's hover; Usual price and Sold
-- per day tiles only with data.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
GoldsmithDB.ui2.hiddenColumns = nil
addon:ToggleWindow()
addon:OpenItems({ inBags = true })
bench.Advance(3)
local view = addon:GetTabScreen("items").view
-- In stock's columns: checked in game (the bench doesn't lay out its header)

-- A crafted item you've made: its page
local target
for id, r in pairs(GoldsmithDB.recipes) do
    if not target and r.outputItemID and r.outputName and addon:GetRecipeProfit(r, r.outputItemID) then target = r end
end
bench.Check("a crafted item (what this tests)", target ~= nil)
if target then
    addon:OpenItem(target.outputName, target.outputItemID)
    bench.Advance(3)
    local screen = table.concat(bench.Screen(), "\n")
    bench.Has("Profit each now in sight", screen, "Profit each now", true)
    bench.HasNot("no Worst case in sight", screen, "Worst case", true)
    bench.HasNot("no Break-even, made now in sight", screen, "Break-even, made now", true)
    local page = view.page
    local shown = 0
    for _, t in ipairs(page.tiles) do if t:IsShown() then shown = shown + 1 end end
    bench.Check("3 to 5 tiles", shown >= 3 and shown <= 5, tostring(shown))
    if page.costTip then
        local lines = {}
        GameTooltip.AddDoubleLine = function(_, l, r) table.insert(lines, tostring(l) .. " " .. tostring(r)) end
        GameTooltip.AddLine = function(_, t) table.insert(lines, tostring(t)) end
        GameTooltip.NumLines = function() return #lines end
        page.costTip(GameTooltip)
        bench.Has("box hover titled", table.concat(lines, "\n"), "What it costs", true)
    end
end
bench.Done()
