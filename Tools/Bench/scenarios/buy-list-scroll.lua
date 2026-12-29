-- The AH panel's buy list scrolls with the mouse wheel and says how much of
-- it you see (user, 2026-12-29: "is this the full list?")
local bench = dofile(BENCH_DIR .. "bench.lua")
local wheel
local Create = CreateFrame
CreateFrame = function(...)
    local f = Create(...)
    local Set = f.SetScript
    f.SetScript = function(self, what, fn)
        if what == "OnMouseWheel" and fn then
            local src = debug.getinfo(fn, "S").source
            if src:find("Scan.lua", 1, true) then wheel = function(delta) fn(self, delta) end end
        end
        return Set(self, what, fn)
    end
    return f
end
local addon = bench.Login("Mysticmead")
addon:SetSetting("flipMin", 0)
GetMoney = function() return 100000000 end
local many = {}
for i = 1, 20 do
    bench.AddItem(990200 + i, string.format("Bench Blade %02d", i), { sellPrice = 100000 - i * 1000 })
    many[i] = { itemKey = { itemID = 990200 + i }, minPrice = 100 }
end
C_AuctionHouse.GetBrowseResults = function() return many end
bench.OpenAH()
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.Equal("all 20 kept", #addon:GetFlips(), 20)
bench.Has("says which you see", bench.Screen(), "1-8 of 20", true)
bench.Has("how many: its own text", bench.Screen(), "x1", true)
bench.HasNot("not cut off with the name", bench.Screen(), "Bench Blade 01 x1", true)
bench.HasNot("the ninth: not yet", bench.Screen(), "Bench Blade 09", true)
bench.Check("takes the wheel", wheel ~= nil)
wheel(-1)
bench.Has("down three", bench.Screen(), "4-11 of 20", true)
bench.Has("the ninth now", bench.Screen(), "Bench Blade 09", true)
bench.HasNot("the first gone", bench.Screen(), "Bench Blade 01", true)
addon:RefreshFlips()
bench.Has("drawn again: stays there", bench.Screen(), "4-11 of 20", true)
for _ = 1, 10 do wheel(-1) end
bench.Has("stops at the end", bench.Screen(), "13-20 of 20", true)
for _ = 1, 10 do wheel(1) end
bench.Has("and at the top", bench.Screen(), "1-8 of 20", true)
wheel(-1)
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.Has("a new scan starts at the top", bench.Screen(), "1-8 of 20", true)
while #many > 5 do table.remove(many) end
addon:FindVendorFlips("pages")
bench.Advance(3)
bench.HasNot("all fit: no count", bench.Screen(), " of 5", true)
bench.Equal("no errors", #bench.TakeErrors(), 0)
bench.Done()
