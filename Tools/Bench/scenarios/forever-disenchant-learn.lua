-- What your disenchants teach (user, 2026-12-27; Disenchant.lua Learn): a
-- result the table says is impossible corrects that item, never the odds.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
db.disenchant = nil
db.lab = { deLog = { { time = 5, itemID = 1, mats = { [11083] = 1 } } }, deUsed = { [7] = 2 }, deUsedCrafts = { ["a:1"] = 1 } }
local addon = bench.Login("Mysticmead", { db = db, bags = {} })
local d = addon:DisenchantDB()
bench.Equal("the lab's log moved here", #d.log, 1)
bench.Check("with what it used up", d.used[7] == 2 and d.usedCrafts["a:1"] == 1 and db.lab.deLog == nil)
addon:DisenchantDB()
bench.Equal("once", #d.log, 1)

local items = {
    [990001] = { 2, 23 }, [990002] = { 2, 24 }, [990003] = { 2, 22 }, [990004] = { 2, 25 }, [990005] = { 4, 28 },
    [990006] = { 7, 20 }, [990007] = { 2, 21 },
}
local info, instant = C_Item.GetItemInfo, C_Item.GetItemInfoInstant
C_Item.GetItemInfo = function(id)
    local i = items[id]
    if i then return "Bench " .. id, "link", 2, i[2] end
    return info(id)
end
C_Item.GetItemInfoInstant = function(id)
    local i = items[id]
    if i then return id, "", "", "", 0, i[1], 0 end
    return instant(id)
end
local loot, source, n = {}, nil, 0
GetNumLootItems = function() return #loot end
GetLootSourceInfo = function() return source end
GetLootSlotLink = function(i) return loot[i] and ("|Hitem:" .. loot[i][1] .. "::|h[x]|h") end
GetLootSlotInfo = function(i) return nil, nil, loot[i] and loot[i][2] end
local function DE(itemID, mat, qty)
    n = n + 1
    loot, source = { { mat, qty or 1 } }, "Item-" .. itemID .. "-0-X"
    bench.Fire("UNIT_SPELLCAST_START", "player", "C" .. n, 13262)
    bench.Advance(3)
    bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "C" .. n, 13262)
    bench.Fire("LOOT_OPENED", true)
    bench.Fire("LOOT_CLOSED")
    bench.Advance(1)
end
local function Has(itemID, mat)
    for _, o in ipairs(addon:ItemDisenchantOdds(itemID) or {}) do if o[1] == mat then return o[2] end end
end
local function Unproven(itemID) return (select(4, addon:ItemDisenchantOdds(itemID))) == true end

-- Armor that fits: nothing learned, the odds stay the table's
for _ = 1, 4 do DE(990005, 11084) end
bench.Equal("four shards running: still 5%", Has(990005, 11084), 0.05)
bench.Check("nothing learned from a fit", d.learned[990005] == nil)

-- A level 23 weapon giving a level 16-20 weapon's essence
bench.Equal("before: Lesser Astral", Has(990001, 10998), 0.75)
DE(990001, 10939)
bench.Equal("one Greater Magic: the row that fits", Has(990001, 10939), 0.75)
bench.Equal("not Lesser Astral any more", Has(990001, 10998), nil)
bench.Check("another weapon keeps the table's", Has(990002, 10998) == 0.75 and Unproven(990002))

-- Weapons 21-25: proven by two different ones, but more than the odd ones
DE(990002, 10940, 4)
DE(990002, 10998)
bench.Check("dust proves nothing, one weapon isn't enough", Unproven(990004))
DE(990003, 10998)
bench.Check("two fit, one odd: proven", not Unproven(990004))
DE(990007, 10939)
bench.Check("two fit, two odd: not any more", Unproven(990004))

-- Not gear: just what it gave, not to spend gold on until three
DE(990006, 247884)
bench.Check("its own result", Has(990006, 247884) == 1 and Unproven(990006))
DE(990006, 247884)
DE(990006, 247884)
bench.Check("three: proven", not Unproven(990006))

-- Refused by the game: out, until one disenchants after all
SPELL_FAILED_CANT_BE_DISENCHANTED = "Item cannot be disenchanted"
TooltipUtil = TooltipUtil or {}
TooltipUtil.GetDisplayedItem = function() return "x", "link", 990005 end
GameTooltip.IsShown = function() return true end
bench.Fire("UI_ERROR_MESSAGE", 1, "Not enough mana")
bench.Check("another error: still there", addon:ItemDisenchantOdds(990005) ~= nil)
bench.Fire("UI_ERROR_MESSAGE", 1, SPELL_FAILED_CANT_BE_DISENCHANTED)
bench.Check("refused: out", addon:ItemDisenchantOdds(990005) == nil)
DE(990005, 11083)
bench.Check("disenchanted after all: back", addon:ItemDisenchantOdds(990005) ~= nil)
bench.Done()
