-- After a scan the buy list's box is there at once with "Loading", and the
-- items' details are asked for a few a frame (user, 2026-12-28: "after a
-- scan it takes liek ten seconds it lags then the list apears", "i may
-- close the AH before i know more is coming").
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })
GoldsmithDB.seenItems = nil
addon:SetSetting("flipMin", 50)
GetMoney = function() return 1000000 end
local FIRST, COUNT = 995000, 300
local results, slow, asked = {}, {}, {}
for i = 1, COUNT do
    bench.AddItem(FIRST + i, "Bench Slow " .. i, { sellPrice = i == 7 and 5000 or 1 })
    results[i] = { itemKey = { itemID = FIRST + i }, minPrice = 100 }
    slow[FIRST + i] = true
end
local info = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id) if slow[id] then return nil end return info(id) end
-- A frame: one timer's turn
local frame, now, most, inFrame, total = 0, nil, 0, 0, 0
local after = C_Timer.After
C_Timer.After = function(wait, fn) return after(wait, function() frame = frame + 1 fn() end) end
C_Item.RequestLoadItemDataByID = function(id)
    if not slow[id] then return end
    if frame ~= now then now, inFrame = frame, 0 end
    inFrame, total = inFrame + 1, total + 1
    most = math.max(most, inFrame)
    asked[id] = (asked[id] or 0) + 1
end
C_AuctionHouse.GetBrowseResults = function() return results end
bench.OpenAH()
bench.HasNot("no box before", bench.Screen(), "Loading.", true)
addon:FindVendorFlips("pages")
bench.Has("there at once", bench.Screen(), "Loading.", true)
bench.Check("being worked out", addon:FlipsLoading())
bench.HasNot("not 'nothing found' yet", bench.Screen(), "Nothing under", true)
bench.Advance(1)
bench.Has("still loading", bench.Screen(), "Loading.", true)
bench.Check("not all in one frame", most <= 10, most)
bench.Check("only a few out at a time", total <= 40, total)
bench.Check("Buy next leaves them alone", addon:FlipsAskedFor(FIRST + 1) or addon:FlipsAskedFor(FIRST + 2) or next(asked) ~= nil)
-- The game answers for some: listed after a few seconds, the rest later
for id in pairs(asked) do slow[id] = nil end
slow[FIRST + COUNT] = true
bench.Advance(3.5)
bench.Check("shown before they're all in", not addon:FlipsLoading())
bench.Has("says more is coming", bench.Screen(), "Still checking", true)
bench.HasNot("no more loading", bench.Screen(), "Loading.", true)
for i = 1, COUNT - 1 do slow[FIRST + i] = nil end
bench.Advance(40)
bench.Has("the rest listed on its own", bench.Screen(), "Bench Slow 7 x1", true)
bench.HasNot("all checked", bench.Screen(), "Still checking", true)
bench.Has("one item, not items", bench.Screen(), "1 item, about", true)
bench.Equal("one never answered for: asked twice, then left", asked[FIRST + COUNT], 2)
-- Again: the old list makes way, and nothing is waited for
addon:FindVendorFlips("pages")
bench.HasNot("the old rows are gone", bench.Screen(), "Bench Slow 7 x1", true)
bench.Advance(0.5)
bench.Has("quick the second time", bench.Screen(), "Bench Slow 7 x1", true)
bench.Equal("the slow one not asked for again", asked[FIRST + COUNT], 2)
-- A new session: the game has forgotten them all, Goldsmith hasn't
for i = 1, COUNT do slow[FIRST + i] = true end
local before = total
addon:FindVendorFlips("pages")
bench.Advance(0.5)
bench.Has("seen before: listed without asking", bench.Screen(), "x1", true)
bench.Check("nothing asked again but the last", total - before <= 1, total - before)
bench.Equal("vendor price as seen", (addon:SeenItem(FIRST + 7)), 5000)
local _, q, l = addon:SeenItem(FIRST + 7)
bench.Check("quality and level too", q == 1 and l == 1, tostring(q) .. " " .. tostring(l))
for i = 1, COUNT do slow[FIRST + i] = nil end
-- A full scan's own reading is used: gear at one price, gold for two
GetMoney = function() return 250 end
local GEAR = FIRST + 7
addon:FindVendorFlips("full", { [GEAR] = { [100] = 3 } }, { [GEAR] = { [100] = 3 } })
bench.Advance(1)
local e = addon:GetFlips()[1]
bench.Equal("full scan: two of three", e and e.count, 2)
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
