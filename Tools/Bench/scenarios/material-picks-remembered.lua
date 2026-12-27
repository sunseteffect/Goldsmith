-- A material's buy/craft pick is remembered for every plan, and crafting a
-- material has to save 10% over buying it (user, 2026-12-27, from
-- Blvckops on CurseForge: "instead of clicking each one to set to buy";
-- user: "even if they are the same price you are better of buying the bar
-- or bolt"). A pick that costs more shows in orange with a note.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
GoldsmithDB.materialPicks = nil
addon:ToggleWindow()
addon:ShowTab("crafts")
GoldsmithDB.ui2.craftsOnlyMine, GoldsmithDB.ui2.profession, GoldsmithDB.ui2.craftsShow = nil, "All", "all"
addon.RefreshWindow()
bench.Advance(3)
local view = addon:GetTabScreen("crafts").view
local ps = view.plan

-- A plan with a material that can be bought or crafted
local function Walk(nodes, fn)
    for _, n in ipairs(nodes or {}) do fn(n); Walk(n.children, fn) end
end
local found, recipeItem, checkedMargin = nil, nil, 0
for i, item in ipairs(view.list.items or {}) do
    if i > 60 or found then break end
    if item.recipe and not item.salvage then
        addon:OpenCraftPlan(item.recipe, item.info, item.charKey, nil, nil, 1)
        bench.Advance(3)
        Walk(ps.current and ps.current.nodes, function(n)
            local o = n.options
            if o and o.buy and o.craft and not o.craftHeld then
                checkedMargin = checkedMargin + 1
                if o.cheapest == o.craft and o.craft.unit * 1.1 >= o.buy.unit then
                    bench.Check("craft picked only when it saves 10%: " .. tostring(n.name), false,
                        string.format("craft %d, buy %d", o.craft.unit, o.buy.unit))
                end
                local top = false
                for _, t in ipairs(ps.current.nodes) do if t == n then top = true end end
                if not found and top and (n.toGet or 0) > 0 then found, recipeItem = n, item end
            end
        end)
    end
end
bench.Check("a material to buy or craft (what this tests)", found ~= nil, tostring(checkedMargin))
if found then
    local id = found.itemID
    local o = found.options
    -- Pick the way that isn't the cheapest, then open the plan again fresh
    local other = o.cheapest == o.buy and "Craft" or "Buy"
    addon:RememberMaterialPick(id, other)
    addon:OpenCraftPlan(recipeItem.recipe, recipeItem.info, recipeItem.charKey, nil, nil, 1)
    bench.Advance(12)
    local again
    Walk(ps.current.nodes, function(n) if n.itemID == id and not again then again = n end end)
    bench.Check("remembered in a new plan", again and again.options.override == other and again.options.remembered == true)
    bench.Check("its way is the pick", again and again.best == again.options[string.lower(other)])
    -- The row's * and orange and its hover note: checked in game (the
    -- bench lays the plan's list out without rows)
    addon:RememberMaterialPick(id, nil)
    addon:OpenCraftPlan(recipeItem.recipe, recipeItem.info, recipeItem.charKey, nil, nil, 1)
    bench.Advance(3)
    local back
    Walk(ps.current.nodes, function(n) if n.itemID == id and not back then back = n end end)
    bench.Check("forgotten: cheapest again", back and back.options.override == nil and back.best == back.options.cheapest)
    bench.Check("nothing saved", GoldsmithDB.materialPicks == nil)
end
bench.Done()
