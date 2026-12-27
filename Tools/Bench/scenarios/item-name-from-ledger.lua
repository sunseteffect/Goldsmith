-- An item the game hasn't loaded gets the name you bought it under, or
-- the one your AH scan saw: disenchanted greens read "item 9285" in
-- History (user, 2026-12-26: "the disenchant item names aren't loading")
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local BOUGHT, SCANNED, NOTHING = 990301, 990302, 990303
-- No game data for any of them
bench.Equal("not loaded: no name from the game", C_Item.GetItemNameByID(BOUGHT), nil)
addon.ledger:addCost("Unassigned", "Field Plate Vambraces of the Owl", 1, 3600, "PURCHASE", BOUGHT)
bench.Equal("bought: its name", addon:KnownItemName(BOUGHT), "Field Plate Vambraces of the Owl")
GoldsmithDB.ownScan = GoldsmithDB.ownScan or {}
GoldsmithDB.ownScan.names = GoldsmithDB.ownScan.names or {}
GoldsmithDB.ownScan.names[SCANNED] = "Bandit Bracers of Arcane Protection"
bench.Equal("seen in a scan: its name", addon:KnownItemName(SCANNED), "Bandit Bracers of Arcane Protection")
bench.Equal("neither: the ID", addon:KnownItemName(NOTHING), "item " .. NOTHING)
-- A newer purchase after the first look still counts
addon.ledger:addCost("Unassigned", "Guardian Gloves", 1, 900, "PURCHASE", NOTHING)
bench.Equal("bought later: its name", addon:KnownItemName(NOTHING), "Guardian Gloves")
bench.Done()
