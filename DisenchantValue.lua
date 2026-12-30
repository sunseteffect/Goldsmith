local addon = _G.Goldsmith or {}

-- What gear is worth disenchanted (Forever), and what to do with it:
-- disenchant it, sell it on the AH or sell it to a vendor.
--
-- Value: what the dust, essences and shards sell for (TSM's region average
-- sale price when there is one and it's lower: Illusion Dust sold at 0.26g
-- while listed at 0.42g), after the AH cut, times how often each comes
-- (DisenchantData.lua). A material that rarely sells counts at half.

local AH_CUT = 0.05
local SLOW_RATE = 0.30 -- sale rate under this rarely sells (Nexus Crystal 16%)
-- The AH counts only when the item sells at all (most greens expire), and
-- wins only by this much, for the deposit and the wait
local AH_MIN_RATE = 0.15
local AH_MARGIN = 1.25

-- Arcane Salvager (a camp object): at one, each disenchant gives an extra
-- dust or essence half the time, never an extra shard or crystal. Counted
-- once you've used one (its buff seen), or by the setting: you buy at the
-- AH, away from it (user, 2026-12-27).
local SALVAGER_BUFF = 1283701
local SALVAGER_EXTRA = 0.5
local NO_EXTRA = { [10978] = true, [11084] = true, [11138] = true, [11139] = true, [11177] = true,
    [11178] = true, [14343] = true, [14344] = true, [20725] = true }

local function Money(copper) return addon:FormatMoney(copper) end

function addon:AtSalvager()
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return false end
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, SALVAGER_BUFF)
    return ok and type(aura) == "table"
end

-- Who disenchants: you, else a character on your side with the most
-- Enchanting (Forever: any skill does any item, and factions can't mail
-- each other). Their key, or nil.
function addon:Disenchanter()
    local best, who
    for key, c in pairs(GoldsmithDB.characters or {}) do
        local p = c.professions and c.professions.Enchanting
        if p and addon:SameSide(key) then
            if key == addon:CharKey() then return key end
            if (p.skill or 0) > (best or -1) then best, who = p.skill or 0, key end
        end
    end
    return who
end

-- One material after the cut, and whether it rarely sells. nil: no price.
function addon:DisenchantMaterialValue(matID)
    local region = addon:GetRegionPrices(matID)
    local market = addon:GetMarketPrice(matID)
    local price = region and region.sold
    if price and market then price = math.min(price, market) end
    price = price or market
    if not price then return nil end
    local rate = addon:GetSaleRate(matID)
    local slow = rate ~= nil and rate < SLOW_RATE and not addon:SellsForYou(matID)
    return price * (1 - AH_CUT) * (slow and 0.5 or 1), slow
end

-- { value, swing (copper), yield = { { itemID, count, chance, value, slow } }
-- most first, unpriced, unproven, worst (what the least it can give is
-- worth) } or nil when it can't be disenchanted.
-- swing: how far one disenchant lands from the average (standard
-- deviation). It gives one of the materials, a count even across its range.
-- salvager: count one or not (default: the setting). materials: a table that
-- keeps their prices, for working out many items at once.
function addon:DisenchantValue(itemID, salvager, materials)
    if not (addon.isForever and itemID and GoldsmithDB) then return nil end
    if salvager == nil then salvager = addon:Setting("salvager") == true end
    local odds, _, _, unproven = addon:ItemDisenchantOdds(itemID)
    if not odds then return nil end
    local total, squares = 0, 0
    local out = { yield = {}, unproven = unproven }
    for _, o in ipairs(odds) do
        local id, chance, least, most = o[1], o[2], o[3], o[4]
        local extra = salvager and not NO_EXTRA[id] and SALVAGER_EXTRA or 0
        local mean, n = (least + most) / 2 + extra, most - least + 1
        local known = materials and materials[id]
        if not known then
            known = { addon:DisenchantMaterialValue(id) }
            if materials then materials[id] = known end
        end
        local each, slow = known[1], known[2]
        if not each then out.unpriced = true end
        each = each or 0
        total = total + chance * mean * each
        out.worst = math.min(out.worst or math.huge, least * each)
        squares = squares + chance * each * each * ((n * n - 1) / 12 + extra * (1 - extra) + mean * mean)
        table.insert(out.yield, { itemID = id, count = chance * mean, chance = chance, value = chance * mean * each, slow = slow })
    end
    table.sort(out.yield, function(a, b) return a.count > b.count end)
    out.value, out.swing = total, math.sqrt(math.max(squares - total * total, 0))
    return out
end

