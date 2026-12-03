-- A vendor in limited stock isn't a vendor material. Herb vendors sell 1-4
-- of each herb, restocking every 2 hours; Goldsmith saved their price like
-- any vendor's, so the queue said "Buy from vendor: 10 Mageroyal" while
-- the AH had 2,021 at 1s (user, Forever, 2026-12-02). Limited items are
-- skipped now, and the saved ones are removed once.
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
db.foreverTest = true
db.limitedVendorRepaired = nil
db.vendorPrices[785] = 80   -- Mageroyal, as saved from the herb vendor
db.vendorPrices[3371] = 4   -- Empty Vial: a real vendor material
local MAGEROYAL, VIAL, PEACEBLOOM = 785, 3371, 2447

local addon = bench.Login("Rokali Deeptide", { db = db })
bench.Equal("repair: Mageroyal's vendor price gone", GoldsmithDB.vendorPrices[MAGEROYAL], nil)
bench.Equal("repair: Empty Vial kept", GoldsmithDB.vendorPrices[VIAL], 4)
bench.Equal("repair: runs once", GoldsmithDB.limitedVendorRepaired, true)

-- The herb vendor again: 2 Mageroyal and 3 Peacebloom in stock, vials unlimited
bench.OpenVendor({
    { itemID = MAGEROYAL, name = "Mageroyal", price = 80, numAvailable = 2 },
    { itemID = PEACEBLOOM, name = "Peacebloom", price = 40, numAvailable = 3 },
    { itemID = VIAL, name = "Empty Vial", price = 5, numAvailable = -1 },
})
bench.Advance(1)
bench.Equal("limited: Mageroyal not saved", GoldsmithDB.vendorPrices[MAGEROYAL], nil)
bench.Equal("limited: Peacebloom not saved", GoldsmithDB.vendorPrices[PEACEBLOOM], nil)
bench.Equal("unlimited: Empty Vial saved", GoldsmithDB.vendorPrices[VIAL], 5)
bench.Equal("GetVendorPrice: Mageroyal none", addon:GetVendorPrice(MAGEROYAL), nil)
bench.CloseVendor()

-- Minor Mana Potion's plan buys Mageroyal on the AH, not from a vendor
local recipe = GoldsmithDB.recipes[2331]
bench.Check("Minor Mana Potion saved", recipe ~= nil)
if recipe then
    local plan = addon:BuildPlan(recipe, 10)
    local fromVendor = false
    for _, e in ipairs(plan and plan.buyVendor or {}) do
        if e.name == "Mageroyal" then fromVendor = true end
    end
    bench.Check("plan: Mageroyal not from a vendor", not fromVendor)
end
bench.Done()
