local addon = _G.Goldsmith or {}

-- Buying gear to disenchant (Forever): what the last scan saw for less than
-- it's worth disenchanted, in the AH panel's Buy to vendor list (Scan.lua),
-- and what each buy was for once it's in your bags.

local RISKY_SHARE = 0.1
local function Money(copper) return addon:FormatMoney(copper) end
local function FirstName(key) return key:match("^([^%s-]+)") or key end

-- The most one item to disenchant or flip may cost: a share of this
-- character's gold (user, 2026-12-29, after a 57g helm with 65g: "is there
-- a safeguard"). Not for vendor rows: a vendor always pays.
function addon:MostForOne()
    local share = addon:Setting("buyShare") or 0
    return share > 0 and GetMoney() * share / 100 or math.huge
end

-- Second return: how many were left out for that alone.
-- Rows for the list. listings = { [itemID] = { { unitPrice, count, key },
-- ... } }, bidOnly = { [itemID] = unitPrice } with no buyout. Rows look like
-- Buy to vendor's, with exit = "disenchant" and sell = the disenchant value.
-- Two limits (Settings), as a disenchant is a click, a bag slot and more to
-- post: the return on the price, and what each makes. Gear whose result
-- isn't proven yet is left out: fine for a hover, not to spend gold on.
function addon:DisenchantFlips(listings, bidOnly)
    if not addon.isForever or addon:Setting("flipDisenchant") == false then return {} end
    local who = addon:Disenchanter()
    if not who then return {} end
    -- Values on the enchanter only: so is this
    if who ~= addon:CharKey() and addon:Setting("disenchantEverywhere") == false then return {} end
    local back, each = addon:Setting("disenchantReturn") or 0, addon:Setting("disenchantEach") or 0
    local out, materials, dear, most = {}, {}, 0, addon:MostForOne()
    for itemID, rows in pairs(listings) do
        addon:Yield()
        local d = addon:DisenchantValue(itemID, nil, materials)
        if d and d.value > 0 and not d.unpriced and not d.unproven then
            -- limit: the most one may cost, also when buying down the row
            local limit = math.min(d.value / (1 + back / 100), d.value - each)
            local bid, e, over = bidOnly and bidOnly[itemID], nil, false
            for _, r in ipairs(rows) do
                local fits = r[1] < d.value and r[1] <= limit and not (bid and math.floor(r[1] + 0.5) == math.floor(bid + 0.5))
                if fits and r[1] > most then
                    over = true
                elseif fits then
                    e = e or { itemID = itemID, sell = d.value, exit = "disenchant", detail = d, limit = math.min(limit, most),
                        count = 0, cost = 0, gain = 0, low = r[1], key = r[3], variants = {}, lots = {} }
                    table.insert(e.lots, { r[1], r[2] })
                    e.count = e.count + r[2]
                    e.cost = e.cost + r[1] * r[2]
                    e.gain = e.gain + (d.value - r[1]) * r[2]
                    if r[1] < e.low then e.low, e.key = r[1], r[3] end
                    if r[3] then table.insert(e.variants, { r[3], r[1] }) end
                end
            end
            if e then
                e.cost, e.gain = math.floor(e.cost + 0.5), math.floor(e.gain + 0.5)
                if #e.variants == 0 then e.variants = nil end
                table.insert(out, e)
            elseif over then
                dear = dear + 1
            end
        end
    end
    return out, dear
end

-- "1-2" style amounts are averages here: 0.8 Dream Dust
local function Amount(n) return (string.format("%.2f", n):gsub("%.?0+$", "")) end

