-- Gold in stock is what selling it now makes, not what it cost: 2
-- Mooncloth (Felcloth at about 64s each) read 2.56g with 55g on the AH
-- (user, 2026-12-13). No AH price: what it cost you.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")

-- Something crafted you hold, that can go on the AH, with a cost
local item
for _, held in ipairs(addon:GetStockValue("All").items) do
    if not item and held.crafted and held.cost and held.cost > 0 and addon:CanAuction(held.itemID) ~= false
        and not addon:GetBoxValue(held.itemID) then
        item = held
    end
end
if not item then
    bench.Log("nothing crafted with a cost in stock today: nothing to test")
    return bench.Done()
end
local cost = item.cost

-- Sells for 20 times its cost
local sellNow = addon.GetSellNowPrice
local price = cost * 20
addon.GetSellNowPrice = function(self, itemID, ...)
    if itemID == item.itemID then return price end
    return sellNow(self, itemID, ...)
end
local function Find()
    addon:DataChanged()
    for _, held in ipairs(addon:GetStockValue("All").items) do
        if held.itemID == item.itemID then return held end
    end
end
local held = Find()
bench.Equal("worth each: the AH price after the cut", math.floor(held.unitValue), math.floor(price * 0.95))
bench.Equal("from the AH", held.worthFrom, "ah")
bench.Equal("worth: each times how many", math.floor(held.value), math.floor(price * 0.95 * held.count))
bench.Equal("what it cost is still there", held.cost, cost)

-- No AH price: what it cost you
price = nil
held = Find()
bench.Equal("no AH price: worth what it cost", held.unitValue, cost)
bench.Equal("from the cost", held.worthFrom, "cost")

-- The total adds up the rows
local stock = addon:GetStockValue("All")
local sum = 0
for _, i in ipairs(stock.items) do sum = sum + i.value end
bench.Equal("Gold in stock is the rows' total", math.floor(stock.value), math.floor(sum))
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
