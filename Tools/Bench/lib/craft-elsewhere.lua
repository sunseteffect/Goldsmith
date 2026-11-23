-- Shared by the craft-on-another-character scenarios: a mage (Tailoring)
-- queues a belt that needs a buckle only the warrior (Blacksmithing, with
-- Mining's bars) makes, and making it beats buying it by far.
-- Returns db and the IDs.
return function(bench)
    local ids = { CLOTH = 990071, ORE = 990072, BAR = 990073, BUCKLE = 990074, BELT = 990075,
                  SMELT = 990171, FORGE = 990172, SEW = 990173,
                  MAGE = "Mysticmead-Sargeras", WARRIOR = "Maddoxynn-Sargeras" }
    local db = bench.LoadSaved()
    db.foreverTest = true
    db.queues, db.inMail, db.boughtFor = {}, {}, {}
    db.searchPrices, db.orderBooks = {}, {}
    local function Recipe(id, name, out, profession, reagents)
        db.recipes[id] = { recipeID = id, name = name, outputName = name, outputItemID = out,
            outputQty = 1, outputMin = 1, outputMax = 1, profession = profession, skillLine = profession,
            reagents = reagents }
    end
    Recipe(ids.SMELT, "Bench Iron Bar", ids.BAR, "Mining",
        { { itemIDs = { ids.ORE }, names = { "Bench Iron Ore" }, quantity = 1 } })
    Recipe(ids.FORGE, "Bench Iron Buckle", ids.BUCKLE, "Blacksmithing",
        { { itemIDs = { ids.BAR }, names = { "Bench Iron Bar" }, quantity = 1 } })
    Recipe(ids.SEW, "Bench Spider Belt", ids.BELT, "Tailoring", {
        { itemIDs = { ids.CLOTH }, names = { "Bench Silk" }, quantity = 4 },
        { itemIDs = { ids.BUCKLE }, names = { "Bench Iron Buckle" }, quantity = 1 } })
    db.ownScan.prices[ids.CLOTH] = { 50 }
    db.ownScan.prices[ids.ORE] = { 20 }
    db.ownScan.prices[ids.BAR] = { 500 }
    db.ownScan.prices[ids.BUCKLE] = { bench.Gold(2) }
    db.ownScan.prices[ids.BELT] = { bench.Gold(9) }
    for _, c in pairs(db.characters) do
        for _, id in ipairs({ ids.SMELT, ids.FORGE, ids.SEW }) do c.knownRecipes[id] = nil end
        for _, id in ipairs({ ids.CLOTH, ids.ORE, ids.BAR, ids.BUCKLE, ids.BELT }) do
            if c.stock then c.stock[id] = nil end
            if c.stockBank then c.stockBank[id] = nil end
        end
    end
    db.characters[ids.MAGE].knownRecipes[ids.SEW] = true
    db.characters[ids.WARRIOR].knownRecipes[ids.SMELT] = true
    db.characters[ids.WARRIOR].knownRecipes[ids.FORGE] = true
    db.characters[ids.MAGE].stock[ids.CLOTH] = 4
    db.queues[ids.MAGE] = { { recipeID = ids.SEW, quantity = 1, made = 0, added = os.time() } }
    for id, name in pairs({ [ids.CLOTH] = "Bench Silk", [ids.ORE] = "Bench Iron Ore", [ids.BAR] = "Bench Iron Bar",
                            [ids.BUCKLE] = "Bench Iron Buckle", [ids.BELT] = "Bench Spider Belt" }) do
        bench.AddItem(id, name, { stack = 20 })
    end
    return db, ids
end
