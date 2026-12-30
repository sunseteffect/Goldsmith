-- Crafts made by using an item (Forever, user 2026-12-26): the Salt Shaker
-- makes Refined Deeprock Salt from a right-click, not the profession
-- window. Goldsmith saved the recipe when it was used but nobody was marked
-- as knowing it, so it was missing from Crafts (even All crafts) while Do
-- this next listed its cooldown, and a queued one said to log in on a
-- character who knows it.
local bench = dofile(BENCH_DIR .. "bench.lua")
-- The game's loot messages, read as Goldsmith loads
LOOT_ITEM_PUSHED_SELF = LOOT_ITEM_PUSHED_SELF or "You receive item: %s."
LOOT_ITEM_SELF = LOOT_ITEM_SELF or "You receive loot: %s."
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
db.foreverTest = true
local SALT, SHAKER = 15409, 19566
-- As saved before the fix: the salt's cooldown on Kaelith, not known
local kaelith
for k, c in pairs(db.characters) do if c.name == "Kaelith Deepthorn" then kaelith = k end end
if not (kaelith and db.recipes[SHAKER]) then
    bench.Log("no salt recipe or Kaelith in the saved data: nothing to test")
    bench.Done() return
end
local c = db.characters[kaelith]
if c.knownRecipes then c.knownRecipes[SHAKER] = nil end
c.cooldowns = c.cooldowns or {}
c.cooldowns[SHAKER] = { seen = 1, duration = 255600, readyAt = 1, profession = "Leatherworking" }
-- Sulfuric Acid marked by mistake (2026-12-27): a known Alchemy craft that
-- went off with the window closed. No cooldown, so login unmarks it.
local wrong
for id, r in pairs(db.recipes) do
    if id ~= SHAKER and r.profession == "Alchemy" and c.knownRecipes and c.knownRecipes[id] and not (c.cooldowns or {})[id] then wrong = id break end
end
db.itemCrafts = wrong and { [wrong] = true } or nil
-- TSM region data for the salt, as in forever-tsm-region-confirms
local region = { dbregionsaleavg = 252500, dbregionmarketavg = 138310, dbregionhistorical = 378699 }
TSM_API = { GetCustomPriceValue = function(source, item)
    if item ~= "i:" .. SALT then return nil end
    source = source:lower()
    if source == "dbregionsoldperday*1000" then return 130812 end
    if source == "dbregionsalerate*1000" then return 805 end
    return region[source]
end }
local addon = bench.Login("Kaelith Deepthorn", { db = db })
addon.GetCurrentExpansion = function() return 0 end
addon.GetItemExpansion = function() return 0 end
addon.GetRecipeExpansion = function() return 0 end
addon:DataChanged()

bench.Check("login repair: Kaelith knows it", addon:KnowsRecipe(SHAKER))
bench.Check("login repair: an item craft", addon:IsItemCraft(SHAKER))
if wrong then bench.Check("wrong mark gone (no cooldown)", not addon:IsItemCraft(wrong)) end

local function SaltRow(opts)
    for _, item in ipairs(addon:GetCraftRows("All", opts)) do
        if item.recipe.recipeID == SHAKER then return item end
    end
end
local mine = SaltRow({ onlyMine = true, profitableOnly = true })
bench.Check("on Crafts with Only Kaelith", mine ~= nil)
bench.Check("recommended there", mine ~= nil and mine.whyNot == nil, mine and tostring(mine.whyNot))
bench.Check("on Crafts for everyone", SaltRow({ profitableOnly = true }) ~= nil)

-- Queued: the button says to use the shaker, not to log in elsewhere
local recipe = GoldsmithDB.recipes[SHAKER]
local plan = addon:BuildPlan(recipe, 1)
local state = addon.GetCraftState({ recipe = recipe, charKey = addon.charKey }, nil, plan)
bench.Equal("button label", state.label, "Use Salt Shaker")
bench.Has("button says how", state.blockers[1] or "", "Right-click your Salt Shaker", true)
-- Where the shaker is
local realCount = C_Item.GetItemCount
C_Item.GetItemCount = function(item, bank) if item == "Salt Shaker" then return bank and 1 or 0 end return realCount(item, bank) end
addon:DataChanged()
state = addon.GetCraftState({ recipe = recipe, charKey = addon.charKey }, nil, addon:BuildPlan(recipe, 1))
bench.Has("says it's in the bank", state.blockers[1] or "", "It's in your bank.", true)
C_Item.GetItemCount = function(item, bank) if item == "Salt Shaker" then return 1 end return realCount(item, bank) end
addon:DataChanged()
state = addon.GetCraftState({ recipe = recipe, charKey = addon.charKey }, nil, addon:BuildPlan(recipe, 1))
bench.Has("says it's in the bags", state.blockers[1] or "", "It's in your bags.", true)
C_Item.GetItemCount = realCount

