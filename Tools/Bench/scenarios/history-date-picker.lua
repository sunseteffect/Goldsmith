-- History's date filter (user, 2026-12-25): one day or a range, by
-- calendar, typing or the arrows, right of the search.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
GoldsmithDB.paidItems = { ["Bench Dated A"] = true, ["Bench Dated B"] = true, ["Bench Dated C"] = true }

-- Typed dates
local function Parse(text) local f, t = addon:ParseDateRange(text) return tostring(f) .. "|" .. tostring(t) end
local year = date("%Y")
local today = date("%Y-%m-%d")
bench.Equal("ISO", Parse("2025-03-04"), "2025-03-04|2025-03-04")
bench.Equal("M/D/YYYY", Parse("3/4/2025"), "2025-03-04|2025-03-04")
bench.Equal("M/D/YY", Parse("3/4/25"), "2025-03-04|2025-03-04")
bench.Equal("today", Parse("today"), today .. "|" .. today)
bench.Equal("range with dash", Parse("3/1/2025 - 3/4/2025"), "2025-03-01|2025-03-04")
bench.Equal("range no spaces", Parse("3/1/2025-3/4/2025"), "2025-03-01|2025-03-04")
local tf, tt = addon:ParseDateRange("dec 1 to dec 3")
bench.Check("range with to", tf and tt and tf:sub(6) == "12-01" and tt:sub(6) == "12-03", tostring(tf) .. " " .. tostring(tt))
bench.Equal("range backwards", Parse("3/4/2025 - 3/1/2025"), "2025-03-01|2025-03-04")
bench.Equal("ISO range", Parse("2025-03-01 - 2025-03-04"), "2025-03-01|2025-03-04")
bench.Equal("not a date", Parse("hello"), "nil|nil")
bench.Equal("Feb 30", Parse("2/30/2025"), "nil|nil")
local m, d = tonumber(date("%m")), tonumber(date("%d"))
local f = addon:ParseDateRange(m .. "/" .. d)
bench.Equal("M/D: this year", f, today)
local tomorrow = addon:DayAdd(today, 1)
local tm, td = tonumber(tomorrow:sub(6, 7)), tonumber(tomorrow:sub(9, 10))
f = addon:ParseDateRange(tm .. "/" .. td)
bench.Check("M/D still to come: last year", f and f < today, tostring(f))
f = addon:ParseDateRange("Dec 3")
bench.Check("month name", f and f:sub(6) == "12-03", tostring(f))

-- Labels
bench.Equal("one day", addon:DateRangeText("2025-03-04", "2025-03-04"), "Mar 4, 2025")
bench.Equal("range", addon:DateRangeText("2025-03-01", "2025-03-04"), "Mar 1 - Mar 4, 2025")

-- Sales on three days: the filter keeps only the days picked
local function SellOn(name, day)
    addon.ledger:addRevenue("Unassigned", name, 1, 1000, nil, nil, 0, nil, nil, {})
    local all = addon.ledger:getAll()
    all[#all].timestamp = addon:DayStart(day) + 12 * 3600
end
local d1, d2, d3 = addon:DayAdd(today, -5), addon:DayAdd(today, -4), addon:DayAdd(today, -2)
SellOn("Bench Dated A", d1)
SellOn("Bench Dated B", d2)
SellOn("Bench Dated C", d3)
addon:DataChanged()

GoldsmithDB.ui2.range, GoldsmithDB.ui2.profession = "all", "All"
GoldsmithDB.ui2.historyKind, GoldsmithDB.ui2.historyCharacter = nil, nil
addon:ToggleWindow()
addon:ShowTab("history")
bench.Advance(5)
local view = addon:GetTabScreen("history").view
local function Names()
    local found = {}
    for _, row in ipairs(view.list.items or {}) do
        if row.item and row.item:find("^Bench Dated") then found[#found + 1] = row.item:sub(-1) end
    end
    table.sort(found)
    return table.concat(found)
end
bench.Equal("no dates: all three", Names(), "ABC")

view.dates:Set(d2, d2)
bench.Advance(5)
bench.Equal("one day", Names(), "B")
bench.Equal("saved", GoldsmithDB.ui2.historyFrom, d2)

view.dates:Set(d1, d2)
bench.Advance(5)
bench.Equal("a range", Names(), "AB")

-- Arrows: by the span's length
view.dates:Step(1)
bench.Advance(5)
local from, to = view.dates:GetRange()
bench.Equal("> moves 2 days", from, addon:DayAdd(d1, 2))
bench.Equal("> moves 2 days (end)", to, addon:DayAdd(d2, 2))
view.dates:Set(today, today)
view.dates:Step(1)
from = view.dates:GetRange()
bench.Equal("> stops at today", from, today)
view.dates:Step(-1)
from = view.dates:GetRange()
bench.Equal("< a day back", from, addon:DayAdd(today, -1))

-- Typing in the box
view.dates.box:SetText(string.format("%d/%d/%s", tonumber(d3:sub(6, 7)), tonumber(d3:sub(9, 10)), d3:sub(1, 4)))
view.dates.box:GetScript("OnEnterPressed")(view.dates.box)
bench.Advance(5)
bench.Equal("typed day", Names(), "C")

-- Calendar: one click a day, a second click a range
view.dates:OpenCalendar()
bench.Check("calendar open", view.dates.calendar:IsShown())
local function Cell(day)
    for _, cell in ipairs(view.dates.calendar.cells) do
        if cell:IsShown() and cell.day == day then return cell end
    end
end
local first = Cell(d2) or Cell(d3)
if Cell(d2) and Cell(d3) then
    Cell(d2):GetScript("OnClick")(Cell(d2))
    bench.Advance(5)
    bench.Equal("calendar: one click, one day", Names(), "B")
    bench.Check("calendar stays open for a range", view.dates.calendar:IsShown())
    Cell(d3):GetScript("OnClick")(Cell(d3))
    bench.Advance(5)
    bench.Equal("calendar: second click, a range", Names(), "BC")
    bench.Check("calendar closes", not view.dates.calendar:IsShown())
else
    io.write("  (the days fall in another month: calendar clicks not checked)\n")
end

-- Filtered, and clearing
local chips = addon:GetTabScreen("history").def.filters(view)
local dated = false
for _, c in ipairs(chips) do if c.label:find(" %- ") or c.label:find("%a%a%a %d") then dated = true end end
bench.Check("in Filtered", dated)
view.dates:Set(nil, nil)
bench.Advance(5)
bench.Equal("cleared: all three", Names(), "ABC")
bench.Equal("cleared: saved", GoldsmithDB.ui2.historyFrom, nil)
bench.Done()
