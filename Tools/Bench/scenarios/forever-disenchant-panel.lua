-- The Disenchant panel, what's in the bank and mail, Overview's line, Stats
-- and pricing a craft at its disenchant value (DisenchantPanel.lua,
-- DisenchantCraft.lua; from the lab)
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local KEPT, HELD = 990107, 990101
db.disenchant, db.dealBuys, db.kept = nil, nil, nil
db.lab = { deLog = {}, deKeep = { [KEPT] = true }, deHeld = { ["Mage-Bench"] = { bank = { [HELD] = 3 }, bankTime = 5 } } }
db.settings = db.settings or {}
for _, k in ipairs({ "tooltips", "salvager", "disenchantEverywhere", "disenchantEach", "disenchantReturn" }) do db.settings[k] = nil end
tDeleteItem = tDeleteItem or function(t, v) for i = #t, 1, -1 do if t[i] == v then table.remove(t, i) end end end
IsPlayerSpell = function(id) return id == 13262 end
local aura = false
C_UnitAuras = C_UnitAuras or {}
C_UnitAuras.GetPlayerAuraBySpellID = function(id) return aura and id == 1283701 and {} or nil end
local addon = bench.Login("Mysticmead", { db = db, bags = {} })
addon:DisenchantDB()
bench.Check("lab: kept carries over", addon:IsKept(KEPT))
bench.Equal("lab: the bank carries over", GoldsmithDB.disenchant.held["Mage-Bench"].bank[HELD], 3)

local me = addon:CharKey()
for _, c in pairs(GoldsmithDB.characters) do if c.professions then c.professions.Enchanting = nil end end
GoldsmithDB.characters[me].professions = GoldsmithDB.characters[me].professions or {}
GoldsmithDB.characters[me].professions.Enchanting = { skill = 1 }
local GREEN, OTHER, VENDOR, ORE = 990101, 990102, 990103, 990104
local SOUL, ASTRAL, SHARD, SALVAGER = 11083, 11082, 11084, 279985
bench.AddItem(GREEN, "Bench Cloak", { quality = 2, level = 28, classID = 4, sellPrice = 10, stack = 1 })
bench.AddItem(OTHER, "Bench Boots", { quality = 2, level = 28, classID = 4, sellPrice = 10, stack = 1 })
bench.AddItem(VENDOR, "Bench Pricey", { quality = 2, level = 28, classID = 4, sellPrice = 9000, stack = 1 })
bench.AddItem(ORE, "Bench Ore", { quality = 1, sellPrice = 1, stack = 20 })
local prices = { [SOUL] = 433, [ASTRAL] = 1300, [SHARD] = 3200, [SALVAGER] = 600 }
addon.GetRegionPrices = function(_, id) return prices[id] and { sold = prices[id] } end
addon.GetMarketPrice = function(_, id) return prices[id] end
addon.GetAHPrice = addon.GetMarketPrice
addon.GetSaleRate = function() return 0.8 end
local slotInfo = C_Container.GetContainerItemInfo
C_Container.GetContainerItemInfo = function(bag, slot)
    local info = slotInfo(bag, slot)
    if info then info.quality = select(3, C_Item.GetItemInfo(info.itemID)) or info.quality end
    return info
end

