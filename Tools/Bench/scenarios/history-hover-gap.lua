-- A History row's hover: a blank line between the item's own description
-- and Goldsmith's lines (user, 2026-12-26: "add a new line after the item
-- description before the goldsmith info")
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local ui = GoldsmithDB.ui2
ui.historyKind, ui.historyCharacter, ui.historyFrom, ui.historyTo = "Sale", nil, nil, nil
addon.GetItemDescription = function(_, itemID) return { { left = "Use: Does a thing.", color = { 0, 1, 0 } } } end
local row
for _, r in ipairs(addon:GetHistory({ prof = "All", kind = "Sale" })) do
    if r.itemID and not row then row = r end
end
bench.Check("a sale row to hover", row ~= nil)
local listOpts = { tooltip = addon.HistoryTooltip }
local lines = {}
local tip = setmetatable({
    AddLine = function(_, t) table.insert(lines, t) end,
    AddDoubleLine = function(_, l) table.insert(lines, l) end,
}, { __index = function() return function() end end })
if row then listOpts.tooltip(tip, row) end
local at
for i, l in ipairs(lines) do if l == "Use: Does a thing." then at = i end end
bench.Check("description shown", at ~= nil)
bench.Equal("then a blank line", at and lines[at + 1], " ")
-- No description: no gap
lines = {}
addon.GetItemDescription = function() return nil end
if row then listOpts.tooltip(tip, row) end
bench.Check("no description: no gap after the name", lines[2] ~= " ")
bench.Done()
