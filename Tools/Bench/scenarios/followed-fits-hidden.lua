-- The "1 hidden" button covered the followed amount on the Overview (user,
-- 2026-12-28, Forever). FollowedLabel's Update takes the room there is:
-- the word goes first, then the whole label.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead", { db = bench.LoadSaved() })
addon.GetFollowedSummary = function()
    return { crafted = 5, sold = 4, profit = 590500, checked = 0, heldUp = 0, expectedTotal = 0, made = 0, items = {} }
end
local label = addon:FollowedLabel(UIParent)
label:Update()
local full = label.text:GetStringWidth()
bench.Has("no room given: the word", label.text:GetText(), "followed: ", true)
label:Update(false, full)
bench.Has("fits: the word", label.text:GetText(), "followed: ", true)
label:Update(false, full - 1)
bench.HasNot("too tight: no word", label.text:GetText(), "followed", true)
bench.Check("the amount still shows", label:IsShown())
bench.Check("and fits", label:GetWidth() <= full - 1)
label:Update(false, 5)
bench.Check("no room at all: hidden", not label:IsShown())
label:Update(false, full)
bench.Check("back once there's room", label:IsShown())
bench.Done()
