local addon = _G.Goldsmith or {}
local UI = addon.UI

-- Items tab
--
-- "Tell me everything about this one item." Opens on four boards (most
-- profit earned, losing money, held too long, recently viewed; best ROI
-- and fastest sellers moved to Stats > Records, declutter S23). The search
-- box finds any item Goldsmith knows; "In stock" lists everything you
-- hold on every character (it replaces v1's Stock tab). Clicking an item
-- opens its page: price now and usually, a 30-day price chart, sold per
-- day, what it costs, break-even ("list above this"), stock and your
-- activity. The numbers come from GetItemBoards, SearchItems and
-- GetItemDetails (Insights.lua).

local WIDTH = 860
local GAP = 12
local TOP_HEIGHT = 26
local BOARD_ROWS = 8 -- as many as GetItemBoards returns (BOARD_SIZE, Insights.lua)
local SEARCH_LIMIT = 100
local STALE_PRICE_DAYS = 3
local ACTIVITY_ROWS = 11
local TIER_ROWS = 5
local AH_CUT = 0.05

local Money, Signed = function(c) return addon:FormatMoney(c) end, function(c) return addon:FormatSignedMoney(c) end

local function Roi(margin) return addon:RoiText(margin) end

-- "all characters", or "counted characters" with any excluded in Settings
-- (stock leaves them out; "all" read wrong then, user 2026-10-14)
local function WhoCounts()
    local excluded = GoldsmithDB.settings and GoldsmithDB.settings.excluded
    return (excluded and next(excluded)) and "counted characters" or "all characters"
end

-- The tier goes before the name, so a long name cut short never hides it
local function ItemText(name, itemID)
    local tier, tierCount = addon:GetItemTier(itemID)
    return (tier and (addon:TierIconText(tier, tierCount) .. " ") or "") .. (name or "?")
end

local function DaysSince(t)
    return math.floor((time() - t) / 86400)
end

local function Plural(n, word)
    return string.format("%s %s%s", n, word, n == 1 and "" or "s")
end

-- Links from other screens

local pending = nil

-- Opens an item's page. itemID picks the tier (optional).
-- The Recently viewed board's list: newest first, no repeats
local RECENT_MAX = 8
local function Remember(name, itemID)
    local ui = GoldsmithDB.ui2
    local list = {}
    table.insert(list, { name = name, itemID = itemID })
    for _, e in ipairs(ui.recentItems or {}) do
        if #list >= RECENT_MAX then break end
        if not (e.name == name and e.itemID == itemID) then table.insert(list, e) end
    end
    ui.recentItems = list
end

function addon:OpenItem(name, itemID)
    if not name and itemID then name = C_Item.GetItemNameByID(itemID) end
    if not name then return end
    Remember(name, itemID)
    pending = { page = { name = name, itemID = itemID } }
    addon:ShowTab("items")
end

-- The item a game tooltip shows (bags, the AH, a chat link), for the
-- "Open the hovered item" key (user, 2026-10-16). Kept from the item
-- tooltip's own data and dropped when the tooltip clears, so a tooltip
-- that moved on to a spell or a unit doesn't open the last item.
local tooltipItem = {}

local function TrackTooltip(tooltip)
    if tooltip.HookScript then
        tooltip:HookScript("OnTooltipCleared", function(self) tooltipItem[self] = nil end)
        tooltip:HookScript("OnHide", function(self) tooltipItem[self] = nil end)
    end
end
TrackTooltip(GameTooltip)
TrackTooltip(ItemRefTooltip)

if TooltipDataProcessor and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
        local id = data and data.id
        -- Midnight: never keep a value the game hides from addons
        if issecretvalue and issecretvalue(id) then return end
        if type(id) == "number" then tooltipItem[tooltip] = id end
    end)
end

-- The hover first; an open chat link's tooltip when nothing is hovered
-- The recipe under the mouse in the profession window: a row of the
-- recipe list, or anywhere on the recipe shown (its name, the details).
-- Neither shows an item tooltip (user, 2026-10-18).
local function HoveredRecipeID()
    local focus = (GetMouseFoci and GetMouseFoci()[1]) or (GetMouseFocus and GetMouseFocus())
    local f, depth = focus, 0
    while f and depth < 6 do
        if f.GetElementData then
            local ok, node = pcall(f.GetElementData, f)
            local data = ok and type(node) == "table" and (node.GetData and node:GetData() or node)
            local info = type(data) == "table" and data.recipeInfo
            if type(info) == "table" and info.recipeID then return info.recipeID end
        end
        f = f.GetParent and f:GetParent()
        depth = depth + 1
    end
    local frame = ProfessionsFrame
    if not (frame and frame:IsVisible()) then return nil end
    local orderView = frame.OrdersPage and frame.OrdersPage.OrderView
    local forms = {
        frame.CraftingPage and frame.CraftingPage.SchematicForm,
        orderView and orderView.OrderDetails and orderView.OrderDetails.SchematicForm,
    }
    for _, form in ipairs(forms) do
        if form and form:IsVisible() and form:IsMouseOver() then
            local ok, info = pcall(function() return form.GetRecipeInfo and form:GetRecipeInfo() end)
            info = ok and info or form.currentRecipeInfo
            if type(info) == "table" and info.recipeID then return info.recipeID end
        end
    end
end

-- What a recipe makes: Goldsmith's own record (an enchant's scroll), else
-- the game's
local function RecipeItem(recipeID)
    local r = GoldsmithDB.recipes[recipeID] or GoldsmithDB.unlearned[recipeID]
    if r and (r.outputItemID or r.outputName) then return r.outputName, r.outputItemID end
    local ok, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
    if ok and schematic then
        if schematic.outputItemID then return nil, schematic.outputItemID end
        return schematic.name, nil
    end
end

function addon:OpenHoveredItem()
    for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
        local id = tooltip and tooltip:IsShown() and tooltipItem[tooltip]
        if id then
            addon:OpenItem(nil, id)
            return
        end
    end
    local recipeID = HoveredRecipeID()
    if recipeID then
        local name, id = RecipeItem(recipeID)
        if name or id then
            addon:OpenItem(name, id)
            return
        end
    end
    addon:Notify("info", "Hover an item first, in your bags, the AH, a chat link or the profession window.")
end

-- Opens the Items landing page. opts.inBags shows what you hold;
-- opts.cheap shows cheap materials.
function addon:OpenItems(opts)
    pending = { landing = opts or {} }
    addon:ShowTab("items")
end

-- Landing page: leaderboards

-- The "Disenchanting" row (Insights.lua GroupDisenchants): what each
-- material sold, one per line, and why it's one row
local function DisenchantLines(tooltip, i)
    if not i.disenchant then return end
    for _, m in ipairs(i.mats) do
        tooltip:AddDoubleLine("    " .. m.name .. " x" .. m.units, Money(m.sales), 0.7, 0.7, 0.7, 0.9, 0.9, 0.9)
    end
    addon:Explain(tooltip, "One row: each roll's cost goes to what it gave, so only the total is real.", 0.6, 0.6, 0.6, true)
end

