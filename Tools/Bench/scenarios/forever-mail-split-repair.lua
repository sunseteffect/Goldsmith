-- Stacks written again by a later mail of the same buy, before the fix,
-- are removed once at login (user, 2026-12-01: History showed one 280
-- Mithril Ore buy four times). On the 11:09 save that day: Mithril Ore
-- x32 (no name) and x64, Long Elegant Feather x40, Mithril Bar x30, Iron
-- Ore x126 (twice) and x114, Steel Bar x32 (no name), Solid Stone x40 (no
-- name, 11-17). Real buys alike
-- stay: Ruined Leather Scraps x30 a few minutes apart, Heavy Grinding
-- Stone x8, Murloc Eye x100. Once it has run, running it again removes
-- nothing.
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
local alreadyRun = db.mailSplitRepaired == true
db.mailSplitRepaired = nil
local before = {}
for _, e in ipairs(db.entries) do before[e.id] = e end
local KNOWN = { 3198, 5497, 6633, 6634, 6737, 7197, 7227, 7236, 7251 }
local TWINS = { 3195, 5494, 6627, 6734, 7190, 7222, 7232, 7248, 6984, 6986, 6987, 5484, 5489, 5102, 5119 }
for _, id in ipairs(KNOWN) do
    bench.Check((alreadyRun and "already removed: " or "in the saved data: ") .. id, (before[id] ~= nil) ~= alreadyRun)
end

local addon = bench.Login("Mahdaxi Deeproot", { db = db })
bench.Advance(1)
local after = {}
for _, e in ipairs(addon.ledger:getAll()) do after[e.id] = e end
local removed = 0
for id in pairs(before) do if not after[id] then removed = removed + 1 end end
if alreadyRun then
    local old = 0
    for id in pairs(before) do if id <= 7258 and not after[id] then old = old + 1 end end
    bench.Equal("run again: nothing it was written for removed", old, 0)
else
    for _, id in ipairs(KNOWN) do bench.Check("copy removed: " .. id, after[id] == nil) end
    bench.Equal("only those removed", removed, #KNOWN)
    bench.Has("said in chat", bench.loginChat, string.format("Removed %d purchases saved twice from their AH mails", #KNOWN), true)
end
for _, id in ipairs(TWINS) do bench.Check("kept: " .. id, after[id] ~= nil) end
bench.Check("once", GoldsmithDB.mailSplitRepaired == true)
bench.Done()
