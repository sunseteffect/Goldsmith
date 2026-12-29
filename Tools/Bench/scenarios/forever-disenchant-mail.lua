-- Greens in the mail, counted right by the Disenchant panel (user, 2026-12-29:
-- 21, then 41 after a /reload, with 45 on their way or there)
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
db.disenchant, db.dealBuys, db.kept, db.lab = nil, nil, nil, nil
IsPlayerSpell = function(id) return id == 13262 end
local addon = bench.Login("Mysticmead", { db = db, bags = {} })
addon:DisenchantDB()
local me = addon:CharKey()
GoldsmithDB.characters[me].professions = GoldsmithDB.characters[me].professions or {}
GoldsmithDB.characters[me].professions.Enchanting = { skill = 1 }
local GAUNTLET, CLOAK = 990501, 990502
bench.AddItem(GAUNTLET, "Bench Gauntlet", { quality = 2, level = 28, classID = 4, sellPrice = 10, stack = 1 })
bench.AddItem(CLOAK, "Bench Cloak", { quality = 2, level = 28, classID = 4, sellPrice = 10, stack = 1 })
local prices = { [11083] = 433, [11082] = 1300, [11084] = 3200, [279985] = 60000 }
addon.GetRegionPrices = function(_, id) return prices[id] and { sold = prices[id] } end
addon.GetMarketPrice = function(_, id) return prices[id] end
addon.GetAHPrice = addon.GetMarketPrice
addon.GetSaleRate = function() return 0.8 end
for _, id in ipairs({ GAUNTLET, CLOAK }) do addon:SeenItem(id) end
local function InMail() return addon:DisenchantPile().inMail end
local function Letter(id, n) local items = {} for i = 1, n do items[i] = { id, 1 } end return { sender = "Lumi", subject = "greens", items = items } end

-- One sent last night, four more this morning, before the first was seen
addon:DisenchantMailed(me, { { GAUNTLET, 1 } })
addon:DisenchantMailed(me, { { GAUNTLET, 4 }, { CLOAK, 3 } })
bench.Equal("on their way", InMail(), 8)
bench.world.inbox = { Letter(GAUNTLET, 1) }
bench.OpenMail() bench.Advance(2)
bench.Equal("one arrived, seven still coming", InMail(), 8)
bench.Fire("MAIL_INBOX_UPDATE") bench.Advance(2)
bench.Equal("read again: the same", InMail(), 8)
bench.CloseMail()
-- One bought since, not known to be on its way: the open panel shows it as
-- the mailbox is read, not once it closes (user, 2026-12-29)
bench.world.inbox = { Letter(GAUNTLET, 1), Letter(GAUNTLET, 4), Letter(CLOAK, 4) }
addon:OpenDisenchant()
bench.Has("panel: as last seen", table.concat(bench.Screen(), "\n"), "8 in your mail", true)
bench.Has("panel: some to take out, so not nothing left", table.concat(bench.Screen(), "\n"), "None in your bags yet", true)
bench.OpenMail() bench.Advance(2)
bench.Has("panel: with the mailbox still open", table.concat(bench.Screen(), "\n"), "9 in your mail", true)
bench.Equal("all there, none twice", InMail(), 9)
bench.Equal("nothing on its way", next(GoldsmithDB.disenchant.held[me].sent), nil)
bench.CloseMail()

-- Opening the mailbox before its contents came in
addon:DisenchantMailed(me, { { GAUNTLET, 2 } })
local full = bench.world.inbox
bench.world.inbox = {}
MailFrame:Show()
bench.Fire("MAIL_SHOW") bench.Advance(2)
bench.Equal("not in yet: as last seen", InMail(), 11)
bench.world.inbox = full
bench.Fire("MAIL_INBOX_UPDATE") bench.Advance(2)
bench.Equal("then in: the two still on their way", InMail(), 11)
-- Taken out
bench.world.inbox = {}
bench.Fire("MAIL_INBOX_UPDATE") bench.Advance(2)
bench.Equal("emptied: only the two", InMail(), 2)
bench.CloseMail()

-- The bank: its last green taken out
local numSlots, slotInfo = C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo
local inBank = { [1] = CLOAK }
local BANK = Enum and Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1 or -1
C_Container.GetContainerNumSlots = function(bag) if bag == BANK then return 4 end return numSlots(bag) end
C_Container.GetContainerItemInfo = function(bag, slot)
    if bag ~= BANK then return slotInfo(bag, slot) end
    return inBank[slot] and { itemID = inBank[slot], quality = 2, stackCount = 1 } or nil
end
local function InBank() return addon:DisenchantPile().inBank end
bench.Fire("BANKFRAME_OPENED") bench.Advance(1.5)
bench.Equal("one in the bank", InBank(), 1)
inBank = {}
bench.Fire("BAG_UPDATE_DELAYED") bench.Advance(1.5)
bench.Equal("taken out: none", InBank(), 0)
inBank = { [1] = CLOAK }
bench.Fire("BAG_UPDATE_DELAYED") bench.Advance(1.5)
bench.Fire("BANKFRAME_CLOSED")
inBank = {}
bench.Fire("BANKFRAME_OPENED") bench.Advance(1.5)
bench.Equal("opened, may not be loaded: as last seen", InBank(), 1)
bench.Advance(4)
bench.Equal("still empty: it is", InBank(), 0)
bench.Fire("BANKFRAME_CLOSED")
C_Container.GetContainerNumSlots, C_Container.GetContainerItemInfo = numSlots, slotInfo

-- The game forgets items between sessions
local info, cached = C_Item.GetItemInfo, C_Item.IsItemDataCachedByID
C_Item.IsItemDataCachedByID = function() return false end
C_Item.GetItemInfo = function(id) if id ~= GAUNTLET and id ~= CLOAK then return info(id) end end
bench.Equal("not loaded: still counted", InMail(), 2)
addon:DisenchantMailed(me, { { CLOAK, 1 } })
bench.Equal("and mailed ones noted", InMail(), 3)
C_Item.GetItemInfo, C_Item.IsItemDataCachedByID = info, cached
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