-- The bags: greens worth it, not one for a vendor, not ore
bench.SetBags({ [GREEN] = 1, [OTHER] = 1, [VENDOR] = 1, [ORE] = 5 })
local list, total = addon:BagDisenchants()
bench.Equal("two to disenchant", #list, 2)
bench.Near("their value", total, 2 * 985, 2)
local pile = addon:DisenchantPile()
bench.Equal("looted: nothing paid", pile.costed, 0)
bench.Near("a Salvager adds 2s 78c each", pile.extra, 2 * (1263 - 985), 3)
bench.Check("not worth one (6s)", not pile.worthSalvager)
bench.Equal("nothing on Overview", addon:DisenchantTodo(), nil)

-- The other faction's buy of the same item isn't what yours cost (user's
-- rifles, 2026-12-29)
GoldsmithDB.characters["Bench Other-Bench"] = { name = "Bench Other", realm = "Bench", stock = {}, auctions = {},
    faction = UnitFactionGroup("player") == "Horde" and "Alliance" or "Horde" }
table.insert(GoldsmithDB.entries, { type = "COST", kind = "PURCHASE", item = "Bench Cloak", itemID = GREEN, quantity = 1,
    totalCopper = 900, timestamp = time() - 100, character = "Bench Other", realm = "Bench", id = 99990001 })
addon:DataChanged()
bench.Equal("not the other side's cost", addon:DisenchantPile().costed, 0)
GoldsmithDB.characters["Bench Other-Bench"] = nil
table.remove(GoldsmithDB.entries)
addon:DataChanged()

-- Bought: its profit; four more on the way in the mail
addon.ledger:addCost("Enchanting", "Bench Cloak", 1, 500, "PURCHASE", GREEN)
addon:DisenchantMailed(me, { { OTHER, 4 }, { ORE, 20 } })
pile = addon:DisenchantPile()
bench.Equal("one paid for", pile.costed, 1)
bench.Equal("paid 5s", pile.paid, 500)
bench.Equal("four in the mail, no ore", pile.inMail, 4)
bench.Check("six gain 16s: worth a 6s Salvager", pile.worthSalvager)
-- Said in chat once when it first gets there, not at every bag change
local said, notify = 0, addon.Notify
addon.Notify = function(self, kind, text, ...)
    if text:find("enough for an Arcane Salvager", 1, true) then said = said + 1 end
    return notify(self, kind, text, ...)
end
bench.Fire("BAG_UPDATE_DELAYED") bench.Advance(3)
bench.Equal("chat: quiet if you don't use Salvagers", said, 0)
GoldsmithDB.settings.salvager = true
for _ = 1, 3 do bench.Fire("BAG_UPDATE_DELAYED") bench.Advance(3) end
bench.Equal("chat: said once", said, 1)
GoldsmithDB.settings.salvager = nil
addon.Notify = notify
local todo, profit = addon:DisenchantTodo()
bench.Check("Overview has it", todo ~= nil)
bench.Near("profit on the bought one", profit, 985 - 500, 1)

-- The panel
addon:OpenDisenchant()
local text = table.concat(bench.Screen(), "\n")
bench.Has("panel: title", text, "GOLDSMITH: DISENCHANT")
bench.Has("panel: profit", text, "Disenchant profit")
-- One roll: value 985, paid 500, less nothing for a Salvager (off)
local sw = addon:DisenchantValue(GREEN).swing
bench.Near("its swing is counted", pile.squares, sw * sw, 1)
bench.Has("panel: how far luck goes", text, "Unlucky ", true)
bench.Has("and how often it loses", text, "% risk", true)
-- Just after a reload: links with an empty name until the items load
-- (user's screen, 2026-12-29)
do
    local info, byID = C_Container.GetContainerItemInfo, C_Item.GetItemNameByID
    C_Container.GetContainerItemInfo = function(...)
        local i = info(...)
        if i then i.hyperlink = "|cff1eff00|Hitem:" .. i.itemID .. "|h[]|h|r" end
        return i
    end
    C_Item.GetItemNameByID = function() return nil end
    addon:OpenDisenchant()
    bench.Has("no names yet: says so", table.concat(bench.Screen(), "\n"), "Loading...", true)
    C_Container.GetContainerItemInfo, C_Item.GetItemNameByID = info, byID
    bench.Advance(1)
    local now = table.concat(bench.Screen(), "\n")
    bench.HasNot("they're in: names by themselves", now, "Loading...", true)
    bench.Has("the item's", now, "Bench ", true)
end
-- Its hover: sell instead only what the AH pays your money back for
do
    local line
    for _, f in ipairs(bench.wow.frames) do
        local label = type(rawget(f, "name")) == "table" and f.name.GetText and f.name:GetText()
        if type(label) == "string" and label:find("Unlucky ", 1, true) then line = f end
    end
    local way, single, double = addon.BestWayOut, GameTooltip.AddLine, GameTooltip.AddDoubleLine
    local function Hover(ah)
        local out = {}
        addon.BestWayOut = function() return { ahAny = ah } end
        GameTooltip.AddLine = function(_, a) table.insert(out, tostring(a)) end
        GameTooltip.AddDoubleLine = function(_, a, b) table.insert(out, a .. " | " .. b) end
        line:GetScript("OnEnter")(line)
        addon.BestWayOut, GameTooltip.AddLine, GameTooltip.AddDoubleLine = way, single, double
        return table.concat(out, "\n")
    end
    bench.Check("the luck line", line ~= nil)
    bench.Has("its hover", Hover(480), "In between | ", true)
    bench.Has("and the risk", Hover(480), "Risk of a loss | ", true)
    bench.HasNot("the advice waits for Ctrl", Hover(480), "Good deals even out", true)
    local ctrl = IsControlKeyDown
    IsControlKeyDown = function() return true end
    bench.Has("Ctrl: what to make of it", Hover(480), "Good deals even out over time", true)
    IsControlKeyDown = ctrl
    bench.HasNot("AH pays under the 5s paid: not to sell", Hover(480), "sell these instead", true)
    bench.Has("AH pays more: to sell", Hover(600), "sell these instead", true)
end
bench.Has("panel: Salvager worth placing", text, "Place an Arcane Salvager first")
bench.Has("panel: take the mail out", text, "Take these out first: 4 in your mail.")
-- On a character that doesn't disenchant: who to mail them to, and no whole
-- Salvager off a few greens (user's screen, 2026-12-29: -85s)
do
    local spell, book, whoWas, price = IsPlayerSpell, C_SpellBook, addon.Disenchanter, prices[SALVAGER]
    IsPlayerSpell, C_SpellBook = function() return false end, nil
    addon.Disenchanter = function() return "Lil Test-Bench" end
    GoldsmithDB.settings.salvager = nil
    addon:OpenDisenchant()
    GoldsmithDB.settings.salvager, prices[SALVAGER] = true, 15098
    addon:OpenDisenchant()
    local notes = table.concat(bench.Screen(), "\n")
    bench.Has("panel: mail them to the enchanter", notes, "Mail these to Lil")
    -- Its own soulbound ones: not to mail
    local rec = GoldsmithDB.disenchant.held[me]
    local bankWas, boundWas = rec.bank, rec.bankBound
    rec.bank, rec.bankBound = { [GREEN] = 3, [OTHER] = 1 }, { [GREEN] = 1, [OTHER] = 1 }
    bench.Equal("three of one, one bound, and a bound one: two to mail", addon:DisenchantPile().inBank, 2)
    rec.bank, rec.bankBound = bankWas, boundWas
    bench.HasNot("no Salvager warning there", notes, "Values count an Arcane Salvager")
    bench.HasNot("nor one to place", notes, "Place an Arcane Salvager")
    -- One paid 5s for, worth 9s 85c without a Salvager
    bench.Has("too few for a Salvager: the profit without one", notes, addon:FormatSignedMoney(485))
    GoldsmithDB.settings.salvager, prices[SALVAGER] = nil, price
    IsPlayerSpell, C_SpellBook, addon.Disenchanter = spell, book, whoWas
    addon:OpenDisenchant()
end
-- Another of your characters still has some to mail over; not soulbound
-- ones, nor the other side's (user, 2026-12-29)
do
    local heldWas, sideWas = GoldsmithDB.disenchant.held, addon.SameSide
    addon.SameSide = function(_, key) return key ~= "Foe-Bench" end
    GoldsmithDB.disenchant.held = { [me] = heldWas[me], ["Bank Alt-Bench"] = { bags = { [GREEN] = 1 }, bank = { [GREEN] = 2, [OTHER] = 2 }, bankBound = { [OTHER] = 2 } },
        ["Foe-Bench"] = { bank = { [GREEN] = 9 } } }
    addon:OpenDisenchant()
    local notes = table.concat(bench.Screen(), "\n")
    bench.Has("panel: who has more", notes, "Bank has more: 1 in bags, 2 in bank.")
    bench.HasNot("not the other side's", notes, "Foe")
    GoldsmithDB.disenchant.held, addon.SameSide = heldWas, sideWas
    addon:OpenDisenchant()
end
local button = GoldsmithDisenchantButton
bench.Equal("armed with the spell", button:GetAttribute("type1"), "spell")
local first = list[1]
bench.Check("on a bag slot", button:GetAttribute("target-item") ~= nil)
-- The hover opens where there's room, not over the panel (user, 2026-12-29)
button:SetSize(280, 40)
for _, at in ipairs({ { 300, "ANCHOR_RIGHT" }, { 1600, "ANCHOR_LEFT" } }) do
    button._left = at[1]
    button._scripts.OnEnter(button)
    bench.Equal("panel at " .. at[1], GameTooltip._anchor, at[2])
end
-- Right-click keeps it, in Kept for yourself
button._scripts.PreClick(button, "RightButton")
bench.Equal("right-click: no spell", button:GetAttribute("type1"), nil)
local before = #(addon:BagDisenchants())
local function Menu(pick)
    local labels = {}
    button._scripts.PostClick(button, "RightButton")
    local root = { CreateTitle = function() end, CreateButton = function(_, text, fn)
        table.insert(labels, text)
        if pick and text:find(pick, 1, true) then fn() end
    end }
    bench.world.lastMenu(nil, root)
    bench.Advance(1)
    return table.concat(labels, " | ")
end
-- Only a menu: a stray click kept things (user, 2026-12-29)
bench.Has("a menu to keep it", Menu(), "for yourself", true)
bench.Equal("opening it keeps nothing", #(addon:BagDisenchants()), before)
bench.Check("armed again", button:GetAttribute("type1") == "spell")
bench.Chat()
Menu("Keep ")
bench.Has("chat says how to undo", bench.Chat(), "To undo, right-click the Disenchant panel", true)
bench.Equal("picked: kept", #(addon:BagDisenchants()), before - 1)
bench.Has("the panel says so", table.concat(bench.Screen(), "\n"), "1 kept for yourself.", true)
bench.Has("what clicks do, on the panel", table.concat(bench.Screen(), "\n"), "Click: disenchant", true)
bench.Has("undo too", table.concat(bench.Screen(), "\n"), "Right-click: keep or undo", true)
bench.Has("undo in the same menu", Menu(), "Stop keeping", true)
Menu("Stop keeping")
bench.Equal("back on the list", #(addon:BagDisenchants()), before)
bench.HasNot("nothing kept: no line", table.concat(bench.Screen(), "\n"), " kept for yourself", true)
Menu("Keep ")
bench.Equal("kept: one left", #(addon:BagDisenchants()), 1)
bench.Check("in Kept for yourself", #addon:GetKeptItems() >= 2)
-- A key for it: the button's only while the panel is open
bench.HasNot("no key: not named", table.concat(bench.Screen(), "\n"), "Click or", true)
bench.world.keys = { GOLDSMITH_DISENCHANT = "F6" }
bench.Fire("UPDATE_BINDINGS")
bench.Equal("key clicks the button", bench.world.overrides.F6, "GoldsmithDisenchantButton:LeftButton")
bench.Has("named on the panel", table.concat(bench.Screen(), "\n"), "Click or F6: disenchant", true)
GoldsmithDisenchant:Hide()
bench.Equal("closed: not the button's", bench.world.overrides.F6, nil)
addon:OpenDisenchant()
bench.Equal("open again: it is", bench.world.overrides.F6, "GoldsmithDisenchantButton:LeftButton")
-- Combat hides it and brings it back
bench.Fire("PLAYER_REGEN_DISABLED")
bench.Check("combat: hidden", not GoldsmithDisenchant:IsShown())
bench.Equal("combat: key let go", bench.world.overrides.F6, nil)
bench.Fire("PLAYER_REGEN_ENABLED")
bench.Check("after: back", GoldsmithDisenchant:IsShown())
GoldsmithDisenchant:Hide()
-- Placing a Salvager opens it
aura = true
bench.Fire("UNIT_AURA", "player")
bench.Check("Salvager placed: opens", GoldsmithDisenchant:IsShown())
-- What's left is worth, its cost not taken off again; the hover follows
GoldsmithDB.settings.salvager = true
addon.ledger:addCost("Enchanting", "Bench Boots", 1, 500, "PURCHASE", OTHER)
local at = addon:DisenchantPile()
addon:OpenDisenchant()
bench.Has("Salvager placed: not charged again", table.concat(bench.Screen(), "\n"),
    "+" .. addon:FormatMoney(math.floor(at.costedValue - at.paid + 0.5)), true)
GoldsmithDB.settings.salvager = nil
local drawn, setBag = 0, GameTooltip.SetBagItem
GameTooltip.SetBagItem = function() drawn = drawn + 1 end
button._scripts.OnEnter(button)
bench.Fire("BAG_UPDATE_DELAYED") bench.Advance(1)
bench.Check("hover drawn again for the next item", drawn >= 2)
GameTooltip:SetOwner(UIParent)
GameTooltip.SetBagItem = setBag
bench.HasNot("no longer asks to place one", table.concat(bench.Screen(), "\n"), "Place an Arcane Salvager first")
aura = false
bench.Fire("UNIT_AURA", "player")
GoldsmithDisenchant:Hide()

-- A craft priced at its disenchant value
GoldsmithDB.kept = nil
addon:SetSetting("salvager", false)
local recipe
for _, r in pairs(GoldsmithDB.recipes) do if r.outputItemID and r.reagents and not r.isSalvage then recipe = r break end end
bench.Check("a recipe to test", recipe ~= nil)
if recipe then
    local was = recipe.outputItemID
    recipe.outputItemID = GREEN
    GoldsmithDB.itemFacts = GoldsmithDB.itemFacts or {}
    GoldsmithDB.itemFacts[GREEN] = { bind = 2 }
    local exit = addon:CraftExit(GREEN)
    bench.Equal("disenchanting beats no AH price", exit and exit.kind, "disenchant")
    local info = addon:GetRecipeProfit(recipe)
    bench.Near("its profit: the value less the cost", info.profit, 985 - info.cost, 1)
    local plan = addon:BuildPlan(recipe, 5, false)
    bench.Near("a plan's too", plan.revenue, 985 * plan.expectedOutput, 10)
    prices[GREEN] = 2000
    bench.Check("the AH clearly better: sold there", addon:CraftExit(GREEN) == nil)
    local ways = addon:CraftWays(GREEN, { price = 2000 })
    bench.Equal("hover: three ways", #ways, 3)
    bench.Check("AH marked best", ways[1].best and not ways[2].best)
    prices[GREEN] = nil
    -- Bind on pickup made by someone else can't be mailed
    GoldsmithDB.characters[me].professions.Enchanting = nil
    for key, c in pairs(GoldsmithDB.characters) do
        if key ~= me and addon:SameSide(key) then c.professions = c.professions or {} c.professions.Enchanting = { skill = 1 } break end
    end
    bench.Check("mailed to an alt", addon:CraftExit(GREEN) ~= nil)
    GoldsmithDB.itemFacts[GREEN].bind = 1
    bench.Check("bind on pickup: not", addon:CraftExit(GREEN) == nil)
    recipe.outputItemID = was
end

-- What they made
local log = GoldsmithDB.disenchant.log
table.insert(log, { time = time() - 60, itemID = GREEN, cost = 500, mats = { [SOUL] = 2 } })
table.insert(log, { time = time() - 60, itemID = OTHER, mats = { [SOUL] = 1 } })
local r = addon:DisenchantResults(time() - 3600)
bench.Equal("two disenchanted", r.count, 2)
bench.Near("made on the bought one", r.costedWorth - r.cost, 2 * 433 * 0.95 - 500, 1)
addon:ToggleWindow()
addon:ShowTab("stats")
bench.Advance(5)
bench.Has("Stats has a row", table.concat(bench.Screen(), "\n"), "Disenchanting", true)
bench.Done()