-- How often many rolls together lose money (0-1): their profit against how far
-- luck swings it. They add up to a bell curve near enough.
function addon:LossChance(profit, swing)
    if swing <= 0 then return profit < 0 and 1 or 0 end
    local x = math.abs(profit / swing) / math.sqrt(2)
    local t = 1 / (1 + 0.47047 * x)
    local tail = 0.5 * t * (0.3480242 + t * (-0.0958798 + t * 0.7478556)) * math.exp(-x * x)
    return profit >= 0 and tail or 1 - tail
end

-- Every result of one disenchant: { { copper, chance } }. nil without prices.
local function Rolls(itemID, salvager)
    local odds = addon:ItemDisenchantOdds(itemID)
    if not odds then return nil end
    local rolls = {}
    for _, o in ipairs(odds) do
        local each = addon:DisenchantMaterialValue(o[1])
        if not each then return nil end
        local extra = salvager and not NO_EXTRA[o[1]] and SALVAGER_EXTRA or 0
        local share = o[2] / (o[4] - o[3] + 1)
        for n = o[3], o[4] do
            table.insert(rolls, { n * each, share * (1 - extra) })
            if extra > 0 then table.insert(rolls, { (n + 1) * each, share * extra }) end
        end
    end
    return rolls
end

-- One disenchant at this price, counted out: every material, amount and
-- Salvager's extra it can give. nil without prices.
function addon:DisenchantLossChance(itemID, price)
    local rolls, chance = Rolls(itemID, addon:Setting("salvager") == true), 0
    if not rolls then return nil end
    for _, r in ipairs(rolls) do
        if r[1] < price then chance = chance + r[2] end
    end
    return chance
end

-- A few together, every roll counted out: the bell curve gave pants that cost
-- 76s a loss of 1g 23s (user, 2026-12-29: "does the luck calc look ok?").
-- units: itemIDs, one each. Returns what they make two times in three (from,
-- to) after cost, how often it's a loss, and how often it's under `from` and
-- over `to`; nil without prices.
local SPREAD_STEPS = 600
function addon:DisenchantSpread(units, salvager, cost)
    local all, most, known = {}, 0, {}
    for i, id in ipairs(units) do
        known[id] = known[id] or Rolls(id, salvager)
        if not known[id] or #known[id] == 0 then return nil end
        all[i] = known[id]
        local top = 0
        for _, r in ipairs(all[i]) do top = math.max(top, r[1]) end
        most = most + top
    end
    local step = math.max(1, most / SPREAD_STEPS)
    local sums = { [0] = 1 }
    for _, rolls in ipairs(all) do
        local nextSums = {}
        for at, share in pairs(sums) do
            for _, r in ipairs(rolls) do
                local to = at + math.floor(r[1] / step + 0.5)
                nextSums[to] = (nextSums[to] or 0) + share * r[2]
            end
        end
        sums = nextSums
    end
    local order, total = {}, 0
    for at, share in pairs(sums) do
        table.insert(order, at)
        total = total + share
    end
    table.sort(order)
    local from, to, loses, seen = nil, nil, 0, 0
    local under, over
    for _, at in ipairs(order) do
        local value = at * step - cost
        local before = seen
        seen = seen + sums[at] / total
        if value < 0 then loses = loses + sums[at] / total end
        if not from and seen >= 0.16 then from, under = value, before end
        if not to and seen >= 0.84 then to, over = value, math.max(0, 1 - seen) end
    end
    return from, to or from, loses, under or 0, over or 0
end

