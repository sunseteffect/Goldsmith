-- One batch, one lot: Goldsmith keeps the last 30 lots of each item, and a
-- craft that makes one at a time (smelting) filled them with one batch.
-- 180 of 210 Mithril Bars smelted from ore at 10s 33c had no craft and
-- were costed at older bar purchases, 11s 13c (user, 2026-12-01: "the cost
-- i thought was 10s 33c"). Crafts of a batch at the same cost now share a
-- lot; a new cost, a pause of over 5 minutes or a suggested craft starts
-- a new one.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local ORE, BAR = 990601, 990602
bench.AddItem(ORE, "Bench Ore", { stack = 200 })
bench.AddItem(BAR, "Bench Bar", { stack = 200 })
local recipe = { recipeID = 990603, profession = "Mining", outputItemID = BAR, outputName = "Bench Bar",
    outputQty = 1, outputMax = 1,
    reagents = { { quantity = 1, itemIDs = { ORE }, names = { "Bench Ore" } } } }
GoldsmithDB.recipes[recipe.recipeID] = recipe
bench.PinPrices(addon, { [ORE] = 1033, [BAR] = 1135 })
-- Older bars bought at more, already used up
addon.ledger:addCost("Mining", "Bench Bar", 180, 180 * 1113, "PURCHASE", BAR)
bench.Advance(600)

local function Smelt(n)
    for _ = 1, n do
        addon:RecordCraftLot(recipe, { itemID = BAR, quantity = 1 }, {})
        bench.Advance(3)
    end
    addon:DataChanged()
end
Smelt(210)
local lots = GoldsmithDB.craftLots[BAR]
bench.Equal("210 smelted: one lot", #lots, 1)
bench.Equal("holding 210", lots[1].qty, 210)
bench.Equal("210 crafts", lots[1].crafts, 210)
bench.Equal("materials used add up", lots[1].used[ORE], 210)
bench.SetBags({ [BAR] = 210 })
bench.Near("yours cost you: the ore you smelted", (addon:GetOwnCost("Bench Bar", nil, BAR)), 1033, 1)

-- The ore's price moves: a new lot
bench.PinPrices(addon, { [ORE] = 1100, [BAR] = 1135 })
Smelt(5)
bench.Equal("new cost: a new lot", #lots, 2)
-- A pause of over 5 minutes: a new lot
bench.Advance(400)
Smelt(5)
bench.Equal("after a pause: a new lot", #lots, 3)
bench.Equal("its own count", lots[3].qty, 5)

-- History: one row for the batch and the 5 right after it (History groups
-- crafts 5 minutes apart), with every craft
addon.AllExpansionsShown = function() return true end
local rows = addon:GetHistory({ kind = "Craft", since = 0, prof = "All" }) or {}
local row
for _, r in ipairs(rows) do if r.itemID == BAR and r.qty == 215 then row = r end end
do
    bench.Check("History: one row for 215", row ~= nil)
    bench.Equal("its crafts", row and row.crafts, 215)
end
bench.Done()
