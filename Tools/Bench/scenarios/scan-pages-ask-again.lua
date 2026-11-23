-- A page scan whose next page doesn't come asks for it again before
-- stopping: three page scans in a row came back with about half the items
-- (3,836 of ~6,706) and were dropped, the last scan kept (user,
-- 2026-11-21). One that never picks up says the AH stopped sending pages.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local function Results(n)
    local results = {}
    for i = 1, n do
        results[i] = { itemKey = { itemID = 300000 + i, battlePetSpeciesID = 0 }, minPrice = 10000, totalQuantity = 5 }
    end
    return results
end
local results, full = {}, false
C_AuctionHouse.GetBrowseResults = function() return results end
C_AuctionHouse.HasFullBrowseResults = function() return full end
GoldsmithDB.scanItemsSeen = { { group = addon:RealmGroup(), method = "pages", items = 100 } }
local before = { time = time(), items = 100, group = addon:RealmGroup(), method = "pages", prices = {} }
GoldsmithDB.ownScan = before
GoldsmithDB.lastFullRequest = time() -- full scan used: pages
bench.OpenAH()
bench.Advance(4)

-- Half, then no page for 20 s: asks again, and the rest comes
results = Results(50)
addon:ScanAH()
for _ = 1, 5 do bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
bench.Calls()
bench.Advance(21)
bench.Has("asks for the next page again", bench.Calls(), "RequestMoreBrowseResults")
bench.Check("still scanning", addon:IsScanning())
results, full = Results(100), true
bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
bench.Advance(1)
bench.Equal("the whole scan kept", GoldsmithDB.ownScan and GoldsmithDB.ownScan.items, 100)
bench.Check("a new scan", GoldsmithDB.ownScan ~= before)

-- Never picks up: stops after asking twice, keeps the last, says why
local good = GoldsmithDB.ownScan
results, full = Results(50), false
bench.Advance(600)
bench.Chat()
addon:ScanAH()
for _ = 1, 5 do bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end
bench.Advance(41)
bench.Check("still asking at 41 s", addon:IsScanning())
bench.Advance(25)
bench.Check("stopped", not addon:IsScanning())
bench.Check("last scan kept", GoldsmithDB.ownScan == good)
bench.Has("says the AH stopped", bench.Chat(), "the AH stopped sending pages at 50 of the usual ~100 items", true)
bench.Check("kept as stalled", GoldsmithDB.scanFail and GoldsmithDB.scanFail.stalled)
bench.CloseAH()
bench.Done()
