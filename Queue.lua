local addon = _G.Goldsmith or {}
local UI = addon.UI

-- Craft queue
--
-- Each character has a queue of crafts: what to make, how many, which
-- tier, with or without concentration. Add from the plan screen ("Add to
-- queue") or by right-clicking a craft on the Crafts tab. Salvage goes in
-- as batches ("prospect 1,000 Umbral Tin Ore"): right-click a salvage row.
-- The queue is planned as a whole: each entry uses what's left of your
-- materials after the ones above it, and one Auctionator list covers
-- everything to buy. Then "Craft next" (the Queue tab, a panel by the
-- profession window, or a key) does one step per press: mill, make the
-- materials, then the craft, going through the queue in order, starting
-- with the profession that's open. A craft leaves the queue once enough are
-- made (counted from craft results, so multicraft extras count); a batch
-- once that many items are salvaged.
--
-- Saved in GoldsmithDB.queues[charKey] = list of { recipeID, quantity,
-- made, tier, concentrate, added } for crafts, or { salvageID, quantity
-- (items to salvage), made, added } for salvage batches. A crafting order
-- (patron orders: user, 2026-10-23, "queue up all the mats i need") is a
-- craft with orderID, provided ({ [itemID] = qty } the customer gives),
-- customer, commission, rewardsValue and expires: shopping only, crafted
-- in the game's order window, and off the queue once crafted.
-- A stock-up ({ stockID = the material, quantity, made = bought so far,
-- added }, from Cheap materials: user, 2026-10-23) is shopping only: Buy
-- next buys it on top of what the crafts need, and it's off the queue once
-- that many are bought.
-- The panel's position: GoldsmithDB.ui2.queuePanel = { x, y } from the
-- profession window's top left (nil: under it, right edges lined up).

local AH_CUT = 0.05
local PANEL_WIDTH = 280
local PANEL_LINES = 8
local LINE_HEIGHT = 16
-- Where to go first (QueueStops), under the list: each stop on a line,
-- then the vendor and where, then one item per line (user, 2026-12-27:
-- one line per stop was cut off and unreadable)
local STOP_LINES = 16
local STOP_ITEMS = 4 -- items listed per stop; the rest as "and N more"
local STOP_INDENT = 10
local SetUseItem -- the use-item button (below), called from the panel above it
local DEFAULT_BATCH = 500

local function Queue(charKey, create)
    GoldsmithDB.queues = GoldsmithDB.queues or {}
    local q = GoldsmithDB.queues[charKey]
    if not q and create then
        q = {}
        GoldsmithDB.queues[charKey] = q
    end
    return q
end

local function CharName(charKey)
    local c = GoldsmithDB.characters[charKey]
    return (c and c.name) or (charKey and charKey:match("^[^%-]+")) or "?"
end
addon.QueueCharName = CharName

local UpdateSoon -- defined below
local othersCache -- other queues' needs (ForOthers, below)

local function Changed()
    UpdateSoon()
    -- Buy next at the AH lists what the queue needs (user, 2026-10-19: a
    -- craft added with the AH open didn't show until it was reopened)
    if addon.ShopQueueChanged then addon.ShopQueueChanged() end
    if addon.VendorQueueChanged then addon.VendorQueueChanged() end
    -- Only what's worked out from the queue starts over (Shop.lua's other
    -- queues and mail plans); the queue itself is planned fresh each time.
    -- Emptying every cache reloaded the Characters tab for each craft
    -- queued from a to-do, though no to-do reads the queue (2026-11-03).
    if addon.ShopQueueCachesChanged then addon.ShopQueueCachesChanged() end
    if othersCache then othersCache:Clear() end
    if addon.Redraw then addon.Redraw() end
end

-- A queue entry changed in place (its choices, from the plan)
function addon:QueueEntryChanged()
    Changed()
end

function addon:GetQueue(charKey)
    return Queue(charKey) or {}
end

-- Characters with something queued, you first
function addon:GetQueuedCharacters()
    local keys = {}
    for key, entries in pairs(GoldsmithDB.queues or {}) do
        if #entries > 0 and key ~= addon.charKey then table.insert(keys, key) end
    end
    table.sort(keys)
    table.insert(keys, 1, addon.charKey)
    return keys
end

-- mix: an entry made with a set mix of material qualities (its
-- description), for a concentration split's other mix: the same item and
-- quality as the main entry, with the concentration left after it (user,
-- 2026-10-19: "it doesn't let me add the same item to the queue of a
-- different mix"). Entries without one pick their mix as they're planned.
local function Same(e, recipeID, tier, concentrate, salvageID, mix)
    if salvageID then return e.salvageID == salvageID end
    return e.recipeID ~= nil and e.recipeID == recipeID and e.tier == tier and not e.orderID
        and (e.concentrate == true) == (concentrate == true) and e.mix == mix
end

-- The queued craft (recipe, tier, concentration, set mix) or salvage
-- batch (salvageID = the item salvaged), or nil
function addon:FindQueueEntry(charKey, recipeID, tier, concentrate, salvageID, mix)
    for _, e in ipairs(Queue(charKey) or {}) do
        if Same(e, recipeID, tier, concentrate, salvageID, mix) then return e end
    end
end

-- Queues `quantity` of a craft, or, if it's already queued the same way,
-- sets it to make `quantity` more from now. Returns true when it was
-- already queued.
function addon:AddToQueue(charKey, recipeID, quantity, tier, concentrate, mix)
    local e = addon:FindQueueEntry(charKey, recipeID, tier, concentrate, nil, mix)
    if e then
        -- Queued again (the plan screen, a suggestion): its own pick of mix
        -- now, not an earlier suggestion's (QueueSuggestion sets it again)
        e.quantity, e.made, e.prefMix = quantity, 0, nil
    else
        table.insert(Queue(charKey, true), { recipeID = recipeID, quantity = quantity, made = 0, tier = tier,
                                             concentrate = concentrate == true, mix = mix, added = time() })
    end
    Changed()
    return e ~= nil
end

-- A suggestion queued straight from its line (right-click on the
-- Characters tab's to-do or the Overview's Do this next; user, 2026-10-19:
-- "less clicks once i know i can trust goldsmith"): `crafts` crafts, or
-- `items` when the suggestion counts items, queued as the items those
-- crafts are sure to make, the way the plan's Add to queue does.
-- prefMix: the mix the suggestion was planned with, for its first line
-- (a split's other mix is `mix`, which also tells the entries apart). The
-- concentration plan fits a day's concentration with its picks; queued
-- without one, the queue picked all silver (it "uses materials you have")
-- and needed 693 with 586 (Gloaming Alloy) and 599 with 450 (Lightfused
-- Mana Potion; user, 2026-10-24: "why are we recommending something we
-- can't craft?"). The queue uses it while the game still offers it.
function addon:QueueSuggestion(charKey, recipe, tier, concentrate, crafts, items, mix, prefMix)
    local quantity = items or addon:WithCharacter(charKey, addon.ItemsForCrafts, addon, recipe, crafts)
    quantity = math.max(math.floor(quantity + 0.0001), 1)
    local updated = addon:AddToQueue(charKey, recipe.recipeID, quantity, tier, concentrate == true, mix)
    local e = addon:FindQueueEntry(charKey, recipe.recipeID, tier, concentrate == true, nil, mix)
    if e and not mix then e.prefMix = prefMix end
    addon:Notify("info", "%s %d %s %s %s's queue.", updated and "Set" or "Added", quantity, recipe.outputName,
        updated and "in" or "to", CharName(charKey))
    if addon.RefreshWindow then addon.RefreshWindow() end
end

-- Same for a salvage batch: `quantity` items to salvage
function addon:AddSalvageToQueue(charKey, itemID, quantity)
    local e = addon:FindQueueEntry(charKey, nil, nil, nil, itemID)
    if e then
        e.quantity, e.made = quantity, 0
    else
        table.insert(Queue(charKey, true), { salvageID = itemID, quantity = quantity, made = 0, added = time() })
    end
    GoldsmithDB.ui2.salvageBatch = GoldsmithDB.ui2.salvageBatch or {}
    GoldsmithDB.ui2.salvageBatch[itemID] = quantity
    Changed()
    return e ~= nil
end

-- Stocking up on a material: buys `quantity` of it (set again if it's
-- already queued)
function addon:FindStockEntry(charKey, itemID)
    for _, e in ipairs(Queue(charKey) or {}) do
        if e.stockID == itemID then return e end
    end
end

function addon:AddStockToQueue(charKey, itemID, quantity, name)
    local e = addon:FindStockEntry(charKey, itemID)
    if e then
        e.quantity, e.made = quantity, 0
    else
        table.insert(Queue(charKey, true), { stockID = itemID, quantity = quantity, made = 0, name = name, added = time() })
    end
    Changed()
    addon:Notify("info", "Stocking up%s: %d %s.",
        charKey ~= addon.charKey and (" for " .. CharName(charKey)) or "", quantity, name or "items")
    return e ~= nil
end

-- Asks how many to stock up on (suggested: `quantity`), then queues it
-- (the salvage popup's PopupBox is further down)
local function StockBox(popup)
    return popup.GetEditBox and popup:GetEditBox() or popup.editBox
end

-- What buying n of it costs: the listings walked with a fresh search, else
-- today's price for each
local function StockCost(itemID, n)
    if not n or n <= 0 then return nil end
    local unit = addon:GetLiveBuyCost(itemID, n) or addon:GetMarketPrice(itemID, true)
    return unit and unit * n
end

-- The question with what the amount typed costs, kept up as you type
-- (user, 2026-10-23: "so i know how much 100 would cost before clicking ok")
local function StockPrompt(popup, data)
    data = data or popup.data
    if not data then return end
    local n = tonumber(StockBox(popup):GetText())
    local cost = n and StockCost(data.itemID, n)
    local text = data.question .. "\n\n" .. (cost and string.format("About %s for %d", addon:FormatMoney(cost), n) or " ")
    local fs = (popup.GetTextFontString and popup:GetTextFontString()) or popup.Text or popup.text
    if fs and fs.SetText then fs:SetText(text) end
    if StaticPopup_Resize then pcall(StaticPopup_Resize, popup, popup.which) end
end

local function AcceptStock(popup, data)
    data = data or popup.data
    local n = tonumber(StockBox(popup):GetText())
    if data and n and n > 0 then addon:AddStockToQueue(data.charKey, data.itemID, n, data.name) end
end

StaticPopupDialogs["GOLDSMITH_STOCK_UP"] = {
    text = "%s",
    button1 = OKAY or "OK",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    OnShow = function(self, data)
        data = data or self.data
        local box = StockBox(self)
        box:SetNumeric(true)
        box:SetText(tostring(data and data.quantity or 1))
        box:HighlightText()
        box:SetFocus()
        StockPrompt(self, data)
    end,
    EditBoxOnTextChanged = function(box, data)
        StockPrompt(box:GetParent(), data)
    end,
    OnAccept = AcceptStock,
    EditBoxOnEnterPressed = function(box, data)
        local popup = box:GetParent()
        AcceptStock(popup, data)
        popup:Hide()
    end,
    EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function addon:AskStockUp(charKey, itemID, name, quantity)
    local question = string.format("How many %s to stock up on? (Buy next buys them for %s)", name or "items", CharName(charKey))
    StaticPopup_Show("GOLDSMITH_STOCK_UP", question, nil,
        { charKey = charKey, itemID = itemID, name = name, quantity = quantity, question = question })
end

-- How many of a material your queue still has to buy to stock up
function addon:QueuedStock(itemID)
    local e = addon:FindStockEntry(addon.charKey, itemID)
    return e and math.max(e.quantity - (e.made or 0), 0) or 0
end

-- Asks how many to salvage, then queues the batch
local function PopupBox(popup)
    return popup.GetEditBox and popup:GetEditBox() or popup.editBox
end

local function AcceptBatch(popup, data)
    data = data or popup.data
    local n = tonumber(PopupBox(popup):GetText())
    if data and n and n > 0 then
        addon:AddSalvageToQueue(data.charKey, data.itemID, n)
        addon:Notify("info", "Queued: %s %d %s for %s.", data.verb, n, data.name, CharName(data.charKey))
    end
end

StaticPopupDialogs["GOLDSMITH_SALVAGE_BATCH"] = {
    text = "%s",
    button1 = OKAY or "OK",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    OnShow = function(self, data)
        data = data or self.data
        local box = PopupBox(self)
        box:SetNumeric(true)
        box:SetText(tostring(data and data.quantity or DEFAULT_BATCH))
        box:HighlightText()
        box:SetFocus()
    end,
    OnAccept = AcceptBatch,
    EditBoxOnEnterPressed = function(box, data)
        local popup = box:GetParent()
        AcceptBatch(popup, data)
        popup:Hide()
    end,
    EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function addon:AskSalvageBatch(charKey, itemID, name, verb)
    local queued = addon:FindQueueEntry(charKey, nil, nil, nil, itemID)
    local remembered = GoldsmithDB.ui2.salvageBatch and GoldsmithDB.ui2.salvageBatch[itemID]
    local quantity = queued and math.max(queued.quantity - (queued.made or 0), 1) or remembered or DEFAULT_BATCH
    StaticPopup_Show("GOLDSMITH_SALVAGE_BATCH",
        string.format("How many %s to %s? (for %s)", name, (verb or "salvage"):lower(), CharName(charKey)), nil,
        { charKey = charKey, itemID = itemID, name = name, verb = verb or "Salvage", quantity = quantity })
end

-- Asks how many of a craft to queue, from the Crafts tab's right-click,
-- so a number other than the Make column's doesn't need a trip through
-- the plan and back (user, 2026-11-18: "you will be going back to queue
-- up more things"). Counts items, as the menu's Add 3 does.
local function AcceptQueueCount(popup, data)
    data = data or popup.data
    local n = tonumber(PopupBox(popup):GetText())
    if not (data and n and n > 0) then return end
    local updated = addon:AddToQueue(data.charKey, data.recipeID, n, data.tier, data.concentrate)
    addon:Notify("info", "%s %d %s %s %s's queue.", updated and "Set" or "Added", n, data.name,
        updated and "in" or "to", CharName(data.charKey))
    if addon.RefreshWindow then addon.RefreshWindow() end
end

StaticPopupDialogs["GOLDSMITH_QUEUE_COUNT"] = {
    text = "%s",
    button1 = OKAY or "OK",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    OnShow = function(self, data)
        data = data or self.data
        local box = PopupBox(self)
        box:SetNumeric(true)
        box:SetText(tostring(data and data.quantity or 1))
        box:HighlightText()
        box:SetFocus()
    end,
    OnAccept = AcceptQueueCount,
    EditBoxOnEnterPressed = function(box, data)
        local popup = box:GetParent()
        AcceptQueueCount(popup, data)
        popup:Hide()
    end,
    EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- quantity: what the box starts at (what's left to make when it's
-- queued, else the menu's number)
function addon:AskQueueCount(charKey, recipe, tier, concentrate, quantity)
    local queued = addon:FindQueueEntry(charKey, recipe.recipeID, tier, concentrate)
    if queued then quantity = math.max(queued.quantity - (queued.made or 0), 1) end
    StaticPopup_Show("GOLDSMITH_QUEUE_COUNT",
        string.format("How many %s to queue? (for %s)", recipe.outputName, CharName(charKey)), nil,
        { charKey = charKey, recipeID = recipe.recipeID, name = recipe.outputName, tier = tier,
          concentrate = concentrate, quantity = quantity })
end

-- A crafting order from the game's order window (OrderCost.lua's Add to
-- queue): preview is its GetOrderPreview (provided, commission, rewards)
function addon:AddOrderToQueue(order, preview)
    local recipeID = type(order) == "table" and order.spellID
    local recipe = recipeID and GoldsmithDB.recipes[recipeID]
    if not recipe then
        addon:Notify("info", "Goldsmith hasn't read this recipe yet. Find it in your profession window once, then try again.")
        return
    end
    if addon:FindOrderEntry(order.orderID) then
        addon:Notify("info", "That order is already in the queue.")
        return
    end
    local expires = tonumber(order.expirationTime)
    table.insert(Queue(addon.charKey, true), {
        orderID = order.orderID, recipeID = recipeID, quantity = 1, made = 0,
        -- An order that asks for a quality: planned to reach it
        tier = (order.minQuality or 0) > 1 and order.minQuality or nil, concentrate = false,
        provided = preview and preview.provided or {}, customer = order.customerName,
        commission = preview and preview.commission or 0, rewardsValue = preview and preview.rewardsValue or 0,
        expires = expires and expires > time() and expires or nil, added = time(),
    })
    Changed()
    addon:Notify("info", "Queued the order for %s.", recipe.outputName)
end

-- A crafting order for this recipe in this character's queue, or nil
function addon:QueuedOrderFor(recipeID)
    for _, e in ipairs(Queue(addon.charKey) or {}) do
        if e.orderID and e.recipeID == recipeID then return e end
    end
end

-- This character's queue entry for a crafting order, or nil
function addon:FindOrderEntry(orderID)
    if not orderID then return nil end
    for _, e in ipairs(Queue(addon.charKey) or {}) do
        if e.orderID == orderID then return e end
    end
end

local function RemoveOrder(orderID, why)
    local q = Queue(addon.charKey)
    for i, e in ipairs(q or {}) do
        if e.orderID == orderID then
            table.remove(q, i)
            local recipe = GoldsmithDB.recipes[e.recipeID]
            addon:Notify("info", "Queue: the order for %s, %s.", recipe and recipe.outputName or "an item", why)
            Changed()
            return
        end
    end
end

-- An order's recipe without what the customer provides: those slots
-- (or that much of them) aren't yours to buy
local function OrderRecipe(recipe, provided)
    if not (provided and next(provided)) then return recipe end
    local copy, left = {}, {}
    for k, v in pairs(recipe) do copy[k] = v end
    for id, qty in pairs(provided) do left[id] = qty end
    copy.reagents = {}
    for _, slot in ipairs(recipe.reagents or {}) do
        local qty = slot.quantity or 0
        for _, id in ipairs(slot.itemIDs or {}) do
            local take = math.min(left[id] or 0, qty)
            if take > 0 then left[id], qty = left[id] - take, qty - take end
        end
        if qty > 0 then
            local s = {}
            for k, v in pairs(slot) do s[k] = v end
            s.quantity = qty
            table.insert(copy.reagents, s)
        end
    end
    return copy
end
-- For the plan screen of a queued order (Crafts.lua)
function addon:OrderRecipe(recipe, provided) return OrderRecipe(recipe, provided) end

function addon:RemoveQueueEntry(charKey, entry)
    local q = Queue(charKey) or {}
    for i, e in ipairs(q) do
        if e == entry then table.remove(q, i) break end
    end
    Changed()
end

-- delta -1 moves it up, 1 down
function addon:MoveQueueEntry(charKey, entry, delta)
    local q = Queue(charKey) or {}
    for i, e in ipairs(q) do
        local j = i + delta
        if e == entry and q[j] then
            q[i], q[j] = q[j], q[i]
            break
        end
    end
    Changed()
end

function addon:ClearQueue(charKey)
    if GoldsmithDB.queues then GoldsmithDB.queues[charKey] = nil end
    Changed()
end

-- Counts toward the first matching entry on this character; it leaves
-- the queue once its quantity is reached
local function Progress(match, quantity, describe, finished)
    local q = Queue(addon.charKey)
    if not q then return end
    for i, e in ipairs(q) do
        if match(e) then
            e.made = (e.made or 0) + (quantity or 0)
            local done = e.made >= e.quantity or (finished and finished(e))
            if done then
                table.remove(q, i)
                addon:Notify("info", "Queue: %s, done.", describe(e))
                -- Said as the last entry did it: a queue of stock-ups said
                -- "everything's crafted" (user, 2026-10-23)
                if #q == 0 then
                    local word = (e.stockID and "bought") or (e.salvageID and "salvaged") or "crafted"
                    addon:Notify("info", "Queue: everything's %s.", word)
                end
            end
            Changed()
            return e, done
        end
    end
end

-- A craft finished (Pricing.lua's craft result; not order crafts, which
-- go to the customer). itemID is what it made: a different quality than
-- the entry's tier doesn't count toward it (silver made by hand isn't the
-- gold queued). Recipes without tiers, gear (one item for every tier) or
-- tiers not read yet match on the recipe alone.
function addon:QueueCrafted(recipeID, quantity, itemID)
    -- Made by Craft next as a material for another entry (Crafts.lua)
    local step = addon.materialStep
    if step and step.recipeID == recipeID and GetTime() < step.untilTime then return end
    local madeTier
    local td = addon.char.tierData and addon.char.tierData[recipeID]
    for tier, out in pairs(td and td.outputs or {}) do
        if out.itemID == itemID then
            if madeTier then madeTier = nil break end -- gear: same item every tier
            madeTier = tier
        end
    end
    Progress(function(e)
        return e.recipeID == recipeID and not e.orderID and (not e.tier or not madeTier or e.tier == madeTier)
    end, quantity, function(e)
        local recipe = GoldsmithDB.recipes[recipeID]
        return string.format("made %d %s", e.made, recipe and recipe.outputName or "items")
    end)
end

-- Bought at the AH (Core.lua, every purchase, Buy next or not): counts
-- toward a stock-up of it
function addon:QueueBought(itemID, quantity)
    if not itemID then return end
    Progress(function(x) return x.stockID == itemID end, quantity, function(e)
        return string.format("stocked up on %d %s", e.made, e.name or C_Item.GetItemNameByID(itemID) or "items")
    end)
end

-- Items used up by salvaging (Milling.lua, as bags change)
-- A batch is done once what's left of it is under one cast and you hold
-- under one cast: resourcefulness saves items, so 500 Tranquility Bloom
-- ended with a few that can't be milled and no "done" (user, 2026-10-21)
-- gained: what came out with them ({ [itemID] = qty }), kept on the entry
-- for the "Mill complete" notice (CraftDone.lua). Pigment can arrive a
-- moment after the last herbs go, so a batch just done still takes it.
local salvageDone = {} -- [itemID] = { entry, at }
function addon:QueueSalvaged(itemID, used, gained)
    local record = GoldsmithDB.milling and GoldsmithDB.milling[itemID]
    local perCast = record and record.perCast or 1
    local e, done
    if used > 0 then
        e, done = Progress(function(x) return x.salvageID == itemID end, used, function(x)
            return string.format("salvaged %d %s", x.made, C_Item.GetItemNameByID(itemID) or "items")
        end, function(x)
            return perCast > 1 and x.quantity - x.made < perCast
                and (C_Item.GetItemCount(itemID) or 0) < perCast
        end)
    end
    if not e then
        local recent = salvageDone[itemID]
        if recent and GetTime() - recent.at < 10 then e = recent.entry end
    end
    if e and gained then
        e.got = e.got or {}
        for id, qty in pairs(gained) do e.got[id] = (e.got[id] or 0) + qty end
    end
    if done then
        salvageDone[itemID] = { entry = e, at = GetTime() }
        C_Timer.After(2, function()
            if addon.ShowSalvageDone then addon:ShowSalvageDone(itemID, e) end
        end)
    end
end

-- Planning

local function Merge(map, entry)
    local m = map[entry.itemID]
    if not m then
        m = { itemID = entry.itemID, name = entry.name, quantity = 0, cost = 0, unit = entry.unit,
              qualityTier = entry.qualityTier, tierCount = entry.tierCount }
        map[entry.itemID] = m
    end
    m.neutral = m.neutral or entry.neutral
    m.quantity = m.quantity + entry.quantity
    m.cost = m.cost + (entry.cost or 0)
    m.live = m.live or entry.live
    m.short = m.short or entry.short
end

local function Sorted(map)
    local list = {}
    for _, m in pairs(map) do table.insert(list, m) end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

-- A salvage batch as a plan: buy what you don't have of the input; cost,
-- worth and profit from the salvage row's yields (GetSalvageRows), scaled
-- to the batch. Resourcefulness stretches the input, so the batch gets
-- through more salvages than items ÷ items per salvage.
local function SalvagePlan(row, salvageRows, useOnHand, pool)
    local itemID, remaining = row.entry.salvageID, row.remaining
    local found = salvageRows[itemID]
    local s = found and found.salvage
    local name = (s and s.inputName) or addon:KnownItemName(itemID)
    row.verb = found and found.recipe.outputName:match("^(%S+)") or "Salvage"
    row.inputName = name
    row.recipe = { outputName = row.verb .. " " .. name,
                   profession = found and found.recipe.profession or (GoldsmithDB.milling[itemID] or {}).profession }
    row.salvageRow = found

    local have = 0
    if useOnHand then
        -- Bought with Buy next and still in the mailbox counts too: a mill
        -- batch kept asking for the 494 herbs just bought (user, 2026-10-21)
        local held = addon:GetOnHand(itemID)
        have = math.max(held - (pool[itemID] or 0), 0)
        have = math.min(have, remaining)
        pool[itemID] = (pool[itemID] or 0) + have
        addon:NoteSalvaged(pool, itemID, have)
    end
    local perCast = s and s.perCast or 1
    local casts = remaining / math.max(s and s.inputPerCast or perCast, 0.01)
    local plan = { salvage = true, crafts = math.ceil(remaining / perCast - 0.0001), casts = casts, have = have,
                   buyAH = {}, buyVendor = {}, cost = 0, complete = false, outputs = {} }
    local unit = s and s.unitPrice
    if unit then
        plan.cost = unit * remaining
        if remaining > have then
            -- With a fresh search, walk the listings for all of it, as a
            -- craft's plan does: 160 Malleable Root was planned at the
            -- lowest 14.93g with 31 listed there (user, 2026-10-23)
            local qty = remaining - have
            local live, enough = addon:GetLiveBuyCost(itemID, qty)
            table.insert(plan.buyAH, { itemID = itemID, name = name, quantity = qty, unit = live or unit,
                                       cost = (live or unit) * qty, live = live and true or nil,
                                       short = live and not enough or nil })
        end
    end
    if found and found.info.price and unit then
        plan.revenue = found.info.price * (1 - AH_CUT) * casts
        plan.profit = plan.revenue - plan.cost
        plan.complete = not found.info.partial
    end
    for _, o in ipairs(s and s.outputs or {}) do
        table.insert(plan.outputs, { itemID = o.itemID, name = o.name, quantity = o.perCast * casts,
                                     value = o.unit and o.unit * o.perCast * casts })
    end
    return plan
end

-- A stock-up as a plan: all of it bought at the AH, on top of what the
-- crafts need (it doesn't take from what you hold). Not a cost of the
-- queue's crafts, so it's left out of the queue's cost and profit; Buy
-- next's spend includes it.
local function StockPlan(row)
    local itemID = row.entry.stockID
    local name = row.entry.name or addon:KnownItemName(itemID)
    row.recipe = { outputName = "Stock up: " .. name }
    row.stockName = name
    -- With a fresh search, the listings walked for all of it (SalvagePlan)
    local live, enough = addon:GetLiveBuyCost(itemID, row.remaining)
    local unit = live or addon:GetMarketPrice(itemID, true)
    local plan = { stock = true, crafts = 0, buyAH = {}, buyVendor = {}, cost = unit and unit * row.remaining or 0,
                   complete = unit ~= nil }
    table.insert(plan.buyAH, { itemID = itemID, name = name, quantity = row.remaining, unit = unit,
                               cost = unit and unit * row.remaining or 0, live = live and true or nil,
                               short = live and not enough or nil })
    return plan
end

-- One salvage batch planned on its own, for the mill planner on the Crafts
-- tab: SalvagePlan's plan plus row (verb, inputName, salvageRow) and what
-- a shopping list needs (recipe, quantity, listName, listKey)
function addon:BuildSalvagePlan(itemID, quantity, useOnHand)
    local salvageRows = {}
    for _, r in ipairs(addon:GetSalvageRows("All", {})) do salvageRows[r.itemID] = r end
    local row = { entry = { salvageID = itemID }, remaining = quantity }
    local plan = SalvagePlan(row, salvageRows, useOnHand, {})
    plan.row, plan.recipe, plan.quantity = row, row.recipe, quantity
    plan.listName = string.format("Goldsmith: %s x%d", row.recipe.outputName, quantity)
    plan.listKey = "salvage:" .. itemID
    return plan
end

-- Materials another character's queue has this one make (Planner.lua's
-- MakerElsewhere: the mage's Spider Belt planned its Iron Buckle on the
-- warrior, and the warrior's Goldsmith said nothing; user, 2026-11-22).
-- Not saved: worked out from their queue each time, less what this
-- character holds already (that only needs mailing: Shop.lua's MailJobs),
-- so a row is gone once made and theirs to count once mailed. Returns
-- entries shaped like saved ones, with forKey (whose queue it's for).
-- Their plans are kept per data change; the queue's own changes clear them.
local planningOthers = false
local function OtherQueueNeeds(key)
    othersCache = othersCache or addon:NewCache()
    local store = othersCache:Get()
    if store[key] == nil then
        planningOthers = true
        local ok, q = pcall(addon.BuildQueue, addon, key)
        planningOthers = false
        store[key] = ok and q and q.madeElsewhere or {}
    end
    return store[key]
end

local function ForOthers(charKey)
    local list = {}
    if planningOthers then return list end
    local c = GoldsmithDB.characters[charKey]
    local held = {}
    local function Held(itemID)
        if held[itemID] == nil then
            held[itemID] = charKey == addon.charKey and addon:CraftCount(itemID)
                or (c and c.stock and c.stock[itemID] or 0)
        end
        return held[itemID]
    end
    local keys = {}
    for key, entries in pairs(GoldsmithDB.queues or {}) do
        if key ~= charKey and #entries > 0 then table.insert(keys, key) end
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
        for _, m in ipairs(OtherQueueNeeds(key)) do
            if m.maker == charKey then
                local take = math.min(Held(m.itemID), m.quantity)
                held[m.itemID] = held[m.itemID] - take
                local quantity = math.ceil(m.quantity - take - 0.0001)
                if quantity > 0 then
                    table.insert(list, { recipeID = m.recipeID, quantity = quantity, made = 0, tier = m.tier,
                                         concentrate = m.concentrate, forKey = key })
                end
            end
        end
    end
    return list
end

-- Made here for other characters' queues (above), for notes that ask
-- whether this character has anything to do
function addon:QueueForOthers(charKey)
    return ForOthers(charKey or addon.charKey)
end

-- What a plan has made on other characters (MakerElsewhere's nodes),
-- added up by maker and recipe into `made`
local function CollectMadeElsewhere(plan, made, index)
    if not (plan and plan.nodes) or plan.salvage or plan.stock then return end
    for _, node in ipairs(addon.CollectPlanSteps(plan.nodes, {})) do
        local best = node.best
        if node.madeBy and best.recipe then
            local row = best.tierRow
            local tier, concentrate = row and row.tier, row and row.concentrate or nil
            local id = table.concat({ node.madeBy, best.recipe.recipeID, tostring(tier), tostring(concentrate) }, ":")
            local m = index[id]
            if not m then
                m = { maker = node.madeBy, recipeID = best.recipe.recipeID, itemID = node.itemID, name = node.name,
                      tier = tier, concentrate = concentrate, quantity = 0 }
                index[id] = m
                table.insert(made, m)
            end
            m.quantity = m.quantity + (node.craftItems or node.toGet)
        end
    end
end

-- The whole queue planned in order. Returns { charKey, mine, rows = { {
-- entry, recipe, remaining, p, tierInfo, plan, state } }, cost, revenue,
-- profit, complete, buyAH, buyVendor, spend, listName, listKey,
-- madeElsewhere }.
-- Another character's queue counts what they held at their last login
-- (Planner.lua's GetOnHand) and has no craft states.
-- Rows made here for another character's queue (ForOthers, entry.forKey)
-- come last: they shop and craft like the rest, but their cost and
-- profit are that queue's, not this one's.
-- madeElsewhere: { { maker, recipeID, itemID, name, tier, concentrate,
-- quantity } } this queue has other characters make.
function addon:BuildQueue(charKey)
    local mine = charKey == addon.charKey
    local useOnHand = true
    local pool = {}
    local q = { charKey = charKey, mine = mine, rows = {}, cost = 0, revenue = 0, profit = 0, complete = true,
                listName = "Goldsmith: Queue (" .. CharName(charKey) .. ")", listKey = "queue:" .. charKey }
    local ah, vendor = {}, {}
    -- Items bought only to stock up (not for any craft): Buy next doesn't
    -- weigh their price against the queue's profit (Shop.lua)
    local stockOnly = {}
    q.stockOnly = stockOnly
    local salvageRows
    -- Orders past their time are gone from the game too
    local entries = Queue(charKey) or {}
    for i = #entries, 1, -1 do
        local e = entries[i]
        if e.orderID and e.expires and e.expires <= time() then
            table.remove(entries, i)
            local recipe = GoldsmithDB.recipes[e.recipeID]
            addon:Notify("info", "Queue: the order for %s expired, so it's off the queue.",
                recipe and recipe.outputName or "an item")
        end
    end
    local all = {}
    for _, e in ipairs(entries) do table.insert(all, e) end
    for _, e in ipairs(ForOthers(charKey)) do table.insert(all, e) end
    local made, madeIndex = {}, {}
    for _, e in ipairs(all) do
        local row = { entry = e, remaining = math.max(e.quantity - (e.made or 0), 0) }
        local plan
        if e.stockID then
            if row.remaining > 0 then plan = StockPlan(row) end
        elseif e.salvageID and row.remaining > 0 then
            if not salvageRows then
                salvageRows = {}
                for _, r in ipairs(addon:GetSalvageRows("All", {})) do salvageRows[r.itemID] = r end
            end
            plan = addon:WithCharacter(charKey, SalvagePlan, row, salvageRows, useOnHand, pool)
            if mine then
                row.state = addon.SalvageState(e.salvageID, row.inputName, row.remaining, row.verb)
            end
        else
            row.recipe = e.recipeID and GoldsmithDB.recipes[e.recipeID]
            if row.recipe and row.remaining > 0 then
                row.p = { recipe = row.recipe, charKey = charKey, tier = e.tier, concentrate = e.concentrate }
                if e.orderID and e.tier then
                    -- An order's quality is a minimum: the lowest quality at
                    -- or above it that can be planned. Exactly 2 of 5 for a
                    -- Toolbox had no way to make it, so the entry had no
                    -- plan and Buy next bought nothing for it (user,
                    -- 2026-10-23). None readable: the plain recipe, rather
                    -- than shop for nothing.
                    local c = GoldsmithDB.characters[charKey]
                    local td = c and c.tierData and c.tierData[e.recipeID]
                    for tier = e.tier, math.max(td and td.qualities and #td.qualities or 0, e.tier) do
                        row.p.tier = tier
                        row.tierInfo = addon:WithCharacter(charKey, addon.FindTierInfo, row.p)
                        if row.tierInfo then break end
                    end
                    if not row.tierInfo then row.p.tier = nil end
                    -- Concentration when it reaches the quality for less and
                    -- you have it now: Potion of Devoured Dreams (quality 2)
                    -- was planned all gold at a 972g loss when silver with
                    -- 240 concentration made +58g (user, 2026-11-03)
                    local plain = row.tierInfo
                    if mine and plain and not plain.concentrate then
                        local want = { recipe = row.p.recipe, charKey = charKey, tier = row.p.tier, concentrate = true }
                        local conc = addon:WithCharacter(charKey, addon.FindTierInfo, want)
                        local have = addon:GetConcentration(row.recipe.profession, row.recipe)
                        if conc and conc.concentrate and conc.cost and plain.cost and conc.cost < plain.cost
                            and have and have >= (conc.concentration or math.huge) then
                            row.tierInfo, row.p.concentrate = conc, true
                        end
                    end
                else
                    row.tierInfo = addon:WithCharacter(charKey, addon.FindTierInfo, row.p)
                end
                if row.p.tier and not row.tierInfo then
                    -- The queued quality isn't among the recipe's ways to make
                    -- it right now (after a relog, before the profession's
                    -- data is read). Planning without a tier showed a silver
                    -- plan at a loss for a gold entry and would craft
                    -- whatever came out (2026-10-14): wait instead.
                    row.tierMissing = true
                    if mine then
                        row.state = { enabled = false, notes = {}, steps = {},
                            blockers = { "Open " .. (row.recipe.profession or "the profession")
                                .. " so Goldsmith can read this quality again." } }
                    end
                else
                    -- The mix the planner shows: what you hold, or your pick
                    if row.tierInfo then
                        -- A set mix (a split's other mix) while the game
                        -- still offers it, else the usual pick
                        local set = (e.mix or e.prefMix) and addon:MixByDescription(row.tierInfo, e.mix or e.prefMix)
                        row.tierInfo = set or addon:WithCharacter(charKey, addon.ChooseMix, addon, row.recipe,
                            row.tierInfo, row.remaining)
                    end
                    local planRecipe = e.orderID and OrderRecipe(row.recipe, e.provided) or row.recipe
                    plan = addon:WithChoices(e.choices, addon.WithCharacter, addon, charKey, addon.BuildPlan, addon,
                        planRecipe, row.remaining, useOnHand, row.tierInfo, pool)
                    if mine then row.state = addon.GetCraftState(row.p, row.tierInfo, plan) end
                    -- Queued while it made gold and a loss now (the price
                    -- fell): said on the row, and Craft next asks once before
                    -- making it (user, 2026-11-09: 2 Woolen Bags made at
                    -- -4s 39c each, queued when they sold for 15s). A craft
                    -- queued at a loss on purpose (skill, knowledge) never
                    -- made gold here, so it isn't flagged.
                    -- Judged on today's prices, as every decision is: on what
                    -- your materials cost you, Soul Cipher said "now -28s"
                    -- for inks made dearer than they sell for today, while
                    -- crafting them still beat selling them (+4.24g each;
                    -- user, 2026-11-13). The plan shows what yours cost.
                    -- Made for another queue: not sold, so no profit of its own
                    if e.forKey and plan then plan.revenue, plan.profit = nil, nil end
                    if plan and plan.revenue and plan.profit and not e.orderID then
                        local today = plan.profit
                        if plan.marketCost then today = plan.revenue - (plan.todayCost or plan.marketCost) end
                        if today > 0 and plan.complete then
                            e.wasProfitable, e.lossOk = true, nil
                        elseif today < 0 and e.wasProfitable then
                            row.turnedLoss = today
                        end
                    end
                    if e.orderID and plan then
                        -- What the order pays, not what the item sells for
                        plan.revenue = (e.commission or 0) + (e.rewardsValue or 0)
                        plan.profit = plan.revenue - plan.cost
                        -- The craft itself happens in the game's order
                        -- window; steps before it (materials to make) don't
                        local s = row.state
                        if s and s.final then
                            local missing = {}
                            for _, list in ipairs({ plan.buyAH or {}, plan.buyVendor or {} }) do
                                for _, item in ipairs(list) do
                                    table.insert(missing, item.quantity .. " " .. (item.name or ("item " .. item.itemID)))
                                end
                            end
                            row.state = { enabled = false, notes = {}, orderReady = #missing == 0,
                                blockers = { #missing > 0
                                    and string.format("Missing for the order: %s.", table.concat(missing, ", "))
                                    or "Everything's ready: craft it in the crafting orders window." } }
                        end
                    end
                end
                if row.tierMissing then q.complete = false end
            end
        end
        row.plan = plan
        if not e.forKey then CollectMadeElsewhere(plan, made, madeIndex) end
        if plan and plan.stock then
            for _, entry in ipairs(plan.buyAH) do
                Merge(ah, entry)
                stockOnly[entry.itemID] = stockOnly[entry.itemID] ~= false
            end
        elseif plan and e.forKey then
            -- Shopped here; its cost and profit are the other queue's
            for _, entry in ipairs(plan.buyAH) do
                stockOnly[entry.itemID] = false
                Merge(ah, entry)
            end
            for _, entry in ipairs(plan.buyVendor) do Merge(vendor, entry) end
        elseif plan then
            for _, entry in ipairs(plan.buyAH) do stockOnly[entry.itemID] = false end
            q.cost = q.cost + plan.cost
            if not plan.complete then q.complete = false end
            if plan.revenue then
                q.revenue = q.revenue + plan.revenue
                q.profit = q.profit + plan.profit
            else
                q.complete = false
            end
            for _, entry in ipairs(plan.buyAH) do Merge(ah, entry) end
            for _, entry in ipairs(plan.buyVendor) do Merge(vendor, entry) end
        end
        table.insert(q.rows, row)
    end
    -- A material made the same way for several entries (Bronze Bars for a
    -- knife and a breastplate): its step makes it for all of them at once,
    -- not 2 for one entry and 4 for the next (user, 2026-11-10). Each
    -- entry's toGet already leaves out what the ones above it use of your
    -- bags (the pool), so they add up to what's left to make.
    if mine then
        local totals = {}
        for _, row in ipairs(q.rows) do
            local plan = row.plan
            if plan and plan.nodes and not plan.salvage then
                for _, node in ipairs(addon.CollectPlanSteps(plan.nodes, {})) do
                    if node.itemID then
                        local key = addon.PlanStepKey(node)
                        totals[key] = (totals[key] or 0) + node.toGet
                    end
                end
            end
        end
        for _, row in ipairs(q.rows) do
            local s = row.state
            if s and s.stepKey and row.p and (totals[s.stepKey] or 0) > s.stepToGet + 0.0001 then
                row.state = addon.GetCraftState(row.p, row.tierInfo, row.plan, totals)
            end
        end
    end
    -- What every entry counts on from what you hold (QueueFromBank)
    q.pool = mine and pool or nil
    q.madeElsewhere = made
    q.buyAH, q.buyVendor = Sorted(ah), Sorted(vendor)
    -- For hovers: what the vendor panel buys for your whole queue
    if mine then addon.lastQueueVendor = q.buyVendor end
    q.spend = 0
    for _, entry in ipairs(q.buyAH) do q.spend = q.spend + entry.cost end
    return q
end

-- What the whole queue needs out of the bank: Forever crafts from your
-- bags only, and the Craft button only said "In the bank" for the entry it
-- was on, so the next entry's bank items took a second trip (user,
-- 2026-11-10: "i just didn't know"). From what every entry counts on of
-- what you hold (q.pool), less what's in your bags and mailbox. Returns
-- { { itemID, name, quantity } } by name (KnownItemName: "Bank: 3 item
-- 1705" until the game had loaded Lesser Moonstone; user, 2026-12-27).
-- Retail crafts from the bank, but mills, prospects and crushes from your
-- bags only: just what's salvaged (user, 2026-12-30: 140 Tranquility Bloom
-- put in the warband bank, and the button only said "In the bank").
function addon:QueueFromBank(q)
    local list = {}
    -- With the bank left out, nothing is counted from it to take out
    if not (q and q.mine and q.pool) or not addon:UsesBank(addon.charKey) then return list end
    for itemID, used in pairs(addon.isForever and q.pool or addon:SalvagedFrom(q.pool)) do
        if used > 0 then
            local all = C_Item.GetItemCount(itemID, true, false, true, true) or 0
            local bags = C_Item.GetItemCount(itemID) or 0
            local mail = addon.InMailCount and addon:InMailCount(itemID) or 0
            local take = math.min(all - bags, math.ceil(used - bags - mail - 0.0001))
            if take > 0 then
                table.insert(list, { itemID = itemID, quantity = take,
                    name = addon:KnownItemName(itemID) })
            end
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

-- Where to go before crafting (user, 2026-12-27: "make sure the user knows
-- they have to visit the bank or vendor"): the AH (and the neutral AH),
-- the mailbox, the bank, vendors: "i buy from the AH first because the
-- mailbox is usually by the bank anyways" (user, 2026-12-27). Each: { kind, label, items, vendor }, items
-- as { itemID, name, quantity }.
function addon:QueueStops(q)
    local stops = {}
    if not q then return stops end
    local own, neutral = {}, {}
    for _, e in ipairs(q.buyAH or {}) do table.insert(e.neutral and neutral or own, e) end
    if #own > 0 then table.insert(stops, { kind = "ah", label = "Buy on the AH", items = own }) end
    if #neutral > 0 then table.insert(stops, { kind = "neutral", label = "Buy at the neutral AH", items = neutral }) end
    -- Mail waiting for you that the queue uses
    local mail = {}
    for itemID, used in pairs(q.pool or {}) do
        local n = used > 0 and addon.InMailCount and addon:InMailCount(itemID) or 0
        if n > 0 then
            table.insert(mail, { itemID = itemID, quantity = math.min(n, math.ceil(used - 0.0001)),
                name = addon:KnownItemName(itemID) })
        end
    end
    if #mail > 0 then
        table.sort(mail, function(a, b) return a.name < b.name end)
        table.insert(stops, { kind = "mail", label = "Take from the mailbox", items = mail })
    end
    local bank = addon:QueueFromBank(q)
    if #bank > 0 then
        table.insert(stops, { kind = "bank", label = "Take from the bank", items = bank,
            bank = addon.BankFor and addon:BankFor() or nil })
    end
    -- Vendors: by the vendor you'd buy from (learned as you visit them)
    local byVendor, order, unknown = {}, {}, {}
    for _, e in ipairs(q.buyVendor or {}) do
        local v = addon.VendorFor and addon:VendorFor(e.itemID)
        if v then
            if not byVendor[v] then byVendor[v] = {} table.insert(order, v) end
            table.insert(byVendor[v], e)
        else
            table.insert(unknown, e)
        end
    end
    for _, v in ipairs(order) do
        table.insert(stops, { kind = "vendor", label = "Buy from a vendor", items = byVendor[v], vendor = v })
    end
    if #unknown > 0 then table.insert(stops, { kind = "vendor", label = "Buy from a vendor", items = unknown }) end
    return stops
end

-- The map pin on the next vendor the queue needs (Directions on). The
-- game holds one pin, so it's the first; opening that vendor takes it off
-- and closing it moves it to the next one still needed (Vendor.lua).
-- skipNpcID: the vendor just visited ("bank": the bank). The bank is a
-- stop too, once you've opened one (pinnedVendor "bank").
function addon:PinNextVendor(skipNpcID)
    if GoldsmithDB.ui2.stopDirections == false then return false end
    local q = addon:BuildQueue(addon.charKey)
    for _, stop in ipairs(addon:QueueStops(q)) do
        local v = stop.vendor or stop.bank
        local key = stop.vendor and v.npcID or "bank"
        if v and key ~= skipNpcID and addon:SetVendorWaypoint(v) then
            addon.pinnedVendor = key
            return true
        end
    end
    return false
end
function addon:ClearVendorPin()
    if not addon.pinnedVendor then return end
    addon.pinnedVendor = nil
    if C_Map and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
end

-- "4 Heavy Silken Thread", "20 Leaded Vial, 4 Fine Thread" for two (no
-- hover needed; user, 2026-12-27), "5 items" for more
function addon:StopItemsText(items)
    if #items <= 2 then
        local parts = {}
        for _, e in ipairs(items) do table.insert(parts, string.format("%d %s", e.quantity or 0, e.name or "?")) end
        return table.concat(parts, ", ")
    end
    return string.format("%d items", #items)
end

-- Materials across the queue with a missing or old AH price
function addon:QueueStalePrices(q)
    local seen, stale = {}, {}
    local function Add(itemID)
        if seen[itemID] then return end
        seen[itemID] = true
        table.insert(stale, { itemID = itemID })
    end
    for _, row in ipairs(q.rows) do
        local plan = row.plan
        if plan and plan.stock then
            local price, source, age = addon:GetAHPriceInfo(row.entry.stockID)
            if not price or addon:IsPriceOld(source, age) then Add(row.entry.stockID) end
        elseif plan and plan.salvage then
            -- The input and what comes out
            local ids = { row.entry.salvageID }
            for _, o in ipairs(plan.outputs) do table.insert(ids, o.itemID) end
            for _, itemID in ipairs(ids) do
                local price, source, age = addon:GetAHPriceInfo(itemID)
                if not price or addon:IsPriceOld(source, age) then
                    Add(itemID)
                end
            end
        elseif plan then
            for _, item in ipairs(addon.StalePrices(plan)) do Add(item.itemID) end
        end
    end
    return stale
end

-- The crafting buff (Shattered Essence, Everburning Ignition) that's off
-- for the next craft, as the plan says above its Craft button; nil when
-- it's on, not that profession's, or another character's queue (user,
-- 2026-10-19: Maddoxynn's queue didn't say Shattered Essence was off)
function addon:QueueMissingBuff(row, mine)
    local recipe = mine and row and not row.entry.salvageID and row.recipe
    return recipe and recipe.profession and addon:MissingCraftBuff(recipe.profession, recipe) or nil
end

-- A queued entry's name, with tier icon
function addon:QueueRowName(row)
    if row.entry.stockID then
        local tier, tierCount = addon:GetItemTier(row.entry.stockID)
        return "Stock up: " .. (tier and (addon:TierIconText(tier, tierCount) .. " ") or "") .. (row.stockName or "?")
    end
    local name = row.recipe and row.recipe.outputName
        or (row.entry.recipeID and ("recipe " .. row.entry.recipeID)) or "?"
    local icon = row.tierInfo and (addon:TierIconText(row.tierInfo.tier, row.tierInfo.tierCount) .. " ") or ""
    if row.tierMissing then
        -- The queued quality, waiting to be read again (BuildQueue)
        local c = row.p and GoldsmithDB.characters[row.p.charKey]
        local td = c and c.tierData and c.tierData[row.entry.recipeID]
        icon = addon:TierIconText(row.entry.tier, td and td.qualities and #td.qualities or nil) .. " "
    elseif not row.tierInfo and row.recipe and row.recipe.recipeID then
        -- A refine: the one quality it makes
        local tier, tierCount = addon:FixedTier(row.recipe)
        icon = tier and (addon:TierIconText(tier, tierCount) .. " ") or ""
    end
    -- A set mix says which, so it doesn't read as a repeat
    local mix = row.entry.mix and ("  " .. addon:MixIcon(row.entry.mix)) or ""
    if row.entry.orderID then mix = mix .. " (order)" end
    if row.entry.forKey then mix = mix .. " for " .. CharName(row.entry.forKey) end
    return icon .. name .. mix
end

-- A short status for a queued entry and its color: what Craft next would
-- do for it, or why it can't
function addon:QueueRowStatus(row, q)
    if row.entry.stockID then return "Buy at the AH", "muted" end
    if not row.recipe then return "Recipe not loaded", "warning" end
    if not q.mine then return "On " .. CharName(q.charKey), "muted" end
    local s = row.state
    if not s then return "", "muted" end
    if s.enabled and addon:QueueAsksLoss(row) then return "Now a loss", "loss" end
    if s.enabled and s.open then return s.label, "muted" end
    if s.enabled then return s.label, "profit" end
    return addon:BlockedLabel(s)
end

-- Turned into a loss since it was queued, and not okayed yet (BuildQueue)
function addon:QueueAsksLoss(row)
    return row and row.turnedLoss ~= nil and not row.entry.lossOk
end

-- Why a craft state can't craft, short, and its color ("Needs Alchemist's
-- Lab Bench"): the queue's statuses and the plan's Craft button (user,
-- 2026-10-18: the plan's button still said "Craft 1")
function addon:BlockedLabel(s)
    if s.orderReady then return "Craft in order window", "profit" end
    if s.orderBlocked then return "Queued as an order", "warning" end
    -- A material made on another character (Crafts.lua's CraftStepState)
    if s.madeBy then
        return (s.mailFrom and "Mail from " or "Made on ") .. CharName(s.madeBy), "muted"
    end
    local blocker = s.blockers and s.blockers[1] or ""
    -- Short on concentration beats a missing station: walking to the
    -- table wouldn't let it craft (user, 2026-10-16)
    -- Then a missing station over materials, so the queue panel and the
    -- Queue tab say the same (user, 2026-10-22: the panel said Needs
    -- materials, the tab Needs Alchemist's Lab Bench)
    local station
    for _, b in ipairs(s.blockers or {}) do
        if b:find("concentration") then blocker, station = b, nil break end
        if not station and b:find("^Needs .+ nearby") then station = b end
    end
    blocker = station or blocker
    local station = blocker:match("^Needs (.+) nearby")
    if station then
        return "Needs " .. station, "warning"
    elseif blocker:find("^Missing") or blocker:find("^Not enough") and not blocker:find("concentration") then
        -- One thing short: name it, without the count ("Needs Luminant Flux"):
        -- the step needed 19, the vendor line said 53 for the whole queue
        local what = blocker:match("^Missing for [^:]+: (.-)%.$")
        -- Bought and still in the mail: say where it is, short. "Needs
        -- Sienna Ink (20 in your mailbox)" ran off the button (user,
        -- 2026-10-24); the hover has the whole line.
        if what and what:find("in the bank") then return "In the bank", "warning" end
        if what and what:find("in your mailbox") then return "In the mailbox", "warning" end
        if what and what:find("not mailed yet") then return "Not mailed yet", "warning" end
        local holder = what and what:match("%(%d+ still on ([^,%)]+)%)") -- retail: mail or the warband bank
        if holder then return "Still on " .. holder, "warning" end
        if what and not what:find(",") then return "Needs " .. (what:gsub("^%d+ ", "")), "warning" end
        return "Needs materials", "warning"
    elseif blocker:find("concentration") then
        return "Needs concentration", "warning"
    elseif blocker:find("^Open") then
        return blocker:match("^(Open %S+)") or "Open profession", "muted"
    elseif blocker:find("mailbox") then
        return "In the mailbox", "warning"
    elseif blocker:find("bank") then
        return "In the bank", "warning"
    elseif blocker:find("^Right%-click your") then
        -- Made by using an item (Salt Shaker): not blocked, just not a
        -- button Goldsmith can press (user, 2026-12-27)
        return s.label or "Use the item", "muted"
    elseif blocker:find("^On cooldown") then
        -- When it's back, not "Can't craft yet" (user, 2026-12-27:
        -- Refined Deeprock Salt)
        local wait = blocker:match("ready in (.-)%.")
        return wait and ("Ready in " .. wait) or "On cooldown", "muted"
    end
    return "Can't craft yet", "warning"
end

-- A "Missing for 10 crafts: 20 Luminant Flux." blocker in a tooltip, with
-- vendor materials given as the plan's whole amount: the step's 20 next to
-- the plan's 26 and the shopping line's 54 confused (user, 2026-10-22: say
-- what the whole craft needs)
-- One item per line, under its heading: run together, "Missing for 2
-- crafts: 12 Ominous Octopus, 2 Earthy Garnish. Buy 30 A Big Ol' Stick of
-- Butter (6 for this craft) from a vendor…" was hard to read (user,
-- 2026-10-25). Vendor items show only the whole queue's amount, what the
-- vendor panel buys: queueing, you care about the total (user, 2026-10-25:
-- "6 for this craft" dropped)
local function ListLines(head, items)
    return head .. "\n  " .. table.concat(items, "\n  ")
end

function addon:ShoppingBlocker(line, plan)
    local head, list = line:match("^(Missing for [^:]+): (.-)%.$")
    if not list then return line end
    local items = {}
    for part in list:gmatch("[^,]+") do table.insert(items, (part:gsub("^%s+", ""))) end
    local vendor = plan and plan.buyVendor
    if not vendor or #vendor == 0 then return ListLines(head .. ":", items) end
    local fromVendor, other = {}, {}
    for _, part in ipairs(items) do
        local name = part:match("^%d+ (.+)$") or part
        -- Without the quality icon and any "(20 in your mailbox)": "3 ◆
        -- Sunglass Vial" never matched the vendor list's "Sunglass Vial",
        -- so the hover said Missing, not "from a vendor" (user, 2026-10-24)
        local plain = name:gsub("|A.-|a", ""):gsub("%s*%(.-%)$", ""):gsub("^%s+", "")
        local total
        for _, entry in ipairs(vendor) do
            if entry.name == plain then total = entry.quantity end
        end
        -- The whole queue's, which the vendor panel buys: the hover said 3
        -- Sunglass Vial and the vendor 18 (user, 2026-10-24)
        local all
        for _, entry in ipairs(addon.lastQueueVendor or {}) do
            if entry.name == plain and total and entry.quantity > total then all = entry.quantity end
        end
        table.insert(total and fromVendor or other, total and ((all or total) .. " " .. name) or part)
    end
    if #fromVendor == 0 then return ListLines(head .. ":", items) end
    local text = ListLines("Buy from vendor:", fromVendor)
    if #other > 0 then text = ListLines(head .. ":", other) .. "\n" .. text end
    return text
end

-- Into a hover in orange: a list a line each, unwrapped so the hover
-- widens to fit (wrapped in the narrow hover, "(6 for this craft)" broke
-- across lines; user, 2026-10-25); any other blocker wraps as before
function addon:AddShoppingBlocker(tooltip, line, plan)
    local text = addon:ShoppingBlocker(line, plan)
    if not text:find("\n") then
        tooltip:AddLine(text, 1, 0.6, 0.2, true)
        return
    end
    for part in text:gmatch("[^\n]+") do tooltip:AddLine(part, 1, 0.6, 0.2, false) end
end

-- By the button (under it since 2026-10-29) when it gives a reason instead of the step: which entry
-- it's on, "Next: Munsell Ink x2". The button stays short ("In the
-- mailbox"); this says what it's about (user, 2026-10-24: the middle
-- ground over a grayed "Craft" with the reason elsewhere)
-- A step before the craft itself (materials to make, a mill) says what
-- it's for: "Craft 2" was Entropic Extract for Bouquet of Herbs, and
-- nothing said so (user, 2026-10-24)
function addon:QueueNextLine(row)
    local s = row and row.state
    if not s or not row.recipe or addon.QueueBusy() then return nil end
    local name = row.recipe.outputName or "?"
    if s.enabled then
        -- The step names its material; the craft it feeds is the gold row
        -- (C6 cut, 2026-10-25). Was ", for <craft>": "Craft 2" alone didn't say what (user,
        -- 2026-10-24: "i like the label above the button its missing here")
        -- Not when the button already says it all: "Mill 30 Mana Lily"
        -- twice (user, 2026-10-29). A label cut short still gets it.
        local text = (s.step and not s.final) and s.step or name
        if text == s.label then return nil end
        return "Next: " .. text
    end
    return "Next: " .. name .. ((row.remaining or 0) > 1 and (" x" .. row.remaining) or "")
end

-- What the Craft next button says for the entry it's on: the step, or why
-- it can't ("Needs Alchemist's Lab Bench")
function addon:QueueButtonLabel(row, q)
    if addon.QueueBusy() then return "Crafting..." end
    local s = row and row.state
    if not s then return "Craft next" end
    if s.enabled and addon:QueueAsksLoss(row) then return "Craft anyway" end
    if s.enabled then return s.label end
    local status = addon:QueueRowStatus(row, q)
    return (status:gsub("^%l", string.upper))
end

-- The entry Craft next would work on: the first one ready to craft (or
-- salvage) with the profession that's open, else the first that needs a
-- profession opened, else the first that's stuck (for its reason). A
-- stuck entry above those (Needs Anvil, Needs materials) beats opening
-- another profession: Blacksmithing open, Gloaming Alloy first, and the
-- button said Open Jewelcrafting (user, 2026-10-22: it should say why)
-- Stuck only on concentration: nothing to do about it but wait. Another
-- stuck entry you can fix now (the mailbox, a vendor) comes first: the
-- button said Light's Potential, Needs concentration, while Bouquet of
-- Herbs only needed its mail taken (user, 2026-10-24). An order ready in
-- the open profession's order window comes before all of those (below).
local function WaitsOnConcentration(s)
    for _, b in ipairs(s.blockers or {}) do
        if b:find("concentration") then return true end
    end
    return false
end

-- Milling (any salvage) ready to go comes first, for the whole queue: one
-- tool swap to mill everything, one back to craft. Row by row it went mill,
-- ink, mill, ink over a list of patron orders, swapping tools every time
-- (user, 2026-10-30). Safe ahead of the rows above: each plans from what's
-- in your bags again after every step.
function addon:QueueNextRow(q)
    for _, row in ipairs(q.rows) do
        local s = row.state
        if s and s.enabled and not s.open and s.salvage then return row end
    end
    -- here: an order ready in the open profession's order window. It beats
    -- opening another profession: at the Blacksmithing orders, a Jewelcrafting
    -- order first in the queue said Open Jewelcrafting, just to come back
    -- (user, 2026-11-03)
    -- openStation: stuck only on a station, in the profession that's open.
    -- It beats opening another one wherever it sits: Cooking open, Mithril
    -- Head Trout needing a fire, and the button said Open Mining for the
    -- axe above it (user, 2026-11-11: "i was going to cook first")
    local open, stuck, station, waiting, here, openStation
    for _, row in ipairs(q.rows) do
        local s = row.state
        if s then
            if s.enabled and not s.open then return row end
            if s.orderReady then
                here = here or row
            elseif s.enabled then
                open = open or row
            elseif WaitsOnConcentration(s) or s.madeBy then
                -- Nothing to do here either: another character makes it
                waiting = waiting or row
            else
                if not open and not stuck then station = row end
                if not openStation and s.nearby and addon.ProfessionOpen
                    and addon.ProfessionOpen(s.stepRecipe or row.recipe) then
                    openStation = row
                end
                stuck = stuck or row
            end
        end
    end
    return here or station or openStation or open or stuck or waiting
end

-- Crafting in progress (a batch still casting). The game's "repeating"
-- flag covers the gap between a batch's casts, so it counts only within
-- REPEAT_GAP seconds of a cast: on Forever the button stayed "Crafting..."
-- after a batch stopped, with the game's Create ready, until /reload
-- (user, 2026-11-29). lastCast: set by the cast events below.
local REPEAT_GAP = 2
local lastCast = -math.huge
local function Busy()
    if UnitCastingInfo("player") ~= nil then return true end
    return C_TradeSkillUI.IsRecipeRepeating ~= nil and C_TradeSkillUI.IsRecipeRepeating() == true
        and GetTime() - lastCast < REPEAT_GAP
end
addon.QueueBusy = Busy

-- While the button says Crafting..., look again each second: nothing else
-- redraws the panel once a batch ends without a cast event after it
local busyWatch = false
local function WatchBusy()
    if busyWatch then return end
    busyWatch = true
    C_Timer.After(1, function()
        busyWatch = false
        if Busy() then WatchBusy() else UpdateSoon() end
    end)
end

-- One step of the queue: from a click or the key binding (the game only
-- crafts from one)
function addon:CraftNext()
    if Busy() then return end
    local q = addon:BuildQueue(addon.charKey)
    if #q.rows == 0 then
        addon:Notify("info", "Nothing in the queue.")
        return
    end
    -- Can't craft: chat and the Craft button say why, no sound (user,
    -- 2026-10-25)
    local row = addon:QueueNextRow(q)
    if not row then
        addon:Notify("info", "Nothing in the queue can be crafted yet.")
        return
    end
    if not row.state.enabled then
        addon:Notify("info", "%s: %s", row.recipe.outputName, row.state.blockers[1] or "can't craft yet")
        return
    end
    -- Now a loss: this press only okays it, the next one crafts
    if addon:QueueAsksLoss(row) then
        row.entry.lossOk = true
        local lost = addon:FormatMoney(-row.turnedLoss)
        addon:Notify("loss", "%s now loses %s (its price fell since you queued it). Press again to craft anyway, or take it off the queue.",
            row.recipe.outputName, lost)
        addon:Alert("loss", string.format("%s now loses %s.", row.recipe.outputName, lost))
        UpdateSoon()
        return
    end
    addon.PerformCraftState(row.state, row.recipe, UpdateSoon)
end

-- Panel by the profession window

local panel

local function PanelLine(i)
    local line = CreateFrame("Frame", nil, panel)
    line:SetHeight(LINE_HEIGHT)
    line.status = UI.Text(line, "small", "muted", "RIGHT")
    line.status:SetPoint("RIGHT")
    line.text = UI.Text(line, "small", "text")
    line.text:SetPoint("LEFT")
    line.text:SetPoint("RIGHT", line.status, "LEFT", -6, 0)
    -- Why it can't be crafted yet, in full (user, 2026-12-27: "highlight
    -- over refined deeprock salt to see why i can't craft yet")
    line:EnableMouse(true)
    UI.SetTooltip(line, function(tooltip)
        local r = line.row
        if not (r and r.recipe) then return end
        tooltip:AddLine(addon:QueueRowName(r), 1, 1, 1)
        local s = r.state
        for _, text in ipairs(s and s.blockers or {}) do addon:AddShoppingBlocker(tooltip, text, r.plan) end
        for _, text in ipairs(s and s.notes or {}) do tooltip:AddLine(text, 0.8, 0.8, 0.8, true) end
        if tooltip:NumLines() <= 1 then tooltip:Hide() end
    end, UI.TooltipSide)
    return line
end

-- Top down: title, the key, the Craft next button (fixed, so the button
-- doesn't move while you craft; user, 2026-10-29), then what changes
-- height: the prep button, the Next or buff line, Do first, the list. The key above
-- the button and the tool button right under it (user, 2026-10-30).
-- buffHeight: the Next or buff line's, 0 when there's none.
local HINT_TOP, BUTTON_TOP, BELOW_BUTTON = 28, 44, 78
local function LayoutPanel(buffHeight, prep)
    local y = BELOW_BUTTON
    panel.prep:ClearAllPoints()
    panel.prep:SetPoint("TOPLEFT", 10, -y)
    if prep then y = y + 26 end
    panel.buff:ClearAllPoints()
    panel.buff:SetPoint("TOPLEFT", 10, -y)
    y = y + buffHeight
    -- Where to go first, when anywhere: over the crafts, under the button so
    -- that doesn't move (user, 2026-12-27: "it seems weird that do first is
    -- at the bottom")
    local stops = panel.shownStops or 0
    panel.stopsTitle:SetShown(stops > 0)
    panel.stopsHover:SetShown(stops > 0)
    -- Only once a vendor line has a vendor to point to
    panel.directions:SetShown(stops > 0 and panel.knownVendor == true)
    if stops > 0 then
        y = y + 8
        panel.stopsTitle:ClearAllPoints()
        panel.stopsTitle:SetPoint("TOPLEFT", 10, -y)
        panel.directions:ClearAllPoints()
        panel.directions:SetPoint("RIGHT", panel, "TOPRIGHT", -10, -(y + 6))
        y = y + 18
    end
    for i, line in ipairs(panel.stopLines) do
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 10, -(y + (i - 1) * LINE_HEIGHT))
        line:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
        line:SetShown(i <= stops)
    end
    y = y + stops * LINE_HEIGHT + (stops > 0 and 8 or 0)
    for i, line in ipairs(panel.lines) do
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 10, -(y + (i - 1) * LINE_HEIGHT))
        line:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
    end
    y = y + (panel.shownLines or 0) * LINE_HEIGHT
    panel:SetHeight(y + 8)
end

-- The buff line, or in its place a button for what to do first
-- (Prep.lua): a tool to swap, the crafting buff to turn on
local function SetPanelPrep(row)
    local action = row and addon:CraftPrep(row.state, row.recipe or {}, row.entry and row.entry.concentrate) or nil
    panel.prepAction = action
    local buff = not action and addon:QueueMissingBuff(row, true)
    -- Both show, the tool button over the Next line (LayoutPanel)
    local nextLine = not buff and addon:QueueNextLine(row)
    panel.buff:SetText(buff and (buff .. " isn't active") or nextLine or "")
    panel.buff:SetTextColor(addon:Color(buff and "warning" or "muted"))
    buff = buff or nextLine
    panel.prep:SetShown(action ~= nil)
    if action then addon:SetPrepLabel(panel.prep, action) end
    -- Its own height, from its fixed width: sized by two corners it was
    -- measured as one line and the second ran over the Craft button
    -- (2026-10-25)
    local textHeight = math.ceil(panel.buff:GetStringHeight())
    panel.buff:SetHeight(math.max(textHeight, 1))
    local buffHeight = buff and math.max(textHeight + 4, 16) or 0
    LayoutPanel(buffHeight, action ~= nil)
end
addon.UpdateQueuePanelPrep = function()
    if panel and panel:IsShown() and panel.row then SetPanelPrep(panel.row) end
end

local function KeyText()
    local key = GetBindingKey and GetBindingKey("GOLDSMITH_CRAFT_NEXT")
    return key and GetBindingText and GetBindingText(key) or key
end

-- Saved spot (dragged there), or under the profession window with the
-- right edges lined up
-- Kept on screen away from the profession window (right-click; user,
-- 2026-12-27: "let the queue widget detach from the profession window").
-- Off unless you turn it on.
local function Pinned() return GoldsmithDB and GoldsmithDB.ui2 and GoldsmithDB.ui2.queuePinned ~= nil end
local function PlacePanel()
    panel:ClearAllPoints()
    if Pinned() then
        local pin = GoldsmithDB.ui2.queuePinned
        panel:SetParent(UIParent)
        panel:SetFrameStrata("MEDIUM")
        if pin.x then
            panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pin.x, pin.y)
        else
            panel:SetPoint("TOPRIGHT", UIParent, "RIGHT", -40, 200)
        end
        return
    end
    if not ProfessionsFrame then return end
    panel:SetParent(ProfessionsFrame)
    UI.RaiseAbove(panel, ProfessionsFrame)
    local pos = GoldsmithDB.ui2.queuePanel
    if pos then
        panel:SetPoint("TOPLEFT", ProfessionsFrame, "TOPLEFT", pos.x, pos.y)
    else
        panel:SetPoint("TOPRIGHT", ProfessionsFrame, "BOTTOMRIGHT", 0, -4)
    end
end

-- Keep it on screen, or back under the profession window (the pin icon
-- and the right-click menu)
local function TogglePinned()
    if Pinned() then
        GoldsmithDB.ui2.queuePinned = nil
        PlacePanel()
        if not (ProfessionsFrame and ProfessionsFrame:IsShown()) then panel:Hide() end
    else
        GoldsmithDB.ui2.queuePinned = { x = panel:GetLeft(), y = panel:GetTop() }
        PlacePanel()
    end
    if panel.pin then panel.pin:Update() end
end

-- The Queue tab's "Keep panel on screen": the same as the pin, without
-- opening a profession first to reach it (user, 2026-12-26: "the only way
-- to open the queue widget is to open a profession")
function addon:QueuePanelPinned() return Pinned() end
function addon:QueuePanelShown() return panel ~= nil and panel:IsShown() end
function addon:SetQueuePanelPinned(on)
    if on == Pinned() then return end
    if not on then
        if panel then TogglePinned() else GoldsmithDB.ui2.queuePinned = nil end
        return
    end
    if panel then
        TogglePinned()
    else
        -- Not made yet: the screen's right side (PlacePanel)
        GoldsmithDB.ui2.queuePinned = {}
    end
    UpdateSoon()
end

local function PanelMenu()
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(panel, function(_, root)
        root:CreateTitle("Goldsmith queue")
        root:CreateButton("Open the Queue tab", function() addon:ShowTab("queue") end)
        root:CreateCheckbox("Keep it on screen", Pinned, TogglePinned)
        if not Pinned() then
            root:CreateButton("Put it back under the profession window", function()
                GoldsmithDB.ui2.queuePanel = nil
                PlacePanel()
            end)
        end
    end)
end

local function CreatePanel()
    if panel or not (ProfessionsFrame or Pinned()) then return end
    panel = CreateFrame("Frame", nil, ProfessionsFrame or UIParent, "BackdropTemplate")
    -- Above the whole profession window when dragged over it
    if ProfessionsFrame then UI.RaiseAbove(panel, ProfessionsFrame) end
    panel:SetWidth(PANEL_WIDTH)
    UI.Style(panel, "floating", "borderGold")
    UI.GameFrame(panel)
    panel:EnableMouse(true)

    -- Drag it anywhere; it stays put relative to the profession window
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self)
        SetUseItem(nil)
        self:StartMoving()
    end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if Pinned() then
            GoldsmithDB.ui2.queuePinned = { x = self:GetLeft(), y = self:GetTop() }
        elseif ProfessionsFrame then
            GoldsmithDB.ui2.queuePanel = { x = self:GetLeft() - ProfessionsFrame:GetLeft(),
                                           y = self:GetTop() - ProfessionsFrame:GetTop() }
        end
        PlacePanel()
    end)
    panel:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then PanelMenu() end
    end)
    -- The use-item button goes with it (out of combat; it's hidden as
    -- combat starts anyway)
    panel:HookScript("OnHide", function() SetUseItem(nil) end)
    -- The profession window dragged with the use button up: it follows
    panel:HookScript("OnUpdate", function()
        if not (useButton and useButton:IsShown()) or (InCombatLockdown and InCombatLockdown()) then return end
        local left, top = panel.button:GetLeft(), panel.button:GetTop()
        if left ~= useButton.left or top ~= useButton.top then SetUseItem(useButton:GetAttribute("item")) end
    end)
    PlacePanel()

    panel.title = UI.Text(panel, "label", "gold")
    panel.title:SetPoint("TOPLEFT", 10, panel.titleY)
    panel.title:SetText("GOLDSMITH QUEUE")
    panel.open = UI.IconButton(panel, 18, ">", "Open the Queue tab", function() addon:ShowTab("queue") end,
        { font = "small" })
    panel.open:SetPoint("TOPRIGHT", -6, -(UI.TitleIconY(panel, 18) or 6))
    -- Left of the > button, which has the corner
    panel.move = UI.MoveIcon(panel, 28, not panel.gameFrame and 7 or nil)
    -- Keep it on screen, left of the move icon (user, 2026-12-27): bright
    -- when kept, dim when not
    panel.pin = CreateFrame("Button", nil, panel)
    panel.pin:SetSize(16, 16)
    panel.pin:SetPoint("RIGHT", panel.move, "LEFT", -4, 0)
    panel.pin.icon = panel.pin:CreateTexture(nil, "OVERLAY")
    panel.pin.icon:SetAllPoints()
    -- A push pin (Media/Pin.tga, drawn for this; not the map pin)
    panel.pin.icon:SetTexture("Interface\\AddOns\\Goldsmith\\Media\\Pin")
    function panel.pin:Update()
        local on = Pinned()
        self.icon:SetDesaturated(not on)
        self.icon:SetAlpha(on and 1 or 0.55)
    end
    panel.pin:SetScript("OnClick", TogglePinned)
    UI.SetTooltip(panel.pin, function(tooltip)
        tooltip:AddLine(Pinned() and "Kept on screen" or "Keep it on screen", 1, 1, 1)
        tooltip:AddLine(Pinned() and "Click to put it back under the profession window."
            or "Stays up with the profession window closed, so you can see what to get on the way.", 0.6, 0.6, 0.6, true)
    end)
    panel.pin:Update()

    UI.SetTooltip(panel, function(tooltip)
        tooltip:AddLine("Goldsmith queue", 1, 1, 1)

        tooltip:AddLine("Drag to move it. Right-click to keep it on screen, put it back or open the Queue tab.", 0.6, 0.6, 0.6, true)
    end)

    -- Where to go first (QueueStops)
    panel.stopsTitle = UI.Text(panel, "label", "gold")
    panel.stopsTitle:SetText("Before crafting:")
    -- What it is (user, 2026-12-27)
    panel.stopsHover = CreateFrame("Frame", nil, panel)
    panel.stopsHover:SetAllPoints(panel.stopsTitle)
    panel.stopsHover:EnableMouse(true)
    UI.SetTooltip(panel.stopsHover, function(tooltip)
        tooltip:AddLine("Before crafting", 1, 1, 1)
        tooltip:AddLine("What to buy or pick up before you can craft the whole queue, and where.", 0.8, 0.8, 0.8, true)
    end)
    -- Vendor directions on or off, in one click (user, 2026-12-27: "some
    -- way to quickly toggle off/on the direction help")
    panel.directions = UI.Checkbox(panel, "Directions", function(checked)
        -- Off is saved as false; on as nothing (the default)
        if checked then GoldsmithDB.ui2.stopDirections = nil else GoldsmithDB.ui2.stopDirections = false end
        panel.directions:SetChecked(checked)
        -- Ticked: pinned at once, no second click (user, 2026-12-27)
        if checked then addon:PinNextVendor() else addon:ClearVendorPin() end
        UpdateSoon()
    end)
    UI.SetTooltip(panel.directions, function(tooltip)
        tooltip:AddLine("Directions", 1, 1, 1)
        tooltip:AddLine("Vendor and bank lines say where; click one for a map waypoint. Vendors and banks are learned as you visit them.", 0.6, 0.6, 0.6, true)
    end)
    panel.stopLines = {}
    for i = 1, STOP_LINES do
        local line = CreateFrame("Button", nil, panel)
        line:SetHeight(LINE_HEIGHT)
        line.status = UI.Text(line, "small", "muted", "RIGHT")
        line.status:SetPoint("RIGHT")
        line.text = UI.Text(line, "small", "text")
        line.text:SetPoint("LEFT")
        line.text:SetPoint("RIGHT", line.status, "LEFT", -6, 0)
        line:SetScript("OnClick", function(self)
            local stop = self.stop
            local where = stop and (stop.vendor or stop.bank)
            if self.place and where and GoldsmithDB.ui2.stopDirections ~= false and addon:SetVendorWaypoint(where) then
                addon.pinnedVendor = stop.vendor and stop.vendor.npcID or "bank"
            end
        end)
        UI.SetTooltip(line, function(tooltip)
            local stop = line.stop
            if not stop then return end
            tooltip:AddLine(stop.label, 1, 1, 1)
            for _, e in ipairs(stop.items) do
                tooltip:AddDoubleLine(e.name or "?", tostring(e.quantity or 0), 0.8, 0.8, 0.8, 1, 1, 1)
            end
            local directions = GoldsmithDB.ui2.stopDirections ~= false
            if stop.kind == "bank" and directions and stop.bank then
                tooltip:AddLine(addon:VendorPlace(stop.bank), 0.6, 0.6, 0.6)
                if line.place then addon:ClickHint(tooltip, "Click for a map waypoint") end
            end
            if stop.kind == "vendor" and directions then
                if stop.vendor then
                    tooltip:AddLine(addon:VendorPlace(stop.vendor), 0.6, 0.6, 0.6)
                    if line.place then addon:ClickHint(tooltip, "Click for a map waypoint") end
                else
                    tooltip:AddLine("Open a vendor that sells it once and Goldsmith remembers where.", 0.6, 0.6, 0.6, true)
                end
            end
        end, UI.TooltipSide)
        panel.stopLines[i] = line
    end

    panel.lines = {}
    for i = 1, PANEL_LINES do panel.lines[i] = PanelLine(i) end

    panel.button = UI.Button(panel, "Craft next", PANEL_WIDTH - 20, 28, function(_, mouseButton)
        if mouseButton == "RightButton" then addon:ShowTab("queue") return end
        -- Kept on screen with the profession closed: opens it at the next
        -- recipe (user, 2026-12-27: "lets just have that button open the prof")
        local recipe = panel.openRecipe
        if recipe and not (ProfessionsFrame and ProfessionsFrame:IsShown()) then
            if C_TradeSkillUI.OpenRecipe then pcall(C_TradeSkillUI.OpenRecipe, recipe.recipeID) end
            return
        end
        addon:CraftNext()
    end)
    panel.button:SetPoint("TOPLEFT", 10, -BUTTON_TOP)
    UI.Style(panel.button, "highlight", "borderGold")
    panel.button.label:SetTextColor(addon:Color("gold"))
    panel.button:HookScript("OnLeave", function(self) self:SetBackdropBorderColor(addon:Color("borderGold")) end)
    -- The next craft's crafting buff when it's off (QueueMissingBuff)
    panel.buff = UI.Text(panel, "small", "warning", "CENTER")
    panel.buff:SetWidth(PANEL_WIDTH - 20)
    panel.buff:SetJustifyV("TOP")
    -- Two lines rather than cut off ("for Gloaming..."; user, 2026-10-24)
    panel.buff:SetWordWrap(true)
    panel.buff:SetMaxLines(2)
    panel.prep = UI.Button(panel, "", PANEL_WIDTH - 20, 22, function() addon:RunPrep(panel.prepAction) end)
    panel.prep.label:SetTextColor(addon:Color("warning"))
    panel.prep:Hide()
    UI.SetTooltip(panel.prep, function(tooltip)
        local action = panel.prepAction
        if not action then return end
        tooltip:AddLine(action.label, 1, 1, 1)
        for _, line in ipairs(action.lines or {}) do tooltip:AddLine(line, 0.8, 0.8, 0.8, true) end
    end, UI.TooltipSide)
    panel.hint = UI.Text(panel, "small", "dim", "CENTER")
    panel.hint:SetPoint("TOPLEFT", 10, -HINT_TOP)
    panel.hint:SetPoint("TOPRIGHT", -10, -HINT_TOP)

    UI.SetTooltip(panel.button, function(tooltip)
        local row = panel.row
        tooltip:AddLine("Craft next", 1, 1, 1)
        addon:Explain(tooltip, "One step per click: mill, make materials, then the craft, down the queue.", 0.8, 0.8, 0.8, true)
        if row and row.state then
            tooltip:AddLine(" ")
            tooltip:AddLine(row.recipe.outputName, addon:Color("gold"))
            for i, step in ipairs(row.state.steps or {}) do
                local r, g, b = 0.6, 0.6, 0.6
                if i == 1 then r, g, b = addon:Color("gold") end
                tooltip:AddLine(string.format("    %d. %s", i, step), r, g, b)
            end
            for _, line in ipairs(row.state.notes) do tooltip:AddLine(line, 0.8, 0.8, 0.8, true) end
            for _, line in ipairs(row.state.blockers) do
                addon:AddShoppingBlocker(tooltip, line, row.plan)
            end
        end
        tooltip:AddLine(" ")
        tooltip:AddLine(KeyText() and ("Key: " .. KeyText()) or "Set a key: Options > Keybindings > Goldsmith.",
            0.6, 0.6, 0.6, true)
        addon:Explain(tooltip, "Right-click for the Queue tab.", 0.6, 0.6, 0.6)
    end, "ANCHOR_BOTTOM")
end

-- Using an item to craft (the Salt Shaker): the game lets an addon use an
-- item only from a protected button, which can't be shown, hidden or
-- moved in combat. So it sits on UIParent over the queue button, set up
-- out of combat only, and hidden as combat starts (user, 2026-12-27: make
-- "Use Salt Shaker" use it).
local useButton
SetUseItem = function(itemName)
    if InCombatLockdown and InCombatLockdown() then return false end
    if not itemName or not (panel and panel:IsShown() and panel.button:IsShown()) then
        if useButton then useButton:Hide() end
        return false
    end
    if not useButton then
        useButton = CreateFrame("Button", "GoldsmithQueueUseItem", UIParent, "SecureActionButtonTemplate")
        useButton:RegisterForClicks("AnyUp", "AnyDown")
        useButton:SetAttribute("type", "item")
        useButton:SetScript("OnEnter", function()
            local onEnter = panel and panel.button:GetScript("OnEnter")
            if onEnter then onEnter(panel.button) end
        end)
        useButton:SetScript("OnLeave", function()
            local onLeave = panel and panel.button:GetScript("OnLeave")
            if onLeave then onLeave(panel.button) end
        end)
    end
    local b = panel.button
    local scale = b:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local left, top = b:GetLeft(), b:GetTop()
    if not (left and top) then useButton:Hide() return false end
    useButton:ClearAllPoints()
    useButton:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * scale, top * scale)
    useButton:SetSize(b:GetWidth() * scale, b:GetHeight() * scale)
    useButton:SetFrameStrata(panel:GetFrameStrata())
    useButton:SetFrameLevel(b:GetFrameLevel() + 5)
    useButton:SetAttribute("item", itemName)
    useButton.left, useButton.top = left, top
    useButton:Show()
    return true
end

local syncedKey

local function UpdatePanel()
    local open = ProfessionsFrame and ProfessionsFrame:IsShown()
    if not open and not Pinned() then return end
    -- Kept on screen: out of the way in combat
    if not open and InCombatLockdown and InCombatLockdown() then
        if panel then panel:Hide() end
        return
    end
    CreatePanel()
    if not panel then return end
    -- Moved to or from the screen (Keep it on screen); not every update,
    -- which would undo a drag
    local parent = Pinned() and UIParent or ProfessionsFrame
    if panel:GetParent() ~= parent then PlacePanel() end
    -- Stock-ups are shopping, done at the AH: a queue of only those has
    -- nothing to craft, so no panel (user, 2026-10-23)
    local crafting = 0
    for _, e in ipairs(Queue(addon.charKey) or {}) do
        if not e.stockID then crafting = crafting + 1 end
    end
    -- Made here for another character's queue counts too: Mahdaxi had
    -- only Mordraxia's Iron Buckle to make and no panel (user, 2026-11-23)
    if crafting == 0 then crafting = #ForOthers(addon.charKey) end
    if crafting == 0 then
        -- Multicraft can fill the last entry before the game's batch ends;
        -- it keeps crafting (materials were bought for the unlucky case),
        -- so the panel stays until it stops (user, 2026-10-20: Sienna Ink)
        if Busy() and panel:IsShown() then
            panel.row, panel.nearby = nil, nil
            for i, line in ipairs(panel.lines) do
                if i == 1 then
                    line.text:SetText("Queue done")
                    line.text:SetTextColor(addon:Color("gold"))
                    line.status:SetText("")
                    line:Show()
                else
                    line:Hide()
                end
            end
            panel.shownLines = 1
            panel.shownStops = 0
            panel.buff:SetText("")
            panel.prep:Hide()
            panel.prepAction = nil
            LayoutPanel(0, false)
            panel.button:SetLabel("Finishing the batch")
            panel.button:SetEnabled(false)
            panel.button:SetAlpha(0.5)
            panel.hint:SetText("made enough early; the rest are extra")
            return
        end
        panel:Hide()
        return
    end
    local q = addon:BuildQueue(addon.charKey)
    local row = addon:QueueNextRow(q)
    panel.row = row
    -- Blocked by "Needs Anvil nearby": checked every second (below), for
    -- every row, not just the button's: lighting a fire for the trout
    -- further down never woke the panel while it sat on Open Mining (user,
    -- 2026-11-11)
    local nearbyRecipes
    for _, r in ipairs(q.rows) do
        for _, recipeID in ipairs(r.state and r.state.nearbyRecipes or {}) do
            nearbyRecipes = nearbyRecipes or {}
            table.insert(nearbyRecipes, recipeID)
        end
    end
    panel.nearby = nearbyRecipes

    -- Without stock-ups (the Queue tab and Buy next show those)
    local rows = {}
    for _, r in ipairs(q.rows) do
        if not r.entry.stockID then table.insert(rows, r) end
    end
    local shown = math.min(#rows, PANEL_LINES)
    for i, line in ipairs(panel.lines) do
        local r = rows[i]
        line.row = r
        if r and i <= shown then
            line.text:SetText(string.format("%dx %s", r.remaining, addon:QueueRowName(r)))
            line.text:SetTextColor(addon:Color(r == row and "gold" or "text"))
            local status, color = addon:QueueRowStatus(r, q)
            -- The button below says it for the row it's on, and the long
            -- ones cut the name short (user, 2026-10-22)
            line.status:SetText(r == row and "" or status)
            line.status:SetTextColor(addon:Color(color))
            line:Show()
        else
            line:Hide()
        end
    end
    if #rows > PANEL_LINES then
        local last = panel.lines[PANEL_LINES]
        last.row = nil
        last.text:SetText(string.format("and %d more", #rows - PANEL_LINES + 1))
        last.text:SetTextColor(addon:Color("muted"))
        last.status:SetText("")
    end
    -- Where to go first
    local stops = addon:QueueStops(q)
    local directions = GoldsmithDB.ui2.stopDirections ~= false
    panel.directions:SetChecked(directions)
    panel.knownVendor = false
    local rows = {}
    for _, stop in ipairs(stops) do
        if stop.vendor or stop.bank then panel.knownVendor = true end
        local cost = 0
        for _, e in ipairs(stop.items) do cost = cost + (e.cost or 0) end
        table.insert(rows, { stop = stop, text = stop.label, color = "gold", status = cost > 0 and addon:FormatMoney(cost) or "" })
        local where = stop.vendor or stop.bank
        if directions and where then
            table.insert(rows, { stop = stop, text = addon:VendorPlace(where), color = "hint", indent = STOP_INDENT, place = true })
        end
        for n, e in ipairs(stop.items) do
            if n > STOP_ITEMS then
                table.insert(rows, { stop = stop, text = string.format("and %d more", #stop.items - STOP_ITEMS), color = "muted", indent = STOP_INDENT })
                break
            end
            table.insert(rows, { stop = stop, text = string.format("%d %s", e.quantity or 0, e.name or "?"), color = "text", indent = STOP_INDENT })
        end
    end
    panel.shownStops = math.min(#rows, STOP_LINES)
    for i, line in ipairs(panel.stopLines) do
        local r = rows[i]
        line.stop, line.place = r and r.stop, r and r.place
        if r then
            line.text:ClearAllPoints()
            line.text:SetPoint("LEFT", r.indent or 0, 0)
            line.text:SetPoint("RIGHT", line.status, "LEFT", -6, 0)
            line.text:SetText(r.text)
            line.text:SetTextColor(addon:Color(r.color))
            line.status:SetText(r.status or "")
        end
    end
    -- Room for the buff line when it shows; kept for the aura watch below
    panel.shownLines = shown
    SetPanelPrep(row)

    local busy = Busy()
    if busy then WatchBusy() end
    local state = row and row.state
    local enabled = not busy and state ~= nil and state.enabled == true
    panel.button:SetLabel(addon:QueueButtonLabel(row, q))
    -- Kept on screen with the profession window closed: the button opens
    -- the next craft's profession (not an item use like the Salt Shaker)
    panel.openRecipe = nil
    if not open then
        local recipe = row and row.recipe
        if recipe and recipe.profession and not (addon.IsItemCraft and addon:IsItemCraft(recipe.recipeID))
            and q.mine and not (state and state.madeBy) then
            panel.openRecipe = recipe
            enabled = not busy
            panel.button:SetLabel("Open " .. recipe.profession)
        else
            enabled = false
            -- Used from an item: no window needed, the label stays
            -- ("Use Salt Shaker"; the use button below makes it)
            if not (recipe and addon.IsItemCraft and addon:IsItemCraft(recipe.recipeID)) then
                panel.button:SetLabel("Open your profession to craft")
            end
        end
    end
    -- The next craft is an item to use, and it's in your bags: the
    -- protected button over this one uses it
    local useItem
    if row and row.recipe and q.mine and not busy and addon.IsItemCraft and addon:IsItemCraft(row.recipe.recipeID)
        and state and state.label and state.label:find("^Use ") and row.recipe.name then
        local ok, bags = pcall(C_Item.GetItemCount, row.recipe.name, false)
        if ok and (bags or 0) > 0 then useItem = row.recipe.name end
    end
    -- Shown first: the use button only goes over a panel that is up, so the
    -- first opening left "Use Salt Shaker" grey until the next update
    panel:Show()
    if SetUseItem(useItem) then enabled = true end
    panel.button:SetEnabled(enabled)
    panel.button:SetAlpha(enabled and 1 or 0.5)
    panel.hint:SetText(state and state.enabled and addon:QueueAsksLoss(row)
        and addon:Colorize(string.format("now %s: the price fell since you queued it", addon:FormatSignedMoney(row.turnedLoss)), "loss")
        -- Without a key, nothing: setting one is in the button's hover
        -- (declutter S14, user 2026-12-26)
        or KeyText() and ("or press " .. KeyText()) or "")
    panel:Show()

    -- Show the next craft in the profession window, once per change (never
    -- mid-craft)
    if open and not busy and state and state.enabled and state.reagents and not state.open then
        local recipeID = state.recipeID or row.recipe.recipeID
        local parts = { recipeID, tostring(state.concentrate), state.crafts or 0 }
        for _, e in ipairs(state.reagents) do table.insert(parts, e.reagent.itemID .. "x" .. e.quantity) end
        local key = table.concat(parts, "|")
        if key ~= syncedKey then
            syncedKey = key
            addon.SyncProfessionWindow(recipeID, state)
        end
    end
end

-- Bags, professions, concentration and casting all change what Craft next
-- does; a short wait groups bursts of updates
local updatePending = false
UpdateSoon = function()
    if updatePending then return end
    -- Disenchanting: the queue waits until it's done (Disenchant.lua)
    if addon:AfterDisenchanting("queue", UpdateSoon) then return end
    updatePending = true
    C_Timer.After(0.3, function()
        updatePending = false
        UpdatePanel()
        if addon.window and addon.window:IsShown() and GoldsmithDB.ui2.tab == "queue" and addon.RefreshWindow then
            addon.RefreshWindow()
        end
    end)
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "BAG_UPDATE_DELAYED", "CURRENCY_DISPLAY_UPDATE",
                         "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "MAIL_INBOX_UPDATE" }) do
    events:RegisterEvent(event)
end
-- Bought on the AH: it's in the mail, so Do first says take it from the
-- mailbox, not buy it (user, 2026-12-27). No bag change says so; Buy next
-- writes its mail book on this event (Shop.lua), so a moment later.
for _, event in ipairs({ "COMMODITY_PURCHASE_SUCCEEDED", "AUCTION_HOUSE_PURCHASE_COMPLETED" }) do
    pcall(events.RegisterEvent, events, event)
end
for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED" }) do
    events:RegisterUnitEvent(event, "player")
end
events:SetScript("OnEvent", function(_, event)
    -- First: Busy() reads when the last cast was, wherever you are
    if event:find("^UNIT_SPELLCAST") then lastCast = GetTime() end
    if event == "TRADE_SKILL_CLOSE" then
        syncedKey = nil
        -- Kept on screen: it stays (with Craft next waiting)
        if Pinned() then C_Timer.After(0.1, UpdateSoon) end
    end
    -- Login: once your bags and prices are in
    if event == "PLAYER_ENTERING_WORLD" then
        if Pinned() then C_Timer.After(5, UpdateSoon) end
        return
    end
    if event == "COMMODITY_PURCHASE_SUCCEEDED" or event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        if not (panel and panel:IsShown()) then return end
        C_Timer.After(0.5, function()
            addon:DataChanged()
            UpdateSoon()
        end)
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        -- Still allowed as combat starts; not after
        if useButton then useButton:Hide() end
        if panel and Pinned() and not (ProfessionsFrame and ProfessionsFrame:IsShown()) then panel:Hide() end
        return
    end
    -- Away from the profession window, only when kept on screen
    if not (ProfessionsFrame and ProfessionsFrame:IsShown()) and not Pinned() then return end
    -- A cast starting only greys the button: nothing it plans has changed
    -- yet, and rebuilding the queue on every start and stop of a batch was
    -- twice the work (code review, 2026-10-14). The stop rebuilds it.
    if event == "UNIT_SPELLCAST_START" then
        if panel and panel:IsShown() then
            panel.button:SetEnabled(false)
            panel.button:SetAlpha(0.5)
        end
        return
    end
    UpdateSoon()
end)

-- Your buffs changed: just the buff line, not the whole queue (planning
-- on every aura change would be the frame drops again)
local auraWatch = CreateFrame("Frame")
auraWatch:RegisterUnitEvent("UNIT_AURA", "player")
auraWatch:SetScript("OnEvent", function()
    if not (panel and panel:IsShown() and panel.row) then return end
    SetPanelPrep(panel.row)
end)

-- Walking up to an anvil fires no event, so while the next craft needs one
-- nearby the panel is checked every second
C_Timer.NewTicker(1, function()
    -- Only once the station is there: planning every second dropped frames
    -- (Crafts.lua's StationsMet)
    -- Any row's station showing up is enough (a fire for the trout while
    -- the anvil for the axe is still far away)
    if not (panel and panel:IsShown() and panel.nearby) then return end
    for _, recipeID in ipairs(panel.nearby) do
        if addon.StationsMet({ recipeID }) then
            UpdateSoon()
            return
        end
    end
end)

-- A queued order crafted in the game's order window leaves the queue: the
-- craft is sent with its order ID, and the result (or the order being
-- completed) takes it off
local craftingOrder
hooksecurefunc(C_TradeSkillUI, "CraftRecipe", function(_, _, _, _, orderID)
    craftingOrder = type(orderID) == "number" and orderID > 0 and orderID or nil
end)
local orderEvents = CreateFrame("Frame")
orderEvents:RegisterEvent("TRADE_SKILL_ITEM_CRAFTED_RESULT")
pcall(orderEvents.RegisterEvent, orderEvents, "CRAFTINGORDERS_FULFILL_ORDER_RESPONSE")
orderEvents:SetScript("OnEvent", function(_, event, result, orderID)
    if event == "TRADE_SKILL_ITEM_CRAFTED_RESULT" then
        if craftingOrder then
            RemoveOrder(craftingOrder, "crafted")
            craftingOrder = nil
        end
    elseif result == 0 and orderID then
        RemoveOrder(orderID, "done")
    end
end)

_G.Goldsmith = addon
