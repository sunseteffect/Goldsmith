-- The queue's bank line names an item the game hasn't loaded from your
-- recipes: it read "Bank: 3 item 1705" for Lesser Moonstone until you left
-- the Queue tab and came back (user, 2026-12-27)
local bench = dofile(BENCH_DIR .. "bench.lua")
local BAR, KNIFE, FORGE = 990062, 990063, 990162
local db = bench.LoadSaved()
db.foreverTest = true
db.recipes[FORGE] = { recipeID = FORGE, name = "Bench Knife", outputName = "Bench Knife", outputItemID = KNIFE,
    outputQty = 1, outputMin = 1, outputMax = 1, profession = "Blacksmithing", skillLine = "Blacksmithing",
    reagents = { { itemIDs = { BAR }, names = { "Bench Bronze Bar" }, quantity = 2 } } }
db.ownScan.prices[BAR] = { bench.Gold(1) }
db.ownScan.prices[KNIFE] = { bench.Gold(9) }
db.characters["Mysticmead-Sargeras"].knownRecipes[FORGE] = true
db.queues["Mysticmead-Sargeras"] = { { recipeID = FORGE, quantity = 1, made = 0, added = os.time() } }
bench.AddItem(BAR, "Bench Bronze Bar", { stack = 20 })
bench.AddItem(KNIFE, "Bench Knife", { stack = 1 })
local addon = bench.Login("Mysticmead", { db = db })
local real = C_Item.GetItemNameByID
C_Item.GetItemNameByID = function(id) if id ~= BAR then return real(id) end end
bench.SetBags({ [BAR] = 0 })
bench.wow.world.bank[BAR] = 10
addon:ShowTab("queue")
bench.Advance(2)
bench.Has("named though not loaded", bench.Screen(), "Bank: 2 Bench Bronze Bar", true)
bench.HasNot("no item number", bench.Screen(), "item " .. BAR, true)
bench.Done()
