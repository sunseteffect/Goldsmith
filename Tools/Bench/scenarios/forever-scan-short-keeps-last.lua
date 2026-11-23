-- Forever's AH sent a page scan of 3,429 items where 6,595 came an hour
-- before, and it replaced them; the full scan before it stopped at 27,944
-- of ~280,000 listings (user, 2026-11-20: "i'd rather use old data than
-- incomplete data and then goldsmith should provide that feedback"). A
-- scan under 3/4 of the usual items keeps the last and the panel says so.
-- While a full scan waits, the panel says when it goes page by page.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })

local function Results(n)
    local results = {}
    for i = 1, n do
        results[i] = { itemKey = { itemID = 300000 + i, battlePetSpeciesID = 0 }, minPrice = 10000, totalQuantity = 5 }
    end
    return results
end
local results = {}
C_AuctionHouse.GetBrowseResults = function() return results end
C_AuctionHouse.HasFullBrowseResults = function() return true end
local function PageScan(n)
    results = Results(n)
    GoldsmithDB.lastFullRequest = time() -- full scan used: pages
    addon:ScanAH()
    bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    bench.Advance(1)
end
local function Panel()
    return table.concat(bench.Screen(), " | ")
end

GoldsmithDB.scanItemsSeen = nil
GoldsmithDB.scanFail = nil
-- Recent, so opening the AH doesn't start a scan by itself
GoldsmithDB.ownScan = { time = time(), items = 1, group = addon:RealmGroup(), method = "pages", prices = {} }
bench.OpenAH()
bench.Advance(4)

-- A good page scan sets the usual
PageScan(6595)
bench.Equal("first scan kept", GoldsmithDB.ownScan and GoldsmithDB.ownScan.items, 6595)
bench.Equal("usual", addon:UsualScanItems(), 6595)
local good = GoldsmithDB.ownScan

-- Half of it: the last is kept, chat and panel say so
bench.Chat()
bench.Advance(600)
PageScan(3429)
bench.Check("short scan not used", GoldsmithDB.ownScan == good)
bench.Has("chat says so", bench.Chat(), "the AH sent only 3,429 of the usual ~6,595 items, so the last scan", true)
bench.Has("panel says so", { Panel() }, "scan not used: 3,429 of ~6,595 items", true)
bench.Has("panel keeps the last", { Panel() }, "6,595 items", true)

-- A normal one again: used, the note goes
bench.Advance(600)
PageScan(6400)
bench.Equal("normal scan kept", GoldsmithDB.ownScan and GoldsmithDB.ownScan.items, 6400)
bench.HasNot("note gone", { Panel() }, "not used", true)

-- Short page scans all day: none used, however many (five in a row
-- became the usual before; user, 2026-11-22: "how do we know the scan is
-- only partial scan and not that there are just less items on the AH?")
for _ = 1, 12 do
    bench.Advance(3600)
    PageScan(3000)
end
bench.Equal("12 short ones not used", GoldsmithDB.ownScan and GoldsmithDB.ownScan.items, 6400)

-- A full scan's count sets the bar for page scans too
GoldsmithDB.scanItemsSeen = { { group = addon:RealmGroup(), method = "full", items = 6800, time = time() } }
bench.Advance(600)
PageScan(4000)
bench.Equal("short of a full scan's count: not used", GoldsmithDB.ownScan and GoldsmithDB.ownScan.items, 6400)

-- Nothing but short scans for 3 days: that's what the AH is now, used
-- (a day later each: the counts are aged instead of running the clock)
for _ = 1, 4 do
    for _, s in ipairs(GoldsmithDB.scanItemsSeen) do s.time = s.time - 86400 end
    bench.Advance(600)
    PageScan(3000)
end
bench.Equal("after 3 days of short ones: used", GoldsmithDB.ownScan and GoldsmithDB.ownScan.items, 3000)

-- A full scan waiting: the note counts down to page by page
GoldsmithDB.fullScanSeen = { { group = addon:RealmGroup(), auctions = 100 } }
GoldsmithDB.lastFullRequest = 0
local count = 0
C_AuctionHouse.ReplicateItems = function() count = 0 end
C_AuctionHouse.GetNumReplicateItems = function() return count end
addon:ScanAH()
bench.Advance(5)
bench.Has("no answer yet", { Panel() }, "No answer yet. Page by page in", true)
count = 30
bench.Advance(10)
bench.Has("bursts note: 45 s with nothing new", { Panel() }, "Comes in bursts. Page by page in 0:3", true)
bench.Has("count on the button", { Panel() }, "Receiving 30 of ~100", true)
bench.CloseAH()
bench.Done()
