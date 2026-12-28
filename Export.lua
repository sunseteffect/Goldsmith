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

-- The CSV text, newest first
function addon:ExportCsv()
    local lines = { "date,type,item,quantity,gold,cost,profit,profession,character,note" }
    local entries = addon.ledger:getAll()
    for i = #entries, 1, -1 do
        local e = entries[i]
        local kind = e.type == "REVENUE" and "sale" or (e.kind == "DEPOSIT" and "deposit" or "purchase")
        local gold = e.totalCopper
        local cost = e.type == "REVENUE" and e.costBasis or nil
        local profit = (e.type == "REVENUE" and cost) and (gold - cost) or nil
        local note = e.vendor and "vendor" or (e.trade and "trade" or "")
        table.insert(lines, table.concat({
            Csv(date("%Y-%m-%d %H:%M", e.timestamp or 0)), kind, Csv(e.item), Csv(e.quantity),
            Gold(gold), Gold(cost), Gold(profit), Csv(e.profession), Csv(e.character), note,
        }, ","))
        if i % 200 == 0 then addon:Yield() end
    end
    return table.concat(lines, "\n"), #lines - 1
end

local box
local function ShowBox(text, count)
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
            .. addon:Colorize("All in one column in Excel? Select column A, then Data > Text to Columns > Delimited > Comma.", "warning"))
        local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 14, -68)
        scroll:SetPoint("BOTTOMRIGHT", -34, 44)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject(ChatFontNormal)
        edit:SetWidth(560)
        edit:SetScript("OnEscapePressed", function() box:Hide() end)
        scroll:SetScrollChild(edit)
        box.edit = edit
        box.close = UI.Button(box, "Close", 100, 24, function() box:Hide() end)
        box.close:SetPoint("BOTTOMRIGHT", -14, 12)
    end
    box.title:SetText(string.format("Export: %d records", count))
    box.edit:SetText(text)
    box:Show()
    box.edit:SetFocus()
    box.edit:HighlightText()
end

-- Settings > History > Export to a spreadsheet
function addon:ShowExport()
    addon:RunWork(function()
        local text, count = addon:ExportCsv()
        ShowBox(text, count)
    end, nil, nil, "export", true)
end

_G.Goldsmith = addon
