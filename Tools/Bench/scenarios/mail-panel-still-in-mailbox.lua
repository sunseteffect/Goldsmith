-- The mailbox panel with what to send still in the mailbox: it says to
-- take it out first, and only then offers to fill in a mail (user,
-- 2026-12-30: "it says fill but i haven't grabbed the items yet")
local bench = dofile(BENCH_DIR .. "bench.lua")
local TEA = 1226197
local BUYER, CRAFTER = "Mysticmead-Sargeras", "Maddoxynn-Sargeras"
local db = bench.LoadSaved()
db.queues = { [CRAFTER] = { { recipeID = TEA, quantity = 2, made = 0, added = os.time() } } }
local herb = db.recipes[TEA].reagents[1].itemIDs[1]
db.boughtFor = { [CRAFTER] = { [herb] = { quantity = 20, holder = BUYER, time = os.time() } } }
db.inMail = { [BUYER] = { [herb] = { quantity = 20, last = 0, time = os.time() } } }
local addon = bench.Login("Mysticmead", { db = db })
for id in pairs(bench.world.bags) do bench.world.bags[id] = nil end
bench.SetBags({ [herb] = 0 })
bench.OpenMail()
bench.Has("says to take them out", bench.Screen(), "Take them out of your mail first", true)
bench.HasNot("doesn't offer the mail", bench.Screen(), "Fill in a mail to Maddoxynn", true)
bench.Calls()
bench.Click("Take them out of your mail first")
bench.HasNot("a click does nothing", bench.Calls(), "PickupContainerItem", true)
GoldsmithDB.inMail[BUYER] = nil
bench.SetBags({ [herb] = 20 })
bench.Advance(1)
bench.Has("in your bags: offers the mail", bench.Screen(), "Fill in a mail to Maddoxynn", true)
bench.SetBags({ [herb] = 0 })
bench.world.bank[herb] = 20
bench.CloseMail() bench.OpenMail()
bench.Has("in your bank: says so", bench.Screen(), "Get them from your bank first", true)
bench.Done()
