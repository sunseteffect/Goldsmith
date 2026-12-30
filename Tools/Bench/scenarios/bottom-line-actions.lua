-- Every tab's bottom line names its clicks, and fits the window at its
-- narrowest (user, 2026-12-29: "every page needs all actions listed on the
-- bottom unless we for some reason excluded one on purpose")
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local last
local real = addon.ClickLegendText
function addon:ClickLegendText(parts)
    local text = real(self, parts)
    last = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return text
end
local MOST = 140 -- characters in the small font across 900 px
local function Check(name, ...)
    bench.Check(name .. ": has a line", last ~= nil)
    bench.Log("%s (%d): %s", name, #(last or ""), last or "")
    bench.Check(name .. ": fits", #(last or "") <= MOST)
    for _, want in ipairs({ ... }) do bench.Has(name .. ": " .. want, last or "", want, true) end
    last = nil
end
addon:ToggleWindow()
bench.Advance(3)
local function Tab(key, ...) last = nil addon:ShowTab(key) bench.Advance(3) Check(key, ...) end
Tab("overview", "a tile or other characters")
Tab("characters", "exclude or remove")
Tab("crafts", "queue or ignore", "search the AH")
Tab("queue", "move or remove")
GoldsmithDB.ui2.itemsCheap = nil
Tab("items", "held 7+ days")
Tab("history", "fix it")
Tab("stats", "Best ROI")
last = nil
addon:OpenItems({ inBags = true }) bench.Advance(3)
Check("items in stock", "search the AH")
last = nil
addon:OpenItem("Photosynthesized Scrap", 275288) bench.Advance(3)
Check("item page", "the title: search the AH")
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
