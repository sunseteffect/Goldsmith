-- Flips from the neutral AH in the buy list (NeutralFlips.lua, from the lab;
-- user, 2026-12-27: "lets bring it into main as well")
local bench = dofile(BENCH_DIR .. "bench.lua")
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local db = bench.LoadSaved()
db.foreverTest = true
db.disenchant, db.dealBuys = nil, nil
db.lab = { deLog = {}, betweenAH = {} }
db.settings = db.settings or {}
db.settings.neutralFlips = nil
local addon = bench.Login("Mysticmead", { db = db })
addon:DisenchantDB()
bench.Equal("used in the lab: on", addon:Setting("neutralFlips"), true)
GoldsmithDB.settings.neutralFlips = nil
bench.Equal("off for everyone else", addon:Setting("neutralFlips"), false)
addon:SetSetting("flipMin", 0)
addon:SetSetting("flipEach", 0)
addon:SetSetting("neutralFlips", true)
for _, c in pairs(GoldsmithDB.characters) do if c.professions then c.professions.Enchanting = nil end end
GetMoney = function() return 10000000 end
local CLOTH, CLOSE, THIN, DEAD, HELM, SPIKE, SURE = 990101, 990102, 990103, 990104, 990105, 990106, 990107
for id, name in pairs({ [CLOTH] = "Bench Cloth", [CLOSE] = "Bench Herb", [THIN] = "Bench Gem", [DEAD] = "Bench Dye",
    [SPIKE] = "Bench Icecap" }) do bench.AddItem(id, name, { classID = 7, stack = 20, sellPrice = 1 }) end
bench.AddItem(HELM, "Bench Helm", { classID = 4, quality = 2, stack = 1, sellPrice = 1 })
bench.AddItem(SURE, "Bench Scrap", { classID = 7, stack = 20, sellPrice = 900 })
addon.GetDemand = function(_, id) if id == DEAD then return 0.5 end return 50 end
addon.ScanUsualPrice = function(_, id) if id == SPIKE then return 1000 end end
addon.GetRegionPrices = function() return nil end
addon.UsualPrice = function() return nil end
local now = time()
GoldsmithDB.ownScan = { time = now - 3600, prices = {
    [CLOTH] = { 1000, 1000, 50 }, [CLOSE] = { 1000, 1000, 50 }, [THIN] = { 5000, 5000, 1 }, [DEAD] = { 1000, 1000, 50 },
    [HELM] = { 100000, 100000, 5 }, [SPIKE] = { 6000, 6000, 40 }, [SURE] = { 1000, 1000, 10 } } }
GoldsmithDB.neutralScan = { time = now, neutral = true, prices = {
    [CLOTH] = { 500, 500, 20 }, [CLOSE] = { 900, 900, 20 }, [THIN] = { 1000, 1000, 5 }, [DEAD] = { 500, 500, 20 },
    [HELM] = { 50000, 50000, 2 }, [SPIKE] = { 1950, 1950, 30 }, [SURE] = { 500, 500, 2 } } }
local listings = {}
for id, p in pairs(GoldsmithDB.neutralScan.prices) do listings[id] = { { p[1], 1, { itemID = id } } } end
local function Flips(bid)
    local out = {}
    for _, e in ipairs(addon:NeutralFlips(listings, bid)) do out[e.itemID] = e end
    return out
end
local neutral = false
addon.AtNeutralAH = function() return neutral end
bench.Check("at your own AH: nothing", next(Flips()) == nil)
bench.Equal("nor a word about it", addon:NeutralFlipsNeed(), nil)
neutral = true
local f = Flips()
bench.Equal("a fifth of the 50 listed at home", f[CLOTH] and f[CLOTH].count, 10)
bench.Near("4s 50c each after the cut", f[CLOTH] and f[CLOTH].gain, 4500, 1)
bench.Near("pay at most: 15% back", f[CLOTH] and f[CLOTH].limit, 950 / 1.15, 1)
bench.Check("5% isn't worth it", f[CLOSE] == nil)
bench.Check("one listed at home: no market", f[THIN] == nil)
bench.Check("hardly sells: no", f[DEAD] == nil)
bench.Equal("gear: one", f[HELM] and f[HELM].count, 1)
bench.Check("one seller's price isn't counted", f[SPIKE] == nil)
GoldsmithDB.neutralScan.prices[SPIKE] = { 700, 700, 30 }
listings[SPIKE][1][1] = 700
local spike = Flips()[SPIKE]
bench.Check("cheap enough for its usual price: listed, marked", spike and spike.spike == true)
bench.Near("counted at the usual 10s, not the 60s listed", spike and spike.sell, 950, 1)
bench.Check("bid only: no", Flips({ [CLOTH] = 500 })[CLOTH] == nil)
-- Its own limits, apart from the vendor rows' (user, 2026-12-29)
addon:SetSetting("flipMin", 5000)
bench.Check("the vendor minimum doesn't count", Flips()[CLOTH] ~= nil)
addon:SetSetting("flipMin", 0)
addon:SetSetting("flipEach", 500)
bench.Check("4s 50c each: under 5s", Flips()[CLOTH] == nil)
bench.Check("the helm makes 4g 50s", Flips()[HELM] ~= nil)
addon:SetSetting("flipEach", 0)
addon:SetSetting("flipReturn", 5)
bench.Check("5% is enough when you say so", Flips()[CLOSE] ~= nil)
addon:SetSetting("flipReturn", 50)
bench.Near("50%: pay less at most", Flips()[CLOTH] and Flips()[CLOTH].limit, 950 / 1.5, 1)
addon:SetSetting("flipReturn", nil)
bench.Equal("15% to start with", addon:Setting("flipReturn"), 15)
GetMoney = function() return 100000 end
bench.Check("5g of 10g for one helm: too much", Flips()[HELM] == nil)
bench.Check("5s cloth: fine", Flips()[CLOTH] ~= nil)
GetMoney = function() return 10000000 end
addon:SetSetting("neutralFlips", false)
bench.Check("off: nothing", next(Flips()) == nil)
addon:SetSetting("neutralFlips", true)

