local addon = _G.Goldsmith or {}

-- Where to learn a recipe, and when a craft turns yellow, green and grey
-- (Forever)
--
-- Forever's game doesn't say where a recipe comes from, and Not learned
-- yet's skill numbers were guesses (the level it turns grey, less 60). A
-- separate addon, Goldsmith Recipes, has the vanilla numbers and every
-- trainer, vendor, drop and quest (user, 2026-11-25: "I am a fan for a
-- system that doesn't require you to search the internet for the answer").
-- It's apart because its data is GPL, from the VMaNGOS database: none of it
-- goes in this addon. Without it, only what you've seen in game shows.
-- What you've seen comes first either way: Forever isn't pure vanilla.
--
-- With the What's Training? addon, places come from it (user, 2026-12-27:
-- "you can use whats training because i like we it has already. if no whats
-- training installed for some reason then default to what goldsmith has"):
-- its recipe places addon is made for Forever, new recipes included. Read
-- live, never copied or changed.
--
-- GoldsmithRecipeData = { recipes = { [recipeID] = { skill, trainers = { {
-- npcID, cost } }, items = { itemID } } }, items, npcs, quests, colors = {
-- [recipeID] = { yellow, grey } }, skill = { [recipeID] = Forever's },
-- extra = { [recipeID] = { vendor = { name, area, map, x, y }, need = what
-- unlocks it } }, teach = { [recipeID] = the item that teaches it, when it
-- can go on the AH }, bop = { [recipeID] = the item, when it binds on
-- pickup } }

local EMPTY = { recipes = {}, items = {}, npcs = {}, quests = {} }
-- Loaded the first time it's needed (LoadOnDemand), so it takes no memory
-- in retail or for someone who never looks at a recipe
local asked = false
local function Data()
    if not addon.isForever then return EMPTY end
    if not GoldsmithRecipeData and not asked then
        asked = true
        local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
        if load then pcall(load, "GoldsmithRecipes") end
    end
    return GoldsmithRecipeData or EMPTY
end
local Money = function(c) return addon:FormatMoney(c or 0) end

-- Places
--
-- The data says where an NPC stands as map (0 Eastern Kingdoms, 1
-- Kalimdor) and world x/y, from the vanilla database. The game turns that
-- into a zone and map coordinates (C_Map), in the player's language. Which
-- order the game wants the two numbers in is checked once against where
-- the player stands (the order has tripped up addons before); until then,
-- the order that lands on a zone is used.
local placeCache = {}
local order -- true: (x, y) as stored; false: swapped; nil: not known yet

local CONTINENT_NAME = { [0] = "Eastern Kingdoms", [1] = "Kalimdor" }

local function MapPos(map, a, b, uiMapID)
    if not (C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
    local ok, mapID, pos = pcall(C_Map.GetMapPosFromWorldPos, map, CreateVector2D(a, b), uiMapID)
    if ok and mapID and pos then
        local x, y = pos:GetXY()
        if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return mapID, x, y end
    end
end

local function LearnOrder()
    if order ~= nil or not (UnitPosition and C_Map and C_Map.GetBestMapForUnit) then return end
    local a, b, _, instance = UnitPosition("player")
    local here = C_Map.GetBestMapForUnit("player")
    local pos = here and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(here, "player")
    if not (a and pos) then return end
    local px, py = pos:GetXY()
    for _, try in ipairs({ true, false }) do
        local m, x, y = MapPos(instance, try and a or b, try and b or a, here)
        if m and math.abs(x - px) < 0.02 and math.abs(y - py) < 0.02 then
            order = try
            return
        end
    end
end

-- The zone (map info) a continent position is in
local function ZoneAt(continentMapID, x, y)
    if not (C_Map.GetMapInfoAtPosition and continentMapID) then return nil end
    local ok, info = pcall(C_Map.GetMapInfoAtPosition, continentMapID, x, y)
    if ok and info and info.mapID ~= continentMapID then return info end
end

-- { zone = "Stranglethorn Vale", mapID, x, y (0-1 in the zone) } for a
-- spot in the data, or { zone = continent name } when the game can't say
local function PlaceAt(map, wx, wy)
    local key = map .. ":" .. wx .. ":" .. wy
    if placeCache[key] then return placeCache[key] end
    LearnOrder()
    local place
    local tries = order == nil and { true, false } or { order }
    for _, try in ipairs(tries) do
        local a, b = try and wx or wy, try and wy or wx
        local continent, cx, cy = MapPos(map, a, b)
        local zone = continent and ZoneAt(continent, cx, cy)
        if zone then
            local m, x, y = MapPos(map, a, b, zone.mapID)
            place = { zone = zone.name, mapID = m or zone.mapID, x = x, y = y }
            break
        end
    end
    place = place or { zone = CONTINENT_NAME[map] or "an instance" }
    if order ~= nil or place.mapID then placeCache[key] = place end
    return place
end

-- "Stranglethorn Vale 28, 77"
local function PlaceText(place)
    if not place then return "" end
    if place.x then return string.format("%s %d, %d", place.zone, math.floor(place.x * 100 + 0.5), math.floor(place.y * 100 + 0.5)) end
    return place.zone
end

-- How far a spot is from you (yards), or nil when it's on another continent
local function YardsTo(map, wx, wy)
    if not UnitPosition then return nil end
    local a, b, _, instance = UnitPosition("player")
    if not a or instance ~= map then return nil end
    -- Stored x/y and the game's first two numbers are the same axes in
    -- either order for a distance
    return math.sqrt((a - wx) ^ 2 + (b - wy) ^ 2)
end

-- Your faction as the data writes it ("A" or "H")
local function Side()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return f == "Alliance" and "A" or (f == "Horde" and "H") or nil
end

local function Info(recipe)
    return recipe and recipe.recipeID and Data().recipes[recipe.recipeID]
end

-- The skill a recipe needs, and whether it's sure. Forever's own number
-- (GoldsmithRecipeData.skill) matched 310 of 312 seen at trainers
-- (2026-12-27). Vanilla's (a trainer's, else the recipe item's) is right
-- when the recipe turns grey where vanilla's does (187 of 187); a moved one
-- moved about as far as its grey did.
local VanillaSkill
local function KnownSkill(recipe)
    local forever = recipe and recipe.recipeID and Data().skill and Data().skill[recipe.recipeID]
    if forever then return forever, true end
    local skill = VanillaSkill(recipe)
    if not skill then return nil end
    local v = Data().colors and Data().colors[recipe.recipeID]
    if not (v and recipe.grayLevel) then return skill, false end
    return math.max(skill + recipe.grayLevel - v[2], 1), recipe.grayLevel == v[2]
end
function VanillaSkill(recipe)
    local r = Info(recipe)
    if not r then return nil end
    if r.skill and r.skill > 0 then return r.skill end
    local best
    for _, itemID in ipairs(r.items or {}) do
        local it = Data().items[itemID]
        if it and it.rank and it.rank > 0 then best = best and math.min(best, it.rank) or it.rank end
    end
    return best
end

-- Not learned yet's number: a trainer you opened, else the database's when
-- it's sure, else none. The guess from the grey level said ~270 for the tier
-- patterns, which need 300 (user, 2026-12-27: "doesn't look right it
-- shouldn't be guessing"). A recipe with no number is left out of Not
-- learned yet; a search still finds it. Only without Goldsmith Recipes is
-- the guess all there is.
local baseSkillNeeded = addon.SkillNeeded
function addon:SkillNeeded(item)
    local text, needed, exact = baseSkillNeeded(self, item)
    if exact or not (item.unlearned and item.recipe) then return text, needed, exact end
    local skill, sure = KnownSkill(item.recipe)
    if skill and sure then return tostring(skill), skill, true end
    if Data().skill then return nil end
    return text, needed, exact
end

-- Every place a recipe comes from, for your side: { kind, npc (data),
-- npcID, cost, limited, chance, levels, quest }. Trainers and vendors
-- nearest first; the other side's are left out.
local function Friendly(npc)
    local side = npc and npc[8]
    return not side or side == Side()
end

local function Distance(npc)
    return npc and YardsTo(npc[5], npc[6], npc[7]) or math.huge
end

-- What's Training's places: WhatsTraining_RecipeSourcesData = { sources = {
-- { kind, id, name, side, places = { { area, map, pins = { x, y, ... } (0-100),
-- areaWaypoints = { x, y } (0-1) } } } }, recipes = { [recipeID] = { trainers,
-- vendors, drops, quests, other } } }, the lists pointing into sources
local wtAsked = false
local function WhatsTraining()
    if not addon.isForever then return nil end
    if not WhatsTraining_RecipeSourcesData and not wtAsked then
        wtAsked = true
        local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
        if load then pcall(load, "WhatsTraining_RecipeSources") end
    end
    local d = WhatsTraining_RecipeSourcesData
    return type(d) == "table" and type(d.recipes) == "table" and type(d.sources) == "table" and d or nil
end

function addon:HasWhatsTraining() return WhatsTraining() ~= nil end

-- An NPC's side by name, "Alliance" or "Horde"; nil when it's neutral,
-- unknown, or both sides have one of that name
local npcSides
function addon:NpcFaction(name)
    if not npcSides then
        npcSides = {}
        local function Add(who, side)
            side = side and (side:sub(1, 1) == "A" and "Alliance" or "Horde") or false
            if not who then return end
            if npcSides[who] ~= nil and npcSides[who] ~= side then side = false end
            npcSides[who] = side
        end
        for _, npc in pairs(Data().npcs or {}) do Add(npc[1], npc[8]) end
        local d = WhatsTraining()
        for _, s in pairs(d and d.sources or {}) do
            if s.kind == "npc" then Add(s.name, s.side) end
        end
    end
    return name and npcSides[name] or nil
end

-- Dungeons and raids by area, as the map GetRealZoneText names: the game
-- gave no name for Blackrock Depths' area, so a recipe sold there said
-- "vendor in ?" (user's screen, 2026-12-28)
local DUNGEON_MAP = {
    [721] = 90, [796] = 189, [1477] = 109, [1581] = 36, [1583] = 229, [1584] = 230, [1585] = 230, [1977] = 309,
    [2017] = 329, [2057] = 289, [2557] = 429, [2677] = 469, [2717] = 409, [3428] = 531, [3429] = 509, [3456] = 533,
}
local function AreaName(area)
    local name = area and C_Map.GetAreaInfo and C_Map.GetAreaInfo(area)
    if name and name ~= "" then return name end
    local map = area and DUNGEON_MAP[area]
    if not map then return nil end
    name = GetRealZoneText and GetRealZoneText(map)
    return name and name ~= "" and name or "a dungeon"
end

-- Yards to a spot on a zone map, huge when it's on another continent
local function MapYards(place)
    if not (place.x and UnitPosition and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return math.huge end
    local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, place.mapID, CreateVector2D(place.x, place.y))
    if not (ok and continent and pos) then return math.huge end
    return YardsTo(continent, pos:GetXY()) or math.huge
end

-- One of its sources as { name, place }, at its nearest spot, or nil when
-- it's the other side's
local function WTSource(d, index)
    local s = d.sources[index]
    if not s then return nil end
    local side = Side()
    if s.side and side and s.side:sub(1, 1) ~= side then return nil end
    local best, bestYards
    for _, p in ipairs(s.places or {}) do
        local info = p.map and C_Map.GetMapInfo and C_Map.GetMapInfo(p.map)
        local place = { zone = AreaName(p.area) or (info and info.name) or "?", mapID = p.map }
        if p.pins and p.pins[2] then place.x, place.y = p.pins[1] / 100, p.pins[2] / 100
        elseif p.areaWaypoints and p.areaWaypoints[2] then place.x, place.y = p.areaWaypoints[1], p.areaWaypoints[2] end
        if not place.mapID then place.x, place.y = nil, nil end
        local yards = MapYards(place)
        if not best or yards < bestYards then best, bestYards = place, yards end
    end
    return { name = s.name or "?", place = best or { zone = "?" }, yards = bestYards or math.huge, npcID = s.kind == "npc" and s.id or nil }
end

local DROP_HOW = { fishing = "Fishing", pickpocket = "Pickpocket", container = "Container", object = "Object" }

-- Same list as Sources, from What's Training. Prices come from Goldsmith
-- Recipes when it has that vendor or trainer: What's Training has none.
local function WTSources(recipe, r)
    local d = WhatsTraining()
    local w = d and recipe and recipe.recipeID and d.recipes[recipe.recipeID]
    if type(w) ~= "table" then return nil end
    local list, cost, limited = {}, {}, {}
    for _, t in ipairs(r and r.trainers or {}) do cost[t[1]] = t[2] end
    for _, itemID in ipairs(r and r.items or {}) do
        local it = Data().items[itemID]
        for _, v in ipairs(it and it.vendors or {}) do cost[v[1]], limited[v[1]] = it.price, v[2] end
    end
    local function Add(kind, indexes, fields)
        local found = {}
        for _, index in ipairs(indexes or {}) do
            local s = WTSource(d, index)
            if s then
                s.kind, s.cost = kind, s.npcID and cost[s.npcID]
                -- One in stock at Saenorion, already sold (user, 2026-12-27)
                s.limited = kind == "vendor" and s.npcID and limited[s.npcID] or nil
                for k, v in pairs(fields or {}) do s[k] = v end
                table.insert(found, s)
            end
        end
        table.sort(found, function(a, b)
            if a.yards ~= b.yards then return a.yards < b.yards end
            return a.name < b.name
        end)
        for i, s in ipairs(found) do
            s.more = kind == "trainer" and i == 1 and #found - 1 or nil
            table.insert(list, s)
        end
    end
    Add("trainer", w.trainers)
    Add("vendor", w.vendors)
    for _, q in ipairs(w.quests or {}) do
        for _, a in ipairs(q.alternatives or {}) do
            local mine = not a.sides or #a.sides == 0
            for _, side in ipairs(a.sides or {}) do mine = mine or side:sub(1, 1) == Side() end
            if mine then
                local quest = { q.name or "a quest", a.level or q.level }
                Add("quest", a.starts, { quest = quest })
                if not (a.starts and a.starts[1]) then table.insert(list, { kind = "quest", quest = quest }) end
            end
        end
    end
    for _, drop in ipairs(w.drops or {}) do
        local how = DROP_HOW[drop.method or drop.category] or "Drop"
        if drop.sources and drop.sources[1] then
            Add("drop", drop.sources, { how = how })
        elseif drop.category == "world" and drop.levels then
            table.insert(list, { kind = "world", levels = drop.levels })
        else
            local zone = AreaName(drop.area) or (drop.instance and GetRealZoneText and GetRealZoneText(drop.instance))
            if zone and zone ~= "" then table.insert(list, { kind = "zone", how = how, zone = zone }) end
        end
    end
    for tag, a in pairs(w.acquisition or {}) do
        if tag == "world_object" then
            local objects = {}
            for _, o in ipairs(a) do table.insert(objects, o.source) end
            Add("drop", objects, { how = "Object" })
        elseif tag == "crafted" and a.item then
            table.insert(list, { kind = "crafted", name = d.itemNames and d.itemNames[a.item] or addon:KnownItemName(a.item) })
        end
    end
    -- Listed, but with nothing it can name: Goldsmith's own data may
    if #list == 0 and not (w.trainers or w.vendors or w.quests) then return nil end
    return list
end

local function Sources(recipe)
    local r = Info(recipe)
    local fromWT = WTSources(recipe, r)
    if fromWT then return fromWT, r, true end
    local extra = recipe and recipe.recipeID and Data().extra and Data().extra[recipe.recipeID]
    local v = extra and extra.vendor
    if v then
        return { { kind = "vendor", name = v.name, place = { zone = AreaName(v.area) or "?", mapID = v.map, x = v.x, y = v.y } } }, r, false, true
    end
    if not r then return nil end
    local list = {}
    local trainers = {}
    for _, t in ipairs(r.trainers or {}) do
        local npc = Data().npcs[t[1]]
        if npc and Friendly(npc) then table.insert(trainers, { kind = "trainer", npc = npc, npcID = t[1], cost = t[2] }) end
    end
    table.sort(trainers, function(a, b) return Distance(a.npc) < Distance(b.npc) end)
    for i, t in ipairs(trainers) do
        t.more = i == 1 and (#trainers - 1) or nil
        table.insert(list, t)
    end
    for _, itemID in ipairs(r.items or {}) do
        local it = Data().items[itemID]
        if it then
            local vendors = {}
            for _, v in ipairs(it.vendors or {}) do
                local npc = Data().npcs[v[1]]
                if npc and Friendly(npc) then
                    table.insert(vendors, { kind = "vendor", npc = npc, npcID = v[1], cost = it.price, limited = v[2], item = it })
                end
            end
            table.sort(vendors, function(a, b) return Distance(a.npc) < Distance(b.npc) end)
            for _, v in ipairs(vendors) do table.insert(list, v) end
            for _, q in ipairs(it.quests or {}) do
                local quest = Data().quests[q]
                if quest then
                    local giver = quest[4] and Data().npcs[quest[4]]
                    if not giver or Friendly(giver) then
                        table.insert(list, { kind = "quest", quest = quest, npc = giver, npcID = quest[4], item = it })
                    end
                end
            end
            for _, d in ipairs(it.drops or {}) do
                local npc = Data().npcs[d[1]]
                if npc then table.insert(list, { kind = "drop", npc = npc, npcID = d[1], chance = d[2], item = it }) end
            end
            if it.world then table.insert(list, { kind = "world", levels = it.world, item = it }) end
        end
    end
    return list, r
end

local function SpotOf(s)
    return s.place or (s.npc and PlaceAt(s.npc[5], s.npc[6], s.npc[7]))
end
local function Place(npc)
    return npc and PlaceAt(npc[5], npc[6], npc[7])
end

-- "Krunn, Orgrimmar 73, 45"
local function NpcText(npc)
    if not npc then return "?" end
    return npc[1] .. ", " .. PlaceText(Place(npc))
end

local function SourceText(s)
    if s.place then return s.name .. ", " .. PlaceText(s.place) end
    return NpcText(s.npc)
end

local function Chance(c)
    if not c then return "" end
    if c >= 1 then return string.format("%d%%", math.floor(c + 0.5)) end
    return string.format("%.1f%%", c)
end

local LINES = 4

-- Lines for the Crafts hover. Returns true when it said something, so
-- Crafts' own "not seen anywhere" note is left out.
function addon:RecipeWhereToLearn(tooltip, recipe, seenInGame)
    local list, _, fromWT, checked = Sources(recipe)
    if not list then
        if Data() ~= EMPTY and recipe and recipe.recipeID and recipe.recipeID > 100000 then
            if not seenInGame then tooltip:AddLine("Where to learn it", 1, 1, 1) end
            tooltip:AddLine("Nobody has recorded where yet.", 0.6, 0.6, 0.6, true)
            return true
        end
        return false
    end
    if #list == 0 then
        if not seenInGame then tooltip:AddLine("Where to learn it", 1, 1, 1) end
        tooltip:AddLine("Only the other faction can get it.", 1, 0.6, 0.2, true)
        return true
    end
    tooltip:AddLine(seenInGame and (fromWT and "Also, from What's Training" or (checked and "Also" or "Also, from the vanilla database")) or "Where to learn it", 1, 1, 1)
    local function Pair(left, right, rr, rg, rb)
        tooltip:AddDoubleLine("    " .. left, right or "", 0.8, 0.8, 0.8, rr or 1, rg or 1, rb or 1)
    end
    local shown = 0
    for _, s in ipairs(list) do
        if shown >= LINES then break end
        shown = shown + 1
        if s.kind == "trainer" then
            Pair("Trainer: " .. SourceText(s), s.cost and s.cost > 0 and Money(s.cost) or (fromWT and "" or "free"))
        elseif s.kind == "vendor" then
            Pair("Vendor: " .. SourceText(s), (s.cost and Money(s.cost) or "") .. (s.limited and " · limited stock" or ""))
        elseif s.kind == "quest" then
            Pair("Quest: " .. s.quest[1] .. ((s.npc or s.place) and (", from " .. SourceText(s)) or ""), s.quest[2] and ("level " .. s.quest[2]) or "")
        elseif s.kind == "drop" then
            Pair((s.how or "Drop") .. ": " .. SourceText(s), Chance(s.chance))
        elseif s.kind == "zone" then
            Pair(s.how .. ": " .. s.zone)
        elseif s.kind == "crafted" then
            Pair("Crafted: " .. s.name)
        elseif s.kind == "world" then
            Pair(string.format("World drop, from mobs level %d-%d", s.levels[1], s.levels[2]), "rare", 0.6, 0.6, 0.6)
        end
    end
    -- What unlocks it (user, 2026-12-27: the tier patterns)
    local extra = Data().extra and Data().extra[recipe.recipeID]
    if extra and extra.need and not (Data().needs and Data().needs[recipe.recipeID]) then tooltip:AddLine("    Needs: " .. extra.need, 1, 0.6, 0.2, true) end
    local trainer = list[1].kind == "trainer" and list[1]
    if trainer and trainer.more and trainer.more > 0 then
        tooltip:AddLine(string.format("    and %d more trainers", trainer.more), 0.6, 0.6, 0.6)
    elseif #list > shown then
        tooltip:AddLine(string.format("    and %d more", #list - shown), 0.6, 0.6, 0.6)
    end
    local item = list[1].item
    if item and item.faction and item.faction ~= Side() then
        tooltip:AddLine(item.faction == "A" and "Only the Alliance can learn it." or "Only the Horde can learn it.", 1, 0.6, 0.2, true)
    end
    if not fromWT and not checked then
        tooltip:AddLine("From the vanilla database; Forever may differ.", 0.5, 0.5, 0.5, true)
    elseif not seenInGame then
        tooltip:AddLine("From What's Training.", 0.5, 0.5, 0.5, true)
    end
    return true
end

-- Whether the item that teaches it binds when picked up, so only the
-- character who gets it can learn it (user, 2026-12-28: "it needs to show if
-- a recipe is BoP or not"). nil when no item teaches it, or nobody knows.
function addon:RecipeBinds(recipe)
    local id = addon.isForever and recipe and recipe.recipeID
    if not id then return nil end
    if Data().bop and Data().bop[id] then return true end
    if Data().teach and Data().teach[id] then return false end
end

-- What a recipe costs on the AH, and how many sold crafts pay for it (user,
-- 2026-12-27: "is any of this the price of the recipe on the AH?"):
-- "1g 20s, pays off after 4 sold". nil when none is listed.
function addon:RecipeOnAHText(recipe, profit)
    if not (addon.isForever and recipe and recipe.recipeID) then return nil end
    local best
    local function Try(itemID)
        local price = addon:GetListingPrice(itemID)
        if price and price > 0 and (not best or price < best) then best = price end
    end
    Try(Data().teach and Data().teach[recipe.recipeID])
    local r = Info(recipe)
    for _, itemID in ipairs(r and r.items or {}) do Try(itemID) end
    if not best then return nil end
    if not (profit and profit > 0) then return Money(best) end
    return string.format("%s, pays off after %s sold", Money(best), addon:FormatCount(math.ceil(best / profit)))
end

-- After the row's name: "trainer in Orgrimmar", "vendor in Tanaris",
-- "world drop", "drop: Moam", "quest"
function addon:RecipeSourceShort(recipe)
    local list = Sources(recipe)
    local s = list and list[1]
    if not s then return nil end
    if s.kind == "trainer" or s.kind == "vendor" then
        local place = SpotOf(s)
        return s.kind .. " in " .. (place and place.zone or "?") .. (s.limited and " · limited" or "")
    elseif s.kind == "drop" then
        return (s.how or "Drop"):lower() .. ": " .. (s.name or s.npc[1])
    elseif s.kind == "zone" then
        return s.how:lower() .. " in " .. s.zone
    elseif s.kind == "crafted" then
        return "crafted"
    elseif s.kind == "world" then
        return "world drop"
    elseif s.kind == "quest" then
        return "quest"
    end
end

-- The place to pin: the first source with an NPC on the map
local function PinTarget(recipe)
    local list = Sources(recipe)
    for _, s in ipairs(list or {}) do
        if s.npc or s.place then
            local place = SpotOf(s)
            if place and place.mapID and place.x then return s, place end
        end
    end
end

function addon:CanPinRecipe(recipe)
    return PinTarget(recipe) ~= nil
end

function addon:PinRecipe(recipe, charKey)
    local s, place = PinTarget(recipe)
    if not s then return false end
    -- Before the trip, not at the vendor
    for _, e in ipairs(addon:LearnNeeds(recipe, charKey) or {}) do
        if e.ok == false and not e.info then
            addon:Notify("loss", "%s %s.", e.favor and "Not enough yet:" or "You can't learn it yet: needs", e.text)
        elseif e.unsure then
            addon:Notify("info", "Check first: needs %s.", (e.text:gsub("^More ", "more ")))
        end
    end
    return addon:SetVendorWaypoint({ mapID = place.mapID, x = place.x, y = place.y, zone = place.zone, name = s.name or s.npc[1] })
end

-- What else a recipe takes: reputation, a specialization, a quest,
-- Merchant's Favor (user, 2026-12-27: "i can't tell if im going to a vendor
-- to be disappointed that i don't have the rep"). GoldsmithRecipeData.needs
-- = { [recipeID] = { rep = { factionID, level, ... } (either one), spec =
-- spellID, quest = questID, favor, open (also a drop, a trainer or on the
-- AH, so nothing locks it), unsure (more the game can't be asked) } }.
--
-- The game only says it for the character you're on, so each one's is saved
-- (GoldsmithDB.characters[key].learnNeeds = { rep = { [factionID] = level },
-- spec, quest = { [id] = true / false }, favor }).
local REPS = { 59, 92, 93, 529, 576, 609, 2586, 2587, 2740, 2747, 2758, 2765, 2787 }
local SPECS = { 9787, 9788, 10656, 10658, 10660, 17039, 17040, 17041, 20219, 20222 }
local QUESTS = { 96344 }
local FAVOR = 3402
-- The trade companies: only your side's can be earned
local COMPANY = { [2586] = "A", [2587] = "H" }

local function Ask(fn, ...)
    if not fn then return nil end
    local ok, value = pcall(fn, ...)
    if not ok or (issecretvalue and issecretvalue(value)) then return nil end
    return value
end

local function ReadLearnNeeds()
    local c = addon.isForever and GoldsmithDB and addon.charKey and GoldsmithDB.characters and GoldsmithDB.characters[addon.charKey]
    if not c then return end
    local saved = c.learnNeeds or { rep = {}, spec = {}, quest = {} }
    if C_Reputation and C_Reputation.GetFactionDataByID then
        for _, id in ipairs(REPS) do
            local f = Ask(C_Reputation.GetFactionDataByID, id)
            local level = type(f) == "table" and f.reaction
            if level and not (issecretvalue and issecretvalue(level)) then saved.rep[id] = level
            -- Not met yet: the game has nothing on it
            elseif not saved.rep[id] then saved.rep[id] = 0 end
        end
    end
    for _, id in ipairs(SPECS) do
        local known = Ask(C_SpellBook and C_SpellBook.IsSpellKnown, id)
        if not known then known = Ask(IsPlayerSpell, id) end
        saved.spec[id] = known == true
    end
    for _, id in ipairs(QUESTS) do
        saved.quest[id] = Ask(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted, id) == true
    end
    local favor = Ask(C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo, FAVOR)
    if type(favor) == "table" and type(favor.quantity) == "number" then saved.favor = favor.quantity end
    c.learnNeeds = saved
end

do
    local pending = false
    local frame = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_FACTION", "SKILL_LINES_CHANGED", "QUEST_TURNED_IN", "CURRENCY_DISPLAY_UPDATE" }) do
        pcall(frame.RegisterEvent, frame, event)
    end
    frame:SetScript("OnEvent", function()
        if pending or not addon.isForever then return end
        pending = true
        C_Timer.After(2, function()
            pending = false
            pcall(ReadLearnNeeds)
        end)
    end)
end

local function LevelName(level)
    return _G["FACTION_STANDING_LABEL" .. level] or ({ [5] = "Friendly", [6] = "Honored", [7] = "Revered", [8] = "Exalted" })[level] or ("level " .. level)
end

-- What it takes for this character: { { text, short, ok = true / false / nil
-- (not known yet), info = true (never locks it) } }. Merchant's Favor
-- counts: Frenzy Potion, 45 of it with none, was in Can learn (user's
-- screen, 2026-12-27), and whether something
-- locks it: true, false, or nil when that isn't known
function addon:LearnNeeds(recipe, charKey)
    local n = recipe and recipe.recipeID and Data().needs and Data().needs[recipe.recipeID]
    if not n then return nil, false end
    local c = GoldsmithDB.characters[charKey or addon.charKey]
    local saved = c and c.learnNeeds
    local extra = Data().extra and Data().extra[recipe.recipeID]
    local list = {}
    if n.rep then
        local names, met, best, short = {}, false, nil, nil
        local side = c and c.faction and c.faction:sub(1, 1) or Side()
        for i = 1, #n.rep, 2 do
            local id, level = n.rep[i], n.rep[i + 1]
            if not COMPANY[id] or COMPANY[id] == side then
                local f = C_Reputation and Ask(C_Reputation.GetFactionDataByID, id)
                table.insert(names, LevelName(level) .. " with " .. (type(f) == "table" and f.name or Data().factions[id] or "a faction"))
                short = short or LevelName(level)
                local have = saved and saved.rep[id]
                if have and have >= level then met = true end
                if have and have > 0 then best = math.max(best or 0, have) end
            end
        end
        if #names > 0 then
            local ok = nil
            if saved then ok = met end
            local text = table.concat(names, " or ")
            if ok == false and best then text = text .. " (now " .. LevelName(best) .. ")" end
            table.insert(list, { text = text, short = short, ok = ok, info = n.open })
        end
    end
    if n.quest then
        local done = nil
        if saved then done = saved.quest[n.quest] == true end
        table.insert(list, { text = "the quest " .. (Ask(C_QuestLog and C_QuestLog.GetTitleForQuestID, n.quest) or "Friendly Advice"),
            short = "a quest", ok = done, info = n.open })
    end
    if n.unsure and extra then table.insert(list, { text = extra.need, short = "more rep", unsure = true }) end
    if n.spec then
        local name = Ask(C_Spell and C_Spell.GetSpellName, n.spec) or "a specialization"
        local has = nil
        if saved then has = saved.spec[n.spec] == true end
        table.insert(list, { text = name, short = name, ok = has })
    end
    if n.favor then
        local ok = nil
        if saved and saved.favor then ok = saved.favor >= n.favor end
        table.insert(list, { text = n.favor .. " Merchant's Favor" .. (saved and saved.favor and (" (you have " .. saved.favor .. ")") or ""),
            short = n.favor .. " Favor", ok = ok, info = n.open, favor = true })
    end
    local locked = false
    for _, e in ipairs(list) do
        if not e.info then
            if e.ok == false then locked = true
            elseif e.ok == nil and locked == false then locked = nil end
        end
    end
    return list, locked
end

-- After "Needs 275" on the row, red: " Needs Honored". Only what's missing.
function addon:LearnNeedsLabel(recipe, charKey)
    for _, e in ipairs(addon:LearnNeeds(recipe, charKey) or {}) do
        if e.ok == false and not e.info then return addon:Colorize("  Needs " .. e.short, "loss") end
        if e.unsure then return addon:Colorize("  Needs " .. e.short, "warning") end
    end
    return ""
end

-- The hover's lines, green when met, red when not
function addon:AddLearnNeedLines(tooltip, recipe, charKey)
    local list = addon:LearnNeeds(recipe, charKey)
    if not list or #list == 0 then return end
    local open, unknown = false, false
    for _, e in ipairs(list) do
        local color = e.ok and "profit" or (e.ok == false and "loss") or (e.unsure and "warning") or "muted"
        local r, g, b = addon:Color(color)
        tooltip:AddLine((e.favor and "Costs " or "Needs ") .. e.text, r, g, b, true)
        open = open or (e.info and e.ok ~= true)
        unknown = unknown or (e.ok == nil and not e.unsure)
    end
    if open then tooltip:AddLine("Only at that vendor. You can also get it another way.", 0.6, 0.6, 0.6, true) end
    if unknown then
        local c = GoldsmithDB.characters[charKey or addon.charKey]
        tooltip:AddLine("Log in on " .. (c and c.name or "that character") .. " once to check these.", 0.6, 0.6, 0.6, true)
    end
end

-- A recipe item's hover (Plans: Heavy Mithril Helm): what crafting it pays
-- today (user, 2026-11-28, browsing Recipes at the AH: "when i hover a
-- recipe can it also show the profit to craft now?"). The database says
-- which recipe an item teaches (Goldsmith Recipes); the materials come from your profession
-- window (GoldsmithDB.recipes, or .unlearned), so a recipe never seen
-- there shows nothing. Costed as the crafted item's own hover is, with
-- the stats of who'd make it: whoever knows it, else you if you can learn
-- it, else a character who can.
--
-- Recipes Forever added aren't in the database (user, 2026-12-22: Pattern:
-- Supple Scorpid Bracers showed only its AH price, Runic Leather Bracers
-- its craft lines). For those, the recipe item's name without "Pattern: "
-- is the name of what it makes, found among the recipes your profession
-- windows have shown, by what it makes or by the recipe's own name, with
-- no colons (user, 2026-12-22: "Recipe: Transmute Legionite" teaches
-- "Transmute: Legionite", which makes Legionite Bar). The name list is
-- made again on a miss, at most every few seconds, for recipes seen since.
local byItem, byItemFrom
local byName, byNameAt = nil, -100
local function NameKey(text)
    return (text:lower():gsub(":", ""):gsub("%s+", " "))
end
local function RecipeIDByName(itemID)
    local classID = select(6, C_Item.GetItemInfoInstant(itemID))
    if classID ~= 9 then return nil end -- not a recipe item
    local name = C_Item.GetItemNameByID(itemID)
    local made = name and name:match("^[^:]+:%s*(.+)$")
    if not made then return nil end
    made = NameKey(made)
    if not (byName and byName[made]) and GetTime() - byNameAt > 5 then
        byName, byNameAt = {}, GetTime()
        -- Known last, so one you know wins a name both lists have
        for _, list in ipairs({ GoldsmithDB.unlearned or {}, GoldsmithDB.recipes or {} }) do
            for recipeID, r in pairs(list) do
                if r.outputItemID then
                    if r.outputName then byName[NameKey(r.outputName)] = recipeID end
                    if r.name then byName[NameKey(r.name)] = recipeID end
                end
            end
        end
    end
    return byName and byName[made]
end

local function RecipeForItem(itemID)
    if not byItem or byItemFrom ~= Data() then
        byItem, byItemFrom = {}, Data()
        for recipeID, r in pairs(Data().recipes) do
            for _, id in ipairs(r.items or {}) do byItem[id] = byItem[id] or recipeID end
        end
    end
    local recipeID = byItem[itemID] or RecipeIDByName(itemID)
    if not recipeID then return nil end
    local known = GoldsmithDB.recipes and GoldsmithDB.recipes[recipeID]
    if known then return known, addon:GetCrafter(recipeID) or addon.charKey end
    local recipe = GoldsmithDB.unlearned and GoldsmithDB.unlearned[recipeID]
    if not recipe then return nil end
    local learners = recipe.learners or {}
    if learners[addon.charKey] then return recipe, addon.charKey end
    for _, key in ipairs(addon:Keys(learners)) do
        if GoldsmithDB.characters[key] and addon:IsCharacterIncluded(key) then return recipe, key end
    end
    return recipe, addon.charKey
end

local function RecipeHover(tooltip, data)
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    if not (addon.isForever and GoldsmithDB and addon.ledger and data and data.id) then return end
    if addon:Setting("tooltips") == "off" then return end
    local recipe, who = RecipeForItem(data.id)
    if not (recipe and recipe.outputItemID) then return end
    -- The crafted item's numbers as a trainer's hover gives them: cost,
    -- profit, AH, vendor, disenchanted, sold per day (user, 2026-12-20, at
    -- the AH's patterns: "i need the data on the item as if i were hovering
    -- the item"; only cost and profit showed)
    addon:AddRecipePayLines(tooltip, recipe.outputItemID, recipe, who)
end

-- Skill-up colours: when a craft turns yellow, green and grey (user,
-- 2026-12-02: "goldsmith should tell me when a craft will go yellow or
-- green"). The game only says the colour now and the level it turns grey
-- (maxTrivialLevel). Sure numbers, best first: a colour change seen in
-- game, at the skill it happened; Forever's grey; vanilla's yellow when
-- Forever's grey matches vanilla's. Forever moved about half the recipes
-- (Tuxedo Jacket grey 295 -> 185): then yellow keeps vanilla's distance
-- below grey, marked ~ until seen. Green is halfway between yellow and
-- grey, as the game counts it. Saved in GoldsmithDB.skillColors.
local function ColorsDB()
    local db, lab = GoldsmithDB, GoldsmithDB.lab or {}
    -- Seen while the user ran the lab build: carried over once
    db.skillColors = db.skillColors or lab.skillColors or {}
    db.skillSeen = db.skillSeen or lab.skill or {}
    return db.skillColors, db.skillSeen
end

local lastSeen = {} -- [recipeID] = { difficulty, skill }, this session
local greyRead = {} -- recipes whose grey was read this session

local function ReadOpenProfession()
    if not (addon.isForever and GoldsmithDB and GoldsmithDB.recipes and addon.char and addon.charKey) then return end
    if addon.IsOwnProfessionWindow and not addon:IsOwnProfessionWindow() then return end
    local okP, prof = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
    if not (okP and type(prof) == "table" and prof.professionName) then return end
    local skill = prof.skillLevel
    -- No skillLevel in this client: the game's profession list
    if not skill and GetProfessions and GetProfessionInfo then
        for _, index in pairs({ GetProfessions() }) do
            local name, _, level = GetProfessionInfo(index)
            if name == prof.professionName then skill = level end
        end
    end
    if not skill then return end
    local colors, skills = ColorsDB()
    skills[addon.charKey] = skills[addon.charKey] or {}
    skills[addon.charKey][prof.professionName] = skill
    local okI, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if not okI or type(ids) ~= "table" then return end
    for _, id in ipairs(ids) do
        if GoldsmithDB.recipes[id] or (GoldsmithDB.enchants and GoldsmithDB.enchants[id]) then
            local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, id)
            if ok and type(info) == "table" and info.learned then
                local d = info.relativeDifficulty
                local grey = info.maxTrivialLevel
                -- Not a grey that's already passed while it still gives skill
                -- (Enchant Bracer - Inferior Stamina said 25)
                if not greyRead[id] and grey and grey > 0 and (d == 3 or grey > skill) then
                    greyRead[id] = true
                    colors[id] = colors[id] or {}
                    colors[id].grey = grey
                end
                -- A colour change one point after the last reading: it
                -- changes at exactly this skill
                local prev = lastSeen[id]
                if prev and d and prev[1] and d == prev[1] + 1 and skill == prev[2] + 1 then
                    colors[id] = colors[id] or {}
                    if d == 1 then colors[id].yellow = skill
                    elseif d == 2 then colors[id].green = skill
                    elseif d == 3 then colors[id].grey = skill end
                end
                lastSeen[id] = { d, skill }
            end
        end
    end
end

do
    local pending = false
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("TRADE_SKILL_SHOW")
    frame:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
    frame:SetScript("OnEvent", function()
        if pending then return end
        pending = true
        C_Timer.After(0.3, function()
            pending = false
            pcall(ReadOpenProfession)
        end)
    end)
end

-- { yellow, green, grey, ySure, gSure, greySure }, or nil when nothing's known
function addon:SkillLevels(recipe)
    local id = recipe and recipe.recipeID
    if not id then return nil end
    local seen = ColorsDB()[id] or {}
    local v = Data().colors and Data().colors[id]
    local grey = seen.grey or recipe.grayLevel
    local greySure = grey ~= nil
    local yellow, ySure
    if v then
        grey = grey or v[2]
        yellow = grey - (v[2] - v[1])
        ySure = greySure and grey == v[2]
    end
    if seen.yellow then yellow, ySure = seen.yellow, true end
    if not grey then return nil end
    local L = { yellow = yellow, grey = grey, ySure = ySure, greySure = greySure }
    if yellow then
        L.green, L.gSure = math.floor((yellow + grey) / 2), ySure and greySure
    end
    if seen.green then L.green, L.gSure = seen.green, true end
    return L
end

-- The skill to count from: the profession window's last reading, or the
-- character's saved one, whichever is higher (skill only goes up)
local function SkillOf(charKey, profession)
    local _, skills = ColorsDB()
    local lab = skills[charKey] and skills[charKey][profession]
    local c = GoldsmithDB.characters[charKey]
    local p = c and c.professions and c.professions[profession]
    local saved = p and p.skill
    if lab and saved then return math.max(lab, saved) end
    return lab or saved
end

-- Chance of a point at skill k: orange always, then (grey - k) / (grey - yellow)
local function PointChance(k, L)
    if k < L.yellow then return 1 end
    if k >= L.grey then return 0 end
    return math.min(1, (L.grey - k) / (L.grey - L.yellow))
end

-- Lines in the Crafts hover (Crafts.lua CraftTooltip / EnchantTooltip)
function addon:AddSkillUpLines(tooltip, item)
    if not addon.isForever or not item or item.salvage then return end
    local recipe = item.recipe
    local L = addon:SkillLevels(recipe)
    -- Nothing without a yellow to count to: grey alone didn't help (user,
    -- 2026-12-02: "if there is no way to do the prediction ... leave it out")
    if not (L and L.yellow) then return end
    local skill = recipe.profession and SkillOf(item.charKey or addon.charKey, recipe.profession)
    -- Nothing once it can't give a point: grey, or the profession at its
    -- cap (user, 2026-12-26)
    if skill and skill >= L.grey then return end
    local c = GoldsmithDB.characters[item.charKey or addon.charKey]
    local p = c and c.professions and recipe.profession and c.professions[recipe.profession]
    if skill and p and p.maxSkill and p.maxSkill > 0 and skill >= p.maxSkill then return end
    tooltip:AddLine(" ")
    tooltip:AddDoubleLine("Skill-ups", skill and (recipe.profession .. " " .. skill) or "", 1, 1, 1, 0.8, 0.8, 0.8)
    local function Row(label, value, sure, r, g, b)
        if value then tooltip:AddDoubleLine("    " .. label, (sure and "" or "~") .. value, r, g, b, r, g, b) end
    end
    Row("Yellow at", L.yellow, L.ySure, 1, 1, 0)
    Row("Green at", L.green, L.gSure, 0.25, 0.75, 0.25)
    Row("Grey at", L.grey, L.greySure, 0.6, 0.6, 0.6)
    -- How many crafts: only for one you can make now
    if skill and not item.unlearned and L.yellow and L.green and L.grey > L.yellow then
        local text
        local about = (L.ySure and L.greySure) and "" or "About "
        if skill < L.yellow then
            local n = L.yellow - skill
            text = string.format("%s%d %s to yellow", about, n, n == 1 and "craft" or "crafts")
        elseif skill < L.green then
            local n = 0
            for k = skill, L.green - 1 do n = n + 1 / PointChance(k, L) end
            text = string.format("About %d crafts to green", math.floor(n + 0.5))
        elseif skill < L.grey then
            local n = 1 / PointChance(skill, L)
            text = string.format("About %s crafts a point", n < 10 and string.format("%.1f", n) or string.format("%d", math.floor(n + 0.5)))
        end
        if text then tooltip:AddLine("    " .. text, 1, 1, 1) end
    end
    local note
    if not L.greySure then
        note = "~ from vanilla. Open the profession for Forever's numbers."
    elseif not (L.ySure and L.gSure) then
        note = "~ Forever moved this recipe: a guess until it changes colour."
    end
    -- With Ctrl, as the other explanations (user, 2026-12-26)
    if note then addon:Explain(tooltip, "    " .. note) end
end

-- After Goldsmith's own item lines (registered in InitializePricing), so
-- the recipe item's AH price comes first and the craft lines after it
if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    local baseInitializePricing = addon.InitializePricing
    function addon:InitializePricing(...)
        baseInitializePricing(self, ...)
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            addon:TooltipBegin(tooltip)
            RecipeHover(tooltip, data)
            addon:TooltipEnd(tooltip)
        end)
    end
end

-- A trainer's recipe hover: what it pays before you learn it (user,
-- 2026-12-20: Nightscape Headband cost 35s and disenchants for 45s, known
-- only once learned; "it would be nice to know ahead of time before
-- learning a recipe ... cost to craft, AH price, vendor price, and DE
-- price. I'm always asking that question"). The trainer's hover isn't an
-- item hover Goldsmith's lines join, so they're added here, for you (who's
-- at the trainer). Materials come from your profession window
-- (GoldsmithDB.recipes or .unlearned): one never seen there shows nothing.
-- Enchants make no item: nothing for them yet.
local function RecipeForOutput(itemID)
    for _, list in ipairs({ GoldsmithDB.recipes or {}, GoldsmithDB.unlearned or {} }) do
        for _, r in pairs(list) do
            if r.outputItemID == itemID then return r end
        end
    end
end

-- recipe, who: the recipe and whose stats (default: the one that makes
-- itemID, and you)
function addon:AddRecipePayLines(tooltip, itemID, recipe, who)
    recipe = recipe or (itemID and RecipeForOutput(itemID))
    if not recipe then return false end
    who = who or addon.charKey
    local info
    addon:WithCharacter(who, function() info = addon:GetRecipeProfit(recipe, itemID) end)
    if not (info and info.cost and info.cost > 0) then return false end
    local M = function(c) return addon:FormatMoney(c) end
    addon:TooltipLine(tooltip, "cost to craft", M(info.cost) .. (info.partial and "+" or "") .. " each", 1, 1, 1, 1, 1, 1)
    -- What one makes each way, after the AH cut; the profit goes by the
    -- best of them (DisenchantCraft.lua, as the Crafts tab does)
    local best = info.exit and info.exit.kind or (info.price and "ah")
    if info.profit and best then
        local r, g, b = 0.3, 1, 0.3
        if info.profit < 0 then r, g, b = 1, 0.3, 0.3 end
        local way = best == "disenchant" and "disenchanted" or best == "vendor" and "to a vendor" or "on the AH"
        addon:TooltipLine(tooltip, "profit " .. way, string.format("%s%s each", info.profit >= 0 and "+" or "-",
            M(math.abs(info.profit))), 1, 1, 1, r, g, b)
    end
    if addon:Setting("tooltips") == "short" then return true end
    local sub = addon:TooltipSubIndent(tooltip)
    local function Way(label, value, note)
        tooltip:AddDoubleLine(sub .. label, value and (M(value) .. (note or "")) or "-", 0.7, 0.7, 0.7, 0.9, 0.9, 0.9)
    end
    Way("AH after the cut", info.price and info.price * 0.95)
    local vendor = select(11, C_Item.GetItemInfo(itemID))
    Way("To a vendor", vendor and vendor > 0 and vendor or nil)
    for _, w in ipairs(addon:CraftWays(itemID, info)) do
        if w.average then Way(w.label, w.each, w.plus and "+") end
    end
    if info.demand then
        local r, g, b = addon:Color(addon:DemandColor(info.demand, itemID))
        addon:TooltipLine(tooltip, "sold per day", string.format("%s (%s)", addon:FormatDemand(info.demand),
            info.demandSource), 1, 1, 1, r, g, b)
    end
    return true
end

local function TrainerHover(tooltip, index)
    if not (addon.isForever and GoldsmithDB and addon.ledger and addon.charKey) then return end
    if addon:Setting("tooltips") == "off" then return end
    local link = GetTrainerServiceItemLink and GetTrainerServiceItemLink(index)
    local itemID = link and tonumber(link:match("item:(%d+)"))
    if not itemID then return end
    addon:TooltipBegin(tooltip)
    local added = addon:AddRecipePayLines(tooltip, itemID)
    addon:TooltipEnd(tooltip)
    if added then tooltip:Show() end
end
if GameTooltip and GameTooltip.SetTrainerService then
    hooksecurefunc(GameTooltip, "SetTrainerService", TrainerHover)
end

_G.Goldsmith = addon
