local addon = _G.Goldsmith or {}

-- Forever's Waylaid Crates: fill one with any one of its listed materials
-- and hand it in for Merchant's Favor. The tooltip says what each way of
-- filling it costs at today's prices, cheapest first (user, 2026-11-11:
-- "so i know how much it costs in materials to fill up"). The full cost:
-- what's in your bags counts at today's price too, as it could be sold
-- (10 Tin Ore held made Tin look cheaper than Copper, and the 16s 50c
-- didn't match the AH's 33s; user, 2026-11-14: "show full cost"). The
-- game doesn't
-- give the list to addons; it's from method.gg's crate table (2026-11-03).
-- IDs are checked against the name in game; a wrong one falls back to
-- looking the name up.

local CRATES = {
    ["Apprentice Ore"] = { { 20, 2770, "Copper Ore" }, { 20, 2771, "Tin Ore" } },
    ["Journeyman Ore"] = { { 10, 2775, "Silver Ore" }, { 20, 2772, "Iron Ore" } },
    ["Expert Ore"] = { { 10, 2776, "Gold Ore" }, { 20, 3858, "Mithril Ore" } },
    ["Artisan Ore"] = { { 10, 7911, "Truesilver Ore" }, { 20, 10620, "Thorium Ore" }, { 20, 11370, "Dark Iron Ore" } },

    ["Apprentice Ingots"] = { { 20, 2840, "Copper Bar" }, { 20, 3576, "Tin Bar" }, { 10, 2841, "Bronze Bar" } },
    ["Journeyman Ingots"] = { { 10, 2842, "Silver Bar" }, { 20, 3575, "Iron Bar" } },
    ["Expert Ingots"] = { { 20, 3860, "Mithril Bar" }, { 15, 3859, "Steel Bar" }, { 10, 3577, "Gold Bar" } },
    ["Artisan Ingots"] = { { 2, 11371, "Dark Iron Bar" }, { 10, 6037, "Truesilver Bar" }, { 20, 12359, "Thorium Bar" } },

    ["Apprentice Herbs"] = { { 20, 2447, "Peacebloom" }, { 20, 765, "Silverleaf" }, { 10, 2449, "Earthroot" },
        { 10, 785, "Mageroyal" }, { 10, 2450, "Briarthorn" } },
    ["Journeyman Herbs"] = { { 10, 3820, "Stranglekelp" }, { 10, 2453, "Bruiseweed" }, { 10, 3355, "Wild Steelbloom" },
        { 10, 3369, "Grave Moss" }, { 10, 3356, "Kingsblood" } },
    ["Earthly Expert Herbs"] = { { 20, 3357, "Liferoot" }, { 10, 3818, "Fadeleaf" }, { 10, 3821, "Goldthorn" },
        { 10, 3358, "Khadgar's Whisker" } },
    ["Flowering Expert Herbs"] = { { 10, 3819, "Wintersbite" }, { 10, 4625, "Firebloom" }, { 20, 8831, "Purple Lotus" },
        { 10, 8836, "Arthas' Tears" } },
    ["Earthly Artisan Herbs"] = { { 10, 13464, "Golden Sansam" }, { 20, 8838, "Sungrass" }, { 10, 8839, "Blindweed" },
        { 10, 8845, "Ghost Mushroom" }, { 10, 8846, "Gromsblood" } },
    ["Flowering Artisan Herbs"] = { { 20, 13463, "Dreamfoil" }, { 20, 13465, "Mountain Silversage" },
        { 20, 13466, "Plaguebloom" }, { 20, 13467, "Icecap" } },

    ["Apprentice Parts"] = { { 16, 4359, "Handful of Copper Bolts" }, { 16, 4361, "Copper Tube" },
        { 4, 4363, "Copper Modulator" } },
    ["Journeyman Parts"] = { { 8, 4371, "Bronze Tube" }, { 7, 4375, "Whirring Bronze Gizmo" },
        { 4, 4382, "Bronze Framework" }, { 45, 10558, "Gold Power Core" } },
    ["Expert Parts"] = { { 8, 4387, "Iron Strut" }, { 5, 10559, "Mithril Tube" }, { 12, 10560, "Unstable Trigger" },
        { 5, 10561, "Mithril Casing" } },
    ["Artisan Parts"] = { { 5, 15994, "Thorium Widget" }, { 5, 18631, "Truesilver Transformer" },
        { 2, 16000, "Thorium Tube" } },

    ["Apprentice Textiles"] = { { 40, 2589, "Linen Cloth" }, { 20, 2318, "Light Leather" } },
    ["Journeyman Textiles"] = { { 20, 2592, "Wool Cloth" }, { 40, 4306, "Silk Cloth" }, { 20, 2319, "Medium Leather" } },
    ["Expert Textiles"] = { { 40, 4338, "Mageweave Cloth" }, { 20, 4234, "Heavy Leather" } },
    ["Artisan Textiles"] = { { 40, 14047, "Runecloth" }, { 20, 4304, "Thick Leather" }, { 20, 8170, "Rugged Leather" } },

    ["Apprentice Fabrics"] = { { 2, 4231, "Cured Light Hide" }, { 20, 2996, "Bolt of Linen Cloth" } },
    ["Journeyman Fabrics"] = { { 6, 2997, "Bolt of Woolen Cloth" }, { 10, 4305, "Bolt of Silk Cloth" },
        { 2, 4233, "Cured Medium Hide" } },
    ["Expert Fabrics"] = { { 8, 4339, "Bolt of Mageweave" }, { 2, 4236, "Cured Heavy Hide" } },
    ["Artisan Fabrics"] = { { 8, 14048, "Bolt of Runecloth" }, { 2, 8172, "Cured Thick Hide" } },

    ["Apprentice Curiosities"] = { { 20, 10940, "Strange Dust" }, { 4, 10939, "Greater Magic Essence" },
        { 6, 10978, "Small Glimmering Shard" }, { 2, 11084, "Large Glimmering Shard" } },
    ["Journeyman Curiosities"] = { { 20, 11083, "Soul Dust" }, { 4, 11082, "Greater Astral Essence" },
        { 6, 11138, "Small Glowing Shard" }, { 2, 11139, "Large Glowing Shard" } },
    ["Expert Curiosities"] = { { 20, 11137, "Vision Dust" }, { 4, 11135, "Greater Mystic Essence" },
        { 6, 11177, "Small Radiant Shard" }, { 2, 11178, "Large Radiant Shard" } },
    ["Artisan Curiosities"] = { { 20, 11176, "Dream Dust" }, { 4, 11175, "Greater Nether Essence" },
        { 6, 14343, "Small Brilliant Shard" }, { 2, 14344, "Large Brilliant Shard" } },
}

local function FormatGold(copper)
    if addon.isForever then return addon:FormatMoney(copper) end
    return string.format("%.2fg", copper / 10000)
end

