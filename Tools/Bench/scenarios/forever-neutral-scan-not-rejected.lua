-- Forever: a neutral AH scan thrown away as short against the faction
-- AH's count (GitHub #9, tflo, 2026-12-22: "Neutral AH: no scan yet", then
-- "scan not used: 5,050 of ~7,414 items", every time; AHDB saw 5,051 items
-- there, so the scan was right). Two fixes: the neutral AH's counts stay
-- apart even with no realm name known (ScanGroup gave nil for both AHs),
-- and with no scan kept for an AH, one with items is used, not dropped
-- for "the last scan (none)".
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })

UnitExists = function(u) return u == "player" or u == "npc" end
UnitFactionGroup = function(u) if u == "npc" then return nil end return "Horde" end
local function Results(n, price)
    local results = {}
    for i = 1, n do
        results[i] = { itemKey = { itemID = 300000 + i, battlePetSpeciesID = 0 }, minPrice = price, totalQuantity = 5 }
    end
    return results
end
local results = {}
C_AuctionHouse.GetBrowseResults = function() return results end
C_AuctionHouse.HasFullBrowseResults = function() return true end

-- 1. No realm name known: the faction AH's counts saved under no group
local realGroup = addon.RealmGroup
addon.RealmGroup = function() return nil end
GoldsmithDB.scanItemsSeen = { { method = "full", items = 6800, time = time() } }
GoldsmithDB.scanFail, GoldsmithDB.neutralScan = nil, nil
GoldsmithDB.lastFullRequest = time() -- full scan used: pages
results = Results(120, 25000)
bench.OpenAH()
bench.Check("at the neutral AH", addon:AtNeutralAH())
bench.Advance(4)
bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
bench.Advance(1)
bench.Equal("no realm: neutral scan used", GoldsmithDB.neutralScan and GoldsmithDB.neutralScan.items, 120)
bench.Check("no realm: not short", GoldsmithDB.scanFail == nil,
    GoldsmithDB.scanFail and (tostring(GoldsmithDB.scanFail.items) .. " of " .. tostring(GoldsmithDB.scanFail.usual)))
bench.CloseAH()
addon.RealmGroup = realGroup

-- 2. A neutral count somehow higher than this scan, and no neutral scan
-- kept: used anyway (nothing better to keep)
GoldsmithDB.scanItemsSeen = { { group = addon:RealmGroup() .. "|neutral", method = "page", items = 6800, time = time() } }
GoldsmithDB.scanFail, GoldsmithDB.neutralScan = nil, nil
results = Results(120, 25000)
bench.Chat()
bench.OpenAH()
bench.Advance(4)
bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
bench.Advance(1)
bench.Equal("none kept: scan used", GoldsmithDB.neutralScan and GoldsmithDB.neutralScan.items, 120)
bench.HasNot("no 'last scan (none) is kept'", bench.Chat(), "(none) is kept", true)
bench.CloseAH()

-- 3. With a neutral scan kept, a short one is still turned away
local kept = GoldsmithDB.neutralScan
GoldsmithDB.scanItemsSeen = { { group = addon:RealmGroup() .. "|neutral", method = "page", items = 6800, time = time() } }
GoldsmithDB.scanFail = nil
results = Results(120, 26000)
bench.OpenAH()
addon:ScanAH()
bench.Advance(4)
bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
bench.Advance(1)
bench.Check("kept one: short scan not used", GoldsmithDB.neutralScan == kept and GoldsmithDB.scanFail ~= nil)
bench.CloseAH()
bench.Done()
