local addon = _G.Goldsmith or {}
local UI = addon.UI
-- What's new
--
-- A short box over the window the first time it opens after an update
-- with news, then never again until the next. Why (user, 2026-10-20): Buy
-- next made them go from almost never using the queue to always using
-- it, and nobody would know it's there. The full changelog stays on
-- CurseForge; this is the few things worth trying.
--
-- NEWS[1] is the latest. A release shows it only if its key changes, so a
-- fix-only release keeps the same key and shows nothing. Seen keys go in
-- GoldsmithDB.newsSeen. New players get the tour instead (Tour.lua) and
-- this is marked seen. /gsm news shows it again. An item with forever =
-- true shows only in WoW Forever.
local NEWS = {
    {
        key = "2.12.0",
        title = "What's new in Goldsmith 2.12",
        items = {
            { "Buy under value", "After a scan, the AH panel lists what costs less than it's worth: to sell to a vendor or disenchant.", forever = true },
            { "Disenchanting", "A panel with the gear worth disenchanting and what it usually makes; one click for the next. It opens when you place an Arcane Salvager, from Do this next, or with /gsm de.", forever = true },
            { "Neutral AH", "Flips to sell at your own AH, and cheaper materials for your plans. Both start off: Settings > Buy under value and Settings > Buy next.", forever = true },
            { "Where to learn it", "Crafts > Not learned yet: right-click a recipe to pin its trainer or vendor on your map. If you use the What's Training? addon, it knows places you haven't been.", forever = true },
            { "Before crafting", "The queue panel lists your stops first: AH, mailbox, bank, vendor. Tick Directions to pin the next one." },
            { "Warband bank", "At the bank, one click puts in what your other characters' queues need, or takes out what you'll mill or prospect.", retail = true },
            { "Your picks stick", "Right-click a material in a plan to buy or craft it: every plan remembers. Or always buy: Settings > Suggestions > Make materials when it saves." },
            { "Pick dates", "History: click Any date for one day or a range." },
            { "Export", "Settings > History: every sale, purchase and deposit for Excel or Google Sheets." },
        },
    },
    {
        key = "2.11.0",
        title = "What's new in Goldsmith 2.11",
        items = {
            { "Trade company tab", "Every Craftsman's Writ and Waylaid Crate with what it costs today and the cost per rep. Group writs by zone for one trip.", forever = true },
            { "Enchants on Crafts", "Your enchants with what their materials cost and their skill-up color.", forever = true },
            { "What's coming up", "Crafts > Not learned yet shows recipes up to 25 skill ahead, and ones that still give a skill point.", forever = true },
            { "Made on another character", "A material only another of your characters can make goes on their queue. The mailbox panel sends it over." },
        },
    },
    {
        key = "2.10.0",
        title = "What's new in Goldsmith 2.10",
        items = {
            { "Worth a try", "Do this next lists crafts that make a profit but haven't shown they sell yet. Make one or two and list them.", forever = true },
            { "A chart for every item", "Each scan saves a day's price for every item it sees, so any item's page has a chart and usual price.", forever = true },
            { "Sales count right away", "A sale counts when the buyer is found, so how many to make doesn't wait for the mail.", forever = true },
            { "Where to learn it", "Crafts > Not learned yet: hover a recipe for the trainers and vendors that teach it.", forever = true },
            { "Has skill up", "Crafts > Has skill up: only crafts that still give a skill point.", forever = true },
            { "Choose how many", "Right-click a craft in Crafts > Choose how many... to queue any number." },
            { "Fits your gold", "When the best crafts cost more than you have, the best return per gold comes first and the rest waits." },
        },
    },
    {
        key = "2.9.2",
        title = "What's new in Goldsmith 2.9.2",
        items = {
            { "Craft it into", "Open an item's page: every recipe that uses it, with its profit. Sell it or craft it?" },
            { "Your columns", "Right-click a column name to hide or show columns. Drag the window's bottom-right corner wider for more at once." },
            { "How many you have", "The Crafts list's Have column: bags, banks, mail and AH listings on every character." },
            { "Leave the bank alone", "Settings > Buy next > Use what's in the bank: off, that character's plans count only bags and mail." },
            { "Crafts in History", "Every craft stays in History for 90 days." },
        },
    },
    {
        key = "2.9.1",
        title = "What's new in Goldsmith 2.9.1",
        items = {
            { "Filling a Waylaid Crate", "Hover a Waylaid Crate: what filling it costs at today's prices, each material it takes, cheapest first.", forever = true },
            { "Salvage on the right character", "Plans only mill or prospect on a character with that profession, and buy otherwise. Right-click a material to have another character do it." },
        },
    },
    {
        key = "2.9.0",
        title = "What's new in Goldsmith 2.9",
        items = {
            { "Break-even where you post", "On the AH's sell screen and Auctionator's: your break-even, and the profit each at the price you type." },
            { "Shared materials in one go", "Craft next makes a material for every queued craft at once: all the bars first, then the crafts." },
            { "One trip to the bank", "In Forever, the Queue tab says what to take from the bank, and at the bank Take all moves just that." },
            { "Now a loss", "A queued craft whose price fell says so, and Craft next asks once before making it." },
            { "Search History", "Find any item's sales, purchases and crafts by name." },
            { "Coin icons", "Settings > Display > Coin icons shows money with the game's coins." },
        },
    },
    {
        key = "2.8.0",
        title = "What's new in Goldsmith 2.8",
        items = {
            { "WoW Forever", "Goldsmith now works in WoW Forever, from your own AH scans." },
            { "Buy to vendor", "In Forever, the AH panel lists items selling under vendor price after a scan. Click twice to buy, then sell them to a vendor for the profit." },
            { "Themes", "Settings > Display > Theme: Goldsmith, World of Warcraft, Alliance, Horde or Match my faction." },
            { "Trade sales", "Items you sell to a player in the trade window now count as sales, with no AH cut." },
            { "Failed posts", "If the AH never confirms a post, a red chat line says so." },
        },
    },
    {
        key = "2.7.3",
        title = "What's new in Goldsmith 2.7.3",
        items = {
            { "Concentration as the game counts it", "Plans and to-dos count what a craft needs to start, not an average after ingenuity. Ingenuity shows as a chance on the plan." },
            { "Plans say why", "When a plan uses a lower mix, it says so: to leave concentration for another craft, or because it's the mix in your queue." },
            { "The queue keeps your mix", "The queue crafts the mix the plan showed, including Do this next's." },
        },
    },
    {
        key = "2.7.2",
        title = "What's new in Goldsmith 2.7.2",
        items = {
            { "Sell now", "When something you've held for days sells above break-even, Goldsmith tells you in chat, mid-screen and in Do this next." },
            { "Held board", "Items > Held puts what sells above break-even first. Right-click what you keep for yourself to leave it out." },
            { "How the suggestions did", "Stats shows how much of the expected profit your crafted suggestions made." },
            { "Losses stand out", "Posting under break-even is now a red chat line with the loss each." },
        },
    },
    {
        key = "2.7.0",
        title = "What's new in Goldsmith 2.7",
        items = {
            { "Buy for every queue", "Tick All queues in Buy next to shop for all your characters in one trip." },
            { "Mail it to them", "At the mailbox, a panel lists what each character needs. Click once to fill in the mail, again to send it." },
            { "Warnings before you lose gold", "Buy next asks twice when a craft would lose money. Posting under break-even gets a line in chat." },
            { "Stock up on cheap materials", "Items > Cheap materials follows what you actually use. Right-click one to queue a stock-up." },
            { "New Settings", "Categories on the left, search, and Reset to recommended. Help and Support are in there too." },
        },
    },
    {
        key = "2.6.3",
        title = "What's new in Goldsmith 2.6.3",
        items = {
            { "Recommendations on today's prices", "What to craft is decided on what materials are worth today, not what you paid. Recommended keeps to easy crafts worth your time." },
            { "What your materials cost you", "Plans, the queue and Craft complete show profit on what you paid. An orange note says when selling the materials would make more." },
            { "Pick what to salvage", "Right-click a milled, prospected or recycled material in a plan to choose which item to salvage for it, like the potions in your bags." },
            { "Vendor items on the AH", "When the AH sells a vendor material for less, the plan buys it there." },
            { "Mailbox totals", "Open your mailbox for one line with your AH sales and the purchases waiting in it." },
        },
    },
}

