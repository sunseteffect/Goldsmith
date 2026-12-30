-- Greens under their disenchant value in the AH panel's list, and the note
-- of what each buy was for (DisenchantBuy.lua, from the lab; user,
-- 2026-12-27: sorted by gold with the ROI beside it)
local bench = dofile(BENCH_DIR .. "bench.lua")
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local db = bench.LoadSaved()
db.foreverTest = true
db.disenchant, db.dealBuys, db.labBoughtFor = nil, nil, nil
-- What was picked on the lab's tab carries over
db.lab = { deLog = {}, deMinEach = 500 }
db.settings = db.settings or {}
for _, k in ipairs({ "tooltips", "salvager", "disenchantEverywhere", "disenchantEach", "disenchantReturn" }) do db.settings[k] = nil end
local addon = bench.Login("Mysticmead", { db = db })
addon:DisenchantDB()
bench.Equal("lab: least each", addon:Setting("disenchantEach"), 500)
bench.Equal("lab: least return, never changed there", addon:Setting("disenchantReturn"), 5)
GoldsmithDB.settings.disenchantReturn, GoldsmithDB.settings.buyShare = nil, nil
bench.Equal("20% return to start with", addon:Setting("disenchantReturn"), 20)
bench.Equal("10% of your gold to start with", addon:Setting("buyShare"), 10)
GoldsmithDB.settings.disenchantEach, GoldsmithDB.settings.disenchantReturn = 100, 10
GoldsmithDB.settings.buyShare = 25
addon:SetSetting("flipMin", 50)
GetMoney = function() return 10000000 end
local me = addon:CharKey()
for key, c in pairs(GoldsmithDB.characters) do if c.professions then c.professions.Enchanting = nil end end
GoldsmithDB.characters[me].professions = GoldsmithDB.characters[me].professions or {}
GoldsmithDB.characters[me].professions.Enchanting = { skill = 1 }

local ARMOR, WEAPON, LOW, CLOTH = 990101, 990102, 990103, 990104
local SOUL, ASTRAL, SHARD = 11083, 11082, 11084
bench.AddItem(ARMOR, "Bench Green", { quality = 2, level = 28, classID = 4, sellPrice = 10, stack = 1 })
bench.AddItem(WEAPON, "Bench Sword", { quality = 2, level = 50, classID = 2, sellPrice = 10, stack = 1 })
bench.AddItem(LOW, "Bench Dagger", { quality = 2, level = 18, classID = 2, sellPrice = 10, stack = 1 })
bench.AddItem(CLOTH, "Bench Junk", { quality = 1, level = 1, classID = 7, sellPrice = 1000, stack = 20 })
local prices = { [SOUL] = 433, [ASTRAL] = 1300, [SHARD] = 3200 }
addon.GetRegionPrices = function(_, id) return { sold = prices[id] or 2000 } end
addon.GetMarketPrice = function(_, id) return prices[id] or 2000 end
addon.GetAHPrice = addon.GetMarketPrice
addon.GetSaleRate = function() return 0.8 end
local value = addon:DisenchantValue(ARMOR).value -- 9s 85c
local function Rows(list) local out = {} for _, e in ipairs(list) do out[e.itemID] = e end return out end
local function Flips(listings, bid) return Rows(addon:DisenchantFlips(listings, bid)) end

local e = Flips({ [ARMOR] = { { 500, 2 }, { 800, 1 }, { 950, 1 } } })[ARMOR]
bench.Equal("two at 5s and one at 8s; 9s 50c returns under 10%", e and e.count, 3)
bench.Near("cost", e and e.cost, 1800, 1)
bench.Near("gain", e and e.gain, value * 3 - 1800, 1)
bench.Check("least each", Flips({ [ARMOR] = { { 500, 1 } } })[ARMOR] ~= nil)
GoldsmithDB.settings.disenchantEach = 500
bench.Check("makes 4s 85c, 5s wanted: left out", Flips({ [ARMOR] = { { 500, 1 } } })[ARMOR] == nil)
GoldsmithDB.settings.disenchantEach = 100
bench.Check("bid only: left out", Flips({ [ARMOR] = { { 500, 1 } } }, { [ARMOR] = 500 })[ARMOR] == nil)
bench.Check("a proven weapon: listed", Flips({ [WEAPON] = { { 100, 1 } } })[WEAPON] ~= nil)
bench.Check("a low weapon, not proven: left out", Flips({ [LOW] = { { 1, 1 } } })[LOW] == nil)

