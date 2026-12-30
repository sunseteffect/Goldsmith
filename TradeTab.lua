local addon = _G.Goldsmith or {}
local UI = addon.UI

-- Trade company tab (WoW Forever)
--
-- Forever's profession reputation: Durotar Supply & Logistics (Horde) or
-- the Azeroth Commerce Authority (Alliance), named for your faction. Every
-- Craftsman's Writ with what it costs today (the writ and its item on the
-- AH, the coin pouch's average taken off) and the rep it gives, and every
-- Waylaid Crate with its cost filled and the Merchant's Favor it gives.
-- Sort by cost per rep or per Favor for the best ones; group writs by
-- where they're handed in to do several in one trip (user, 2026-11-20:
-- "i want to be able to sort by the gold per rep or gold per merchants
-- favor", "visibility to see turns ins that are close together to do
-- multiple at once"). The data is in Crates.lua.

local TOP_HEIGHT = 26
local Money = function(c) return addon:FormatMoney(math.floor(c + 0.5)) end
local LEVEL_ORDER = { Journeyman = 1, Expert = 2, Artisan = 3 }

-- Room before each money column: side by side they read as one (user,
-- 2026-11-20: "too cluttered and looks hard to read"). The parts of the
-- cost (writ, item, pouch; crate, fill, pays) are spare: they go first on
-- a narrow window, as Net and Per sum them up.
local MONEY_GAP = 16
local WRIT_COLUMNS = {
    { key = "name", label = "Writ" },
    { key = "level", label = "Level", width = 74 },
    { key = "rep", label = "Rep", width = 36, justify = "RIGHT" },
    { key = "writCost", label = "Writ", width = 60, justify = "RIGHT", gap = MONEY_GAP, spare = true },
    { key = "itemCost", label = "Item", width = 60, justify = "RIGHT", gap = MONEY_GAP, spare = true },
    { key = "pouch", label = "Pouch", width = 64, justify = "RIGHT", gap = MONEY_GAP, spare = true },
    { key = "net", label = "Net", width = 64, justify = "RIGHT", gap = MONEY_GAP },
    { key = "per", label = "Per rep", width = 64, justify = "RIGHT", gap = MONEY_GAP },
    { key = "hand", label = "Hand in", width = 200, gap = 20 },
    { key = "have", label = "Have", width = 40, justify = "RIGHT", hidden = true },
}
local CRATE_COLUMNS = {
    { key = "name", label = "Crate" },
    { key = "favor", label = "Favor", width = 48, justify = "RIGHT" },
    { key = "crateCost", label = "Crate", width = 60, justify = "RIGHT", gap = MONEY_GAP, spare = true },
    { key = "fillCost", label = "Fill", width = 64, justify = "RIGHT", gap = MONEY_GAP, spare = true },
    { key = "pays", label = "Pays", width = 64, justify = "RIGHT", gap = MONEY_GAP, spare = true },
    { key = "net", label = "Net", width = 64, justify = "RIGHT", gap = MONEY_GAP },
    { key = "per", label = "Per Favor", width = 70, justify = "RIGHT", gap = MONEY_GAP },
    { key = "fill", label = "Cheapest fill", width = 200, gap = 20 },
    { key = "have", label = "Have", width = 40, justify = "RIGHT", hidden = true },
}

local view

local function Settings()
    local ui = GoldsmithDB.ui2
    ui.trade = ui.trade or { mode = "writ", sort = {} }
    ui.trade.sort = ui.trade.sort or {}
    -- The By hand-in zone tick box became Group by (2026-11-20)
    if ui.trade.byZone then ui.trade.group, ui.trade.byZone = "zone", nil end
    return ui.trade
end

-- What a column sorts by; nil sorts last whichever way
local function SortValue(row, key)
    if key == "name" then return row.name end
    if key == "level" then return LEVEL_ORDER[row.level] end
    if key == "hand" then return row.hand and ((row.hand.low or 99) * 1000 + (row.hand.high or 0)) or nil end
    if key == "fill" then return row.fill and row.fill.name end
    local v = row[key]
    if type(v) == "number" then return v end
    return nil
end

local function SortRows(rows, key, descending)
    table.sort(rows, function(a, b)
        local x, y = SortValue(a, key), SortValue(b, key)
        if (x == nil) ~= (y == nil) then return x ~= nil end
        if x ~= nil and x ~= y then
            if descending then return x > y end
            return x < y
        end
        -- Ties: cheapest per point, then by name
        local p, q = a.per, b.per
        if (p == nil) ~= (q == nil) then return p ~= nil end
        if p and p ~= q then return p < q end
        return a.name < b.name
    end)