local WIDTH = 420
-- The window behind the box is darkened so the box stands out (user,
-- 2026-10-22); clicking the dark part closes it like Got it
local SHADE_ALPHA = 0.6
local BORDER = 3
local box, shade

local function Build()
    local window = addon.window
    shade = CreateFrame("Button", nil, window)
    shade:SetAllPoints(window)
    shade:SetFrameStrata("DIALOG")
    shade:SetFrameLevel(1)
    local dark = shade:CreateTexture(nil, "BACKGROUND")
    dark:SetAllPoints()
    dark:SetColorTexture(0, 0, 0, SHADE_ALPHA)
    shade:SetScript("OnClick", function() box:Hide() end)
    shade:Hide()
    -- Near solid, like the AH and mailbox panels: "highlight" is 60% in
    -- the game themes and the window showed through (user, 2026-11-10)
    -- (UI.Panel has no "floating" style: restyled, as the mail panel is.
    -- UI.Panel(window, "floating") was a Lua error, 2026-11-10)
    box = UI.Panel(window, "highlight")
    UI.Style(box, "floating", "borderGold")
    box:SetWidth(WIDTH)
    box:SetPoint("CENTER", window, "CENTER", 0, 20)
    box:SetFrameStrata("DIALOG")
    box:SetFrameLevel(10)
    box:EnableMouse(true)
    box:HookScript("OnHide", function() shade:Hide() end)
    -- A 3px gold frame just outside the box's own border
    local edges = {
        { "TOPLEFT", "TOPRIGHT", -BORDER, BORDER, BORDER, BORDER, nil, BORDER },
        { "BOTTOMLEFT", "BOTTOMRIGHT", -BORDER, -BORDER, BORDER, -BORDER, nil, BORDER },
        { "TOPLEFT", "BOTTOMLEFT", -BORDER, BORDER, -BORDER, -BORDER, BORDER, nil },
        { "TOPRIGHT", "BOTTOMRIGHT", BORDER, BORDER, BORDER, -BORDER, BORDER, nil },
    }
    for _, e in ipairs(edges) do
        local line = UI.Line(box, "borderGold")
        line:SetPoint(e[1], box, e[1], e[3], e[4])
        line:SetPoint(e[2], box, e[2], e[5], e[6])
        if e[7] then line:SetWidth(e[7]) else line:SetHeight(e[8]) end
    end
    box.title = UI.Text(box, "title", "gold")
    box.title:SetPoint("TOPLEFT", 18, -16)
    box.lines = {}
    box.close = UI.Button(box, "Got it", 120, 26, function() box:Hide() end)
    box.close:SetPoint("BOTTOM", 0, 14)
