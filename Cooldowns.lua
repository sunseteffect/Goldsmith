local addon = _G.Goldsmith or {}

local function Print(msg, ...)
    print("|cFF00FF00[Goldsmith]|r " .. string.format(msg, ...))
end

-- Craft cooldowns
--
-- Some recipes can only be made once a day, or have charges that come back
-- over time. Each character's are kept in
-- GoldsmithDB.characters[key].cooldowns[recipeID] =
--   { profession, seen (when read),
--     readyAt   - when it can next be made (no charges),
--     charges, maxCharges, nextChargeAt, chargeSeconds - recipes with charges,
--     duration  - seconds one use locks it for, if known }
-- so an alt's are worked out to now, like concentration.
--
-- The game doesn't flag a recipe as having a cooldown while it's ready, so
-- a recipe is found by any sign of one: on cooldown now, charges, or a base
-- cooldown on its spell (the recipe ID is a spell ID). Read for every learned
-- recipe when a profession window opens, and again after you make one.
-- Once found, a recipe stays tracked.
--
-- Only the current expansion's cooldowns are kept (user, 2026-10-06: old
-- transmutes and the like piled up on a long-played character and cluttered
-- every list). Showing older ones could come back as an option later.
local MIN_COOLDOWN = 60 -- seconds; shorter is a cast lock, not a cooldown
local SCAN_DELAY = 1
local SCAN_EVERY = 30   -- at most one full scan this often per profession
local READ_AFTER_CRAFT = 1

-- Any of the values a secret one: in combat and restricted content (raids,
-- Mythic+) the game hands addons spell cooldowns and charges as secret
-- values, which error when compared (a bug report, 2026-10-10)
local function AnySecret(...)
    if not issecretvalue then return false end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then return true end
    end
    return false
end

-- A craft made by using an item (Salt Shaker): the recipe's cooldown reads
-- as nothing, so the item's is asked. Reading it as ready set the saved
-- cooldown to ready while the game said "Item is not ready yet" (user,
-- 2026-12-27). The recipe has the item's name; the item has to be in your
-- bags or bank for the game to know it. nil when ready; nil, true when it
-- can't tell (the saved cooldown stays).
local function ReadItem(recipeID)
    local recipe = GoldsmithDB.recipes[recipeID]
    local name = recipe and recipe.name
    if not name then return nil, true end
    local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local okID, itemID = pcall(GetInstant, name)
    if not okID or not itemID then return nil, true end
    local GetCooldown = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not GetCooldown then return nil, true end
    local ok, start, duration = pcall(GetCooldown, itemID)
    if not ok or type(start) ~= "number" or type(duration) ~= "number" then return nil, true end
    -- Under a minute: the global cooldown, not the item's
    if start <= 0 or duration < MIN_COOLDOWN then return nil end
    local left = math.min(math.max(start + duration - GetTime(), 0), duration)
    if left <= 0 then return nil end
    return { cd = left, duration = duration }
end

-- What the game says about a recipe's cooldown now, or nil without any
-- sign of one: { cd (seconds left), day, charges, maxCharges, chargeSeconds,
-- duration }. nil, true when the game won't say right now (secret values):
-- callers leave what's saved alone and read it again later.
local function Read(recipeID)
    if addon.IsItemCraft and addon:IsItemCraft(recipeID) then return ReadItem(recipeID) end
    local ok, cd, isDay, charges, maxCharges = pcall(C_TradeSkillUI.GetRecipeCooldown, recipeID)
    if not ok then cd, isDay, charges, maxCharges = nil, nil, nil, nil end
    local chargeInfo
    if C_Spell and C_Spell.GetSpellCharges then
        local okCharges, info = pcall(C_Spell.GetSpellCharges, recipeID)
        if okCharges and type(info) == "table" then chargeInfo = info end
    end
    local ms
    local GetBase = (C_Spell and C_Spell.GetSpellBaseCooldown) or GetSpellBaseCooldown
    if GetBase then
        local okBase, value = pcall(GetBase, recipeID)
        if okBase then ms = value end
    end
    if AnySecret(cd, isDay, charges, maxCharges, ms) or (chargeInfo and AnySecret(chargeInfo.maxCharges,
            chargeInfo.currentCharges, chargeInfo.cooldownDuration)) then
        return nil, true
    end
    local base = type(ms) == "number" and ms / 1000 or nil

    maxCharges = (maxCharges and maxCharges > 0 and maxCharges) or (chargeInfo and chargeInfo.maxCharges) or 0
    -- One charge is just a cooldown
    if maxCharges < 2 then maxCharges = 0 end
    cd = cd or 0
    local hasCooldown = cd >= MIN_COOLDOWN or isDay or maxCharges > 0 or (base and base >= MIN_COOLDOWN)
    if not hasCooldown then return nil end
    return {
        cd = cd, day = isDay and true or nil,
        charges = maxCharges > 0 and (charges or (chargeInfo and chargeInfo.currentCharges)) or nil,
        maxCharges = maxCharges > 0 and maxCharges or nil,
        chargeSeconds = chargeInfo and chargeInfo.cooldownDuration and chargeInfo.cooldownDuration > 0
            and chargeInfo.cooldownDuration or nil,
        duration = base and base >= MIN_COOLDOWN and base or nil,
    }
