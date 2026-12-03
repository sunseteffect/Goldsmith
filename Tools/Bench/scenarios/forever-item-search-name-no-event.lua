-- Forever: a scanned item's name comes in without an event. The Green
-- Tower still wasn't found in Items search until it was seen at the AH
-- (user, 2026-12-02), after the fix that waits for GET_ITEM_INFO_RECEIVED.
-- Item info is asked for too, and the index rebuilt after the last batch.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })

local TOWER = 990022
-- No event from either call; item info loads the name quietly
C_Item.RequestLoadItemDataByID = function() end
local infoAsked = 0
local realInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id, ...)
    if id == TOWER then
        infoAsked = infoAsked + 1
        C_Timer.After(0.5, function() bench.AddItem(TOWER, "Bench Green Tower", {}) end)
        return nil
    end
    return realInfo(id, ...)
end
GetItemInfo = C_Item.GetItemInfo

local function Found(text)
    for _, item in ipairs(addon:SearchItems(text, "All", 50)) do
        if item.itemID == TOWER then return true end
    end
    return false
end

GoldsmithDB.ownScan = { time = time(), method = "pages", auctions = 6, items = 1, group = addon:RealmGroup(),
    realm = GetRealmName(), seconds = 1, prices = { [TOWER] = { 245000, 245000, 6 } } }
addon:DataChanged()
bench.Check("no name yet: not found", not Found("green tower"))
bench.Advance(8)
bench.Check("item info asked for", infoAsked >= 1)
bench.Check("found with no event", Found("green tower"))
bench.Done()