end

-- Zones next to each other, for doing several writs in one trip (user,
-- 2026-11-20: "i don't know which zones are close to each other"). The
-- original game's map, each continent in three.
local AREAS = {
    { "Lordaeron (north Eastern Kingdoms)", { "Tirisfal Glades", "Silverpine Forest", "Hillsbrad Foothills",
        "Alterac Mountains", "Arathi Highlands", "The Hinterlands", "Western Plaguelands", "Eastern Plaguelands" } },
    -- Riverglades, Forever's own: the east coast, west of it Badlands,
    -- Burning Steppes and Redridge (user, 2026-11-20)
    { "Khaz Modan (middle Eastern Kingdoms)", { "Wetlands", "Dun Morogh", "Loch Modan", "Badlands",
        "Searing Gorge", "Burning Steppes", "Riverglades" } },
    { "Southern Eastern Kingdoms", { "Elwynn Forest", "Westfall", "Redridge Mountains", "Duskwood",
        "Deadwind Pass", "Stranglethorn Vale", "Swamp of Sorrows", "Blasted Lands" } },
    -- Mount Hyjal, Forever's own: north of Ashenvale and Felwood
    { "Northern Kalimdor", { "Teldrassil", "Darkshore", "Ashenvale", "Felwood", "Moonglade", "Winterspring", "Azshara",
        "Mount Hyjal" } },
    { "Middle Kalimdor", { "Durotar", "The Barrens", "Mulgore", "Stonetalon Mountains", "Desolace", "Dustwallow Marsh" } },
    { "Southern Kalimdor", { "Thousand Needles", "Feralas", "Tanaris", "Un'Goro Crater", "Silithus" } },
}
local AREA_OF = {}
for _, a in ipairs(AREAS) do
    for _, zone in ipairs(a[2]) do AREA_OF[zone] = a[1] end
end
local NOT_KNOWN = "Hand-in not known yet"

-- What a writ groups under: its zone, or the zone's area
local function GroupOf(row, byArea)
    local zone = row.hand and row.hand.zone
    if not zone then return NOT_KNOWN end
    if not byArea then return zone end
    return AREA_OF[zone] or ("Area not known: " .. zone)
end

-- Writs grouped by where they're handed in (a zone, or an area of zones
-- next to each other), each group under a line with its totals, cheapest
-- trip first
local function Grouped(rows, key, descending, byArea)
    local groups, order = {}, {}
    for _, row in ipairs(rows) do
        local zone = GroupOf(row, byArea)
        local g = groups[zone]
        if not g then
            g = { header = true, zone = zone, area = (byArea and zone ~= NOT_KNOWN) or nil,
                hand = (not byArea) and row.hand or nil, zones = {}, rows = {}, count = 0, rep = 0, net = 0, repNet = 0 }
            groups[zone] = g
            table.insert(order, g)
        end
        table.insert(g.rows, row)
        -- An area's levels: from its lowest zone to its highest
        if byArea and row.hand and row.hand.low then
            g.hand = g.hand or { low = row.hand.low, high = row.hand.high }
            g.hand.low, g.hand.high = math.min(g.hand.low, row.hand.low), math.max(g.hand.high, row.hand.high)
        end
        if byArea and row.hand then g.zones[row.hand.zone] = (g.zones[row.hand.zone] or 0) + 1 end
        -- Counted: on the AH; per rep only over the ones whose level (so
        -- rep) is known
        if row.net then
            g.count, g.net = g.count + 1, g.net + row.net
            if row.rep then g.rep, g.repNet = g.rep + row.rep, g.repNet + row.net end
        end
    end
    for _, g in ipairs(order) do
        g.per = g.rep > 0 and g.repNet / g.rep or nil
        SortRows(g.rows, key, descending)
        -- In an area, a zone's writs together, the zones in level order
        if byArea then
            local pos = {}
            for i, row in ipairs(g.rows) do pos[row] = i end
            table.sort(g.rows, function(x, y)
                local zx, zy = x.hand and x.hand.zone or "", y.hand and y.hand.zone or ""
                if zx ~= zy then
                    local lx, ly = x.hand and x.hand.low or 99, y.hand and y.hand.low or 99
                    if lx ~= ly then return lx < ly end
                    return zx < zy
                end
                return pos[x] < pos[y]
            end)
        end
    end
    table.sort(order, function(a, b)
        if a.zone == NOT_KNOWN or b.zone == NOT_KNOWN then
            return b.zone == NOT_KNOWN and a.zone ~= b.zone
        end
        if key == "hand" then
            local x, y = SortValue(a, "hand") or 0, SortValue(b, "hand") or 0
            if x ~= y then return (descending and x > y) or (not descending and x < y) end
        end
        if (a.per == nil) ~= (b.per == nil) then return a.per ~= nil end
        if a.per and a.per ~= b.per then return a.per < b.per end
        return a.zone < b.zone
    end)
    local list = {}
    for _, g in ipairs(order) do
        table.insert(list, g)
        for _, row in ipairs(g.rows) do table.insert(list, row) end
    end
    return list