-- A row's hover: the totals; Ctrl adds what comes out and how far luck goes
function addon:AddDisenchantFlipLines(tooltip, e, atLeast)
    local d = e.detail
    tooltip:AddLine(string.format("%s%d on the AH under disenchant value", e.counted and "About " or atLeast and "At least " or "", e.count), 1, 0.82, 0)
    tooltip:AddDoubleLine("Cheapest", Money(e.low) .. " each", 0.8, 0.8, 0.8, 1, 1, 1)
    tooltip:AddDoubleLine("Disenchants for", "~" .. Money(d.value) .. " each", 0.8, 0.8, 0.8, 1, 1, 1)
    tooltip:AddDoubleLine("Buy them all", Money(e.cost), 0.8, 0.8, 0.8, 1, 1, 1)
    -- And each: whether it's worth the clicks (user, 2026-12-29)
    tooltip:AddDoubleLine("You make about", string.format("%s (%d%%)%s", Money(e.gain), e.cost > 0 and math.floor(e.gain / e.cost * 100 + 0.5) or 0,
        e.count > 1 and string.format(", %s each", Money(math.floor(e.gain / e.count + 0.5))) or ""),
        0.8, 0.8, 0.8, 0.2, 1, 0.2)
    -- How often it goes wrong (user, 2026-12-29: "any info on the risk when we
    -- are buying"). Orange from about 22%: only worth it in numbers.
    local function Loses(label, chance)
        if not chance then return end
        local risky = chance > 1 / 4.5
        tooltip:AddDoubleLine(label, addon:LossChanceText(chance), 0.8, 0.8, 0.8, 1, risky and 0.6 or 1, risky and 0.2 or 1)
    end
    -- One line to decide on, the rest under Ctrl (user, 2026-12-29: "here is
    -- the only data you need to make the decision. but here is more if you
    -- want to dive deeper"). Bought over days, luck evens out over all of
    -- it, so with a pile: does this help?
    local one = addon:DisenchantLossChance(e.itemID, e.low)
    local all = e.count > 1 and addon:LossChance(e.gain, (d.swing or 0) * math.sqrt(e.count)) or one
    local pile, before, after, items = addon:DisenchantRiskWith(e.itemID, e.gain, d.swing or 0, e.count, e.cost)
    if pile then
        local was, is = string.format("%d%%", before * 100 + 0.5), string.format("%d%%", after * 100 + 0.5)
        local c = was == is and { 1, 1, 1 } or after < before and { 0.2, 1, 0.2 } or { 1, 0.6, 0.2 }
        tooltip:AddDoubleLine(string.format("Risk of a loss, with your %d", pile), was .. " to " .. is, 0.8, 0.8, 0.8, c[1], c[2], c[3])
    elseif all then
        local risky = all > 1 / 4.5
        tooltip:AddDoubleLine("Risk of a loss", string.format("%d%%", all * 100 + 0.5), 0.8, 0.8, 0.8, 1, risky and 0.6 or 1, risky and 0.2 or 1)
    end
    -- One bad roll that would hurt: a tenth of this character's gold (user,
    -- 2026-12-29, a 57g helm: "that's risky")
    local loss = e.low - (d.worst or 0)
    if loss > 0 and loss >= GetMoney() * RISKY_SHARE then
        tooltip:AddDoubleLine("Worst roll", string.format("-%s each", Money(math.floor(loss + 0.5))), 0.8, 0.8, 0.8, 1, 0.4, 0.4)
    end
    local who = addon:Disenchanter()
    if who and who ~= addon:CharKey() then
        tooltip:AddDoubleLine("Mail to", addon:ClassColoredChar(who, FirstName(who)), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    if not addon:TooltipExtra() then return end
    Loses(e.count > 1 and "One loses money" or "Loses money", one)
    if e.count > 1 then Loses(string.format("All %d together", e.count), all) end
    -- Which ones (user, 2026-12-29: "it says your 3 bought ... i didn't buy
    -- anything": two bought and one crafted days ago, in another's bank)
    if pile then
        tooltip:AddLine(string.format("Your %d to disenchant", pile), 0.8, 0.8, 0.8)
        local shown, left = 0, 0
        for _, it in ipairs(items) do
            if it.costed > 0 and shown < 8 then
                shown = shown + 1
                tooltip:AddDoubleLine("    " .. (C_Item.GetItemNameByID(it.itemID) or ("item " .. it.itemID)) .. (it.costed > 1 and " x" .. it.costed or ""),
                    it.places and table.concat(it.places, ", ") or "here", 0.6, 0.6, 0.6, 0.8, 0.8, 0.8)
            elseif it.costed > 0 then
                left = left + it.costed
            end
        end
        if left > 0 then tooltip:AddLine(string.format("    and %d more", left), 0.6, 0.6, 0.6) end
    end
    tooltip:AddLine("Each gives, on average", 0.8, 0.8, 0.8)
    for _, y in ipairs(d.yield) do
        tooltip:AddDoubleLine(string.format("    %s %s%s", Amount(y.count), C_Item.GetItemNameByID(y.itemID) or ("item " .. y.itemID),
            y.slow and " (sells slowly)" or ""), Money(y.value), 0.6, 0.6, 0.6, 0.8, 0.8, 0.8)
    end
    if (d.swing or 0) >= 1 then
        -- All of them together: luck evens out, so it grows slower
        tooltip:AddDoubleLine("One swings", "±" .. Money(d.swing), 0.8, 0.8, 0.8, 1, 1, 1)
        if e.count > 1 then
            tooltip:AddDoubleLine(string.format("All %d swing", e.count), "±" .. Money(d.swing * math.sqrt(e.count)), 0.8, 0.8, 0.8, 1, 1, 1)
        end
    end
    tooltip:AddLine(addon:Setting("salvager") and "After the AH cut, at an Arcane Salvager." or "After the AH cut.", 0.6, 0.6, 0.6)
end

-- What a buy was for (user, 2026-11-25: "how do you know if you are buying
-- it to DE or vendor? Like when the item is in your bag?"). Noted when its
-- row is clicked; it counts once a purchase was recorded soon after, until
-- none of your characters hold it (an AH buy waits in the mail first).
-- (GoldsmithDB.boughtFor is Buy next's, for your other characters.)
-- GoldsmithDB.dealBuys = { [itemID] = { exit = "disenchant", "vendor"
-- or "ah" (NeutralFlips.lua), time, bought, seen (held since) } }
local BOUGHT_WINDOW = 15 * 60
local BOUGHT_KEPT = 30 * 86400

function addon:NoteBuyFor(e)
    if not addon.isForever then return end
    GoldsmithDB.dealBuys = GoldsmithDB.dealBuys or {}
    local exit, old = e.exit or "vendor", GoldsmithDB.dealBuys[e.itemID]
    -- One already bought for the same stays bought
    if old and old.exit == exit then old.time = time() return end
    GoldsmithDB.dealBuys[e.itemID] = { exit = exit, time = time() }
end

-- "disenchant", "vendor", "ah" or nil
function addon:BoughtFor(itemID)
    local all = GoldsmithDB and GoldsmithDB.dealBuys
    local b = all and itemID and all[itemID]
    if not b then return nil end
    if not b.bought and addon.ledger then
        for _, p in ipairs(addon.ledger:index().purchasesByID[itemID] or {}) do
            local t = p.timestamp or 0
            if t >= b.time - 5 and t <= b.time + BOUGHT_WINDOW then b.bought = true break end
        end
    end
    local held = addon:HeldAnywhere(itemID) or 0
    if held > 0 and b.bought then b.seen = true end
    local age = time() - b.time
    if (b.seen and held <= 0) or (not b.bought and age > BOUGHT_WINDOW) or age > BOUGHT_KEPT then
        all[itemID] = nil
        return nil
    end
    return b.bought and b.exit or nil
end

_G.Goldsmith = addon
