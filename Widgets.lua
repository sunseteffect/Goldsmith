local addon = _G.Goldsmith or {}

-- Widgets
--
-- The parts every v2 screen is built from, all styled from the theme
-- (Theme.lua). Screens use these instead of Blizzard templates so the look
-- stays consistent and can be swapped in one place.

local UI = {}
-- Lists whose size changed while the window was being resized
UI.resized = setmetatable({}, { __mode = "k" })
-- Every list, to check once the window is let go
UI.lists = setmetatable({}, { __mode = "k" })
-- While the window is dragged, each list is cut off at its own edge: its
-- columns are laid out again only when you let go (every frame lagged), so
-- dragged narrower they ran out past the window (user, 2026-11-13: "not
-- polished"). Clipping costs nothing a frame.
local function ClipLists(on)
    for list in pairs(UI.lists) do
        if list.SetClipsChildren then list:SetClipsChildren(on) end
    end
end
function UI.BeginSizing()
    UI.sizing = true
    ClipLists(true)
end
-- The size can land after you let go: a list laid out then still had the
-- wide width, and kept every column past the window's edge (user,
-- 2026-11-13, dragged narrow with all columns ticked). A frame later,
-- each shown list whose width isn't what it was laid out for is laid out
-- again.
local function RecheckLists()
    for list in pairs(UI.lists) do
        if list:WidthChanged() then list:Update() end
    end
end
function UI.EndSizing()
    UI.sizing = nil
    ClipLists(false)
    for list in pairs(UI.resized) do
        UI.resized[list] = nil
        list:Update()
    end
    C_Timer.After(0, RecheckLists)
    C_Timer.After(0.2, RecheckLists)
end
addon.UI = UI

-- World of Warcraft theme: a box inside the window edged like the
-- Collections window's tiles: a black outline round a thin grey line, and
-- a soft shadow under the top edge (user, 2026-10-31: the tooltip edge
-- looked harder than those). Made once; UI.Style restyles a box often.
-- Rounded corners (user, 2026-10-31) from Media\CornerLine and
-- CornerShadow (Tools\MakeCorners.lua makes them), RADIUS matching; the
-- straight lines run between them. The box's border color goes to the
-- line, so SetBackdropBorderColor is taken over.
local BEVEL_SHADE = 8
local BEVEL_RADIUS = 5
local CORNER_LINE = "Interface\\AddOns\\Goldsmith\\Media\\CornerLine"
local CORNER_SHADOW = "Interface\\AddOns\\Goldsmith\\Media\\CornerShadow"
-- Corner, x and y outward, texture flips
local BEVEL_CORNERS = {
    { "TOPLEFT", -1, 1, 0, 1, 0, 1 }, { "TOPRIGHT", 1, 1, 1, 0, 0, 1 },
    { "BOTTOMLEFT", -1, -1, 0, 1, 1, 0 }, { "BOTTOMRIGHT", 1, -1, 1, 0, 1, 0 },
}
local function GameBevel(frame)
    if frame.gameBevel then return end
    frame.gameBevel = {}
    local tinted = frame.gameBevel
    local R = BEVEL_RADIUS
    -- out = 0: the line on the box's edge; out = 1: the black outline
    -- a pixel outside it
    local function Side(out, horizontal, edge)
        local line = frame:CreateTexture(nil, "BORDER")
        line:SetColorTexture(1, 1, 1)
        if horizontal then
            local y = edge == "TOP" and out or -out
            line:SetPoint(edge .. "LEFT", frame, edge .. "LEFT", R, y)
            line:SetPoint(edge .. "RIGHT", frame, edge .. "RIGHT", -R, y)
            line:SetHeight(1)
        else
            local x = edge == "LEFT" and -out or out
            line:SetPoint("TOP" .. edge, frame, "TOP" .. edge, x, -R)
            line:SetPoint("BOTTOM" .. edge, frame, "BOTTOM" .. edge, x, R)
            line:SetWidth(1)
        end
        return line
    end
    for _, s in ipairs({ { true, "TOP" }, { true, "BOTTOM" }, { false, "LEFT" }, { false, "RIGHT" } }) do
        tinted[#tinted + 1] = Side(0, s[1], s[2])
        Side(1, s[1], s[2]):SetVertexColor(0, 0, 0, 0.9)
    end
    for _, c in ipairs(BEVEL_CORNERS) do
        for _, file in ipairs({ CORNER_LINE, CORNER_SHADOW }) do
            local corner = frame:CreateTexture(nil, "BORDER")
            corner:SetTexture(file)
            corner:SetTexCoord(c[4], c[5], c[6], c[7])
            corner:SetSize(8, 8)
            corner:SetPoint(c[1], frame, c[1], c[2], c[3])
            if file == CORNER_LINE then tinted[#tinted + 1] = corner else corner:SetVertexColor(0, 0, 0, 0.9) end
        end
    end
    local shade = frame:CreateTexture(nil, "BORDER")
    shade:SetTexture(addon.theme.texture)
    shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.45))
    shade:SetPoint("TOPLEFT", 2, -1)
    shade:SetPoint("TOPRIGHT", -2, -1)
    shade:SetHeight(BEVEL_SHADE)
    function frame:SetBackdropBorderColor(r, g, b, a)
        self.gameBorderColor = { r, g, b, a or 1 }
        for _, t in ipairs(tinted) do t:SetVertexColor(r, g, b, a or 1) end
    end
    function frame:GetBackdropBorderColor()
        return unpack(self.gameBorderColor or { 1, 1, 1, 1 })
    end
end

