local ADDON_NAME = "Goldsmith"
local addon = _G.Goldsmith or {}
-- WoW Forever (project "Camelot", 18): one expansion, no qualities or
-- concentration, prices mostly silver and copper
addon.isForever = WOW_PROJECT_ID == (WOW_PROJECT_CAMELOT or 18)

-- " and the warband bank", or nothing on Forever, which has none (user,
-- 2026-11-18: the gold chart said "all characters and warband bank")
function addon:AndWarband(text)
    if addon.isForever then return "" end
    return text or " and the warband bank"
end

-- Purchase in flight: { itemID, quantity, moneyBefore }
local pending = nil
local awaitingMoney = false

-- Text written for retail, in Forever: it has no concentration, so lists
-- like "Gold in stock, concentration, total gold" drop it
function addon:ForeverText(text)
    if not (addon.isForever and text) then return text end
    return (text:gsub(", concentration,", ","):gsub("concentration, ", ""))
end

-- Gold in a chat line: "12.40g" on retail as always; Forever's silver and
-- copper (FormatMoney), where 0.12g told nothing (stress test, 2026-10-21)
local function ChatGold(copper)
    if addon.isForever then return addon:FormatMoney(copper) end
    return string.format("%.2fg", copper / 10000)
end

local function Print(msg, ...)
    print("|cFF00FF00[Goldsmith]|r " .. string.format(msg, ...))
end

-- Ways to open the window besides /gsm: a key (Bindings.xml; these name it
-- in Options > Keybindings > Goldsmith) and the addon compartment next to the
-- minimap (## AddonCompartmentFunc in the TOC)
BINDING_HEADER_GOLDSMITH = "Goldsmith"
BINDING_NAME_GOLDSMITH_TOGGLE = "Show or hide the window"
BINDING_NAME_GOLDSMITH_CRAFT_NEXT = "Craft next in the queue"
BINDING_NAME_GOLDSMITH_BUY_NEXT = "Buy next for the queue"
BINDING_NAME_GOLDSMITH_OPEN_ITEM = "Open hovered item"
BINDING_NAME_GOLDSMITH_DISENCHANT = "Disenchant the next item (WoW Forever)"
BINDING_NAME_GOLDSMITH_PEEK = "Hold to see through"

function Goldsmith_OnAddonCompartmentClick()
    addon:ToggleWindow()
end

-- Called when the player confirms a commodity purchase on the AH.
-- Snapshot gold now so the actual cost can be taken from the change in money.
-- Every commodity purchase is recorded so average costs are available for any
-- reagent; items not in a tracked list are saved as Unassigned.
-- Bought at the neutral AH (Booty Bay): kept with the purchase, so what
-- buying there and selling at home makes can be told (user, 2026-12-27:
-- "how much gold did i make from doing that")
local function BoughtWhere()
    return addon.AtNeutralAH and addon:AtNeutralAH() and { neutral = true } or nil
end

local function OnConfirmCommoditiesPurchase(itemID, quantity)
    -- The last purchase, still waiting for its gold to settle: recorded now,
    -- or this one replaces it and it's never saved (Bazaar Bites and Blood
    -- Hunter bought back to back went missing, 2026-10-27)
    if pending and awaitingMoney and GetMoney() < pending.moneyBefore then
        addon:RecordPurchase()
    end
    local itemData = addon.INSCRIPTION_ITEMS[itemID]
    local name = (itemData and itemData.name) or C_Item.GetItemNameByID(itemID)
    if not name then
        pending = nil
        return
    end

    pending = {
        itemID = itemID,
        name = name,
        quantity = quantity,
        moneyBefore = GetMoney(),
        -- Buy next's plan for it, kept with it: the next purchase's would
        -- replace it before this one is recorded
        planned = addon.buyNextPlanned,
    }
    addon.buyNextPlanned = nil
    awaitingMoney = false
end

-- Bought, its gold not settled yet: Buy next waits (the press is ignored)
-- so the next purchase's gold can't be counted as this one's. A few
-- seconds at most, in case the gold never moves.
function addon:PurchaseSettling()
    return pending ~= nil and awaitingMoney and GetTime() - (pending.succeeded or 0) < 5
end