-- The item ID for a material: the table's, unless the game names that ID
-- something else, then the name looked up (once it's been seen)
local function MaterialID(id, name)
    local known = C_Item.GetItemNameByID(id)
    if not known or known == name then return id end
    local byName = C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(name)
    return byName or id
end

-- The ways to fill a crate by its item name, cheapest first: { count, name,
-- itemID, cost of all of it at today's price, have in bags }. cost is nil
-- without a price. Nil for anything that isn't a Waylaid Crate.
function addon:CrateFillCosts(itemName)
    local kind = itemName and itemName:match("^Waylaid Crate: (.+)$")
    local options = kind and CRATES[kind]
    if not options then return end
    local list = {}
    for _, o in ipairs(options) do
        local count, name = o[1], o[3]
        local id = MaterialID(o[2], name)
        -- Bags only: the crate is filled from your bags
        local have = math.min(C_Item.GetItemCount(id, false) or 0, count)
        local price = addon:GetAHPrice(id, true)
        local cost = price and price * count or nil
        table.insert(list, { count = count, name = name, itemID = id, cost = cost, have = have })
    end
    -- Cheapest first; no price last
    table.sort(list, function(a, b)
        if (a.cost == nil) ~= (b.cost == nil) then return a.cost ~= nil end
        if a.cost and a.cost ~= b.cost then return a.cost < b.cost end
        return a.name < b.name
    end)
    return list
end

-- "to fill" with the cheapest way, then every way one per line, then what
-- the crate costs filled (user, 2026-11-14: "i want to try and sell
-- completed crate so i need to know my total cost"). No break-even: a
-- filled crate can't go on the AH, so there's no cut. crateCost: what the
-- crate itself cost you. short: the first line only.
function addon:AddCrateTooltipLines(tooltip, itemName, short, crateCost)
    -- Settings > Display > Trade company (Forever only: nil elsewhere)
    if addon:Setting("tradeRep") == false then return end
    local list = addon:CrateFillCosts(itemName)
    if not list then return end
    local best = list[1]
    local function Label(o)
        if o.have >= o.count then return string.format("%d %s (in bags)", o.count, o.name) end
        if o.have > 0 then return string.format("%d %s (buy %d)", o.count, o.name, o.count - o.have) end
        return string.format("%d %s", o.count, o.name)
    end
    local function Cost(o)
        if not o.cost then return "no price" end
        return FormatGold(o.cost)
    end
    addon:TooltipLine(tooltip, "cost to fill",
        best.cost and (Cost(best) .. " (" .. best.name .. ")") or "no prices", 1, 1, 1, 1, 0.82, 0)
    if short then return end
    -- Each bundle's cost, under Cost to fill, with Ctrl (user, 2026-12-26:
    -- "indent the items under cost to fill and put them behind control")
    if addon:TooltipExtra() then
        local indent = addon:TooltipSubIndent(tooltip)
        for i, o in ipairs(list) do
            local c = i == 1 and 1 or 0.8
            tooltip:AddDoubleLine(indent .. Label(o), Cost(o), c, c, c, c, c, c)
        end
    end
    if best.cost and crateCost then
        local total = crateCost + best.cost
        addon:TooltipLine(tooltip, "cost filled", FormatGold(total), 1, 1, 1, 1, 0.82, 0)
    end
end

-- Forever's Craftsman's Writs: a quest to deliver a crafted item for the
-- trade company's reputation and a coin pouch. The hover says what that
-- item costs on the AH (user, 2026-11-19: "how much it would cost to
-- complete the writ", "it can be from the AH. i don't need LW") and the
-- rep the writ's level gives ("so i know how much rep i will be
-- getting"). Each asks for 1 except Crafted Solid Shot, 200
-- (foreverchanges.pro, warcraftmaps.com, 2026-11-19): the game gives
-- addons the quest only once it's taken. The level is the hover's own
-- line under the name; the guides disagree on some, so theirs is only
-- for when that line isn't found.
local WRIT_COUNTS = { ["Crafted Solid Shot"] = 200 }
-- Writs are one-time quests since the 2026-12-08 hotfix, with more rep
-- (was 75, 125, 200) and up to 1g, 2g 50 and 6g (was 50s, 1g, 2g):
-- Blizzard's forum post (user, 2026-12-22: "writs got change to one time
-- only ... they give more rep per turn in though").
local WRIT_REP = { Journeyman = 175, Expert = 225, Artisan = 300 }
-- The character level a writ needs since the same hotfix (wowhead's
-- Forever writ guide, user 2026-12-26)
local WRIT_MIN_LEVEL = { Expert = 20, Artisan = 35 }
-- What the coin pouch holds when opened, in copper: Journeyman's as a
-- range, the others an average (the guide the user showed, 2026-11-20:
-- "for the coin puch can you put the average open value?"). Before the
-- hotfix 5s-19s, 36s and 74s 56c; scaled since by the "up to" amounts
-- (x2, x2.5, x3), so marked ~ until pouches opened since say better.
local POUCH = { Journeyman = { 1000, 3800 }, Expert = { 9000 }, Artisan = { 22368 } }
local POUCH_ESTIMATED = true
-- What each asks for: its item ID and level, from warcraftmaps.com's
-- links (2026-11-19, patch 1.60.1). Their levels can be wrong: Wildvine
-- Potion's hover said Expert, not Artisan, and Elixir of Defense's
-- Journeyman, not Expert (user, 2026-11-20); the hover
-- wins, these are for when it can't be read. The name alone wasn't enough: the
-- game knows an item by name only once loaded, so Moonsteel Broadsword
-- said "no price" (user, 2026-11-20)
local J, E, A = "Journeyman", "Expert", "Artisan"
local WRITS = {
    -- Alchemy
    ["Draught of Water Breathing"] = { 5996, J }, ["Elixir of Wisdom"] = { 3383, J },
    ["Shadow Protection Potion"] = { 6048, J }, ["Elixir of Lesser Agility"] = { 3390, J },
    ["Lesser Mana Potion"] = { 3385, J }, ["Free Action Potion"] = { 5634, E },
    ["Lesser Troll's Blood Elixir"] = { 3388, E }, ["Fire Protection Potion"] = { 6049, E },
    ["Shadow Oil"] = { 3824, E }, ["Great Rage Potion"] = { 5633, E }, ["Mana Potion"] = { 3827, E },
    ["Lesser Invisibility Potion"] = { 3823, E }, ["Frost Protection Potion"] = { 6050, E },
    ["Nature Protection Potion"] = { 6052, E }, ["Elixir of Agility"] = { 8949, E },
    ["Goblin Rocket Fuel"] = { 9061, E }, ["Elixir of Defense"] = { 8951, J },
    ["Lesser Stoneshield Potion"] = { 4623, E }, ["Catseye Draught"] = { 10592, E },
    ["Wildvine Potion"] = { 9144, E }, ["Gift of Arthas"] = { 9088, A },
    ["Dreamless Sleep Potion"] = { 12190, A }, ["Distilled Firewater"] = { 246948, A },
    ["Limited Invulnerability Potion"] = { 3387, A }, ["Draught of Detect Demon"] = { 9233, A },
    ["Greater Fire Protection Potion"] = { 13457, A }, ["Flask of Chromatic Resistance"] = { 13513, A },
    ["Major Rejuvenation Potion"] = { 18253, A },
    -- Blacksmithing
    ["Silver Skeleton Key"] = { 15869, J }, ["Rough Bronze Leggings"] = { 2865, J },
    ["Big Bronze Knife"] = { 3848, J }, ["Iridescent Hammer"] = { 5541, J },
    ["Green Iron Boots"] = { 3484, J }, ["Green Iron Gauntlets"] = { 3485, J },
    ["Golden Rod"] = { 11128, J }, ["Heavy Bronze Mace"] = { 3491, J },
    ["Moonsteel Broadsword"] = { 3853, E }, ["Golden Scale Coif"] = { 3837, E },
    ["Steel Weapon Chain"] = { 6041, E }, ["Solid Sharpening Stone"] = { 7964, E },
    ["Golden Scale Gauntlets"] = { 9366, E }, ["Truesilver Rod"] = { 11144, E },
    ["Blue Glittering Axe"] = { 7942, E }, ["Inlaid Mithril Cylinder"] = { 9060, E },
    ["Ornate Mithril Shoulders"] = { 7928, E }, ["Wicked Mithril Blade"] = { 7943, E },
    ["Heavy Mithril Axe"] = { 7941, E }, ["Mithril Spurs"] = { 7969, E },
    ["Steel Plate Helm"] = { 7922, E }, ["Orcish War Leggings"] = { 7929, A },
    ["Ebon Shiv"] = { 7947, A }, ["Radiant Belt"] = { 12416, A },
    ["Arcanite Skeleton Key"] = { 15872, A }, ["Huge Thorium Battleaxe"] = { 12775, A },
    ["Radiant Circlet"] = { 12417, A }, ["Imperial Plate Chest"] = { 12422, A },
    ["Darkrune Gauntlets"] = { 20549, A },
    -- Engineering
    ["Practice Lock"] = { 6712, J }, ["Shadow Goggles"] = { 4373, J },
    ["Crafted Solid Shot"] = { 8069, J }, ["Gnomish Universal Remote"] = { 7506, J },
    ["Big Bronze Bomb"] = { 4380, J }, ["Minor Recombobulator"] = { 4381, J },
    ["Moonsight Rifle"] = { 4383, J }, ["Ornate Spyglass"] = { 5507, E },
    ["Explosive Sheep"] = { 4384, E }, ["Advanced Target Dummy"] = { 4392, E },
    ["Craftsman's Monocle"] = { 4393, E }, ["Flash Bomb"] = { 4852, E },
    ["Goblin Land Mine"] = { 4395, E }, ["Mechanical Dragonling"] = { 4396, E },
    ["Mechanical Repair Kit"] = { 11590, E }, ["Unstable Trigger"] = { 10560, E },
    ["Mithril Frag Bomb"] = { 10514, E }, ["Catseye Ultra Goggles"] = { 10501, E },
    ["Fire Goggles"] = { 10500, A }, ["Sniper Scope"] = { 10548, A },
    ["Truesilver Transformer"] = { 18631, A }, ["Gnomish Alarm-O-Bot"] = { 18645, A },
    ["Goblin Jumper Cables XL"] = { 18587, A }, ["Green Lens"] = { 10504, A },
    ["Lifelike Mechanical Toad"] = { 15996, A }, ["Masterwork Target Dummy"] = { 16023, A },
    ["Dark Iron Bomb"] = { 16005, A }, ["Field Repair Bot 74A"] = { 18232, A },
    ["Tranquil Mechanical Yeti"] = { 21277, A },
    -- Leatherworking
    ["Dark Leather Tunic"] = { 2317, J }, ["Fine Leather Pants"] = { 5958, J },
    ["Red Whelp Gloves"] = { 7284, J }, ["Herbalist's Gloves"] = { 7349, J },
    ["Pilferer's Gloves"] = { 7358, J }, ["Dark Leather Shoulders"] = { 4252, J },
    ["Barbaric Gloves"] = { 4254, J }, ["Guardian Cloak"] = { 5965, J },
    ["Heavy Leather Ball"] = { 18662, J }, ["Heavy Quiver"] = { 7371, J },
    ["Comfortable Leather Hat"] = { 8174, E }, ["Swift Boots"] = { 7391, E },
    ["Dusky Bracers"] = { 7378, E }, ["Nightscape Shoulders"] = { 8192, E },
    ["Big Voodoo Robe"] = { 8200, E }, ["Big Voodoo Mask"] = { 8201, E },
    ["Wild Leather Shoulders"] = { 8210, E }, ["Wild Leather Helmet"] = { 8214, E },
    ["Turtle Scale Breastplate"] = { 8189, E }, ["Quickdraw Quiver"] = { 8217, E },
    ["Thick Leather Ammo Pouch"] = { 8218, E }, ["Wicked Leather Bracers"] = { 15084, A },
    ["Frostsaber Boots"] = { 15071, A }, ["Runic Leather Bracers"] = { 15092, A },
    ["Volcanic Breastplate"] = { 15053, A }, ["Chimeric Vest"] = { 15075, A },
    ["Runic Leather Headband"] = { 15094, A }, ["Wicked Leather Pants"] = { 15087, A },
    ["Heavy Scorpid Helm"] = { 15080, A },
    -- Tailoring (Colorful Kilt is Apprentice: rep not known)
    ["Colorful Kilt"] = { 10048 }, ["Blue Overalls"] = { 6263, J },
    ["Red Woolen Boots"] = { 4313, J }, ["Greater Adept's Robe"] = { 6264, J },
    ["Phoenix Pants"] = { 4317, J }, ["Spider Silk Slippers"] = { 4321, J },
    ["Azure Silk Hood"] = { 7048, J }, ["Lesser Wizard's Robe"] = { 5766, J },
    ["Tuxedo Jacket"] = { 10036, J }, ["Small Silk Pack"] = { 4245, J },
    ["Earthen Silk Belt"] = { 7061, E }, ["Star Belt"] = { 4329, E },
    ["Crimson Silk Robe"] = { 7063, E }, ["Red Mageweave Pants"] = { 10009, E },
    ["White Bandit Mask"] = { 10008, E }, ["Black Mageweave Vest"] = { 9998, E },
    ["Orange Martial Shirt"] = { 10052, E }, ["Enchanted Mageweave Pouch"] = { 22246, E },
    ["Shadoweave Robe"] = { 10004, E }, ["Shadoweave Mask"] = { 10025, E },
    ["Cindercloth Robe"] = { 10042, E }, ["Mageweave Bag"] = { 10050, E },
    ["Shadoweave Gloves"] = { 10023, E }, ["Runecloth Bag"] = { 14046, E },
    ["Soul Pouch"] = { 21340, E }, ["Ghostweave Vest"] = { 14141, A },
    ["Cenarion Herb Bag"] = { 22251, A }, ["Runecloth Boots"] = { 13864, A },
    ["Felcloth Boots"] = { 14108, A }, ["Wizardweave Turban"] = { 14130, A },
    ["Gordok Ogre Suit"] = { 18258, A },
    -- No recipe in the game files (IDs from foreverchanges.pro)
    ["Elixir of Ogre's Strength"] = { 3391 }, ["Gyromatic Micro-Adjuster"] = { 10498 },
    ["Pearl-Handled Dagger"] = { 5540 }, ["Pearl-handled Dagger"] = { 5540 },
    ["Potion of Demonslaying"] = { 9224 },
}

-- Where each writ is handed in, { NPC, zone }, so the hover says how
-- dangerous the trip is (user, 2026-11-20: Wildvine Potion went to Un'Goro,
-- "im going to die probably", "lets put zone and level range"). The game
-- gives addons this only once the quest is taken; these are from
-- conquestcapped.com (Expert, Artisan) and wow.gg / conquestcapped
-- (Journeyman, read from summaries: less sure), 2026-11-20. Writs you
-- turn in are saved (GoldsmithDB.writHandIns) and win over these.
local WRIT_HANDIN = {
    -- Journeyman
    ["Elixir of Wisdom"] = { "Muggol Breezebeard", "Arathi Highlands" },
    ["Draught of Water Breathing"] = { "Kixxle", "Wetlands" },
    ["Lesser Mana Potion"] = { "Ash'alari", "Ashenvale" },
    ["Lesser Troll's Blood Elixir"] = { "Short John Mithril", "Stranglethorn Vale" },
    ["Shadow Protection Potion"] = { "Kzixx", "Duskwood" },
    ["Elixir of Lesser Agility"] = { "Ziz Fizziks", "Stonetalon Mountains" },
    ["Elixir of Ogre's Strength"] = { "Sos'mol", "Alterac Mountains" },
    ["Free Action Potion"] = { "Webbed Mudsnout Gnoll", "Hillsbrad Foothills" },
    ["Elixir of Defense"] = { "Rizzle Brassbolts", "Thousand Needles" },
    ["Big Bronze Knife"] = { "\"Plucky\" Johnson", "Thousand Needles" },
    ["Golden Rod"] = { "Muggol Breezebeard", "Arathi Highlands" },
    ["Heavy Bronze Mace"] = { "Gorgrash", "Hillsbrad Foothills" },
    ["Silver Skeleton Key"] = { "Battered Trunk", "Duskwood" },
    ["Green Iron Boots"] = { "Kixxle", "Wetlands" },
    ["Green Iron Gauntlets"] = { "\"Sea Wolf\" MacKinley", "Stranglethorn Vale" },
    ["Rough Bronze Leggings"] = { "Ziz Fizziks", "Stonetalon Mountains" },
    ["Iridescent Hammer"] = { "Cowardly Peon", "Ashenvale" },
    ["Pearl-Handled Dagger"] = { "Alan Sneeks", "Alterac Mountains" },
    ["Practice Lock"] = { "Gorgrash", "Hillsbrad Foothills" },
    ["Crafted Solid Shot"] = { "Kixxle", "Wetlands" },
    ["Gnomish Universal Remote"] = { "Scooty", "Stranglethorn Vale" },
    ["Ornate Spyglass"] = { "Alan Sneeks", "Alterac Mountains" },
    ["Explosive Sheep"] = { "Alyce", "Arathi Highlands" },
    ["Shadow Goggles"] = { "Ziz Fizziks", "Stonetalon Mountains" },
    ["Minor Recombobulator"] = { "Kzixx", "Duskwood" },
    ["Big Bronze Bomb"] = { "Razzeric", "Thousand Needles" },
    ["Moonsight Rifle"] = { "Grembly", "Ashenvale" },
    ["Dark Leather Tunic"] = { "Kzixx", "Duskwood" },
    ["Heavy Quiver"] = { "Ziz Fizziks", "Stonetalon Mountains" },
    ["Red Whelp Gloves"] = { "Kixxle", "Wetlands" },
    ["Barbaric Gloves"] = { "Goblin Pit Boss", "Thousand Needles" },
    ["Dark Leather Shoulders"] = { "Narkk", "Stranglethorn Vale" },
    ["Heavy Leather Ball"] = { "Sos'mol", "Alterac Mountains" },
    ["Herbalist's Gloves"] = { "Murache", "Ashenvale" },
    ["Fine Leather Pants"] = { "Alyce", "Arathi Highlands" },
    ["Pilferer's Gloves"] = { "Kris Legace", "Hillsbrad Foothills" },
    ["Blue Overalls"] = { "Alyce", "Arathi Highlands" },
    ["Azure Silk Hood"] = { "Cowardly Peon", "Ashenvale" },
    ["Red Woolen Boots"] = { "Ziz Fizziks", "Stonetalon Mountains" },
    ["Spider Silk Slippers"] = { "Kixxle", "Wetlands" },
    ["Small Silk Pack"] = { "Kzixx", "Duskwood" },
    ["Greater Adept's Robe"] = { "Magus Tirth", "Thousand Needles" },
    ["Lesser Wizard's Robe"] = { "Alan Sneeks", "Alterac Mountains" },
    ["Phoenix Pants"] = { "Bath'rah the Windwatcher", "Alterac Mountains" },
    ["Colorful Kilt"] = { "Hekshi", "Stranglethorn Vale" },
    -- Expert
    ["Lesser Invisibility Potion"] = { "Centaur Pariah", "Desolace" },
    ["Inlaid Mithril Cylinder"] = { "Bibbly F'utzbuckle", "Desolace" },
    ["Advanced Target Dummy"] = { "Bibbly F'utzbuckle", "Desolace" },
    ["Guardian Cloak"] = { "Azore Aldamort", "Desolace" },
    ["Shadoweave Gloves"] = { "Willow", "Desolace" },
    ["Lesser Stoneshield Potion"] = { "Mudcrush Durtfeet", "Dustwallow Marsh" },
    ["Steel Weapon Chain"] = { "Ugbert", "Dustwallow Marsh" },
    ["Craftsman's Monocle"] = { "The Ravenous", "Dustwallow Marsh" },
    ["Dusky Bracers"] = { "The Ravenous", "Dustwallow Marsh" },
    ["Crimson Silk Robe"] = { "Tabetha", "Dustwallow Marsh" },
    ["Nature Protection Potion"] = { "Greta Mosshoof", "Felwood" },
    ["Ornate Mithril Shoulders"] = { "Taronn Redfeather", "Felwood" },
    ["Goblin Land Mine"] = { "Jessir Moonbow", "Felwood" },
    ["Wild Leather Helmet"] = { "Ivy Leafrunner", "Felwood" },
    ["Shadoweave Robe"] = { "Eridan Bluewind", "Felwood" },
    ["Great Rage Potion"] = { "Dendrite Starblaze", "Moonglade" },
    ["Moonsteel Broadsword"] = { "Meliri", "Moonglade" },
    ["Unstable Trigger"] = { "Narianna", "Moonglade" },
    ["Quickdraw Quiver"] = { "Narianna", "Moonglade" },
    ["Star Belt"] = { "Mylentha Riverbend", "Moonglade" },
    ["Mana Potion"] = { "Spek", "Riverglades" },
    ["Golden Scale Coif"] = { "Spek", "Riverglades" },
    ["Flash Bomb"] = { "Spek", "Riverglades" },
    ["Swift Boots"] = { "Spek", "Riverglades" },
    ["Black Mageweave Vest"] = { "Spek", "Riverglades" },
    ["Fire Protection Potion"] = { "Durganon", "Searing Gorge" },
    ["Solid Sharpening Stone"] = { "Master Smith Burninate", "Searing Gorge" },
    ["Fire Goggles"] = { "Durganon", "Searing Gorge" },
    ["Nightscape Shoulders"] = { "Evonice Sootsmoker", "Searing Gorge" },
    ["Red Mageweave Pants"] = { "Lookout Captain Lolo Longstriker", "Searing Gorge" },
    ["Goblin Rocket Fuel"] = { "Alchemist Pestlezugg", "Tanaris" },
    ["Truesilver Rod"] = { "Spigot Operator Luglunket", "Tanaris" },
    ["Gyromatic Micro-Adjuster"] = { "Jhordy Lapforge", "Tanaris" },
    ["Big Voodoo Robe"] = { "Yeh'kinya", "Tanaris" },
    ["White Bandit Mask"] = { "Vizzklick", "Tanaris" },
    ["Frost Protection Potion"] = { "Lotwil Veriatus", "Badlands" },
    ["Steel Plate Helm"] = { "Furious Shadowforge Digger", "Badlands" },
    ["Comfortable Leather Hat"] = { "Garek", "Badlands" },
    ["Mageweave Bag"] = { "Rigglefuzz", "Badlands" },
    ["Shadow Oil"] = { "Mukomonji", "Swamp of Sorrows" },
    ["Mithril Frag Bomb"] = { "Bullets Bigblast", "Swamp of Sorrows" },
    ["Big Voodoo Mask"] = { "Mukomonji", "Swamp of Sorrows" },
    ["Orange Martial Shirt"] = { "Bullets Bigblast", "Swamp of Sorrows" },
    ["Elixir of Agility"] = { "Juo", "The Hinterlands" },
    ["Mechanical Repair Kit"] = { "Rhapsody Shindigger", "The Hinterlands" },
    ["Turtle Scale Breastplate"] = { "Juo", "The Hinterlands" },
    ["Cindercloth Robe"] = { "Atal'ai Exile", "The Hinterlands" },
    ["Wildvine Potion"] = { "Spark Nilminer", "Un'Goro Crater" },
    ["Heavy Mithril Axe"] = { "Torwa Pathfinder", "Un'Goro Crater" },
    ["Thick Leather Ammo Pouch"] = { "Nergal", "Un'Goro Crater" },
    ["Earthen Silk Belt"] = { "Petra Grossen", "Un'Goro Crater" },
    ["Catseye Draught"] = { "Scout Raroul", "Feralas" },
    ["Blue Glittering Axe"] = { "Scout Raroul", "Feralas" },
    ["Catseye Ultra Goggles"] = { "Scout Raroul", "Feralas" },
    ["Mechanical Dragonling"] = { "Garyanne Fleezlebop", "Badlands" },
    ["Wild Leather Shoulders"] = { "Scout Raroul", "Feralas" },
    ["Enchanted Mageweave Pouch"] = { "Impsy", "Felwood" },
    -- Artisan
    ["Dreamless Sleep Potion"] = { "Kum'isha the Collector", "Blasted Lands" },
    ["Radiant Belt"] = { "Kum'isha the Collector", "Blasted Lands" },
    ["Runecloth Bag"] = { "Kum'isha the Collector", "Blasted Lands" },
    ["Draught of Detect Demon"] = { "Hastings", "Deadwind Pass" },
    ["Runic Leather Headband"] = { "Hastings", "Deadwind Pass" },
    ["Tuxedo Jacket"] = { "Hastings", "Deadwind Pass" },
    ["Gift of Arthas"] = { "Adon", "Eastern Plaguelands" },
    ["Truesilver Transformer"] = { "Khur Hornstriker", "Silithus" },
    ["Shadoweave Mask"] = { "Hermit Ortell", "Silithus" },
    ["Potion of Demonslaying"] = { "Archmage Xylem", "Azshara" },
    ["Runecloth Boots"] = { "Gorzeeki Wildeyes", "Burning Steppes" },
    ["Runic Leather Bracers"] = { "Fallen Adventurer", "Western Plaguelands" },
    -- The rest, from each writ's quest page on outof.games (2026-12-26),
    -- which matched all of the above
    ["Arcanite Skeleton Key"] = { "Suspicious Adventurer", "Western Plaguelands" },
    ["Cenarion Herb Bag"] = { "Noruu", "Mount Hyjal" },
    ["Chimeric Vest"] = { "Earthcaller Franzahl", "Winterspring" },
    ["Dark Iron Bomb"] = { "Gibbert", "Un'Goro Crater" },
    ["Darkrune Gauntlets"] = { "Earthcaller Franzahl", "Winterspring" },
    ["Distilled Firewater"] = { "Bor'dorc", "Winterspring" },
    ["Ebon Shiv"] = { "Xizzer Fizzbolt", "Winterspring" },
    ["Felcloth Boots"] = { "Egan", "Eastern Plaguelands" },
    ["Field Repair Bot 74A"] = { "Kaylaena Springwhisper", "Mount Hyjal" },
    ["Flask of Chromatic Resistance"] = { "Earthcaller Franzahl", "Winterspring" },
    ["Frostsaber Boots"] = { "Blixxrak", "Winterspring" },
    ["Ghostweave Vest"] = { "An Old Tombstone", "Western Plaguelands" },
    ["Gnomish Alarm-O-Bot"] = { "Hastings", "Deadwind Pass" },
    ["Goblin Jumper Cables XL"] = { "Caretaker Alen", "Eastern Plaguelands" },
    ["Golden Scale Gauntlets"] = { "Gilveradin Sunchaser", "The Hinterlands" },
    ["Gordok Ogre Suit"] = { "Kum'isha the Collector", "Blasted Lands" },
    ["Greater Fire Protection Potion"] = { "Gorzeeki Wildeyes", "Burning Steppes" },
    ["Green Lens"] = { "Kum'isha the Collector", "Blasted Lands" },
    ["Heavy Scorpid Helm"] = { "Zannok Hidepiercer", "Silithus" },
    ["Huge Thorium Battleaxe"] = { "Cenarion Hold Berserker", "Silithus" },
    ["Imperial Plate Chest"] = { "Injured Soldier", "Eastern Plaguelands" },
    ["Lifelike Mechanical Toad"] = { "Ugkragg", "Burning Steppes" },
    ["Limited Invulnerability Potion"] = { "Jarund Stoutstrider", "Silithus" },
    ["Major Rejuvenation Potion"] = { "Kirala Fairgrass", "Western Plaguelands" },
    ["Masterwork Target Dummy"] = { "Rayan Dawnrisen", "Azshara" },
    ["Mithril Spurs"] = { "Calliard", "Deadwind Pass" },
    ["Orcish War Leggings"] = { "Ugkragg", "Burning Steppes" },
    ["Radiant Circlet"] = { "Rayan Dawnrisen", "Azshara" },
    ["Sniper Scope"] = { "Suspicious Adventurer", "Western Plaguelands" },
    ["Soul Pouch"] = { "Zelizax", "Winterspring" },
    ["Tranquil Mechanical Yeti"] = { "Umi Rumplesnicker", "Winterspring" },
    ["Volcanic Breastplate"] = { "Scorched Dwarf", "Burning Steppes" },
    ["Wicked Leather Bracers"] = { "Quartermaster Miranda Breechlock", "Eastern Plaguelands" },
    ["Wicked Leather Pants"] = { "Ziv'al", "Azshara" },
    ["Wicked Mithril Blade"] = { "Mukomonji", "Swamp of Sorrows" },
    ["Wizardweave Turban"] = { "Joy Ar'nareth", "Azshara" },
}
WRIT_HANDIN["Pearl-handled Dagger"] = WRIT_HANDIN["Pearl-Handled Dagger"]

-- The original game's zone levels. Moonglade has none; Riverglades and
-- Mount Hyjal are Forever's own and not known yet: the zone shows without
-- a range.
local ZONE_LEVELS = {
    ["Elwynn Forest"] = { 1, 10 }, ["Dun Morogh"] = { 1, 10 }, ["Teldrassil"] = { 1, 10 },
    ["Durotar"] = { 1, 10 }, ["Mulgore"] = { 1, 10 }, ["Tirisfal Glades"] = { 1, 10 },
    ["Westfall"] = { 10, 20 }, ["Loch Modan"] = { 10, 20 }, ["Darkshore"] = { 10, 20 },
    ["Silverpine Forest"] = { 10, 20 }, ["The Barrens"] = { 10, 25 }, ["Redridge Mountains"] = { 15, 25 },
    ["Stonetalon Mountains"] = { 15, 27 }, ["Ashenvale"] = { 18, 30 }, ["Duskwood"] = { 18, 30 },
    ["Hillsbrad Foothills"] = { 20, 30 }, ["Wetlands"] = { 20, 30 }, ["Thousand Needles"] = { 25, 35 },
    ["Alterac Mountains"] = { 30, 40 }, ["Arathi Highlands"] = { 30, 40 }, ["Desolace"] = { 30, 40 },
    ["Stranglethorn Vale"] = { 30, 45 }, ["Dustwallow Marsh"] = { 35, 45 }, ["Badlands"] = { 35, 45 },
    ["Swamp of Sorrows"] = { 35, 45 }, ["Feralas"] = { 40, 50 }, ["The Hinterlands"] = { 40, 50 },
    ["Tanaris"] = { 40, 50 }, ["Searing Gorge"] = { 43, 50 }, ["Azshara"] = { 45, 55 },
    ["Blasted Lands"] = { 45, 55 }, ["Un'Goro Crater"] = { 48, 55 }, ["Felwood"] = { 48, 55 },
    ["Burning Steppes"] = { 50, 58 }, ["Western Plaguelands"] = { 51, 58 },
    ["Eastern Plaguelands"] = { 53, 60 }, ["Winterspring"] = { 53, 60 },
    ["Deadwind Pass"] = { 55, 60 }, ["Silithus"] = { 55, 60 },
}

-- Where a writ goes: { npc (may be nil), zone, low, high, learned }, or
-- nil when no one knows yet
function addon:WritHandIn(wanted)
    local learned = GoldsmithDB.writHandIns and GoldsmithDB.writHandIns[wanted]
    local npc, zone
    if learned then
        npc, zone = learned.npc, learned.zone
    elseif WRIT_HANDIN[wanted] then
        npc, zone = WRIT_HANDIN[wanted][1], WRIT_HANDIN[wanted][2]
    end
    if not zone then return end
    local range = ZONE_LEVELS[zone]
    return { npc = npc, zone = zone, low = range and range[1], high = range and range[2], learned = learned ~= nil }
end

-- Turning a writ in saves who took it and where: the quest's title
-- names the item, or (if it doesn't) the one item it asks for is a
-- writ's. Seen at the turn-in window (QUEST_PROGRESS, QUEST_COMPLETE).
-- Done is saved per character once the quest is really turned in
-- (QUEST_TURNED_IN): a writ is one-time since 2026-12-08, so done stays
-- done for that character. The quest's ID is kept too, so the game can
-- say whether another character has done it.
local pendingWrit -- { wanted, questID }, from the turn-in window
local function SaveHandIn(_, event, questID)
    if not addon.isForever or not GoldsmithDB then return end
    if event == "QUEST_TURNED_IN" then
        local p = pendingWrit
        pendingWrit = nil
        if not (p and addon.charKey) then return end
        if p.questID and questID and p.questID ~= questID then return end
        local entry = GoldsmithDB.writHandIns and GoldsmithDB.writHandIns[p.wanted]
        if not entry then return end
        entry.done = entry.done or {}
        entry.done[addon.charKey] = time()
        entry.questID = questID or p.questID
        return
    end
    local title = GetTitleText and GetTitleText()
    local wanted = title and title:match("^Craftsman's Writ:%s*(.-)%s*$")
    if not (wanted and WRITS[wanted]) and GetNumQuestItems and GetNumQuestItems() == 1 then
        local name = GetQuestItemInfo("required", 1)
        if name and WRITS[name] then wanted = name end
    end
    if not wanted or wanted == "" then return end
    local npc = UnitName("npc")
    local zone = (GetRealZoneText and GetRealZoneText()) or GetZoneText()
    if not zone or zone == "" then return end
    GoldsmithDB.writHandIns = GoldsmithDB.writHandIns or {}
    local entry = GoldsmithDB.writHandIns[wanted] or {}
    entry.npc, entry.zone, entry.time = npc, zone, time()
    GoldsmithDB.writHandIns[wanted] = entry
    pendingWrit = { wanted = wanted, questID = GetQuestID and GetQuestID() or nil }
    if pendingWrit.questID == 0 then pendingWrit.questID = nil end
end
local questFrame = CreateFrame("Frame")
questFrame:RegisterEvent("QUEST_PROGRESS")
questFrame:RegisterEvent("QUEST_COMPLETE")
pcall(questFrame.RegisterEvent, questFrame, "QUEST_TURNED_IN")
questFrame:SetScript("OnEvent", SaveHandIn)

-- Each writ's quest ID, so the game can say whether this character has
-- done it, turned in before Goldsmith watched too (the Crafting quest
-- list on outof.games, 2026-12-26: 150 writs). One saved from a turn-in
-- wins.
local WRIT_QUESTS = {
    ["Advanced Target Dummy"] = 94281, ["Arcanite Skeleton Key"] = 94332,
    ["Azure Silk Hood"] = 94249, ["Barbaric Gloves"] = 94245, ["Big Bronze Bomb"] = 94236,
    ["Big Bronze Knife"] = 94227, ["Big Voodoo Mask"] = 94300, ["Big Voodoo Robe"] = 94301,
    ["Black Mageweave Vest"] = 94310, ["Blue Glittering Axe"] = 94272, ["Blue Overalls"] = 94248,
    ["Catseye Draught"] = 94260, ["Catseye Ultra Goggles"] = 94284, ["Cenarion Herb Bag"] = 94357,
    ["Chimeric Vest"] = 94348, ["Cindercloth Robe"] = 94314, ["Colorful Kilt"] = 94253,
    ["Comfortable Leather Hat"] = 94292, ["Crafted Solid Shot"] = 94237,
    ["Craftsman's Monocle"] = 94282, ["Crimson Silk Robe"] = 94306, ["Dark Iron Bomb"] = 94291,
    ["Dark Leather Shoulders"] = 94244, ["Dark Leather Tunic"] = 94241,
    ["Darkrune Gauntlets"] = 94330, ["Distilled Firewater"] = 94324,
    ["Draught of Detect Demon"] = 94319, ["Draught of Water Breathing"] = 94219,
    ["Dreamless Sleep Potion"] = 94317, ["Dusky Bracers"] = 94294, ["Earthen Silk Belt"] = 94315,
    ["Ebon Shiv"] = 94333, ["Elixir of Agility"] = 94266, ["Elixir of Defense"] = 94218,
    ["Elixir of Lesser Agility"] = 94216, ["Elixir of Ogre's Strength"] = 94004,
    ["Elixir of Wisdom"] = 94212, ["Enchanted Mageweave Pouch"] = 94308,
    ["Explosive Sheep"] = 94230, ["Felcloth Boots"] = 94356, ["Field Repair Bot 74A"] = 94339,
    ["Fine Leather Pants"] = 94239, ["Fire Goggles"] = 94287, ["Fire Protection Potion"] = 94263,
    ["Flash Bomb"] = 94286, ["Flask of Chromatic Resistance"] = 94321,
    ["Free Action Potion"] = 94215, ["Frost Protection Potion"] = 94256,
    ["Frostsaber Boots"] = 94351, ["Ghostweave Vest"] = 94359, ["Gift of Arthas"] = 94320,
    ["Gnomish Alarm-O-Bot"] = 94337, ["Gnomish Universal Remote"] = 94235,
    ["Goblin Jumper Cables XL"] = 94338, ["Goblin Land Mine"] = 94283,
    ["Goblin Rocket Fuel"] = 94265, ["Golden Rod"] = 94221, ["Golden Scale Coif"] = 94274,
    ["Golden Scale Gauntlets"] = 94278, ["Gordok Ogre Suit"] = 94344, ["Great Rage Potion"] = 94261,
    ["Greater Adept's Robe"] = 94254, ["Greater Fire Protection Potion"] = 94318,
    ["Green Iron Boots"] = 94228, ["Green Iron Gauntlets"] = 94226, ["Green Lens"] = 94335,
    ["Guardian Cloak"] = 94293, ["Gyromatic Micro-Adjuster"] = 94289, ["Heavy Bronze Mace"] = 94224,
    ["Heavy Leather Ball"] = 94238, ["Heavy Mithril Axe"] = 94279, ["Heavy Quiver"] = 94243,
    ["Heavy Scorpid Helm"] = 94349, ["Herbalist's Gloves"] = 94240,
    ["Huge Thorium Battleaxe"] = 94331, ["Imperial Plate Chest"] = 94329,
    ["Inlaid Mithril Cylinder"] = 94269, ["Iridescent Hammer"] = 94222,
    ["Lesser Invisibility Potion"] = 94257, ["Lesser Mana Potion"] = 94213,
    ["Lesser Stoneshield Potion"] = 94258, ["Lesser Troll's Blood Elixir"] = 94217,
    ["Lesser Wizard's Robe"] = 94247, ["Lifelike Mechanical Toad"] = 94336,
    ["Limited Invulnerability Potion"] = 94322, ["Mageweave Bag"] = 94304,
    ["Major Rejuvenation Potion"] = 94323, ["Mana Potion"] = 94262,
    ["Masterwork Target Dummy"] = 94334, ["Mechanical Dragonling"] = 94280,
    ["Mechanical Repair Kit"] = 94290, ["Minor Recombobulator"] = 94232,
    ["Mithril Frag Bomb"] = 94288, ["Mithril Spurs"] = 94328, ["Moonsight Rifle"] = 94231,
    ["Moonsteel Broadsword"] = 94273, ["Nature Protection Potion"] = 94259,
    ["Nightscape Shoulders"] = 94299, ["Orange Martial Shirt"] = 94312,
    ["Orcish War Leggings"] = 94327, ["Ornate Mithril Shoulders"] = 94271,
    ["Ornate Spyglass"] = 94229, ["Pearl-Handled Dagger"] = 94220, ["Phoenix Pants"] = 94251,
    ["Pilferer's Gloves"] = 94242, ["Potion of Demonslaying"] = 94316, ["Practice Lock"] = 94233,
    ["Quickdraw Quiver"] = 94297, ["Radiant Belt"] = 94326, ["Radiant Circlet"] = 94325,
    ["Red Mageweave Pants"] = 94311, ["Red Whelp Gloves"] = 94246, ["Red Woolen Boots"] = 94252,
    ["Rough Bronze Leggings"] = 94225, ["Runecloth Bag"] = 94353, ["Runecloth Boots"] = 94354,
    ["Runic Leather Bracers"] = 94350, ["Runic Leather Headband"] = 94346,
    ["Shadow Goggles"] = 94234, ["Shadow Oil"] = 94264, ["Shadow Protection Potion"] = 94214,
    ["Shadoweave Gloves"] = 94305, ["Shadoweave Mask"] = 94358, ["Shadoweave Robe"] = 94307,
    ["Silver Skeleton Key"] = 94223, ["Small Silk Pack"] = 94250, ["Sniper Scope"] = 94341,
    ["Solid Sharpening Stone"] = 94275, ["Soul Pouch"] = 94360, ["Spider Silk Slippers"] = 94255,
    ["Star Belt"] = 94309, ["Steel Plate Helm"] = 94268, ["Steel Weapon Chain"] = 94270,
    ["Swift Boots"] = 94298, ["Thick Leather Ammo Pouch"] = 94303,
    ["Tranquil Mechanical Yeti"] = 94342, ["Truesilver Rod"] = 94277,
    ["Truesilver Transformer"] = 94340, ["Turtle Scale Breastplate"] = 94302,
    ["Tuxedo Jacket"] = 94355, ["Unstable Trigger"] = 94285, ["Volcanic Breastplate"] = 94345,
    ["White Bandit Mask"] = 94313, ["Wicked Leather Bracers"] = 94347,
    ["Wicked Leather Pants"] = 94343, ["Wicked Mithril Blade"] = 94276,
    ["Wild Leather Helmet"] = 94295, ["Wild Leather Shoulders"] = 94296,
    ["Wildvine Potion"] = 94267, ["Wizardweave Turban"] = 94352,
}
WRIT_QUESTS["Pearl-handled Dagger"] = WRIT_QUESTS["Pearl-Handled Dagger"]

-- Marked "Already done" on the Trade company tab, for this character: one
-- done before Goldsmith watched, whose quest number is wrong or missing
-- (user, 2026-12-30). GoldsmithDB.writsMarked[charKey][name] = time
function addon:WritMarked(name)
    local mine = GoldsmithDB.writsMarked and GoldsmithDB.writsMarked[addon.charKey]
    return mine ~= nil and mine[name] ~= nil
end
function addon:MarkWrit(name, on)
    if not addon.charKey then return end
    GoldsmithDB.writsMarked = GoldsmithDB.writsMarked or {}
    local mine = GoldsmithDB.writsMarked[addon.charKey] or {}
    GoldsmithDB.writsMarked[addon.charKey] = mine
    mine[name] = on and time() or nil
end

-- Whether you've done a writ: marked so, turned in on this character, or
-- the game says its quest is done here
function addon:WritDone(name)
    if addon:WritMarked(name) then return true end
    local entry = GoldsmithDB.writHandIns and GoldsmithDB.writHandIns[name]
    if entry and entry.done and addon.charKey and entry.done[addon.charKey] then return true end
    local questID = (entry and entry.questID) or WRIT_QUESTS[name]
    if questID and C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        return C_QuestLog.IsQuestFlaggedCompleted(questID) == true
    end
    return false
end

-- An item's ID by name: the game's when it has the item loaded, else
-- from your last scan's items, looked up once a scan (again after a
-- minute when a name isn't found: the game loads names as it goes)
local scanNames, scanNamesTime, scanNamesBuilt
local function ItemIDByName(name)
    local id = C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(name)
    if id then return id end
    local scan = GoldsmithDB.ownScan
    if not scan or not scan.prices then return end
    local stale = scanNamesTime ~= scan.time
        or (scanNames[name] == nil and time() - scanNamesBuilt > 60)
    if stale then
        scanNames, scanNamesTime, scanNamesBuilt = {}, scan.time, time()
        for itemID in pairs(scan.prices) do
            local n = type(itemID) == "number" and C_Item.GetItemNameByID(itemID)
            if n and n ~= "" then scanNames[n] = itemID end
        end
    end
    return scanNames[name]
end

-- "Journeyman", "Expert"... from the hover's lines under the name: the
-- tooltip's data and its text lines both (either can lack it), color
-- codes and spaces stripped
local function LevelOf(text)
    if type(text) ~= "string" then return end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$")
    return WRIT_REP[text] and text or nil
end
local function WritLevel(tooltip, data)
    local frame = tooltip.GetName and tooltip:GetName()
    for i = 2, 6 do
        local line = data and data.lines and data.lines[i]
        local level = LevelOf(line and line.leftText)
        if not level and frame then
            local fs = _G[frame .. "TextLeft" .. i]
            level = LevelOf(fs and fs.GetText and fs:GetText())
        end
        if level then return level end
    end
end

-- "~10s-38s" or "avg ~90s"
local function PouchText(level)
    local p = POUCH[level]
    if not p then return "" end
    local about = POUCH_ESTIMATED and "~" or ""
    if p[2] then return about .. FormatGold(p[1]) .. "-" .. FormatGold(p[2]) end
    return "avg " .. about .. FormatGold(p[1])
end

-- What a writ asks for and its cost at the AH: { name, count, itemID,
-- cost (nil without a price), have in bags, level from the guides }. Nil
-- for anything else.
function addon:WritCost(itemName)
    local wanted = itemName and itemName:match("^Craftsman's Writ: (.+)$")
    if not wanted then return end
    local count = WRIT_COUNTS[wanted] or 1
    local known = WRITS[wanted]
    local recipe = addon:FindRecipeByOutput(wanted)
    local id = (known and MaterialID(known[1], wanted)) or (recipe and recipe.outputItemID)
        or ItemIDByName(wanted)
    local price = id and addon:GetAHPrice(id, true)
    local have = id and math.min(C_Item.GetItemCount(id, false) or 0, count) or 0
    return { name = wanted, count = count, itemID = id, cost = price and price * count or nil, have = have,
        level = known and known[2] }
end

-- "cost to complete" and the rep; then with the writ's own cost. Like a
-- crate, the full cost: one in your bags counts at its price too.
-- writCost: what the writ cost you. short: no "with the writ" line.
-- No price: no scan, search or TSM has seen one listed (Darkrune
-- Gauntlets read "no price": none listed in any scan, no TSM price;
-- user, 2026-11-20)
function addon:AddWritTooltipLines(tooltip, itemName, short, writCost, data)
    if addon:Setting("tradeRep") == false then return end
    local writ = addon:WritCost(itemName)
    if not writ then return end
    local what = string.format("%d %s%s", writ.count, writ.name, writ.have >= writ.count and ", in bags" or "")
    addon:TooltipLine(tooltip, "cost to complete",
        (writ.cost and FormatGold(writ.cost) or "not seen on the AH") .. " (" .. what .. ")", 1, 1, 1, 1, 0.82, 0)
    local read = WritLevel(tooltip, data)
    -- Kept for the trade tab, which has no hover to read (the guides'
    -- levels can be wrong: Wildvine Potion)
    if read and GoldsmithDB then
        GoldsmithDB.writLevels = GoldsmithDB.writLevels or {}
        GoldsmithDB.writLevels[writ.name] = read
    end
    local level = read or addon:WritLevelOf(writ.name)
    local rep = level and WRIT_REP[level]
    if rep then
        addon:TooltipLine(tooltip, "reward",
            string.format("%d rep (%s), coin pouch %s", rep, level, PouchText(level)), 1, 1, 1, 1, 1, 1)
    end
    -- Where it goes, colored by your level against the zone's: red under
    -- it, yellow in it, green over it
    local hand = addon:WritHandIn(writ.name)
    if hand then
        addon:TooltipLine(tooltip, "hand in", addon:HandInText(hand), 1, 1, 1, addon:ZoneLevelColor(hand))
    else
        addon:TooltipLine(tooltip, "hand in", "not known yet", 1, 1, 1, 0.6, 0.6, 0.6)
    end
    if not short and writ.cost and writCost then
        addon:TooltipLine(tooltip, "with the writ", FormatGold(writCost + writ.cost), 1, 1, 1, 1, 0.82, 0)
    end
    -- What each point of rep costs, writ included and the coin pouch's
    -- average taken off, to compare writs (user, 2026-11-20: "can you add
    -- cost per pt of rep?", then "subtract it")
    if rep and writ.cost then
        local net = writ.cost + (writCost or 0) - addon:WritPouch(level)
        local r, g, b = addon:Color(addon:PerRepColor(net))
        addon:TooltipLine(tooltip, net < 0 and "made per rep" or "cost per rep",
            addon:PerRepText(net / rep) .. " (after pouch)", 1, 1, 1, r, g, b)
    end
end

-- "Kixxle, Wetlands (20-30)"
function addon:HandInText(hand)
    local text = (hand.npc and (hand.npc .. ", ") or "") .. hand.zone
    if hand.low then text = string.format("%s (%d-%d)", text, hand.low, hand.high) end
    return text
end

-- Your level against the zone's: red under it, yellow in it, green over
-- it, white without levels
function addon:ZoneLevelColor(hand)
    if not (hand and hand.low) then return 1, 1, 1 end
    local mine = UnitLevel("player") or 0
    if mine < hand.low then return 1, 0.25, 0.25 end
    if mine <= hand.high then return 1, 0.82, 0 end
    return 0.25, 1, 0.25
end

-- The pouch's average in copper (Journeyman: the middle of its range)
function addon:WritPouch(level)
    local p = level and POUCH[level]
    if not p then return 0 end
    return p[2] and math.floor((p[1] + p[2]) / 2) or p[1]
end

-- A cost per point, or what you make per point when the pouch is worth
-- more: "+9c", green like profit everywhere (was "9c back": user,
-- 2026-12-26: "why does per rep say back? thats weird")
-- Under half a copper reads "<1c", not 0 (user, 2026-12-26: "how can
-- heavy quiver and silver skeleton key be zero cost per rep": 31c and 70c
-- over 175 rep)
function addon:PerRepText(per)
    local each = math.floor(math.abs(per) + 0.5)
    local text = each == 0 and per ~= 0 and "<1c" or FormatGold(each)
    return per < 0 and ("+" .. text) or text
end

-- Its color: profit when it pays, else `cost` (gold by default)
function addon:PerRepColor(per, cost)
    return per < 0 and "profit" or (cost or "gold")
end

-- A net cost, or "+16s 22c" when it pays you
function addon:NetCostText(net)
    if net < 0 then return "+" .. addon:FormatMoney(math.floor(-net + 0.5)) end
    return addon:FormatMoney(math.floor(net + 0.5))
end

-- The character level a writ of this level needs, nil if none
function addon:WritMinLevel(level)
    return level and WRIT_MIN_LEVEL[level] or nil
end

-- A writ's level: what its hover said, else the guides'
function addon:WritLevelOf(name)
    local learned = GoldsmithDB and GoldsmithDB.writLevels and GoldsmithDB.writLevels[name]
    return learned or (WRITS[name] and WRITS[name][2])
end

------------------------------------------------------------------------
-- The trade company tab's lists (TradeTab.lua): every writ and every
-- Waylaid Crate, what it costs today and what it gives (user, 2026-11-20:
-- "this screen would show all writs and waylaid crates and the cost per
-- rep or cost per merchants favor").

-- The writs' own item IDs (warcraftmaps.com's links, 2026-11-20), for
-- their AH price and how many you have
local WRIT_IDS = {
    ["Draught of Water Breathing"] = 264019,
    ["Elixir of Wisdom"] = 264012,
    ["Shadow Protection Potion"] = 264014,
    ["Elixir of Lesser Agility"] = 264016,
    ["Lesser Mana Potion"] = 264013,
    ["Free Action Potion"] = 264015,
    ["Lesser Troll's Blood Elixir"] = 264017,
    ["Fire Protection Potion"] = 264063,
    ["Shadow Oil"] = 264064,
    ["Great Rage Potion"] = 264061,
    ["Mana Potion"] = 264062,
    ["Lesser Invisibility Potion"] = 264057,
    ["Frost Protection Potion"] = 264056,
    ["Nature Protection Potion"] = 264059,
    ["Elixir of Agility"] = 264066,
    ["Goblin Rocket Fuel"] = 264065,
    ["Elixir of Defense"] = 264018,
    ["Lesser Stoneshield Potion"] = 264058,
    ["Catseye Draught"] = 264060,
    ["Wildvine Potion"] = 264067,
    ["Gift of Arthas"] = 264120,
    ["Dreamless Sleep Potion"] = 264117,
    ["Distilled Firewater"] = 264124,
    ["Limited Invulnerability Potion"] = 264122,
    ["Draught of Detect Demon"] = 264119,
    ["Greater Fire Protection Potion"] = 264118,
    ["Flask of Chromatic Resistance"] = 264121,
    ["Major Rejuvenation Potion"] = 264123,
    ["Silver Skeleton Key"] = 264023,
    ["Rough Bronze Leggings"] = 264025,
    ["Big Bronze Knife"] = 264027,
    ["Iridescent Hammer"] = 264022,
    ["Green Iron Boots"] = 264028,
    ["Green Iron Gauntlets"] = 264026,
    ["Golden Rod"] = 264021,
    ["Heavy Bronze Mace"] = 264024,
    ["Moonsteel Broadsword"] = 264073,
    ["Golden Scale Coif"] = 264074,
    ["Steel Weapon Chain"] = 264070,
    ["Solid Sharpening Stone"] = 264075,
    ["Golden Scale Gauntlets"] = 264078,
    ["Truesilver Rod"] = 264077,
    ["Blue Glittering Axe"] = 264072,
    ["Inlaid Mithril Cylinder"] = 264069,
    ["Ornate Mithril Shoulders"] = 264071,
    ["Wicked Mithril Blade"] = 264076,
    ["Heavy Mithril Axe"] = 264079,
    ["Mithril Spurs"] = 264128,
    ["Steel Plate Helm"] = 264068,
    ["Orcish War Leggings"] = 264127,
    ["Ebon Shiv"] = 264133,
    ["Radiant Belt"] = 264126,
    ["Arcanite Skeleton Key"] = 264132,
    ["Huge Thorium Battleaxe"] = 264131,
    ["Radiant Circlet"] = 264125,
    ["Imperial Plate Chest"] = 264129,
    ["Darkrune Gauntlets"] = 264130,
    ["Practice Lock"] = 264033,
    ["Shadow Goggles"] = 264034,
    ["Crafted Solid Shot"] = 264037,
    ["Gnomish Universal Remote"] = 264035,
    ["Big Bronze Bomb"] = 264036,
    ["Minor Recombobulator"] = 264032,
    ["Moonsight Rifle"] = 264031,
    ["Ornate Spyglass"] = 264029,
    ["Explosive Sheep"] = 264030,
    ["Advanced Target Dummy"] = 264081,
    ["Craftsman's Monocle"] = 264082,
    ["Flash Bomb"] = 264086,
    ["Goblin Land Mine"] = 264083,
    ["Mechanical Dragonling"] = 264080,
    ["Mechanical Repair Kit"] = 264090,
    ["Unstable Trigger"] = 264085,
    ["Mithril Frag Bomb"] = 264088,
    ["Catseye Ultra Goggles"] = 264084,
    ["Fire Goggles"] = 264087,
    ["Sniper Scope"] = 264141,
    ["Truesilver Transformer"] = 264140,
    ["Gnomish Alarm-O-Bot"] = 264137,
    ["Goblin Jumper Cables XL"] = 264138,
    ["Green Lens"] = 264135,
    ["Lifelike Mechanical Toad"] = 264136,
    ["Masterwork Target Dummy"] = 264134,
    ["Dark Iron Bomb"] = 264091,
    ["Field Repair Bot 74A"] = 264139,
    ["Tranquil Mechanical Yeti"] = 264142,
    ["Dark Leather Tunic"] = 264041,
    ["Fine Leather Pants"] = 264039,
    ["Red Whelp Gloves"] = 264046,
    ["Herbalist's Gloves"] = 264040,
    ["Pilferer's Gloves"] = 264042,
    ["Dark Leather Shoulders"] = 264044,
    ["Barbaric Gloves"] = 264045,
    ["Guardian Cloak"] = 264093,
    ["Heavy Leather Ball"] = 264038,
    ["Heavy Quiver"] = 264043,
    ["Comfortable Leather Hat"] = 264092,
    ["Swift Boots"] = 264098,
    ["Dusky Bracers"] = 264094,
    ["Nightscape Shoulders"] = 264099,
    ["Big Voodoo Robe"] = 264101,
    ["Big Voodoo Mask"] = 264100,
    ["Wild Leather Shoulders"] = 264096,
    ["Wild Leather Helmet"] = 264095,
    ["Turtle Scale Breastplate"] = 264102,
    ["Quickdraw Quiver"] = 264097,
    ["Thick Leather Ammo Pouch"] = 264103,
    ["Wicked Leather Bracers"] = 264147,
    ["Frostsaber Boots"] = 264151,
    ["Runic Leather Bracers"] = 264150,
    ["Volcanic Breastplate"] = 264145,
    ["Chimeric Vest"] = 264148,
    ["Runic Leather Headband"] = 264146,
    ["Wicked Leather Pants"] = 264143,
    ["Heavy Scorpid Helm"] = 264149,
    ["Colorful Kilt"] = 264053,
    ["Blue Overalls"] = 264048,
    ["Red Woolen Boots"] = 264052,
    ["Greater Adept's Robe"] = 264054,
    ["Phoenix Pants"] = 264051,
    ["Spider Silk Slippers"] = 264055,
    ["Azure Silk Hood"] = 264049,
    ["Lesser Wizard's Robe"] = 264047,
    ["Tuxedo Jacket"] = 264155,
    ["Small Silk Pack"] = 264050,
    ["Earthen Silk Belt"] = 264115,
    ["Star Belt"] = 264109,
    ["Crimson Silk Robe"] = 264106,
    ["Red Mageweave Pants"] = 264111,
    ["White Bandit Mask"] = 264113,
    ["Black Mageweave Vest"] = 264110,
    ["Orange Martial Shirt"] = 264112,
    ["Enchanted Mageweave Pouch"] = 264108,
    ["Shadoweave Robe"] = 264107,
    ["Shadoweave Mask"] = 264158,
    ["Cindercloth Robe"] = 264114,
    ["Mageweave Bag"] = 264104,
    ["Shadoweave Gloves"] = 264105,
    ["Runecloth Bag"] = 264153,
    ["Soul Pouch"] = 264160,
    ["Ghostweave Vest"] = 264159,
    ["Cenarion Herb Bag"] = 264157,
    ["Runecloth Boots"] = 264154,
    ["Felcloth Boots"] = 264156,
    ["Wizardweave Turban"] = 264152,
    ["Gordok Ogre Suit"] = 264144,
    ["Elixir of Ogre's Strength"] = 264011,
    ["Gyromatic Micro-Adjuster"] = 264089,
    ["Pearl-Handled Dagger"] = 264020,
    ["Potion of Demonslaying"] = 264116,
}

-- One row per writ: { kind = "writ", name, writID, itemID, level, rep,
-- count, writCost, itemCost, pouch, net, per, hand, done, minLevel, have }. Costs
-- are nil without a price.
function addon:WritRows()
    local rows = {}
    for name, info in pairs(WRITS) do
        if name ~= "Pearl-handled Dagger" then
            local writ = addon:WritCost("Craftsman's Writ: " .. name)
            local level = addon:WritLevelOf(name)
            local rep = level and WRIT_REP[level]
            local writID = WRIT_IDS[name]
            local writCost = writID and addon:GetAHPrice(writID, true)
            local pouch = addon:WritPouch(level)
            local net = writ.cost and writCost and (writ.cost + writCost - pouch) or nil
            local hand = addon:WritHandIn(name)
            table.insert(rows, {
                kind = "writ", name = name, writID = writID, itemID = writ.itemID, level = level, rep = rep,
                count = writ.count, writCost = writCost, itemCost = writ.cost, pouch = pouch, net = net,
                per = net and rep and net / rep or nil, hand = hand,
                done = addon:WritDone(name), minLevel = addon:WritMinLevel(level),
                have = writID and (C_Item.GetItemCount(writID, true) or 0) or 0,
                haveItem = writ.have,
            })
        end
    end
    return rows
end

-- Merchant's Favor a filled crate gives, and the money it pays: raw
-- materials (herbs, ore, cloth, curiosities; the white Sealed crate)
-- half what crafted goods do (the green one). foreverchanges.pro and a
-- wowhead comment the user found (2026-11-20; Expert as of 2026-10-07).
-- Artisan isn't known yet: estimated from the steps of the others (5
-- more Favor and 2s 50c a tier), shown with "~" so the Artisan crates
-- rank too (user, 2026-11-20: "still some that are not complete").
local CRATE_FAVOR = { Apprentice = { 5, 10 }, Journeyman = { 10, 20 }, Expert = { 15, 30 }, Artisan = { 20, 40 } }
local CRATE_PAYS = { Apprentice = { 250, 500 }, Journeyman = { 500, 1000 }, Expert = { 750, 1500 }, Artisan = { 1000, 2000 } }
local CRATE_ESTIMATED = { Artisan = true }
local CRAFTED = { Ingots = true, Parts = true, Fabrics = true }
-- All 30 crates' IDs, from the user's game (searched at the AH,
-- 2026-11-20). A crate not here is still found by name.
local CRATE_IDS = {
    ["Apprentice Herbs"] = 248682,
    ["Apprentice Ore"] = 248683,
    ["Apprentice Textiles"] = 248684,
    ["Apprentice Curiosities"] = 248685,
    ["Journeyman Herbs"] = 248686,
    ["Journeyman Ore"] = 248687,
    ["Journeyman Textiles"] = 248688,
    ["Journeyman Curiosities"] = 248689,
    ["Earthly Expert Herbs"] = 248690,
    ["Flowering Expert Herbs"] = 248691,
    ["Expert Ore"] = 248692,
    ["Expert Textiles"] = 248693,
    ["Expert Curiosities"] = 248694,
    ["Earthly Artisan Herbs"] = 248695,
    ["Flowering Artisan Herbs"] = 248696,
    ["Artisan Ore"] = 248697,
    ["Artisan Textiles"] = 248698,
    ["Artisan Curiosities"] = 248699,
    ["Apprentice Fabrics"] = 248702,
    ["Apprentice Ingots"] = 248703,
    ["Apprentice Parts"] = 248704,
    ["Journeyman Fabrics"] = 248705,
    ["Journeyman Ingots"] = 248706,
    ["Journeyman Parts"] = 248707,
    ["Expert Fabrics"] = 248708,
    ["Expert Ingots"] = 248709,
    ["Expert Parts"] = 248710,
    ["Artisan Fabrics"] = 248711,
    ["Artisan Ingots"] = 248712,
    ["Artisan Parts"] = 248713,
}

-- A crate's item ID: the list's, one you've hovered, or found among the
-- items near the known ones once the game has loaded their names (asked
-- for here; they come in a moment later). Found ones are kept
-- (GoldsmithDB.crateIDs): most crates' IDs weren't known (user,
-- 2026-11-20: "the waylaid crates screen is incomplete").
local probedAt
local function CrateID(kind)
    local name = "Waylaid Crate: " .. kind
    local seen = GoldsmithDB.crateIDs and GoldsmithDB.crateIDs[name]
    if seen or CRATE_IDS[kind] then return seen or CRATE_IDS[kind] end
    if not probedAt or time() - probedAt > 10 then
        probedAt = time()
        for id = 248500, 248800 do
            local n = C_Item.GetItemNameByID(id)
            if n and n:find("^Waylaid Crate: ") then
                addon:NoteCrateID(n, id)
            elseif not n and C_Item.RequestLoadItemDataByID then
                C_Item.RequestLoadItemDataByID(id)
            end
        end
        seen = GoldsmithDB.crateIDs and GoldsmithDB.crateIDs[name]
        if seen then return seen end
    end
    local byName = ItemIDByName(name)
    if byName then addon:NoteCrateID(name, byName) end
    return byName
end

-- Remember a crate's ID from its hover (Pricing.lua)
function addon:NoteCrateID(itemName, itemID)
    if not (itemName and itemID and itemName:find("^Waylaid Crate: ")) then return end
    GoldsmithDB.crateIDs = GoldsmithDB.crateIDs or {}
    GoldsmithDB.crateIDs[itemName] = itemID
end

-- One row per crate: { kind = "crate", name, crateID, tier, favor, pays,
-- crateCost, fillCost, fill (the cheapest way), net, per, have }
function addon:CrateRows()
    local rows = {}
    for kind in pairs(CRATES) do
        local name = "Waylaid Crate: " .. kind
        local tier = kind:match("(Apprentice)") or kind:match("(Journeyman)") or kind:match("(Expert)")
            or kind:match("(Artisan)")
        local crafted = CRAFTED[kind:match("(%a+)$")] and 2 or 1
        local favor = CRATE_FAVOR[tier] and CRATE_FAVOR[tier][crafted]
        local pays = CRATE_PAYS[tier] and CRATE_PAYS[tier][crafted] or 0
        local estimated = CRATE_ESTIMATED[tier] or nil
        -- What your own turn-ins gave, in place of an estimate (below)
        local seen = GoldsmithDB.crateFavor and GoldsmithDB.crateFavor[tier]
            and GoldsmithDB.crateFavor[tier][crafted]
        local learned = nil
        if seen and (estimated or not favor) then
            favor, pays, estimated, learned = seen.favor, seen.pays or pays, nil, true
        end
        local crateID = CrateID(kind)
        local crateCost = crateID and addon:GetAHPrice(crateID, true)
        local fill = addon:CrateFillCosts(name)[1]
        local fillCost = fill and fill.cost
        local net = crateCost and fillCost and (crateCost + fillCost - pays) or nil
        table.insert(rows, {
            kind = "crate", name = kind, crateID = crateID, tier = tier, favor = favor, pays = pays,
            estimated = estimated, learned = learned,
            crateCost = crateCost, fillCost = fillCost, fill = fill, net = net,
            per = net and favor and net / favor or nil,
            have = crateID and (C_Item.GetItemCount(crateID, true) or 0) or 0,
        })
    end
    return rows
end

-- Learning what a crate gives: when Merchant's Favor goes up within a
-- few seconds of a Sealed crate leaving your bags, that crate gave it
-- (GoldsmithDB.crateFavor[tier][1 white or 2 green] = { favor, pays,
-- count }), with the money that came in with it. Kept: the least seen,
-- as 15% of turn-ins pay double. Fills in what no guide has yet, Artisan
-- (user, 2026-11-20: "lets learn and then once we know all the data we
-- can publish it with goldsmith"). Said in chat when it's new, to report.
local FAVOR_NAME = "Merchant's Favor"
local MATCH_SECONDS = 5
local lastCounts, lastDrop, favorGain, moneyGain, lastMoney, favorItems, justSaved
local currencyQuantity = {}

-- Sealed crates in your bags by "Tier:1" (white) or "Tier:2" (green),
-- and Merchant's Favor if it's an item
local function SealedCounts()
    local counts, favor = {}, 0
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local name = info and C_Item.GetItemNameByID(info.itemID)
            local tier = name and name:match("^Sealed (%a+) Crate$")
            if tier then
                local quality = C_Item.GetItemQualityByID(info.itemID) or info.quality or 1
                local key = tier .. ":" .. (quality >= 2 and 2 or 1)
                counts[key] = (counts[key] or 0) + (info.stackCount or 1)
            elseif name == FAVOR_NAME then
                favor = favor + (info.stackCount or 1)
            end
        end
    end
    return counts, favor
end

local function SaveCrateFavor()
    if not (lastDrop and favorGain) or math.abs(lastDrop.at - favorGain.at) > MATCH_SECONDS then return end
    local tier, color = lastDrop.key:match("^(%a+):(%d)$")
    color = tonumber(color)
    local pays = moneyGain and math.abs(moneyGain.at - favorGain.at) <= MATCH_SECONDS and moneyGain.amount or nil
    GoldsmithDB.crateFavor = GoldsmithDB.crateFavor or {}
    GoldsmithDB.crateFavor[tier] = GoldsmithDB.crateFavor[tier] or {}
    local old = GoldsmithDB.crateFavor[tier][color]
    local amount = favorGain.amount
    local new = not old or amount < old.favor
    GoldsmithDB.crateFavor[tier][color] = {
        favor = old and math.min(old.favor, amount) or amount,
        pays = (old and old.pays and pays and math.min(old.pays, pays)) or pays or (old and old.pays),
        count = (old and old.count or 0) + 1, time = time(),
    }
    if new then
        addon:Notify("info", "Sealed %s Crate (%s) gave %d %s%s. Saved for the trade tab.", tier,
            color == 2 and "green" or "white", amount, FAVOR_NAME, pays and (" and " .. FormatGold(pays)) or "")
    end
    -- Money that comes in just after is this turn-in's (PLAYER_MONEY)
    justSaved = { tier = tier, color = color, at = favorGain.at, paid = pays ~= nil }
    lastDrop, favorGain, moneyGain = nil, nil, nil
end

local function AddLatePay(amount, now)
    if not justSaved or justSaved.paid or now - justSaved.at > MATCH_SECONDS then return end
    local record = GoldsmithDB.crateFavor[justSaved.tier][justSaved.color]
    record.pays = record.pays and math.min(record.pays, amount) or amount
    justSaved.paid = true
end

local learnFrame = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "CURRENCY_DISPLAY_UPDATE", "PLAYER_MONEY" }) do
    learnFrame:RegisterEvent(event)
end
learnFrame:SetScript("OnEvent", function(_, event, currencyID, quantity, change)
    if not addon.isForever or not GoldsmithDB then return end
    local now = GetTime()
    if event == "PLAYER_ENTERING_WORLD" then
        lastCounts, favorItems = SealedCounts()
        lastMoney = GetMoney()
    elseif event == "BAG_UPDATE_DELAYED" then
        local counts, favor = SealedCounts()
        for key, n in pairs(lastCounts or {}) do
            if (counts[key] or 0) < n then lastDrop = { key = key, at = now } end
        end
        if favorItems and favor > favorItems then favorGain = { amount = favor - favorItems, at = now } end
        lastCounts, favorItems = counts, favor
        SaveCrateFavor()
    elseif event == "PLAYER_MONEY" then
        local money = GetMoney()
        if lastMoney and money > lastMoney then
            moneyGain = { amount = money - lastMoney, at = now }
            AddLatePay(moneyGain.amount, now)
        end
        lastMoney = money
        SaveCrateFavor()
    elseif event == "CURRENCY_DISPLAY_UPDATE" and currencyID and C_CurrencyInfo then
        local info = C_CurrencyInfo.GetCurrencyInfo(currencyID)
        if not (info and info.name == FAVOR_NAME) then return end
        local before = currencyQuantity[currencyID]
        local gained = change or (before and info.quantity - before)
        currencyQuantity[currencyID] = info.quantity
        if gained and gained > 0 then
            favorGain = { amount = gained, at = now }
            SaveCrateFavor()
        end
    end
end)

-- Who takes the crates: your faction's camp (the guides, 2026-11-20)
function addon:CrateHandIn()
    if UnitFactionGroup("player") == "Alliance" then
        return { npc = "Marcy Baker", zone = "Redridge Mountains", low = 15, high = 25 }
    end
    return { npc = "Dokimi", zone = "The Barrens", low = 10, high = 25 }
end

-- The company's name for the tab
function addon:TradeCompanyName()
    if UnitFactionGroup("player") == "Alliance" then return "Azeroth Commerce Authority" end
    return "Durotar Supply & Logistics"
end
