-- Forever: the trade company tab, named for your faction's: every writ
-- and Waylaid Crate with what it costs today and what it gives, sorted by
-- cost per rep or per Favor, writs grouped by hand-in zone (user,
-- 2026-11-20).
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.searchPrices, db.orderBooks = {}, {}
WOW_PROJECT_ID = 18
local addon = bench.Login("Mysticmead", { db = db })
addon.isForever = true
bench.AddItem(264067, "Craftsman's Writ: Wildvine Potion", { stack = 1 })
bench.AddItem(264030, "Craftsman's Writ: Explosive Sheep", { stack = 1 })
bench.AddItem(9144, "Wildvine Potion", { stack = 5 })
bench.AddItem(4384, "Explosive Sheep", { stack = 5 })
bench.AddItem(248686, "Waylaid Crate: Journeyman Herbs", { stack = 1 })
bench.AddItem(3820, "Stranglekelp", { stack = 20 })
GoldsmithDB.ownScan = { time = time() - 60, method = "pages", items = 6, group = addon:RealmGroup(),
    prices = { [264067] = { 9954, 9954, 58 }, [9144] = { 630, 630, 257 }, [264030] = { 5900, 5900, 84 },
        [4384] = { 1100, 1100, 77 }, [248686] = { 300, 300, 20 }, [3820] = { 50, 50, 400 } } }
GoldsmithDB.writHandIns, GoldsmithDB.writLevels, GoldsmithDB.ui2.trade = nil, nil, nil
addon:DataChanged()

-- The bench has no frame sizes, so lists show no rows: the list's fill
-- and hover are called on each row instead
local listOpts
local List = addon.UI.List
addon.UI.List = function(parent, opts) listOpts = opts return List(parent, opts) end
local function Drawn()
    local out = {}
    local function Cell()
        return { SetText = function(_, t) if t and t ~= "" then table.insert(out, t) end end,
            SetTextColor = function() end }
    end
    local cols = { "name", "level", "rep", "writCost", "itemCost", "pouch", "net", "per", "hand", "have",
        "favor", "crateCost", "fillCost", "pays", "fill" }
    for _, item in ipairs((addon:TradeTabRows())) do
        local row = { cells = {} }
        for _, k in ipairs(cols) do row.cells[k] = Cell() end
        listOpts.fill(row, item)
        listOpts.tooltip(GameTooltip, item)
    end
    return table.concat(out, "\n")
end
addon:ToggleWindow()
addon:ShowTab("trade")
addon.UI.List = List
bench.Advance(3)
local screen = table.concat(bench.Screen(), "\n")
bench.Has("tab named for the Horde's company", screen, "Durotar Supply & Logistics", true)
bench.Has("per rep column", screen, "PER REP", true)

