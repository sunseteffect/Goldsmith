local addon = _G.Goldsmith or {}
local UI = addon.UI

-- What you hold that's worth disenchanting (Forever), and a small panel
-- with one button that goes through your bags (from the lab; user,
-- 2026-11-26). Left-click disenchants the next item: a secure spell button
-- aimed at its bag slot. Right-click keeps it for yourself (Settings).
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
    quality = quality or select(3, C_Item.GetItemInfo(itemID))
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
function addon:BagDisenchants()
    local list, total = {}, 0
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local value = info and not info.isLocked and Worth(info.itemID, info.quality, info.isBound)
            if value then
                table.insert(list, { bag = bag, slot = slot, itemID = info.itemID, link = info.hyperlink,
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
    local found, slots, seen = {}, 0, {}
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
                end
            end
        end
        seen[bag] = true
    end
    return found, slots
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

local bankOpen, mailOpen = false, false
local MAIL_ON_THE_WAY, MAIL_KEPT = 60 * 60, 30 * 86400
local function Save()
    if not addon.isForever or not GoldsmithDB or not (bankOpen or mailOpen) then return end
    local rec = Held(addon:CharKey())
    if bankOpen then
        local bank, slots = ReadBank()
        -- An open bank that read nothing at all isn't loaded yet: keep the last
        if slots > 0 or not rec.bankTime then rec.bank, rec.bankTime = bank, time() end
    end
    if mailOpen then
        rec.mail, rec.mailTime = ReadInbox(), time()
        -- Sent since: in the mail now, or an hour on its way and given up
        for id, s in pairs(rec.sent or {}) do
            if (rec.mail[id] or 0) > 0 or time() - (s.time or 0) > MAIL_ON_THE_WAY then rec.sent[id] = nil end
        end
    end
end
-- Bags and mail change in bursts: once a second at most
local savePending = false
local function SaveSoon()
    if savePending then return end
    savePending = true
    C_Timer.After(1, function()
        savePending = false
        Save()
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

-- This character's bank and mail as last seen: { [itemID] = n } each
local function Stored()
    local rec = Held(addon:CharKey())
    local bank, mail = {}, {}
    for id, n in pairs(rec.bank or {}) do
        if not addon:IsKept(id) then bank[id] = n end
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
function addon:DisenchantPile(bagItems)
    local db, counts = addon:DisenchantDB(), {}
    local p = { count = 0, value = 0, inBags = 0, inBank = 0, inMail = 0, items = {}, paid = 0, costed = 0,
        costedValue = 0, extra = 0 }
    local function Add(id, n, where)
        counts[id] = (counts[id] or 0) + n
        p[where], p.count = p[where] + n, p.count + n
    end
    for _, item in ipairs(bagItems or (addon:BagDisenchants())) do Add(item.itemID, 1, "inBags") end
    local bank, mail = Stored()
    for id, n in pairs(bank) do Add(id, n, "inBank") end
    for id, n in pairs(mail) do Add(id, n, "inMail") end
    local since, materials = time() - COST_DAYS * 86400, {}
    local purchases = p.count > 0 and addon.ledger:index().purchasesByID or {}
    for id, n in pairs(counts) do
        local d = addon:DisenchantValue(id, nil, materials)
        local with, without = addon:DisenchantValue(id, true, materials), addon:DisenchantValue(id, false, materials)
        local each = d and d.value or 0
        local e = { itemID = id, n = n, value = each * n, paid = 0, costed = 0 }
        local function Take(left, unit)
            local take = math.min(math.max(left, 0), n - e.costed)
            e.paid, e.costed = e.paid + take * unit, e.costed + take
        end
        for _, b in ipairs(purchases[id] or {}) do
            if (b.timestamp or 0) >= since and (b.quantity or 0) > 0 then
                Take(b.quantity - (db.used[b.id] or 0), b.totalCopper / b.quantity)
            end
        end
        for _, lot in ipairs(GoldsmithDB.craftLots and GoldsmithDB.craftLots[id] or {}) do
            if lot.unitCost and (lot.qty or 0) > 0 and (lot.time or 0) >= since then
                Take(lot.qty - (db.usedCrafts[(lot.char or "") .. ":" .. lot.time] or 0), lot.unitCost)
            end
        end
        if e.costed > 0 then e.profit = each * e.costed - e.paid end
        table.insert(p.items, e)
        p.value, p.paid, p.costed = p.value + e.value, p.paid + e.paid, p.costed + e.costed
        p.costedValue = p.costedValue + each * e.costed
        if with and without then p.extra = p.extra + (with.value - without.value) * n end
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
-- values count one. Looted ones apart: they cost nothing.
local function PileProfit(p)
    local salvager = addon:Setting("salvager") and p.count > 0 and p.salvagerCost or 0
    return p.costedValue - p.paid - salvager, salvager
end

local function PileLines(tooltip, p)
    local profit, salvager = PileProfit(p)
    local looted = p.count - p.costed
    tooltip:AddLine("Disenchant profit", 1, 1, 1)
    tooltip:AddLine("Disenchanting all of it (bags, bank, mail), against what you paid.", 0.8, 0.8, 0.8, true)
    if p.costed > 0 then
        addon:ExplainDouble(tooltip, string.format("Bought or crafted (%d)", p.costed), Money(p.paid), 0.8, 0.8, 0.8, 1, 1, 1)
        addon:ExplainDouble(tooltip, "Their materials", "~" .. Money(p.costedValue), 0.8, 0.8, 0.8, 1, 1, 1)
        if salvager > 0 then addon:ExplainDouble(tooltip, "One Arcane Salvager", "-" .. Money(salvager), 0.8, 0.8, 0.8, 1, 1, 1) end
        local r, g, b = addon:Color(addon:MoneyColor(profit))
        tooltip:AddDoubleLine("Profit", Signed(profit)
            .. (p.paid > 0 and string.format(" (%d%%)", math.floor(profit / p.paid * 100 + 0.5)) or ""), 1, 1, 1, r, g, b)
    end
    if looted > 0 then
        tooltip:AddDoubleLine(string.format("Looted (%d)", looted), "~" .. Money(p.value - p.costedValue), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    local listed = 0
    for _, e in ipairs(p.items) do
        if e.profit and listed < 20 then
            if listed == 0 then addon:Explain(tooltip, "Each, worst first", 1, 0.82, 0) end
            listed = listed + 1
            local r, g, b = addon:Color(addon:MoneyColor(e.profit))
            addon:ExplainDouble(tooltip, "    " .. Name(e.itemID) .. (e.costed > 1 and " x" .. e.costed or ""), Signed(e.profit),
                0.8, 0.8, 0.8, r, g, b)
        end
    end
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
        addon:Notify("info", "%s to disenchant: enough for an Arcane Salvager (+%s, one costs %s). /gsm disenchant",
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
    if InCombatLockdown() or not item or not KnowsDisenchant() then return end
    button:RegisterForClicks(GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") and "AnyDown" or "AnyUp")
    button:SetAttribute("spell", (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(DISENCHANT_SPELL)) or "Disenchant")
    button:SetAttribute("target-item", item.bag .. " " .. item.slot)
    button:SetAttribute("target-bag", item.bag)
    button:SetAttribute("target-slot", item.slot)
    -- Left only: right-click keeps the item instead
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
        UI.SetTooltip(line, function(tooltip) if panel.pile then tooltipLines(tooltip, panel.pile) end end)
    end
    return line
end

local function CreatePanel()
    panel = CreateFrame("Frame", "GoldsmithDisenchant", UIParent, "BackdropTemplate")
    panel:SetSize(300, 140)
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
            root:CreateButton("Put it back", function()
                GoldsmithDB.ui2.disenchantPanel = nil
                if not InCombatLockdown() then PlacePanel() end
            end)
        end)
    end)
    UI.SetTooltip(panel, function(tooltip)
        tooltip:AddLine("Goldsmith", 1, 1, 1)
        tooltip:AddLine("Drag to move it. Right-click to put it back.", 0.6, 0.6, 0.6, true)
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
    button:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(addon:Color("gold"))
        local item = panel.items and panel.items[1]
        if not item then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetBagItem(item.bag, item.slot)
        GameTooltip:AddLine("Click: disenchant it. Right-click: keep it for yourself.", 1, 0.82, 0)
        GameTooltip:Show()
    end)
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
        if mouse == "RightButton" and item then
            addon:SetKept(item.itemID, Name(item.itemID), true)
            addon:Notify("info", "Keeping %s for yourself: not offered to disenchant (Settings > Kept for yourself).",
                item.link or Name(item.itemID))
        end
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
    panel.salvager = InfoLine(SalvagerLines)
    panel.footer = UI.Text(panel, "small", "muted")
    panel.footer:SetJustifyH("LEFT")
    panel.footer:SetWordWrap(true)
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
    button.name:SetText(not can and "This character can't disenchant"
        or first and ((first.link and first.link:match("%[(.-)%]")) or Name(first.itemID)) or "Nothing left worth disenchanting")
    button.value:SetText(first and can and "~" .. Money(first.value) or "")

    local shown = 0
    for i, line in ipairs(panel.lines) do
        local item = items[i + 1]
        if item then
            local more = i == LIST_LINES and #items > LIST_LINES + 1
            line.name:SetText(more and string.format("%d more", #items - LIST_LINES)
                or (item.link and item.link:match("%[(.-)%]")) or Name(item.itemID))
            line.value:SetText(more and "" or "~" .. Money(item.value))
            shown = i
        end
        line:SetShown(item ~= nil)
    end

    local y = LIST_TOP + shown * 16 + (shown > 0 and 6 or 0)
    local function Place(line, on, name, value, color)
        line:SetShown(on)
        if not on then return end
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 14, -y)
        line:SetPoint("RIGHT", -14, 0)
        line.name:SetText(name)
        line.value:SetText(value)
        line.value:SetTextColor(addon:Color(color))
        y = y + 16
    end
    local profit = PileProfit(p)
    Place(panel.profit, p.count > 0, "Disenchant profit", p.costed > 0 and Signed(profit) or "~" .. Money(p.value),
        p.costed > 0 and addon:MoneyColor(profit) or "gold")
    local at = addon:AtSalvager()
    Place(panel.salvager, not at and p.worthSalvager, "Place an Arcane Salvager first",
        p.worthSalvager and Signed(p.extra - p.salvagerCost) or "", "profit")

    local notes = {}
    local where = {}
    if p.inBank > 0 then table.insert(where, p.inBank .. " in your bank") end
    if p.inMail > 0 then table.insert(where, p.inMail .. " in your mail") end
    if #where > 0 then table.insert(notes, "Take these out first: " .. table.concat(where, ", ") .. ".") end
    if #items > 1 then table.insert(notes, string.format("In your bags: %s, ~%s", Items(#items), Money(total))) end
    if at then
        table.insert(notes, addon:Setting("salvager") and addon:Colorize("Arcane Salvager: on.", "profit")
            or "Arcane Salvager: on, but values don't count it (Settings).")
    elseif addon:Setting("salvager") and p.count > 0 and not p.worthSalvager then
        table.insert(notes, addon:Colorize("Values count an Arcane Salvager: you're not at one.", "warning"))
    end
    panel.footer:ClearAllPoints()
    panel.footer:SetPoint("TOPLEFT", 14, -y - 4)
    panel.footer:SetPoint("RIGHT", -14, 0)
    panel.footer:SetText(table.concat(notes, "\n"))
    panel:SetHeight(y + 4 + (#notes > 0 and panel.footer:GetStringHeight() or 0) + 12)
end

function addon:OpenDisenchant()
    if not addon.isForever then return end
    if InCombatLockdown() then
        addon:Notify("info", "The Disenchant panel opens out of combat.")
        return
    end
    if not panel then CreatePanel() end
    panel:Show()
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
    "MAIL_INBOX_UPDATE" }) do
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
        CheckSalvager()
        RefreshPanel()
    elseif event == "BANKFRAME_OPENED" then
        bankOpen = true
        SaveSoon()
    elseif event == "BANKFRAME_CLOSED" then
        -- A change in the last second isn't saved yet: now, while it reads
        if savePending then Save() end
        bankOpen = false
        RefreshPanel()
    elseif event == "MAIL_SHOW" then
        mailOpen = true
        SaveSoon()
    elseif event == "MAIL_INBOX_UPDATE" then
        if mailOpen then SaveSoon() end
        CheckSalvager()
    elseif event == "MAIL_CLOSED" then
        if savePending then Save() end
        mailOpen = false
        RefreshPanel()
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
        if refused and lastClick and GetTime() - lastClick.time < 3 and type(a2) == "string"
            and not (issecretvalue and issecretvalue(a2)) and a2 == refused then
            addon:DisenchantRefused(lastClick.itemID)
            lastClick = nil
            RefreshPanel()
        end
    end
end)

_G.Goldsmith = addon
