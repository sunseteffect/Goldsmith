-- A search that agrees with your scan keeps the scan's price (2026-12-29):
-- shift-clicking writs at the AH turned Shadow Goggles from a net +10s 80c
-- into a cost of 23s 98c. The scan had quantity behind its low price, the
-- search saw the same price, and only the search's was then doubted
-- (DepthCheck, Pricing.lua) and valued at the usual price.
local bench = dofile(BENCH_DIR .. "bench.lua")
local g = bench.Gold
local ITEM = 275288

local addon = bench.Login("Mysticmead")
GoldsmithDB.orderBooks[ITEM] = nil
local h = {}
for back = 1, 7 do h[date("%Y-%m-%d", time() - back * 86400)] = g(17) end
GoldsmithDB.priceHistory[ITEM] = h
local function Scan(price)
    GoldsmithDB.ownScan = { time = time() - 60, group = addon:RealmGroup(), prices = { [ITEM] = { g(price), 500 } } }
end
local function Search(price)
    GoldsmithDB.searchPrices[ITEM] = price and { time = time() - 30, price = g(price), quantity = 500,
        group = addon:RealmGroup() } or nil
end

Scan(7) Search(nil)
local price, source = addon:GetAHPriceInfo(ITEM, true)
bench.Equal("scan alone", price, g(7))
bench.Equal("from the scan", source, "Scan")
Search(7)
price, source = addon:GetAHPriceInfo(ITEM, true)
bench.Equal("searched, the same price", price, g(7))
bench.Equal("from the search", source, "Search")
bench.Equal("also when selling", (addon:GetAHPriceInfo(ITEM)), g(7))
Search(7.5)
bench.Equal("searched a little higher", (addon:GetAHPriceInfo(ITEM, true)), g(7.5))
-- A lone undercut under the scan's price is still turned away
Search(1.4)
bench.Equal("far under the scan: the scan's price", (addon:GetAHPriceInfo(ITEM, true)), g(7))
-- And with no scan the search is still doubted
GoldsmithDB.ownScan = nil
Search(7)
price, source = addon:GetAHPriceInfo(ITEM, true)
bench.Equal("no scan: the usual price", source, "Usual")
bench.Done()
