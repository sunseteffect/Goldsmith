-- A sale of something no recipe of yours makes and Goldsmith never saw you
-- buy counts as loot: cost 0, in your profit (user, 2026-12-25: 52 sales of
-- world drops, recipes, pages and writs were left out, to be marked free
-- one by one). "I paid for this" puts one back to no cost known.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
GoldsmithDB.paidItems = nil

local name = "Bench World Drop of the Bear"
bench.Equal("break-even still has no cost", addon:GetUnitCostBasis(name), nil)
local cost, _, source = addon:SaleCostBasis(name)
bench.Equal("a sale's cost: nothing", cost, 0)
bench.Equal("as loot", source, "loot")

local before = addon:GetSummary("All", "today")
addon.ledger:addRevenue("Unassigned", name, 1, 2825, nil, nil, 70, nil, nil, {})
addon:DataChanged()
local s = addon:GetSummary("All", "today")
bench.Equal("not left out", s.unknownSales, before.unknownSales)
bench.Equal("in profit, all of it", s.profit - before.profit, 2825)
bench.Equal("counted as loot", (s.lootSales or 0) - (before.lootSales or 0), 1)
bench.Check("not an estimate", s.estimated == before.estimated)

local function Row()
    local rows = addon:GetHistory({ prof = "All", kind = "Sale", search = "bench world drop" })
    return rows[1]
end
local row = Row()
bench.Equal("History: cost from loot", row and row.costSource, "loot")
bench.Equal("History: all profit", row and row.profit, 2825)

-- "I paid for this": no cost known again, left out of profit
addon:SetPaidItem(name, true)
s = addon:GetSummary("All", "today")
bench.Equal("paid: left out again", s.unknownSales, before.unknownSales + 1)
row = Row()
bench.Equal("paid: History has no cost", row and row.cost, nil)
local noCost = addon:GetHistory({ prof = "All", noCost = true })
local listed = false
for _, r in ipairs(noCost) do if r.item == name then listed = true end end
bench.Check("paid: in the No cost known list", listed)

-- Undone: loot again
addon:SetPaidItem(name, false)
s = addon:GetSummary("All", "today")
bench.Equal("unmarked: loot again", s.unknownSales, before.unknownSales)

-- A new sale saved with loot as its cost (as the mailbox saves it)
local unit, partial, src = addon:SaleCostBasis(name, 1)
addon.ledger:addRevenue("Unassigned", name, 1, 1000, unit, partial, 0, src, nil, {})
addon:SetPaidItem(name, true)
local saved
for _, e in ipairs(addon.ledger:getAll()) do
    if e.item == name and e.totalCopper == 1000 then saved = e end
end
bench.Equal("paid: a saved loot cost is cleared", saved and saved.costBasis, nil)
addon:SetPaidItem(name, false)
bench.Done()