-- Writs: cheapest per rep first, the pouch's average off
GoldsmithDB.ui2.trade.hideUnpriced = true
local rows = addon:TradeTabRows()
bench.Equal("only priced: 2", #rows, 2)
addon.RefreshWindow()
bench.Advance(3)
bench.Has("footer says how many", table.concat(bench.Screen(), " "), "Showing the 2 of 150 writs on the AH.", true)
bench.Equal("cheapest first: Explosive Sheep", rows[1].name, "Explosive Sheep")
bench.Equal("its net: 59s + 11s - ~90s pouch", rows[1].net, 7000 - 9000)
bench.Equal("Wildvine second", rows[2].name, "Wildvine Potion")
bench.Equal("Wildvine net", rows[2].net, 9954 + 630 - 9000)
bench.Equal("hand in from the guide", rows[2].hand.zone, "Un'Goro Crater")

-- The level a hover read wins over the guide's
GoldsmithDB.writLevels = { ["Explosive Sheep"] = "Journeyman" }
rows = addon:TradeTabRows()
local sheep
for _, r in ipairs(rows) do if r.name == "Explosive Sheep" then sheep = r end end
bench.Equal("hovered level: Journeyman, 175 rep", sheep.rep, 175)
bench.Equal("its pouch: the middle of ~10s-38s", sheep.pouch, 2400)

-- Sorting by a column, then the other way
GoldsmithDB.ui2.trade.sort = { writ = { key = "net", desc = true } }
rows = addon:TradeTabRows()
-- Sheep, read as Journeyman above: 70s - ~24s pouch, over Wildvine's
-- 1g 5s - ~90s
bench.Equal("net, highest first", rows[1].name, "Explosive Sheep")

-- By hand-in zone: a line per zone with its totals; done left out.
-- Done is per character and for good (one-time since 2026-12-08); a
-- hand-in from before, with no character, isn't done
GoldsmithDB.ui2.trade.sort = {}
GoldsmithDB.ui2.trade.group = "zone"
GoldsmithDB.writHandIns = {
    ["Wildvine Potion"] = { npc = "Spark Nilminer", zone = "Un'Goro Crater", time = time() - 30 * 86400,
        done = { [addon.charKey] = time() - 30 * 86400 } },
    ["Explosive Sheep"] = { npc = "Alyce", zone = "Arathi Highlands", time = time() },
    ["Elixir of Defense"] = { npc = "Rizzle", zone = "Thousand Needles", time = time(), done = { ["Other Alt-Realm"] = time() } },
}
rows = addon:TradeTabRows()
bench.Equal("zone line first", rows[1].header, true)
local ungoro
for _, r in ipairs(rows) do if r.header and r.zone == "Un'Goro Crater" then ungoro = r end end
bench.Check("an Un'Goro line", ungoro ~= nil)
bench.Equal("done: not in its totals", ungoro.count, 0)
local vine
for _, r in ipairs(rows) do if r.name == "Wildvine Potion" then vine = r end end
bench.Equal("Wildvine done 30 days ago: done", vine.done, true)
local oldEntry
for _, r in ipairs(rows) do if r.name == "Explosive Sheep" then oldEntry = r end end
bench.Equal("hand-in from before, no character: not done", oldEntry and oldEntry.done, false)
bench.Equal("done by another character: not done here", addon:WritDone("Elixir of Defense"), false)
local drawn = Drawn()
bench.Has("shows done", drawn, "done", true)
bench.HasNot("no 'done today'", drawn, "done today", true)
bench.Has("zone line with levels", drawn, "Arathi Highlands (30-40)", true)

-- By area: zones next to each other under one line (user, 2026-11-20:
-- "i don't know which zones are close to each other")
GoldsmithDB.ui2.trade.group = "area"
rows = addon:TradeTabRows()
local lordaeron, south
for _, r in ipairs(rows) do
    if r.header and r.zone == "Lordaeron (north Eastern Kingdoms)" then lordaeron = r end
    if r.header and r.zone == "Southern Kalimdor" then south = r end
end
bench.Check("Arathi's writ under Lordaeron", lordaeron ~= nil and lordaeron.zones["Arathi Highlands"] == 1)
bench.Check("Un'Goro's under Southern Kalimdor", south ~= nil and south.zones["Un'Goro Crater"] == 1)
bench.Equal("an area line is an area", lordaeron.area, true)
bench.Equal("its levels: its zones'", lordaeron.hand.low, 30)
drawn = Drawn()
bench.Has("area line drawn", drawn, "Lordaeron (north Eastern Kingdoms) (30-40)", true)
-- The old tick box's setting becomes Group by: hand-in zone
GoldsmithDB.ui2.trade.group, GoldsmithDB.ui2.trade.byZone = nil, true
addon:TradeTabRows()
bench.Equal("old By hand-in zone kept", GoldsmithDB.ui2.trade.group, "zone")

-- Over my level: hidden when ticked
local unitLevel = UnitLevel
UnitLevel = function() return 35 end
GoldsmithDB.ui2.trade.hideHigh = true
GoldsmithDB.ui2.trade.group = nil
rows = addon:TradeTabRows()
bench.Equal("level 35: Un'Goro hidden", #rows, 1)
UnitLevel = unitLevel
GoldsmithDB.ui2.trade.hideHigh = nil

-- Crates: cost filled, less what it pays, per Favor. Expert: 15 and
-- 7s 50c raw, 30 and 15s crafted (a wowhead comment, 2026-11-20)
GoldsmithDB.ui2.trade.mode = "crate"
rows = addon:TradeTabRows()
local herbs
for _, r in ipairs(rows) do if r.name == "Journeyman Herbs" then herbs = r end end
bench.Equal("crate: Journeyman Herbs priced", herbs.crateCost, 300)
local noID = 0
for _, r in ipairs(addon:CrateRows()) do if not r.crateID then noID = noID + 1 end end
bench.Equal("every crate's ID known (30, from the user's game)", noID, 0)
bench.Equal("its fill: 10 Stranglekelp", herbs.fill.name, "Stranglekelp")
bench.Equal("raw materials: 10 Favor", herbs.favor, 10)
bench.Equal("net: crate + fill - 5s it pays", herbs.net, 300 + 500 - 500)
bench.Equal("per Favor", herbs.per, 30)
local expertOre, expertIngots
for _, r in ipairs(addon:CrateRows()) do
    if r.name == "Expert Ore" then expertOre = r elseif r.name == "Expert Ingots" then expertIngots = r end
end
bench.Equal("Expert raw: 15 Favor", expertOre.favor, 15)
bench.Equal("Expert raw pays 7s 50c", expertOre.pays, 750)
bench.Equal("Expert crafted: 30 Favor", expertIngots.favor, 30)
bench.Equal("Expert crafted pays 15s", expertIngots.pays, 1500)
local artisanOre
for _, r in ipairs(addon:CrateRows()) do if r.name == "Artisan Ore" then artisanOre = r end end
bench.Equal("Artisan: an estimate, 20 Favor", artisanOre.favor, 20)
bench.Equal("Artisan: marked an estimate", artisanOre.estimated, true)
bench.Equal("Expert: not an estimate", expertOre.estimated, nil)
addon.RefreshWindow()
bench.Advance(3)
screen = table.concat(bench.Screen(), "\n")
bench.Has("crates: per Favor column", screen, "PER FAVOR", true)
bench.Has("crates drawn", Drawn(), "10 Stranglekelp", true)
bench.Has("crates: hand in to Dokimi", screen, "Dokimi", true)
-- Turning a crate in teaches what it gives: the Favor that comes in as
-- a Sealed crate leaves your bags, and the money with it. The least seen
-- is kept (15% pay double). Artisan's estimate gives way to it (user,
-- 2026-11-20: "lets learn")
bench.AddItem(990960, "Sealed Artisan Crate", { stack = 1, quality = 2 })
bench.AddItem(990961, "Sealed Artisan Crate", { stack = 1, quality = 1 })
bench.world.currencies = bench.world.currencies or {}
bench.world.currencies[3000] = { name = "Merchant's Favor", quantity = 0 }
GoldsmithDB.crateFavor = nil
local function TurnIn(id, favor, money, moneyFirst)
    local c = bench.world.currencies[3000]
    bench.SetBags({ [id] = 1 })
    bench.Advance(10)
    bench.SetBags({ [id] = false })
    if moneyFirst then bench.SetMoney(GetMoney() + money) end
    c.quantity = c.quantity + favor
    bench.Fire("CURRENCY_DISPLAY_UPDATE", 3000, c.quantity, favor)
    if not moneyFirst then bench.SetMoney(GetMoney() + money) end
    bench.Advance(10)
end
TurnIn(990960, 40, 2000)
bench.Equal("green Artisan: 40 Favor learned", GoldsmithDB.crateFavor.Artisan[2].favor, 40)
bench.Equal("and the 20s it paid", GoldsmithDB.crateFavor.Artisan[2].pays, 2000)
local parts
for _, r in ipairs(addon:CrateRows()) do if r.name == "Artisan Parts" then parts = r end end
bench.Equal("Artisan Parts: learned, not an estimate", parts.estimated, nil)
bench.Equal("marked learned", parts.learned, true)
-- A doubled one (the bonus) doesn't raise it
TurnIn(990960, 80, 2000)
bench.Equal("doubled: still 40", GoldsmithDB.crateFavor.Artisan[2].favor, 40)
bench.Equal("seen twice", GoldsmithDB.crateFavor.Artisan[2].count, 2)
-- White, the money coming first
TurnIn(990961, 20, 1000, true)
bench.Equal("white Artisan: 20", GoldsmithDB.crateFavor.Artisan[1].favor, 20)
bench.Equal("white pays 10s", GoldsmithDB.crateFavor.Artisan[1].pays, 1000)
-- A crate sold or mailed: no Favor, nothing learned
GoldsmithDB.crateFavor = nil
bench.SetBags({ [990960] = 1 })
bench.Advance(10)
bench.SetBags({ [990960] = false })
bench.SetMoney(GetMoney() + 5000)
bench.Advance(10)
bench.Equal("crate sold: nothing learned", GoldsmithDB.crateFavor, nil)
-- Favor from something else, no crate gone: nothing learned
local c = bench.world.currencies[3000]
c.quantity = c.quantity + 10
bench.Fire("CURRENCY_DISPLAY_UPDATE", 3000, c.quantity, 10)
bench.Advance(10)
bench.Equal("Favor without a crate: nothing learned", GoldsmithDB.crateFavor, nil)

GoldsmithDB.ui2.trade.mode = "writ"

-- Settings > Display > Trade company off: no tab, no writ or crate lines
-- on hovers (user, 2026-11-20: "remove the clutter for them")
local function HoverLines(name)
    local n = 0
    local tip = { AddDoubleLine = function() n = n + 1 end, AddLine = function() n = n + 1 end }
    addon:AddWritTooltipLines(tip, name, false, 100, {})
    addon:AddCrateTooltipLines(tip, name, false, 100)
    return n
end
bench.Check("on: writ hover lines", HoverLines("Craftsman's Writ: Wildvine Potion") > 0)
addon:ShowTab("trade")
addon:SetSetting("tradeRep", false)
addon:UpdateTradeTab()
bench.Advance(3)
bench.HasNot("off: no tab", table.concat(bench.Screen(), "\n"), "Durotar Supply & Logistics", true)
bench.Has("off: back on the Overview", table.concat(bench.Screen(), "\n"), "Do this next", true)
bench.Equal("off: no writ lines", HoverLines("Craftsman's Writ: Wildvine Potion"), 0)
bench.Equal("off: no crate lines", HoverLines("Waylaid Crate: Journeyman Herbs"), 0)
addon:SetSetting("tradeRep", true)
addon:UpdateTradeTab()
bench.Advance(3)
bench.Has("on again: the tab", table.concat(bench.Screen(), "\n"), "Durotar Supply & Logistics", true)

bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
