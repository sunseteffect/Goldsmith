-- A new player's first scan: item details ship with Goldsmith, so the buy
-- list is full without asking the game for ~7,500 items (user, 2026-12-28).
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
db.seenItems = nil
WOW_PROJECT_ID = WOW_PROJECT_CAMELOT or 18
local addon = bench.Login("Mysticmead", { db = db })
local LINEN = 2589
local n = 0
for _ in pairs(addon:ShippedItems()) do n = n + 1 end
bench.Check("thousands ship", n > 7000, n)
local asked = 0
C_Item.IsItemDataCachedByID = function() return false end
C_Item.RequestLoadItemDataByID = function() asked = asked + 1 end
bench.Equal("Linen Cloth: a vendor pays 13c", (addon:SeenItem(LINEN)), 13)
bench.Check("nothing saved for it", not (GoldsmithDB.seenItems and GoldsmithDB.seenItems[LINEN]))
bench.Check("one that didn't ship: unknown", addon:SeenItem(995999) == nil)
addon:SetSetting("flipMin", 5)
GetMoney = function() return 1000000 end
C_AuctionHouse.GetBrowseResults = function() return { { itemKey = { itemID = LINEN }, minPrice = 2 } } end
bench.OpenAH()
addon:FindVendorFlips("pages")
bench.Advance(0.5)
bench.Equal("listed at once", #addon:GetFlips(), 1)
bench.Equal("nothing asked for", asked, 0)
-- The game's own is newer: that counts, and is kept
C_Item.IsItemDataCachedByID = function() return true end
local info = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id) if id == LINEN then return "Linen Cloth", "", 1, 5, 1, "", "", 20, "", 1, 20 end return info(id) end
bench.Equal("changed by a patch: the game's", (addon:SeenItem(LINEN)), 20)
C_Item.IsItemDataCachedByID = function() return false end
bench.Equal("and remembered", (addon:SeenItem(LINEN)), 20)
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
