-- The profession window counted a material at what your past crafts of it
-- cost when cheaper than today's price: Bolt of Woolen Cloth at 3s 20c
-- (made a week before) though it was just bought at 3s 69c (user,
-- 2026-12-28, Forever). Now as the Crafts tab counts it.
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
db.foreverTest = true
db.materialPicks = nil -- a Buy or Craft pick decides by itself
local addon = bench.Login("Kaelith Deepthorn", { db = db })
local BOLT = 2997
bench.Check("past bolt crafts saved (what this tests)", (addon:GetCraftedCost(BOLT) or 0) > 0)
local crafted = addon:GetCraftedCost(BOLT)
local market, making = addon.GetMarketPriceInfo, addon.CraftUnitCost
addon.GetMarketPriceInfo = function(self, id, ...) if id == BOLT then return crafted + 50, "AH" end return market(self, id, ...) end
addon.CraftUnitCost = function() return nil end
addon.SalvageUnitCost = function() return nil end
bench.Equal("today's price, not the past craft", addon:TodaysMaterialCost(BOLT, "Bolt of Woolen Cloth"), crafted + 50)
addon.CraftUnitCost = function(_, id) if id == BOLT then return 100, 0.1 end end
bench.Equal("crafting it now, when that's cheaper", addon:TodaysMaterialCost(BOLT, "Bolt of Woolen Cloth"), 100)
addon.CraftUnitCost = function() return nil end
addon.GetMarketPriceInfo = function() return nil end
bench.Check("no price today: what making it cost", (addon:TodaysMaterialCost(BOLT, "Bolt of Woolen Cloth") or 0) > 0)
addon.GetMarketPriceInfo, addon.CraftUnitCost = market, making
bench.Done()
