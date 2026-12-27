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
bench.Has("makes five: profit a craft", second, " a craft (", true)
-- About 1.3 a craft (multicraft's average): still more than one
first = addon.CraftCostLines({ complete = true, cost = 13000, perCraft = 1.3, sellable = true, unitPrice = 20000 })
bench.Has("about 1.3: a craft's total", first, "a craft)", true)
-- The batch in the Create box and the ROI (user, 2026-12-26): 50s in,
-- 76s back after the cut, +26s each, 52%
local function Plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
first, second = addon.CraftCostLines({ complete = true, cost = 5000, perCraft = 1, sellable = true, unitPrice = 8000, crafts = 8 })
second = Plain(second)
bench.Has("8 in the box: the batch's profit", second, addon:FormatSignedMoney(2600 * 8) .. " for 8", true)
bench.Has("the ROI", second, "(52%)", true)
bench.HasNot("8 crafts of one: no 'crafts'", second, "crafts", true)
second = Plain(select(2, addon.CraftCostLines({ complete = true, cost = 5000, perCraft = 1, sellable = true, unitPrice = 8000 })))
bench.HasNot("1 in the box: no batch", second, " for ", true)
bench.Has("1 in the box: the ROI still", second, "(52%)", true)
second = Plain(select(2, addon.CraftCostLines({ complete = true, cost = 5000, perCraft = 5, sellable = true, unitPrice = 2000, crafts = 3 })))
bench.Has("makes five, 3 in the box: for 3 crafts", second, " for 3 crafts", true)
second = Plain(select(2, addon.CraftCostLines({ complete = true, cost = 5000, perCraft = 1, sellable = true, unitPrice = 4000, crafts = 2 })))
bench.Has("a loss: negative ROI", second, "(-24%)", true)
bench.Done()
