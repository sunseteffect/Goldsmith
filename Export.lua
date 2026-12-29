local addon = _G.Goldsmith or {}
local UI = addon.UI

-- Export to a spreadsheet (Settings > History)
--
-- Addons can't write files, so the export is text to copy: every record
-- Goldsmith keeps (sales, purchases, deposits) as CSV in a box, already
-- selected. Asked for by a player; from the lab, 2026-12-27. Excel puts a
-- paste all in column A, so the box says how to split it.

local function Csv(v)
    v = tostring(v == nil and "" or v)
    if v:find('[,"\n]') then v = '"' .. v:gsub('"', '""') .. '"' end
    return v
end

local function Gold(copper) return copper and string.format("%.4f", copper / 10000) or "" end

-- The CSV text, newest first. from, to: only those days ("YYYY-MM-DD"),
-- nil for all.
function addon:ExportCsv(from, to)
    local since = from and addon:DayStart(from)
    local untilTime = from and addon:DayStart(addon:DayAdd(to or from, 1))
    local lines = { "date,type,item,quantity,gold,cost,profit,profession,character,note" }
    local entries = addon.ledger:getAll()
    for i = #entries, 1, -1 do
        local e = entries[i]
        local at = e.timestamp or 0
        if not since or (at >= since and at < untilTime) then
            local kind = e.type == "REVENUE" and "sale" or (e.kind == "DEPOSIT" and "deposit" or "purchase")
            local gold = e.totalCopper
            local cost = e.type == "REVENUE" and e.costBasis or nil
            local profit = (e.type == "REVENUE" and cost) and (gold - cost) or nil
            local note = e.vendor and "vendor" or (e.trade and "trade" or "")
            table.insert(lines, table.concat({
                Csv(date("%Y-%m-%d %H:%M", e.timestamp or 0)), kind, Csv(e.item), Csv(e.quantity),
                Gold(gold), Gold(cost), Gold(profit), Csv(e.profession), Csv(e.character), note,
            }, ","))
        end
        if i % 200 == 0 then addon:Yield() end
    end
    return table.concat(lines, "\n"), #lines - 1
end

-- Only the first records show; all of them go in while Ctrl is down, for
-- Ctrl+C. 11,399 in the box kept the game at 16 fps (from 90) for as long
-- as it was open (user's screen, 2026-12-28).
local PREVIEW = 100
local function Preview(text, count)
    if count <= PREVIEW then return text end
    local at = 0
    for _ = 1, PREVIEW + 1 do at = text:find("\n", at + 1, true) end
    return text:sub(1, at) .. string.format("... and %s more. Ctrl+C copies them all.", BreakUpLargeNumbers(count - PREVIEW))
end

local box
local function Fill(full)
    if not box.full or box.showsFull == full then return end
    box.showsFull = full
    box.edit:SetText(full and box.full or box.preview)
    box.edit:SetFocus()
    box.edit:HighlightText()
end

local function ShowBox(text, count, dates)
    if not box then
        box = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        box:SetSize(620, 420)
        box:SetPoint("CENTER")
        box:SetFrameStrata("FULLSCREEN_DIALOG") -- over Settings, itself a DIALOG
        UI.Style(box, "floating", "borderGold")
        box:EnableMouse(true)
        box:SetMovable(true)
        box:RegisterForDrag("LeftButton")
        box:SetScript("OnDragStart", box.StartMoving)
        box:SetScript("OnDragStop", box.StopMovingOrSizing)
        box.title = UI.Text(box, "heading")
        box.title:SetPoint("TOPLEFT", 14, -12)
        box.hint = UI.Text(box, "small", "muted")
        box.hint:SetPoint("TOPLEFT", box.title, "BOTTOMLEFT", 0, -4)
        -- Without wrap the game shows only the first line (user's screen, 2026-12-27)
        box.hint:SetWidth(592)
        box.hint:SetWordWrap(true)
        box.hint:SetText("Selected: press Ctrl+C, then paste into a spreadsheet. Escape closes this.\n"
            .. addon:Colorize("All in one column in Excel?", "warning") .. "\n"
            .. addon:Colorize("Select column A, then Data > Text to Columns > Delimited > Comma.", "warning"))
        local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 14, -82)
        scroll:SetPoint("BOTTOMRIGHT", -34, 44)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject(ChatFontNormal)
        edit:SetWidth(560)
        edit:SetScript("OnEscapePressed", function() box:Hide() end)
        scroll:SetScrollChild(edit)
        box.edit = edit
        -- The key itself, so a quick Ctrl+C can't copy only the first ones;
        -- each frame too, as the hovers do (Widgets.lua)
        edit:SetScript("OnKeyDown", function(_, key)
            if key == "LCTRL" or key == "RCTRL" then Fill(true) end
        end)
        box:SetScript("OnUpdate", function() Fill(IsControlKeyDown() and true or false) end)
        box:SetScript("OnHide", function() box.full, box.preview, box.showsFull = nil, nil, nil edit:SetText("") end)
        box.close = UI.Button(box, "Close", 100, 24, function() box:Hide() end)
        box.close:SetPoint("BOTTOMRIGHT", -14, 12)
    end
    box.hint:SetShown(count > 0)
    if count == 0 then
        -- Said here: a notice behind Settings looked like nothing happened
        -- (user, 2026-12-28)
        box.full, box.preview, box.showsFull = nil, nil, nil
        box.edit:SetText("")
        box.title:SetText(dates and ("No records, " .. dates) or "No records yet")
        box:Show()
        return
    end
    box.title:SetText(string.format("Export: %s %s%s", BreakUpLargeNumbers(count),
        count == 1 and "record" or "records", dates and (", " .. dates) or ""))
    box.full, box.preview, box.showsFull = text, Preview(text, count), nil
    box:Show()
    Fill(false)
end

-- Settings > History > Export to a spreadsheet. from, to: the dates picked
-- under its button, nil for all (user, 2026-12-28: "just in case this list
-- gets really large").
function addon:ShowExport(from, to)
    addon:RunWork(function()
        local text, count = addon:ExportCsv(from, to)
        ShowBox(text, count, from and addon:DateRangeText(from, to))
    end, nil, nil, "export", true)
end

_G.Goldsmith = addon
