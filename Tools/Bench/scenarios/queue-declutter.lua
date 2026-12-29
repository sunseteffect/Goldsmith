-- Queue tab declutter (user, 2026-12-26): the Crafts column starts hidden
-- (S11), and the row hover has one line when To make and Crafts match (S13).
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.queues = {}
db.ui2 = db.ui2 or {}
db.ui2.hiddenColumns = nil
local addon = bench.Login("Mysticmead", { db = db })
local queueID = GoldsmithDB.recipes[57224] and 57224 or next(GoldsmithDB.recipes)
addon:AddToQueue(addon.charKey, queueID, 1)
addon:ToggleWindow()
addon:ShowTab("queue")
bench.Advance(5)
local view = addon:GetTabScreen("queue").view
local list = view.list
local function Shown(key) local c = list.headerCells[key] return c ~= nil and c:IsShown() end
bench.Check("Make column", Shown("make"))
bench.Check("no Crafts column", not Shown("crafts"))
for _, child in ipairs({ list:GetChildren() }) do child:SetHeight(600) end
list:Update()
local row
for _, r in ipairs(list.rows) do if not row and r:IsShown() and r.data and r.data.plan then row = r end end
bench.Check("a queued craft (what this tests)", row ~= nil)
if row then
    local lines = {}
    GameTooltip.AddDoubleLine = function(_, l, r) table.insert(lines, tostring(l) .. " " .. tostring(r)) end
    GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
    GameTooltip.NumLines = function() return #lines end
    local plan = row.data.plan
    local same = plan.crafts == row.data.remaining and math.abs(plan.expectedOutput - plan.crafts) < 0.05
    row:GetScript("OnEnter")(row)
    local text = table.concat(lines, "\n")
    bench.Has("To make", text, "To make ", true)
    if same then
        bench.HasNot("matching: no Crafts line", text, "\nCrafts ", true)
    else
        bench.Has("differs: Crafts line", text, "\nCrafts ", true)
    end
    -- Multicraft: the Crafts line comes back
    plan.expectedOutput = plan.crafts + 0.4
    lines = {}
    row:GetScript("OnEnter")(row)
    bench.Has("multicraft: Crafts line", table.concat(lines, "\n"), "about " .. string.format("%.1f", plan.crafts + 0.4) .. " made", true)
    -- What to buy, by where (user, 2026-12-28: the vendor's was missing)
    plan.buyAH = { { name = "Test Leather", quantity = 24 }, { name = "Test Oil", quantity = 3, neutral = true } }
    plan.buyVendor = { { name = "Test Dye", quantity = 2 } }
    local function Hover()
        lines = {}
        row:GetScript("OnEnter")(row)
        return table.concat(lines, "\n")
    end
    text = Hover()
    bench.Has("the AH's", text, "Buy on the AH:\n    Test Leather x24", true)
    bench.Has("the neutral AH's", text, "Buy at the neutral AH:\n    Test Oil x3", true)
    bench.Has("the vendor's", text, "Buy from a vendor:\n    Test Dye x2", true)
    bench.HasNot("first row: nothing above it", text, "crafts above it", true)
    table.insert(view.q.rows, 1, { entry = {} })
    text = Hover()
    bench.Has("a craft above it: says so once", text, "Buy on the AH (after the crafts above it):", true)
    bench.HasNot("not on the vendor's too", text, "Buy from a vendor (after", true)
    table.remove(view.q.rows, 1)
    plan.buyAH = {}
    bench.HasNot("no AH part without any", Hover(), "Buy on the AH", true)
end
bench.Done()
