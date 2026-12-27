-- A row holds every variant the scan saw (of the Falcon, of the Prophet,
-- ...), and the AH searches each on its own (user, 2026-11-29: "i went to
-- buy all five ebonclaw rever. it bought one then it dropped from the
-- list"; "is it because there are different variants?"). When one runs
-- out or costs too much, the next variant is searched.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local world = bench.world

local REAVER, MACE = 990060, 990061
bench.AddItem(REAVER, "Bench Reaver", { sellPrice = 500 })
bench.AddItem(MACE, "Bench Mace", { sellPrice = 500 })
addon:SetSetting("flipMin", 50)
GetMoney = function() return 100000 end

-- Results for the variant searched
local bySuffix, searched = {}, {}
local function Listing(id, buyout)
    return { auctionID = id, itemKey = { itemID = REAVER }, quantity = 1, buyoutAmount = buyout,
        itemLink = "|cffffffff|Hitem:" .. REAVER .. "|h[Bench]|h|r" }
end
C_AuctionHouse.SendSearchQuery = function(key)
    table.insert(searched, key and key.itemSuffix or "?")
    world.itemResults = key and bySuffix[key.itemSuffix] or {}
end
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
local function Loaded() bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = REAVER }) end

-- Four Reavers in three variants
bySuffix[1] = { Listing(1, 100) }
bySuffix[2] = { Listing(2, 110), Listing(3, 115) }
bySuffix[3] = { Listing(4, 120) }
C_AuctionHouse.GetBrowseResults = function()
    return { { itemKey = { itemID = REAVER, itemSuffix = 3 }, minPrice = 120 },
        { itemKey = { itemID = REAVER, itemSuffix = 1 }, minPrice = 100 },
        { itemKey = { itemID = REAVER, itemSuffix = 2 }, minPrice = 110 } }
end
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.Chat()
bench.Calls()
bench.Equal("one row for all three variants", Find(REAVER) and Find(REAVER).count, 3)

addon:ClickFlip(Find(REAVER))
bench.Equal("cheapest variant searched first", searched[1], 1)
Loaded()
addon:ClickFlip(Find(REAVER))
bench.Equal("bought the 100", Bought(), "1")
-- Its variant has no more: searched once more, then the next variant
bench.Advance(1)
bench.Advance(6)
bench.Equal("then the next variant searched", searched[#searched], 2)
Loaded()
bench.Check("row stays", Find(REAVER) ~= nil)
bench.HasNot("not called done", bench.Chat(), "No more", true)
addon:ClickFlip(Find(REAVER))
bench.Equal("bought the 110", Bought(), "2")
bench.Advance(1)
addon:ClickFlip(Find(REAVER))
bench.Equal("bought the 115, from the same results", Bought(), "3")
-- The scan's count is bought (3 rows from pages count one each)
bench.Check("count done: row goes", Find(REAVER) == nil)

-- The cheapest variant sold before the first click: the next one is tried
searched = {}
bySuffix[1], bySuffix[2] = {}, { Listing(12, 130) }
bySuffix[3] = { Listing(13, 140), Listing(14, 145) }
C_AuctionHouse.GetBrowseResults = function()
    return { { itemKey = { itemID = REAVER, itemSuffix = 1 }, minPrice = 100 },
        { itemKey = { itemID = REAVER, itemSuffix = 2 }, minPrice = 130 },
        { itemKey = { itemID = REAVER, itemSuffix = 3 }, minPrice = 140 } }
end
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.Chat()
bench.Calls()
addon:ClickFlip(Find(REAVER))
Loaded()
bench.Equal("sold: next variant searched", searched[2], 2)
Loaded()
bench.HasNot("no 'sold or taken down'", bench.Chat(), "sold or was taken down", true)
addon:ClickFlip(Find(REAVER))
bench.Equal("bought the next variant's", Bought(), "12")

-- The next variant costs too much: skipped for the one after
bySuffix[2] = { Listing(12, 130), Listing(22, 460) }
bench.Advance(1)
bench.Advance(6)
bench.Equal("went on to the third", searched[#searched], 3)
Loaded()
addon:ClickFlip(Find(REAVER))
bench.Equal("bought the third's 140", Bought(), "13")
bench.Advance(1)
addon:ClickFlip(Find(REAVER))
bench.Equal("and its 145", Bought(), "14")
bench.Check("count done: row goes", Find(REAVER) == nil)

-- One variant only, as before: none left says so
local MACE_ROWS = { { auctionID = 31, itemKey = { itemID = MACE }, quantity = 1, buyoutAmount = 100 },
    { auctionID = 32, itemKey = { itemID = MACE }, quantity = 1, buyoutAmount = 100 } }
C_AuctionHouse.SendSearchQuery = function() world.itemResults = MACE_ROWS end
C_AuctionHouse.GetBrowseResults = function()
    return { { itemKey = { itemID = MACE, itemSuffix = 1 }, minPrice = 100 }, { itemKey = { itemID = MACE, itemSuffix = 1 }, minPrice = 100 } }
end
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.Chat()
bench.Calls()
addon:ClickFlip(Find(MACE))
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = MACE })
addon:ClickFlip(Find(MACE))
MACE_ROWS[2] = nil
bench.Advance(1)
bench.Advance(6)
bench.Has("none left: says so", bench.Chat(), "No more Bench Mace left", true)
bench.Done()
