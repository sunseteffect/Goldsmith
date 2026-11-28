-- Forever sends a full scan's listings in bursts with pauses between. A
-- pause read half the AH (36,121 listings) and the cheap half was missing:
-- Steel Bar at 15s with 66 listed, then 3,375 from 8.45s minutes later,
-- and Buy next paid 15s (user, 2026-11-18). Short of what recent full
-- scans saw, it waits for the rest.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })
local STEEL = 990091
bench.AddItem(STEEL, "Bench Steel", { stack = 20, classID = 7 })
-- Ten listings: the expensive five come first, then a pause, then the
-- cheap five
local listings = {}
for i = 1, 5 do listings[i] = { STEEL, 1, 1500 } end
for i = 6, 10 do listings[i] = { STEEL, 1, 845 } end
local asked, arrived, waited = false, 0, 0
C_AuctionHouse.ReplicateItems = function() asked, arrived, waited = true, 0, 0 end
C_AuctionHouse.GetNumReplicateItems = function()
    if not asked then return 0 end
    if arrived < 5 then
        arrived = math.min(arrived + 1, #listings)
    elseif waited < 8 then
        waited = waited + 1 -- the pause: longer than the 3 s that read too soon
    else
        arrived = math.min(arrived + 1, #listings)
    end
    return arrived
end
C_AuctionHouse.GetReplicateItemInfo = function(i)
    local l = listings[i + 1]
    if not l or i >= arrived then return nil end
    return "x", 0, l[2], 1, true, 1, 0, 0, 0, l[3], 0, false, nil, "someone", nil, 0, l[1], true
end
local function Scan()
    GoldsmithDB.lastFullRequest = 0
    GoldsmithDB.ownScan = nil
    bench.OpenAH()
    bench.Advance(1)
    addon:ScanAH()
    bench.Advance(60)
    bench.CloseAH()
    return GoldsmithDB.ownScan
end

-- A full scan before saw all ten: waits through the pause
GoldsmithDB.fullScanSeen = { { group = addon:RealmGroup(), auctions = 10 } }
local scan = Scan()
bench.Equal("every listing read", scan and scan.auctions, 10)
bench.Equal("the cheap ones priced", scan and scan.prices[STEEL] and scan.prices[STEEL][2], 845)
bench.Equal("its count kept", addon:ExpectedFullListings(), 10)

-- Still growing but short at 3 minutes: page by page then, never longer
-- (user, 2026-11-20: "3min already feels long")
listings = {}
for i = 1, 300 do listings[i] = { STEEL, 1, 900 } end
GoldsmithDB.fullScanSeen = { { group = addon:RealmGroup(), auctions = 1000 } }
GoldsmithDB.lastFullRequest = 0
GoldsmithDB.ownScan = nil
asked = false -- no list held from the scan above
bench.OpenAH()
bench.Advance(1)
addon:ScanAH()
bench.Calls()
bench.Advance(170)
bench.Check("growing: still waiting at 170 s", addon:IsScanning())
bench.HasNot("growing: no page scan yet", bench.Calls(), "SendBrowseQuery")
bench.Advance(15)
bench.Has("growing: page scan at 3 minutes", bench.Calls(), "SendBrowseQuery")
bench.CloseAH()
bench.Advance(1)

-- Short and stuck: page by page after 45 s with nothing new, not at 3
-- minutes (27,068 of ~280,000 listings priced half the usual items, and
-- 204,761 of ~269,248 sat for minutes; user, 2026-11-20). The short count
-- is kept for what's expected next time.
listings = { { STEEL, 1, 900 }, { STEEL, 1, 900 } }
GoldsmithDB.fullScanSeen = { { group = addon:RealmGroup(), auctions = 100 } }
GoldsmithDB.lastFullRequest = 0
GoldsmithDB.ownScan = nil
asked = false
bench.OpenAH()
bench.Advance(1)
bench.Chat()
addon:ScanAH()
bench.Calls()
bench.Advance(40)
bench.Check("stuck: still waiting at 40 s", addon:IsScanning())
bench.HasNot("stuck: no page scan yet", bench.Calls(), "SendBrowseQuery")
bench.Advance(15)
bench.Has("page scan instead", bench.Calls(), "SendBrowseQuery")
bench.Has("panel says why while paging", { table.concat(bench.Screen(), " | ") },
    "Full scan short (2 of ~100). Page by page now.", true)
bench.HasNot("no 'not used' over a running scan", { table.concat(bench.Screen(), " | ") }, "not used", true)
bench.Has("says why", bench.Chat(), "came in short (2 of ~100), so it's going page by page.", true)
bench.Check("the short part not saved", GoldsmithDB.ownScan == nil)
local seen = GoldsmithDB.fullScanSeen
bench.Equal("short count kept", seen[#seen].auctions, 2)
bench.Equal("still expects the most", addon:ExpectedFullListings(), 100)
-- One big count doesn't make every normal scan short: 290,618 once, then
-- about 210,000 for days, and every full scan gave up and paged (user,
-- 2026-11-25)
local group = addon:RealmGroup()
GoldsmithDB.fullScanSeen = { { group = group, auctions = 290618 }, { group = group, auctions = 206025 },
    { group = group, auctions = 207030 }, { group = group, auctions = 211967 } }
bench.Equal("one big count isn't the usual", addon:ExpectedFullListings(), 211967)
bench.Check("a normal scan isn't short", 206025 >= addon:ExpectedFullListings() * 0.8)
bench.CloseAH()

-- Counts are kept 5 per AH: Booty Bay's pushed out your faction AH's when
-- 5 were kept in all (38,388 among four ~275,000; 2026-11-27)
local NEUTRAL = group .. "|neutral"
local function Count(g)
    local n = 0
    for _, s in ipairs(GoldsmithDB.fullScanSeen) do if s.group == g then n = n + 1 end end
    return n
end
listings = {}
for i = 1, 10 do listings[i] = { STEEL, 1, 900 } end
GoldsmithDB.fullScanSeen = {}
for i = 1, 5 do table.insert(GoldsmithDB.fullScanSeen, { group = group, auctions = 10 }) end
for i = 1, 5 do table.insert(GoldsmithDB.fullScanSeen, { group = NEUTRAL, auctions = 4 }) end
asked = false
scan = Scan()
bench.Equal("scan read", scan and scan.auctions, 10)
bench.Equal("your AH keeps 5", Count(group), 5)
bench.Equal("neutral AH's 5 stay", Count(NEUTRAL), 5)

-- At most 4 AHs: the one scanned longest ago goes
GoldsmithDB.fullScanSeen = { { group = "Old", auctions = 7 }, { group = "B", auctions = 7 },
    { group = "C", auctions = 7 }, { group = NEUTRAL, auctions = 4 }, { group = group, auctions = 10 } }
asked = false
scan = Scan()
bench.Equal("oldest AH dropped", Count("Old"), 0)
bench.Equal("others stay", Count("B") + Count("C") + Count(NEUTRAL), 3)
bench.Equal("yours now 2", Count(group), 2)
bench.Done()
