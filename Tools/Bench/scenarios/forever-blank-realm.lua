-- Forever stopped giving the realm name on 2026-11-20 (GetRealmName and
-- GetNormalizedRealmName both ""). The mage was saved again as
-- "Mordraxia Deepgrave-": its new Enchanting skill, 47 purchases and 552
-- not-learned recipes went to that copy, and scans were saved under realm
-- group "", so earlier scans looked like another realm's. A blank realm is
-- the one the character was saved on before, and the split copy is merged
-- back at login.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
local REAL = "Mysticmead-Sargeras"
local BLANK = "Mysticmead-"
local real = db.characters[REAL]
assert(real, "no saved Mysticmead-Sargeras")
local realName = real.name or "Mysticmead"
local realLastSeen = real.lastSeen or 0

-- The split copy: seen later, with a profession the old record lacks
local blank = {}
for k, v in pairs(real) do blank[k] = v end
blank.realm = ""
blank.lastSeen = realLastSeen + 600
blank.money = 123456
blank.professions = { Enchanting = { skill = 48, maxSkill = 75 } }
blank.knownRecipes = { [990501] = true }
db.characters[BLANK] = blank

-- A purchase saved with a blank realm
db.entries = db.entries or {}
local entry = { id = 9999901, type = "COST", kind = "PURCHASE", item = "Bench Dust", quantity = 1,
    totalCopper = 9, timestamp = blank.lastSeen - 60, character = realName, realm = "" }
table.insert(db.entries, entry)

-- A not-learned recipe only the split copy could learn
db.unlearned = db.unlearned or {}
db.unlearned[990502] = { name = "Bench Wand", profession = "Enchanting", learners = { [BLANK] = true } }

-- A scan saved under realm group ""
db.ownScan = { time = blank.lastSeen - 30, method = "full", auctions = 10, items = 5, group = "", realm = "",
    prices = {} }

local addon = bench.Login(BLANK, { db = db })

bench.Equal("logged in as the realm's character", addon.charKey, REAL)
bench.Equal("realm name falls back to the saved one", addon:RealmName(), "Sargeras")
bench.Equal("split copy gone", GoldsmithDB.characters[BLANK], nil)
local c = GoldsmithDB.characters[REAL]
bench.Equal("newer professions kept", c.professions.Enchanting and c.professions.Enchanting.skill, 48)
bench.Equal("newer gold kept", c.money ~= nil, true)
bench.Equal("old known recipes kept", next(real.knownRecipes or {}) == nil or c.knownRecipes[next(real.knownRecipes)] ~= nil, true)
bench.Equal("new known recipe merged", c.knownRecipes[990501], true)
bench.Equal("purchase gets its realm", entry.realm, "Sargeras")
bench.Equal("purchase counts as yours", addon:IsMyEntry(entry), true)
local learners = GoldsmithDB.unlearned[990502].learners
bench.Equal("learner renamed", learners[REAL], true)
bench.Equal("old learner key gone", learners[BLANK], nil)
bench.Equal("scan gets its realm group", GoldsmithDB.ownScan.group, "Sargeras")
bench.Equal("scan gets its realm", GoldsmithDB.ownScan.realm, "Sargeras")
bench.Equal("realm group from the fallback", addon:RealmGroup() ~= "", true)
bench.Done()
