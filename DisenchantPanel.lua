local addon = _G.Goldsmith or {}
local UI = addon.UI

-- What you hold that's worth disenchanting (Forever), and a small panel
-- with one button that goes through your bags (from the lab; user,
-- 2026-11-26). Left-click disenchants the next item: a secure spell button
-- aimed at its bag slot. Right-click: a menu to keep it for yourself.
--
-- Opens by itself when you place an Arcane Salvager, from Overview's Do
-- this next, or with /gsm de. Hidden in combat: a secure button can't
-- change there. Your bags may be another addon's, so it's its own panel.
--
-- GoldsmithDB.disenchant.held[charKey] = { bags, bank, mail = { [itemID] =
-- n }, bankTime, mailTime, sent = { [itemID] = { n, time } } }: the bank and
-- mailbox read only while they're open, so theirs is as last seen. bank and
-- mail hold every green and blue that disenchants; what's worth it is
-- worked out when counted, at that day's prices.

local DISENCHANT_SPELL = 13262
local LIST_LINES = 6
local COST_DAYS = 60 -- as the log counts what you paid (Disenchant.lua)
local panel, button
local lastClick -- { time, itemID }
local RefreshPanel

local function Money(copper) return addon:FormatMoney(math.floor((copper or 0) + 0.5)) end
local function Signed(copper) return addon:FormatSignedMoney(math.floor((copper or 0) + 0.5)) end
local function Items(n) return n .. (n == 1 and " item" or " items") end
local function Name(itemID) return C_Item.GetItemNameByID(itemID) or ("item " .. itemID) end
-- A bag item's, with its "of the Owl". Just after a reload its link has an
-- empty name until the game loads the item (user's screen, 2026-12-29: a
-- panel of prices without names). nil then, and the game is asked for it.
local function BagName(item)
    local name = item.link and item.link:match("%[(.+)%]") or addon:KnownItemName(item.itemID)
    if name and name ~= "" and name ~= "item " .. item.itemID then return name end
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(item.itemID) end
end

local function KnowsDisenchant()
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, known = pcall(C_SpellBook.IsSpellKnown, DISENCHANT_SPELL)
        if ok and known then return true end
    end
    return IsPlayerSpell and IsPlayerSpell(DISENCHANT_SPELL) or false
end

---------------------------------------------------------------------------
-- What you hold
---------------------------------------------------------------------------