-- Used with the profession window closed: the queue counts it
addon:AddToQueue(addon.charKey, SHAKER, 1)
local function Queued()
    for _, e in ipairs(addon:GetQueue(addon.charKey)) do
        if e.recipeID == SHAKER then return e end
    end
end
bench.Check("queued", Queued() ~= nil)
-- The queue button uses the shaker (a protected button over it) when it's
-- in your bags; not in the bank, not in combat
do
    -- The game's helper, which the bench doesn't have (Window.lua uses it
    -- when combat ends)
    tDeleteItem = tDeleteItem or function(t, v)
        for i = #t, 1, -1 do if t[i] == v then table.remove(t, i) end end
    end
    local realCount = C_Item.GetItemCount
    local where = "bags"
    C_Item.GetItemCount = function(item, bank)
        if item == "Salt Shaker" then return (where == "bags" or (where == "bank" and bank)) and 1 or 0 end
        return realCount(item, bank)
    end
    for _, e in ipairs(addon:GetQueue(addon.charKey)) do if e.recipeID ~= SHAKER then e.made = e.quantity end end
    addon:DataChanged()
    bench.OpenProfession("Leatherworking")
    bench.Advance(2)
    local use = _G.GoldsmithQueueUseItem
    bench.Check("use button made", use ~= nil)
    bench.Check("use button shown", use ~= nil and use:IsShown())
    bench.Equal("it uses the shaker", use and use:GetAttribute("item"), "Salt Shaker")
    bench.Equal("as an item", use and use:GetAttribute("type"), "item")
    bench.Fire("PLAYER_REGEN_DISABLED")
    bench.Check("hidden as combat starts", use ~= nil and not use:IsShown())
    bench.Fire("PLAYER_REGEN_ENABLED")
    bench.Advance(2)
    bench.Check("back after combat", use ~= nil and use:IsShown())
    -- Kept on screen with the profession closed: still "Use Salt Shaker"
    GoldsmithDB.ui2.queuePinned = {}
    bench.CloseProfession()
    bench.Advance(2)
    local screen = table.concat(bench.Screen(), "\n")
    bench.Has("profession closed: still Use Salt Shaker", screen, "Use Salt Shaker", true)
    bench.HasNot("not Open your profession", screen, "Open your profession")
    bench.Check("profession closed: use button shown", use:IsShown())
    GoldsmithDB.ui2.queuePinned = nil
    bench.OpenProfession("Leatherworking")
    bench.Advance(2)
    where = "bank"
    addon:DataChanged()
    bench.Fire("BAG_UPDATE_DELAYED")
    bench.Advance(2)
    bench.Check("in the bank: no use button", use ~= nil and not use:IsShown())
    bench.CloseProfession()
    C_Item.GetItemCount = realCount
end
-- The shaker's own cooldown (user, 2026-12-27: the button said Use Salt
-- Shaker, the game "Item is on cooldown"). The recipe's cooldown reads as
-- nothing; a read with the profession open called it ready.
local realInstant, realItemCD = C_Item.GetItemInfoInstant, C_Container.GetItemCooldown
local shakerStart = 0
C_Item.GetItemInfoInstant = function(item) if item == "Salt Shaker" then return 15846 end return realInstant(item) end
C_Container.GetItemCooldown = function(id)
    if id == 15846 then return shakerStart, shakerStart > 0 and 255600 or 0, 1 end
    return 0, 0, 1
end
local function Gathered()
    local n = 0
    for _, g in ipairs(GoldsmithDB.gathered) do if g.itemID == SALT then n = n + g.qty end end
    return n
end
local function Batches()
    local n = 0
    for _, b in ipairs((GoldsmithDB.craftBatches or {}).entries or {}) do if b.itemID == SALT then n = n + b.qty end end
    return n
