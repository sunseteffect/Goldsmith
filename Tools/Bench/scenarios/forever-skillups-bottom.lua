-- Forever: the Crafts hover's Skill-ups at the bottom, and only while the
-- recipe can still give a point: not grey, profession not at its cap
-- (user, 2026-12-26). The ~ note only with Ctrl.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })
local key = addon.charKey
local recipe
for _, r in pairs(GoldsmithDB.recipes) do
    if r.outputItemID and r.profession and GoldsmithDB.characters[key].professions[r.profession] then recipe = r break end
end
bench.Check("a recipe (what this tests)", recipe ~= nil)
local prof = GoldsmithDB.characters[key].professions[recipe.profession]
local levels = { yellow = 100, green = 112, grey = 125, ySure = true, gSure = false, greySure = true }
addon.SkillLevels = function() return levels end

local lines = {}
local tip = {
    AddLine = function(_, text) table.insert(lines, tostring(text)) end,
    AddDoubleLine = function(_, l, r) table.insert(lines, tostring(l) .. " " .. tostring(r)) end,
    NumLines = function() return #lines end,
}
local function Skill(skill, max)
    prof.skill, prof.maxSkill = skill, max
    lines = {}
    addon:AddSkillUpLines(tip, { recipe = recipe, charKey = key })
    return table.concat(lines, "\n")
end
bench.Has("skill below grey: shown", Skill(105, 300), "Skill-ups", true)
bench.HasNot("~ note without Ctrl: hidden", Skill(105, 300), "a guess", true)
bench.world.modifiers.ctrl = true
bench.Has("~ note with Ctrl", Skill(105, 300), "a guess", true)
bench.world.modifiers.ctrl = nil
bench.HasNot("grey: nothing", Skill(125, 300), "Skill-ups", true)
bench.HasNot("profession at its cap: nothing", Skill(110, 110), "Skill-ups", true)

-- In the Crafts hover: after the profit and sales lines, before the clicks
levels = { yellow = 1, green = 5000, grey = 9999, ySure = true, gSure = true, greySure = true }
prof.skill, prof.maxSkill = 105, 300
GoldsmithDB.ui2.craftsOnlyMine, GoldsmithDB.ui2.profession, GoldsmithDB.ui2.craftsShow = nil, "All", "all"
addon:ToggleWindow()
addon:ShowTab("crafts")
bench.Advance(3)
local crafts = addon:GetTabScreen("crafts").view
for _, child in ipairs({ crafts.list:GetChildren() }) do child:SetHeight(600) end
crafts.list:Update()
GameTooltip.AddDoubleLine = function(_, l, r) table.insert(lines, tostring(l) .. " " .. tostring(r)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
GameTooltip.NumLines = function() return #lines end
local done = false
for _, row in ipairs(crafts.list.rows) do
    if not done and row:IsShown() and row.data and row.data.recipe and not row.data.salvage
            and row.data.recipe.profession and GoldsmithDB.characters[row.data.charKey or key].professions[row.data.recipe.profession] then
        lines = {}
        row:GetScript("OnEnter")(row)
        local skillAt, profitAt, clickAt
        for i, l in ipairs(lines) do
            if l:find("^Skill%-ups") then skillAt = i end
            if l:find("^Profit each") or l:find("^Sell on the AH") or l:find("^Disenchant it") or l:find("^Sell to a vendor") or l:find("^Cost %(estimated%)") then profitAt = i end
            if l:find("^Click to plan") then clickAt = i end
        end
        if skillAt and profitAt then
            done = true
            bench.Check("skill-ups after the cost and profit", skillAt > profitAt, table.concat(lines, " | "))
            bench.Check("skill-ups before the clicks", not clickAt or skillAt < clickAt)
        end
    end
end
bench.Check("a hover with skill-ups (what this tests)", done)
bench.Done()
