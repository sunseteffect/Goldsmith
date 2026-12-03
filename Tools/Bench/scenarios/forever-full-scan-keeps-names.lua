-- Forever: a full scan keeps the names it reads. The game won't look up an
-- item you haven't seen this session (name and item info both nil for The
-- Green Tower, in the scan and on the AH; user, 2026-12-02), so Items
-- search missed it. The scan's own names are used instead.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })
local TOWER, CLOTH = 990091, 990092
-- classID 7: the bench runs the retail client, whose scan skips gear
bench.AddItem(TOWER, "Bench Green Tower", { stack = 1, classID = 7 })
bench.AddItem(CLOTH, "Bench Cloth", { stack = 20, classID = 7 })
local listings = { { TOWER, "Bench Green Tower", 1, 245000 }, { CLOTH, "Bench Cloth", 20, 600 } }
local asked = false
C_AuctionHouse.ReplicateItems = function() asked = true end
C_AuctionHouse.GetNumReplicateItems = function() return asked and #listings or 0 end
C_AuctionHouse.GetReplicateItemInfo = function(i)
    local l = listings[i + 1]
    if not l then return nil end
    return l[2], 0, l[3], 1, true, 1, 0, 0, 0, l[4], 0, false, nil, "someone", nil, 0, l[1], true
end
-- The game knows neither name outside the scan
local realName = C_Item.GetItemNameByID
C_Item.GetItemNameByID = function(id) if id == TOWER then return nil end return realName(id) end
C_Item.RequestLoadItemDataByID = function() end
local realInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id, ...) if id == TOWER then return nil end return realInfo(id, ...) end
GetItemInfo = C_Item.GetItemInfo

GoldsmithDB.lastFullRequest = 0
GoldsmithDB.ownScan = nil
GoldsmithDB.scanItemsSeen, GoldsmithDB.fullScanSeen = nil, nil
bench.OpenAH()
bench.Advance(1)
addon:ScanAH()
bench.Advance(40)
local scan = GoldsmithDB.ownScan
bench.Check("full scan saved", scan and scan.method == "full", tostring(scan and scan.method))
bench.Equal("its name kept", scan and scan.names and scan.names[TOWER], "Bench Green Tower")
bench.CloseAH()
addon:DataChanged()
local found = false
for _, item in ipairs(addon:SearchItems("green tower", "All", 50)) do
    if item.itemID == TOWER then found = true end
end
bench.Check("Items search finds it", found)
bench.Done()
