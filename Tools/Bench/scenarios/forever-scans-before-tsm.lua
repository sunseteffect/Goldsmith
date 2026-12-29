-- Your own scans before TSM's usual price, for any item they saw (user's
-- screen, 2026-12-29): a writ 7s 90c on the AH, about 4s for days, read
-- 49s 96c by TSM, and a flip counted on 7s 90c
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })
local WRIT, STEADY, BAUXITE, NEW = 990301, 990302, 990303, 990304
for id, name in pairs({ [WRIT] = "Bench Writ", [STEADY] = "Bench Steady", [BAUXITE] = "Bench Ore", [NEW] = "Bench New" }) do
    bench.AddItem(id, name, { classID = 7, stack = 20, sellPrice = 1 })
end
local tsm = { DBHistorical = { [WRIT] = 4996, [STEADY] = 4996, [NEW] = 4996 } }
TSM_API = { GetCustomPriceValue = function(source, item)
    return tsm[source] and tsm[source][tonumber(item:match("i:(%d+)"))]
end }
local anchor = time({ year = 2026, month = 1, day = 1, hour = 12 })
local d = date("*t")
local today = math.floor((time({ year = d.year, month = d.month, day = d.day, hour = 12 }) - anchor) / 86400 + 0.5)
GoldsmithDB.marketHistory = GoldsmithDB.marketHistory or {}
-- Older days dear, the last ones about 4s, today 7s 90c
GoldsmithDB.marketHistory[WRIT] = (today - 12) .. ":9900,8580,3000,,,,,,400,400,410,390,790"
GoldsmithDB.marketHistory[STEADY] = (today - 5) .. ":5000,5000,4990,5010,5000,790"
GoldsmithDB.marketHistory[NEW] = today .. ":790"
for _, id in ipairs({ WRIT, STEADY, NEW }) do GoldsmithDB.priceHistory[id] = nil end
addon.GetSearchPrice = function(_, id) if id == WRIT or id == STEADY or id == NEW then return 790 end end
bench.Equal("low for days: today's price", addon:GetAHPrice(WRIT), 790)
bench.Equal("steady at 50s: a lone cheap one isn't the price", addon:GetAHPrice(STEADY), 4996)
bench.Equal("first seen today: TSM's", addon:GetAHPrice(NEW), 4996)
bench.Equal("usual from the last week, not the dear days before", addon:ScanUsualPrice(WRIT), 400)
bench.Equal("one day: no usual", addon:ScanUsualPrice(NEW), nil)
-- Same number as the hover's "Today vs usual", tracked items too
local h = {}
for back = 1, 18 do h[date("%Y-%m-%d", time() - back * 86400)] = back <= 7 and 830 or 1600 end
GoldsmithDB.priceHistory[BAUXITE] = h
addon.GetMarketPrice = function() return 1100 end
local insight = addon:GetPriceInsight(BAUXITE)
bench.Equal("as the hover says", addon:ScanUsualPrice(BAUXITE), insight and insight.usual)
bench.Equal("which is 8s 30c", addon:ScanUsualPrice(BAUXITE), 830)
-- Flips
addon:SetSetting("flipMin", 0)
addon:SetSetting("flipEach", 0)
addon:SetSetting("neutralFlips", true)
addon.AtNeutralAH = function() return true end
addon.GetDemand = function() return 50 end
addon.GetRegionPrices = function() return { sold = 5000 } end
GoldsmithDB.ownScan = { time = time() - 60, prices = { [WRIT] = { 790, 790, 30 }, [BAUXITE] = { 1100, 1100, 882 } } }
GoldsmithDB.neutralScan = { time = time(), neutral = true, prices = { [WRIT] = { 401, 401, 17 }, [BAUXITE] = { 650, 650, 328 } } }
local out = {}
for _, e in ipairs(addon:NeutralFlips({ [WRIT] = { { 401, 1, { itemID = WRIT } } }, [BAUXITE] = { { 650, 1, { itemID = BAUXITE } } } })) do out[e.itemID] = e end
bench.Check("the writ at 4s 1c, usually 4s: no flip", out[WRIT] == nil)
bench.Near("the ore counts at 8s 30c, less the cut", out[BAUXITE] and out[BAUXITE].sell, 788.5, 1)
-- Listed high for days, sold for far less: what it sells for (the user's
-- shredder pages: 1g asked, 3s paid)
local sold = { [WRIT] = 5000, [BAUXITE] = 700 }
addon.GetRegionPrices = function(_, id) return { sold = sold[id] } end
local function Ore(here)
    GoldsmithDB.neutralScan.prices[BAUXITE] = { here, here, 328 }
    return addon:NeutralFlips({ [BAUXITE] = { { here, 1, { itemID = BAUXITE } } } })[1]
end
bench.Check("sells for 7s: 6s 50c doesn't pay", Ore(650) == nil)
local e = Ore(400)
bench.Near("counted at the 7s it sells for", e and e.sell, 665, 1)
local lines = {}
local tip = { AddLine = function(_, t) table.insert(lines, tostring(t)) end, AddDoubleLine = function() end }
addon:AddNeutralFlipLines(tip, e)
bench.Has("says so", table.concat(lines, "\n"), "in the region (TSM), so counted at that", true)
bench.Done()