local BOARDS = {
    {
        key = "profit", title = "Most profit earned",
        empty = "Items you've sold at a profit show here.",
        value = function(i) return Signed(i.profit), "profit" end,
        tooltip = function(tooltip, i)
            tooltip:AddDoubleLine("Sold", tostring(i.units), 0.8, 0.8, 0.8, 1, 1, 1)
            tooltip:AddDoubleLine("Sales", Money(i.sales), 0.8, 0.8, 0.8, 1, 1, 1)
            tooltip:AddDoubleLine("Profit", Signed(i.profit), 0.8, 0.8, 0.8, 0.37, 0.81, 0.48)
            DisenchantLines(tooltip, i)
        end,
    },
    {
        -- Sold below what they cost you, biggest loss first (user,
        -- 2026-12-27, declutter S23): what to stop making or price again.
        -- Only sales that cost something (looted ones would read as
        -- losing their deposits).
        key = "losing", title = "Losing money",
        empty = "Nothing you sold lost money.",
        value = function(i) return Signed(i.profit), "loss" end,
        tooltip = function(tooltip, i)
            tooltip:AddDoubleLine("Sold", tostring(i.units), 0.8, 0.8, 0.8, 1, 1, 1)
            tooltip:AddDoubleLine("Sales", Money(i.sales), 0.8, 0.8, 0.8, 1, 1, 1)
            tooltip:AddDoubleLine("Profit", Signed(i.profit), 0.8, 0.8, 0.8, addon:Color("loss"))
            if i.disenchant then return DisenchantLines(tooltip, i) end
            addon:Explain(tooltip, "Check what it costs on its page before making more.", 0.6, 0.6, 0.6, true)
        end,
    },
    {
        -- Functions: the number of days is a setting (heldDays)
        key = "held",
        title = function() return string.format("Held %d+ days", addon:Setting("heldDays")) end,
        empty = function()
            return string.format("Nothing you crafted has sat unsold for %d days.", addon:Setting("heldDays"))
        end,
        -- Above break-even now: the gain, in green (Sell now)
        value = function(i)
            if i.sell then return Signed(i.sell.gain), "profit" end
            return Plural(i.days, "day"), "warning"
        end,
        tooltip = function(tooltip, i)
            if i.sell then
                local r, g, b = addon:Color("profit")
                tooltip:AddLine("Sell now: above break-even", r, g, b)
                tooltip:AddDoubleLine("AH price", Money(i.sell.price), 0.8, 0.8, 0.8, 1, 1, 1)
                tooltip:AddDoubleLine("Break-even", Money(i.sell.breakEven), 0.8, 0.8, 0.8, 1, 1, 1)
                tooltip:AddDoubleLine("If all sell now", Signed(i.sell.gain), 0.8, 0.8, 0.8, r, g, b)
                tooltip:AddDoubleLine("Held", Plural(i.days, "day"), 0.8, 0.8, 0.8, 1, 1, 1)
            end
            tooltip:AddDoubleLine("You have", tostring(i.count), 0.8, 0.8, 0.8, 1, 1, 1)
            -- Who holds it, as on the item page (user 2026-10-14: "how do
            -- I know which character is holding it?")
            local byCharacter = {}
            if i.itemID then byCharacter = select(2, addon:GetStock(i.itemID)) end
            for _, entry in ipairs(byCharacter) do
                tooltip:AddDoubleLine("    " .. entry.name, addon:StockWhereText(entry), 0.7, 0.7, 0.7, 0.9, 0.9, 0.9)
            end
            tooltip:AddDoubleLine("Worth", Money(i.value), 0.8, 0.8, 0.8, 1, 1, 1)
            addon:Explain(tooltip, "Check its break-even on the item page before cutting the price.", 0.6, 0.6, 0.6, true)
        end,
    },
    {
        -- The last item pages you opened (user, 2026-12-27, declutter S23):
        -- back to one without searching again. Saved by OpenItem.
        key = "recent", title = "Recently viewed",
        empty = "Items you open show here.",
        value = function(i)
            if i.price then return Money(i.price), "text" end
            return "-", "muted"
        end,
        tooltip = function(tooltip, i)
            if i.price then tooltip:AddDoubleLine("AH price", Money(i.price), 0.8, 0.8, 0.8, 1, 1, 1) end
            if (i.have or 0) > 0 then tooltip:AddDoubleLine("You have", tostring(i.have), 0.8, 0.8, 0.8, 1, 1, 1) end
        end,
    },
}

-- A board's title or empty text: a string, or a function for text that
-- follows a setting
local function BoardText(value)
    if type(value) == "function" then return value() end
    return value
end

local function CreateBoard(parent, def)
    local board = UI.Panel(parent)
    board.def = def
    board.title = UI.Text(board, "heading")
    board.title:SetPoint("TOPLEFT", 16, -14)
    board.subtitle = UI.Text(board, "label", "dim")
    board.subtitle:SetPoint("LEFT", board.title, "RIGHT", 10, -1)
    board.empty = UI.Text(board, "small", "muted")
    board.empty:SetPoint("TOPLEFT", 16, -46)
    board.empty:SetPoint("RIGHT", -16, 0)
    board.empty:SetWordWrap(true)
    board.rows = {}
    for i = 1, BOARD_ROWS do
        local row = CreateFrame("Button", nil, board)
        row:SetHeight(26)
        row:SetPoint("TOPLEFT", 8, -40 - (i - 1) * 26)
        row:SetPoint("RIGHT", board, "RIGHT", -8, 0)
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(addon:Color("hover"))
        row.rank = UI.Text(row, "small", "dim")
        row.rank:SetPoint("LEFT", 8, 0)
        row.rank:SetText(tostring(i))
        row.value = UI.Text(row, "body", nil, "RIGHT")
        row.value:SetPoint("RIGHT", -8, 0)
        row.name = UI.Text(row, "body")
        row.name:SetPoint("LEFT", 26, 0)
        row.name:SetPoint("RIGHT", row.value, "LEFT", -10, 0)
        -- The row can lose its item under the mouse when the board refills
        -- (a hover redraw then found nothing)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if not self.item then return end
            -- Held: right-click to say you keep it for yourself (potions
            -- to use; user, 2026-10-27)
            if button == "RightButton" and def.key == "held" then
                local item = self.item
                if MenuUtil and MenuUtil.CreateContextMenu then
                    MenuUtil.CreateContextMenu(self, function(_, root)
                        root:CreateTitle(item.name)
                        root:CreateButton("Keeping these (not for sale)", function() addon:SetKept(item.itemID, item.name, true) end)
                    end)
                end
                return
            end
            -- The Disenchanting row: History > Disenchants
            if self.item.disenchant then
                GoldsmithDB.ui2.historyKind = "Opened"
                addon:OpenHistory()
                return
            end
            addon:OpenItem(self.item.name, self.item.itemID)
        end)
        UI.SetTooltip(row, function(tooltip, self)
            if not self.item then return end
            tooltip:AddLine(ItemText(self.item.name, self.item.itemID), 1, 1, 1)
            addon:AddItemDescription(tooltip, self.item.itemID)
            def.tooltip(tooltip, self.item)
            addon:ClickHint(tooltip, self.item.disenchant and "Click for History > Disenchants." or "Click to open its page.")
            if def.key == "held" then addon:ClickHint(tooltip, "Right-click if you keep these for yourself.") end
        end)
        board.rows[i] = row
    end

    function board:Set(items, subtitle)
        board.title:SetText(BoardText(def.title))
        board.empty:SetText(BoardText(def.empty))
        board.subtitle:SetText(subtitle or "")
        for i, row in ipairs(board.rows) do
            local item = items[i]
            row.item = item
            if item then
                row.name:SetText(ItemText(item.name, item.itemID))
                local text, color = def.value(item)
                row.value:SetText(text)
                row.value:SetTextColor(addon:Color(color))
                row:Show()
            else
                row:Hide()
            end
        end
        board.empty:SetShown(#items == 0)
    end
    return board
end

-- Landing page: search results and stock

local SEARCH_COLUMNS = {
    { key = "item", label = "Item" },
    { key = "profession", label = "Profession", width = 130 },
    { key = "have", label = "You have", width = 70, justify = "RIGHT" },
    { key = "price", label = "AH price", width = 90, justify = "RIGHT" },
    { key = "vsUsual", label = "Vs usual", width = 60, justify = "RIGHT", hidden = true },
    { key = "listed", label = "Listed", width = 56, justify = "RIGHT", hidden = true },
    { key = "demand", label = "Sold/day", width = 70, justify = "RIGHT" },
    { key = "saleRate", label = "Sale rate", width = 64, justify = "RIGHT", tsm = true },
}

-- Break-even and Sell all start hidden (right-click a column name; user,
-- 2026-11-13): what selling what you hold at today's price would make
local STOCK_COLUMNS = {
    { key = "item", label = "Item" },
    { key = "have", label = "Have", width = 56, justify = "RIGHT" },
    -- What selling it now makes (GetStockValue), not what it cost: 2
    -- Mooncloth read 2.56g with 55g on the AH (user, 2026-12-13). What it
    -- cost is Break-even, shown from then on to keep both in sight.
    { key = "each", label = "Worth each", width = 84, justify = "RIGHT" },
    { key = "value", label = "Worth", width = 90, justify = "RIGHT" },
    { key = "held", label = "Held", width = 64, justify = "RIGHT" },
    { key = "breakEven", label = "Break-even", width = 80, justify = "RIGHT" },
    -- Hidden: Worth each is it after the cut (declutter S21, user
    -- 2026-12-27); the row's hover gives it
    { key = "price", label = "AH price", width = 90, justify = "RIGHT", hidden = true },
    { key = "sellAll", label = "Sell all", width = 84, justify = "RIGHT", hidden = true },
    { key = "demand", label = "Sold/day", width = 70, justify = "RIGHT" },
    { key = "saleRate", label = "Sale rate", width = 64, justify = "RIGHT", tsm = true },
}

-- Materials well below their usual price (Settings > Cheap materials), from
-- the Overview's "Cheap materials today"
local CHEAP_COLUMNS = {
    { key = "item", label = "Item" },
    -- Narrow enough to leave the name room: with the trend and buy columns
    -- "Void-Temp..." showed twice (user, 2026-10-23)
    { key = "discount", label = "Vs usual", width = 64, justify = "RIGHT" },
    { key = "price", label = "Price now", width = 72, justify = "RIGHT" },
    { key = "usual", label = "Usually", width = 72, justify = "RIGHT" },
    { key = "have", label = "You have", width = 60, justify = "RIGHT" },
    { key = "use", label = "You use", width = 60, justify = "RIGHT" },
    -- How many are up at about this price: 3 or 300 (starts hidden)
    { key = "listed", label = "Listed", width = 56, justify = "RIGHT", hidden = true },
    -- How fast it sells, as on search and In stock (start hidden; user,
    -- 2026-12-04)
    { key = "demand", label = "Sold/day", width = 70, justify = "RIGHT", hidden = true },
    { key = "saleRate", label = "Sale rate", width = 64, justify = "RIGHT", tsm = true, hidden = true },
    -- Its last 30 days as a small line, to tell a dip from a slide at a
    -- glance (user, 2026-10-23)
    { key = "trend", label = "Trend", width = 64, gap = 10, make = function(row) return UI.Sparkline(row) end },
    { key = "buy", label = "Buy", width = 44, justify = "RIGHT" },
    { key = "usedIn", label = "Used in", width = 112, gap = 16 },
}

local TREND_WORDS = { falling = "Falling", rising = "Rising", steady = "Steady" }
local TREND_COLORS = { falling = "warning", rising = "profit", steady = "line" }
local TREND_DAYS = 30

local SOLID_SALVAGE = 200

-- Cheap materials you could use, each with what you hold (every
-- character), what you use and buy, and the recipes it goes into
local function GetCheapMaterials(prof)
    local threshold = -addon:Setting("dealPercent") / 100
    local items = {}
    for _, deal in ipairs((addon:GetDeals(prof))) do
        addon:Yield()
        if deal.diff <= threshold then
            -- A copy: GetDeals' list is cached and shared
            local d = {}
            for k, v in pairs(deal) do d[k] = v end
            -- The saved count of every character's bags, or the live one
            -- for this character if it's more: the saved one catches up a
            -- moment after the bags change, so items just taken from the
            -- mail were in neither and Buy asked for them again (user,
            -- 2026-10-23)
            d.have = math.max(addon:GetHeld(d.itemID), C_Item.GetItemCount(d.itemID, true, false, true, true) or 0)
            d.bought, d.boughtDays, d.boughtPerWeek = addon:GetRecentBuys(d.itemID, d.name)
            d.mail = addon.InMailCount and addon:InMailCount(d.itemID) or 0
            d.used, d.usedDays, d.perWeek = addon:GetRecentUse(d.itemID)
            d.recipes = addon:GetRecipesUsing(d.itemID)
            d.profitable = 0
            for _, r in ipairs(d.recipes) do
                if r.profit and r.profit > 0 then d.profitable = d.profitable + 1 end
            end
            d.milled = GoldsmithDB.milling[d.itemID] ~= nil
            d.milledBy = d.milled and GoldsmithDB.milling[d.itemID].profession
            d.series = {}
            for _, p in ipairs(addon:GetPriceSeries(d.itemID, TREND_DAYS)) do table.insert(d.series, p.value) end
            d.makeUnit, d.makeWay = addon:MakeUnitCost(d.itemID, d.name)
            d.buy, d.buyWeeks, d.buyRate = addon:StockUpAmount(d)
            if not d.buy then d.buyWhy = d.buyWeeks end
            -- What buying it all costs: the listings walked with a fresh
            -- search, else today's price for each (user, 2026-10-23)
            if d.buy then
                local live = addon:GetLiveBuyCost(d.itemID, d.buy)
                d.buyCost = (live or d.now) * d.buy
            end
            -- Only what's yours to use: a recipe one of your characters
            -- makes, something you salvage for real (SOLID_SALVAGE+ of it,
            -- as Milling.lua trusts yields from), or that you've used or
            -- bought. Smuggler's Enchanted Edge was listed for a
            -- Leatherworking recipe none of them knows, Felberry Figs for
            -- 10 salvaged once as a test (user, 2026-10-23)
            local salvaged = d.milled and (GoldsmithDB.milling[d.itemID].milled or 0) >= SOLID_SALVAGE
            -- Nor what you'd make for less than even today's price: no deal
            -- for you (Sienna Ink, about 12g to make against 19.28g; user,
            -- 2026-10-23)
            local makeCheaper = d.makeUnit and d.makeUnit < d.now
            if not makeCheaper and (#d.recipes > 0 or salvaged or d.used > 0 or d.bought > 0) then
                table.insert(items, d)
            end
        end
    end
    return items
end

local SALVAGE_WORDS = { Inscription = "Milling", Jewelcrafting = "Prospecting" }

local function UsedInText(item)
    if #item.recipes > 0 then
        return string.format("%d profitable of %d", item.profitable, #item.recipes),
            item.profitable > 0 and "profit" or "muted"
    end
    -- Herbs mill and ore prospects; fish and the like salvage (Felberry
    -- Figs read "Milling", user 2026-10-23)
    if item.milled then return SALVAGE_WORDS[item.milledBy] or "Salvage", "muted" end
    return "-", "dim"
end

local function Dash(cell)
    cell:SetText("-")
    cell:SetTextColor(addon:Color("dim"))
end

local function FillListed(cell, itemID)
    local n = addon:GetListedCount(itemID)
    if n then
        cell:SetText(addon:FormatCount(n))
        cell:SetTextColor(addon:Color("muted"))
    else
        Dash(cell)
    end
end

-- Today's price against the usual: 0.4 is 40% above
local function VsUsual(itemID, price)
    local usual = price and itemID and addon:UsualPrice(itemID)
    if usual and usual > 0 then return (price - usual) / usual end
end

-- In stock: what selling all you hold makes at today's price, after the
-- cut, against what it cost you (nil without a real cost or a price)
local function SellAll(item)
    local cost = addon:HeldCost(item)
    local price = addon:GetMarketPrice(item.itemID)
    if cost and price then return (price * 0.95 - cost) * item.count, cost end
end

-- Sold per day and sale rate for list rows, looked up once per refresh
-- so sorting by them doesn't ask TSM again for every comparison
local function AddSales(items)
    for _, item in ipairs(items) do
        if item.demand == nil then item.demand = addon:GetDemand(item.itemID, item.name) end
        item.saleRate = addon:GetSaleRate(item.itemID)
    end
end

local function FillSalesCells(c, item)
    if not item.demand and addon:IsBox(item.itemID) then
        c.demand:SetText(addon.OPENS_TEXT)
        c.demand:SetTextColor(addon:Color("text"))
    else
        c.demand:SetText(addon:FormatDemand(item.demand))
        c.demand:SetTextColor(addon:Color(addon:DemandColor(item.demand, item.itemID)))
    end
    -- Not there without TSM (see AvailableColumns)
    if c.saleRate then
        c.saleRate:SetText(addon:FormatSaleRate(item.saleRate))
        c.saleRate:SetTextColor(addon:Color(addon:SaleRateColor(item.saleRate)))
    end
end

local function FillCheapRow(row, item)
    local c = row.cells
    c.item:SetText(ItemText(item.name, item.itemID))
    c.discount:SetText(string.format("%.0f%%", item.diff * 100))
    c.discount:SetTextColor(addon:Color("profit"))
    c.price:SetText(Money(item.now))
    c.usual:SetText(Money(item.usual))
    c.usual:SetTextColor(addon:Color("muted"))
    -- Bought and still in the mailbox counts (user, 2026-10-23: "they are
    -- in the mail still"); the hover says how much is there
    local held = item.have + item.mail
    c.have:SetText(held > 0 and tostring(held) or "-")
    c.have:SetTextColor(addon:Color(held > 0 and "text" or "dim"))
    -- What you bought when no use is recorded yet (the tally started
    -- 2026-10-23 with only a few days of crafts), dimmer
    -- Use only: what you bought isn't what you go through (stock-ups
    -- would count)
    local rate, rateColor = addon:FormatBuyRate(item.perWeek)
    c.use:SetText(rate)
    c.use:SetTextColor(addon:Color(rateColor))
    FillListed(c.listed, item.itemID)
    c.trend:SetValues(item.series, TREND_COLORS[item.trend] or "muted")
    c.buy:SetText(item.buy and tostring(item.buy) or "-")
    c.buy:SetTextColor(addon:Color(item.buy and "gold" or "dim"))
    local text, color = UsedInText(item)
    c.usedIn:SetText(text)
    c.usedIn:SetTextColor(addon:Color(color))
    FillSalesCells(c, item)
end

local CHEAP_RECIPES_SHOWN = 8

local function CheapTooltip(tooltip, item)
    tooltip:AddLine(ItemText(item.name, item.itemID), 1, 1, 1)
    addon:AddItemDescription(tooltip, item.itemID)
    -- Where the price is from and how old: a TSM price hours old read 1.00g
    -- for Void-Tempered Leather, and a search minutes later found 1.36g
    -- (user, 2026-10-23). Orange when it's old enough to doubt.
    local _, source, age = addon:GetAHPriceInfo(item.itemID, true)
    local old = source and addon:IsPriceOld(source, age)
    tooltip:AddDoubleLine("Price now", string.format("%s (%s)", Money(item.now), addon:AHPriceAgeText(item.itemID, true)),
        0.8, 0.8, 0.8, addon:Color(old and "warning" or "profit"))
    -- TSM's age isn't known: when your own scan saw something else, show
    -- both, so a stale number is plain to see
    local scanned = source ~= "Scan" and addon:GetScanPrice(item.itemID)
    local differs = scanned and item.now > 0 and math.abs(scanned - item.now) / item.now > 0.05
    if differs then
        local t = addon:GetOwnScanTime()
        tooltip:AddDoubleLine("Your Goldsmith scan", string.format("%s (%s)", Money(scanned),
            t and addon:WhenText(t, "") or "?"),
            0.8, 0.8, 0.8, addon:Color("warning"))
    end
    if old or differs then
        tooltip:AddLine("The prices may be out of date: scan or search the AH before buying.", addon:Color("warning"))
    end
    -- Goldsmith Data's usual price (under 5 days of your own) has no days or
    -- range (Theme.lua error on a fresh install, user 2026-10-15)
    if item.regional then
        tooltip:AddDoubleLine("Usually", string.format("%s (region, last 7 days)", Money(item.usual)),
            0.8, 0.8, 0.8, 1, 1, 1)
    else
        tooltip:AddDoubleLine("Usually", string.format("%s (%s)", Money(item.usual),
            item.recent and string.format("last %d days", item.shortDays) or string.format("last %d days", item.days)),
            0.8, 0.8, 0.8, 1, 1, 1)
        addon:Explain(tooltip, item.recent
            and "The middle of its daily prices over the last week, not counting today. Vs usual is today's price against it."
            or "The middle of its daily prices over the last 30 days, until a week has 3 days of prices.")
        if item.trend then
            local r, g, b = addon:Color(TREND_COLORS[item.trend])
            tooltip:AddDoubleLine("Trend", string.format("%s (%s a month back, %+.0f%%)", TREND_WORDS[item.trend],
                Money(item.longUsual), item.move * 100), 0.8, 0.8, 0.8, r, g, b)
            addon:Explain(tooltip, "The last week's middle price against the last 30 days'. Falling: it's sliding, not dipping, so next week is likely cheaper; Goldsmith only tops you up to a week of it. Rising: stocking up now beats buying later.")
        end
        tooltip:AddDoubleLine("Range", string.format("%s - %s (30 days)", Money(item.low), Money(item.high)),
            0.8, 0.8, 0.8, 1, 1, 1)
    end
    tooltip:AddDoubleLine("You have", item.mail > 0 and string.format("%d (%d in the mailbox)", item.have + item.mail, item.mail)
        or tostring(item.have), 0.8, 0.8, 0.8, 1, 1, 1)
    -- What making it costs, when you can (crafting or salvaging)
    if item.makeUnit then
        local cheaper = item.makeUnit < item.now
        tooltip:AddDoubleLine("To " .. (item.makeWay or "make"):lower(), string.format("%s each%s", Money(item.makeUnit),
            cheaper and ", cheaper than buying" or ""), 0.8, 0.8, 0.8, addon:Color(cheaper and "profit" or "text"))
    end
    -- Used: by your crafts and salvages, however you got it
    local function Recent(label, qty, days, perWeek)
        if qty > 0 then
            tooltip:AddDoubleLine(label, string.format("%d in the last %d days (%s)", qty, days,
                (addon:FormatBuyRate(perWeek))), 0.8, 0.8, 0.8, 1, 1, 1)
        else
            tooltip:AddDoubleLine(label, string.format("none in the last %d days", days), 0.8, 0.8, 0.8, 0.6, 0.6, 0.6)
        end
    end
    Recent("You used", item.used, item.usedDays, item.perWeek)
    local since = GoldsmithDB.materialUse and GoldsmithDB.materialUse.since
    addon:Explain(tooltip, string.format("Used up by your crafts and salvages, however you got it (bought or made). Counted since %s.",
        since and date("%b %d", since) or "today"))
    Recent("You bought", item.bought, item.boughtDays, item.boughtPerWeek)
    if item.buy then
        tooltip:AddDoubleLine("Buy", string.format("%d for about %s (%d week%s of use)", item.buy, Money(item.buyCost),
            item.buyWeeks, item.buyWeeks == 1 and "" or "s"), 0.8, 0.8, 0.8, addon:Color("gold"))
        addon:Explain(tooltip, string.format("%s for %d week%s, less what you have and what's in the mailbox. More weeks the deeper the discount (2, 3 at 35%% off, 4 at 50%%); 1 while it's falling.",
            addon:FormatBuyRate(item.buyRate), item.buyWeeks, item.buyWeeks == 1 and "" or "s"))
    elseif item.buyWhy then
        tooltip:AddDoubleLine("Buy", "none: " .. item.buyWhy, 0.8, 0.8, 0.8, 0.6, 0.6, 0.6)
    end
    if #item.recipes > 0 then
        tooltip:AddLine(" ")
        tooltip:AddLine("Used in crafts that sell (profit each, no concentration; sold per day, sale rate)", 1, 0.82, 0, true)
        for i = 1, math.min(#item.recipes, CHEAP_RECIPES_SHOWN) do
            local r = item.recipes[i]
            local crafter = r.charKey ~= addon.charKey and GoldsmithDB.characters[r.charKey]
            local name = r.recipe.outputName .. (crafter and (" · " .. crafter.name) or "")
            local profit = r.profit and addon:Colorize(Signed(r.profit), r.profit > 0 and "profit" or "loss")
                or addon:Colorize("no price", "dim")
            local demandColor = addon:DemandColor(r.demand, r.itemID)
            local sales = addon:Colorize("   " .. addon:FormatDemand(r.demand) .. "/day",
                demandColor == "warning" and "warning" or "muted")
            if r.saleRate then
                sales = sales .. addon:Colorize(", ", "muted")
                    .. addon:Colorize(addon:FormatSaleRate(r.saleRate), addon:SaleRateColor(r.saleRate))
            end
            tooltip:AddDoubleLine(name, profit .. sales, 0.9, 0.9, 0.9, 1, 1, 1)
        end
        if #item.recipes > CHEAP_RECIPES_SHOWN then
            tooltip:AddLine(string.format("and %d more", #item.recipes - CHEAP_RECIPES_SHOWN), 0.6, 0.6, 0.6)
        end
    elseif item.milled then
        tooltip:AddLine("Something you salvage (mill, prospect, and so on) for what comes out.", 0.6, 0.6, 0.6, true)
    end
    addon:ClickHint(tooltip, "Click to open its page: price history and more.")
    addon:RightClickHint(tooltip, "Right-click to stock up: Buy next buys it at the AH.")
    addon:ShiftClickHint(tooltip, "Shift-click to search the AH for it (or link it in chat)")
end

-- Right-click on a cheap material: queue a stock-up for Buy next
local function CheapMenu(item)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local name = item.name
    MenuUtil.CreateContextMenu(UIParent, function(_, root)
        root:CreateTitle(name)
        if item.buy then
            root:CreateButton(string.format("Stock up: buy %d (about %s)", item.buy, Money(item.buyCost)), function()
                addon:AddStockToQueue(addon.charKey, item.itemID, item.buy, name)
            end)
        end
        root:CreateButton("Stock up: how many...", function()
            addon:AskStockUp(addon.charKey, item.itemID, name, item.buy or math.max(math.ceil(item.buyRate or 1), 1))
        end)
    end)
end

-- Sorting, as on the Crafts tab: clicking a header sorts by it, clicking
-- again reverses. Each column starts the most useful way round; rows with no
-- value go last. In stock starts most valuable first; search results
-- start best match first (no column).
local SORTS = {
    stock = {
        item  = { firstDescending = false, value = function(i) return i.name end },
        have  = { firstDescending = true,  value = function(i) return i.count end },
        each  = { firstDescending = true,  value = function(i) return i.unitValue end },
        value = { firstDescending = true,  value = function(i) return i.value end },
        -- Held longest first: the oldest date
        held  = { firstDescending = false, value = function(i) return i.heldSince end },
        price = { firstDescending = true,  value = function(i) return addon:GetMarketPrice(i.itemID) end },
        breakEven = { firstDescending = false, value = function(i) local c = addon:HeldCost(i) return c and c / 0.95 end },
        sellAll = { firstDescending = true, value = function(i) return (SellAll(i)) end },
        demand   = { firstDescending = true, value = function(i) return i.demand end },
        saleRate = { firstDescending = true, value = function(i) return i.saleRate end },
    },
    search = {
        item       = { firstDescending = false, value = function(i) return i.name end },
        profession = { firstDescending = false, value = function(i) return i.profession end },
        have       = { firstDescending = true,  value = function(i) return i.have > 0 and i.have or nil end },
        price      = { firstDescending = true,  value = function(i) return i.price end },
        vsUsual    = { firstDescending = true,  value = function(i) return VsUsual(i.itemID, i.price) end },
        listed     = { firstDescending = false, value = function(i) return (addon:GetListedCount(i.itemID)) end },
        demand     = { firstDescending = true,  value = function(i) return i.demand end },
        saleRate   = { firstDescending = true,  value = function(i) return i.saleRate end },
    },
    cheap = {
        item     = { firstDescending = false, value = function(i) return i.name end },
        -- Biggest discount first: the most negative
        discount = { firstDescending = false, value = function(i) return i.diff end },
        price    = { firstDescending = true,  value = function(i) return i.now end },
        usual    = { firstDescending = true,  value = function(i) return i.usual end },
        have     = { firstDescending = true,  value = function(i) return (i.have + (i.mail or 0)) > 0 and (i.have + (i.mail or 0)) or nil end },
        use      = { firstDescending = true,  value = function(i) return i.perWeek > 0 and i.perWeek or nil end },
        buy      = { firstDescending = true,  value = function(i) return i.buy end },
        listed   = { firstDescending = true,  value = function(i) return (addon:GetListedCount(i.itemID)) end },
        trend    = { firstDescending = false, value = function(i) return i.move end },
        demand   = { firstDescending = true,  value = function(i) return i.demand end },
        saleRate = { firstDescending = true,  value = function(i) return i.saleRate end },
        usedIn   = { firstDescending = true,  value = function(i) return #i.recipes > 0 and i.profitable or nil end },
    },
}
local DEFAULT_SORTS = { stock = { key = "value", descending = true }, cheap = { key = "discount", descending = false } }

-- The sort for a list ("stock" or "search"), or nil for its own order
local function GetSort(mode)
    local sort = GoldsmithDB.ui2.itemSorts and GoldsmithDB.ui2.itemSorts[mode]
    if sort and SORTS[mode][sort.key] then return sort end
    return DEFAULT_SORTS[mode]
end

local function SetSort(mode, key)
    local ui = GoldsmithDB.ui2
    ui.itemSorts = ui.itemSorts or {}
    local current = GetSort(mode)
    if current and current.key == key then
        ui.itemSorts[mode] = { key = key, descending = not current.descending }
    else
        ui.itemSorts[mode] = { key = key, descending = SORTS[mode][key].firstDescending }
    end
end

local function SortItems(items, mode)
    local sort = GetSort(mode)
    if not sort then return end
    local getValue = SORTS[mode][sort.key].value
    local values = {}
    for _, item in ipairs(items) do values[item] = getValue(item) or false end
    -- Can wait for a frame on long lists (Settings.lua)
    addon:Sort(items, function(a, b)
        local va, vb = values[a], values[b]
        if va and vb and va ~= vb then
            if sort.descending then return va > vb end
            return va < vb
        end
        if (va == false) ~= (vb == false) then return vb == false end
        return a.name < b.name
    end)
end

local function FillSearchRow(row, item)
    local c = row.cells
    c.item:SetText(ItemText(item.name, item.itemID))
    c.profession:SetText(item.profession and (addon:ProfessionIconText(item.profession) .. item.profession) or "-")
    c.profession:SetTextColor(addon:Color("muted"))
    c.have:SetText(item.have > 0 and tostring(item.have) or "-")
    if item.have == 0 then c.have:SetTextColor(addon:Color("dim")) end
    c.price:SetText(item.price and Money(item.price) or "-")
    local diff = VsUsual(item.itemID, item.price)
    if diff then
        local pct = math.floor(diff * 100 + (diff >= 0 and 0.5 or -0.5))
        c.vsUsual:SetText((pct > 0 and "+" or "") .. pct .. "%")
        c.vsUsual:SetTextColor(addon:Color(diff >= 0.25 and "warning" or "muted"))
    else
        Dash(c.vsUsual)
    end
    FillListed(c.listed, item.itemID)
    FillSalesCells(c, item)
end

local function FillStockRow(row, item)
    local c = row.cells
    c.item:SetText(ItemText(item.name, item.itemID))
    c.have:SetText(tostring(item.count))
    c.each:SetText(item.unitValue and Money(item.unitValue) or "-")
    c.value:SetText(Money(item.value))
    if item.heldSince then
        local days = DaysSince(item.heldSince)
        c.held:SetText(Plural(days, "day"))
        c.held:SetTextColor(addon:Color(days >= addon:Setting("heldDays") and "warning" or "text"))
    else
        c.held:SetText("-")
        c.held:SetTextColor(addon:Color("dim"))
    end
    local price = addon:GetMarketPrice(item.itemID)
    c.price:SetText(price and Money(price) or "-")
    c.price:SetTextColor(addon:Color("muted"))
    local all, cost = SellAll(item)
    local held = addon:HeldCost(item)
    if held then
        c.breakEven:SetText(Money(held / 0.95))
        c.breakEven:SetTextColor(addon:Color("muted"))
    else
        Dash(c.breakEven)
    end
    if all then
        c.sellAll:SetText(addon:FormatSignedMoney(all))
        c.sellAll:SetTextColor(addon:Color(addon:MoneyColor(all)))
    else
        Dash(c.sellAll)
    end
    FillSalesCells(c, item)
end

-- Where Worth comes from (GetStockValue's worthFrom)
local WORTH_FROM = {
    ah = "Worth: that, after the 5% cut.",
    vendor = "Worth: what a vendor pays.",
    contents = "Worth: what's inside, on average.",
    cost = "No AH price: worth what it cost you.",
}

local function StockTooltip(tooltip, item)
    tooltip:AddLine(ItemText(item.name, item.itemID), 1, 1, 1)
    addon:AddItemDescription(tooltip, item.itemID)
    for _, entry in ipairs(item.byCharacter or {}) do
        tooltip:AddDoubleLine(entry.name, addon:StockWhereText(entry), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    if item.cost and item.cost > 0 then
        tooltip:AddDoubleLine("Cost you", Money(item.cost) .. " each", 0.8, 0.8, 0.8, 1, 1, 1)
    end
    -- The price Worth goes by: Hillman's Shoulders said 12s here, worth
    -- 10s 45c "after the 5% cut" (the lowest was 11s, 2026-12-29)
    local price = item.worthFrom == "ah" and addon:GetSellNowPrice(item.itemID)
    if price then tooltip:AddDoubleLine("Lowest on the AH", Money(price) .. " each", 0.8, 0.8, 0.8, 1, 1, 1) end
    tooltip:AddLine(WORTH_FROM[item.worthFrom] or "No price: not counted.", 0.6, 0.6, 0.6, true)
    addon:ClickHint(tooltip, "Click to open its page.")
    addon:ShiftClickHint(tooltip, "Shift-click to search the AH for it (or link it in chat)")
end

-- Item page

local function CostRow(parent, top)
    local r = {}
    r.label = UI.Text(parent, "body", "text")
    r.label:SetPoint("TOPLEFT", 16, top)
    r.value = UI.Text(parent, "value", nil, "RIGHT")
    r.value:SetPoint("TOPRIGHT", -16, top + 2)
    r.note = UI.Text(parent, "small", "muted")
    r.note:SetPoint("TOPLEFT", r.label, "BOTTOMLEFT", 0, -3)
    r.note:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
    r.note:SetWordWrap(true)
    r.note:SetMaxLines(2)
    function r:Set(label, value, valueColor, note)
        r.label:SetText(label or "")
        r.value:SetText(value or "")
        r.value:SetTextColor(addon:Color(valueColor or "text"))
        r.note:SetText(note or "")
        local shown = label ~= nil
        r.label:SetShown(shown); r.value:SetShown(shown); r.note:SetShown(shown)
    end
    return r
end

local function StatsText(stats, finishing)
    -- Recipes from before Dragonflight have no crafting stats at all
    if not stats then return "Base recipe numbers: older recipes have no multicraft or resourcefulness. For newer ones, open the profession." end
    local parts = {}
    if stats.multicraft > 0 then table.insert(parts, string.format("multicraft %.1f%%", stats.multicraft)) end
    if stats.resourcefulness > 0 then table.insert(parts, string.format("resourcefulness %.1f%%", stats.resourcefulness)) end
    -- Says what it is first: "From your stats" alone didn't say it's the
    -- cost of one made now (Reddit feedback, 2026-10-29)
    if #parts == 0 then return "One made now, at today's prices (no multicraft or resourcefulness yet)" end
    local with = finishing and #finishing > 0 and (" and " .. table.concat(finishing, " and ")) or ""
    return "One made now, at today's prices, with your " .. table.concat(parts, ", ") .. with
end

local ACTIVITY_COLORS = { Sold = "profit", Bought = "loss", Posted = "warning", Crafted = "line" }

local function CreatePage(parent)
    local page = CreateFrame("Frame", nil, parent)
    -- Laid out for the normal width: that, centered in a wider window
    page:SetPoint("TOP")
    page:SetPoint("BOTTOM")
    page:SetWidth(WIDTH)
    page:Hide()

    page.back = UI.Button(page, "< Items", 76, 26, function()
        page.item = nil
        addon.RefreshWindow()
    end)
    page.back:SetPoint("TOPLEFT", 0, 0)
    page.icon = page:CreateTexture(nil, "ARTWORK")
    page.icon:SetSize(36, 36)
    page.icon:SetPoint("LEFT", page.back, "RIGHT", 14, -6)
    page.name = UI.Text(page, "title")
    page.name:SetPoint("TOPLEFT", page.icon, "TOPRIGHT", 12, 0)
    page.name:SetPoint("RIGHT", page, "RIGHT", -140, 0)
    page.sub = UI.Text(page, "small", "muted")
    page.sub:SetPoint("TOPLEFT", page.name, "BOTTOMLEFT", 0, -4)
    page.sub:SetPoint("RIGHT", page, "RIGHT", -140, 0)
    -- Hovering the icon or name: what the item does, as everywhere else.
    -- Shift-click searches the AH for it (or links it in chat), like the
    -- planner's title (user, 2026-10-16)
    local titleHover = CreateFrame("Button", nil, page)
    titleHover:SetPoint("TOPLEFT", page.icon, "TOPLEFT")
    titleHover:SetPoint("BOTTOMLEFT", page.icon, "BOTTOMLEFT")
    titleHover:SetPoint("RIGHT", page.name, "RIGHT", 0, 0)
    titleHover:EnableMouse(true)
    titleHover:SetScript("OnClick", function()
        local d = page.details
        if d and IsShiftKeyDown() then addon:ShiftClickItem(d.itemID, d.name) end
    end)
    UI.SetTooltip(titleHover, function(tooltip)
        local d = page.details
        if not d then return end
        tooltip:AddLine(page.name:GetText() or d.name or "", 1, 1, 1)
        addon:AddItemDescription(tooltip, d.itemID)
        addon:ShiftClickHint(tooltip, "Shift-click to search the AH for it (or link it in chat)", true)
    end)
    page.titleHover = titleHover
    page.craft = UI.Button(page, "Craft this", 120, 28, function()
        local d = page.details
        if d and d.recipe then
            -- With concentration when this tier needs it
            addon:OpenCraftPlan(d.recipe, d.tier and { tier = d.tier, concentrate = d.concentration ~= nil } or nil,
                d.charKey)
        end
    end)
    page.craft:SetPoint("TOPRIGHT", 0, 0)
    UI.SetTooltip(page.craft, function(tooltip)
        tooltip:AddLine("Open the planner: materials, quantity and a shopping list.", 1, 1, 1, true)
    end)

    -- Tiles
    page.tiles = {}
    for i = 1, 5 do
        page.tiles[i] = UI.StatTile(page, i == 5 and "highlight" or "panel")
    end
    -- Laid out across the width, without the ones left out (Usual price
    -- and Sold per day with no data yet; declutter S22, user 2026-12-27)
    function page:LayoutTiles(shown)
        local list = {}
        for i, tile in ipairs(page.tiles) do
            tile:SetShown(shown[i] ~= false)
            if shown[i] ~= false then table.insert(list, tile) end
        end
        local width = (WIDTH - (#list - 1) * 10) / #list
        for i, tile in ipairs(list) do
            tile:ClearAllPoints()
            tile:SetWidth(width)
            tile:SetPoint("TOPLEFT", (i - 1) * (width + 10), -52)
        end
    end
    page:LayoutTiles({})

    local panelTop = -52 - 76 - GAP
    local panelWidth = (WIDTH - 2 * GAP) / 3

    -- What it costs
    local costs = UI.Panel(page)
    costs:SetPoint("TOPLEFT", 0, panelTop)
    costs:SetPoint("BOTTOMLEFT", 0, 0)
    costs:SetWidth(panelWidth)
    local costsTitle = UI.Text(costs, "heading")
    costsTitle:SetPoint("TOPLEFT", 16, -14)
    costsTitle:SetText("What it costs")
    -- The other costs (estimated, worst case, break-even made now) in its
    -- hover (declutter S22)
    UI.SetTooltip(costs, function(tooltip) if page.costTip then page.costTip(tooltip) end end)
    page.costRows = { CostRow(costs, -44), CostRow(costs, -94), CostRow(costs, -144), CostRow(costs, -194),
                      CostRow(costs, -244) }
    page.concNote = UI.Text(costs, "small", "conc")
    page.concNote:SetPoint("TOPLEFT", 16, -292)
    page.concNote:SetPoint("RIGHT", -16, 0)
    page.tiersLabel = UI.Text(costs, "label", "muted")
    page.tiersLabel:SetText("TIERS")
    page.tierRows = {}
    for i = 1, TIER_ROWS do
        local row = CreateFrame("Button", nil, costs, "BackdropTemplate")
        row:SetHeight(22)
        row:SetPoint("BOTTOMLEFT", 10, 12 + (TIER_ROWS - i) * 24)
        row:SetPoint("RIGHT", costs, "RIGHT", -10, 0)
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(addon:Color("hover"))
        row.label = UI.Text(row, "small", "text")
        row.label:SetPoint("LEFT", 6, 0)
        row.value = UI.Text(row, "small", "muted", "RIGHT")
        row.value:SetPoint("RIGHT", -6, 0)
        -- A long name stops short of the price instead of running into it
        row.label:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
        row:SetScript("OnClick", function(self)
            page.item.itemID = self.itemID
            addon.RefreshWindow()
        end)
        page.tierRows[i] = row
    end

    -- Price chart
    local chartPanel = UI.Panel(page)
    chartPanel:SetPoint("TOPLEFT", panelWidth + GAP, panelTop)
    chartPanel:SetPoint("BOTTOMLEFT", panelWidth + GAP, 0)
    chartPanel:SetWidth(panelWidth)
    local chartTitle = UI.Text(chartPanel, "heading")
    chartTitle:SetPoint("TOPLEFT", 16, -14)
    chartTitle:SetText("Price, 30 days")
    -- Its own line under the title: beside it, the band's prices ran into
    -- the title on a narrow window (user, 2026-11-19)
    page.chartNote = UI.Text(chartPanel, "label", "dim")
    page.chartNote:SetPoint("TOPLEFT", chartTitle, "BOTTOMLEFT", 0, -4)
    page.chartNote:SetPoint("RIGHT", chartPanel, "RIGHT", -16, 0)
    local chartArea = CreateFrame("Frame", nil, chartPanel)
    chartArea:SetPoint("TOPLEFT", 16, -54)
    chartArea:SetPoint("BOTTOMRIGHT", -16, 48)
    page.chart = UI.LineChart(chartArea)
    page.chart:SetAllPoints()
    page.chartEmpty = UI.Text(chartArea, "small", "muted", "CENTER")
    page.chartEmpty:SetPoint("CENTER")
    page.chartEmpty:SetWidth(panelWidth - 50)
    page.chartEmpty:SetWordWrap(true)
    page.chartStart = UI.Text(chartPanel, "label", "dim")
    page.chartStart:SetPoint("TOPLEFT", chartArea, "BOTTOMLEFT", 0, -6)
    page.chartEnd = UI.Text(chartPanel, "label", "dim", "RIGHT")
    page.chartEnd:SetPoint("TOPRIGHT", chartArea, "BOTTOMRIGHT", 0, -6)
    page.chartRange = UI.Text(chartPanel, "small", "muted", "CENTER")
    page.chartRange:SetPoint("BOTTOM", 0, 14)

    -- Your activity
    local activity = UI.Panel(page)
    activity:SetPoint("TOPLEFT", 2 * (panelWidth + GAP), panelTop)
    activity:SetPoint("BOTTOMRIGHT", 0, 0)
    -- Two chips to switch between, like History's filters, so they read as
    -- buttons (user, 2026-11-13: plain headings took a second to find):
    -- Your activity, and Craft it into (N) when recipes use it
    local function SetMode(into)
        GoldsmithDB.ui2.itemPageInto = into or nil
        page:ShowMode()
    end
    page.activityTab = UI.Chip(activity, "Your activity", function() SetMode(false) end)
    page.activityTab:SetPoint("TOPLEFT", 12, -10)
    page.intoTab = UI.Chip(activity, "Craft it into", function() SetMode(true) end)
    page.intoTab:SetPoint("LEFT", page.activityTab, "RIGHT", 6, 0)
    UI.SetTooltip(page.intoTab, function(tooltip)
        tooltip:AddLine("Craft it into", 1, 1, 1)
        tooltip:AddLine("Every recipe that uses it, with its profit. Above zero, crafting it beats selling it.", 0.8, 0.8, 0.8, true)
    end)
    page.earned = UI.Text(activity, "small", "muted")
    page.earned:SetPoint("TOPLEFT", 16, -42)
    page.earned:SetPoint("RIGHT", -16, 0)
    page.activityRows = {}
    local function AddActivityRow(i)
        local row = {}
        local top = -62 - (i - 1) * 21
        row.date = UI.Text(activity, "label", "dim")
        row.date:SetPoint("TOPLEFT", 16, top - 1)
        row.date:SetWidth(44)
        row.gold = UI.Text(activity, "small", nil, "RIGHT")
        row.gold:SetPoint("TOPRIGHT", -16, top)
        row.detail = UI.Text(activity, "small")
        row.detail:SetPoint("TOPLEFT", 64, top)
        row.detail:SetPoint("RIGHT", row.gold, "LEFT", -6, 0)
        page.activityRows[i] = row
    end
    -- As many rows as fit above the History link, so the panel fills
    -- (user, 2026-11-03)
    local function ActivityRowCount()
        local fit = math.floor((activity:GetHeight() - 62 - 14 - 34) / 21) + 1
        return math.max(ACTIVITY_ROWS, fit)
    end
    for i = 1, ACTIVITY_ROWS do AddActivityRow(i) end
    -- A link to this item's full history
    page.moreButton = CreateFrame("Button", nil, activity)
    page.moreButton:SetPoint("BOTTOMLEFT", 16, 10)
    page.moreButton:SetSize(240, 16)
    page.more = UI.Text(page.moreButton, "small", "gold")
    page.more:SetPoint("LEFT")
    page.moreButton:SetScript("OnClick", function()
        if page.details then addon:OpenHistory({ item = page.details.name }) end
    end)
    page.moreButton:SetScript("OnEnter", function() page.more:SetTextColor(addon:Color("text")) end)
    page.moreButton:SetScript("OnLeave", function() page.more:SetTextColor(addon:Color("gold")) end)

    -- Craft it into: one row per recipe, most profit first; click for its plan
    local INTO_ROW = 22
    page.into = CreateFrame("Frame", nil, activity)
    page.into:SetPoint("TOPLEFT", 8, -42)
    page.into:SetPoint("BOTTOMRIGHT", -8, 8)
    page.intoNote = UI.Text(page.into, "small", "muted")
    page.intoNote:SetPoint("TOPLEFT", 8, -2)
    page.intoNote:SetPoint("RIGHT", -8, 0)
    page.intoRows = {}
    local function IntoRow(i)
        if page.intoRows[i] then return page.intoRows[i] end
        local row = CreateFrame("Button", nil, page.into)
        row:SetHeight(INTO_ROW)
        row:SetPoint("TOPLEFT", 0, -18 - (i - 1) * INTO_ROW)
        row:SetPoint("RIGHT", page.into, "RIGHT", 0, 0)
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(addon:Color("hover"))
        row.value = UI.Text(row, "small", nil, "RIGHT")
        row.value:SetPoint("RIGHT", -8, 0)
        row.name = UI.Text(row, "small")
        row.name:SetPoint("LEFT", 8, 0)
        row.name:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
        row.name:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            local e = self.entry
            if not e then return end
            -- Not learned: its item's page, as on the Crafts tab
            if e.unlearned then
                addon:OpenItem(e.recipe.outputName, e.itemID)
            else
                addon:OpenCraftPlan(e.recipe, nil, e.charKey)
            end
        end)
        row:SetScript("OnEnter", function(self)
            local e = self.entry
            if not e then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(e.recipe.outputName, 1, 1, 1)
            local c = GoldsmithDB.characters[e.charKey]
            GameTooltip:AddDoubleLine(e.unlearned and "Could learn it" or "Made by", c and c.name or e.charKey,
                0.8, 0.8, 0.8, 1, 1, 1)
            if e.profit then
                local r, g, b = addon:Color(addon:MoneyColor(e.profit))
                GameTooltip:AddDoubleLine("Profit each", Signed(e.profit) .. (e.partial and "*" or ""), 0.8, 0.8, 0.8, r, g, b)
            end
            if e.unlearned then
                GameTooltip:AddLine("Not learned yet: profit if you learned it.", 1, 0.6, 0.2, true)
            elseif e.whyNot then
                GameTooltip:AddLine("Not recommended: " .. e.whyNot, 1, 0.6, 0.2, true)
            end
            GameTooltip:AddLine("Its materials at today's AH prices, this one included, with the cheapest mix.", 0.6, 0.6, 0.6, true)
            addon:ClickHint(GameTooltip, e.unlearned and "Click to open its page." or "Click to plan it.")
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
        page.intoRows[i] = row
        return row
    end

    -- Which of the two shows (the choice is kept; Craft it into only when
    -- something uses it)
    function page:ShowMode()
        local into = GoldsmithDB.ui2.itemPageInto and page.intoList and #page.intoList > 0
        page.intoTab:SetShown(page.intoList ~= nil and #page.intoList > 0)
        page.activityTab:SetSelected(not into)
        page.intoTab:SetSelected(into)
        page.into:SetShown(into)
        page.earned:SetShown(not into)
        for _, row in ipairs(page.activityRows) do
            if into then row.date:Hide(); row.detail:Hide(); row.gold:Hide() end
        end
        if into then
            page.moreButton:Hide()
        elseif page.details then
            page.moreButton:SetShown(#page.details.activity > 0)
            -- Rows hidden for Craft it into come back
            if page.activityShown then page.activityShown() end
        end
    end

    function page:FillInto(list)
        page.intoList = list
        page.intoTab:SetText(string.format("Craft it into (%d)", #list))
        local fit = math.max(math.floor(((page.into:GetHeight() or 300) - 20) / INTO_ROW), 1)
        local made, notLearned = 0, 0
        for _, e in ipairs(list) do
            if e.profit and e.profit > 0 then made = made + 1 end
            if e.unlearned then notLearned = notLearned + 1 end
        end
        -- Short: "(1 not learned)" on the end was cut off (user, 2026-11-17)
        if notLearned > 0 then
            page.intoNote:SetText(string.format("%d recipe%s, %d beat selling it, %d not learned", #list,
                #list == 1 and "" or "s", made, notLearned))
        else
            page.intoNote:SetText(string.format("%d recipe%s, %d make%s more than selling it", #list,
                #list == 1 and "" or "s", made, made == 1 and "s" or ""))
        end
        for i = 1, math.max(#page.intoRows, math.min(#list, fit)) do
            local e = i <= fit and list[i]
            local row = (e or page.intoRows[i]) and IntoRow(i)
            if row then
                row.entry = e or nil
                if e then
                    local tier = e.tier and e.tierCount and (addon:TierIconText(e.tier, e.tierCount) .. " ") or ""
                    row.name:SetText(addon:ProfessionIconText(e.recipe.profession) .. tier .. e.recipe.outputName
                        .. (e.unlearned and addon:Colorize(" (not learned)", "dim") or ""))
                    row.name:SetTextColor(addon:Color(e.whyNot and "muted" or "text"))
                    if e.profit then
                        row.value:SetText(Signed(e.profit) .. (e.partial and "*" or ""))
                        row.value:SetTextColor(addon:Color(addon:MoneyColor(e.profit)))
                    else
                        row.value:SetText("-")
                        row.value:SetTextColor(addon:Color("dim"))
                    end
                    row:Show()
                else
                    row:Hide()
                end
            end
        end
    end

    function page:Fill()
        local d = addon:GetItemDetails(page.item.name, page.item.itemID)
        page.details = d
        page.item.itemID = d.itemID
        -- Any item's chart fills in from the first time its page opens
        -- (user, 2026-10-27)
        -- One a scan saved days for keeps them, tracked from now on
        local market = GoldsmithDB.marketHistory
        if d.itemID and (#d.history == 0 or (market and market[d.itemID])) then addon:WatchItemPrice(d.itemID) end

        -- Header
        page.icon:SetTexture(d.itemID and C_Item.GetItemIconByID(d.itemID) or 134400)
        page.name:SetText(ItemText(d.name, d.itemID))
        local quality = d.itemID and C_Item.GetItemQualityByID(d.itemID)
        local qualityColor = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        if qualityColor then
            page.name:SetTextColor(qualityColor.r, qualityColor.g, qualityColor.b)
        else
            page.name:SetTextColor(addon:Color("text"))
        end
        local sub = {}
        if d.tier then table.insert(sub, string.format("Tier %d of %d", d.tier, d.tierCount or d.tier)) end
        if d.usedIn then
            table.insert(sub, "Used in " .. table.concat(d.usedIn, ", "))
        elseif d.profession then
            table.insert(sub, d.profession)
        end
        local expansion = d.itemID and addon:GetItemExpansion(d.itemID)
        if expansion and not addon.isForever then table.insert(sub, addon:GetExpansionName(expansion)) end
        if d.recipe and d.charKey and d.charKey ~= addon.charKey then
            local c = GoldsmithDB.characters[d.charKey]
            table.insert(sub, "crafted on " .. (c and c.name or d.charKey))
        end
        page.sub:SetText(table.concat(sub, "  ·  "))
        page.sub:SetTextColor(addon:Color("muted"))
        -- An enchant with no scroll found: say so, it isn't broken
        local scrollMissing = not d.itemID and addon:EnchantScrollMissing(nil, d.name)
        if scrollMissing then
            page.sub:SetText("Scroll not found yet: it fills in once an AH scan sees one, or you craft one.")
            page.sub:SetTextColor(addon:Color("warning"))
        end
        page.craft:SetShown(d.recipe ~= nil)

        -- Tiles
        local t = page.tiles
        local stale = d.priceAge and d.priceAge >= STALE_PRICE_DAYS
        -- An adjusted price (undercut or shelf listing replaced by the usual
        -- price) gets a ~ and an orange source line, with the reason in the
        -- hover
        local adjusted = addon:PriceAdjusted(d.priceNote)
        t[1]:Set("AH price", d.price and ((adjusted and "~" or "") .. Money(d.price)) or "-", d.price and "text" or "dim",
            d.price and d.priceText or (scrollMissing and "scroll not found yet" or "scan the AH"),
            (stale or adjusted) and "warning" or "muted")
        t[1].tooltip = function(tooltip)
            tooltip:AddLine("AH price", 1, 1, 1)
            if d.priceSource then tooltip:AddDoubleLine("From", d.priceText or d.priceSource, 0.8, 0.8, 0.8, 1, 1, 1) end
            addon:AddPriceNote(tooltip, d.priceNote)
            if stale then tooltip:AddLine("A few days old, so it may be off.", 1, 0.6, 0.2, true) end
        end

        local insight = d.insight
        local region = d.region
        if insight then
            local pct = insight.diff * 100
            local note = math.abs(pct) < 1 and "about usual right now"
                or string.format("now %.0f%% %s usual", math.abs(pct), pct > 0 and "above" or "below")
            t[2]:Set("Usual price", Money(insight.usual), "text", note)
        elseif region and (region.sold or region.long or region.listed) then
            -- Not 5 days of your own yet: TSM's region price, what it sold
            -- for first
            t[2]:Set("Usual price", Money(region.sold or region.long or region.listed), "text",
                region.sold and "region sales (TSM)" or "region listings (TSM)")
        else
            t[2]:Set("Usual price", "-", "dim", string.format("needs 5 days (%d so far)", d.historyDays or 0))
        end
        local usualShown = insight ~= nil or (region and (region.sold or region.long or region.listed)) ~= nil
        t[2].tooltip = function(tooltip)
            tooltip:AddLine("Usual price", 1, 1, 1)
            if region then
                if region.sold then tooltip:AddDoubleLine("Sells for (region)", Money(region.sold), 0.8, 0.8, 0.8, 1, 1, 1) end
                if region.listed then tooltip:AddDoubleLine("Listed at (region)", Money(region.listed), 0.8, 0.8, 0.8, 1, 1, 1) end
                if region.long then tooltip:AddDoubleLine("Listed at, long run", Money(region.long), 0.8, 0.8, 0.8, 1, 1, 1) end
                addon:Explain(tooltip, "From TSM, the whole region. Listings often sit above what sells.", 0.6, 0.6, 0.6, true)
                if not insight then
                    tooltip:AddLine(string.format("Your own usual price needs 5 days (%d so far).", d.historyDays or 0), 0.6, 0.6, 0.6, true)
                    return
                end
                tooltip:AddLine(" ")
            end
            if insight and insight.regional then
                addon:Explain(tooltip, string.format("Goldsmith Data's price for your region over the last 7 days, until you have %d days of your own (%d so far).",
                    5, d.historyDays or 0), 0.6, 0.6, 0.6, true)
            else
                addon:Explain(tooltip, "The middle of the daily prices over the last week, not counting today (the last 30 days until a week has 3). Each day's price is the middle of that day's scans.", 0.6, 0.6, 0.6, true)
            end
            if insight and not insight.regional then
                tooltip:AddDoubleLine("Lowest", Money(insight.low), 0.8, 0.8, 0.8, 1, 1, 1)
                tooltip:AddDoubleLine("Highest", Money(insight.high), 0.8, 0.8, 0.8, 1, 1, 1)
                tooltip:AddDoubleLine("Days of prices", tostring(insight.days), 0.8, 0.8, 0.8, 1, 1, 1)
            end
        end

        -- Where it's from is in the hover; the tile only has room for one note
        local demandNote = d.saleRate and addon:Colorize(addon:FormatSaleRate(d.saleRate) .. " of listings sell",
                addon:SaleRateColor(d.saleRate))
            or (d.demandSource == "your sales" and "your sales" or "region (TSM)")
        -- Without TSM: Goldsmith Data's sell level (as on the Crafts tab),
        -- with your own sales per day in the note when you have some
        local sellLevel = not addon:HasTSM() and addon:GetSellLevel(d.itemID)
        if sellLevel then
            t[3]:Set("Sells", addon:SellLevelText(sellLevel), addon:SellLevelColor(sellLevel),
                -- Its window said: "you sell 263 a day" next to the board's
                -- all-time 112 a day read as a mismatch (user, 2026-10-27)
                -- Tiers sharing a name: your rate is both tiers', so it's
                -- only in the hover (on the tile it was cut short)
                d.demand and not d.sharedName
                    and string.format("last %d days: %s a day", addon.OWN_SALES_DAYS, addon:FormatDemand(d.demand))
                    or "region, last 7 days")
        else
            t[3]:Set("Sold per day", addon:FormatDemand(d.demand), addon:DemandColor(d.demand, d.itemID),
                d.demand and demandNote or "no sales data")
        end
        page:LayoutTiles({ [2] = usualShown, [3] = (sellLevel or d.demand) and true or false })
        t[3].tooltip = function(tooltip)
            if sellLevel then
                tooltip:AddLine("Sells", 1, 1, 1)
                local r, g, b = addon:Color(addon:SellLevelColor(sellLevel))
                tooltip:AddDoubleLine("Sells", addon:SellLevelText(sellLevel) .. " (Goldsmith Data, last 7 days)",
                    0.8, 0.8, 0.8, r, g, b)
                if d.demand then
                    tooltip:AddDoubleLine("You sell", addon:FormatDemand(d.demand) .. " a day"
                        .. (d.sharedName and (" (" .. d.sharedName .. ")") or ""), 0.8, 0.8, 0.8, 1, 1, 1)
                end
                addon:Explain(tooltip, "From the region's AH every hour: how often it sells, and how much is listed near the lowest price. Sells: often, with little stock ahead of you. Slow: now and then. Hardly sells: rarely. With TSM installed, this shows sales per day and sale rate instead.", 0.6, 0.6, 0.6, true)
                return
            end
            tooltip:AddLine("Sold per day", 1, 1, 1)
            if d.demand then
                local r, g, b = addon:Color(addon:DemandColor(d.demand, d.itemID))
                tooltip:AddDoubleLine("Sold per day", string.format("%s (%s)",
                    addon:FormatDemand(d.demand), d.demandSource or "?"), 0.8, 0.8, 0.8, r, g, b)
            end
            if d.saleRate then
                local r, g, b = addon:Color(addon:SaleRateColor(d.saleRate))
                tooltip:AddDoubleLine("Sale rate", addon:FormatSaleRate(d.saleRate)
                    .. " of listings sell", 0.8, 0.8, 0.8, r, g, b)
            end
        end

        local heldDays = d.heldSince and DaysSince(d.heldSince)
        local heldNote = heldDays and ("held " .. Plural(heldDays, "day"))
            or (d.have > 0 and WhoCounts() or "none on any character")
        t[4]:Set("You have", tostring(d.have), d.have > 0 and "text" or "dim", heldNote,
            heldDays and heldDays >= addon:Setting("heldDays") and "warning" or "muted")
        t[4].tooltip = function(tooltip)
            tooltip:AddLine("You have", 1, 1, 1)
            for _, entry in ipairs(d.byCharacter or {}) do
                tooltip:AddDoubleLine(entry.name, addon:StockWhereText(entry), 0.8, 0.8, 0.8, 1, 1, 1)
            end
            if d.have == 0 then tooltip:AddLine("None on any character" .. addon:AndWarband(" or in the warband bank") .. ".", 0.6, 0.6, 0.6, true) end
            if heldDays then
                addon:Explain(tooltip, "Held since your oldest copy was made (oldest sold first).", 0.6, 0.6, 0.6, true)
            elseif d.have > 0 then
                addon:Explain(tooltip, "No held time: only shown for things you craft to sell, not materials you keep for your own crafts (unless you've listed some this week).",
                    0.6, 0.6, 0.6, true)
            end
        end

        local fromText = { yours = "what yours cost you", paid = "what yours cost you", estimated = "the estimated cost",
            worst = "the worst-case cost (see Settings)" }
        if d.breakEven then
            local selling = d.price and d.price * 0.95 - (d.breakEven * 0.95)
            -- Says whose break-even it is: a concentration craft recommended
            -- at today's cost next to a break-even far above the AH price
            -- read as a contradiction (Reddit feedback, 2026-10-29)
            local held = d.breakEvenFrom ~= "estimated"
            local crafted = d.recipe and not d.material
            -- None held: "the ones you hold" next to You have 0 read wrong
            -- (user, 2026-11-10, gold Gloaming Alloy): your last ones'
            local whose = not held and "ones you make now"
                or (d.have or 0) > 0 and "the ones you hold"
                or d.breakEvenFrom == "paid" and "the ones you bought"
                or "the ones you made"
            t[5]:Set("Break-even", Money(d.breakEven), "gold", "for " .. whose)
            t[5].tooltip = function(tooltip)
                tooltip:AddLine("Break-even", 1, 1, 1)
                tooltip:AddLine(string.format("Sell above this and %s don't lose gold: %s (%s) plus the 5%% AH cut.",
                    whose, fromText[d.breakEvenFrom],
                    Money(d.breakEven * (1 - AH_CUT))), 0.6, 0.6, 0.6, true)
                if crafted then
                    tooltip:AddLine("Concentration costs no gold, so it isn't in it.", 0.6, 0.6, 0.6, true)
                end
                if held and crafted and d.estimated then
                    tooltip:AddDoubleLine("Making one now", "break-even " .. Money(d.estimated / (1 - AH_CUT)),
                        0.8, 0.8, 0.8, 1, 1, 1)
                end
                if selling then
                    tooltip:AddDoubleLine("At today's AH price", Signed(selling) .. " each", 0.8, 0.8, 0.8,
                        addon:Color(addon:MoneyColor(selling)))
                end
            end
        else
            t[5]:Set("Break-even", "-", "dim",
                d.freeMade and "made from what you gathered" or d.free and "yours were gathered or looted"
                    or "no cost known yet")
            t[5].tooltip = nil
        end

        -- What it costs. Profit each now and what your sales got fill the
        -- panel with the "still worth it?" answer (two lines left it mostly
        -- empty on a flip like Plant Protein, user 2026-10-27)
        local r = page.costRows
        local function ProfitNow(row, cost, costText)
            if not (cost and d.price) then return row:Set(nil) end
            local profit = d.price * (1 - AH_CUT) - cost
            -- ROI on the note line: "-221.35g (-39% ROI)" in the value nearly
            -- touched the label on Amani Cornucopia, and a bigger number ran
            -- into it (Reddit feedback, 2026-10-29)
            row:Set("Profit each now", Signed(profit), addon:MoneyColor(profit),
                Roi(profit / cost * 100) .. " ROI. AH price after the 5% cut, minus " .. costText)
        end
        page.costTip = nil
        if d.recipe and not d.material then
            -- Two lines: what yours cost (or one made now, none made yet)
            -- and Profit each now; the other costs in the box's hover
            -- (declutter S22, user 2026-12-27: two break-evens and three
            -- costs read as too much)
            if d.yours then
                -- How many it averages: more held than crafts recorded (some
                -- bought) names the crafts instead
                local held, count = d.yoursHeld or 0, d.yoursCount or 0
                local note = "your last crafts, all sold"
                if (d.have or 0) > 0 then
                    if d.yoursBought then
                        note = d.yoursCrafted == 0 and "what you paid"
                            or string.format("%d bought, %d crafted", d.yoursBought, d.yoursCrafted)
                    elseif count >= held then
                        note = held == 1 and "the one you hold" or string.format("average of the %d you hold", held)
                    else
                        note = count == 1 and "your latest craft" or string.format("average of your latest %d crafts", count)
                    end
                end
                r[1]:Set("Yours cost you", Money(d.yours), "text", note)
            else
                r[1]:Set("Estimated", d.estimated and (Money(d.estimated) .. (d.partial and "+" or "")) or "-", "text",
                    "one made now, at today's prices")
            end
            if d.yours and (d.have or 0) > 0 then ProfitNow(r[2], d.yours, "what yours cost")
            else ProfitNow(r[2], d.estimated, "the estimated cost") end
            r[3]:Set(nil)
            r[4]:Set(nil)
            r[5]:Set(nil)
            page.costTip = function(tooltip)
                tooltip:AddLine("What it costs", 1, 1, 1)
                if d.yours and d.estimated then
                    tooltip:AddDoubleLine("Estimated", Money(d.estimated) .. (d.partial and "+" or ""), 0.8, 0.8, 0.8, 1, 1, 1)
                    tooltip:AddLine("    " .. (addon.isForever and "one made now, at today's prices" or StatsText(d.stats, d.finishing)),
                        0.6, 0.6, 0.6, true)
                end
                if not addon.isForever and d.worst then
                    tooltip:AddDoubleLine("Worst case", Money(d.worst), 0.8, 0.8, 0.8, 1, 1, 1)
                    tooltip:AddLine("    one made now, with no procs or finishing reagents", 0.6, 0.6, 0.6, true)
                end
                -- The break-even of one made now, when the tile is the held ones'
                if d.breakEven and d.breakEvenFrom ~= "estimated" and d.estimated then
                    tooltip:AddDoubleLine("Break-even, made now", Money(d.estimated / (1 - AH_CUT)) .. (d.partial and "+" or ""),
                        0.8, 0.8, 0.8, 1, 0.82, 0)
                end
                if tooltip:NumLines() <= 1 then tooltip:Hide() end
            end
        else
            r[5]:Set(nil)
            local sources = { paid = "bought", milled = "milled", crafted = "crafted",
                              gathered = "gathered (at the AH price)" }
            local how = {}
            for part in (d.paidSource or "paid"):gmatch("[^+]+") do
                table.insert(how, part == "paid" and d.paidHow or sources[part] or part)
            end
            -- Gathered ones at their AH price, like every cost (2026-10-11)
            r[1]:Set("Yours cost you", d.paid and Money(d.paid) or "-", d.paid and "text" or "dim",
                d.paid and ("average of what you " .. table.concat(how, " and ")) or "nothing bought yet")
            -- AH price is the tile's (declutter S22)
            ProfitNow(r[2], d.paid, "what yours cost")
            -- Not when tiers share the name: sales are saved by name, so the
            -- gold glass page said 9.68g (the silver ones') next to 98g
            local got = not d.sharedName and addon:GetOwnSalePrice(d.name)
            if got then
                r[3]:Set("Your sales got", Money(got), "text",
                    string.format("each, after the AH cut, last %d days", addon.OWN_SALES_DAYS))
            else
                r[3]:Set(nil)
            end
            r[4]:Set(nil)
        end
        page.concNote:SetText(d.concentration
            and string.format("This tier needs %d concentration per craft.", d.concentration) or "")

        local showTiers = #d.tiers > 1
        page.tiersLabel:ClearAllPoints()
        page.tiersLabel:SetPoint("BOTTOMLEFT", page.tierRows[TIER_ROWS - math.min(#d.tiers, TIER_ROWS) + 1], "TOPLEFT", 6, 4)
        page.tiersLabel:SetShown(showTiers)
        for i, row in ipairs(page.tierRows) do
            -- Rows fill from the bottom up so the list sits at the panel's foot
            local tier = showTiers and d.tiers[i - (TIER_ROWS - math.min(#d.tiers, TIER_ROWS))]
            if tier then
                row.itemID = tier.itemID
                local selected = tier.itemID == d.itemID
                UI.Style(row, selected and "highlight" or "panelRaised", selected and "borderGold" or nil)
                row.label:SetText(ItemText(d.name, tier.itemID))
                row.value:SetText(string.format("%s%s", tier.price and Money(tier.price) or "-",
                    tier.have > 0 and ("  ·  have " .. tier.have) or ""))
                row:Show()
            else
                row:Hide()
            end
        end

        -- Price chart. The band's prices are in the note and every hover
        -- (user, 2026-11-19: the band had no price on it)
        local usual = insight and insight.usual
        local points = {}
        for _, p in ipairs(d.history) do
            table.insert(points, { value = p.value, day = p.day, color = "line", tooltip = function(tooltip)
                local y, m, dd = p.day:match("(%d+)-(%d+)-(%d+)")
                tooltip:AddLine(date("%b %d", time({ year = tonumber(y), month = tonumber(m), day = tonumber(dd), hour = 12 })), 1, 1, 1)
                tooltip:AddDoubleLine("AH price", Money(p.value), 0.8, 0.8, 0.8, 1, 1, 1)
                if usual then
                    tooltip:AddDoubleLine("Usual", Money(usual), 0.8, 0.8, 0.8, 1, 1, 1)
                end
                if d.bandLow then
                    tooltip:AddDoubleLine("Usual range", Money(d.bandLow) .. " to " .. Money(d.bandHigh), 0.8, 0.8, 0.8, 1, 1, 1)
                end
            end })
        end
        local enough = #points >= 2
        page.chart:SetShown(enough)
        page.chartEmpty:SetShown(not enough)
        page.chartEmpty:SetText("Goldsmith saves the AH price once a day you log in. The chart starts after 2 days.")
        if enough then
            local band = d.bandLow and { low = d.bandLow, high = d.bandHigh, usual = usual }
            page.chart:SetData(points, { band = band })
            page.chartNote:SetText(band and ("usual range: " .. Money(d.bandLow) .. " to " .. Money(d.bandHigh)) or "")
            local function Short(day)
                local y, m, dd = day:match("(%d+)-(%d+)-(%d+)")
                return date("%b %d", time({ year = tonumber(y), month = tonumber(m), day = tonumber(dd), hour = 12 }))
            end
            page.chartStart:SetText(Short(points[1].day))
            page.chartEnd:SetText(Short(points[#points].day))
            local low, high = math.huge, 0
            for _, p in ipairs(points) do low, high = math.min(low, p.value), math.max(high, p.value) end
            page.chartRange:SetText(string.format("low %s  ·  high %s", Money(low), Money(high)))
        else
            page.chartNote:SetText("")
            page.chartStart:SetText("")
            page.chartEnd:SetText("")
            page.chartRange:SetText("")
        end

        -- Activity
        if d.earned and d.earned.units > 0 then
            page.earned:SetText(string.format("Sold %d for %s, %s profit%s", d.earned.units, Money(d.earned.sales),
                addon:Colorize(Signed(d.earned.profit), addon:MoneyColor(d.earned.profit)),
                d.sharedName and (" (" .. d.sharedName .. ")") or ""))
        else
            page.earned:SetText("Nothing sold yet.")
        end
        local rowCount = ActivityRowCount()
        for i = #page.activityRows + 1, rowCount do AddActivityRow(i) end
        for i, row in ipairs(page.activityRows) do
            local a = i <= rowCount and d.activity[i]
            if a then
                row.date:SetText(date("%b %d", a.time))
                local tier = a.tier and d.tierCount and (" " .. addon:TierIconText(a.tier, d.tierCount)) or ""
                row.detail:SetText(string.format("%s %d%s", a.kind, a.qty or 0, tier))
                row.detail:SetTextColor(addon:Color(ACTIVITY_COLORS[a.kind] or "text"))
                if a.kind == "Crafted" then
                    row.gold:SetText(Money(a.gold) .. (a.partial and "+" or "") .. " each")
                    row.gold:SetTextColor(addon:Color("muted"))
                else
                    row.gold:SetText(Signed(a.gold))
                    row.gold:SetTextColor(addon:Color(addon:MoneyColor(a.gold)))
                end
                row.date:Show(); row.detail:Show(); row.gold:Show()
            else
                row.date:Hide(); row.detail:Hide(); row.gold:Hide()
            end
        end
        if #d.activity == 0 then
            -- Short: it sits in the detail column, which cut the longer
            -- "No purchases, crafts or sales recorded." (2026-10-14)
            page.activityRows[1].detail:SetText("Nothing recorded yet.")
            page.activityRows[1].detail:SetTextColor(addon:Color("muted"))
            -- Or the row comes back with the last item's date and gold
            -- (user, 2026-11-16: "Nov 16 ... +5s 70c" on an item never touched)
            page.activityRows[1].date:SetText("")
            page.activityRows[1].gold:SetText("")
            page.activityRows[1].detail:Show()
        end
        page.more:SetText(#d.activity > rowCount
            and string.format("and %d older: see all in History  >", #d.activity - rowCount)
            or "See all in History  >")
        page.moreButton:SetShown(#d.activity > 0)
        -- Showing the activity again after Craft it into: the rows as filled
        local shown = {}
        for i, row in ipairs(page.activityRows) do shown[i] = row.detail:IsShown() end
        page.activityShown = function()
            for i, row in ipairs(page.activityRows) do
                if shown[i] then row.date:Show(); row.detail:Show(); row.gold:Show() end
            end
        end

        -- Craft it into
        page:FillInto(d.itemID and addon:GetRecipesUsingAll(d.itemID) or {})
        page:ShowMode()
    end

    return page
end

-- View

local view

local function Create(parent)
    local ui = GoldsmithDB.ui2
    view = { search = "" }

    local landing = CreateFrame("Frame", nil, parent)
    landing:SetAllPoints()
    view.landing = landing

    view.searchBox = UI.SearchBox(landing, 280, "Find an item, or shift-click one", function(text)
        view.search = text
        view.list:ScrollToTop()
        addon.RefreshWindow()
    end)
    view.searchBox:SetPoint("TOPLEFT", 0, 0)

    -- Shift-clicking an item (bags, AH, a link in chat) searches for it, the
    -- way it would put a link in chat: when the search box has the cursor,
    -- or when the Items tab is showing and chat isn't open. The game sends
    -- shift-clicked links through the chat's insert function; Goldsmith
    -- watches it (both the old and the newer name).
    local function IsChatOpen()
        local active = (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow())
            or (ChatFrameUtil and ChatFrameUtil.GetActiveWindow and ChatFrameUtil.GetActiveWindow())
        return active ~= nil
    end
    local function OnInsertLink(link)
        if type(link) ~= "string" or not link:find("|Hitem:") then return end
        if not (addon.window and addon.window:IsShown()) then return end
        local focused = view.searchBox:HasFocus()
        if not focused and (GoldsmithDB.ui2.tab ~= "items" or IsChatOpen()) then return end
        local name = C_Item.GetItemInfo(link) or link:match("%[(.-)%]")
        if not name then return end
        -- Crafted items' links carry a quality icon after the name
        name = strtrim((name:gsub("|A.-|a", "")))
        view.searchBox:SetText(name)
        view.searchBox:ClearFocus()
        view.search = name
        view.list:ScrollToTop()
        -- Its page, for any item, as SHIFT-G does: a search only finds
        -- items Goldsmith knows (user, 2026-10-27). < Items goes back to
        -- the search.
        local itemID = C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(link)
        if itemID then
            addon:OpenItem(name, itemID)
        else
            view.page.item = nil
            addon:ShowTab("items")
        end
    end
    if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", OnInsertLink) end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", OnInsertLink) end
    -- In stock and Cheap materials are two lists; ticking one unticks the
    -- other. In stock was "In my bags", though it lists every character,
    -- bank and the warband bank, and the Overview's Gold in stock opens it
    -- (user, 2026-11-13: "different terminology")
    view.inBags = UI.Checkbox(landing, "In stock", function(checked)
        ui.itemsInBags = checked or nil
        if checked then ui.itemsCheap = nil end
        view.list:ScrollToTop()
        addon.RefreshWindow()
    end)
    view.inBags:SetPoint("LEFT", view.searchBox, "RIGHT", 16, 0)
    UI.SetTooltip(view.inBags, function(tooltip)
        tooltip:AddLine("In stock", 1, 1, 1)
        tooltip:AddLine("Everything you hold on every character, in bags, " .. (addon.isForever and "banks" or "banks and the warband bank")
            .. ", with what it sells for now and how long you've had it. The Overview's Gold in stock is its total.", 0.6, 0.6, 0.6, true)
    end)
    view.cheap = UI.Checkbox(landing, "Cheap materials", function(checked)
        ui.itemsCheap = checked or nil
        if checked then ui.itemsInBags = nil end
        view.list:ScrollToTop()
        addon.RefreshWindow()
    end)
    view.cheap:SetPoint("LEFT", view.inBags, "RIGHT", 16, 0)
    UI.SetTooltip(view.cheap, function(tooltip)
        tooltip:AddLine("Cheap materials", 1, 1, 1)
        tooltip:AddLine(string.format("Materials %d%% or more below their usual price (Settings > Cheap materials). Right-click a row to queue the stock-up for Buy next.",
            addon:Setting("dealPercent")), 0.6, 0.6, 0.6, true)
    end)
    view.note = UI.Text(landing, "label", "dim", "RIGHT")
    view.note:SetPoint("TOPRIGHT", 0, -7)

    -- Two columns, each half the tab: they widen with the window
    local boardHeight = (addon.CONTENT_HEIGHT - TOP_HEIGHT - GAP - GAP) / 2
    view.boards = {}
    for i, def in ipairs(BOARDS) do
        local board = CreateBoard(landing, def)
        board:SetHeight(boardHeight)
        local col, rowIndex = (i - 1) % 2, math.floor((i - 1) / 2)
        local top = -(TOP_HEIGHT + GAP) - rowIndex * (boardHeight + GAP)
        if col == 0 then
            board:SetPoint("TOPLEFT", landing, "TOPLEFT", 0, top)
            board:SetPoint("TOPRIGHT", landing, "TOP", -GAP / 2, top)
        else
            board:SetPoint("TOPLEFT", landing, "TOP", GAP / 2, top)
            board:SetPoint("TOPRIGHT", landing, "TOPRIGHT", 0, top)
        end
        view.boards[i] = board
    end

    view.list = UI.List(landing, {
        -- Each view (search, stock, cheap) keeps its own
        columnsKey = function() return "items-" .. (view.listMode or "search") end,
        fill = function(row, item)
            if view.listMode == "stock" then FillStockRow(row, item)
            elseif view.listMode == "cheap" then FillCheapRow(row, item)
            else FillSearchRow(row, item) end
        end,
        tooltip = function(tooltip, item)
            if view.listMode == "stock" then
                StockTooltip(tooltip, item)
            elseif view.listMode == "cheap" then
                CheapTooltip(tooltip, item)
            else
                -- Name, what it does, and the click (always: it's all there is)
                tooltip:AddLine(ItemText(item.name, item.itemID), 1, 1, 1)
                addon:AddItemDescription(tooltip, item.itemID)
                addon:ClickHint(tooltip, "Click to open its page.", true)
                addon:ShiftClickHint(tooltip, "Shift-click to search the AH for it (or link it in chat)", true)
            end
        end,
        -- Shift-click searches the AH for it, as on the item's page
        onClick = function(item, button)
            if button == "RightButton" then
                if view.listMode == "cheap" then CheapMenu(item) end
                return
            end
            if IsShiftKeyDown() and addon:ShiftClickItem(item.itemID, item.name) then return end
            addon:OpenItem(item.name, item.itemID)
        end,
        onSort = function(key)
            SetSort(view.listMode, key)
            view.list:ScrollToTop()
            addon.RefreshWindow()
        end,
    })
    view.list:SetPoint("TOPLEFT", 0, -(TOP_HEIGHT + GAP))
    view.list:SetPoint("BOTTOMRIGHT", 0, 22)
    view.footer = UI.Text(landing, "small", "muted")
    -- Clear of the World of Warcraft look's carved corner, which sits over
    -- the screens and hid "1 match" (user, 2026-12-02)
    view.footer:SetPoint("BOTTOMLEFT", addon.theme and addon.theme.game and 40 or 2, 2)

    view.page = CreatePage(parent)
    return view
end

local function Refresh(v, state)
    local ui = GoldsmithDB.ui2
    if pending then
        if pending.page then
            v.page.item = pending.page
        else
            v.page.item = nil
            if pending.landing.inBags then ui.itemsInBags, ui.itemsCheap = true, nil end
            if pending.landing.cheap then
                ui.itemsCheap, ui.itemsInBags = true, nil
                v.search = ""
                v.searchBox:SetText("")
            end
            v.list:ScrollToTop()
        end
        pending = nil
    end

    local onPage = v.page.item ~= nil
    v.page:SetShown(onPage)
    v.landing:SetShown(not onPage)
    -- Runs as work over frames (Window.lua): the part being worked out
    -- shows "Loading" if it takes more than a frame; the search box and
    -- ticks above stay usable
    local loading = state.loading
    if onPage then
        loading:Begin(v.page)
        v.page:Fill()
        loading:Done(v.page)
        return
    end

    local inBags = ui.itemsInBags == true
    local cheap = ui.itemsCheap == true and not inBags
    v.inBags:SetChecked(inBags)
    v.cheap:SetChecked(cheap)
    local search = v.search or ""
    local showList = inBags or cheap or search ~= ""
    -- For the click legend: leaderboards or a list
    v.showingList = showList
    for _, board in ipairs(v.boards) do board:SetShown(not showList) end
    v.list:SetShown(showList)
    v.footer:SetShown(showList)

    if not showList then
        for _, board in ipairs(v.boards) do loading:Begin(board) end
        local boards = addon:GetItemBoards(state.profession, state.range)
        local rangeLabel = addon:GetDateRange(state.range).label:lower()
        for _, board in ipairs(v.boards) do
            local key = board.def.key
            local subtitle = rangeLabel
            if key == "held" then
                subtitle = WhoCounts()
                if (boards.heldSell or 0) > 0 then
                    subtitle = subtitle .. " · " .. addon:Colorize(boards.heldSell .. " to sell now", "profit")
                end
            end
            local items = boards[key]
            if key == "recent" then
                subtitle = ""
                items = {}
                for _, e in ipairs(GoldsmithDB.ui2.recentItems or {}) do
                    table.insert(items, { name = e.name, itemID = e.itemID,
                        price = e.itemID and addon:GetMarketPrice(e.itemID) or nil,
                        have = e.itemID and (addon:GetStock(e.itemID)) or 0 })
                end
            end
            board:Set(items, subtitle)
            loading:Done(board)
        end
        -- What clicks do is in the window's click legend (Legend below)
        v.note:SetText("")
        return
    end
    loading:Begin(v.list)

    if cheap then
        local items = {}
        local needle = search:lower()
        for _, item in ipairs(GetCheapMaterials(state.profession)) do
            if needle == "" or item.name:lower():find(needle, 1, true) then table.insert(items, item) end
        end
        v.listMode = "cheap"
        AddSales(items)
        SortItems(items, "cheap")
        local sort = GetSort("cheap")
        v.list:SetSort(sort.key, sort.descending)
        v.list:SetEmptyText(search ~= "" and "No cheap material matches."
            or string.format("No materials are %d%% or more below their usual price right now.", addon:Setting("dealPercent")))
        v.list:SetColumnsAndItems(addon:AvailableColumns(CHEAP_COLUMNS), items)
        v.footer:SetText(string.format("%s %d%%+ below usual. Usual = median price over the last 7 days.",
            Plural(#items, "material"), addon:Setting("dealPercent")))
        v.note:SetText(state.profession ~= "All" and ("Only " .. state.profession) or "")
    elseif inBags then
        local stock = addon:GetStockValue(state.profession)
        local items, value = {}, 0
        local needle = search:lower()
        local everything = addon:AllExpansionsShown()
        for _, item in ipairs(stock.items) do
            if (needle == "" or item.name:lower():find(needle, 1, true))
                and (everything or addon:IsItemShown(item.itemID, item.name)) then
                table.insert(items, item)
                value = value + item.value
            end
        end
        v.listMode = "stock"
        AddSales(items)
        SortItems(items, "stock")
        local sort = GetSort("stock")
        v.list:SetSort(sort.key, sort.descending)
        v.list:SetEmptyText(search ~= "" and "Nothing you hold matches."
            or next(GoldsmithDB.recipes) == nil and "Nothing tracked yet. Open each of your professions once so Goldsmith knows your materials."
            or "Nothing in stock yet.")
        v.list:SetColumnsAndItems(addon:AvailableColumns(STOCK_COLUMNS), items)
        v.footer:SetText(string.format("%s in %s, %s%s", Money(value), Plural(#items, "item"),
            WhoCounts(), addon:AndWarband()))
        v.note:SetText("")
    else
        local results = addon:SearchItems(search, state.profession, SEARCH_LIMIT)
        v.listMode = "search"
        AddSales(results)
        SortItems(results, "search")
        local sort = GetSort("search")
        v.list:SetSort(sort and sort.key, sort and sort.descending)
        v.list:SetEmptyText((addon.isForever and "No items match. Goldsmith knows your recipes, their materials, what you've bought or sold, and what your last AH scan saw. Shift-click any item to open its page." or "No items match. Goldsmith knows your recipes, their materials and what you've bought or sold. Shift-click any item to open its page."))
        v.list:SetColumnsAndItems(addon:AvailableColumns(SEARCH_COLUMNS), results)
        v.footer:SetText(#results >= SEARCH_LIMIT and string.format("First %d matches. Type more to narrow it down.", SEARCH_LIMIT)
            or (#results == 1 and "1 match" or (#results .. " matches")))
        v.note:SetText(state.profession ~= "All" and ("Only " .. state.profession) or "")
    end
    loading:Done(v.list)
end

-- Clicking the Items tab again: back to the leaderboards, from an item's
-- page, a search or In stock
local function Reset(v)
    v.page.item = nil
    v.search = ""
    v.searchBox:SetText("")
    v.searchBox:ClearFocus()
    GoldsmithDB.ui2.itemsInBags = nil
    GoldsmithDB.ui2.itemsCheap = nil
    v.list:ScrollToTop()
end

-- What narrows the list right now, for the window's Filtered marker
local function Filters(v)
    local ui, list = GoldsmithDB.ui2, {}
    if ui.itemsInBags then
        table.insert(list, { label = "In stock", clear = function() ui.itemsInBags = nil end })
    elseif ui.itemsCheap then
        table.insert(list, { label = "Cheap materials", clear = function() ui.itemsCheap = nil end })
    end
    return list
end

-- What clicks do on the screen showing, for the window's click legend
local function Legend(v)
    if v.page.item then
        local legend = {
            { "shift", "the title: search the AH" },
            { "shift", "an item in your bags: look it up here" },
        }
        if v.page.into and v.page.into:IsShown() then table.insert(legend, 1, { "click", "a craft: plan it" }) end
        -- Forever items have no qualities
        if not addon.isForever then table.insert(legend, 1, { "click", "a quality: its prices" }) end
        return legend
    elseif v.showingList then
        local legend = {
            { "click", "an item: its page" },
            { "shift", ": search the AH" },
            { "click", "a column: sort" },
        }
        if v.listMode == "cheap" then table.insert(legend, 2, { "right", "a material: stock up" }) end
        return legend
    end
    return {
        { "click", "an item: its page" },
        { "right", "one held 7+ days: you keep it" },
        { "shift", "an item in your bags: look it up here" },
    }
end

addon:RegisterView("items", { create = Create, refresh = Refresh, reset = Reset, filters = Filters,
    legend = Legend, ownLoading = true })

_G.Goldsmith = addon
