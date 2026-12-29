local addon = _G.Goldsmith or {}

local AH_CUT = 0.05

-- Quality tiers
--
-- For crafts with quality tiers, Goldsmith asks the game (while the
-- profession window is open) which tier a given set of materials reaches,
-- with and without concentration, and works out the cheapest way to reach
-- each tier.
--
-- Better-quality materials add crafting skill, a fixed amount per unit. So
-- Goldsmith measures how much skill one better unit of each material adds,
-- then for each tier builds the cheapest mix that reaches it: upgrade the
-- units that buy skill most cheaply first, stopping part way through a
-- material if that's enough (e.g. 8 of 20 pigments at the better quality).
-- The game confirms each mix really reaches the tier.
--
-- With concentration, more spent on materials means less concentration per
-- craft, so more crafts from the same concentration. The tier and the
-- concentration cost depend only on the total skill the better materials
-- add, and MixForSkill gives the cheapest mix for any amount of skill, so
-- instead of trying every combination Goldsmith samples SWEEP_POINTS
-- amounts from none to everything, plus one unit short of each tier's mix
-- (just under a threshold, where concentrating to the tier above is
-- usually cheapest). PlanConcentration then picks among them.
--
-- Saved in addon.char.tierData[recipeID]:
--   { qualities = { qualityID, ... } (lowest first),
--     outputs   = { [tier] = { itemID, link } },
--     scenarios = { { mix = { [lowest-quality itemID] = better units },
--                     concentrate, tier, concentration, ingenuityRefund } },
--     updated }
-- Only materials that come in qualities go in the game's materials list;
-- fixed materials (like a vendor solvent) are left out, as the game needs.
-- "Better" is the highest quality of a material; middle qualities of older
-- 3-tier materials aren't used.

local MAX_TIER_STEPS = 6
local SWEEP_POINTS = 10

-- GetTierRows results per character (the stats used), kept until data
-- changes (see addon:NewCache) and cleared whenever tier data changes
local tierRowsCache = addon:NewCache()