-- The most one may cost: a quarter of your gold here
GetMoney = function() return 2000 end
local list, over = addon:DisenchantFlips({ [ARMOR] = { { 500, 5 }, { 600, 1 } } })
bench.Equal("5s of 20s: five of them, not the 6s one", list[1] and list[1].count, 5)
bench.Equal("nor bought down to it later", list[1] and list[1].limit, 500)
GetMoney = function() return 1900 end
list, over = addon:DisenchantFlips({ [ARMOR] = { { 500, 5 } } })
bench.Equal("5s of 19s: left out", #list, 0)
bench.Equal("and counted, so the list says why", over, 1)
addon:SetSetting("buyShare", 0)
bench.Equal("no limit: listed", #(addon:DisenchantFlips({ [ARMOR] = { { 500, 5 } } })), 1)
addon:SetSetting("buyShare", 25)
GetMoney = function() return 10000000 end

-- How often it loses, while buying. Bench Green: 75% dust (1-2 at 4s 11c),
-- 20% essence (1-2 at 12s 35c), 5% shard (30s 40c)
local function Hover(row)
    local out = {}
    addon:AddDisenchantFlipLines({ AddLine = function() end, AddDoubleLine = function(_, a, b) table.insert(out, a .. " | " .. b) end }, row)
    return table.concat(out, "\n")
end
bench.Near("at 5s: one dust loses, 37.5%", addon:DisenchantLossChance(ARMOR, 500), 0.375, 0.001)
bench.Near("at 9s: any dust loses, 75%", addon:DisenchantLossChance(ARMOR, 900), 0.75, 0.001)
bench.Near("at 4s: never", addon:DisenchantLossChance(ARMOR, 400), 0, 0.001)
bench.Near("bell curve: one swing up", addon:LossChance(100, 100), 0.1587, 0.0005)
bench.Near("and one down", addon:LossChance(-100, 100), 0.8413, 0.0005)
bench.Has("hover, no pile: one line", Hover(Flips({ [ARMOR] = { { 500, 1 } } })[ARMOR]), "Risk of a loss | 38%", true)
bench.HasNot("the rest under Ctrl", Hover(Flips({ [ARMOR] = { { 500, 1 } } })[ARMOR]), "Loses money", true)
local plainExtra = addon.TooltipExtra
addon.TooltipExtra = function() return true end
bench.Has("hover: one", Hover(Flips({ [ARMOR] = { { 500, 1 } } })[ARMOR]), "Loses money | 38%", true)
local many = Hover(Flips({ [ARMOR] = { { 500, 40 } } })[ARMOR])
bench.Has("hover: profit each too", many, string.format(", %s each", addon:FormatMoney(math.floor(Flips({ [ARMOR] = { { 500, 40 } } })[ARMOR].gain / 40 + 0.5))), true)
bench.Has("hover: one of many", many, "One loses money | 38%", true)
bench.Has("hover: all of them", many, "All 40 together | under 1%", true)
-- Orange from about 22% (user, 2026-12-29: a white one at 24%)
local realChance = addon.DisenchantLossChance
local function Orange(chance)
    addon.DisenchantLossChance = function() return chance end
    local text, green
    addon:AddDisenchantFlipLines({ AddLine = function() end, AddDoubleLine = function(_, a, b, _, _, _, _, g)
        if a == "Loses money" then text, green = b, g end
    end }, Flips({ [ARMOR] = { { 500, 1 } } })[ARMOR])
    addon.DisenchantLossChance = realChance
    return text, green == 0.6
end
local text, orange = Orange(0.23)
bench.Check("23%: orange", text == "23%" and orange, text)
text, orange = Orange(0.21)
bench.Check("21%: white", text == "21%" and not orange, text)

-- With what you've bought so far (user, 2026-12-29: "i buy over a span of
-- time"): on every character of this side, not the other's
addon.TooltipExtra = plainExtra
bench.HasNot("nothing bought yet: not with a pile", many, "Risk of a loss, with", true)
local realPurchases = addon.ledger.index
addon.SetTestPile = function(n, paid)
    local ix = realPurchases(addon.ledger)
    addon.ledger.index = function() return setmetatable({ purchasesByID = setmetatable({ [ARMOR] = { { id = 99990077,
        timestamp = time() - 100, quantity = n, totalCopper = n * paid, itemID = ARMOR, character = me:match("^[^-]+"),
        realm = me:match("-(.+)$") } } }, { __index = ix.purchasesByID }) }, { __index = ix }) end
end
local realSame, realWay = addon.EntrySameSide, addon.BestWayOut
addon.EntrySameSide = function() return true end
addon.BestWayOut = function(_, id) return { best = "disenchant", de = value } end
local held = GoldsmithDB.disenchant.held or {}
GoldsmithDB.disenchant.held = { ["Bank Alt-Bench"] = { bags = { [ARMOR] = 4 }, mail = { [ARMOR] = 6 } },
    ["Foe-Bench"] = { bags = { [ARMOR] = 50 } } }
local realSide = addon.SameSide
addon.SameSide = function(_, key) return key ~= "Foe-Bench" end
addon.SetTestPile(100, 700)
local three = Flips({ [ARMOR] = { { 700, 3 } } })[ARMOR]
local n, before, after = addon:DisenchantRiskWith(ARMOR, three.gain, three.detail.swing, 3)
bench.Equal("ten on the alt, none of the other side's", n, 10)
bench.Near("ten now", before, addon:LossChance(10 * (value - 700), three.detail.swing * math.sqrt(10)), 0.0001)
bench.Near("thirteen with these", after, addon:LossChance(13 * (value - 700), three.detail.swing * math.sqrt(13)), 0.0001)
bench.Check("three more alike: safer", after < before, before .. " > " .. after)
bench.Has("hover: now", Hover(three), string.format("Risk of a loss, with your 10 | %d%% to %d%%", before * 100 + 0.5, after * 100 + 0.5), true)
-- A few: every roll counted out. One dust or two at 4s 11c, an essence or
-- two, a shard: bought at 7s, one dust (37.5%) is a loss of 2s 89c
local from, to, loses, under, over = addon:DisenchantSpread({ ARMOR }, false, 700)
bench.Check("the ends: 16% at most each", under <= 0.16 and over <= 0.16, under .. " " .. over)
local _, _, _, u10, o10 = addon:DisenchantSpread({ ARMOR, ARMOR, ARMOR, ARMOR, ARMOR, ARMOR, ARMOR, ARMOR, ARMOR, ARMOR }, false, 7000)
bench.Check("ten: near 16% each", u10 > 0.12 and o10 > 0.12, u10 .. " " .. o10)
bench.Near("one: the usual worst is one dust", from, 411 - 700, 1)
bench.Near("one: how often it loses", loses, 0.375, 0.001)
bench.Check("never loses more than it cost", from > -700)
local _, _, two = addon:DisenchantSpread({ ARMOR, ARMOR }, false, 1400)
-- Two: 1+1, 1+2 dust (8s 23c, 12s 34c) lose at 14s; and any with one dust
-- and one essence is over
bench.Near("two: both ways counted", two, 0.375 * 0.375 + 2 * 0.375 * 0.375, 0.001)
local realExtra = addon.TooltipExtra
addon.TooltipExtra = function() return true end
local ctrl = Hover(three)
bench.Has("Ctrl: which, and who has them", ctrl, "Bench Green x10 | Bank's ", true)
bench.Has("in the bags", ctrl, "Bank's bags", true)
bench.Has("and the mail", ctrl, "Bank's mail", true)
addon.TooltipExtra = realExtra
local _, b2, a2 = addon:DisenchantRiskWith(ARMOR, 500, 20000, 1)
bench.Check("one dear one that swings far: riskier", a2 > b2, b2 .. " > " .. a2)
-- Values count a Salvager; its cost is the whole round's, only in the panel
-- and the to-do (user, 2026-12-29)
local realPrice = addon.GetMarketPrice
addon.GetMarketPrice = function(self, id) if id == 279985 then return 15098 end return realPrice(self, id) end
GoldsmithDB.settings.salvager = true
local on = addon:DisenchantValue(ARMOR, true)
local _, b3 = addon:DisenchantRiskWith(ARMOR, three.gain, three.detail.swing, 3)
bench.Near("Salvager on: what it adds, not what it costs", b3, addon:LossChance(10 * (on.value - 700), on.swing * math.sqrt(10)), 0.0001)
GoldsmithDB.settings.salvager = nil
addon.GetMarketPrice = realPrice
bench.Equal("the panel: this character's only", addon:DisenchantPile().count, 0)
addon.ledger.index, addon.EntrySameSide, addon.BestWayOut, addon.SameSide = realPurchases, realSame, realWay, realSide
GoldsmithDB.disenchant.held = held
bench.Fire("BAG_UPDATE_DELAYED") bench.Advance(3)
bench.Check("bags kept for your other characters", type(GoldsmithDB.disenchant.held[me].bags) == "table")

-- Epics: not until yours prove it (user, 2026-12-29: a 57g Warbear Helm)
local EPIC, NEXUS = 990105, 20725
bench.AddItem(EPIC, "Bench Epic Helm", { quality = 4, level = 61, classID = 4, sellPrice = 10, stack = 1 })
prices[NEXUS] = 460000
local function EpicRow() return Flips({ [EPIC] = { { 500000, 1 } } })[EPIC] end
bench.Check("an epic: still has a value", (addon:DisenchantValue(EPIC) or {}).value ~= nil)
bench.Check("not proven: left out", EpicRow() == nil)
local log = GoldsmithDB.disenchant.log
for _ = 1, 3 do table.insert(log, { itemID = EPIC, time = time(), mats = { [NEXUS] = 1 } }) end
bench.Check("one crystal each time, never two: still out", EpicRow() == nil)
table.insert(log, { itemID = EPIC, time = time(), mats = { [NEXUS] = 2 } })
local er = EpicRow()
bench.Check("one and two seen: listed", er ~= nil)
-- What one bad roll costs, when it's much of your gold
local function Lines(row)
    local out = {}
    addon:AddDisenchantFlipLines({ AddLine = function() end,
        AddDoubleLine = function(_, a, b) table.insert(out, a .. " | " .. b) end }, row)
    return table.concat(out, "\n")
end
bench.Near("worst: one crystal", er and er.detail.worst, 437000, 1)
GetMoney = function() return 550000 end
bench.Check("over a quarter of 55g: not listed", EpicRow() == nil)
bench.Has("6g 30s down is much of 55g", Lines(er), "Worst roll | -", true)
GetMoney = function() return 10000000 end
bench.HasNot("not of 1,000g", Lines(er), "Worst roll", true)
for _ = 1, 4 do table.remove(log) end

-- Who disenchants
GoldsmithDB.characters[me].professions.Enchanting = nil
bench.Check("no enchanter: nothing", next(Flips({ [ARMOR] = { { 500, 1 } } })) == nil)
local alt
for key, c in pairs(GoldsmithDB.characters) do
    if key ~= me and addon:SameSide(key) then alt = key c.professions = c.professions or {} c.professions.Enchanting = { skill = 1 } break end
end
bench.Check("an alt's: listed", alt ~= nil and Flips({ [ARMOR] = { { 500, 1 } } })[ARMOR] ~= nil)
GoldsmithDB.settings.disenchantEverywhere = false
bench.Check("enchanters only: not here", next(Flips({ [ARMOR] = { { 500, 1 } } })) == nil)
GoldsmithDB.settings.disenchantEverywhere = nil

-- In the AH panel's list with vendor buys, most gold first
C_AuctionHouse.GetBrowseResults = function()
    return { { itemKey = { itemID = ARMOR }, minPrice = 500 }, { itemKey = { itemID = CLOTH }, minPrice = 900 } }
end
addon:FindVendorFlips("pages")
bench.Advance(3)
local list = addon:GetFlips()
bench.Equal("both listed", #list, 2)
bench.Equal("most gold first", list[1] and list[1].itemID, ARMOR)
bench.Equal("to disenchant", list[1] and list[1].exit, "disenchant")
bench.Equal("for a vendor", list[2] and list[2].exit, nil)
bench.Has("chat says so", bench.Chat(), "under vendor or disenchant value", true)

-- The row's hover
local lines = {}
GameTooltip.AddDoubleLine = function(_, l, r) table.insert(lines, tostring(l) .. " " .. tostring(r)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
addon:AddDisenchantFlipLines(GameTooltip, list[1], true)
local text = table.concat(lines, "\n")
bench.Has("hover: what it makes, with ROI", text, "You make about " .. addon:FormatMoney(list[1].gain) .. " (97%)", true)
bench.Has("hover: whose", text, "Mail to", true)
bench.HasNot("materials wait for Ctrl", text, "on average", true)
lines = {}
bench.world.modifiers.ctrl = true
addon:AddDisenchantFlipLines(GameTooltip, list[1], true)
bench.world.modifiers.ctrl = nil
bench.Has("Ctrl: materials", table.concat(lines, "\n"), "Each gives, on average", true)

-- What it was bought for
local function Hover(id)
    lines = {}
    for _, fn in ipairs(callbacks) do fn(GameTooltip, { id = id, lines = {} }) end
    return table.concat(lines, "\n")
end
bench.SetBags({ [ARMOR] = 0, [CLOTH] = 0 })
addon:NoteBuyFor(list[1])
bench.Equal("clicked, not bought", addon:BoughtFor(ARMOR), nil)
addon.ledger:addCost("Enchanting", "Bench Green", 1, 500, "PURCHASE", ARMOR)
bench.Equal("bought, in the mail", addon:BoughtFor(ARMOR), "disenchant")
bench.SetBags({ [ARMOR] = 1 })
bench.Has("hover says it", Hover(ARMOR), "ought: disenchant it", true)
bench.SetBags({ [ARMOR] = 0 })
bench.Equal("disenchanted: gone", addon:BoughtFor(ARMOR), nil)
bench.HasNot("hover: plain again", Hover(ARMOR), "ought:", true)
addon:NoteBuyFor(list[2])
addon.ledger:addCost("Enchanting", "Bench Junk", 1, 900, "PURCHASE", CLOTH)
bench.SetBags({ [CLOTH] = 1 })
bench.Has("for a vendor, not gear", Hover(CLOTH), "ought: sell to a vendor", true)
GoldsmithDB.dealBuys[ARMOR] = { exit = "disenchant", time = time() - 16 * 60 }
bench.Equal("never bought: forgotten", addon:BoughtFor(ARMOR), nil)

-- A big scan: worked out in one go, so it has to be quick
local big = {}
for i = 1, 3000 do
    bench.AddItem(991000 + i, "Bench Gear " .. i, { quality = 2, level = 26 + i % 35, classID = i % 2 == 0 and 4 or 2, sellPrice = 10, stack = 1 })
    big[991000 + i] = { { 300, 2 } }
end
local t = os.clock()
addon:DisenchantFlips(big)
local ms = (os.clock() - t) * 1000
print(string.format("      3000 greens: %.0f ms", ms))
bench.Check("3,000 greens under 100 ms", ms < 100, ms)
bench.Done()
