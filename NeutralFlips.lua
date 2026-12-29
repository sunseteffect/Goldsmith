local addon = _G.Goldsmith or {}

-- Buying at the neutral AH to sell at your own faction's (Forever; user,
-- 2026-11-24: "I wonder if we can buy cheap on one AH and sell for more at
-- the other"). About 51g made that way in the lab by 2026-12-26. Rows in the
-- AH panel's Buy under value list (Scan.lua), only while you're at the
-- neutral AH. One way only: nothing measures sales at Booty Bay, and the
-- user "almost never" sells there (2026-12-27).
--
-- Scan your faction's AH, go to the neutral one, scan it: the two scans are
-- kept apart (ownScan, neutralScan) and compared here.
--
-- Rules: your AH's scan under SCAN_DAYS old; sold at its lowest listing
-- (you have to match it), or at the usual price when that's listed over
-- SPIKE_CAP of it, after the cut; the profit at least flipReturn of the price and
-- flipEach (Settings; their own since 2026-12-29: a vendor row is small and
-- sure, a flip ties up gold and may sit unsold); QTY_MIN listed at home (a market, not one odd listing);
-- SOLD_MIN sold a day across the region.
local AH_CUT = 0.05
local SCAN_DAYS = 2
local QTY_MIN = 3
local SOLD_MIN = 2
-- One seller who bought out the cheap ones and relisted high sets the
-- price: Icecap at 65s, usually about 13s (user, 2026-11-25). Counted at the
-- usual price, not the cap, so surer flips rank above it (user, 2026-12-29)
local SPIKE_CAP = 1.25
-- How many: a fifth of what's listed at home, so your posts don't flood
-- it, and at most TRY_MAX. Gear one at a time.
local TRY_SHARE, TRY_MAX = 0.2, 20
local MATERIAL_CLASSES = { [5] = true, [7] = true } -- reagents, trade goods

local function Money(copper) return addon:FormatMoney(math.floor((copper or 0) + 0.5)) end

local function On()
    return addon.isForever and addon:Setting("neutralFlips") and addon.AtNeutralAH and addon:AtNeutralAH() or false
end

local function Home()
    local scan = GoldsmithDB.ownScan
    if scan and scan.prices and scan.time and time() - scan.time <= SCAN_DAYS * 86400 then return scan end
end

local function Material(itemID)
    return MATERIAL_CLASSES[select(6, C_Item.GetItemInfoInstant(itemID)) or -1] == true
end

-- The lower of what your own scans say (the hover's "Today vs usual") and
-- what it sells for across the region (TSM), else any. Scans only see what
-- sellers ask: shredder pages sit at 1g for days and sell for 3s, so scans
-- alone listed 47 of 102 flips that don't pay at the sale price (user's
-- data, 2026-12-29). The region alone missed a writ at 7s 90c, usually 4s.
-- Returns the price, and true when it's the region's
local function Usual(itemID)
    local own = addon:ScanUsualPrice(itemID)
    local region = addon:GetRegionPrices(itemID)
    local sold = region and (region.sold or 0) > 0 and region.sold or nil
    if sold and not (own and own > 0 and own <= sold) then return sold, true end
    if own and own > 0 then return own end
    local usual = addon:UsualPrice(itemID)
    return usual and usual > 0 and usual or nil
end

-- What it takes to show anything, when that's missing (a line in the list)
function addon:NeutralFlipsNeed()
    if On() and not Home() then return "Scan your faction's AH first to see what sells for more there." end
end

