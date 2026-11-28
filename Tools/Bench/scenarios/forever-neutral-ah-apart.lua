-- Forever: the neutral AH (Booty Bay) is its own market. Its scans and
-- searches went into your prices (user, 2026-11-24). Told apart by the
-- auctioneer's faction: nil at Booty Bay's Auctioneer Graves, "Horde" at
-- the Horde AH (user, 2026-11-25). Its scan is kept in neutralScan, its
-- searches aren't recorded, and the faction AH's counts and prices are
-- left as they were.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })

local npcFaction -- the auctioneer's faction; nil = neutral
UnitExists = function(u) return u == "player" or u == "npc" end
UnitFactionGroup = function(u) if u == "npc" then return npcFaction end return "Horde" end

local ITEM = 300001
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
local function Panel() return table.concat(bench.Screen(), " | ") end

-- Your faction AH's last scan, recent
GoldsmithDB.scanItemsSeen = { { group = addon:RealmGroup(), method = "full", items = 6800, time = time() } }
GoldsmithDB.scanFail, GoldsmithDB.neutralScan = nil, nil
GoldsmithDB.searchPrices = {}
local own = { time = time(), items = 6800, group = addon:RealmGroup(), method = "full",
    prices = { [ITEM] = { 10000, 10000, 50 } } }
GoldsmithDB.ownScan = own
GoldsmithDB.lastFullRequest = time() -- full scan used: pages

-- Booty Bay: no scan there yet, so opening it scans by itself
npcFaction = nil
results = Results(120, 25000)
bench.Chat()
bench.OpenAH()
bench.Check("at the neutral AH", addon:AtNeutralAH())
bench.Advance(4)
bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
bench.Advance(1)
bench.Check("your scan untouched", GoldsmithDB.ownScan == own and own.prices[ITEM][1] == 10000)
bench.Equal("kept apart", GoldsmithDB.neutralScan and GoldsmithDB.neutralScan.items, 120)
bench.Check("not short against your AH's 6,800", GoldsmithDB.scanFail == nil)
bench.Equal("neutral AH has its own usual count", addon:UsualScanItems(), 120)
bench.Has("chat says so", bench.Chat(), "120 items priced at the neutral AH, kept apart from your prices", true)
bench.Has("panel says which AH", { Panel() }, "Neutral AH: last scan", true)

-- A search there isn't recorded
results = { { itemKey = { itemID = ITEM, battlePetSpeciesID = 0 }, minPrice = 30000, totalQuantity = 9 } }
bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
bench.Check("neutral search not recorded", GoldsmithDB.searchPrices[ITEM] == nil)
bench.CloseAH()
bench.Check("closed: not neutral", not addon:AtNeutralAH())

-- The Horde AH: everything as before
npcFaction = "Horde"
bench.OpenAH()
bench.Check("Horde AH isn't neutral", not addon:AtNeutralAH())
bench.Equal("usual count is yours", addon:UsualScanItems(), 6800)
bench.HasNot("panel: your scan", { Panel() }, "Neutral AH", true)
bench.Has("panel: your scan's count", { Panel() }, "6,800 items", true)
results = { { itemKey = { itemID = ITEM, battlePetSpeciesID = 0 }, minPrice = 9500, totalQuantity = 9 } }
bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
bench.Equal("Horde search recorded", GoldsmithDB.searchPrices[ITEM] and GoldsmithDB.searchPrices[ITEM].price, 9500)
results = Results(6700, 11000)
addon:ScanAH()
bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
bench.Advance(1)
bench.Equal("Horde scan used", GoldsmithDB.ownScan and GoldsmithDB.ownScan.items, 6700)
bench.Equal("neutral scan still there", GoldsmithDB.neutralScan and GoldsmithDB.neutralScan.items, 120)
bench.Has("report line", { addon:BuildBugReport() }, "Neutral AH scan (kept apart)", true)
bench.CloseAH()
bench.Done()
