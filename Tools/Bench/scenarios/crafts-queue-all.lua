-- Queue all, on the list Best crafts right now opens (user, 2026-12-27:
-- "can we add functionality to add all from this screen?"): each craft at
-- its Make number; one already queued keeps its own.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
-- A few of this character's recipes are enough, and quick to work out
local known, few, n = nil, {}, 0
for key, c in pairs(db.characters) do if key:find("^Mysticmead") then known = c.knownRecipes end end
for id, r in pairs(db.recipes) do
    if known and known[id] and r.outputItemID and n < 25 then few[id], n = r, n + 1 end
end
if n >= 3 then db.recipes = few end
local addon = bench.Login("Mysticmead", { db = db })
addon.AllExpansionsShown = function() return true end
addon.IsExpansionShown = function() return true end
-- Any three of your crafts, one row each: prices don't matter here
local best, seen = {}, {}
for _, item in ipairs(addon:GetCraftRows("All", { allExpansions = true })) do
    if item.charKey == addon.charKey and item.recipe and not seen[item.recipe.recipeID] and #best < 3 then
        seen[item.recipe.recipeID] = true
        table.insert(best, { key = item.key, recipe = item.recipe, make = #best * 5 + 4 })
    end
end
bench.Check("has Best crafts to queue", #best >= 2, #best)
if #best < 2 then bench.Done() return end
local function Button(text)
    for _, f in ipairs(bench.wow.frames) do
        if f._text and f:IsVisible() and bench.wow.Strip(f._text):find(text, 1, true) then
            local b = f
            while b and not (b._scripts and b._scripts.OnClick) do b = b._parent end
            if b then return b end
        end
    end
end
addon:ClearQueue(addon.charKey)
addon:ToggleWindow()
addon:ShowTab("crafts")
bench.Advance(5)
bench.Check("the full list has no Queue all", Button("Queue all") == nil)
local keys, make = {}, {}
for _, c in ipairs(best) do keys[c.key] = true make[c.key] = c.make end
addon:OpenCrafts({ keys = keys, label = "Best crafts right now", make = make, sort = { key = "batch", descending = true } })
bench.Advance(5)
local button = Button("Queue all")
bench.Check("Queue all is there", button ~= nil)
if not button then bench.Done() return end
bench.Has("says how many", table.concat(bench.Screen(), "\n"), string.format("Queue all (%d)", #best))
button._scripts.OnClick(button, "LeftButton")
bench.Advance(5)
local queue = addon:GetQueue(addon.charKey) or {}
bench.Equal("all queued", #queue, #best)
local wrong = 0
for _, c in ipairs(best) do
    local found = false
    for _, e in ipairs(queue) do
        if e.recipeID == c.recipe.recipeID and e.quantity == c.make then found = true end
    end
    if not found then wrong = wrong + 1 end
end
bench.Equal("each at its Make number", wrong, 0)
bench.Has("then says so", table.concat(bench.Screen(), "\n"), "All queued")
-- One gone, another under way: only the missing one is queued
queue[1].quantity, queue[1].made = 7, 2
local kept = queue[1]
addon:RemoveQueueEntry(addon.charKey, queue[2])
addon.RefreshWindow()
bench.Advance(5)
bench.Has("one left to queue", table.concat(bench.Screen(), "\n"), "Queue all (1)")
button._scripts.OnClick(button, "LeftButton")
bench.Advance(5)
bench.Equal("queued again", #addon:GetQueue(addon.charKey), #best)
bench.Check("the one under way untouched", kept.quantity == 7 and kept.made == 2)
bench.Done()
