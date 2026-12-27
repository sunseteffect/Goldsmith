-- What your disenchants made (user, 2026-11-29: "did we make money?
-- based on the mats i got? ... where can i see these from within
-- Goldsmith?"). Each disenchant is logged from its loot window: the item,
-- what you paid (oldest purchase not used up yet) and what came out. Bought
-- ones give their materials that cost, by value (History's Disenchant rows,
-- and selling them counts it).
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
db.foreverTest = true
db.lab, db.disenchant = nil, nil
local ITEM, OTHER = 990040, 15348 -- OTHER: a real green the disenchant table knows
local DUST, ASTRAL, DE = 11083, 11082, 13262
local addon = bench.Login("Mordraxia Deepgrave", { db = db, bags = {} })
bench.AddItem(ITEM, "Bench Sash of the Owl", { quality = 2, level = 28, classID = 4, sellPrice = 100, stack = 1 })
bench.AddItem(OTHER, "Pathfinder Bracers", { quality = 2, level = 28, classID = 4, sellPrice = 100, stack = 1 })
bench.PinPrices(addon, { [DUST] = 400, [ASTRAL] = 1500 })
addon.GetRegionPrices = function() return nil end
addon.GetSaleRate = function() return 0.8 end
-- Two bought at 10s each
addon.ledger:addCost("Unassigned", "Bench Sash of the Owl", 2, 2000, "PURCHASE", ITEM)

local loot, source = {}, nil
GetNumLootItems = function() return #loot end
GetLootSourceInfo = function() return source end
GetLootSlotLink = function(i) return loot[i] and ("|Hitem:" .. loot[i][1] .. "::|h[x]|h") end
GetLootSlotInfo = function(i) return nil, nil, loot[i] and loot[i][2] end

local casts = 0
local function Disenchant(mats, from)
    loot, source = mats, from
    casts = casts + 1
    local guid = "Cast-1-" .. casts -- each cast has its own id
    bench.Fire("UNIT_SPELLCAST_START", "player", guid, DE)
    bench.Advance(1)
    bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, DE)
    bench.Fire("LOOT_OPENED", false)
    bench.Fire("LOOT_OPENED", false)
    bench.Fire("LOOT_CLOSED")
    bench.Advance(1)
end
local function Log() return addon:DisenchantDB().log end