end

local function SetMoney(cell, value, color)
    cell:SetText(value and Money(value) or "-")
    cell:SetTextColor(addon:Color(value and (color or "text") or "dim"))
end

-- Net: a cost, or "+16s 22c" in green when the pouch or pay is worth more
local function SetNet(cell, net, color, prefix)
    cell:SetText(net and ((prefix or "") .. addon:NetCostText(net)) or "-")
    cell:SetTextColor(addon:Color(net and (net < 0 and "profit" or color or "text") or "dim"))
end
local function SetPer(cell, per, color, prefix)
    cell:SetText(per and ((prefix or "") .. addon:PerRepText(per)) or "-")
    cell:SetTextColor(addon:Color(per and addon:PerRepColor(per, color) or "dim"))
end
-- The hover's Net and Per lines, the same way
local function NetLine(tooltip, net)
    local r, g, b = addon:Color(net < 0 and "profit" or "text")
    tooltip:AddDoubleLine(net < 0 and "Net profit" or "Net cost", addon:NetCostText(net), 0.8, 0.8, 0.8, r, g, b)
end
local function PerLine(tooltip, label, per)
    local r, g, b = addon:Color(addon:PerRepColor(per))
    tooltip:AddDoubleLine(label, addon:PerRepText(per), 0.8, 0.8, 0.8, r, g, b)
end

local function FillHeader(row, g)
    local c = row.cells
    for _, cell in pairs(c) do cell:SetText("") end
    if g.doneHead then
        c.name:SetText("Done on this character")
        c.name:SetTextColor(addon:Color("muted"))
        return
    end
    c.name:SetText(addon:HandInText({ zone = g.zone, low = g.hand and g.hand.low, high = g.hand and g.hand.high }))
    c.name:SetTextColor(addon:ZoneLevelColor(g.hand))
    if g.area then c.name:SetTextColor(addon:Color("gold")) end
    if g.count > 0 then
        c.rep:SetText(tostring(g.rep))
        c.rep:SetTextColor(addon:Color("gold"))
        SetNet(c.net, g.net, "gold")
        SetPer(c.per, g.per)
    end
    if c.hand then
        c.hand:SetText(string.format("%d %s on the AH", g.count, g.count == 1 and "writ" or "writs"))
        c.hand:SetTextColor(addon:Color("muted"))
    end
end

local function FillWrit(row, item)
    local c = row.cells
    c.name:SetText((view.grouped and "   " or "") .. item.name)
    c.name:SetTextColor(addon:Color("text"))
    c.level:SetText(item.level or "?")
    c.level:SetTextColor(addon:Color(item.level and "muted" or "dim"))
    c.rep:SetText(item.rep and tostring(item.rep) or "-")
    c.rep:SetTextColor(addon:Color("text"))
    SetMoney(c.writCost, item.writCost)
    SetMoney(c.itemCost, item.itemCost and item.itemCost or nil)
    SetMoney(c.pouch, item.pouch > 0 and item.pouch or nil, "muted")
    SetNet(c.net, item.net)
    SetPer(c.per, item.per)
    if c.hand then
        if item.hand then
            c.hand:SetText(addon:HandInText({ zone = item.hand.zone, low = item.hand.low, high = item.hand.high }))
            c.hand:SetTextColor(addon:ZoneLevelColor(item.hand))
        else
            c.hand:SetText("not known yet")
            c.hand:SetTextColor(addon:Color("dim"))
        end
    end
    if c.have then
        c.have:SetText(item.have > 0 and tostring(item.have) or "")
        c.have:SetTextColor(addon:Color("text"))
    end
