-- TSM's region sales confirm a price (Forever, user 2026-12-26): the TSM
-- app synced only Horde realm data, so on an Alliance character DBMarket
-- was empty. Refined Deeprock Salt (161 listed at 9.79g, cost 3.75s, 131
-- sold a day in the region) was "not counted" and its ready cooldown left
-- off the to-do.
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
db.foreverTest = true
local SALT = 15409
-- TSM as an Alliance character sees it: region data, no realm data
local region = { dbregionsaleavg = 252500, dbregionmarketavg = 138310, dbregionhistorical = 378699 }
local tsmOn = false
TSM_API = { GetCustomPriceValue = function(source, item)
    if not tsmOn or item ~= "i:" .. SALT then return nil end
    source = source:lower()
    if source == "dbregionsoldperday*1000" then return 130812 end
    if source == "dbregionsalerate*1000" then return 805 end
    return region[source]
end }
local addon = bench.Login("Kaelith Deepthorn", { db = db })
-- In Forever every item is the current expansion; Forever mode on the
-- bench still has retail's
addon.GetCurrentExpansion = function() return 0 end
addon.GetItemExpansion = function() return 0 end
addon.GetRecipeExpansion = function() return 0 end
local recipe
for _, r in pairs(GoldsmithDB.recipes) do if r.outputItemID == SALT then recipe = r end end
bench.Check("salt recipe known (what this tests)", recipe ~= nil)
if not recipe then bench.Done() return end

local before = addon:GetRecipeProfit(recipe, SALT)
bench.Check("without TSM: not counted", before.doubtPrice ~= nil and before.profit == nil)

tsmOn = true
addon:DataChanged()
local info = addon:GetRecipeProfit(recipe, SALT)
bench.Check("region sales: counted", not info.unconfirmed and info.profit and info.profit > 0,
    tostring(info.unconfirmed) .. " " .. tostring(info.profit))
bench.Check("capped at what it sells for", info.price and info.price <= 252500 * 2, tostring(info.price))

-- Ready: on the to-do
local key
for k, c in pairs(GoldsmithDB.characters) do
    if c.name == "Kaelith Deepthorn" then key = k end
end
addon.GetCooldowns = function() return { { recipe = recipe, charKey = key, ready = true } } end
local found = false
for _, c in ipairs(addon:GetCooldownCrafts("All")) do if c.recipe == recipe then found = true end end
local why = addon:WhyNotRecommended(recipe, info)
bench.Check("a ready cooldown craft", found, "why not: " .. tostring(why) .. " canAuction " .. tostring(addon:CanAuction(SALT)) .. " margin " .. tostring(info.margin) .. " min " .. tostring(addon:Setting("minROI")) .. " partial " .. tostring(info.partial))
local todo = addon:GetCharacterTodo("All")
local onList = false
for _, item in ipairs(todo[key] and todo[key].items or {}) do
    if item.recipe == recipe and item.cooldown then onList = true end
end
bench.Check("on Kaelith's to-do", onList)
TSM_API = nil
bench.Done()
