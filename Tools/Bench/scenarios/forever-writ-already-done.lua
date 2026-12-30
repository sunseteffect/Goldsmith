-- Forever, Trade company tab: right-click a writ > Already done, for a
-- character that did it before Goldsmith watched; Show done lists them and
-- puts one back (user, 2026-12-30)
local bench = dofile(BENCH_DIR .. "bench.lua")
WOW_PROJECT_ID = 18
local addon = bench.Login("Mysticmead")
addon.isForever = true
UnitLevel = function() return 60 end
GoldsmithDB.writHandIns, GoldsmithDB.writsMarked, GoldsmithDB.ui2.trade = nil, nil, nil
local flagged = {}
C_QuestLog = C_QuestLog or {}
C_QuestLog.IsQuestFlaggedCompleted = function(id) return flagged[id] == true end
local opts
local List = addon.UI.List
addon.UI.List = function(parent, o) opts = o return List(parent, o) end
addon:ToggleWindow()
addon:ShowTab("trade")
addon.UI.List = List
bench.Advance(3)
local SHEEP, BAG = "Explosive Sheep", "Runecloth Bag"
local function Find(name) for i, r in ipairs((addon:TradeTabRows())) do if r.name == name then return r, i end end end
local function Screen() addon.RefreshWindow() bench.Advance(3) return table.concat(bench.Screen(), " ") end
local function Menu(row)
    bench.world.lastMenu = nil
    opts.onClick(row, "RightButton")
    if not bench.world.lastMenu then return nil end
    local got = {}
    bench.world.lastMenu(nil, { CreateTitle = function() end, CreateButton = function(_, label, fn) got.label, got.fn = label, fn end })
    return got
end
bench.Check("listed first", Find(SHEEP) ~= nil)
bench.HasNot("nothing done: no Show done box", Screen(), "Show done", true)
local before = select(3, addon:TradeTabRows())
local menu = Menu(Find(SHEEP))
bench.Equal("right-click offers", menu.label, "Already done")
menu.fn()
bench.Check("gone from the list", Find(SHEEP) == nil)
local _, _, total, _, done = addon:TradeTabRows()
bench.Equal("counted as done", done, 1)
bench.Equal("and out of the total", total, before - 1)
local s = Screen()
bench.Has("footer", s, "1 done: not shown.", true)
bench.Has("the box is there now", s, "Show done", true)
bench.Has("bottom line says so", s, "already done", true)
-- Another character still has it
local key = addon.charKey
addon.charKey = "Other-Sargeras"
bench.Equal("only this character", addon:WritDone(SHEEP), false)
addon.charKey = key
-- One the game says is done
for id = 94200, 94400 do flagged[id] = true end
bench.Equal("the game's own: done", addon:WritDone(BAG), true)
for id = 94200, 94400 do flagged[id] = id == 94353 or nil end
for _, group in ipairs({ false, "zone", "area" }) do
    GoldsmithDB.ui2.trade.group = group or nil
    GoldsmithDB.ui2.trade.showDone = true
    local rows = addon:TradeTabRows()
    local tag = " (" .. tostring(group) .. ")"
    bench.Equal("heading third from last" .. tag, rows[#rows - 2].doneHead, true)
    bench.Equal("then by name" .. tag, rows[#rows - 1].name .. ", " .. rows[#rows].name, SHEEP .. ", " .. BAG)
end
bench.HasNot("shown: footer doesn't say hidden", Screen(), "done: not shown", true)
for _, r in ipairs((addon:TradeTabRows())) do
    local cells = setmetatable({}, { __index = function(t, k) t[k] = { SetText = function() end, SetTextColor = function() end } return t[k] end })
    if r.header or r.done then
        local _ = cells.name, cells.level
        opts.fill({ cells = cells }, r)
        opts.tooltip(GameTooltip, r)
    end
end
bench.Equal("the game's own can't be put back", Menu(Find(BAG)), nil)
menu = Menu(Find(SHEEP))
bench.Equal("one you marked can", menu.label, "Not done yet")
menu.fn()
bench.Equal("back: not done", Find(SHEEP).done, false)
GoldsmithDB.ui2.trade.mode = "crate"
bench.HasNot("crates: no box", Screen(), "Show done", true)
local crate = addon:TradeTabRows()[1]
bench.Equal("crates: no menu", Menu(crate), nil)
bench.Done()
