-- The Profit tile's hover said "1 sale without cost data left out." but not
-- which one, and History can't filter for it (user, 2026-11-27: a Sage's
-- Circlet of the Eagle, loot). It now names them, newest first, 5 at most.
-- The names wait for Ctrl; the count always shows (user, 2026-12-25: the
-- list was "an eye sore").
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")

-- Sales nobody priced: no stored cost and no estimate. Marked "I paid for
-- this": unmarked, an item never bought counts as loot (cost 0) since
-- 2026-12-25 (loot-sales-free.lua)
GoldsmithDB.paidItems = {}
for _, letter in ipairs({ "A", "B", "C", "D", "E", "F", "G" }) do GoldsmithDB.paidItems["Bench Loot " .. letter] = true end
local function Sell(name)
    addon.ledger:addRevenue("Unassigned", name, 1, 2825, nil, nil, 70, nil, nil, {})
end
for _, name in ipairs({ "Bench Loot A", "Bench Loot B", "Bench Loot C", "Bench Loot D",
        "Bench Loot E", "Bench Loot F" }) do
    Sell(name)
end
Sell("Bench Loot B") -- again: now listed by this, its latest sale
Sell("Bench Loot G") -- newest
addon:DataChanged()

local s = addon:GetSummary("All", "today")
bench.Check("counts each sale", s.unknownSales >= 8, tostring(s.unknownSales))
bench.Equal("one name per item", s.unknownCounts["Bench Loot B"], 2)
bench.Equal("newest is last", s.unknownNames[#s.unknownNames], "Bench Loot G")

GoldsmithDB.ui2.dateRange = "today"
addon:ToggleWindow()
addon:ShowTab("overview")
bench.Advance(5)
local view = addon:GetTabScreen("overview").view
local lines = {}
local tooltip = {
    AddLine = function(_, t) table.insert(lines, tostring(t)) end,
    AddDoubleLine = function(_, l, r) table.insert(lines, tostring(l) .. " " .. tostring(r)) end,
}
view.tiles[1].tooltip(tooltip)
bench.Show(lines)
local text = table.concat(lines, "\n")
bench.Has("the count", text, "sales left out, no cost known")
bench.HasNot("names wait for Ctrl", text, "Bench Loot G")
bench.HasNot("hint waits for Ctrl", text, "mark it free")

-- Ctrl held: which ones, and how to fix them
local ctrl = IsControlKeyDown
IsControlKeyDown = function() return true end
lines = {}
view.tiles[1].tooltip(tooltip)
IsControlKeyDown = ctrl
text = table.concat(lines, "\n")
bench.Has("header", text, "left out, no cost known:")
bench.Has("newest first", text, "left out, no cost known:\n  Bench Loot G\n  Bench Loot B x2\n  Bench Loot F\n")
bench.HasNot("6th name not listed", text, "  Bench Loot A\n")
bench.Has("the rest counted", text, "  %+%d+ more", false)
bench.Has("how to fix", text, "right-click it in History and mark it free")
bench.Done()
