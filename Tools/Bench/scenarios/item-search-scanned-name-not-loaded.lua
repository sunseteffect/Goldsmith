-- Forever: a scanned item whose name the game hasn't loaded yet. A scan
-- has IDs, not names, so search skipped it: The Green Tower, 6 on the AH,
-- wasn't found until it was searched for in the AH (user, 2026-11-29).
-- Goldsmith now asks for the name, and search finds it once it's in.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })

local TOWER = 990021
local asked = 0
C_Item.RequestLoadItemDataByID = function(id)
    if id ~= TOWER then return end
    asked = asked + 1
    -- The game answers a moment later
    C_Timer.After(0.5, function()
        bench.AddItem(TOWER, "Bench Green Tower", {})
        bench.Fire("GET_ITEM_INFO_RECEIVED", TOWER, true)
    end)
end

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
bench.Equal("its name asked for", asked, 1)
bench.Advance(4)
bench.Check("found once the name is in", Found("green tower"))
bench.Equal("asked for once", asked, 1)
bench.Done()