-- Quality materials from the recipe's schematic, in order
local function QualitySlots(schematic)
    local slots = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
        if slot.required and slot.reagents and #slot.reagents > 1 then
            local low = slot.reagents[1].itemID
            local high = slot.reagents[#slot.reagents].itemID
            if low and high then
                local ids = {}
                for _, r in ipairs(slot.reagents) do table.insert(ids, r.itemID) end
                table.insert(slots, {
                    dataSlotIndex = slot.dataSlotIndex,
                    quantity = slot.quantityRequired,
                    low = low,
                    high = high,
                    ids = ids,
                })
            end
        end
    end
    return slots
end

-- The game's materials list for a mix; highUnits[i] = better-quality units
-- in quality slot i, the rest at the lowest quality (or base[i], a middle
-- quality the plan picked)
local function BuildList(qslots, highUnits, base)
    local list = {}
    for i, s in ipairs(qslots) do
        local high = math.min(highUnits[i] or 0, s.quantity)
        local low = s.quantity - high
        if low > 0 then
            table.insert(list, { reagent = { itemID = base and base[i] or s.low }, quantity = low,
                dataSlotIndex = s.dataSlotIndex })
        end
        if high > 0 then
            table.insert(list, { reagent = { itemID = s.high }, quantity = high, dataSlotIndex = s.dataSlotIndex })
        end
    end
    return list
end

local function Operation(recipeID, list, concentrate, allocationGUID)
    local ok, op = pcall(C_TradeSkillUI.GetCraftingOperationInfo, recipeID, list, allocationGUID, concentrate)
    if ok and op and op.craftingQualityID then
        return op
    end
end

local function Skill(op)
    return (op.baseSkill or 0) + (op.bonusSkill or 0)
end

-- Enchants make a scroll when put on a vellum, and the game only reports
-- the scroll (and enchant quality) with that vellum as the target. So a
-- vellum in your bags is used when checking enchants.
local function FindItemGUIDInBags(itemID)
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID then
                local ok, guid = pcall(C_Item.GetItemGUID, ItemLocation:CreateFromBagAndSlot(bag, slot))
                if ok then return guid end
            end
        end
    end
end

-- Scroll items for each enchant tier. With a vellum GUID the game may
-- report them directly; otherwise look at item IDs next to the scroll
-- you've made (tiers of a scroll are usually numbered together), keeping
-- only scrolls with the same name, and read each one's quality.
local function FindScrollTiers(recipeID, qualities, allocationGUID)
    local outputs = {}
    local scroll = GoldsmithDB.scrollOutputs[recipeID]
    if allocationGUID then
        for tier, qualityID in ipairs(qualities) do
            local ok, out = pcall(C_TradeSkillUI.GetRecipeOutputItemData, recipeID, {}, allocationGUID, qualityID)
            if ok and out and out.itemID and out.itemID ~= scroll.vellumID then
                outputs[tier] = { itemID = out.itemID, link = out.hyperlink }
            end
        end
    end
    if outputs[1] and outputs[#qualities] and outputs[1].itemID ~= outputs[#qualities].itemID then
        return outputs
    end

    -- A scroll's tier comes from the reagent quality call: the crafted
    -- quality one returns nothing for scrolls (Midnight, 2026-10-07)
    outputs = {}
    local name = C_Item.GetItemNameByID(scroll.itemID)
    local craftedFn = C_TradeSkillUI.GetItemCraftedQualityByItemInfo
    local reagentFn = C_TradeSkillUI.GetItemReagentQualityByItemInfo
    if not name or not (craftedFn or reagentFn) then return nil end
    local function TierOf(id)
        for _, fn in ipairs({ craftedFn, reagentFn }) do
            local ok, tier = pcall(fn, id)
            if ok and tier then return tier end
        end
    end
    for id = scroll.itemID - 3, scroll.itemID + 3 do
        local otherName = C_Item.GetItemNameByID(id)
        if not otherName then
            C_Item.RequestLoadItemDataByID(id)
        elseif otherName == name then
            local tier = TierOf(id)
            if tier and qualities[tier] then
                outputs[tier] = { itemID = id }
            end
        end
    end
    if outputs[1] and outputs[#qualities] then
        return outputs
    end
end

-- Enchants whose scroll tiers weren't found because the scrolls next to it
-- hadn't loaded: tried again shortly, a few times a session
local scrollRetries = {}

function addon:RefreshTierData(recipeID)
    local okQ, qualities = pcall(C_TradeSkillUI.GetQualitiesForRecipe, recipeID)
    if not okQ or type(qualities) ~= "table" or #qualities < 2 then return end
    local okS, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
    if not okS or not schematic then return end

    local tierOf = {}
    for tier, qualityID in ipairs(qualities) do
        tierOf[qualityID] = tier
    end

    -- Outputs per tier (enchants: their scrolls)
    local outputs = {}
    local allocationGUID
    local scroll = GoldsmithDB.scrollOutputs[recipeID]
    if scroll then
        allocationGUID = FindItemGUIDInBags(scroll.vellumID)
        outputs = FindScrollTiers(recipeID, qualities, allocationGUID)
        if not outputs then
            scrollRetries[recipeID] = (scrollRetries[recipeID] or 0) + 1
            if scrollRetries[recipeID] <= 3 then
                C_Timer.After(2, function() addon:RefreshTierData(recipeID) end)
            end
            return
        end
    else
        for tier, qualityID in ipairs(qualities) do
            local okO, out = pcall(C_TradeSkillUI.GetRecipeOutputItemData, recipeID, {}, nil, qualityID)
            if okO and out then
                outputs[tier] = { itemID = out.itemID, link = out.hyperlink }
            end
        end
    end

    local qslots = QualitySlots(schematic)
    if addon.TierYield then addon.TierYield() end
    local base = Operation(recipeID, BuildList(qslots, {}), false, allocationGUID)
    if not base then return end
    local baseSkill = Skill(base)

    local scenarios = {}
    local seen = {}
    local function AddScenario(highUnits, concentrate)
        local key = (concentrate and "c" or "n")
        for i = 1, #qslots do key = key .. ":" .. (highUnits[i] or 0) end
        if seen[key] then return seen[key] end
        -- Each mix asks the game once or twice; the profession-open scan can
        -- wait for the next frame here (Pricing.lua's TierYield)
        if addon.TierYield then addon.TierYield() end
        local list = BuildList(qslots, highUnits)
        local op = Operation(recipeID, list, concentrate, allocationGUID)
        local tier = op and tierOf[op.craftingQualityID]
        -- Concentrating when it costs more than the character has right
        -- now: the game reports no concentration result, so the tier above
        -- went missing (Worldsoul Aegis: 289 skill, gold for 394 of 379
        -- concentration; user, 2026-10-16). The plain result's cost is what
        -- concentrating would take, so that's the tier above for that cost.
        -- Planning still only uses what the character has (Planner.lua).
        local reachedSkill
        if concentrate then
            if addon.TierYield then addon.TierYield() end
            local plain = Operation(recipeID, list, false, allocationGUID)
            local plainTier = plain and tierOf[plain.craftingQualityID]
            if plainTier and (not tier or tier <= plainTier) and (plain.concentrationCost or 0) > 0
                and plainTier < #qualities then
                op, tier, reachedSkill = plain, plainTier + 1, plain.upperSkillTreshold
            end
        end
        if not op or not tier then return end
        local mix = {}
        for i, s in ipairs(qslots) do
            if (highUnits[i] or 0) > 0 then mix[s.low] = math.min(highUnits[i], s.quantity) end
        end
        local scenario = {
            mix = mix,
            concentrate = concentrate,
            tier = tier,
            concentration = concentrate and (op.concentrationCost or 0) or 0,
            ingenuityRefund = op.ingenuityRefund or 0,
            upper = not reachedSkill and op.upperSkillTreshold or nil,
            skill = reachedSkill or Skill(op),
        }
        table.insert(scenarios, scenario)
        seen[key] = scenario
        return scenario
    end

    local baseScenario = AddScenario({}, false)
    AddScenario({}, true)

    -- Skill added by one better-quality unit of each material, and what
    -- that upgrade costs per unit at current prices
    local upgrades = {}
    for i, s in ipairs(qslots) do
        local full = {}
        full[i] = s.quantity
        if addon.TierYield then addon.TierYield() end
        local op = Operation(recipeID, BuildList(qslots, full), false, allocationGUID)
        local gained = op and (Skill(op) - baseSkill) or 0
        local lowPrice = addon:GetMarketPrice(s.low, true)
        local highPrice = addon:GetMarketPrice(s.high, true)
        if gained > 0 and highPrice then
            table.insert(upgrades, {
                slot = i,
                max = s.quantity,
                skillPerUnit = gained / s.quantity,
                costPerUnit = math.max(highPrice - (lowPrice or 0), 0),
            })
        end
    end
    table.sort(upgrades, function(a, b)
        return a.costPerUnit / a.skillPerUnit < b.costPerUnit / b.skillPerUnit
    end)

    -- Cheapest mix adding at least `extra` skill, or nil if the better
    -- materials can't add that much
    local function MixForSkill(extra)
        local highUnits, remaining = {}, extra
        for _, u in ipairs(upgrades) do
            if remaining <= 0 then break end
            local take = math.min(u.max, math.ceil(remaining / u.skillPerUnit - 0.0001))
            highUnits[u.slot] = take
            remaining = remaining - take * u.skillPerUnit
        end
        if remaining > 0 then return nil end
        return highUnits
    end

    -- One more unit of the cheapest upgrade that still has room
    local function AddOneUnit(highUnits)
        for _, u in ipairs(upgrades) do
            if (highUnits[u.slot] or 0) < u.max then
                highUnits[u.slot] = (highUnits[u.slot] or 0) + 1
                return true
            end
        end
        return false
    end

    -- Walk up the tiers: each tier's threshold is the upper skill limit of
    -- the tier below
    local mixes = {}
    local current = baseScenario
    local steps = 0
    while current and current.tier < #qualities and current.upper and steps < MAX_TIER_STEPS do
        steps = steps + 1
        local mix = MixForSkill(current.upper - baseSkill)
        if not mix then break end
        local reached = AddScenario(mix, false)
        local tries = 0
        while reached and reached.tier <= current.tier and tries < 3 and AddOneUnit(mix) do
            tries = tries + 1
            reached = AddScenario(mix, false)
        end
        if not reached or reached.tier <= current.tier then break end
        table.insert(mixes, mix)
        current = reached
    end

    -- All best materials, and concentration on top of each mix
    local all = {}
    for i, s in ipairs(qslots) do all[i] = s.quantity end
    AddScenario(all, false)
    AddScenario(all, true)
    for _, mix in ipairs(mixes) do
        AddScenario(mix, true)
        -- One unit short of the mix: the most expensive upgrade it uses
        local short = {}
        for slot, units in pairs(mix) do short[slot] = units end
        for i = #upgrades, 1, -1 do
            local slot = upgrades[i].slot
            if (short[slot] or 0) > 0 then
                short[slot] = short[slot] - 1
                break
            end
        end
        AddScenario(short, true)
    end

    -- Concentration sweep across everything the better materials can add
    -- (see the top of this file)
    local maxExtra = 0
    for _, u in ipairs(upgrades) do maxExtra = maxExtra + u.max * u.skillPerUnit end
    for k = 1, SWEEP_POINTS - 1 do
        local mix = MixForSkill(maxExtra * k / SWEEP_POINTS)
        if mix then AddScenario(mix, true) end
    end

    -- Gold no dearer than silver (it happens): the mixes above only use as
    -- many better units as the skill needs, so silver could still be bought
    -- where gold costs less. Each mix is also tried with those materials all
    -- gold; the cheapest way to each tier then picks it up (2026-10-08).
    local free = {}
    for i, s in ipairs(qslots) do
        local lowPrice, highPrice = addon:GetMarketPrice(s.low, true), addon:GetMarketPrice(s.high, true)
        if lowPrice and highPrice and highPrice <= lowPrice then free[i] = s.quantity end
    end
    if next(free) then
        local built = {}
        for i, sc in ipairs(scenarios) do built[i] = sc end
        for _, sc in ipairs(built) do
            local units = {}
            for i, s in ipairs(qslots) do units[i] = math.max(sc.mix[s.low] or 0, free[i] or 0) end
            AddScenario(units, sc.concentrate)
        end
    end

    local data = { qualities = qualities, outputs = outputs, scenarios = scenarios, updated = time() }
    -- The same as last read (clicking a recipe again, opening the
    -- profession): saved, but nothing worked out from it starts over
    if not addon:SameData(addon.char.tierData[recipeID], data, { updated = true }) then addon:DataChanged() end
    addon.char.tierData[recipeID] = data
end

-- Price of one tier's item. Materials and consumables have a separate item
-- per tier; gear shares one item ID across tiers, so it's priced by link.
local function GetTierPrice(td, tier)
    local out = td.outputs[tier]
    if not out or not out.itemID then return nil end

    local sharedID = true
    for t, other in pairs(td.outputs) do
        if t ~= tier and other.itemID ~= out.itemID then
            sharedID = false
        end
    end
    -- The tour's frozen prices have one per item, gear too (Tour.lua)
    if not sharedID or addon:UsingTourData() then
        local price, source, age, note = addon:GetMarketPriceInfo(out.itemID)
        return price, source, age, out.itemID, note
    end

    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if out.link and api and api.GetAuctionPriceByItemLink then
        local ok, price = pcall(api.GetAuctionPriceByItemLink, "Goldsmith", out.link)
        if ok and price and price > 0 then
            -- Gear tiers are often thinly listed; check for outliers against
            -- the item's usual price across tiers
            -- Auctionator only gives an age per item ID, so every tier of
            -- the item shares it
            local checked, source, age, note = addon:CheckAgainstMarket(out.itemID, price, "Auctionator",
                addon:GetAuctionatorAge(out.itemID))
            return checked, source, age, out.itemID, note
        end
    end
end

-- Better-quality units a scenario uses for a recipe slot. Older saved
-- scenarios used mats = "high" for all best materials.
function addon:ScenarioHighUnits(scenario, slot)
    local ids = slot.itemIDs or {}
    if #ids < 2 then return 0 end
    if scenario.mix then
        return math.min(scenario.mix[ids[1]] or 0, slot.quantity)
    end
    return scenario.mats == "high" and slot.quantity or 0
end

-- How one quality of a material is made: its recipe's Crafts row for that
-- tier (without concentration if that reaches it), worked out with the
-- stats of whoever makes it best (GetCrafter): a Jewelcrafting vial in an
-- Alchemy plan is Trypttamine's craft, and which quality it reaches
-- depends on their skill. Returns row, recipe, crafter's key, or nil when
-- no character has that recipe's quality data. `making` guards against
-- recipes that lead back to themselves. Shared with the planner.
local making = {}
-- Results kept until data changes (asked for every quality slot of every
-- mix of every recipe); recipes by output item ID, rebuilt with recipesVersion
local craftedRowCache = addon:NewCache()
local byOutputID, byOutputIDVersion
local CraftedTierRowUncached

-- making[itemID] = the work coroutine costing it (true outside work). A
-- guard left by a coroutine an error killed doesn't count, or one error
-- would turn the item's crafted price off until /reload.
local function Making(itemID)
    local m = making[itemID]
    return m and (m == true or coroutine.status(m) ~= "dead")
end

function addon:CraftedTierRow(itemID, name)
    if not itemID or Making(itemID) then return nil end
    local store = craftedRowCache:Get()
    local hit = store[itemID]
    if hit == nil then
        local row, recipe, key = CraftedTierRowUncached(itemID, name)
        hit = row and { row, recipe, key } or false
        store[itemID] = hit
    end
    if hit then return hit[1], hit[2], hit[3] end
end

CraftedTierRowUncached = function(itemID, name)
    if not byOutputID or byOutputIDVersion ~= addon.recipesVersion then
        byOutputID, byOutputIDVersion = {}, addon.recipesVersion
        for _, r in pairs(GoldsmithDB.recipes) do
            if r.outputItemID and not byOutputID[r.outputItemID] then byOutputID[r.outputItemID] = r end
        end
    end
    local recipe = byOutputID[itemID] or (name and addon:FindRecipeByOutput(name))
    if not recipe then return nil end
    -- The best crafter, else anyone with the recipe's quality data
    local key = addon:GetCrafter(recipe.recipeID)
    local c = key and GoldsmithDB.characters[key]
    if not (c and c.tierData and c.tierData[recipe.recipeID]) then
        key, c = nil, nil
        for k, other in pairs(GoldsmithDB.characters) do
            if other.tierData and other.tierData[recipe.recipeID] then key, c = k, other break end
        end
    end
    if not c then return nil end
    local tier
    for t, out in pairs(c.tierData[recipe.recipeID].outputs or {}) do
        if out.itemID == itemID then tier = t end
    end
    if not tier then return nil end
    -- No pcall inside work: work spread over frames may pause inside
    -- (WithCharacter handles both cases); an error there ends the coroutine,
    -- which Making() then ignores
    local co = coroutine.running()
    making[itemID] = co or true
    local rows
    if co then
        rows = addon:WithCharacter(key, addon.GetTierRows, addon, recipe)
    else
        local ok, result = pcall(addon.WithCharacter, addon, key, addon.GetTierRows, addon, recipe)
        making[itemID] = nil
        if not ok then error(result, 0) end
        rows = result
    end
    making[itemID] = nil
    local row
    for _, r in ipairs(rows or {}) do
        if r.tier == tier and (not row or (row.concentrate and not r.concentrate)) then row = r end
    end
    if row and row.cost and not row.partial then return row, recipe, key end
end

-- Concentration isn't free: when a material's craft spends it, it's
-- charged at this much gold a point when deciding whether crafting beats
-- buying (the same as the least a concentration plan accepts). A gold
-- Sunglass Vial at 47g of materials and ~373 concentration counts as about
-- 234g, not 47g (user, 2026-10-10: factor g/conc into the calculation).
addon.CONC_POINT_COST = 0.5 * 10000

-- Concentration a tier row spends per item made (0 without concentration)
function addon:ConcentrationPerItem(row)
    if not (row and row.concentrate and row.concentration) then return 0 end
    return row.concentration / math.max(row.outputPerCraft or 1, 1)
end

-- What making a material quality costs, its concentration charged.
-- sharing: the profession of a craft that spends concentration itself. A
-- material made with that same concentration isn't counted as made: the
-- craft takes it first. Gold inks counted as crafted made 2 gold Missives
-- a +490g to-do; the Missives took 450 of 494, the inks were bought and it
-- came to +341g (user, 2026-10-18).
-- Without concentration, the plan the craft gets (CraftPlanUnit) when it's
-- cheaper: the row prices its own materials as bought, so a Missive's
-- Sienna Ink counted at the AH's 19.18g while its plan mills the pigments
-- for 18.43g, and the to-do and the queue disagreed (user, 2026-10-25).
local function CraftedTierCost(itemID, name, sharing)
    local row, recipe = addon:CraftedTierRow(itemID, name)
    if row and sharing and row.concentrate and recipe and recipe.profession == sharing then return nil end
    if not row then return nil end
    local unit = row.cost
    if not row.concentrate and not addon.craftUnitBusy then
        local planned = addon:CraftPlanUnit(itemID, name)
        if planned and planned < unit then unit = planned end
    end
    return unit + addon:ConcentrationPerItem(row) * addon.CONC_POINT_COST
end

-- The cheaper of buying a material quality and making it, else what you
-- paid: a gold Sunglass Vial listed at 293g made the gold Draught of
-- Rampant Abandon row cost 245g each, while its plan crafted the vials for
-- 49g and came to 61g (2026-10-10)
-- Salvaging for it (milling pigments) too, when that beats the rest by the
-- plan's margin, as the plan would (SalvageUnitCost; user, 2026-10-25)
local function QualityPrice(itemID, name, sharing)
    local market = addon:GetMarketPrice(itemID, true)
    local crafted = CraftedTierCost(itemID, name, sharing)
    -- Your setting for making materials (craftSave), unless picked to craft
    if market and crafted and addon:Setting("craftSave") ~= 10
        and not (GoldsmithDB.materialPicks and GoldsmithDB.materialPicks[itemID] == "Craft") then
        local share = tonumber(addon:Setting("craftSave"))
        if not share or crafted * (1 + share / 100) >= market then crafted = nil end
    end
    local best = market and crafted and math.min(market, crafted) or market or crafted
    local salvage, margin = addon:SalvageUnitCost(itemID, name)
    if salvage and (not best or salvage * (1 + margin) < best) then best = salvage end
    return best or addon:GetOwnCost(name)
end

-- Cost per crafted item for a scenario's materials: each quality material
-- split between its lowest and best quality as the mix says (priced by
-- those exact items, the cheaper of buying and making them), everything
-- else at its cheapest known cost. Uses the craft model (your stats, or
-- none with noProcs).
local function ScenarioCost(recipe, scenario, noProcs)
    local outputPerCraft, modelSlots = addon:GetCraftModel(recipe, noProcs)
    local perCraft, complete = 0, true
    local sharing = scenario and scenario.concentrate and recipe.profession
    for _, m in ipairs(modelSlots) do
        local ids = m.slot.itemIDs or {}
        local useFactor = m.slot.quantity > 0 and (m.quantity / m.slot.quantity) or 1
        if #ids > 1 then
            local high = addon:ScenarioHighUnits(scenario, m.slot)
            local low = m.slot.quantity - high
            -- Only the qualities the mix uses (crafting prices are worked out)
            local lowPrice, highPrice
            if low > 0 then lowPrice = QualityPrice(ids[1], m.slot.names[1], sharing) end
            if high > 0 then highPrice = QualityPrice(ids[#ids], m.slot.names[#ids], sharing) end
            if (low > 0 and not lowPrice) or (high > 0 and not highPrice) then
                complete = false
            end
            perCraft = perCraft + ((lowPrice or 0) * low + (highPrice or 0) * high) * useFactor
        else
            local unit = addon:GetSlotUnitCost(m.slot)
            if unit then
                perCraft = perCraft + unit * m.quantity
            else
                complete = false
            end
        end
    end
    return perCraft / outputPerCraft, complete, outputPerCraft
end

-- The same, for other files (the planner prices mixes it builds itself)
function addon:GetScenarioCost(recipe, scenario)
    return ScenarioCost(recipe, scenario)
end

-- The worst case for a Crafts row (a tier row or GetRecipeProfit's
-- result): cost per item with no multicraft or resourcefulness, like TSM's
-- crafting cost. Worked out on request (hover) rather than for every row.
function addon:GetWorstCaseCost(recipe, info)
    if info.scenario then
        return (ScenarioCost(recipe, info.scenario, true))
    end
    return (addon:GetRecipeCost(recipe, true))
end

-- Crafting from Goldsmith: the materials list to give the game for a
-- scenario's mix of qualities (nil scenario: all lowest quality; or
-- { chosen = { [itemID] = true } } for the qualities a plan picked, any
-- of them), built
-- the same way as the lists the game was asked about, from the recipe's
-- schematic (the profession must be open). Only quality materials go in
-- it; the game adds the fixed ones itself.
-- Returns the list and what one craft needs of every material, quality and
-- fixed ({ [itemID] = quantity }), or nil.
-- held = { crafts = n, concentrate = bool }: where you're short of the
-- lower quality for n crafts but hold spare gold, the gold is used instead
-- if MayUseHeldGold says so (better materials only add skill, so the tier
-- can only stay or go up).
-- Then a third value: { swaps = { { itemID (gold), name, units (per
-- craft) } }, tier = the tier the game says the list makes, or nil }.
function addon:GetCraftReagents(recipeID, scenario, held)
    local ok, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
    if not ok or not schematic then return nil end
    local qslots = QualitySlots(schematic)
    local highUnits, base = {}, {}
    for i, s in ipairs(qslots) do
        if scenario and scenario.mix then
            highUnits[i] = scenario.mix[s.low] or 0
        elseif scenario and scenario.mats == "high" then
            highUnits[i] = s.quantity
        elseif scenario and scenario.chosen then
            -- { [itemID] = true }: the better quality where it was chosen,
            -- or a middle one: Dragonflight and War Within materials have
            -- three qualities, and a plan's silver went in as bronze
            highUnits[i] = scenario.chosen[s.high] and s.quantity or 0
            for _, id in ipairs(s.ids) do
                if id ~= s.high and scenario.chosen[id] then base[i] = id end
            end
        end
    end
    local swapped
    if held and (held.crafts or 0) > 0 then
        local n = held.crafts
        for i, s in ipairs(qslots) do
            local high = math.min(highUnits[i] or 0, s.quantity)
            local low = s.quantity - high
            if low > 0 and s.low ~= s.high and addon:MayUseHeldGold(s.low, s.high) then
                local haveLow = addon:CraftCount(base[i] or s.low)
                local spareHigh = addon:CraftCount(s.high) - high * n
                if haveLow < low * n and spareHigh >= n then
                    -- Per craft: enough gold to cover the shortfall, as far
                    -- as the gold you hold goes
                    local short = math.ceil((low * n - haveLow) / n)
                    local units = math.min(short, math.floor(spareHigh / n), low)
                    if units > 0 then
                        highUnits[i] = high + units
                        swapped = swapped or { swaps = {} }
                        table.insert(swapped.swaps, { itemID = s.high, units = units,
                            name = C_Item.GetItemNameByID(s.high) })
                    end
                end
            end
        end
    end
    -- Which tier a list really makes, by the game
    local td = addon:StatsChar().tierData[recipeID]
    local function TierOf(list)
        local op = Operation(recipeID, list, held and held.concentrate == true)
        if not (op and td) then return nil end
        for tier, qualityID in ipairs(td.qualities) do
            if qualityID == op.craftingQualityID then return tier end
        end
    end

    -- The other way: silver you hold for gold you're short of, when it
    -- costs about the same (user, 2026-10-09: interchangeable both ways).
    -- Less gold can drop the tier, so the game is asked first and the swap
    -- is undone if it would. Without concentration only: with it, the
    -- concentration cost would rise past what the plan counted.
    if held and (held.crafts or 0) > 0 and held.tier and not held.concentrate then
        local n, before, down = held.crafts, {}, {}
        for i, s in ipairs(qslots) do
            before[i] = highUnits[i]
            local high = math.min(highUnits[i] or 0, s.quantity)
            local low = s.quantity - high
            if high > 0 and s.low ~= s.high and addon:MayUseHeldSilver(s.low, s.high) then
                local haveHigh = addon:CraftCount(s.high)
                local spareLow = addon:CraftCount(s.low) - low * n
                if haveHigh < high * n and spareLow >= n then
                    local short = math.ceil((high * n - haveHigh) / n)
                    local units = math.min(short, math.floor(spareLow / n), high)
                    if units > 0 then
                        highUnits[i] = high - units
                        table.insert(down, { itemID = s.low, units = units, down = true,
                            name = C_Item.GetItemNameByID(s.low) })
                    end
                end
            end
        end
        if #down > 0 then
            local tier = TierOf(BuildList(qslots, highUnits))
            if tier and tier >= held.tier then
                swapped = swapped or { swaps = {} }
                for _, d in ipairs(down) do table.insert(swapped.swaps, d) end
            else
                for i in ipairs(qslots) do highUnits[i] = before[i] end
            end
        end
    end

    local list = BuildList(qslots, highUnits, base)
    if swapped then swapped.tier = TierOf(list) end
    local needs = {}
    for _, entry in ipairs(list) do
        needs[entry.reagent.itemID] = (needs[entry.reagent.itemID] or 0) + entry.quantity
    end
    for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
        local only = slot.reagents and #slot.reagents == 1 and slot.reagents[1].itemID
        if slot.required and only then
            needs[only] = (needs[only] or 0) + slot.quantityRequired
        end
    end
    -- The finishing reagent the plan counts (GetCraftModel), so the craft
    -- gets what was paid for
    local choice = addon:GetFinishingChoice(GoldsmithDB.recipes[recipeID])
    for _, pick in ipairs(choice and choice.picks or {}) do
        local o = pick.option
        table.insert(list, { reagent = { itemID = o.itemID }, quantity = o.quantity, dataSlotIndex = o.dataSlotIndex })
        needs[o.itemID] = (needs[o.itemID] or 0) + o.quantity
    end
    return list, needs, swapped
end

-- Whether a scenario uses gold of a material whose gold costs no more than
-- its silver right now (so a gold pick isn't a puzzle)
function addon:MixUsesCheaperGold(recipe, scenario)
    for _, slot in ipairs(recipe.reagents) do
        local ids = slot.itemIDs or {}
        if #ids > 1 and addon:ScenarioHighUnits(scenario, slot) > 0 then
            local low, high = addon:GetMarketPrice(ids[1], true), addon:GetMarketPrice(ids[#ids], true)
            if low and high and high <= low then return true end
        end
    end
    return false
end

-- Whether gold you hold may stand in for silver you're short of: when it
-- costs about the same (within HELD_UPGRADE_MARGIN), or you chose to on the
-- plan's material row (ui2.useHeldGold[gold itemID]). Pricier gold is kept:
-- it's worth more sold than used for silver's job.
local HELD_UPGRADE_MARGIN = 0.10
function addon:MayUseHeldGold(lowID, highID)
    local chosen = GoldsmithDB.ui2.useHeldGold and GoldsmithDB.ui2.useHeldGold[highID]
    if chosen ~= nil then return chosen end
    local low, high = addon:GetMarketPrice(lowID, true), addon:GetMarketPrice(highID, true)
    if not low or not high then return false end
    return high <= low * (1 + HELD_UPGRADE_MARGIN)
end

-- And silver you hold for gold you're short of: when silver costs about
-- the same or less (it's worth no more used than sold)
function addon:MayUseHeldSilver(lowID, highID)
    local low, high = addon:GetMarketPrice(lowID, true), addon:GetMarketPrice(highID, true)
    if not low or not high then return false end
    return low <= high * (1 + HELD_UPGRADE_MARGIN)
end

-- Plain description of a scenario's materials by the quality icons the
-- player sees: "all silver", "all gold", or "8 gold Powder Pigment, 2 gold
-- Sanguithorn Pigment" (the rest silver). Older materials with three
-- qualities start at bronze; a mix of both kinds says "lowest quality".
-- (Not "cheapest": gold is sometimes cheaper than silver.) Also returns
-- "low", "high" or "mix".
function addon:DescribeMix(recipe, scenario)
    local parts, anyLow, anyHigh, lowNames = {}, false, false, {}
    for _, slot in ipairs(recipe.reagents) do
        if slot.itemIDs and #slot.itemIDs > 1 then
            local high = addon:ScenarioHighUnits(scenario, slot)
            if high > 0 then
                anyHigh = true
                table.insert(parts, string.format("%d gold %s", high, slot.names[1]))
            end
            if high < slot.quantity then anyLow = true end
            lowNames[#slot.itemIDs >= 3 and "bronze" or "silver"] = true
        end
    end
    if not anyHigh then
        local only = next(lowNames)
        return (only and not next(lowNames, only)) and ("all " .. only) or "all lowest quality", "low"
    end
    if not anyLow then return "all gold", "high" end
    return table.concat(parts, ", "), "mix"
end

-- Concentration a craft spends: the full cost, what the game takes to
-- start. Ingenuity isn't counted on: it was averaged in (263 for a 278
-- craft), so gold per point and the numbers shown didn't match what you
-- spend, and one craft gets 139 back or nothing. A refund is a bonus the
-- next plan uses (user, 2026-10-28: "if we get some back cool. then we
-- can plan around the concentration we got lucky on").
local function ExpectedConcentration(recipe, scenario)
    return math.max(scenario.concentration, 0)
end

-- Whether concentration mix a beats b: more gold per point, and when both
-- show the same per point (to the silver, as listed) they earn the same
-- from a day's concentration, so the one making more per craft wins: fewer
-- crafts, fewer materials bought and fewer items to sell for the same gold.
-- All gold (1.144g a point, +246g a craft) ranked above all silver (1.140g,
-- +374g a craft) on a Missive, both shown as 1.14g (user, 2026-10-18).
-- Rounded rather than "within x%", so it's a consistent order for sorting.
local function PointKey(e)
    return e.concentrationValue and math.floor(e.concentrationValue / 100 + 0.5) or -math.huge
end
function addon:BetterConcentration(a, b)
    local ka, kb = PointKey(a), PointKey(b)
    if ka ~= kb then return ka > kb end
    return (a.profit or 0) * (a.outputPerCraft or 1) > (b.profit or 0) * (b.outputPerCraft or 1)
end

-- One row per reachable tier, for the Crafts tab and plans. For each tier,
-- the cheapest way to reach it without concentration is preferred
-- (concentration is limited); otherwise the concentration option that earns
-- the most per concentration point. Returns nil for crafts without tier
-- data (they show as a single row).
--   { tier, tierCount, itemID, scenario, mix, concentrate, concentration
--     (expected per craft), cost, partial, price, priceSource, priceAge,
--     priceNote (why the price was adjusted, if it was), profit, margin, demand, demandSource, concentrationValue, scenarios }
-- Rows are shared until data changes (see tierRowsCache); don't change them.
local function BuildTierRows(recipe)
    local td = addon:StatsChar().tierData[recipe.recipeID]
    if not td then return nil end

    local evaluated = {}
    for _, s in ipairs(td.scenarios) do
        -- Between mixes too: a craft with many mixes was one long frame on
        -- the laptop (Characters 29 ms, Crafts 25 ms; 2026-10-26). Nothing
        -- is stored until all are done, and the costing helpers that set
        -- busy flags don't pause inside (Planner.lua, addon.noYield).
        addon:Yield()
        local cost, complete, outputPerCraft = ScenarioCost(recipe, s)
        local price, source, age, itemID, note = GetTierPrice(td, s.tier)
        -- Valued at its usual price when the listing jumped (PriceJump)
        local usual, jumped = addon:PriceJump(itemID, price, source)
        if usual then price, note = usual, jumped end
        local e = {
            scenario = s, tier = s.tier, mix = s.mix, concentrate = s.concentrate,
            concentration = ExpectedConcentration(recipe, s),
            cost = cost, partial = not complete, outputPerCraft = outputPerCraft,
            price = price, priceSource = source, priceAge = age, priceNote = note, itemID = itemID,
            jumped = jumped,
        }
        if price then
            e.profit = price * (1 - AH_CUT) - cost
            e.margin = cost > 0 and (e.profit / cost * 100) or nil
            addon:DoubtPrice(e, itemID, recipe.outputName)
        end
        table.insert(evaluated, e)
    end

    -- Concentration value: extra profit per craft from concentrating,
    -- compared with the most profitable way without concentration, per
    -- point of concentration spent. A way without it that loses gold isn't
    -- the alternative (you'd not craft it), so the comparison is with 0:
    -- a scroll losing 1,000g without concentration and making 5g with it
    -- looked like a great use of 400 points (user, 2026-10-09).
    local bestPlain
    for _, e in ipairs(evaluated) do
        if not e.concentrate and e.profit and (not bestPlain or e.profit > bestPlain) then
            bestPlain = e.profit
        end
    end
    if bestPlain and bestPlain < 0 then bestPlain = 0 end
    for _, e in ipairs(evaluated) do
        if e.concentrate and e.concentration > 0 and e.profit and bestPlain then
            e.concentrationValue = (e.profit - bestPlain) * e.outputPerCraft / e.concentration
        end
    end

    -- (BetterConcentration: most per point, ties by profit per craft)
    -- Up to two rows per tier: the cheapest way without concentration, and
    -- the concentration option earning the most per point. Both are shown
    -- so a loss-making way without concentration never hides a profitable
    -- one with it (and "Profitable only" hides just the one that loses).
    local plain, concentrated = {}, {}
    for _, e in ipairs(evaluated) do
        if e.concentrate then
            local current = concentrated[e.tier]
            if not current or addon:BetterConcentration(e, current) then
                concentrated[e.tier] = e
            end
        else
            local current = plain[e.tier]
            if not current or e.cost < current.cost then
                plain[e.tier] = e
            end
        end
    end

    local rows = {}
    for tier = 1, #td.qualities do
        -- Both checked by index: ipairs stops at the first nil, which
        -- dropped tiers only reachable with concentration (no plain row)
        local options = { plain[tier], concentrated[tier] }
        for i = 1, 2 do
            local row = options[i]
            -- Concentration that lands on a tier you can already reach
            -- without it at the same cost adds nothing; skip it
            local redundant = row and row.concentrate and plain[tier] and plain[tier].cost <= row.cost
            if row and not redundant then
                row.tierCount = #td.qualities
                row.scenarios = evaluated
                row.description = addon:DescribeMix(recipe, row.scenario)
                if row.itemID then
                    row.demand, row.demandSource = addon:GetDemand(row.itemID, recipe.outputName)
                    row.saleRate = addon:GetSaleRate(row.itemID)
                end
                table.insert(rows, row)
            end
        end
    end
    for _, e in ipairs(evaluated) do
        e.description = e.description or addon:DescribeMix(recipe, e.scenario)
        e.tierCount = #td.qualities
    end
    return rows
end

function addon:GetTierRows(recipe)
    local store = tierRowsCache:Get()
    local char = addon:StatsChar()
    local byChar = store[char]
    if not byChar then
        byChar = {}
        store[char] = byChar
    end
    local rows = byChar[recipe.recipeID]
    if rows == nil then
        rows = BuildTierRows(recipe) or false
        byChar[recipe.recipeID] = rows
    end
    return rows or nil
end

-- Concentration budget
--
-- Professions with no concentration at all (their recipes never use it)
addon.NO_CONCENTRATION = { Cooking = true }
--
-- The concentration currency a recipe spends, from its stats (any
-- character's: the currency is the same for everyone), or nil
function addon:RecipeConcentrationCurrency(recipeID)
    if not recipeID then return nil end
    local function From(c)
        local stats = c and c.recipeStats and c.recipeStats[recipeID]
        local id = stats and stats.concentrationCurrencyID
        if id and id > 0 then return id end
    end
    local id = From(addon:StatsChar()) or From(addon.char)
    if id then return id end
    for _, c in pairs(GoldsmithDB.characters or {}) do
        id = From(c)
        if id then return id end
    end
end

-- Your current concentration for a profession, read from its currency.
-- Returns current, max, and minutes until full (nil if unknown), or nil if
-- the profession's concentration currency isn't known yet (open it once).
-- recipe: that recipe's own concentration. Each expansion's version of a
-- profession has its own, and the profession's is the current expansion's:
-- a War Within craft was checked against Midnight's 138 while The War
-- Within's was 1000 (tflo, GitHub, 2026-11-14).
function addon:GetConcentration(profession, recipe)
    local currencyID = recipe and addon:RecipeConcentrationCurrency(recipe.recipeID)
        or GoldsmithDB.concentrationCurrency and GoldsmithDB.concentrationCurrency[profession]
    if not currencyID or currencyID == 0 then return nil end
    local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, currencyID)
    if not ok or not info then return nil end
    local current, max = info.quantity or 0, info.maxQuantity or 0
    local minutesToFull
    local cycleMS, perCycle = info.rechargingCycleDurationMS, info.rechargingAmountPerCycle
    if cycleMS and perCycle and cycleMS > 0 and perCycle > 0 and max > current then
        minutesToFull = (max - current) / perCycle * cycleMS / 60000
    end
    return current, max, minutesToFull
end

-- Crafting buffs
--
-- Some specializations have a buff that adds crafting stats while it's on:
-- Blacksmithing's Everburning Ignition, Enchanting's Shattered Essence
-- (from shattering a mote). Matched by part of the buff's name. A buff is
-- only missed on a character once Goldsmith has seen it on them, so nobody
-- without the specialization is told to turn on something they can't
-- (saved in addon.char.craftBuffs[profession] = the buff's full name).
-- Other professions get added here when one turns up (user, 2026-10-12).
-- expansion: the only recipes it helps. Everburning Ignition is from The
-- War Within's specialization: it raised Khaz Algar recipes' stats and
-- left Midnight's alone (tested in game, 2026-10-12).
local CRAFT_BUFFS = {
    Blacksmithing = { "Ignition", expansion = 10 },
    Enchanting = { "Shattered Essence" }, -- raises Midnight enchants too (tested, 2026-10-12)
}

-- Your buffs' names (pcall: a buff's details can be hidden in combat)
local function PlayerBuffNames()
    local names = {}
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return names end
    for i = 1, 255 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or not aura then break end
        -- :lower() fails on a hidden (secret) name, so those are skipped
        local okName, name = pcall(function() return type(aura.name) == "string" and aura.name:lower() and aura.name end)
        if okName and name then table.insert(names, name) end
    end
    return names
end

-- Returns the buff's name when it's off on this character, else nil.
-- recipe: only when the buff helps that recipe (its expansion)
function addon:MissingCraftBuff(profession, recipe)
    local patterns = CRAFT_BUFFS[profession]
    if not (patterns and addon.char) then return nil end
    if recipe and patterns.expansion and addon:GetRecipeExpansion(recipe) ~= patterns.expansion then
        addon:NoteCraftBuffs()
        return nil
    end
    addon.char.craftBuffs = addon.char.craftBuffs or {}
    for _, name in ipairs(PlayerBuffNames()) do
        for _, pattern in ipairs(patterns) do
            if name:find(pattern, 1, true) then
                addon.char.craftBuffs[profession] = name
                return nil
            end
        end
    end
    return addon.char.craftBuffs[profession]
end

-- Looks for every crafting buff (on any change to your buffs), so one is
-- learned the first time it's on, wherever you are
function addon:NoteCraftBuffs()
    for profession in pairs(CRAFT_BUFFS) do addon:MissingCraftBuff(profession) end
end
local buffWatch = CreateFrame("Frame")
buffWatch:RegisterUnitEvent("UNIT_AURA", "player")
buffWatch:SetScript("OnEvent", function() addon:NoteCraftBuffs() end)

-- /gsm buffs: your buffs now, and the crafting buffs Goldsmith knows
function addon:PrintCraftBuffs()
    local names = table.concat(PlayerBuffNames(), ", ")
    print("|cFFFFD100Goldsmith|r your buffs: " .. (names ~= "" and names or "none"))
    for profession in pairs(CRAFT_BUFFS) do
        -- Checked first: it records the buff when it's on now
        local off = addon:MissingCraftBuff(profession)
        local seen = addon.char and addon.char.craftBuffs and addon.char.craftBuffs[profession]
        print(string.format("  %s: %s", profession, seen and ("seen " .. seen .. (off and ", off now" or ", on now"))
            or "not seen on this character yet"))
    end
end

-- The best way to spend `budget` concentration on a profession's crafts.
--
-- Every way of concentrating on every craft is an option: each tier, and
-- each material mix the sweep in RefreshTierData found (richer mixes cost
-- more in materials but less concentration). Only options that make a
-- profit with concentration are used, and only those accept(recipe, row)
-- allows, if given. Each item is capped at about a day of its sales, less
-- what you already hold; an item you hold a day's sales of isn't planned.
--
-- 1. Fill: most extra gold per concentration point first, as many crafts
--    as fit, then the next. For a budget that runs out, this is what earns
--    the most.
-- 2. Improve: whole crafts leave concentration over (700 left and 343 per
--    craft makes 2 and wastes 14). Repeatedly make the single change that
--    earns the most: add a craft that fits, or switch one craft to another
--    mix of the same recipe (e.g. richer, freeing concentration for one
--    more craft; or pricier but earning more, when an item's sales cap is
--    what's limiting). Stops when nothing earns more. Small searches, so
--    no stutter.
--
-- Starting a craft needs its full concentration cost, and that's what each
-- craft is counted at: ingenuity's refund is luck (planned 3 with 1000,
-- only 2 started at 340 each; user 2026-10-16).
-- Returns { { recipe, row, tierCount, crafts, points, gain, profit } }
-- (most gain first), points used, total extra profit from concentrating,
-- and what passed `accept` but was held back: you hold some unsold, or
-- (TSM only) the region sells under one a day: { { recipe, row,
-- tierCount, demand, demandSource, held } }, most gold per point first, so
-- the Crafts tab can say why. Your own sales never cap a plan.
local MAX_IMPROVEMENTS = 30
local MAX_CRAFTS_TRIED = 200

function addon:PlanConcentration(profession, budget, accept)
    -- Only recipes that spend this concentration (each expansion's version
    -- of a profession has its own)
    local currencyID = GoldsmithDB.concentrationCurrency and GoldsmithDB.concentrationCurrency[profession]
    local found, caps, skipped = {}, {}, {}
    -- A list, since the work may wait for a frame between recipes
    for _, recipeID in ipairs(addon:Keys(GoldsmithDB.recipes)) do
        addon:Yield()
        local recipe = GoldsmithDB.recipes[recipeID] or {}
        local char = addon:StatsChar()
        local stats = char.recipeStats[recipe.recipeID]
        -- Only recipes this character knows: stats are also read for
        -- recipes only looked at (Mark of the Magister was a to-do on a
        -- character who hadn't learned it, 2026-10-09)
        local known = char.knownRecipes and char.knownRecipes[recipe.recipeID]
        if recipe.profession == profession and known and stats and stats.concentrationCurrencyID == currencyID then
            local rows = addon:GetTierRows(recipe) or {}
            for _, e in ipairs(rows[1] and rows[1].scenarios or {}) do
                if e.concentrate and e.concentration > 0 and e.concentrationValue and e.concentrationValue > 0
                    and e.profit and e.profit > 0 and (not accept or accept(recipe, e)) then
                    -- One cap per item made (each tier is its own item, but
                    -- gear's tiers share one item ID)
                    local capKey = e.itemID or (recipe.recipeID .. ":" .. e.tier)
                    if e.itemID and addon:IsGear(e.itemID) then capKey = e.itemID .. ":" .. e.tier end
                    if caps[capKey] == nil then
                        local demand, source = e.demand, e.demandSource
                        if not demand and e.itemID then demand, source = addon:GetDemand(e.itemID, recipe.outputName) end
                        -- What you already hold (bags, banks, AH listings): an
                        -- item still sitting unsold isn't made again until it
                        -- sells. Whether it sells at all is for the
                        -- recommendation rules (TSM or Goldsmith Data).
                        local held = e.itemID and addon:GetHeld(e.itemID, e.tier) or 0
                        local cap
                        if held >= 1 then
                            cap = 0
                        elseif source == "TSM region" then
                            -- Every seller's sales: about a day of them at most
                            cap = (demand < 1 or e.outputPerCraft <= 0) and 0
                                or math.max(math.floor(demand / e.outputPerCraft), 1)
                        else
                            -- Your own sales only show it sells at least that
                            -- fast: you couldn't make more (concentration is the
                            -- limit), or it wasn't worth making then (user,
                            -- 2026-10-09). Concentration itself caps the plan.
                            cap = math.huge
                        end
                        caps[capKey] = cap
                        if cap == 0 then
                            -- Worth concentration but held back: kept so the
                            -- Crafts tab can say why nothing is planned
                            skipped[capKey] = { recipe = recipe, row = e, tierCount = e.tierCount,
                                demand = demand, demandSource = source, held = held }
                        end
                    elseif caps[capKey] == 0 and skipped[capKey]
                        and e.concentrationValue > skipped[capKey].row.concentrationValue then
                        -- The best mix of a held-back item, for the hover
                        skipped[capKey].row = e
                    end
                    if caps[capKey] > 0 then
                        found[capKey] = found[capKey] or {}
                        table.insert(found[capKey], {
                            recipe = recipe, row = e, tierCount = e.tierCount, capKey = capKey,
                            full = e.scenario.concentration, points = math.max(e.scenario.concentration, 1),
                            gain = e.concentrationValue * e.concentration,
                        })
                    end
                end
            end
        end
    end

    -- Drop mixes never worth using: another mix of the same item costs no
    -- more concentration and earns at least as much per craft
    local options, byRecipe = {}, {}
    for _, list in pairs(found) do
        table.sort(list, function(a, b)
            if a.full ~= b.full then return a.full < b.full end
            return a.gain > b.gain
        end)
        local bestGain = -math.huge
        for _, o in ipairs(list) do
            if o.gain > bestGain then
                bestGain = o.gain
                table.insert(options, o)
                byRecipe[o.recipe] = byRecipe[o.recipe] or {}
                table.insert(byRecipe[o.recipe], o)
            end
        end
    end

    local counts, used, left = {}, {}, budget
    local function Room(capKey, adjust)
        return caps[capKey] - (used[capKey] or 0) - (adjust or 0)
    end
    local function Crafts(option, n)
        counts[option] = (counts[option] or 0) + n
        used[option.capKey] = (used[option.capKey] or 0) + n
        left = left - n * option.points
    end
    -- How many crafts of an option fit in `amount` concentration
    local function Fit(option, amount)
        if amount < option.full then return 0 end
        return math.floor((amount - option.full) / option.points) + 1
    end

    -- 1. Fill by gold per point
    table.sort(options, function(a, b) return a.gain / a.points > b.gain / b.points end)
    for _, o in ipairs(options) do
        local n = math.min(Room(o.capKey), Fit(o, left))
        if n > 0 then Crafts(o, n) end
    end

    -- 2. Improve
    local byGain = {}
    for _, o in ipairs(options) do table.insert(byGain, o) end
    table.sort(byGain, function(a, b) return a.gain > b.gain end)
    local minFull = math.huge
    for _, o in ipairs(options) do minFull = math.min(minFull, o.full) end

    -- The option of another recipe than `skip` earning the most per craft
    -- that fits in `amount`
    local function BestAdd(amount, skip)
        if amount < minFull then return nil end
        for _, o in ipairs(byGain) do
            if o.recipe ~= skip and amount >= o.full and Room(o.capKey) > 0 then return o end
        end
    end

    -- A recipe's crafts now: points used, extra gold, and crafts per item
    local function RecipeUse(recipe)
        local points, gain, perItem = 0, 0, {}
        for _, o in ipairs(byRecipe[recipe]) do
            local n = counts[o] or 0
            points = points + n * o.points
            gain = gain + n * o.gain
            perItem[o.capKey] = (perItem[o.capKey] or 0) + n
        end
        return points, gain, perItem
    end

    for _ = 1, MAX_IMPROVEMENTS do
        addon:Yield()
        local bestValue, bestMove = 1, nil -- at least 1 copper better
        local add = BestAdd(left)
        if add and add.gain > bestValue then
            bestValue, bestMove = add.gain, { add = add }
        end
        -- Re-plan one recipe: its concentration plus what's left, split
        -- between up to two of its mixes (i of a, then j of b), then the
        -- best craft of another recipe that fits in what remains
        for recipe, list in pairs(byRecipe) do
            local points, gain, own = RecipeUse(recipe)
            if points > 0 then
                local amount = points + left
                for _, a in ipairs(list) do
                    local roomA = Room(a.capKey) + (own[a.capKey] or 0)
                    for i = 0, math.min(roomA, Fit(a, amount), MAX_CRAFTS_TRIED) do
                        local afterA = amount - i * a.points
                        for _, b in ipairs(list) do
                            local j = 0
                            if b ~= a then
                                local roomB = Room(b.capKey) + (own[b.capKey] or 0) - (b.capKey == a.capKey and i or 0)
                                j = math.max(math.min(roomB, Fit(b, afterA)), 0)
                            end
                            local extra = BestAdd(afterA - j * b.points, recipe)
                            local total = i * a.gain + j * b.gain - gain + (extra and extra.gain or 0)
                            if total > bestValue then
                                bestValue = total
                                bestMove = { recipe = recipe, a = a, i = i, b = b, j = j, add = extra }
                            end
                        end
                    end
                end
            end
        end
        if not bestMove then break end
        if bestMove.recipe then
            for _, o in ipairs(byRecipe[bestMove.recipe]) do
                if (counts[o] or 0) > 0 then Crafts(o, -counts[o]) end
            end
            if bestMove.i > 0 then Crafts(bestMove.a, bestMove.i) end
            if bestMove.j > 0 then Crafts(bestMove.b, bestMove.j) end
        end
        if bestMove.add then Crafts(bestMove.add, 1) end
    end

    local plan, totalGain = {}, 0
    for o, n in pairs(counts) do
        if n > 0 then
            table.insert(plan, {
                recipe = o.recipe, row = o.row, tierCount = o.tierCount,
                crafts = n, points = n * o.points, gain = n * o.gain,
                profit = o.row.profit * o.row.outputPerCraft * n,
            })
            totalGain = totalGain + n * o.gain
        end
    end
    table.sort(plan, function(a, b) return a.gain > b.gain end)
    local capped = {}
    for _, s in pairs(skipped) do table.insert(capped, s) end
    table.sort(capped, function(a, b) return a.row.concentrationValue > b.row.concentrationValue end)
    return plan, budget - left, totalGain, capped
end

-- Theme color for a quality tier: the top one gold, the lowest silver,
-- anything between bronze (gear has 5)
function addon:TierColor(tier, tierCount)
    if not tier then return nil end
    if tier >= (tierCount or 2) then return "tierTop" end
    if tier <= 1 then return "tierLow" end
    return "tierMid"
end

-- Inline quality icon for a tier, e.g. the silver/gold icon; size in
-- pixels (14 by default)
function addon:TierIconText(tier, tierCount, size)
    size = size or 14
    if tierCount == 2 then
        return string.format("|A:Professions-ChatIcon-Quality-12-Tier%d:%d:%d|a", tier, size, size)
    end
    return string.format("|A:Professions-ChatIcon-Quality-Tier%d:%d:%d|a", tier, size, size)
end

function addon:InitializeQuality()
end

_G.Goldsmith = addon
