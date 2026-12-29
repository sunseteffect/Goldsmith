-- Auctionator keeps the neutral AH's prices with your faction's: a price from
-- a day it read the neutral AH isn't taken for home's (user's screen,
-- 2026-12-29: Watchman Pauldrons, 1g 24s in Booty Bay, 2g 40s at home)
local bench = dofile(BENCH_DIR .. "bench.lua")
local ITEM, OLD, THERE = 990401, 990402, 990403
local price, age, update = { [ITEM] = 24000, [OLD] = 700, [THERE] = 900 }, { [ITEM] = 0, [OLD] = 3, [THERE] = 0 }, nil
Auctionator = { API = { v1 = {
    GetAuctionPriceByItemID = function(_, id) return price[id] end,
    GetAuctionAgeByItemID = function(_, id) return age[id] end,
    RegisterForDBUpdate = function(_, fn) update = fn end,
} } }
local tsm = { DBHistorical = { [ITEM] = 26200 }, DBMarket = {} }
TSM_API = { GetCustomPriceValue = function(source, item) return tsm[source] and tsm[source][tonumber(item:match("i:(%d+)"))] end }
local db = bench.LoadSaved()
db.foreverTest = true
db.neutralScan, db.neutralDays, db.lastPriceUpdate, db.lastFullScan = nil, nil, nil, nil
local addon = bench.Login("Mysticmead", { db = db })
for id, name in pairs({ [ITEM] = "Bench Pauldrons", [OLD] = "Bench Old", [THERE] = "Bench There" }) do
    bench.AddItem(id, name, { classID = 4, stack = 1, sellPrice = 1 })
end
GoldsmithDB.searchPrices, GoldsmithDB.orderBooks = {}, {}
-- Home scan from two hours ago, before this session: TSM or Auctionator win
GoldsmithDB.ownScan = { time = time() - 7200, items = 100, group = addon:RealmGroup(), method = "full",
    prices = { [ITEM] = { 24000, 24000, 10 } } }
bench.Check("listens to Auctionator", update ~= nil)

local npcFaction = "Horde"
UnitExists = function(u) return u == "player" or u == "npc" end
UnitFactionGroup = function(u) if u == "npc" then return npcFaction end return "Horde" end
bench.OpenAH()
update()
bench.CloseAH()
bench.Equal("home: Auctionator's price counts", addon:GetAuctionatorPrice(ITEM), 24000)
bench.Check("home: an update", GoldsmithDB.lastPriceUpdate ~= nil)
local homeUpdate = GoldsmithDB.lastPriceUpdate

-- Booty Bay, and Auctionator finishes after the window closed
npcFaction = nil
bench.OpenAH()
bench.CloseAH()
bench.Advance(5)
local history = GoldsmithDB.priceHistory
history[ITEM] = nil
price[ITEM] = 12400
update()
bench.Equal("not a home update", GoldsmithDB.lastPriceUpdate, homeUpdate)
bench.Check("not in your price history", history[ITEM] == nil)
bench.Equal("not home's price", addon:GetAuctionatorPrice(ITEM), nil)
bench.Equal("the home scan's instead, not TSM's usual", addon:GetAHPrice(ITEM), 24000)
bench.Equal("only listed there: no home price", addon:GetAHPrice(THERE), nil)
bench.Equal("seen another day: still used", addon:GetAuctionatorPrice(OLD), 700)

-- The day after it's still the neutral one
age[ITEM] = 1
local real = time
time = function(t) if t then return real(t) end return real() + 86400 end
bench.Equal("a day later: still not", addon:GetAuctionatorPrice(ITEM), nil)
age[ITEM] = 0
bench.Equal("seen again at home: used", addon:GetAuctionatorPrice(ITEM), 12400)
time = real

-- Prices from before days were kept: the last neutral scan's day
GoldsmithDB.neutralDays, GoldsmithDB.neutralScan = nil, { time = time(), prices = {} }
bench.Equal("before this fix: that day's left out", addon:GetAuctionatorPrice(ITEM), nil)
-- Retail has no neutral AH
addon.isForever = false
bench.Equal("retail: untouched", addon:GetAuctionatorPrice(ITEM), 12400)
bench.Done()
