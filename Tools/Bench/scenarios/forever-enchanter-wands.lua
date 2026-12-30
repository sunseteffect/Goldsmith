-- Wands enchanters make can't be disenchanted: never valued or listed for it
-- (user, 2026-12-29: ten Dreambough Wands bought, "not a valid target")
local bench = dofile(BENCH_DIR .. "bench.lua")
local WAND, NEWWAND, SWORD = 249234, 990910, 990911
local db = bench.LoadSaved()
db.foreverTest = true
db.disenchant = nil
db.settings = db.settings or {}
db.settings.salvager, db.settings.disenchantReturn, db.settings.disenchantEach, db.settings.disenchantEverywhere = nil, nil, nil, nil
for _, id in ipairs({ WAND, NEWWAND, SWORD }) do
    bench.AddItem(id, "Bench Weapon " .. id, { quality = 2, level = 48, classID = 2, sellPrice = 15, stack = 1 })
end
db.unlearned = db.unlearned or {}
db.unlearned[990950] = { recipeID = 990950, profession = "Enchanting", outputItemID = NEWWAND, outputName = "Bench New Wand", reagents = {} }
local addon = bench.Login("Mysticmead", { db = db, bags = {} })
addon.GetRegionPrices = function() return { sold = 5000 } end
addon.GetMarketPrice = function() return 5000 end
addon.GetAHPrice = addon.GetMarketPrice
addon.GetSaleRate = function() return 0.8 end
addon.Disenchanter = function() return addon:CharKey() end
bench.Check("a sword that level: worth something", (addon:DisenchantValue(SWORD) or {}).value)
bench.Equal("Dreambough Wand: not", addon:DisenchantValue(WAND), nil)
bench.Equal("any wand an Enchanting recipe makes: not", addon:DisenchantValue(NEWWAND), nil)
GetMoney = function() return 100000000 end
local listed = {}
for _, e in ipairs((addon:DisenchantFlips({ [WAND] = { { 100, 5 } }, [NEWWAND] = { { 100, 5 } }, [SWORD] = { { 100, 5 } } }, {}))) do listed[e.itemID] = true end
bench.Check("the buy list: the sword only", listed[SWORD] and not listed[WAND] and not listed[NEWWAND])
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