Disenchant({ { DUST, 2 }, { ASTRAL, 1 } }, "Item-" .. ITEM .. "-0-ABC")
bench.Equal("logged once (the window opened twice)", #Log(), 1)
local d = Log()[1] or {}
bench.Equal("the item", d.itemID, ITEM)
bench.Equal("what you paid", d.cost, 1000)
bench.Equal("dust", d.mats and d.mats[DUST], 2)
bench.Equal("essence", d.mats and d.mats[ASTRAL], 1)

-- The materials carry that cost, by value: 800 of dust, 1500 of essence
local dust, astral
for _, e in ipairs(GoldsmithDB.gathered) do
    if e.box == ITEM and e.itemID == DUST then dust = e end
    if e.box == ITEM and e.itemID == ASTRAL then astral = e end
end
bench.Check("dust kept with its cost", dust ~= nil and dust.salvage == "disenchant")
bench.Near("dust's share", dust and dust.cost, 1000 * 800 / 2300, 1)
bench.Near("essence's share", astral and astral.cost, 1000 * 1500 / 2300, 1)

-- The second uses the second one bought; a third wasn't bought
Disenchant({ { DUST, 3 } }, "Item-" .. ITEM .. "-0-DEF")
Disenchant({ { DUST, 1 } }, "Item-" .. ITEM .. "-0-GHI")
bench.Equal("second: the second one bought", Log()[2] and Log()[2].cost, 1000)
bench.Equal("third: not bought", Log()[3] and Log()[3].cost, nil)
bench.Equal("logged", #Log(), 3)
-- Pooled: the 2 paid-for disenchants' 20s shared by value across what they
-- gave (5 dust, 2000; 1 essence, 1500), not each roll's cost on its own
-- materials (that left all 3 dust of the second carrying a whole 10s)
bench.Near("pooled: dust", dust and dust.cost, 2000 * 2000 / 3500, 1)
bench.Near("pooled: essence", astral and astral.cost, 2000 * 1500 / 3500, 1)
bench.Near("same margin on both", dust.cost / 2000, astral.cost / 1500, 0.001)

-- No loot source: the item gone from your bags since the cast started
bench.SetBags({ [OTHER] = 2 })
loot, source = { { DUST, 2 } }, nil
bench.Fire("UNIT_SPELLCAST_START", "player", "Cast-2", DE)
bench.SetBags({ [OTHER] = 1 })
bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", DE)
bench.Fire("LOOT_OPENED", false)
bench.Equal("from your bags", Log()[4] and Log()[4].itemID, OTHER)

-- A loot window with no disenchant before it isn't one
bench.Advance(10)
loot, source = { { DUST, 5 } }, "Item-" .. ITEM .. "-0-JKL"
bench.Fire("LOOT_OPENED", false)
bench.Equal("a bag you opened: not logged", #Log(), 4)


-- The loot window before the game says the cast finished, 3 s in (user,
-- 2026-11-29: 17 of 97 logged)
loot, source = { { DUST, 2 } }, "Item-" .. ITEM .. "-0-MNO"
bench.Fire("UNIT_SPELLCAST_START", "player", "Cast-3", DE)
bench.Advance(3.1)
bench.Fire("LOOT_OPENED", false)
bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3", DE)
bench.Fire("LOOT_CLOSED")
bench.Equal("loot first, at 3.1 s: logged", #Log(), 5)

-- Not named by the loot and still in your bags while it's open: found
-- once it's gone
bench.SetBags({ [OTHER] = 2 })
loot, source = { { DUST, 3 } }, nil
bench.Fire("UNIT_SPELLCAST_START", "player", "Cast-4", DE)
bench.Advance(3)
bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-4", DE)
bench.Fire("LOOT_OPENED", false)
bench.Equal("waits for the item to go", #Log(), 5)
bench.SetBags({ [OTHER] = 1 })
bench.Advance(1)
bench.Equal("then logged", #Log(), 6)
bench.Equal("with the item", Log()[6] and Log()[6].itemID, OTHER)

-- Interrupted: a loot window after it isn't its loot
bench.Advance(10)
loot, source = { { DUST, 4 } }, "Item-" .. ITEM .. "-0-PQR"
bench.Fire("UNIT_SPELLCAST_START", "player", "Cast-5", DE)
bench.Advance(1)
bench.Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-5", DE)
bench.Fire("LOOT_OPENED", false)
bench.Equal("interrupted: not logged", #Log(), 6)

-- Clicking again while it casts (user, 2026-11-29: 9 of ~57 logged, the
-- panel clicked fast): the game turns the extra click down, a cast of its
-- own. The one casting goes on, and is logged.
bench.Advance(10)
loot, source = { { DUST, 2 } }, "Item-" .. ITEM .. "-0-STU"
bench.Fire("UNIT_SPELLCAST_START", "player", "Cast-6", DE)
bench.Advance(1)
bench.Fire("UNIT_SPELLCAST_FAILED", "player", "Cast-6b", DE)
bench.Fire("UNIT_SPELLCAST_FAILED", "player", "Cast-6c", DE)
bench.Advance(2)
bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-6", DE)
bench.Fire("LOOT_OPENED", true)
bench.Equal("extra clicks turned down: still logged", #Log(), 7)

-- The loot not readable yet when LOOT_READY comes: read at LOOT_OPENED
bench.Advance(2)
loot, source = { { DUST, 1 }, { ASTRAL, 1 } }, "Item-" .. ITEM .. "-0-VWX"
bench.Fire("UNIT_SPELLCAST_START", "player", "Cast-7", DE)
bench.Advance(3)
bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-7", DE)
local realInfo = GetLootSlotInfo
GetLootSlotInfo = function(i) if i == 2 then return nil, nil, nil end return realInfo(i) end
bench.Fire("LOOT_READY", true)
GetLootSlotInfo = realInfo
bench.Fire("LOOT_OPENED", true)
bench.Equal("half-read window: logged at the second look", #Log(), 8)
bench.Equal("with all of it", Log()[8] and Log()[8].mats[ASTRAL], 1)

-- The next cast starting before this one's loot window: each its own
bench.Advance(2)
loot, source = { { DUST, 3 } }, "Item-" .. ITEM .. "-0-YZA"
bench.Fire("UNIT_SPELLCAST_START", "player", "Cast-8", DE)
bench.Advance(3)
bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-8", DE)
bench.Fire("UNIT_SPELLCAST_START", "player", "Cast-9", DE)
bench.Fire("LOOT_OPENED", true)
bench.Fire("LOOT_CLOSED")
bench.Advance(3)
loot, source = { { ASTRAL, 2 } }, "Item-" .. ITEM .. "-0-BCD"
bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-9", DE)
bench.Fire("LOOT_OPENED", true)
bench.Equal("back to back: both logged", #Log(), 10)
bench.Equal("the first's loot", Log()[9] and Log()[9].mats[DUST], 3)
bench.Equal("the second's loot", Log()[10] and Log()[10].mats[ASTRAL], 2)

-- Auto loot took it before the window could be read: its loot messages
LOOT_ITEM_SELF = LOOT_ITEM_SELF or "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d."
bench.Advance(2)
loot, source = {}, nil
bench.Fire("UNIT_SPELLCAST_START", "player", "Cast-10", DE)
bench.Advance(3)
bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-10", DE)
bench.Fire("LOOT_OPENED", true)
bench.Fire("CHAT_MSG_LOOT", string.format(LOOT_ITEM_SELF_MULTIPLE, "|cffffffff|Hitem:" .. DUST .. "::|h[Soul Dust]|h|r", 4))
bench.Fire("CHAT_MSG_LOOT", string.format(LOOT_ITEM_SELF, "|cff1eff00|Hitem:" .. ASTRAL .. "::|h[Greater Astral Essence]|h|r"))
bench.Fire("LOOT_CLOSED")
bench.Advance(7)
bench.Equal("from the loot messages", #Log(), 11)
bench.Equal("dust from chat", Log()[11] and Log()[11].mats[DUST], 4)
bench.Equal("essence from chat", Log()[11] and Log()[11].mats[ASTRAL], 1)

-- A finished cast whose start the game never said: still logged
bench.Advance(10)
loot, source = { { DUST, 1 } }, "Item-" .. ITEM .. "-0-EFG"
bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-11", DE)
bench.Fire("LOOT_OPENED", true)
bench.Equal("no start seen: logged", #Log(), 12)
bench.Done()
