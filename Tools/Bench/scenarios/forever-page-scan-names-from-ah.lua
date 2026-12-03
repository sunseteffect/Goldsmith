-- Forever: a page scan gets its items' names from the AH. The game won't
-- look up an item you haven't seen (The Green Tower: no name, no item
-- info; user, 2026-12-02), and a page scan has only item keys, so Items
-- search missed it until it was browsed at the AH. The AH answers its own
-- lookup (GetItemKeyInfo), at first with nothing, then the name. Asked as
-- each page arrives, so they're in by the end of the scan: nobody waits at
-- the AH afterwards (user, 2026-12-02).
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })

UnitExists = function(u) return u == "player" or u == "npc" end
UnitFactionGroup = function() return "Horde" end

local TOWER = 300050
local results = {}
for i = 1, 120 do
    results[i] = { itemKey = { itemID = 300000 + i, battlePetSpeciesID = 0 }, minPrice = 25000, totalQuantity = 5 }
end
C_AuctionHouse.GetBrowseResults = function() return results end
C_AuctionHouse.HasFullBrowseResults = function() return true end
-- The game knows no names; the AH answers on the second ask
local asks = {}
C_Item.GetItemNameByID = function() return nil end
C_Item.GetItemInfo = function() return nil end
GetItemInfo = C_Item.GetItemInfo
C_Item.RequestLoadItemDataByID = function() end
C_AuctionHouse.GetItemKeyInfo = function(key)
    asks[key.itemID] = (asks[key.itemID] or 0) + 1
    if asks[key.itemID] < 2 then return nil end
    return { itemName = key.itemID == TOWER and "Bench Green Tower" or ("Bench Item " .. key.itemID) }
end

GoldsmithDB.scanItemsSeen = { { group = addon:RealmGroup(), method = "pages", items = 120, time = time() - 7200 } }
GoldsmithDB.scanFail, GoldsmithDB.neutralScan = nil, nil
GoldsmithDB.ownScan = { time = time() - 7200, items = 120, group = addon:RealmGroup(), method = "pages",
    prices = {}, names = { [300001] = "Bench Item Kept" } }
GoldsmithDB.lastFullRequest = time() -- full scan used: pages

bench.OpenAH()
bench.Advance(1)
addon:ScanAH()
bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", results)
bench.Advance(1)
local scan = GoldsmithDB.ownScan
bench.Check("page scan saved", scan and scan.method == "pages" and scan.prices[TOWER] ~= nil, tostring(scan and scan.method))
bench.Equal("named by the end of the scan", scan.names and scan.names[TOWER], "Bench Green Tower")
bench.Advance(30)
bench.Equal("name from the AH", scan.names and scan.names[TOWER], "Bench Green Tower")
bench.Equal("the last scan's name kept", scan.names and scan.names[300001], "Bench Item Kept")
local n = 0
for _ in pairs(scan.names or {}) do n = n + 1 end
bench.Equal("every item named", n, 120)
bench.CloseAH()
local found = false
for _, item in ipairs(addon:SearchItems("green tower", "All", 50)) do
    if item.itemID == TOWER then found = true end
end
bench.Check("Items search finds it", found)
bench.Done()