-- Its hover
local lines = {}
local tip = { AddLine = function(_, t) table.insert(lines, tostring(t)) end,
    AddDoubleLine = function(_, a, b) table.insert(lines, tostring(a) .. " | " .. tostring(b)) end }
addon.ledger:addRevenue("Tailoring", "Bench Cloth", 4, 4000, 2000, false, 0, "paid", CLOTH)
addon:AddNeutralFlipLines(tip, f[CLOTH])
local text = table.concat(lines, "\n")
bench.Has("here", text, "Buy here | 5s", true)
bench.Has("at home", text, "Listed at home | 10s", true)
bench.Has("what you sold before", text, "You've sold | 4, about 10s", true)
bench.Has("profit each", text, "Profit each | 4s 50c", true)
table.insert(GoldsmithDB.entries, { type = "COST", kind = "DEPOSIT", item = "Bench Cloth", itemID = CLOTH, quantity = 6, totalCopper = 10, timestamp = now })
table.insert(GoldsmithDB.entries, { type = "COST", kind = "DEPOSIT", item = "Bench Cloth", itemID = CLOTH, quantity = 3, totalCopper = 10, timestamp = now, neutral = true })
lines = {}
addon:AddNeutralFlipLines(tip, f[CLOTH])
-- The other faction's sales aren't from this AH
-- (as saved: a name and a realm, the character under both)
GoldsmithDB.characters["Bench Other-Bench"] = { name = "Bench Other", realm = "Bench", stock = {}, auctions = {},
    faction = UnitFactionGroup("player") == "Horde" and "Alliance" or "Horde" }
table.insert(GoldsmithDB.entries, { type = "REVENUE", item = "Bench Cloth", itemID = CLOTH, quantity = 9, totalCopper = 90, timestamp = now, character = "Bench Other", realm = "Bench" })
table.insert(GoldsmithDB.entries, { type = "COST", kind = "DEPOSIT", item = "Bench Cloth", itemID = CLOTH, quantity = 9, totalCopper = 10, timestamp = now, character = "Bench Other", realm = "Bench" })
lines = {}
addon:AddNeutralFlipLines(tip, f[CLOTH])
bench.Has("of those posted at home", table.concat(lines, "\n"), "You've sold | 4 of 6 posted, about 10s", true)
lines = {}
addon:AddNeutralFlipLines(tip, f[HELM])
bench.HasNot("one: no profit each", table.concat(lines, "\n"), "Profit each", true)
lines = {}
addon:AddNeutralFlipLines(tip, spike)
bench.Has("says it counts the usual price", table.concat(lines, "\n"), "Usually about 10s, so counted at that", true)

-- An old scan at home: said, nothing listed
GoldsmithDB.ownScan.time = now - 3 * 86400
bench.Check("old scan at home: nothing", next(Flips()) == nil)
bench.Has("says to scan it", addon:NeutralFlipsNeed() or "", "Scan your faction's AH first", true)
GoldsmithDB.ownScan.time = now - 3600

-- Bought: the hover says what for, also on the character it's mailed to
addon:NoteBuyFor(f[CLOTH])
addon.ledger:addCost("Tailoring", "Bench Cloth", 10, 5000, "PURCHASE", CLOTH)
addon.HeldAnywhere = function() return 10 end
bench.Equal("bought to sell", addon:BoughtFor(CLOTH), "ah")
addon.GetAHPrice = function() return 1000 end
addon.GetRegionPrices = function() return { sold = 1000 } end
lines = {}
GameTooltip.AddLine, GameTooltip.AddDoubleLine = tip.AddLine, tip.AddDoubleLine
for _, fn in ipairs(callbacks) do fn(GameTooltip, { id = CLOTH, lines = { { leftText = "Bench Cloth" } } }) end
bench.Has("hover", table.concat(lines, "\n"):lower(), "bought: sell on the ah", true)
bench.Done()
