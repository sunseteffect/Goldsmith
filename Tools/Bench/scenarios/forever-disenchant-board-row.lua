-- Disenchant materials sell as one "Disenchanting" row on the Items
-- tab's profit and ROI boards (user, 2026-11-30: "is this accurate that i
-- made that much off of greater eternal essence?"). Each disenchant's cost
-- goes to what that roll gave, so a lucky essence read +11g 90s while the
-- dust from the same greens lost 13g. Only the whole is a real number.
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
db.foreverTest = true
db.lab, db.disenchant = nil, nil
local ITEM, DUST, ESSENCE, DE = 990040, 11083, 11082, 13262
local addon = bench.Login("Mordraxia Deepgrave", { db = db, bags = {} })
bench.AddItem(ITEM, "Bench Sash of the Owl", { quality = 2, level = 28, classID = 4, sellPrice = 100, stack = 1 })
bench.PinPrices(addon, { [DUST] = 300, [ESSENCE] = 2000 })
addon.GetRegionPrices = function() return nil end
addon.GetSaleRate = function() return 0.8 end
-- A day past your data: today's boards hold only what this does
bench.world.baseTime = bench.world.baseTime + 86400

-- 2 dust bought on the AH at 3s each, then two greens at 10s each
addon.ledger:addCost("Unassigned", "Soul Dust", 2, 600, "PURCHASE", DUST)
bench.Advance(60)
addon.ledger:addCost("Unassigned", "Bench Sash of the Owl", 2, 2000, "PURCHASE", ITEM)
bench.Advance(60)

local loot, source = {}, nil
GetNumLootItems = function() return #loot end
GetLootSourceInfo = function() return source end
GetLootSlotLink = function(i) return loot[i] and ("|Hitem:" .. loot[i][1] .. "::|h[x]|h") end
GetLootSlotInfo = function(i) return nil, nil, loot[i] and loot[i][2] end
local casts = 0
local function Disenchant(mats, from)
    loot, source = mats, from
    casts = casts + 1
    local guid = "Cast-9-" .. casts
    bench.Fire("UNIT_SPELLCAST_START", "player", guid, DE)
    bench.Advance(1)
    bench.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, DE)
    bench.Fire("LOOT_OPENED", false)
    bench.Fire("LOOT_CLOSED")
    bench.Advance(1)
end
-- A lucky roll (one essence) and an unlucky one (4 dust). Their 20s is
-- shared by value (pooled, 2026-12-01): essence 20s of 32s, dust 12s
Disenchant({ { ESSENCE, 1 } }, "Item-" .. ITEM .. "-0-AAA")
Disenchant({ { DUST, 4 } }, "Item-" .. ITEM .. "-0-BBB")
bench.Equal("both logged", #(GoldsmithDB.disenchant.log or {}), 2)
bench.Advance(60)

-- Sold as RecordSale does: cost from GetUnitCostBasis
local function Sell(name, id, qty, copper)
    local unit, partial, source = addon:GetUnitCostBasis(name, qty, id)
    local cost = unit and math.floor(unit * qty + 0.5)
    addon.ledger:addRevenue("Unassigned", name, qty, copper, cost, partial, 0, cost and source, id)
    return cost
end
local essenceCost = Sell("Greater Astral Essence", ESSENCE, 1, 2000)
-- 6 dust: the 4 disenchanted (newest) and the 2 bought
local dustCost = Sell("Soul Dust", DUST, 6, 900)
bench.Near("essence: 20s x 20/32", essenceCost, 1250, 1)
bench.Near("dust: 7s 50c for 4 + 6s for 2", dustCost, 1350, 1)

local sale
for _, e in ipairs(addon.ledger:getAll()) do if e.type == "REVENUE" and e.item == "Soul Dust" then sale = e end end
bench.Equal("dust sale: 4 of 6 from disenchants", sale and addon:DisenchantedUnits(sale), 4)

-- The bench's items carry no expansion: show every one, as Forever does
addon.AllExpansionsShown = function() return true end
local boards = addon:GetItemBoards("All", "today")
local function Find(list, name)
    for _, i in ipairs(list) do if i.name == name then return i end end
end
local row = Find(boards.profit, "Disenchanting")
-- Essence 20s - 12s 50c, plus 4/6 of the dust sale: 9s - 13s 50c
local want = (2000 - 1250) + (900 - 1350) * 4 / 6
bench.Check("profit board: one Disenchanting row", row ~= nil and row.disenchant)
bench.Near("its profit: the whole", row and row.profit, want, 1)
bench.Equal("its materials", row and #row.mats, 2)
bench.Equal("its units", row and row.units, 5)
bench.Check("essence not on its own", Find(boards.profit, "Greater Astral Essence") == nil)
-- The bought dust stays its own item: 3s for 2 bought at 3s each = 0, not on
-- the profit board; fastest sellers keep each item
bench.Check("bought dust: not a profit row", Find(boards.profit, "Soul Dust") == nil)
local fast = Find(boards.fastest, "Greater Astral Essence")
bench.Check("fastest: essence still its own", fast ~= nil or #boards.fastest == 8)

-- On the Items tab: the row, and a click opens History > Disenchants
GoldsmithDB.ui2.range = "today"
GoldsmithDB.ui2.historyKind = nil
-- The boards, not In stock or Cheap materials as left in game
GoldsmithDB.ui2.itemsInBags, GoldsmithDB.ui2.itemsCheap = nil, nil
addon:ToggleWindow()
addon:ShowTab("items")
bench.Advance(5)
bench.Has("Items tab: the row", table.concat(bench.Screen(), "\n"), "Disenchanting", true)
bench.Click("Disenchanting")
bench.Equal("click: History's Disenchants", GoldsmithDB.ui2.historyKind, "Opened")

bench.Done()
