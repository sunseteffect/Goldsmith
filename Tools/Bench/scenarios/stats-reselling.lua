-- From reselling in Stats (user, 2026-11-25). Items one of your
-- characters bought on an AH and sold on one again (pearls bought at Booty
-- Bay, sold on the Horde AH) count apart from crafts and gathering, less
-- their deposits. Crafted, gathered and vendor-flipped ones don't.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
local addon = bench.Login("Mysticmead", { db = db })
local PEARL, SWORD, HERB = 990401, 990402, 990403
bench.AddItem(PEARL, "Bench Resold Pearl", {})
bench.AddItem(SWORD, "Bench Resold Sword", {})
bench.AddItem(HERB, "Bench Resold Herb", {})
local now = time()

local function Stats()
    addon.dataVersion = (addon.dataVersion or 0) + 1
    local a = addon:GetLifetimeStats().agg
    return { n = a.resales or 0, profit = a.resaleProfit or 0, deposits = a.resaleDeposits or 0,
             flips = a.flips or 0 }
end
local before = Stats()

local L = addon.ledger
local function Last() return GoldsmithDB.entries[#GoldsmithDB.entries] end
-- Another character bought 10 pearls yesterday
L:addCost("Jewelcrafting", "Bench Resold Pearl", 10, 7600, "PURCHASE", PEARL)
Last().character, Last().timestamp = "Otherchar", now - 86400
-- Posted (deposit 5s) and sold 9 for 1g, costed at what was paid
L:addCost("Jewelcrafting", "Bench Resold Pearl", 9, 500, "DEPOSIT", PEARL)
L:addRevenue("Jewelcrafting", "Bench Resold Pearl", 9, 10000, 6840, false, 500, "paid", PEARL)
-- A crafted sword: its deposit and sale aren't reselling
GoldsmithDB.craftLots[SWORD] = { { name = "Bench Resold Sword", qty = 1, time = now - 3600, cost = 15000 } }
L:addCost("Blacksmithing", "Bench Resold Sword", 1, 2000, "PURCHASE", SWORD)
Last().timestamp = now - 7200
L:addCost("Blacksmithing", "Bench Resold Sword", 1, 400, "DEPOSIT", SWORD)
L:addRevenue("Blacksmithing", "Bench Resold Sword", 1, 30000, 15000, false, 400, "crafted", SWORD)
-- A herb never bought: gathered, even costed at "paid"
L:addCost("Herbalism", "Bench Resold Herb", 5, 100, "DEPOSIT", HERB)
L:addRevenue("Herbalism", "Bench Resold Herb", 5, 2000, 1000, false, 100, "paid", HERB)
-- The last pearl to a vendor: a vendor flip
L:addRevenue("Jewelcrafting", "Bench Resold Pearl", 1, 900, 760, false, 0, "paid", PEARL, { vendor = true })

local after = Stats()
bench.Equal("one resale", after.n - before.n, 1)
bench.Equal("its profit: 1g less 68s 40c", after.profit - before.profit, 10000 - 6840)
bench.Equal("its deposit only", after.deposits - before.deposits, 500)
bench.Equal("the vendor sale stays a flip", after.flips - before.flips, 1)

-- A purchase after the sale doesn't make it a resale
L:addCost("Herbalism", "Bench Resold Herb", 5, 500, "PURCHASE", HERB)
Last().timestamp = now + 60
bench.Equal("bought after: still gathered", Stats().n - before.n, 1)
bench.Done()
