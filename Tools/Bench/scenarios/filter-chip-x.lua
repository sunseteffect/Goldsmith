-- The Filtered chip: on History's search row like Crafts (user,
-- 2026-12-26: "bring the filter reset down"), and its x apart from the
-- text so a long label cut short keeps it ("the x is more so the meaning
-- of the action of clicking it then the text is").
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local ui = GoldsmithDB.ui2
ui.craftsOnlyMine, ui.craftsGear, ui.craftsShow, ui.profession = nil, nil, nil, "All"
ui.historyKind, ui.historyCharacter, ui.historyFrom, ui.historyTo = "Sale", nil, nil, nil
addon:ToggleWindow()
addon:ShowTab("history")
bench.Advance(5)
local chip = addon.tourParts.filterChip
local _, spot = chip:GetPoint(1)
bench.Check("History: chip shown", chip:IsShown())
bench.Equal("History: on the search row", spot, addon:GetTabScreen("history").view.parent)
bench.Equal("History: label without the x", chip.label:GetText(), "Filtered: Sales")
bench.Equal("History: the x apart", chip.x:GetText(), "x")
bench.Check("History: no wider than its most", chip:GetWidth() <= 200)
bench.Click("Filtered: Sales")
bench.Advance(3)
bench.Equal("History: click clears", ui.historyKind, nil)
bench.Check("History: chip gone", not chip:IsShown())

-- Forever's Opened is called Disenchants there too (user's screen,
-- 2026-12-28: "Filtered: Opened")
local forever = addon.isForever
ui.historyKind, addon.isForever = "Opened", true
addon.RefreshWindow()
bench.Advance(3)
bench.Equal("Forever: Disenchants", chip.label:GetText(), "Filtered: Disenchants")
ui.historyKind, addon.isForever = nil, forever

-- A long label on Crafts: cut short, the x stays
ui.craftsOnlyMine = true
addon:ShowTab("crafts")
bench.Advance(5)
bench.Check("Crafts: chip shown", chip:IsShown())
bench.HasNot("Crafts: the x not in the text", chip.label:GetText() or "", "x$")
bench.Check("Crafts: the x shown", chip.x:IsShown() and chip.x:GetText() == "x")
bench.Check("Crafts: capped width", chip:GetWidth() <= 200)
ui.craftsOnlyMine = nil
bench.Done()
