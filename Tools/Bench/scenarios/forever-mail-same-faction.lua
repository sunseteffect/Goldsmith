-- Forever: the mailbox panel only lists characters of your own faction,
-- Alliance and Horde can't mail each other (user, 2026-12-19: Kaelith,
-- Alliance, was asked to mail 2 Medium Leather to Mahdaxi, Horde). Buy next
-- doesn't shop for the other faction's queue either.
local bench = dofile(BENCH_DIR .. "bench.lua")
local AZEROOT = 236774
local AZEROOT_TEA = 1226197
local MYST, MADD = "Mysticmead-Sargeras", "Maddoxynn-Sargeras"

local db = bench.LoadSaved()
db.foreverTest = true
db.settings.buyFor = "all"
db.queues = {}
db.queues[MYST] = { { recipeID = AZEROOT_TEA, quantity = 8, made = 0, added = os.time() } }
db.inMail[MYST], db.inMail[MADD] = {}, {}
-- Bought here for Mysticmead's queue, waiting to be mailed
db.boughtFor = { [MYST] = { [AZEROOT] = { quantity = 5, holder = MADD, time = os.time(), name = "Azeroot" } } }
db.characters[MYST].faction = "Alliance"
UnitFactionGroup = function(u) if u == "player" then return "Alliance" end end
local addon = bench.Login("Maddoxynn", { db = db })
bench.SetBags({ [AZEROOT] = 5 }) -- held, or there would be nothing to mail

local function MailTo(name)
    for _, job in ipairs(addon:MailJobs()) do
        if job.name == name then return job end
    end
end

bench.Check("same faction: listed to mail", MailTo("Mysticmead") ~= nil)
bench.OpenMail()
bench.Has("same faction: panel offers the mail", bench.Screen(), "Fill in a mail to Mysticmead")
bench.CloseMail()

-- Mysticmead turns out to be Horde
GoldsmithDB.characters[MYST].faction = "Horde"
addon:DataChanged()
bench.Check("other faction: not listed to mail", MailTo("Mysticmead") == nil)
bench.OpenMail()
bench.HasNot("other faction: no mail offered", bench.Screen(), "Fill in a mail to Mysticmead")
bench.CloseMail()

-- Buy next: their queue isn't shopped here, and no hint to tick All queues
GoldsmithDB.boughtFor = {}
addon:DataChanged()
bench.OpenAH()
local screen = bench.Screen()
bench.HasNot("no hint to buy for the other faction", screen, "Tick All queues")
bench.HasNot("nothing bought for them", screen, "Buy 8 Azeroot")
bench.CloseAH()
bench.Done()