end
local lots = GoldsmithDB.craftLots[SALT]
local gatheredBefore, batchesBefore, lotsBefore = Gathered(), Batches(), lots and #lots or 0
bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", SHAKER)
shakerStart = GetTime()
local saltLink = "|cffffffff|Hitem:15409::::::::60:::::|h[Refined Deeprock Salt]|h|r"
bench.Fire("CHAT_MSG_LOOT", (LOOT_ITEM_PUSHED_SELF:gsub("%%s", function() return saltLink end)))
bench.Advance(2)
-- A craft, not gathered for free (user, 2026-12-30)
bench.Equal("not counted as gathered", Gathered(), gatheredBefore)
bench.Equal("History has the craft", Batches(), batchesBefore + 1)
lots = GoldsmithDB.craftLots[SALT]
bench.Equal("its cost is saved", lots and #lots or 0, lotsBefore + 1)
local lot = lots and lots[#lots]
bench.Check("1 Deeprock Salt went in", lot and lot.used and lot.used[8150] == 1)
bench.Check("it cost something", lot and lot.unitCost and lot.unitCost > 0, lot and tostring(lot.unitCost))
-- Later loot of it (not from the shaker) still counts as gathered
bench.Advance(5)
bench.Fire("CHAT_MSG_LOOT", (LOOT_ITEM_PUSHED_SELF:gsub("%%s", function() return saltLink end)))
bench.Equal("later loot still gathered", Gathered(), gatheredBefore + 1)
local e = Queued()
bench.Check("used: done in the queue", e == nil or (e.made or 0) >= 1, e and ("made " .. tostring(e.made)))
local cd = addon:GetRecipeCooldown(SHAKER)
bench.Check("used: on cooldown", cd ~= nil and not cd.ready)
bench.Check("ready in about 3 days", cd ~= nil and cd.readyAt ~= nil and math.abs(cd.readyAt - time() - 255598) < 10,
    cd and tostring(cd.readyAt and cd.readyAt - time()))
bench.OpenProfession("Leatherworking")
bench.Advance(2)
cd = addon:GetRecipeCooldown(SHAKER, addon.charKey, true)
bench.Check("profession open: still on cooldown", cd ~= nil and not cd.ready)
state = addon.GetCraftState({ recipe = recipe, charKey = addon.charKey }, nil, addon:BuildPlan(recipe, 1))
bench.Equal("button: on cooldown", state.label, "On cooldown")
bench.CloseProfession()
-- Saved as ready (the old read), but the shaker says not: not ready
GoldsmithDB.characters[addon.charKey].cooldowns[SHAKER].readyAt = time() - 100
cd = addon:GetRecipeCooldown(SHAKER)
bench.Check("saved ready, shaker not: not ready", cd ~= nil and not cd.ready)
GoldsmithDB.characters[addon.charKey].cooldowns[SHAKER].readyAt = time() - 100
local listed
for _, item in ipairs(addon:GetCooldowns("All")) do
    if item.recipeID == SHAKER and item.charKey == addon.charKey then listed = item end
end
bench.Check("Cooldowns ready: not listed as ready", listed ~= nil and not listed.ready)
-- The shaker shows no cooldown after a relog while the game still refuses
-- it: the time saved when it was used stands
shakerStart = 0
cd = addon:GetRecipeCooldown(SHAKER)
bench.Check("shaker shows none, saved says later: not ready", cd ~= nil and not cd.ready)
-- Saved time passed: ready
GoldsmithDB.characters[addon.charKey].cooldowns[SHAKER].readyAt = time() - 1
cd = addon:GetRecipeCooldown(SHAKER)
bench.Check("shaker ready: ready", cd ~= nil and cd.ready)
C_Item.GetItemInfoInstant, C_Container.GetItemCooldown = realInstant, realItemCD

-- A normal craft cast with the window open isn't taken for an item
local other
for id, r in pairs(GoldsmithDB.recipes) do
    if id ~= SHAKER and r.profession == "Alchemy" and addon:KnowsRecipe(id) then other = id break end
end
if other then
    bench.OpenProfession("Alchemy")
    bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", other)
    bench.Advance(2)
    bench.Check("window craft: not an item craft", not addon:IsItemCraft(other))
    bench.CloseProfession()
    -- Known from the window, cast with it closed (a batch, Goldsmith's
    -- button): still not an item craft
    bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3", other)
    bench.Advance(2)
    bench.Check("known craft, window closed: not an item craft", not addon:IsItemCraft(other))
end
TSM_API = nil
bench.Done()
