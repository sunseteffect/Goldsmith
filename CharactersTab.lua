local addon = _G.Goldsmith or {}
local UI = addon.UI

-- Characters tab
--
-- A card per character: professions and skill, concentration, when you
-- were last on it, and its to-do list: what "Do this next" suggests, split by who should do
-- it (GetCharacterTodo). Excluded characters go to the bottom. Click a
-- to-do line to plan that craft; right-click a card to exclude a character
-- (as Settings > Characters) or remove one you no longer have. No Exclude
-- box on each card: ten boxes you'd use once (user, 2026-12-26).
-- The header's profession filter applies to the to-do lists.

local WIDTH = 860
local GAP = 12
local COLUMNS = 3
local ROWS = 2
local TOP = 30
local CARD_WIDTH = (WIDTH - (COLUMNS - 1) * GAP) / COLUMNS
-- 3 more to-do lines than before (user, 2026-11-03: the rest were only in
-- the hover); two rows still fit above the legend: 30 + 2 x 276 + 12 = 594
-- of the 598 the content area has (8 lines end at 264, 12 to spare)
local CARD_HEIGHT = 276
-- 4: Forever has Cooking and First Aid besides two main professions; with
-- 3 lines the 4th by name never showed (zielarz, CurseForge, 2026-12-02:
-- "learned leatherworking ... not appearing"; Mordraxia's Tailoring too).
-- Tighter spacing so they fit above the divider: 55 + 3 x 13 + 12 = 106.
local PROFESSION_LINES = 4
local PROFESSION_LINE_HEIGHT = 13
local TODO_LINES = 8
local LINE_HEIGHT = 16
local STALE_DAYS = 14

local Signed = function(c) return addon:FormatSignedMoney(c) end

-- The tier goes before the name, so a long name cut short never hides it
local function ItemText(itemID, name, tier, tierCount)
    local icon = tier and tierCount and (addon:TierIconText(tier, tierCount) .. " ") or ""
    return icon .. (name or (itemID and addon:KnownItemName(itemID)) or "?")
end

-- "queued" when it's already in that character's queue: the to-do stays
-- until it's crafted, but says it's taken care of (user, 2026-10-16)
local function TodoText(item, charKey)
    local queued = charKey and item.recipe.recipeID
        and addon:FindQueueEntry(charKey, item.recipe.recipeID, item.row.tier, item.concentration ~= nil, nil,
            item.leftoverOf and item.row.description or nil)
    -- The second mix of a split, marked so it doesn't read as a repeat
    local leftover = item.leftoverOf and addon:Colorize("  other mix, conc left", "warning") or ""
    return string.format("%dx %s%s%s", item.crafts,
        ItemText(item.itemID, item.recipe.outputName, item.row.tier, item.tierCount), leftover,
        queued and addon:Colorize("  queued", "muted") or "")
end

-- The concentration icon in place of the word (Core.lua)
local function ConcIcon() return addon:ConcentrationIconText() end

-- Profit, with the concentration icon in front for concentration crafts
-- and "cd" for cooldowns (on the right, so a long item name cut short
-- never hides it)
local function TodoProfitText(item)
    local profit = addon:Colorize(Signed(item.profit), "profit")
    if item.concentration then return (ConcIcon() or addon:Colorize("conc ", "conc")) .. profit end
    if item.cooldown then return addon:Colorize("cd ", "gold") .. profit end
    return profit
end

-- How many of a to-do's item you hold: bags, banks, mail, AH listings
local function HeldCount(item)
    local itemID = item.itemID or item.recipe.outputItemID
    if not itemID then return 0 end
    local stored, listed = addon:GetHeldParts(itemID, item.row and item.row.tier or nil)
    local mail = 0
    for key in pairs(GoldsmithDB.inMail or {}) do mail = mail + addon:InMailCountFor(key, itemID) end
    return (stored or 0) + (listed or 0) + mail
end

-- "1 cooldown ready", "2 cooldowns, next in 5h"; nil without any
local function CooldownSummary(cooldowns)
    if not cooldowns or #cooldowns == 0 then return nil end
    local ready = 0
    for _, cd in ipairs(cooldowns) do
        if cd.ready then ready = ready + 1 end
    end
    if ready > 0 then
        return addon:Colorize(string.format("%d cooldown%s ready", ready, ready == 1 and "" or "s"), "gold")
    end
    return string.format("%d cooldown%s, next %s", #cooldowns, #cooldowns == 1 and "" or "s",
        addon:CooldownStatusText(cooldowns[1]))
end

local function DaysAgo(t)
    return t and math.floor((time() - t) / 86400)
end

-- "Online now", "Seen today", "Seen 3 days ago"; stale when it's been long
-- enough that recipes and stats may be out of date
local function SeenText(key, c)
    if key == addon.charKey then return "Online now", "profit" end
    local days = DaysAgo(c.lastSeen)
    if not days then return "Not seen since Goldsmith was installed", "warning" end
    if days >= STALE_DAYS then
        return string.format("Seen %d days ago, log in to refresh", days), "warning"
    end
    if days == 0 then return "Seen today", "muted" end
    return string.format("Seen %d day%s ago", days, days == 1 and "" or "s"), "muted"
end

local function Concentration(key, profession)
    if key == addon.charKey then
        local current, max, minutesToFull = addon:GetConcentration(profession)
        if current then return current, max, minutesToFull end
    end
    local current, max, minutesToFull = addon:GetCharacterConcentration(key, profession)
    return current, max, minutesToFull
end

local SECONDARY = { Cooking = true, Fishing = true, ["First Aid"] = true, Archaeology = true }

local function ClassColor(class)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color then return color.r, color.g, color.b end
    return addon:Color("text")
end

StaticPopupDialogs["GOLDSMITH_REMOVE_CHARACTER"] = {
    text = "Remove %s from Goldsmith?\n\nIts recipes, stats, concentration, stock and gold are forgotten. Its sales and purchases stay in History. If you log in on it again it comes back excluded.",
    button1 = REMOVE or "Remove",
    button2 = CANCEL or "Cancel",
    OnAccept = function(_, key) addon:RemoveCharacter(key) end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local function ShowCardMenu(card)
    local key, c = card.key, card.data
    if not (key and MenuUtil and MenuUtil.CreateContextMenu) then return end
    MenuUtil.CreateContextMenu(card, function(_, root)
        root:CreateTitle(c.name or key)
        root:CreateCheckbox("Exclude this character",
            function() return addon:IsCharacterExcluded(key) end,
            function() addon:SetCharacterIncluded(key, addon:IsCharacterExcluded(key)) end)
        if key ~= addon.charKey then
            root:CreateButton("Remove from Goldsmith...", function()
                StaticPopup_Show("GOLDSMITH_REMOVE_CHARACTER", c.name or key, nil, key)
            end)
        end
    end)
end

-- Card

local function CreateTodoLine(card, i)
    local line = CreateFrame("Button", nil, card)
    line:SetHeight(LINE_HEIGHT)
    line:SetPoint("TOPLEFT", 10, -(136 + (i - 1) * LINE_HEIGHT))
    line:SetPoint("RIGHT", card, "RIGHT", -10, 0)
    line:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local hover = line:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(addon:Color("hover"))
    line.profit = UI.Text(line, "small", "profit", "RIGHT")
    line.profit:SetPoint("RIGHT", -2, 0)
    line.text = UI.Text(line, "small", "text")
    line.text:SetPoint("LEFT", 2, 0)
    line.text:SetPoint("RIGHT", line.profit, "LEFT", -6, 0)
    line:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            -- A to-do's own menu: Not this (hide it for a day, as on the
            -- Overview), or Ignore for good, as on Crafts, without looking it
            -- up there (user, 2026-10-16). Exclude is on the card's own
            -- right-click menu
            local item = self.item
            if not (item and MenuUtil and MenuUtil.CreateContextMenu) then
                ShowCardMenu(card)
                return
            end
            MenuUtil.CreateContextMenu(self, function(_, root)
                root:CreateTitle(item.recipe.outputName)
                -- Queue it without opening the plan (user, 2026-10-19). A
                -- split's other mix shares the first line's queue entry
                -- (one per item and quality), so it waits its turn.
                -- A split's other mix is its own entry with that mix set,
                -- after the main one (Queue.lua)
                local concentrate = item.concentration ~= nil
                local mix = item.leftoverOf and item.row.description or nil
                local queued = addon:FindQueueEntry(card.key, item.recipe.recipeID, item.row.tier, concentrate, nil, mix)
                root:CreateButton(string.format(queued and "In the queue: set to %d craft%s%s" or "Add %d craft%s to the queue%s",
                    item.crafts, item.crafts == 1 and "" or "s", mix and (" (" .. addon:ShortMix(mix) .. ")") or ""), function()
                    addon:QueueSuggestion(card.key, item.recipe, item.row.tier, concentrate, item.crafts, nil, mix,
                        concentrate and not mix and item.row.description or nil)
                end)
                root:CreateDivider()
                root:CreateButton("Not this: hide it for a day", function()
                    addon:SetSnoozed(item.recipe.outputItemID, item.recipe.outputName, true)
                end)
                root:CreateButton("Ignore this item", function()
                    addon:SetIgnored(item.recipe.outputItemID, item.recipe.outputName, true)
                end)
            end)
        elseif self.item then
            local item = self.item
            -- A split opens the first mix's plan for its own crafts; the
            -- plan notes the leftover one. All of them made it say "you
            -- asked for 5" (user, 2026-10-19)
            local first = item.leftoverOf or item
            -- With the row's mix, not a saved pick needing more
            -- concentration than you have (user, 2026-11-02: the row said
            -- 186, the plan opened on 233 with 202)
            addon:OpenCraftPlan(first.recipe, first.row, card.key, nil, nil, first.crafts, first.row.description)
        end
    end)
    UI.SetTooltip(line, function(tooltip)
        local item = line.item
        if not item then return end
        tooltip:AddLine(ItemText(item.itemID, item.recipe.outputName, item.row.tier, item.tierCount), 1, 1, 1)
        addon:AddItemDescription(tooltip, item.itemID or item.recipe.outputItemID)
        -- A gap between the item and Goldsmith's lines (user, 2026-12-26)
        tooltip:AddLine(" ")
        -- Its mix, and for a split (Insights.lua GetCharacterTodo) how the
        -- two lines go together
        if item.concentration and item.row.description then
            tooltip:AddDoubleLine("Mix", item.row.description, 0.8, 0.8, 0.8, 1, 1, 1)
        end
        if item.leftoverOf then
            tooltip:AddLine(string.format("A different mix for the concentration left after the %d craft%s above, too little for another of those.",
                item.leftoverOf.crafts, item.leftoverOf.crafts == 1 and "" or "s"), 0.91, 0.76, 0.35, true)
            addon:Explain(tooltip, "Right-click to queue it with this mix: it goes after the line above, which Craft next makes first.")
        elseif item.leftovers and #item.leftovers > 0 then
            local l = item.leftovers[1]
            tooltip:AddLine(string.format("Then %dx with %s from the concentration left (the line below).",
                l.crafts, l.row.description or "another mix"), 0.91, 0.76, 0.35, true)
        end
        tooltip:AddDoubleLine("Crafts", tostring(item.crafts), 0.8, 0.8, 0.8, 1, 1, 1)
        local made = item.made or item.quantity
        -- Only when it differs from the crafts: Forever has no multicraft,
        -- so "Crafts 1, Makes about 1" (user, 2026-12-26)
        if math.abs(made - item.crafts) >= 0.05 then
            tooltip:AddDoubleLine("Makes about", string.format(made % 1 == 0 and "%d" or "%.1f", made),
                0.8, 0.8, 0.8, 1, 1, 1)
            addon:Explain(tooltip, addon.isForever and "The crafts times what each makes."
                or "The crafts times what each makes, with multicraft's extra items on average.")
        end
        -- What you hold already, only when some (user, 2026-12-26). Mostly
        -- on cooldown and concentration crafts: the rest drop off the list
        -- once made.
        local have = HeldCount(item)
        if have > 0 then
            tooltip:AddDoubleLine("You have", tostring(have), 0.8, 0.8, 0.8, 1, 1, 1)
            addon:Explain(tooltip, "On all your characters" .. addon:AndWarband() .. ", in the mail and listed on the AH.")
        end
        tooltip:AddDoubleLine("Profit at today's prices", Signed(item.profit), 0.8, 0.8, 0.8, 0.37, 0.81, 0.48)
        addon:Explain(tooltip, "For all of them: the AH price after the 5% cut, minus what the materials sell for today. The queue counts what yours cost you.")
        local perPoint = item.concentration and item.row.concentrationValue
        if item.concentration then
            tooltip:AddDoubleLine("Concentration", tostring(math.floor(item.concentration + 0.5)),
                0.8, 0.8, 0.8, 0.91, 0.76, 0.35)
            addon:Explain(tooltip, "What these crafts need of this character's concentration, each at its full cost. Ingenuity may give some back.")
        end
        if perPoint then
            -- Extra profit concentrating earns, per point spent; colored by
            -- how good a use of concentration that is
            local r, g, b = addon:Color(addon:ConcentrationValueColor(perPoint))
            tooltip:AddDoubleLine("Gold per concentration", addon:FormatMoney(perPoint),
                0.8, 0.8, 0.8, r, g, b)
            addon:Explain(tooltip, "The extra gold concentration earns over making the same thing without it, per point.")
        end
        -- Without TSM: how well it sells (Goldsmith Data)
        local level = not addon:HasTSM() and addon:GetSellLevel(item.itemID)
        if level then
            local r, g, b = addon:Color(addon:SellLevelColor(level))
            tooltip:AddDoubleLine("Sells", addon:SellLevelText(level) .. " (Goldsmith Data)", 0.8, 0.8, 0.8, r, g, b)
            addon:Explain(tooltip, "How often it sold across the region's AH this past week, and how much is listed near the lowest price.")
        end
        local demand, source = addon:GetDemand(item.itemID, item.recipe.outputName)
        if demand and source == "your sales" then
            local shared = addon:SharedNameNote(item.recipe.outputName)
            tooltip:AddDoubleLine("You sell", addon:FormatDemand(demand) .. " a day"
                .. (shared and (" (" .. shared .. ")") or ""), 0.8, 0.8, 0.8, 1, 1, 1)
            addon:Explain(tooltip, "How many you've sold a day lately. The whole market sells more.")
        elseif demand then
            local r, g, b = addon:Color(addon:DemandColor(demand, item.itemID))
            tooltip:AddDoubleLine("Sold per day", string.format("%s (%s)", addon:FormatDemand(demand), source),
                0.8, 0.8, 0.8, r, g, b)
            addon:Explain(tooltip, source == "your sales"
                and "How many you've sold a day lately. The whole market sells more."
                or "TSM: average sold per day in your region by TSM users, shared by every seller.")
        end
        local saleRate = item.row.saleRate or addon:GetSaleRate(item.itemID)
        if saleRate then
            local r, g, b = addon:Color(addon:SaleRateColor(saleRate))
            tooltip:AddDoubleLine("Sale rate", addon:FormatSaleRate(saleRate) .. " of listings sell",
                0.8, 0.8, 0.8, r, g, b)
            addon:Explain(tooltip, "TSM: the share of TSM players' auctions that sell. A low rate means listings often sit.")
        end
        if item.cooldown then
            -- The row's yellow cd in front, so the two match up (user,
            -- 2026-12-26: here, not on the profit line)
            tooltip:AddLine(addon:Colorize("cd ", "gold") .. (item.cooldown.maxCharges
                and string.format("A cooldown craft with %d of %d charges ready. Charges not used are wasted once it's full.",
                    item.cooldown.charges, item.cooldown.maxCharges)
                or "A cooldown craft, ready now. Every day it waits is a craft lost."), 0.6, 0.6, 0.6, true)
        elseif item.concentration then
            addon:Explain(tooltip, "The best use of this character's concentration right now.", 0.6, 0.6, 0.6, true)
            if perPoint and addon:ConcentrationValueColor(perPoint) == "warning" then
                local r, g, b = addon:Color("warning")
                tooltip:AddLine("A low rate: suggested only because concentration is full or nearly full, so it would go to waste otherwise.",
                    r, g, b, true)
            end
        else
            addon:Explain(tooltip, "How many: " .. (item.why or "?") .. ".", 0.6, 0.6, 0.6, true)
            addon:Explain(tooltip, "Once you've made them it drops off, and comes back when they've all sold.",
                0.6, 0.6, 0.6, true)
        end
        addon:ClickHint(tooltip, "Click to plan it: materials and shopping list.")
        addon:RightClickHint(tooltip, "Right-click: add it to the queue, hide it for a day, or ignore it")
    end)
    return line
