-- A row for several listings stays after a buy (user, 2026-11-29: "i want
-- to buy all these durable belts. if i click it it buys one then goes away
-- from the list. what is the quickest way to buy all 8?"): the next
-- cheapest is ready from the results already loaded, so each click buys
-- one more, with no price warnings on the way. Done when the scan's count
-- is bought, or the next one costs too much, or none are left.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local world = bench.world

local BELT, CLOAK = 990050, 990051
bench.AddItem(BELT, "Bench Belt", { sellPrice = 500 })
bench.AddItem(CLOAK, "Bench Cloak", { sellPrice = 500 })
addon:SetSetting("flipMin", 50)
GetMoney = function() return 100000 end

local function Listing(id, itemID, buyout)
    return { auctionID = id, itemKey = { itemID = itemID }, quantity = 1, buyoutAmount = buyout,
        itemLink = "|cffffffff|Hitem:" .. itemID .. "|h[Bench]|h|r" }
end
local function Find(itemID)
    for _, e in ipairs(addon:GetFlips()) do
        if e.itemID == itemID then return e end
    end
end
local function Bids()
    local n = 0
    for _, c in ipairs(bench.Calls()) do
        if tostring(c):find("PlaceBid", 1, true) then n = n + 1 end
    end
    return n
end

-- Three belts and two cloaks under vendor price in the scan
C_AuctionHouse.GetBrowseResults = function()
    return { { itemKey = { itemID = BELT, itemSuffix = 1 }, minPrice = 100 },
        { itemKey = { itemID = BELT, itemSuffix = 2 }, minPrice = 110 },
        { itemKey = { itemID = BELT, itemSuffix = 3 }, minPrice = 120 },
        { itemKey = { itemID = CLOAK }, minPrice = 100 }, { itemKey = { itemID = CLOAK, itemSuffix = 2 }, minPrice = 100 } }
end
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.Equal("belts: one row of 3", Find(BELT) and Find(BELT).count, 3)
bench.Chat()
bench.Calls()

-- Load, then three clicks buy three
world.itemResults = { Listing(1, BELT, 100), Listing(2, BELT, 110), Listing(3, BELT, 120), Listing(4, BELT, 480) }
addon:ClickFlip(Find(BELT))
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = BELT })
addon:ClickFlip(Find(BELT))
bench.Equal("first bought", Bids(), 1)
bench.Check("row stays", Find(BELT) ~= nil)
bench.Equal("two left", Find(BELT) and Find(BELT).count, 2)
-- The results still show the one bought for a moment: it's passed over
bench.Advance(1)
addon:ClickFlip(Find(BELT))
local calls = table.concat(bench.Calls(), " ")
bench.Has("second click buys the next, at 110", calls, "PlaceBid(2, 110)", true)
bench.HasNot("and not the one bought", calls, "PlaceBid(1,", true)
bench.Advance(1)
addon:ClickFlip(Find(BELT))
bench.Equal("third click buys the last", Bids(), 1)
bench.Check("all three bought: row goes", Find(BELT) == nil)
bench.HasNot("no price warnings on the way", bench.Chat(), "is now", true)

-- The next one up costs too much: done, said once
world.itemResults = { Listing(11, CLOAK, 100), Listing(12, CLOAK, 470) }
addon:ClickFlip(Find(CLOAK))
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = CLOAK })
addon:ClickFlip(Find(CLOAK))
bench.Equal("cloak bought", Bids(), 1)
-- (its other variant is searched too: the same results here)
bench.Advance(1)
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = CLOAK })
bench.Check("next too dear: row goes", Find(CLOAK) == nil)
bench.Has("says why", bench.Chat(), "No more Bench Cloak under value", true)

-- No answer in time (user, 2026-11-29: "Myrmidon's Cape didn't load",
-- right after a full scan). Results in without an event: found when the
-- wait is up. Nothing at all: asks once more by itself, then says so.
local CAPE, SASH = 990052, 990053
bench.AddItem(CAPE, "Bench Cape", { sellPrice = 500 })
bench.AddItem(SASH, "Bench Sash", { sellPrice = 500 })
C_AuctionHouse.GetBrowseResults = function()
    return { { itemKey = { itemID = CAPE }, minPrice = 100 }, { itemKey = { itemID = SASH }, minPrice = 100 } }
