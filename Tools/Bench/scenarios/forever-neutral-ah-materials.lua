-- Forever: Neutral AH for materials (user, 2026-12-27). Off by default.
-- On, a plan buys a material at the neutral AH when its scan there (under
-- a day old) is cheaper; the row says Neutral AH, the footer counts it, and
-- Buy next offers it only at that AH, naming it at the other.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })
GoldsmithDB.materialPicks = nil
bench.Equal("off by default", addon:Setting("neutralMaterials"), false)

addon:ToggleWindow()
addon:ShowTab("crafts")
GoldsmithDB.ui2.craftsOnlyMine, GoldsmithDB.ui2.profession, GoldsmithDB.ui2.craftsShow = nil, "All", "all"
addon.RefreshWindow()
bench.Advance(3)
local view = addon:GetTabScreen("crafts").view
local ps = view.plan

-- A plan buying a material on the AH
local target, node
for i, item in ipairs(view.list.items or {}) do
    if i > 60 or target then break end
    if item.recipe and not item.salvage then
        addon:OpenCraftPlan(item.recipe, item.info, item.charKey, nil, nil, 1)
        bench.Advance(3)
        for _, n in ipairs(ps.current and ps.current.nodes or {}) do
            if not target and n.best and n.best.method == "Buy" and (n.toGet or 0) > 0 and not n.options.craft then
                target, node = item, n
            end
        end
    end
end
bench.Check("a plan buying on the AH (what this tests)", target ~= nil)
if not target then bench.Done() return end
local id, unit = node.itemID, node.best.unit

GoldsmithDB.neutralScan = { time = time(), group = addon:RealmGroup(), items = 1, neutral = true,
    prices = { [id] = { math.floor(unit / 2), math.floor(unit / 2), 50 } } }
local function Replan()
    addon:DataChanged()
    addon:OpenCraftPlan(target.recipe, target.info, target.charKey, nil, nil, 1)
    bench.Advance(3)
    for _, n in ipairs(ps.current.nodes) do if n.itemID == id then return n end end
end

-- Off: the neutral price isn't used
local n = Replan()
bench.Equal("off: own AH", n and n.best.method, "Buy")

-- On: bought at the neutral AH
addon:SetSetting("neutralMaterials", true)
n = Replan()
bench.Equal("on: neutral AH", n and n.best.method, "Neutral")
local entry
for _, e in ipairs(ps.current.buyAH) do if e.itemID == id then entry = e end end
bench.Check("purchase marked neutral", entry and entry.neutral == true)
bench.Has("footer counts it", table.concat(bench.Screen(), "\n"), "(1 at the neutral AH)", true)

-- A neutral scan over 2 hours old isn't used
GoldsmithDB.neutralScan.time = time() - 3 * 3600
n = Replan()
bench.Equal("old scan: own AH", n and n.best.method, "Buy")
GoldsmithDB.neutralScan.time = time()

-- Right-click pick "Buy" (your own AH) wins over the cheaper neutral
addon:RememberMaterialPick(id, "Buy")
n = Replan()
bench.Check("your pick: own AH", n and n.best.method == "Buy" and n.options.remembered == true)
addon:RememberMaterialPick(id, nil)

-- Buy next: queued, it's offered at the neutral AH and named at your own
GoldsmithDB.queues = { [target.charKey] = { { recipeID = target.recipe.recipeID, quantity = 1, made = 0, added = time() } } }
addon:SetSetting("buyFor", "all")
addon:DataChanged()
if addon.QueueEntryChanged then addon:QueueEntryChanged() end
local npcFaction = "Horde"
UnitExists = function(u) return u == "player" or u == "npc" end
UnitFactionGroup = function(u) if u == "npc" then return npcFaction end return "Horde" end
GoldsmithDB.lastPriceUpdate, GoldsmithDB.ownScan = time(), GoldsmithDB.ownScan or { time = time(), prices = {} }
GoldsmithDB.ownScan.time = time() -- no auto scan
local name = node.name
bench.OpenAH()
bench.Advance(3)
local panel = table.concat(bench.Screen(), "\n")
bench.Has("own AH: named for the neutral AH", panel, "At the neutral AH: [^\n]*" .. name:gsub("%p", "%%%0"), false)
bench.HasNot("own AH: not on Buy next", panel, "Buy %d+ " .. name:gsub("%p", "%%%0"), false)
bench.CloseAH()
npcFaction = nil
GoldsmithDB.neutralScan.time = time()
bench.OpenAH()
bench.Check("at the neutral AH", addon:AtNeutralAH())
bench.Advance(3)
panel = table.concat(bench.Screen(), "\n")
bench.Has("neutral AH: on the list", panel, "%dx " .. name:gsub("%p", "%%%0"), false)
bench.CloseAH()
bench.Done()
