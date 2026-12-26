-- Clicking Profit on sales opens History with only the sales it leaves out
-- (no cost known), to mark loot free (user, 2026-12-25: "i don't see a
-- point in pointing it out if you can't do anything about it easily").
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")

-- Marked "I paid for this": unmarked, they'd count as loot (cost 0)
GoldsmithDB.paidItems = { ["Bench Loot A"] = true, ["Bench Loot B"] = true }
local function Sell(name)
    addon.ledger:addRevenue("Unassigned", name, 1, 2825, nil, nil, 70, nil, nil, {})
end
Sell("Bench Loot A")
Sell("Bench Loot B")
addon:DataChanged()

GoldsmithDB.ui2.dateRange = "today"
GoldsmithDB.ui2.historyKind = "Purchase" -- left over: must not hide them
addon:ToggleWindow()
addon:ShowTab("overview")
bench.Advance(5)
local tile = addon:GetTabScreen("overview").view.tiles[1]
local s = addon:GetSummary(GoldsmithDB.ui2.profession or "All", GoldsmithDB.ui2.range)
bench.Check("sales left out (what this tests)", s.unknownSales >= 2, tostring(s.unknownSales))
bench.Check("the tile can be clicked", tile.onClick ~= nil)
tile:GetScript("OnMouseUp")(tile, "LeftButton")
bench.Advance(8)
bench.Equal("History opened", addon:CurrentTab(), "history")
local view = addon:GetTabScreen("history").view
bench.Check("only sales with no cost", view.noCost == true)
bench.Equal("type filter cleared", GoldsmithDB.ui2.historyKind, nil)
local rows = view.list.items or {}
local names, others = {}, 0
for _, row in ipairs(rows) do
    if row.kind == "Sale" and not row.cost then names[row.item] = true else others = others + 1 end
end
bench.Check("Bench Loot A listed", names["Bench Loot A"] == true)
bench.Check("Bench Loot B listed", names["Bench Loot B"] == true)
bench.Equal("nothing else listed", others, 0)
bench.Equal("as many as the tile counts", #rows, s.unknownSales)

-- Marked free (the right-click "Got it for free"): it leaves the list
addon:SetFreeItem("Bench Loot A", true)
bench.Advance(8)
local left = false
for _, row in ipairs(view.list.items or {}) do
    if row.item == "Bench Loot A" then left = true end
end
bench.Check("marked free: gone from the list", not left)
addon:SetFreeItem("Bench Loot A", false)
bench.Done()
