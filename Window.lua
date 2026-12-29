local addon = _G.Goldsmith or {}
local UI = addon.UI

-- The window
--
-- A header (title, profession, date and expansion filters, where prices
-- come from, close), seven tabs with Settings at their right end, and the
-- tab's screen below. Each screen
-- is a view registered with addon:RegisterView; the window creates it the
-- first time its tab is opened and refreshes it when shown or when data
-- changes.
--
-- Remembered in GoldsmithDB.ui2: position, open or closed, tab,
-- profession ("All" or one), date range key and expansions (see
-- IsExpansionShown).

-- The click legend along the bottom edge (see ClickLegend); the window is
-- that much taller than before it, so screens keep their size
local LEGEND_HEIGHT = 18
-- A faction frame's border is about this much thicker than the game's plain one
local FACTION_FRAME_PAD = 16
local WIDTH, HEIGHT = 900, 710 + LEGEND_HEIGHT
-- The window can be dragged wider (the corner grip), never narrower than
-- WIDTH: every tab is laid out for it. Lists stretch (more columns fit,
-- user 2026-11-13); the tabs laid out to a fixed width stay that width,
-- centered. Items stretches too: its list said "no room" beside empty
-- space (its item page stays its width, Items.lua). Height stays: the
-- Overview and Characters are laid out for it.
local FIXED_TABS = { overview = true, characters = true, stats = true }
local CONTENT_WIDTH = WIDTH - 40
-- Height left for a tab's content (header, tabs, legend and padding taken off)
addon.CONTENT_HEIGHT = HEIGHT - 114 - LEGEND_HEIGHT
local HEADER_HEIGHT = 48
local TAB_HEIGHT = 32

-- By purpose (user, 2026-10-17): what to do (this character, then every
-- character), doing it, records, then Stats for fun
local TABS = {
    { key = "overview", label = "Overview" },
    { key = "characters", label = "Characters" },
    { key = "crafts", label = "Crafts" },
    { key = "queue", label = "Queue" },
    { key = "items", label = "Items" },
    { key = "history", label = "History" },
    { key = "stats", label = "Stats" },
}

-- Views: key -> { create = function(parent) -> view, refresh = function(view, state),
--                 reset = function(view) (optional: back to the home view),
--                 leave = function(view) (optional: another tab was
--                 clicked while this one showed),
--                 filters = function(view) (optional: what narrows the tab
--                 now, a list of { label, clear = function }, for the
--                 Filtered marker),
--                 filterChipSpot = function(view) (optional: a frame whose
--                 top right gets the Filtered marker, nil for the header,
--                 or false for none on the screen showing now),
--                 legend = function(view) (optional: what clicks do on the
--                 screen showing now, a list of { kind, text }, see
--                 ClickLegendText),
--                 ownLoading = true (optional: the view marks its own parts
--                 as loading; otherwise the whole screen is covered) }
-- state = { profession, range, since, setProfession(prof), loading (see
-- NewLoading) }. refresh runs as work spread over frames (addon:RunWork).
local views = {}

function addon:RegisterView(key, view)
    views[key] = view
end

-- The click legend: what clicks do on this screen, readable without
-- hovering anything (design review, 2026-10-09). Each kind in the color its
-- hint has at the end of hovers, so the legend teaches the hover colors.
-- parts: { { "click" | "right" | "shift" | "hover" | "ctrl", text }, ... }
-- -> "Click a craft: plan it  ·  Right-click: queue or ignore"
local LEGEND_KINDS = {
    click = { "Click", "hint" },
    right = { "Right-click", "hintRight" },
    shift = { "Shift-click", "hintShift" },
    hover = { "Hover", "text" },
    ctrl  = { "Hold Ctrl", "text" },
}
function addon:ClickLegendText(parts)
    local out = {}
    for _, part in ipairs(parts or {}) do
        local kind = LEGEND_KINDS[part[1]]
        if kind then
            -- "Click a craft: plan it": the label, then the rest as written
            local text = part[2]
            local head, tail = text:match("^(.-):%s*(.*)$")
            if head then
                table.insert(out, addon:Colorize(kind[1] .. (head ~= "" and (" " .. head) or "") .. ":", kind[2])
                    .. " " .. addon:Colorize(tail, "muted"))
            else
                table.insert(out, addon:Colorize(kind[1] .. ":", kind[2]) .. " " .. addon:Colorize(text, "muted"))
            end
        end
    end
    return table.concat(out, addon:Colorize("  ·  ", "dim"))
end

-- Where AH prices come from, for the header (see GetAHPriceInfo and the
-- price source setting). Automatic: an Auctionator scan made this session
-- beats TSM; otherwise TSM. Without either, Blizzard AH data under a day
-- old beats an older Auctionator scan. Returns text and a theme color.
-- Goldsmith Data this many days old turns the header orange
local DATA_STALE_DAYS = 2

-- "at 14:32" today, "yesterday 23:35", else "2 days ago" (Pricing.lua)
local function When(ts)
    return addon:WhenText(ts)
end

-- Auctionator updates after full scans and after any AH search, so the
-- text says which was last: "Auctionator full scan at 11:51", or "AH search
-- at 11:13" over "Full scan 2 days ago" (its own line rather than a ragged
-- wrap, user 2026-10-16). Also true if the full scan was today.
-- Goldsmith's own scan counts as a full scan too, when it's newer: "Full
-- scan 2 days ago" showed after several Goldsmith scans that day (user,
-- 2026-10-23)
-- A scan under a day old isn't stale (orange): by the hour, not the date,
-- or one made before midnight turned orange at midnight (2026-10-25)
local FRESH_SECONDS = 86400
local function Fresh(ts)
    return ts ~= nil and time() - ts < FRESH_SECONDS
end

local function AuctionatorText(scan)
    local full = GoldsmithDB.lastFullScan
    local own = addon.GetOwnScanTime and addon:GetOwnScanTime()
    local fresh = Fresh(full)
    if full and scan - full < 60 then
        return "Prices: Auctionator full scan " .. When(full), fresh
    end
    local second
    if own and (not full or own > full) then
        second = "\nGoldsmith scan " .. When(own)
        fresh = Fresh(own)
    else
        second = full and ("\nFull scan " .. When(full)) or "\nNo full scan yet"
    end
    return "Prices: AH search " .. When(scan) .. second, fresh
end

local function PriceSourceText()
    -- The saved scan time only counts while Auctionator is loaded
    local scan = addon:HasAuctionator() and GoldsmithDB.lastPriceUpdate
    local source = addon:Setting("priceSource")
    if source == "tsm" and addon:HasTSM() then
        return "Prices: TSM (preferred)", "muted"
    elseif source == "auctionator" and scan then
        local text, fresh = AuctionatorText(scan)
        return text .. " (preferred)", fresh and "muted" or "warning"
    end
    -- Goldsmith's own scan (Scan.lua), when it's the newest price there is
    local own = addon:GetOwnScanTime()
    -- A scan from another realm group: its material prices hold (one AH
    -- for the region), its gear prices don't, so say so in orange (user,
    -- 2026-10-22)
    local elsewhere = addon:OwnScanElsewhere()
    if source == "auto" and addon:OwnScanIsNewest() then
        if elsewhere then
            return "Prices: Goldsmith scan " .. When(own) .. "\nfrom " .. elsewhere .. ": materials only",
                "warning"
        end
        return "Prices: Goldsmith scan " .. When(own),
            Fresh(own) and "muted" or "warning"
    end
    if addon:ScannedThisSession() then
        -- Items this update didn't see use TSM when it's installed
        local text, fresh = AuctionatorText(scan)
        return text, (fresh or addon:HasTSM()) and "muted" or "warning"
    elseif addon:HasTSM() then
        return "Prices: TSM", "muted"
    elseif scan and not addon:BlizzardDataBeatsScan() then
        return (AuctionatorText(scan)), "warning"
    elseif addon:GetBlizzardDataTime() then
        -- Blizzard AH data (commodities only) fills in without either addon's
        -- prices, or when it's newer than the last Auctionator scan
        -- Releases come about once a day, so a day old is normal: orange
        -- only from DATA_STALE_DAYS on
        local updated = addon:GetBlizzardDataTime()
        local days = math.floor((time() - updated) / 86400)
        return "Prices: Goldsmith Data " .. When(updated),
            days >= DATA_STALE_DAYS and "warning" or "muted"
    elseif own then
        return "Prices: Goldsmith scan " .. When(own) .. (elsewhere and ("\nfrom " .. elsewhere .. ": materials only") or ""),
            "warning"
    elseif addon:HasAuctionator() then
        return "Prices: no Auctionator scan yet", "warning"
    end
    return "Prices: scan at the AH", "warning"
