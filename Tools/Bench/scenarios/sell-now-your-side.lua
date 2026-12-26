-- Forever: Sell now counts only what your side holds. Each faction has its
-- own AH and the prices in use are yours, so the other side's stock can't
-- sell here (user, 2026-12-19: on an Alliance character, "Mooncloth is
-- above break-even: 38g99s", the Alliance price, for 6 Mooncloth on
-- Mordraxia, who is Horde; Horde's AH had it at 43g99s).
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
db.ownScan, db.orderBooks, db.searchPrices = nil, {}, {}
db.sellNowTold = nil
UnitFactionGroup = function(u) if u == "player" then return "Alliance" end end
local addon = bench.Login("Mysticmead", { db = db })
bench.Equal("your faction is saved at login", GoldsmithDB.characters[addon.charKey].faction, "Alliance")

local item = bench.HoldCrafted(addon)
bench.Check("something held a while", item ~= nil)
local prices = { [item.itemID] = math.floor(item.cost * 1.5) }
local ahPrice = addon.GetAHPrice
addon.GetAHPrice = function(self, itemID, ...)
    if prices[itemID] then return prices[itemID] end
    return ahPrice(self, itemID, ...)
end
addon:DataChanged()

local function SellNow()
    addon:DataChanged()
    for _, s in ipairs(addon:GetSellNow()) do
        if s.itemID == item.itemID then return s end
    end
end
local mine = SellNow()
bench.Check("yours: in Sell now", mine ~= nil)
local count = mine and mine.count

-- The same ones held by another character instead
local other
for key in pairs(GoldsmithDB.characters) do
    if key ~= addon.charKey and addon:IsCharacterIncluded(key) and (not other or key < other) then other = key end
end
bench.Check("another character to hold them", other ~= nil)
local me = GoldsmithDB.characters[addon.charKey]
me.stock[item.itemID] = nil
bench.SetBags({})
GoldsmithDB.characters[other].stock[item.itemID] = count
GoldsmithDB.characters[other].faction = "Horde"
bench.Check("the other faction's: not in Sell now", SellNow() == nil)
addon:CheckSellNow()
bench.Advance(2)
bench.HasNot("the other faction's: no chat line", bench.Chat(), item.name .. " is above break-even")

GoldsmithDB.characters[other].faction = "Alliance"
local same = SellNow()
bench.Check("your faction's: in Sell now", same ~= nil)
bench.Equal("your faction's: all of them", same and same.count, count)

-- Not logged in since factions were saved: counts as before
GoldsmithDB.characters[other].faction = nil
bench.Check("faction not known: in Sell now", SellNow() ~= nil)

-- Some on each side: only yours count
GoldsmithDB.characters[other].faction = "Horde"
me.stock[item.itemID] = count
bench.SetBags({ [item.itemID] = count })
local split = SellNow()
bench.Equal("both sides: only yours counted", split and split.count, count)
bench.Equal("both sides: gain on yours", split and split.gain, split and split.each * count)
bench.Done()
