-- The buy list stays 20 minutes, saying how old it is from 5, and a quick
-- scan keeps the counts of the last full one (user, 2026-12-29: 82g to make
-- became 8g on a second scan; "oh i took too long ... disappeared")
local bench = dofile(BENCH_DIR .. "bench.lua")
WOW_PROJECT_ID = 18
local db = bench.LoadSaved()
db.foreverTest = true
db.settings = {}
local addon = bench.Login("Mysticmead", { db = db })
addon:SetSetting("flipMin", 0)
addon.DisenchantFlips = function() return {} end
GetMoney = function() return 100000000 end
local SAME, MOVED, NEW = 990601, 990602, 990603
bench.AddItem(SAME, "Bench Same", { sellPrice = 5000 })
bench.AddItem(MOVED, "Bench Moved", { sellPrice = 5000 })
bench.AddItem(NEW, "Bench New", { sellPrice = 5000 })
local quick = { { itemKey = { itemID = SAME }, minPrice = 100 }, { itemKey = { itemID = MOVED }, minPrice = 150 }, { itemKey = { itemID = NEW }, minPrice = 100 } }
C_AuctionHouse.GetBrowseResults = function() return quick end
local function Find(id) for _, e in ipairs(addon:GetFlips()) do if e.itemID == id then return e end end end
local function Text() return table.concat(bench.Screen(), "\n") end
bench.OpenAH()
local function Full() addon:FindVendorFlips("full", { [SAME] = { [100] = 20, [120] = 3 }, [MOVED] = { [100] = 9 } }) bench.Advance(3) end
local function Quick() addon:FindVendorFlips("pages", quick) bench.Advance(3) end

Quick()
bench.Equal("no full scan yet: one each", Find(SAME) and Find(SAME).count, 1)
bench.Check("and not marked", not Find(SAME).counted)
Full()
bench.Equal("full: all 23", Find(SAME) and Find(SAME).count, 23)
bench.Has("full: exact", Text(), "\nx23", true)
Quick()
bench.Equal("quick after it: still 23", Find(SAME) and Find(SAME).count, 23)
bench.Equal("with the same to make", Find(SAME).gain, 20 * 4900 + 3 * 4880)
bench.Has("marked ~", Text(), "~x23", true)
bench.Equal("another price: only what it saw", Find(MOVED) and Find(MOVED).count, 1)
bench.Equal("at the new price", Find(MOVED).low, 150)
bench.Equal("new on the AH: listed", Find(NEW) and Find(NEW).count, 1)

-- The cheapest sold, or somebody went under it: the rest still counts
quick[1].minPrice = 120
Quick()
bench.Equal("the cheap ones sold: the 3 dearer left", Find(SAME) and Find(SAME).count, 3)
bench.Check("marked", Find(SAME).counted)
quick[1].minPrice = 90
Quick()
bench.Equal("undercut: one more", Find(SAME) and Find(SAME).count, 24)
bench.Equal("cheapest is the new one", Find(SAME).low, 90)
quick[1].minPrice = 100
Quick()
bench.Equal("the full scan's own list is untouched", Find(SAME) and Find(SAME).count, 23)

-- Its age
bench.HasNot("fresh: no age", Text(), "min ago, some", true)
bench.Advance(5 * 60)
bench.Has("5 minutes: says so", Text(), "Scanned 5 min ago, some may be gone", true)
bench.Advance(2 * 60)
bench.Has("counts up", Text(), "Scanned 7 min ago", true)
bench.Has("still there", Text(), "Bench Same", true)
bench.Advance(14 * 60)
bench.HasNot("after 20: gone", Text(), "Bench Same", true)

-- Counts older than 20 minutes aren't kept
Quick()
bench.Equal("too old to keep", Find(SAME) and Find(SAME).count, 1)
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
