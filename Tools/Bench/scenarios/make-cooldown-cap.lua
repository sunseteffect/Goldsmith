-- A batch is no bigger than a cooldown lets you craft at once: the plan
-- said 3 Arcanite Bars on a transmute (user, Forever, 2026-12-18).
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")

-- A recipe that makes one item a craft, with no cooldown saved
local recipe
for _, r in pairs(GoldsmithDB.recipes) do
    if not recipe and r.recipeID and r.outputName and (r.outputQty or 1) == 1
        and (r.outputMin or 1) == 1 and (r.outputMax or 1) == 1
        and not addon:GetRecipeCooldown(r.recipeID) then
        recipe = r
    end
end
if not recipe then
    bench.Log("no one-item recipe without a cooldown: nothing to test")
    return bench.Done()
end
local itemID = recipe.outputItemID

-- Sales say 5 a batch
addon.SuggestedQuantity = function() return 5, "sells well" end
bench.Equal("no cooldown: the sales' batch", (addon:SuggestedBatch(recipe, itemID)), 5)
bench.Equal("no cooldown: no cap", addon:CooldownBatch(recipe), nil)

local c = GoldsmithDB.characters[addon.charKey]
c.cooldowns = c.cooldowns or {}

-- A plain cooldown, ready: one craft
c.cooldowns[recipe.recipeID] = {}
local make, why = addon:SuggestedBatch(recipe, itemID)
bench.Equal("cooldown ready: 1", make, 1)
bench.Check("says why", why and why:find("one craft per cooldown", 1, true), why)

-- On cooldown still: 1, for when it's back
c.cooldowns[recipe.recipeID] = { readyAt = time() + 3600 }
bench.Equal("on cooldown: still 1", (addon:SuggestedBatch(recipe, itemID)), 1)

-- Charges: as many as are ready
c.cooldowns[recipe.recipeID] = { maxCharges = 3, charges = 2 }
make, why = addon:SuggestedBatch(recipe, itemID)
bench.Equal("2 charges ready: 2", make, 2)
bench.Check("says the charges", why and why:find("2 charges ready", 1, true), why)

-- Sales want fewer than the cooldown allows: the sales' number
addon.SuggestedQuantity = function() return 1, "sells slowly" end
bench.Equal("sales want 1: 1", (addon:SuggestedBatch(recipe, itemID)), 1)

c.cooldowns[recipe.recipeID] = nil
return bench.Done()
