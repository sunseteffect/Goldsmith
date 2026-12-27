local addon = _G.Goldsmith or {}
local UI = addon.UI

-- Buy from a vendor
--
-- Buy next's vendor side: a panel beside the vendor window listing what
-- the queue needs from this vendor, with one button that buys exactly that
-- (user, 2026-10-19: the Queue tab said 40 Ripened Vegetable Assortment
-- and 89 Tavern Fixings, 40 of each got bought, and the crafts ran 49
-- Tavern Fixings short; "then i don't have to remember"). The list is the
-- queue's own (BuildQueue's buyVendor), planned again as bags change, so
-- what's bought drops off. Core.lua records each purchase as for any
-- vendor purchase. Items bought with currencies are left to you.

local PANEL_WIDTH = 280
local LINES = 8
local LINE_HEIGHT = 16
local BUY_GAP = 0.2             -- seconds between purchases, so none is dropped

local panel
local here, elsewhere = {}, {}  -- what the queue needs that this vendor sells, and doesn't
local buyingNow = false

local function Money(copper) return addon:FormatMoney(copper) end

-- This vendor's items by itemID: { index, price (each), maxStack, available }
local function VendorItems()
    local items = {}
    for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
        local itemID = GetMerchantItemID and GetMerchantItemID(i)
        local price, stackCount, available, extended
        if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
            local info = C_MerchantFrame.GetItemInfo(i)
            if info then
                price, stackCount, available, extended = info.price, info.stackCount, info.numAvailable, info.hasExtendedCost
            end
        elseif GetMerchantItemInfo then
            local _
            _, _, price, stackCount, available, _, _, extended = GetMerchantItemInfo(i)
        end
        if itemID and price and price > 0 and not extended and not items[itemID] then
            stackCount = (stackCount and stackCount > 0) and stackCount or 1
            items[itemID] = { index = i, price = price / stackCount, stackCount = stackCount,
                              maxStack = math.max(GetMerchantItemMaxStack and GetMerchantItemMaxStack(i) or 1, 1),
                              available = available }
        end
    end
    return items
end

-- What the queue needs, split by whether this vendor sells it
local function Plan()
    here, elsewhere = {}, {}
    local entries = GoldsmithDB.queues and GoldsmithDB.queues[addon.charKey]
    if not entries or #entries == 0 then return end
    local q = addon:BuildQueue(addon.charKey)
    local sold = VendorItems()
    for _, entry in ipairs(q.buyVendor or {}) do
        local item = sold[entry.itemID]
        if item then
            local quantity = entry.quantity
            if item.available and item.available >= 0 then quantity = math.min(quantity, item.available) end
            table.insert(here, { itemID = entry.itemID, name = entry.name, quantity = quantity,
                                 cost = math.floor(item.price * quantity + 0.5), item = item,
                                 limited = quantity < entry.quantity })
        else
            table.insert(elsewhere, entry)
        end
    end
end

local function Total()
    local total = 0
    for _, e in ipairs(here) do total = total + e.cost end
    return total
end

local Update

-- Every item in the list, a stack at a time, a moment apart. From the
-- button's click: the game may want one for buying.
local function BuyAll()
    if buyingNow or #here == 0 then return end
    if addon:TourBlocks("buy the queue's items from this vendor") then return end
    local total = Total()
    if GetMoney() < total then
        addon:Notify("info", "You need %s for this and have %s.", Money(total), Money(GetMoney()))
        return
    end
    local steps = {}
    for _, e in ipairs(here) do
        local left = e.quantity
        while left > 0 do
            -- Whole purchases for items sold several at a time
            local n = math.min(left, e.item.maxStack)
            if e.item.stackCount > 1 then
                n = math.max(math.floor(n / e.item.stackCount), 1) * e.item.stackCount
            end
            table.insert(steps, { index = e.item.index, itemID = e.itemID, quantity = n })
            left = left - n
        end
    end
    buyingNow = true
    Update()
    local i = 0
    local function Next()
        i = i + 1
        local step = steps[i]
        if not step or not (MerchantFrame and MerchantFrame:IsShown()) then
            buyingNow = false
            C_Timer.After(0.5, Update)
            return
        end
        -- The vendor's list can change while buying (limited stock)
        if GetMerchantItemID(step.index) == step.itemID then
            BuyMerchantItem(step.index, step.quantity)
        end
        C_Timer.After(BUY_GAP, Next)
    end
    Next()
end

