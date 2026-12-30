local addon = _G.Goldsmith or {}

-- What gear disenchants into on WoW Forever, worked out from the item's
-- level, quality and kind (weapon or armor), so no list of items is needed.
-- Levels, odds and amounts are vanilla's as published on warcraft.wiki.gg
-- (Disenchanting tables), written out by hand and checked against 646
-- disenchants logged on Forever (2026-11-29 to 12-27).
--
-- Any enchanter can disenchant any level on Forever, so no skill here.

local STRANGE, SOUL, VISION, DREAM, ILLUSION = 10940, 11083, 11137, 11176, 16204
local NEXUS = 20725

-- Greens: up to this item level: dust, least, most; essence, least, most;
-- shard; then the chance of dust, essence and shard from armor and from
-- weapons
local ARMOR, WEAPON = { 75, 20, 5 }, { 20, 75, 5 }
local HIGH_WEAPON = { 22, 75, 3 }
local GREEN = {
    { 15, STRANGE, 1, 2, 10938, 1, 2, nil, { 80, 20, 0 }, { 20, 80, 0 } },
    { 20, STRANGE, 2, 3, 10939, 1, 2, 10978, ARMOR, WEAPON },
    { 25, STRANGE, 4, 6, 10998, 1, 2, 10978, { 75, 15, 10 }, { 15, 75, 10 } },
    { 30, SOUL, 1, 2, 11082, 1, 2, 11084, ARMOR, WEAPON },
    { 35, SOUL, 2, 5, 11134, 1, 2, 11138, ARMOR, WEAPON },
    { 40, VISION, 1, 2, 11135, 1, 2, 11139, ARMOR, WEAPON },
    { 45, VISION, 2, 5, 11174, 1, 2, 11177, ARMOR, WEAPON },
    { 50, DREAM, 1, 2, 11175, 1, 2, 11178, ARMOR, WEAPON },
    { 55, DREAM, 2, 5, 16202, 1, 2, 14343, ARMOR, HIGH_WEAPON },
    { 60, ILLUSION, 1, 2, 16203, 1, 2, 14344, ARMOR, HIGH_WEAPON },
    { 65, ILLUSION, 2, 5, 16203, 2, 3, 14344, ARMOR, HIGH_WEAPON },
}
-- Blues: one shard; from level 56 a small chance of a Nexus Crystal instead
local BLUE = { { 25, 10978 }, { 30, 11084 }, { 35, 11138 }, { 40, 11139 }, { 45, 11177 }, { 50, 11178 },
    { 55, 14343 }, { 999, 14344, 0.5 } }
-- Epics: up to this item level: what, least, most
local EPIC_FROM = 40
local EPIC = { { 45, 11177, 2, 4 }, { 50, 11178, 2, 4 }, { 55, 14343, 2, 4 }, { 60, NEXUS, 1, 1 }, { 999, NEXUS, 1, 2 } }

-- Wands enchanters make: the game refuses them. Forever's own from 249144 on:
-- ten Dreambough Wands (249234) were bought to disenchant on Goldsmith's word
-- (user, 2026-12-29: "dreambough wand is not a valid target")
local NEVER = { [11287] = true, [11288] = true, [11289] = true, [11290] = true, [217287] = true,
    [249144] = true, [249232] = true, [249234] = true, [249237] = true, [249385] = true }
-- And any other an Enchanting recipe makes, known or not learned yet
local enchanted, enchantedVersion
local function MadeByEnchanting(itemID)
    if not enchanted or enchantedVersion ~= addon.recipesVersion then
        enchanted, enchantedVersion = {}, addon.recipesVersion
        for _, list in ipairs({ GoldsmithDB.recipes or {}, GoldsmithDB.unlearned or {} }) do
            for _, recipe in pairs(list) do
                if recipe.profession == "Enchanting" and recipe.outputItemID then enchanted[recipe.outputItemID] = true end
            end
        end
    end
    return enchanted[itemID] == true
end
-- Items with a result of their own, seen on Forever: Crude Wax Effigy (3 of 3)
local SPECIAL = { [247883] = { { 247884, 1, 1, 1 } } }
-- Weapons 26-30 give Greater Magic Essence on Forever, not the wiki's
-- Greater Astral (6 of 6 essences, 5 different weapons, 2026-12-27)
local WEAPON_ESSENCE = { [30] = 10939 }
-- Green weapons under this level: fine for a hover, not for spending gold on
-- until your own prove their row (addon:DisenchantWeaponsProven)
local PROVEN_WEAPON = 46
-- Rows under it that did as the table says (2026-12-27): 31-35 (Archer's
-- Longbow, Splitting Hatchet), 36-40 (Deadly Kris, Explosive Shotgun),
-- 41-45 (Ember Wand, Trueshot Bow); 26-30 with the essence above
local PROVEN_ROWS = { [30] = true, [35] = true, [40] = true, [45] = true }
local OWN_NEEDED = 3 -- disenchants of an item before its own odds are proven
local NOT_GEAR = { INVTYPE_BODY = true, INVTYPE_TABARD = true }

