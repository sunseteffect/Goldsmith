-- Settings > Suggestions > Make materials when it saves: 10, 25, 50% or
-- never (Blvckops on CurseForge, 2026-12-29: always buy bars). Never still
-- makes what has no price, and a remembered pick wins over the setting.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
GoldsmithDB.materialPicks = nil
GoldsmithDB.settings = GoldsmithDB.settings or {}
addon:SetSetting("craftSave", nil)
addon:ToggleWindow()
addon:ShowTab("crafts")
GoldsmithDB.ui2.craftsOnlyMine, GoldsmithDB.ui2.profession, GoldsmithDB.ui2.craftsShow = nil, "All", "all"
addon.RefreshWindow()
bench.Advance(3)
local view = addon:GetTabScreen("crafts").view
local ps = view.plan
local function Walk(nodes, fn)
    for _, n in ipairs(nodes or {}) do fn(n); Walk(n.children, fn) end
end
local items = {}
for i, item in ipairs(view.list.items or {}) do
    if #items >= 40 then break end
    if item.recipe and not item.salvage then table.insert(items, item) end
end

-- What the plans pick under one setting
local function Run(value)
    addon:SetSetting("craftSave", value)
    local r = { made = 0, wrong = nil, noPriceMade = 0, sample = nil }
    for _, item in ipairs(items) do
        addon:OpenCraftPlan(item.recipe, item.info, item.charKey, nil, nil, 1)
        bench.Advance(3)
        Walk(ps.current and ps.current.nodes, function(n)
            local o = n.options
            local c = o and o.cheapest
            if not c then return end
            local make = c == o.craft or c == o.mill
            local buy
            for _, key in ipairs({ "vendor", "buy", "neutral" }) do
                if o[key] and (not buy or o[key].unit < buy) then buy = o[key].unit end
            end
            if make and not buy then r.noPriceMade = r.noPriceMade + 1 end
            if make and buy then
                r.made = r.made + 1
                r.sample = r.sample or { n = n, item = item }
                local held = o.craftHeld or o.millHeld
                if value == "never" or (type(value) == "number" and not held and c.unit * (1 + value / 100) > buy + 0.01) then
                    r.wrong = r.wrong or string.format("%s: make %.0f, buy %.0f", tostring(n.name), c.unit, buy)
                end
            end
        end)
    end
    return r
end

local ten, half, never = Run(10), Run(50), Run("never")
bench.Check("10%: some materials are made (what this tests)", ten.made > 0, tostring(ten.made))
bench.Check("10%: only when it saves that", not ten.wrong, ten.wrong)
bench.Check("50%: only when it saves that", not half.wrong, half.wrong)
bench.Check("50%: no more made than at 10%", half.made <= ten.made, half.made .. " vs " .. ten.made)
bench.Check("never: nothing with a price is made", never.made == 0 and not never.wrong, never.wrong)
print(string.format("  made with a price: %d / %d / %d, without one: %d / %d", ten.made, half.made, never.made,
    ten.noPriceMade, never.noPriceMade))

local s = ten.sample
if s then
    addon:SetSetting("craftSave", "never")
    local id, method = s.n.itemID, s.n.options.cheapest.method
    addon:RememberMaterialPick(id, method)
    addon:OpenCraftPlan(s.item.recipe, s.item.info, s.item.charKey, nil, nil, 1)
    bench.Advance(3)
    local again
    Walk(ps.current.nodes, function(n) if n.itemID == id and not again then again = n end end)
    bench.Check("a remembered pick wins over never", again and again.options.best and again.options.best.method == method)
    addon:RememberMaterialPick(id, nil)
end

bench.Equal("why, on never", addon:SavesTooLittleText(), "set to always buy")
addon:SetSetting("craftSave", 25)
bench.Equal("why, on 25%", addon:SavesTooLittleText(), "saves under 25%")
addon:SetSetting("craftSave", nil)
bench.Equal("why, by default", addon:SavesTooLittleText(), "saves under 10%")

addon:ShowSettings()
bench.Advance(1)
GoldsmithSettings:Open("suggestions")
bench.Has("on the Suggestions page", bench.Screen(), "Make materials when it saves")
bench.Done()