-- Flat background and 1px border in theme colors
function UI.Style(frame, bg, border)
    -- A button drawn with the game's art (World of Warcraft theme) keeps it
    if frame.gameArt then return end
    if not frame.SetBackdrop then
        Mixin(frame, BackdropTemplateMixin)
        frame:HookScript("OnSizeChanged", frame.OnBackdropSizeChanged)
    end
    local theme = addon.theme
    local texture = theme.texture
    -- Panels out in the world (floating, dialog) keep the tooltip edge
    if theme.game and border and bg ~= "floating" and bg ~= "dialog" then
        -- The fill stops inside the line, so its corners stay in the curve
        frame:SetBackdrop({ bgFile = texture, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
        GameBevel(frame)
    elseif theme.edge and border then
        local i = theme.inset
        frame:SetBackdrop({ bgFile = texture, edgeFile = theme.edge, edgeSize = theme.edgeSize,
            insets = { left = i, right = i, top = i, bottom = i } })
    else
        frame:SetBackdrop({ bgFile = texture, edgeFile = border and texture or nil, edgeSize = 1 })
    end
    frame:SetBackdropColor(addon:Color(bg or "panel"))
    if border then
        frame:SetBackdropBorderColor(addon:Color(border))
    end
end

-- The panels by the game's windows (queue, bank, mail, vendor, AH) in the
-- game's looks: the main window's metal frame (ButtonFrameTemplateNoPortrait),
-- not a tooltip's edge (user, 2026-12-14: "the widgets dont match the
-- theme"). Its top is the tall title band, uneven next to the thin sides on
-- a small panel (user, 2026-12-15), so the top is made from the bottom's
-- pieces turned upside down: the same metal on every side. GenericMetal,
-- tried in between, was thin and stuck out at the corners (user,
-- 2026-12-18). Faction looks tint it as they tint the window. Call after
-- UI.Style; the panel's title goes at panel.titleY, its content from 30
-- down as before. Without the game's frame art the tooltip edge stays.
local GAME_FRAME_LAYOUT = "ButtonFrameTemplateNoPortrait"
local GAME_FRAME_PIECES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge" }
-- The fill's insets inside the metal, and the title line: with the flat
-- top, and with the title band when the top can't be flattened
local FLAT_TOP = { titleY = -10, insets = { left = 6, right = 2, top = 3, bottom = 3 } }
local BAND_TOP = { titleY = -6, insets = { left = 6, right = 2, top = 21, bottom = 3 } }

-- Each edge pinned between its two corners, so it's exactly as long as
-- the panel (side bars stuck out above and below short panels, user,
-- 2026-12-18)
local EDGE_PINS = {
    { "LeftEdge", "TOPLEFT", "TopLeftCorner", "BOTTOMLEFT", "BOTTOMLEFT", "BottomLeftCorner", "TOPLEFT" },
    { "RightEdge", "TOPRIGHT", "TopRightCorner", "BOTTOMRIGHT", "BOTTOMRIGHT", "BottomRightCorner", "TOPRIGHT" },
    { "TopEdge", "TOPLEFT", "TopLeftCorner", "TOPRIGHT", "TOPRIGHT", "TopRightCorner", "TOPLEFT" },
    { "BottomEdge", "BOTTOMLEFT", "BottomLeftCorner", "BOTTOMRIGHT", "BOTTOMRIGHT", "BottomRightCorner", "BOTTOMLEFT" },
}
local function PinEdges(art)
    for _, pin in ipairs(EDGE_PINS) do
        local edge, from, to = art[pin[1]], art[pin[3]], art[pin[6]]
        if edge and from and to then
            edge:ClearAllPoints()
            edge:SetPoint(pin[2], from, pin[4])
            edge:SetPoint(pin[5], to, pin[7])
        end
    end
end

-- The top corners and edge made from the bottom ones, upside down, at the
-- bottom corners' offsets mirrored. false (nothing changed) when the game
-- can't say which art the bottom uses.
local FLIPS = { { "TopLeftCorner", "BottomLeftCorner" }, { "TopRightCorner", "BottomRightCorner" },
    { "TopEdge", "BottomEdge" } }
local function FlattenTop(art)
    for _, flip in ipairs(FLIPS) do
        local top, bottom = art[flip[1]], art[flip[2]]
        if not (top and bottom and bottom.GetAtlas and bottom:GetAtlas() and bottom:GetNumPoints() > 0) then
            return false
        end
    end
    for _, flip in ipairs(FLIPS) do
        local top, bottom = art[flip[1]], art[flip[2]]
        top:SetAtlas(bottom:GetAtlas(), true)
        top:SetHorizTile(false)
        top:SetVertTile(false)
        local ulx, uly, _, _, _, _, lrx, lry = top:GetTexCoord()
        top:SetTexCoord(ulx, lrx, lry, uly)
        if flip[1] ~= "TopEdge" then
            local point, relativeTo, relativePoint, x, y = bottom:GetPoint(1)
            top:ClearAllPoints()
            top:SetPoint((point:gsub("BOTTOM", "TOP")), relativeTo, (relativePoint:gsub("BOTTOM", "TOP")), x, -y)
        end
    end
    return true
end

-- A corner's art is taller than half a short panel: its side hung out past
-- the other end (user's screen, 2026-12-28: the buy list with one line).
-- Each corner gets half the height at most, its inner end cut off.
local CORNERS = { TopLeftCorner = true, TopRightCorner = true, BottomLeftCorner = false, BottomRightCorner = false }
local function CropCorners(panel, art)
    local pieces = {}
    for name, isTop in pairs(CORNERS) do
        local piece = art[name]
        local height = piece and piece.GetTexCoord and piece:GetHeight() or 0
        if height > 0 then
            local _, _, _, _, y = piece:GetPoint(1)
            local ulx, uly, _, lly, urx = piece:GetTexCoord()
            if not (ulx and uly and lly and urx) then return end
            table.insert(pieces, { art = piece, top = isTop, height = height, out = math.abs(y or 0),
                left = ulx, right = urx, from = uly, to = lly })
        end
    end
    local function Fit()
        local room = panel:GetHeight() or 0
        if room <= 0 then return end
        for _, c in ipairs(pieces) do
            local height = math.min(c.height, math.max(1, room / 2 + c.out))
            if height ~= c.now then
                c.now = height
                local cut = (c.to - c.from) * (1 - height / c.height)
                c.art:SetHeight(height)
                if c.top then
                    c.art:SetTexCoord(c.left, c.right, c.from, c.to - cut)
                else
                    c.art:SetTexCoord(c.left, c.right, c.from + cut, c.to)
                end
            end
        end
    end
    panel:HookScript("OnSizeChanged", Fit)
    Fit()
end

function UI.GameFrame(panel)
    panel.titleY = -10
    if not addon.theme.game or panel.gameFrame then return end
    local util = NineSliceUtil
    if not (util and util.ApplyLayoutByName and util.GetLayout and util.GetLayout(GAME_FRAME_LAYOUT)) then return end
    local ok, art = pcall(CreateFrame, "Frame", nil, panel, "NineSlicePanelTemplate")
    if not (ok and art and pcall(util.ApplyLayoutByName, art, GAME_FRAME_LAYOUT)) then
        if ok and art then art:Hide() end
        return
    end
    local flatOK, flat = pcall(FlattenTop, art)
    local top = flatOK and flat and FLAT_TOP or BAND_TOP
    PinEdges(art)
    local tint = addon.theme.frameTint
    if tint then
        for _, name in ipairs(GAME_FRAME_PIECES) do
            local piece = art[name]
            if piece and piece.SetVertexColor then piece:SetVertexColor(tint[1], tint[2], tint[3]) end
        end
    end
    art:SetAllPoints()
    pcall(CropCorners, panel, art)
    -- Behind the panel: the title is the panel's own text, and the frame's
    -- art would cover it from in front
    if panel:GetFrameLevel() < 1 then panel:SetFrameLevel(1) end
    art:SetFrameLevel(panel:GetFrameLevel() - 1)
    art:EnableMouse(false)
    -- The fill inside the metal
    panel:SetBackdrop({ bgFile = addon.theme.texture, insets = top.insets })
    panel:SetBackdropColor(addon:Color("floating"))
    panel.gameFrame = art
    panel.titleY = top.titleY
end

-- How far down a small icon or button of this size goes so it's centered
-- on the title line of a panel in the game's frame (user, 2026-12-15: the
-- move icon and > sat low beside the title). nil in Goldsmith's own look,
-- where they keep their spots. Call after the title has its text.
function UI.TitleIconY(panel, size)
    if not (panel.gameFrame and panel.title) then return nil end
    local height = panel.title.GetStringHeight and panel.title:GetStringHeight() or 0
    if height <= 0 then height = 12 end
    return math.floor(-panel.titleY + (height - size) / 2 + 0.5)
end

-- A box: "panel" (default), "header", "highlight" (gold border, for the
-- thing to look at first) or "raised"
local PANEL_STYLES = {
    panel = { "panel", "border" },
    header = { "header", nil },
    highlight = { "highlight", "borderGold" },
    raised = { "panelRaised", "borderStrong" },
}

function UI.Panel(parent, style)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    local s = PANEL_STYLES[style or "panel"]
    UI.Style(frame, s[1], s[2])
    return frame
end

-- "Loading" with moving dots over part of a screen that's still being
-- worked out (see addon:RunWork). It dims what's under it (the old
-- numbers stay visible until the new ones are in) and takes the mouse, so
-- nothing half-loaded gets clicked. One per frame: UI.Loading(frame)
-- makes it the first time and returns the same one after.
local DOT_SECONDS = 0.35
local FADE_SECONDS = 0.15
function UI.Loading(parent)
    if parent.goldsmithLoading then return parent.goldsmithLoading end
    local cover = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    cover:SetAllPoints()
    cover:SetFrameLevel(parent:GetFrameLevel() + 50)
    UI.Style(cover, "window")
    local r, g, b = addon:Color("window")
    cover:SetBackdropColor(r, g, b, 0.8)
    cover:EnableMouse(true)
    local text = UI.Text(cover, "body", "muted", "LEFT")
    -- Anchored left of centre so the dots grow without moving the word
    text:SetPoint("LEFT", cover, "CENTER", -28, 0)
    local dots, elapsed = 1, 0
    local fading -- "in", "out" or nil
    local function Draw() text:SetText("Loading" .. string.rep(".", dots)) end
    cover:SetScript("OnShow", function()
        dots, elapsed = 1, 0
        Draw()
    end)
    cover:SetScript("OnUpdate", function(self, delta)
        elapsed = elapsed + delta
        if elapsed >= DOT_SECONDS then
            elapsed = 0
            dots = dots % 3 + 1
            Draw()
        end
        if fading == "in" then
            local a = math.min(self:GetAlpha() + delta / FADE_SECONDS, 1)
            self:SetAlpha(a)
            if a >= 1 then fading = nil end
        elseif fading == "out" then
            local a = self:GetAlpha() - delta / FADE_SECONDS
            if a <= 0 then
                fading = nil
                self:Hide()
            else
                self:SetAlpha(a)
            end
        end
    end)
    -- Fades in and out rather than popping: a cover that blinked on and
    -- off looked glitchy (user, 2026-10-16)
    function cover:FadeIn()
        if not self:IsShown() then self:SetAlpha(0) self:Show() end
        self:EnableMouse(true)
        fading = "in"
    end
    function cover:FadeOut()
        if not self:IsShown() then return end
        -- Clicks go through to the finished screen while it fades
        self:EnableMouse(false)
        fading = "out"
    end
    Draw()
    cover:Hide()
    parent.goldsmithLoading = cover
    return cover
end

-- A 1px line in a theme color
function UI.Line(parent, colorName)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(addon:Color(colorName or "border"))
    return line
end

-- Text in a theme font; colorName overrides the font's color
function UI.Text(parent, fontName, colorName, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(addon:Font(fontName or "body"))
    if colorName then fs:SetTextColor(addon:Color(colorName)) end
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- Hover explanations. Lines that explain what a number means, how it's
-- worked out or what a click does go through addon:Explain; numbers and
-- warnings are always shown. Explanations show only while Ctrl is held: the
-- hover is redrawn when Ctrl goes down or up, and ends with "Hold Ctrl to
-- explain" when something was left out, so the key is never a secret.
-- (There was a setting to always show them; the user found hovers wordy and
-- that people would turn it off anyway, so it went, 2026-10-08.)
-- Every Goldsmith hover is drawn between UI.BeginTooltip and UI.EndTooltip
-- (the widgets below do it); redraw = function that draws it again.
local tip = { owner = nil, redraw = nil, hidden = false, explained = false }
local modifierWatch -- below

function addon:ExplanationsShown()
    return IsControlKeyDown()
end

-- An explanation line: grey and wrapped unless a color is given. Only for
-- long hovers or ones explaining many numbers: a hover whose explanation is
-- a line or two (a button, a filter, a panel) shows it with AddLine, no
-- Ctrl (user, 2026-12-26: "the control was supposed to be for like the
-- long tooltips"). Right under a "Label   value" line, the label turns gold
-- and the explanation is indented under it, so a keyword is easy to find
-- (user, 2026-12-29: "its kind of mushed together hard to find what you
-- are looking for"). A label already indented (one of a list) stays as is.
-- indent: pixels, to indent it anyway. Older calls pass true there (the
-- wrap, always on): not an indent.
local EXPLAIN_INDENT = 12
local function KeywordAbove(tooltip)
    local name, n = tooltip.GetName and tooltip:GetName(), tooltip.NumLines and tooltip:NumLines() or 0
    if not name or n < 2 then return false end
    local left, right = _G[name .. "TextLeft" .. n], _G[name .. "TextRight" .. n]
    local label = left and left.GetText and left:GetText()
    local value = right and right.IsShown and right:IsShown() and right:GetText()
    if not label or not value or value == "" or label:find("^%s") then return false end
    left:SetTextColor(1, 0.82, 0)
    return true
end
function addon:Explain(tooltip, text, r, g, b, indent)
    if addon:ExplanationsShown() then
        if type(indent) ~= "number" then indent = KeywordAbove(tooltip) and EXPLAIN_INDENT or nil end
        tooltip:AddLine(text, r or 0.6, g or 0.6, b or 0.6, true, indent)
        tip.explained = true
    else
        tip.hidden = true
    end
end

-- Explain for a two-column line: with Ctrl only
function addon:ExplainDouble(tooltip, left, right, lr, lg, lb, rr, rg, rb)
    if addon:ExplanationsShown() then
        tooltip:AddDoubleLine(left, right, lr or 0.6, lg or 0.6, lb or 0.6, rr or 0.6, rg or 0.6, rb or 0.6)
        tip.explained = true
    else
        tip.hidden = true
    end
end

-- The game's own tooltip for an item, beside Goldsmith's hover (like the
-- game's compare tooltip): its armor, stats and level, which Goldsmith's
-- hover leaves out (user, 2026-11-18: Gray Woolen Robe on the Crafts list).
-- Asked for from inside a hover (UI.ItemBeside); shown once that hover is.
local besideTip
local function ShowBeside(owner)
    local itemID = tip.beside
    if not (itemID and owner and owner:IsShown()) then
        if besideTip then besideTip:Hide() end
        return
    end
    if not besideTip then
        besideTip = CreateFrame("GameTooltip", "GoldsmithItemBesideTip", UIParent, "GameTooltipTemplate")
        owner:HookScript("OnHide", function() besideTip:Hide() end)
    end
    besideTip:SetOwner(UIParent, "ANCHOR_NONE")
    if not pcall(besideTip.SetItemByID, besideTip, itemID) or besideTip:NumLines() == 0 then
        besideTip:Hide()
        return
    end
    besideTip:ClearAllPoints()
    -- Left of the hover when it fits there, else right
    local left = owner:GetLeft()
    if left and left > (besideTip:GetWidth() or 0) + 4 then
        besideTip:SetPoint("TOPRIGHT", owner, "TOPLEFT", -2, 0)
    else
        besideTip:SetPoint("TOPLEFT", owner, "TOPRIGHT", 2, 0)
    end
    besideTip:Show()
end

function UI.ItemBeside(itemID)
    if type(itemID) == "number" then tip.beside = itemID end
end

function UI.BeginTooltip(owner, redraw)
    tip.owner, tip.redraw, tip.hidden, tip.explained = owner, redraw, false, false
    tip.beside = nil
    tip.ctrl = IsControlKeyDown()
    modifierWatch:Show()
end

function UI.EndTooltip(tooltip)
    local r, g, b = addon:Color("dim")
    if tip.hidden then
        tooltip:AddLine("Hold Ctrl to explain", r, g, b)
    end
end

-- A table in a hover (GameTooltip only): the game's hover has a left and a
-- right side, so values of different kinds ("846, full in 15h", "+171.44g
-- extra") ended ragged on the right (user, 2026-10-12). Each row's left
-- text is a normal line; its other cells are drawn over it, right-aligned
-- in columns sized to their widest value, and the hover is widened to fit.
--   columns = { "Now", "Full in", ... } (header labels)
--   rows = { { left = text, r, g, b, cells = { [column] = { text, r, g, b } } }
--            or { line = text, r, g, b, wrap = true } (a plain full line) }
-- The header goes on the hover's first line (title = its text).
local TABLE_GAP = 18
local tableCells, tableWidened = {}, false
local measure, titleMeasure

local function ClearTable()
    for _, fs in ipairs(tableCells) do
        fs:Hide()
        fs:ClearAllPoints()
    end
    if tableWidened then
        tableWidened = false
        GameTooltip:SetMinimumWidth(0)
    end
end
GameTooltip:HookScript("OnTooltipCleared", ClearTable)
GameTooltip:HookScript("OnHide", ClearTable)

function UI.TooltipTable(tooltip, title, columns, rows)
    if tooltip ~= GameTooltip then
        -- Not drawable as a table: plain lines
        tooltip:AddLine(title, 1, 1, 1)
        for _, row in ipairs(rows) do tooltip:AddLine(row.left or row.line, row[1], row[2], row[3], row.wrap) end
        return
    end
    measure = measure or UIParent:CreateFontString(nil, "ARTWORK", "GameTooltipText")
    local function Width(text)
        measure:SetText(text or "")
        return measure:GetStringWidth()
    end
    local leftWidth, widths = 0, {}
    -- The columns start past the title too: as the hover's first line it's
    -- in the bigger header font, and "Below" sat on "Cheap materials today"
    -- (user, 2026-12-25)
    titleMeasure = titleMeasure or UIParent:CreateFontString(nil, "ARTWORK", "GameTooltipHeaderText")
    local titleFont = tooltip:NumLines() == 0 and titleMeasure or measure
    titleFont:SetText(title or "")
    leftWidth = titleFont:GetStringWidth()
    for i, label in ipairs(columns) do widths[i] = Width(label) end
    for _, row in ipairs(rows) do
        if row.left then
            leftWidth = math.max(leftWidth, Width(row.left))
            for i, cell in pairs(row.cells or {}) do widths[i] = math.max(widths[i] or 0, Width(cell[1])) end
        end
    end
    -- Each column's right edge, from where the lines start
    local rights, x = {}, leftWidth
    for i = 1, #columns do
        x = x + TABLE_GAP + widths[i]
        rights[i] = x
    end
    local used = 0
    local function Place(line, column, text, r, g, b)
        used = used + 1
        local fs = tableCells[used]
        if not fs then
            fs = GameTooltip:CreateFontString(nil, "ARTWORK", "GameTooltipText")
            tableCells[used] = fs
        end
        fs:SetJustifyH("RIGHT")
        fs:SetText(text)
        fs:SetTextColor(r or 1, g or 1, b or 1)
        fs:ClearAllPoints()
        fs:SetPoint("RIGHT", _G["GameTooltipTextLeft" .. line], "LEFT", rights[column], 0)
        fs:Show()
    end

    tooltip:AddLine(title, 1, 1, 1)
    local mr, mg, mb = addon:Color("muted")
    for i, label in ipairs(columns) do Place(tooltip:NumLines(), i, label, mr, mg, mb) end
    for _, row in ipairs(rows) do
        if row.left then
            tooltip:AddLine(row.left, row[1], row[2], row[3])
            for i, cell in pairs(row.cells or {}) do Place(tooltip:NumLines(), i, cell[1], cell[2], cell[3], cell[4]) end
        else
            tooltip:AddLine(row.line, row[1], row[2], row[3], row.wrap)
        end
    end
    tableWidened = true
    -- The hover's own padding on both sides
    tooltip:SetMinimumWidth(x + 24)
end

-- What an item does, as the game's own tooltip says it. Gear gets the
-- whole tooltip (slot, armor, stats, level), as in your bags: two Forever
-- Golden Scale Gauntlets share a name but not their stats, and only the
-- green Equip line showed (user, 2026-11-24). Anything else gets its green
-- lines ("Use: Drink to increase your primary stat…", "Equip: …"). Kept
-- per item once read. Returns a list of { left, right, color, rightColor }
-- (colors { r, g, b }), or nil (none, or the game hasn't loaded the item
-- yet: it's asked for, so the next hover has it).
local descriptions = {}

local function ReadColor(color)
    if type(color) ~= "table" or (canaccesstable and not canaccesstable(color)) then return nil end
    local r, g, b = color.r, color.g, color.b
    if issecretvalue and (issecretvalue(r) or issecretvalue(g) or issecretvalue(b)) then return nil end
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return nil end
    return { r, g, b }
end

local function IsGreen(color)
    return color ~= nil and color[1] < 0.3 and color[2] > 0.8 and color[3] < 0.3
end

local function ReadText(text)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) or text == "" then return nil end
    return text
end

local function IsGear(itemID)
    local equipLoc = C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(itemID))
    return type(equipLoc) == "string" and equipLoc ~= "" and equipLoc ~= "INVTYPE_NON_EQUIP_IGNORE"
end

function addon:GetItemDescription(itemID)
    if type(itemID) ~= "number" then return nil end
    -- Only found lines are kept: a spell's text can arrive after the item
    if descriptions[itemID] then return descriptions[itemID] end
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
    if C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(itemID) then
        C_Item.RequestLoadItemDataByID(itemID)
        return nil
    end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
    if not ok or type(data) ~= "table" or (canaccesstable and not canaccesstable(data)) then return nil end
    local gear = IsGear(itemID)
    local sellPrice = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.SellPrice
    local lines = {}
    for i, line in ipairs(data.lines or {}) do
        local left, color = ReadText(line.leftText), ReadColor(line.leftColor)
        -- The first line is the name; the sell price isn't the item's
        if i > 1 and left and not (sellPrice and line.type == sellPrice) and not left:find("^Sell Price") then
            if gear then
                table.insert(lines, { left = left, right = ReadText(line.rightText), color = color or { 1, 1, 1 },
                                      rightColor = ReadColor(line.rightColor) or { 1, 1, 1 } })
            elseif IsGreen(color) then
                table.insert(lines, { left = left, color = color })
            end
        end
    end
    if #lines == 0 then return nil end
    descriptions[itemID] = lines
    return lines
end

-- What a click does, at the end of a hover: one line per kind of click,
-- each kind its own color everywhere (theme hint, hintRight, hintShift).
-- Always shown, not behind Ctrl: what you can do should never be hidden,
-- only why the numbers are what they are (2026-10-08). `always` is kept
-- for callers that passed it.
local function Hint(tooltip, text, _, colorName)
    local r, g, b = addon:Color(colorName)
    tooltip:AddLine(text, r, g, b, true)
end

function addon:ClickHint(tooltip, text, always) Hint(tooltip, text, always, "hint") end
function addon:RightClickHint(tooltip, text, always) Hint(tooltip, text, always, "hintRight") end
function addon:ShiftClickHint(tooltip, text, always) Hint(tooltip, text, always, "hintShift") end

-- Adds an item's description lines (in the game's colors, wrapped) to a
-- hover
-- Returns how many lines it added
function addon:AddItemDescription(tooltip, itemID)
    local lines = addon:GetItemDescription(itemID) or {}
    for _, line in ipairs(lines) do
        local c = line.color
        if line.right then
            local rc = line.rightColor
            tooltip:AddDoubleLine(line.left, line.right, c[1], c[2], c[3], rc[1], rc[2], rc[3])
        else
            tooltip:AddLine(line.left, c[1], c[2], c[3], true)
        end
    end
    return #lines
end

-- On Goldsmith's Send to Auctionator buttons while Auctionator isn't
-- installed or turned on (they're greyed out then). No longer a pitch to
-- install it: Buy next does the shopping (user, 2026-10-26)
function addon:AuctionatorPitch(tooltip)
    tooltip:AddLine("Needs the Auctionator addon. Buy next at the AH does the same shopping without it.", 1, 0.82, 0, true)
end

-- A Send to Auctionator button shows only with its setting on
-- (auctionatorButton); the button above it (Craft, Mill) moves down into
-- its place when it's hidden
function addon:PlaceShopButton(shop, above)
    -- In Forever only with Auctionator there (it may not have a Forever
    -- build; stress test, 2026-10-21)
    local show = addon:Setting("auctionatorButton") and (not addon.isForever or addon:HasAuctionator())
    shop:SetShown(show)
    if not above then return end
    above:ClearAllPoints()
    if show then
        above:SetPoint("BOTTOMRIGHT", shop, "TOPRIGHT", 0, 8)
    else
        above:SetPoint("BOTTOMRIGHT", shop, "BOTTOMRIGHT", 0, 0)
    end
end

-- Shift-clicking an item in Goldsmith, like shift-clicking one in your
-- bags: into the chat you're typing in as a link, else into the AH's
-- search (and searched) when the AH is open. Returns true if it went
-- somewhere; the caller does its own thing otherwise (the item's page).
function addon:ShiftClickItem(itemID, name)
    local link = itemID and select(2, C_Item.GetItemInfo(itemID))
    -- Old and newer names of the chat functions
    local chat = (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow())
        or (ChatFrameUtil and ChatFrameUtil.GetActiveWindow and ChatFrameUtil.GetActiveWindow())
    local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
    if chat and link and insert then
        insert(link)
        return true
    end
    local ah = AuctionHouseFrame
    local bar = ah and ah:IsShown() and ah.SearchBar
    name = name or (itemID and C_Item.GetItemNameByID(itemID))
    if bar and bar.SearchBox and name then
        -- The Buy tab, where the search is
        if ah.SetDisplayMode and AuctionHouseFrameDisplayMode then
            pcall(ah.SetDisplayMode, ah, AuctionHouseFrameDisplayMode.Buy)
        end
        bar.SearchBox:SetText(strtrim((name:gsub("|A.-|a", ""))))
        if bar.StartSearch then pcall(bar.StartSearch, bar) end
        return true
    end
    return false
end

-- Ctrl going down or up while a Goldsmith hover shows draws it again. Read
-- each frame rather than from MODIFIER_STATE_CHANGED: the event didn't
-- reach the window's hovers ("Hold Ctrl to explain" did nothing on the gold
-- goal, user 2026-10-11). Runs only while a Goldsmith hover is up: shown
-- by UI.BeginTooltip, hidden once the hover is gone (it ran every frame
-- all session before, code review 2026-10-14).
modifierWatch = CreateFrame("Frame")
modifierWatch:Hide()
modifierWatch:SetScript("OnUpdate", function(self)
    if not tip.redraw or not GameTooltip:IsShown() or GameTooltip:GetOwner() ~= tip.owner then
        self:Hide()
        return
    end
    local ctrl = IsControlKeyDown()
    if ctrl ~= tip.ctrl then
        tip.ctrl = ctrl
        tip.redraw()
    end
end)

-- Hover tooltip. fill(tooltip, frame) adds the lines; nothing shows if it
-- adds none. Hooked, so a widget's own hover effects (e.g. a gold border)
-- keep working; call it once per frame.
-- A dropdown menu (MenuUtil) is open: hovers wait until it closes, so a
-- dropdown's own hover doesn't land on top of its menu (user, 2026-10-10)
local function MenuOpen()
    if not (Menu and Menu.GetManager) then return false end
    local ok, menu = pcall(function() return Menu.GetManager():GetOpenMenu() end)
    return ok and menu ~= nil
end

-- Which side a panel's hover opens on: the right, or the left when there's no
-- room there, as the game then pushes it back over the panel (user, 2026-12-29:
-- the Disenchant button under its own hover, the panel far right)
local HOVER_ROOM = 400
function UI.TooltipSide(frame)
    local left, right = frame:GetLeft(), frame:GetRight()
    if not (left and right) then return "ANCHOR_RIGHT" end
    local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local room = UIParent:GetWidth() - right * scale
    return room < HOVER_ROOM and left * scale > room and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
end

-- anchor: the game's name for one, or UI.TooltipSide
function UI.SetTooltip(frame, fill, anchor)
    local function Draw(self)
        if MenuOpen() then return end
        GameTooltip:SetOwner(self, type(anchor) == "function" and anchor(self) or anchor or "ANCHOR_RIGHT")
        UI.BeginTooltip(self, function() Draw(self) end)
        fill(GameTooltip, self)
        UI.EndTooltip(GameTooltip)
        if GameTooltip:NumLines() > 0 then
            GameTooltip:Show()
        else
            GameTooltip:Hide()
        end
        ShowBeside(GameTooltip)
    end
    frame:HookScript("OnEnter", Draw)
    frame:HookScript("OnLeave", GameTooltip_Hide)
end

-- An item's own tooltip with lines added under it: the game builds such a
-- tooltip again when the item's details arrive late, and on Ctrl or Shift
-- (Pricing.lua), which dropped the added lines (user, 2026-12-29: the buy
-- list's hover without its cost and risk). Call it last in OnEnter; draw()
-- then runs again after each rebuild, while the mouse is on the frame.
local kept, keptDraw, keptLost
local keepWatch = CreateFrame("Frame")
keepWatch:Hide()
GameTooltip:HookScript("OnTooltipCleared", function() keptLost = true end)
keepWatch:SetScript("OnUpdate", function(self)
    if not kept:IsVisible() or not kept:IsMouseOver() then
        kept, keptDraw = nil, nil
        self:Hide()
    elseif keptLost and GameTooltip:IsShown() and GameTooltip:GetOwner() == kept then
        keptLost = false
        keptDraw(kept)
    end
end)
function UI.KeepHover(frame, draw)
    kept, keptDraw, keptLost = frame, draw, false
    keepWatch:Show()
end

-- Puts a panel on the draw layer (strata) above its window's, so the
-- window's buttons, border and close button never show through it when
-- it's dragged over the window. A frame level alone wasn't enough.
local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG" }
function UI.RaiseAbove(panel, window)
    local strata = window:GetFrameStrata()
    for i, s in ipairs(STRATA) do
        if s == strata and STRATA[i + 1] then
            panel:SetFrameStrata(STRATA[i + 1])
            return
        end
    end
end

-- The game's move cursor (four arrows) in a corner of a panel you can
-- drag, so it's plain it moves (user, 2026-10-24). Only a picture: drags
-- on it go to the panel. x, y from the top right (default 6, 6).
function UI.MoveIcon(panel, x, y)
    local icon = panel:CreateTexture(nil, "OVERLAY")
    icon:SetTexture("Interface\\CURSOR\\UI-Cursor-Move")
    icon:SetSize(16, 16)
    icon:SetPoint("TOPRIGHT", -(x or 6), -(y or UI.TitleIconY(panel, 16) or 6))
    icon:SetAlpha(0.8)
    return icon
end

-- A flat button, or the game's red button in the World of Warcraft theme.
-- onClick(self, mouseButton).
local function NoBackdrop() end
function UI.Button(parent, text, width, height, onClick)
    local game = addon.theme.game
    local button = CreateFrame("Button", nil, parent, game and "UIPanelButtonTemplate" or "BackdropTemplate")
    button:SetSize(width or 100, height or 24)
    if game then
        -- Callers that recolor a button's box (the filter chip) leave the
        -- game's art alone
        button.gameArt = true
        button.SetBackdrop, button.SetBackdropColor, button.SetBackdropBorderColor = NoBackdrop, NoBackdrop, NoBackdrop
        -- Alliance: the red buttons in royal blue
        local tint = addon.theme.buttonTint
        if tint then
            addon:TintFrameArt(button, { tint[1], tint[2], tint[3], desaturate = true })
        end
    else
        UI.Style(button, "panelRaised", "borderStrong")
    end
    button.label = UI.Text(button, "button", game and "gold" or "text", "CENTER")
    button.label:SetPoint("LEFT", 8, 0)
    button.label:SetPoint("RIGHT", -8, 0)
    button.label:SetText(text or "")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", onClick)
    -- A greyed-out button still shows its hover, which says why it's off
    -- (WoW skips hover scripts on disabled buttons otherwise)
    button:SetMotionScriptsWhileDisabled(true)
    if game then
        -- The game's buttons: gold text, grey when off, white on hover
        button:HookScript("OnDisable", function(self) self.label:SetTextColor(addon:Color("dim")) end)
        button:HookScript("OnEnable", function(self) self.label:SetTextColor(addon:Color("gold")) end)
        button:HookScript("OnEnter", function(self) if self:IsEnabled() then self.label:SetTextColor(1, 1, 1) end end)
        button:HookScript("OnLeave", function(self) if self:IsEnabled() then self.label:SetTextColor(addon:Color("gold")) end end)
        -- The game's art already greys a button that's off, and the
        -- Goldsmith look's fade on top of it made it near black (the queue
        -- panel's Craft; user, 2026-11-30). An off button here stays at
        -- full strength; the fade comes back once it's on.
        local SetAlpha = button.SetAlpha
        function button:SetAlpha(alpha)
            self.fade = alpha
            SetAlpha(self, self:IsEnabled() and alpha or 1)
        end
        button:HookScript("OnDisable", function(self) SetAlpha(self, 1) end)
        button:HookScript("OnEnable", function(self) SetAlpha(self, self.fade or 1) end)
    else
        button:HookScript("OnEnter", function(self) self:SetBackdropBorderColor(addon:Color("gold")) end)
        button:HookScript("OnLeave", function(self) self:SetBackdropBorderColor(addon:Color("borderStrong")) end)
    end

    -- A new label usually means the button does something else now (Open
    -- Alchemy becomes Craft 1), so an open hover on it is drawn again
    function button:SetLabel(value)
        local changed = self.label:GetText() ~= value
        self.label:SetText(value)
        if changed then UI.RedrawTooltip(self) end
    end
    return button
end

-- Draws the hover again if it's showing for this frame (its content
-- changed while the mouse stayed on it)
function UI.RedrawTooltip(frame)
    if tip.redraw and tip.owner == frame and GameTooltip:IsShown() and GameTooltip:GetOwner() == frame then
        tip.redraw()
    end
end

-- A button that opens a menu, for filters. build(root) fills the menu
-- (MenuUtil's description API); the label shows the current choice.
-- The World of Warcraft theme uses the game's own dropdown (dark box,
-- gold arrow), its menu opening under it as the game's do.
local function GameDropdown(parent, width, build)
    local ok, button = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if not ok or not button then return nil end
    button:SetWidth(width or 100)
    button.gameArt = true
    button.SetBackdrop, button.SetBackdropColor, button.SetBackdropBorderColor = NoBackdrop, NoBackdrop, NoBackdrop
    -- Goldsmith sets the text itself (SetLabel), so the template's own
    -- text, which follows the menu's radio choice, stays hidden
    if button.Text then button.Text:Hide() end
    button.label = UI.Text(button, "body", "text", "LEFT")
    button.label:SetPoint("LEFT", 9, 0)
    button.label:SetPoint("RIGHT", -26, 0)
    button.arrow = UI.Text(button, "small", "muted", "RIGHT")
    button.arrow:Hide()
    button:SetMotionScriptsWhileDisabled(true)
    button:SetupMenu(function(_, root) build(root) end)
    -- The button's hover would sit on top of the menu
    button:HookScript("OnMouseDown", function() GameTooltip:Hide() end)
    function button:SetLabel(value)
        local changed = self.label:GetText() ~= value
        self.label:SetText(value)
        if changed then UI.RedrawTooltip(self) end
    end
    return button
end

function UI.Dropdown(parent, width, build)
    local game = addon.theme.game and GameDropdown(parent, width, build)
    if game then return game end
    local button = UI.Button(parent, "", width, 24, function(self)
        if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
        -- The button's hover would sit on top of the menu
        GameTooltip:Hide()
        MenuUtil.CreateContextMenu(self, function(_, root) build(root) end)
    end)
    button.label:SetJustifyH("LEFT")
    button.arrow = UI.Text(button, "small", "muted", "RIGHT")
    button.arrow:SetPoint("RIGHT", -8, 0)
    button.arrow:SetText("v")
    button.label:SetPoint("RIGHT", button.arrow, "LEFT", -4, 0)
    return button
end

-- A small square button with a short symbol. opts: font (theme font
-- name), hoverColor (theme color, default gold).
function UI.IconButton(parent, size, symbol, tooltipText, onClick, opts)
    opts = opts or {}
    -- World of Warcraft theme: a close is the game's red X, as on the main
    -- window (user, 2026-11-30: "check all widgets make sure they have
    -- matching themes")
    if symbol == "X" and addon.theme.game then
        local ok, close = pcall(CreateFrame, "Button", nil, parent, "UIPanelCloseButtonNoScripts")
        if ok and close then
            close:SetSize(size + 4, size + 4)
            close:SetScript("OnClick", onClick)
            UI.SetTooltip(close, function(tooltip)
                if tooltipText then tooltip:AddLine(tooltipText, 1, 1, 1) end
            end, "ANCHOR_BOTTOM")
            return close
        end
    end
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    button.hover = button:CreateTexture(nil, "BACKGROUND")
    button.hover:SetAllPoints()
    button.hover:SetColorTexture(addon:Color("hover"))
    button.hover:Hide()
    button.label = UI.Text(button, opts.font or "heading", "muted", "CENTER")
    button.label:SetPoint("CENTER", 0, 1)
    button.label:SetText(symbol)
    button:SetScript("OnClick", onClick)
    UI.SetTooltip(button, function(tooltip)
        if tooltipText then tooltip:AddLine(tooltipText, 1, 1, 1) end
    end, "ANCHOR_BOTTOM")
    button:HookScript("OnEnter", function(self)
        self.label:SetTextColor(addon:Color(opts.hoverColor or "gold"))
        self.hover:Show()
    end)
    button:HookScript("OnLeave", function(self)
        self.label:SetTextColor(addon:Color("muted"))
        self.hover:Hide()
    end)
    return button
end

-- Tabs along the top of a screen. tabs = { { key, label } }.
-- onSelect(key) runs when one is clicked; bar:Select(key) marks one.
function UI.TabBar(parent, tabs, onSelect)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(32)
    bar.buttons = {}
    local previous
    for _, tab in ipairs(tabs) do
        local button = CreateFrame("Button", nil, bar)
        button.key = tab.key
        button.label = UI.Text(button, "tab", "muted", "CENTER")
        button.label:SetPoint("CENTER", 0, 1)
        button.label:SetText(tab.label)
        button:SetSize(button.label:GetStringWidth() + 32, 32)
        if previous then
            button:SetPoint("LEFT", previous, "RIGHT", 2, 0)
        else
            button:SetPoint("LEFT", bar, "LEFT", 8, 0)
        end
        button.underline = button:CreateTexture(nil, "ARTWORK")
        button.underline:SetColorTexture(addon:Color("gold"))
        button.underline:SetPoint("BOTTOMLEFT", 6, 0)
        button.underline:SetPoint("BOTTOMRIGHT", -6, 0)
        button.underline:SetHeight(2)
        button:SetScript("OnClick", function() onSelect(tab.key) end)
        button:SetScript("OnEnter", function(self)
            if bar.selected ~= self.key then self.label:SetTextColor(addon:Color("text")) end
        end)
        button:SetScript("OnLeave", function(self)
            if bar.selected ~= self.key then self.label:SetTextColor(addon:Color("muted")) end
        end)
        bar.buttons[tab.key] = button
        previous = button
    end

    function bar:Select(key)
        bar.selected = key
        for k, button in pairs(bar.buttons) do
            button.label:SetTextColor(addon:Color(k == key and "gold" or "muted"))
            button.underline:SetShown(k == key)
        end
    end
    return bar
end

-- A big-number tile: a small label, the number, and a note under it.
-- tile:Set(label, value, valueColor, note, noteColor); tile.tooltip =
-- function(tooltip) adds hover lines.
function UI.StatTile(parent, style)
    local tile = UI.Panel(parent, style)
    tile:SetHeight(76)
    tile.label = UI.Text(tile, "label", "muted")
    tile.label:SetPoint("TOPLEFT", 14, -12)
    tile.value = UI.Text(tile, "big")
    tile.value:SetPoint("TOPLEFT", tile.label, "BOTTOMLEFT", 0, -6)
    tile.note = UI.Text(tile, "small", "muted")
    tile.note:SetPoint("TOPLEFT", tile.value, "BOTTOMLEFT", 0, -4)
    tile.note:SetPoint("RIGHT", tile, "RIGHT", -10, 0)
    -- On the value's line, at the tile's right edge, smaller (the Queue
    -- tile's ROI; user, 2026-12-25: right after the gold it looked off)
    -- Invisible copies of the label and value down the right edge give the
    -- value's line there, whatever the fonts' heights
    local labelSpace = UI.Text(tile, "label")
    labelSpace:SetText(" ")
    labelSpace:SetPoint("TOPRIGHT", -14, -12)
    local valueSpace = UI.Text(tile, "big", nil, "RIGHT")
    valueSpace:SetText("0")
    valueSpace:SetAlpha(0)
    valueSpace:SetPoint("TOPRIGHT", labelSpace, "BOTTOMRIGHT", 0, -6)
    tile.side = UI.Text(tile, "body", "muted", "RIGHT")
    tile.side:SetPoint("BOTTOMRIGHT", valueSpace, "BOTTOMRIGHT", 0, 2)

    function tile:Set(label, value, valueColor, note, noteColor, side, sideColor)
        tile.label:SetText(label and label:upper() or "")
        tile.value:SetText(value or "")
        tile.value:SetTextColor(addon:Color(valueColor or "text"))
        tile.note:SetText(note or "")
        tile.note:SetTextColor(addon:Color(noteColor or "muted"))
        tile.side:SetText(side or "")
        if sideColor then tile.side:SetTextColor(unpack(sideColor)) else tile.side:SetTextColor(addon:Color("muted")) end
    end

    tile:EnableMouse(true)
    UI.SetTooltip(tile, function(tooltip)
        if tile.tooltip then tile.tooltip(tooltip) end
    end)
    return tile
end

-- Charts
--
-- chart:SetData(points), points = { { value, color (theme name, optional),
-- tooltip = function(tooltip) } }. Drawn to fit the chart's size and
-- redrawn when it changes. Values below zero go below a zero line.

local STATUS_BAR = "Interface\\TargetingFrame\\UI-StatusBar"

local function ValueRange(points)
    local maxV, minV = 0, 0
    for _, p in ipairs(points) do
        maxV = math.max(maxV, p.value)
        minV = math.min(minV, p.value)
    end
    local range = maxV - minV
    return minV, range > 0 and range or 1
end

-- An invisible column over each point, for its hover tooltip
local function HoverColumn(chart, i)
    chart.hovers = chart.hovers or {}
    local hover = chart.hovers[i]
    if not hover then
        hover = CreateFrame("Frame", nil, chart)
        hover.highlight = hover:CreateTexture(nil, "BACKGROUND")
        hover.highlight:SetAllPoints()
        hover.highlight:SetColorTexture(addon:Color("hover"))
        hover.highlight:Hide()
        hover:EnableMouse(true)
        local function Draw(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            UI.BeginTooltip(self, function() Draw(self) end)
            self.point.tooltip(GameTooltip)
            UI.EndTooltip(GameTooltip)
            GameTooltip:Show()
        end
        hover:SetScript("OnEnter", function(self)
            self.highlight:Show()
            if self.point and self.point.tooltip then Draw(self) end
        end)
        hover:SetScript("OnLeave", function(self)
            self.highlight:Hide()
            GameTooltip:Hide()
        end)
        chart.hovers[i] = hover
    end
    return hover
end

local function HideFrom(list, first)
    for i = first, #(list or {}) do list[i]:Hide() end
end

function UI.BarChart(parent)
    local chart = CreateFrame("Frame", nil, parent)
    chart.bars = {}
    chart.zero = UI.Line(chart, "borderStrong")
    chart.zero:SetHeight(1)

    function chart:Draw()
        local points = chart.points or {}
        local w, h = chart:GetWidth(), chart:GetHeight()
        local n = #points
        if n == 0 or w <= 0 or h <= 0 then
            HideFrom(chart.bars, 1); HideFrom(chart.hovers, 1)
            chart.zero:Hide()
            return
        end
        local minV, range = ValueRange(points)
        local zeroY = -minV / range * h
        local gap = n > 20 and 2 or 5
        local barWidth = math.max((w - gap * (n - 1)) / n, 1)
        for i, p in ipairs(points) do
            local bar = chart.bars[i]
            if not bar then
                bar = chart:CreateTexture(nil, "ARTWORK")
                chart.bars[i] = bar
            end
            local height = math.abs(p.value) / range * h
            local x = (i - 1) * (barWidth + gap)
            bar:ClearAllPoints()
            if p.value >= 0 then
                bar:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x, zeroY)
            else
                bar:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", x, zeroY)
            end
            bar:SetSize(barWidth, math.max(height, 2))
            local color = p.color or (p.value > 0 and "bar" or p.value < 0 and "loss" or "barEmpty")
            if addon.theme.game then
                -- The game's health bar sheen, tinted. Its shading runs
                -- across a sideways bar: stretched up an upright one it
                -- showed as stripes (user, 2026-10-31), so turned
                bar:SetTexture(STATUS_BAR)
                bar:SetTexCoord(0, 0, 1, 0, 0, 1, 1, 1)
                bar:SetVertexColor(addon:Color(color))
            else
                bar:SetColorTexture(addon:Color(color))
            end
            bar:Show()

            local hover = HoverColumn(chart, i)
            hover.point = p
            hover:ClearAllPoints()
            hover:SetPoint("TOPLEFT", chart, "TOPLEFT", x, 0)
            hover:SetSize(barWidth, h)
            hover:Show()
        end
        HideFrom(chart.bars, n + 1); HideFrom(chart.hovers, n + 1)
        chart.zero:ClearAllPoints()
        chart.zero:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 0, zeroY)
        chart.zero:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", 0, zeroY)
        chart.zero:Show()
    end

    function chart:SetData(points)
        chart.points = points
        chart:Draw()
    end
    chart:SetScript("OnSizeChanged", function() chart:Draw() end)
    return chart
end

-- A line chart. The line is scaled between the lowest and highest values
-- (not from zero), so changes in a large total stay visible.
-- chart:SetData(points, opts): opts.band = { low, high, usual } shades the
-- usual range and marks the usual value (e.g. an item's usual price).
-- opts.goal draws a dashed gold line at that value, labelled opts.goalText
-- (the Overview's gold goal); the scale stretches to fit it.
local GOAL_DASH, GOAL_GAP = 6, 4
function UI.LineChart(parent)
    local chart = CreateFrame("Frame", nil, parent)
    chart.lines, chart.dots, chart.goalDashes = {}, {}, {}
    chart.goalLabel = UI.Text(chart, "label", "gold", "RIGHT")
    chart.goalLabel:Hide()
    chart.bandArea = chart:CreateTexture(nil, "BACKGROUND")
    chart.bandArea:SetColorTexture(addon:Color("band"))
    chart.bandLine = chart:CreateTexture(nil, "BORDER")
    chart.bandLine:SetColorTexture(addon:Color("bandLine"))
    chart.bandLine:SetHeight(1)
    chart.baseline = UI.Line(chart, "borderStrong")
    chart.baseline:SetHeight(1)
    chart.baseline:SetPoint("BOTTOMLEFT")
    chart.baseline:SetPoint("BOTTOMRIGHT")

    function chart:Draw()
        local points = chart.points or {}
        local w, h = chart:GetWidth(), chart:GetHeight()
        local n = #points
        HideFrom(chart.lines, 1); HideFrom(chart.dots, 1); HideFrom(chart.hovers, 1)
        chart.bandArea:Hide(); chart.bandLine:Hide()
        HideFrom(chart.goalDashes, 1); chart.goalLabel:Hide()
        if n == 0 or w <= 0 or h <= 0 then return end

        local minV, maxV = math.huge, -math.huge
        for _, p in ipairs(points) do
            minV, maxV = math.min(minV, p.value), math.max(maxV, p.value)
        end
        local band = chart.band
        if band then
            minV, maxV = math.min(minV, band.low), math.max(maxV, band.high)
        end
        local goal = chart.goal
        if goal then
            minV, maxV = math.min(minV, goal), math.max(maxV, goal)
        end
        local range = maxV - minV
        -- A flat line sits in the middle
        local function Y(v) return range > 0 and ((v - minV) / range * (h - 8) + 4) or h / 2 end

        if band then
            chart.bandArea:ClearAllPoints()
            chart.bandArea:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 0, Y(band.low))
            chart.bandArea:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", 0, Y(band.low))
            chart.bandArea:SetHeight(math.max(Y(band.high) - Y(band.low), 1))
            chart.bandArea:Show()
            if band.usual then
                chart.bandLine:ClearAllPoints()
                chart.bandLine:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 0, Y(band.usual))
                chart.bandLine:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", 0, Y(band.usual))
                chart.bandLine:Show()
            end
        end
        if goal then
            local y = Y(goal)
            local r, g, b = addon:Color("gold")
            local i, x = 0, 0
            while x < w do
                i = i + 1
                local dash = chart.goalDashes[i]
                if not dash then
                    dash = chart:CreateTexture(nil, "BORDER")
                    dash:SetHeight(1)
                    chart.goalDashes[i] = dash
                end
                dash:SetColorTexture(r, g, b, 0.7)
                dash:ClearAllPoints()
                dash:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x, y)
                dash:SetWidth(math.min(GOAL_DASH, w - x))
                dash:Show()
                x = x + GOAL_DASH + GOAL_GAP
            end
            -- Above the line at the right, or below it when at the top
            chart.goalLabel:SetText(chart.goalText or "goal")
            chart.goalLabel:ClearAllPoints()
            if y + 16 > h then
                chart.goalLabel:SetPoint("TOPRIGHT", chart, "BOTTOMRIGHT", 0, y - 3)
            else
                chart.goalLabel:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", 0, y + 3)
            end
            chart.goalLabel:Show()
        end
        local step = n > 1 and w / (n - 1) or 0
        local function X(i) return n > 1 and (i - 1) * step or w / 2 end

        for i, p in ipairs(points) do
            if i > 1 then
                local line = chart.lines[i - 1]
                if not line then
                    line = chart:CreateLine(nil, "ARTWORK")
                    line:SetThickness(2)
                    chart.lines[i - 1] = line
                end
                line:SetColorTexture(addon:Color(p.color or "gold"))
                line:SetStartPoint("BOTTOMLEFT", chart, X(i - 1), Y(points[i - 1].value))
                line:SetEndPoint("BOTTOMLEFT", chart, X(i), Y(p.value))
                line:Show()
            end
            local dot = chart.dots[i]
            if not dot then
                dot = chart:CreateTexture(nil, "OVERLAY")
                dot:SetSize(5, 5)
                chart.dots[i] = dot
            end
            dot:SetColorTexture(addon:Color(p.color or "gold"))
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", chart, "BOTTOMLEFT", X(i), Y(p.value))
            dot:Show()

            local hover = HoverColumn(chart, i)
            hover.point = p
            hover:ClearAllPoints()
            -- Half a step either side of the point, kept inside the chart
            local half = n > 1 and step / 2 or w / 2
            local left, right = math.max(X(i) - half, 0), math.min(X(i) + half, w)
            hover:SetPoint("TOPLEFT", chart, "TOPLEFT", left, 0)
            hover:SetSize(math.max(right - left, 1), h)
            hover:Show()
        end
    end

    function chart:SetData(points, opts)
        chart.points = points
        chart.band = opts and opts.band
        chart.goal, chart.goalText = opts and opts.goal, opts and opts.goalText
        chart:Draw()
    end
    chart:SetScript("OnSizeChanged", function() chart:Draw() end)
    return chart
end

-- A small line of values with no axes or hovers, for a list cell (Cheap
-- materials' trend): spark:SetValues(values, colorName). It doesn't take
-- the mouse, so the row's hover and clicks work through it. Has the
-- methods a list cell needs (SetText and SetTextColor do nothing).
local SPARK_HEIGHT = 14
function UI.Sparkline(parent)
    local spark = CreateFrame("Frame", nil, parent)
    spark:SetHeight(SPARK_HEIGHT)
    spark.lines = {}
    spark.text = UI.Text(spark, "label")
    spark.text:Hide()
    spark.dot = spark:CreateTexture(nil, "OVERLAY")
    spark.dot:SetSize(3, 3)
    function spark:SetText() end
    function spark:SetTextColor() end

    function spark:Draw()
        local values = spark.values or {}
        local w, h = spark:GetWidth(), spark:GetHeight()
        HideFrom(spark.lines, 1)
        spark.dot:Hide()
        local n = #values
        if n < 2 or w <= 0 or h <= 0 then return end
        local minV, maxV = math.huge, -math.huge
        for _, v in ipairs(values) do minV, maxV = math.min(minV, v), math.max(maxV, v) end
        local range = maxV - minV
        local function Y(v) return range > 0 and ((v - minV) / range * (h - 2) + 1) or h / 2 end
        local function X(i) return (i - 1) * w / (n - 1) end
        local r, g, b = addon:Color(spark.color or "muted")
        for i = 2, n do
            local line = spark.lines[i - 1]
            if not line then
                line = spark:CreateLine(nil, "ARTWORK")
                line:SetThickness(1.5)
                spark.lines[i - 1] = line
            end
            line:SetColorTexture(r, g, b)
            line:SetStartPoint("BOTTOMLEFT", spark, X(i - 1), Y(values[i - 1]))
            line:SetEndPoint("BOTTOMLEFT", spark, X(i), Y(values[i]))
            line:Show()
        end
        -- Today's end, so it reads which way it's heading
        spark.dot:SetColorTexture(r, g, b)
        spark.dot:ClearAllPoints()
        spark.dot:SetPoint("CENTER", spark, "BOTTOMLEFT", X(n), Y(values[n]))
        spark.dot:Show()
    end

    function spark:SetValues(values, color)
        spark.values, spark.color = values, color
        spark:Draw()
    end
    spark:SetScript("OnSizeChanged", function() spark:Draw() end)
    return spark
end

-- World of Warcraft theme: switches and toggles drawn as the game's
-- options slider, its knob at one end, the groove gold when on (user,
-- 2026-10-31: keep toggles, in the game's look; the game itself only has
-- checkboxes)
local SLIDER_TRACK = {
    bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
    edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
    tile = true, tileSize = 8, edgeSize = 8,
    insets = { left = 3, right = 3, top = 6, bottom = 6 },
}
local SLIDER_KNOB = "Interface\\Buttons\\UI-SliderBar-Button-Horizontal"

local function GameSwitchArt(track, knob)
    track:SetBackdrop(SLIDER_TRACK)
    track.gameArt = true -- UI.Style leaves it
    track.fill = track:CreateTexture(nil, "ARTWORK")
    track.fill:SetPoint("TOPLEFT", 3, -6)
    track.fill:SetPoint("BOTTOMRIGHT", -3, 6)
    local r, g, b = addon:Color("gold")
    track.fill:SetColorTexture(r, g, b, 0.7)
    knob:SetTexture(SLIDER_KNOB)
    knob:SetSize(32, 32)
end

local function GameSwitchState(track, knob, on)
    track.fill:SetShown(on)
    knob:SetDesaturated(not on)
    knob:ClearAllPoints()
    knob:SetPoint("CENTER", track, on and "RIGHT" or "LEFT", on and -6 or 6, 0)
end

-- An on/off switch with a label, for view options that are remembered
-- (e.g. Crafts' Concentration). switch:SetOn(on) shows the state;
-- onToggle(newState) runs when it's clicked.
function UI.Switch(parent, text, onToggle)
    local switch = CreateFrame("Button", nil, parent, "BackdropTemplate")
    switch:SetHeight(26)
    switch.track = CreateFrame("Frame", nil, switch, "BackdropTemplate")
    switch.track:SetSize(28, 14)
    switch.track:SetPoint("LEFT", 8, 0)
    switch.knob = switch.track:CreateTexture(nil, "OVERLAY")
    switch.knob:SetSize(10, 10)
    switch.label = UI.Text(switch, "small", "text")
    switch.label:SetPoint("LEFT", switch.track, "RIGHT", 8, 0)
    switch.label:SetText(text)
    local game = addon.theme.game
    if game then
        switch.track:SetSize(36, 17)
        GameSwitchArt(switch.track, switch.knob)
    end
    switch:SetWidth(8 + switch.track:GetWidth() + 8 + switch.label:GetStringWidth() + 12)

    function switch:SetOn(on)
        switch.on = on and true or false
        UI.Style(switch, on and "highlight" or "panelRaised", on and "borderGold" or "borderStrong")
        switch.label:SetTextColor(addon:Color(on and "gold" or "text"))
        if game then
            GameSwitchState(switch.track, switch.knob, switch.on)
            return
        end
        UI.Style(switch.track, on and "gold" or "barEmpty")
        switch.knob:SetColorTexture(addon:Color("window"))
        switch.knob:ClearAllPoints()
        switch.knob:SetPoint(on and "RIGHT" or "LEFT", switch.track, on and "RIGHT" or "LEFT", on and -2 or 2, 0)
    end
    switch:SetScript("OnClick", function() onToggle(not switch.on) end)
    switch:HookScript("OnEnter", function(self) self:SetBackdropBorderColor(addon:Color("gold")) end)
    switch:HookScript("OnLeave", function(self)
        self:SetBackdropBorderColor(addon:Color(self.on and "borderGold" or "borderStrong"))
    end)
    switch:SetOn(false)
    return switch
end

-- An on/off toggle for settings (user, 2026-10-25: toggles over
-- checkboxes): a track with a knob, gold when on, and On or Off beside it.
-- toggle:SetOn(on) shows the state; toggle:SetUsable(false) greys it out
-- and ignores clicks; onToggle(newState) runs when it's clicked.
-- A pill button that stays picked: History's type filter, the item page's
-- Your activity / Craft it into. chip:SetText changes its words and width.
function UI.Chip(parent, text, onClick)
    local chip = CreateFrame("Button", nil, parent, "BackdropTemplate")
    chip.label = UI.Text(chip, "small", "text", "CENTER")
    chip.label:SetPoint("CENTER")
    function chip:SetText(t)
        chip.label:SetText(t)
        chip:SetSize(chip.label:GetStringWidth() + 24, 24)
    end
    chip:SetText(text)
    chip:SetScript("OnClick", onClick)
    function chip:SetSelected(selected)
        chip.selected = selected
        UI.Style(chip, selected and "highlight" or "panelRaised", selected and "borderGold" or "borderStrong")
        chip.label:SetTextColor(addon:Color(selected and "gold" or "text"))
    end
    chip:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(addon:Color("gold")) end)
    chip:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(addon:Color(self.selected and "borderGold" or "borderStrong"))
    end)
    chip:SetSelected(false)
    return chip
end

function UI.Toggle(parent, onToggle)
    local toggle = CreateFrame("Button", nil, parent)
    toggle:SetSize(76, 24)
    toggle.track = CreateFrame("Frame", nil, toggle, "BackdropTemplate")
    toggle.track:SetSize(40, 20)
    toggle.track:SetPoint("RIGHT", 0, 0)
    toggle.knob = toggle.track:CreateTexture(nil, "OVERLAY")
    toggle.knob:SetSize(14, 14)
    toggle.state = UI.Text(toggle, "small", "muted", "RIGHT")
    toggle.state:SetPoint("RIGHT", toggle.track, "LEFT", -8, 0)
    toggle.usable = true
    local game = addon.theme.game
    if game then
        toggle.track:SetHeight(17)
        GameSwitchArt(toggle.track, toggle.knob)
    end

    function toggle:SetOn(on)
        self.on = on and true or false
        self.state:SetText(self.on and "On" or "Off")
        self.state:SetTextColor(addon:Color(self.on and "gold" or "muted"))
        if game then
            GameSwitchState(self.track, self.knob, self.on)
            return
        end
        UI.Style(self.track, self.on and "gold" or "barEmpty", self.on and "gold" or "borderStrong")
        self.knob:SetColorTexture(addon:Color(self.on and "window" or "muted"))
        self.knob:ClearAllPoints()
        self.knob:SetPoint(self.on and "RIGHT" or "LEFT", self.on and -3 or 3, 0)
    end
    function toggle:SetUsable(usable)
        self.usable = usable and true or false
        self:SetAlpha(self.usable and 1 or 0.4)
    end
    toggle:SetScript("OnClick", function(self)
        if self.usable then onToggle(not self.on) end
    end)
    toggle:HookScript("OnEnter", function(self)
        if self.usable then self.track:SetBackdropBorderColor(addon:Color("text")) end
    end)
    toggle:HookScript("OnLeave", function(self)
        self.track:SetBackdropBorderColor(addon:Color(self.on and "gold" or "borderStrong"))
    end)
    toggle:SetOn(false)
    return toggle
end

-- The game's checkbox (World of Warcraft theme). Like Goldsmith's own, a
-- click only asks: onToggle decides and calls SetChecked.
local function GameCheckbox(parent, text, onToggle)
    local ok, check = pcall(CreateFrame, "CheckButton", nil, parent, "UICheckButtonTemplate")
    if not ok or not check then return nil end
    check:SetSize(24, 24)
    if check.Text then check.Text:SetText("") end
    check.label = UI.Text(check, "small", "text")
    check.label:SetPoint("LEFT", check, "LEFT", 26, 0)
    check.label:SetText(text)
    -- As wide as box and label, as Goldsmith's own is, so the label clicks
    -- too: anchored by its right edge the label hung outside the panel
    -- (user, 2026-10-31). The game's art stays a box on the left.
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture",
                           "GetCheckedTexture", "GetDisabledCheckedTexture" }) do
        local art = check[get] and check[get](check)
        if art then
            art:ClearAllPoints()
            art:SetPoint("LEFT", check, "LEFT", 0, 0)
            art:SetSize(24, 24)
        end
    end
    check:SetWidth(26 + check.label:GetStringWidth() + 4)
    local SetChecked = check.SetChecked
    function check:SetChecked(checked)
        self.checked = checked and true or false
        SetChecked(self, self.checked)
    end
    check:SetScript("OnClick", function(self)
        -- The game flips the box on click: put it back until onToggle says
        local want = not self.checked
        SetChecked(self, self.checked)
        onToggle(want)
    end)
    check:SetChecked(false)
    return check
end

-- A checkbox with a label. box:SetChecked(checked); onToggle(newState).
function UI.Checkbox(parent, text, onToggle)
    local game = addon.theme.game and GameCheckbox(parent, text, onToggle)
    if game then return game end
    local check = CreateFrame("Button", nil, parent)
    check:SetHeight(24)
    check.box = UI.Panel(check, "raised")
    check.box:SetSize(14, 14)
    check.box:SetPoint("LEFT", 0, 0)
    check.mark = check.box:CreateTexture(nil, "OVERLAY")
    check.mark:SetSize(8, 8)
    check.mark:SetPoint("CENTER")
    check.mark:SetColorTexture(addon:Color("gold"))
    check.label = UI.Text(check, "small", "text")
    check.label:SetPoint("LEFT", check.box, "RIGHT", 7, 0)
    check.label:SetText(text)
    check:SetWidth(14 + 7 + check.label:GetStringWidth() + 4)

    function check:SetChecked(checked)
        check.checked = checked and true or false
        check.mark:SetShown(check.checked)
    end
    check:SetScript("OnClick", function() onToggle(not check.checked) end)
    check:SetScript("OnEnter", function() check.box:SetBackdropBorderColor(addon:Color("gold")) end)
    check:SetScript("OnLeave", function() check.box:SetBackdropBorderColor(addon:Color("borderStrong")) end)
    check:SetChecked(false)
    return check
end

-- A box for typing a whole number. onChange(number or nil) runs as it's
-- typed; Enter and Escape stop typing.
-- A box to type in: the game's input box in the World of Warcraft theme,
-- as its search boxes are (user, 2026-11-30: "check all widgets make sure
-- they have matching themes"), else a Goldsmith box. Border colour calls
-- (focus) do nothing on the game's.
function UI.EditBox(parent, width, height)
    local game = addon.theme.game
    local box = CreateFrame("EditBox", nil, parent, game and "InputBoxTemplate" or "BackdropTemplate")
    if game then
        -- The template's left edge art sits a few pixels outside the box
        box:SetSize(width - 6, 20)
        box.gameArt = true
        box.SetBackdrop, box.SetBackdropColor, box.SetBackdropBorderColor = NoBackdrop, NoBackdrop, NoBackdrop
        box:SetTextInsets(0, 4, 0, 0)
    else
        box:SetSize(width, height or 24)
        UI.Style(box, "panelRaised", "borderStrong")
        box:SetTextInsets(8, 8, 0, 0)
    end
    box:SetFontObject(addon:Font("body"))
    box:SetAutoFocus(false)
    return box
end

function UI.NumberBox(parent, width, onChange)
    local box = UI.EditBox(parent, width, 24)
    box:SetJustifyH("RIGHT")
    box:SetNumeric(true)
    box:SetMaxLetters(6)
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput then onChange(tonumber(self:GetText())) end
    end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    -- Clicking in selects the whole number, so typing replaces it (1 then 2
    -- gives 2, not 12). Again next frame: the click that gave focus can
    -- move the cursor after this runs.
    box:SetScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(addon:Color("gold"))
        self:HighlightText()
        C_Timer.After(0, function() if self:HasFocus() then self:HighlightText() end end)
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(addon:Color("borderStrong"))
        self:HighlightText(0, 0)
    end)
    return box
end

-- The game's search box (World of Warcraft theme): magnifier, grey hint,
-- its own clear button. Goldsmith's handlers are added to the template's.
local function GameSearchBox(parent, width, hint, onChange)
    local ok, box = pcall(CreateFrame, "EditBox", nil, parent, "SearchBoxTemplate")
    if not ok or not box then return nil end
    -- The template's left edge art sits a few pixels outside the box
    box:SetSize(width - 6, 20)
    box:SetAutoFocus(false)
    box:SetMaxLetters(60)
    if box.Instructions then box.Instructions:SetText(hint) end
    box:HookScript("OnTextChanged", function(self, userInput)
        if userInput then onChange(self:GetText()) end
    end)
    box:HookScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:HookScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        onChange("")
    end)
    if box.clearButton then box.clearButton:HookScript("OnClick", function() onChange("") end) end
    return box
end

-- A search box with a hint shown while it's empty. onChange(text) runs as
-- it's typed; Escape clears it.
function UI.SearchBox(parent, width, hint, onChange)
    local game = addon.theme.game and GameSearchBox(parent, width, hint, onChange)
    if game then return game end
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(width, 24)
    UI.Style(box, "panelRaised", "borderStrong")
    box:SetFontObject(addon:Font("body"))
    box:SetTextInsets(26, 24, 0, 0)
    box:SetAutoFocus(false)
    box:SetMaxLetters(60)
    -- The game's magnifier, so it reads as a search at a glance
    box.icon = box:CreateTexture(nil, "OVERLAY")
    box.icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    box.icon:SetSize(14, 14)
    box.icon:SetPoint("LEFT", 8, -1)
    box.icon:SetVertexColor(addon:Color("muted"))
    box.hint = UI.Text(box, "small", "dim")
    box.hint:SetPoint("LEFT", 26, 0)
    box.hint:SetText(hint)
    box.clear = UI.IconButton(box, 20, "x", "Clear", function()
        box:SetText("")
        box:ClearFocus()
        onChange("")
    end, { font = "small" })
    box.clear:SetPoint("RIGHT", -2, 0)

    local function Update()
        local empty = box:GetText() == ""
        box.hint:SetShown(empty and not box:HasFocus())
        box.clear:SetShown(not empty)
    end
    box:SetScript("OnTextChanged", function(self, userInput)
        Update()
        if userInput then onChange(self:GetText()) end
    end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        onChange("")
    end)
    box:SetScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(addon:Color("gold"))
        Update()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(addon:Color("borderStrong"))
        Update()
    end)
    Update()
    return box
end

-- Dates: a day as "YYYY-MM-DD", in local time (what date() gives)
local MONTHS = { "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec" }

local function DayParts(day)
    local y, m, d = day:match("^(%d+)%-(%d+)%-(%d+)$")
    return tonumber(y), tonumber(m), tonumber(d)
end

-- Midday, so a daylight-saving change can't move it to another day
local function DayNoon(day)
    local y, m, d = DayParts(day)
    return time({ year = y, month = m, day = d, hour = 12 })
end

function addon:DayStart(day)
    local y, m, d = DayParts(day)
    return time({ year = y, month = m, day = d, hour = 0 })
end

function addon:DayAdd(day, n)
    local y, m, d = DayParts(day)
    return date("%Y-%m-%d", time({ year = y, month = m, day = d + n, hour = 12 }))
end

local function DaysBetween(a, b)
    return math.floor((DayNoon(b) - DayNoon(a)) / 86400 + 0.5)
end

local function Today() return date("%Y-%m-%d") end

-- "Dec 23", or "Dec 23, 2025" when it isn't this year
local function ShortDate(day, withYear)
    local y, m, d = DayParts(day)
    local text = date("%b", DayNoon(day)) .. " " .. d
    if withYear or y ~= tonumber(date("%Y")) then text = text .. ", " .. y end
    return text
end

-- "Dec 23" or "Dec 20 - Dec 25" (a range's year once, at the end)
function addon:DateRangeText(from, to)
    if not from then return "" end
    if not to or to == from then return ShortDate(from) end
    local fy, ty = DayParts(from), DayParts(to)
    if fy == ty then
        local this = fy == tonumber(date("%Y"))
        local y, m, d = DayParts(from)
        return date("%b", DayNoon(from)) .. " " .. d .. " - " .. ShortDate(to, not this)
    end
    return ShortDate(from, true) .. " - " .. ShortDate(to, true)
end

-- One typed date: 12/23, 12/23/2026, 12/23/26, 2026-12-23, Dec 23,
-- 23 Dec, today, yesterday. A day without a year that hasn't come yet is
-- last year's. nil if it isn't a date.
local function ParseDay(text)
    text = text:lower():match("^%s*(.-)%s*$")
    if text == "today" then return Today() end
    if text == "yesterday" then return addon:DayAdd(Today(), -1) end
    local y, m, d = text:match("^(%d%d%d%d)%-(%d%d?)%-(%d%d?)$")
    if not y then
        m, d, y = text:match("^(%d%d?)/(%d%d?)/(%d%d%d?%d?)$")
        if y and #y == 2 then y = "20" .. y end
    end
    if not m then m, d = text:match("^(%d%d?)/(%d%d?)$") end
    if not m then
        local name, day = text:match("^(%a+)%.?%s*(%d%d?)$")
        if not name then day, name = text:match("^(%d%d?)%s*(%a+)$") end
        if name then
            for i, month in ipairs(MONTHS) do
                if name:sub(1, 3) == month then m, d = i, day end
            end
        end
    end
    m, d, y = tonumber(m), tonumber(d), tonumber(y)
    if not (m and d) or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
    local guessed = not y
    y = y or tonumber(date("%Y"))
    local day = string.format("%04d-%02d-%02d", y, m, d)
    -- Feb 30 and the like roll over: not a date
    if date("%Y-%m-%d", time({ year = y, month = m, day = d, hour = 12 })) ~= day then return nil end
    if guessed and day > Today() then day = string.format("%04d-%02d-%02d", y - 1, m, d) end
    return day
end

-- A typed date or range ("12/20 - 12/25", "dec 20 to dec 25"): from, to
-- (oldest first), or nil
function addon:ParseDateRange(text)
    if not text or text:match("^%s*$") then return nil end
    local one = ParseDay(text)
    if one then return one, one end
    for _, sep in ipairs({ "%s+to%s+", "%s*\226\128\147%s*", "%s+%-%s+" }) do
        local a, b = text:match("^(.-)" .. sep .. "(.-)$")
        local from, to = a and ParseDay(a), b and ParseDay(b)
        if from and to then
            if to < from then from, to = to, from end
            return from, to
        end
    end
    -- "12/20-12/25": try each dash
    local start = 1
    while true do
        local i = text:find("-", start, true)
        if not i then break end
        local from, to = ParseDay(text:sub(1, i - 1)), ParseDay(text:sub(i + 1))
        if from and to then
            if to < from then from, to = to, from end
            return from, to
        end
        start = i + 1
    end
end

-- A date filter: < [Dec 20 - Dec 25] > (user, 2026-12-25: "pick a date.
-- or pick a date range ... type ... forward or backward one day via arrow
-- plus the calendar picker"). Click the box to type a date or range and
-- open a month calendar under it. In the calendar, one click picks that
-- day; a second click on another day makes the range between them. The
-- arrows move the whole span by its length (a day, or a week for a week).
-- onChange(from, to) with days ("YYYY-MM-DD"), or nil, nil when cleared.
-- picker:SetRange(from, to) shows a range without calling onChange.
local CELL = 26
function UI.DateRange(parent, onChange)
    local picker = CreateFrame("Frame", nil, parent)
    picker:SetSize(206, 24)
    local from, to

    local box = UI.EditBox(picker, 154)
    -- Arrows that look like buttons (user, 2026-12-26: closer, and
    -- clickable-looking): the game's gold page arrows in its look, small
    -- bordered buttons in Goldsmith's
    local game = addon.theme.game
    local function Arrow(direction)
        local button
        if game then
            button = CreateFrame("Button", nil, picker)
            button:SetSize(24, 24)
            local name = direction < 0 and "Prev" or "Next"
            button:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. name .. "Page-Up")
            button:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. name .. "Page-Down")
            button:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. name .. "Page-Disabled")
            button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        else
            button = CreateFrame("Button", nil, picker, "BackdropTemplate")
            button:SetSize(20, 22)
            UI.Style(button, "panelRaised", "borderStrong")
            button.label = UI.Text(button, "body", "text", "CENTER")
            button.label:SetPoint("CENTER", 0, 1)
            button.label:SetText(direction < 0 and "<" or ">")
            button:SetScript("OnEnter", function(self) if self:IsEnabled() then self:SetBackdropBorderColor(addon:Color("gold")) end end)
            button:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(addon:Color("borderStrong")) end)
        end
        button:SetScript("OnClick", function() picker:Step(direction) end)
        return button
    end
    local prev, nextButton = Arrow(-1), Arrow(1)
    prev:SetPoint("LEFT", 0, 0)
    -- 2px tighter each, then the left 2px more to match (user, 2026-12-26)
    box:SetPoint("LEFT", prev, "RIGHT", box.gameArt and 3 or -1, 0)
    nextButton:SetPoint("LEFT", box, "RIGHT", box.gameArt and -1 or 1, 0)
    box:SetJustifyH("CENTER")
    box:SetMaxLetters(40)
    box.hint = UI.Text(box, "small", "dim", "CENTER")
    box.hint:SetPoint("CENTER")
    box.hint:SetText("Any date")
    box.clear = UI.IconButton(box, 20, "x", "Any date", function() picker:Set(nil, nil) end, { font = "small" })
    box.clear:SetPoint("RIGHT", -2, 0)
    picker.box, picker.prev, picker.next = box, prev, nextButton

    -- The calendar
    -- Opaque, as Goldsmith's other floating panels: it sits over the list
    local cal = CreateFrame("Frame", nil, picker, "BackdropTemplate")
    UI.Style(cal, "floating", "borderStrong")
    cal:SetSize(7 * CELL + 16, 42 + 6 * CELL + 30)
    cal:SetPoint("TOP", box, "BOTTOM", 0, -4)
    cal:SetFrameStrata("DIALOG")
    cal:SetToplevel(true)
    cal:EnableMouse(true)
    cal:Hide()
    picker.calendar = cal
    local month -- first day of the month shown
    cal.title = UI.Text(cal, "label", "text", "CENTER")
    cal.title:SetPoint("TOP", 0, -9)
    local function ShowMonth(n)
        local y, m = DayParts(month)
        month = date("%Y-%m-01", time({ year = y, month = m + n, day = 1, hour = 12 }))
        cal:Fill()
    end
    cal.prev = UI.IconButton(cal, 20, "<", "Month before", function() ShowMonth(-1) end, { font = "small" })
    cal.prev:SetPoint("TOPLEFT", 6, -5)
    cal.next = UI.IconButton(cal, 20, ">", "Month after", function() ShowMonth(1) end, { font = "small" })
    cal.next:SetPoint("TOPRIGHT", -6, -5)
    for i, name in ipairs({ "Su", "Mo", "Tu", "We", "Th", "Fr", "Sa" }) do
        local fs = UI.Text(cal, "small", "dim", "CENTER")
        fs:SetSize(CELL, 14)
        fs:SetPoint("TOPLEFT", 8 + (i - 1) * CELL, -26)
        fs:SetText(name)
    end
    local anchor -- the first click of a range, while it waits for the second
    cal.cells = {}
    for i = 1, 42 do
        -- Plain textures, not UI.Style: restyled on every redraw, 42 of them
        local cell = CreateFrame("Button", nil, cal)
        cell:SetSize(CELL - 2, CELL - 2)
        cell:SetPoint("TOPLEFT", 9 + ((i - 1) % 7) * CELL, -42 - math.floor((i - 1) / 7) * CELL)
        cell.bg = cell:CreateTexture(nil, "BACKGROUND")
        cell.bg:SetAllPoints()
        cell.bg:SetColorTexture(addon:Color("highlight"))
        cell.hover = cell:CreateTexture(nil, "ARTWORK")
        cell.hover:SetAllPoints()
        cell.hover:SetColorTexture(addon:Color("hover"))
        cell.hover:Hide()
        cell.label = UI.Text(cell, "small", "text", "CENTER")
        cell.label:SetPoint("CENTER")
        -- Today: a line under the number
        cell.today = cell:CreateTexture(nil, "OVERLAY")
        cell.today:SetHeight(1)
        cell.today:SetPoint("BOTTOMLEFT", 6, 3)
        cell.today:SetPoint("BOTTOMRIGHT", -6, 3)
        cell.today:SetColorTexture(addon:Color("gold"))
        cell:SetScript("OnClick", function(self)
            local day = self.day
            if anchor and day ~= anchor then
                local a, b = anchor, day
                if b < a then a, b = b, a end
                anchor = nil
                cal:Hide()
                picker:Set(a, b)
            elseif anchor then
                -- The same day again: just that day
                anchor = nil
                cal:Hide()
            else
                anchor = day
                picker:Set(day, day)
            end
        end)
        cell:SetScript("OnEnter", function(self) if self:IsEnabled() then self.hover:Show() end end)
        cell:SetScript("OnLeave", function(self) self.hover:Hide() end)
        cal.cells[i] = cell
    end
    cal.hint = UI.Text(cal, "small", "dim", "CENTER")
    cal.hint:SetPoint("BOTTOM", 0, 9)
    function cal:Fill()
        local y, m = DayParts(month)
        cal.title:SetText(date("%B %Y", DayNoon(month)))
        local first = tonumber(date("%w", DayNoon(month))) -- 0 = Sunday
        local today = Today()
        cal.next:SetShown(month < date("%Y-%m-01"))
        for i, cell in ipairs(cal.cells) do
            local d = i - first
            local day = date("%Y-%m-%d", time({ year = y, month = m, day = d, hour = 12 }))
            local inMonth = d >= 1 and day:sub(6, 7) == month:sub(6, 7)
            cell:SetShown(inMonth)
            if inMonth then
                cell.day = day
                cell.label:SetText(d)
                local picked = from and day >= from and day <= to
                local future = day > today
                cell:SetEnabled(not future)
                cell.bg:SetShown(picked)
                cell.today:SetShown(day == today)
                cell.label:SetTextColor(addon:Color(future and "dim" or (picked and "gold" or "text")))
            end
        end
        cal.hint:SetText(anchor and "Click another day for a range" or "Click a day, or two for a range")
    end
    function picker:OpenCalendar()
        if GameTooltip:GetOwner() == box then GameTooltip:Hide() end
        anchor = nil
        month = (to or Today()):sub(1, 8) .. "01"
        cal:Fill()
        cal:Show()
    end
    -- A click anywhere else closes it
    local clicks = CreateFrame("Frame", nil, cal)
    clicks:RegisterEvent("GLOBAL_MOUSE_DOWN")
    clicks:SetScript("OnEvent", function()
        if cal:IsShown() and not cal:IsMouseOver() and not box:IsMouseOver() then cal:Hide() end
    end)
    picker:HookScript("OnHide", function() cal:Hide() end)

    -- The box shows the dates; typing goes in it
    local function Show()
        if not box:HasFocus() then box:SetText(from and addon:DateRangeText(from, to) or "") end
        box.hint:SetShown(not from and not box:HasFocus())
        box.clear:SetShown(from ~= nil and not box:HasFocus())
        local today = Today()
        local canNext = from ~= nil and to < today
        nextButton:SetEnabled(canNext)
        -- The game's arrow has its own greyed-out look
        if nextButton.label then nextButton:SetAlpha(canNext and 1 or 0.35) end
        if cal:IsShown() then cal:Fill() end
    end
    function picker:Set(f, t)
        from, to = f, t or f
        if from and to < from then from, to = to, from end
        Show()
        onChange(from, to)
    end
    function picker:SetRange(f, t)
        from, to = f, t or f
        Show()
    end
    function picker:GetRange() return from, to end
    -- By the span's length: a day at a time, a week at a time
    function picker:Step(direction)
        if not from then
            if direction < 0 then picker:Set(Today(), Today()) end
            return
        end
        local span = DaysBetween(from, to) + 1
        local f, t = addon:DayAdd(from, direction * span), addon:DayAdd(to, direction * span)
        if t > Today() then return end
        picker:Set(f, t)
    end
    box:SetScript("OnMouseDown", function(self)
        if not cal:IsShown() then picker:OpenCalendar() end
    end)
    box:SetScript("OnEditFocusGained", function(self)
        -- Easy to type over: month/day
        local function MD(day) local _, m, d = DayParts(day) return m .. "/" .. d end
        self:SetText(from and (from == to and MD(from) or (MD(from) .. " - " .. MD(to))) or "")
        if self.HighlightText then self:HighlightText() end
        if not self.gameArt then self:SetBackdropBorderColor(addon:Color("gold")) end
        Show()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        if not self.gameArt then self:SetBackdropBorderColor(addon:Color("borderStrong")) end
        Show()
    end)
    box:SetScript("OnEnterPressed", function(self)
        local text = self:GetText()
        if text:match("^%s*$") then
            self:ClearFocus()
            cal:Hide()
            picker:Set(nil, nil)
            return
        end
        local f, t = addon:ParseDateRange(text)
        if not f then
            addon:Notify("info", "Not a date: try 12/23, Dec 23 or 12/20 - 12/25.")
            return
        end
        if t > Today() then t = Today() end
        if f > t then f = t end
        self:ClearFocus()
        cal:Hide()
        picker:Set(f, t)
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        cal:Hide()
    end)
    UI.SetTooltip(prev, function(tooltip)
        local span = from and DaysBetween(from, to) + 1 or 1
        tooltip:AddLine(span == 1 and "Day before" or string.format("%d days before", span), 1, 1, 1)
    end, "ANCHOR_BOTTOM")
    UI.SetTooltip(nextButton, function(tooltip)
        local span = from and DaysBetween(from, to) + 1 or 1
        tooltip:AddLine(span == 1 and "Day after" or string.format("%d days after", span), 1, 1, 1)
    end, "ANCHOR_BOTTOM")
    UI.SetTooltip(box, function(tooltip)
        -- Not over the calendar, which opens where the hover would be
        if cal:IsShown() then return end
        tooltip:AddLine("Dates", 1, 1, 1)
        addon:Explain(tooltip, "Click for a calendar: one day, or click a second day for a range. Or type one: 12/23, Dec 23, 12/20 - 12/25. The arrows move it a day, or by its length.", 0.6, 0.6, 0.6, true)
    end, "ANCHOR_BOTTOM")
    Show()
    return picker