end

-- How long a recipe's cooldown is, as "47h" or "7-day", or nil without one.
-- The game says for recipes you haven't learned too; else what a character
-- who has it saved.
local lengths = {}
function addon:CooldownLength(recipeID)
    if not recipeID then return nil end
    local seconds = lengths[recipeID]
    if seconds == nil then
        local found, secret = Read(recipeID)
        seconds = found and (found.chargeSeconds or found.duration)
        if not seconds then
            for _, c in pairs(GoldsmithDB.characters) do
                local saved = c.cooldowns and c.cooldowns[recipeID]
                seconds = seconds or (saved and (saved.chargeSeconds or saved.duration))
            end
        end
        if not secret then lengths[recipeID] = seconds or false end
    end
    if not seconds then return nil end
    local hours = math.floor(seconds / 3600 + 0.5)
    if hours >= 48 and hours % 24 == 0 then return string.format("%d-day", hours / 24) end
    if hours >= 1 then return hours .. "h" end
    return string.format("%dm", math.floor(seconds / 60 + 0.5))
end

-- "Midnight Alchemy", for the expansion (needs the profession's data loaded)
local function SkillLineOf(recipeID)
    if not C_TradeSkillUI.GetTradeSkillLineForRecipe then return nil end
    local ok, _, name = pcall(C_TradeSkillUI.GetTradeSkillLineForRecipe, recipeID)
    return ok and type(name) == "string" and name ~= "" and name or nil
end

-- A cooldown recipe's expansion: from the saved recipe, else the skill
-- line seen when it was read. nil if neither is known yet.
local function ExpansionOf(recipeID, entry)
    local recipe = GoldsmithDB.recipes[recipeID]
    if recipe then
        local expansion = addon:GetRecipeExpansion(recipe)
        if expansion then return expansion end
    end
    if entry.skillLine then
        return addon:GetRecipeExpansion({ skillLine = entry.skillLine,
            outputItemID = recipe and recipe.outputItemID or 0 })
    end
end

-- True only when the expansion is known and isn't the current one; unknown
-- ones are kept (hidden) until a profession scan finds their skill line
local function IsOlder(recipeID, entry)
    local expansion = ExpansionOf(recipeID, entry)
    return expansion ~= nil and expansion ~= addon:GetCurrentExpansion()
end

local function IsCurrent(recipeID, entry)
    return ExpansionOf(recipeID, entry) == addon:GetCurrentExpansion()
end

-- "Midnight cooldowns"
function addon:CooldownsLabel()
    return addon.isForever and "Cooldowns" or (addon:GetExpansionName(addon:GetCurrentExpansion()) .. " cooldowns")
end

local function ProfessionOf(recipeID)
    local recipe = GoldsmithDB.recipes[recipeID]
    if recipe and recipe.profession then return recipe.profession end
    local ok, info = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
    return ok and info and info.professionName or nil
end

-- Saves what the game says about one recipe for the logged-in character.
-- Returns true when it's a cooldown recipe.
local function Record(recipeID, info)
    local c = addon.char
    c.cooldowns = c.cooldowns or {}
    local entry = c.cooldowns[recipeID]
    if not info then
        local unreadable
        info, unreadable = Read(recipeID)
        -- Secret values: keep what's saved rather than call it ready
        if unreadable then return entry ~= nil end
    end
    if not info then
        -- Known cooldown recipe reading as nothing: it's ready
        if entry then
            entry.seen = time()
            entry.skillLine = entry.skillLine or SkillLineOf(recipeID)
            if IsOlder(recipeID, entry) then
                c.cooldowns[recipeID] = nil
                return false
            end
            if entry.maxCharges then
                entry.charges, entry.nextChargeAt = entry.maxCharges, nil
            elseif addon:IsItemCraft(recipeID) and entry.readyAt and entry.readyAt > time() then
                -- An item's cooldown may not show after a relog while the
                -- game still refuses it (user, 2026-12-27: no cooldown on
                -- the Salt Shaker's tooltip, "Item is not ready yet"): the
                -- time saved when it was used stands
            else
                entry.readyAt = time()
            end
        end
        return entry ~= nil
    end
    local now = time()
    entry = entry or {}
    entry.profession = entry.profession or ProfessionOf(recipeID)
    entry.skillLine = entry.skillLine or SkillLineOf(recipeID)
    if IsOlder(recipeID, entry) then
        c.cooldowns[recipeID] = nil
        return false
    end
    entry.seen = now
    entry.day = info.day or entry.day
    entry.duration = info.duration or entry.duration
    if info.maxCharges then
        entry.maxCharges, entry.charges = info.maxCharges, math.min(info.charges or 0, info.maxCharges)
        entry.chargeSeconds = info.chargeSeconds or entry.chargeSeconds or info.duration
        entry.nextChargeAt = (entry.charges < entry.maxCharges and info.cd > 0) and (now + info.cd) or nil
        entry.readyAt = nil
    else
        entry.readyAt = now + info.cd
    end
    c.cooldowns[recipeID] = entry
    return true
end

-- A character's cooldown worked out to now: ready, readyAt (nil when
-- ready), charges available (recipes with charges, else 1 or 0)
local function Status(entry)
    local now = time()
    if entry.maxCharges then
        local charges, next = entry.charges or 0, entry.nextChargeAt
        while next and now >= next and charges < entry.maxCharges do
            charges = charges + 1
            next = (entry.chargeSeconds and charges < entry.maxCharges) and (next + entry.chargeSeconds) or nil
        end
        if charges >= entry.maxCharges then next = nil end
        -- (an if: "charges > 0 and nil or next" is always next)
        if charges > 0 then return true, nil, charges end
        return false, next, charges
    end
    local ready = not entry.readyAt or now >= entry.readyAt
    return ready, not ready and entry.readyAt or nil, ready and 1 or 0
end

-- Every tracked current-expansion cooldown on included characters
-- (excluded ones only when includeExcluded), soonest ready first:
-- { { charKey, name, recipeID, recipe (nil if not saved), profession,
--     ready, readyAt, charges, maxCharges } }
-- prof filters to one profession, or "All"/nil. A cooldown whose expansion
-- isn't known yet is left out until a profession scan finds it.
function addon:GetCooldowns(prof, includeExcluded)
    local list = {}
    -- Made from an item (Salt Shaker): its cooldown can be read any time,
    -- so Cooldowns ready asks it rather than trust what's saved (user,
    -- 2026-12-27: listed as ready while on cooldown)
    local mine = addon.char and addon.char.cooldowns
    for recipeID in pairs(GoldsmithDB.itemCrafts or {}) do
        if mine and mine[recipeID] then Record(recipeID) end
    end
    for key, c in pairs(GoldsmithDB.characters) do
        if includeExcluded or addon:IsCharacterIncluded(key) then
            for recipeID, entry in pairs(c.cooldowns or {}) do
                if (not prof or prof == "All" or entry.profession == prof) and IsCurrent(recipeID, entry) then
                    local ready, readyAt, charges = Status(entry)
                    table.insert(list, {
                        charKey = key, name = c.name or key, recipeID = recipeID,
                        recipe = GoldsmithDB.recipes[recipeID], profession = entry.profession,
                        ready = ready, readyAt = readyAt, charges = charges, maxCharges = entry.maxCharges,
                    })
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.ready ~= b.ready then return a.ready end
        if (a.readyAt or 0) ~= (b.readyAt or 0) then return (a.readyAt or 0) < (b.readyAt or 0) end
        return a.charKey .. a.recipeID < b.charKey .. b.recipeID
    end)
    return list
