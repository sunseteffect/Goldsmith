-- Something you both craft and buy costs what the newest ones did, however
-- you got them, and "break-even on yours" needs one of yours (2026-12-29):
-- 17 Hillman's Shoulders bought at 12s had the break-even of 20 crafted ten
-- days before; a pattern bought to resell kept its break-even once sold.
local bench = dofile(BENCH_DIR .. "bench.lua")
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local ITEM, NAME = 990401, "Bench Shoulders"
bench.AddItem(ITEM, NAME, { sellPrice = 100, stack = 1 })
local addon = bench.Login("Mysticmead")
GoldsmithDB.recipes[990402] = { recipeID = 990402, name = NAME, outputName = NAME, outputItemID = ITEM, profession = "Leatherworking", reagents = {}, outputQty = 1 }
local now = time()
local function Lots(...) GoldsmithDB.craftLots[ITEM] = { ... } end
local function Crafted(qty, each, daysAgo) return { name = NAME, qty = qty, unitCost = each, time = now - daysAgo * 86400 } end
local function Buy(qty, each, daysAgo)
    addon.ledger:addCost("Leatherworking", NAME, qty, qty * each, "PURCHASE", ITEM)
    GoldsmithDB.entries[#GoldsmithDB.entries].timestamp = now - daysAgo * 86400
end
local function Cost(units) return addon:GetUnitCostBasis(NAME, units, ITEM) end

Lots(Crafted(20, 994, 10))
local cost, _, source = Cost(17)
bench.Near("only crafted: the crafts", cost, 994, 0.01)
bench.Equal("only crafted: source", source, "crafted")

Buy(17, 1200, 0)
bench.world.bags[ITEM] = 17
cost, _, source = Cost(17)
bench.Near("bought since: what you paid", cost, 1200, 0.01)
bench.Equal("bought since: a resale", source, "paid")
bench.Near("one of them: the same", (Cost(1)), 1200, 0.01)

bench.world.bags[ITEM] = 20
cost, _, source = Cost(20)
bench.Near("17 bought and 3 crafted: the mix", cost, (17 * 1200 + 3 * 994) / 20, 0.01)
bench.Equal("a mix counts as crafted", source, "crafted")

-- The other places that say what yours cost
GoldsmithDB.characters[addon.charKey].stock[ITEM] = 20
addon:DataChanged()
local page = addon:GetItemDetails(NAME, ITEM)
do
    bench.Near("item page: the mix", page.yours, (17 * 1200 + 3 * 994) / 20, 0.01)
    bench.Equal("item page: how many bought", page.yoursBought, 17)
    bench.Equal("item page: how many crafted", page.yoursCrafted, 3)
    bench.Near("item page: break-even", page.breakEven, (17 * 1200 + 3 * 994) / 20 / 0.95, 0.01)
    local seen
    addon:DataChanged()
    for _, i in ipairs(addon:GetStockValue("All").items) do if i.itemID == ITEM then seen = i end end
    bench.Check("In stock lists it", seen ~= nil)
    bench.Near("In stock hover: the mix", seen and seen.cost or 0, (17 * 1200 + 3 * 994) / 20, 0.01)
end

GoldsmithDB.characters[addon.charKey].stock[ITEM] = nil
addon:DataChanged()
bench.world.bags[ITEM] = 5
Lots(Crafted(20, 994, 10), Crafted(5, 800, -0.01))
cost, _, source = Cost(5)
bench.Near("crafted after the buy: the crafts", cost, 800, 0.01)
bench.Equal("crafted after the buy: source", source, "crafted")

-- The hover
local lines = {}
GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
local function Hover()
    lines = {}
    for _, fn in ipairs(callbacks) do fn(GameTooltip, { id = ITEM }) end
    return table.concat(lines, "\n")
end
addon:SetSetting("tooltips", "full")
bench.Has("holding some: break-even on yours", Hover(), "Break-even on yours")
bench.world.bags[ITEM] = nil
local none = Hover()
bench.HasNot("none left: no break-even on yours", none, "Break-even on yours")
bench.HasNot("none left: not what yours cost either", none, "Yours cost you")
bench.world.modifiers.ctrl = true
bench.Has("none left, with Ctrl: what the last ones cost", Hover(), "Yours cost you")
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
