-- The buy list's cog opens its own Settings page, and each part of the list
-- can be turned off, or all of it (user, 2026-12-29)
local bench = dofile(BENCH_DIR .. "bench.lua")
WOW_PROJECT_ID = 18
local db = bench.LoadSaved()
db.foreverTest = true
db.settings = {}
local addon = bench.Login("Mysticmead", { db = db })
addon:SetSetting("flipMin", 0)
GetMoney = function() return 100000000 end
bench.AddItem(990501, "Bench Junk", { sellPrice = 5000 })
local results = { { itemKey = { itemID = 990501 }, minPrice = 100 } }
local reads = 0
C_AuctionHouse.GetBrowseResults = function() reads = reads + 1 return results end
bench.AddItem(990511, "Bench Dust", { sellPrice = 1 })
addon.Disenchanter = function() return addon:CharKey() end
local real = addon.DisenchantFlips
bench.Equal("on by default", addon:Setting("buyList"), true)
addon:SetSetting("flipDisenchant", false)
bench.Equal("disenchant off: not worked out", #real(addon, results), 0)
addon:SetSetting("flipDisenchant", true)
addon.DisenchantFlips = function()
    if addon:Setting("flipDisenchant") == false then return {} end
    return { { itemID = 990511, exit = "disenchant", sell = 2000, count = 1, cost = 1000, gain = 1000, low = 1000, limit = 1500 } }
end
local function Scan() addon:FindVendorFlips("pages") bench.Advance(3) end
bench.OpenAH()
Scan()
bench.Has("vendor row", bench.Screen(), "Bench Junk", true)
bench.Has("disenchant row", bench.Screen(), "Bench Dust", true)

-- The cog
local cog
for _, f in ipairs(bench.wow.frames) do if f.cog then cog = f.cog end end
bench.Check("a cog", cog ~= nil)
cog:Click()
bench.Advance(1)
bench.Check("opens Settings", GoldsmithSettings:IsShown())
local s = bench.Screen()
for _, t in ipairs({ "Most to spend on one item", "10% of your gold", "Buy to vendor", "Buy to disenchant", "Flips from the neutral AH", "Least each", "Least return",
    "VENDOR", "FLIPS", "DISENCHANT" }) do bench.Has("its page", s, t, true) end
bench.HasNot("short under a heading", s, "Flips: least return", true)
GoldsmithSettings:Search("least")
s = bench.Screen()
bench.Has("search says all of it", s, "Flips: least return", true)
bench.HasNot("and no page headings", s, "FLIPS", true)
bench.HasNot("not another page", s, "Worth crafting at", true)
GoldsmithSettings:Open("prices")
bench.HasNot("moved, not doubled", bench.Screen(), "Disenchant: least return", true)
bench.HasNot("no headings left over", bench.Screen(), "DISENCHANT", true)
GoldsmithSettings:Open("buying")
bench.HasNot("nor on Buy next", bench.Screen(), "Flips from the neutral AH", true)
GoldsmithSettings:Hide()

-- Each part, at once
addon:SetSetting("flipVendor", false)
bench.Advance(1)
bench.HasNot("vendor off", bench.Screen(), "Bench Junk", true)
bench.Has("the rest stays", bench.Screen(), "Bench Dust", true)
addon:SetSetting("flipVendor", true)
addon:SetSetting("flipDisenchant", false)
bench.Advance(1)
bench.HasNot("disenchant off", bench.Screen(), "Bench Dust", true)
bench.Has("vendor back", bench.Screen(), "Bench Junk", true)
addon:SetSetting("flipVendor", false)
bench.Advance(1)
bench.HasNot("both off: no box", bench.Screen(), "BUY TO VENDOR", true)
addon:SetSetting("flipVendor", true)
addon:SetSetting("flipDisenchant", true)

-- All of it
addon:SetSetting("buyList", false)
bench.Advance(1)
bench.HasNot("off: gone", bench.Screen(), "BUY UNDER VALUE", true)
local before = reads
Scan()
bench.Equal("nothing read after a scan", reads, before)
bench.Check("not left loading", not addon:FlipsLoading())
bench.HasNot("still gone", bench.Screen(), "BUY UNDER VALUE", true)
addon:SetSetting("buyList", true)
Scan()
bench.Has("on again: back with a scan", bench.Screen(), "Bench Junk", true)
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
