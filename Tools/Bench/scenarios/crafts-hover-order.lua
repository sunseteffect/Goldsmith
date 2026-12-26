-- The Crafts row hover (user, 2026-12-26): "Your latest crafts cost"
-- indented under the cost, Usually right under the price data (above
-- Profit each), no Listed line (the Listed column has it).
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local ui = GoldsmithDB.ui2
ui.craftsOnlyMine, ui.craftsGear, ui.profession, ui.craftsShow = nil, nil, "All", "all"
ui.hiddenColumns = nil
addon:ToggleWindow()
bench.Advance(1)
addon:ShowTab("crafts")
bench.Advance(3)
local crafts = addon:GetTabScreen("crafts").view
for _, child in ipairs({ crafts.list:GetChildren() }) do child:SetHeight(600) end
crafts.list:Update()

local lines = {}
GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
GameTooltip.NumLines = function() return #lines end
local function Hover(row) lines = {} row:GetScript("OnEnter")(row) return lines end
local function Index(list, pattern)
    for i, l in ipairs(list) do if l:find(pattern) then return i end end
end

-- A row with a usual price and a listed count, to see both moved/gone
local checked = false
for _, row in ipairs(crafts.list.rows) do
    if not checked and row:IsShown() and row.data and row.data.itemID and not row.data.salvage then
        local h = Hover(row)
        local usually, data, profit = Index(h, "^Usually "), Index(h, "^Price data "), Index(h, "^Profit each ")
        if usually and data and profit and addon:GetListedCount(row.data.itemID) then
            checked = true
            bench.Check("Usually after Price data", usually > data)
            bench.Check("Usually before Profit each", usually < profit)
            bench.Equal("no Listed line", Index(h, "^Listed "), nil)
            bench.Check("latest crafts: indented, shorter", Index(h, "^    Your latest crafts cost ") ~= nil, table.concat(h, " | "))
            bench.Equal("not the old label", Index(h, "cost you "), nil)
        end
    end
end
bench.Check("a row with a usual price and listings (what this tests)", checked)

-- S3/S4: "How" and "Worst case" only with Ctrl (user, 2026-12-26)
local tierRow
for _, row in ipairs(crafts.list.rows) do
    if not tierRow and row:IsShown() and row.data and row.data.tier and not row.data.salvage then tierRow = row end
end
bench.Check("a tiered craft (what this tests)", tierRow ~= nil)
if tierRow then
    local plain = table.concat(Hover(tierRow), "\n")
    bench.HasNot("no How without Ctrl", plain, "\nHow ", true)
    bench.HasNot("no Worst case without Ctrl", plain, "Worst case", true)
    bench.world.modifiers.ctrl = true
    local ctrl = table.concat(Hover(tierRow), "\n")
    bench.world.modifiers.ctrl = nil
    bench.Has("How with Ctrl", ctrl, "\nHow ", true)
end
-- S2: AH price starts hidden
bench.HasNot("no AH price column by default", table.concat(bench.Screen(), "\n"):upper(), "\nAH PRICE\n", true)

-- The filters' hovers: their line shows without Ctrl (user, 2026-12-26)
local function FilterHover(frame)
    lines = {}
    frame:GetScript("OnEnter")(frame)
    return table.concat(lines, "\n")
end
for _, chip in ipairs(crafts.showChips) do
    if chip.value == "all" then
        bench.Has("All crafts: its line, no Ctrl", FilterHover(chip), "Everything you can make.", true)
    end
end
local gear = FilterHover(crafts.hideGear)
bench.Has("Hide gear: its line, no Ctrl", gear, "Leaves out armor", true)
bench.HasNot("Hide gear: no Hold Ctrl", gear, "Hold Ctrl", true)
bench.Has("Show ignored: its line", FilterHover(crafts.showIgnored), "Adds the crafts you ignored", true)
bench.Has("Only me: its line", FilterHover(crafts.onlyMine), "Only crafts this character knows", true)
bench.Done()