end

-- The recipe's name for lists: what it makes, else its spell name
function addon:CooldownName(cd)
    if cd.recipe and cd.recipe.outputName then return cd.recipe.outputName end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(cd.recipeID)
    return name or ("recipe " .. cd.recipeID)
end

-- "ready", "2/3 ready", "in 5h", "in 2 days"
function addon:CooldownStatusText(cd)
    if cd.ready then
        if cd.maxCharges then return string.format("%d/%d ready", cd.charges, cd.maxCharges) end
        return "ready"
    end
    if not cd.readyAt then return "unknown" end
    local seconds = cd.readyAt - time()
    if seconds < 3600 then return string.format("in %dm", math.max(math.ceil(seconds / 60), 1)) end
    if seconds < 86400 * 2 then return string.format("in %dh", math.ceil(seconds / 3600)) end
    return string.format("in %d days", math.ceil(seconds / 86400))
end

-- "12h 46m", "5m", "2 days 3h": how long until readyAt
function addon:CooldownWait(readyAt)
    local seconds = math.max((readyAt or time()) - time(), 0)
    local days, hours = math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600)
    local minutes = math.max(math.ceil(seconds % 3600 / 60), seconds > 0 and 1 or 0)
    if minutes == 60 then hours, minutes = hours + 1, 0 end
    if days > 0 then
        return string.format("%d day%s%s", days, days == 1 and "" or "s", hours > 0 and string.format(" %dh", hours) or "")
    end
    if hours > 0 then return string.format("%dh %dm", hours, minutes) end
    return string.format("%dm", minutes)
