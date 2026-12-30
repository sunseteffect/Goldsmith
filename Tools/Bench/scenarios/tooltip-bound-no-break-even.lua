-- Something you can't list on the AH has no break-even: a friend's worn
-- Sage's Gloves of the Prophet (bind on equip, now Soulbound) said
-- "break-even on yours" (2026-11-24). What yours cost you still shows.
local bench = dofile(BENCH_DIR .. "bench.lua")
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
ITEM_SOULBOUND = "Soulbound"
local GLOVES, CLOAK = 990081, 990082
bench.AddItem(GLOVES, "Bench Gloves", { sellPrice = 824, stack = 1, bind = 2 })
bench.AddItem(CLOAK, "Bench Cloak", { sellPrice = 500, stack = 1, bind = 1 })
local addon = bench.Login("Mysticmead")

local lines = {}
GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
local function Hover(itemID, ...)
    lines = {}
    local data = { id = itemID, lines = {} }
    for i, text in ipairs({ ... }) do data.lines[i] = { leftText = text } end
    for _, fn in ipairs(callbacks) do fn(GameTooltip, data) end
    return table.concat(lines, "\n")
end

addon:SetSetting("tooltips", "full")
addon.ledger:addCost("Unassigned", "Bench Gloves", 1, 3499, "PURCHASE", GLOVES)
addon.ledger:addCost("Unassigned", "Bench Cloak", 1, 2000, "PURCHASE", CLOAK)
bench.world.bags[GLOVES], bench.world.bags[CLOAK] = 1, 1

local shown = Hover(GLOVES, "Bench Gloves")
bench.Has("in your bags, unbound: break-even", shown, "Break-even on yours")

shown = Hover(GLOVES, "Bench Gloves", "Soulbound", "Hands")
bench.HasNot("worn, Soulbound: no break-even", shown, "Break-even")
bench.Has("worn: still what it cost you", shown, "Yours cost you")

shown = Hover(CLOAK, "Bench Cloak")
bench.HasNot("bind on pickup: no break-even", shown, "Break-even")
bench.Has("bind on pickup: still what it cost you", shown, "Yours cost you")
bench.Done()
