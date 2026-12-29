-- Do this next: crafts in your bags to post at the AH (user, 2026-12-28)
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.ownScan, db.orderBooks, db.searchPrices, db.snoozed = nil, {}, {}, nil
local addon = bench.Login("Mysticmead", { db = db })
local item = bench.HoldCrafted(addon, 0.01) -- made minutes ago: not Sell now's
bench.Check("something crafted (what this tests)", item ~= nil)
db = GoldsmithDB
local id = item.itemID
local price = math.floor(item.cost * 5)
addon.GetAHPrice = function(_, itemID) return itemID == id and price or nil end
for _, c in pairs(db.characters) do if c.auctions then c.auctions[id] = nil end end
local me = db.characters[addon.charKey]
me.auctionsTime = nil
-- Posts of it already in the saved data don't count here
for _, e in ipairs(addon.ledger:getAll()) do if e.item == item.name and e.kind == "DEPOSIT" then e.timestamp = 1 end end
local function Row()
    addon:DataChanged()
    for _, s in ipairs(addon:GetToPost()) do if s.itemID == id then return s end end
end
local row = Row()
bench.Equal("just crafted: on it, with how many", row and row.count, 3)
addon:ToggleWindow()
addon:ShowTab("overview")
bench.Advance(5)
bench.Has("the card", bench.Screen(), "at the AH", true)
local setting = addon.Setting
addon.Setting = function(self, key) if key == "minLine" then return row.gain / 10000 + 1 end return setting(self, key) end
bench.Equal("under Worth a to-do at: not on it", Row(), nil)
addon.Setting = function(self, key) if key == "minLine" then return 0 end return setting(self, key) end
price = math.floor(item.cost)
bench.Equal("under break-even: not on it", Row(), nil)
price = math.floor(item.cost * 5)
addon:SetSnoozed(addon:PostKey(id), item.name, true)
bench.Equal("Not this hides it", Row(), nil)
bench.Check("but not crafting it", not addon:IsSnoozed(id))
addon:SetSnoozed(addon:PostKey(id), item.name, false)
bench.SetBags({ [id] = false })
bench.Equal("not in the bags: not on it", Row(), nil)
-- Posting one of three takes it off
bench.SetBags({ [id] = 2 })
me.stock[id] = 2
addon.ledger:addCost("Unassigned", item.name, 1, 100, "DEPOSIT")
bench.Equal("posted some: gone", Row(), nil)
me.auctions = me.auctions or {}
me.auctions[id] = 1
me.auctionsTime = time() + 20 * 60
bench.Equal("still listed: gone", Row(), nil)
me.auctions[id] = nil
row = Row()
bench.Equal("none listed: back, with what's left", row and row.count, 2)
me.auctions[id] = 1
table.insert(db.craftLots[id], { name = item.name, qty = 1, time = time() + 60, partial = false, unitCost = item.cost })
bench.Check("crafted more: back though some are listed", Row() ~= nil)
-- Held long enough for Sell now: only there
me.auctions[id] = nil
price = item.cost * 5 + 100 * 10000
db.craftLots[id] = { { name = item.name, qty = 3, time = time() - 10 * 86400, partial = false, unitCost = item.cost } }
addon:DataChanged()
local sell = false
for _, s in ipairs(addon:GetSellNow()) do sell = sell or s.itemID == id end
bench.Check("Sell now has it", sell)
bench.Equal("so not here too", Row(), nil)
bench.Done()
