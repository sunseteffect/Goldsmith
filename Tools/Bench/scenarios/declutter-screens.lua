-- The declutter pass (user, 2026-12-25), part 2:
-- 1. Overview tiles: Profit on sales, Queue, Gold in stock (Concentration
--    too on retail). Sales went to Stats.
-- 2. Crafts: Show is three buttons and the rest are checkboxes, all in
--    view (was a menu that closed after each pick).
-- 3. Item tooltips: what you act on; the rest with Ctrl.
-- The faction filter is in forever-only-my-faction.lua.
local bench = dofile(BENCH_DIR .. "bench.lua")
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local db = bench.LoadSaved()
db.ui2 = db.ui2 or {}
db.ui2.profession, db.ui2.craftsShow, db.ui2.craftsGear, db.ui2.craftsShowIgnored = "All", nil, nil, nil
db.queues = {}
local addon = bench.Login("Mysticmead", { db = db })
-- Something queued, for the Queue tile's ROI (any known recipe will do)
local queueID = GoldsmithDB.recipes[57224] and 57224 or next(GoldsmithDB.recipes)
addon:AddToQueue(addon.charKey, queueID, 1)

-- 1. Tiles
addon:ToggleWindow()
bench.Advance(3)
addon:ShowTab("overview")
bench.Advance(8)
local screen = table.concat(bench.Screen(), "\n"):upper()
bench.Has("Queue tile", screen, "QUEUE, ", true)
bench.HasNot("no Sales tile", screen, "\nSALES\n", true)
bench.Has("Concentration tile on retail", screen, "CONCENTRATION, ", true)
-- The Queue tile's ROI, worked out as the Queue tab does
local q = addon:BuildQueue(addon.charKey)
local queued = false
for _, row in ipairs(q.rows) do
    if not row.entry.stockID and row.plan and (row.plan.crafts or 0) > 0 then queued = true end
end
bench.Check("a craft queued with a cost (what this tests)", queued and (q.cost or 0) > 0)
bench.Has("Queue tile ROI", screen, (addon:RoiText(q.profit / (q.cost or 1) * 100) .. " ROI"):upper(), true)
local before = addon:GetPreviousProfit("All", "7d")
bench.Check("the 7 days before, for the Profit hover", before and before.days == 7)
bench.Equal("All time has nothing before it", addon:GetPreviousProfit("All", "all"), nil)
-- Cheap materials' hover: in columns, prices with Ctrl (no "usually").
-- The saved data has no deals: one made up, used 5 a week.
do
    local getDeals, getUse = addon.GetDeals, addon.GetRecentUse
    local itemID = next(GoldsmithDB.recipes) and GoldsmithDB.recipes[next(GoldsmithDB.recipes)].reagents[1].itemIDs
    itemID = itemID and select(2, next(itemID)) or 2589
    addon.GetDeals = function() return { { itemID = itemID, name = "Bench Cloth", diff = -0.3, now = 10000, usual = 14300 } }, "2026-01-01", 5 end
    addon.GetRecentUse = function() return 20, 28, 5 end
    addon:DataChanged()
    addon:ShowTab("overview")
    bench.Advance(8)
    local found = false
    local lines = {}
    local addLine, addDouble, numLines = GameTooltip.AddLine, GameTooltip.AddDoubleLine, GameTooltip.NumLines
    GameTooltip.AddLine = function(s, t, ...) table.insert(lines, tostring(t)) return addLine(s, t, ...) end
    GameTooltip.AddDoubleLine = function(s, l, r, ...) table.insert(lines, tostring(l) .. " " .. tostring(r)) return addDouble(s, l, r, ...) end
    GameTooltip.NumLines = function() return #lines end
    for _, row in ipairs(addon:GetTabScreen("overview").view.actionRows) do
        if row.action and row.action.title == "Cheap materials today" and row.action.tooltip then
            found = true
            lines = {}
            row:GetScript("OnEnter")(row)
            local text = table.concat(lines, "\n")
            bench.HasNot("Cheap materials: no 'usually' list", text, "usually", true)
            bench.Has("Cheap materials: Ctrl hint", text, "Hold Ctrl", true)
        end
    end
    bench.Check("Cheap materials card shown (what this tests)", found)
    -- Not this hides it for a day, without hiding crafting the item
    local cheapRow
    for _, row in ipairs(addon:GetTabScreen("overview").view.actionRows) do
        if row.action and row.action.title == "Cheap materials today" and row:IsShown() then cheapRow = row end
    end
    bench.Check("Cheap materials has Not this", cheapRow ~= nil and cheapRow.notThis:IsShown())
    addon:SetSnoozed("deal:" .. itemID, "Bench Cloth", true)
    bench.Advance(8)
    bench.Check("hidden material: the card goes", not addon:IsSnoozed(itemID))
    local still = false
    for _, row in ipairs(addon:GetTabScreen("overview").view.actionRows) do
        if row:IsShown() and row.action and row.action.title == "Cheap materials today" then still = true end
    end
    bench.Check("hidden material: no Cheap materials card", not still)
    addon:SetSnoozed("deal:" .. itemID, "Bench Cloth", false)
    GameTooltip.AddLine, GameTooltip.AddDoubleLine, GameTooltip.NumLines = addLine, addDouble, numLines
    GameTooltip:Hide()
    addon.GetDeals, addon.GetRecentUse = getDeals, getUse
    addon:DataChanged()
