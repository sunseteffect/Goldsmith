-- The queue panel from the Queue tab: "Keep panel on screen" shows it
-- without opening a profession (user, 2026-12-26: "the only way to open
-- the queue widget is to open a profession ... add it to the queue
-- screen?"). The same as the panel's pin.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
GoldsmithDB.ui2.queuePinned = nil
addon:ClearQueue(addon.charKey)
local recipeID
for id, r in pairs(GoldsmithDB.recipes) do
    if r.profession and addon.char.knownRecipes and addon.char.knownRecipes[id] and not recipeID then recipeID = id end
end
bench.Check("a known recipe to queue", recipeID ~= nil)
addon:AddToQueue(addon.charKey, recipeID, 1)
addon:ToggleWindow()
addon:ShowTab("queue")
bench.Advance(3)
local screen = table.concat(bench.Screen(), "\n")
bench.Has("the box on the Queue tab", screen, "Keep panel on screen", true)
bench.Check("no panel yet", not addon:QueuePanelShown())
bench.Click("Keep panel on screen")
bench.Advance(2)
bench.Check("pinned", addon:QueuePanelPinned())
screen = table.concat(bench.Screen(), "\n")
bench.Check("the panel, profession closed", addon:QueuePanelShown())
bench.Click("Keep panel on screen")
bench.Advance(2)
bench.Check("unpinned", not addon:QueuePanelPinned())
screen = table.concat(bench.Screen(), "\n")
bench.Check("panel gone again", not addon:QueuePanelShown())
addon:ClearQueue(addon.charKey)
bench.Done()