end

local function Line(i)
    local line = box.lines[i]
    if line then return line end
    line = {
        head = UI.Text(box, "heading", "gold"),
        body = UI.Text(box, "body", "text"),
    }
    line.body:SetWordWrap(true)
    line.body:SetWidth(WIDTH - 36)
    box.lines[i] = line
    return line
end

function addon:ShowNews()
    local news = NEWS[1]
    if not news or not addon.window then return end
    if not addon.window:IsShown() then addon.window:Show() end
    if not box then Build() end
    box.title:SetText(news.title)
    local items = {}
    for _, item in ipairs(news.items) do
        if (not item.forever or addon.isForever) and not (item.retail and addon.isForever) then table.insert(items, item) end
    end
    local y = -48
    for i, item in ipairs(items) do
        local line = Line(i)
        line.head:ClearAllPoints()
        line.head:SetPoint("TOPLEFT", 18, y)
        line.head:SetText(item[1])
        line.body:ClearAllPoints()
        line.body:SetPoint("TOPLEFT", line.head, "BOTTOMLEFT", 0, -3)
        line.body:SetText(item[2])
        line.head:Show()
        line.body:Show()
        y = y - 18 - line.body:GetStringHeight() - 12
    end
    for i = #items + 1, #box.lines do
        box.lines[i].head:Hide()
        box.lines[i].body:Hide()
    end
    box:SetHeight(-y + 50)
    shade:Show()
    box:Show()
    GoldsmithDB.newsSeen = GoldsmithDB.newsSeen or {}
    GoldsmithDB.newsSeen[news.key] = true
end

-- When the window opens (Window.lua), after the tour offer
function addon:OfferNews()
    local news = NEWS[1]
    if not news then return end
    GoldsmithDB.newsSeen = GoldsmithDB.newsSeen or {}
    if GoldsmithDB.newsSeen[news.key] then return end
    -- A new player: the tour is offered this time; nothing here is new to them
    if addon.newPlayer then
        GoldsmithDB.newsSeen[news.key] = true
        return
    end
    addon:ShowNews()
end

-- The window closing takes the box with it
function addon:HideNews()
    if box then box:Hide() end
end

_G.Goldsmith = addon
