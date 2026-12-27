-- Do first goes AH, mailbox, bank, vendor (user, 2026-12-27: "i buy from
-- the AH first because the mailbox is usually by the bank anyways")
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })
addon.QueueFromBank = function() return { { itemID = 1, name = "Bank Item", quantity = 1 } } end
addon.InMailCount = function(_, id) return id == 4 and 1 or 0 end
addon.VendorFor = function() return nil end
local q = { mine = true, pool = { [4] = 1 }, buyVendor = { { itemID = 2, name = "Flux", quantity = 2 } },
    buyAH = { { itemID = 3, name = "Coal", quantity = 8 }, { itemID = 5, name = "Ore", quantity = 1, neutral = true } } }
local kinds = {}
for _, stop in ipairs(addon:QueueStops(q)) do table.insert(kinds, stop.kind) end
bench.Equal("order", table.concat(kinds, " "), "ah neutral mail bank vendor")
bench.Done()
