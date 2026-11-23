-- The warrior's side of craft-on-another-character: the mage's buckle is
-- on the warrior's queue (smelt, then forge, buying the ore here), gone
-- once made, then the mailbox panel mails it and the mage's plan counts it.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db, ids = dofile(BENCH_DIR .. "lib/craft-elsewhere.lua")(bench)

local addon = bench.Login("Maddoxynn", { db = db })
bench.SetBags({ [ids.ORE] = 0 })
local q = addon:BuildQueue(addon.charKey)
bench.Equal("one row for the mage", #q.rows, 1)
local row = q.rows[1]
bench.Equal("it's the buckle", row and row.entry.recipeID, ids.FORGE)
bench.Equal("for the mage", row and row.entry.forKey, ids.MAGE)
bench.Has("named for the mage", addon:QueueRowName(row), "Bench Iron Buckle for Mysticmead")
local buys = {}
for _, b in ipairs(q.buyAH) do buys[b.itemID] = b.quantity end
bench.Equal("buys the ore here", buys[ids.ORE], 1)
bench.Equal("no profit of its own in the queue", q.profit, 0)

-- Ore in the bags: smelt first
bench.SetBags({ [ids.ORE] = 1 })
bench.OpenProfession("Mining")
q = addon:BuildQueue(addon.charKey)
local s = addon:QueueNextRow(q).state
bench.Equal("smelts the bar", s.recipeID, ids.SMELT)
bench.Check("can craft", s.enabled == true, table.concat(s.blockers or {}, " | "))
bench.CloseProfession()

-- Bar made, then the buckle
bench.SetBags({ [ids.ORE] = 0, [ids.BAR] = 1 })
bench.OpenProfession("Blacksmithing")
q = addon:BuildQueue(addon.charKey)
s = addon:QueueNextRow(q).state
bench.Check("forges the buckle", s.final == true and s.enabled == true, table.concat(s.blockers or {}, " | "))
-- The panel by the profession window shows it, with nothing of this
-- character's own queued (2026-11-23: no panel on Mahdaxi)
bench.Equal("nothing of its own queued", #addon:GetQueue(addon.charKey), 0)
bench.Advance(1)
bench.Has("the queue panel lists it", bench.Screen(), "1x Bench Iron Buckle for Mysticmead")
bench.CloseProfession()

-- Made: off the queue, onto the mailbox panel
bench.SetBags({ [ids.BAR] = 0, [ids.BUCKLE] = 1 })
bench.Fire("BAG_UPDATE_DELAYED")
bench.Advance(1)
q = addon:BuildQueue(addon.charKey)
bench.Equal("gone from the queue once held", #q.rows, 0)
bench.OpenMail()
bench.Has("mail panel lists it", bench.Screen(), "1 Bench Iron Buckle")
bench.Click("Fill in a mail to Mysticmead")
bench.Click("Send to Mysticmead")
bench.Advance(2)
bench.Has("mail sent", bench.Calls(), "SendMail(Mysticmead")
local mq = addon:BuildQueue(ids.MAGE)
bench.Equal("the mage's plan counts it", #mq.madeElsewhere, 0)
local ms = mq.rows[1] and mq.rows[1].plan
bench.Check("the mage's plan has nothing left to make elsewhere", ms ~= nil)
bench.Done()
