-- What gear disenchants into (DisenchantData.lua): by item level, quality
-- and weapon or armor, with no list of items.
local bench = dofile(BENCH_DIR .. "bench.lua")
local db = bench.LoadSaved()
db.foreverTest = true
local addon = bench.Login("Mysticmead", { db = db })

local function Text(odds)
    if not odds then return "none" end
    local out = {}
    for _, o in ipairs(odds) do table.insert(out, string.format("%d %g%% %d-%d", o[1], o[2] * 100, o[3], o[4])) end
    return table.concat(out, ", ")
end
bench.Equal("green armor 45", Text(addon:DisenchantOdds(45, 2, false)), "11137 75% 2-5, 11174 20% 1-2, 11177 5% 1-1")
bench.Equal("green weapon 46: next row, swapped", Text(addon:DisenchantOdds(46, 2, true)), "11176 20% 1-2, 11175 75% 1-2, 11178 5% 1-1")
bench.Equal("green 10: no shard", #addon:DisenchantOdds(10, 2, false), 2)
bench.Equal("green 65", Text(addon:DisenchantOdds(65, 2, true)), "16204 22% 2-5, 16203 75% 2-3, 14344 3% 1-1")
bench.Equal("green over 65: unknown", Text(addon:DisenchantOdds(66, 2, true)), "none")
bench.Equal("blue 30", Text(addon:DisenchantOdds(30, 3, false)), "11084 100% 1-1")
bench.Equal("blue 60: Nexus chance", Text(addon:DisenchantOdds(60, 3, false)), "14344 99.5% 1-1, 20725 0.5% 1-1")
bench.Equal("epic 71", Text(addon:DisenchantOdds(71, 4, true)), "20725 100% 1-2")
bench.Equal("white", Text(addon:DisenchantOdds(40, 1, false)), "none")

local bad = 0
for level = 5, 92 do
    for quality = 2, 4 do
        for _, weapon in ipairs({ true, false }) do
            local odds = addon:DisenchantOdds(level, quality, weapon)
            local sum = 0
            for _, o in ipairs(odds or {}) do sum = sum + o[2] end
            if odds and math.abs(sum - 1) > 1e-9 then bad = bad + 1 end
        end
    end
end
bench.Equal("chances always add up to 100%", bad, 0)

-- By item: weapon or armor only, and an item not loaded yet says so
local items = { [1] = { 2, "INVTYPE_WEAPON", 2, 46 }, [2] = { 4, "INVTYPE_BODY", 2, 46 }, [3] = { 7, "", 2, 46 }, [4] = { 4, "INVTYPE_HEAD" },
    [5] = { 2, "INVTYPE_WEAPON", 2, 25 }, [6] = { 2, "INVTYPE_WEAPON", 2, 36 }, [7] = { 2, "INVTYPE_WEAPON", 2, 41 }, [8186] = { 2, "INVTYPE_RANGEDRIGHT", 2, 26 },
    [247883] = { 15, "", 2, 20 } }
C_Item.GetItemInfoInstant = function(id)
    local i = items[id] or { 2, "INVTYPE_RANGEDRIGHT" }
    return id, "", "", i[2], 0, i[1], 0
end
C_Item.GetItemInfo = function(id)
    local i = items[id]
    if i and i[3] then return "x", "x", i[3], i[4] end
end
bench.Equal("a weapon", Text((addon:ItemDisenchantOdds(1))), Text(addon:DisenchantOdds(46, 2, true)))
bench.Equal("a shirt", Text((addon:ItemDisenchantOdds(2))), "none")
bench.Equal("cloth", Text((addon:ItemDisenchantOdds(3))), "none")
local _, waiting = addon:ItemDisenchantOdds(4)
bench.Equal("not loaded yet", waiting, true)
local wand, wandWaiting = addon:ItemDisenchantOdds(11287)
bench.Check("Lesser Magic Wand: never", wand == nil and wandWaiting == nil)
bench.Check("Greater Mystic Wand (its Forever ID): never", addon:ItemDisenchantOdds(217287) == nil)
bench.Equal("Crude Wax Effigy: its own result", Text((addon:ItemDisenchantOdds(247883))), "247884 100% 1-1")
bench.Equal("weapon 26-30: Greater Magic, not Greater Astral", Text((addon:ItemDisenchantOdds(8186))), "11083 20% 1-2, 10939 75% 1-2, 11084 5% 1-1")
bench.Equal("armor 26-30: still Greater Astral", Text(addon:DisenchantOdds(30, 2, false)), "11083 75% 1-2, 11082 20% 1-2, 11084 5% 1-1")
bench.Equal("weapon 25: not proven", (select(4, addon:ItemDisenchantOdds(5))), true)
bench.Equal("weapon 36: proven", (select(4, addon:ItemDisenchantOdds(6))), false)
bench.Equal("weapon 41: proven", (select(4, addon:ItemDisenchantOdds(7))), false)
bench.Equal("weapon 46: proven", (select(4, addon:ItemDisenchantOdds(1))), false)
bench.Done()
