local addon = _G.Goldsmith or {}
local UI = addon.UI

-- Take out of the bank
--
-- A panel beside the bank listing what your whole queue needs out of it,
-- one item per line, and a Take all button that moves exactly that much
-- into your bags. Forever crafts from your bags only, and the Craft
-- button said "In the bank" for one entry at a time: the next entry's
-- bank items took a second trip (user, 2026-11-10: "i find myself having
-- to go to bank twice ... i just didn't know"). The list is the queue's
-- (Queue.lua's QueueFromBank).
--
-- Retail crafts from the bank, so there it's the other way: what your other
-- characters' queues need from your bags (the mailbox panel's list), and a
-- button that puts it in the warband bank (user, 2026-12-30: "i don't want
-- to have to look through my bag"). What this character mills or prospects
-- has to be in the bags there too, so that's taken out.

local PANEL_WIDTH = 240
local LINE_HEIGHT = 15
local GEAR_LINES = 10
local BAGS = NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5   -- backpack, bags and the reagent bag
-- Between moves, so the slots taken from and put into have unlocked
local MOVE_GAP = 0.3
local SETTLE = 2

local panel
local bankOpen = false
local taking            -- the Take all in progress: { moves, taken, short }
local did               -- the last one done this visit: "take" or "put"
local hadItems = false  -- this visit's list wasn't empty: say when it's done
local Update, WarbandTabs

-- The character's bank containers, then the warband bank's on retail
local function BankBags()
    local list, seen = {}, {}
    for name, bag in pairs(Enum.BagIndex or {}) do
        if name:find("Bank") and not name:find("^Account") and not seen[bag] then
            seen[bag] = true
            table.insert(list, bag)
        end
    end
    table.sort(list)
    for _, bag in ipairs(WarbandTabs() or {}) do
        if not seen[bag] then table.insert(list, bag) end
    end
    return list
end

-- A stack in your bags with room for it: 24 herbs beside 16 leave 4 and 6
-- after milling by tens, and no 10 to mill. Else a free slot: the bags
-- first, the reagent bag last (it only takes reagents).
local function BagSlot(m, taken)
    local size = m.itemID and C_Item.GetItemMaxStackSizeByID(m.itemID) or 1
    for bag = 0, BAGS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == m.itemID and not info.isLocked and not taken[bag .. ":" .. slot]
                and (info.stackCount or 1) + m.take <= size then
                return bag, slot
            end
        end
    end
    for bag = 0, BAGS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if not taken[bag .. ":" .. slot] and not C_Container.GetContainerItemInfo(bag, slot) then
                return bag, slot
            end
        end
    end
end

-- Bank stacks to take for each item, smallest last so a part of a stack
-- is split from the last one
local function Moves(list)
    local moves = {}
    for _, need in ipairs(list) do
        local left = need.quantity
        for _, bag in ipairs(BankBags()) do
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                if left <= 0 then break end
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.itemID == need.itemID and not info.isLocked and not (need.unbound and info.isBound) then
                    local stack = info.stackCount or 1
                    local take = math.min(stack, left)
                    table.insert(moves, { bag = bag, slot = slot, take = take, whole = take >= stack,
                                          name = need.name, itemID = need.itemID })
                    left = left - take
                end
            end
        end
    end
    return moves
end
addon.BankMoves = Moves -- for the bench

-- One stack at a time: picked up from the bank (or split from it) and put
-- in an empty bag slot, then the next once it's had time to land
local function TakeNext(state)
    if taking ~= state then return end
    if not bankOpen then
        taking = nil
        return
    end
    local m = table.remove(state.moves, 1)
    if not m then
        taking = nil
        if #state.short > 0 then
            addon:Notify("info", "Not taken out of the bank: %s.", table.concat(state.short, ", "))
        end
        C_Timer.After(MOVE_GAP, Update)
        return
    end
    local bag, slot = BagSlot(m, state.taken)
    if not bag then
        table.insert(state.short, string.format("%d %s (no empty bag slot)", m.take, m.name))
        return TakeNext(state)
    end
    state.taken[bag .. ":" .. slot] = true
    ClearCursor()
    if m.whole then
        C_Container.PickupContainerItem(m.bag, m.slot)
    else
        C_Container.SplitContainerItem(m.bag, m.slot, m.take)
    end
    C_Container.PickupContainerItem(bag, slot)
    ClearCursor()
    C_Timer.After(MOVE_GAP, function() TakeNext(state) end)
end

local function TakeAll(list)
    if taking or addon:TourBlocks("take items out of the bank") then return end
    taking, did = { moves = Moves(list), taken = {}, short = {} }, "take"
    Update()
    TakeNext(taking)
end

-- Retail: into the warband bank

-- The warband bank's tabs, or nil when it can't be used here
WarbandTabs = function()
    local account = Enum.BankType and Enum.BankType.Account
    if addon.isForever or not (account and C_Bank and C_Bank.FetchPurchasedBankTabIDs) then return nil end
    if C_Bank.CanUseBank and not C_Bank.CanUseBank(account) then return nil end
    local tabs = C_Bank.FetchPurchasedBankTabIDs(account)
    return tabs and #tabs > 0 and tabs or nil
end

-- Bag stacks of an item the warband bank takes (soulbound ones it doesn't)
local function BagStacks(itemID)
    local stacks, total = {}, 0
    for bag = 0, BAGS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID and not (C_Bank.IsItemAllowedInBankType
                and not C_Bank.IsItemAllowedInBankType(Enum.BankType.Account, ItemLocation:CreateFromBagAndSlot(bag, slot))) then
                table.insert(stacks, { bag = bag, slot = slot, count = info.stackCount or 1 })
                total = total + (info.stackCount or 1)
            end
        end
    end
    return stacks, total
end

-- What the mailbox panel would send, that's in your bags now. Not for a
-- character whose plans leave the bank out, nor what's still in the mail.
local function ForWarband()
    local items, byID = {}, {}
    if not WarbandTabs() then return items end
    for _, job in ipairs(addon:MailJobs()) do
        if addon:UsesBank(job.key) then
            for _, it in ipairs(job.items) do
                local e = byID[it.itemID]
                if not e then
                    e = { itemID = it.itemID, name = it.name, quantity = 0 }
                    byID[it.itemID] = e
                    table.insert(items, e)
                end
                e.quantity = e.quantity + it.quantity
            end
        end
    end
    -- What this character's own queue salvages stays in the bags
    local q = addon:BuildQueue(addon.charKey)
    local own = addon:SalvagedFrom(q and q.pool)
    for i = #items, 1, -1 do
        local it = items[i]
        local _, have = BagStacks(it.itemID)
        it.quantity = math.min(it.quantity - addon:InMailCount(it.itemID), have - math.ceil(own[it.itemID] or 0))
        if it.quantity <= 0 then table.remove(items, i) end
    end
    return items
end

-- A stack in the warband bank with room for all of it, else an empty slot.
-- `used`: slots this run has put something in already.
local function WarbandSlot(itemID, count, used)
    local size = C_Item.GetItemMaxStackSizeByID(itemID) or 1
    local emptyBag, emptySlot
    for _, bag in ipairs(WarbandTabs() or {}) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if not used[bag .. ":" .. slot] then
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if not info then
                    if not emptyBag then emptyBag, emptySlot = bag, slot end
                elseif info.itemID == itemID and not info.isLocked and (info.stackCount or 1) + count <= size then
                    return bag, slot
                end
            end
        end
    end
    return emptyBag, emptySlot
end

local function PutDone(state)
    if #state.short > 0 then
        addon:Notify("info", "Not put in the warband bank: %s.", table.concat(state.short, ", "))
    end
    -- Count your stock now, not 10 seconds later (Characters.lua): until
    -- then their plans ask for what was just put in, and a second click
    -- would put in as much again
    C_Timer.After(SETTLE / 2, function() addon:RecountStock() end)
    C_Timer.After(SETTLE, function()
        if taking == state then
            taking = nil
            Update()
        end
    end)
end

local function PutNext(state)
    if taking ~= state then return end
    if not bankOpen then
        taking = nil
        return
    end
    local m = table.remove(state.moves, 1)
    if not m then return PutDone(state) end
    local info = C_Container.GetContainerItemInfo(m.bag, m.slot)
    -- The last move may still hold the slot: wait for it
    if info and info.itemID == m.itemID and info.isLocked and (m.tries or 0) < 10 then
        m.tries = (m.tries or 0) + 1
        table.insert(state.moves, 1, m)
        C_Timer.After(MOVE_GAP, function() PutNext(state) end)
        return
    end
    local bag, slot
    if info and info.itemID == m.itemID and not info.isLocked and (info.stackCount or 1) >= m.take
        and not InCombatLockdown() then
        bag, slot = WarbandSlot(m.itemID, m.take, state.used)
    end
    if not bag then
        table.insert(state.short, string.format("%d %s", m.take, m.name))
        return PutNext(state)
    end
    state.used[bag .. ":" .. slot] = true
    ClearCursor()
    if m.take >= (info.stackCount or 1) then
        C_Container.PickupContainerItem(m.bag, m.slot)
    else
        C_Container.SplitContainerItem(m.bag, m.slot, m.take)
    end
    C_Container.PickupContainerItem(bag, slot)
    ClearCursor()
    C_Timer.After(MOVE_GAP, function() PutNext(state) end)
end

local function PutAll()
    if taking or addon:TourBlocks("put items in the warband bank") then return end
    local moves = {}
    for _, it in ipairs(ForWarband()) do
        local left = it.quantity
        for _, s in ipairs((BagStacks(it.itemID))) do
            if left <= 0 then break end
            local take = math.min(s.count, left)
            table.insert(moves, { bag = s.bag, slot = s.slot, take = take, itemID = it.itemID, name = it.name })
            left = left - take
        end
    end
    taking, did = { moves = moves, used = {}, short = {} }, "put"
    Update()
    PutNext(taking)
end

-- Beside the game's bank, else (a bag addon's bank window) on its own at
-- the left; dragged somewhere, it stays there (GoldsmithDB.ui2.bankPanel)
local function Place()
    panel:ClearAllPoints()
    local pos = GoldsmithDB.ui2.bankPanel
    if pos then
        panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", pos.x, pos.y)
    elseif BankFrame and BankFrame:IsShown() then
        panel:SetPoint("TOPLEFT", BankFrame, "TOPRIGHT", 4, 0)
    else
        panel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -120)
    end
end

local function CreatePanel()
    if panel then return end
    panel = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    panel:SetWidth(PANEL_WIDTH)
    panel:SetFrameStrata("DIALOG")
    UI.Style(panel, "floating", "borderGold")
    UI.GameFrame(panel)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        GoldsmithDB.ui2.bankPanel = { x = self:GetLeft(), y = self:GetTop() - UIParent:GetTop() }
        Place()
    end)
    panel:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(panel, function(_, root)
                root:CreateTitle("Goldsmith")
                root:CreateButton("Put it back by the bank", function()
                    GoldsmithDB.ui2.bankPanel = nil
                    Place()
                end)
            end)
        end
    end)
    UI.SetTooltip(panel, function(tooltip)
        tooltip:AddLine("Goldsmith", 1, 1, 1)
        tooltip:AddLine((addon.isForever and "What your queue needs from the bank, and gear to disenchant."
            or "What your other characters' queues need from your bags, and what yours needs in them.") .. " Drag to move it. Right-click to put it back.",
            0.6, 0.6, 0.6, true)
    end)

    panel.title = UI.Text(panel, "label", "gold")
    panel.title:SetPoint("TOPLEFT", 10, panel.titleY)
    panel.title:SetText("GOLDSMITH: BANK")
    panel.move = UI.MoveIcon(panel)
    panel.list = UI.Text(panel, "small", "text")
    panel.list:SetJustifyH("LEFT")
    panel.list:SetWordWrap(true)
    panel.list:SetPoint("TOPLEFT", 10, -30)
    panel.list:SetWidth(PANEL_WIDTH - 20)
    panel.button = UI.Button(panel, "Take all", PANEL_WIDTH - 20, 26, function()
        if not panel.items or #panel.items == 0 then return end
        TakeAll(panel.items)
    end)
    UI.SetTooltip(panel.button, function(tooltip)
        tooltip:AddLine("Take all", 1, 1, 1)
        tooltip:AddLine(addon.isForever and "Moves these into your bags: just what the queue needs, splitting stacks."
            or "Moves these into your bags: milling, prospecting and crushing only use what's there.",
            0.6, 0.6, 0.6, true)
    end, UI.TooltipSide)
    -- Retail: for other characters, in the same place as the greens below
    panel.put = UI.Text(panel, "small", "text")
    panel.put:SetJustifyH("LEFT")
    panel.put:SetWordWrap(true)
    panel.put:SetWidth(PANEL_WIDTH - 20)
    panel.putButton = UI.Button(panel, "", PANEL_WIDTH - 20, 26, function() PutAll() end)
    UI.SetTooltip(panel.putButton, function(tooltip)
        tooltip:AddLine("Put in the warband bank", 1, 1, 1)
        tooltip:AddLine("Moves just what they need. They craft with it from there.", 0.6, 0.6, 0.6, true)
    end, UI.TooltipSide)
    -- Greens to disenchant: their own button, as they're not for the queue
    panel.gear = UI.Text(panel, "small", "text")
    panel.gear:SetJustifyH("LEFT")
    panel.gear:SetWordWrap(true)
    panel.gear:SetWidth(PANEL_WIDTH - 20)
    panel.gearButton = UI.Button(panel, "", PANEL_WIDTH - 20, 26, function()
        if panel.gearItems and #panel.gearItems > 0 then TakeAll(panel.gearItems) end
    end)
    UI.SetTooltip(panel.gearButton, function(tooltip)
        tooltip:AddLine("Take out to disenchant", 1, 1, 1)
        tooltip:AddLine(panel.gearFor and "Then mail them to " .. panel.gearFor .. ": Goldsmith's panel at the mailbox does it."
            or "Moves these into your bags.", 0.8, 0.8, 0.8, true)
        addon:Explain(tooltip, "To leave one here: take it out, then right-click it in /gsm de.", 0.6, 0.6, 0.6, true)
    end, UI.TooltipSide)
