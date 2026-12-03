-- A big stack bought at once: its stacks taken one at a time. In game
-- it's one mail holding every stack (250 Rough Stone: one mail, 13
-- stacks; user, 2026-12-02), taken by Open all a stack at a time; here as
-- one mail per stack, each invoiced for the whole buy, the harder case. Taking them a few seconds apart moved the
-- mail key along, so each later one looked new and wrote the buy again:
-- one 280 Mithril Ore buy showed four times in History (user, 2026-12-01:
-- "the history shows i spent way more than 44g"). One buy, one purchase.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local world = bench.world
local ORE, FEATHER = 990040, 990041
bench.AddItem(ORE, "Bench Ore", { sellPrice = 5, stack = 20 })
bench.AddItem(FEATHER, "Bench Feather", { sellPrice = 5, stack = 10 })

local function Purchases(itemID)
    local list = {}
    for _, e in ipairs(addon.ledger:getAll()) do
        if e.type == "COST" and e.kind == "PURCHASE" and e.itemID == itemID then list[#list + 1] = e end
    end
    return list
end
-- One mail per stack, every one invoiced for the whole buy; taken 3 s apart
local function TakeAll(itemID, name, total, bid, stack, blankName)
    for left = total, 1, -stack do
        world.inbox = { { sender = "Auction House", subject = "Auction won: " .. name,
            items = { { itemID, math.min(stack, left) } },
            invoice = { type = "buyer", item = blankName and "" or name, bid = bid, count = total } } }
        AutoLootMailItem(1)
        bench.Fire("CLOSE_INBOX_ITEM", 1)
        bench.Advance(3)
    end
end

bench.OpenMail()
bench.Chat()

-- Recorded when bought, then 14 mails
addon.ledger:addCost("Mining", "Bench Ore", 280, 289155, "PURCHASE", ORE)
TakeAll(ORE, "Bench Ore", 280, 289155, 20)
bench.Equal("280 in 14 mails: one purchase", #Purchases(ORE), 1)
bench.Equal("matched in full", Purchases(ORE)[1].wonQty, 280)

-- The name not loaded yet on the later mails: still one
addon.ledger:addCost("Mining", "Bench Ore", 64, 64896, "PURCHASE", ORE)
TakeAll(ORE, "Bench Ore", 64, 64896, 20, true)
bench.Equal("names not loaded: still one more", #Purchases(ORE), 2)

-- Missed when bought: recorded once from its mails
TakeAll(FEATHER, "Bench Feather", 40, 65640, 10)
local feathers = Purchases(FEATHER)
bench.Equal("missed buy in 4 mails: recorded once", #feathers, 1)
bench.Equal("for the whole buy", feathers[1] and feathers[1].totalCopper, 65640)
bench.Check("marked as from its mail", feathers[1] and feathers[1].fromMail == true)

-- Two real buys alike, both recorded: each matched by its own mails
addon.ledger:addCost("Unassigned", "Bench Feather", 40, 65640, "PURCHASE", FEATHER)
addon.ledger:addCost("Unassigned", "Bench Feather", 40, 65640, "PURCHASE", FEATHER)
TakeAll(FEATHER, "Bench Feather", 40, 65640, 10)
TakeAll(FEATHER, "Bench Feather", 40, 65640, 10)
bench.Equal("two real buys alike: both stay, no more", #Purchases(FEATHER), 3)
bench.Done()