end

-- 2. Crafts filters
addon:ShowTab("crafts")
bench.Advance(8)
local crafts = table.concat(bench.Screen(), "\n")
for _, label in ipairs({ "All crafts", "Recommended", "Not learned yet", "Hide gear", "Show ignored (", "Only Mysticmead" }) do
    bench.Has("in view: " .. label, crafts, label, true)
end
bench.HasNot("no Has skill up on retail", crafts, "Has skill up", true)
bench.HasNot("no Show menu", crafts, "Show: ", true)
bench.Click("All crafts")
bench.Equal("All crafts picked", GoldsmithDB.ui2.craftsShow, "all")
bench.Click("Not learned yet")
bench.Equal("Not learned yet picked", GoldsmithDB.ui2.craftsShow, "unlearned")
-- Filtered: on the search row's right end, not in the header
bench.Advance(4)
local chip = addon.tourParts.filterChip
local _, spot = chip:GetPoint(1)
bench.Check("Filtered chip shown", chip:IsShown())
bench.Equal("Filtered chip on the search row", spot, addon:GetTabScreen("crafts").view.listScreen)
bench.Click("Recommended")
bench.Equal("Recommended picked", GoldsmithDB.ui2.craftsShow, "recommended")
bench.Click("Hide gear")
bench.Equal("gear hidden", GoldsmithDB.ui2.craftsGear, "hide")
bench.Click("Hide gear")
bench.Equal("gear back", GoldsmithDB.ui2.craftsGear, nil)
bench.Click("Show ignored")
bench.Equal("ignored shown", GoldsmithDB.ui2.craftsShowIgnored, true)
bench.Click("Show ignored")
bench.Equal("ignored hidden again", GoldsmithDB.ui2.craftsShowIgnored, nil)

-- 3. A crafted item's tooltip: the profit on its own, the cost with Ctrl
local lines = {}
GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
local function Hover(id, ctrl)
    lines = {}
    bench.world.modifiers.ctrl = ctrl or nil
    for _, fn in ipairs(callbacks) do fn(GameTooltip, { id = id }) end
    bench.world.modifiers.ctrl = nil
    return table.concat(lines, "\n")
end
addon:SetSetting("tooltips", "full")
local itemID, demand
for _, recipe in pairs(GoldsmithDB.recipes) do
    local id = recipe.outputItemID
    if id and C_Item.GetItemNameByID(id) and addon:FindRecipeByOutput(C_Item.GetItemNameByID(id)) == recipe then
        local info = addon:GetRecipeProfit(recipe, id)
        if info and info.profit and (not itemID or info.demand) then
            itemID, demand = id, info.demand
            if demand then break end
        end
    end
end
bench.Check("a crafted item with a profit (what this tests)", itemID ~= nil)
if itemID then
    local plain, ctrl = Hover(itemID), Hover(itemID, true)
    bench.Has("profit on its own", plain, "Profit crafting now", true)
    bench.HasNot("cost to craft waits for Ctrl", plain, "Cost to craft now", true)
    if demand then bench.HasNot("sold per day waits for Ctrl", plain, "Sold per day", true) end
    bench.Has("the Ctrl hint", plain, "Hold Ctrl", true)
    bench.Has("Ctrl: cost to craft", ctrl, "Cost to craft now", true)
    if demand then bench.Has("Ctrl: sold per day", ctrl, "Sold per day", true) end
end

bench.Done()
