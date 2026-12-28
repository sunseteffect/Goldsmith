-- Crafts > Not learned yet has a Can learn box, in Has skill up's place:
-- only recipes you have the skill for now (user, 2026-12-27)
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local NOW, SOON, UNSURE = 990701, 990702, 990703
db.unlearned = {}
local names = { [NOW] = "Bench Now", [SOON] = "Bench Soon", [UNSURE] = "Bench Unsure" }
for id, name in pairs(names) do
    db.unlearned[id] = { recipeID = id, name = name, outputName = name, outputItemID = id, outputQty = 1, outputMin = 1, outputMax = 1,
        profession = "Alchemy", skillLine = "Alchemy", grayLevel = 180, learners = {},
        reagents = { { itemIDs = { 990710 }, names = { "Bench Herb" }, quantity = 1 } } }
    db.ownScan.prices[id] = { bench.Gold(9) }
end
db.ownScan.prices[990710] = { bench.Gold(1) }
local addon = bench.Login("Mysticmead", { db = db })
for id, name in pairs(names) do bench.AddItem(id, name, {}) GoldsmithDB.unlearned[id].learners[addon.charKey] = true end
bench.AddItem(990710, "Bench Herb", {})
local c = GoldsmithDB.characters[addon.charKey]
c.professions = c.professions or {}
c.professions.Alchemy = { skill = 100, maxSkill = 150 }
GoldsmithDB.trainerSkill = { [NOW] = 100, [SOON] = 110 }
local function Item(id) return { unlearned = true, charKey = addon.charKey, recipe = GoldsmithDB.unlearned[id] } end
bench.Check("has the skill", addon:CanLearnNow(Item(NOW)))
bench.Check("not yet", not addon:CanLearnNow(Item(SOON)))
bench.Check("a guess doesn't count", not addon:CanLearnNow(Item(UNSURE)))

local ui = GoldsmithDB.ui2
ui.expansions = {}
for e = 0, 12 do ui.expansions[e] = true end
addon:DataChanged()
addon:ToggleWindow()
local function Show(show, only)
    ui.craftsShow, ui.craftsCanLearn = show, only
    ui.profession, ui.craftsOnlyMine, ui.craftsGear = "All", nil, nil
    addon:ShowTab("crafts")
    addon.RefreshWindow()
    bench.Advance(5)
    return table.concat(bench.Screen(), "\n")
end
local screen = Show("unlearned", nil)
bench.Has("box on Not learned yet", screen, "Can learn", true)
bench.Has("right-click in the click line", screen, "pin where to learn it", true)
bench.HasNot("in Has skill up's place", screen, "Has skill up", true)
bench.Has("off: all three are listed", screen, "3 crafts", true)
screen = Show("unlearned", true)
bench.Has("on: only the one you can learn", screen, "1 craft", true)
bench.HasNot("on: not the other two", screen, "3 crafts", true)
screen = Show("all", true)
bench.HasNot("no pin on All crafts", screen, "pin where to learn it", true)
bench.HasNot("no box on All crafts", screen, "Can learn", true)
bench.Has("Has skill up is back", screen, "Has skill up", true)
GoldsmithDB.trainerSkill = {}
bench.Has("nothing to learn: says so", Show("unlearned", true), "Untick Can learn", true)
bench.Done()
