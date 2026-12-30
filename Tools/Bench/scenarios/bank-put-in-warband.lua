-- Retail, at the bank: what your other characters' queues need goes from
-- your bags into the warband bank with one click (user, 2026-12-30: "i
-- don't want to have to look through my bag")
local bench = dofile(BENCH_DIR .. "bench.lua")
local TEA = 1226197
local BUYER, CRAFTER = "Mysticmead-Sargeras", "Maddoxynn-Sargeras"
local db = bench.LoadSaved()
db.queues = { [CRAFTER] = { { recipeID = TEA, quantity = 2, made = 0, added = os.time() } } }
local herb = db.recipes[TEA].reagents[1].itemIDs[1]
db.warbandStock[herb], db.inMail = nil, {}
for _, c in pairs(db.characters) do c.stock[herb] = nil if c.stockBank then c.stockBank[herb] = nil end end
db.boughtFor = { [CRAFTER] = { [herb] = { quantity = 20, holder = BUYER, time = os.time() } } }
db.inMail[BUYER] = { [herb] = { quantity = 20, last = 0, time = os.time() } }
local addon = bench.Login("Mysticmead", { db = db })
local world = bench.world
-- Only this herb in the bags: other queue materials would be listed too
for id in pairs(world.bags) do world.bags[id] = nil end
world.warband[herb] = nil
local function Open()
    world.bankOpen = true
    bench.Fire("BANKFRAME_OPENED")
    bench.Advance(1)
end
local function Close()
    world.bankOpen = false
    bench.Fire("BANKFRAME_CLOSED")
    bench.Advance(1)
end
bench.SetBags({ [herb] = 0 })
Open()
bench.HasNot("still in the mail: no panel", bench.Screen(), "GOLDSMITH: BANK", true)
Close()
-- 50 in the bags, 20 of them for the crafter
GoldsmithDB.inMail[BUYER] = nil
bench.SetBags({ [herb] = 50 })
bench.Advance(10)
Open()
local screen = bench.Screen()
bench.Has("panel", screen, "GOLDSMITH: BANK", true)
bench.Has("for whom", screen, "For your other characters' queues:", true)
bench.HasNot("nothing about disenchanting", screen, "disenchant", true)
bench.Calls()
bench.Click("Put in the warband bank", nil, 0.1)
bench.Has("says it's working", bench.Screen(), "Putting in...", true)
bench.Advance(10)
bench.Equal("20 in the warband bank", world.warband[herb], 20)
bench.Equal("30 kept", world.bags[herb], 30)
bench.Has("split off", bench.Calls(), "SplitContainerItem(0", true)
bench.Has("done", bench.Screen(), "All in the warband bank.", true)
bench.HasNot("no button left", bench.Screen(), "Put in the warband bank", true)
bench.Check("no longer set aside", not (GoldsmithDB.boughtFor[CRAFTER] and GoldsmithDB.boughtFor[CRAFTER][herb]))
Close()
bench.HasNot("closes with the bank", bench.Screen(), "GOLDSMITH: BANK", true)
Open()
bench.HasNot("nothing left: no panel next time", bench.Screen(), "GOLDSMITH: BANK", true)
Close()
-- No room, no warband bank here, soulbound, plans without the bank
local function Again()
    GoldsmithDB.boughtFor = { [CRAFTER] = { [herb] = { quantity = 20, holder = BUYER, time = time(), arrived = time() } } }
    world.warband[herb] = nil
    bench.SetBags({ [herb] = 20 })
    bench.Advance(10)
    Open()
end
world.warbandFull = true
Again()
bench.Click("Put in the warband bank", nil, 5)
bench.Equal("full: all still in the bags", world.bags[herb], 20)
bench.Has("full: still listed", bench.Screen(), "Put in the warband bank", true)
world.warbandFull = false
Close()
world.noWarband = true
Again()
bench.HasNot("no warband bank here: no panel", bench.Screen(), "GOLDSMITH: BANK", true)
world.noWarband = false
Close()
world.bound[herb] = true
Again()
bench.HasNot("soulbound: no panel", bench.Screen(), "GOLDSMITH: BANK", true)
world.bound[herb] = nil
Close()
addon:SetUsesBank(CRAFTER, false)
Again()
bench.HasNot("their plans leave the bank out: no panel", bench.Screen(), "GOLDSMITH: BANK", true)
Close()
addon:SetUsesBank(CRAFTER, true)
-- Yours already, not bought for them: only what their queue needs, once
GoldsmithDB.boughtFor = {}
bench.SetBags({ [herb] = 0 })
local buy = addon:BuildQueue(CRAFTER).buyAH[1]
herb = buy.itemID
local need = buy.quantity
world.warband[herb] = nil
bench.SetBags({ [herb] = 500 })
bench.Advance(10)
addon:DataChanged()
Open()
bench.Click("Put in the warband bank", nil, 4)
local put = world.warband[herb] or 0
bench.Equal("your own: just what they need", put, need)
bench.HasNot("not asked for again right after", bench.Screen(), "Put in the warband bank", true)
bench.Advance(10)
bench.HasNot("nor later", bench.Screen(), "Put in the warband bank", true)
bench.Done()
