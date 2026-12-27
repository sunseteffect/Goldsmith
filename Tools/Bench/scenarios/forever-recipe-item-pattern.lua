-- Forever: a pattern Forever added gets the same hover as a vanilla one (user,
-- 2026-12-22, at the AH's Leatherworking recipes: Pattern: Runic Leather
-- Bracers showed cost to craft, profit and sold per day; Pattern: Supple
-- Scorpid Bracers only its AH price). The vanilla database doesn't have
-- the Forever pattern, so its recipe is found by name: "Supple Scorpid
-- Bracers", saved under Not learned yet from a leatherworker's window.
-- And by the recipe's own name, colons aside ("Recipe: Transmute
-- Legionite" teaches "Transmute: Legionite", which makes Legionite Bar).
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local db = bench.LoadSaved()
db.foreverTest = true
local SUPPLE_PATTERN, SUPPLE = 252916, 252582
local RUNIC_PATTERN, RUNIC = 15739, 15092
bench.AddItem(SUPPLE_PATTERN, "Pattern: Supple Scorpid Bracers", { stack = 1, classID = 9 })
bench.AddItem(SUPPLE, "Supple Scorpid Bracers", { stack = 1, classID = 4, quality = 2 })
bench.AddItem(RUNIC_PATTERN, "Pattern: Runic Leather Bracers", { stack = 1, classID = 9 })
bench.AddItem(RUNIC, "Runic Leather Bracers", { stack = 1, classID = 4, quality = 2 })
local LEGIONITE_RECIPE, LEGIONITE = 999001, 251290 -- the recipe item's ID isn't saved: any free one
bench.AddItem(LEGIONITE_RECIPE, "Recipe: Transmute Legionite", { stack = 1, classID = 9 })
bench.AddItem(LEGIONITE, "Legionite Bar", { stack = 20, classID = 7 })
-- Not a recipe item, with a colon: no lookup
bench.AddItem(264150, "Craftsman's Writ: Runic Leather Bracers", { stack = 1, classID = 12 })
GoldsmithRecipeData = { recipes = { [19065] = { items = { RUNIC_PATTERN } } }, items = {}, npcs = {}, quests = {} }
local addon = bench.Login("Liliana Deepveil", { db = db })
addon:SetSetting("tooltips", "full")
bench.Check("the Forever recipe is saved", GoldsmithDB.unlearned[1254991] ~= nil)

local lines = {}
GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
GameTooltip.NumLines = function() return #lines + 1 end
local function Hover(id)
    lines = {}
    for _, fn in ipairs(callbacks) do fn(GameTooltip, { id = id }) end
    return table.concat(lines, "\n")
end

local runic = Hover(RUNIC_PATTERN)
bench.Has("vanilla pattern: cost to craft", runic, "Cost to craft", true)
local supple = Hover(SUPPLE_PATTERN)
bench.Has("Forever pattern: cost to craft", supple, "Cost to craft", true)
bench.Has("Forever pattern: profit", supple, "Profit ", true)
bench.Has("Forever pattern: AH after the cut", supple, "AH after the cut", true)
bench.Check("the Legionite transmute is saved", GoldsmithDB.unlearned[1317279] ~= nil)
bench.Has("transmute by its recipe name: cost to craft", Hover(LEGIONITE_RECIPE), "Cost to craft", true)
bench.HasNot("a writ isn't a pattern", Hover(264150), "Cost to craft", true)
bench.Done()
