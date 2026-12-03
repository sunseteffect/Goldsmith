-- Several buys at one price in flight and one turned down by the AH: one
-- purchase recorded, under the right name (user, 2026-11-29: buying down
-- deal rows fast, 3 of 101 purchases never happened, 1g15, and names were
-- swapped between same-price buys). The gold of the one that went through
-- was put on the one that didn't, and its "went through" recorded it again.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local world = bench.world

local GLOVES, CUFFS = 990060, 990061
bench.AddItem(GLOVES, "Bench Gloves of Spirit", { sellPrice = 100 })
bench.AddItem(CUFFS, "Bench Cuffs of Intellect", { sellPrice = 100 })
local function Listing(id, itemID, name, buyout)
    return { auctionID = id, itemKey = { itemID = itemID }, quantity = 1, buyoutAmount = buyout,
        itemLink = "|cffffffff|Hitem:" .. itemID .. "|h[" .. name .. "]|h|r" }
end
local function Purchases()
    local list = {}
    for _, e in ipairs(addon.ledger:getAll()) do
        if e.kind == "PURCHASE" and (e.itemID == GLOVES or e.itemID == CUFFS) then list[#list + 1] = e end
    end
    return list
end
local function Clear()
    for i = #addon.ledger:getAll(), 1, -1 do
        local e = addon.ledger:getAll()[i]
        if e.kind == "PURCHASE" and (e.itemID == GLOVES or e.itemID == CUFFS) then addon.ledger:remove(e.id) end
    end
    bench.Advance(31) -- what's still in flight times out
end

world.itemResults = { Listing(1, GLOVES, "Bench Gloves of Spirit", 3900), Listing(2, CUFFS, "Bench Cuffs of Intellect", 3900),
    Listing(3, GLOVES, "Bench Gloves of Spirit", 3900), Listing(4, GLOVES, "Bench Gloves of Spirit", 3900),
    Listing(5, CUFFS, "Bench Cuffs of Intellect", 3900), Listing(6, GLOVES, "Bench Gloves of Spirit", 3900),
    Listing(7, CUFFS, "Bench Cuffs of Intellect", 3900), Listing(8, GLOVES, "Bench Gloves of Spirit", 3900) }
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = GLOVES })
bench.SetMoney(1000000)

-- The first one turned down, the second goes through: its gold leaves first
C_AuctionHouse.PlaceBid(1, 3900)
C_AuctionHouse.PlaceBid(2, 3900)
bench.SetMoney(GetMoney() - 3900)
bench.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 2)
local p = Purchases()
bench.Equal("gold first: one purchase", #p, 1)
bench.Equal("gold first: the one that went through", p[1] and p[1].item, "Bench Cuffs of Intellect")
bench.Advance(31)
bench.Equal("the turned-down one never shows", #Purchases(), 1)
Clear()

-- The same, the game's "went through" first, then the gold
C_AuctionHouse.PlaceBid(3, 3900)
C_AuctionHouse.PlaceBid(5, 3900)
bench.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 5)
bench.SetMoney(GetMoney() - 3900)
p = Purchases()
bench.Equal("went through first: one purchase", #p, 1)
bench.Equal("went through first: the right one", p[1] and p[1].item, "Bench Cuffs of Intellect")
Clear()

-- Both go through, in any order: two
C_AuctionHouse.PlaceBid(4, 3900)
C_AuctionHouse.PlaceBid(7, 3900)
bench.SetMoney(GetMoney() - 3900)
bench.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 7)
bench.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 4)
bench.SetMoney(GetMoney() - 3900)
p = Purchases()
bench.Equal("both through: two", #p, 2)
local names = {}
for _, e in ipairs(p) do names[e.item] = (names[e.item] or 0) + 1 end
bench.Equal("both through: one gloves", names["Bench Gloves of Spirit"], 1)
bench.Equal("both through: one cuffs", names["Bench Cuffs of Intellect"], 1)
Clear()

-- Only gold, no "went through" (it can be missed): still recorded once
C_AuctionHouse.PlaceBid(6, 3900)
bench.SetMoney(GetMoney() - 3900)
bench.Advance(31)
bench.Equal("gold only: one", #Purchases(), 1)
Clear()

-- Only "went through", the gold change missed: once
C_AuctionHouse.PlaceBid(8, 3900)
bench.Fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 8)
bench.Advance(31)
bench.Equal("went through only: one", #Purchases(), 1)
bench.Done()
