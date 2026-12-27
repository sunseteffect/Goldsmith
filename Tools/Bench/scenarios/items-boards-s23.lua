-- Items home (user, 2026-12-27, declutter S23): Most profit, Losing money,
-- Held, Recently viewed. Best ROI and Fastest sellers moved to Stats >
-- Records: the top one, the top 8 in the hover, a click opens its page.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
GoldsmithDB.ui2.recentItems, GoldsmithDB.ui2.itemsCheap, GoldsmithDB.ui2.itemsInBags = nil, nil, nil
local boards = addon:GetItemBoards("All", "all")
local losing = boards.losing or {}
local ok, sorted = true, true
for i, item in ipairs(losing) do
    if not (item.profit < 0 and item.roi and item.roi < 0) then ok = false end
    if i > 1 and losing[i - 1].profit > item.profit then sorted = false end
end
bench.Check("losing: only items whose paid sales lost", ok)
bench.Check("losing: biggest loss first", sorted)
bench.Check("losing: at most 8", #losing <= 8)
bench.Log("losing: " .. #losing .. (losing[1] and (", worst " .. losing[1].name .. " " .. addon:FormatSignedMoney(losing[1].profit)) or ""))

addon:ToggleWindow()
addon:OpenItems()
bench.Advance(3)
local screen = table.concat(bench.Screen(), "\n")
bench.Has("Losing money board", screen, "Losing money", true)
bench.Has("Recently viewed board", screen, "Recently viewed", true)
bench.HasNot("no Best ROI board", screen, "Best ROI", true)
bench.HasNot("no Fastest sellers board", screen, "Fastest sellers", true)
bench.Has("empty until you open one", screen, "Items you open show here.", true)

-- Open two pages, then the first again: newest first, no repeats
local picks = {}
for id, r in pairs(GoldsmithDB.recipes) do
    if #picks < 2 and r.outputItemID and r.outputName and (not picks[1] or picks[1].name ~= r.outputName) then
        table.insert(picks, { name = r.outputName, itemID = r.outputItemID })
    end
end
for _, p in ipairs({ picks[1], picks[2], picks[1] }) do addon:OpenItem(p.name, p.itemID) bench.Advance(2) end
local recent = GoldsmithDB.ui2.recentItems or {}
bench.Equal("two remembered", #recent, 2)
bench.Equal("newest first", recent[1] and recent[1].name, picks[1].name)
for i = 1, 10 do addon:OpenItem("Thing " .. i, nil) end
bench.Equal("at most 8", #(GoldsmithDB.ui2.recentItems or {}), 8)
GoldsmithDB.ui2.recentItems = { { name = picks[2].name, itemID = picks[2].itemID } }
addon:ShowTab("overview")
bench.Advance(1)
addon:OpenItems()
bench.Advance(3)
screen = table.concat(bench.Screen(), "\n")
bench.Has("recent item on the board", screen, picks[2].name, true)

-- Stats > Records
addon:ShowTab("stats")
bench.Advance(4)
screen = table.concat(bench.Screen(), "\n")
bench.Has("Records: Best ROI", screen, "Best ROI", true)
bench.Has("Records: Fastest seller", screen, "Fastest seller", true)
local top = boards.roi and boards.roi[1]
if top and not top.disenchant then
    bench.Has("Best ROI names the top item", screen, top.name, true)
    -- Click the row: its page
    local row
    for _, f in ipairs(bench.wow.frames) do
        if f._text == "Best ROI" and f:IsVisible() then row = f._parent end
    end
    local onUp = row and row._scripts and row._scripts.OnMouseUp
    bench.Check("row clickable", onUp ~= nil)
    if onUp then
        onUp(row, "LeftButton")
        bench.Advance(3)
        bench.Equal("opens the top item", addon:GetTabScreen("items").view.page.item and addon:GetTabScreen("items").view.page.item.name, top.name)
    end
end
bench.Done()
