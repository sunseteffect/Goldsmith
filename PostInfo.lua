local addon = _G.Goldsmith or {}

-- Break-even on the AH posting screen
--
-- Under the Post button on the game's sell screens (commodities and
-- items) and Auctionator's Selling tab: the break-even of the item you're posting and the profit each
-- at the price typed in, so you don't have to hover the item to check
-- (Idea Board, 2026-10-29; built 2026-11-10, user: "i find myself mostly
-- look at break even cost"). The same cost as the "posted under
-- break-even" warning (Core.lua's PostCost): your crafts or what you paid,
-- never an estimate; nothing shows for gathered or looted items.

local AH_CUT = 0.05
local CHECK_EVERY = 0.25

local lines = {} -- sell frame -> its font string

-- Each sell screen: its frame, Post button, and how to read the item,
-- price each and quantity. Under the Post button: above it, the text sat
-- on the game's Total Price (user, 2026-11-10). Auctionator's Selling tab
-- too (user, 2026-11-10: "lets support auctionator selling"): one line
-- after the item's name on its title line. Under its Post button it sat
-- against the price list's headers (user, 2026-11-10: "i don't like the
-- auctionator break even text placement").
local function Get(fn, ...)
    local ok, value = pcall(fn, ...)
    if ok then return value end
end
local function Screens()
    local ah, list = AuctionHouseFrame, {}
    for _, frame in ipairs({ ah and ah.CommoditiesSellFrame, ah and ah.ItemSellFrame }) do
        if frame then table.insert(list, {
            frame = frame, button = frame.PostButton, oneLine = false,
            item = function() return frame:GetItem() end,
            price = function() return frame.PriceInput:GetAmount() end,
            quantity = function() return frame.QuantityInput:GetQuantity() end,
        }) end
    end
    -- Auctionator's modern-AH Selling tab (its sale item frame)
    local post = _G.AuctionatorPostButton
    local sale = post and post:GetParent()
    if sale then
        table.insert(list, {
            frame = sale, button = post, oneLine = true,
            title = sale.TitleArea and sale.TitleArea.Text,
            item = function() return sale.itemInfo and sale.itemInfo.location end,
            price = function() return sale.Price:GetAmount() end,
            quantity = function() return sale.Quantity:GetNumber() end,
        })
    end
    return list
end

-- Auctionator's refresh button at the right end of its title line (it has
-- no name or key: the button pinned to the sale frame's top right), or
-- false. Remembered per frame.
local refreshOf = {}
local function RefreshButton(frame)
    if refreshOf[frame] == nil then
        refreshOf[frame] = false
        for _, child in ipairs({ frame:GetChildren() }) do
            if child:GetObjectType() == "Button" then
                local point, relativeTo, _, x = child:GetPoint(1)
                if point == "TOPRIGHT" and relativeTo == frame and (x or 0) > 0 then
                    refreshOf[frame] = child
                    break
                end
            end
        end
    end
    return refreshOf[frame] or nil
end

-- On Auctionator's title line the text sits at the right, just left of the
-- refresh button. It used to follow the item's name, so a long name pushed
-- it over the refresh button and off the window (user, 2026-11-24: Enchant
-- Helm - Empowered Hex of Leeching).
local function LineFor(screen)
    local frame = screen.frame
    if lines[frame] then return lines[frame] end
    if not screen.button then return nil end
    local text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if screen.title then
        local refresh = RefreshButton(frame)
        if refresh then
            text:SetPoint("RIGHT", refresh, "LEFT", -8, 0)
        else
            text:SetPoint("RIGHT", screen.title:GetParent(), "RIGHT", -8, 0)
        end
        text:SetJustifyH("RIGHT")
    else
        text:SetPoint("TOP", screen.button, "BOTTOM", 0, screen.oneLine and -4 or -8)
        text:SetWidth(screen.oneLine and 360 or math.max((frame:GetWidth() or 0) - 30, 200))
        text:SetJustifyH("CENTER")
    end
    text:SetWordWrap(not screen.oneLine)
    lines[frame] = text
    return text
end

-- The texts for what's in the sell screen now, longest first (the first
-- that fits is shown), or nil
local function TextsFor(screen)
    local item = Get(screen.item)
    if not (item and C_Item.DoesItemExist(item)) then return nil end
    local itemID, name = C_Item.GetItemID(item), C_Item.GetItemName(item)
    local quantity = Get(screen.quantity)
    local cost = addon:PostCost(itemID, name, quantity and quantity > 0 and quantity or 1)
    if not cost then return nil end
    local breakEven = addon:FormatMoney(cost / (1 - AH_CUT))
    local full = addon:Colorize("Goldsmith break-even " .. breakEven, "gold")
    local short = addon:Colorize("Break-even " .. breakEven, "gold")
    local price = Get(screen.price)
    if not (price and price > 0) then return { full, short } end
    local each = price * (1 - AH_CUT) - cost
    local color = addon:MoneyColor(each)
    local at = addon:Colorize(string.format("At %s: %s each", addon:FormatMoney(price),
        addon:FormatSignedMoney(each)), color)
    if not screen.oneLine then return { full .. "\n" .. at } end
    local dot = addon:Colorize("  ·  ", "muted")
    return { full .. dot .. at, short .. dot .. at,
        short .. dot .. addon:Colorize(addon:FormatSignedMoney(each) .. " each", color), short }
end

-- Room on Auctionator's title line between the item's name and the
-- refresh button, or nil (not on a title line, or not laid out yet)
local function Room(screen, line)
    local title = screen.title
    if not title then return nil end
    local _, anchor = line:GetPoint(1)
    local right = anchor and anchor:GetLeft()
    if anchor == title:GetParent() then right = anchor:GetRight() end
    local left = title:GetLeft()
    if not (right and left) then return nil end
    return right - 8 - (left + title:GetStringWidth()) - 16
end

-- The longest text that fits the room; the shortest, cut off, if none does
local function Fit(line, texts, room)
    if not room then return texts[1] end
    line:SetWidth(math.max(room, 60))
    for _, text in ipairs(texts) do
        line:SetText(text)
        if (line.GetUnboundedStringWidth or line.GetStringWidth)(line) <= room then return text end
    end
    return texts[#texts]
end

local function Update()
    for _, screen in ipairs(Screens()) do
        if screen.frame and screen.frame:IsShown() then
            local line = LineFor(screen)
            if line then
                local ok, texts = pcall(TextsFor, screen)
                local text = ok and texts and Fit(line, texts, Room(screen, line)) or ""
                line:SetText(text)
                line:SetShown(text ~= "")
            end
        end
    end
end
addon.UpdatePostInfo = Update -- for the bench

-- Checked a few times a second while the AH is open: typing a price fires
-- no event an addon can count on
local ticker
local events = CreateFrame("Frame")
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_HOUSE_SHOW" then
        if not ticker then ticker = C_Timer.NewTicker(CHECK_EVERY, Update) end
    elseif ticker then
        ticker:Cancel()
        ticker = nil
    end
end)

_G.Goldsmith = addon
