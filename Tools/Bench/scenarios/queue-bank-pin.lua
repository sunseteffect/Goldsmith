-- Directions pins the bank (user, 2026-12-26: "can directions put a pin on
-- the bank in the city you are in?"): banks are learned as you open them,
-- the bank stop names one ("Bank, Orgrimmar"), and the pin goes to it
-- first, off once you open it.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.ui2.stopDirections, db.banks = nil, nil
local addon = bench.Login("Mysticmead", { db = db })
local here, zone = 85, "Orgrimmar"
C_Map.GetPlayerMapPosition = function() return { x = 0.49, y = 0.83 } end
C_Map.GetBestMapForUnit = function() return here end
GetZoneText = function() return zone end
UnitFactionGroup = function() return "Horde" end
local pins = {}
C_Map.SetUserWaypoint = function(p) table.insert(pins, p) end
C_Map.ClearUserWaypoint = function() table.insert(pins, "cleared") end
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { mapID = m, x = x, y = y } end }
addon.Notify = function() end

-- Nothing in the bank to take: no bank stop
addon.QueueFromBank = function() return { { itemID = 1, name = "Lesser Moonstone", quantity = 3 } } end
local stops = addon:QueueStops({})
bench.Equal("bank stop first", stops[1] and stops[1].kind, "bank")
bench.Check("no bank opened yet: none named", stops[1].bank == nil)

-- Opening the bank learns it
bench.Fire("BANKFRAME_OPENED")
local b = GoldsmithDB.banks and GoldsmithDB.banks[85]
bench.Check("bank learned", b ~= nil and b.x == 0.49 and b.y == 0.83)
bench.Fire("BANKFRAME_CLOSED")
stops = addon:QueueStops({})
bench.Check("bank stop knows the bank", stops[1].bank == b)
bench.Equal("its place", addon:VendorPlace(stops[1].bank), "Bank, Orgrimmar")

-- Another bank used later: the one in the city you're in still wins
here, zone = 1454, "Thunder Bluff"
bench.Fire("BANKFRAME_OPENED")
bench.Fire("BANKFRAME_CLOSED")
GoldsmithDB.banks[1454].seen = time() + 100
here, zone = 85, "Orgrimmar"
bench.Equal("in Orgrimmar: Orgrimmar's", addon:BankFor() and addon:BankFor().zone, "Orgrimmar")
-- Away from both: the one you used last
here = 12
bench.Equal("away: the last one", addon:BankFor() and addon:BankFor().zone, "Thunder Bluff")
-- An Alliance city's bank isn't offered to Horde
GoldsmithDB.banks[84] = { mapID = 84, x = 0.6, y = 0.7, name = "Bank", zone = "Stormwind City", seen = time() + 999 }
bench.Equal("not the other faction's", addon:BankFor() and addon:BankFor().zone, "Thunder Bluff")
here = 85

-- Directions pins the bank first, and opening it takes the pin off
pins = {}
bench.Check("pinned", addon:PinNextVendor())
bench.Equal("on the bank", addon.pinnedVendor, "bank")
bench.Equal("at the bank's spot", pins[1] and pins[1].mapID, 85)
bench.Fire("BANKFRAME_OPENED")
bench.Check("pin off at the bank", addon.pinnedVendor == nil)
-- Directions off: no pin
GoldsmithDB.ui2.stopDirections = false
bench.Check("directions off: no pin", not addon:PinNextVendor())
GoldsmithDB.ui2.stopDirections = nil
bench.Fire("BANKFRAME_CLOSED")
bench.Done()