local function RowFor(list, itemLevel)
    for _, row in ipairs(list) do if itemLevel <= row[1] then return row end end
end

-- Epics are the wiki's word only: none of the 739 disenchants logged by
-- 2026-12-29 was one, and a Warbear Helm bought for 57g on it is one roll of
-- 1 or 2 Nexus Crystals (user, that night). A row is proven once OWN_NEEDED
-- of yours gave what it says, the most it says among them.
local epics = {}
local function EpicsProven(itemLevel)
    local row, log = RowFor(EPIC, itemLevel), addon:DisenchantDB().log or {}
    local known = epics[row[1]]
    if known and known.log == log and known.n == #log then return known.proven end
    local fit, odd, most = 0, 0, false
    for _, e in ipairs(log) do
        local _, quality, level = addon:SeenItem(e.itemID)
        if quality == 4 and level and level >= EPIC_FROM and RowFor(EPIC, level) == row then
            local n = e.mats and e.mats[row[2]]
            if n and n >= row[3] and n <= row[4] then fit = fit + 1 else odd = odd + 1 end
            if n == row[4] then most = true end
        end
    end
    local proven = fit >= OWN_NEEDED and fit > odd and most
    epics[row[1]] = { log = log, n = #log, proven = proven }
    return proven
end

-- One disenchant gives one of these: { { itemID, chance (0-1), least, most } },
-- or nil when gear like this can't be disenchanted
function addon:DisenchantOdds(itemLevel, quality, isWeapon)
    if quality == 2 then
        local r = itemLevel >= 5 and RowFor(GREEN, itemLevel)
        if not r then return nil end
        local odds = isWeapon and r[10] or r[9]
        local out = { { r[2], odds[1] / 100, r[3], r[4] }, { isWeapon and WEAPON_ESSENCE[r[1]] or r[5], odds[2] / 100, r[6], r[7] } }
        if r[8] then table.insert(out, { r[8], odds[3] / 100, 1, 1 }) end
        return out
    elseif quality == 3 then
        local r = RowFor(BLUE, itemLevel)
        local rare = (r[3] or 0) / 100
        local out = { { r[2], 1 - rare, 1, 1 } }
        if rare > 0 then table.insert(out, { NEXUS, rare, 1, 1 }) end
        return out
    elseif quality == 4 and itemLevel >= EPIC_FROM then
        local r = RowFor(EPIC, itemLevel)
        return { { r[2], 1, r[3], r[4] } }
    end
end

-- Quality and level: as seen before when the game hasn't loaded it
-- (Scan.lua SeenItem), else the game is asked for it
local function Details(itemID)
    local _, quality, itemLevel = addon:SeenItem(itemID)
    if not quality then _, _, quality, itemLevel = C_Item.GetItemInfo(itemID) end
    return quality, itemLevel
end

-- A green weapon too low to be proven by the shipped log: the row it's in,
-- by its top level. nil for anything else.
function addon:LowWeaponRow(itemID)
    if SPECIAL[itemID] or select(6, C_Item.GetItemInfoInstant(itemID)) ~= 2 then return nil end
    local quality, itemLevel = Details(itemID)
    if quality ~= 2 or not itemLevel or itemLevel >= PROVEN_WEAPON then return nil end
    return RowFor(GREEN, itemLevel)[1]
end

-- The same for an item, with what your own disenchants taught (Disenchant.lua), then its level and quality, then true when it's an
-- epic or a low green weapon whose result isn't proven on Forever. nil: can't be
-- disenchanted. nil, true: the game hasn't loaded the item yet, ask again.
function addon:ItemDisenchantOdds(itemID)
    local mine = addon:DisenchantDB()
    local learned = mine.learned[itemID]
    if NEVER[itemID] or mine.refused[itemID] or not learned and MadeByEnchanting(itemID) then return nil end
    if SPECIAL[itemID] or (learned and learned.odds) then
        local quality, itemLevel = Details(itemID)
        if not (quality and itemLevel) then return nil, true end
        -- Its own result, from a few of them: not for spending gold on yet
        if learned and learned.odds then return learned.odds, itemLevel, quality, learned.count < OWN_NEEDED end
        return SPECIAL[itemID], itemLevel, quality
    end
    local _, _, _, equipLoc, _, classID = C_Item.GetItemInfoInstant(itemID)
    if (classID ~= 2 and classID ~= 4) or NOT_GEAR[equipLoc] then return nil end
    local quality, itemLevel = Details(itemID)
    if not (quality and itemLevel) then return nil, true end
    local odds = addon:DisenchantOdds(learned and learned.level or itemLevel, quality, classID == 2)
    if not odds then return nil end
    if quality == 4 then return odds, itemLevel, quality, not EpicsProven(itemLevel) end
    local row = not learned and addon:LowWeaponRow(itemID)
    return odds, itemLevel, quality, row and not PROVEN_ROWS[row] and not addon:DisenchantWeaponsProven(row) or false
end
