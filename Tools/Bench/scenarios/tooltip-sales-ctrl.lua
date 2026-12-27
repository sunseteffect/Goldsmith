-- Ctrl on something you don't craft: how well it sells, sold per day and
-- sale rate, as crafts already had (user, 2026-12-26: "when holding
-- control on a sellable item in my bags can it show the sales rate and
-- sales per day")
local bench = dofile(BENCH_DIR .. "bench.lua")
ITEM_SOULBOUND = ITEM_SOULBOUND or "Soulbound"
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local addon = bench.Login("Mysticmead")
local HAT = 990090
bench.AddItem(HAT, "Bench Hat", { quality = 2, sellPrice = 15569, stack = 1 })
addon.GetDemand = function(_, id) if id == HAT then return 18, "TSM region" end end
addon.GetSaleRate = function(_, id) if id == HAT then return 0.47 end end
addon.CanAuction = function() return true end
local lines = {}
GameTooltip.AddDoubleLine = function(_, l, r) table.insert(lines, tostring(l) .. " " .. tostring(r)) end
GameTooltip.AddLine = function(_, t) table.insert(lines, tostring(t)) end
GameTooltip.NumLines = function() return #lines end
local function Hover(ctrl, bound)
    lines = {}
    bench.world.modifiers.ctrl = ctrl or nil
    for _, fn in ipairs(callbacks) do fn(GameTooltip, { id = HAT, lines = bound and { { leftText = ITEM_SOULBOUND } } or {} }) end
    bench.world.modifiers.ctrl = nil
    return table.concat(lines, "\n")
end
local plain = Hover()
bench.HasNot("no Ctrl: no sold per day", plain, "old per day", true)
bench.HasNot("no Ctrl: no sale rate", plain, "ale rate", true)
local ctrl = Hover(true)
bench.Log(ctrl)
bench.Has("Ctrl: sold per day", ctrl, "old per day", true)
bench.Has("Ctrl: from TSM", ctrl, "(TSM region)", true)
bench.Has("Ctrl: sale rate", ctrl, "of listings sell", true)
local bound = Hover(true, true)
bench.HasNot("soulbound: nothing to sell, no sale rate", bound, "ale rate", true)
bench.Done()
