-- Sending can empty the mail at once, before the SendMail hook reads it.
-- The Iron Buckle Mahdaxi mailed with the mailbox panel was never counted
-- as in Mordraxia's mail, so Mahdaxi's queue kept asking for one (user,
-- 2026-11-23). Here SendMail empties the attachments straight away and
-- says so: the panel's send and one from the game's window still count.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db, ids = dofile(BENCH_DIR .. "lib/craft-elsewhere.lua")(bench)

local addon = bench.Login("Maddoxynn", { db = db })
GoldsmithDB.inMail[ids.MAGE] = {}

bench.world.sendEmptiesAtOnce = true

-- 1. The mailbox panel
bench.SetBags({ [ids.BUCKLE] = 1 })
bench.Fire("BAG_UPDATE_DELAYED")
bench.Advance(1)
bench.OpenMail()
bench.Has("mail panel lists it", bench.Screen(), "1 Bench Iron Buckle")
bench.Click("Fill in a mail to Mysticmead")
bench.Advance(1)
bench.Click("Send to Mysticmead")
bench.Advance(2)
bench.Equal("one mail sent", #bench.world.sentMail, 1)
local e = GoldsmithDB.inMail[ids.MAGE][ids.BUCKLE]
bench.Equal("counted as in the mage's mail", e and e.quantity, 1)
local log = GoldsmithDB.mailSendLog or {}
local last = log[#log]
bench.Equal("logged once", #log, 1)
bench.Equal("logged as the panel's", last and last.via, "panel")
local q = addon:BuildQueue(addon.charKey)
bench.Equal("nothing left on this queue for the mage", #q.rows, 0)

-- 2. The game's window: attach, then send by hand
GoldsmithDB.inMail[ids.MAGE] = {}
bench.SetBags({ [ids.BUCKLE] = 1 })
bench.world.sendItems[1] = { ids.BUCKLE, 1 }
bench.Fire("MAIL_SEND_INFO_UPDATE")
bench.Advance(1)
SendMail("Mysticmead", "", "")
bench.Advance(2)
e = GoldsmithDB.inMail[ids.MAGE][ids.BUCKLE]
bench.Equal("a hand-sent mail counts too", e and e.quantity, 1)
log = GoldsmithDB.mailSendLog
bench.Equal("logged as the game's", log[#log] and log[#log].via, "game")

-- 3. Taken off again by hand, then sent with nothing: nothing counted
GoldsmithDB.inMail[ids.MAGE] = {}
bench.world.sendItems[1] = { ids.BUCKLE, 1 }
bench.Fire("MAIL_SEND_INFO_UPDATE")
bench.Advance(1)
bench.world.sendItems = {}
bench.Fire("MAIL_SEND_INFO_UPDATE")
bench.Advance(1)
SendMail("Mysticmead", "", "")
bench.Advance(2)
bench.Check("an emptied mail counts nothing", next(GoldsmithDB.inMail[ids.MAGE]) == nil)

-- 4. A send that never went (user, 2026-12-29: 8 greens still in Lumi's
-- bags, counted as in Liliana's mail): not counted, and the next one is
local function SendOne()
    bench.world.sendItems[1] = { ids.BUCKLE, 1 }
    bench.Fire("MAIL_SEND_INFO_UPDATE")
    bench.Advance(1)
    SendMail("Mysticmead", "", "")
    bench.Advance(2)
end
bench.world.sendEmptiesAtOnce = false
for _, answer in ipairs({ "fail", "none" }) do
    GoldsmithDB.inMail[ids.MAGE] = {}
    bench.SetBags({ [ids.BUCKLE] = 1 })
    bench.world.sendAnswer = answer
    SendOne()
    bench.Check(answer .. ": not counted", next(GoldsmithDB.inMail[ids.MAGE]) == nil)
    bench.Advance(40)
    bench.world.sendAnswer = nil
    SendOne()
    e = GoldsmithDB.inMail[ids.MAGE][ids.BUCKLE]
    bench.Equal(answer .. ": the next one counts, once", e and e.quantity, 1)
end
bench.Done()