end

local function TierIcon(itemID)
    local tier, tierCount = addon:GetItemTier(itemID)
    return tier and (addon:TierIconText(tier, tierCount) .. " ") or ""
end

Update = function()
    if not panel then return end
    if not bankOpen then
        panel:Hide()
        return
    end
    local retail = not addon.isForever
    -- While moving them on retail, the lists stay as they were
    local keep = retail and taking and panel.items
    local items = keep or addon:QueueFromBank(addon:BuildQueue(addon.charKey))
    local puts = keep and panel.puts or retail and ForWarband() or {}
    panel.items, panel.puts = items, puts
    local gear, who = {}, nil
    if not retail then gear, who = addon:DisenchantInBank() end
    -- One the queue needs is the queue's
    for i = #gear, 1, -1 do
        gear[i].unbound = who ~= nil
        for _, it in ipairs(items) do
            if gear[i] and it.itemID == gear[i].itemID then table.remove(gear, i) end
        end
    end
    panel.gearItems, panel.gearFor = gear, who and addon.QueueCharName(who) or nil
    if #items == 0 and #gear == 0 and #puts == 0 and not hadItems then
        panel:Hide()
        return
    end
    hadItems = true
    Place()
    local lines = {}
    if #items == 0 and #gear == 0 and #puts == 0 then
        table.insert(lines, addon:Colorize(did == "put" and "All in the warband bank." or "All in your bags.", "profit"))
    elseif #items > 0 then
        table.insert(lines, addon:Colorize(retail and "To mill or prospect here:" or "For your queue:", "muted"))
        for _, it in ipairs(items) do table.insert(lines, it.quantity .. " " .. TierIcon(it.itemID) .. it.name) end
    end
    panel.list:SetText(table.concat(lines, "\n"))
    local y = 30 + (#lines > 0 and math.max(panel.list:GetStringHeight(), LINE_HEIGHT) + 8 or 0)
    if #items > 0 then
        panel.button:SetLabel(taking and did == "take" and "Taking..." or "Take all")
        panel.button:ClearAllPoints()
        panel.button:SetPoint("TOPLEFT", 10, -y)
        panel.button:Show()
        y = y + 26 + 10
    else
        panel.button:Hide()
    end
    panel.put:SetShown(#puts > 0)
    panel.putButton:SetShown(#puts > 0)
    if #puts > 0 then
        local list = { addon:Colorize("For your other characters' queues:", "muted") }
        for _, it in ipairs(puts) do table.insert(list, it.quantity .. " " .. TierIcon(it.itemID) .. it.name) end
        panel.put:SetText(table.concat(list, "\n"))
        panel.put:ClearAllPoints()
        panel.put:SetPoint("TOPLEFT", 10, -y)
        y = y + math.max(panel.put:GetStringHeight(), LINE_HEIGHT) + 8
        panel.putButton:SetLabel(taking and did == "put" and "Putting in..." or "Put in the warband bank")
        panel.putButton:ClearAllPoints()
        panel.putButton:SetPoint("TOPLEFT", 10, -y)
        y = y + 26 + 10
    end
    panel.gear:SetShown(#gear > 0)
    panel.gearButton:SetShown(#gear > 0)
    if #gear > 0 then
        local list, n = { addon:Colorize("To disenchant:", "muted") }, 0
        for i, it in ipairs(gear) do
            n = n + it.quantity
            if i <= GEAR_LINES then table.insert(list, it.quantity .. " " .. it.name) end
        end
        if #gear > GEAR_LINES then table.insert(list, string.format("and %d more kinds", #gear - GEAR_LINES)) end
        panel.gear:SetText(table.concat(list, "\n"))
        panel.gear:ClearAllPoints()
        panel.gear:SetPoint("TOPLEFT", 10, -y)
        y = y + math.max(panel.gear:GetStringHeight(), LINE_HEIGHT) + 8
        panel.gearButton:SetLabel(taking and "Taking..." or string.format("Take %d to disenchant", n))
        panel.gearButton:ClearAllPoints()
        panel.gearButton:SetPoint("TOPLEFT", 10, -y)
        y = y + 26 + 10
    end
    panel:SetHeight(y)
    panel:Show()
end

-- A short wait groups bursts of bag updates
local pending = false
local function UpdateSoon()
    if pending then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        Update()
    end)
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_UPDATE_DELAYED" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event)
    if event == "BANKFRAME_OPENED" then
        CreatePanel()
        bankOpen, taking, did, hadItems = true, nil, nil, false
        -- The bank's slots can be read a moment after it opens
        C_Timer.After(0.3, Update)
        -- And again once your stock is counted, a second after opening
        if not addon.isForever then C_Timer.After(SETTLE, Update) end
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen, taking = false, nil
        if panel then panel:Hide() end
    elseif bankOpen and not taking then
        UpdateSoon()
    end
end)

_G.Goldsmith = addon
