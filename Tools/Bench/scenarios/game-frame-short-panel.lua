-- The metal frame on a short panel: its corners were taller than half of
-- it, so the sides hung out below the buy list with one line (user's
-- screen, 2026-12-28). Each corner now stops at the middle.
local bench = dofile(BENCH_DIR .. "bench.lua")
local addon = bench.Login("Mysticmead")
local UI = addon.UI
local function Piece(point, y)
    local p = { h = 100, tex = { 0, 0, 0, 1, 1, 0, 1, 1 } }
    function p:GetHeight() return self.h end
    function p:SetHeight(h) self.h = h end
    function p:GetNumPoints() return 1 end
    function p:GetPoint() return point, nil, point, 0, y end
    function p:GetAtlas() return "bench" end
    function p:SetAtlas() self.h = 100 end
    function p:GetTexCoord() return unpack(self.tex) end
    function p:SetTexCoord(l, r, t, b) self.tex = { l, t, l, b, r, t, r, b } end
    return setmetatable(p, { __index = function() return function() end end })
end
local art
local make = CreateFrame
CreateFrame = function(kind, name, parent, template)
    local f = make(kind, name, parent, template ~= "NineSlicePanelTemplate" and template or nil)
    if template == "NineSlicePanelTemplate" then
        art = f
        f.TopLeftCorner, f.TopRightCorner = Piece("TOPLEFT", 3), Piece("TOPRIGHT", 3)
        f.BottomLeftCorner, f.BottomRightCorner = Piece("BOTTOMLEFT", -3), Piece("BOTTOMRIGHT", -3)
        f.TopEdge, f.BottomEdge = Piece("TOP", 3), Piece("BOTTOM", -3)
        f.LeftEdge, f.RightEdge = Piece("LEFT", 0), Piece("RIGHT", 0)
    end
    return f
end
NineSliceUtil = { ApplyLayoutByName = function() end, GetLayout = function() return {} end }
local game = addon.theme.game
addon.theme.game = true
local panel = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
panel:SetSize(300, 50)
UI.GameFrame(panel)
addon.theme.game, CreateFrame = game, make
bench.Check("framed (what this tests)", panel.gameFrame ~= nil and art ~= nil)
bench.Equal("short: top corner to the middle", art.TopLeftCorner.h, 28)
bench.Equal("short: bottom corner to the middle", art.BottomRightCorner.h, 28)
local _, top, _, bottom = art.BottomLeftCorner:GetTexCoord()
bench.Near("bottom corner: its inner end cut", top, 0.72, 0.001)
bench.Near("its outer end kept", bottom, 1, 0.001)
panel:SetHeight(400)
local resize = panel:GetScript("OnSizeChanged")
if resize then resize(panel, 300, 400) end
bench.Equal("tall again: whole", art.TopLeftCorner.h, 100)
_, top = art.BottomLeftCorner:GetTexCoord()
bench.Near("and uncut", top, 0, 0.001)
bench.Done()
