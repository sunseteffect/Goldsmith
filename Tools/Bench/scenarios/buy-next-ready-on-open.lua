-- Buy next waits until the AH is ready (user, 2026-12-26: "it can be
-- clicked too early like before the AH is ready ... sometimes it doesn't
-- work the first time"). Right after the AH opens, and while the auto scan
-- is about to start, the button is greyed and a click (or the key) sends
-- nothing. A price that never comes gives the button back after 4 s, not 10.
local bench = dofile(BENCH_DIR .. "bench.lua")
local AZEROOT = 236774
local db = bench.LoadSaved()
db.settings.buyOver = 0
db.settings.autoScan = false
db.queues = {}
db.queues["Mysticmead-Sargeras"] = { { recipeID = 1226197, quantity = 8, made = 0, added = os.time() } }
local myst = db.characters["Mysticmead-Sargeras"]
db.inMail["Mysticmead-Sargeras"] = {}
myst.stock[AZEROOT], myst.stock[AZEROOT + 1] = nil, nil
for _, c in pairs(db.characters) do
    for _, held in ipairs({ c.stock or {}, c.stockBank or {} }) do held[AZEROOT], held[AZEROOT + 1] = nil, nil end
end
if db.warbandStock then db.warbandStock[AZEROOT], db.warbandStock[AZEROOT + 1] = nil, nil end
local addon = bench.Login("Mysticmead", { db = db })
bench.SetBags({ [AZEROOT] = 0, [AZEROOT + 1] = 0, [242644] = 20 })
bench.PinPrices(addon, { [242301] = bench.Gold(40) })

local function Asked()
    return table.concat(bench.Calls(), "\n"):find("StartCommoditiesPurchase(236774", 1, true) ~= nil
end
-- The AH opens, without the bench's usual wait
local function Open()
    bench.world.auctionHouseOpen = true
    AuctionHouseFrame:Show()
    bench.Fire("AUCTION_HOUSE_SHOW")
    bench.Advance(0.5)
end

-- No scan due: a moment's wait, then ready
Open()
bench.Has("just opened: waits", bench.Screen(), "Waiting for the AH...", true)
addon:BuyNext()
bench.Check("an early key press asks nothing", not Asked())
bench.Advance(1.5)
bench.Has("then ready", bench.Screen(), "Buy 8 Azeroot", true)

-- A price that never comes: the button is back in 4 s with a chat line
bench.Click("Buy 8 Azeroot", nil, 0)
bench.Check("asks the price", Asked())
bench.Has("waiting for it", bench.Screen(), "Getting the price...", true)
bench.Advance(4.5)
bench.Has("no answer: says so", bench.Chat(), "didn't send a price", true)
bench.Has("button back", bench.Screen(), "Buy 8 Azeroot", true)
bench.CloseAH()

-- A scan due on opening: waits for it, not a click before it starts
GoldsmithDB.settings.autoScan = true
GoldsmithDB.ownScan = GoldsmithDB.ownScan or {}
GoldsmithDB.ownScan.time = time() - 2 * 3600
if GoldsmithDB.neutralScan then GoldsmithDB.neutralScan.time = time() - 2 * 3600 end
Open()
bench.Advance(1.5)
bench.Has("scan coming: still waits", bench.Screen(), "Waiting for the AH...", true)
bench.Advance(1.5)
bench.Check("the scan started", addon:IsScanning())
bench.Has("then waits for the scan", bench.Screen(), "Waiting for the scan", true)
bench.CloseAH()
bench.Done()
