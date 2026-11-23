-- Gear you haven't sold yet: a first batch of 1, not 3. Each piece is its
-- own listing at its own price (user, 2026-11-21, Big Black Mace just
-- learned: "for gear i am definitely only making one at a time until i
-- have a feel for how it sells"). Everything else still starts at 3.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local MACE, POTION = 990201, 990202
bench.AddItem(MACE, "Bench Black Mace", { classID = Enum.ItemClass.Weapon })
bench.AddItem(POTION, "Bench Potion", { classID = 0 })
bench.Check("the mace is gear", addon:IsGear(MACE))
bench.Check("the potion isn't", not addon:IsGear(POTION))

local make, why = addon:SuggestedBatch({ outputName = "Bench Black Mace" }, MACE)
bench.Equal("gear: make 1", make, 1)
bench.Has("says why", { why }, "a first batch of 1", true)
make = addon:SuggestedBatch({ outputName = "Bench Potion" }, POTION)
bench.Equal("not gear: make 3", make, 3)
bench.Done()
