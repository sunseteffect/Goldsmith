-- Bags you wear aren't stock: two Linen Reagent Bags in bag slots said
-- "You have 2" on the Crafts list (user, Forever, 2026-11-13). Worn gear
-- and profession tools were already left out (slots 1-30); bag slots come
-- after them. Bags in the bank's bag slots (Forever) too, kept as last seen
-- while the bank's closed. Those sit in a container of their own there
-- (Characterbanktab), not in equipment slots: 2 Red Mageweave Bags in use
-- read as stock (user, 2026-12-18).
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local BAG = 990020
bench.AddItem(BAG, "Bench Reagent Bag", { stack = 1 })
-- A recipe makes it, so its stock is counted
GoldsmithDB.recipes[990021] = { recipeID = 990021, profession = "Tailoring", outputItemID = BAG,
    outputName = "Bench Reagent Bag", reagents = {} }

-- 3 held: one worn in bag slot 2, one in a bank bag slot, one spare
-- Slot 1 of the container is the bank itself, so the first bag is in slot 2
local HOLDER = -2
Enum.BagIndex.Characterbanktab = HOLDER
local slots, bankSlots = { [100 + 2] = BAG }, { [2] = BAG }
local realUses, realInfo = C_Bank.ShouldUsePlayerBagsInBank, C_Container.GetContainerItemInfo
C_Bank.ShouldUsePlayerBagsInBank = function() return true end
C_Container.GetContainerItemInfo = function(bag, slot)
    if bag ~= HOLDER then return realInfo(bag, slot) end
    local id = bench.world.bankOpen and bankSlots[slot]
    return id and { itemID = id, stackCount = 1, isBound = false } or nil
end
-- Something else in the bank, so its slots can be read while it's open
bench.world.bank[2589] = (bench.world.bank[2589] or 0) + 1
local realToInv, realInv = C_Container.ContainerIDToInventoryID, GetInventoryItemID
C_Container.ContainerIDToInventoryID = function(bag) return 100 + bag end
GetInventoryItemID = function(_, slot) return slots[slot] end
bench.SetBags({ [BAG] = 3 })

local function Counted()
    bench.Fire("BAG_UPDATE_DELAYED")
    addon:CountStockIfStale()
    bench.Advance(3)
    return addon.char.stock[BAG]
end
bench.world.bankOpen = true
bench.Equal("worn and bank-slot bags left out", Counted(), 1)
bench.world.bankOpen = false

-- The bank closed: its bag slots can't be read, the one seen stays out
bench.SetBags({ [BAG] = 3 })
bench.Equal("bank closed: still left out", Counted(), 1)

-- Taken off: counted again
slots[100 + 2] = nil
bench.SetBags({ [BAG] = 3 })
bench.Equal("not worn: counted", Counted(), 2)

-- Taken out of the bank slot (the bank open): counted too
bankSlots[2] = nil
bench.world.bankOpen = true
bench.SetBags({ [BAG] = 3 })
bench.Equal("out of the bank slot: counted", Counted(), 3)
bench.world.bankOpen = false

C_Container.ContainerIDToInventoryID, GetInventoryItemID = realToInv, realInv
C_Bank.ShouldUsePlayerBagsInBank, C_Container.GetContainerItemInfo = realUses, realInfo
Enum.BagIndex.Characterbanktab = nil
bench.Done()
