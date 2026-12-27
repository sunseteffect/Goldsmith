-- A Craftsman's Writ's hover (Forever): what the item it asks for costs
-- on the AH, the rep its level gives, and the total with the writ (user,
-- 2026-11-19: "how much it would cost to complete the writ", "it can be
-- from the AH", "what level the writ is so i know how much rep").
local bench = dofile(BENCH_DIR .. "bench.lua")
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local db = bench.LoadSaved()
db.searchPrices, db.orderBooks = {}, {}
local WRIT, GLOVES = 990950, 990951
local SHOT_WRIT, SHOT = 990952, 8069 -- the real ID, from the writ list
bench.AddItem(WRIT, "Craftsman's Writ: Test Bench Gloves", { stack = 1 })
bench.AddItem(GLOVES, "Test Bench Gloves", { stack = 1 })
bench.AddItem(SHOT_WRIT, "Craftsman's Writ: Crafted Solid Shot", { stack = 1 })
bench.AddItem(SHOT, "Crafted Solid Shot", { stack = 200 })
local addon = bench.Login("Mysticmead", { db = db })
addon.isForever = true
GoldsmithDB.ownScan = { time = time() - 60, method = "pages", items = 3, group = addon:RealmGroup(),
    prices = { [GLOVES] = { 700, 700, 40 }, [SHOT] = { 5, 5, 4000 }, [WRIT] = { 1000, 1000, 9 } } }
addon:DataChanged()

local lines = {}
GameTooltip.AddDoubleLine = function(_, left, right) table.insert(lines, tostring(left) .. " " .. tostring(right)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
local function Hover(id, level)
    lines = {}
    local data = { id = id, lines = { { leftText = C_Item.GetItemNameByID(id) }, { leftText = level } } }
    for _, fn in ipairs(callbacks) do fn(GameTooltip, data) end
    return table.concat(lines, "\n")
end
addon:SetSetting("tooltips", "full")

local writ = addon:WritCost("Craftsman's Writ: Test Bench Gloves")
bench.Equal("asks for the gloves", writ.itemID, GLOVES)
bench.Equal("one of them", writ.count, 1)
bench.Equal("at the AH price", writ.cost, 700)
local shown = Hover(WRIT, "Journeyman")
bench.Has("cost to complete", shown, "cost to complete " .. addon:FormatMoney(700) .. " (1 Test Bench Gloves)", true)
-- Rep since the 2026-12-08 hotfix: 175, 225, 300 (was 75, 125, 200)
bench.Has("Journeyman: 175 rep", shown, "reward 175 rep (Journeyman), coin pouch", true)
bench.Has("with the writ", shown, "with the writ " .. addon:FormatMoney(1700), true)
-- Per point of rep, writ included, pouch average off: (17s - 24s) / 175,
-- 4c made per point (user, 2026-11-20; "made per rep +4c" since 2026-12-26)
bench.Has("made per rep", shown, "made per rep " .. addon:PerRepText(-700 / 175) .. " (after pouch)", true)
bench.Has("Artisan: 300 rep", Hover(WRIT, "Artisan"), "300 rep (Artisan)", true)
-- The coin pouch's value (user, 2026-11-20), scaled by the hotfix's "up
-- to" amounts: an estimate, so ~
bench.Has("Journeyman pouch: a range", shown, "coin pouch ~" .. addon:FormatMoney(1000) .. "-" .. addon:FormatMoney(3800), true)
bench.Has("Expert pouch: average", Hover(WRIT, "Expert"), "coin pouch avg ~" .. addon:FormatMoney(9000), true)
-- A level read from a hover is kept (the trade tab has none to read);
-- with none kept and none on the hover, no reward line
bench.Equal("hovered level kept: the last one read", GoldsmithDB.writLevels["Test Bench Gloves"], "Expert")
GoldsmithDB.writLevels = nil
bench.HasNot("no level line: no reward line", Hover(WRIT, "This Item Begins a Quest"), "reward", true)

-- Solid Shot asks for 200
local shot = addon:WritCost("Craftsman's Writ: Crafted Solid Shot")
bench.Equal("shot: 200", shot.count, 200)
bench.Equal("shot: 200 at 5c", shot.cost, 1000)

-- Gloves in bags: still its price, marked in bags
bench.SetBags({ [GLOVES] = 1 })
bench.Has("in bags: says so", Hover(WRIT, "Expert"), "(1 Test Bench Gloves, in bags)", true)
bench.SetBags({})

-- The game hasn't loaded the item by name: found among the scan's items
local instant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(x) if type(x) == "string" then return nil end return instant(x) end
bench.Equal("by the scan's names", addon:WritCost("Craftsman's Writ: Test Bench Gloves").itemID, GLOVES)
bench.Equal("unknown item: no ID", addon:WritCost("Craftsman's Writ: Nothing Like It").itemID, nil)
bench.AddItem(990954, "Craftsman's Writ: Test Bench Cloak", { stack = 1 })
bench.AddItem(990955, "Test Bench Cloak", { stack = 1 })
bench.Has("never listed: not seen on the AH", Hover(990954, "Journeyman"),
    "cost to complete not seen on the AH (1 Test Bench Cloak)", true)
bench.HasNot("never listed: no cost per rep", Hover(990954, "Journeyman"), "per rep", true)
-- A writ in the guides' list: its item by ID, though the game doesn't know
-- the name (Moonsteel Broadsword said "no price"; user, 2026-11-20), and
-- its level from the list when the hover's line isn't found
local sword = addon:WritCost("Craftsman's Writ: Moonsteel Broadsword")
bench.Equal("listed writ: its item's ID", sword.itemID, 3853)
bench.Equal("listed writ: its level", sword.level, "Expert")
bench.Equal("colored level line read", (function()
    local text = Hover(WRIT, "|cffffd100Expert|r ")
    return text:find("225 rep (Expert)", 1, true) ~= nil
end)(), true)
C_Item.GetItemInfoInstant = instant

-- Where it's handed in, with the zone's levels, colored by yours (user,
-- 2026-11-20: Wildvine went to Un'Goro, "im going to die probably")
local colors = {}
GameTooltip.AddDoubleLine = function(_, left, right, _, _, _, r, g, b)
    table.insert(lines, tostring(left) .. " " .. tostring(right))
    colors[tostring(left)] = { r, g, b }
end
bench.AddItem(264067, "Craftsman's Writ: Wildvine Potion", { stack = 1 })
local vine = Hover(264067, "Expert")
bench.Has("hand in: NPC, zone, levels", vine, "hand in Spark Nilminer, Un'Goro Crater (48-55)", true)
bench.Equal("level 90: green", colors["|cFF00FF00Goldsmith|r hand in"][2], 1)
local unitLevel = UnitLevel
UnitLevel = function() return 30 end
Hover(264067, "Expert")
bench.Equal("level 30: red", colors["|cFF00FF00Goldsmith|r hand in"][2], 0.25)
UnitLevel = function() return 50 end
Hover(264067, "Expert")
bench.Equal("level 50: in range, yellow", colors["|cFF00FF00Goldsmith|r hand in"][2], 0.82)
UnitLevel = unitLevel
bench.Has("no one knows: says so", Hover(WRIT, "Journeyman"), "hand in not known yet", true)

-- Turning one in saves where it went, over the guides'
local quest = { title = "Craftsman's Writ: Test Bench Gloves", npc = "Test Customer", zone = "Wetlands" }
GetTitleText = function() return quest.title end
GetNumQuestItems = function() return quest.item and 1 or 0 end
GetQuestItemInfo = function() return quest.item end
GetRealZoneText = function() return quest.zone end
local unitName = UnitName
UnitName = function(unit) if unit == "npc" then return quest.npc end return unitName(unit) end
bench.Fire("QUEST_COMPLETE")
bench.Has("turned in: saved", Hover(WRIT, "Journeyman"), "hand in Test Customer, Wetlands (20-30)", true)
-- Done only once the quest is really turned in, and for good on this
-- character: writs are one-time since 2026-12-08 (user, 2026-12-22)
bench.Equal("window open: not done yet", addon:WritDone("Test Bench Gloves"), false)
bench.Fire("QUEST_TURNED_IN", 4242, 0, 0)
bench.Equal("turned in: done", addon:WritDone("Test Bench Gloves"), true)
bench.Equal("its quest kept", GoldsmithDB.writHandIns["Test Bench Gloves"].questID, 4242)
local entry = GoldsmithDB.writHandIns["Test Bench Gloves"]
entry.done[addon.charKey], entry.time = time() - 3 * 86400, time() - 3 * 86400
bench.Equal("days later: still done", addon:WritDone("Test Bench Gloves"), true)
local me = addon.charKey
addon.charKey = "Other Alt-Realm"
bench.Equal("another character: not done", addon:WritDone("Test Bench Gloves"), false)
local log = C_QuestLog
C_QuestLog = setmetatable({ IsQuestFlaggedCompleted = function(id) return id == 4242 end }, { __index = log })
bench.Equal("another character the game says did it: done", addon:WritDone("Test Bench Gloves"), true)
C_QuestLog = log
addon.charKey = me
-- The window seen again doesn't lose it
bench.Fire("QUEST_PROGRESS")
bench.Equal("seen again: still done", addon:WritDone("Test Bench Gloves"), true)
-- Another quest turned in after a writ's window: not the writ
local getQuestID = GetQuestID
GetQuestID = function() return 777 end
quest = { title = "Craftsman's Writ: Blue Overalls", npc = "Alyce", zone = "Arathi Highlands" }
bench.Fire("QUEST_PROGRESS")
bench.Fire("QUEST_TURNED_IN", 888, 0, 0)
bench.Equal("another quest turned in: not done", addon:WritDone("Blue Overalls"), false)
GetQuestID = getQuestID
-- A title without the item: the one item it asks for names the writ
quest = { title = "A Pending Order", item = "Moonsteel Broadsword", npc = "Meliri", zone = "Moonglade" }
bench.Fire("QUEST_PROGRESS")
bench.Equal("by its item: saved", GoldsmithDB.writHandIns["Moonsteel Broadsword"].zone, "Moonglade")
bench.Equal("Moonglade: no levels", addon:WritHandIn("Moonsteel Broadsword").low, nil)
-- Any other quest: nothing saved
quest = { title = "Kill Ten Rats", item = "Linen Cloth", npc = "Farmer", zone = "Westfall" }
bench.Fire("QUEST_COMPLETE")
bench.Equal("other quest: not saved", GoldsmithDB.writHandIns["Linen Cloth"], nil)
-- Retail: no writs, nothing saved
addon.isForever = false
quest = { title = "Craftsman's Writ: Practice Lock", npc = "X", zone = "Wetlands" }
bench.Fire("QUEST_COMPLETE")
bench.Equal("retail: not saved", GoldsmithDB.writHandIns["Practice Lock"], nil)
addon.isForever = true
UnitName = unitName

-- Anything else: nothing
bench.Equal("not a writ", addon:WritCost("Test Bench Gloves"), nil)
bench.Equal("no errors", #bench.TakeErrors(), 0)
-- Every writ's hand-in is known, NPC and zone (outof.games' quest pages,
-- 2026-12-26: 41 were "not known yet")
local saved = GoldsmithDB.writHandIns
GoldsmithDB.writHandIns = {}
local missing = {}
for _, r in ipairs(addon:WritRows()) do
    if not (r.hand and r.hand.npc and r.hand.zone) then table.insert(missing, r.name) end
end
bench.Equal("every writ: where to hand it in", table.concat(missing, ", "), "")
GoldsmithDB.writHandIns = saved
-- Shipped quest IDs: a writ done before Goldsmith watched (no hand-in
-- saved) still counts as done when the game says its quest is (user,
-- 2026-12-26: "show only which ones your character can do")
GoldsmithDB.writHandIns["Elixir of Lesser Agility"] = nil
local flagged = {}
C_QuestLog = C_QuestLog or {}
local wasFlagged = C_QuestLog.IsQuestFlaggedCompleted
C_QuestLog.IsQuestFlaggedCompleted = function(id) return flagged[id] == true end
bench.Equal("never seen, game says not done: not done", addon:WritDone("Elixir of Lesser Agility"), false)
flagged[94216] = true
bench.Equal("never seen, game says done: done", addon:WritDone("Elixir of Lesser Agility"), true)
flagged[94220] = true
bench.Equal("either spelling of the dagger", addon:WritDone("Pearl-handled Dagger"), true)
C_QuestLog.IsQuestFlaggedCompleted = wasFlagged
bench.Done()
