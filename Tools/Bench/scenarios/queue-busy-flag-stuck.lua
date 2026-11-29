-- The game's "repeating" flag stayed set after a batch stopped (Forever,
-- 2026-11-29): the queue button said "Crafting..." with the game's Create
-- ready, until /reload. The flag now counts only within 2 s of a cast.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")

local repeating, casting = false, false
C_TradeSkillUI.IsRecipeRepeating = function() return repeating end
UnitCastingInfo = function() if casting then return "Heavy Grinding Stone" end end

bench.Check("idle: not busy", not addon.QueueBusy())
casting, repeating = true, true
bench.Fire("UNIT_SPELLCAST_START", "player")
bench.Check("casting: busy", addon.QueueBusy())
casting = false
bench.Fire("UNIT_SPELLCAST_STOP", "player")
bench.Check("between a batch's casts: busy", addon.QueueBusy())
-- The batch stopped, but the flag stays set
bench.Advance(3)
bench.Check("flag stuck, no cast for 3 s: not busy", not addon.QueueBusy())
bench.Done()
