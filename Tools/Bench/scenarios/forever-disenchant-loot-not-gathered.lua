-- Forever: what a disenchant gives isn't gathered (2026-11-29). A
-- disenchant there opens a loot window whose loot comes from the item
-- disenchanted, and Goldsmith took that for a bag you opened: 9 of 29
-- disenchants were counted as gathered, so their dust and shards would
-- sell as free. A bag you really open still counts.
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d."

local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mordraxia Deepgrave", { db = db, bags = {} })

local DE, DUST = 13262, 11176
bench.AddItem(DUST, "Dream Dust", { quality = 1, sellPrice = 0, stack = 20 })
addon.GetMarketPrice = function(_, id) return id == DUST and 1850 or nil end
local LINK = "|cffffffff|Hitem:" .. DUST .. "::::::::25:1482:::::::::|h[Dream Dust]|h|r"

local source = "Item-5827-0-4000000ABCDEF"
GetNumLootItems = function() return 1 end
GetLootSourceInfo = function() return source end

local function Gathered()
    local n = 0
    for _, e in ipairs(GoldsmithDB.gathered or {}) do
        if e.itemID == DUST and e.day == date("%Y-%m-%d", time()) then n = n + e.qty end
    end
    return n
end
local function LastNote()
    local log = GoldsmithDB.gatheredLog or {}
    return log[#log] and log[#log].result or ""
end
local before = Gathered()

local function Disenchant(qty, clickAfter)
    bench.Fire("UNIT_SPELLCAST_START", "player", "Cast-1", DE)
    bench.Advance(1.5)
    bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", DE)
    bench.Fire("UNIT_SPELLCAST_STOP", "player", "Cast-1", DE)
    bench.Advance(0.1)
    bench.Fire("LOOT_OPENED", false)
    bench.Advance(clickAfter or 0.2)
    bench.Fire("CHAT_MSG_LOOT", string.format(LOOT_ITEM_SELF_MULTIPLE, LINK, qty))
    bench.Fire("LOOT_CLOSED")
    bench.Advance(0.2)
end

-- One disenchant: salvage, not gathered
Disenchant(3)
bench.Equal("disenchant: noted as salvage", LastNote(), "skipped: from a craft or salvage")
bench.Equal("disenchant: nothing gathered", Gathered() - before, 0)

-- Straight after it (about 4.5 s apart, as at a Salvager): the last loot
-- window's grace doesn't make this one a bag
bench.Advance(2.5)
Disenchant(5)
bench.Equal("next one: salvage too", LastNote(), "skipped: from a craft or salvage")
bench.Equal("next one: nothing gathered", Gathered() - before, 0)

-- Loot window left open a while before taking the loot
bench.Advance(2.5)
Disenchant(2, 12)
bench.Equal("slow click: salvage", LastNote(), "skipped: from a craft or salvage")
bench.Equal("slow click: nothing gathered", Gathered() - before, 0)

-- A bag you really open, a while later: counted as before
bench.Advance(10)
bench.Fire("LOOT_OPENED", false)
bench.Advance(0.2)
bench.Fire("CHAT_MSG_LOOT", string.format(LOOT_ITEM_SELF_MULTIPLE, LINK, 4))
bench.Fire("LOOT_CLOSED")
bench.Advance(0.2)
bench.Equal("a bag you opened: counted", LastNote(), "counted (from a bag you opened)")
bench.Equal("a bag you opened: 4 gathered", Gathered() - before, 4)

bench.Done()
