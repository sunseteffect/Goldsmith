-- After a purchase the button comes back once (user, 2026-12-27: it went
-- waiting, red, waiting, red). The AH is busy twice after one: its own
-- refresh, then Goldsmith's of the listings.
local bench = dofile(BENCH_DIR .. "bench.lua")
local AZEROOT = 236774
local db = bench.LoadSaved()
db.settings.buyOver = 0
db.settings.autoScan = false
db.queues = {}
db.queues["Mysticmead-Sargeras"] = { { recipeID = 1226197, quantity = 8, made = 0, added = os.time() } }
local myst = db.characters["Mysticmead-Sargeras"]
db.inMail["Mysticmead-Sargeras"] = {}
myst.stock[AZEROOT], myst.stock[AZEROOT + 1] = nil, nil
for _, c in pairs(db.characters) do
    for _, held in ipairs({ c.stock or {}, c.stockBank or {} }) do held[AZEROOT], held[AZEROOT + 1] = nil, nil end
end
if db.warbandStock then db.warbandStock[AZEROOT], db.warbandStock[AZEROOT + 1] = nil, nil end
local addon = bench.Login("Mysticmead", { db = db })
bench.SetBags({ [AZEROOT] = 0, [AZEROOT + 1] = 0, [242644] = 20 })
bench.PinPrices(addon, { [242301] = bench.Gold(40) })

-- Two things to buy, so the button has a next one
local list = addon.BuildQueue
function addon:BuildQueue(key)
    local q = list(self, key)
    table.insert(q.buyAH, { itemID = 236761, name = "Bench Herb", quantity = 5, cost = 5000, unit = 1000 })
    return q
end
AuctionHouseFrame.SelectBrowseResult = function() end
local function Refreshed() bench.world.refreshes = (bench.world.refreshes or 0) + 1 end
AuctionHouseFrame.CommoditiesBuyFrame.ItemList = { RefreshFrame = { RefreshButton = {
    IsEnabled = function() return true end, Click = Refreshed } } }
bench.OpenAH()
bench.Advance(3)
bench.Click("Buy 8 Azeroot", nil, 0)
bench.QuotePrice(AZEROOT, bench.Gold(1), 8)
local before = bench.world.refreshes or 0
bench.world.money = bench.world.money - bench.Gold(8)
bench.Fire("COMMODITY_PURCHASE_SUCCEEDED")
bench.Fire("PLAYER_MONEY")
-- Every tenth of a second for 6 s: ready or waiting
local changes, last, ready = 0, false, nil
for i = 1, 60 do
    -- Busy with its own refresh, and with Goldsmith's
    local t = i / 10
    if bench.world.refreshes and bench.world.refreshes > before and not bench.world.redone then bench.world.redone = t end
    local redone = bench.world.redone
    bench.world.ahReady = not ((t > 0.5 and t < 0.9) or (redone and t > redone + 0.2 and t < redone + 0.6))
    if bench.world.ahReady and not last then bench.Fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") end
    bench.Advance(0.1)
    local text = table.concat(bench.Screen(), "\n")
    local now = text:find("Buy 5 Bench Herb", 1, true) ~= nil and not text:find("Waiting for the AH", 1, true)
    if now and not last then changes = changes + 1 ready = t end
    last = now
end
bench.Check("the listings were refreshed", bench.world.redone ~= nil)
bench.Equal("ready once", changes, 1)
bench.Check("and stays ready", last)
bench.Check("within 4 seconds", ready and ready <= 4, ready)
bench.Done()