end

local function FillCrate(row, item)
    local c = row.cells
    c.name:SetText(item.name)
    c.name:SetTextColor(addon:Color("text"))
    -- "~": an estimate (Artisan)
    local est = item.estimated and "~" or ""
    c.favor:SetText(item.favor and (est .. item.favor) or "?")
    c.favor:SetTextColor(addon:Color(item.favor and (item.estimated and "muted" or "text") or "dim"))
    -- "-" none listed; "?" its ID isn't known yet (found as the game
    -- loads it, or when you hover one)
    if item.crateID then SetMoney(c.crateCost, item.crateCost) else
        c.crateCost:SetText("?")
        c.crateCost:SetTextColor(addon:Color("dim"))
    end
    SetMoney(c.fillCost, item.fillCost)
    SetMoney(c.pays, item.pays > 0 and item.pays or nil, "muted")
    SetNet(c.net, item.net, nil, est)
    if item.estimated and item.pays > 0 then c.pays:SetText(est .. Money(item.pays)) end
    SetPer(c.per, item.per, item.estimated and "muted" or nil, est)
    if c.fill then
        c.fill:SetText(item.fill and string.format("%d %s", item.fill.count, item.fill.name) or "-")
        c.fill:SetTextColor(addon:Color("muted"))
    end
    if c.have then
        c.have:SetText(item.have > 0 and tostring(item.have) or "")
        c.have:SetTextColor(addon:Color("text"))
    end
end

local function FillRow(row, item)
    if item.header then return FillHeader(row, item) end
    if item.done then
        for _, cell in pairs(row.cells) do cell:SetText("") end
        row.cells.name:SetText("   " .. item.name)
        row.cells.name:SetTextColor(addon:Color("dim"))
        row.cells.level:SetText(item.level or "?")
        row.cells.level:SetTextColor(addon:Color("dim"))
        return
    end
    if item.kind == "crate" then return FillCrate(row, item) end
    return FillWrit(row, item)
end

local function Line(tooltip, left, right, r, g, b)
    tooltip:AddDoubleLine(left, right, 0.8, 0.8, 0.8, r or 1, g or 1, b or 1)
end

