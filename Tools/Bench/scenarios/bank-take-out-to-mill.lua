-- Retail: herbs to mill have to be in your bags. In the bank or warband
-- bank, the queue says to take them out first and the bank panel does it
-- (user, 2026-12-30: the button only said "In the bank").
local bench = dofile(BENCH_DIR .. "bench.lua")
local CRAFTER = "Maddoxynn-Sargeras"
local MISSIVE = 1230042
local HERBS = { 236770, 236776, 236761, 236778 }
local db = bench.LoadSaved()
db.queues = { [CRAFTER] = { { recipeID = MISSIVE, quantity = 3, made = 0, tier = 2, concentrate = true, added = os.time() } } }
db.boughtFor, db.inMail = {}, {}
local addon = bench.Login("Maddoxynn", { db = db })
local world = bench.world
for _, id in ipairs(HERBS) do world.warband[id], GoldsmithDB.warbandStock[id] = 200, 200 end
local change = {}
for _, id in ipairs(HERBS) do change[id] = 0 end
change[HERBS[1]] = 24
-- No ink or pigment left from your own crafting: nothing to mill then
for _, id in ipairs({ 245801, 245805, 245807, 245865, 245803, 245867 }) do
    change[id], world.bank[id], world.warband[id] = 0, nil, nil
end
bench.SetBags(change)
addon:DataChanged()
local function List()
    local out, n = {}, 0
    for _, it in ipairs(addon:QueueFromBank(addon:BuildQueue(addon.charKey))) do out[it.itemID] = it.quantity n = n + 1 end
    return out, n
end
local list, n = List()
bench.Check("the plan mills (what this tests)", n > 0, n)
for id in pairs(list) do
    local herb = false
    for _, h in ipairs(HERBS) do herb = herb or h == id end
    bench.Check("only herbs, not what's crafted with: " .. id, herb)
end
local stops = {}
for _, s in ipairs(addon:QueueStops(addon:BuildQueue(addon.charKey))) do table.insert(stops, s.label) end
bench.Has("a stop before crafting", stops, "Take from the bank", true)
world.bankOpen = true
bench.Fire("BANKFRAME_OPENED")
bench.Advance(1)
bench.Has("the panel says what for", bench.Screen(), "To mill or prospect here:", true)
bench.HasNot("nothing to put in", bench.Screen(), "Put in the warband bank", true)
local before = {}
for id in pairs(list) do before[id] = world.bags[id] or 0 end
bench.Click("Take all", nil, 8)
for id, want in pairs(list) do bench.Equal("in the bags: " .. id, (world.bags[id] or 0) - before[id], want) end
bench.Has("done", bench.Screen(), "All in your bags.", true)
bench.HasNot("no button left", bench.Screen(), "Take all", true)
bench.Equal("nothing left to take", select(2, List()), 0)
bench.HasNot("not offered back", bench.Screen(), "Put in the warband bank", true)
bench.Done()
