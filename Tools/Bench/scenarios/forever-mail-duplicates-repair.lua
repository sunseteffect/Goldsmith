-- Purchases written twice by a retried mail take, before the fix, are
-- removed once at login (user, 2026-11-29: 6 of 67 disenchant buys, ~9.3g
-- never spent, plus Solid Stone x92 on 11-26). Two real buys alike, a few
-- seconds apart and written in order (21 Hillman's Leather Gloves at 2 s
-- apart, same price), stay. Once it has run on your data (it did at
-- 12:36 that day), the scenario checks that running it again removes
-- nothing.
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
-- Only this repair: the split-mail one (forever-mail-split-repair) counts as done
db.mailSplitRepaired = true
local alreadyRun = db.mailDuplicatesRepaired == true
db.mailDuplicatesRepaired = nil
local before = {}
for _, e in ipairs(db.entries) do before[e.id] = e end
local KNOWN = { 5275, 6160, 6161, 6162, 6163, 6164, 6165 }
-- The Blasthorn Bow left in the mail when bags were full, taken later (6166)
if before[6166] then table.insert(KNOWN, 6166) end
local TWINS = { 5268, 6109, 6110, 6111, 6112, 6120, 6121, 6137, 6138, 6139 }
for _, id in ipairs(KNOWN) do
    bench.Check((alreadyRun and "already removed: " or "in the saved data: ") .. id, (before[id] ~= nil) ~= alreadyRun)
end

local addon = bench.Login("Mordraxia Deepgrave", { db = db })
bench.Advance(1)
local after = {}
for _, e in ipairs(addon.ledger:getAll()) do after[e.id] = e end
local removed = 0
for id in pairs(before) do if not after[id] then removed = removed + 1 end end
if alreadyRun then
    -- Only what it was written for (ids up to 6166): newer purchases made
    -- from mail when names were swapped between same-price buys look alike
    -- (6290, 6291 on 2026-11-29) and it never runs again in game
    local old = 0
    for id in pairs(before) do if id <= 6166 and not after[id] then old = old + 1 end end
    bench.Equal("run again: nothing it was written for removed", old, 0)
else
    for _, id in ipairs(KNOWN) do bench.Check("duplicate removed: " .. id, after[id] == nil) end
    bench.Equal("only those removed", removed, #KNOWN)
    bench.Has("said in chat", bench.loginChat, string.format("Removed %d purchases saved twice", #KNOWN), true)
end
-- Their twins, and the rapid real buys, stay
for _, id in ipairs(TWINS) do bench.Check("kept: " .. id, after[id] ~= nil) end
bench.Check("once", GoldsmithDB.mailDuplicatesRepaired == true)
bench.Done()
