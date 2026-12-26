-- Fixes from the declutter review (2026-12-25):
-- 1. ROI rounds the same way everywhere: the plan said 227% where the
--    Queue tab said 228%.
-- 2. In stock: a held item's "Cost you" counts AH listings too, as its
--    Break-even does: 27 Potion of Zealotry (5 more listed) cost 29.39g in
--    the hover and 27.75g in the Break-even column.
-- 3. Cheap materials: no "Appear after 5 days of price history" card when
--    weeks of history are saved and nothing is cheap.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
local addon = bench.Login("Mysticmead", { db = db })

-- 1. Rounded toward zero, so 14.9% never reads as a 15% minimum met
bench.Equal("227.6% shows 227%", addon:RoiText(227.6), "227%")
bench.Equal("14.9% shows 14%", addon:RoiText(14.9), "14%")
bench.Equal("-14.9% shows -14%", addon:RoiText(-14.9), "-14%")
bench.Equal("0% shows 0%", addon:RoiText(0), "0%")

-- 2. A crafted item held in bags and listed, from two crafts at different
-- costs: the older, dearer one is outside the bags-only count
local item = bench.HoldCrafted(addon)
bench.Check("something crafted to hold (what this tests)", item ~= nil)
if item then
    local unit = item.cost
    GoldsmithDB.craftLots[item.itemID] = {
        { name = item.name, qty = 3, time = time() - 20 * 86400, partial = false, unitCost = unit * 2 },
        { name = item.name, qty = 3, time = time() - 10 * 86400, partial = false, unitCost = unit },
    }
    GoldsmithDB.characters[addon.charKey].stock[item.itemID] = 3
    GoldsmithDB.characters[addon.charKey].auctions[item.itemID] = 3
    addon:DataChanged()
    local row
    for _, i in ipairs(addon:GetStockValue("All").items) do
        if i.itemID == item.itemID then row = i end
    end
    bench.Check("in stock", row ~= nil)
    if row then
        local breakEvenCost = addon:HeldCost(row)
        bench.Check("a break-even cost", breakEvenCost ~= nil)
        bench.Near("Cost you matches Break-even's cost", row.cost or 0, breakEvenCost or -1, 1)
        bench.Near("both count the listed ones too", row.cost or 0, unit * 1.5, 1)
    end
end

-- 3. History from weeks ago and no cheap materials: no card at all
GoldsmithDB.ui2.expansions = { [99] = true }
addon:DataChanged()
local deals, earliest = addon:GetDeals("All")
bench.Equal("nothing to show (every material filtered out)", #deals, 0)
bench.Check("history older than 5 days", earliest and earliest < date("%Y-%m-%d", time() - 5 * 86400))
addon:ToggleWindow()
bench.Advance(3)
addon:ShowTab("overview")
bench.Advance(8)
bench.HasNot("no waiting-on-history card", table.concat(bench.Screen(), "\n"), "Appear after", true)

bench.Done()