function addon:RecordPurchase()
    local p = pending
    pending = nil
    awaitingMoney = false
    if not p then return end

    local spent = p.moneyBefore - GetMoney()
    if spent <= 0 then return end

    local prof = addon:GetProfessionForItemName(p.name) or "Unassigned"
    addon.ledger:addCost(prof, p.name, p.quantity, spent, "PURCHASE", p.itemID, BoughtWhere())
    -- Bought with Buy next: how far from the plan, in all (user, 2026-10-19:
    -- "show the variance in price we paid vs the plan. keep it short"; the
    -- difference reads quicker than the plan's price each)
    local planned = p.planned
    local plannedText = ""
    if planned and planned.itemID == p.itemID and planned.quantity == p.quantity and planned.cost then
        local diff = spent - planned.cost
        if math.abs(diff) < 100 then
            plannedText = ", on plan"
        else
            plannedText = string.format(", %s %s plan", ChatGold(math.abs(diff)), diff > 0 and "over" or "under")
        end
    end
    addon:Notify("money", "Bought %s x%d for %s (%s each%s)",
        p.name, p.quantity, ChatGold(spent), ChatGold(spent / p.quantity), plannedText)
    addon:ShoppingListBought(p.itemID, p.quantity)
    if addon.QueueBought then addon:QueueBought(p.itemID, p.quantity) end

    if addon.Refresh then
        addon.Refresh()
    end
end

-- Vendor purchases. Only items that belong to a tracked profession (e.g.
-- reagents from a saved recipe) are recorded, so food and other shopping
-- stays out of the ledger. Items bought with currencies are skipped.
local function GetMerchantInfo(index)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(index)
        if info then
            return info.name, info.price, info.stackCount, info.hasExtendedCost
        end
    elseif GetMerchantItemInfo then
        local name, _, price, stackCount, _, _, _, hasExtendedCost = GetMerchantItemInfo(index)
        return name, price, stackCount, hasExtendedCost
    end
end

local function OnBuyMerchantItem(index, quantity)
    local name, price, stackCount, hasExtendedCost = GetMerchantInfo(index)
    if not name or not price or price <= 0 or hasExtendedCost then return end

    local prof = addon:GetProfessionForItemName(name)
    if not prof then return end

    -- price is for one stack of stackCount items
    stackCount = (stackCount and stackCount > 0) and stackCount or 1
    local units = quantity or stackCount
    local total = math.floor(price / stackCount * units + 0.5)

    addon.ledger:addCost(prof, name, units, total, "PURCHASE", GetMerchantItemID(index))
    addon:Notify("money", "Bought %s x%d from a vendor for %s", name, units, ChatGold(total))

    if addon.Refresh then
        addon.Refresh()
    end
end

-- Sales are recorded when you collect the gold from an "Auction successful"
-- mail, but only once your gold actually goes up by that mail's amount. A
-- collect that doesn't go through (e.g. the mailbox closes first) records
-- nothing, so the same mail can't be counted again later.
local pendingSales = {}
local knownMoney = nil
local SALE_TIMEOUT = 15

-- After the sale lines, the gold they brought in (user, 2026-10-27:
-- "after we display all of the lines can we have a total"): once no AH
-- sale is left in the mailbox, or it closes, for two or more sales.
-- What it sold for, not profit: a sale's profit depends on where the item
-- came from (crafted, bought, a patron bag, an order's reward), which a
-- chat line can't explain; History does (user, 2026-10-27: "a can of
-- worms of complexity and questions and confusion").
local TOTAL_CHECK = 1
local saleRun
local function FlushSaleRun()
    local r = saleRun
    saleRun = nil
    if not r or r.sales < 2 then return end
    addon:Notify("money", "Total: %s", addon:Colorize(addon:FormatMoney(r.gold), "profit"))
end
local function SalesLeftInMail()
    local shown, total = GetInboxNumItems()
    if total and shown and total > shown then return true end
    for i = 1, shown or 0 do
        local money = select(5, GetInboxHeaderInfo(i))
        if money and money > 0 and GetInboxInvoiceInfo(i) == "seller" then return true end
    end
    return false
end
local function AddToSaleRun(gold)
    saleRun = saleRun or { gold = 0, sales = 0 }
    saleRun.gold, saleRun.sales = saleRun.gold + gold, saleRun.sales + 1
    C_Timer.After(TOTAL_CHECK, function() addon:CheckSaleTotal() end)
end
function addon:FlushSaleTotal() FlushSaleRun() end
-- Also on each inbox update: the sale mail may still show its gold a
-- moment after it's taken. Not while a sale waits for its gold.
function addon:CheckSaleTotal()
    if saleRun and #pendingSales == 0 and not SalesLeftInMail() then FlushSaleRun() end
end

-- Whether Goldsmith recorded a deposit for this item in the 32 days before
-- (AH mail lasts 30 days, a listing up to 2)
local function DepositOnRecord(itemName)
    local since = time() - 32 * 86400
    for _, e in ipairs(GoldsmithDB.entries or {}) do
        if e.type == "COST" and e.kind == "DEPOSIT" and e.item == itemName and (e.timestamp or 0) >= since then
            return true
        end
    end
    return false
end

local function RecordSale(sale)
    local prof = addon:GetProfessionForItemName(sale.itemName) or "Unassigned"
    -- Posted before Goldsmith recorded deposits: its deposit was never
    -- counted as a cost, so the refund isn't income either (a 1s refund
    -- made a losing sale look 1s better; stress test, 2026-10-21)
    if (sale.depositRefund or 0) > 0 and not DepositOnRecord(sale.itemName) then
        sale.net = sale.net - sale.depositRefund
        sale.depositRefund = 0
    end

    -- Which quality it was, from your post at that price (the mail only
    -- names it), so silver and gold aren't costed as a blend
    local itemID = sale.bid and sale.count and sale.count > 0
        and addon:MatchSaleToPost(sale.itemName, sale.count, sale.bid / sale.count) or nil
    -- Snapshot what the items cost you now, so the sale's profit doesn't
    -- shift later as material prices change
    local unitCost, partial, costSource = addon:SaleCostBasis(sale.itemName, sale.count, itemID)
    local costBasis = unitCost and math.floor(unitCost * sale.count + 0.5)
    -- Forever: the pending sale's time is when it really sold. The mail's
    -- days left can read a full 30 when opened hours later (a Heavy
    -- Weightstone sold 17:06 was saved as 00:45; user, 2026-11-19).
    local soldAt = sale.soldAt
    local pendingAt, offAH = addon:ClearPendingSale(sale.itemName, sale.count, sale.soldAt)
    if pendingAt and (not soldAt or pendingAt < soldAt) then soldAt = pendingAt end
    addon.ledger:addRevenue(prof, sale.itemName, sale.count, sale.net, costBasis, partial, sale.depositRefund,
        costBasis and costSource, itemID, { soldAt = soldAt, neutral = sale.neutral })
    -- Less what came off the AH count when it sold (pending, offAH)
    if sale.count - offAH > 0 then addon:AuctionSold(sale.itemName, sale.count - offAH, itemID) end

    -- One line: the item and the gold it brought in (user, 2026-10-27:
    -- "its too much text"). Its profit is in History, which explains it
    -- (see the total above).
    addon:Notify("money", "Sold %s: %s", sale.itemName, addon:Colorize(addon:FormatMoney(sale.net), "profit"))
    AddToSaleRun(sale.net)
end

local function OnTakeMailMoney(index)
    local _, _, _, _, money, _, daysLeft = GetInboxHeaderInfo(index)
    if not money or money <= 0 then return end

    local invoiceType, itemName, _, bid, _, deposit, consignment, _, _, _, count = GetInboxInvoiceInfo(index)
    if invoiceType ~= "seller" or not itemName then return end

    -- Clicking the gold and looting the whole mail can both fire for one mail
    local key = table.concat({ itemName, bid, count or 1, daysLeft }, ":")
    for _, sale in ipairs(pendingSales) do
        if sale.key == key then return end
    end

    if #pendingSales == 0 then
        knownMoney = GetMoney()
    end

    table.insert(pendingSales, {
        key = key,
        money = money,
        itemName = itemName,
        count = count or 1,
        -- The deposit is logged as a cost when posting, so its refund counts as revenue
        net = bid + (deposit or 0) - (consignment or 0),
        depositRefund = deposit or 0,
        -- Sold at the neutral AH, from its cut (15% there, 5% at yours)
        neutral = addon.isForever and bid and bid > 0 and (consignment or 0) / bid > 0.10 or nil,
        -- What it sold for before the cut, to match it to your post (its quality)
        bid = bid,
        -- When it sold (the entry's timestamp is when you collected it): the
        -- mail arrived then, and AH mail lasts 30 days
        soldAt = daysLeft and daysLeft <= 30 and time() - math.floor((30 - daysLeft) * 86400) or nil,
        time = GetTime(),
    })
end

-- Match a gold increase to waiting sales: one mail's exact amount, or
-- several mails in a row if the game reports them together.
local function OnMoneyIncreased(increase)
    local now = GetTime()
    for i = #pendingSales, 1, -1 do
        if now - pendingSales[i].time > SALE_TIMEOUT then
            table.remove(pendingSales, i)
        end
    end

    local matched
    for i, sale in ipairs(pendingSales) do
        if sale.money == increase then
            matched = { i }
            break
        end
    end
    if not matched then
        local sum = 0
        for i, sale in ipairs(pendingSales) do
            sum = sum + sale.money
            if sum == increase then
                matched = {}
                for j = 1, i do
                    table.insert(matched, j)
                end
                break
            end
        end
    end
    if not matched then return end

    -- Remove from the back so indexes stay valid, then record in mail order
    local sales = {}
    for n = #matched, 1, -1 do
        table.insert(sales, 1, table.remove(pendingSales, matched[n]))
    end
    for _, sale in ipairs(sales) do
        RecordSale(sale)
    end
    if addon.Refresh then
        addon.Refresh()
    end
end

-- Deposits are worked out when an auction is posted and recorded once the AH
-- confirms it was created. Posts are confirmed in order, so a queue matches them.
local pendingPosts = {}
-- A post the game didn't confirm in POST_TIMEOUT never went up: no auction,
-- no deposit, and no message from the game (user, 2026-11-05: 5 of 9 Linen
-- Bag posts). Says so, with the game's error if there was one, and keeps
-- the details in GoldsmithDB.postFails to find out why. Forgets the post,
-- so a sale can't match a price that was never listed.
local POST_TIMEOUT = 5
local POST_FAILS_KEPT = 20
local function PostUnconfirmed(post)
    for i, p in ipairs(pendingPosts) do
        if p == post then
            table.remove(pendingPosts, i)
            local posts = GoldsmithDB.posts or {}
            for j = #posts, 1, -1 do
                if posts[j] == post.remembered then table.remove(posts, j) break end
            end
            GoldsmithDB.postFails = GoldsmithDB.postFails or {}
            local fails = GoldsmithDB.postFails
            table.insert(fails, { time = time(), name = post.name, quantity = post.quantity, deposit = post.deposit,
                bid = post.bid, buyout = post.buyout, duration = post.duration, reason = post.reason })
            while #fails > POST_FAILS_KEPT do table.remove(fails, 1) end
            -- Items take whole silver in Forever; the window lets you type
            -- copper and the game drops the post without a word (5 Linen
            -- Bag posts failed with copper, all whole silver ones worked;
            -- commodities take copper). User, 2026-11-06.
            if post.item and ((post.buyout or 0) % 100 ~= 0 or (post.bid or 0) % 100 ~= 0) then
                addon:Notify("loss", "%s didn't post: item prices can't have copper. Use whole silver.", post.name or "An item")
            elseif post.reason then
                addon:Notify("loss", "%s didn't post: %s", post.name or "An item", post.reason)
            else
                addon:Notify("loss", "%s didn't post. Check your Auctions tab.", post.name or "An item")
            end
            return
        end
    end
end

local function QueuePost(itemLocation, deposit, quantity, details)
    if not deposit or deposit <= 0 then return end
    if not C_Item.DoesItemExist(itemLocation) then return end
    -- The exact item and its Goldsmith Data sell level when posted, to check
    -- later how well levels predict what sells (GoldsmithData
    -- tools/score-levels.js)
    local itemID = C_Item.GetItemID(itemLocation)
    local post = details or {}
    post.name = C_Item.GetItemName(itemLocation)
    post.itemID = itemID
    post.level = addon:GetSellLevel(itemID)
    post.quantity = quantity
    post.deposit = deposit
    post.time = GetTime()
    table.insert(pendingPosts, post)
    C_Timer.After(POST_TIMEOUT, function() PostUnconfirmed(post) end)
end

-- What you post, by exact item and price per unit (GoldsmithDB.posts), so a
-- sale mail, which only names the item, can be matched to its quality by
-- price: silver and gold of a crafted item sell for very different prices,
-- and were costed as a blend of both (user, 2026-10-10). Kept 3 days (the
-- longest an auction runs is 2), at most POSTS_KEPT.
local POSTS_KEPT, POST_DAYS = 300, 3
local function RememberPost(itemLocation, quantity, unitPrice)
    if not (quantity and quantity > 0 and unitPrice and unitPrice > 0) then return end
    if not C_Item.DoesItemExist(itemLocation) then return end
    GoldsmithDB.posts = GoldsmithDB.posts or {}
    local posts = GoldsmithDB.posts
    local post = { name = C_Item.GetItemName(itemLocation), itemID = C_Item.GetItemID(itemLocation),
        unitPrice = unitPrice, left = quantity, time = time() }
    table.insert(posts, post)
    local cutoff = time() - POST_DAYS * 86400
    while posts[1] and (#posts > POSTS_KEPT or posts[1].time < cutoff) do table.remove(posts, 1) end
    return post
end

-- The exact item a sale was most likely of: your post of that name, still
-- on the AH, whose price per unit is closest to the sale's. Takes the sold
-- units off it. nil when nothing matches (no post seen, or only of
-- another name).
function addon:MatchSaleToPost(itemName, count, unitPrice)
    local best, bestGap
    for _, post in ipairs(GoldsmithDB.posts or {}) do
        if post.name == itemName and (post.left or 0) > 0 and unitPrice and unitPrice > 0 then
            local gap = math.abs(post.unitPrice - unitPrice) / unitPrice
            if not bestGap or gap < bestGap then best, bestGap = post, gap end
        end
    end
    if not best then return nil end
    best.left = math.max(best.left - (count or 1), 0)
    return best.itemID
end

-- Posted under what yours cost you, after the AH cut: Goldsmith doesn't
-- post (the AH window or Auctionator does), so it can't stop it, only say
-- so right after, while cancelling costs just the deposit (error review,
-- 2026-10-23). Only from a real cost (your crafts or what you paid), not
-- a recipe's estimate, so a guess never cries wolf.
-- A chat line only: no raid warning or sound. Posting a pile of patron
-- order bag loot set one off per item (user, 2026-10-26: "in current
-- state this will get annoying even with no sound"). Once per item every
-- POST_WARN_GAP, so posting the same item again stays quiet.
local AH_CUT = 0.05
local POST_WARN_GAP = 15 * 60
local postWarned = {}

-- What one you're posting cost you in gold spent, for the warning below
-- and the posting screen's break-even (PostInfo.lua): your crafts or what
-- you paid, never a recipe's estimate. Gathered and payout bag loot count
-- at the AH price for a sale's profit, so their break-even sat over the
-- market and every post of patron order bag loot warned (user,
-- 2026-10-26). Here only the gold you spent counts; those are free.
-- Returns the cost each, or nil.
-- The ones you hold, as the tooltip's "yours cost you": crafts and
-- purchases together. Crafts alone left bought ones out, so the posting
-- screen said break-even 64c and the tooltip 74c (user, 2026-11-11:
-- Coarse Weightstone, 29 crafted and the rest bought).
function addon:PostCost(itemID, name, quantity)
    local cost, _, source = addon:GetUnitCostBasis(name, quantity, itemID)
    if not cost or cost <= 0 or (source ~= "crafted" and source ~= "paid") then return nil end
    -- Crafts at the gold they took: 10 Mithril Bars smelted from mined ore
    -- "posted at a loss" at the ore's price (user, 2026-11-30)
    cost = addon:GoldSpentEach(name, nil, itemID) or cost
    if cost <= 0 then return nil end
    return cost
end

local function CheckPostPrice(itemLocation, quantity, unitPrice)
    if not (unitPrice and unitPrice > 0 and C_Item.DoesItemExist(itemLocation)) then return end
    local itemID, name = C_Item.GetItemID(itemLocation), C_Item.GetItemName(itemLocation)
    local cost = addon:PostCost(itemID, name, quantity)
    if not cost then return end
    local breakEven = cost / (1 - AH_CUT)
    if unitPrice >= breakEven then return end
    local key = itemID or name
    if key and postWarned[key] and GetTime() - postWarned[key] < POST_WARN_GAP then return end
    if key then postWarned[key] = GetTime() end
    -- Red with a warning icon, and the loss itself: two prices to compare
    -- didn't stand out among the game's lines (user, 2026-10-27)
    addon:Notify("loss", "%s posted at %s: a loss of %s each (break-even %s). Cancel it if that's a mistake.",
        name or "An item", addon:FormatMoney(unitPrice), addon:FormatMoney(cost - unitPrice * (1 - AH_CUT)),
        addon:FormatMoney(breakEven))
end

local function OnPostCommodity(itemLocation, duration, quantity, unitPrice)
    if not C_Item.DoesItemExist(itemLocation) then return end
    local itemID = C_Item.GetItemID(itemLocation)
    local remembered = RememberPost(itemLocation, quantity, unitPrice)
    QueuePost(itemLocation, C_AuctionHouse.CalculateCommodityDeposit(itemID, duration, quantity), quantity,
        { remembered = remembered, buyout = unitPrice, duration = duration })
    pcall(CheckPostPrice, itemLocation, quantity, unitPrice)
end

-- An item's bid and buyout are for each one: quantity 2 posts two
-- auctions at that price. Divided by the quantity, 2 Linen Reagent Bags at
-- 5s each were "posted at 2s 50c: a loss" (user, 2026-11-07).
local function OnPostItem(itemLocation, duration, quantity, bid, buyout)
    local price = buyout or bid
    local remembered = RememberPost(itemLocation, quantity, price)
    QueuePost(itemLocation, C_AuctionHouse.CalculateItemDeposit(itemLocation, duration, quantity), quantity,
        { remembered = remembered, item = true, bid = bid, buyout = buyout, duration = duration })
    if price and quantity and quantity > 0 then pcall(CheckPostPrice, itemLocation, quantity, price) end
end

-- The game's red error while a post waits: why it didn't go up
local postErrors = CreateFrame("Frame")
postErrors:RegisterEvent("UI_ERROR_MESSAGE")
postErrors:SetScript("OnEvent", function(_, _, _, message)
    local post = pendingPosts[#pendingPosts]
    if post then post.reason = message end
end)

local function RecordDeposit()
    local post = table.remove(pendingPosts, 1)
    if not post or not post.name then return end

    local prof = addon:GetProfessionForItemName(post.name) or "Unassigned"
    addon.ledger:addCost(prof, post.name, post.quantity, post.deposit, "DEPOSIT", nil,
        { postedID = post.itemID, sellLevel = post.level, neutral = addon.AtNeutralAH and addon:AtNeutralAH() or nil })
    addon:Notify("money", "Posted %s x%d, deposit %s", post.name, post.quantity, ChatGold(post.deposit))

    if addon.Refresh then
        addon.Refresh()
    end
end

-- Professions Goldsmith knows about, from saved recipes, tracked items and
-- the log, sorted by name. Unassigned isn't included.
function addon:GetProfessions()
    -- Inscription always (the addon began as an Inscription tool), except
    -- in Forever, which has none yet: it sat in the profession filter with
    -- nothing under it (user, 2026-11-17)
    local seen = { Inscription = not addon.isForever or nil }
    local function add(prof)
        if type(prof) == "string" and prof ~= "Unassigned" and addon:IsCraftingProfession(prof) then
            seen[prof] = true
        end
    end
    for _, recipe in pairs(GoldsmithDB.recipes or {}) do add(recipe.profession) end
    for _, prof in pairs(GoldsmithDB.products or {}) do add(prof) end
    for _, prof in pairs(GoldsmithDB.reagents or {}) do add(prof) end
    for _, e in ipairs(addon.ledger:getAll()) do add(e.profession) end
    for _, c in pairs(GoldsmithDB.characters or {}) do
        for prof in pairs(c.professions or {}) do add(prof) end
    end

    local list = {}
    for prof in pairs(seen) do
        table.insert(list, prof)
    end
    table.sort(list)
    return list
end

-- Profession icons. Your own professions' icons come from the game and are
-- remembered in GoldsmithDB.professionIcons; the rest fall back to these.
local FALLBACK_ICONS = {
    Alchemy = "Interface\\Icons\\Trade_Alchemy",
    Blacksmithing = "Interface\\Icons\\Trade_BlackSmithing",
    Cooking = "Interface\\Icons\\INV_Misc_Food_15",
    Enchanting = "Interface\\Icons\\Trade_Engraving",
    Engineering = "Interface\\Icons\\Trade_Engineering",
    Inscription = "Interface\\Icons\\INV_Inscription_Tradeskill01",
    Jewelcrafting = "Interface\\Icons\\INV_Misc_Gem_01",
    Leatherworking = "Interface\\Icons\\Trade_LeatherWorking",
    Tailoring = "Interface\\Icons\\Trade_Tailoring",
}

local function LearnProfessionIcons()
    GoldsmithDB.professionIcons = GoldsmithDB.professionIcons or {}
    for _, index in ipairs({ GetProfessions() }) do
        local name, icon = GetProfessionInfo(index)
        if name and icon then
            GoldsmithDB.professionIcons[name] = icon
        end
    end
end

function addon:GetProfessionIcon(prof)
    return (GoldsmithDB.professionIcons and GoldsmithDB.professionIcons[prof]) or FALLBACK_ICONS[prof]
end

-- Inline icon for putting in front of text, or "" if there's none
-- A name in its class's color, as Stats and the Characters tab show them;
-- for picking a character from a menu at a glance (user, 2026-12-25)
function addon:ClassColoredName(name, class)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color and color.colorStr then return "|c" .. color.colorStr .. name .. "|r" end
    return name
end

-- The same for a character key ("Name-Realm")
function addon:ClassColoredChar(key, name)
    local c = key and GoldsmithDB.characters and GoldsmithDB.characters[key]
    return addon:ClassColoredName(name or (c and c.name) or (key and key:match("^([^-]+)")) or "?", c and c.class)
end

function addon:ProfessionIconText(prof)
    local icon = addon:GetProfessionIcon(prof)
    return icon and ("|T" .. icon .. ":14:14|t ") or ""
end

-- The game's concentration icon sized to the text, with a space after, from
-- any concentration currency Goldsmith has seen (learned when a profession
-- is opened); nil until one is known. Used in place of the word "conc":
-- "conc +859.10g" read as 859 concentration (user, 2026-10-16).
local concIcon
function addon:ConcentrationIconText()
    if concIcon then return concIcon end
    for _, id in pairs(GoldsmithDB.concentrationCurrency or {}) do
        if type(id) == "number" and id > 0 then
            local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
            if ok and info and info.iconFileID then
                concIcon = "|T" .. info.iconFileID .. ":0|t "
                return concIcon
            end
        end
    end
end

-- Assign every entry for an item to a profession, now and in future.
-- "Unassigned" takes it out of every profession.
function addon:AssignItem(itemName, prof)
    GoldsmithDB.products[itemName] = prof
    addon:ReassignProfessions()
    if prof == "Unassigned" then
        Print("%s is no longer counted under a profession.", itemName)
    else
        Print("%s is now tracked as %s.", itemName, prof)
    end
end

-- Work out each entry's profession again from the current item lists.
function addon:ReassignProfessions()
    for _, e in ipairs(addon.ledger:getAll()) do
        e.profession = addon:GetProfessionForItemName(e.item) or "Unassigned"
    end
    if addon.Refresh then
        addon.Refresh()
    end
end

-- A purchase is recorded a moment after the last change in gold
local settleCount = 0
local function SettleMoney()
    settleCount = settleCount + 1
    local mine = settleCount
    C_Timer.After(1, function()
        if mine == settleCount and awaitingMoney and pending and GetMoney() < pending.moneyBefore then
            addon:RecordPurchase()
        end
    end)
end

-- AH items (anything that isn't a commodity: mostly gear, which stays worth
-- buying in Forever, user 2026-11-05). The commodity hook above never saw
-- them, so weapons bought for Buy to vendor left no record. PlaceBid names
-- the auction, and the item's listings say what it is. Only buyouts count:
-- a lower bid can be outbid and its gold comes back. Recorded when the game
-- says it went through or when that exact gold leaves, whichever is first.
local ITEM_BUY_TIMEOUT = 30
local itemBuys = {}
-- The last few items searched, newest first: only the newest was looked
-- in, so a search for something else in between lost the buy
local searchedKeys = {}
local SEARCHED_KEPT = 8

local function FindAuction(auctionID)
    local api = C_AuctionHouse
    if not api.GetNumItemSearchResults then return nil end
    for _, key in ipairs(searchedKeys) do
        local ok, count = pcall(api.GetNumItemSearchResults, key)
        for i = 1, ok and count or 0 do
            local okR, r = pcall(api.GetItemSearchResultInfo, key, i)
            if okR and type(r) == "table" and r.auctionID == auctionID then return r end
        end
    end
    return nil
end

local function Searched(key)
    if type(key) ~= "table" then return end
    for i = #searchedKeys, 1, -1 do
        local k = searchedKeys[i]
        if k.itemID == key.itemID and (k.itemSuffix or 0) == (key.itemSuffix or 0)
            and (k.itemLevel or 0) == (key.itemLevel or 0) then table.remove(searchedKeys, i) end
    end
    table.insert(searchedKeys, 1, key)
    searchedKeys[SEARCHED_KEPT + 1] = nil
end

-- A buyout missed when it was made: its "Auction won" mail says what and
-- for how much, so taking the item out records it then. A Beaded Orb of
-- Arcane Wrath from Buy to vendor left no purchase, so no cost in its
-- tooltip (user, Forever, 2026-11-13; why it was missed isn't known).
-- A purchase of that item from the last 32 days (AH mail lasts 30) with
-- some not yet matched to a mail (e.wonQty) means it was recorded already:
-- the same amount first, else the oldest. A stack can come in several
-- mails, so it's counted by quantity.
local wonMailsTaken = {}
-- How far a buy's other mails can be from it, in seconds
local MAIL_SPLIT_WINDOW = 3600

-- A take the game turned down (MAIL_FAILED) is taken back, so the retry
-- counts once. TSM's Open all tries a failed mail again on its next pass,
-- and by then the mail's days left (in the key above) had moved: the
-- retry found its purchase already matched and wrote a second one. 6 of
-- 67 disenchant buys on 2026-11-29 (Glowstar Rod 4g, Burnside Rifle
-- 4g 20s, a Salvager...: 9.3g never spent), and Solid Stone x92 on 11-26.
-- Only the latest take, until it's answered: openers (TSM, the game's
-- Open all) wait for each answer before the next.
-- { key, entry, created, prevWon, at }
local wonTake

local function OnTakeWonItem(index)
    local invoiceType, invoiceName, _, bid, _, _, _, _, _, _, count = GetInboxInvoiceInfo(index)
    if invoiceType ~= "buyer" or not invoiceName or type(bid) ~= "number" or bid <= 0 then
        wonTake = nil
        return
    end
    local daysLeft = select(7, GetInboxHeaderInfo(index))
    count = count or 1
    -- The mail by when it arrived (to the second): its days left move on
    -- between a take and a retry of it, its arrival doesn't. A retry the
    -- game's answer didn't undo wrote a second purchase (Regal Mantle of
    -- Arcane Protection, 2026-11-29: one bought, two in the ledger).
    local sent = type(daysLeft) == "number" and math.floor(time() - (30 - daysLeft) * 86400 + 0.5)
    local base = table.concat({ invoiceName, bid, count }, ":")
    local key = base .. ":" .. tostring(sent or daysLeft)
    -- The same mail again (TakeInboxItem and AutoLootMailItem, a retry): its take stays
    if wonMailsTaken[key] or (sent and (wonMailsTaken[base .. ":" .. (sent - 1)] or wonMailsTaken[base .. ":" .. (sent + 1)])) then
        return
    end
    wonMailsTaken[key] = true
    wonTake = nil
    local _, itemID = GetInboxItem(index, 1)
    if type(itemID) ~= "number" then itemID = nil end
    local link = GetInboxItemLink(index, 1)
    local name = type(link) == "string" and link:match("%[(.-)%]")
    name = name and name:gsub("%s*|A.-|a", "")
    -- A name not loaded yet is blank: the invoice's, else the item's. None
    -- at all: matched by item (2026-11-29: a Hillman's Shoulders mail with
    -- no name wrote a second purchase, named "")
    if not name or name == "" then name = invoiceName ~= "" and invoiceName or nil end
    if not name and itemID then name = C_Item.GetItemNameByID(itemID) end
    if name == "" then name = nil end
    local since, match = time() - 32 * 86400, nil
    for _, e in ipairs(addon.ledger:getAll()) do
        if e.type == "COST" and e.kind == "PURCHASE" and (e.timestamp or 0) >= since
            and (name and (e.item == name or e.item == invoiceName) or not name and itemID and e.itemID == itemID)
            and (e.wonQty or 0) < (e.quantity or 1) then
            if e.totalCopper == bid then match = e break end
            match = match or e
        end
    end
    if match then
        wonTake = { key = key, entry = match, prevWon = match.wonQty, at = GetTime() }
        match.wonQty = math.min((match.wonQty or 0) + count, match.quantity or 1)
        return
    end
    -- When it arrived (bought then, give or take): the mail's 30 days
    local arrived = daysLeft and daysLeft <= 30 and time() - math.floor((30 - daysLeft) * 86400) or time()
    -- A stack already matched in full, same price and amount, from the
    -- last hour: this is another of its own mails. Forever sends a big
    -- buy in several, each invoiced for the whole buy, and days left is
    -- only read when the inbox updates, so the key above drifts with every
    -- second spent taking them: 280 Mithril Ore written four times, Long
    -- Elegant Feather x40 twice (user, 2026-12-01: "the history shows i
    -- spent way more"). Single items aren't sent that way.
    if count > 1 then
        for _, e in ipairs(addon.ledger:getAll()) do
            if e.type == "COST" and e.kind == "PURCHASE" and e.totalCopper == bid and e.quantity == count
                and (e.wonQty or 0) >= count and math.abs((e.timestamp or 0) - arrived) <= MAIL_SPLIT_WINDOW
                and (name and (e.item == name or e.item == invoiceName) or itemID and e.itemID == itemID) then
                return
            end
        end
    end
    name = name or invoiceName
    local prof = addon:GetProfessionForItemName(name) or "Unassigned"
    local added = addon.ledger:addCost(prof, name, count, bid, "PURCHASE", itemID,
        { timestamp = arrived, wonQty = count, fromMail = true })
    wonTake = added and { key = key, entry = added, created = true, at = GetTime() }
    addon:Notify("money", "Bought %s for %s (from its AH mail)", name, ChatGold(bid))
    if addon.Refresh then addon.Refresh() end
end

local WON_TAKE_ANSWER = 10
-- Turned down with only an error on screen: bags full (the user's
-- Blasthorn Bow, 2026-11-29: "i had run out of inventory space for that
-- bow when taking out of the mail"), or one more than you can carry.
-- Other errors (out of range, not enough mana) say nothing about the take.
local TAKE_ERRORS = {}
for _, key in ipairs({ "ERR_INV_FULL", "ERR_BAG_FULL", "ERR_ITEM_MAX_COUNT", "ERR_MAIL_DATABASE_ERROR" }) do
    if _G[key] then TAKE_ERRORS[_G[key]] = true end
end
local wonEvents = CreateFrame("Frame")
for _, event in ipairs({ "MAIL_FAILED", "MAIL_SUCCESS", "CLOSE_INBOX_ITEM", "MAIL_CLOSED", "UI_ERROR_MESSAGE" }) do
    wonEvents:RegisterEvent(event)
end
wonEvents:SetScript("OnEvent", function(_, event, _, message)
    local failed = event == "MAIL_FAILED"
    if event == "UI_ERROR_MESSAGE" then
        if type(message) ~= "string" or (issecretvalue and issecretvalue(message)) or not TAKE_ERRORS[message] then return end
        failed = true
    end
    local take = wonTake
    wonTake = nil
    if not failed or not take or GetTime() - take.at > WON_TAKE_ANSWER then return end
    if take.created then
        addon.ledger:remove(take.entry.id)
    else
        take.entry.wonQty = take.prevWon
    end
    wonMailsTaken[take.key] = nil
    if addon.Refresh then addon.Refresh() end
end)

-- Purchases written twice by that retry, before the fix (once): the
-- second copy came from the mail, so it's out of order (written after
-- later buys), within 15 s of its twin, with the same character, item,
-- quantity and price, both matched to a mail. Two real buys alike are
-- written in order, so they stay.
function addon:RepairMailDuplicates()
    if GoldsmithDB.mailDuplicatesRepaired then return end
    local all, drop = addon.ledger:getAll(), {}
    for bi, b in ipairs(all) do
        if b.type == "COST" and b.kind == "PURCHASE" and b.wonQty and b.wonQty == b.quantity then
            for ai = bi - 1, math.max(bi - 300, 1), -1 do
                local a = all[ai]
                local gap = (b.timestamp or 0) - (a.timestamp or 0)
                if a.type == "COST" and a.kind == "PURCHASE" and gap >= 0 and gap <= 15
                    and a.character == b.character and a.item == b.item and a.quantity == b.quantity
                    and a.totalCopper == b.totalCopper and a.wonQty == a.quantity and not drop[a.id] then
                    local outOfOrder = false
                    for ci = ai + 1, bi - 1 do
                        if (all[ci].timestamp or 0) > (b.timestamp or 0) + 1 then outOfOrder = true break end
                    end
                    if outOfOrder then drop[b.id] = true end
                    break
                end
            end
        end
    end
    local n, gold = 0, 0
    for id in pairs(drop) do
        local e = addon.ledger:remove(id)
        if e then n, gold = n + 1, gold + (e.totalCopper or 0) end
    end
    if n > 0 then
        addon:Notify("money", "Removed %d purchases saved twice (%s never spent)", n, ChatGold(gold))
    end
    GoldsmithDB.mailDuplicatesRepaired = true
end

-- Stacks written again by a later mail of the same buy, before the fix
-- above (once). The copy came from the mail, so it's out of order
-- (written after later entries), or has no name (not loaded yet), or
-- follows a copy within seconds. Same character, amount and price, both
-- matched to their mails, within 15 minutes. Real buys alike are written
-- in order, so they stay.
function addon:RepairMailSplitDuplicates()
    if GoldsmithDB.mailSplitRepaired then return end
    local all, drop = addon.ledger:getAll(), {}
    local function Full(e)
        return e.type == "COST" and e.kind == "PURCHASE" and (e.quantity or 0) > 1 and e.wonQty == e.quantity
    end
    for bi, b in ipairs(all) do
        if Full(b) then
            for ai = bi - 1, math.max(bi - 300, 1), -1 do
                local a = all[ai]
                local gap = (b.timestamp or 0) - (a.timestamp or 0)
                if Full(a) and a.character == b.character and a.quantity == b.quantity and a.totalCopper == b.totalCopper
                    and (a.item == b.item or (a.item == "" or b.item == "") and a.itemID and a.itemID == b.itemID)
                    and gap >= -2 and gap <= 900 then
                    local copy = (drop[a.id] and gap <= 15) or (b.item == "" and a.item ~= "")
                    if not copy then
                        for ci = ai + 1, bi - 1 do
                            if (all[ci].timestamp or 0) > (b.timestamp or 0) + 1 then copy = true break end
                        end
                    end
                    if copy then drop[b.id] = true end
                    break
                end
            end
        end
    end
    local n, gold = 0, 0
    for id in pairs(drop) do
        local e = addon.ledger:remove(id)
        if e then n, gold = n + 1, gold + (e.totalCopper or 0) end
    end
    if n > 0 then
        addon:Notify("money", "Removed %d purchases saved twice from their AH mails (%s never spent)", n, ChatGold(gold))
    end
    GoldsmithDB.mailSplitRepaired = true
end

-- How many one auction sells. Forever's search rows can say more than the
-- item stacks to, with the buyout for one: Red Leather Bag (stack 1) came
-- back 8 at 18s, so it counted as 2s 25c each and Buy to vendor took it for
-- under its 8s 75c vendor price (user, 2026-11-06). Never over a stack, and
-- one when the stack isn't known: a price per item too high only skips a
-- flip, too low loses gold.
function addon:AuctionQuantity(r, itemID)
    local ok, stack = pcall(C_Item.GetItemMaxStackSizeByID, itemID)
    if not ok or type(stack) ~= "number" or stack < 1 then return 1 end
    return math.min(r.quantity or 1, stack)
end

-- First Aid saved as "Aid" in Forever's launch week: a skill line's last
-- word was taken as its profession before 2.7.6 checked it was one. Stats
-- listed "5. Aid" under First Aid (user, 2026-11-10). Only when one of your
-- characters has First Aid, so a real profession called Aid is left alone.
function addon:RepairAidProfession()
    if GoldsmithDB.aidRepaired then return end
    local hasFirstAid = false
    for _, c in pairs(GoldsmithDB.characters or {}) do
        if c.professions and c.professions["First Aid"] then hasFirstAid = true end
    end
    if not hasFirstAid then return end
    for _, e in ipairs(addon.ledger:getAll()) do
        if e.profession == "Aid" then e.profession = "First Aid" end
    end
    for _, map in ipairs({ GoldsmithDB.reagents or {}, GoldsmithDB.products or {} }) do
        for name, prof in pairs(map) do
            if prof == "Aid" then map[name] = "First Aid" end
        end
    end
    -- Proc stats kept under Aid were First Aid's: they move over when
    -- First Aid has none yet, else they go (First Aid has no procs)
    for _, c in pairs(GoldsmithDB.characters or {}) do
        local cal = c.calibration
        if cal and cal.Aid then
            if not cal["First Aid"] then cal["First Aid"] = cal.Aid end
            cal.Aid = nil
        end
    end
    GoldsmithDB.aidRepaired = true
end

-- Forever has no Inscription, but Silverleaf and Earthroot are on the
-- built-in Inscription list, so buying or posting them there was saved
-- as Inscription (user, 2026-11-15: "Inscription -1s" in Profit by
-- profession). Real Forever only, not the /gsm forever test on retail.
function addon:RepairForeverInscription()
    if addon.foreverTest or not addon.isForever or GoldsmithDB.foreverInscriptionRepaired then return end
    for _, e in ipairs(addon.ledger:getAll()) do
        if e.profession == "Inscription" then
            e.profession = addon:GetProfessionForItemName(e.item) or "Unassigned"
        end
    end
    for _, map in ipairs({ GoldsmithDB.reagents or {}, GoldsmithDB.products or {} }) do
        for name, prof in pairs(map) do
            if prof == "Inscription" then map[name] = nil end
        end
    end
    GoldsmithDB.foreverInscriptionRepaired = true
end

-- Purchases recorded before AuctionQuantity with more than the item stacks
-- to (Forever, 2.8.0-beta): one each. An item the game hasn't loaded waits
-- for the next login.
function addon:RepairAuctionQuantities()
    if not addon.isForever or GoldsmithDB.auctionQuantitiesRepaired then return end
    local waiting = false
    for _, e in ipairs(addon.ledger:getAll()) do
        if e.kind == "PURCHASE" and e.itemID and (e.quantity or 0) > 1 then
            local stack = C_Item.GetItemMaxStackSizeByID(e.itemID)
            if type(stack) ~= "number" then
                waiting = true
            elseif stack == 1 then
                e.quantity = 1
            end
        end
    end
    if not waiting then GoldsmithDB.auctionQuantitiesRepaired = true end
end

-- Confirmed before their gold left: { spent, time }. That gold leaving is
-- theirs, not another buy's at the same price (see MatchItemBuy).
local paidAhead = {}

local function OnPlaceBid(auctionID, bid)
    local r = FindAuction(auctionID)
    local itemID = r and r.itemKey and r.itemKey.itemID
    if not itemID or type(bid) ~= "number" or bid <= 0 or not r.buyoutAmount or bid < r.buyoutAmount then return end
    local now = GetTime()
    for id, b in pairs(itemBuys) do
        if now - b.time > ITEM_BUY_TIMEOUT then itemBuys[id] = nil end
    end
    for i = #paidAhead, 1, -1 do
        if now - paidAhead[i].time > ITEM_BUY_TIMEOUT then table.remove(paidAhead, i) end
    end
    -- The link's name, so "of the Bear" stays on it as it does on sale mail
    local name = type(r.itemLink) == "string" and r.itemLink:match("%[(.-)%]")
    if name then name = name:gsub("%s*|A.-|a", "") end
    name = name or C_Item.GetItemNameByID(itemID)
    if not name or name == "" then return end
    itemBuys[auctionID] = { itemID = itemID, name = name, quantity = addon:AuctionQuantity(r, itemID), spent = bid, time = now }
    knownMoney = knownMoney or GetMoney()
end

-- Several buys at one price in flight (buying down a deal row) and one of
-- them turned down by the AH: the gold of one that went through was put on
-- the one that didn't, and the real one's "went through" recorded it again
-- (user, 2026-11-29: 3 of 101 purchases never happened, 1g15; and names
-- swapped between same-price buys). So gold leaving marks the oldest buy
-- at that price as paid without closing it, and "went through" closes it:
-- if another buy at its price was marked paid instead, that record becomes
-- this one's. Gold leaving after "went through" is that buy's own.
local function AddItemBuy(b)
    local prof = addon:GetProfessionForItemName(b.name) or "Unassigned"
    local entry = addon.ledger:addCost(prof, b.name, b.quantity, b.spent, "PURCHASE", b.itemID, BoughtWhere())
    -- It waits in this character's mail, to disenchant (DisenchantPanel.lua)
    if b.itemID then addon:DisenchantMailed(addon:CharKey(), { { b.itemID, b.quantity or 1 } }) end
    if b.quantity > 1 then
        addon:Notify("money", "Bought %s x%d for %s", b.name, b.quantity, ChatGold(b.spent))
    else
        addon:Notify("money", "Bought %s for %s", b.name, ChatGold(b.spent))
    end
    if addon.Refresh then addon.Refresh() end
    return entry
end

-- The oldest buy at this price, paid (marked by its gold leaving) or not
local function OldestBuy(spent, paid)
    local best
    for auctionID, b in pairs(itemBuys) do
        if b.spent == spent and (b.entry ~= nil) == paid and (not best or b.time < itemBuys[best].time) then best = auctionID end
    end
    return best
end

-- The game says it went through
local function RecordItemBuy(auctionID)
    local b = itemBuys[auctionID]
    if not b then return end
    itemBuys[auctionID] = nil
    if b.entry then return end
    local other = OldestBuy(b.spent, true)
    if other then
        -- Its gold was put on another buy at this price: the record is this one's
        local o = itemBuys[other]
        o.entry.item, o.entry.itemID, o.entry.quantity = b.name, b.itemID, b.quantity
        o.entry = nil
        return
    end
    AddItemBuy(b)
    table.insert(paidAhead, { spent = b.spent, time = GetTime() })
end

-- That exact gold left
local function MatchItemBuy(drop)
    for i, p in ipairs(paidAhead) do
        if p.spent == drop then
            table.remove(paidAhead, i)
            return
        end
    end
    local auctionID = OldestBuy(drop, false)
    if auctionID then
        local b = itemBuys[auctionID]
        b.entry = AddItemBuy(b)
    end
end

-- Selling to a vendor something bought on the AH is a flip: a sale in the
-- ledger marked vendor, so it counts in profit and titles (user,
-- 2026-10-21). Everything else sold to a vendor (junk, loot) stays out.
-- Any character on the realm can sell what another bought and mailed.
local merchantOpen = false

-- How many of count are bought and unsold, what they cost (oldest first)
-- and their name in the ledger
local function BoughtUnsold(itemID, count)
    local index = addon.ledger:index()
    local realm = addon:RealmName()
    -- "of the Bear" and "of the Eagle" share an item ID but not a name
    local bought, names, name = {}, {}, nil
    for _, e in ipairs(index.purchasesByID[itemID] or {}) do
        if (not e.realm or e.realm == realm) and (e.quantity or 0) > 0 then
            bought[#bought + 1] = e
            names[e.item] = true
            name = e.item
        end
    end
    if not name then return 0, 0 end
    local sold = 0
    for itemName in pairs(names) do
        for _, e in ipairs(index.sales[itemName] or {}) do
            if not e.realm or e.realm == realm then sold = sold + (e.quantity or 0) end
        end
    end
    local units, cost = 0, 0
    for _, e in ipairs(bought) do
        local left = e.quantity
        local skip = math.min(sold, left)
        sold, left = sold - skip, left - skip
        local take = math.min(count - units, left)
        if take > 0 then
            units = units + take
            cost = cost + take * (e.totalCopper or 0) / e.quantity
        end
    end
    return units, math.floor(cost + 0.5), name
end

local function OnUseContainerItem(bag, slot)
    if not merchantOpen then return end
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
    if not ok or type(info) ~= "table" or (canaccesstable and not canaccesstable(info)) then return end
    local itemID = info.itemID
    if not itemID or info.hasNoValue then return end
    local sell = select(11, C_Item.GetItemInfo(itemID))
    if not sell or sell <= 0 then return end
    local units, cost, name = BoughtUnsold(itemID, info.stackCount or 1)
    if units == 0 then return end
    -- Only what bought ones still make up of what you hold, newest first
    -- (GetAcquiredCost): bought ones a craft used up aren't in your bags,
    -- and newer skinned or looted ones go first. Skinned Light Leather was
    -- called a flip at -36c against leather bought days before and used
    -- (user, 2026-11-12)
    local _, paidQty = addon:GetAcquiredCost(name, itemID)
    paidQty = paidQty or 0
    if paidQty < units then
        if paidQty <= 0 then return end
        cost, units = math.floor(cost * paidQty / units + 0.5), paidQty
    end
    local total = sell * units
    local prof = addon:GetProfessionForItemName(name) or "Unassigned"
    addon.ledger:addRevenue(prof, name, units, total, cost, false, 0, "paid", itemID, { vendor = true })
    local gain = total - cost
    addon:Notify("money", "Flipped %s: %s", name,
        addon:Colorize((gain < 0 and "-" or "") .. addon:FormatMoney(math.abs(gain)), gain < 0 and "loss" or "profit"))
    if addon.Refresh then addon.Refresh() end
end

-- Sold by trade (user, 2026-11-06: "theres more trading going on these
-- days"). What's in the window is read when someone accepts, as it's gone
-- by the time the game says the trade completed, and recorded only then. A
-- sale is items you give for gold, items or both, not with your own
-- characters. An enchant for a tip gives no item, so it isn't one. In
-- profit and titles, not in AH sell speed, sale price or the AH cut.
-- Items you get count at today's AH price: as part of what the sale made,
-- and as a purchase at that price with no gold spent, so crafts made from
-- them carry a real cost (user, 2026-11-06: 3 bags for 18 linen and 90c).
-- An item with no price stops the whole trade: a guess would be worse than
-- no record.
local TRADE_SLOTS = 6 -- slot 7 is "will not be traded"
local tradeSeen

local function ReadTrade()
    local seen = { gold = (GetTargetTradeMoney() or 0) - (GetPlayerTradeMoney() or 0), items = {}, got = {},
        partner = addon:FullName("NPC") }
    local function Add(list, name, count, link)
        local itemID = link and C_Item.GetItemInfoInstant(link)
        if not itemID then
            seen.unread = true
            return
        end
        for _, item in ipairs(list) do
            if item.itemID == itemID then
                item.count = item.count + (count or 1)
                return
            end
        end
        table.insert(list, { itemID = itemID, name = name, count = count or 1 })
    end
    for slot = 1, TRADE_SLOTS do
        local name, _, count = GetTradePlayerItemInfo(slot)
        if name then Add(seen.items, name, count, GetTradePlayerItemLink(slot)) end
        name, _, count = GetTradeTargetItemInfo(slot)
        if name then Add(seen.got, name, count, GetTradeTargetItemLink(slot)) end
    end
    return seen
end

local function IsOwnCharacter(name)
    return addon:FindOwnCharacter(name) ~= nil
end

-- What an item in a trade is worth now: the AH, else a vendor, else nil
local function TradeWorth(item)
    local unit = addon:GetAHPrice(item.itemID) or select(11, C_Item.GetItemInfo(item.itemID))
    return unit and unit > 0 and math.floor(unit * item.count + 0.5) or nil
end

-- Its part of a trade's total: by what each item is worth
local function TradeWeight(item)
    return TradeWorth(item) or item.count
end

local function RecordTrade(seen)
    if seen.unread or seen.gold < 0 or #seen.items == 0 or IsOwnCharacter(seen.partner) then return end
    local made = seen.gold
    for _, item in ipairs(seen.got) do
        item.worth = TradeWorth(item)
        if not item.worth then return end
        made = made + item.worth
    end
    if made <= 0 then return end
    local swap = #seen.got > 0
    local total = 0
    for _, item in ipairs(seen.items) do total = total + TradeWeight(item) end
    local left = made
    for i, item in ipairs(seen.items) do
        local gold = i == #seen.items and left or math.floor(made * TradeWeight(item) / total + 0.5)
        left = left - gold
        local unitCost, partial, source = addon:SaleCostBasis(item.name, item.count, item.itemID)
        local cost = unitCost and math.floor(unitCost * item.count + 0.5)
        local prof = addon:GetProfessionForItemName(item.name) or "Unassigned"
        addon.ledger:addRevenue(prof, item.name, item.count, gold, cost, partial, 0, cost and source, item.itemID,
            { trade = seen.partner or "A player", swap = swap or nil })
        addon:Notify("money", "Sold %s x%d to %s: %s", item.name, item.count, seen.partner or "a player",
            addon:Colorize(addon:FormatMoney(gold), "profit"))
    end
    for _, item in ipairs(seen.got) do
        local prof = addon:GetProfessionForItemName(item.name) or "Unassigned"
        addon.ledger:addCost(prof, item.name, item.count, item.worth, "PURCHASE", item.itemID,
            { trade = seen.partner or "A player" })
        addon:Notify("money", "Got %s x%d in the trade, worth %s", item.name, item.count, addon:FormatMoney(item.worth))
    end
    if addon.Refresh then addon.Refresh() end
end

local tradeEvents = CreateFrame("Frame")
for _, event in ipairs({ "TRADE_SHOW", "TRADE_ACCEPT_UPDATE", "UI_INFO_MESSAGE" }) do
    tradeEvents:RegisterEvent(event)
end
tradeEvents:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "TRADE_SHOW" then
        tradeSeen = nil
    elseif event == "TRADE_ACCEPT_UPDATE" then
        -- Both accepted: it's done and the window may be emptying
        if arg1 == 1 and arg2 == 1 then return end
        local seen = ReadTrade()
        if #seen.items > 0 or #seen.got > 0 or seen.gold ~= 0 then tradeSeen = seen end
    elseif arg2 == ERR_TRADE_COMPLETE then
        local seen = tradeSeen
        tradeSeen = nil
        if seen then RecordTrade(seen) end
    elseif arg2 == ERR_TRADE_CANCELLED then
        tradeSeen = nil
    end
end)

-- Forever: "A buyer has been found for your auction of X." comes the
-- moment it sells; the gold reaches the mailbox an hour later and counts
-- only once taken. Until then the sale is pending (GoldsmithDB.
-- ahSoldPending = { { item, time, qty } }), so batch sizes see how fast it
-- sold: 3 Big Bronze Knives gone with the gold still in the mail read
-- "only 1 of your last 3 sold", and the next batch was 1 (user,
-- 2026-11-18). Taking the mail clears them (ClearPendingSale).
-- The line is the game's auction notification, not a system chat line:
-- watching CHAT_MSG_SYSTEM caught nothing on Forever (2026-11-18). The
-- event gives the item's plain name, as TSM and Syndicator read it.
local PENDING_SALE_KEEP = 30 * 86400

function addon:GetPendingSales()
    return GoldsmithDB and GoldsmithDB.ahSoldPending or {}
end

-- The mail for `count` of an item was taken: its oldest pending sales go.
-- Only sales from before the mail came (soldAt, with a little slack): mail
-- for a sale never seen as pending (sold while logged off, or before
-- this was read) took a later pending one with it, so that sale stopped counting
-- until its own mail was taken (Truesilver Rod, 2026-11-18).
-- Returns when the last of the cleared sales sold, or nil, and how many
-- of the units were already taken off your AH count when they sold.
local PENDING_MATCH_SLACK = 10 * 60
function addon:ClearPendingSale(itemName, count, soldAt)
    local list = GoldsmithDB.ahSoldPending
    if not list then return nil, 0 end
    local left = count or 1
    local i = 1
    local latest, offAH = nil, 0
    while left > 0 and list[i] do
        local p = list[i]
        if p.item == itemName and not (soldAt and p.time > soldAt + PENDING_MATCH_SLACK) then
            latest = math.max(latest or 0, p.time)
            -- A stack sold as one (qty); less than all of it taken keeps the rest
            local qty = p.qty or 1
            if p.offAH then offAH = offAH + math.min(qty, left) end
            if qty > left then
                p.qty = qty - left
                left = 0
            else
                table.remove(list, i)
                left = left - qty
            end
        else
            i = i + 1
        end
    end
    return latest, offAH
end

local soldFrame = CreateFrame("Frame")
soldFrame:RegisterEvent("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION")
soldFrame:SetScript("OnEvent", function(_, _, notification, item, auctionID)
    if not (addon.isForever and GoldsmithDB and type(item) == "string") then return end
    if issecretvalue and issecretvalue(item) then return end
    if item == "" then return end
    local kinds = Enum and Enum.AuctionHouseNotification
    if not (kinds and kinds.AuctionSold ~= nil and notification == kinds.AuctionSold) then return end
    -- Plain name; a link just in case
    item = item:match("|h%[(.-)%]|h") or item
    GoldsmithDB.ahSoldPending = GoldsmithDB.ahSoldPending or {}
    local list = GoldsmithDB.ahSoldPending
    for i = #list, 1, -1 do
        if time() - list[i].time > PENDING_SALE_KEEP then table.remove(list, i) end
    end
    -- A stack sells whole: its size from your auctions list (Characters.lua)
    local sizes = addon.char and addon.char.auctionSizes
    local qty = auctionID and sizes and sizes[auctionID] or 1
    -- Sold is no longer held: off the AH count now, not when the mail is
    -- taken (an Inlaid Mithril Cylinder sold still read "1 on the AH",
    -- so Make waited; 2026-11-19). The mail then leaves it alone (offAH).
    local items = addon.char and addon.char.auctionItems
    local itemID = auctionID and items and items[auctionID]
    local listed = addon.char and addon.char.auctions
    local offAH = itemID and listed and listed[itemID] and addon:AuctionSold(item, qty, itemID) or nil
    if offAH then sizes[auctionID], items[auctionID] = nil, nil end
    table.insert(list, { item = item, time = time(), qty = qty, offAH = offAH })
    addon:DataChanged()
end)

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("COMMODITY_PURCHASE_SUCCEEDED")
frame:RegisterEvent("COMMODITY_PURCHASE_FAILED")
frame:RegisterEvent("PLAYER_MONEY")
frame:RegisterEvent("AUCTION_HOUSE_AUCTION_CREATED")
frame:RegisterEvent("AUCTION_HOUSE_PURCHASE_COMPLETED")
frame:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED")
frame:RegisterEvent("ITEM_SEARCH_RESULTS_ADDED")
frame:RegisterEvent("MERCHANT_SHOW")
frame:RegisterEvent("MERCHANT_CLOSED")

frame:SetScript("OnEvent", function(self, event, arg1)
    if (event == "ADDON_LOADED" and arg1 == ADDON_NAME) or event == "PLAYER_LOGIN" then
        self:UnregisterEvent("ADDON_LOADED")
        -- Forever: no surname yet, so no telling which character this is.
        -- Wait for login rather than save under the first name (GitHub #6).
        if event == "ADDON_LOADED" and not addon:PlayerNameReady() then
            self:RegisterEvent("PLAYER_LOGIN")
            return
        end
        self:UnregisterEvent("PLAYER_LOGIN")
        -- Timed for /gsm perf
        local start = debugprofilestop()
        addon:Initialize()
        addon.initMs = debugprofilestop() - start

    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        if not pending then return end
        -- The gold can come off in more than one step: 23 Cellular Slab
        -- for 220.32g were saved as 206.77g, recorded at the first drop
        -- (2026-10-19). Recorded once it has been still for a moment.
        awaitingMoney = true
        pending.succeeded = GetTime()
        SettleMoney()

    elseif event == "COMMODITY_PURCHASE_FAILED" then
        pending = nil
        awaitingMoney = false

    elseif event == "PLAYER_MONEY" then
        if awaitingMoney then
            SettleMoney()
        end
        if #pendingSales > 0 and knownMoney then
            local increase = GetMoney() - knownMoney
            if increase > 0 then
                OnMoneyIncreased(increase)
            end
        end
        if next(itemBuys) and knownMoney and knownMoney > GetMoney() then
            MatchItemBuy(knownMoney - GetMoney())
        end
        knownMoney = GetMoney()

    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
        RecordDeposit()

    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        RecordItemBuy(arg1)

    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
        Searched(arg1)

    elseif event == "MERCHANT_SHOW" then
        merchantOpen = true

    elseif event == "MERCHANT_CLOSED" then
        merchantOpen = false
    end
end)

function addon:Initialize()
    if not GoldsmithDB then
        GoldsmithDB = {}
        -- First time on this account: say how to open it, once login spam
        -- has scrolled past
        C_Timer.After(8, function()
            Print("Welcome! Type /gsm or click the Goldsmith button on the minimap to open Goldsmith. Its Overview shows how to get started.")
        end)
    end

    -- Forever mode on retail, to build and check it before Forever is out
    -- (/gsm forever, dev tools): prices, data and recipes stay retail's
    if GoldsmithDB.foreverTest and not addon.isForever then
        addon.isForever = true
        addon.foreverTest = true
        addon:ApplyForeverSettings()
        C_Timer.After(8, function()
            Print("|cffff8040Forever mode test is on|r (retail data). /gsm forever turns it off.")
        end)
    end

    -- Goldsmith Data is retail's region prices. Forever has its own
    -- economy on the same item IDs (Linen Cloth is 2589 in both), so its
    -- prices would be retail's. Forever prices come from your own scans.
    -- After the test switch above, so the test drops it too.
    if addon.isForever then GoldsmithPriceData = nil end

    -- Forever: this character's faction's AH prices in place (Pricing.lua),
    -- before anything reads them. If the game doesn't say the faction yet,
    -- once it does, then everything redrawn.
    if not addon:SwapFactionPrices() then
        local wait = CreateFrame("Frame")
        wait:RegisterEvent("PLAYER_ENTERING_WORLD")
        wait:SetScript("OnEvent", function(f)
            f:UnregisterAllEvents()
            if addon:SwapFactionPrices() then
                GoldsmithDB.priceHistory = GoldsmithDB.priceHistory or {}
                GoldsmithDB.priceSeen = GoldsmithDB.priceSeen or {}
                GoldsmithDB.marketHistory = GoldsmithDB.marketHistory or {}
                GoldsmithDB.orderBooks = GoldsmithDB.orderBooks or {}
                GoldsmithDB.searchPrices = GoldsmithDB.searchPrices or {}
                addon:DataChanged()
                if addon.Refresh then addon.Refresh() end
            end
        end)
    end

    -- Fake data from Tools\Stress-Swap.ps1: say so, so nobody plays on it
    if GoldsmithDB.stressTest then
        C_Timer.After(8, function()
            Print("|cffff8040Fake test data is loaded.|r Run /gsm perf, then close WoW and run Stress-Swap.ps1 -Restore. Anything you do now will be lost.")
        end)
    end

    GoldsmithDB.products = GoldsmithDB.products or {}
    -- A temporary plan log from testing the Characters tab
    GoldsmithDB.debugPlans = nil
    -- The Hover explanations setting is gone (always Hold Ctrl now)
    if GoldsmithDB.settings then GoldsmithDB.settings.explain = nil end
    -- So is "Use materials I have" (always on now)
    if GoldsmithDB.ui2 then GoldsmithDB.ui2.planUseOnHand = nil end
    -- Left from v1's window; still holds the planner's Buy/Craft/Mill choices
    GoldsmithDB.ui = GoldsmithDB.ui or {}
    LearnProfessionIcons()
    -- Profession data may not be ready this early in login; try again shortly
    C_Timer.After(5, function()
        LearnProfessionIcons()
        if addon.Refresh then addon.Refresh() end
    end)
    addon:InitializeCharacters()
    addon:InitializeStock()
    addon:InitializePricing()
    addon:InitializeMilling()
    addon:InitializeGathered()
    addon:InitializeQuality()
    addon:InitializeCooldowns()

    addon.ledger = addon:CreateLedger(GoldsmithDB)
    -- Sales costed at a recipe estimate though you'd bought the item (once)
    addon:RepairEstimatedSales()
    -- Order rewards sold with no cost: what the order counted them at (once)
    addon:RepairRewardSales()
    -- Forever auctions recorded at more than a stack (once)
    addon:RepairAuctionQuantities()
    -- Forever's launch-week "Aid" back to First Aid (once)
    addon:RepairAidProfession()
    -- Forever purchases saved as Inscription (once)
    addon:RepairForeverInscription()
    -- Purchases written twice when a mail take was retried (once)
    addon:RepairMailDuplicates()
    -- Stacks written again by a later mail of the same buy (once)
    addon:RepairMailSplitDuplicates()
    -- Crafts that fell out of craftLots, back from the craft log (once)
    addon:RepairCraftLotBatches()
    -- A one-off repair of the developer's own Missive lots, done and removed
    GoldsmithDB.harmoniousLotsRepaired = nil
    -- Keep history for (Settings); after login settles, like the other chores
    C_Timer.After(15, function() addon:TrimHistory() end)
    addon:PickTheme()
    addon:CreateWindow()
    addon:CreateMinimapButton()
    -- Items assigned to Archaeology or Fishing (older versions offered them)
    -- go back to Unassigned; ReassignProfessions moves their entries too
    for name, prof in pairs(GoldsmithDB.products) do
        if type(prof) == "string" and not addon:IsCraftingProfession(prof) then
            GoldsmithDB.products[name] = "Unassigned"
        end
    end
    addon:ReassignProfessions()

    hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", OnConfirmCommoditiesPurchase)
    hooksecurefunc(C_AuctionHouse, "PlaceBid", OnPlaceBid)
    if C_Container and C_Container.UseContainerItem then
        hooksecurefunc(C_Container, "UseContainerItem", OnUseContainerItem)
    end
    hooksecurefunc(C_AuctionHouse, "PostCommodity", OnPostCommodity)
    hooksecurefunc(C_AuctionHouse, "PostItem", OnPostItem)
    hooksecurefunc("BuyMerchantItem", OnBuyMerchantItem)
    hooksecurefunc("TakeInboxMoney", OnTakeMailMoney)
    hooksecurefunc("AutoLootMailItem", OnTakeMailMoney)
    hooksecurefunc("TakeInboxItem", OnTakeWonItem)
    hooksecurefunc("AutoLootMailItem", OnTakeWonItem)
end

StaticPopupDialogs["GOLDSMITH_RESET"] = {
    text = "Delete ALL Goldsmith transactions? This can't be undone.",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        addon.ledger:clear()
        if addon.LifetimeLedgerCleared then addon:LifetimeLedgerCleared() end
        Print("All transactions deleted.")
        if addon.Refresh then addon.Refresh() end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- /gsm add, remove and list (v1's way to track an item) were removed
-- (trimming, user 2026-10-10): recipes are learned from your professions,
-- and History's "Assign to profession" fixes the rest. Items they tracked
-- stay in GoldsmithDB.products.
local function PrintHelp()
    Print("Commands:")
    print("  /gsm - show or hide the window")
    print("  /gsm recipes - show saved recipes and their material cost")
    print("  /gsm milling - show your milling yields and pigment costs")
    print("  /gsm chars - list your characters, professions and concentration")
    print("  /gsm data - check the numbers behind the window")
    print("  /gsm setup - show the getting started checklist again")
    print("  /gsm tour - a short tour of the window")
    print("  /gsm news - what's new in this version")
    print("  /gsm scan - scan the AH for every price (at the AH)")
    if addon.isForever then print("  /gsm de - gear to disenchant, with the button") end
    print("  /gsm cooldowns - craft cooldowns on every character")
    print("  /gsm gathered - what was counted as gathered today, and what was skipped")
    print("  /gsm buffs - your buffs, and the crafting buffs Goldsmith has seen")
    print("  /gsm perf - time each tab and show memory use")
    print("  /gsm report - copy a bug report (versions, settings and recent errors) to paste in a comment")
    print("  /gsm reset - delete all transactions")
end

SLASH_GOLDSMITH1 = "/goldsmith"
SLASH_GOLDSMITH2 = "/gsm"
SlashCmdList["GOLDSMITH"] = function(msg)
    local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()

    if cmd == "" then
        addon:ToggleWindow()
    elseif cmd == "recipes" then
        addon:ListRecipes()
    elseif cmd == "milling" then
        addon:ListMilling()
    elseif cmd == "buffs" then
        addon:PrintCraftBuffs()
    elseif cmd == "gathered" then
        addon:ListGathered()
    elseif cmd == "chars" then
        addon:ListCharacters()
    elseif cmd == "data" then
        addon:ListData()
    elseif cmd == "setup" then
        addon:ShowSetup()
    elseif cmd == "tour" then
        addon:StartTour()
    elseif cmd == "news" then
        addon:ShowNews()
    elseif cmd == "scan" then
        addon:ScanAH(false)
    elseif (cmd == "de" or cmd == "disenchant") and addon.isForever then
        addon:OpenDisenchant()
    elseif cmd == "stats" then
        addon:DumpCraftingStats()
    elseif cmd == "salvage" then
        addon:DumpSalvageStats()
    elseif cmd == "cooldowns" or cmd == "cd" then
        addon:ListCooldowns()
    -- Developer tools, not for players (user, 2026-10-24: "just me. ill
    -- decide what sound"). On with /run GoldsmithDB.devTools = true
    elseif (cmd == "sound" or cmd == "sounds") and GoldsmithDB.devTools then
        addon:SampleSound(rest)
    elseif cmd == "buylist" and GoldsmithDB.devTools then
        addon:PrintBuyList(rest)
    elseif cmd == "sellnow" and GoldsmithDB.devTools then
        addon:PrintSellNow()
    elseif cmd == "finishing" and GoldsmithDB.devTools then
        addon:PrintFinishing(rest)
    -- A harmless error from Goldsmith's own file, caught like a real one:
    -- to see the error dot (Report.lua). Clear errors on the bug report
    -- page forgets it.
    elseif cmd == "testerror" and GoldsmithDB.devTools then
        C_Timer.After(0, function() error("Goldsmith test error (/gsm testerror), not a real bug") end)
    elseif cmd == "forever" and GoldsmithDB.devTools then
        GoldsmithDB.foreverTest = not GoldsmithDB.foreverTest or nil
        ReloadUI()
    elseif cmd == "prep" and GoldsmithDB.devTools then
        addon:PrintPrepCheck()
    elseif cmd == "fakechars" and GoldsmithDB.devTools then
        addon:FakeCharacters(rest)
    elseif cmd == "perf" then
        addon:RunPerfCheck()
    elseif cmd == "report" or cmd == "bug" then
        addon:ShowBugReport()
    elseif cmd == "reset" then
        StaticPopup_Show("GOLDSMITH_RESET")
    else
        PrintHelp()
    end
end

-- Opening the mailbox: the AH gold waiting in it and what your AH
-- purchases in it cost, two numbers in chat, not netted (user, 2026-10-22:
-- people want to see the big number coming in). Once per opening, after
-- the inbox has stopped updating for MAIL_SETTLE seconds: the first update
-- had 8 of 15 sales in it (2026-10-22).
local MAIL_SETTLE = 1.5
local mailSummary = CreateFrame("Frame")
local mailSummed, mailOpened, mailWait = nil, 0, 0
local MailSummary
mailSummary:RegisterEvent("MAIL_SHOW")
mailSummary:RegisterEvent("MAIL_INBOX_UPDATE")
mailSummary:RegisterEvent("MAIL_CLOSED")
mailSummary:SetScript("OnEvent", function(_, event)
    if event == "MAIL_SHOW" or event == "MAIL_CLOSED" then
        if event == "MAIL_CLOSED" then addon:FlushSaleTotal() end
        mailSummed = event == "MAIL_CLOSED"
        mailOpened = mailOpened + 1
        return
    end
    addon:CheckSaleTotal()
    if mailSummed ~= false then return end
    mailWait = mailWait + 1
    local opened, wait = mailOpened, mailWait
    C_Timer.After(MAIL_SETTLE, function()
        if opened == mailOpened and wait == mailWait and mailSummed == false then MailSummary() end
    end)
end)

MailSummary = function()
    mailSummed = true
    -- Sales aren't summed here any more: the Total after their lines says
    -- it (RecordSale; user, 2026-10-27)
    local shown = GetInboxNumItems()
    local spent, buys = 0, 0
    for i = 1, shown or 0 do
        local invoiceType, _, _, bid = GetInboxInvoiceInfo(i)
        if invoiceType == "buyer" and bid then
            spent, buys = spent + bid, buys + 1
        end
    end
    if buys > 0 then
        addon:Notify("money", "Mailbox: %s spent on %d AH purchase%s waiting in it", addon:FormatMoney(spent),
            buys, buys == 1 and "" or "s")
    end
end

_G.Goldsmith = addon