end

local function CreateCard(parent)
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    card:SetSize(CARD_WIDTH, CARD_HEIGHT)
    card:EnableMouse(true)

    card.name = UI.Text(card, "heading")
    card.name:SetPoint("TOPLEFT", 12, -12)
    card.name:SetPoint("RIGHT", card, "RIGHT", -12, 0)

    card.seen = UI.Text(card, "small", "muted")
    card.seen:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -5)
    card.seen:SetPoint("RIGHT", card, "RIGHT", -12, 0)

    card.professions = {}
    for i = 1, PROFESSION_LINES do
        local name = UI.Text(card, "small", "text")
        name:SetPoint("TOPLEFT", 12, -(55 + (i - 1) * PROFESSION_LINE_HEIGHT))
        local conc = UI.Text(card, "small", "conc", "RIGHT")
        conc:SetPoint("TOPRIGHT", -12, -(55 + (i - 1) * PROFESSION_LINE_HEIGHT))
        name:SetPoint("RIGHT", conc, "LEFT", -6, 0)
        card.professions[i] = { name = name, conc = conc }
    end

    local divider = UI.Line(card, "border")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", 12, -110)
    divider:SetPoint("TOPRIGHT", -12, -110)

    card.todoTitle = UI.Text(card, "label", "muted")
    card.todoTitle:SetPoint("TOPLEFT", 12, -119)
    card.todoTitle:SetText("TO DO")
    card.total = UI.Text(card, "small", "profit", "RIGHT")
    card.total:SetPoint("TOPRIGHT", -12, -118)

    card.lines = {}
    for i = 1, TODO_LINES do card.lines[i] = CreateTodoLine(card, i) end
    card.message = UI.Text(card, "small", "muted")
    card.message:SetPoint("TOPLEFT", 12, -138)
    card.message:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    card.message:SetWordWrap(true)
    card.message:SetJustifyV("TOP")

    card:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then ShowCardMenu(self) end
    end)
    UI.SetTooltip(card, function(tooltip)
        if not card.key then return end
        local c = card.data
        tooltip:AddLine(c.name or card.key, ClassColor(c.class))
        tooltip:AddLine(c.realm or "", 0.6, 0.6, 0.6)
        local todo = card.todo
        if todo and #todo.items > 0 then
            tooltip:AddLine(" ")
            tooltip:AddDoubleLine("To do", Signed(todo.total), 1, 1, 1, 0.37, 0.81, 0.48)
            for _, item in ipairs(todo.items) do
                tooltip:AddDoubleLine(TodoText(item, card.key), TodoProfitText(item), 0.9, 0.9, 0.9, 0.37, 0.81, 0.48)
            end
            -- Short of gold (Insights.lua FitToGold)
            addon:AddGoldWaiting(tooltip, card.key)
        end
        if card.cooldowns and #card.cooldowns > 0 then
            tooltip:AddLine(" ")
            tooltip:AddLine(addon:CooldownsLabel(), 1, 1, 1)
            for _, cd in ipairs(card.cooldowns) do
                local r, g, b = addon:Color(cd.ready and "gold" or "muted")
                tooltip:AddDoubleLine(addon:ProfessionIconText(cd.profession or "") .. addon:CooldownName(cd),
                    addon:CooldownStatusText(cd), 0.9, 0.9, 0.9, r, g, b)
            end
        end
        tooltip:AddLine(" ")
        if card.key ~= addon.charKey then
            addon:RightClickHint(tooltip, "Right-click to leave it out or remove it")
        end
        addon:ClickHint(tooltip, "Click a to-do line to plan that craft.")
    end)
    return card
