-- The queue panel's Do first stops (user, 2026-12-27): where to go before
-- crafting (bank, vendor, AH, neutral AH, mailbox), vendors learned as you
-- visit them with a Directions toggle, and "Keep it on screen" so the panel
-- stays up away from the profession window.
local bench = dofile(BENCH_DIR .. "bench.lua")
local AZEROOT, TEA = 236774, 1226197
local db = bench.LoadSaved()
db.queues["Mysticmead-Sargeras"] = { { recipeID = TEA, quantity = 8, made = 0, added = os.time() } }
db.inMail["Mysticmead-Sargeras"] = { [AZEROOT] = { quantity = 8, last = 0, time = os.time() } }
local myst = db.characters["Mysticmead-Sargeras"]
myst.stock[AZEROOT], myst.stock[AZEROOT + 1] = nil, nil
db.ui2.queuePinned, db.ui2.stopDirections, db.vendors = nil, nil, nil
local addon = bench.Login("Mysticmead", { db = db })
bench.world.bank[AZEROOT], bench.world.bank[AZEROOT + 1] = nil, nil
bench.SetBags({ [AZEROOT] = 0, [AZEROOT + 1] = 0 })

bench.OpenProfession("Cooking")
bench.Advance(2)
local screen = table.concat(bench.Screen(), "\n")
bench.Has("Before crafting shows", screen, "Before crafting:", true)
bench.HasNot("No caps heading", screen, "GET FIRST", true)
bench.Has("mailbox stop", screen, "\nTake from the mailbox\n", true)
bench.Has("its item on a line of its own", screen, "\n8 Azeroot", true)

-- A queue line's hover says why it can't be crafted yet
local lines = {}
GameTooltip.AddDoubleLine = function(_, l, r) table.insert(lines, tostring(l) .. " " .. tostring(r)) end
GameTooltip.AddLine = function(_, t) table.insert(lines, tostring(t)) end
GameTooltip.NumLines = function() return #lines end
local qp
for _, f in ipairs({ ProfessionsFrame:GetChildren() }) do if f.lines and f.stopLines then qp = f end end
bench.Check("queue panel found", qp ~= nil)
if qp then
    local line = qp.lines[1]
    line:GetScript("OnEnter")(line)
    local text = table.concat(lines, "\n")
    bench.Has("line hover names the craft", text, "Tea", true)
    bench.Has("line hover says why", text, "mailbox", true)
end
-- Directions: unticking turns it off, ticking back on
if qp then
    qp.directions:GetScript("OnClick")(qp.directions)
    bench.Equal("unticked: off", GoldsmithDB.ui2.stopDirections, false)
    qp.directions:GetScript("OnClick")(qp.directions)
    bench.Equal("ticked: on", GoldsmithDB.ui2.stopDirections, nil)
end
-- Made by using an item: says so, not "Can't craft yet"
bench.Equal("use-item label", (addon:BlockedLabel({ label = "Use Salt Shaker", blockers = { "Right-click your Salt Shaker to make it." } })),
    "Use Salt Shaker")
-- The pin icon keeps it on screen, and puts it back
if qp then
    qp.pin:GetScript("OnClick")(qp.pin)
    bench.Check("pin icon: kept on screen", GoldsmithDB.ui2.queuePinned ~= nil)
    qp.pin:GetScript("OnClick")(qp.pin)
    bench.Check("pin icon again: back", GoldsmithDB.ui2.queuePinned == nil)
end
-- A cooldown not ready: when it's back, not "Can't craft yet"
bench.Equal("cooldown label", (addon:BlockedLabel({ blockers = { "On cooldown: ready in 5h 12m." } })), "Ready in 5h 12m")

-- Kept on screen: still there with the profession window closed
GoldsmithDB.ui2.queuePinned = {}
bench.CloseProfession()
bench.Advance(2)
screen = table.concat(bench.Screen(), "\n")
bench.Has("kept on screen", screen, "GOLDSMITH QUEUE", true)
bench.Has("the button opens the profession", screen, "Open Cooking", true)
local opened
C_TradeSkillUI.OpenRecipe = function(id) opened = id end
bench.Click("Open Cooking")
bench.Equal("opens at the next recipe", opened, TEA)
GoldsmithDB.ui2.queuePinned = nil

-- Learning a vendor: who, where, what it sells
local THREAD = 2321
UnitGUID = function(u) if u == "npc" then return "Creature-0-0-0-0-3364-0" end end
UnitName = function(u) if u == "npc" then return "Borya" end return "Mysticmead" end
UnitFactionGroup = function(u) if u == "npc" then return "Horde" end return "Horde" end
GetMerchantNumItems = function() return 1 end
GetMerchantItemID = function() return THREAD end
GetMerchantItemInfo = function() return "Fine Thread", nil, 100, 1, -1, true, nil, false end
C_MerchantFrame = nil
C_Map.GetPlayerMapPosition = function() return { x = 0.63, y = 0.51 } end
C_Map.GetBestMapForUnit = function() return 85 end
GetZoneText = function() return "Orgrimmar" end
addon:LearnVendor()
local v = GoldsmithDB.vendors and GoldsmithDB.vendors[3364]
bench.Check("vendor learned", v ~= nil and v.items[THREAD] == true and v.mapID == 85)
bench.Equal("vendor for the thread", addon:VendorFor(THREAD) and addon:VendorFor(THREAD).name, "Borya")
bench.Equal("its place", addon:VendorPlace(v), "Borya, Orgrimmar")
-- A vendor of the other faction isn't offered
GoldsmithDB.vendors[1] = { name = "Alliance guy", faction = "Alliance", items = { [THREAD] = true }, seen = time() + 100, zone = "Orgrimmar", mapID = 85 }
bench.Equal("not the other faction's", addon:VendorFor(THREAD).name, "Borya")

-- Stops for a queue that buys from a vendor
local q = { buyVendor = { { itemID = THREAD, name = "Fine Thread", quantity = 4, cost = 400 } },
    buyAH = { { itemID = 1, name = "A", quantity = 2, cost = 10 }, { itemID = 2, name = "B", quantity = 1, cost = 5, neutral = true } } }
local stops = addon:QueueStops(q)
local kinds = {}
for _, s in ipairs(stops) do table.insert(kinds, s.kind) end
bench.Equal("stops in order", table.concat(kinds, ","), "ah,neutral,vendor")
bench.Check("vendor stop knows the vendor", stops[3].vendor == v)
-- At the pinned vendor, the map pin goes
addon.pinnedVendor = 3364
bench.Fire("MERCHANT_SHOW")
bench.Advance(1)
bench.Check("pin cleared at the vendor", addon.pinnedVendor == nil)
bench.Fire("MERCHANT_CLOSED")
bench.Advance(2)
bench.Equal("one item named", addon:StopItemsText(stops[3].items), "4 Fine Thread")
bench.Equal("two items named", addon:StopItemsText({ { quantity = 20, name = "Leaded Vial" }, { quantity = 4, name = "Fine Thread" } }),
    "20 Leaded Vial, 4 Fine Thread")
bench.Equal("three: a count", addon:StopItemsText({ {}, {}, {} }), "3 items")
bench.Done()
