-- The AH panel's buy list is what this character's gold buys (user,
-- 2026-12-28): rows cut to it, what it can't buy left out, so a dear
-- disenchant row doesn't push out the vendor rows a new character can buy.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local CHEAP, MID, DEAR = 990001, 990002, 990003
bench.AddItem(CHEAP, "Bench Sword", { sellPrice = 500 })
bench.AddItem(MID, "Bench Axe", { sellPrice = 5000 })
bench.AddItem(DEAR, "Bench Bow", { sellPrice = 90000 })
addon:SetSetting("flipMin", 50)
local money = 5000
GetMoney = function() return money end
C_AuctionHouse.GetBrowseResults = function()
    return { { itemKey = { itemID = CHEAP }, minPrice = 100 },
        { itemKey = { itemID = MID, itemSuffix = 1 }, minPrice = 2000 }, { itemKey = { itemID = MID, itemSuffix = 2 }, minPrice = 2400 },
        { itemKey = { itemID = MID, itemSuffix = 3 }, minPrice = 3000 }, { itemKey = { itemID = DEAR }, minPrice = 50000 } }
end
bench.OpenAH()
addon:FindVendorFlips("pages")
bench.Advance(3)
local function Row(id) for _, e in ipairs(addon:GetFlips()) do if e.itemID == id then return e end end end
bench.Check("the cheap one: listed", Row(CHEAP) ~= nil)
bench.Check("too dear: not listed", Row(DEAR) == nil)
bench.Equal("three listed, gold for two", Row(MID) and Row(MID).count, 2)
bench.Equal("their cost", Row(MID) and Row(MID).cost, 4400)
bench.Equal("their gain", Row(MID) and Row(MID).gain, 5600)
bench.HasNot("not on the screen", bench.Screen(), "Bench Bow", true)
-- Gold spent elsewhere: the row it can't buy goes
money = 500
addon:RefreshFlips()
bench.Advance(1)
bench.Has("1s one still there", bench.Screen(), "Bench Sword", true)
bench.HasNot("20s one gone", bench.Screen(), "Bench Axe", true)
money = 50
addon:RefreshFlips()
bench.Has("nothing: says why", bench.Screen(), "Nothing under value you have the gold for.", true)
money = 1000000
addon:RefreshFlips()
bench.Equal("plenty: all of them", Row(MID) and Row(MID).count, 3)
bench.Check("and the dear one", Row(DEAR) ~= nil)
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
