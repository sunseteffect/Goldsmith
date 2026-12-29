-- The AH panel's buy list: gear the game hasn't loaded read "item 12418"
-- and stayed that way (user's screen, 2026-12-28, Forever). The scan's own
-- name shows, else the row is named once the game has it.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local KNOWN, LATE = 990001, 990002
bench.AddItem(KNOWN, "Bench Sword", { sellPrice = 500 })
bench.AddItem(LATE, "Bench Axe", { sellPrice = 500 })
addon:SetSetting("flipMin", 50)
GoldsmithDB.ownScan = GoldsmithDB.ownScan or { prices = {}, time = time() }
GoldsmithDB.ownScan.names = { [KNOWN] = "Sword From Scan" }
local byID, loaded = C_Item.GetItemNameByID, {}
C_Item.GetItemNameByID = function(id)
    if (id == KNOWN or id == LATE) and not loaded[id] then return nil end
    return byID(id)
end
C_AuctionHouse.GetBrowseResults = function()
    return { { itemKey = { itemID = KNOWN }, minPrice = 100 }, { itemKey = { itemID = LATE }, minPrice = 200 } }
end
bench.OpenAH()
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.Equal("both listed", #addon:GetFlips(), 2)
bench.Has("the scan's name", bench.Screen(), "Sword From Scan x1", true)
bench.HasNot("no number for it", bench.Screen(), "item " .. KNOWN, true)
bench.Has("no name anywhere yet: its number", bench.Screen(), "item " .. LATE .. " x1", true)
loaded[LATE] = true
bench.Fire("ITEM_DATA_LOAD_RESULT", LATE, true)
bench.Advance(1)
bench.Has("loaded: named", bench.Screen(), "Bench Axe x1", true)
bench.HasNot("no number left", bench.Screen(), "item " .. LATE, true)
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
