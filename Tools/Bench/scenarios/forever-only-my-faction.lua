-- Forever: only the faction you're on, until "Only Alliance" in the header
-- is unticked (user, 2026-12-25: "they don't really interact so ... by
-- default only show the faction i am on"). The other side's characters
-- leave stock, crafts and to-dos, and their sales leave profit and History.
local bench = dofile(BENCH_DIR .. "bench.lua")
local MYST, MADD = "Mysticmead-Sargeras", "Maddoxynn-Sargeras"
local db = bench.LoadSaved()
db.foreverTest = true
db.ui2 = db.ui2 or {}
db.ui2.allFactions = nil
db.characters[MYST].faction = "Alliance"
db.characters[MADD].faction = "Horde"
UnitFactionGroup = function(u) if u == "player" then return "Alliance" end end
local addon = bench.Login("Mysticmead", { db = db })

bench.Check("ticked by default", addon:OnlyMyFaction())
bench.Check("another faction is known", addon:HasOtherFaction())
bench.Check("yours counted", addon:IsCharacterIncluded(MYST))
bench.Check("the other side left out", not addon:IsCharacterIncluded(MADD))
bench.Check("not marked excluded for it", not addon:IsCharacterExcluded(MADD))

-- A sale on each side
local function Sale(who, copper)
    return { type = "REVENUE", character = who:match("^[^-]+"), realm = "Sargeras", timestamp = time() - 60,
        totalCopper = copper, costBasis = 0, quantity = 1, item = "Bench Sale", profession = "Unassigned" }
end
bench.Check("your sale counts", addon:LedgerEntryShown(Sale(MYST, 100)))
bench.Check("their sale doesn't", not addon:LedgerEntryShown(Sale(MADD, 100)))
bench.Check("an old sale without a character counts", addon:LedgerEntryShown({ type = "REVENUE" }))

-- The header checkbox
addon:ToggleWindow()
bench.Advance(3)
bench.Has("in the header", table.concat(bench.Screen(), "\n"), "Only Alliance", true)
bench.Click("Only Alliance")
bench.Check("unticked: both", not addon:OnlyMyFaction())
bench.Check("unticked: the other side counted", addon:IsCharacterIncluded(MADD))
bench.Check("unticked: their sale counts", addon:LedgerEntryShown(Sale(MADD, 100)))
bench.Click("Only Alliance")
bench.Check("ticked again", addon:OnlyMyFaction())

-- One faction only: no checkbox
db.characters[MADD].faction = "Alliance"
addon.RefreshWindow()
bench.Advance(2)
bench.HasNot("one faction: no checkbox", table.concat(bench.Screen(), "\n"), "Only Alliance", true)

bench.Done()
