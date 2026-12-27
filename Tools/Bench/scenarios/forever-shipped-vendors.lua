-- Vendors shipped with Goldsmith (user, 2026-12-27: "if i discover the
-- vendors i use in wow forever, can we package that data with goldsmith so
-- others don't have to discover them first?"). VendorsForever.lua, built by
-- Tools/Make-ForeverVendors.lua; Forever only; a visited vendor replaces
-- its shipped entry.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
db.vendors = nil
local addon = bench.Login("Mysticmead", { db = db })
local THREAD = 2320 -- Coarse Thread: Edna Mullby, Alexandra Bolero, Fillius Fizzlespinner...
bench.Check("shipped file loaded", addon.shippedVendors and addon.shippedVendors[1286] ~= nil)

UnitFactionGroup = function() return "Alliance" end
C_Map.GetBestMapForUnit = function() return 1453 end
GetZoneText = function() return "Stormwind City" end
local v = addon:VendorFor(THREAD)
bench.Equal("Stormwind: a Stormwind vendor", v and v.zone, "Stormwind City")
bench.Check("not visited, still has a place to pin", v ~= nil and v.mapID == 1453 and v.x ~= nil and v.y ~= nil)
C_Map.GetBestMapForUnit = function() return 1455 end
GetZoneText = function() return "Ironforge" end
v = addon:VendorFor(THREAD)
bench.Equal("Ironforge: an Ironforge vendor", v and v.zone, "Ironforge")

-- Horde: no Alliance vendors; a neutral one is fine
UnitFactionGroup = function() return "Horde" end
C_Map.GetBestMapForUnit = function() return 85 end
GetZoneText = function() return "Orgrimmar" end
v = addon:VendorFor(THREAD)
bench.Check("Horde: no Alliance vendor", v == nil or v.faction ~= "Alliance", v and v.name)
bench.Check("Winter Veil vendor left out", addon.shippedVendors[13435] == nil)
GoldsmithDB.vendors = {
    [77] = { npcID = 77, name = "Booty Bay goblin", faction = "Neutral", mapID = 1434, items = { [55555] = true }, seen = time() },
    [78] = { npcID = 78, name = "Stormwind goblin", mapID = 1453, items = { [55556] = true }, seen = time() },
}
bench.Equal("Horde: a neutral vendor in Booty Bay", addon:VendorFor(55555) and addon:VendorFor(55555).name, "Booty Bay goblin")
bench.Check("Horde: not a neutral one in Stormwind", addon:VendorFor(55556) == nil)
UnitFactionGroup = function() return "Alliance" end
bench.Equal("Alliance: the one in Stormwind", addon:VendorFor(55556) and addon:VendorFor(55556).name, "Stormwind goblin")

-- Visited: yours replaces the shipped entry (it stopped selling the thread)
UnitFactionGroup = function() return "Alliance" end
C_Map.GetBestMapForUnit = function() return 1453 end
GetZoneText = function() return "Stormwind City" end
GoldsmithDB.vendors = {}
for npcID, s in pairs(addon.shippedVendors) do
    if s.z == "Stormwind City" then
        GoldsmithDB.vendors[npcID] = { npcID = npcID, name = s.n, mapID = s.m, x = s.x, y = s.y, zone = s.z,
            faction = s.f, items = { [99999] = true }, seen = time() }
    end
end
v = addon:VendorFor(THREAD)
bench.Check("visited ones replace shipped", v == nil or v.zone ~= "Stormwind City", v and v.name)
bench.Done()
