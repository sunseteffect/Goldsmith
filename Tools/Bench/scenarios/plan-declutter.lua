-- The plan screen declutter (user, 2026-12-26): "about N made" only when
-- it differs from the crafts (S9); the mix bar is just Compare, the picked
-- mix in its hover (S10). S6 is in held-gap-explained.lua.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
addon:ToggleWindow()
addon:ShowTab("crafts")
bench.Advance(2)
local ps = addon:GetTabScreen("crafts").view.plan

-- A plain craft, then a tiered one with the mix bar
local plain, tiered
for id, r in pairs(GoldsmithDB.recipes) do
    if r.outputItemID and not plain and not (r.reagents and #r.reagents > 0 and r.reagents[1].quality) then plain = r end
end
GoldsmithDB.ui2.craftsOnlyMine, GoldsmithDB.ui2.profession, GoldsmithDB.ui2.craftsShow = nil, "All", "all"
addon.RefreshWindow()
bench.Advance(3)
local list = addon:GetTabScreen("crafts").view.list
for _, item in ipairs(list.items or {}) do
    if not tiered and item.tier and item.info and item.info.cost and not item.salvage then
        tiered = { item.recipe, item.info, item.charKey }
    end
end

if plain then
    addon:OpenCraftPlan(plain, nil, addon.charKey, nil, nil, 2)
    bench.Advance(3)
    local text = ps.crafts:GetText() or ""
    local plan = ps.plan or {}
    bench.Check("crafts line read", ps.crafts ~= nil)
    if plan.expectedOutput and plan.crafts and math.abs(plan.expectedOutput - plan.crafts) < 0.05 then
        bench.HasNot("same as crafts: no 'about N made'", text, "made", true)
    else
        bench.Check("differs: 'about N made'", text:find("made") ~= nil or plan.crafts == nil, text)
    end
end

bench.Check("a tiered craft (what this tests)", tiered ~= nil)
if tiered then
    addon:OpenCraftPlan(tiered[1], tiered[2], tiered[3], nil, nil, 1)
    bench.Advance(3)
    local screen = table.concat(bench.Screen(), "\n")
    bench.HasNot("no mix heading", screen:upper(), "WHY THIS MIX", true)
    bench.HasNot("no Picked line in sight", screen, "Picked: ", true)
    if ps.mixes:IsShown() then
        local lines = {}
        GameTooltip.AddDoubleLine = function(_, l, r) table.insert(lines, tostring(l) .. " " .. tostring(r)) end
        GameTooltip.AddLine = function(_, t) table.insert(lines, tostring(t)) end
        GameTooltip.NumLines = function() return #lines end
        ps.mixes.bar:GetScript("OnEnter")(ps.mixes.bar)
        bench.Has("Picked in the bar's hover", table.concat(lines, "\n"), "Picked: ", true)
    end
end

-- The Filtered marker: on the list, not on a plan (user, 2026-12-26)
GoldsmithDB.ui2.craftsOnlyMine = true
addon:ShowTab("crafts")
local cview = addon:GetTabScreen("crafts").view
if cview.plan:IsShown() then cview:ClosePlan() end
addon.RefreshWindow()
bench.Advance(3)
bench.Has("list filtered: marker shows", table.concat(bench.Screen(), "\n"), "Filtered: ", true)
if tiered then
    addon:OpenCraftPlan(tiered[1], tiered[2], tiered[3], nil, nil, 1)
    bench.Advance(3)
    bench.HasNot("on a plan: no marker", table.concat(bench.Screen(), "\n"), "Filtered: ", true)
    cview:ClosePlan()
    bench.Advance(3)
    bench.Has("back on the list: marker again", table.concat(bench.Screen(), "\n"), "Filtered: ", true)
end
bench.Done()
