-- Greens in a character's bank who can't disenchant: the bank panel takes
-- them out, the mailbox panel mails them to who does (user, 2026-12-29)
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
db.disenchant, db.dealBuys, db.kept, db.lab, db.boughtFor, db.queues, db.inMail = nil, nil, nil, nil, nil, {}, {}
IsPlayerSpell = function() return false end
C_SpellBook = nil
local addon = bench.Login("Mysticmead", { db = db, bags = {} })
addon:DisenchantDB()
local me = addon:CharKey()
for _, c in pairs(GoldsmithDB.characters) do if c.professions then c.professions.Enchanting = nil end end
local ALT = "Maddoxynn-Sargeras"
bench.Check("the alt is known (what this tests)", GoldsmithDB.characters[ALT] ~= nil)
GoldsmithDB.characters[ALT].professions = { Enchanting = { skill = 300 } }
addon.SameSide = function() return true end
local CLOAK, BOOTS, BOUND = 990601, 990602, 990603
for id, name in pairs({ [CLOAK] = "Bench Cloak", [BOOTS] = "Bench Boots", [BOUND] = "Bench Bound" }) do
    bench.AddItem(id, name, { quality = 2, level = 28, classID = 4, sellPrice = 10, stack = 1 })
end
local prices = { [11083] = 433, [11082] = 1300, [11084] = 3200 }
addon.GetRegionPrices = function(_, id) return prices[id] and { sold = prices[id] } end
addon.GetMarketPrice = function(_, id) return prices[id] end
addon.GetAHPrice = addon.GetMarketPrice
addon.GetSaleRate = function() return 0.8 end
for _, id in ipairs({ CLOAK, BOOTS, BOUND }) do addon:SeenItem(id) end

local numSlots, slotInfo = C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo
local inBank = { { CLOAK }, { BOOTS }, { BOUND, true }, { CLOAK, true } }
local BANK = Enum and Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1 or -1
C_Container.GetContainerNumSlots = function(bag) if bag == BANK then return 4 end return numSlots(bag) end
C_Container.GetContainerItemInfo = function(bag, slot)
    if bag ~= BANK then
        local info = slotInfo(bag, slot)
        if info then info.quality = select(3, C_Item.GetItemInfo(info.itemID)) or info.quality end
        return info
    end
    local s = inBank[slot]
    return s and { itemID = s[1], isBound = s[2], quality = 2, stackCount = 1 } or nil
end

bench.world.bankOpen = true
bench.Fire("BANKFRAME_OPENED") bench.Advance(1)
local screen = table.concat(bench.Screen(), "\n")
bench.Has("bank panel: what for", screen, "To disenchant:", true)
bench.Has("the cloak", screen, "1 Bench Cloak", true)
bench.Has("the boots", screen, "1 Bench Boots", true)
bench.HasNot("not the soulbound one", screen, "Bench Bound", true)
bench.HasNot("no queue button", screen, "Take all", true)
bench.Calls()
bench.Click("Take 2 to disenchant", nil, 3)
local calls = table.concat(bench.Calls(), "\n")
bench.Has("takes the cloak", calls, "PickupContainerItem(" .. BANK .. ", 1", true)
bench.Has("and the boots", calls, "PickupContainerItem(" .. BANK .. ", 2", true)
bench.HasNot("not the soulbound cloak", calls, "PickupContainerItem(" .. BANK .. ", 4", true)
inBank = {}
bench.world.splits, bench.world.cursor = {}, nil -- the bench's own moves, from its own bank
bench.SetBags({ [CLOAK] = 1, [BOOTS] = 1 })
bench.Has("then: all taken", table.concat(bench.Screen(), "\n"), "All in your bags", true)
bench.Fire("BANKFRAME_CLOSED")

bench.OpenMail()
bench.Has("mailbox panel: how many", table.concat(bench.Screen(), "\n"), "Maddoxynn: 2 to disenchant", true)
bench.Click("Fill in a mail to Maddoxynn")
bench.Equal("its subject", SendMailSubjectEditBox:GetText(), "Goldsmith: to disenchant")
screen = table.concat(bench.Screen(), "\n")
bench.Has("what's in the mail, by name", screen, "Bench Cloak", true)
bench.Click("Send to Maddoxynn", nil, 2)
bench.Equal("one mail", #bench.world.sentMail, 1)
local sent = GoldsmithDB.disenchant.held[ALT] and GoldsmithDB.disenchant.held[ALT].sent or {}
bench.Equal("the cloak in their mail", sent[CLOAK] and sent[CLOAK].n, 1)
bench.Equal("the boots too", sent[BOOTS] and sent[BOOTS].n, 1)
bench.CloseMail()

-- More than one mail holds: 12 now, no complaint about the rest
bench.SetBags({ [CLOAK] = 15, [BOOTS] = 0 })
local said, notify = {}, addon.Notify
addon.Notify = function(self, kind, text, ...) table.insert(said, text) return notify(self, kind, text, ...) end
bench.OpenMail()
bench.Click("Fill in a mail to Maddoxynn")
local n = 0
for i = 1, 12 do if GetSendMailItem(i) then n = n + 1 end end
bench.Equal("a full mail", n, 12)
bench.HasNot("the other three: not said as missing", table.concat(said, "\n") .. " ", "Not put in the mail", true)
bench.CloseMail()
addon.Notify = notify

-- Kept for yourself: not mailed. On the one who disenchants: nothing to mail.
bench.SetBags({ [CLOAK] = 1, [BOOTS] = 0 })
local kept = addon.IsKept
addon.IsKept = function() return true end
bench.Equal("kept: no mail", addon:DisenchantToMail(), nil)
addon.IsKept = kept
bench.Equal("else to the alt", addon:DisenchantToMail(), ALT)
IsPlayerSpell = function(id) return id == 13262 end
bench.Equal("disenchants itself: no mail", addon:DisenchantToMail(), nil)
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
