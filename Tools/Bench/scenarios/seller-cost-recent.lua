-- A sale's cost when another of your characters bought the items (user,
-- 2026-11-25): 9 Iridescent Pearls bought at Booty Bay by one character for
-- 7s 60c each, mailed and sold by another, were costed at the seller's own
-- pearls from weeks before (up to 58s): -2g 07s. The seller's own purchases
-- count only from the last 7 days; older, what any of your characters paid.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
local addon = bench.Login("Mysticmead", { db = db })
local PEARL = 990301
bench.AddItem(PEARL, "Bench Pearl", {})
local now = time()
local function Buy(qty, total, who, daysAgo)
    addon.ledger:addCost("Tailoring", "Bench Pearl", qty, total, "PURCHASE", PEARL)
    local e = GoldsmithDB.entries[#GoldsmithDB.entries]
    e.character, e.timestamp = who or e.character, now - (daysAgo or 0) * 86400
end
-- The seller's own: 9 bought 20 days ago at 50s each, long since used
Buy(9, 9 * 5000, nil, 20)
-- Another character's, today: 10 at 7s 60c
Buy(10, 7600, "Otherchar", 0)
local unit = addon:GetUnitCostBasis("Bench Pearl", 9, PEARL)
bench.Near("old purchases of the seller's: not this sale's cost", unit, 760, 1)

-- The seller's own recent ones still come first
Buy(9, 9 * 900, nil, 1)
unit = addon:GetUnitCostBasis("Bench Pearl", 9, PEARL)
bench.Near("the seller's own from yesterday: their price", unit, 900, 1)
bench.Done()