local function RowTooltip(tooltip, item)
    if item.doneHead then
        tooltip:AddLine("Done on this character", 1, 1, 1)
        tooltip:AddLine("A writ can be turned in once per character.", 0.8, 0.8, 0.8, true)
        return
    end
    if item.done then
        tooltip:AddLine("Craftsman's Writ: " .. item.name, 1, 1, 1)
        if addon:WritMarked(item.name) then
            tooltip:AddLine("You marked it already done. Right-click to put it back.", 0.8, 0.8, 0.8, true)
        else
            tooltip:AddLine("Turned in on this character.", 0.8, 0.8, 0.8, true)
        end
        return
    end
    if item.header then
        tooltip:AddLine(addon:HandInText({ zone = item.zone, low = item.hand and item.hand.low,
            high = item.hand and item.hand.high }), 1, 1, 1)
        if item.count > 0 then
            Line(tooltip, "On the AH", string.format("%d %s", item.count, item.count == 1 and "writ" or "writs"))
            Line(tooltip, "Rep", tostring(item.rep))
            NetLine(tooltip, item.net)
            if item.per then PerLine(tooltip, "Per rep", item.per) end
        end
        if item.area then
            local zones = {}
            for zone in pairs(item.zones) do table.insert(zones, zone) end
            table.sort(zones)
            for _, zone in ipairs(zones) do
                Line(tooltip, zone, item.zones[zone] .. (item.zones[zone] == 1 and " writ" or " writs"))
            end
            addon:Explain(tooltip, "Zones next to each other, to do these writs in one trip. Ones not on the AH aren't counted.")
            return
        end
        addon:Explain(tooltip, "Writs handed in here, to do in one trip. Ones not on the AH aren't counted.")
        return
    end
    if item.kind == "crate" then
        tooltip:AddLine("Waylaid Crate: " .. item.name, 1, 1, 1)
        Line(tooltip, "Crate on the AH", item.crateCost and Money(item.crateCost)
            or item.crateID and "none listed" or "not known yet: hover one, or reopen this list in a moment")
        Line(tooltip, "Cheapest fill", item.fill and string.format("%d %s: %s", item.fill.count, item.fill.name,
            item.fill.cost and Money(item.fill.cost) or "no price") or "-")
        if item.pays > 0 then Line(tooltip, "Pays back", Money(item.pays)) end
        Line(tooltip, "Merchant's Favor", item.favor and (item.favor .. ", 15% chance of double") or "not known yet")
        if item.estimated then
            Line(tooltip, " ", "an estimate: turning one in tells Goldsmith", 0.6, 0.6, 0.6)
        elseif item.learned then
            Line(tooltip, " ", "what your turn-in gave", 0.6, 0.6, 0.6)
        end
        if item.net then NetLine(tooltip, item.net) end
        if item.per then PerLine(tooltip, "Per Favor", item.per) end
        local hand = addon:CrateHandIn()
        Line(tooltip, "Hand in", addon:HandInText(hand))
        if item.have > 0 then Line(tooltip, "In your bags", tostring(item.have)) end
        return
    end
    tooltip:AddLine("Craftsman's Writ: " .. item.name, 1, 1, 1)
    if item.level then Line(tooltip, "Level", string.format("%s, %d rep", item.level, item.rep or 0)) end
    Line(tooltip, "Writ on the AH", item.writCost and Money(item.writCost) or "not seen")
    Line(tooltip, item.count > 1 and string.format("%d items on the AH", item.count) or "Item on the AH",
        item.itemCost and Money(item.itemCost) or "not seen")
    if item.pouch > 0 then Line(tooltip, "Coin pouch (average)", Money(item.pouch)) end
    if item.net then NetLine(tooltip, item.net) end
    if item.per then PerLine(tooltip, "Per rep", item.per) end
    if item.hand then
        Line(tooltip, "Hand in", addon:HandInText(item.hand), addon:ZoneLevelColor(item.hand))
    else
        Line(tooltip, "Hand in", "not known yet", 0.6, 0.6, 0.6)
    end
    if item.have > 0 then Line(tooltip, "Writs in your bags", tostring(item.have)) end
    if item.haveItem and item.haveItem > 0 then Line(tooltip, "Item in your bags", tostring(item.haveItem)) end
    -- The usual order is in the line at the bottom of the window (Legend)
    if item.have > 0 then addon:ShiftClickHint(tooltip, "Shift-click to search the AH for the item, again for the writ") end
end

-- Shift-click a row: search the AH for it (or link it in the chat you're
-- typing in), like shift-clicking an item in your bags (user, 2026-11-27:
-- "shift click a line in the writs tab to paste into the AH"). A writ row
-- searches the writ first, then its item on a second shift-click of the
-- same row; the item first when the writ is already in your bags.
local lastShift = { name = nil, at = 0, what = nil }
local SHIFT_AGAIN = 60
local function ShiftClickRow(item)
    if item.kind == "crate" then
        return addon:ShiftClickItem(item.crateID, "Waylaid Crate: " .. item.name)
    end
    local writ = { item.writID, "Craftsman's Writ: " .. item.name, "writ" }
    local thing = { item.itemID, item.name, "item" }
    local first, second = writ, thing
    if item.have > 0 then first, second = thing, writ end
    local again = lastShift.name == item.name and time() - lastShift.at < SHIFT_AGAIN
    local pick = (again and lastShift.what == first[3]) and second or first
    if not addon:ShiftClickItem(pick[1], pick[2]) then return false end
    lastShift.name, lastShift.at, lastShift.what = item.name, time(), pick[3]
    return true
end

-- Right-click a writ: Already done, or put back one you marked. One the
-- game says is done stays done.
local function WritMenu(item)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
    local marked = addon:WritMarked(item.name)
    if item.done and not marked then return end
    MenuUtil.CreateContextMenu(UIParent, function(_, root)
        root:CreateTitle(item.name)
        root:CreateButton(marked and "Not done yet" or "Already done", function()
            addon:MarkWrit(item.name, not marked)
            addon.RefreshWindow()
        end)
    end)
end

