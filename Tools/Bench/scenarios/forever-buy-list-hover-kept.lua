-- The buy list's hover keeps its own lines when the game builds the item's
-- tooltip again: details arriving late, or Ctrl (user, 2026-12-29: "delayed?")
local bench = dofile(BENCH_DIR .. "bench.lua")
WOW_PROJECT_ID = 18
local db = bench.LoadSaved()
db.foreverTest = true
db.settings = {}
local addon = bench.Login("Mysticmead", { db = db })
addon:SetSetting("flipMin", 0)
GetMoney = function() return 100000000 end
bench.AddItem(990501, "Bench Junk", { sellPrice = 5000 })
C_AuctionHouse.GetBrowseResults = function() return { { itemKey = { itemID = 990501 }, minPrice = 100 } } end
addon.DisenchantFlips = function() return {} end
bench.OpenAH()
addon:FindVendorFlips("pages")
bench.Advance(3)
local row
for _, f in ipairs(bench.wow.frames) do if f.entry and f.entry.itemID == 990501 then row = f end end
bench.Check("a row", row ~= nil)
local over, drawn = true, 0
row.IsMouseOver = function() return over end
row.IsVisible = function() return true end
local add = GameTooltip.AddLine
GameTooltip.AddLine = function(self, text, ...)
    if tostring(text):find("on the AH under vendor price", 1, true) then drawn = drawn + 1 end
    return add(self, text, ...)
end
local function Rebuild() GameTooltip:GetScript("OnTooltipCleared")(GameTooltip) end
row:GetScript("OnEnter")(row)
bench.Equal("drawn", drawn, 1)
bench.Advance(1)
bench.Equal("not again by itself", drawn, 1)
Rebuild()
bench.Advance(1)
bench.Equal("built again: the lines are back, once", drawn, 2)
GameTooltip:SetOwner(UIParent, "ANCHOR_RIGHT")
Rebuild()
bench.Advance(1)
bench.Equal("another hover: left alone", drawn, 2)
row:GetScript("OnEnter")(row)
over = false
Rebuild()
bench.Advance(1)
bench.Equal("the mouse gone: not drawn", drawn, 3)
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
