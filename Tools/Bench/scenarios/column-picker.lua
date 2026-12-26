-- Right-click a list's column names to hide or show columns (user,
-- 2026-11-13: "hide or show which columns you want to see"). Crafts,
-- History and each Items view keep their own; the first column always
-- shows; hidden ones still get filled, so showing one again is right
-- straight away.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local ui = GoldsmithDB.ui2
ui.craftsOnlyMine, ui.craftsGear, ui.profession, ui.hiddenColumns = nil, nil, "All", nil
addon:ToggleWindow()
bench.Advance(1)
addon:ShowTab("crafts")
bench.Advance(3)
local crafts = addon:GetTabScreen("crafts").view
local list = crafts.list
for _, child in ipairs({ list:GetChildren() }) do child:SetHeight(600) child:SetWidth(860) end
list:Update()

-- The menu's checkboxes, by label
local function Menu(owner)
    list = owner or list
    list.ColumnMenu(list.headerCells.item or list)
    local boxes, buttons = {}, {}
    local titles = {}
    local root = { CreateTitle = function(_, text) table.insert(titles, text) end, CreateDivider = function() end,
        CreateCheckbox = function(_, label, isOn, toggle) boxes[label] = { on = isOn, toggle = toggle } end,
        CreateButton = function(_, label, fn) buttons[label] = fn end }
    bench.world.lastMenu(nil, root)
    buttons.titles = table.concat(titles, " | ")
    return boxes, buttons
end
local function Shown(l, key) local c = l.headerCells[key] return c ~= nil and c:IsShown() end

local boxes, buttons = Menu()
bench.Check("Sold/day in the menu", boxes["Sold/day"] ~= nil)
-- How to get more room, before anything says "no room"
bench.Has("says to drag the corner", buttons.titles, "Need more room? | Drag the window's corner")
bench.Check("Item isn't (always shown)", boxes.Item == nil)
bench.Check("Sold/day on", boxes["Sold/day"] and boxes["Sold/day"].on())