end

local function FillCard(card, entry, todo, cooldowns)
    local key, c = entry.key, entry.data
    local included = addon:IsCharacterIncluded(key)
    card.key, card.data, card.todo, card.cooldowns = key, c, included and todo or nil, cooldowns

    UI.Style(card, key == addon.charKey and "highlight" or "panel",
        key == addon.charKey and "borderGold" or "border")
    card:SetAlpha(included and 1 or 0.6)
    card.name:SetText(c.name or key)
    card.name:SetTextColor(ClassColor(c.class))
    local seen, seenColor = SeenText(key, c)
    local cooldownText = CooldownSummary(cooldowns)
    card.seen:SetText(cooldownText and (seen .. "  ·  " .. cooldownText) or seen)
    card.seen:SetTextColor(addon:Color(seenColor))

    -- Cooking, Fishing, First Aid or Archaeology never trained (skill 1)
    -- left out: noise on alts (user, 2026-12-26). A main profession at 1
    -- stays: on a new character it was just learned.
    local names = {}
    for name, p in pairs(c.professions) do
        if not (SECONDARY[name] and (p.skill or 0) <= 1) then table.insert(names, name) end
    end
    table.sort(names)
    for i, line in ipairs(card.professions) do
        local name = names[i]
        if name then
            local p = c.professions[name]
            line.name:SetText(string.format("%s%s  %s", addon:ProfessionIconText(name), name,
                p.skill and string.format("%d/%d", p.skill, p.maxSkill or 0) or ""))
            local current, max, minutesToFull = Concentration(key, name)
            if current and max and max > 0 then
                line.conc:SetText(string.format("%s%d/%d%s", ConcIcon() or "Conc ", current, max,
                    minutesToFull and "" or " full"))
            else
                line.conc:SetText("")
            end
        else
            line.name:SetText(i == 1 and "No crafting professions" or "")
            line.name:SetTextColor(addon:Color(i == 1 and "muted" or "text"))
            line.conc:SetText("")
        end
        if name then line.name:SetTextColor(addon:Color("text")) end
    end

    local items = card.todo and card.todo.items or {}
    card.total:SetText(#items > 0 and Signed(card.todo.total) or "")
    local shown = #items > TODO_LINES and TODO_LINES - 1 or #items
    for i, line in ipairs(card.lines) do
        local item = i <= shown and items[i]
        line.item = item or nil
        if item then
            line.text:SetText(TodoText(item, card.key))
            line.text:SetTextColor(addon:Color("text"))
            line.profit:SetText(TodoProfitText(item))
            line:Show()
        elseif i == shown + 1 and #items > shown then
            line.text:SetText(string.format("and %d more (hover the card)", #items - shown))
            line.text:SetTextColor(addon:Color("muted"))
            line.profit:SetText("")
            line:Show()
        else
            line:Hide()
        end
    end

    local message
    if not included then
        message = addon:ForeverText("Excluded: not counted in stock, concentration, total gold, Crafts or Do this next.")
    elseif #items == 0 then
        message = #names > 0 and "Nothing worth crafting right now."
            or "Nothing to craft. Log in on it and open its professions if it has any."
    end
    card.message:SetText(message or "")
    card.message:SetShown(message ~= nil)
    card:Show()
end

-- View

local function Create(parent)
    local view = { offset = 0 }

    local title = UI.Text(parent, "heading")
    title:SetPoint("TOPLEFT", 0, -4)
    title:SetText("To do by character")
    view.note = UI.Text(parent, "label", "dim")
    view.note:SetPoint("LEFT", title, "RIGHT", 10, -1)
    view.note:SetText("most profit first")
    -- To-dos hidden with Not this (right-click one), to bring back
    -- How the suggestions turned out, as on the Overview (user, 2026-10-11)
    view.followed = addon:FollowedLabel(parent)
    view.followed:SetPoint("LEFT", view.note, "RIGHT", 10, 0)
    view.hidden = addon:HiddenSuggestionsButton(parent)
    view.hidden:SetPoint("LEFT", view.followed, "RIGHT", 4, 1)
    view.page = UI.Text(parent, "label", "dim", "RIGHT")
    view.page:SetPoint("TOPRIGHT", 0, -6)

    view.cards = {}
    for i = 1, COLUMNS * ROWS do
        local card = CreateCard(parent)
        local col, row = (i - 1) % COLUMNS, math.floor((i - 1) / COLUMNS)
        card:SetPoint("TOPLEFT", col * (CARD_WIDTH + GAP), -(TOP + row * (CARD_HEIGHT + GAP)))
        view.cards[i] = card
    end

    -- More characters than fit: the mouse wheel moves a row of cards at a time
    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel", function(_, delta)
        view.offset = view.offset - delta * COLUMNS
        addon.RefreshWindow()
    end)
    return view
end

local function Refresh(view, state)
    local todo = addon:GetCharacterTodo(state.profession)
    -- Note what's suggested, so a craft of it soon after counts as followed
    -- (Overview's "followed")
    local items = {}
    for _, t in pairs(todo) do
        for _, item in ipairs(t.items or {}) do
            if item.recipe and item.recipe.outputName then
                table.insert(items, { name = item.recipe.outputName, qty = item.quantity })
            end
        end
    end
    addon:MarkSuggested(items)
    view.followed:Update()
    view.hidden:Update()
    -- After the label when it shows, else after the note
    view.hidden:ClearAllPoints()
    if view.followed:IsShown() then
        view.hidden:SetPoint("LEFT", view.followed, "RIGHT", 12, 1)
    else
        view.hidden:SetPoint("LEFT", view.note, "RIGHT", 14, 1)
    end
    local cooldowns = {}
    for _, cd in ipairs(addon:GetCooldowns(state.profession, true)) do
        cooldowns[cd.charKey] = cooldowns[cd.charKey] or {}
        table.insert(cooldowns[cd.charKey], cd)
    end
    -- You first, then the others by name, excluded characters at the bottom
    -- The other faction's characters aren't shown while only yours is
    local list = {}
    for _, entry in ipairs(addon:GetCharacters()) do
        if addon:FactionShown(entry.key) then table.insert(list, entry) end
    end
    table.sort(list, function(a, b)
        local ia, ib = addon:IsCharacterIncluded(a.key), addon:IsCharacterIncluded(b.key)
        if ia ~= ib then return ia end
        if (a.key == addon.charKey) ~= (b.key == addon.charKey) then return a.key == addon.charKey end
        return a.key < b.key
    end)
    local maxOffset = math.max(math.ceil((#list - COLUMNS * ROWS) / COLUMNS) * COLUMNS, 0)
    view.offset = math.min(math.max(view.offset, 0), maxOffset)
    for i, card in ipairs(view.cards) do
        local entry = list[view.offset + i]
        if entry then
            FillCard(card, entry, todo[entry.key], cooldowns[entry.key])
        else
            card.key = nil
            card:Hide()
        end
    end
    view.page:SetText(#list > COLUMNS * ROWS
        and string.format("%d-%d of %d, scroll for more", view.offset + 1,
            math.min(view.offset + COLUMNS * ROWS, #list), #list) or "")
end

-- Clicking the Characters tab again: back to the first cards
local function Reset(view) view.offset = 0 end

-- What clicks do, for the window's click legend
local function Legend()
    return {
        { "click", "a to-do: its plan" },
        { "right", "a to-do: queue, hide or ignore" },
        { "right", "a card: exclude or remove" },
    }
end

addon:RegisterView("characters", { create = Create, refresh = Refresh, reset = Reset, legend = Legend })

_G.Goldsmith = addon