local function Create(parent)
    view = {}
    view.mode = UI.Dropdown(parent, 150, function(root)
        root:CreateTitle("Show")
        for _, m in ipairs({ { "writ", "Craftsman's Writs" }, { "crate", "Waylaid Crates" } }) do
            root:CreateRadio(m[2], function() return Settings().mode == m[1] end, function()
                Settings().mode = m[1]
                view.list:ScrollToTop()
                addon.RefreshWindow()
            end)
        end
    end)
    view.mode:SetPoint("TOPLEFT", 0, 0)
    -- Group by: nothing, hand-in zone, or area (zones next to each other)
    view.group = UI.Dropdown(parent, 170, function(root)
        root:CreateTitle("Group by")
        for _, m in ipairs({ { false, "No groups" }, { "zone", "Hand-in zone" }, { "area", "Area (zones nearby)" } }) do
            root:CreateRadio(m[2], function() return (Settings().group or false) == m[1] end, function()
                Settings().group = m[1] or nil
                view.list:ScrollToTop()
                addon.RefreshWindow()
            end)
        end
    end)
    view.group:SetPoint("LEFT", view.mode, "RIGHT", 8, 0)
    view.byZone = view.group
    view.hideHigh = UI.Checkbox(parent, "Hide zones over my level", function(checked)
        Settings().hideHigh = checked or nil
        view.list:ScrollToTop()
        addon.RefreshWindow()
    end)
    view.hideHigh:SetPoint("LEFT", view.byZone, "RIGHT", 16, 0)
    view.hideUnpriced = UI.Checkbox(parent, "Only on the AH", function(checked)
        Settings().hideUnpriced = checked or nil
        view.list:ScrollToTop()
        addon.RefreshWindow()
    end)
    view.hideUnpriced:SetPoint("LEFT", view.hideHigh, "RIGHT", 16, 0)
    UI.SetTooltip(view.hideUnpriced, function(tooltip)
        tooltip:AddLine("Only on the AH", 1, 1, 1)
        tooltip:AddLine("Only what you can buy today: the writ or crate and what it needs have a price.")
    end)

    -- There once something is done: ones you marked can be put back
    view.showDone = UI.Checkbox(parent, "Show done", function(checked)
        Settings().showDone = checked or nil
        addon.RefreshWindow()
    end)
    view.showDone:SetPoint("LEFT", view.hideUnpriced, "RIGHT", 16, 0)
    UI.SetTooltip(view.showDone, function(tooltip)
        tooltip:AddLine("Show done", 1, 1, 1)
        tooltip:AddLine("Lists the writs this character has done, at the bottom. Right-click one you marked to put it back.", 0.8, 0.8, 0.8, true)
    end)

    view.list = UI.List(parent, {
        columnsKey = function() return "trade-" .. Settings().mode end,
        fill = FillRow,
        tooltip = RowTooltip,
        onClick = function(item, button)
            if item.header then return end
            if button == "RightButton" then
                if item.kind == "writ" then WritMenu(item) end
                return
            end
            if IsShiftKeyDown() and ShiftClickRow(item) then return end
            if item.kind == "crate" then
                if item.crateID then addon:OpenItem("Waylaid Crate: " .. item.name, item.crateID) end
            elseif item.itemID then
                addon:OpenItem(item.name, item.itemID)
            end
        end,
        onSort = function(key)
            local s = Settings()
            local cur = s.sort[s.mode]
            if cur and cur.key == key then
                cur.desc = not cur.desc
            else
                s.sort[s.mode] = { key = key, desc = false }
            end
            view.list:ScrollToTop()
            addon.RefreshWindow()
        end,
        empty = "Nothing to show. Scan the AH for today's prices.",
    })
    view.list:SetPoint("TOPLEFT", 0, -(TOP_HEIGHT + 12))
    view.list:SetPoint("BOTTOMRIGHT", 0, 22)
    view.footer = UI.Text(parent, "small", "muted")
    -- Clear of the World of Warcraft look's carved corner, which sits over
    -- the screens and hid "1 match" (user, 2026-12-02)
    view.footer:SetPoint("BOTTOMLEFT", addon.theme and addon.theme.game and 40 or 2, 2)
    view.footer:SetPoint("BOTTOMRIGHT", -2, 2)
    view.footer:SetJustifyH("LEFT")
    return view
end