end

-- A vertical scroll bar that works like a Slider (SetMinMaxValues,
-- SetValue, GetValue, OnValueChanged, OnMouseWheel). bar:SetVisibleFraction(f)
-- sizes the thumb to the share of the content in view; thumbHeight fixes
-- it instead (Goldsmith's look only). In the World of Warcraft theme it's
-- the game's thin scroll bar with arrows (MinimalScrollBar), driven
-- through the same calls.
local function GameScrollBar(parent)
    local ok, bar = pcall(CreateFrame, "EventFrame", nil, parent, "MinimalScrollBar")
    if not ok or not bar then return nil end
    if not (bar.SetScrollPercentage and bar.RegisterCallback and BaseScrollBoxEvents) then
        bar:Hide()
        return nil
    end
    local SetScript = bar.SetScript
    local low, high, value, onChange = 0, 0, 0, nil
    local pushing = false
    local function Push()
        pushing = true
        bar:SetScrollPercentage(high > low and (value - low) / (high - low) or 0)
        pushing = false
    end
    -- The bar's own arrows, thumb and track move it
    bar:RegisterCallback(BaseScrollBoxEvents.OnScroll, function(_, percent)
        if pushing then return end
        local new = low + (high - low) * (percent or 0)
        if new ~= value then
            value = new
            if onChange then onChange(bar, value) end
        end
    end, bar)
    bar.SetWidth = NoBackdrop -- keeps the game's width
    function bar:SetScript(event, handler)
        if event == "OnValueChanged" then onChange = handler else SetScript(self, event, handler) end
    end
    function bar:SetMinMaxValues(a, b)
        low, high = a, b
        -- An arrow click moves a tenth of the way
        if bar.SetPanExtentPercentage then bar:SetPanExtentPercentage(0.1) end
        Push()
    end
    function bar:GetMinMaxValues() return low, high end
    function bar:SetValue(v)
        v = math.max(low, math.min(high, v))
        local changed = v ~= value
        value = v
        Push()
        if changed and onChange then onChange(bar, value) end
    end
    function bar:GetValue() return value end
    function bar:SetVisibleFraction(f)
        if bar.SetVisibleExtentPercentage then bar:SetVisibleExtentPercentage(math.max(0, math.min(1, f))) end
    end
    function bar:SetValueStep() end
    function bar:SetObeyStepOnDrag() end
    function bar:SetOrientation() end
    return bar
end

function UI.ScrollBar(parent, width, thumbHeight)
    local game = addon.theme.game and GameScrollBar(parent)
    if game then return game end
    local bar = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(width)
    UI.Style(bar, "panelRaised")
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(addon:Color("borderStrong"))
    thumb:SetSize(width, thumbHeight or 30)
    bar:SetThumbTexture(thumb)
    function bar:SetVisibleFraction(f)
        if not thumbHeight then thumb:SetHeight(math.max((bar:GetHeight() or 0) * f, 20)) end
    end
    return bar
end

-- A scrolling list with a header row.
--
-- columns = { { key, label, width (nil: takes the space left), justify,
-- make (optional: makes the row's cell, e.g. a UI.Sparkline, instead of a
-- text) } };
-- list:SetColumns changes them (e.g. Crafts' concentration columns).
-- Only the rows that fit on screen exist; scrolling shows other items in
-- them. opts:
--   fill(row, item)            sets row.cells[key] text and colors
--   tooltip(tooltip, item)     hover lines (optional)
--   onClick(item, mouseButton) (optional)
--   onSort(key)                makes headers clickable (optional);
--                              list:SetSort(key, descending) marks one
--   columnsKey                 right-click a header to hide or show columns
--                              (optional; a name, or a function giving one
--                              for lists that switch column sets; saved in
--                              GoldsmithDB.ui2.hiddenColumns). The first
--                              column always shows; a column with
--                              hidden = true starts hidden; spare = true
--                              starts shown but goes first, with the
--                              hidden ones, when the name needs the room.
--   empty                      text shown when there are no items
local LIST_HEADER_HEIGHT = 24
-- The AH's column tabs are lower, with smaller names (user, 2026-10-31)
local GAME_HEADER_HEIGHT = 19
local LIST_PAD = 10
-- The least room the name column (the one without a width) keeps when you
-- show more columns: with every one ticked, Crafts' names were an icon
-- and one letter (user, 2026-11-13)
local MIN_NAME_WIDTH = 150
local LIST_GAP = 8
local SCROLLBAR_WIDTH = 6

-- World of Warcraft theme: lists as the Auction House's. Each header is
-- the game's column tab (the Who list's art, which the AH's copies), the
-- sorted one with the game's arrow; rows glow softly when hovered (user,
-- 2026-10-31).
local COLUMN_TABS = "Interface\\FriendsFrame\\WhoFrame-ColumnTabs"
local SORT_ARROW = "Interface\\Buttons\\UI-SortArrow"
local ROW_GLOW = "Interface\\QuestFrame\\UI-QuestTitleHighlight"

local function HeaderColor(sorted)
    if addon.theme.game then return sorted and "gold" or "text" end
    return sorted and "gold" or "muted"
end

-- The tab's art reaches half a gap past the column each side, so the
-- tabs meet as the AH's do
local function GameColumnTab(cell, sortable)
    local half = LIST_GAP / 2
    local pieces = {
        { 0, 0.078125, 5 }, { 0.078125, 0.90625 }, { 0.90625, 0.96875, 4 },
    }
    local left, middle, right
    for i, p in ipairs(pieces) do
        local t = cell:CreateTexture(nil, "BACKGROUND")
        t:SetTexture(COLUMN_TABS)
        t:SetTexCoord(p[1], p[2], 0, 0.75)
        t:SetHeight(GAME_HEADER_HEIGHT)
        if p[3] then t:SetWidth(p[3]) end
        if i == 1 then left = t elseif i == 2 then middle = t else right = t end
    end
    left:SetPoint("TOPLEFT", cell, "TOPLEFT", -half, 0)
    cell.tabLeft = left
    right:SetPoint("TOPRIGHT", cell, "TOPRIGHT", half, 0)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
    middle:SetPoint("TOPRIGHT", right, "TOPLEFT")
    if sortable then
        local glow = cell:CreateTexture(nil, "HIGHLIGHT")
        glow:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
        glow:SetBlendMode("ADD")
        glow:SetPoint("TOPLEFT", left, "TOPLEFT", 0, 2)
        glow:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, -6)
    end
    cell.arrow = cell:CreateTexture(nil, "OVERLAY")
    cell.arrow:SetTexture(SORT_ARROW)
    cell.arrow:SetSize(9, 8)
    cell.arrow:Hide()
