-- Bought here for another character's queue, then moved by the warband bank,
-- used up or sold instead of mailed: no longer "not mailed yet", and not
-- counted as there (JestersMox, CurseForge, 2026-12-28)
local bench = dofile(BENCH_DIR .. "bench.lua")
local TEA = 1226197
local BUYER, CRAFTER = "Mysticmead-Sargeras", "Maddoxynn-Sargeras"
local function Saved(entry)
    local db = bench.LoadSaved()
    db.queues = { [CRAFTER] = { { recipeID = TEA, quantity = 2, made = 0, added = os.time() } } }
    local herb = db.recipes[TEA].reagents[1].itemIDs[1]
    db.warbandStock[herb], db.inMail = nil, {}
    for _, c in pairs(db.characters) do c.stock[herb] = nil if c.stockBank then c.stockBank[herb] = nil end end
    db.boughtFor = { [CRAFTER] = { [herb] = entry } }
    return db, herb
end
local db, HERB = Saved({ quantity = 20, holder = BUYER, time = 0 })

-- On the buyer
local addon = bench.Login("Mysticmead", { db = db })
local function Entry() return GoldsmithDB.boughtFor[CRAFTER] and GoldsmithDB.boughtFor[CRAFTER][HERB] end
local function Bags(n, warband)
    bench.world.warband[HERB] = warband or bench.world.warband[HERB]
    bench.SetBags({ [HERB] = n })
    bench.Advance(10)
end
local function Set(n, extra)
    GoldsmithDB.boughtFor[CRAFTER] = { [HERB] = { quantity = n, holder = BUYER, time = time() } }
    for k, v in pairs(extra or {}) do Entry()[k] = v end
end
local function Away() return (addon:OnTheWayFor(CRAFTER, HERB)) end
Set(20)
GoldsmithDB.inMail[BUYER] = { [HERB] = { quantity = 20, last = 0, time = time() } }
Bags(0)
bench.Equal("in the buyer's mailbox: all set aside", Away(), 20)
Bags(20)
bench.Equal("taken from the mail: still to send", Away(), 20)
bench.Check("known to have arrived", Entry().arrived ~= nil)
Bags(12, 8)
bench.Equal("8 to the warband bank: 12 left to send", Away(), 12)
Bags(0, 20)
bench.Equal("the rest too: none", Away(), 0)
bench.Check("and forgotten", Entry() == nil)

-- With plenty of your own as well
Bags(70, 0)
Set(20, { arrived = time() })
Bags(70)
Bags(50, 20)
bench.Equal("moved while holding 50 more: none", Away(), 0)

-- The bags drop first, the warband bank a moment later
Bags(20, 0)
Set(20, { arrived = time() })
Bags(20)
bench.SetBags({ [HERB] = 50 }) Bags(50)
bench.SetBags({ [HERB] = 30 })
bench.Fire("BAG_UPDATE_DELAYED")
bench.world.warband[HERB] = 20
bench.Fire("BAG_UPDATE_DELAYED")
bench.Equal("updated apart: none", Away(), 0)

-- Used up on the buyer
Bags(20, 0)
Set(20, { arrived = time() })
Bags(5)
bench.Equal("15 used here: 5 to send", Away(), 5)
Bags(0)
bench.Equal("all used: none", Away(), 0)

-- The panel offers the bank too, on retail
Bags(20, 0)
Set(20, { arrived = time() })
addon:DataChanged()
bench.OpenMail()
bench.Has("panel: or the warband bank", bench.Screen(), "Or put them in the warband bank.", true)
addon:SetUsesBank(CRAFTER, false)
bench.CloseMail() bench.OpenMail()
bench.HasNot("not when their plans leave the bank out", bench.Screen(), "warband bank.", true)
addon:SetUsesBank(CRAFTER, true)
addon.isForever = true
bench.CloseMail() bench.OpenMail()
bench.Has("Forever: still the mail", bench.Screen(), "Fill in a mail to Maddoxynn", true)
bench.HasNot("Forever: no warband bank", bench.Screen(), "warband bank.", true)
addon.isForever = false
bench.CloseMail()

-- What the crafter is told
local function Told()
    GoldsmithDB.boughtFor = { [BUYER] = { [HERB] = { quantity = 20, holder = "Other-Sargeras", time = time() } } }
    GoldsmithDB.queues[BUYER] = { { recipeID = TEA, quantity = 2, made = 0, added = time() } }
    local st = { notes = {}, blockers = {} }
    addon.CheckMaterials(st, { [HERB] = 500 }, 2)
    return st.blockers[1] or ""
end
bench.Has("retail: still on them", Told(), "(20 still on ", true)
addon.isForever = true
bench.Has("Forever: not mailed yet", Told(), "not mailed yet", true)
addon.isForever = false

-- On another character: what the buyer had when last counted
local c = GoldsmithDB.characters[BUYER]
GoldsmithDB.boughtFor[CRAFTER] = { [HERB] = { quantity = 20, holder = "Other-Sargeras", time = time() - 86400 } }
GoldsmithDB.characters["Other-Sargeras"] = { name = "Other", stock = {}, tierData = {}, professions = {}, recipeStats = {}, stockTime = time() }
bench.Equal("the buyer has none left: none", Away(), 0)
GoldsmithDB.characters["Other-Sargeras"].stock[HERB] = 20
bench.Equal("the buyer still has them: all", Away(), 20)
GoldsmithDB.characters["Other-Sargeras"].stock[HERB] = nil
GoldsmithDB.characters["Other-Sargeras"].stockTime = time() - 2 * 86400
bench.Equal("not counted since: kept, not bought twice", Away(), 20)
GoldsmithDB.characters["Other-Sargeras"].stockTime = time()
GoldsmithDB.boughtFor[CRAFTER][HERB].time = time() - 5 * 86400
bench.Equal("maybe still in their mail after days: kept", Away(), 20)
bench.Done()
