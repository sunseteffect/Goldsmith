-- Settings > History > Export to a spreadsheet: every
-- record as CSV, newest first, quotes and commas escaped.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
addon.ledger:addRevenue("Unassigned", 'Bench "Quoted", Item', 2, 25000, 10000, false, 0, "crafted", 990401)
local text, count = addon:ExportCsv()
bench.Check("has a header", text:find("^date,type,item,quantity,gold,cost,profit") ~= nil)
bench.Check("every record", count == #addon.ledger:getAll(), count)
bench.Has("newest first, escaped, gold as gold", { (text:match("\n([^\n]*)")) }, 'sale,"Bench ""Quoted"", Item",2,2.5000,1.0000,1.5000', true)
-- Purchases and deposits are both COST in the ledger: each by its kind
addon.ledger:addCost("Unassigned", "Bench Bought", 1, 100, "PURCHASE", 990402)
addon.ledger:addCost("Unassigned", "Bench Posted", 1, 100, "DEPOSIT", 990402)
text = addon:ExportCsv()
bench.Has("a purchase", { text }, "purchase,Bench Bought", true)
bench.Has("a deposit", { text }, "deposit,Bench Posted", true)
-- Not on History, whose own date picker would be found first
GoldsmithDB.ui2.tab = "overview"
addon:ToggleWindow()
bench.Advance(2)
addon:ShowSettings()
bench.Advance(1)
GoldsmithSettings:Open("history")
bench.Has("on the History page", bench.Screen(), "Export to a spreadsheet")
bench.Click("Export")
bench.Advance(2)
bench.Has("the box opens", bench.Screen(), "Export: ", true)
bench.Has("says how to split the column", bench.Screen(), "Text to Columns", true)
-- All of them in the box kept the game at 16 fps (user's screen, 2026-12-28)
local edit
for _, f in ipairs(bench.wow and bench.wow.frames or bench.frames) do
    if type(f._text) == "string" and f._text:find("^date,type,item") then edit = f end
end
local full, total = addon:ExportCsv()
bench.Check("more records than it shows", total > 100, total)
local _, breaks = edit:GetText():gsub("\n", "")
bench.Equal("shows the first 100", breaks, 101)
bench.Has("says there are more", { edit:GetText():match("[^\n]*$") }, "more. Ctrl+C copies them all.", true)
IsControlKeyDown = function() return true end
bench.Advance(0.1)
bench.Check("Ctrl down: every record", edit:GetText() == full)
IsControlKeyDown = function() return false end
bench.Advance(0.1)
bench.Check("Ctrl up: the first ones again", #edit:GetText() < #full)
edit._scripts.OnKeyDown(edit, "LCTRL")
bench.Check("the key alone does it too", edit:GetText() == full)
-- Only some dates, by the picker under the button (user, 2026-12-28)
local function Lines(s) local _, n = s:gsub("\n", "") return n end
local entries = addon.ledger:getAll()
local day = date("%Y-%m-%d", entries[1].timestamp)
local last = addon:DayAdd(day, 6)
local want, one = 0, 0
for _, e in ipairs(entries) do
    local d = date("%Y-%m-%d", e.timestamp)
    if d >= day and d <= last then want = want + 1 end
    if d == day then one = one + 1 end
end
local week, weekCount = addon:ExportCsv(day, last)
bench.Equal("a week: its records", weekCount, want)
bench.Equal("and only those lines", Lines(week), want)
bench.Check("fewer than all", want > 0 and want < total, want)
bench.Equal("one day", select(2, addon:ExportCsv(day, day)), one)
local picker
for _, f in ipairs(bench.wow.frames) do
    if f.SetRange and f.calendar and f:IsVisible() then picker = f end
end
bench.Check("the picker is on the page", picker ~= nil)
picker:Set(day, last)
bench.Click("Export")
bench.Advance(2)
bench.Has("the box says which dates", bench.Screen(), "records, " .. addon:DateRangeText(day, last), true)
picker:Set("2001-01-01", "2001-01-01")
bench.Click("Export")
bench.Advance(2)
bench.Has("no records: the box says so", bench.Screen(), "No records, " .. addon:DateRangeText("2001-01-01", "2001-01-01"), true)
bench.HasNot("and not how to copy", bench.Screen(), "Text to Columns", true)
bench.Equal("nothing in it", edit:GetText(), "")
picker:Set(nil, nil)
bench.Click("Export")
bench.Advance(2)
bench.Has("cleared: all of them", bench.Screen(), "Export: " .. BreakUpLargeNumbers(total) .. " records", true)
bench.Done()
