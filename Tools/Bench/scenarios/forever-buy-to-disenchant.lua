-- Greens under their disenchant value in the AH panel's list, and the note
-- of what each buy was for (DisenchantBuy.lua, from the lab; user,
-- 2026-12-27: sorted by gold with the ROI beside it)
local bench = dofile(BENCH_DIR .. "bench.lua")
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local db = bench.LoadSaved()
db.foreverTest = true
db.disenchant, db.boughtFor, db.labBoughtFor = nil, nil, nil
-- What was picked on the lab's tab carries over
db.lab = { deLog = {}, deMinEach = 500 }
db.settings = db.settings or {}
for _, k in ipairs({ "tooltips", "salvager", "disenchantEverywhere", "disenchantEach", "disenchantReturn" }) do db.settings[k] = nil end
local addon = bench.Login("Mysticmead", { db = db })
addon:DisenchantDB()
bench.Equal("lab: least each", addon:Setting("disenchantEach"), 500)
bench.Equal("lab: least return, never changed there", addon:Setting("disenchantReturn"), 5)
GoldsmithDB.settings.disenchantEach, GoldsmithDB.settings.disenchantReturn = 100, 10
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
GoldsmithDB.boughtFor[ARMOR] = { exit = "disenchant", time = time() - 16 * 60 }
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