end

function UI.List(parent, opts)
    local game = addon.theme.game
    local headerHeight = game and GAME_HEADER_HEIGHT or LIST_HEADER_HEIGHT
    local list = CreateFrame("Frame", nil, parent)
    list.rowHeight = opts.rowHeight or 24
    list.columns, list.items, list.offset = {}, {}, 0
    list.headerCells, list.rows = {}, {}

    local header = CreateFrame("Frame", nil, list)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT", -(SCROLLBAR_WIDTH + 4), 0)
    header:SetHeight(headerHeight)
    -- For lining things up with the columns' right edge
    list.header = header
    local headerLine = UI.Line(list, "border")
    headerLine:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
    headerLine:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT")
    headerLine:SetHeight(1)
    -- The column tabs are the line in the game's look
    if game then headerLine:Hide() end

    local body = CreateFrame("Frame", nil, list)
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -3)
    body:SetPoint("BOTTOMRIGHT", -(SCROLLBAR_WIDTH + 4), 0)
    body:EnableMouseWheel(true)

    local empty = UI.Text(body, "body", "muted", "CENTER")
    empty:SetPoint("TOP", 0, -40)
    empty:SetWidth(460)
    empty:SetWordWrap(true)
    empty:SetText(opts.empty or "")

    local scrollbar = UI.ScrollBar(list, SCROLLBAR_WIDTH)
    scrollbar:SetPoint("TOPRIGHT", body, "TOPRIGHT", SCROLLBAR_WIDTH + 4, 0)
    scrollbar:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", SCROLLBAR_WIDTH + 4, 0)
    scrollbar:SetValueStep(1)
    scrollbar:SetObeyStepOnDrag(true)
    scrollbar:EnableMouseWheel(true)

    -- Columns you hid (right-click a header; user, 2026-11-13: "hide or
    -- show which columns you want to see"). The first one always shows.
    local function ColumnsKey()
        local key = opts.columnsKey
        if type(key) == "function" then return key() end
        return key
    end
    -- Saved: true hidden, false shown, nil as the column starts
    local function IsHidden(col)
        local key = ColumnsKey()
        local all = key and GoldsmithDB.ui2.hiddenColumns
        local saved = all and all[key] and all[key][col.key]
        if saved == nil then return col.hidden == true end
        return saved
    end
    -- The width each column without one gets, across width (nil: none)
    local function FlexWidth(columns, width)
        local fixed, flexCount = 0, 0
        for _, col in ipairs(columns) do
            if col.width then fixed = fixed + col.width else flexCount = flexCount + 1 end
            fixed = fixed + (col.gap or 0)
        end
        if flexCount == 0 then return nil end
        local gaps = LIST_GAP * math.max(#columns - 1, 0)
        return (width - 2 * LIST_PAD - fixed - gaps) / flexCount
    end
    local function Fits(columns, width)
        local flex = FlexWidth(columns, width)
        return not flex or not width or width <= 0 or flex >= MIN_NAME_WIDTH
    end
    -- The columns shown. Ones that start hidden (or spare) go first, from the right,
    -- when the name would get too little room (Concentration's two columns
    -- turned on after you picked yours).
    local function Shown(width)
        local shown = {}
        for i, col in ipairs(list.columns) do
            if i == 1 or not IsHidden(col) then table.insert(shown, col) end
        end
        while not Fits(shown, width) do
            local dropped = false
            for i = #shown, 2, -1 do
                if shown[i].hidden or shown[i].spare then table.remove(shown, i) dropped = true break end
            end
            if not dropped then break end
        end
        return shown
    end

    -- x position and width of each column shown across the given width
    local function Layout(width)
        local columns = Shown(width)
        local flex = math.max(FlexWidth(columns, width) or 0, 40)
        local x, layout = LIST_PAD, {}
        for _, col in ipairs(columns) do
            local w = col.width or flex
            -- col.gap: extra room before a column (left text after a
            -- right-aligned number read as one)
            x = x + (col.gap or 0)
            layout[col.key] = { x = x, width = w }
            x = x + w + LIST_GAP
        end
        return layout
    end

    -- Shows a cell per column shown and hides the rest. Every current
    -- column has a cell (made on first use), hidden ones too, so fill code
    -- can always set them.
    local function PlaceCells(frame, cells, layout, make)
        for _, cell in pairs(cells) do cell:Hide() end
        for _, col in ipairs(list.columns) do
            local cell = cells[col.key]
            if not cell then
                cell = make(col)
                cells[col.key] = cell
            end
        end
        for _, col in ipairs(list.columns) do
            local cell, l = cells[col.key], layout[col.key]
            if l then
                cell:ClearAllPoints()
                cell:SetPoint("LEFT", frame, "LEFT", l.x, 0)
                cell:SetWidth(l.width)
                local text = cell.text or cell
                text:SetJustifyH(col.justify or "LEFT")
                cell:Show()
            end
        end
    end

    local function ColumnMenu(owner)
        if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
        local listKey = ColumnsKey()
        local function Set(col, hide)
            local ui = GoldsmithDB.ui2
            ui.hiddenColumns = ui.hiddenColumns or {}
            ui.hiddenColumns[listKey] = ui.hiddenColumns[listKey] or {}
            -- As it starts: nothing saved
            if hide == (col.hidden == true) then hide = nil end
            ui.hiddenColumns[listKey][col.key] = hide
            if not next(ui.hiddenColumns[listKey]) then ui.hiddenColumns[listKey] = nil end
            list:Update()
        end
        -- Worked out live, each time it's asked: the menu stays open while
        -- you tick, and one tick can leave no room for the next. Worked out
        -- once as it opened, its ticks didn't change until it closed, and a
        -- second tick with no room left did nothing (user, 2026-11-13).
        local function State(col)
            local width = list.layoutWidth
            local shown = Shown(width)
            for _, c in ipairs(shown) do if c == col then return true, true end end
            -- One more must leave the name its room
            local more = { unpack(shown) }
            table.insert(more, col)
            return false, Fits(more, width)
        end
        local function Label(col)
            local _, room = State(col)
            return col.label .. (room and "" or " (no room)")
        end
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle("Columns")
            for i, col in ipairs(list.columns) do
                if i > 1 then
                    local box = root:CreateCheckbox(Label(col),
                        function() return (State(col)) end,
                        function()
                            local on, room = State(col)
                            if room then Set(col, on) end
                            -- Ticks and "(no room)" drawn again, menu open
                            return MenuResponse and MenuResponse.Refresh
                        end)
                    if box and box.AddInitializer then
                        box:AddInitializer(function(button)
                            local text = button.fontString
                            if not text then return end
                            local _, room = State(col)
                            text:SetText(Label(col))
                            if room then text:SetTextColor(1, 1, 1) else text:SetTextColor(0.5, 0.5, 0.5) end
                        end)
                    end
                end
            end
            -- Not "Show all": every column at once leaves the names no room
            root:CreateButton("Default columns", function()
                local ui = GoldsmithDB.ui2
                if ui.hiddenColumns then ui.hiddenColumns[listKey] = nil end
                list:Update()
            end)
            -- Always there, so it's known before anything says "no room".
            -- Two short lines: one long one widened the whole menu (user)
            root:CreateDivider()
            root:CreateTitle("Need more room?")
            root:CreateTitle("Drag the window's corner")
        end)
    end
    list.ColumnMenu = ColumnMenu -- for the bench

    local function HeaderCell(col)
        local cell = CreateFrame("Button", nil, header)
        cell:SetHeight(headerHeight)
        cell.text = UI.Text(cell, "label", "muted")
        cell.text:SetAllPoints()
        if game then GameColumnTab(cell, opts.onSort) end
        if opts.columnsKey then cell:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        if opts.onSort or opts.columnsKey then
            cell:SetScript("OnClick", function(self, button)
                if button == "RightButton" and opts.columnsKey then
                    ColumnMenu(self)
                elseif opts.onSort then
                    opts.onSort(col.key)
                end
            end)
            cell:SetScript("OnEnter", function(self)
                if opts.onSort then self.text:SetTextColor(addon:Color(game and "gold" or "text")) end
                if opts.columnsKey then
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    if opts.onSort then GameTooltip:AddLine("Click: sort by it", 1, 1, 1) end
                    GameTooltip:AddLine("Right-click: choose columns", 1, 1, 1)
                    GameTooltip:Show()
                end
            end)
            cell:SetScript("OnLeave", function(self)
                self.text:SetTextColor(addon:Color(HeaderColor(self.sorted)))
                if opts.columnsKey then GameTooltip:Hide() end
            end)
        end
        return cell
    end

    local Scroll -- defined below

    local function GetRow(i)
        if list.rows[i] then return list.rows[i] end
        local row = CreateFrame("Button", nil, body)
        row:SetHeight(list.rowHeight)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * list.rowHeight)
        row:SetPoint("RIGHT", body, "RIGHT")
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) Scroll(nil, delta) end)
        -- Every other row a shade lighter, a little more on the game look's
        -- darker panel (user, 2026-10-31: wanted them back there)
        if i % 2 == 0 then
            local zebra = row:CreateTexture(nil, "BACKGROUND")
            zebra:SetAllPoints()
            zebra:SetColorTexture(1, 1, 1, game and 0.04 or 0.025)
        end
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        if game then
            -- The soft glow under a hovered line in the game's lists
            hover:SetTexture(ROW_GLOW)
            hover:SetBlendMode("ADD")
            hover:SetAlpha(0.6)
        else
            hover:SetColorTexture(addon:Color("hover"))
        end
        row.cells = {}
        row:SetScript("OnClick", function(self, button)
            if self.data and opts.onClick then opts.onClick(self.data, button) end
        end)
        local function Draw(self)
            if not (self.data and opts.tooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            UI.BeginTooltip(self, function() Draw(self) end)
            opts.tooltip(GameTooltip, self.data)
            UI.EndTooltip(GameTooltip)
            if GameTooltip:NumLines() > 0 then GameTooltip:Show() else GameTooltip:Hide() end
            ShowBeside(GameTooltip)
        end
        row:SetScript("OnEnter", Draw)
        row:SetScript("OnLeave", GameTooltip_Hide)
        list.rows[i] = row
        return row
    end

    function list:Update()
        local visible = math.max(math.floor((body:GetHeight() or 0) / list.rowHeight), 0)
        local maxOffset = math.max(#list.items - visible, 0)
        list.offset = math.min(math.max(list.offset, 0), maxOffset)
        list.layoutWidth = body:GetWidth() or 0
        local layout = Layout(list.layoutWidth)

        PlaceCells(header, list.headerCells, layout, HeaderCell)
        for _, col in ipairs(Shown(list.layoutWidth)) do
            local cell = list.headerCells[col.key]
            local label = game and col.label or col.label:upper()
            cell.sorted = list.sortKey == col.key
            if cell.sorted and not game then
                local arrow = list.sortDescending and "v" or "^"
                label = (col.justify == "RIGHT") and (arrow .. " " .. label) or (label .. " " .. arrow)
            end
            cell.text:SetText(label)
            -- A column with extra room before it (col.gap): its tab reaches
            -- back over it, or the tabs had gaps (Queue, Items; user, 2026-11-13)
            if cell.tabLeft then
                cell.tabLeft:SetPoint("TOPLEFT", cell, "TOPLEFT", -LIST_GAP / 2 - (col.gap or 0), 0)
            end
            cell.text:SetTextColor(addon:Color(HeaderColor(cell.sorted)))
            if cell.arrow then
                -- The game's sort arrow beside the name, pointing down for
                -- highest first
                cell.arrow:SetShown(cell.sorted)
                cell.arrow:SetTexCoord(0, 0.5625, list.sortDescending and 0 or 1, list.sortDescending and 1 or 0)
                cell.arrow:ClearAllPoints()
                local w = math.min(cell.text:GetStringWidth(), cell:GetWidth())
                if col.justify == "RIGHT" then
                    cell.arrow:SetPoint("RIGHT", cell, "RIGHT", -w - 3, 0)
                elseif col.justify == "CENTER" then
                    cell.arrow:SetPoint("LEFT", cell, "CENTER", w / 2 + 3, 0)
                else
                    cell.arrow:SetPoint("LEFT", cell, "LEFT", w + 3, 0)
                end
            end
        end

        for i = 1, visible do
            local row = GetRow(i)
            local item = list.items[list.offset + i]
            if item then
                row.data = item
                PlaceCells(row, row.cells, layout, function(col)
                    return col.make and col.make(row) or UI.Text(row, "body")
                end)
                for _, cell in pairs(row.cells) do
                    cell:SetText("")
                    cell:SetTextColor(addon:Color("text"))
                end
                opts.fill(row, item)
                row:Show()
                -- Scrolled under the mouse: show the new item's hover
                if GameTooltip:IsOwned(row) then row:GetScript("OnEnter")(row) end
            else
                row.data = nil
                row:Hide()
            end
        end
        for i = visible + 1, #list.rows do
            list.rows[i].data = nil
            list.rows[i]:Hide()
        end

        empty:SetShown(#list.items == 0)
        scrollbar:SetShown(maxOffset > 0)
        if maxOffset > 0 then
            scrollbar:SetVisibleFraction(visible / #list.items)
            scrollbar:SetMinMaxValues(0, maxOffset)
            scrollbar:SetValue(list.offset)
        end
    end

    function list:SetColumns(columns)
        list.columns = columns
        list:Update()
    end

    -- Both at once, for a list that switches between kinds of items (the
    -- old items would otherwise be drawn with the new columns)
    function list:SetColumnsAndItems(columns, items)
        list.columns, list.items = columns, items
        list:Update()
    end

    function list:SetItems(items)
        list.items = items
        -- A row asked for (ScrollToItem): at the top, or the list at its
        -- end when it's near the bottom (Update keeps the offset in range)
        local wanted = list.scrollTarget
        if wanted then
            list.scrollTarget = nil
            local index
            for _, match in ipairs(wanted) do
                for i, item in ipairs(items) do
                    if match(item) then index = i break end
                end
                if index then break end
            end
            list.offset = index and index - 1 or 0
        end
        list:Update()
    end

    -- The next SetItems scrolls to the first item a test matches: tests is
    -- a list tried in turn (the best match first), so Back from the
    -- planner lands on the craft you were at (user, 2026-10-11)
    function list:ScrollToItem(tests) list.scrollTarget = tests end

    function list:SetSort(key, descending)
        list.sortKey, list.sortDescending = key, descending
    end

    function list:SetEmptyText(text) empty:SetText(text or "") end

    function list:ScrollToTop() list.offset = 0 end

    Scroll = function(_, delta)
        list.offset = list.offset - delta * 3
        list:Update()
    end
    body:SetScript("OnMouseWheel", Scroll)
    scrollbar:SetScript("OnMouseWheel", Scroll)
    scrollbar:SetScript("OnValueChanged", function(_, value)
        value = math.floor(value + 0.5)
        if value ~= list.offset then
            list.offset = value
            list:Update()
        end
    end)
    -- While the window is being dragged wider, once when you let go
    -- (UI.EndSizing): every frame redrew every row, and the game lagged
    -- (user, 2026-11-13)
    body:SetScript("OnSizeChanged", function()
        if UI.sizing then
            UI.resized[list] = true
        else
            list:Update()
        end
    end)
    function list:WidthChanged()
        return body:IsVisible() and list.layoutWidth ~= nil
            and math.abs((body:GetWidth() or 0) - list.layoutWidth) > 0.5
    end
    UI.lists[list] = true
    return list
end

-- A helpful empty screen: a heading and what to do next.
-- box:Set(title, body)
function UI.EmptyState(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(460, 120)
    box.title = UI.Text(box, "heading", nil, "CENTER")
    box.title:SetPoint("TOP", 0, 0)
    box.body = UI.Text(box, "body", "muted", "CENTER")
    box.body:SetPoint("TOP", box.title, "BOTTOM", 0, -10)
    box.body:SetWidth(460)
    box.body:SetWordWrap(true)
    box.body:SetSpacing(3)

    function box:Set(title, body)
        box.title:SetText(title or "")
        box.body:SetText(body or "")
    end
    return box
end

_G.Goldsmith = addon
