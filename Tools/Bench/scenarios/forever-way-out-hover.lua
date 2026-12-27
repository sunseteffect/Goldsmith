-- What gear is worth disenchanted, and the hover's one line: disenchant it,
-- the AH or a vendor; Ctrl for the rest (DisenchantValue.lua, from the lab)
local bench = dofile(BENCH_DIR .. "bench.lua")
local callbacks = {}
TooltipDataProcessor.AddTooltipPostCall = function(_, fn) table.insert(callbacks, fn) end
local db = bench.LoadSaved()
db.foreverTest = true
db.disenchant, db.lab = nil, nil
db.settings = db.settings or {}
db.settings.tooltips, db.settings.salvager, db.settings.disenchantEverywhere = nil, nil, nil
local addon = bench.Login("Mysticmead", { db = db })
local ITEM, SOUL, ASTRAL, SHARD = 990101, 11083, 11082, 11084
-- Green armor 26-30: 75% 1-2 Soul Dust, 20% 1-2 Greater Astral, 5% a shard
local function Item(sell) bench.AddItem(ITEM, "Bench Green", { quality = 2, level = 28, classID = 4, sellPrice = sell, stack = 1 }) end
Item(100)
local prices, rates = { [SOUL] = 433, [ASTRAL] = 1300, [SHARD] = 3200 }, {}
addon.GetRegionPrices = function(_, id) return prices[id] and { sold = prices[id] } end
addon.GetMarketPrice = function(_, id) return prices[id] end
addon.GetAHPrice = function(_, id) return prices[id] end
addon.GetSaleRate = function(_, id) return rates[id] or 0.8 end

-- The user's spreadsheet: 9.85s, and 12.63s at a Salvager. Swing by hand.
bench.Near("value", addon:DisenchantValue(ITEM).value, 985, 1)
bench.Near("swing", addon:DisenchantValue(ITEM).swing, 755.8, 1)
bench.Near("at a Salvager", addon:DisenchantValue(ITEM, true).value, 1263, 1)
bench.Near("swing at a Salvager", addon:DisenchantValue(ITEM, true).swing, 900.4, 1)
rates[SOUL] = 0.2
bench.Near("a slow seller at half", addon:DisenchantValue(ITEM).value, 985 - 0.75 * 1.5 * 433 * 0.95 / 2, 1)
rates[SOUL] = nil

-- Using a Salvager turns it on, once; your own pick stays
C_UnitAuras = C_UnitAuras or {}
C_UnitAuras.GetPlayerAuraBySpellID = function(id) return id == 1283701 and {} or nil end
bench.Fire("UNIT_AURA", "player")
bench.Equal("used one: counted", addon:Setting("salvager"), true)
addon:SetSetting("salvager", false)
bench.Fire("UNIT_AURA", "player")
bench.Equal("turned off: stays off", addon:Setting("salvager"), false)

local lines = {}
GameTooltip.AddDoubleLine = function(_, l, r) table.insert(lines, tostring(l) .. " " .. tostring(r)) end
GameTooltip.AddLine = function(_, text) table.insert(lines, tostring(text)) end
local function Hover(ctrl, bound)
    lines = {}
    bench.world.modifiers.ctrl = ctrl or nil
    for _, fn in ipairs(callbacks) do fn(GameTooltip, { id = ITEM, lines = bound and { { leftText = ITEM_SOULBOUND } } or {} }) end
    bench.world.modifiers.ctrl = nil
    return table.concat(lines, "\n")
end
local me = GoldsmithDB.characters[addon:CharKey()]
for _, c in pairs(GoldsmithDB.characters) do if c.professions then c.professions.Enchanting = nil end end
bench.HasNot("no enchanter: nothing about disenchanting", Hover(true), "isenchant")
bench.Has("no enchanter: still the vendor", Hover(), "Sell to a vendor")
me.professions = me.professions or {}
me.professions.Enchanting = { skill = 1 }
local plain = Hover()
bench.Log(plain)
bench.Has("disenchant it", plain, "\n  Disenchant it ~")
bench.HasNot("the rest waits for Ctrl", plain, "vendor ")
bench.Has("the Ctrl hint", plain, "Hold Ctrl")
local ctrl = Hover(true)
bench.Has("Ctrl: the vendor", ctrl, "    vendor ")
bench.Has("Ctrl: the swing", ctrl, "swings ±")
prices[ITEM], rates[ITEM] = 5000, 0.5
bench.Has("sells well for far more: the AH", Hover(), "Sell on the AH ~")
bench.Has("soulbound: disenchant", Hover(false, true), "Disenchant it ~")
rates[ITEM] = 0.05
bench.Has("rarely sells: disenchant", Hover(), "Disenchant it ~")
bench.Has("Ctrl: its AH price all the same", Hover(true), "AH ~")
prices[ITEM], rates[ITEM] = 1200, 0.8
bench.Has("the AH only a bit more: disenchant", Hover(), "Disenchant it ~")
prices[ITEM] = nil
Item(2000)
bench.Has("a vendor pays more", Hover(), "Sell to a vendor")
Item(100)

-- One green "Goldsmith" heading, its lines indented under it (user,
-- 2026-11-26; in main 2026-12-27)
local function Headings(text) return select(2, ("\n" .. text .. "\n"):gsub("\nGoldsmith\n", "")) end
bench.Equal("one heading", Headings(Hover(true)), 1)
bench.HasNot("no Goldsmith in front of lines", Hover(true), "Goldsmith|r")
addon:SetSetting("tooltips", "short")
bench.Has("Short: on the line, no heading", Hover(), "Goldsmith|r disenchant it ~")
bench.Equal("Short: no heading", Headings(Hover()), 0)
addon:SetSetting("tooltips", "full")

-- Someone else disenchants
RAID_CLASS_COLORS = RAID_CLASS_COLORS or {}
RAID_CLASS_COLORS.MAGE = { r = 0.25, g = 0.78, b = 0.92, colorStr = "ff3fc7eb", WrapTextInColorCode = function(_, t) return "|cff3fc7eb" .. t .. "|r" end }
me.professions.Enchanting = nil
local alt = addon:RealmName() and ("Bench Enchanter-" .. addon:RealmName())
GoldsmithDB.characters[alt] = { name = "Bench Enchanter", realm = addon:RealmName(), class = "MAGE", professions = { Enchanting = { skill = 5 } } }
bench.Has("says on whom", Hover(), "  Disenchant it (|cff3fc7ebBench|r) ~")
bench.HasNot("soulbound: can't be mailed", Hover(true, true), "isenchant")
addon:SetSetting("disenchantEverywhere", false)
bench.HasNot("only on your enchanter: nothing here", Hover(true), "isenchant")
bench.Done()
