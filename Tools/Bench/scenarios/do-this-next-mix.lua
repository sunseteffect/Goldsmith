-- Clicking Do this next's concentration card opens the plan with the
-- card's mix, not a saved pick that needs more than you have (user,
-- 2026-10-28: the card said 278 concentration, the plan opened on the
-- all silver pick at 314 with 298 and said not enough)
local bench = dofile(BENCH_DIR .. "bench.lua")
-- The mix row marked as used: "(picked)", "(your pick)" or "(queued)"
-- after its name (the "Picked:" line is hidden with the panel open)
local function PickedRow(screen, label)
    if type(screen) == "table" then screen = table.concat(screen, "\n") end
    for line in screen:gmatch("[^\n]+") do
        if line:find(label, 1, true) and (line:find("(picked)", 1, true) or line:find("(your pick)", 1, true)
            or line:find("(queued)", 1, true)) then return line end
    end
end
local db = bench.LoadSaved()
db.setupDone = true
db.queues = {}  -- nothing queued, so the plan says Add to queue
-- The mix rows shown, whatever the saved data's last choice (Compare /
-- Hide was folded on 2026-11-12, and there were no rows to check)
db.ui2 = db.ui2 or {}
db.ui2.planMixOpen = true
local key
for k in pairs(db.characters) do if k:match("^Mysticmead") then key = k end end
for _, snap in pairs(db.characters[key].concentration or {}) do
    snap.current, snap.time = 298, os.time()
end
local addon = bench.Login("Mysticmead", { db = db })

local todo = addon:GetCharacterTodo("All")[key]
local first
for _, item in ipairs(todo and todo.items or {}) do
    if item.concentration and not first then first = item end
end
bench.Check("a concentration to-do", first ~= nil, "none: nothing to test")
if not first then return bench.Done() end

-- Save a pick of the same tier that the card didn't use, the most
-- concentration first
local other
local tierRows = addon:WithCharacter(key, addon.GetTierRows, addon, first.recipe) or {}
for _, e in ipairs(tierRows[1] and tierRows[1].scenarios or {}) do
    if e.tier == first.row.tier and e.concentrate and e.concentrationValue
        and e.description ~= first.row.description
        and (not other or e.scenario.concentration > other.scenario.concentration) then
        other = e
    end
end
bench.Check("another mix to pick", other ~= nil)
if not other then return bench.Done() end
GoldsmithDB.ui2 = GoldsmithDB.ui2 or {}
GoldsmithDB.ui2.planMix = GoldsmithDB.ui2.planMix or {}
GoldsmithDB.ui2.planMix[first.recipe.recipeID] = { tier = first.row.tier, concentrate = true,
    description = other.description }
bench.Log("card: %s; saved pick: %s", tostring(first.row.description), tostring(other.description))

addon:ToggleWindow()
bench.Advance(2)
addon:OpenCraftPlan(first.recipe, first.row, key, nil, nil, first.crafts, first.row.description)
bench.Advance(5)
local screen = table.concat(bench.Screen(), "\n")
bench.Check("plan uses the card's mix", PickedRow(screen, (first.row.description:gsub("^%l", string.upper))) ~= nil)
for line in screen:gmatch("[^\n]+") do
    if line:find("The top ", 1, true) then bench.Log("%s", line) end
end
bench.HasNot("no not-enough warning", screen, "not enough concentration now")
-- What it takes to start and ingenuity's chance, not an average
bench.HasNot("no after-ingenuity average", screen, "concentration after ingenuity")
-- In the cost's hover since 2026-12-26 (declutter S7)
bench.HasNot("ingenuity not in sight", screen, "% chance to get ")
do
    local lines = {}
    local addLine, addDouble = GameTooltip.AddLine, GameTooltip.AddDoubleLine
    GameTooltip.AddDoubleLine = function(_, l, rt) table.insert(lines, tostring(l) .. " " .. tostring(rt)) end
    GameTooltip.AddLine = function(_, t) table.insert(lines, tostring(t)) end
    local ps = addon:GetTabScreen("crafts").view.plan
    ps.cost.hover:GetScript("OnEnter")(ps.cost.hover)
    GameTooltip.AddLine, GameTooltip.AddDoubleLine = addLine, addDouble
    bench.Has("ingenuity as a chance, in the cost's hover", table.concat(lines, "\n"), "% chance to get ")
end

-- Add to queue from that plan: the queue uses the card's mix too
bench.Click("Add to queue")
bench.Advance(2)
addon:ShowTab("queue")
bench.Advance(5)
local queue = table.concat(bench.Screen(), "\n")
bench.Has("queued it", queue, first.recipe.outputName)
bench.HasNot("queue fits the concentration", queue, "(you have", true)
bench.HasNot("queue: no needs concentration", queue, "Needs concentration", true)

-- Back on the plan: click another mix, then the card's again, Update
-- queue: the queue keeps the card's (it went back to the 248 mix,
-- user, 2026-10-28)
local function MixRow(description, picked)
    for _, f in ipairs(bench.wow.frames) do
        if f.entry and f:IsVisible() and (picked == nil or f.picked == picked)
            and (not description or f.entry.description == description) then return f end
    end
end
addon:OpenCraftPlan(first.recipe, { tier = first.row.tier, concentrate = true }, key, nil, "queue")
bench.Advance(5)
local away = MixRow(nil, false)
bench.Check("another mix row", away ~= nil)
if away then
    away:Click()
    bench.Advance(2)
    local entry = db.queues[key][1]
    bench.Equal("queue follows the click", entry and entry.prefMix, away.entry.description)
    -- The card's mix, when it's listed: the plan lists the top 3 and the
    -- one in use, so a card's #4 is gone once another is clicked (2026-11-11).
    -- Then any other listed mix: what's tested is Update queue keeping
    -- the one clicked last.
    local back = MixRow(first.row.description)
    if not back then
        for _, f in ipairs(bench.wow.frames) do
            if not back and f.entry and f:IsVisible() and not f.picked
                and f.entry.description ~= away.entry.description then back = f end
        end
    end
    bench.Check("a mix row to go back to", back ~= nil)
    if back then back:Click() end
    bench.Advance(2)
    bench.Click("Update queue")
    bench.Advance(2)
    bench.Equal("queue keeps the mix clicked last", entry and entry.prefMix, back and back.entry.description)
end
for line in screen:gmatch("[^\n]+") do
    if line:find("concentration (", 1, true) then bench.Log("%s", line) end
end
bench.Done()
