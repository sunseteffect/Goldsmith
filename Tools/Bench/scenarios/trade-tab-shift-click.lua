-- Trade company tab: shift-click a writ searches the AH for it, again for
-- its item (user, 2026-11-27, from the lab)
local h = assert(io.open(BENCH_DIR .. "../../TradeTab.lua", "rb"))
local source = h:read("*a"):gsub("\r", "")
h:close()
local bench = dofile(BENCH_DIR .. "bench.lua")
local a = source:find("local lastShift =", 1, true)
local b = select(2, source:find("time(), pick[3]\n    return true\nend\n", a, true))
local asked, ok = {}, true
local env = setmetatable({ addon = { ShiftClickItem = function(_, id) if ok then table.insert(asked, id) end return ok end } }, { __index = _G })
local chunk = assert(loadstring(source:sub(a, b) .. "\nreturn ShiftClickRow"))
setfenv(chunk, env)
local Click = chunk()
local writ = { name = "Bench", writID = 1, itemID = 2, have = 0 }
Click(writ) Click(writ) Click(writ)
bench.Equal("writ, item, writ", table.concat(asked, " "), "1 2 1")
asked = {}
Click({ name = "Held", writID = 3, itemID = 4, have = 1 })
Click({ kind = "crate", name = "Crate", crateID = 5 })
bench.Equal("writ in your bags: the item first; a crate", table.concat(asked, " "), "4 5")
ok = false
bench.Equal("no AH open: opens the page as before", Click(writ), false)
bench.Done()
