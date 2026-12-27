-- Forever: a trainer's recipe hover says what crafting it pays before you
-- learn it: cost, profit by the best way out, and what one makes on the
-- AH, at a vendor and disenchanted (user, 2026-12-20: Nightscape Headband
-- cost 35s and disenchants for 45s, known only once learned).
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
db.foreverTest = true
UnitFactionGroup = function() return "Alliance" end
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local addon = bench.Login("Kaelith Deepthorn", { db = db })

local HEADBAND = 8176
local recipe
for _, list in ipairs({ GoldsmithDB.recipes, GoldsmithDB.unlearned or {} }) do
    for _, r in pairs(list) do if r.outputItemID == HEADBAND then recipe = r end end
end
if not recipe then
    bench.Log("no Nightscape Headband recipe saved: nothing to test")
    return bench.Done()
end
bench.AddItem(HEADBAND, "Nightscape Headband", { quality = 2, level = 40, classID = 4, sellPrice = 1234 })

local lines = {}
GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
local service = HEADBAND
GetTrainerServiceItemLink = function() return service and ("|cff1eff00|Hitem:" .. service .. "::::::::|h[x]|h|r") end
local function Hover()
    lines = {}
    GameTooltip:SetTrainerService(1)
    return table.concat(lines, "\n")
end

local text = Hover()
bench.Has("cost to craft", text, "Cost to craft")
bench.Has("a profit line", text, "Profit")
bench.Has("AH after the cut", text, "AH after the cut")
bench.Has("vendor price", text, "To a vendor")
local _, enchanter = nil, nil
for key, c in pairs(GoldsmithDB.characters) do
    local p = c.professions and c.professions.Enchanting
    if p and addon:SameSide(key) then enchanter = key end
end
if enchanter then
    bench.Has("disenchant value", text, "Disenchant it")
else
    bench.Log("no Alliance enchanter in the saved data: no disenchant line to check")
end

-- An enchant (no item) and an item no recipe makes: nothing
service = nil
bench.Equal("no item: nothing", Hover(), "")
service = 2589  -- Linen Cloth
bench.Equal("no recipe makes it: nothing", Hover(), "")

-- A pattern's own hover (at the AH): the same lines for what it makes
-- (user, 2026-12-20: only cost and profit showed)
local PATTERN, BRACERS = 15728, 15084  -- Pattern: Wicked Leather Bracers
bench.AddItem(PATTERN, "Pattern: Wicked Leather Bracers")
bench.AddItem(BRACERS, "Wicked Leather Bracers", { quality = 2, level = 40, classID = 4, sellPrice = 2000 })
GoldsmithRecipeData = { recipes = {}, items = {}, npcs = {}, quests = {} }
for _, list in ipairs({ GoldsmithDB.recipes, GoldsmithDB.unlearned or {} }) do
    for id, r in pairs(list) do if r.outputItemID == BRACERS then GoldsmithRecipeData.recipes[id] = { items = { PATTERN } } end end
end
lines = {}
for _, fn in ipairs(callbacks) do fn(GameTooltip, { id = PATTERN, lines = { { leftText = "Pattern: Wicked Leather Bracers" } } }) end
local pattern = table.concat(lines, "\n")
bench.Has("pattern: cost to craft", pattern, "Cost to craft")
bench.Has("pattern: AH after the cut", pattern, "AH after the cut")
bench.Has("pattern: vendor price", pattern, "To a vendor")
if enchanter then bench.Has("pattern: disenchant value", pattern, "Disenchant it") end

-- Tooltips off in Settings: nothing
service = HEADBAND
addon:SetSetting("tooltips", "off")
bench.Equal("tooltips off: nothing", Hover(), "")
bench.Done()