-- Rows for the list, as DisenchantFlips makes them: exit = "ah", sell =
-- what one brings at home after the cut. listings: the items this scan saw
-- (one that's bid only is left out), with their variants to buy.
function addon:NeutralFlips(listings, bidOnly)
    local home, here = On() and Home(), GoldsmithDB.neutralScan
    if not (home and here and here.prices) then return {} end
    local back, minimum = (addon:Setting("flipReturn") or 0) / 100, addon:Setting("flipEach") or 0
    local out, dear, most = {}, 0, addon:MostForOne()
    for itemID, rows in pairs(listings) do
        addon:Yield()
        local a, b = here.prices[itemID], home.prices[itemID]
        if a and b and a[1] and b[2] and (b[3] or 0) >= QTY_MIN and not (bidOnly and bidOnly[itemID]) then
            local listed = math.min(b[1] or b[2], b[2])
            -- The usual price only lowers it: not looked up for one that
            -- doesn't pay at today's price either
            local pays = a[1] * (1 + back) <= listed * (1 - AH_CUT)
            local usual, regional
            if pays then usual, regional = Usual(itemID) end
            local sell, spike = listed, nil
            if usual and listed > usual * SPIKE_CAP then sell, spike = usual, true end
            local net = sell * (1 - AH_CUT)
            local limit = math.min(net / (1 + back), net - minimum)
            local demand = a[1] <= limit and addon:GetDemand(itemID)
            if demand and demand >= SOLD_MIN and a[1] > most then
                dear = dear + 1
            elseif demand and demand >= SOLD_MIN then
                limit = math.min(limit, most)
                local count = 1
                if Material(itemID) then
                    count = math.max(1, math.min(a[3] or 1, math.floor(b[3] * TRY_SHARE), TRY_MAX))
                end
                local e = { itemID = itemID, exit = "ah", sell = net, limit = limit, count = count, low = a[1],
                    cost = math.floor(a[1] * count + 0.5), gain = math.floor((net - a[1]) * count + 0.5),
                    listed = listed, listedCount = b[3], usual = usual, regional = regional, spike = spike, demand = demand,
                    here = a[3], homeTime = home.time, material = Material(itemID) }
                for _, r in ipairs(rows) do
                    if r[3] and r[1] <= limit then
                        e.variants = e.variants or {}
                        table.insert(e.variants, { r[3], r[1] })
                    end
                end
                table.insert(out, e)
            end
        end
    end
    return out, dear
end

-- Yours sold at your own AH: how many, what one brings (the middle one),
-- and how many you posted there. Not the other side's: Mahdaxi's 4 Bauxite
-- on Horde showed for an Alliance flip (user's screen, 2026-12-29)
local function SoldAtHome(itemID)
    local name = C_Item.GetItemNameByID(itemID)
    local units, each, posted = 0, {}, 0
    for _, e in ipairs(addon.ledger:getAll()) do
        if e.item ~= name or not addon:EntrySameSide(e) then
            -- another item, or the other faction's AH
        elseif e.type == "REVENUE" and not (e.vendor or e.trade or e.neutral) and (e.quantity or 0) > 0 then
            units = units + e.quantity
            table.insert(each, (e.totalCopper or 0) / e.quantity)
        elseif e.kind == "DEPOSIT" and not e.neutral then
            posted = posted + (e.quantity or 1)
        end
    end
    table.sort(each)
    return units, each[math.ceil(#each / 2)], posted
end

local function Age(when)
    return date("%Y%m%d", when) == date("%Y%m%d") and date("%H:%M", when) or date("%b %d %H:%M", when)
end

function addon:AddNeutralFlipLines(tooltip, e)
    tooltip:AddLine("Sells for more at your faction's AH", 1, 0.82, 0)
    tooltip:AddDoubleLine("Buy here", string.format("%s each%s", Money(e.low), e.here and string.format(" (%d listed)", e.here) or ""),
        0.8, 0.8, 0.8, 1, 1, 1)
    tooltip:AddDoubleLine("Listed at home", string.format("%s (%d listed, %s)", Money(e.listed), e.listedCount, Age(e.homeTime)),
        0.8, 0.8, 0.8, 1, 1, 1)
    if e.spike then
        tooltip:AddLine(string.format(e.regional and "Sells for about %s in the region (TSM), so counted at that."
            or "Usually about %s, so counted at that: today's may be one seller's price.",
            Money(e.usual)), 1, 0.6, 0.2, true)
    end
    tooltip:AddDoubleLine("After the AH cut", Money(e.sell), 0.8, 0.8, 0.8, 1, 1, 1)
    tooltip:AddDoubleLine("Sold per day", addon:FormatDemand(e.demand), 0.8, 0.8, 0.8, 1, 1, 1)
    -- Of how many posted: whether it sells for you (user, 2026-12-29, from
    -- the lab). Posts from before Goldsmith are missing: then only the sold
    local units, each, posted = SoldAtHome(e.itemID)
    if units > 0 or posted > 0 then
        tooltip:AddDoubleLine("You've sold", (posted >= units and string.format("%d of %d posted", units, posted) or tostring(units))
            .. (each and string.format(", about %s each", Money(each)) or ""), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    tooltip:AddDoubleLine(string.format("Buy %d", e.count), Money(e.cost), 0.8, 0.8, 0.8, 1, 1, 1)
    if e.count > 1 then
        tooltip:AddDoubleLine("Profit each", Money(e.sell - e.low), 0.8, 0.8, 0.8, 0.2, 1, 0.2)
    end
    tooltip:AddDoubleLine("You make about", string.format("%s (%d%%)", Money(e.gain), e.cost > 0 and math.floor(e.gain / e.cost * 100 + 0.5) or 0),
        0.8, 0.8, 0.8, 0.2, 1, 0.2)
    tooltip:AddDoubleLine("Pay at most", Money(e.limit) .. " each", 0.8, 0.8, 0.8, 1, 1, 1)
    addon:Explain(tooltip, e.material and "Up to a fifth of what's listed at home, so your posts don't flood it."
        or "Gear one at a time: see if it sells before you buy more.")
end

-- Once, for whoever ran the lab build: purchases didn't say which AH they
-- were from. A character that posts mostly at the neutral AH is parked
-- there, so theirs count as bought there (user, 2026-12-27, on the 51g that
-- gives: "it looks right. i remember those"). From now on each says.
local PARKED_POSTS = 10
function addon:MarkOldNeutralBuys()
    if not (addon.isForever and GoldsmithDB and GoldsmithDB.lab and addon.ledger) or GoldsmithDB.neutralBuysMarked then return end
    GoldsmithDB.neutralBuysMarked = true
    local posts, there = {}, {}
    local all = addon.ledger:getAll()
    for _, e in ipairs(all) do
        if e.kind == "DEPOSIT" and e.character then
            posts[e.character] = (posts[e.character] or 0) + 1
            if e.neutral then there[e.character] = (there[e.character] or 0) + 1 end
        end
    end
    for _, e in ipairs(all) do
        local c = e.character
        if e.type == "COST" and e.kind == "PURCHASE" and not e.trade and e.neutral == nil
            and (there[c] or 0) >= PARKED_POSTS and there[c] * 2 > posts[c] then e.neutral = true end
    end
end
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function() addon:MarkOldNeutralBuys() end)

_G.Goldsmith = addon
