-- Stats: From AH flips, bought at one AH and sold at the other, each way on
-- the hover (user, 2026-12-27). Bought and sold at one AH stays reselling.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
db.lab, db.neutralBuysMarked = nil, nil
local addon = bench.Login("Mysticmead", { db = db })
local A, B, C = 990501, 990502, 990503
for id, n in pairs({ [A] = "Bench Flip A", [B] = "Bench Flip B", [C] = "Bench Flip C" }) do bench.AddItem(id, n, {}) end
local L, now = addon.ledger, time()
local function Agg()
    addon.dataVersion = (addon.dataVersion or 0) + 1
    local a, out = addon:GetLifetimeStats().agg, {}
    for _, k in ipairs({ "resales", "resaleProfit", "homeFlips", "homeFlipProfit", "homeFlipDeposits", "awayFlips", "awayFlipProfit" }) do out[k] = a[k] or 0 end
    return out
end
local was = Agg()
local function Buy(id, name, neutral)
    L:addCost("Unassigned", name, 2, 1000, "PURCHASE", id, neutral and { neutral = true } or nil).timestamp = now - 3600
end
Buy(A, "Bench Flip A", true) Buy(B, "Bench Flip B", false) Buy(C, "Bench Flip C", false)
L:addCost("Unassigned", "Bench Flip A", 2, 50, "DEPOSIT", A)
L:addRevenue("Unassigned", "Bench Flip A", 2, 3000, 1000, false, 0, "paid", A)
L:addRevenue("Unassigned", "Bench Flip B", 2, 1500, 1000, false, 0, "paid", B, { neutral = true })
L:addRevenue("Unassigned", "Bench Flip C", 2, 1200, 1000, false, 0, "paid", C)
local a = Agg()
bench.Equal("three resales in all", a.resales - was.resales, 3)
bench.Equal("neutral to home: one", a.homeFlips - was.homeFlips, 1)
bench.Equal("made 20s", a.homeFlipProfit - was.homeFlipProfit, 2000)
bench.Equal("its deposit", a.homeFlipDeposits - was.homeFlipDeposits, 50)
bench.Equal("home to neutral: one", a.awayFlips - was.awayFlips, 1)
bench.Equal("made 5s", a.awayFlipProfit - was.awayFlipProfit, 500)

-- Old purchases of a character parked at the neutral AH
GoldsmithDB.lab = {}
local old = L:addCost("Unassigned", "Bench Flip C", 1, 10, "PURCHASE", C)
old.character = "Benchparked"
for _ = 1, 10 do L:addCost("Unassigned", "Bench Flip C", 1, 1, "DEPOSIT", C, { neutral = true }).character = "Benchparked" end
local mine = L:addCost("Unassigned", "Bench Flip C", 1, 10, "PURCHASE", C)
mine.character = "Benchhome"
L:addCost("Unassigned", "Bench Flip C", 1, 1, "DEPOSIT", C).character = "Benchhome"
addon:MarkOldNeutralBuys()
bench.Equal("parked: bought there", old.neutral, true)
bench.Equal("at home: not", mine.neutral, nil)

addon:ToggleWindow()
addon:ShowTab("stats")
bench.Advance(5)
bench.Has("Stats has the row", table.concat(bench.Screen(), "\n"), "From AH flips", true)
bench.Done()
