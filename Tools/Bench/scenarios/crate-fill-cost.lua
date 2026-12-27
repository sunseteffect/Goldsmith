-- A Waylaid Crate's tooltip says what filling it costs, cheapest way first
-- (user, 2026-11-11: "so i know how much it costs in materials to fill
-- up"), at the full cost: what's in your bags counts at today's price too
-- (user, 2026-11-14: "show full cost"). Then the crate's cost filled.
local bench = dofile(BENCH_DIR .. "bench.lua")
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local db = bench.LoadSaved()
db.searchPrices, db.orderBooks = {}, {}
local CRATE = 248686
bench.AddItem(CRATE, "Waylaid Crate: Journeyman Herbs", { stack = 1 })
local herbs = { [3820] = "Stranglekelp", [2453] = "Bruiseweed", [3355] = "Wild Steelbloom",
    [3369] = "Grave Moss", [3356] = "Kingsblood" }
for id, name in pairs(herbs) do bench.AddItem(id, name, { stack = 20 }) end
local addon = bench.Login("Mysticmead", { db = db })
-- No price for Grave Moss
GoldsmithDB.ownScan = { time = time() - 60, method = "pages", items = 4, group = addon:RealmGroup(),
    prices = { [3820] = { 300, 300, 50 }, [2453] = { 200, 200, 50 }, [3355] = { 150, 150, 50 },
        [3356] = { 900, 900, 50 } } }
addon:DataChanged()

local lines = {}
GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
local function Hover(id)
    lines = {}
    for _, fn in ipairs(callbacks) do fn(GameTooltip, { id = id }) end
    return lines
end
-- Each bundle's line waits for Ctrl (user, 2026-12-26)
local function CtrlHover(id)
    bench.world.modifiers.ctrl = true
    local l = Hover(id)
    bench.world.modifiers.ctrl = nil
    return l
end

addon:SetSetting("tooltips", "full")
local list = addon:CrateFillCosts("Waylaid Crate: Journeyman Herbs")
bench.Equal("cheapest first", list[1].name, "Wild Steelbloom")
bench.Equal("its cost: 10 at 1.50s", list[1].cost, 1500)
bench.Equal("no price last", list[#list].name, "Grave Moss")
local plain = table.concat(Hover(CRATE), "\n")
bench.Has("no Ctrl: the cost to fill", plain, "ost to fill", true)
bench.HasNot("no Ctrl: no bundle lines", plain, "10 Bruiseweed", true)
local shown = CtrlHover(CRATE)
bench.Has("says the cost to fill", table.concat(shown, "\n"), "ost to fill", true)
local count, fillIndent, itemIndent = 0, nil, nil
for _, l in ipairs(shown) do
    if l:find("^%s+10 ") then count = count + 1 itemIndent = itemIndent or #l:match("^(%s*)") end
    if l:find("ost to fill") then fillIndent = #l:match("^(%s*)") end
end
bench.Equal("every way one per line", count, 5)
bench.Check("indented under Cost to fill", fillIndent ~= nil and itemIndent ~= nil and itemIndent > fillIndent)

-- 6 Bruiseweed in bags: still the full cost, so Wild Steelbloom stays cheapest
bench.SetBags({ [2453] = 6 })
list = addon:CrateFillCosts("Waylaid Crate: Journeyman Herbs")
bench.Equal("bags: cheapest unchanged", list[1].name, "Wild Steelbloom")
bench.Equal("bags: full cost, 10 at 2s", list[2].cost, 2000)
bench.Equal("bags: have 6", list[2].have, 6)
bench.Has("bags: says how many to buy", table.concat(CtrlHover(CRATE), "\n"), "10 Bruiseweed (buy 4)")

-- Enough in bags: still its price, marked in bags
bench.SetBags({ [2453] = 12 })
bench.Equal("in bags: full cost", addon:CrateFillCosts("Waylaid Crate: Journeyman Herbs")[2].cost, 2000)
bench.Has("in bags: says so", table.concat(CtrlHover(CRATE), "\n"), "10 Bruiseweed (in bags)")

-- The crate filled: what it cost you plus the cheapest fill. No
-- break-even: a filled crate can't go on the AH
local ownCost = addon.GetOwnCost
addon.GetOwnCost = function() return 500, "paid", {} end
local filled = table.concat(Hover(CRATE), "\n")
bench.Has("filled: crate 5s + fill 15s", filled, "Cost filled " .. addon:FormatMoney(2000))
bench.HasNot("filled: no break-even", filled, "Break-even filled")
addon.GetOwnCost = ownCost
-- One you haven't bought: from the crate's AH price
GoldsmithDB.ownScan.prices[CRATE] = { 700, 700, 50 }
addon:DataChanged()
bench.Has("filled, not yours: AH 7s + fill 15s", table.concat(Hover(CRATE), "\n"), "Cost filled " .. addon:FormatMoney(2200))
GoldsmithDB.ownScan.prices[CRATE] = nil
addon:DataChanged()

-- Short tooltips: the one line
addon:SetSetting("tooltips", "short")
bench.Equal("short: one line", #Hover(CRATE), 1)
bench.Equal("not a crate: nothing", addon:CrateFillCosts("Silk Cloth"), nil)
bench.Done()
