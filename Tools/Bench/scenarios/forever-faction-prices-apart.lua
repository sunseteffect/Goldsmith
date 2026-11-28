-- Forever: Horde and Alliance each have their own AH. Goldsmith kept one
-- set of AH prices for the account, so an Alliance character's scan would
-- have replaced your Horde prices (user, 2026-11-27). Each faction's AH
-- data is kept apart; logging in puts that character's faction's in place.
-- Booty Bay's (neutralScan) is the same for both.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
db.pricesFaction, db.factionPrices = nil, nil
local addon = bench.Login("Mysticmead", { db = db })

local faction = "Horde"
UnitFactionGroup = function(u) if u == "player" then return faction end end

local ITEM = 300001
bench.Equal("first login: data is this faction's", GoldsmithDB.pricesFaction, "Horde")

local horde = { time = time(), items = 6800, group = addon:RealmGroup(), method = "full",
    prices = { [ITEM] = { 10000, 10000, 50 } } }
local neutral = { time = time(), items = 120, neutral = true, prices = { [ITEM] = { 25000, 25000, 5 } } }
GoldsmithDB.ownScan = horde
GoldsmithDB.neutralScan = neutral
GoldsmithDB.priceHistory[ITEM] = { ["2026-11-27"] = 10000 }
GoldsmithDB.searchPrices[ITEM] = { time = time(), price = 9500, quantity = 9 }
GoldsmithDB.dataHistoryDay = "2026-11-27"
bench.Equal("Horde price in use", addon:GetScanPrice(ITEM), 10000)

-- An Alliance character logs in: none of the Horde AH's data
faction = "Alliance"
bench.Check("swapped", addon:SwapFactionPrices())
bench.Equal("now Alliance", GoldsmithDB.pricesFaction, "Alliance")
bench.Check("no Horde scan", GoldsmithDB.ownScan == nil)
bench.Check("no Horde scan price", addon:GetScanPrice(ITEM) == nil)
bench.Check("no Horde history", GoldsmithDB.priceHistory == nil)
bench.Check("no Horde search", GoldsmithDB.searchPrices == nil)
bench.Check("today's history still to record", GoldsmithDB.dataHistoryDay == nil)
bench.Check("Horde's kept", GoldsmithDB.factionPrices.Horde.ownScan == horde)
bench.Check("Booty Bay the same", GoldsmithDB.neutralScan == neutral)

-- It scans its own AH
local alliance = { time = time(), items = 5100, group = addon:RealmGroup(), method = "full",
    prices = { [ITEM] = { 14000, 14000, 30 } } }
GoldsmithDB.ownScan = alliance
GoldsmithDB.priceHistory = { [ITEM] = { ["2026-11-27"] = 14000 } }
bench.Equal("Alliance price in use", addon:GetScanPrice(ITEM), 14000)
bench.Check("a second Alliance login changes nothing", addon:SwapFactionPrices() and GoldsmithDB.ownScan == alliance)

-- Back on the Horde character: its own, untouched
faction = "Horde"
addon:SwapFactionPrices()
bench.Check("Horde scan back", GoldsmithDB.ownScan == horde)
bench.Equal("Horde price back", addon:GetScanPrice(ITEM), 10000)
bench.Equal("Horde history back", GoldsmithDB.priceHistory[ITEM]["2026-11-27"], 10000)
bench.Equal("Horde search back", GoldsmithDB.searchPrices[ITEM].price, 9500)
bench.Check("Alliance's kept", GoldsmithDB.factionPrices.Alliance.ownScan == alliance)
bench.Check("Horde's not kept twice", GoldsmithDB.factionPrices.Horde == nil)
bench.Check("Booty Bay still the same", GoldsmithDB.neutralScan == neutral)
bench.Has("report line", { addon:BuildBugReport() }, "AH prices for: Horde; kept apart: Alliance", true)

-- The faction not known yet: nothing moves
faction = nil
bench.Check("unknown faction waits", addon:SwapFactionPrices() == false and GoldsmithDB.ownScan == horde)

-- Retail: one AH for both factions, nothing swapped
addon.isForever = false
faction = "Alliance"
bench.Check("retail: no swap", addon:SwapFactionPrices() and GoldsmithDB.ownScan == horde)
addon.isForever = true
bench.Done()
