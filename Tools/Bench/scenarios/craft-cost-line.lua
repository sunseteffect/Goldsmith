-- The profession window's "Your materials" line: one craft's total only
-- when a craft makes more than one (declutter S25, 2026-12-26: "5.00g
-- each (5.00g a craft)" said the same number twice)
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local one = { complete = true, cost = 50000, perCraft = 1, sellable = true, unitPrice = 80000 }
local first, second = addon.CraftCostLines(one)
bench.HasNot("makes one: no 'a craft' on the cost", first, "a craft", true)
bench.HasNot("makes one: no 'a craft' on the profit", second, "a craft", true)
bench.Has("makes one: each", first, addon:FormatMoney(50000) .. " each", true)
local five = { complete = true, cost = 50000, perCraft = 5, sellable = true, unitPrice = 20000 }
first, second = addon.CraftCostLines(five)
bench.Has("makes five: a craft's total", first, "(" .. addon:FormatMoney(50000) .. " a craft)", true)
bench.Has("makes five: profit a craft", second, "a craft)", true)
-- About 1.3 a craft (multicraft's average): still more than one
first = addon.CraftCostLines({ complete = true, cost = 13000, perCraft = 1.3, sellable = true, unitPrice = 20000 })
bench.Has("about 1.3: a craft's total", first, "a craft)", true)
bench.Done()
