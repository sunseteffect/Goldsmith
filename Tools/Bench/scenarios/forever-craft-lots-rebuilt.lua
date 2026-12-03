-- Crafts that fell out of craftLots (the last 30 kept, one per craft) are
-- put back once from the craft log. On the 11:55 save of 2026-12-01: 210
-- Mithril Bars smelted from ore at 10s 33c showed "Yours cost you 11s 02c"
-- (30 from crafts, 180 from older bar purchases at 11s 13c).
local bench = dofile(BENCH_DIR .. "bench.lua")
if not os.getenv("GOLDSMITH_SAVED") then
    bench.savedPath = "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/SUNSETEFFECT/SavedVariables/Goldsmith.lua"
end
local db = bench.LoadSaved()
db.foreverTest = true
local alreadyRun = db.craftLotsBatched == true
db.craftLotsBatched = nil
local BAR = 3860
local before = 0
for _, l in ipairs(db.craftLots[BAR] or {}) do before = before + (l.qty or 0) end
local addon = bench.Login("Mahdaxi Deeproot", { db = db })
local lots = GoldsmithDB.craftLots[BAR] or {}
local after, rebuilt = 0, 0
for _, l in ipairs(lots) do
    after = after + (l.qty or 0)
    if l.rebuilt then rebuilt = rebuilt + 1 end
end
if not alreadyRun then
    bench.Equal("before: 30 bars in lots", before, 30)
    bench.Check("rebuilt lots added", rebuilt > 0)
end
bench.Check("at most 30 lots", #lots <= 30)
bench.Check("today's 280 smelted are covered", after >= 280)
for i = 2, #lots do
    if (lots[i].time or 0) < (lots[i - 1].time or 0) then bench.Check("oldest first", false) break end
end
-- Only while bars are on hand: with none left (used on rapiers, 12-01
-- afternoon) it's a blend of the last costs instead
if (addon.HeldAnywhere and addon:HeldAnywhere(BAR) or 0) > 0 then
    local own, how = addon:GetOwnCost("Mithril Bar", nil, BAR)
    bench.Near("yours cost you: the ore's 10s 33c", own, 1033, 1)
    bench.Equal("all from your smelting", how, "crafted")
end
bench.Check("once", GoldsmithDB.craftLotsBatched == true)
bench.Done()
