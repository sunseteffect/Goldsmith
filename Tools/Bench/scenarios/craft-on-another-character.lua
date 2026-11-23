-- A material made on another character: the mage's Spider Belt planned its
-- Iron Buckle on the warrior (Blacksmithing, from Mining's Iron Bars), and
-- the warrior's Goldsmith said nothing (user, 2026-11-22: "on my warrior i
-- don't see anything in goldsmith telling me i need to craft these iron
-- bars to mail to my mage"). The mage's side: the step says who makes it,
-- and the mage doesn't shop for the warrior's materials.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db, ids = dofile(BENCH_DIR .. "lib/craft-elsewhere.lua")(bench)

local addon = bench.Login("Mysticmead", { db = db })
bench.SetBags({ [ids.CLOTH] = 4 })
local q = addon:BuildQueue(addon.charKey)
local row = q.rows[1]
bench.Equal("one row on the mage", #q.rows, 1)
local buys = {}
for _, b in ipairs(q.buyAH) do buys[b.itemID] = b.quantity end
bench.Check("the mage doesn't buy the warrior's ore", buys[ids.ORE] == nil, bench.Serialize(buys))
bench.Check("nor the buckle", buys[ids.BUCKLE] == nil)
local s = row.state or {}
bench.Has("says who makes it", s.blockers or {}, "Make 1 Bench Iron Buckle on Maddoxynn")
bench.Equal("status", (addon:BlockedLabel(s)), "Made on Maddoxynn")
bench.Equal("listed as made elsewhere", q.madeElsewhere[1] and q.madeElsewhere[1].maker, ids.WARRIOR)
local plan = addon:WithCharacter(ids.MAGE, addon.BuildPlan, addon, db.recipes[ids.SEW], 1, true)
local buckle
for _, n in ipairs(plan.nodes) do if n.itemID == ids.BUCKLE then buckle = n end end
bench.Equal("plan row: made by the warrior", buckle and buckle.madeBy, ids.WARRIOR)
bench.Equal("its materials aren't in the mage's plan", buckle and #buckle.children, 0)
-- The warrior's queue as the mage sees it
local wq = addon:BuildQueue(ids.WARRIOR)
bench.Equal("the warrior's queue has the buckle", wq.rows[1] and wq.rows[1].entry.recipeID, ids.FORGE)
bench.Has("named for the mage", addon:QueueRowName(wq.rows[1]), "for Mysticmead")
bench.Done()
