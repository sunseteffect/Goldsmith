-- Widgets follow the World of Warcraft theme (user, 2026-11-30: the queue
-- panel's Craft button didn't look like the game's; "check all widgets
-- make sure they have matching themes"):
-- - an off button keeps the game's grey art, not faded on top of it
--   (near black); faded as before in Goldsmith's own look
-- - number and copy boxes are the game's input box, as search boxes are
-- - a close X is the game's red close button
-- Every theme builds them without an error. The bench has no game frame
-- templates, so the window isn't opened in the game's looks: the widgets
-- are built on their own.
local bench = dofile(BENCH_DIR .. "bench.lua")
for _, theme in ipairs({ "clean", "game", "alliance", "horde" }) do
    local addon = bench.Login("Mysticmead", { theme = theme })
    bench.Advance(1)
    local UI = addon.UI
    local game = addon.theme.game and true or false
    bench.Equal(theme .. ": look picked", game, theme ~= "clean")

    local ok, err = pcall(function()
        local holder = CreateFrame("Frame", nil, UIParent)
        -- Off and faded, the way the queue panel does it
        local button = UI.Button(holder, "Craft 4", 200, 28, function() end)
        button:SetEnabled(false)
        button:SetAlpha(0.5)
        bench.Equal(theme .. ": off button alpha", button:GetAlpha(), game and 1 or 0.5)
        button:SetEnabled(true)
        bench.Equal(theme .. ": on again: its own alpha", button:GetAlpha(), 0.5)
        button:SetAlpha(1)
        button:SetEnabled(false)
        bench.Equal(theme .. ": off after: not faded in the game's look", button:GetAlpha(), 1)

        local changed
        local box = UI.NumberBox(holder, 70, function(n) changed = n end)
        bench.Equal(theme .. ": number box template", box._template, game and "InputBoxTemplate" or "BackdropTemplate")
        box:SetFocus()
        box:ClearFocus()

        local clicked = false
        local close = UI.IconButton(holder, 18, "X", "Close", function() clicked = true end)
        bench.Equal(theme .. ": close template", close._template, game and "UIPanelCloseButtonNoScripts" or nil)
        close:Click()
        bench.Check(theme .. ": close clicks", clicked)
    end)
    bench.Check(theme .. ": built without an error", ok, tostring(err))
end
bench.Done()
