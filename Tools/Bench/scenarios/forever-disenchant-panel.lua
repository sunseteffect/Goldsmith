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
bench.Has("panel: Salvager worth placing", text, "Place an Arcane Salvager first")
bench.Has("panel: take the mail out", text, "Take these out first: 4 in your mail.")
local button = GoldsmithDisenchantButton
bench.Equal("armed with the spell", button:GetAttribute("type1"), "spell")
local first = list[1]
bench.Check("on a bag slot", button:GetAttribute("target-item") ~= nil)
-- Right-click keeps it, in Kept for yourself
button._scripts.PreClick(button, "RightButton")
bench.Equal("right-click: no spell", button:GetAttribute("type1"), nil)
button._scripts.PostClick(button, "RightButton")
bench.Advance(1)
bench.Equal("kept: one left", #(addon:BagDisenchants()), 1)
bench.Check("in Kept for yourself", #addon:GetKeptItems() >= 2)
-- Combat hides it and brings it back
bench.Fire("PLAYER_REGEN_DISABLED")
bench.Check("combat: hidden", not GoldsmithDisenchant:IsShown())
bench.Fire("PLAYER_REGEN_ENABLED")
bench.Check("after: back", GoldsmithDisenchant:IsShown())
GoldsmithDisenchant:Hide()
-- Placing a Salvager opens it
aura = true
bench.Fire("UNIT_AURA", "player")
bench.Check("Salvager placed: opens", GoldsmithDisenchant:IsShown())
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
