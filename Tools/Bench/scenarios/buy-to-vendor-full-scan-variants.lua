-- A full scan lists gear by item ID only, with no variant (of the Owl, of
-- the Elder), and the AH's search for the plain item finds none of them:
-- High Councillor's Boots said "sold or was taken down" with two still
-- listed (user, 2026-12-09). The AH's search by name finds each variant,
-- and those are searched in turn.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local world = bench.world

local BOOTS, GONE = 990070, 990071
bench.AddItem(BOOTS, "Bench Boots", { stack = 1, sellPrice = 500 })
bench.AddItem(GONE, "Bench Gone Belt", { stack = 1, sellPrice = 500 })
addon:SetSetting("flipMin", 50)
GetMoney = function() return 100000 end

-- The full scan: two boots, one belt, no variants
local listings = { { BOOTS, 100 }, { BOOTS, 110 }, { GONE, 100 } }
C_AuctionHouse.GetNumReplicateItems = function() return #listings end
C_AuctionHouse.GetReplicateItemInfo = function(i)
    local l = listings[i + 1]
    if not l then return nil end
    return "x", 0, 1, 2, true, 1, 0, 0, 0, l[2], 0, false, nil, "someone", nil, 0, l[1], true
end

-- Item searches: the plain key (suffix 0) finds nothing
local bySuffix, searched, browsed = {}, {}, {}
local function Listing(id, itemID, buyout)
    return { auctionID = id, itemKey = { itemID = itemID }, quantity = 1, buyoutAmount = buyout,
        itemLink = "|cffffffff|Hitem:" .. itemID .. "|h[Bench]|h|r" }
end
C_AuctionHouse.SendSearchQuery = function(key)
    table.insert(searched, key and key.itemSuffix or "?")
    world.itemResults = key and bySuffix[key.itemSuffix] or {}
end
local browse = {}
C_AuctionHouse.SendBrowseQuery = function(q) table.insert(browsed, q.searchString) end
C_AuctionHouse.GetBrowseResults = function() return browse end
local function Find(itemID)
    for _, e in ipairs(addon:GetFlips()) do
        if e.itemID == itemID then return e end
    end
end
local function Bought()
    local out = {}
    for _, c in ipairs(bench.Calls()) do
        local id = tostring(c):match("PlaceBid%((%d+)")
        if id then table.insert(out, id) end
    end
    return table.concat(out, ",")
end

bySuffix[7] = { Listing(1, BOOTS, 100) }
bySuffix[9] = { Listing(2, BOOTS, 110) }
addon:FindVendorFlips("full")
bench.Advance(3)
bench.Chat()
bench.Calls()
bench.Equal("one row, both boots", Find(BOOTS) and Find(BOOTS).count, 2)

addon:ClickFlip(Find(BOOTS))
bench.Equal("plain item searched first", searched[1], 0)
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = BOOTS, itemSuffix = 0 })
bench.Equal("then searched by name", browsed[1], "Bench Boots")
bench.HasNot("not called gone", bench.Chat(), "sold or was taken down", true)
-- Other items in the name search are left out
browse = { { itemKey = { itemID = BOOTS, itemSuffix = 9 }, minPrice = 110 },
    { itemKey = { itemID = 990072, itemSuffix = 1 }, minPrice = 50 },
    { itemKey = { itemID = BOOTS, itemSuffix = 7 }, minPrice = 100 } }
bench.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
bench.Equal("cheapest variant searched", searched[#searched], 7)
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = BOOTS, itemSuffix = 7 })
addon:ClickFlip(Find(BOOTS))
bench.Equal("bought the 100", Bought(), "1")
-- That variant has no more: the next one
bench.Advance(1)
bench.Advance(6)
bench.Equal("then the other variant", searched[#searched], 9)
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = BOOTS, itemSuffix = 9 })
addon:ClickFlip(Find(BOOTS))
bench.Equal("bought the 110", Bought(), "2")
bench.Check("count done: row goes", Find(BOOTS) == nil)

-- Really gone: the name search has none either, so it says so once
browse = {}
searched, browsed = {}, {}
addon:ClickFlip(Find(GONE))
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = GONE, itemSuffix = 0 })
bench.Equal("looked up by name", browsed[1], "Bench Gone Belt")
bench.Advance(6)
bench.Has("gone: says so", bench.Chat(), "Bench Gone Belt sold or was taken down", true)
bench.Check("gone: row goes", Find(GONE) == nil)
bench.Done()
