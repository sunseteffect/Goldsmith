-- Makes ItemsForever.lua: every item's vendor price, level and quality as
-- your own scans saw them on Forever (GoldsmithDB.seenItems). Run after a
-- scan and a /reload, before a release:
--   lua Tools/Make-ItemsForever.lua "<path to Forever's SavedVariables\Goldsmith.lua>"
-- What shipped before stays; newer replaces it.
local saved = assert(arg[1], "Which Goldsmith.lua (saved data)?")
local out = "ItemsForever.lua"
local digits = "0123456789abcdefghijklmnopqrstuvwxyz"
local function B36(n)
    local s = ""
    repeat local d = n % 36 s = digits:sub(d + 1, d + 1) .. s n = (n - d) / 36 until n == 0
    return s
end
local items = {}
local old = io.open(out)
if old then
    old:close()
    local ns = { isForever = true }
    _G.Goldsmith = ns
    dofile(out)
    for id, v in pairs(ns:ShippedItems()) do items[id] = v end
end
local env = {}
setfenv(assert(loadfile(saved)), env)()
local seen = assert(env.GoldsmithDB and env.GoldsmithDB.seenItems, "No seenItems in there")
for id, v in pairs(seen) do items[id] = v end
local ids = {}
for id in pairs(items) do ids[#ids + 1] = id end
table.sort(ids)
local parts, last = {}, 0
for _, id in ipairs(ids) do
    local v = items[id]
    parts[#parts + 1] = B36(id - last) .. "." .. B36(math.floor(v / 100000)) .. "." .. B36(v % 100000)
    last = id
end
local f = assert(io.open(out, "wb"))
f:write([[
local addon = _G.Goldsmith or {}

-- Forever items as the game gives them: vendor price, level and quality, so
-- a new player's first scan has a full buy list without asking the game for
-- ~7,500 items (Scan.lua SeenItem; user, 2026-12-28). Made by
-- Tools/Make-ItemsForever.lua; don't edit. Each: the step from the last
-- item ID, the price, level * 10 + quality, in base 36.
local PACKED = addon.isForever and "]], table.concat(parts, " "), [["

-- { [itemID] = price * 100000 + level * 10 + quality }, unpacked once
local items
function addon:ShippedItems()
    if items then return items end
    items = {}
    local id = 0
    for step, price, rest in (PACKED or ""):gmatch("(%w+)%.(%w+)%.(%w+)") do
        id = id + tonumber(step, 36)
        items[id] = tonumber(price, 36) * 100000 + tonumber(rest, 36)
    end
    PACKED = nil
    return items
end
]])
f:close()
print(#ids .. " items")
