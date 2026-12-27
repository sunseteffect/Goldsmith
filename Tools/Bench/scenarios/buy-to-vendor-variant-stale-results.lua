-- Results for one variant aren't the next variant's answer (user,
-- 2026-11-30: "i clicked buy on the blunderbuss. it bought one. the second
-- one didn't take. then disappeared from the buy under value list").
-- Ricochet Blunderbuss x2: one of the Bandit, one of the Wolf, both 1g70.
-- After the Bandit was bought, its next was too dear, so the Wolf was
-- searched; the AH then refreshed the Bandit's results after the purchase.
-- Every variant shares the item ID, so those were taken for the Wolf's
-- (none loaded yet), and the row was called done while the Wolf was there.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local world = bench.world

local GUN = 990070
bench.AddItem(GUN, "Bench Blunderbuss", { sellPrice = 500 })
addon:SetSetting("flipMin", 50)
GetMoney = function() return 100000 end

local function Listing(id, buyout)
    return { auctionID = id, itemKey = { itemID = GUN }, quantity = 1, buyoutAmount = buyout,
        itemLink = "|cffffffff|Hitem:" .. GUN .. "|h[Bench]|h|r" }
end
-- Bandit (suffix 1): 170, then 460 (too dear). Wolf (suffix 2): 170.
local bySuffix = { [1] = { Listing(1, 170), Listing(2, 460) }, [2] = { Listing(3, 170) } }
-- A search answers only when told to (Answer): until then that key has
-- nothing loaded
local searched, pending = {}, nil
C_AuctionHouse.SendSearchQuery = function(key)
    table.insert(searched, key and key.itemSuffix or "?")
    pending = key and key.itemSuffix
    world.itemResults = {}
end
local function Answer(suffix)
    world.itemResults = bySuffix[suffix]
    bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = GUN, itemSuffix = suffix })
end
local function Find()
    for _, e in ipairs(addon:GetFlips()) do
        if e.itemID == GUN then return e end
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

C_AuctionHouse.GetBrowseResults = function()
    return { { itemKey = { itemID = GUN, itemSuffix = 1 }, minPrice = 170 },
        { itemKey = { itemID = GUN, itemSuffix = 2 }, minPrice = 170 } }
end
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.Chat()
bench.Calls()
bench.Equal("one row, both variants", Find() and Find().count, 2)

addon:ClickFlip(Find())
Answer(1)
addon:ClickFlip(Find())
bench.Equal("bought the Bandit", Bought(), "1")
-- The Bandit's results after the purchase: its next is too dear, so the
-- Wolf is searched
world.itemResults = { bySuffix[1][2] }
bench.Advance(1)
bench.Equal("the Wolf searched", searched[#searched], 2)
-- The Bandit's results come again (the AH refreshing them), twice, while
-- the Wolf's haven't arrived
world.itemResults = {}
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = GUN, itemSuffix = 1 })
bench.Fire("ITEM_SEARCH_RESULTS_ADDED", { itemID = GUN, itemSuffix = 1 })
bench.Check("row stays", Find() ~= nil)
bench.HasNot("not called done", bench.Chat(), "No more", true)
-- Then the Wolf's arrive
Answer(2)
addon:ClickFlip(Find())
bench.Equal("bought the Wolf", Bought(), "3")
bench.Check("count done: row goes", Find() == nil)
bench.Done()