-- Greens and blues only: epics are often worn
local function Disenchants(itemID, quality)
    if not itemID then return false end
    -- As last seen when the game hasn't loaded it: mailed items were left
    -- out, 21 counted of 45 (user's screen, 2026-12-29)
    quality = quality or select(2, addon:SeenItem(itemID))
    return quality ~= nil and quality >= 2 and quality <= 3 and addon:ItemDisenchantOdds(itemID) ~= nil
end

-- What one is worth disenchanted when that's what to do with it, else nil:
-- not kept, nor bought to sell to a vendor or on the AH; bought to disenchant always is
local function Worth(itemID, quality, bound)
    if not Disenchants(itemID, quality) or addon:IsKept(itemID) then return nil end
    local boughtFor = addon:BoughtFor(itemID)
    if boughtFor == "vendor" or boughtFor == "ah" then return nil end
    local out = addon:BestWayOut(itemID, bound)
    return (out.best == "disenchant" or boughtFor == "disenchant") and out.de or nil
end

-- { { bag, slot, itemID, link, icon, value } } best first, and their total
-- On one who can't disenchant, not soulbound ones: they can't be mailed
function addon:BagDisenchants()
    local list, total, can = {}, 0, KnowsDisenchant()
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local value = info and not info.isLocked and (can or not info.isBound) and Worth(info.itemID, info.quality, info.isBound)
            if value then
                table.insert(list, { bag = bag, slot = slot, itemID = info.itemID, link = info.hyperlink, bound = info.isBound,
                    icon = info.iconFileID, value = value })
                total = total + value
            end
        end
    end
    table.sort(list, function(a, b) return a.value > b.value end)
    return list, total
end

local function Held(key)
    local db = addon:DisenchantDB()
    db.held = db.held or {}
    db.held[key] = db.held[key] or {}
    return db.held[key]
end

-- Bank bags by name, as Bank.lua finds them (Forever's numbers differ)
local function ReadBank()
    local found, slots, seen, bound = {}, 0, {}, {}
    local bags = { BANK_CONTAINER or -1 }
    for name, bag in pairs(Enum.BagIndex or {}) do
        if name:find("Bank") and not name:find("^Account") then table.insert(bags, bag) end
    end
    for _, bag in ipairs(bags) do
        for slot = 1, not seen[bag] and C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info then
                slots = slots + 1
                -- Soulbound ones never sell on the AH: worth it more often
                if Worth(info.itemID, info.quality, info.isBound) then
                    found[info.itemID] = (found[info.itemID] or 0) + (info.stackCount or 1)
                    if info.isBound then bound[info.itemID] = (bound[info.itemID] or 0) + 1 end
                end
            end
        end
        seen[bag] = true
    end
    return found, slots, bound
end

local function ReadInbox()
    local mail = {}
    for i = 1, (GetInboxNumItems and GetInboxNumItems() or 0) do
        for a = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
            local _, itemID, _, count, quality = GetInboxItem(i, a)
            if type(itemID) == "number" and Disenchants(itemID, quality) then
                mail[itemID] = (mail[itemID] or 0) + (count or 1)
            end
        end
    end
    return mail
end

-- { { itemID, quantity, name, gear = true } } by name, from { [itemID] = n }
local function GearList(counts)
    local list = {}
    for id, n in pairs(counts) do
        table.insert(list, { itemID = id, quantity = n, name = addon:KnownItemName(id), gear = true })
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

-- What to take out of this bank to disenchant, for the bank panel (Bank.lua),
-- read as it is now; soulbound ones only for who disenchants. Second return:
-- who does, when it's another character. (User, 2026-12-29: "can the bank
-- withdraw widget withdraw the items for me? then ... the mail widget help me
-- mail it to liliana?")
function addon:DisenchantInBank()
    local who = addon.isForever and addon:Disenchanter()
    if not who then return {} end
    local can = KnowsDisenchant()
    if not can and (who == addon:CharKey() or addon:Setting("disenchantEverywhere") == false) then return {} end
    local found, _, bound = ReadBank()
    if not can then
        for id, n in pairs(bound) do
            found[id] = found[id] - n
            if found[id] <= 0 then found[id] = nil end
        end
    end
    return GearList(found), not can and who or nil
end

-- What to mail from these bags to who disenchants, for the mailbox panel
-- (Shop.lua's MailJobs): their key and the items, or nil. Locked ones too:
-- they're in the mail being filled in.
function addon:DisenchantToMail()
    local who = addon.isForever and not KnowsDisenchant() and addon:Disenchanter()
    if not who or who == addon:CharKey() or addon:Setting("disenchantEverywhere") == false then return nil end
    local counts = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and not info.isBound and Worth(info.itemID, info.quality, false) then
                counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1)
            end
        end
    end
    if not next(counts) then return nil end
    return who, GearList(counts)
end

local bankOpen, mailOpen = false, false
local bankRead = false -- the bank's contents came in since it opened
local inboxRead = false -- the mailbox's contents came in since it opened
-- Between your own characters mail is there at once (user, 2026-12-29)
local MAIL_ON_THE_WAY, MAIL_KEPT = 5 * 60, 30 * 86400
local function Save()
    if not addon.isForever or not GoldsmithDB or not (bankOpen or mailOpen) then return end
    local rec = Held(addon:CharKey())
    if bankOpen then
        local bank, slots, bound = ReadBank()
        -- An open bank that read nothing at all isn't loaded yet: keep the
        -- last. Not once something was in it, or it had time to load: its last
        -- rifle taken out still counted as in there (user, 2026-12-29)
        if slots > 0 then bankRead = true end
        if bankRead or not rec.bankTime then rec.bank, rec.bankTime, rec.bankBound = bank, time(), bound end
    end
    local inbox = mailOpen and ReadInbox()
    -- Empty before its contents came in: keep the last
    if inbox and (inboxRead or next(inbox)) then
        local before = rec.mail or {}
        rec.mail, rec.mailTime = inbox, time()
        -- Sent since: as many as are new in the mail have arrived (one there
        -- from before cleared four on their way, 2026-12-29); longer
        -- than MAIL_ON_THE_WAY and not there, it never was
        for id, s in pairs(rec.sent or {}) do
            s.n = (s.n or 0) - math.max(0, (inbox[id] or 0) - (before[id] or 0))
            if s.n <= 0 or time() - (s.time or 0) > MAIL_ON_THE_WAY then rec.sent[id] = nil end
        end
    end
end
-- Bags and mail change in bursts: once a second at most
local savePending = false
local BANK_LOADS, bankVisit = 3, 0 -- seconds an opened bank has to load
local function SaveSoon()
    if savePending then return end
    savePending = true
    C_Timer.After(1, function()
        savePending = false
        Save()
        RefreshPanel() -- what was just read, not only once it closes
    end)
end

-- Mailed to another of your characters (Shop.lua), or won at the AH here
-- (Core.lua): it waits in that mailbox. items = { { itemID, count } }
function addon:DisenchantMailed(key, items)
    if not (addon.isForever and GoldsmithDB and key) then return end
    for _, it in ipairs(items or {}) do
        if Disenchants(it[1]) then
            local rec = Held(key)
            rec.sent = rec.sent or {}
            local s = rec.sent[it[1]] or { n = 0 }
            s.n, s.time = s.n + it[2], time()
            rec.sent[it[1]] = s
        end
    end
end

-- What's in these bags to disenchant, for your other characters' buy list
local bagsPending = false
local function SaveBagsSoon()
    if bagsPending then return end
    bagsPending = true
    C_Timer.After(2, function()
        bagsPending = false
        local bags = {}
        for _, item in ipairs((addon:BagDisenchants())) do
            if not item.bound then bags[item.itemID] = (bags[item.itemID] or 0) + 1 end -- can't be mailed
        end
        Held(addon:CharKey()).bags = bags
    end)
end

-- A character's bank and mail as last seen: { [itemID] = n } each
local function Stored(key)
    local rec = Held(key or addon:CharKey())
    local bank, mail = {}, {}
    local bound = not key and not KnowsDisenchant() and rec.bankBound or {}
    for id, n in pairs(rec.bank or {}) do
        n = n - (bound[id] or 0)
        if n > 0 and not addon:IsKept(id) then bank[id] = n end
    end
    local function Add(id, n)
        if (n or 0) > 0 and Worth(id, nil, false) then mail[id] = (mail[id] or 0) + n end
    end
    for id, n in pairs(rec.mail or {}) do Add(id, n) end
    for id, s in pairs(rec.sent or {}) do
        if time() - (s.time or 0) < MAIL_KEPT then Add(id, s.n) end
    end
    return bank, mail
end

local function Count(list)
    local n = 0
    for _, count in pairs(list) do n = n + count end
    return n
end

-- What your other characters on this side could mail to disenchant, as last
-- seen: { { key, bags, bank, mail } }, each { [itemID] = n }. Not soulbound.
local function Others()
    local out = {}
    for key, rec in pairs(addon:DisenchantDB().held or {}) do
        if key ~= addon:CharKey() and addon:SameSide(key) then
            local o = { key = key, bags = {}, bank = {} }
            for _, where in ipairs({ "bags", "bank" }) do
                for id, n in pairs(rec[where] or {}) do
                    if where == "bank" then n = n - (rec.bankBound and rec.bankBound[id] or 0) end
                    if n > 0 and Worth(id, nil, false) then o[where][id] = n end
                end
            end
            local _, mail = Stored(key)
            o.mail = mail
            if next(o.bags) or next(o.bank) or next(mail) then table.insert(out, o) end
        end
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

---------------------------------------------------------------------------
-- What it makes
---------------------------------------------------------------------------

-- An Arcane Salvager is an item used up when placed, so it's worth one only
-- when the pile gains well over what it costs (user, 2026-11-28)
local SALVAGER_ITEM, SALVAGER_RECIPE = 279985, 1263056
local VISION_DUST, NETHER = 11137, 11174 -- 2 and 1 make one
local SALVAGER_MARGIN = 1.5

-- Everything you hold to disenchant, bags, bank and mail:
-- { count, value, inBags, inBank, inMail, items = { { itemID, n, value, paid,
--   costed (how many you paid for), profit } } worst first, paid, costed,
--   costedValue, extra (what a Salvager adds), salvagerCost, salvagerHeld,
--   maker, worthSalvager }
-- Paid: your oldest buys and crafts of each not used up yet, the way the
-- log will count them (Disenchant.lua PaidFor).
-- bagItems: BagDisenchants' list, when it's at hand
-- everyone: what your other characters on this side hold too
function addon:DisenchantPile(bagItems, everyone)
    local db, counts = addon:DisenchantDB(), {}
    local p = { count = 0, value = 0, inBags = 0, inBank = 0, inMail = 0, items = {}, paid = 0, costed = 0,
        costedValue = 0, extra = 0, costedExtra = 0, squares = 0 }
    local places = {} -- { [itemID] = { "Kaelith's bank", ... } }
    local function Add(id, n, where, key)
        counts[id] = (counts[id] or 0) + n
        if key then
            places[id] = places[id] or {}
            table.insert(places[id], (key:match("^([^%s-]+)") or key) .. "'s " .. where:sub(3):lower())
        end
        p[where], p.count = p[where] + n, p.count + n
    end
    for _, item in ipairs(bagItems or (addon:BagDisenchants())) do Add(item.itemID, 1, "inBags") end
    local bank, mail = Stored()
    for id, n in pairs(bank) do Add(id, n, "inBank") end
    for id, n in pairs(mail) do Add(id, n, "inMail") end
    for _, o in ipairs(everyone and Others() or {}) do
        for id, n in pairs(o.bags) do Add(id, n, "inBags", o.key) end
        for id, n in pairs(o.bank) do Add(id, n, "inBank", o.key) end
        for id, n in pairs(o.mail) do Add(id, n, "inMail", o.key) end
    end
    local since, materials = time() - COST_DAYS * 86400, {}
    local purchases = p.count > 0 and addon.ledger:index().purchasesByID or {}
    for id, n in pairs(counts) do
        local d = addon:DisenchantValue(id, nil, materials)
        local with, without = addon:DisenchantValue(id, true, materials), addon:DisenchantValue(id, false, materials)
        local each = d and d.value or 0
        local e = { itemID = id, n = n, value = each * n, paid = 0, costed = 0, places = places[id] }
        local function Take(left, unit)
            local take = math.min(math.max(left, 0), n - e.costed)
            e.paid, e.costed = e.paid + take * unit, e.costed + take
        end
        for _, b in ipairs(purchases[id] or {}) do
            if (b.timestamp or 0) >= since and (b.quantity or 0) > 0 and addon:EntrySameSide(b) then
                Take(b.quantity - (db.used[b.id] or 0), b.totalCopper / b.quantity)
            end
        end
        for _, lot in ipairs(GoldsmithDB.craftLots and GoldsmithDB.craftLots[id] or {}) do
            if lot.unitCost and (lot.qty or 0) > 0 and (lot.time or 0) >= since and (not lot.char or addon:SameSide(lot.char)) then
                Take(lot.qty - (db.usedCrafts[(lot.char or "") .. ":" .. lot.time] or 0), lot.unitCost)
            end
        end
        if e.costed > 0 then
            e.profit = each * e.costed - e.paid
            e.squares = e.costed * (d and d.swing or 0) ^ 2
            p.squares = p.squares + e.squares
        end
        table.insert(p.items, e)
        p.value, p.paid, p.costed = p.value + e.value, p.paid + e.paid, p.costed + e.costed
        p.costedValue = p.costedValue + each * e.costed
        if with and without then
            p.extra = p.extra + (with.value - without.value) * n
            p.costedExtra = p.costedExtra + (with.value - without.value) * e.costed
        end
    end
    table.sort(p.items, function(a, b) return (a.profit or math.huge) < (b.profit or math.huge) end)

    local cost = addon:GetMarketPrice(SALVAGER_ITEM)
    local recipe = GoldsmithDB.recipes and GoldsmithDB.recipes[SALVAGER_RECIPE]
    for key in pairs(recipe and recipe.learners or {}) do
        if addon:SameSide(key) then p.maker = key break end
    end
    local dust, nether = addon:GetMarketPrice(VISION_DUST), addon:GetMarketPrice(NETHER)
    if p.maker and dust and nether then cost = math.min(cost or math.huge, 2 * dust + nether) end
    p.salvagerCost, p.salvagerHeld = cost, addon:HeldAnywhere(SALVAGER_ITEM) or 0
    p.worthSalvager = cost ~= nil and p.extra >= cost * SALVAGER_MARGIN
    return p
end

-- Disenchanting it all, against what you paid; a Salvager's cost too when
-- values count one. Not at one: it's placed and paid for, and the last 14
-- greens read -77s, worth finishing at +73s (user, 2026-12-29). Looted ones
-- apart: they cost nothing.
local function PileProfit(p)
    local salvager = addon:Setting("salvager") and not addon:AtSalvager() and p.count > 0 and p.salvagerCost or 0
    -- Too few for one: what they make without it. A whole one off seven
    -- greens read -85s (user's screen, 2026-12-29)
    local without = salvager > 0 and p.extra < salvager
    if without then salvager = p.costedExtra end
    return p.costedValue - p.paid - salvager, salvager, without
end

-- How far luck goes for all of it, and the chance it loses money (user,
-- 2026-12-29: 55 greens lost 13g where the panel only said +10g 73s; the
-- odds were right and it was about 1 in 5 all along). Only what you paid
-- for. Returns what it makes two times in three (from, to) and the chance, or
-- nil. Up to EXACT of them every roll is counted out, past that a bell curve.
local EXACT = 12
local function CostedUnits(p)
    local units = {}
    for _, e in ipairs(p.items) do
        for _ = 1, e.costed do table.insert(units, e.itemID) end
    end
    return units
end
local function PileRisk(p)
    local swing = math.sqrt(p.squares or 0)
    if p.costed == 0 or swing < 1 then return nil end
    local profit, salvager, without = PileProfit(p)
    if p.costed <= EXACT then
        local counts = addon:Setting("salvager") == true and not without
        local from, to, chance, under, over = addon:DisenchantSpread(CostedUnits(p), counts, p.paid + (counts and salvager or 0))
        if from then return from, to, chance, under, over end
    end
    return profit - swing, profit + swing, addon:LossChance(profit, swing), 0.16, 0.16
end

-- The pile you've bought so far, on every character, and what these would do
-- to its risk (user, 2026-12-29: "i buy over a span of time ... add the qty to
-- the risk stats"). Returns how many, the chance it loses now and with them;
-- nil with none bought.
function addon:DisenchantRiskWith(itemID, gain, swing, count, cost)
    local p = addon:DisenchantPile(nil, true)
    if p.costed == 0 or p.squares < 1 then return nil end
    -- No Salvager's cost here: it's saved for the whole round, so only the
    -- panel and the to-do take it off (user, 2026-12-29)
    local profit = p.costedValue - p.paid
    if cost and p.costed + count <= EXACT then
        local units = CostedUnits(p)
        local function Exact(paid)
            return (select(3, addon:DisenchantSpread(units, addon:Setting("salvager") == true, paid)))
        end
        local before = Exact(p.paid)
        for _ = 1, count do table.insert(units, itemID) end
        local after = Exact(p.paid + cost)
        if before and after then return p.costed, before, after, p.items end
    end
    return p.costed, addon:LossChance(profit, math.sqrt(p.squares)),
        addon:LossChance(profit + gain, math.sqrt(p.squares + count * swing ^ 2)), p.items
end

local function ChanceText(chance) return addon:LossChanceText(chance) .. " risk" end

-- To the silver from 1s up, to the gold from 5g: it's a rough figure
local function Rough(copper)
    if math.abs(copper) >= 50000 then
        copper = math.floor(copper / 10000 + 0.5) * 10000
    elseif math.abs(copper) >= 100 then copper = math.floor(copper / 100 + 0.5) * 100 end
    return Signed(copper)
end

local RISKIEST, RISKY_SHARE = 3, 0.1
local function RiskLines(tooltip, p)
    local from, to, chance, under, over = PileRisk(p)
    if not from then return end
    tooltip:AddLine("Luck", 1, 1, 1)
    -- The ends spelled out: "Usually +43s to +10g" read as 10g being
    -- "insanely lucky" (user, 2026-12-29)
    tooltip:AddDoubleLine("Less than " .. Rough(from), addon:LossChanceText(under), 0.8, 0.8, 0.8, 1, 1, 1)
    tooltip:AddDoubleLine("In between", addon:LossChanceText(1 - under - over), 0.8, 0.8, 0.8, 1, 1, 1)
    tooltip:AddDoubleLine("More than " .. Rough(to), addon:LossChanceText(over), 0.8, 0.8, 0.8, 1, 1, 1)
    tooltip:AddDoubleLine("Risk of a loss", addon:LossChanceText(chance), 0.8, 0.8, 0.8, 1, 1, 1)
    -- On Ctrl, what to make of it. Not "save up more": luck evens out over
    -- every batch, not within one, so nothing's bought just to lower this
    -- (user, 2026-12-29: "is that even the right thinking to go about fixing
    -- a risky batch"; "like the casino but we ... on the winning end")
    addon:Explain(tooltip, "Good deals even out over time, in this batch or the next. Don't buy a weak deal just to lower the risk.", 0.8, 0.8, 0.8)
    addon:Explain(tooltip, "Too much to lose? Next time, spend less on any one item.", 0.8, 0.8, 0.8)
    -- What to sell instead, while it's still in your bags: only what the AH
    -- pays your money back for. Ten wands bought at 1g 90s said to sell them
    -- for 1g 80s (user's screen, 2026-12-29).
    local list, ahPays = {}, {}
    for _, e in ipairs(p.items) do
        if (e.squares or 0) >= p.squares * RISKY_SHARE and e.costed > 0 then
            local ah = addon:BestWayOut(e.itemID).ahAny
            if ah and ah >= e.paid / e.costed then
                ahPays[e] = ah
                table.insert(list, e)
            end
        end
    end
    table.sort(list, function(a, b) return a.squares > b.squares end)
    if #list == 0 then return end
    tooltip:AddLine("To lower the risk, sell these instead. The AH may pay, each after its cut:", 1, 0.82, 0, true)
    for i = 1, math.min(#list, RISKIEST) do
        local e = list[i]
        tooltip:AddDoubleLine("    " .. Name(e.itemID) .. (e.costed > 1 and " x" .. e.costed or ""), "~" .. Money(ahPays[e]),
            0.8, 0.8, 0.8, 1, 1, 1)
    end
end

local function PileLines(tooltip, p)
    local profit, salvager, without = PileProfit(p)
    local looted = p.count - p.costed
    tooltip:AddLine("Disenchant profit", 1, 1, 1)
    tooltip:AddLine("Disenchanting all of it (bags, bank, mail), against what you paid.", 0.8, 0.8, 0.8, true)
    if p.costed > 0 then
        addon:ExplainDouble(tooltip, string.format("Bought or crafted (%d)", p.costed), Money(p.paid), 0.8, 0.8, 0.8, 1, 1, 1)
        addon:ExplainDouble(tooltip, "Their materials", "~" .. Money(p.costedValue), 0.8, 0.8, 0.8, 1, 1, 1)
        if salvager > 0 then addon:ExplainDouble(tooltip, without and "Too few for an Arcane Salvager" or "One Arcane Salvager", "-" .. Money(salvager), 0.8, 0.8, 0.8, 1, 1, 1) end
        local r, g, b = addon:Color(addon:MoneyColor(profit))
        tooltip:AddDoubleLine("Profit", Signed(profit)
            .. (p.paid > 0 and string.format(" (%d%%)", math.floor(profit / p.paid * 100 + 0.5)) or ""), 1, 1, 1, r, g, b)
    end
    if looted > 0 then
        tooltip:AddDoubleLine(string.format("Looted (%d)", looted), "~" .. Money(p.value - p.costedValue), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    local listed, more = 0, 0
    for _, e in ipairs(p.items) do
        if e.profit and listed >= 20 then
            more = more + 1
        elseif e.profit then
            if listed == 0 then addon:Explain(tooltip, "Each, worst first", 1, 0.82, 0) end
            listed = listed + 1
            local r, g, b = addon:Color(addon:MoneyColor(e.profit))
            addon:ExplainDouble(tooltip, "    " .. Name(e.itemID) .. (e.costed > 1 and " x" .. e.costed or ""), Signed(e.profit),
                0.8, 0.8, 0.8, r, g, b)
        end
    end
    if more > 0 then addon:Explain(tooltip, string.format("    and %d more, all better", more), 0.6, 0.6, 0.6) end
    addon:Explain(tooltip, "An average: each disenchant is a roll. Materials at today's prices, after the AH cut.")
end

local function SalvagerLines(tooltip, p)
    tooltip:AddLine("Arcane Salvager", 1, 1, 1)
    tooltip:AddLine("At one, each disenchant gives an extra dust or essence half the time (never a shard).", 0.8, 0.8, 0.8, true)
    tooltip:AddDoubleLine(string.format("Extra on %s", Items(p.count)), "+" .. Money(p.extra), 0.8, 0.8, 0.8, 1, 1, 1)
    tooltip:AddDoubleLine("One costs", "-" .. Money(p.salvagerCost), 0.8, 0.8, 0.8, 1, 1, 1)
    tooltip:AddDoubleLine("Profit", Signed(p.extra - p.salvagerCost), 1, 1, 1, 0.37, 0.81, 0.48)
    local who = p.maker and (p.maker == addon:CharKey() and "You" or addon:ClassColoredChar(p.maker, p.maker:match("^([^%s-]+)")))
    tooltip:AddLine(p.salvagerHeld > 0 and "You have one: place it at a campfire."
        or who and who .. " can make one: 2 Vision Dust, 1 Lesser Nether Essence."
        or "Buy one on the AH, and place it at a campfire.", 0.6, 0.6, 0.6, true)
end

-- Starting to disenchant without one when it pays: said once an hour
-- (user, 2026-11-26: "is there a remind somewhere?")
local REMIND_EVERY = 60 * 60
local reminded
local function RemindSalvager()
    if addon:AtSalvager() or (reminded and GetTime() - reminded < REMIND_EVERY) then return end
    local p = addon:DisenchantPile()
    if not p.worthSalvager then return end
    reminded = GetTime()
    local text = string.format("Arcane Salvager: +%s on what you have to disenchant (one costs %s).", Money(p.extra), Money(p.salvagerCost))
    addon:Notify("info", "%s", text)
    if UIErrorsFrame then UIErrorsFrame:AddMessage(text, 1, 0.82, 0) end
end

-- Said once when the pile first gets worth one, as you loot, bank or get
-- mail, so you know before you start. Again only after it drops below what
-- one costs (you used one), so prices moving near the line don't repeat it.
-- Saved per character. Many bag changes at once: looked at once.
local crossPending = false
local function SalvagerCrossed()
    crossPending = false
    local key = addon:CharKey()
    if not (key and addon.ledger and addon:Setting("salvager")) or not KnowsDisenchant() or addon:AtSalvager() then return end
    local p, db = addon:DisenchantPile(), addon:DisenchantDB()
    db.salvagerSaid = db.salvagerSaid or {}
    if p.worthSalvager then
        if db.salvagerSaid[key] then return end
        db.salvagerSaid[key] = true
        addon:Notify("info", "%s to disenchant: enough for an Arcane Salvager (+%s, one costs %s). /gsm de",
            Items(p.count), Money(p.extra), Money(p.salvagerCost))
    elseif p.count == 0 or p.extra < (p.salvagerCost or 0) then
        db.salvagerSaid[key] = nil
    end
end
local function CheckSalvager()
    if crossPending then return end
    crossPending = true
    C_Timer.After(2, SalvagerCrossed)
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------

local BUTTON_TOP, LIST_TOP = 30, 76

local function Disarm()
    if InCombatLockdown() or not button then return end
    for _, k in ipairs({ "type1", "spell", "target-item", "target-bag", "target-slot" }) do button:SetAttribute(k, nil) end
end

local function Arm(item)
    Disarm()
    if InCombatLockdown() then return end
    -- With nothing left too: right-click undoes a keep
    button:RegisterForClicks(GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") and "AnyDown" or "AnyUp")
    if not item or not KnowsDisenchant() then return end
    button:SetAttribute("spell", (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(DISENCHANT_SPELL)) or "Disenchant")
    button:SetAttribute("target-item", item.bag .. " " .. item.slot)
    button:SetAttribute("target-bag", item.bag)
    button:SetAttribute("target-slot", item.slot)
    -- Left only: right-click opens a menu
    button:SetAttribute("type1", "spell")
end

local function PlacePanel()
    panel:ClearAllPoints()
    local pos = GoldsmithDB.ui2.disenchantPanel
    if pos then panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", pos.x, pos.y)
    else panel:SetPoint("CENTER", 320, 0) end
end

local function InfoLine(tooltipLines)
    local line = CreateFrame("Frame", nil, panel)
    line:SetHeight(16)
    line.value = UI.Text(line, "small", "text", "RIGHT")
    line.value:SetPoint("RIGHT")
    line.name = UI.Text(line, "small", "text")
    line.name:SetPoint("LEFT")
    line.name:SetPoint("RIGHT", line.value, "LEFT", -8, 0)
    line.name:SetWordWrap(false)
    if tooltipLines then
        line:EnableMouse(true)
        UI.SetTooltip(line, function(tooltip) if panel.pile then tooltipLines(tooltip, panel.pile) end end, UI.TooltipSide)
    end
    return line
end

-- The key set for it clicks the button while the panel is open, and only
-- then (user, 2026-12-29: "can we offer the option to keybind disenchant").
-- Closed, the same key opens the panel (Bindings.xml).
local BINDING = "GOLDSMITH_DISENCHANT"
-- Only on a change: binding one can fire UPDATE_BINDINGS, which calls this.
local boundKeys = ""
local function BindKeys()
    if not panel or InCombatLockdown() or not ClearOverrideBindings then return false end
    local keys = panel:IsShown() and { GetBindingKey(BINDING) } or {}
    local want = table.concat(keys, " ")
    if want == boundKeys then return false end
    boundKeys = want
    ClearOverrideBindings(panel)
    for _, key in ipairs(keys) do
        SetOverrideBindingClick(panel, true, key, "GoldsmithDisenchantButton", "LeftButton")
    end
    return true
end

-- Kept ones in your bags that would disenchant, and how many in all
local function KeptHere()
    local list, count = {}, 0
    for _, kept in ipairs(addon:GetKeptItems()) do
        local n = C_Item.GetItemCount(kept.itemID) or 0
        if n > 0 and Disenchants(kept.itemID) then
            table.insert(list, kept)
            count = count + n
        end
    end
    return list, count
end

-- In both right-click menus: back on the list
local function AddPutBack(root)
    for _, kept in ipairs((KeptHere())) do
        root:CreateButton("Stop keeping " .. kept.name, function()
            addon:SetKept(kept.itemID, kept.name, false)
            RefreshPanel()
        end)
    end
end

-- Right-click on the item. A menu, not at once: a stray click kept things
-- (user, 2026-12-29: "i accidentally click it sometimes and have to go
-- figure out how to undo")
local function ItemMenu(item)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(button, function(_, root)
        root:CreateTitle("Goldsmith")
        if item then
            local name = Name(item.itemID)
            root:CreateButton("Keep " .. name .. " for yourself", function()
                addon:SetKept(item.itemID, name, true, "Keeping %s for yourself. To undo, right-click the Disenchant panel.")
                RefreshPanel()
            end)
        end
        AddPutBack(root)
        root:CreateButton(addon:BindingKeyText(BINDING) and "Change its key" or "Set a key for it", function() addon:OpenKeybindings() end)
    end)
end

local function CreatePanel()
    panel = CreateFrame("Frame", "GoldsmithDisenchant", UIParent, "BackdropTemplate")
    panel:SetSize(330, 140) -- "Usually -1g 28s to +1g 18s" and its odds were cut off at 300
    PlacePanel()
    panel:SetFrameStrata("DIALOG")
    UI.Style(panel, "floating", "borderGold")
    UI.GameFrame(panel)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    -- It holds a secure button: not to be moved in combat (hidden then)
    panel:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        GoldsmithDB.ui2.disenchantPanel = { x = self:GetLeft(), y = self:GetTop() - UIParent:GetTop() }
        if not InCombatLockdown() then PlacePanel() end
    end)
    panel:SetScript("OnMouseUp", function(_, mouse)
        if mouse ~= "RightButton" or not (MenuUtil and MenuUtil.CreateContextMenu) then return end
        MenuUtil.CreateContextMenu(panel, function(_, root)
            root:CreateTitle("Goldsmith")
            root:CreateButton("Put the panel back", function()
                GoldsmithDB.ui2.disenchantPanel = nil
                if not InCombatLockdown() then PlacePanel() end
            end)
            AddPutBack(root)
            root:CreateButton(addon:BindingKeyText(BINDING) and "Change the disenchant key" or "Set a key to disenchant",
                function() addon:OpenKeybindings() end)
        end)
    end)
    panel:HookScript("OnShow", BindKeys)
    panel:HookScript("OnHide", BindKeys)
    UI.SetTooltip(panel, function(tooltip)
        tooltip:AddLine("Goldsmith", 1, 1, 1)
        tooltip:AddLine("Drag to move it. Right-click for more.", 0.6, 0.6, 0.6, true)
    end)
    panel.title = UI.Text(panel, "label", "gold")
    panel.title:SetPoint("TOPLEFT", 10, panel.titleY)
    panel.title:SetText("GOLDSMITH: DISENCHANT")
    panel.close = UI.IconButton(panel, 18, "X", "Close", function()
        if not InCombatLockdown() then panel:Hide() end
    end, { font = "small", hoverColor = "loss" })
    panel.close:SetPoint("TOPRIGHT", -6, -(UI.TitleIconY(panel, 18) or 6))
    panel.move = UI.MoveIcon(panel, 28, not panel.gameFrame and 7 or nil)

    button = CreateFrame("Button", "GoldsmithDisenchantButton", panel, "SecureActionButtonTemplate,BackdropTemplate")
    panel.button = button
    button:SetHeight(40)
    button:SetPoint("TOPLEFT", 10, -BUTTON_TOP)
    button:SetPoint("TOPRIGHT", -10, -BUTTON_TOP)
    UI.Style(button, "panelRaised", "borderStrong")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(32, 32)
    button.icon:SetPoint("LEFT", 4, 0)
    button.value = UI.Text(button, "body", "gold", "RIGHT")
    button.value:SetPoint("RIGHT", -8, 0)
    button.name = UI.Text(button, "body", "text")
    button.name:SetPoint("LEFT", button.icon, "RIGHT", 8, 0)
    button.name:SetPoint("RIGHT", button.value, "LEFT", -8, 0)
    button.name:SetWordWrap(false)
    local function DrawHover(self)
        self:SetBackdropBorderColor(addon:Color("gold"))
        local item = panel.items and panel.items[1]
        if not item then return end
        GameTooltip:SetOwner(self, UI.TooltipSide(self))
        GameTooltip:SetBagItem(item.bag, item.slot)
        addon:ClickHint(GameTooltip, "Click to disenchant it")
        addon:RightClickHint(GameTooltip, "Right-click to keep it for yourself, or undo that")
        GameTooltip:Show()
        UI.KeepHover(self, DrawHover)
    end
    button:SetScript("OnEnter", DrawHover)
    button:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(addon:Color("borderStrong"))
        GameTooltip:Hide()
    end)
    button:SetScript("PreClick", function(self, mouse)
        if InCombatLockdown() then return end
        local item = panel.items and panel.items[1]
        -- Only the item it shows: the slot may hold another by now
        local there = item and C_Container.GetContainerItemID(item.bag, item.slot) == item.itemID
        if mouse ~= "LeftButton" or not there or UnitCastingInfo("player") or UnitChannelInfo("player") then
            self:SetAttribute("type1", nil)
            return
        end
        lastClick = { time = GetTime(), itemID = item.itemID }
    end)
    button:SetScript("PostClick", function(_, mouse)
        local item = panel.items and panel.items[1]
        if mouse == "RightButton" then ItemMenu(item) end
        C_Timer.After(0.2, RefreshPanel)
    end)

    panel.lines = {}
    for i = 1, LIST_LINES do
        local line = InfoLine()
        line:SetPoint("TOPLEFT", 14, -LIST_TOP - (i - 1) * 16)
        line:SetPoint("RIGHT", -14, 0)
        line.name:SetTextColor(addon:Color("muted"))
        line.value:SetTextColor(addon:Color("muted"))
        panel.lines[i] = line
    end
    panel.profit = InfoLine(PileLines)
    panel.risk = InfoLine(RiskLines)
    panel.salvager = InfoLine(SalvagerLines)
    panel.footer = UI.Text(panel, "small", "muted")
    panel.footer:SetJustifyH("LEFT")
    panel.footer:SetWordWrap(true)
    -- What clicks do, always there, as along the bottom of Goldsmith's window
    -- (user, 2026-12-29)
    panel.legend = UI.Text(panel, "small", "muted")
    panel.legend:SetJustifyH("LEFT")
    panel.legend:SetWordWrap(true)
    panel:Hide()
end

RefreshPanel = function()
    if not panel or not panel:IsShown() or InCombatLockdown() then return end
    local items, total = addon:BagDisenchants()
    local p = addon:DisenchantPile(items)
    panel.items, panel.pile = items, p
    local first, can = items[1], KnowsDisenchant()
    Arm(first)
    button.icon:SetShown(first ~= nil)
    if first then button.icon:SetTexture(first.icon) end
    local waiting = false
    local function NameOr(item)
        local name = BagName(item)
        if not name then waiting = true end
        return name or "Loading..."
    end
    -- Someone else does: that's what to do with them (user, 2026-12-29)
    local who = not can and p.count > 0 and addon:Disenchanter()
    if who == addon:CharKey() then who = nil end
    button.name:SetText(who and "Mail these to " .. (who:match("^([^%s-]+)") or who) or not can and "This character can't disenchant"
        or first and NameOr(first) or p.count > 0 and "None in your bags yet" or "Nothing left worth disenchanting")
    button.value:SetText(first and can and "~" .. Money(first.value) or "")

    local shown = 0
    for i, line in ipairs(panel.lines) do
        local item = items[i + 1]
        if item then
            local more = i == LIST_LINES and #items > LIST_LINES + 1
            line.name:SetText(more and string.format("%d more", #items - LIST_LINES)
                or NameOr(item))
            line.value:SetText(more and "" or "~" .. Money(item.value))
            shown = i
        end
        line:SetShown(item ~= nil)
    end

    -- Names still coming in: again shortly, one at a time
    if waiting and not panel.nameTimer then
        panel.nameTimer = true
        C_Timer.After(0.5, function()
            panel.nameTimer = nil
            if panel:IsShown() then RefreshPanel() end
        end)
    end

    local y = LIST_TOP + shown * 16 + (shown > 0 and 6 or 0)
    local function Place(line, on, name, value, color, nameColor)
        line:SetShown(on)
        if not on then return end
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 14, -y)
        line:SetPoint("RIGHT", -14, 0)
        line.name:SetText(nameColor and addon:Colorize(name, nameColor) or name)
        line.value:SetText(value)
        line.value:SetTextColor(addon:Color(color))
        y = y + 16
    end
    local profit = PileProfit(p)
    -- Looted ones aren't in it: say so (user, 2026-12-29: "is it for the
    -- whole batch?")
    Place(panel.profit, p.count > 0, p.costed > 0 and p.costed < p.count
        and string.format("Disenchant profit, %d of %d", p.costed, p.count) or "Disenchant profit", p.costed > 0 and Signed(profit) or "~" .. Money(p.value),
        p.costed > 0 and addon:MoneyColor(profit) or "gold")
    local from, to, chance = PileRisk(p)
    Place(panel.risk, from ~= nil, from and string.format("Unlucky %s, lucky %s", Rough(from), Rough(to)) or "",
        from and ChanceText(chance) or "", chance and chance >= 0.15 and "warning" or "muted", "muted")
    local at = addon:AtSalvager()
    -- Stands out: without one the pile can lose money (user, 2026-12-29)
    Place(panel.salvager, can and not at and p.worthSalvager, "Place an Arcane Salvager first",
        p.worthSalvager and Signed(p.extra - p.salvagerCost) or "", "profit", "warning")

    local notes = {}
    local where = {}
    if p.inBank > 0 then table.insert(where, p.inBank .. " in your bank") end
    if p.inMail > 0 then table.insert(where, p.inMail .. " in your mail") end
    if #where > 0 then table.insert(notes, "Take these out first: " .. table.concat(where, ", ") .. ".") end
    -- Before a round, while they can still be mailed over (user, 2026-12-29:
    -- "i never was told that i had items on kaelith yet to DE")
    for _, o in ipairs(can and Others() or {}) do
        local has = {}
        for _, w in ipairs({ "bags", "bank", "mail" }) do
            if next(o[w]) then table.insert(has, Count(o[w]) .. " in " .. w) end
        end
        table.insert(notes, addon:Colorize(string.format("%s has more: %s.", o.key:match("^([^%s-]+)") or o.key, table.concat(has, ", ")), "warning"))
    end
    if #items > (can and 1 or 0) then table.insert(notes, string.format("In your bags: %s, ~%s", Items(#items), Money(total))) end
    if at then
        table.insert(notes, addon:Setting("salvager") and addon:Colorize("Arcane Salvager: on.", "profit")
            or "Arcane Salvager: on, but values don't count it (Settings).")
    elseif can and addon:Setting("salvager") and p.count > 0 and not p.worthSalvager then
        table.insert(notes, addon:Colorize("Values count an Arcane Salvager: you're not at one.", "warning"))
    end
    -- Kept ones just left the list (user, 2026-12-29: "how do i put it back")
    local _, kept = KeptHere()
    if kept > 0 then
        table.insert(notes, string.format("%d kept for yourself.", kept))
    end
    panel.footer:ClearAllPoints()
    panel.footer:SetPoint("TOPLEFT", 14, -y - 4)
    panel.footer:SetPoint("RIGHT", -14, 0)
    panel.footer:SetText(table.concat(notes, "\n"))
    y = y + 4 + (#notes > 0 and panel.footer:GetStringHeight() + 6 or 0)
    local clicks = {}
    if first and can then table.insert(clicks, { "click", (addon:BindingKeyText(BINDING) and "or " .. addon:BindingKeyText(BINDING) or "") .. ": disenchant" }) end
    if first or kept > 0 then
        table.insert(clicks, { "right", not first and ": undo" or kept > 0 and ": keep or undo" or ": keep" })
    end
    panel.legend:ClearAllPoints()
    panel.legend:SetPoint("TOPLEFT", 14, -y)
    panel.legend:SetPoint("RIGHT", -14, 0)
    panel.legend:SetText(addon:ClickLegendText(clicks))
    panel:SetHeight(y + (#clicks > 0 and panel.legend:GetStringHeight() or 0) + 12)
    -- The hover follows to the next item
    if GameTooltip:IsOwned(button) then
        if first then button:GetScript("OnEnter")(button) else GameTooltip:Hide() end
    end
end

function addon:OpenDisenchant()
    if not addon.isForever then return end
    if InCombatLockdown() then
        addon:Notify("info", "The Disenchant panel opens out of combat.")
        return
    end
    if not panel then CreatePanel() end
    panel:Show()
    BindKeys() -- a new frame is shown already, so no OnShow
    RefreshPanel()
end

-- For Overview's Do this next: the pile, once it's worth a Salvager and
-- this character disenchants; else nil
function addon:DisenchantTodo()
    if not addon.isForever or not KnowsDisenchant() then return nil end
    local p = addon:DisenchantPile()
    if not p.worthSalvager then return nil end
    return p, (PileProfit(p)), PileLines
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local hadSalvager, opened = false, false
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "UI_ERROR_MESSAGE", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "MAIL_SHOW", "MAIL_CLOSED",
    "MAIL_INBOX_UPDATE", "UPDATE_BINDINGS" }) do
    pcall(events.RegisterEvent, events, event) -- one this game doesn't know would error
end
events:RegisterUnitEvent("UNIT_AURA", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
events:SetScript("OnEvent", function(_, event, _, a2, spellID)
    if not addon.isForever or not GoldsmithDB then return end
    if event == "PLAYER_LOGIN" then
        hadSalvager = addon:AtSalvager()
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYERBANKSLOTS_CHANGED" then
        if bankOpen then SaveSoon() end
        SaveBagsSoon()
        CheckSalvager()
        RefreshPanel()
    elseif event == "BANKFRAME_OPENED" then
        bankOpen, bankRead = true, false
        SaveSoon()
        bankVisit = bankVisit + 1
        local visit = bankVisit
        C_Timer.After(BANK_LOADS, function()
            if not bankOpen or visit ~= bankVisit then return end
            bankRead = true
            SaveSoon()
        end)
    elseif event == "BANKFRAME_CLOSED" then
        -- A change in the last second isn't saved yet: now, while it reads
        if savePending then Save() end
        bankOpen = false
        RefreshPanel()
    elseif event == "MAIL_SHOW" then
        mailOpen, inboxRead = true, false
        SaveSoon()
    elseif event == "MAIL_INBOX_UPDATE" then
        if mailOpen then
            inboxRead = true
            SaveSoon()
        end
        CheckSalvager()
    elseif event == "MAIL_CLOSED" then
        if savePending then Save() end
        mailOpen = false
        RefreshPanel()
    elseif event == "UPDATE_BINDINGS" then
        if BindKeys() then RefreshPanel() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Still allowed here, just before combat locks the button
        if panel and panel:IsShown() then
            Disarm()
            panel:Hide()
            panel.hiddenForCombat = true
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if panel and panel.hiddenForCombat then
            panel.hiddenForCombat = nil
            addon:OpenDisenchant()
        end
    elseif event == "UNIT_AURA" then
        local at = addon:AtSalvager()
        if at == hadSalvager then return end
        hadSalvager = at
        -- Placed one: here's what to disenchant, once each
        if at and not opened and KnowsDisenchant() and not InCombatLockdown() and addon:DisenchantPile().count > 0 then
            opened = true
            addon:OpenDisenchant()
        elseif not at then
            opened = false
        end
        RefreshPanel()
    elseif event == "UNIT_SPELLCAST_START" then
        if spellID == DISENCHANT_SPELL then RemindSalvager() end
    elseif event == "UI_ERROR_MESSAGE" then
        local refused = SPELL_FAILED_CANT_BE_DISENCHANTED
        -- Or the item by name: "Dreambough Wand is not a valid target"
        -- (user, 2026-12-29)
        local name = lastClick and C_Item.GetItemNameByID(lastClick.itemID)
        if lastClick and GetTime() - lastClick.time < 3 and type(a2) == "string"
            and not (issecretvalue and issecretvalue(a2))
            and (refused and a2 == refused or name and name ~= "" and a2:find(name, 1, true)) then
            addon:DisenchantRefused(lastClick.itemID)
            lastClick = nil
            RefreshPanel()
        end
    end
end)

_G.Goldsmith = addon