end

local function ProfessionLabel(prof)
    if prof == "All" then return "All professions" end
    return addon:ProfessionIconText(prof) .. prof
end

function addon:CreateWindow()
    GoldsmithDB.ui2 = GoldsmithDB.ui2 or {}
    local ui = GoldsmithDB.ui2
    -- The window always starts closed on login and /reload; open it with
    -- /gsm, the key, or the minimap button
    ui.shown = nil
    ui.tab = ui.tab or "overview"
    ui.profession = ui.profession or "All"
    ui.range = ui.range or "7d"

    local frame = CreateFrame("Frame", "GoldsmithWindow", UIParent, "BackdropTemplate")
    -- As wide as you dragged it, within the screen
    local function MaxWidth()
        local screen = UIParent:GetWidth() or 0
        return math.max(WIDTH, math.floor(screen - 20))
    end
    local width = math.min(math.max(tonumber(ui.width) or WIDTH, WIDTH), MaxWidth())
    frame:SetSize(width, HEIGHT)
    if ui.point then
        frame:SetPoint(ui.point, UIParent, ui.relativePoint, ui.x, ui.y)
    else
        frame:SetPoint("CENTER")
    end
    -- The same layer as the game's own windows (the AH, professions, bags),
    -- so they can go on top: whichever was clicked last is in front
    -- (SetToplevel), and a game window that opens goes in front of Goldsmith
    -- (see below)
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:Hide()
    UI.Style(frame, "window", "borderGold")
    -- World of Warcraft theme: the game's own window behind everything (its
    -- frame, title bar and portrait, with the logo in the portrait)
    local game = addon.theme.game
    local gameArt, gameClose
    -- How far the frame art reaches outside the window: a faction frame's
    -- border is thick, so it goes round the window rather than over its
    -- edges (user, 2026-10-31: the screens ran under it)
    local framePad = 0
    if game then
        frame:ClearBackdrop()
        gameArt = CreateFrame("Frame", nil, frame, "PortraitFrameTemplate")
        gameArt:SetAllPoints()
        gameArt:SetFrameLevel(frame:GetFrameLevel())
        gameArt:SetTitle("Goldsmith")
        local factionFrame = addon:ApplyFactionFrame(gameArt.NineSlice)
        if factionFrame then
            framePad = FACTION_FRAME_PAD
            gameArt:ClearAllPoints()
            gameArt:SetPoint("TOPLEFT", frame, "TOPLEFT", -framePad, framePad)
            gameArt:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", framePad, -framePad)
            -- The border covers the title bar; the portrait says it
            if gameArt.TitleContainer then gameArt.TitleContainer:Hide() end
        else
            addon:TintFrameArt(gameArt.NineSlice)
        end
        -- The portrait: a dark disc, like the game's, with the logo a little
        -- smaller inside it so none of it is cut off by the ring (user,
        -- 2026-10-31: see-through, then too big)
        local portrait = gameArt.PortraitContainer and gameArt.PortraitContainer.portrait
        if portrait then
            local holder = portrait:GetParent()
            local layer, sublevel = portrait:GetDrawLayer()
            portrait:Hide()
            local fill = holder:CreateTexture(nil, layer, nil, sublevel or 0)
            fill:SetAllPoints(portrait)
            fill:SetColorTexture(0.09, 0.07, 0.05)
            local mask = holder:CreateMaskTexture()
            mask:SetAllPoints(portrait)
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            fill:AddMaskTexture(mask)
            local logoMark = holder:CreateTexture(nil, layer, nil, math.min(7, (sublevel or 0) + 1))
            logoMark:SetTexture("Interface\\AddOns\\Goldsmith\\Media\\Logo")
            -- 4 px up: the art sits low in its square (user, 2026-10-31)
            logoMark:SetPoint("TOPLEFT", portrait, "TOPLEFT", 5, -2)
            logoMark:SetPoint("BOTTOMRIGHT", portrait, "BOTTOMRIGHT", -7, 10)
        end
        -- The game's close button on the window itself. The frame's border
        -- and title bar are drawn very high up, which hid the template's
        -- own button and the help button (user, 2026-10-31): both go above
        -- the highest part of the frame art.
        if gameArt.CloseButton then gameArt.CloseButton:Hide() end
        local top = gameArt:GetFrameLevel()
        for _, child in ipairs({ gameArt:GetChildren() }) do top = math.max(top, child:GetFrameLevel()) end
        gameArt.topLevel = top
        -- A faction frame has no portrait ring: the portrait above it, in
        -- a ring of the faction's metal
        if factionFrame and portrait then
            local container = portrait:GetParent()
            container:SetFrameLevel(top + 1)
            local ringFrame = CreateFrame("Frame", nil, container)
            ringFrame:SetFrameLevel(top + 2)
            ringFrame:SetAllPoints(portrait)
            local ring = ringFrame:CreateTexture(nil, "OVERLAY")
            ring:SetTexture("Interface\\AddOns\\Goldsmith\\Media\\Ring")
            local size = (portrait:GetWidth() or 60) * 64 / 52
            ring:SetSize(size, size)
            ring:SetPoint("CENTER", portrait, "CENTER")
            local c = addon.theme.ringColor or { 1, 0.82, 0.3 }
            ring:SetVertexColor(c[1], c[2], c[3])
            gameArt.topLevel = top + 2
        end
        gameClose = CreateFrame("Button", nil, frame, "UIPanelCloseButtonDefaultAnchors")
        gameClose:SetScript("OnClick", function() frame:Hide() end)
        gameClose:SetFrameLevel(top + 5)
        -- In the frame art's corner, wherever that is
        local point, _, relative, x, y = gameClose:GetPoint(1)
        if point then
            gameClose:ClearAllPoints()
            gameClose:SetPoint(point, gameArt, relative, x, y)
        end
    end
    -- Whether Goldsmith is in front of the game's windows. Drawing order
    -- can't be read reliably (a lowered Goldsmith can share a frame level
    -- with the AH), so it's tracked: opening or clicking Goldsmith puts it
    -- in front; a game window opening or being clicked puts it behind.
    local inFront = true

    -- Opening Goldsmith puts it in front
    frame:HookScript("OnShow", function(self)
        self:Raise()
        inFront = true
    end)

    -- A game window opening (the AH and Auctionator, a profession, mail, a
    -- vendor, the bank, bags) goes in front of Goldsmith, which stays open
    -- behind it; click Goldsmith to bring it back. Settings sit on a higher
    -- layer, so they close.
    local function StepBack()
        if not frame:IsShown() then return end
        inFront = false
        frame:Lower()
        if GoldsmithSettings then GoldsmithSettings:Hide() end
    end
    hooksecurefunc("ShowUIPanel", function(panel)
        if panel and panel ~= frame then StepBack() end
    end)
    local stepBackEvents = CreateFrame("Frame")
    for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "TRADE_SKILL_SHOW", "MAIL_SHOW", "MERCHANT_SHOW",
                             "BANKFRAME_OPENED" }) do
        stepBackEvents:RegisterEvent(event)
    end
    stepBackEvents:SetScript("OnEvent", StepBack)
    -- Bags aren't game panels, so watch them directly
    local bags = { ContainerFrameCombinedBags }
    for i = 1, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 0 do table.insert(bags, _G["ContainerFrame" .. i]) end
    for _, bag in pairs(bags) do bag:HookScript("OnShow", StepBack) end

    -- Escape closes only what's in front: Settings or Help, else Goldsmith
    -- if no game window is in front of it. Otherwise the key goes on to the
    -- game, which closes its windows, and the next Escape closes Goldsmith.
    -- (In UISpecialFrames the game's Escape would close everything at once.)
    -- Addons can't hold on to keys in combat, so there it falls back to that.
    -- Game windows that can be open with Goldsmith (some load only when
    -- first opened, so they're looked up each time)
    local GAME_WINDOWS = { "AuctionHouseFrame", "ProfessionsFrame", "MailFrame", "MerchantFrame",
                           "BankFrame", "AccountBankPanel" }
    local function GameWindows()
        local list = {}
        for _, name in ipairs(GAME_WINDOWS) do
            if _G[name] then table.insert(list, _G[name]) end
        end
        for _, position in ipairs({ "left", "center", "right", "doublewide", "fullscreen" }) do
            local panel = GetUIPanel and GetUIPanel(position)
            if panel then table.insert(list, panel) end
        end
        for _, bag in pairs(bags) do table.insert(list, bag) end
        return list
    end
    local function AnyGameWindowOpen()
        for _, window in ipairs(GameWindows()) do
            if window ~= frame and window:IsShown() then return true end
        end
        return false
    end
    local function InFront()
        return inFront or not AnyGameWindowOpen()
    end

    -- A click on Goldsmith (or anything in it) brings it in front; a click
    -- on an open game window puts it behind. Clicks on the game world and
    -- other addons leave it as it was.
    local function IsInside(f, ancestor)
        while f do
            if f == ancestor then return true end
            -- The game's protected windows (the in-game Shop) can't be
            -- looked into: a Lua error on every click there (user,
            -- 2026-10-31). They're never Goldsmith.
            if f.IsForbidden and f:IsForbidden() then return false end
            f = f.GetParent and f:GetParent()
        end
        return false
    end
    local clicks = CreateFrame("Frame")
    clicks:RegisterEvent("GLOBAL_MOUSE_DOWN")
    clicks:SetScript("OnEvent", function()
        if not frame:IsShown() then return end
        local focus = (GetMouseFoci and GetMouseFoci()[1]) or (GetMouseFocus and GetMouseFocus())
        if not focus then return end
        if IsInside(focus, frame) then
            inFront = true
            return
        end
        for _, window in ipairs(GameWindows()) do
            if window ~= frame and window:IsShown() and IsInside(focus, window) then
                inFront = false
                return
            end
        end
    end)

    -- Peek: while Alt is held, the window fades nearly away and clicks go
    -- through it to the world, to click the auctioneer or the mailbox
    -- behind it without dragging the window aside (user, 2026-10-17).
    -- Every part that takes the mouse is switched off and put back on
    -- release. Read each frame while the window shows, like Ctrl for hovers.
    local PEEK_ALPHA = 0.15
    local peeking, muted = false, {}
    local function SetPeek(on)
        if on == peeking then return end
        peeking = on
        if on then
            local owner = GameTooltip:IsShown() and GameTooltip:GetOwner()
            if owner and IsInside(owner, frame) then GameTooltip:Hide() end
            local function Mute(f)
                -- Protected frames can't change in combat (Goldsmith has
                -- none, but other addons' frames could sit inside it)
                if f:IsMouseEnabled() and not (InCombatLockdown() and f:IsProtected()) then
                    f:EnableMouse(false)
                    muted[#muted + 1] = f
                end
                for _, child in ipairs({ f:GetChildren() }) do Mute(child) end
            end
            Mute(frame)
            frame:SetAlpha(PEEK_ALPHA)
        else
            for _, f in ipairs(muted) do
                if not (InCombatLockdown() and f:IsProtected()) then f:EnableMouse(true) end
            end
            muted = {}
            frame:SetAlpha(1)
        end
    end
    -- The modifier is a setting (Settings > Keys > See through Goldsmith); any
    -- other key is the binding Hold to see through (Bindings.xml)
    local MODIFIERS = { alt = IsAltKeyDown }
    local peekBound = false
    function addon:PeekBinding(down) peekBound = down and true or false end
    local peek = CreateFrame("Frame", nil, frame)
    peek:SetScript("OnUpdate", function()
        -- Shift or Ctrl, saved while they were choices for a day, are Alt
        local setting = addon:Setting("peekKey")
        local held = setting ~= "off" and (MODIFIERS[setting] or IsAltKeyDown) or nil
        SetPeek(peekBound or (held ~= nil and held()))
    end)
    frame:HookScript("OnHide", function() SetPeek(false) end)

    -- Every key goes on to the game except an Escape Goldsmith used, and
    -- that is let go again on the next frame, so Goldsmith never holds on to
    -- the keyboard (it would swallow movement keys in combat, where it can't
    -- be changed)
    local function PassKeysOn()
        if not InCombatLockdown() then frame:SetPropagateKeyboardInput(true) end
    end
    frame:SetScript("OnKeyDown", function(self, key)
        if key ~= "ESCAPE" or InCombatLockdown() then return end
        local handled = false
        if addon.HelpModeActive and addon:HelpModeActive() then
            addon:ExitHelpMode(); handled = true
        elseif GoldsmithSettings and GoldsmithSettings:IsShown() then
            GoldsmithSettings:Hide(); handled = true
        elseif InFront() then
            self:Hide(); handled = true
        end
        if handled then
            self:SetPropagateKeyboardInput(false)
            C_Timer.After(0, PassKeysOn)
        end
    end)
    frame:HookScript("OnShow", PassKeysOn)

    -- Keyboard setup can't happen in combat (a /reload mid-fight); until
    -- it's done, and in any fight, the game's Escape closes Goldsmith along
    -- with everything else
    local keysReady = false
    local function SetUpKeys()
        if keysReady or InCombatLockdown() then return end
        frame:SetPropagateKeyboardInput(true)
        frame:EnableKeyboard(true)
        keysReady = true
    end
    local combat = CreateFrame("Frame")
    combat:RegisterEvent("PLAYER_REGEN_DISABLED")
    combat:RegisterEvent("PLAYER_REGEN_ENABLED")
    combat:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            if not tContains(UISpecialFrames, "GoldsmithWindow") then tinsert(UISpecialFrames, "GoldsmithWindow") end
        else
            tDeleteItem(UISpecialFrames, "GoldsmithWindow")
            SetUpKeys()
            PassKeysOn()
        end
    end)
    if InCombatLockdown() then
        tinsert(UISpecialFrames, "GoldsmithWindow")
    else
        SetUpKeys()
    end

    -- Header: drag it to move the window
    local header = UI.Panel(frame, "header")
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEADER_HEIGHT)
    -- The header and the tab strip both move the window (buttons on them
    -- still take their own clicks)
    local function MakeDragHandle(handle)
        handle:EnableMouse(true)
        handle:RegisterForDrag("LeftButton")
        handle:SetScript("OnDragStart", function() frame:StartMoving() end)
        handle:SetScript("OnDragStop", function()
            frame:StopMovingOrSizing()
            local point, _, relativePoint, x, y = frame:GetPoint()
            ui.point, ui.relativePoint, ui.x, ui.y = point, relativePoint, x, y
        end)
    end
    MakeDragHandle(header)

    -- The resize grip, bottom right: drag for a wider window, double-click
    -- for the normal width
    if frame.SetResizable then
        frame:SetResizable(true)
        local function Bounds()
            if frame.SetResizeBounds then frame:SetResizeBounds(WIDTH, HEIGHT, MaxWidth(), HEIGHT) end
        end
        Bounds()
        local grip = CreateFrame("Button", nil, frame)
        -- Bigger than the chat window's, and off a faction frame's thick border
        -- onto the dark panel: on the Alliance border it was hard to see
        -- (user, 2026-11-13)
        local inset = framePad > 0 and 9 or 3
        grip:SetSize(20, 20)
        -- 1 px more to the left there, so its point lines up with the
        -- border corner's (user, 2026-11-13)
        local left = framePad > 0 and inset + 1 or inset
        grip:SetPoint("BOTTOMRIGHT", -left, inset)
        -- Above the frame art: the Alliance and Horde frames are drawn high
        -- up and over the corner, which hid it (user, 2026-11-13)
        grip:SetFrameLevel(math.max(frame:GetFrameLevel(), gameArt and gameArt.topLevel or 0) + 80)
        grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
        grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
        grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
        local function Save()
            local w = math.floor(frame:GetWidth() + 0.5)
            ui.width = w > WIDTH and w or nil
            local point, _, relativePoint, x, y = frame:GetPoint()
            ui.point, ui.relativePoint, ui.x, ui.y = point, relativePoint, x, y
        end
        grip:SetScript("OnMouseDown", function(_, button)
            if button ~= "LeftButton" then return end
            Bounds()
            UI.BeginSizing()
            frame:StartSizing("BOTTOMRIGHT")
        end)
        grip:SetScript("OnMouseUp", function()
            frame:StopMovingOrSizing()
            UI.EndSizing()
            Save()
        end)
        -- Let go off the grip, or the window hidden mid-drag: still ends it
        frame:HookScript("OnHide", function() if UI.sizing then UI.EndSizing() end end)
        grip:SetScript("OnDoubleClick", function()
            frame:SetWidth(WIDTH)
            Save()
        end)
        grip:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Drag: make the window wider", 1, 1, 1)
            GameTooltip:AddLine("Double-click: normal width", 1, 1, 1)
            GameTooltip:Show()
        end)
        grip:SetScript("OnLeave", GameTooltip_Hide)
        frame.resizeGrip = grip
        -- The help line along the bottom stops short of it
        frame.gripRoom = left + 20 + 6
    end

    -- Logo mark (hammer and ingot, Media\Logo.tga) beside the name
    local logo = header:CreateTexture(nil, "ARTWORK")
    logo:SetSize(30, 30)
    logo:SetTexture("Interface\\AddOns\\Goldsmith\\Media\\Logo")
    logo:SetPoint("LEFT", 14, 0)
    local title = UI.Text(header, "title")
    title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
    title:SetText("GOLDSMITH")
    -- The game's title bar and portrait say it instead; the filters start
    -- past the portrait, under the title bar
    if game then
        logo:Hide()
        title:ClearAllPoints()
        title:SetPoint("LEFT", header, "LEFT", 54, -10)
        title:SetText("")
    end

    local Refresh -- defined below

    local professionButton = UI.Dropdown(header, 170, function(root)
        root:CreateTitle("Show profession")
        local options = { "All" }
        for _, prof in ipairs(addon:GetProfessions()) do table.insert(options, prof) end
        for _, prof in ipairs(options) do
            root:CreateRadio(ProfessionLabel(prof),
                function() return ui.profession == prof end,
                function() ui.profession = prof; Refresh() end)
        end
    end)
    professionButton:SetPoint("LEFT", title, "RIGHT", 20, 0)

    local rangeButton = UI.Dropdown(header, 120, function(root)
        root:CreateTitle("Show")
        for _, r in ipairs(addon.DATE_RANGES) do
            root:CreateRadio(r.label,
                function() return ui.range == r.key end,
                function() ui.range = r.key; Refresh() end)
        end
    end)
    rangeButton:SetPoint("LEFT", professionButton, "RIGHT", 8, 0)

    -- Which expansions' items every tab lists (IsExpansionShown); starts on
    -- the current one
    local expansionButton = UI.Dropdown(header, 130, function(root)
        root:CreateTitle("Show items from")
        for _, expansionID in ipairs(addon:GetFilterExpansions()) do
            root:CreateCheckbox(addon:GetExpansionName(expansionID),
                function() return addon:IsExpansionShown(expansionID) end,
                function()
                    addon:SetExpansionShown(expansionID, not addon:IsExpansionShown(expansionID))
                    Refresh()
                end)
        end
        root:CreateDivider()
        root:CreateButton("Current expansion only", function()
            ui.expansions = nil
            Refresh()
        end)
        root:CreateButton("All expansions", function()
            ui.expansions = {}
            for _, expansionID in ipairs(addon:GetFilterExpansions()) do ui.expansions[expansionID] = true end
            Refresh()
        end)
    end)
    expansionButton:SetPoint("LEFT", rangeButton, "RIGHT", 8, 0)
    -- Forever has one expansion: nothing to pick
    if addon.isForever then expansionButton:SetAlpha(0); expansionButton:EnableMouse(false); expansionButton:SetWidth(1) end

    -- Forever: only the faction you're on (OnlyMyFaction), ticked until
    -- you untick it. Shown once you have characters on both sides.
    local factionCheck
    if addon.isForever then
        local side = UnitFactionGroup and UnitFactionGroup("player")
        side = (side == "Alliance" or side == "Horde") and side or nil
        factionCheck = UI.Checkbox(header, "Only " .. (side or "my faction"), function(checked)
            addon:SetOnlyMyFaction(checked)
        end)
        factionCheck:SetPoint("LEFT", rangeButton, "RIGHT", 14, 0)
        UI.SetTooltip(factionCheck, function(tooltip)
            tooltip:AddLine(factionCheck.label:GetText(), 1, 1, 1)
            -- Short, like the Crafts filters: no Ctrl (user, 2026-12-26)
            tooltip:AddLine("The other faction's characters, stock and sales are left out: their AH and mail are apart from yours.",
                0.8, 0.8, 0.8, true)
            tooltip:AddLine("Untick to see both. Stats always counts both.", 0.6, 0.6, 0.6, true)
        end, "ANCHOR_BOTTOM")
        factionCheck:Hide()
    end

    local closeButton = UI.IconButton(header, 34, "X", nil, function() frame:Hide() end,
        { font = "close", hoverColor = "loss" })
    UI.SetTooltip(closeButton, function(tooltip)
        local key = addon:BindingKeyText("GOLDSMITH_TOGGLE")
        tooltip:AddLine(key and ("Close (Esc or " .. key .. ")") or "Close (Esc)", 1, 1, 1)
    end, "ANCHOR_BOTTOM")
    closeButton:SetPoint("RIGHT", -8, 0)
    -- The game's close button, in the title bar's corner
    if game then
        closeButton:Hide()
        closeButton:SetWidth(1)
    end

    -- Help mode (HelpMode.lua): the window's only "?", so explanations are
    -- there when asked for without question marks everywhere (user,
    -- 2026-10-15)
    local helpButton = UI.IconButton(header, 34, "?", nil, function() addon:ToggleHelpMode() end,
        { font = "close" })
    helpButton:SetPoint("RIGHT", closeButton, "LEFT", -2, 0)
    UI.SetTooltip(helpButton, function(tooltip)
        tooltip:AddLine("What's this?", 1, 1, 1)
        tooltip:AddLine("Click, then click any part of the window to see what it's for.", 0.8, 0.8, 0.8, true)
    end, "ANCHOR_BOTTOM")
    -- World of Warcraft theme: in the title bar next to the game's close
    -- button, which gets the close hover
    if game then
        helpButton:ClearAllPoints()
        helpButton:SetSize(18, 24)
        helpButton:SetPoint("RIGHT", gameClose, "LEFT", -8, 0)
        -- The game's red "?" from the menu bar (its Help button), so it
        -- reads as the game's own (user, 2026-10-31: the plain "?" was hard
        -- to see). Copied from that button, since a guessed art name was
        -- wrong; a gold "?" if it isn't there.
        local function CopyArt(from, set, blend)
            if not from then return false end
            local atlas = from:GetAtlas()
            if atlas then
                set(helpButton, atlas, blend)
            else
                local file = from:GetTexture()
                if not file then return false end
                local setTexture = set == helpButton.SetNormalAtlas and helpButton.SetNormalTexture
                    or set == helpButton.SetPushedAtlas and helpButton.SetPushedTexture
                    or helpButton.SetHighlightTexture
                setTexture(helpButton, file, blend)
            end
            return true
        end
        -- Forever: the game's art for these isn't there, so both buttons drew
        -- nothing and help mode had no button (user, 2026-11-19). A gold "?".
        local source = not addon.isForever and _G.HelpMicroButton
        if source and CopyArt(source:GetNormalTexture(), helpButton.SetNormalAtlas) then
            helpButton.label:Hide()
            helpButton.hover:SetAlpha(0)
            CopyArt(source:GetPushedTexture(), helpButton.SetPushedAtlas)
            CopyArt(source:GetHighlightTexture(), helpButton.SetHighlightAtlas, "ADD")
            -- Texture files come with the part of the file to show
            for _, pair in ipairs({ { source:GetNormalTexture(), helpButton:GetNormalTexture() },
                                    { source:GetPushedTexture(), helpButton:GetPushedTexture() } }) do
                if pair[1] and pair[2] and not pair[1]:GetAtlas() then pair[2]:SetTexCoord(pair[1]:GetTexCoord()) end
            end
        else
            helpButton:SetSize(22, 22)
            helpButton.label:SetTextColor(addon:Color("gold"))
            helpButton:HookScript("OnLeave", function(self) self.label:SetTextColor(addon:Color("gold")) end)
        end
        -- Its own parent above the frame art: the header (its parent) sits
        -- under the title bar
        helpButton:SetParent(frame)
        helpButton:SetFrameLevel(gameArt.topLevel + 5)
        -- The game's own help button, the "i" beside the portrait as on the
        -- Adventure Guide, with its yellow hover (user, 2026-10-31). The
        -- red "?" above stays only if the game's button can't be made.
        local ok, info = false, nil
        if not addon.isForever then ok, info = pcall(CreateFrame, "Button", nil, frame, "MainHelpPlateButton") end
        if ok and info then
            info:SetPoint("TOPLEFT", frame, "TOPLEFT", 39 - framePad, 20 + framePad)
            info:SetFrameLevel(gameArt.topLevel + 6)
            info:SetScript("OnClick", function() addon:ToggleHelpMode() end)
            -- The game's yellow hover box (see-through, the game's wording)
            -- looked off (user, 2026-10-31): the same tooltip as the "?"
            info:SetScript("OnEnter", nil)
            info:SetScript("OnLeave", nil)
            UI.SetTooltip(info, function(tooltip)
                tooltip:AddLine("What's this?", 1, 1, 1)
                tooltip:AddLine("Click, then click any part of the window to see what it's for.", 0.8, 0.8, 0.8, true)
            end, "ANCHOR_RIGHT")
            helpButton:Hide()
            helpButton = info
        end
        UI.SetTooltip(gameClose, function(tooltip)
            local key = addon:BindingKeyText("GOLDSMITH_TOGGLE")
            tooltip:AddLine(key and ("Close (Esc or " .. key .. ")") or "Close (Esc)", 1, 1, 1)
        end, "ANCHOR_BOTTOM")
    end

    -- Between the filters and the help button, on two lines when it
    -- doesn't fit
    local priceText = UI.Text(header, "small", "muted", "RIGHT")
    priceText:SetPoint("LEFT", expansionButton, "RIGHT", 12, 0)
    priceText:SetPoint("RIGHT", helpButton, "LEFT", -10, 0)
    -- The help button moved up to the title bar
    if game then priceText:SetPoint("RIGHT", header, "RIGHT", -12, -10) end
    priceText:SetWordWrap(true)
    priceText:SetMaxLines(2)
    -- Without Auctionator: a hover on where prices come from, and how to
    -- get fresher ones (user, 2026-10-09: encourage Auctionator)
    local priceHover = CreateFrame("Frame", nil, header)
    -- Only over the words: the label spans the header's middle (it's
    -- right-aligned), and its hover covered Forever's Only Alliance
    -- checkbox (user, 2026-12-25). Width set with the text, below.
    priceHover:SetPoint("TOPRIGHT", priceText, "TOPRIGHT")
    priceHover:SetPoint("BOTTOMRIGHT", priceText, "BOTTOMRIGHT")
    priceHover:SetWidth(60)
    priceHover:EnableMouse(true)
    UI.SetTooltip(priceHover, function(tooltip)
        tooltip:AddLine("AH prices", 1, 1, 1)
        -- Every source there is, so the label above ("TSM", "Goldsmith
        -- scan") is always among them (user, 2026-10-23: the label said
        -- TSM, the hover didn't mention it)
        local sources = {}
        if addon:Setting("ahScan") then table.insert(sources, "Goldsmith's AH scans") end
        if addon:HasAuctionator() then table.insert(sources, "Auctionator's scans") end
        if addon:HasTSM() then table.insert(sources, "TSM") end
        table.insert(sources, "Goldsmith Data (the region's prices, updated daily)")
        table.insert(sources, "your AH searches")
        local list = #sources > 1 and (table.concat(sources, ", ", 1, #sources - 1) .. " and " .. sources[#sources]) or sources[1]
        tooltip:AddLine("From " .. list .. ". The label above says which one prices use now.", 0.8, 0.8, 0.8, true)
        if addon:HasTSM() then
            addon:Explain(tooltip, "TSM's prices come from the TSM app and Goldsmith can't tell how old they are. After a reload, TSM is used over a Goldsmith scan more than an hour old: scan again (or search) for the freshest prices.")
        end
        if not addon:HasAuctionator() then
            local r, g, b = addon:Color("gold")
            tooltip:AddLine("Tip: with Auctionator, one scan refreshes every price.", r, g, b, true)
        end
        -- The scan from another realm group (the label says "materials only")
        local elsewhere = addon:OwnScanElsewhere()
        if elsewhere then
            local r, g, b = addon:Color("warning")
            tooltip:AddLine(" ")
            tooltip:AddLine(string.format("Your last Goldsmith scan was on %s, another group of realms. Materials, food, potions and gems are one AH for the whole region, so their prices from it hold here. Gear isn't: it uses TSM or Auctionator here until you scan this AH.",
                elsewhere), r, g, b, true)
        end
    end, "ANCHOR_BOTTOM")

    -- Tabs
    local tabArea = UI.Panel(frame, "header")
    tabArea:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    tabArea:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
    tabArea:SetHeight(TAB_HEIGHT)
    MakeDragHandle(tabArea)
    local headerLine = UI.Line(frame, "border")
    headerLine:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
    headerLine:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT")
    headerLine:SetHeight(1)
    -- A gold line under the tabs separates the header from the screen
    local tabLine = UI.Line(frame, "borderGold")
    tabLine:SetPoint("TOPLEFT", tabArea, "BOTTOMLEFT")
    tabLine:SetPoint("TOPRIGHT", tabArea, "BOTTOMRIGHT")
    tabLine:SetHeight(2)

    -- Clicking the tab you're on takes it back to its home view (e.g. from a
    -- craft plan to the Crafts list)
    local ResetView, LeaveView -- defined below
    -- Forever: the trade company's tab after Items, named for your
    -- faction's (TradeTab.lua; user, 2026-11-20)
    if addon.isForever and not TABS.trade then
        TABS.trade = true
        table.insert(TABS, 6, { key = "trade", label = addon:TradeCompanyName() })
    end
    local tabBar = UI.TabBar(tabArea, TABS, function(key)
        if key == ui.tab then ResetView(key) else LeaveView(ui.tab) end
        ui.tab = key
        Refresh()
    end)
    tabBar:SetPoint("TOPLEFT", 10, 0)
    tabBar:SetPoint("TOPRIGHT", 0, 0)

    -- World of Warcraft theme: the game's tabs hang under the window, as on
    -- the character or professions window. Clicks go through the hidden
    -- tab bar, so both stay in step.
    if game then
        tabBar:Hide()
        frame.Tabs = {}
        for i, tab in ipairs(TABS) do
            local button = CreateFrame("Button", "GoldsmithWindowTab" .. i, frame, "PanelTabButtonTemplate")
            button:SetID(i)
            button:SetText(tab.label)
            addon:TintFrameArt(button)
            PanelTemplates_TabResize(button, 0)
            if i == 1 then
                button:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 12, 2 - framePad)
            else
                button:SetPoint("TOPLEFT", frame.Tabs[i - 1], "TOPRIGHT", 3, 0)
            end
            button:SetScript("OnClick", function()
                PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
                tabBar.buttons[tab.key]:Click()
            end)
            frame.Tabs[i] = button
        end
        PanelTemplates_SetNumTabs(frame, #TABS)
        hooksecurefunc(tabBar, "Select", function(_, key)
            for i, tab in ipairs(TABS) do
                if tab.key == key then
                    PanelTemplates_SetTab(frame, i)
                    -- The game turns the current tab's button off, so
                    -- clicking it never reached the home view (user,
                    -- 2026-11-06: stuck on a plan after clicking Crafts)
                    frame.Tabs[i]:Enable()
                end
            end
        end)
        -- The gold line under the old tabs isn't the game's
        tabLine:Hide()
        headerLine:Hide()
    end

    -- Settings > Display > Trade company off hides its tab, the next tab
    -- moving up (user, 2026-11-20: "people that don't care about it")
    function addon:UpdateTradeTab()
        local index
        for i, tab in ipairs(TABS) do if tab.key == "trade" then index = i end end
        if not index then return end
        local on = addon:Setting("tradeRep") ~= false
        local nextTab, prevTab = TABS[index + 1], TABS[index - 1]
        local button = tabBar.buttons.trade
        button:SetShown(on and not game)
        if nextTab then
            local after = tabBar.buttons[nextTab.key]
            after:ClearAllPoints()
            after:SetPoint("LEFT", on and button or tabBar.buttons[prevTab.key], "RIGHT", 2, 0)
        end
        if game then
            frame.Tabs[index]:SetShown(on)
            if frame.Tabs[index + 1] then
                frame.Tabs[index + 1]:ClearAllPoints()
                frame.Tabs[index + 1]:SetPoint("TOPLEFT", frame.Tabs[on and index or index - 1], "TOPRIGHT", 3, 0)
            end
        end
        if not on and ui.tab == "trade" then
            ui.tab = "overview"
            tabBar:Select("overview")
        end
        if frame:IsShown() and Refresh then Refresh() end
    end
    addon:UpdateTradeTab()

    -- Settings: at the right end of the tabs, under the close button (user,
    -- 2026-10-06: the header was crowded). The panel opens below the tabs,
    -- so the button stays visible to close it again.
    local settings = addon:CreateSettingsPanel(frame)
    settings:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -(HEADER_HEIGHT + TAB_HEIGHT + 4))
    -- Down to the window's bottom and no further, for small screens; the
    -- page scrolls inside (user, 2026-10-25)
    settings:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 8)
    -- The window fades behind the settings so they stand out (user,
    -- 2026-10-25). On a layer between the two; a click on it closes them.
    local shade = CreateFrame("Frame", nil, frame)
    shade:SetAllPoints(frame)
    shade:SetFrameStrata("HIGH")
    shade:EnableMouse(true)
    shade:Hide()
    local shadeTexture = shade:CreateTexture(nil, "BACKGROUND")
    shadeTexture:SetAllPoints()
    shadeTexture:SetColorTexture(0, 0, 0, 0.5)
    shade:SetScript("OnMouseDown", function() settings:Hide() end)
    settings:HookScript("OnShow", function() shade:Show() end)
    settings:HookScript("OnHide", function() shade:Hide() end)
    local settingsButton = UI.Button(tabArea, "Settings", 80, 24, function()
        settings:SetShown(not settings:IsShown())
    end)
    settingsButton:SetPoint("RIGHT", -8, 0)
    -- Red while Goldsmith has hit an error you haven't seen (Report.lua)
    -- Inside the button, a little smaller: on its border it looked big
    -- (user, 2026-10-27)
    addon:ErrorDot(settingsButton, -6, -6, 6)
    -- Above the tab bar, which spans the whole row
    settingsButton:SetFrameLevel(tabBar:GetFrameLevel() + 5)

    -- "Filtered: Alchemy +1  x": shown while anything narrows what this tab
    -- lists (the header's profession, or the tab's own filters, see
    -- ActiveFilters). A filter set an hour ago otherwise shortens lists with
    -- no sign of it (design review, 2026-10-09). Click clears them all.
    local ActiveFilters, UpdateFilterChip -- defined below
    local filterChip = UI.Button(tabArea, "", 180, 24, function()
        for _, f in ipairs(ActiveFilters()) do f.clear() end
        Refresh()
    end)
    UI.Style(filterChip, "highlight", "borderGold")
    filterChip:HookScript("OnLeave", function(self) self:SetBackdropBorderColor(addon:Color("borderGold")) end)
    filterChip.label:SetTextColor(addon:Color("gold"))
    -- The x apart from the text, so a long label cut short ("Only Moxa
    -- Deep...") keeps it: the x says what a click does, the text is seldom
    -- read (user, 2026-12-26)
    filterChip.x = UI.Text(filterChip, "button", "gold", "RIGHT")
    filterChip.x:SetPoint("RIGHT", -10, 0)
    filterChip.x:SetText("x")
    filterChip.label:ClearAllPoints()
    filterChip.label:SetPoint("LEFT", 8, 0)
    filterChip.label:SetPoint("RIGHT", filterChip.x, "LEFT", -6, 0)
    filterChip.label:SetWordWrap(false)
    filterChip:HookScript("OnEnter", function(self) self.x:SetTextColor(1, 1, 1) end)
    filterChip:HookScript("OnLeave", function(self) self.x:SetTextColor(addon:Color("gold")) end)
    filterChip:SetPoint("RIGHT", settingsButton, "LEFT", -8, 0)
    -- Forever's tabs reach the Settings button (the trade company's long
    -- name): the chip covered History (user, 2026-11-20). It goes in the
    -- header after the date dropdown there, where Forever has no
    -- expansion filter. The game's tabs hang under the window: room there.
    if addon.isForever and not game then
        filterChip:ClearAllPoints()
        filterChip:SetPoint("LEFT", expansionButton, "RIGHT", 12, 0)
    end
    filterChip:SetFrameLevel(tabBar:GetFrameLevel() + 5)
    filterChip:Hide()
    UI.SetTooltip(filterChip, function(tooltip)
        tooltip:AddLine("Filtered", 1, 1, 1)
        tooltip:AddLine("This tab isn't showing everything:", 0.8, 0.8, 0.8, true)
        local r, g, b = addon:Color("gold")
        for _, f in ipairs(ActiveFilters()) do tooltip:AddLine("  " .. f.label, r, g, b) end
        addon:ClickHint(tooltip, "Click to clear them", true)
    end, "ANCHOR_BOTTOM")
    UI.SetTooltip(settingsButton, function(tooltip)
        tooltip:AddLine("Settings", 1, 1, 1)
        tooltip:AddLine("Costs, prices and thresholds, item tooltips, chat messages, which characters count, and Help.", 0.8, 0.8, 0.8, true)
        if addon:HasNewErrors() then
            local r, g, b = addon:Color("loss")
            tooltip:AddLine("Goldsmith hit an error: Support and feedback has a bug report to copy.", r, g, b, true)
        end
    end, "ANCHOR_BOTTOM")

    -- Screens
    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", tabArea, "BOTTOMLEFT", 20, -16)
    content:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 16 + LEGEND_HEIGHT)
    -- World of Warcraft theme: the screens sit in one sunken panel, with
    -- the Goldsmith mark faint behind them and filigree in its lower
    -- corners, as the game's Professions and Collections windows are built
    -- (user, 2026-10-31: boxed borders alone read as a web page)
    if game then
        local ok, inset = pcall(CreateFrame, "Frame", nil, frame, "InsetFrameTemplate")
        if ok and inset then
            inset:SetPoint("TOPLEFT", content, "TOPLEFT", -10, 10)
            inset:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 10, -8)
            inset:SetFrameLevel(gameArt.topLevel + 1)
            content:SetFrameLevel(gameArt.topLevel + 3)
            local mark = inset:CreateTexture(nil, "ARTWORK")
            mark:SetTexture("Interface\\AddOns\\Goldsmith\\Media\\Logo")
            mark:SetSize(320, 320)
            mark:SetPoint("CENTER")
            mark:SetDesaturated(true)
            mark:SetAlpha(0.06)
            -- Alliance and Horde: the faction's crest, in its colors
            local theme = addon.theme
            if theme.emblem then
                mark:SetTexture(theme.emblem)
                mark:SetDesaturated(false)
                mark:SetAlpha(theme.emblemAlpha or 0.08)
                if theme.emblemSize then mark:SetSize(theme.emblemSize, theme.emblemSize) end
            end
            -- The faction's color washed down from the top
            if theme.insetWash then
                local w = theme.insetWash
                local wash = inset:CreateTexture(nil, "BORDER")
                wash:SetTexture("Interface\\Buttons\\WHITE8x8")
                wash:SetGradient("VERTICAL", CreateColor(w[1], w[2], w[3], 0), CreateColor(w[1], w[2], w[3], w[4]))
                wash:SetPoint("TOPLEFT", 3, -3)
                wash:SetPoint("TOPRIGHT", -3, -3)
                wash:SetPoint("BOTTOM", inset, "CENTER")
            end
            -- The achievement window's carved corner, turned for each side.
            -- Over the screens, so the boxes' edges run behind it (user,
            -- 2026-10-31); it doesn't take the mouse.
            local CORNER = "Interface\\AchievementFrame\\UI-Achievement-WoodBorder-Corner"
            local carved = CreateFrame("Frame", nil, frame)
            carved:SetAllPoints(inset)
            carved:SetFrameLevel(content:GetFrameLevel() + 60)
            carved:EnableMouse(false)
            for _, c in ipairs({ { "BOTTOMLEFT", 0, 1, 1, 0 }, { "BOTTOMRIGHT", 1, 0, 1, 0 } }) do
                local corner = carved:CreateTexture(nil, "OVERLAY")
                corner:SetTexture(CORNER)
                corner:SetTexCoord(c[2], c[3], c[4], c[5])
                corner:SetSize(64, 64)
                corner:SetPoint(c[1], inset, c[1], 0, 0)
            end
        end
    end

    -- What clicks do on the screen showing (view.legend), along the bottom
    -- edge in the same place on every tab
    local legendLine = UI.Line(frame, "border")
    legendLine:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, LEGEND_HEIGHT + 8)
    legendLine:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, LEGEND_HEIGHT + 8)
    legendLine:SetHeight(1)
    local legend = UI.Text(frame, "small", "muted")
    legend:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 20, 8)
    legend:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -20, 8)
    legend:SetJustifyH("LEFT")
    legend:SetWordWrap(false)
    -- Keys worth remembering, at the right end of the same line (user,
    -- 2026-10-17: a reminder of the peek and close keys): only what fits
    -- beside the click legend, most useful first
    local keysText = UI.Text(frame, "small", "muted", "RIGHT")
    -- Short of the resize grip: "CTRL-G: close" ran under it (user, 2026-11-13)
    keysText:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -math.max(20, frame.gripRoom or 0), 8)
    keysText:SetWordWrap(false)
    -- The whole line, clicks and keys, for help mode's outline
    local legendArea = CreateFrame("Frame", nil, frame)
    legendArea:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18, 5)
    legendArea:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -math.max(18, frame.gripRoom or 0), 5)
    legendArea:SetHeight(LEGEND_HEIGHT)
    local function KeyPart(key, text)
        return addon:Colorize(key .. ":", "text") .. " " .. addon:Colorize(text, "muted")
    end
    local function KeyReminders(tab)
        local parts = {}
        local bound = addon:BindingKeyText("GOLDSMITH_PEEK")
        local peekKey = addon:Setting("peekKey") ~= "off" and "Hold Alt" or (bound and ("Hold " .. bound))
        if peekKey then table.insert(parts, KeyPart(peekKey, "see through")) end
        local open = addon:BindingKeyText("GOLDSMITH_OPEN_ITEM")
        if open and tab == "items" then table.insert(parts, KeyPart(open .. " on any item", "open it here")) end
        local toggle = addon:BindingKeyText("GOLDSMITH_TOGGLE")
        if toggle then table.insert(parts, KeyPart(toggle, "close")) end
        return parts
    end
    local function FillLegend(text, tab)
        legend:SetText(text)
        local room = frame:GetWidth() - 20 - math.max(20, frame.gripRoom or 0) - legend:GetUnboundedStringWidth() - 24
        local shown = {}
        local sep = addon:Colorize("  ·  ", "dim")
        for _, part in ipairs(KeyReminders(tab)) do
            table.insert(shown, part)
            keysText:SetText(table.concat(shown, sep))
            if keysText:GetUnboundedStringWidth() > room then
                table.remove(shown)
                break
            end
        end
        keysText:SetText(table.concat(shown, sep))
        legend:ClearAllPoints()
        legend:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 20, 8)
        legend:SetPoint("BOTTOMRIGHT", keysText, "BOTTOMLEFT", -12, 0)
    end

    local created = {} -- key -> { frame, view, def }
    -- For the tour (Tour.lua): a tab's screen, once it has been opened
    function addon:GetTabScreen(key) return created[key] end
    function addon:CurrentTab() return ui.tab end
    -- Also for help mode (HelpMode.lua)
    addon.tourParts = {
        filters = { professionButton, expansionButton },
        price = priceText,
        settings = settingsButton,
        legend = legendArea,
        tabs = tabBar.buttons,
        tabArea = tabArea,
        filterChip = filterChip,
        close = gameClose or closeButton,
        help = helpButton,
    }
    local function GetScreen(key)
        if created[key] then return created[key] end
        local def = views[key]
        local screen = CreateFrame("Frame", nil, content)
        if FIXED_TABS[key] then
            -- Laid out for the normal width: that, centered
            screen:SetPoint("TOP")
            screen:SetPoint("BOTTOM")
            screen:SetWidth(CONTENT_WIDTH)
        else
            screen:SetAllPoints()
        end
        local view = def.create(screen)
        created[key] = { frame = screen, view = view, def = def }
        return created[key]
    end

    ResetView = function(key)
        local screen = created[key]
        if screen and screen.def.reset then screen.def.reset(screen.view) end
    end
    LeaveView = function(key)
        local screen = created[key]
        if screen and screen.def.leave then screen.def.leave(screen.view) end
    end

    -- What narrows the current tab: the header's profession (the Queue
    -- isn't filtered by it), then the tab's own (view.filters). Dates and
    -- expansions aren't counted: they're always set to something and the
    -- header shows them.
    local UNFILTERED_BY_PROFESSION = { queue = true, stats = true }
    ActiveFilters = function()
        local list = {}
        if ui.profession ~= "All" and not UNFILTERED_BY_PROFESSION[ui.tab] then
            table.insert(list, { label = ui.profession, clear = function() ui.profession = "All" end })
        end
        local screen = created[ui.tab]
        if screen and screen.def.filters then
            for _, f in ipairs(screen.def.filters(screen.view)) do table.insert(list, f) end
        end
        -- The tab's search counts too, so clearing filters clears it (user,
        -- 2026-11-18: "if i am clearing filters i have to also clear the
        -- search")
        local view = screen and screen.view
        local text = view and view.searchBox and type(view.search) == "string"
            and view.search:match("^%s*(.-)%s*$") or ""
        if text ~= "" then
            table.insert(list, { label = '"' .. text .. '"', clear = function()
                view.search = ""
                view.searchBox:SetText("")
                view.searchBox:ClearFocus()
            end })
        end
        return list
    end
    -- Where the chip goes: a tab can put it at the right end of its search
    -- row (def.filterChipSpot returns that row's frame; user, 2026-12-25),
    -- else the header
    local FILTER_CHIP_MOST = 200
    local function PlaceFilterChip()
        local screen = created[ui.tab]
        local spot = screen and screen.def.filterChipSpot and screen.def.filterChipSpot(screen.view)
        filterChip:ClearAllPoints()
        if spot then
            filterChip:SetPoint("TOPRIGHT", spot, "TOPRIGHT", 0, 0)
            filterChip:SetFrameLevel(spot:GetFrameLevel() + 10)
            return
        end
        if addon.isForever and not addon.theme.game then
            filterChip:SetPoint("LEFT", factionCheck and factionCheck:IsShown() and factionCheck or expansionButton, "RIGHT", 12, 0)
        else
            filterChip:SetPoint("RIGHT", settingsButton, "LEFT", -8, 0)
        end
        filterChip:SetFrameLevel(tabBar:GetFrameLevel() + 5)
    end
    UpdateFilterChip = function()
        -- The click legend changes with the screen too (a plan, an item's
        -- page), so it's redrawn at the same moments
        local screen = created[ui.tab]
        FillLegend(screen and screen.def.legend
            and addon:ClickLegendText(screen.def.legend(screen.view)) or "", ui.tab)
        local filters = ActiveFilters()
        -- A screen the filters don't apply to (a plan opened from the
        -- Crafts list) hides the marker (user, 2026-12-26)
        if screen and screen.def.filterChipSpot and screen.def.filterChipSpot(screen.view) == false then
            filters = {}
        end
        filterChip:SetShown(#filters > 0)
        if #filters > 0 then
            PlaceFilterChip()
            filterChip:SetLabel("Filtered: " .. filters[1].label
                .. (#filters > 1 and (" +" .. (#filters - 1)) or ""))
            -- As wide as its text, up to FILTER_CHIP_MOST
            local label = filterChip.label
            local text = label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or label:GetStringWidth()
            filterChip:SetWidth(math.max(math.min(text + 8 + 6 + filterChip.x:GetStringWidth() + 10, FILTER_CHIP_MOST), 80))
        end
    end

    -- Parts of the screen still being worked out. A view calls
    -- state.loading:Begin(part) before the work for a part (a frame) and
    -- :Done(part) once it's filled in; views without ownLoading are
    -- covered whole. The "Loading" covers (UI.Loading) only show once the
    -- work has run LOADING_DELAY: showing them as soon as it waited a frame
    -- made 2-3 frame refreshes flash a cover too quick to read, which looked
    -- glitchy (user, 2026-10-16). They fade in and out (Widgets.lua).
    local LOADING_DELAY = 0.25
    local function HideLoading(part)
        if part.goldsmithLoading then part.goldsmithLoading:FadeOut() end
    end
    local function NewLoading(previous)
        -- Still loading from the refresh this replaces: keep showing it
        local loading = { pending = {}, slow = previous ~= nil and previous.slow }
        function loading:Begin(part)
            self.pending[part] = true
            if self.slow then UI.Loading(part):FadeIn() end
        end
        function loading:Done(part)
            self.pending[part] = nil
            HideLoading(part)
        end
        function loading:ShowAll()
            if self.slow or self.waiting then return end
            self.waiting = true
            C_Timer.After(LOADING_DELAY, function()
                if self.finished then return end
                self.slow = true
                for part in pairs(self.pending) do UI.Loading(part):FadeIn() end
            end)
        end
        function loading:HideAll()
            self.finished = true
            for part in pairs(self.pending) do HideLoading(part) end
            self.pending = {}
        end
        return loading
    end
    local loading -- the refresh in progress, if any

    Refresh = function()
        if not frame:IsShown() then return end
        local valid = false
        for _, tab in ipairs(TABS) do
            if tab.key == ui.tab and not (tab.key == "trade" and addon:Setting("tradeRep") == false) then valid = true end
        end
        if not valid then ui.tab = "overview" end

        professionButton:SetLabel(ProfessionLabel(ui.profession))
        -- Gold while it narrows what's shown, like the Filtered marker
        professionButton.label:SetTextColor(addon:Color(ui.profession ~= "All" and "gold" or "text"))
        rangeButton:SetLabel(addon:GetDateRange(ui.range).label)
        expansionButton:SetLabel(addon:ExpansionFilterLabel())
        if factionCheck then
            local shown = addon:HasOtherFaction()
            factionCheck:SetShown(shown)
            factionCheck:SetChecked(addon:OnlyMyFaction())
        end
        local text, color = PriceSourceText()
        priceText:SetText(text)
        priceText:SetTextColor(addon:Color(color))
        local width = priceText:GetWidth()
        priceHover:SetWidth(math.max(20, math.min(priceText:GetStringWidth() + 4, width > 0 and width or math.huge)))
        if settings:IsShown() then settings:Update() end
        tabBar:Select(ui.tab)
        if addon.OnTourTab then addon.OnTourTab(ui.tab) end

        for key, screen in pairs(created) do
            screen.frame:SetShown(key == ui.tab)
        end
        local screen = GetScreen(ui.tab)
        screen.frame:Show()

        UpdateFilterChip()
        -- Worked out over as many frames as it takes (addon:RunWork); a
        -- newer refresh stops this one
        local previous = loading
        -- Replaced: its delayed covers mustn't show after this point
        if previous then previous.finished = true end
        local this = NewLoading(previous)
        loading = this
        local state = {
            profession = ui.profession,
            range = ui.range,
            since = addon:DateRangeStart(ui.range),
            setProfession = function(prof)
                ui.profession = prof
                Refresh()
            end,
            loading = this,
        }
        if not screen.def.ownLoading then this:Begin(screen.frame) end
        local tab = ui.tab
        addon:RunWork(function()
            screen.def.refresh(screen.view, state)
        end, function()
            this:ShowAll()
        end, function(work)
            this:HideAll()
            -- A link from another screen can set a tab's filter during its
            -- refresh (Items' Cheap materials)
            UpdateFilterChip()
            if loading == this then loading = nil end
            -- /gsm perf waits for this to time a tab
            if addon.OnTabRefreshed then addon.OnTabRefreshed(tab, work) end
        end, tab)
        -- Parts the replaced refresh was loading that this one has already
        -- filled in, or doesn't cover (another tab)
        if previous then
            for part in pairs(previous.pending) do
                if not this.pending[part] then HideLoading(part) end
            end
        end
    end

    frame:SetScript("OnShow", function()
        Refresh()
        -- Bag changes out in the world only mark stock stale (Characters.lua)
        if addon.CountStockIfStale then addon:CountStockIfStale() end
        -- New players: offer the tour once (Tour.lua)
        -- then What's new after an update (WhatsNew.lua)
        C_Timer.After(0.5, function()
            if addon.OfferTour then addon:OfferTour() end
            if addon.OfferNews then addon:OfferNews() end
        end)
    end)
    frame:SetScript("OnHide", function()
        settings:Hide()
        if addon.EndTour then addon:EndTour() end
        if addon.ExitHelpMode then addon:ExitHelpMode() end
        if addon.HideNews then addon:HideNews() end
    end)

    addon.window = frame
    addon.RefreshWindow = Refresh

    -- Opens the window on a tab, for links between screens (e.g. the
    -- Overview's "Best crafts" opening Crafts)
    function addon:ShowTab(key)
        ui.tab = key
        if frame:IsShown() then Refresh() else frame:Show() end
    end

    -- Opens the window with the settings panel (the minimap button's
    -- right-click), on a page when it's given one (the buy list's cog)
    function addon:ShowSettings(page)
        frame:Show()
        settings:Show()
        if type(page) == "string" then settings:Open(page) end
    end

    -- Other files call addon.Refresh when data changes. It empties the
    -- caches (Settings.lua) at once. Data changes come in bursts (AH
    -- searches, bag updates), so the window refreshes once, half a second
    -- after the first of a burst.
    local refreshPending = false
    -- While an AH scan runs, the redraw waits for it: each page of a page
    -- scan asked for one, and the Overview started loading again every
    -- half second until the scan was done (user, 2026-11-18). The scan
    -- refreshes once at its end (Scan.lua); a scan stopped or failed is
    -- caught by the check every second.
    local afterScan = false
    local function RedrawAfterScan()
        if addon.IsScanning and addon:IsScanning() then
            C_Timer.After(1, RedrawAfterScan)
            return
        end
        afterScan = false
        addon.Redraw()
    end
    addon.Refresh = function()
        addon:DataChanged()
        -- Buy next at the AH plans from the same prices (Shop.lua)
        if addon.ShopDataChanged then addon.ShopDataChanged() end
        if addon.IsScanning and addon:IsScanning() then
            if not afterScan then
                afterScan = true
                C_Timer.After(1, RedrawAfterScan)
            end
            return
        end
        addon.Redraw()
    end
    -- The same half-second redraw without emptying the caches: for a change
    -- the cached results don't depend on (the queue: the to-dos and craft
    -- lists only read it for their "queued" label; user, 2026-11-03:
    -- queueing a to-do reloaded the whole Characters tab)
    addon.Redraw = function()
        if frame:IsShown() and not refreshPending then
            refreshPending = true
            C_Timer.After(0.5, function()
                refreshPending = false
                Refresh()
            end)
        end
    end
end

function addon:ToggleWindow()
    if not addon.window then return end
    addon.window:SetShown(not addon.window:IsShown())
end

_G.Goldsmith = addon