end

-- One recipe's cooldown on a character, worked out to now, or nil when it
-- has none: { ready, readyAt (nil when ready), charges, maxCharges }.
-- live: the profession is open on the logged-in character, so the game is
-- asked first (a closed profession may read as ready when it isn't).
-- Older expansions' recipes count too: a cooldown blocks the craft either way.
function addon:GetRecipeCooldown(recipeID, charKey, live)
    charKey = charKey or addon.charKey
    -- Made from an item: its cooldown can be read anywhere, so always is
    if (live or (addon.IsItemCraft and addon:IsItemCraft(recipeID))) and charKey == addon.charKey then
        Record(recipeID)
    end
    local c = GoldsmithDB.characters[charKey]
    local entry = c and c.cooldowns and c.cooldowns[recipeID]
    if not entry then return nil end
    local ready, readyAt, charges = Status(entry)
    return { ready = ready, readyAt = readyAt, charges = charges, maxCharges = entry.maxCharges }
end

-- "On cooldown: ready in 12h 46m. Ready now on Alt." for a recipe the
-- logged-in character can't make yet (cooldown from GetRecipeCooldown)
function addon:CooldownWarning(recipeID, cooldown)
    local text = cooldown.readyAt and ("On cooldown: ready in " .. addon:CooldownWait(cooldown.readyAt) .. ".")
        or "On cooldown."
    local others = {}
    for key, c in pairs(GoldsmithDB.characters) do
        local entry = key ~= addon.charKey and addon:IsCharacterIncluded(key) and c.cooldowns and c.cooldowns[recipeID]
        if entry and Status(entry) then table.insert(others, c.name or key) end
    end
    table.sort(others)
    if #others > 0 then text = text .. " Ready now on " .. table.concat(others, ", ") .. "." end
    return text
end

-- Scanning the open profession

local lastScan = {}
local scanPending = false

local function ScanOpenProfession(force)
    scanPending = false
    -- Someone's linked profession: their cooldowns aren't yours
    if not addon:IsOwnProfessionWindow() then return end
    local ok, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if not ok or not ids then return end
    local profOk, profInfo = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
    local profession = profOk and profInfo and profInfo.professionName or "?"
    if not force and lastScan[profession] and GetTime() - lastScan[profession] < SCAN_EVERY then return end
    lastScan[profession] = GetTime()

    local changed = false
    for _, id in ipairs(ids) do
        local info = C_TradeSkillUI.GetRecipeInfo(id)
        if info and info.learned then
            local known = addon.char.cooldowns and addon.char.cooldowns[id]
            local cooldown, unreadable = Read(id)
            if unreadable then
                -- The game won't say now (combat, restricted content): try
                -- the whole profession again next time instead
                lastScan[profession] = nil
                break
            elseif cooldown or known then
                Record(id, cooldown)
                changed = true
            end
        end
    end
    if changed and addon.Refresh then addon.Refresh() end
end

local function QueueScan()
    if scanPending then return end
    scanPending = true
    C_Timer.After(SCAN_DELAY, function() ScanOpenProfession(false) end)
end

-- Crafts made by using an item, not from the profession window (Forever's
-- Salt Shaker: right-click it with Deeprock Salt in your bags). The game
-- treats the spell as a recipe, so it was saved when used (Pricing.lua),
-- but the window never lists it: nobody was marked as knowing it, so it
-- was missing from Crafts, and a queued one said to log in on someone who
-- knows it (user, 2026-12-26). Using it proves this character can make it.
-- Kept in GoldsmithDB.itemCrafts[recipeID] = true, apart from the recipe,
-- which a later save rebuilds.
function addon:IsItemCraft(recipeID)
    return GoldsmithDB.itemCrafts ~= nil and GoldsmithDB.itemCrafts[recipeID] == true
end

local function MarkItemCraft(recipeID, c)
    GoldsmithDB.itemCrafts = GoldsmithDB.itemCrafts or {}
    GoldsmithDB.itemCrafts[recipeID] = true
    if c.knownRecipes and not c.knownRecipes[recipeID] then
        c.knownRecipes[recipeID] = true
        addon.recipesVersion = addon.recipesVersion + 1
    end
end

-- A saved recipe's spell cast with no profession window open: an item
-- used. The queue counts it, as a craft from the window is (Queue.lua).
local function OnItemCraft(spellID)
    local recipe = GoldsmithDB.recipes[spellID]
    if not recipe then return end
    if not addon:IsItemCraft(spellID) then
        if ProfessionsFrame and ProfessionsFrame:IsShown() then return end
        -- Known from the profession window: a craft that went off with the
        -- window closed, not an item used (user, 2026-12-27: Sulfuric Acid
        -- said "Right-click your Sulfuric Acid to make it")
        local known = addon.char.knownRecipes
        if known and known[spellID] then return end
    end
    MarkItemCraft(spellID, addon.char)
    if addon.QueueCrafted then
        addon:QueueCrafted(spellID, recipe.outputQty or 1, recipe.outputItemID)
    end
    -- A craft like any other: it cost its materials. The game sends no
    -- craft result for it, so the salt went into History as gathered, free
    -- (user, 2026-12-30)
    if recipe.outputItemID then
        addon:LootIsCrafted()
        addon:RecordCraftLot(recipe, { itemID = recipe.outputItemID, quantity = recipe.outputQty or 1 })
    end
end

-- Saved before the above: a cooldown recorded on a character who isn't
-- marked as knowing the recipe came from using an item (the profession
-- scan records only learned recipes)
local function RepairItemCrafts()
    -- Marked by mistake (the window-closed craft above): an item craft has
    -- a cooldown (the Salt Shaker's); without one on anyone, it's a
    -- normal craft
    for recipeID in pairs(GoldsmithDB.itemCrafts or {}) do
        local cooldown = false
        for _, c in pairs(GoldsmithDB.characters) do
            if c.cooldowns and c.cooldowns[recipeID] then cooldown = true end
        end
        if not cooldown then GoldsmithDB.itemCrafts[recipeID] = nil end
    end
    for _, c in pairs(GoldsmithDB.characters) do
        for recipeID in pairs(c.cooldowns or {}) do
            if GoldsmithDB.recipes[recipeID] and c.knownRecipes and not c.knownRecipes[recipeID] then
                MarkItemCraft(recipeID, c)
            end
        end
    end
end

-- After a craft, the recipe's cooldown has started (or a charge is used)
local function OnCast(spellID)
    OnItemCraft(spellID)
    local tracked = addon.char.cooldowns and addon.char.cooldowns[spellID]
    if not tracked and not GoldsmithDB.recipes[spellID] then return end
    C_Timer.After(READ_AFTER_CRAFT, function()
        local info, unreadable = Read(spellID)
        if unreadable then
            -- Can't tell now; the next profession scan reads it again
            return
        elseif info then
            Record(spellID, info)
        elseif tracked then
            -- The game no longer says; assume one use was spent
            local entry = tracked
            if entry.maxCharges then
                entry.charges = math.max((entry.charges or 1) - 1, 0)
                if not entry.nextChargeAt and entry.chargeSeconds then
                    entry.nextChargeAt = time() + entry.chargeSeconds
                end
            elseif entry.duration then
                entry.readyAt = time() + entry.duration
            end
        else
            return
        end
        if addon.Refresh then addon.Refresh() end
    end)
end

-- At login: what's ready on every character, once the login spam is past
local LOGIN_DELAY = 10
local function AnnounceReady()
    local ready = {}
    for _, cd in ipairs(addon:GetCooldowns("All")) do
        if cd.ready then
            table.insert(ready, string.format("%s (%s)", addon:CooldownName(cd), cd.name))
        end
    end
    if #ready == 0 then return end
    local shown = {}
    for i = 1, math.min(#ready, 4) do shown[i] = ready[i] end
    addon:Notify("info", "%s ready: %s%s.", addon:CooldownsLabel(),
        table.concat(shown, ", "), #ready > 4 and string.format(" and %d more", #ready - 4) or "")
end

-- /gsm cooldowns: what's tracked, and what the game reports for the open
-- profession (to check detection)
function addon:ListCooldowns()
    local list = addon:GetCooldowns("All", true)
    if #list == 0 then
        Print("No %s found yet. Open a profession that has one (or make the craft) on each character.",
            addon:CooldownsLabel():lower())
    else
        Print("%s:", addon:CooldownsLabel())
        for _, cd in ipairs(list) do
            print(string.format("  %s - %s: %s", cd.name, addon:CooldownName(cd), addon:CooldownStatusText(cd)))
        end
    end
    local ok, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if ok and ids and #ids > 0 then
        local found = 0
        for _, id in ipairs(ids) do
            local info = C_TradeSkillUI.GetRecipeInfo(id)
            local cooldown = info and info.learned and not IsOlder(id, { skillLine = SkillLineOf(id) }) and Read(id)
            if cooldown then
                found = found + 1
                if found <= 10 then
                    print(string.format("  game: %s (%d) cd %ds%s%s%s", info.name or "?", id, cooldown.cd,
                        cooldown.day and ", daily" or "",
                        cooldown.maxCharges and string.format(", charges %d/%d", cooldown.charges or 0, cooldown.maxCharges) or "",
                        cooldown.duration and string.format(", base %ds", cooldown.duration) or ""))
                end
            end
        end
        Print("The open profession has %d learned %srecipe%s with a cooldown.", found,
            addon:CurrentExpansionPrefix(), found == 1 and "" or "s")
        if found > 0 then ScanOpenProfession(true) end
    else
        Print("Open a profession to see what the game reports for its recipes.")
    end
end

-- Older expansions' cooldowns saved before they were left out. Run after
-- login, not while the addon loads: on a fresh start the game may not report
-- the current expansion yet, and Midnight's cooldowns were deleted as older
-- (2026-10-06, an alt's Mote of Wild Magic).
local function PruneOlder()
    for _, c in pairs(GoldsmithDB.characters) do
        for recipeID, entry in pairs(c.cooldowns or {}) do
            if IsOlder(recipeID, entry) then c.cooldowns[recipeID] = nil end
        end
    end
end

function addon:InitializeCooldowns()
    for _, c in pairs(GoldsmithDB.characters) do
        c.cooldowns = c.cooldowns or {}
    end
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("TRADE_SKILL_SHOW")
    frame:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    frame:SetScript("OnEvent", function(self, event, ...)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            OnCast(select(3, ...))
        elseif event == "PLAYER_ENTERING_WORLD" then
            self:UnregisterEvent("PLAYER_ENTERING_WORLD")
            C_Timer.After(LOGIN_DELAY, function()
                RepairItemCrafts()
                PruneOlder()
                AnnounceReady()
            end)
        else
            QueueScan()
        end
    end)
end

_G.Goldsmith = addon
