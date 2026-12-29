-- What a deal list costs, and what your gold makes when it can't buy it all
-- (user, 2026-11-29: "how much would that even cost to buy all those 80
-- items. i only have 1g92s"). Best return first: whole items, then a share.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")

local SWORD, AXE = 990001, 990002
bench.AddItem(SWORD, "Bench Sword", { sellPrice = 500 })
bench.AddItem(AXE, "Bench Axe", { sellPrice = 500 })
addon:SetSetting("flipMin", 50)
-- Either one, not both (what it can't buy isn't listed: buy-list-your-gold)
GetMoney = function() return 450 end

C_AuctionHouse.GetBrowseResults = function()
    return { { itemKey = { itemID = SWORD }, minPrice = 100 }, { itemKey = { itemID = AXE }, minPrice = 400 } }
end
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.Equal("both listed", #addon:GetFlips(), 2)
local cost = 0
for _, e in ipairs(addon:GetFlips()) do cost = cost + e.cost end
bench.Equal("buying all costs 5s", cost, 500)
-- Sword: 1s buys +4s. Axe: the other 3s 50c buys most of its +1s
bench.Equal("4s 50c makes 4s 88c", addon:FlipGainFor(450), 488)
bench.Equal("2s: the sword only", addon:FlipGainFor(200), 400)
bench.Equal("enough for all makes all", addon:FlipGainFor(100000), 500)
bench.Equal("no gold makes nothing", addon:FlipGainFor(0), 0)
-- The list header: what buying all costs, with its ROI (user, 2026-12-20).
-- 5s buys 5s of gain: 100%
bench.OpenAH()
bench.Has("ROI next to the cost", bench.Screen(), "(100% ROI)")
bench.Done()