local function CreatePanel()
    if panel or not MerchantFrame then return end
    panel = CreateFrame("Frame", nil, MerchantFrame, "BackdropTemplate")
    UI.RaiseAbove(panel, MerchantFrame)
    panel:SetWidth(PANEL_WIDTH)
    UI.Style(panel, "floating", "borderGold")
    UI.GameFrame(panel)
    panel:EnableMouse(true)
    panel:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 4, 0)

    panel.title = UI.Text(panel, "label", "gold")
    panel.title:SetPoint("TOPLEFT", 10, panel.titleY)
    panel.title:SetText("GOLDSMITH: FOR YOUR QUEUE")

    panel.lines = {}
    for i = 1, LINES do
        local line = CreateFrame("Frame", nil, panel)
        line:SetHeight(LINE_HEIGHT)
        line:SetPoint("TOPLEFT", 10, -(28 + (i - 1) * LINE_HEIGHT))
        line:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
        line.status = UI.Text(line, "small", "muted", "RIGHT")
        line.status:SetPoint("RIGHT")
        line.text = UI.Text(line, "small", "text")
        line.text:SetPoint("LEFT")
        line.text:SetPoint("RIGHT", line.status, "LEFT", -6, 0)
        panel.lines[i] = line
    end

    panel.note = UI.Text(panel, "small", "muted")
    panel.note:SetJustifyH("LEFT")
    panel.note:SetWordWrap(true)

    panel.button = UI.Button(panel, "Buy all", PANEL_WIDTH - 20, 28, BuyAll)
    UI.Style(panel.button, "highlight", "borderGold")
    panel.button.label:SetTextColor(addon:Color("gold"))
    panel.button:HookScript("OnLeave", function(self) self:SetBackdropBorderColor(addon:Color("borderGold")) end)
    UI.SetTooltip(panel.button, function(tooltip)
        tooltip:AddLine("Buy all", 1, 1, 1)
        tooltip:AddLine("Buys exactly what your queue still needs from this vendor. What's in your bags isn't bought.", 0.8, 0.8, 0.8, true)
        tooltip:AddLine("The list updates as your bags change, so bought items drop off.", 0.6, 0.6, 0.6, true)
    end, "ANCHOR_BOTTOM")
end