-- "14%", for either (user, 2026-12-29: "i don't think in 1 in 7 ... like a
-- percent?")
function addon:LossChanceText(chance)
    if chance < 0.005 then return "under 1%" end
    if chance > 0.995 then return "over 99%" end
    return string.format("%d%%", math.floor(chance * 100 + 0.5))
end

-- Disenchant it, the AH or a vendor: what one is best for. A vendor wins a
-- tie: it's certain. bound: soulbound, so no AH. canDisenchant: false leaves
-- it out. { best = "disenchant"/"ah"/"vendor"/nil, value, de, ah, ahAny (even
-- when it rarely sells), vendor, detail }
function addon:BestWayOut(itemID, bound, canDisenchant)
    local d = canDisenchant ~= false and addon:DisenchantValue(itemID) or nil
    local out = { value = 0, detail = d, de = d and d.value > 0 and d.value or nil }
    local vendor = addon:SeenItem(itemID)
    out.vendor = vendor and vendor > 0 and vendor or nil
    if not bound then
        local region, now = addon:GetRegionPrices(itemID), addon:GetAHPrice(itemID)
        local price = region and region.sold
        if price and now then price = math.min(price, now) end
        out.ahAny = price and price * (1 - AH_CUT)
        local rate = addon:GetSaleRate(itemID)
        if rate and rate >= AH_MIN_RATE or out.ahAny and addon:SellsForYou(itemID) then out.ah = out.ahAny end
    end
    if out.de then out.best, out.value = "disenchant", out.de end
    if out.vendor and out.vendor >= out.value then out.best, out.value = "vendor", out.vendor end
    if out.ah and out.ah >= out.value * AH_MARGIN then out.best, out.value = "ah", out.ah end
    return out
end

-- The item hover: one green line, what to do with it (user, 2026-12-25);
-- Ctrl adds the other ways out, to check it. The AH first, then the vendor,
-- then disenchanting with its swing (user, 2026-12-26).
local GREEN = { 0.37, 0.81, 0.48 }
function addon:AddWayOutTooltipLines(tooltip, data, short)
    if not addon.isForever or tooltip ~= GameTooltip then return end
    local itemID = data.id
    local boughtFor = addon:BoughtFor(itemID)
    -- A material bought to resell: only that, no other ways out
    if boughtFor == "ah" and not addon:IsGear(itemID) then short = true end
    if not boughtFor and not addon:IsGear(itemID) and not addon:ItemDisenchantOdds(itemID) then return end
    local bound = false
    for _, line in ipairs(data.lines or {}) do
        if line.leftText == ITEM_SOULBOUND then bound = true break end
    end
    local me, who = addon:CharKey(), addon:Disenchanter()
    -- Nothing about disenchanting without someone who can: no enchanter, one
    -- it can't be mailed to, or values only wanted on the enchanter
    local can = who ~= nil and (who == me or (not bound and addon:Setting("disenchantEverywhere") ~= false))
    local out = addon:BestWayOut(itemID, bound, can)
    -- Bought from the AH panel's list: for that, whatever's best now
    local worth = boughtFor and ({ disenchant = out.de, vendor = out.vendor, ah = out.ahAny })[boughtFor]
    if worth then
        out.best, out.value = boughtFor, worth
    else
        boughtFor = nil
    end
    -- Soulbound, for a vendor only: the game shows that price already
    if not out.best or (bound and not out.de) then return end
    local about = "~" .. Money(out.de or 0) .. (out.detail and out.detail.unpriced and "+" or "")
    local label, amount = "sell to a vendor", Money(out.value)
    if out.best == "ah" then
        label, amount = "sell on the AH", "~" .. amount
    elseif out.best == "disenchant" then
        label, amount = "disenchant it", about
        -- Someone else's: whose, in their class color (user, 2026-12-27)
        if who ~= me then
            label = string.format("%s (%s)", label, addon:ClassColoredChar(who, who:match("^([^%s-]+)") or who))
        end
    end
    if boughtFor then label = "bought: " .. label end
    addon:TooltipLine(tooltip, label, amount, GREEN[1], GREEN[2], GREEN[3], 1, 0.82, 0)
    if short then return end
    local more = {}
    if out.best ~= "ah" and out.ahAny then table.insert(more, "AH ~" .. Money(out.ahAny)) end
    if out.best ~= "vendor" and out.vendor then table.insert(more, "vendor " .. Money(out.vendor)) end
    if out.best ~= "disenchant" and out.de then table.insert(more, "disenchant " .. about) end
    local swing = out.de and out.detail.swing or 0
    if swing >= 1 then
        -- To the silver: it's a rough figure
        if swing >= 100 then swing = math.floor(swing / 100 + 0.5) * 100 end
        table.insert(more, "one disenchant swings ±" .. Money(swing))
    end
    if #more == 0 or not addon:TooltipExtra() then return end
    for _, text in ipairs(more) do tooltip:AddLine(addon:TooltipSubIndent(tooltip) .. text, 0.6, 0.6, 0.6) end
end

-- The first Salvager you use turns counting it on, unless you've chosen
local frame = CreateFrame("Frame")
frame:RegisterUnitEvent("UNIT_AURA", "player")
frame:SetScript("OnEvent", function()
    if not (addon.isForever and GoldsmithDB) then return end
    if GoldsmithDB.settings and GoldsmithDB.settings.salvager ~= nil then return end
    if not addon:AtSalvager() then return end
    addon:SetSetting("salvager", true)
    print("|cFF00FF00[Goldsmith]|r Arcane Salvager seen: disenchant values now count one (Settings > Suggestions).")
end)

_G.Goldsmith = addon
