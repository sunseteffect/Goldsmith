-- Characters tab declutter (user, 2026-12-26): no Exclude box on the cards
-- (right-click instead), Cooking/Fishing/First Aid/Archaeology at skill 1
-- left out, and the followed hover's gap and real example.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local key = addon.charKey
local c = GoldsmithDB.characters[key]
-- Four lines on a card: a set that fits once the skill-1 ones are out
local first = next(c.professions)
local keep = c.professions[first]
c.professions = { [first] = keep }
c.professions["Fishing"] = { skill = 1, maxSkill = 75 }
c.professions["Cooking"] = { skill = 1, maxSkill = 75 }
c.professions["Archaeology"] = { skill = 12, maxSkill = 75 }
-- A main profession at 1: just learned, stays
local main = first == "Jewelcrafting" and "Inscription" or "Jewelcrafting"
c.professions[main] = { skill = 1, maxSkill = 75 }

-- The followed label, with a summary of its own
addon.GetFollowedSummary = function()
    return { crafted = 9, sold = 7, profit = 50000, checked = 2, heldUp = 1, made = 50000, expectedTotal = 60000,
        items = {
            { name = "Bench Followed A", sold = 3, made = 5, profit = 30000, expected = 30000, heldUp = true },
            { name = "Bench Followed B", sold = 4, made = 4, profit = 20000, expected = 30000, heldUp = false },
        } }
end

addon:ToggleWindow()
addon:ShowTab("characters")
bench.Advance(5)
local view = addon:GetTabScreen("characters").view
local card
for _, cd in ipairs(view.cards) do if cd.key == key then card = cd end end
bench.Check("own card shown", card ~= nil)
bench.Equal("no Exclude box", card.exclude, nil)
local screen = table.concat(bench.Screen(), "\n")
bench.HasNot("no Exclude on the cards", screen, "\nExclude\n", true)
local profs = {}
for _, line in ipairs(card.professions) do profs[#profs + 1] = line.name:GetText() or "" end
profs = table.concat(profs, "\n")
bench.HasNot("Fishing at 1 left out", profs, "Fishing", true)
bench.HasNot("Cooking at 1 left out", profs, "Cooking", true)
bench.Has("Archaeology trained: shown", profs, "Archaeology", true)
bench.Has("a main profession at 1: shown", profs, main, true)

-- The followed hover
local lines = {}
GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
GameTooltip.NumLines = function() return #lines end
local function Hover(ctrl)
    lines = {}
    bench.world.modifiers.ctrl = ctrl or nil
    view.followed:Update()
    view.followed:GetScript("OnEnter")(view.followed)
    bench.world.modifiers.ctrl = nil
    return lines
end
local plain = Hover()
bench.Equal("title first", plain[1], "Suggestions you followed, last 7 days")
bench.Equal("then a gap", plain[2], " ")
local ctrl = table.concat(Hover(true), "\n")
bench.Has("example from a real row", ctrl, "3/5 sold: of the 5 you made, 3 sold.", true)
bench.HasNot("no made-up example", ctrl, "21/37", true)

-- A to-do's hover: a gap after the item, the row's mark, and what you hold
local todoLine
for _, cd in ipairs(view.cards) do
    for _, l in ipairs(cd.lines or {}) do
        if not todoLine and l:IsShown() and l.item then todoLine = l end
    end
end
bench.Check("a to-do line to hover (what this tests)", todoLine ~= nil)
if todoLine then
    local realHeld = addon.GetHeldParts
    addon.GetHeldParts = function() return 2, 1 end
    lines = {}
    todoLine:GetScript("OnEnter")(todoLine)
    local gap = false
    for i = 2, 4 do if lines[i] == " " then gap = true end end
    bench.Check("gap after the item", gap, table.concat(lines, " | "))
    local text = table.concat(lines, "\n")
    bench.Has("you have, with the AH listing", text, "You have 3", true)
    addon.GetHeldParts = function() return 0, 0 end
    lines = {}
    todoLine:GetScript("OnEnter")(todoLine)
    bench.HasNot("none held: no line", table.concat(lines, "\n"), "You have", true)
    addon.GetHeldParts = realHeld
    -- A cooldown to-do's profit line has the yellow cd
    todoLine.item.cooldown = todoLine.item.cooldown or { ready = true }
    todoLine.item.concentration = nil
    lines = {}
    todoLine:GetScript("OnEnter")(todoLine)
    local text = table.concat(lines, "\n")
    bench.Has("cd in front of the cooldown line", text, "cd |rA cooldown craft", true)
    bench.HasNot("not on the profit line", text, "prices |c", true)
end
bench.Done()
