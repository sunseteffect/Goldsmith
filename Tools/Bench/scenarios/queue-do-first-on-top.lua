-- The queue panel's Do first is over the crafts, under the button (user,
-- 2026-12-27: "it seems weird that do first is at the bottom")
local h = assert(io.open(BENCH_DIR .. "../../Queue.lua", "rb"))
local source = h:read("*a"):gsub("\r", "")
h:close()
local bench = dofile(BENCH_DIR .. "bench.lua")
local a = source:find("local function LayoutPanel", 1, true)
local body = source:sub(a, source:find("\nend\n", a, true))
local button = source:find('panel.button:SetPoint("TOPLEFT", 10, -BUTTON_TOP)', 1, true)
local buff, stops, lines = body:find("panel.buff:SetPoint", 1, true), body:find("ipairs(panel.stopLines)", 1, true),
    body:find("ipairs(panel.lines)", 1, true)
bench.Check("the button keeps its place", button ~= nil)
bench.Check("Next line, Do first, then the crafts", buff and stops and lines and buff < stops and stops < lines)
bench.Done()
