-- A buyout missed when it was made is recorded from its "Auction won"
-- mail when you take the item out. A Beaded Orb of Arcane Wrath from Buy
-- to vendor left no purchase, so no cost in its tooltip (user, Forever,
-- 2026-11-13). One already recorded isn't recorded twice.
local bench = dofile(BENCH_DIR .. "bench.lua")
-- The game's error strings, before Goldsmith loads
ERR_INV_FULL = "Inventory is full."
ERR_OUT_OF_RANGE = "Out of range."
local addon = bench.Login("Mysticmead")
local world = bench.world
local ORB, AXE = 990030, 990031
bench.AddItem(ORB, "Bench Orb of the Owl", { sellPrice = 425, stack = 1 })
bench.AddItem(AXE, "Bench Axe", { sellPrice = 500, stack = 1 })

local function Purchases(name)
    local list = {}
    for _, e in ipairs(addon.ledger:getAll()) do
        if e.type == "COST" and e.kind == "PURCHASE" and e.item == name then list[#list + 1] = e end
    end
    return list
end
local function WonMail(itemID, name, bid)
    return { sender = "Auction House", subject = "Auction won: " .. name, items = { { itemID, 1 } },
        invoice = { type = "buyer", item = name, bid = bid, count = 1 } }
end

bench.OpenMail()
bench.Chat()

-- Missed: recorded when taken, once
world.inbox = { WonMail(ORB, "Bench Orb of the Owl", 400) }
TakeInboxItem(1, 1)
AutoLootMailItem(1)
local orb = Purchases("Bench Orb of the Owl")
bench.Equal("missed buy: recorded once", #orb, 1)
bench.Equal("what it cost", orb[1] and orb[1].totalCopper, 400)
bench.Equal("its item", orb[1] and orb[1].itemID, ORB)
bench.Has("said in chat", bench.Chat(), "Bought Bench Orb of the Owl", true)

-- Recorded when bought: not again
addon.ledger:addCost("Unassigned", "Bench Axe", 1, 500, "PURCHASE", AXE)
world.inbox = { WonMail(AXE, "Bench Axe", 500) }
TakeInboxItem(1, 1)
bench.Equal("recorded buy: not twice", #Purchases("Bench Axe"), 1)
bench.HasNot("nothing said", bench.Chat(), "Bought Bench Axe", true)

-- Two bought and recorded, three won mails (each new: a day apart): the
-- third is the missed one
addon.ledger:addCost("Unassigned", "Bench Axe", 1, 300, "PURCHASE", AXE)
world.inbox = { WonMail(AXE, "Bench Axe", 300) }
TakeInboxItem(1, 1)
bench.Equal("second recorded: still 2", #Purchases("Bench Axe"), 2)
world.inbox = { WonMail(AXE, "Bench Axe", 300) }
local header = GetInboxHeaderInfo
GetInboxHeaderInfo = function(i) local r = { header(i) } r[7] = 29 return unpack(r) end
TakeInboxItem(1, 1)
GetInboxHeaderInfo = header
bench.Equal("third mail, none left to match: recorded", #Purchases("Bench Axe"), 3)

-- A stack bought at once can come in several mails: covered by quantity
addon.ledger:addCost("Unassigned", "Bench Orb of the Owl", 5, 2000, "PURCHASE", ORB)
for _, bid in ipairs({ 800, 1200 }) do
    world.inbox = { WonMail(ORB, "Bench Orb of the Owl", bid) }
    world.inbox[1].invoice.count = bid == 800 and 2 or 3
    TakeInboxItem(1, 1)
end
bench.Equal("a stack in two mails: not recorded again", #Purchases("Bench Orb of the Owl"), 2)

-- The game turns a take down and TSM's Open all tries again on its next
-- pass, the mail's days left moved on: once (2026-11-29: 6 of 67 buys
-- written twice). Recorded when bought, then...
local RIFLE = 990032
bench.AddItem(RIFLE, "Bench Rifle", { sellPrice = 500, stack = 1 })
local function TakeWithDaysLeft(days)
    GetInboxHeaderInfo = function(i) local r = { header(i) } r[7] = days return unpack(r) end
    AutoLootMailItem(1)
    GetInboxHeaderInfo = header
end
addon.ledger:addCost("Unassigned", "Bench Rifle", 1, 42000, "PURCHASE", RIFLE)
world.inbox = { WonMail(RIFLE, "Bench Rifle", 42000) }
TakeWithDaysLeft(29.9999)
bench.Fire("MAIL_FAILED")
TakeWithDaysLeft(29.9990)
bench.Fire("CLOSE_INBOX_ITEM", 1)
bench.Equal("retried after a failed take: not twice", #Purchases("Bench Rifle"), 1)
bench.Equal("matched to its mail", Purchases("Bench Rifle")[1].wonQty, 1)
-- ...and missed when bought: the failed take leaves nothing, the retry records it
world.inbox = { WonMail(RIFLE, "Bench Rifle", 40000) }
TakeWithDaysLeft(29.5)
bench.Fire("MAIL_FAILED")
bench.Equal("missed buy, take failed: not recorded yet", #Purchases("Bench Rifle"), 1)
TakeWithDaysLeft(29.4)
bench.Fire("CLOSE_INBOX_ITEM", 1)
bench.Equal("missed buy, retried: recorded once", #Purchases("Bench Rifle"), 2)
-- A failure after the take was answered (sending mail later) leaves it alone
world.inbox = { WonMail(RIFLE, "Bench Rifle", 41000) }
TakeWithDaysLeft(29.3)
bench.Fire("CLOSE_INBOX_ITEM", 1)
bench.Fire("MAIL_FAILED")
bench.Equal("answered take, later failure: kept", #Purchases("Bench Rifle"), 3)

-- Bags full: only "Inventory is full." on screen, no mail event (user,
-- 2026-11-29: the Blasthorn Bow stayed in the mail). Taken later: once.
local BOW = 990033
bench.AddItem(BOW, "Bench Bow", { sellPrice = 500, stack = 1 })
addon.ledger:addCost("Unassigned", "Bench Bow", 1, 64090, "PURCHASE", BOW)
world.inbox = { WonMail(BOW, "Bench Bow", 64090) }
TakeWithDaysLeft(29.9)
bench.Fire("UI_ERROR_MESSAGE", 3, ERR_OUT_OF_RANGE)
bench.Equal("another error: still counted as taken", Purchases("Bench Bow")[1].wonQty, 1)
bench.Fire("UI_ERROR_MESSAGE", 3, ERR_INV_FULL)
bench.Equal("bags full: not taken", Purchases("Bench Bow")[1].wonQty or 0, 0)
TakeWithDaysLeft(29.8)
bench.Fire("CLOSE_INBOX_ITEM", 1)
bench.Equal("taken later with room: once", #Purchases("Bench Bow"), 1)
bench.Equal("and matched", Purchases("Bench Bow")[1].wonQty, 1)

-- Your sale mail isn't a buy
world.inbox = { { sender = "Auction House", subject = "Auction successful", money = 950,
    invoice = { type = "seller", item = "Bench Orb of the Owl", bid = 1000, count = 1 } } }
TakeInboxItem(1, 1)
bench.Equal("a sale isn't a buy", #Purchases("Bench Orb of the Owl"), 2)

-- Taken again a few seconds later with no answer from the game in between
-- (2026-11-29: one Regal Mantle of Arcane Protection bought, two in the
-- ledger): its days left moved on, it's the same mail
local MANTLE = 990034
bench.AddItem(MANTLE, "Bench Mantle of Arcane Protection", { sellPrice = 500, stack = 1 })
addon.ledger:addCost("Unassigned", "Bench Mantle of Arcane Protection", 1, 3999, "PURCHASE", MANTLE)
world.inbox = { WonMail(MANTLE, "Bench Mantle of Arcane Protection", 3999) }
TakeWithDaysLeft(29.99)
bench.Advance(4)
TakeWithDaysLeft(29.99 - 4 / 86400)
bench.Fire("CLOSE_INBOX_ITEM", 1)
bench.Equal("taken twice, no answer between: once", #Purchases("Bench Mantle of Arcane Protection"), 1)
-- Two bought alike a few seconds apart: two mails, each matched
addon.ledger:addCost("Unassigned", "Bench Mantle of Arcane Protection", 1, 3999, "PURCHASE", MANTLE)
addon.ledger:addCost("Unassigned", "Bench Mantle of Arcane Protection", 1, 3999, "PURCHASE", MANTLE)
world.inbox = { WonMail(MANTLE, "Bench Mantle of Arcane Protection", 3999) }
TakeWithDaysLeft(29.98)
bench.Fire("CLOSE_INBOX_ITEM", 1)
TakeWithDaysLeft(29.98 + 3 / 86400)
bench.Fire("CLOSE_INBOX_ITEM", 1)
local mantles = Purchases("Bench Mantle of Arcane Protection")
bench.Equal("two alike: none added", #mantles, 3)
bench.Equal("two alike: both matched", (mantles[2].wonQty or 0) + (mantles[3].wonQty or 0), 2)

-- The item's name not loaded yet: the link and invoice say "" (2026-11-29:
-- a Hillman's Shoulders mail wrote a second purchase, named ""). Matched
-- by item.
local SHOULDERS = 990035
bench.AddItem(SHOULDERS, "Bench Shoulders", { sellPrice = 50, stack = 1 })
addon.ledger:addCost("Unassigned", "Bench Shoulders", 1, 1000, "PURCHASE", SHOULDERS)
world.inbox = { WonMail(SHOULDERS, "", 1000) }
local realLink = GetInboxItemLink
GetInboxItemLink = function() return "|cff1eff00|Hitem:" .. SHOULDERS .. "::|h[]|h|r" end
TakeWithDaysLeft(29.97)
GetInboxItemLink = realLink
bench.Fire("CLOSE_INBOX_ITEM", 1)
local shoulders = Purchases("Bench Shoulders")
bench.Equal("name not loaded: not recorded again", #shoulders, 1)
bench.Equal("name not loaded: matched", shoulders[1] and shoulders[1].wonQty, 1)
bench.Equal("nothing named \"\"", #Purchases(""), 0)
bench.CloseMail()
bench.Done()