end
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.Chat()
bench.Calls()
world.itemResults = { Listing(21, CAPE, 100) }
addon:ClickFlip(Find(CAPE))
bench.Advance(6)
addon:ClickFlip(Find(CAPE))
bench.Equal("results with no event: bought on the next click", Bids(), 1)
bench.HasNot("no 'didn't load'", bench.Chat(), "didn't load", true)

world.itemResults = {}
addon:ClickFlip(Find(SASH))
bench.Advance(6)
local searches = 0
for _, c in ipairs(bench.Calls()) do if c:find("SendSearchQuery", 1, true) then searches = searches + 1 end end
bench.Equal("no answer: asked twice (once more by itself)", searches, 2)
bench.HasNot("not given up yet", bench.Chat(), "didn't load", true)
bench.Advance(6)
bench.Has("then says so", bench.Chat(), "Bench Sash didn't load: the AH may be busy", true)
bench.Check("row stays to try again", Find(SASH) ~= nil)

-- After a buy the AH takes no searches for a moment: the search to check
-- what's left waits for it, and doesn't call the row done (user,
-- 2026-11-29: "the line goes away saying none left but if i scan again
-- the item comes back"; Twilight Gloves)
local GLOVES = 990054
bench.AddItem(GLOVES, "Bench Gloves", { sellPrice = 500 })
C_AuctionHouse.GetBrowseResults = function()
    return { { itemKey = { itemID = GLOVES, itemSuffix = 1 }, minPrice = 100 }, { itemKey = { itemID = GLOVES, itemSuffix = 2 }, minPrice = 100 } }
end
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.Chat()
bench.Calls()
world.itemResults = { Listing(31, GLOVES, 100), Listing(32, GLOVES, 100) }
addon:ClickFlip(Find(GLOVES))
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = GLOVES })
-- The buy: the AH busy and the results cleared while it refreshes
local placeBid = C_AuctionHouse.PlaceBid
C_AuctionHouse.PlaceBid = function(...)
    placeBid(...)
    world.ahReady, world.itemResults = false, {}
end
addon:ClickFlip(Find(GLOVES))
C_AuctionHouse.PlaceBid = placeBid
bench.Calls()
bench.Advance(1)
local early = 0
for _, c in ipairs(bench.Calls()) do if c:find("SendSearchQuery", 1, true) then early = early + 1 end end
bench.Equal("busy: no search sent yet", early, 0)
world.ahReady = true
world.itemResults = { Listing(32, GLOVES, 100) }
bench.Advance(1)
local sent = 0
for _, c in ipairs(bench.Calls()) do if c:find("SendSearchQuery", 1, true) then sent = sent + 1 end end
bench.Equal("ready again: searched", sent, 1)
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = GLOVES })
bench.HasNot("not called done", bench.Chat(), "No more Bench Gloves", true)
addon:ClickFlip(Find(GLOVES))
bench.Has("the second one bought", table.concat(bench.Calls(), " "), "PlaceBid(32, 100)", true)

-- Clicking Buy while the AH is still busy with the last buy sends nothing
-- (a buy sent then can be turned down, and its gold was put on another;
-- user, 2026-11-29): the row stays ready for the next click
local BELT2 = 990055
bench.AddItem(BELT2, "Bench Belt Two", { sellPrice = 500 })
C_AuctionHouse.GetBrowseResults = function() return { { itemKey = { itemID = BELT2 }, minPrice = 100 } } end
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.Chat()
bench.Calls()
world.itemResults = { Listing(41, BELT2, 100) }
addon:ClickFlip(Find(BELT2))
bench.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = BELT2 })
world.ahReady = false
addon:ClickFlip(Find(BELT2))
bench.HasNot("busy: nothing sent", table.concat(bench.Calls(), " "), "PlaceBid", true)
bench.Has("says to click again", bench.Chat(), "busy with your last buy", true)
world.ahReady = true
addon:ClickFlip(Find(BELT2))
bench.Has("next click buys", table.concat(bench.Calls(), " "), "PlaceBid(41, 100)", true)
bench.Done()