Update = function()
    if not panel then return end
    if not (MerchantFrame and MerchantFrame:IsShown()) then
        panel:Hide()
        return
    end
    if not buyingNow then Plan() end
    if #here == 0 and #elsewhere == 0 then
        panel:Hide()
        return
    end

    local shown = math.min(#here, LINES)
    for i, line in ipairs(panel.lines) do
        local e = here[i]
        if e and i <= shown then
            line.text:SetText(string.format("%dx %s", e.quantity, e.name or ("item " .. e.itemID)))
            line.status:SetText(Money(e.cost))
            line:Show()
        else
            line:Hide()
        end
    end
    if #here > LINES then
        local last = panel.lines[LINES]
        last.text:SetText(string.format("and %d more", #here - LINES + 1))
        last.status:SetText("")
    end
    local y = 28 + shown * LINE_HEIGHT

    -- What this vendor doesn't sell, so it isn't forgotten
    local notes = {}
    if #here == 0 then table.insert(notes, "Nothing your queue needs is sold here.") end
    for _, e in ipairs(here) do
        if e.limited then table.insert(notes, string.format("%s: only %d in stock.", e.name, e.quantity)) end
    end
    if #elsewhere > 0 then
        local names = {}
        for _, e in ipairs(elsewhere) do table.insert(names, string.format("%dx %s", e.quantity, e.name)) end
        table.insert(notes, "From another vendor: " .. table.concat(names, ", ") .. ".")
    end
    if #notes > 0 then
        panel.note:ClearAllPoints()
        panel.note:SetPoint("TOPLEFT", 10, -(y + 4))
        panel.note:SetPoint("RIGHT", -10, 0)
        panel.note:SetText(table.concat(notes, " "))
        panel.note:Show()
        y = y + 8 + panel.note:GetStringHeight()
    else
        panel.note:Hide()
    end

    if #here > 0 then
        panel.button:SetLabel(buyingNow and "Buying..." or ("Buy all for " .. Money(Total())))
        panel.button:SetEnabled(not buyingNow)
        panel.button:SetAlpha(buyingNow and 0.5 or 1)
        panel.button:ClearAllPoints()
        panel.button:SetPoint("TOPLEFT", 10, -(y + 6))
        panel.button:Show()
        y = y + 6 + 28
    else
        panel.button:Hide()
    end
    panel:SetHeight(y + 10)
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
-- Vendors learned as you visit them (user, 2026-12-27: "learn the vendors
-- as you go for now because it is cheap"): who, where they stand and what
-- they sell for gold, in GoldsmithDB.vendors by NPC ID. The queue panel's
-- stops say where to buy a vendor material and can set a map waypoint.
-- Limited-supply items count too (they come back).
local visiting -- the vendor whose window is open (NPC ID)
local onTrip = false -- it was the pinned one
local function NpcID(guid)
    if type(guid) ~= "string" then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(id)
end
function addon:LearnVendor()
    local ok, guid = pcall(UnitGUID, "npc")
    local npcID = ok and NpcID(guid)
    if not npcID then return end
    local items = {}
    for itemID in pairs(VendorItems()) do items[itemID] = true end
    if not next(items) then return end
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = mapID and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
    local x, y
    if pos then
        if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
    end
    GoldsmithDB.vendors = GoldsmithDB.vendors or {}
    GoldsmithDB.vendors[npcID] = {
        npcID = npcID, name = UnitName("npc"), mapID = mapID, x = x, y = y,
        zone = GetZoneText and GetZoneText() or nil,
        faction = UnitFactionGroup and UnitFactionGroup("npc") or nil,
        items = items, seen = time(),
    }
end

-- Vendors shipped with Goldsmith (VendorsForever.lua, Forever only), in
-- the shape of a learned one, made once. A vendor you've visited replaces
-- its shipped entry.
local shipped
local function Shipped()
    if shipped then return shipped end
    shipped = {}
    if not addon.isForever then return shipped end
    for npcID, s in pairs(addon.shippedVendors or {}) do
        local items = {}
        for _, itemID in ipairs(s.i or {}) do items[itemID] = true end
        shipped[npcID] = { npcID = npcID, name = s.n, mapID = s.m, x = s.x, y = s.y, zone = s.z,
            faction = s.f, items = items, shipped = true }
    end
    return shipped
end

-- Capitals by map (Forever's, then retail's): a neutral vendor standing in
-- one is out of reach for the other side (user, 2026-12-27: a neutral
-- goblin in Stormwind, "stormwind makes me believe that is alliance")
local CITY_SIDE = {
    [1453] = "Alliance", [1455] = "Alliance", [1457] = "Alliance",
    [1454] = "Horde", [1456] = "Horde", [1458] = "Horde",
    [84] = "Alliance", [87] = "Alliance", [89] = "Alliance", [103] = "Alliance",
    [85] = "Horde", [88] = "Horde", [90] = "Horde", [110] = "Horde",
}

-- The vendor to buy an item from: one on your side (or neutral) in the
-- zone you're in, else the one you visited last (shipped ones count as
-- never visited). Nil if none is known.
function addon:VendorFor(itemID)
    local best, bestScore
    local mapHere = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local zoneHere = GetZoneText and GetZoneText()
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    local learned = GoldsmithDB.vendors or {}
    local function Consider(npcID, v)
        v.npcID = v.npcID or npcID
        local faction = v.faction ~= "Neutral" and v.faction or CITY_SIDE[v.mapID]
        local side = faction == nil or faction == mine
        if v.items and v.items[itemID] and side then
            local score = (v.seen or 0) + ((v.mapID and v.mapID == mapHere) and 1e10 or 0)
                + ((v.zone and v.zone == zoneHere) and 1e9 or 0)
            if not bestScore or score > bestScore then best, bestScore = v, score end
        end
    end
    for npcID, v in pairs(learned) do Consider(npcID, v) end
    for npcID, v in pairs(Shipped()) do
        if not learned[npcID] then Consider(npcID, v) end
    end
    return best
end

-- Banks, learned as you open them, for Directions on "Take from the
-- bank" (user, 2026-12-26: "can directions put a pin on the bank in the
-- city you are in?"). Where you stood, one per map, the last banker you
-- used there. GoldsmithDB.banks[mapID] = { mapID, x, y, zone, faction,
-- seen }; name "Bank" for VendorPlace ("Bank, Thunder Bluff").
function addon:LearnBank()
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = mapID and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return end
    local x, y
    if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
    if not (x and y) then return end
    GoldsmithDB.banks = GoldsmithDB.banks or {}
    GoldsmithDB.banks[mapID] = {
        mapID = mapID, x = x, y = y, name = "Bank",
        zone = GetZoneText and GetZoneText() or nil,
        faction = UnitFactionGroup and UnitFactionGroup("npc") or nil,
        seen = time(),
    }
end

-- The bank to go to: one on your side in the map you're in, else the one
-- you used last. Nil until you've opened one.
function addon:BankFor()
    local best, bestScore
    local mapHere = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    for mapID, b in pairs(GoldsmithDB.banks or {}) do
        local faction = b.faction ~= "Neutral" and b.faction or CITY_SIDE[mapID]
        if (faction == nil or faction == mine) and b.x and b.y then
            local score = (b.seen or 0) + (mapID == mapHere and 1e10 or 0)
            if not bestScore or score > bestScore then best, bestScore = b, score end
        end
    end
    return best
end

-- "Kaelyn, Orgrimmar"
function addon:VendorPlace(v)
    if not v then return nil end
    return (v.name or "A vendor") .. (v.zone and v.zone ~= "" and (", " .. v.zone) or "")
end

-- A map waypoint to a vendor: the game's own pin, else TomTom, else its
-- coordinates in chat
function addon:SetVendorWaypoint(v)
    if not (v and v.mapID and v.x and v.y) then return false end
    local ok = C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates and pcall(function()
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(v.mapID, v.x, v.y))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    end)
    if ok then
        addon:Notify("info", "Waypoint set: %s.", addon:VendorPlace(v))
        return true
    end
    if TomTom and TomTom.AddWaypoint then
        pcall(TomTom.AddWaypoint, TomTom, v.mapID, v.x, v.y, { title = v.name })
        return true
    end
    addon:Notify("info", "%s: %.1f, %.1f.", addon:VendorPlace(v), v.x * 100, v.y * 100)
    return true
end

for _, event in ipairs({ "MERCHANT_SHOW", "MERCHANT_CLOSED", "MERCHANT_UPDATE", "BAG_UPDATE_DELAYED",
                         "BANKFRAME_OPENED", "BANKFRAME_CLOSED" }) do
    events:RegisterEvent(event)
end
local bankTrip = false
events:SetScript("OnEvent", function(_, event)
    -- The bank, as a vendor: learned, its pin cleared, then the next stop
    if event == "BANKFRAME_OPENED" then
        pcall(addon.LearnBank, addon)
        bankTrip = addon.pinnedVendor == "bank"
        if bankTrip and addon.ClearVendorPin then addon:ClearVendorPin() end
        return
    elseif event == "BANKFRAME_CLOSED" then
        local trip = bankTrip
        bankTrip = false
        if trip and addon.PinNextVendor and not addon.pinnedVendor then
            C_Timer.After(1, function() if not addon.pinnedVendor then addon:PinNextVendor("bank") end end)
        end
        return
    end
    if event == "MERCHANT_SHOW" then
        CreatePanel()
        -- The vendor's list fills in a moment after the window opens
        C_Timer.After(0.2, Update)
        C_Timer.After(0.5, function() pcall(addon.LearnVendor, addon) end)
        -- At the pinned vendor: the pin's done its job (user, 2026-12-27:
        -- "make sure the pin goes away after interacting with the npc")
        local ok, guid = pcall(UnitGUID, "npc")
        visiting = ok and NpcID(guid) or nil
        onTrip = visiting ~= nil and visiting == addon.pinnedVendor
        if onTrip and addon.ClearVendorPin then addon:ClearVendorPin() end
    elseif event == "MERCHANT_CLOSED" then
        buyingNow = false
        if panel then panel:Hide() end
        -- Then the next vendor still needed, if any (after the bags settle)
        -- Only on a trip you started (ticking Directions, or a vendor
        -- line's click): any vendor visit doesn't start one
        local was, trip = visiting, onTrip
        visiting, onTrip = nil, false
        if trip and addon.PinNextVendor and not addon.pinnedVendor then
            C_Timer.After(1, function() if not addon.pinnedVendor then addon:PinNextVendor(was) end end)
        end
    elseif MerchantFrame and MerchantFrame:IsShown() and not buyingNow then
        UpdateSoon()
    end
end)

-- The queue changed (Queue.lua) while the vendor is open
function addon.VendorQueueChanged()
    if MerchantFrame and MerchantFrame:IsShown() and not buyingNow then UpdateSoon() end
end

_G.Goldsmith = addon
