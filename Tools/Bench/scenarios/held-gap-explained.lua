-- When what you hold cost clearly more or less than today's prices, the
-- queue and the plan say so in plain sight: the profit at today's prices
-- (the to-do's basis) and what you paid more or less for. Flames of the
-- Sin'dorei read +463.63g on the to-do and +341.67g in the queue, the 6
-- Petrified Root held at 81g against 60g, and nothing said why (user,
-- 2026-10-25). Also: a to-do line's profit is for what its crafts make
-- (1 Missive craft makes about 1.3), as the queue counts it, and equals
-- the queue's profit at today's prices.
local bench = dofile(BENCH_DIR .. "bench.lua")
local MADDOXYNN = "Maddoxynn-Sargeras"
local FLAMES, MISSIVE

local db = bench.LoadSaved()
for id, r in pairs(db.recipes) do
    if r.outputName == "Enchant Weapon - Flames of the Sin'dorei" then FLAMES = id end
    if r.outputName == "Thalassian Missive of the Aurora" then MISSIVE = id end
end
-- Flames (silver, the tier planned) worth its materials: with
-- 2026-11-12's prices selling the materials paid ~159g more, and that note
-- takes the plan's line (by design)
db.ownScan.prices[244027] = { 9000000, 9000000, 500 }
db.queues[MADDOXYNN] = {
    { recipeID = FLAMES, quantity = 2, made = 0, tier = 2, concentrate = true, added = os.time() },
    { recipeID = MISSIVE, quantity = 1, made = 0, tier = 1, added = os.time() },
}
local addon = bench.Login("Maddoxynn", { db = db })
-- The 6 roots held, at the 81g paid on 2026-10-25 (crafted away since, so
-- the saved data no longer has them)
bench.SetBags({ ["Petrified Root"] = 6 })
local ownCost = addon.GetOwnCost
addon.GetOwnCost = function(self, name, ...)
    if name == "Petrified Root" then return bench.Gold(81) end
    return ownCost(self, name, ...)
end
addon:DataChanged()

local q = addon:BuildQueue(MADDOXYNN)
local plans = {}
for _, row in ipairs(q.rows) do table.insert(plans, row.plan) end
local gap, item = addon:HeldGap(plans)
bench.Log("queue: profit %s, gap %s (%s)", addon:FormatMoney(q.profit), addon:FormatMoney(gap or 0), tostring(item))
bench.Check("the roots make a gap", gap and gap > bench.Gold(10), addon:FormatMoney(gap or 0))
bench.Equal("named for Petrified Root", item, "Petrified Root")

-- Queue tab footer
addon:ToggleWindow()
addon:ShowTab("queue")
bench.Advance(3)
local screen = bench.Screen()
bench.Has("queue footer: profit at today's prices", screen,
    addon:FormatSignedMoney(q.profit + (gap or 0)) .. " at today's prices")
bench.Has("queue footer: why", screen, "You paid " .. addon:FormatMoney(gap or 0) .. " more for Petrified Root")

-- The Flames plan screen (it plans what concentration covers now, so its
-- numbers can be for fewer crafts than the queue's)
addon:OpenCraftPlan(GoldsmithDB.recipes[FLAMES], { tier = 2, concentrate = true }, MADDOXYNN, 2, "queue")
bench.Advance(2)
screen = bench.Screen()
-- Since 2026-12-26 (declutter S6): the profit with a * and the ROI in
-- sight; today's prices and why in the profit's hover
local function FindPlan()
    for _, line in ipairs(screen) do if line:find("%*$") then return line end end
end
bench.Check("plan: profit has a *", FindPlan() ~= nil, table.concat(screen, " | "))
bench.HasNot("plan: today's prices not in sight", table.concat(screen, "\n"), "at today's prices", true)
local lines = {}
GameTooltip.AddDoubleLine = function(_, l, r) table.insert(lines, tostring(l) .. " " .. tostring(r)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
GameTooltip.NumLines = function() return #lines end
local hovered = false
local ps = addon:GetTabScreen("crafts").view.plan
if ps and ps.profit and ps.profit.hover then
    ps.profit.hover:GetScript("OnEnter")(ps.profit.hover)
    hovered = true
end
bench.Check("plan: profit hover found", hovered)
if hovered then
    local text = table.concat(lines, "\n")
    bench.Has("plan hover: profit at today's prices", text, "At today's prices [%+%-][%d,%.]+g", false)
    bench.Has("plan hover: why", text, "You paid [%d,%.]+g more for Petrified Root", false)
end

-- Under the threshold (a few gold either way): nothing extra
local small = { nodes = {}, cost = bench.Gold(100), marketCost = bench.Gold(95), revenue = bench.Gold(150) }
bench.Equal("a 5g gap says nothing", addon:HeldGap(small), nil)

-- The to-do's Missive: profit for the whole craft, as the queue counts it
local todo = addon:GetCharacterTodo("All")[MADDOXYNN]
for _, t in ipairs(todo and todo.items or {}) do
    -- The queue's silver one, without concentration (a gold Missive with
    -- concentration can be on the to-do too)
    if t.recipe.recipeID == MISSIVE and t.row.tier == 1 and not t.row.concentrate then
        local m = q.rows[2].plan
        local today = m.revenue - (m.todayCost or m.marketCost)
        bench.Log("Missive: to-do %s for %d craft (about %.2f made), queue at today's prices %s",
            addon:FormatMoney(t.profit), t.crafts, t.made or 0, addon:FormatMoney(today))
        bench.Near("to-do counts what the craft makes", t.made, m.expectedOutput, 0.01)
        -- Same number: the inks it crafts are costed the same way on both
        -- (CraftPlanUnit, milling the pigments), not bought on one
        bench.Near("to-do matches the queue at today's prices", t.profit, today, bench.Gold(0.5))
    end
end
bench.Done()
