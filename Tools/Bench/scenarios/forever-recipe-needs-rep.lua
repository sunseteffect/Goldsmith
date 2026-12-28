-- Not learned yet says the reputation, specialization and Merchant's Favor a
-- recipe takes, and Can learn checks it (user, 2026-12-27: "i can't tell if
-- im going to a vendor to be disappointed that i don't have the rep")
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
UnitFactionGroup = function() return "Alliance" end
local standing, favor, specs, quests = { [2586] = 5, [609] = 6 }, 45, {}, {}
C_Reputation = { GetFactionDataByID = function(id)
    if standing[id] then return { name = id == 2586 and "Azeroth Commerce Authority" or "Cenarion Circle", reaction = standing[id] } end
end }
C_SpellBook = C_SpellBook or {}
C_SpellBook.IsSpellKnown = function(id) return specs[id] == true end
C_QuestLog = C_QuestLog or {}
C_QuestLog.IsQuestFlaggedCompleted = function(id) return quests[id] == true end
local baseCurrency = C_CurrencyInfo.GetCurrencyInfo
C_CurrencyInfo.GetCurrencyInfo = function(id) if id == 3402 then return { name = "Merchant's Favor", quantity = favor } end return baseCurrency(id) end
C_Spell.GetSpellName = function(id) return id == 10656 and "Dragonscale Leatherworking" or nil end
GoldsmithRecipeData = { recipes = {}, items = {}, npcs = {}, quests = {}, colors = {}, skill = {}, extra = {
        [5] = { vendor = { name = "Aisarra", area = 616, map = 2482, x = 0.7, y = 0.5 }, need = "More Hyjal reputation, specialized in Boots" } },
    factions = { [2586] = "Azeroth Commerce Authority", [2587] = "Durotar Supply and Logistics", [609] = "Cenarion Circle", [59] = "Thorium Brotherhood", [2765] = "Guardians of Hyjal" },
    needs = { [1] = { rep = { 2586, 6, 2587, 6 }, favor = 120 }, [2] = { rep = { 609, 6, 59, 6 } }, [3] = { rep = { 59, 5 }, open = true },
        [4] = { spec = 10656 }, [5] = { rep = { 2765, 5 }, unsure = true }, [6] = { rep = { 2765, 5 }, quest = 96344 } } }
for id = 1, 7 do GoldsmithRecipeData.skill[id] = 50 end
local addon = bench.Login("Mysticmead", { db = db })
bench.Advance(5)
local me = GoldsmithDB.characters[addon.charKey]
me.faction = "Alliance"
me.professions = me.professions or {}
me.professions.Alchemy = { skill = 100, maxSkill = 150 }
local function Item(id, key) return { unlearned = true, charKey = key or addon.charKey, recipe = { recipeID = id, profession = "Alchemy", name = "x", outputName = "x" } } end
local function Lines(id, key)
    local t = { lines = {} }
    function t:AddLine(text) table.insert(self.lines, text or "") end
    addon:AddLearnNeedLines(t, { recipeID = id }, key)
    return table.concat(t.lines, "\n")
end
local function Has(what, text, find) bench.Check(what, text:find(find, 1, true) ~= nil, text) end
bench.Check("saved for this character", me.learnNeeds and me.learnNeeds.rep[2586] == 5)
Has("the level, with whom, and yours", Lines(1), "Needs Honored with Azeroth Commerce Authority (now Friendly)")
bench.Check("not the other side's company", not Lines(1):find("Durotar", 1, true))
Has("favor", Lines(1), "Costs 120 Merchant's Favor (you have 45)")
bench.Check("rep short: can't learn", not addon:CanLearnNow(Item(1)))
Has("on the row", addon:SkillNeededLabel(Item(1)), "Needs Honored")
bench.Check("either one will do", addon:CanLearnNow(Item(2)) and not addon:SkillNeededLabel(Item(2)):find("Honored", 1, true))
bench.Check("another way to get it: not locked", addon:CanLearnNow(Item(3)))
Has("and says so", Lines(3), "another way")
bench.Check("no specialization: can't learn", not addon:CanLearnNow(Item(4)))
bench.Check("nothing else needed: can", addon:CanLearnNow(Item(7)))
standing[2586], standing[2765], specs[10656], quests[96344] = 6, 5, true, true
bench.Fire("UPDATE_FACTION")
bench.Advance(5)
bench.Check("rep earned, short of favor: still can't", not addon:CanLearnNow(Item(1)))
Has("favor on the row", addon:SkillNeededLabel(Item(1)), "Needs 120 Favor")
favor = 120
bench.Fire("CURRENCY_DISPLAY_UPDATE")
bench.Advance(5)
bench.Check("with the favor: can", addon:CanLearnNow(Item(1)))
bench.Check("specialized: can", addon:CanLearnNow(Item(4)))
bench.Check("rep and quest done: can", addon:CanLearnNow(Item(6)))
bench.Check("can't be sure: not in Can learn", not addon:CanLearnNow(Item(5)))
Has("but says what", Lines(5), "specialized in Boots")
-- Another character, not logged in since: not known, so not hidden
local other
for key, c in pairs(GoldsmithDB.characters) do if key ~= addon.charKey then other = key c.learnNeeds, c.faction = nil, "Horde" c.professions = { Alchemy = { skill = 100 } } break end end
Has("an alt: its own side's company", Lines(1, other), "Durotar Supply and Logistics")
Has("an alt: says to log in", Lines(1, other), "Log in on")
bench.Check("an alt: not hidden", addon:CanLearnNow(Item(1, other)))
bench.Done()