-- Hide Sold/day and Have
boxes["Sold/day"].toggle()
Menu()["Have"].toggle()
bench.Check("Sold/day hidden", not Shown(list, "demand"))
bench.Check("Have hidden", not Shown(list, "have"))
bench.Check("Profit still shown", Shown(list, "profit"))
bench.Check("saved", ui.hiddenColumns and ui.hiddenColumns.crafts and ui.hiddenColumns.crafts.demand == true)
local row = list.rows[1]
bench.Check("a row still fills its hidden cell", row and row.cells.demand and (row.cells.demand:GetText() or "") ~= "")
bench.Check("and the hidden cell doesn't show", row and not row.cells.demand:IsShown())
bench.Equal("no errors", #bench.TakeErrors(), 0)

-- The Item column takes the room
local before = list.headerCells.item:GetWidth()
Menu()["Sold/day"].toggle()
bench.Check("shown again", Shown(list, "demand"))
bench.Check("Item narrower with it back", list.headerCells.item:GetWidth() < before)

-- Concentration on, Conc hidden: g/conc still filled
crafts.concentration = true
ui.craftsConcentration = true
addon.RefreshWindow()
bench.Advance(5)
list:Update()
if list.headerCells.conc then
    ui.hiddenColumns.crafts.conc = true
    list:Update()
    local r = list.rows[1]
    bench.Check("Conc hidden", not Shown(list, "conc"))
    bench.Check("g/conc still filled", r and r.cells.gpc and (r.cells.gpc:GetText() or "") ~= "")
end
ui.craftsConcentration = nil
addon.RefreshWindow()
bench.Advance(5)
list:Update()

-- Columns that start hidden: Break-even, Vs usual, Listed
for _, key in ipairs({ "breakEven", "vsUsual", "listed" }) do
    bench.Check("starts hidden: " .. key, not Shown(list, key))
end
-- Make and Batch start shown (user, 2026-11-18: Do this next's "6x ...
-- +1g93" lost its number and total in Crafts)
for _, key in ipairs({ "make", "batch" }) do
    bench.Check("starts shown: " .. key, Shown(list, key))
end
boxes = Menu()
bench.Check("Break-even off in the menu", boxes["Break-even"] and not boxes["Break-even"].on())
boxes["Break-even"].toggle()
-- The same open menu: ticked straight away, not when it opens again
bench.Check("the open menu ticks it straight away", boxes["Break-even"].on())
boxes["Break-even"].toggle()
bench.Check("and unticks it", not boxes["Break-even"].on())
boxes["Break-even"].toggle()
bench.Check("Break-even shown", Shown(list, "breakEven"))
bench.Equal("saved as shown", ui.hiddenColumns.crafts.breakEven, false)
-- A row with a cost: its break-even is cost / 0.95
local priced
for _, r in ipairs(list.rows) do
    if r:IsShown() and r.data and not r.data.salvage and r.data.info.cost and r.data.info.cost > 0 then priced = r break end
end
bench.Check("a row with a cost", priced ~= nil)
if priced then
    bench.Has("its break-even", priced.cells.breakEven:GetText() or "",
        addon:FormatMoney(priced.data.info.cost / 0.95), true)
end
-- Make: a number only on rows worth making with none held
for _, r in ipairs(list.rows) do
    if r:IsShown() and r.data then
        local text = r.cells.make:GetText()
        if r.data.whyNot or not (r.data.info.profit and r.data.info.profit > 0) then
            bench.Equal("not worth making: no Make (" .. r.data.recipe.outputName .. ")", text, "-")
        end
    end
end
bench.Equal("no errors with them shown", #bench.TakeErrors(), 0)
-- Hiding one that starts hidden again saves nothing
Menu()["Break-even"].toggle()
bench.Equal("back as it started: nothing saved", ui.hiddenColumns.crafts and ui.hiddenColumns.crafts.breakEven, nil)
-- Hiding one that starts shown is saved
Menu()["Make"].toggle()
bench.Check("Make hidden", not Shown(list, "make"))
bench.Equal("saved as hidden", ui.hiddenColumns.crafts.make, true)
Menu()["Make"].toggle()

-- Tick everything: the name always keeps its room (with every one ticked
-- the names were an icon and a letter, user 2026-11-13). What doesn't fit
-- says "(no room)" and can't be ticked.
for _ = 1, 6 do
    for label, box in pairs(Menu()) do
        if not box.on() and not label:find("(no room)", 1, true) then box.toggle() end
    end
end
bench.Check("names keep 150 or more", list.headerCells.item:GetWidth() >= 150, tostring(list.headerCells.item:GetWidth()))
local noRoom = 0
for label in pairs(Menu()) do if label:find("(no room)", 1, true) then noRoom = noRoom + 1 end end
bench.Check("some say no room", noRoom > 0)
-- Every shown column inside the list
local right = 0
for key, cell in pairs(list.headerCells) do
    if cell:IsShown() then
        local _, _, _, x = cell:GetPoint(1)
        right = math.max(right, (x or 0) + cell:GetWidth())
    end
end
bench.Check("nothing runs past the list", right <= 860, tostring(right))

-- Default columns
select(2, Menu())["Default columns"]()
bench.Equal("Default columns clears it", ui.hiddenColumns.crafts, nil)
bench.Check("Break-even hidden again", not Shown(list, "breakEven"))
-- Not learned yet: nothing to make, so no Make or Batch profit (they
-- were all dashes, user 2026-11-18)
ui.craftsShow = "unlearned"
addon.RefreshWindow()
bench.Advance(3)
list:Update()
bench.Check("not learned: no Make", not Shown(list, "make"))
bench.Check("not learned: no Batch profit", not Shown(list, "batch"))
bench.Check("not learned: Profit still", Shown(list, "profit"))
ui.craftsShow = nil
addon.RefreshWindow()
bench.Advance(3)
list:Update()
bench.Check("back: Make again", Shown(list, "make"))
-- A narrow window: Make and Batch give the names their room (680: AH
-- price starts hidden since 2026-12-26, so 760 had room)
for _, child in ipairs({ list:GetChildren() }) do child:SetWidth(680) end
list:Update()
bench.Check("narrow: Batch makes room", not Shown(list, "batch"))
bench.Check("narrow: names keep 150 or more", list.headerCells.item:GetWidth() >= 150, tostring(list.headerCells.item:GetWidth()))
bench.Check("narrow: Profit stays", Shown(list, "profit"))
for _, child in ipairs({ list:GetChildren() }) do child:SetWidth(860) end
list:Update()

-- History keeps its own
addon:ShowTab("history")
bench.Advance(3)
local history = addon:GetTabScreen("history").view.list
bench.Check("History has its own menu", Menu(history)["Gold"] ~= nil)
Menu(history)["Gold"].toggle()
bench.Check("History: Gold hidden", ui.hiddenColumns.history and ui.hiddenColumns.history.gold == true)
bench.Equal("Crafts untouched", ui.hiddenColumns.crafts, nil)
bench.Equal("no errors after", #bench.TakeErrors(), 0)

-- The Queue has a menu too, with ROI, Sells for and To buy to show
addon:ShowTab("queue")
bench.Advance(3)
local queue = addon:GetTabScreen("queue").view.list
-- 812: the Crafts column starts hidden since 2026-12-26 (48 wide), so
-- 860 left room for ROI beside To buy
for _, child in ipairs({ queue:GetChildren() }) do child:SetHeight(400) child:SetWidth(812) end
queue:Update()
local qBoxes = Menu(queue)
for _, label in ipairs({ "ROI", "Sells for", "To buy" }) do
    bench.Check("Queue menu: " .. label .. " (off)", qBoxes[label] and not qBoxes[label].on())
end
qBoxes["To buy"].toggle()
-- The same open menu: ROI had room as it opened, not now. Ticking it
-- does nothing (shown, it was dropped at once: looked like a dead menu)
qBoxes.ROI.toggle()
bench.Check("Queue: ROI not saved with no room", not (ui.hiddenColumns.queue and ui.hiddenColumns.queue.roi == false))
bench.Check("Queue: To buy still ticked", qBoxes["To buy"].on())
-- At the normal width one more fits beside To buy at most: ROI says no room
bench.Check("Queue: ROI no room beside it", Menu(queue)["ROI (no room)"] ~= nil)
bench.Check("Queue: To buy shown", Shown(queue, "toBuy"))
bench.Equal("no errors on the Queue", #bench.TakeErrors(), 0)

-- History: Character, Each and ROI start hidden. Sales only, so one with
-- gold and a quantity is on screen whatever was done last
ui.hiddenColumns = nil
ui.historyKind = "Sale"
addon:ShowTab("history")
bench.Advance(3)
history = addon:GetTabScreen("history").view.list
for _, child in ipairs({ history:GetChildren() }) do child:SetHeight(400) child:SetWidth(860) end
history:Update()
local hBoxes = Menu(history)
for _, label in ipairs({ "Character", "Each", "ROI" }) do
    bench.Check("History menu: " .. label .. " (off)", hBoxes[label] and not hBoxes[label].on())
end
hBoxes.Each.toggle()
local sale
for _, r in ipairs(history.rows) do
    local d = r:IsShown() and r.data
    if d and not d.deleted and d.gold and d.gold ~= 0 and tonumber(d.qty) and tonumber(d.qty) > 1 then sale = r break end
end
bench.Check("a row with gold and a quantity", sale ~= nil)
if sale then
    bench.Has("its Each", sale.cells.each:GetText() or "", addon:FormatMoney(math.abs(sale.data.gold) / sale.data.qty), true)
end
bench.Equal("no errors on History", #bench.TakeErrors(), 0)
ui.historyKind = nil

-- Items, in stock: Break-even and Sell all; cheap materials: Listed
local function ItemsList(bags, cheap)
    ui.itemsInBags, ui.itemsCheap = bags, cheap
    addon:ShowTab("items")
    addon.RefreshWindow()
    bench.Advance(5)
    local l = addon:GetTabScreen("items").view.list
    for _, child in ipairs({ l:GetChildren() }) do child:SetHeight(400) child:SetWidth(860) end
    l:Update()
    return l
end
local stock = ItemsList(true, nil)
local sBoxes = Menu(stock)
bench.Check("In stock menu: Break-even and Sell all", sBoxes["Break-even"] ~= nil and sBoxes["Sell all"] ~= nil)
sBoxes["Sell all"].toggle()
bench.Check("Sell all shown", Shown(stock, "sellAll"))
bench.Equal("saved for the stock view", ui.hiddenColumns["items-stock"].sellAll, false)
local cheapList = ItemsList(nil, true)
local cBoxes = Menu(cheapList)
-- Full at the normal width: Listed needs another hidden, or a wider window
bench.Check("Cheap materials menu: Listed", cBoxes.Listed ~= nil or cBoxes["Listed (no room)"] ~= nil)
bench.Check("Sell all isn't in the cheap view", cBoxes["Sell all"] == nil)
bench.Equal("no errors on Items", #bench.TakeErrors(), 0)
ui.itemsInBags, ui.itemsCheap = nil, nil
ui.hiddenColumns = nil
bench.Done()
