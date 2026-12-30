local addon = _G.Goldsmith or {}

-- Crafts worth more disenchanted than sold (Forever; user, 2026-12-01:
-- rapiers crafted for skill-ups and mailed to Mordraxia; "the craft queue
-- says the AH price is negative. It doesn't consider that I have someone
-- that can DE"). Plans, the queue and the Crafts tab price them that way.

local AH_CUT = 0.05
local function Money(copper) return addon:FormatMoney(copper) end
local function Bound(itemID)
    local facts = GoldsmithDB.itemFacts and GoldsmithDB.itemFacts[itemID]
    local bind = facts and facts.bind
    if bind == nil then bind = select(14, C_Item.GetItemInfo(itemID)) end
    return bind == 1
end

-- Whose name, in their class color; "you" for the character you're on
local function Who(key)
    if not key or key == addon:CharKey() then return "you" end
    return addon:ClassColoredChar(key, key:match("^([^%s-]+)") or key)
end

-- Who can disenchant it: it has to reach them, so not Bind on Pickup unless
-- it's this character
local function DisenchanterFor(itemID)
    if not (addon.isForever and itemID and GoldsmithDB) then return nil end
    -- Crafts to disenchant off (user, 2026-12-30): crafts go by the AH, as
    -- when nobody disenchants
    if addon:Setting("craftDisenchant") == false then return nil end
    if not addon:ItemDisenchantOdds(itemID) then return nil end
    local who = addon:Disenchanter()
    if not who then return nil end
    if who ~= addon:CharKey() and (Bound(itemID) or addon:Setting("disenchantEverywhere") == false) then return nil end
    return who
end

-- When disenchanting it, or a vendor, beats the AH (BestWayOut's rule: what
-- it really sells for, by a quarter for the deposit and the wait):
-- { kind = "disenchant"/"vendor", each (copper for one), who } or nil
function addon:CraftExit(itemID)
    local who = DisenchanterFor(itemID)
    if not who then return nil end
    local out = addon:BestWayOut(itemID, Bound(itemID))
    -- A material with no price yet, or a result not proven: not to plan on
    if not (out.de and not out.detail.unpriced and not out.detail.unproven) then return nil end
    if out.best ~= "disenchant" and out.best ~= "vendor" then return nil end
    return { kind = out.best, each = out.value, who = out.best == "disenchant" and who or nil }
end

-- Every way out of a craft for its hover, best marked: { { label, each,
-- best, average, plus (a material has no price) } }; empty when nobody
-- disenchants it
function addon:CraftWays(itemID, info)
    local ways, who = {}, DisenchanterFor(itemID)
    if not who then return ways end
    local best = info.exit and info.exit.kind or (info.price and "ah")
    if info.price then
        table.insert(ways, { label = "Sell on the AH", each = info.price * (1 - AH_CUT), best = best == "ah" })
    end
    local d = addon:DisenchantValue(itemID)
    if d and d.value > 0 then
        table.insert(ways, { label = "Disenchant it (" .. Who(who) .. ")", each = d.value, best = best == "disenchant",
            average = true, plus = d.unpriced })
    end
    local vendor = select(11, C_Item.GetItemInfo(itemID))
    if vendor and vendor > 0 then table.insert(ways, { label = "Sell to a vendor", each = vendor, best = best == "vendor" }) end
    return ways
end

-- "2g 02s each, disenchanted by Mordraxia · AH 1g 71s"
function addon:CraftExitText(exit, price)
    return string.format("%s each, %s%s", Money(exit.each),
        exit.kind == "vendor" and "to a vendor" or "disenchanted by " .. Who(exit.who),
        price and " · AH " .. Money(price * (1 - AH_CUT)) or "")
end

-- The same as hover lines, one each
function addon:AddCraftExitLines(tooltip, exit, price)
    tooltip:AddDoubleLine("    " .. (exit.kind == "vendor" and "To a vendor" or "Disenchanted by " .. Who(exit.who)),
        Money(exit.each) .. " each", 0.7, 0.7, 0.7, 0.9, 0.9, 0.9)
    if price then
        tooltip:AddDoubleLine("    AH after the cut", Money(price * (1 - AH_CUT)) .. " each", 0.7, 0.7, 0.7, 0.9, 0.9, 0.9)
    end
end

local BuildPlan = addon.BuildPlan
function addon:BuildPlan(recipe, quantity, useOnHand, tier, pool)
    local plan = BuildPlan(self, recipe, quantity, useOnHand, tier, pool)
    local exit = plan and plan.cost and plan.expectedOutput and recipe
        and addon:CraftExit((tier and tier.itemID) or recipe.outputItemID)
    if exit then
        plan.exit = exit
        plan.revenue = exit.each * plan.expectedOutput
        plan.profit = plan.revenue - plan.cost
        plan.margin = plan.cost > 0 and (plan.profit / plan.cost * 100) or nil
    end
    return plan
end

local GetRecipeProfit = addon.GetRecipeProfit
function addon:GetRecipeProfit(recipe, itemID)
    local info = GetRecipeProfit(self, recipe, itemID)
    local exit = info and info.cost and recipe and addon:CraftExit(itemID or recipe.outputItemID)
    if exit then
        info.exit = exit
        info.profit = exit.each - info.cost
        info.margin = info.cost > 0 and (info.profit / info.cost * 100) or nil
    end
    return info
end

_G.Goldsmith = addon
