-- A transmute's row and hover say it's one, and its cooldown (user,
-- 2026-12-27: Legionite Bar, and two Essence of Water rows looked alike)
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })
C_Spell.GetSpellBaseCooldown = function(id) return ({ [990801] = 169200000, [990804] = 604800000 })[id] or 0 end
local function Kind(id, name, made) return addon:RecipeKindText({ recipeID = id, name = name, outputName = made }) end
bench.Equal("transmute with a cooldown", Kind(990801, "Transmute: Legionite", "Legionite Bar"), "Transmute: Legionite · 47h cooldown")
bench.Equal("transmute without one", Kind(990802, "Transmute: Earth to Water", "Essence of Water"), "Transmute: Earth to Water")
bench.Equal("an ordinary craft: nothing", Kind(990803, "Copper Mace", "Copper Mace"), nil)
bench.Equal("another recipe's cooldown", Kind(990804, "Bench Cloth", "Bench Cloth"), "7-day cooldown")
local c = GoldsmithDB.characters[addon.charKey]
c.cooldowns = c.cooldowns or {}
c.cooldowns[990805] = { duration = 7200 }
bench.Equal("saved by a character", addon:CooldownLength(990805), "2h")
bench.Done()