-- The rows shown now (also for the test bench). Returns rows, sort, how
-- many there are, how many have a price, how many are done and how many
-- need a higher level (both left out). A writ is once per character, and
-- Expert and Artisan ones need level 20 and 35: those aren't listed or
-- counted (user, 2026-12-26: "show only which ones your character can do").
function addon:TradeTabRows()
    local s = Settings()
    local mode = s.mode
    local rows = mode == "crate" and addon:CrateRows() or addon:WritRows()
    local mine = UnitLevel("player") or 0
    local shown, doneRows = {}, {}
    local priced, done, locked = 0, 0, 0
    for _, row in ipairs(rows) do
        if row.done then
            done = done + 1
            table.insert(doneRows, row)
        elseif row.minLevel and mine < row.minLevel then
            locked = locked + 1
        else
            if row.net then priced = priced + 1 end
            local tooHigh = mode == "writ" and s.hideHigh and row.hand and row.hand.low and row.hand.low > mine
            if not tooHigh and not (s.hideUnpriced and not row.net) then table.insert(shown, row) end
        end
    end
    local sort = s.sort[mode] or { key = "per", desc = false }
    if mode == "writ" and s.group then
        shown = Grouped(shown, sort.key, sort.desc, s.group == "area")
    else
        SortRows(shown, sort.key, sort.desc)
    end
    -- Show done: under all the others, by name, in no total
    if mode == "writ" and s.showDone and done > 0 then
        table.sort(doneRows, function(a, b) return a.name < b.name end)
        table.insert(shown, { header = true, doneHead = true, count = 0 })
        for _, row in ipairs(doneRows) do table.insert(shown, row) end
    end
    return shown, sort, #rows - done - locked, priced, done, locked
end

local function Refresh(v)
    local s = Settings()
    local writs = s.mode ~= "crate"
    v.mode:SetLabel(writs and "Craftsman's Writs" or "Waylaid Crates")
    v.byZone:SetShown(writs)
    v.hideHigh:SetShown(writs)
    v.group:SetLabel(s.group == "zone" and "Group: hand-in zone" or s.group == "area" and "Group: area" or "No groups")
    v.hideHigh:SetChecked(s.hideHigh == true)
    v.hideUnpriced:SetChecked(s.hideUnpriced == true)
    v.hideUnpriced:ClearAllPoints()
    v.hideUnpriced:SetPoint("LEFT", writs and v.hideHigh or v.mode, "RIGHT", 16, 0)
    v.grouped = writs and s.group
    local rows, sort, total, priced, done, locked = addon:TradeTabRows()
    v.list:SetColumnsAndItems(writs and WRIT_COLUMNS or CRATE_COLUMNS, rows)
    v.list:SetSort(sort.key, sort.desc)
    -- How many can be priced today, so Only on the AH shows what it does
    -- (user, 2026-11-20: "doesn't seem to do anything": the rest sort last)
    -- None when all are: how Net and ~ are worked out is in the row
    -- hovers (declutter S24, 2026-12-26)
    v.showDone:SetShown(writs and (done > 0 or s.showDone == true))
    v.showDone:SetChecked(s.showDone == true)
    local kind = writs and "writs" or "crates"
    local parts = {}
    if s.hideUnpriced then
        table.insert(parts, string.format("Showing the %d of %d %s on the AH.", priced, total, kind))
    elseif priced < total then
        table.insert(parts, string.format("%d of %d %s on the AH (the rest last).", priced, total, kind))
    end
    if writs then
        local hidden = {}
        if done > 0 and not s.showDone then table.insert(hidden, done .. " done") end
        if locked > 0 then table.insert(hidden, locked .. " over your level") end
        if #hidden > 0 then table.insert(parts, table.concat(hidden, ", ") .. ": not shown.") end
    else
        local hand = addon:CrateHandIn()
        table.insert(parts, string.format("Hand in to %s, %s.", hand.npc, hand.zone))
    end
    v.footer:SetText(table.concat(parts, " "))
end

local function Reset(v)
    v.list:ScrollToTop()
end

local function Filters()
    local s = Settings()
    local list = {}
    if s.hideHigh and s.mode ~= "crate" then
        table.insert(list, { label = "Hide zones over my level", clear = function() s.hideHigh = nil end })
    end
    if s.hideUnpriced then
        table.insert(list, { label = "Only on the AH", clear = function() s.hideUnpriced = nil end })
    end
    return list
end

-- Shift-click here, not on every row's hover (user, 2026-12-29)
local function Legend()
    local crates = Settings().mode == "crate"
    if crates then return { { "click", ": item page" }, { "shift", ": search the AH" } } end
    return {
        { "click", ": item page" },
        { "right", ": already done" },
        { "shift", ": search the AH for the writ, again for the item" },
    }
end

addon:RegisterView("trade", { create = Create, refresh = Refresh, reset = Reset, filters = Filters, legend = Legend })

_G.Goldsmith = addon
