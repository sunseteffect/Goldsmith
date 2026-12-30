-- Hold Ctrl: an explanation under a "Label   value" line is indented and the
-- label turns gold (user, 2026-12-29). Older calls pass true where the
-- indent goes: never handed to the game, whose AddLine wants a number.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local n, offset = 0, nil
local function Text(value)
    return { text = value, GetText = function(self) return self.text end, IsShown = function(self) return self.text ~= nil end,
        SetTextColor = function(self, r, g, b) self.color = { r, g, b } end }
end
local tip = { GetName = function() return "BenchTip" end, NumLines = function() return n end }
local function Add(left, right)
    n = n + 1
    _G["BenchTipTextLeft" .. n], _G["BenchTipTextRight" .. n] = Text(left), Text(right)
end
function tip:AddLine(text, _, _, _, _, leftOffset) Add(text) offset = leftOffset end
function tip:AddDoubleLine(left, right) Add(left, right) end
local function Gold(i) local c = _G["BenchTipTextLeft" .. i].color return c ~= nil and c[2] == 0.82 end

tip:AddLine("Title")
tip:AddDoubleLine("Sale rate", "50%")
addon:Explain(tip, "Low: listings often sit.")
bench.Equal("no Ctrl: no explanation", n, 2)
bench.Check("no Ctrl: label as it was", not Gold(2))
bench.world.modifiers.ctrl = true
addon:Explain(tip, "Low: listings often sit.", 0.6, 0.6, 0.6, true)
bench.Equal("Ctrl: explained", n, 3)
bench.Check("the keyword is gold", Gold(2))
bench.Equal("indented under it", offset, 12)
addon:Explain(tip, "Another paragraph.", 0.6, 0.6, 0.6, true)
bench.Equal("not under a label: no indent, and not true", offset, nil)
tip:AddDoubleLine("    One of a list", "3")
addon:Explain(tip, "About the list.")
bench.Check("a list's row stays as it was", not Gold(5))
bench.Equal("and no indent", offset, nil)
addon:Explain(tip, "Asked for.", nil, nil, nil, 20)
bench.Equal("an indent asked for", offset, 20)
bench.world.modifiers.ctrl = nil
bench.Done()
