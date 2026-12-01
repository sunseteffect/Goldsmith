-- What you mined and crafted cost you no gold: break-even counts only gold
-- you spent, as it does for what you mined and sell raw. 10 Mithril Bars
-- smelted from mined ore "posted at a loss of 57c each" at the ore's AH
-- price (user, Forever, 2026-11-30: "i mined the ore and i crafted the
-- bar"). What yours cost you still counts the ore at its price. Ore you
-- bought counts what you paid.
local bench = dofile(BENCH_DIR .. "bench.lua")
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local addon = bench.Login("Mysticmead")
local ORE, BAR = 990501, 990502
bench.AddItem(ORE, "Bench Ore", { stack = 200 })
bench.AddItem(BAR, "Bench Bar", { stack = 200 })
GoldsmithDB.reagents["Bench Ore"] = "Mining"
local recipe = { recipeID = 990503, profession = "Mining", outputItemID = BAR, outputName = "Bench Bar",
    outputQty = 1, outputMax = 1,
    reagents = { { quantity = 1, itemIDs = { ORE }, names = { "Bench Ore" } } } }
GoldsmithDB.recipes[recipe.recipeID] = recipe
bench.PinPrices(addon, { [ORE] = 1133, [BAR] = 1133 })
local lines = {}
GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
local function Hover(itemID, name)
    lines = {}
    local data = { id = itemID, lines = { { leftText = name } } }
    for _, fn in ipairs(callbacks) do fn(GameTooltip, data) end
    return table.concat(lines, "\n")
end
addon:SetSetting("tooltips", "full")

local function Smelt(n)
    for _ = 1, n do
        addon:RecordCraftLot(recipe, { itemID = BAR, quantity = 1 }, {})
    end
    addon:DataChanged()
end

-- 10 mined and smelted
bench.Check("mining recorded", addon:RecordGathered(ORE, 10))
bench.SetBags({ [ORE] = 10 })
bench.SetBags({ [ORE] = 0, [BAR] = 10 })
Smelt(10)
local lot = GoldsmithDB.craftLots[BAR][#GoldsmithDB.craftLots[BAR]]
bench.Equal("the bar's cost: the ore at its price", lot.unitCost, 1133)
bench.Equal("the gold it took: none", lot.cash, 0)
bench.Equal("posting screen: no break-even", addon:PostCost(BAR, "Bench Bar", 10), nil)
bench.Equal("yours cost you: the ore's price", (addon:GetOwnCost("Bench Bar", nil, BAR)), 1133)
bench.Equal("a sale's cost: unchanged", (addon:GetUnitCostBasis("Bench Bar", 10, BAR)), 1133)

-- Posted at 11s 33c: no "loss" line
bench.OpenAH()
local slot
for i = 1, C_Container.GetContainerNumSlots(0) do
    local info = C_Container.GetContainerItemInfo(0, i)
    if info and info.itemID == BAR then slot = i break end
end
C_AuctionHouse.PostCommodity(ItemLocation:CreateFromBagAndSlot(0, slot), 2, 10, 1133)
bench.Advance(1)
bench.HasNot("posted at the AH price: no loss line", bench.Chat(), ": a loss of ")
bench.CloseAH()

-- The item page and the tooltip: no break-even, like mined ore
local d = addon:GetItemDetails("Bench Bar", BAR)
bench.Equal("item page: no break-even", d and d.breakEven, nil)
bench.Check("item page: made from what you gathered", d and d.freeMade)
local tip = Hover(BAR, "Bench Bar")
bench.HasNot("tooltip: no break-even", tip, "[Bb]reak%-even on yours", false)
bench.Has("tooltip: yours cost you", tip, "[Yy]ours cost you", false)

-- Ore bought at 10s: the bars smelted from it took 10s each
bench.SetBags({ [ORE] = false, [BAR] = false })
addon.ledger:addCost("Mining", "Bench Ore", 5, 5000, "PURCHASE", ORE, { timestamp = time() + 60 })
bench.SetBags({ [ORE] = 5 })
bench.SetBags({ [ORE] = 0, [BAR] = 5 })
Smelt(5)
-- The first 10 sold: these 5 are all you hold
GoldsmithDB.characters[addon.charKey].stock[BAR] = 5
addon:DataChanged()
lot = GoldsmithDB.craftLots[BAR][#GoldsmithDB.craftLots[BAR]]
bench.Equal("bought ore: the gold it took", lot.cash, 1000)
bench.Equal("posting screen: what you paid", addon:PostCost(BAR, "Bench Bar", 5), 1000)
d = addon:GetItemDetails("Bench Bar", BAR)
bench.Near("item page: break-even on what you paid", d and d.breakEven, 1000 / 0.95, 1)
bench.Has("tooltip: break-even on what you paid", Hover(BAR, "Bench Bar"), "[Bb]reak%-even on yours " .. (addon:FormatMoney(1053):gsub("%.", "%%.")), false)

-- Lots saved before: their cost, as before
GoldsmithDB.craftLots[BAR] = { { unitCost = 1133, qty = 5, time = time(), name = "Bench Bar", char = addon.charKey } }
addon:DataChanged()
bench.Equal("old lots: their cost", addon:PostCost(BAR, "Bench Bar", 5), 1133)
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
