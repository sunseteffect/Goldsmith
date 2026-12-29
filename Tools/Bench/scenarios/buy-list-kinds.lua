-- The buy list shows one way out only, picked above it (user, 2026-12-29:
-- "can i get a check box to filter by like DE only")
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
addon:SetSetting("flipMin", 0)
GetMoney = function() return 100000000 end
local results = {}
for i = 1, 3 do
    bench.AddItem(990400 + i, "Bench Vendor " .. i, { sellPrice = 5000 })
    results[i] = { itemKey = { itemID = 990400 + i }, minPrice = 100 }
end
C_AuctionHouse.GetBrowseResults = function() return results end
local function Row(id, name, exit)
    bench.AddItem(id, name, { sellPrice = 1 })
    return { itemID = id, exit = exit, sell = 2000, count = 1, cost = 1000, gain = 1000, low = 1000, limit = 1500 }
end
local de, ah = { Row(990411, "Bench Dust", "disenchant"), Row(990412, "Bench Robe", "disenchant") }, { Row(990421, "Bench Flip", "ah") }
addon.DisenchantFlips = function() return de end
addon.NeutralFlips = function() return ah end
local function Scan() addon:FindVendorFlips("pages") bench.Advance(3) end
bench.OpenAH()
Scan()
local s = bench.Screen()
for _, t in ipairs({ "All 6", "DE 2", "AH 1", "Vendor 3" }) do bench.Has("choice", s, t, true) end
bench.Has("all of them", s, "6 items", true)
bench.Has("what clicks do", s, "Click twice: buy", true)
bench.Has("and shift-click", s, "Shift-click: search", true)
bench.Has("vendor rows tagged beside the others", s, "V Bench Vendor 1", true)
bench.Click("DE 2")
s = bench.Screen()
bench.Has("DE only: the totals too", s, "2 items", true)
bench.Has("a DE row", s, "Bench Dust", true)
bench.HasNot("no flip", s, "Bench Flip", true)
bench.HasNot("no vendor row", s, "Bench Vendor", true)
bench.Has("the others can still be picked", s, "Vendor 3", true)
Scan()
bench.HasNot("kept after a scan", bench.Screen(), "Bench Vendor", true)
bench.Click("Vendor 3")
bench.Has("vendor rows", bench.Screen(), "Bench Vendor 2", true)
bench.HasNot("no DE", bench.Screen(), "Bench Dust", true)
bench.Click("AH 1")
bench.Has("one flip", bench.Screen(), "1 item,", true)
ah = {}
Scan()
bench.Has("none of those now: all", bench.Screen(), "5 items", true)
bench.HasNot("and no empty choice", bench.Screen(), "AH 0", true)
de = {}
Scan()
bench.HasNot("one kind: nothing to pick", bench.Screen(), "All 3", true)
bench.Has("vendor only: the title says so", bench.Screen(), "BUY TO VENDOR", true)
bench.HasNot("and no tags", bench.Screen(), "V Bench", true)
results = {}
Scan()
bench.HasNot("nothing: no choices", bench.Screen(), "All 0", true)
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
