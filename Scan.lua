local addon = _G.Goldsmith or {}
local UI = addon.UI

-- Goldsmith's own AH scan
--
-- Every price on the AH in one go, so Goldsmith needs no other addon for
-- prices (WoW Forever has no Goldsmith Data; user, 2026-10-18). Two ways,
-- both tested on retail with GoldsmithProbe:
--   - full: C_AuctionHouse.ReplicateItems, every listing (344,512 on
--     retail; the game took 46 s to send them). The server allows one
--     every 15 minutes. Each item gets a fair price: the lowest with real
--     quantity behind it (addon:RobustBookPrice, as live order books).
--   - page by page: an empty browse search paged to the end (24,437 items
--     in 25 s). Only each item's lowest price, so fair = lowest.
-- The full scan's data event fires again and again while item details load
-- (181,471 times in the probe), so the listings are read once, a moment
-- after the first, and in chunks a frame apart so the game never freezes.
-- When Auctionator asks for a full scan, its data is read too (no second
-- request). Gear isn't priced (one item ID covers every item level).
-- Saved in GoldsmithDB.ownScan (see Pricing.lua); the panel by the AH
-- window shows the last scan and starts one. GoldsmithDB.ui2.scanPanel
-- is the panel's spot when dragged.

local FULL_COOLDOWN = 15 * 60   -- the server's limit on full scans
local FULL_WAIT = 120           -- seconds for the full scan's data before paging instead
-- Forever: its AH is small, and full scans sat out the whole wait before
-- paging, 2 minutes where paging takes 23 s (user, 2026-11-05)
-- The wait was 15 s, but Forever's data came, just with no
-- REPLICATE_ITEM_LIST_UPDATE (208,747 listings within a minute; user,
-- 2026-11-08). It's looked for every second now, so this is only how long
-- to wait when none comes.
local FULL_WAIT_FOREVER = 60
local STEADY = 3                -- seconds the count holds still before reading it (no event)
local ARRIVE_MAX = 180          -- seconds of a growing count before reading what's there
-- Short and nothing new for this long: page by page now, not at
-- ARRIVE_MAX. Stuck at 204,761 of ~269,248 with 1:42 still to wait (user,
-- 2026-11-20: "i wouldn't go longer. 3min already feels long")
local SHORT_STUCK = 45
local SETTLE = 2                -- seconds after the first data event before reading
local PAGE_STALL = 20           -- seconds without a page before asking again
-- Asks for the next page again this many times before stopping: three
-- page scans in a row came back with about half the items (3,836 of
-- ~6,706) and were dropped (user, 2026-11-21)
local PAGE_ASK_AGAIN = 2
local PAGES_GUESS = 70          -- pages in a page scan, until one has run (69 on retail)
local PAGES_MIN = 10            -- a remembered page count under this is from a cut-short scan
local SHORT_KEEP = 0.25         -- a scan with under a quarter of the last one's items keeps the last
-- Forever sends a full scan's listings in bursts with pauses between: a
-- pause of STEADY seconds read 36,121 listings, half the AH, and the
-- cheap half was missing (Steel Bar 15s with 66 listed; 3,375 from 8.45s
-- a few minutes later; Buy next paid 15s; user, 2026-11-18). Short of
-- NEAR_FULL of what recent full scans usually saw, it waits for more (up
-- to ARRIVE_MAX). FULL_SEEN_KEEP full scans' counts are kept.
local NEAR_FULL = 0.8
local FULL_SEEN_KEEP = 5
local LOW_KEEP = 0.5            -- a page scan's price under half the last one keeps the last
-- A scan with under ITEMS_NEAR_FULL of the most items any scan here priced
-- in the last ITEMS_SEEN_DAYS keeps the last scan: Forever's AH sent a
-- page scan of 3,429 items where 6,595 came an hour before, and it
-- replaced them (user, 2026-11-20: "i'd rather use old data than
-- incomplete data"). Full and page scans count the same items (6,852 and
-- 6,810 the same day). A real AH moves by tens of items an hour; the cut
-- ones sat at 3,900-4,100 for days while full scans got 6,800+. Kept by
-- count, five short page scans in a row would have become the usual
-- (2026-11-22), so by days: after ITEMS_SEEN_DAYS of nothing but short
-- scans, they're what the AH is.
local ITEMS_NEAR_FULL = 0.75
local ITEMS_SEEN_DAYS = 3
local ITEMS_SEEN_MAX = 50
-- Reading and pricing stop for the frame once FRAME_MS is used (checked
-- every CHECK_EVERY rows or items): fixed counts of 15,000 auctions and
-- 3,000 items a frame stuttered near the end of a scan (user, 2026-10-20).
-- At 8 ms the game still fell from 100 to 30 fps while reading (it loads
-- each auction's item too), so 4.
local FRAME_MS = 4
local CHECK_EVERY = 100
local BORROW_AFTER = 10 * 60    -- read Auctionator's full scan when ours is older
local AUTO_AFTER = 60 * 60      -- scan on opening the AH when the last is older
local AUTO_DELAY = 3            -- wait first: Auctionator may be scanning already
local PANEL_WIDTH = 280

local run       -- the scan in progress: { phase, method, started, neutral, ... }
local ahOpen = false
local autoScanComing = false    -- the auto scan starts once AUTO_DELAY is up (AutoScanComing)
local visit = 0                 -- AH visits, so a timer from an earlier one does nothing
-- Forever: the neutral AH (Booty Bay, Gadgetzan, Everlook) is a market of
-- its own, beside your faction's. Its scans and searches went into your
-- prices (user, 2026-11-24). Told by the auctioneer: UnitFactionGroup
-- "Horde" at the Horde AH, nil at Booty Bay's (Auctioneer Graves, 15677;
-- user, 2026-11-25), in any language. Its scans go to
-- GoldsmithDB.neutralScan, apart from GoldsmithDB.ownScan, for comparing
-- the two later (Idea Board: Flips between auction houses).
local neutralAH = false
function addon:AtNeutralAH() return neutralAH end
-- The AH opened last was the neutral one, still open or not: Auctionator can
-- finish reading a scan after it closes
local lastNeutral = false
function addon:LastAHNeutral() return lastNeutral end

-- The realm group a scan's counts are kept under: the neutral AH's apart,
-- so its item and listing counts aren't held against your faction AH's
local function ScanGroup()
    local group = addon:RealmGroup()
    local neutral
    if run then neutral = run.neutral else neutral = neutralAH end
    -- Apart even with no realm name known: both AHs came out nil, and the
    -- neutral AH's scans were held against the faction AH's count (GitHub
    -- #9, tflo, 2026-12-22)
    if neutral then return (group or "") .. "|neutral" end
    return group
end

-- The last scan kept for the AH a scan is at
local function LastScan(neutral)
    if neutral then return GoldsmithDB.neutralScan end
    return GoldsmithDB.ownScan
end
local panel
local flipFrame   -- the flips list under the panel (below)
local UpdatePanel -- below

-- Gear only on retail: one item ID there covers every item level and
-- quality, so one price per ID is wrong. WoW Forever's gear is one fixed
-- item per ID, and stays relevant longer there (slower progression; user,
-- 2026-10-18), so it's priced. Its random-stat versions ("of the Bear")
-- share an ID: to price per version once the stress test shows how the AH
-- lists them.
local SKIP_CLASS = { [2] = true, [4] = true } -- weapons, armor
local RETAIL = (select(4, GetBuildInfo()) or 0) >= 100000

local function Priced(itemID)
    if type(itemID) ~= "number" or itemID == 82800 then return false end -- pet cages
    if not RETAIL then return true end
    local classID = select(6, C_Item.GetItemInfoInstant(itemID))
    return not SKIP_CLASS[classID]
end

-- How long each part of the last scan took, and its longest frame (ms)
local timing
local function Timed(key, started, into)
    into = into or timing
    local ms = debugprofilestop() - started
    if into then into[key] = math.max(into[key] or 0, math.floor(ms + 0.5)) end
end

-- Pages in a page scan: the middle of the last PAGES_KEEP that reached the
-- end (GoldsmithDB.scanPagesSeen), so one odd count doesn't move the
-- percent. A count under half the usual isn't kept (a scan cut short
-- some other way). The old single count (scanPages) starts the list.
local PAGES_KEEP = 5
function addon:UsualScanPages()
    local seen = GoldsmithDB.scanPagesSeen
    if not seen and (GoldsmithDB.scanPages or 0) >= PAGES_MIN then seen = { GoldsmithDB.scanPages } end
    if not seen or #seen == 0 then return nil end
    local sorted = {}
    for i, n in ipairs(seen) do sorted[i] = n end
    table.sort(sorted)
    return sorted[math.floor((#sorted + 1) / 2)]
end
function addon:RecordScanPages(pages)
    local usual = addon:UsualScanPages()
    if pages < PAGES_MIN or (usual and pages < usual * 0.5) then return end
    local seen = GoldsmithDB.scanPagesSeen or (usual and { usual }) or {}
    table.insert(seen, pages)
    while #seen > PAGES_KEEP do table.remove(seen, 1) end
    GoldsmithDB.scanPagesSeen, GoldsmithDB.scanPages = seen, nil
end

-- How many listings recent full scans here usually saw (fullScanSeen), or
-- nil: the middle count (the higher middle when there's an even number).
-- Was the most any of them saw, so one big count made every normal scan
-- "short": 290,618 once, then 206,025-211,967 for days, and each full scan
-- waited, gave up and paged (77 s lost before a 30 s page scan; user,
-- 2026-11-25: "the full scan has been not working lately. it kind of
-- wastes time"). The middle ignores one count far off either way: a big
-- one, or a cut-short one.
function addon:ExpectedFullListings()
    local counts = {}
    for _, s in ipairs(GoldsmithDB.fullScanSeen or {}) do
        if s.group == ScanGroup() and (s.auctions or 0) > 0 then table.insert(counts, s.auctions) end
    end
    if #counts == 0 then return nil end
    table.sort(counts)
    return counts[math.floor(#counts / 2) + 1]
end

-- Keeps a full scan's count: FULL_SEEN_KEEP per AH. They were kept 5 in
-- all, so a Booty Bay scan pushed out one of your faction AH's (38,388
-- among four ~275,000, 2026-11-27) and a few there in a row would leave
-- none. FULL_SEEN_GROUPS AHs at most, the least recently scanned dropped.
local FULL_SEEN_GROUPS = 4
local function RecordFullSeen(auctions)
    local seen, group = GoldsmithDB.fullScanSeen or {}, ScanGroup()
    table.insert(seen, { group = group, auctions = auctions })
    local mine = 0
    for i = #seen, 1, -1 do
        if seen[i].group == group then
            mine = mine + 1
            if mine > FULL_SEEN_KEEP then table.remove(seen, i) end
        end
    end
    -- Too many AHs: drop every count of the one scanned longest ago
    local order, groups = {}, {}
    for i = #seen, 1, -1 do
        local g = seen[i].group or ""
        if not groups[g] then groups[g] = true; table.insert(order, g) end
    end
    for k = FULL_SEEN_GROUPS + 1, #order do
        for i = #seen, 1, -1 do
            if (seen[i].group or "") == order[k] then table.remove(seen, i) end
        end
    end
    GoldsmithDB.fullScanSeen = seen
end

-- The most items a scan here priced in the last ITEMS_SEEN_DAYS
-- (GoldsmithDB.scanItemsSeen; full and page scans alike), or nil. Counts
-- from before times were kept count as recent until the next scan dates
-- them.
function addon:UsualScanItems()
    local most, since = nil, time() - ITEMS_SEEN_DAYS * 86400
    for _, s in ipairs(GoldsmithDB.scanItemsSeen or {}) do
        if s.group == ScanGroup() and (s.time or since) >= since and (s.items or 0) > (most or 0) then
            most = s.items
        end
    end
    return most
end
local function RecordScanItems(method, items)
    local seen, now = GoldsmithDB.scanItemsSeen or {}, time()
    local since = now - ITEMS_SEEN_DAYS * 86400
    for i = #seen, 1, -1 do
        seen[i].time = seen[i].time or now
        if seen[i].time < since then table.remove(seen, i) end
    end
    table.insert(seen, { group = ScanGroup(), method = method, items = items, time = now })
    while #seen > ITEMS_SEEN_MAX do table.remove(seen, 1) end
    GoldsmithDB.scanItemsSeen = seen
end

-- Forever: item names for the scan, from the AH. The game won't look up an
-- item you haven't seen (The Green Tower: no name and no item info, even
-- when asked; user, 2026-12-02), but the AH answers its own window, which
-- is why browsing made the item show in Items search. A full scan reads
-- names with its listings; a page scan has only item keys, so their names
-- are asked of the AH after it's saved, KEY_BATCH at a time, and read
-- back twice after the last batch (no event waited for: Forever doesn't
-- always send one). Names the last scan had are kept.
local KEY_BATCH, KEY_PAUSE, READ_CHUNK = 50, 0.2, 500
local function KeyName(key)
    local ok, info = pcall(C_AuctionHouse.GetItemKeyInfo, key)
    local name = ok and type(info) == "table" and info.itemName
    if type(name) == "string" and name ~= "" then return name end
end

-- A page's new rows, as they arrive: names the last scan didn't have are
-- asked for now, so most are in by the end of the scan
local function AskPageNames(rows)
    local known = GoldsmithDB.ownScan and GoldsmithDB.ownScan.names or {}
    run.names = run.names or {}
    for _, r in ipairs(rows) do
        local key = r.itemKey
        local id = key and key.itemID
        if id and (key.battlePetSpeciesID or 0) == 0 and not known[id] and not run.names[id] then
            run.names[id] = KeyName(key) or nil
        end
    end
end

local function AskKeyNames(scan, keys, previous)
    scan.names = scan.names or {}
    local old = previous and previous.names or {}
    local missing = {}
    for _, key in ipairs(keys) do
        local id = key.itemID
        if not scan.names[id] then scan.names[id] = old[id] end
        if not scan.names[id] then missing[#missing + 1] = key end
    end
    if #missing == 0 then return end
    local function ReadAll()
        local i, got = 0, 0
        local function Step()
            if GoldsmithDB.ownScan ~= scan then return end
            for _ = 1, READ_CHUNK do
                i = i + 1
                local key = missing[i]
                if not key then
                    if got > 0 and addon.ScanNamesChanged then addon:ScanNamesChanged() end
                    return
                end
                if not scan.names[key.itemID] then
                    local name = KeyName(key)
                    if name then scan.names[key.itemID], got = name, got + 1 end
                end
            end
            C_Timer.After(0, Step)
        end
        Step()
    end
    local i = 0
    local function Next()
        if GoldsmithDB.ownScan ~= scan then return end
        for _ = 1, KEY_BATCH do
            i = i + 1
            local key = missing[i]
            if not key then
                C_Timer.After(3, ReadAll)
                C_Timer.After(15, ReadAll)
                return
            end
            local name = KeyName(key)
            if name then scan.names[key.itemID] = name end
        end
        C_Timer.After(KEY_PAUSE, Next)
    end
    Next()
end

local StartPages -- below
local sendingQuery = false -- the page scan's own browse search is being sent
local function Finish(prices, auctions, method)
    local items = 0
    for _ in pairs(prices) do items = items + 1 end
    -- Fewer items than recent scans of this kind is a scan cut short:
    -- another search took over the page scan's results (29 items replaced
    -- the whole scan; user, 2026-10-30), the listings went with the AH, or
    -- the AH sent only part (above). With none recorded yet, the last scan
    -- is the bar, at a quarter as before.
    local neutral = run and run.neutral
    local last = LastScan(neutral)
    local usual = addon:UsualScanItems()
    local short
    if usual then
        short = items > 0 and items < usual * ITEMS_NEAR_FULL
    else
        short = items > 0 and last and last.items and last.group == addon:RealmGroup()
            and items < last.items * SHORT_KEEP
        usual = short and last.items or nil
    end
    if items > 0 then RecordScanItems(method, items) end
    -- No scan kept for this AH: one with items beats none, so it's used
    -- ("the last scan (none) is kept", every time; GitHub #9). A full scan
    -- still pages first, which may get the rest.
    local paging = method == "full" and run and not run.borrowed and ahOpen
    if short and not last and not paging then short = false end
    if items == 0 or short then
        -- Nothing came back: keep the last scan as it was. What happened is
        -- kept (GoldsmithDB.scanFail): one failed with nothing to say why
        -- (user, 2026-10-27), and the panel says so. A full scan that came
        -- back empty or short pages instead, once, as when it never answers.
        GoldsmithDB.scanFail = { time = time(), method = method, auctions = auctions, items = items,
            usual = short and usual or nil, short = short or nil,
            borrowed = run and run.borrowed or nil, pages = run and run.pages or nil,
            stalled = run and run.stalled or nil, neutral = neutral or nil,
            waited = run and run.started and time() - run.started or nil }
        if method == "full" and run and not run.borrowed and ahOpen then
            StartPages()
            return
        end
        if short then
            addon:Notify("info", run and run.stalled
                and "Goldsmith scan: the AH stopped sending pages at %s of the usual ~%s items, so the last scan (%s) is kept. Try again later."
                or "Goldsmith scan: the AH sent only %s of the usual ~%s items, so the last scan (%s) is kept. Try again later.",
                BreakUpLargeNumbers(items), BreakUpLargeNumbers(usual),
                last and last.time and addon:WhenText(last.time, "today ") or "none")
        else
            addon:Notify("info", "Goldsmith scan: the AH sent nothing back, so the last scan is kept. Try again in a minute.")
        end
        run = nil
        UpdatePanel()
        return
    end
    if method == "full" then RecordFullSeen(auctions) end
    local scan = {
        time = time(), method = method, auctions = auctions, items = items, group = addon:RealmGroup(),
        realm = addon:RealmName(),
        seconds = time() - run.started, borrowed = run.borrowed or nil, prices = prices,
        names = run.names,
    }
    -- The neutral AH: kept apart, and nothing else changes (no price
    -- history, Sell now or refresh: none of it reads this scan). Buy to
    -- vendor still runs: a listing under vendor price pays at any AH.
    if neutral then
        scan.neutral = true
        GoldsmithDB.neutralScan = scan
        local books, lots = method == "full" and run.books or run.results, run.lots
        run, timing = nil, nil
        addon:Notify("info", "Goldsmith scan: %s items priced at the neutral AH, kept apart from your prices.",
            BreakUpLargeNumbers(items))
        if addon.isForever then
            C_Timer.After(0, function() addon:FindVendorFlips(method, books, lots) end)
        end
        UpdatePanel()
        return
    end
    local previous = GoldsmithDB.ownScan
    local books, lots = method == "full" and run.books or run.results, run.lots
    GoldsmithDB.ownScan = scan
    if addon.isForever and run.keys then AskKeyNames(scan, run.keys, previous) end
    -- How many pages it took, for the next page scan's percent; only from
    -- a scan that's kept (a cut-short one remembered 6 and showed 99% from
    -- page 6 of 69; user, 2026-10-31) and reached the end: an AH mount's
    -- owner walked off mid-scan, the pages stalled, and the next scan sat
    -- at 99% (user, 2026-11-03)
    if method == "pages" and not run.stalled then addon:RecordScanPages(run.pages or 0) end
    run = nil
    addon:Notify("info", "Goldsmith scan: %s items priced.", BreakUpLargeNumbers(items))
    -- Buy to vendor (below): Forever only for now; retail's 350,000
    -- listings would need the chunked tally and a look at what it finds
    if addon.isForever then
        C_Timer.After(0, function() addon:FindVendorFlips(method, books, lots) end)
    end
    UpdatePanel()
    -- One part a frame, so the end of a scan doesn't freeze the game. The
    -- times go to GoldsmithDB.scanTiming (a page scan has only these).
    local t = timing or {}
    timing = nil
    t.method = method
    C_Timer.After(0, function()
        local started = debugprofilestop()
        addon:RecordScanHistory()
        Timed("history", started, t)
        addon:CheckSellNow()
        C_Timer.After(0, function()
            started = debugprofilestop()
            addon:MatchEnchantScrolls()
            Timed("scrolls", started, t)
            C_Timer.After(0, function()
                started = debugprofilestop()
                addon:DataChanged()
                if addon.Refresh then addon.Refresh() end
                Timed("refresh", started, t)
                t.time = time()
                GoldsmithDB.scanTiming = t
            end)
        end)
    end)
end

-- Full scan

-- How many items a full scan's listing is, its buyout being for all of
-- them. Forever's materials are pooled past a stack (214 Linen Cloth for
-- 18,190c), so a stack size can't cap those. An item that doesn't stack is
-- one: Forever's counts for those can be far off (a bag search said 8),
-- with the price for one (user, 2026-11-08).
local stackOf = {}
function addon:ReplicateUnits(count, itemID)
    if not addon.isForever or not itemID or (count or 0) <= 1 then return count end
    if stackOf[itemID] == nil then
        local ok, stack = pcall(C_Item.GetItemMaxStackSizeByID, itemID)
        stackOf[itemID] = ok and type(stack) == "number" and stack or false
    end
    return stackOf[itemID] == 1 and 1 or count
end

-- Each item's listings as price levels, then its fair price
local function PriceBooks(books, auctions)
    local prices, ids = {}, {}
    for itemID in pairs(books) do ids[#ids + 1] = itemID end
    local i = 0
    local function Step()
        if not run then return end
        local started = debugprofilestop()
        local stop = #ids
        for n = i + 1, #ids do
            local itemID = ids[n]
            local levels, total = {}, 0
            for price, qty in pairs(books[itemID]) do
                levels[#levels + 1] = { price = price, qty = qty }
                total = total + qty
            end
            table.sort(levels, function(a, b) return a.price < b.price end)
            local fair = addon:RobustBookPrice({ total = total, levels = levels })
            prices[itemID] = { math.floor(fair + 0.5), math.floor(levels[1].price + 0.5), total }
            if n % CHECK_EVERY == 0 and debugprofilestop() - started > FRAME_MS then
                stop = n
                break
            end
        end
        Timed("pricing", started)
        i = stop
        run.progress = 0.5 + 0.5 * (#ids > 0 and i / #ids or 1)
        UpdatePanel()
        if i < #ids then C_Timer.After(0, Step) else Finish(prices, auctions, "full") end
    end
    Step()
end

local function ReadFullScan()
    if not run or run.phase ~= "waiting" then return end
    local api = C_AuctionHouse
    local ok, num = pcall(api.GetNumReplicateItems)
    if not ok or type(num) ~= "number" or num == 0 then
        run.settling = nil
        return
    end
    run.phase = "reading"
    timing = {}
    local books, i = {}, 0
    local function Step()
        if not run then return end
        local started = debugprofilestop()
        local stop = num
        for n = i, num - 1 do
            -- name, texture, count, quality, usable, level, levelType, minBid,
            -- minIncrement, buyout, bid, highBidder, bidder, owner, ownerFull,
            -- saleStatus, itemID, hasAllInfo
            local okI, name, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID =
                pcall(api.GetReplicateItemInfo, n)
            -- Forever: the names too. The game won't look up an item you haven't
            -- seen, so Items search missed The Green Tower, in the scan and on
            -- the AH (user, 2026-12-02: name and item info both nil)
            if okI and addon.isForever and type(itemID) == "number" then
                run.names = run.names or {}
                if type(name) == "string" and name ~= "" then
                    run.names[itemID] = name
                elseif not run.names[itemID] and C_AuctionHouse.MakeItemKey then
                    -- Blank until loaded: asked of the AH after (AskKeyNames)
                    run.keys, run.keyed = run.keys or {}, run.keyed or {}
                    if not run.keyed[itemID] then
                        run.keyed[itemID] = true
                        local okK, key = pcall(C_AuctionHouse.MakeItemKey, itemID)
                        if okK and key then table.insert(run.keys, key) end
                    end
                end
            end
            if okI and type(buyout) == "number" and buyout > 0 and type(count) == "number" and count > 0
                and Priced(itemID) then
                count = addon:ReplicateUnits(count, itemID)
                local unit = buyout / count
                local book = books[itemID]
                if not book then book = {}; books[itemID] = book end
                -- Several listings at one price: how many (FitGold)
                if book[unit] and addon.isForever then
                    run.lots = run.lots or {}
                    local same = run.lots[itemID]
                    if not same then same = {}; run.lots[itemID] = same end
                    same[unit] = (same[unit] or 1) + 1
                end
                book[unit] = (book[unit] or 0) + count
            end
            if n % CHECK_EVERY == 0 and debugprofilestop() - started > FRAME_MS then
                stop = n + 1
                break
            end
        end
        Timed("reading", started)
        i = stop
        run.progress = 0.5 * i / num
        UpdatePanel()
        if i < num then C_Timer.After(0, Step) else run.books = addon.isForever and books or nil PriceBooks(books, num) end
    end
    Step()
end

-- The slowest frames in the seconds after a scan, and which addons took
-- the time (the game's own meter), to place a lag instead of guessing:
-- GoldsmithDB.frameWatch
local WATCH_SECONDS, WATCH_SLOW, WATCH_KEEP = 20, 50, 40
local watcher
function addon:WatchFrames(what)
    local p, metric = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric and Enum.AddOnProfilerMetric.LastTime
    if not addon.isForever then return end
    local log = { what = what, time = time(), slow = {}, frames = 0 }
    GoldsmithDB.frameWatch = log
    local started, last = GetTime(), debugprofilestop()
    local events = 0
    watcher = watcher or CreateFrame("Frame")
    watcher:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    watcher:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    watcher:SetScript("OnEvent", function() events = events + 1 end)
    watcher:SetScript("OnUpdate", function(self)
        local now = debugprofilestop()
        local ms = now - last
        last = now
        log.frames = log.frames + 1
        if ms >= WATCH_SLOW and #log.slow < WATCH_KEEP then
            local entry = { at = math.floor((GetTime() - started) * 10) / 10, ms = math.floor(ms), items = events }
            if p and metric then
                local ok, all = pcall(p.GetOverallMetric, metric)
                entry.addons = ok and type(all) == "number" and math.floor(all) or nil
                for i = 1, C_AddOns.GetNumAddOns() do
                    local name = C_AddOns.GetAddOnInfo(i)
                    local okA, took = pcall(p.GetAddOnMetric, name, metric)
                    if okA and type(took) == "number" and took >= 5 then entry[name] = math.floor(took) end
                end
            end
            table.insert(log.slow, entry)
        end
        events = 0
        if GetTime() - started > WATCH_SECONDS then
            self:UnregisterAllEvents()
            self:SetScript("OnUpdate", nil)
        end
    end)
end

-- Page by page

local function FinishPages()
    addon:WatchFrames("scan")
    local started = debugprofilestop()
    local ok, results = pcall(C_AuctionHouse.GetBrowseResults)
    local prices = {}
    for _, r in ipairs(ok and type(results) == "table" and results or {}) do
        local key = r.itemKey
        local itemID, price = key and key.itemID, r.minPrice
        -- One key an item, for its name (AskKeyNames)
        if addon.isForever and run and itemID and (key.battlePetSpeciesID or 0) == 0 then
            run.keys, run.keyed = run.keys or {}, run.keyed or {}
            if not run.keyed[itemID] then run.keyed[itemID] = true; table.insert(run.keys, key) end
        end
        if (key and key.battlePetSpeciesID or 0) == 0 and type(price) == "number" and price > 0 and Priced(itemID) then
            local p = prices[itemID]
            if not p then
                prices[itemID] = { price, price, r.totalQuantity or 0 }
            else
                if price < p[1] then p[1], p[2] = price, price end
                p[3] = p[3] + (r.totalQuantity or 0)
            end
        end
    end
    -- Paging sees only each item's lowest listing, so one unit at 1.40g
    -- priced all of Winged Stalk (about 10g; user, 2026-10-19). An item
    -- under half its last fair price keeps that price (the lowest stays
    -- as p[2]); the next full scan says whether it really dropped.
    -- Only once in a row: a page scan's kept price was kept again by every
    -- page scan after it, and Forever has had no full scan to end it. Red
    -- Linen Bag stayed 20s for hours while the AH sold it at 4s (user,
    -- 2026-11-08). A full scan's price, or a page scan's own lowest, can be
    -- kept; one already kept isn't.
    -- No higher than the usual price: a full scan read from part of its
    -- listings priced Bronze Mace at 28s, the page scan kept it while 11
    -- sat at 13s (usual 13s), and a mace made for "profit" sold at a loss
    -- (user, 2026-11-20). Your own saved days first; others can be retail's.
    local lastScan = LastScan(run and run.neutral)
    local last = lastScan and lastScan.prices
    for itemID, p in pairs(prices) do
        local before = last and addon:PriceHoldsHere(lastScan.group, itemID) and last[itemID]
        local keepable = before and before[1] and (lastScan.method == "full" or before[1] == before[2])
        if keepable and p[1] < before[1] * LOW_KEEP then
            local usual = addon:OwnUsualPrice(itemID) or addon:UsualPrice(itemID)
            p[1] = usual and usual > 0 and math.max(p[1], math.min(before[1], usual)) or before[1]
        end
    end
    timing = {}
    Timed("pricing", started)
    -- For the buy list: reading them again took another 0.1 seconds
    if addon.isForever and run and ok and type(results) == "table" then run.results = results end
    Finish(prices, #(ok and type(results) == "table" and results or {}), "pages")
end

local function NextPage()
    if not run or run.phase ~= "pages" then return end
    local api = C_AuctionHouse
    local okF, full = pcall(api.HasFullBrowseResults)
    if okF and full then
        FinishPages()
        return
    end
    local okT, ready = pcall(api.IsThrottledMessageSystemReady)
    if not okT or ready then
        pcall(api.RequestMoreBrowseResults)
    else
        run.waitingThrottle = true
    end
end

StartPages = function()
    run = run or { started = time(), neutral = neutralAH }
    run.phase, run.method, run.pages, run.lastPage = "pages", "pages", 0, GetTime()
    run.progress = nil
    local query = {
        searchString = "", minLevel = 0, maxLevel = 0, filters = {}, itemClassFilters = {},
        sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } },
    }
    sendingQuery = true
    local ok, err = pcall(C_AuctionHouse.SendBrowseQuery, query)
    sendingQuery = false
    if not ok then
        addon:Notify("info", "Goldsmith scan couldn't start: %s", tostring(err))
        run = nil
    end
    UpdatePanel()
end

-- Starting

function addon:IsScanning()
    return run ~= nil
end

-- The AH just opened and the auto scan starts in a moment (AUTO_DELAY):
-- Buy next waits too, or its price request went out just before the scan
-- and got no answer (user, 2026-12-26: "clicked too early ... sometimes it
-- doesn't work the first time")
function addon:AutoScanComing()
    return autoScanComing
end

-- auto: opening the AH started it (no message when it can't)
function addon:ScanAH(auto)
    if run then
        if not auto then addon:Notify("info", "A Goldsmith scan is already running.") end
        return
    end
    if not addon:Setting("ahScan") then
        if not auto then addon:Notify("info", "Goldsmith's AH scan is off (Settings > Prices and scan).") end
        return
    end
    if not ahOpen then
        if not auto then addon:Notify("info", "Open the auction house first.") end
        return
    end
    local api = C_AuctionHouse
    local lastFull = GoldsmithDB.lastFullRequest or 0
    if api.ReplicateItems and time() - lastFull >= FULL_COOLDOWN then
        GoldsmithDB.lastFullRequest = time()
        local okN, before = pcall(api.GetNumReplicateItems)
        run = { phase = "waiting", method = "full", started = time(), countBefore = okN and before or 0,
            neutral = neutralAH }
        local ok = pcall(api.ReplicateItems)
        if not ok then StartPages() end
    else
        StartPages()
    end
    UpdatePanel()
end

-- Auctionator (or anything) asked for a full scan: read it too
local function Borrow()
    if run or not ahOpen or not addon:Setting("ahScan") then return end
    local scan = LastScan(neutralAH)
    local last = scan and scan.time
    if last and time() - last < BORROW_AFTER then return end
    run = { phase = "waiting", method = "full", started = time(), borrowed = true, neutral = neutralAH }
    UpdatePanel()
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, added)
    if event == "AUCTION_HOUSE_SHOW" then
        ahOpen = true
        neutralAH = addon.isForever and UnitExists("npc") and UnitFactionGroup("npc") == nil or false
        lastNeutral = neutralAH
        autoScanComing = false
        local scan = LastScan(neutralAH)
        local last = scan and scan.time
        if addon:Setting("ahScan") and addon:Setting("autoScan") and (not last or time() - last >= AUTO_AFTER) then
            autoScanComing = true
            visit = visit + 1
            local thisVisit = visit
            C_Timer.After(AUTO_DELAY, function()
                if visit ~= thisVisit then return end
                autoScanComing = false
                scan = LastScan(neutralAH)
                last = scan and scan.time
                if ahOpen and not run and (not last or time() - last >= AUTO_AFTER) then addon:ScanAH(true) end
            end)
        end
        UpdatePanel()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ahOpen = false
        autoScanComing, visit = false, visit + 1
        neutralAH = false -- a scan still reading keeps its own (run.neutral)
        -- Reading carries on (the listings are already here); waiting and
        -- paging need the AH open
        if run and (run.phase == "waiting" or run.phase == "pages") then
            if run.phase == "pages" then addon:Notify("info", "Goldsmith scan stopped: the AH closed.") end
            run = nil
        end
        UpdatePanel()
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        if not run then Borrow() end
        -- Forever: by the count instead (the ticker below); its event can
        -- come with the first burst
        if run and run.phase == "waiting" and not run.settling and not (addon.isForever and not run.borrowed) then
            run.settling = true
            C_Timer.After(SETTLE, ReadFullScan)
        end
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        if run and run.phase == "pages" then
            run.pages = run.pages + 1
            -- Ask the AH for names as each page comes in, while you're there
            -- anyway: waiting at the AH after the scan isn't something a
            -- player does (user, 2026-12-02)
            if addon.isForever and type(added) == "table" then AskPageNames(added) end
            run.lastPage, run.askedAgain = GetTime(), nil
            UpdatePanel()
            NextPage()
        end
    elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        if run and run.phase == "pages" and run.waitingThrottle then
            run.waitingThrottle = nil
            NextPage()
        end
    end
end)

-- Any other browse search (Auctionator, the Buy tab) replaces the page
-- scan's results, and they'd be saved as the scan: stop instead
if C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
    hooksecurefunc(C_AuctionHouse, "SendBrowseQuery", function()
        if sendingQuery or not run or run.phase ~= "pages" then return end
        run = nil
        addon:Notify("info", "Goldsmith scan stopped: another AH search started. The last scan is kept.")
        UpdatePanel()
    end)
end

-- A full scan that never answers (asked too soon) pages instead; paging
-- that stops answering saves what came back. Paging with no page at all
-- asks once more first: twice no page came in 20 s and the next press
-- worked (user, 2026-10-30 and 31).
C_Timer.NewTicker(1, function()
    if not run then return end
    -- The data without its event (Forever): read it as if the event came,
    -- once the count has stopped growing for STEADY seconds. Read 2 s after
    -- the first, it had 22,528 of 208,747 listings, 1,855 items (user,
    -- 2026-11-08). Only a count that changed since asking, so an older
    -- scan's list still held isn't read as this one. Still growing at
    -- ARRIVE_MAX, what's there is read, unless it's short (below).
    if run.phase == "waiting" and not run.settling and not run.borrowed then
        local okN, num = pcall(C_AuctionHouse.GetNumReplicateItems)
        if okN and type(num) == "number" and num > 0 and num ~= run.countBefore then
            run.arriving = run.arriving or time()
            if num ~= run.lastCount then
                run.lastCount, run.steady = num, 0
            else
                run.steady = run.steady + 1
            end
            local expected = addon.isForever and addon:ExpectedFullListings()
            local short = expected and num < expected * NEAR_FULL
            -- Still short at ARRIVE_MAX: page by page instead. Read as it
            -- was, 27,068 of ~280,000 listings priced 3,385 items, half
            -- the usual, from part of each item's listings (user,
            -- 2026-11-20). The count is kept, so an AH that really shrank
            -- lowers what's expected once FULL_SEEN_KEEP scans say so.
            if short and (time() - run.arriving > ARRIVE_MAX or run.steady >= SHORT_STUCK) and ahOpen then
                RecordFullSeen(num)
                GoldsmithDB.scanFail = { time = time(), method = "full", auctions = num, items = 0,
                    waited = time() - run.started, short = true, usualAuctions = expected,
                    neutral = run.neutral or nil }
                run.shortFull = { num, expected }
                addon:Notify("info", "Goldsmith scan: the full scan came in short (%s of ~%s), so it's going page by page.",
                    BreakUpLargeNumbers(num), BreakUpLargeNumbers(expected))
                StartPages()
                return
            end
            if (run.steady >= STEADY and not short) or time() - run.arriving > ARRIVE_MAX then
                run.settling = true
                ReadFullScan()
                return
            end
            UpdatePanel()
            return
        end
    end
    if run.phase == "waiting" and not run.settling and not run.arriving
        and time() - run.started > (addon.isForever and FULL_WAIT_FOREVER or FULL_WAIT) then
        if run.borrowed then run = nil else StartPages() end
        UpdatePanel()
    elseif run.phase == "pages" and GetTime() - run.lastPage > PAGE_STALL then
        if run.pages == 0 and not run.retried then
            run.retried = true
            StartPages()
        elseif run.pages > 0 and (run.askedAgain or 0) < PAGE_ASK_AGAIN then
            -- The next page never came: ask for it again
            run.askedAgain = (run.askedAgain or 0) + 1
            run.lastPage, run.waitingThrottle = GetTime(), nil
            pcall(C_AuctionHouse.RequestMoreBrowseResults)
        else
            -- Not the end of the listings: its page count isn't the usual
            run.stalled = true
            FinishPages()
        end
    elseif run.phase == "waiting" then
        UpdatePanel() -- the seconds counting up
    end
end)

-- Panel by the AH window

-- "today 14:32", "yesterday 23:35", "2 days ago" (Pricing.lua)
local function When(ts)
    return addon:WhenText(ts, "today ")
end

-- Where you dragged it, else under the AH window, left edges lined up,
-- below its tabs; beside it (top right) only when that doesn't fit below,
-- with the flips list too (user, 2026-10-23: "I don't like it on the
-- right"). Placed again as it grows (UpdatePanel).
local TAB_DROP = 34
local function PlacePanel()
    panel:ClearAllPoints()
    local ah = AuctionHouseFrame
    local pos = GoldsmithDB.ui2.scanPanel
    if pos then
        panel:SetPoint("TOPLEFT", ah, "TOPLEFT", pos.x, pos.y)
        return
    end
    local drop = TAB_DROP
    local tab = _G.AuctionHouseFrameBuyTab
    if tab and tab:GetBottom() and ah:GetBottom() then
        drop = math.max(ah:GetBottom() - tab:GetBottom() + 4, 4)
    end
    -- The panel is the AH's child, so both measure in the same scale
    local need = panel:GetHeight() + (flipFrame and flipFrame:IsShown() and (flipFrame:GetHeight() + 4) or 0)
    local room = (ah:GetBottom() or 0) - drop
    if need <= room then
        panel:SetPoint("TOPLEFT", ah, "BOTTOMLEFT", 0, -drop)
    else
        panel:SetPoint("TOPLEFT", ah, "TOPRIGHT", 4, 0)
    end
end

local function ButtonLabel()
    if not run then return "Scan the AH" end
    if run.phase == "waiting" then
        -- Listings coming in (the count the ticker reads): how many of the
        -- usual, so a scan that's working doesn't look stuck (user,
        -- 2026-11-20: "its been 70seconds so far")
        -- The dots move every second, so it reads as working while the
        -- count sits still between the AH's bursts (user, 2026-11-20: "it
        -- says stuck on 27k")
        if run.arriving and run.lastCount then
            local dots = string.rep(".", time() % 3 + 1)
            local expected = addon:ExpectedFullListings()
            if expected then
                return string.format("Receiving %s of ~%s%s", BreakUpLargeNumbers(run.lastCount),
                    BreakUpLargeNumbers(expected), dots)
            end
            return string.format("Receiving %s%s", BreakUpLargeNumbers(run.lastCount), dots)
        end
        return string.format("Waiting for the AH... %ds", time() - run.started)
    elseif run.phase == "reading" then
        return string.format("Reading %d%%", math.floor((run.progress or 0) * 100))
    elseif run.phase == "pages" then
        -- The game doesn't say how many pages there are, so the last page
        -- scan's count (a guess the first time); never 100% until done
        local total = addon:UsualScanPages() or PAGES_GUESS
        return string.format("Scanning %d%%", math.min(99, math.floor((run.pages or 0) / total * 100)))
    end
    return "Scanning..."
end

-- Under the last scan while a full scan waits: when it gives up waiting
-- and goes page by page (user, 2026-11-20: the count sat at 27,944 for
-- minutes with nothing saying it was still working)
local function ScanNote()
    -- Paging after a short full scan: say so, not "scan not used" over a
    -- scan that's running (user's screenshot, 2026-11-20)
    if run and run.phase == "pages" and run.shortFull then
        return string.format("Full scan short (%s of ~%s). Page by page now.",
            BreakUpLargeNumbers(run.shortFull[1]), BreakUpLargeNumbers(run.shortFull[2]))
    end
    if not run or run.phase ~= "waiting" or run.borrowed then return end
    local left
    if not run.arriving then
        left = (addon.isForever and FULL_WAIT_FOREVER or FULL_WAIT) - (time() - run.started)
        return string.format("No answer yet. Page by page in %ds.", math.max(0, left))
    end
    local expected = addon.isForever and addon:ExpectedFullListings()
    if not (expected and (run.lastCount or 0) < expected * NEAR_FULL) then return end
    left = math.max(0, math.min(ARRIVE_MAX - (time() - run.arriving), SHORT_STUCK - (run.steady or 0)))
    return string.format("Comes in bursts. Page by page in %d:%02d.", math.floor(left / 60), left % 60)
end

local function CreatePanel()
    if panel or not AuctionHouseFrame then return end
    panel = CreateFrame("Frame", nil, AuctionHouseFrame, "BackdropTemplate")
    -- Above the whole AH window when dragged over it (user, 2026-10-19:
    -- its buttons, then its border and close button, showed through)
    UI.RaiseAbove(panel, AuctionHouseFrame)
    panel:SetSize(PANEL_WIDTH, 104)
    -- Once: a spot dragged to before the panel moved under the AH is
    -- forgotten, so the new place shows (user, 2026-10-23)
    if not GoldsmithDB.ui2.scanPanelUnder then
        GoldsmithDB.ui2.scanPanel = nil
        GoldsmithDB.ui2.scanPanelUnder = true
    end
    UI.Style(panel, "floating", "borderGold")
    UI.GameFrame(panel)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        GoldsmithDB.ui2.scanPanel = { x = self:GetLeft() - AuctionHouseFrame:GetLeft(),
                                      y = self:GetTop() - AuctionHouseFrame:GetTop() }
        PlacePanel()
    end)
    panel:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(panel, function(_, root)
                root:CreateTitle("Goldsmith")
                root:CreateButton("Put it back by the AH", function()
                    GoldsmithDB.ui2.scanPanel = nil
                    PlacePanel()
                end)
            end)
        end
    end)
    PlacePanel()

    panel.title = UI.Text(panel, "label", "gold")
    panel.title:SetPoint("TOPLEFT", 10, panel.titleY)
    panel.title:SetText("GOLDSMITH")
    panel.move = UI.MoveIcon(panel)
    panel.status = UI.Text(panel, "small", "muted")
    panel.status:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -6)
    panel.status:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
    panel.status:SetJustifyH("LEFT")
    panel.status:SetWordWrap(true)
    panel.status:SetMaxLines(2)

    panel.button = UI.Button(panel, "Scan the AH", PANEL_WIDTH - 20, 28, function() addon:ScanAH(false) end)
    panel.button:SetPoint("TOPLEFT", 10, -66)
    UI.Style(panel.button, "highlight", "borderGold")
    panel.button.label:SetTextColor(addon:Color("gold"))
    panel.button:HookScript("OnLeave", function(self) self:SetBackdropBorderColor(addon:Color("borderGold")) end)

    UI.SetTooltip(panel.button, function(tooltip)
        -- While a full scan waits: why, and the quicker way (user,
        -- 2026-11-20: "if you don't want to wait close and reopen AH")
        if run and run.phase == "waiting" and not run.borrowed then
            tooltip:AddLine("Full scan", 1, 1, 1)
            addon:Explain(tooltip, "The AH sends every listing, in bursts with pauses. It can take up to 3 minutes; the count may sit still for a while.", 0.8, 0.8, 0.8, true)
            addon:Explain(tooltip, "If it comes in short, Goldsmith scans page by page instead. A short scan is never used: the last one is kept.", 0.6, 0.6, 0.6, true)
            addon:Explain(tooltip, "Don't want to wait? Close and reopen the AH, then Scan the AH: page by page, about 25 seconds.", 1, 0.82, 0, true)
            tooltip:ClearAllPoints()
            tooltip:SetPoint("TOPRIGHT", panel, "BOTTOMRIGHT", 0, -4)
            return
        end
        tooltip:AddLine("Scan the AH", 1, 1, 1)
        addon:Explain(tooltip, "Every price on the AH, for every Goldsmith number: costs, profits, Cheap materials and the price charts.", 0.8, 0.8, 0.8, true)
        addon:Explain(tooltip, "A full scan sees every listing, so a few cheap undercuts don't set the price. The game allows one every 15 minutes; in between, Goldsmith scans page by page, which sees only each item's lowest price.", 0.6, 0.6, 0.6, true)
        local last = GoldsmithDB.lastFullRequest
        if last and time() - last < FULL_COOLDOWN then
            tooltip:AddLine(string.format("Next full scan in %d min.", math.ceil((FULL_COOLDOWN - (time() - last)) / 60)),
                1, 0.6, 0.2, true)
        end
        addon:Explain(tooltip, "Goldsmith also scans by itself when you open the AH and the last scan is over an hour old (Settings).", 0.6, 0.6, 0.6, true)
        -- Below the panel, right edges lined up, so it stays on screen when
        -- the panel sits at the screen's edge
        tooltip:ClearAllPoints()
        tooltip:SetPoint("TOPRIGHT", panel, "BOTTOMRIGHT", 0, -4)
    end, "ANCHOR_NONE")
    UI.SetTooltip(panel, function(tooltip)
        tooltip:AddLine("Goldsmith", 1, 1, 1)
        tooltip:AddLine("Drag to move it. Right-click to put it back.", 0.6, 0.6, 0.6, true)
    end)
    -- Buy next, under the scan (Shop.lua)
    if addon.CreateShopSection then addon.CreateShopSection(panel, PANEL_WIDTH) end
end

UpdatePanel = function()
    if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then return end
    -- Off in Settings: no panel (and no Buy next)
    if not addon:Setting("ahScan") then
        if panel then panel:Hide() end
        return
    end
    CreatePanel()
    if not panel then return end
    local scan = LastScan(neutralAH)
    if run and run.borrowed then
        panel.status:SetText("Reading Auctionator's scan too")
    else
        local text = scan and scan.time and string.format("Last scan %s, %s items", When(scan.time),
            BreakUpLargeNumbers(scan.items or 0)) or "No scan yet"
        -- The neutral AH's own scan, so it isn't read as your prices'
        if neutralAH then text = "Neutral AH: " .. text:sub(1, 1):lower() .. text:sub(2) end
        -- A second line: what the scan running now is waiting for, or a
        -- later scan that wasn't used, so old prices don't pass for new
        local fail = GoldsmithDB.scanFail
        if fail and (fail.neutral or false) ~= neutralAH then fail = nil end
        local note = ScanNote()
        if note then
            text = text .. "\n|cFFFFD100" .. note .. "|r"
        elseif not run and fail and fail.time and (not scan or not scan.time or fail.time > scan.time) then
            local why = "incomplete"
            if fail.short and fail.usual and (fail.items or 0) > 0 then
                why = string.format("%s of ~%s items", BreakUpLargeNumbers(fail.items), BreakUpLargeNumbers(fail.usual))
            elseif fail.short and fail.usualAuctions and (fail.auctions or 0) > 0 then
                why = string.format("%s of ~%s listings", BreakUpLargeNumbers(fail.auctions),
                    BreakUpLargeNumbers(fail.usualAuctions))
            end
            text = text .. string.format("\n|cFFFF9933%s scan not used: %s|r", date("%H:%M", fail.time), why)
        end
        panel.status:SetText(text)
    end
    panel.button:SetLabel(ButtonLabel())
    panel.button:SetEnabled(run == nil)
    panel.button:SetAlpha(run == nil and 1 or 0.7)
    panel:SetHeight(104 + (addon.UpdateShopSection and addon.UpdateShopSection() or 0))
    -- Taller with Buy next's list: below the AH may no longer fit
    if not GoldsmithDB.ui2.scanPanel then PlacePanel() end
    panel:Show()
end
addon.UpdateScanPanel = function() UpdatePanel() end

-- Buy to vendor (Forever, tested at the stress test 2026-10-21)
--
-- After each scan: listings whose price each is under what a vendor pays
-- for the item, in a list under the panel. Click a row to search it on the
-- AH, buy it there, sell it to any vendor. A full scan sees every listing;
-- a page scan only each item's cheapest, so its counts are "at least".

local FLIP_ROWS = 8
local FLIP_ROW_HEIGHT = 18
local flipTop = 0 -- rows scrolled past (mouse wheel)
-- Which rows show: all, or one way out (user, 2026-12-29: "can i get a check
-- box to filter by like DE only"). Kept until you log out; all of them while
-- the one picked has none.
local flipKind = "all"
local FLIP_KINDS = { { "all", "All" }, { "disenchant", "DE" }, { "ah", "AH" }, { "vendor", "Vendor" } }
local flipList = {}
local flipDear = 0 -- how many rows cost more than you have
local flipMethod
local flipListings
local ShowFlips
-- How long a scan's list stays up: these listings go fast, and an old list
-- is mostly gone items (user, 2026-11-05: "5min may even be too long").
-- 20 minutes since 2026-12-29, saying it's old after 5: it went away while
-- the user looked an item up ("oh i took too long")
local FLIP_FRESH, FLIP_OLD = 1200, 300
-- The last full scan's listings, for the counts a quick scan can't see:
-- { listings, lots, time, neutral }
local flipFull
-- Which items' counts came from there: { [listings] = { [itemID] = true } }
local flipCounted = setmetatable({}, { __mode = "k" })
local flipTime
local flipRun -- the list being worked out after a scan; nil when it's done
-- Item details still coming in for it (LoadDetails): { ids, at, out (itemID ->
-- when asked), asked, left }; nil when they're all in
local learning

-- What a vendor pays for an item, its quality and level: the game's, else
-- as last seen, nil when neither has it. The game forgets items between
-- sessions, and asking for a scan's ~7,500 again took 11 of the 12 seconds
-- the list needed, lagging all the while (user, 2026-12-28). Kept as one
-- number each: price, level, quality.
function addon:SeenItem(itemID)
    local cached = C_Item.IsItemDataCachedByID
    -- Yours, else what ships with Goldsmith (ItemsForever.lua)
    local known = GoldsmithDB.seenItems and GoldsmithDB.seenItems[itemID]
        or addon.isForever and addon:ShippedItems()[itemID] or nil
    if not cached or cached(itemID) then
        local name, _, quality, level, _, _, _, _, _, _, sell = C_Item.GetItemInfo(itemID)
        if name and sell and quality and level then
            if addon.isForever then
                local now = sell * 100000 + math.min(math.floor(level), 9999) * 10 + math.min(quality, 9)
                if now ~= known then
                    GoldsmithDB.seenItems = GoldsmithDB.seenItems or {}
                    GoldsmithDB.seenItems[itemID] = now
                end
            end
            return sell, quality, level
        end
    end
    if known then return math.floor(known / 100000), known % 10, math.floor(known % 100000 / 10) end
end

local function SellPrice(itemID)
    return (addon:SeenItem(itemID))
end

local function SearchItem(itemID)
    local ah = AuctionHouseFrame
    local bar = ah and ah:IsShown() and ah.SearchBar
    local name = C_Item.GetItemNameByID(itemID)
    if not (bar and bar.SearchBox and name) then return end
    if ah.SetDisplayMode and AuctionHouseFrameDisplayMode then
        pcall(ah.SetDisplayMode, ah, AuctionHouseFrameDisplayMode.Buy)
    end
    bar.SearchBox:SetText(name)
    if bar.StartSearch then pcall(bar.StartSearch, bar) end
end

-- Buying from the list (user, 2026-11-05): a purchase needs a click of its
-- own, and the listings have to be loaded first, so one click loads them
-- and the next buys. It buys only at the price the scan found. A different
-- price still over the minimum warns and shows the new price, and the next
-- click buys at that. Gone, or now under the minimum: warns and drops the
-- row. Only items: commodities still open their search on the AH.
-- flipBuy = { entry, stage = "loading" or "ready", auctionID, price, unit }
local FLIP_LOAD_SECONDS = 5
local flipBuy

local function FlipWarn(msg, ...)
    addon:Notify("loss", msg, ...)
    addon:Alert("stop")
end

local FlipGainFor
local function FlipRowText(e)
    if flipBuy and flipBuy.entry == e then
        if flipBuy.stage == "loading" then return "Loading..." end
        return "Buy " .. addon:FormatMoney(flipBuy.price)
    end
    return "+" .. addon:FormatMoney(e.gain)
end

-- Its return on the price, beside the gold (user, 2026-12-27: takes a lower
-- ROI on high-tier items, so the list goes by gold and shows both)
local function FlipROI(e)
    if (flipBuy and flipBuy.entry == e) or (e.cost or 0) <= 0 then return "" end
    local roi = math.floor(e.gain / e.cost * 100 + 0.5)
    return roi > 999 and ">999%" or roi .. "%"
end

-- Someone here can disenchant: the list has gear for that too
local function DisenchantsToo()
    return addon.isForever and addon:Setting("flipDisenchant") ~= false and addon:Disenchanter() ~= nil
end

-- Whether the list has a part turned on that works at this AH (Settings >
-- Buy list). With none, no box, and nothing worked out after a scan.
local function ListWanted()
    if addon:Setting("buyList") == false then return false end
    return addon:Setting("flipVendor") ~= false or DisenchantsToo()
        or addon.isForever and addon:Setting("neutralFlips") and neutralAH or false
end

-- What to do with a row's item: DE to disenchant, AH to sell at your own,
-- nothing for a vendor
local FLIP_TAGS = { disenchant = "|cff9d7bffDE|r ", ah = "|cff4fc3f7AH|r " }

-- Gear the game hasn't loaded: the scan's name for it, else asked for and
-- the list drawn again when it comes (user's screen, 2026-12-28: three rows
-- read "item 12418" and stayed that way)
local flipNames
local function FlipName(e)
    local name = addon:KnownItemName(e.itemID)
    if not C_Item.GetItemNameByID(e.itemID) then
        if not flipNames then
            flipNames = CreateFrame("Frame")
            flipNames.waiting = {}
            flipNames:SetScript("OnEvent", function(self, _, itemID)
                if not self.waiting[itemID] or not C_Item.GetItemNameByID(itemID) then return end
                self.waiting[itemID] = nil
                if self.pending then return end
                self.pending = true
                C_Timer.After(0.2, function()
                    self.pending = nil
                    if flipTime and flipFrame and flipFrame:IsShown() then ShowFlips() end
                end)
            end)
            flipNames:RegisterEvent("GET_ITEM_INFO_RECEIVED")
            flipNames:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        end
        flipNames.waiting[e.itemID] = true
    end
    return name
end

local function DropFlip(e)
    for i, other in ipairs(flipList) do
        if other == e then
            table.remove(flipList, i)
            break
        end
    end
    if flipBuy and flipBuy.entry == e then flipBuy = nil end
end

local function FlipKey(e)
    if e.key then return e.key end
    local ok, key = pcall(C_AuctionHouse.MakeItemKey, e.itemID)
    return ok and key or nil
end

local function FlipIsCommodity(itemID)
    local ok, status = pcall(C_AuctionHouse.GetItemCommodityStatus, itemID)
    local kinds = Enum.ItemCommodityStatus
    return ok and kinds and kinds.Commodity ~= nil and status == kinds.Commodity
end

-- The cheapest listing you can buy: { auctionID, price (all of it), unit,
-- units }, or nil and why: "bid" (listed with a bid only, no buyout), "own"
-- or nil. Ones bought from this row already (e.boughtIDs) are passed over:
-- the results can still show them for a moment.
local function CheapestListing(e)
    local key = FlipKey(e)
    if not key then return nil end
    local ok, count = pcall(C_AuctionHouse.GetNumItemSearchResults, key)
    local best, why
    for i = 1, ok and count or 0 do
        local okR, r = pcall(C_AuctionHouse.GetItemSearchResultInfo, key, i)
        if okR and type(r) == "table" and r.containsOwnerItem then
            why = why or "own"
        elseif okR and type(r) == "table" and (r.buyoutAmount or 0) <= 0 then
            why = "bid"
        elseif okR and type(r) == "table" and r.auctionID and not (e.boughtIDs and e.boughtIDs[r.auctionID]) then
            local units = addon:AuctionQuantity(r, e.itemID)
            local unit = r.buyoutAmount / units
            if not best or unit < best.unit then
                best = { auctionID = r.auctionID, price = r.buyoutAmount, unit = unit, units = units }
            end
        end
    end
    return best, why
end

-- For Buy next's gear (Shop.lua), from the item's search results
function addon:CheapestAuction(itemID)
    return CheapestListing({ itemID = itemID })
end
-- The game says it's a commodity (stacks sold by the unit)
function addon:IsCommodityForSure(itemID)
    local kinds = Enum.ItemCommodityStatus
    local ok, status = pcall(C_AuctionHouse.GetItemCommodityStatus, itemID)
    return ok and kinds ~= nil and kinds.Commodity ~= nil and status == kinds.Commodity or false
end

-- Sold one listing at a time (gear). The game's own status first; in
-- Forever it didn't say Item for Green Leather Armor (user, 2026-11-17),
-- so the AH's item details, then an item that doesn't stack.
function addon:IsItemAuction(itemID)
    local kinds = Enum.ItemCommodityStatus
    local ok, status = pcall(C_AuctionHouse.GetItemCommodityStatus, itemID)
    if ok and kinds and status ~= nil then
        if status == kinds.Item then return true end
        if status == kinds.Commodity then return false end
    end
    local okK, key = pcall(C_AuctionHouse.MakeItemKey, itemID)
    local okI, info = okK and key and pcall(C_AuctionHouse.GetItemKeyInfo, key)
    if okI and type(info) == "table" and info.isCommodity ~= nil then return info.isCommodity == false end
    local okS, stack = pcall(C_Item.GetItemMaxStackSizeByID, itemID)
    return okS and stack == 1 or false
end

-- Bid-only listings: the scan shows their bid as the price, and they can't
-- be bought out, so Buy to vendor listed Spiked Chain Gauntlets of Power at
-- 7s, then said it wasn't available (user, 2026-11-08). Kept off the list
-- while the item's lowest price is still that bid.
local bidOnly = {}

-- A search sent while the AH isn't taking them is dropped without a word:
-- right after a purchase it isn't, so buying down a row searched again,
-- got nothing back and said "No more Twilight Gloves left" while there
-- were (user, 2026-11-29: "if i scan again the item comes back and i can
-- buy it"). Waits until the AH takes searches (up to 10 s), then sends.
-- sent(): called once it's sent
local FLIP_SORTS = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
local function SearchWhenReady(key, sent, tries)
    tries = tries or 0
    local ok, ready = pcall(C_AuctionHouse.IsThrottledMessageSystemReady)
    if ok and ready == false and tries < 40 then
        C_Timer.After(0.25, function() SearchWhenReady(key, sent, tries + 1) end)
        return
    end
    C_AuctionHouse.SendSearchQuery(key, FLIP_SORTS, true)
    if sent then sent() end
end

-- A row holds every variant the scan saw under value (of the Falcon, of the
-- Prophet, ...), and the AH searches each on its own: when one runs out or
-- costs too much, the next is searched (user, 2026-11-29: "i went to buy
-- all five ebonclaw rever. it bought one then it dropped from the list").
-- False when there's no other variant to try.
local NextVariant, LookUpVariants
local function FlipResults(key)
    local buy = flipBuy
    if not buy or buy.stage ~= "loading" or buy.lookup then return end
    local e = buy.entry
    if type(key) == "table" and key.itemID ~= e.itemID then return end
    -- Another variant's results aren't this one's answer: they share the
    -- item ID, and the AH refreshes the one just bought from after the
    -- purchase. Taken for the next variant's (not loaded yet), the row was
    -- called done with the Ricochet Blunderbuss of the Wolf still there
    -- (user, 2026-11-30)
    local want = e.key
    if type(key) == "table" and type(want) == "table" then
        for _, field in ipairs({ "itemSuffix", "itemLevel" }) do
            if key[field] ~= nil and want[field] ~= nil and key[field] ~= want[field] then return end
        end
    end
    local name, listing, why = FlipName(e), CheapestListing(e)
    local minimum = e.exit and 0 or addon:Setting("flipMin") or 0 -- the others: e.limit
    local tooDear = listing and (listing.unit >= e.sell or e.sell - listing.unit < minimum or (e.limit and listing.unit > e.limit))
    local spent = not listing and why == nil and (not e.boughtIDs or buy.searchedAgain)
    if (spent or tooDear) and NextVariant(e, buy) then
        return
    elseif not listing and why == "bid" then
        bidOnly[e.itemID] = e.low
        FlipWarn("%s is bid only, with no buyout to buy. Taken off the list", name)
        DropFlip(e)
    elseif not listing and why == "own" then
        FlipWarn("%s is your own listing. Taken off the list", name)
        DropFlip(e)
    elseif not listing and e.boughtIDs and not buy.searchedAgain then
        -- Bought down the row: the results may be refreshing after the
        -- purchase. Search once more before calling it done.
        buy.searchedAgain = true
        local searchKey = FlipKey(e)
        local function Wait()
            C_Timer.After(FLIP_LOAD_SECONDS, function() if flipBuy == buy and buy.stage == "loading" then FlipResults() end end)
        end
        if searchKey then SearchWhenReady(searchKey, Wait) else Wait() end
    elseif not listing and e.boughtIDs then
        -- Bought down the row: the rest went meanwhile
        addon:Notify("info", "No more %s left at that price", name)
        DropFlip(e)
    elseif not listing and LookUpVariants(e, buy) then
        return
    elseif not listing then
        FlipWarn("%s sold or was taken down. Taken off the list", name)
        DropFlip(e)
    elseif tooDear then
        if e.boughtIDs then
            -- The next one up costs too much: the row is done
            addon:Notify("info", "No more %s under value: the next is %s", name, addon:FormatMoney(listing.unit))
        else
            FlipWarn("%s is now %s each, under your minimum", name, addon:FormatMoney(listing.unit))
        end
        DropFlip(e)
    else
        -- Buying down the row, each next one costs a bit more: no warning
        if e.boughtIDs then
            e.low = listing.unit
        elseif math.floor(listing.unit + 0.5) ~= math.floor(e.low + 0.5) then
            FlipWarn("%s is now %s each, was %s. Still makes %s each. Click to buy", name,
                addon:FormatMoney(listing.unit), addon:FormatMoney(e.low), addon:FormatMoney(e.sell - listing.unit))
            e.low = listing.unit
        end
        buy.stage, buy.auctionID, buy.price, buy.unit = "ready", listing.auctionID, listing.price, listing.unit
        buy.units = listing.units
    end
    ShowFlips()
end

NextVariant = function(e, buy)
    local nextKey = e.keys and e.keys[(e.keyAt or 1) + 1]
    if not nextKey then return false end
    e.keyAt, e.key = (e.keyAt or 1) + 1, nextKey
    -- Its results: one more search if they come back empty, as for the first
    buy.searchedAgain = nil
    e.boughtIDs = e.boughtIDs or {}
    SearchWhenReady(nextKey, function()
        C_Timer.After(FLIP_LOAD_SECONDS, function() if flipBuy == buy and buy.stage == "loading" then FlipResults() end end)
    end)
    ShowFlips()
    return true
end

-- A full scan's rows have no variant: it lists the item ID only, and the
-- AH's search for the plain item finds none of its variants. High
-- Councillor's Boots said "sold or was taken down" with the of the Owl and
-- of the Elder still listed (user, 2026-12-09). The AH's search by name
-- lists each variant with its own key: those are searched in turn, as a
-- page scan's are. False when there's nothing to look up.
local function VariantsFound(buy)
    if flipBuy ~= buy or not buy.lookup then return end
    buy.lookup = nil
    local e = buy.entry
    local ok, results = pcall(C_AuctionHouse.GetBrowseResults)
    local found, seen = {}, {}
    for _, r in ipairs(ok and type(results) == "table" and results or {}) do
        local k = r.itemKey
        if type(k) == "table" and k.itemID == e.itemID and type(r.minPrice) == "number" and r.minPrice > 0 then
            local id = (k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0)
            if not seen[id] then
                seen[id] = true
                table.insert(found, { k, r.minPrice })
            end
        end
    end
    if #found == 0 then
        FlipWarn("%s sold or was taken down. Taken off the list", FlipName(e))
        DropFlip(e)
        ShowFlips()
        return
    end
    table.sort(found, function(a, b) return a[2] < b[2] end)
    e.keys, e.keyAt = {}, 1
    for _, v in ipairs(found) do table.insert(e.keys, v[1]) end
    e.key = e.keys[1]
    buy.searchedAgain = nil
    SearchWhenReady(e.key, function()
        C_Timer.After(FLIP_LOAD_SECONDS, function() if flipBuy == buy and buy.stage == "loading" then FlipResults() end end)
    end)
    ShowFlips()
end

LookUpVariants = function(e, buy)
    local name = C_Item.GetItemNameByID(e.itemID)
    -- Not during a scan: a search by name would replace its pages
    if e.lookedUp or e.keys or run or not name or not C_AuctionHouse.SendBrowseQuery then return false end
    e.lookedUp, buy.lookup = true, true
    local query = { searchString = name, minLevel = 0, maxLevel = 0, filters = {}, itemClassFilters = {}, sorts = FLIP_SORTS }
    local function Send(tries)
        if flipBuy ~= buy or not buy.lookup then return end
        local okT, ready = pcall(C_AuctionHouse.IsThrottledMessageSystemReady)
        if okT and ready == false and tries < 40 then
            C_Timer.After(0.25, function() Send(tries + 1) end)
            return
        end
        pcall(C_AuctionHouse.SendBrowseQuery, query)
        -- Read them even with no event (Forever can skip it)
        C_Timer.After(FLIP_LOAD_SECONDS, function() VariantsFound(buy) end)
    end
    Send(0)
    return true
end

-- After a buy the row stays while the scan saw more (user, 2026-11-29: "i
-- want to buy all these durable belts. if i click it it buys one then goes
-- away from the list"): the next cheapest is made ready from the results
-- already loaded, so each click buys one more. A purchase needs a click of
-- its own, so one each is the quickest the game allows.
local NEXT_WAIT = 0.5
local function BuyFlip(e)
    local buy = flipBuy
    local listing = CheapestListing(e)
    if not listing or listing.auctionID ~= buy.auctionID or listing.price ~= buy.price then
        flipBuy = nil
        FlipWarn("%s changed just now. Click to check it again", FlipName(e))
    elseif GetMoney() < buy.price then
        FlipWarn("Not enough gold for %s", FlipName(e))
    elseif (function()
        local ok, ready = pcall(C_AuctionHouse.IsThrottledMessageSystemReady)
        return ok and ready == false
    end)() then
        -- Still busy with the last buy: a buy sent now can be turned down
        -- (user, 2026-11-29: buying down rows fast). Nothing sent; the row
        -- stays ready for the next click.
        addon:Notify("info", "The AH is busy with your last buy. Click again in a moment")
    else
        -- Core.lua records it and says so in chat
        addon:NoteBuyFor(e)
        C_AuctionHouse.PlaceBid(buy.auctionID, buy.price)
        local units = buy.units or 1
        e.count = e.count - units
        if e.count > 0 then
            e.boughtIDs = e.boughtIDs or {}
            e.boughtIDs[buy.auctionID] = true
            e.cost = math.max(e.cost - buy.price, 0)
            e.gain = math.max(e.gain - (e.sell - buy.unit) * units, 0)
            local nextBuy = { entry = e, stage = "loading" }
            flipBuy = nextBuy
            -- The results update as the purchase goes through; this covers
            -- a results list that doesn't
            C_Timer.After(NEXT_WAIT, function() if flipBuy == nextBuy then FlipResults() end end)
        else
            DropFlip(e)
        end
    end
    ShowFlips()
end

local function ClickFlip(e)
    if flipBuy and flipBuy.entry == e then
        if flipBuy.stage == "ready" then BuyFlip(e) end
        return
    end
    -- What it's bought for: on its hover once bought (DisenchantBuy.lua)
    addon:NoteBuyFor(e)
    if FlipIsCommodity(e.itemID) then return SearchItem(e.itemID) end
    local key = FlipKey(e)
    local okT, ready = pcall(C_AuctionHouse.IsThrottledMessageSystemReady)
    if not key or (okT and ready == false) then
        FlipWarn("The AH is busy. Click again in a moment")
        return
    end
    local buy = { entry = e, stage = "loading" }
    flipBuy = buy
    C_AuctionHouse.SendSearchQuery(key, FLIP_SORTS, true)
    ShowFlips()
    -- No answer in time (user, 2026-11-29: "Myrmidon's Cape didn't load",
    -- right after a full scan): the results may be in anyway (no event
    -- came), else ask once more by itself before giving up
    local function Waited(again)
        if flipBuy ~= buy or buy.stage ~= "loading" then return end
        -- Looking up its variants: that has timers of its own
        if e.lookedUp then return end
        local ok, count = pcall(C_AuctionHouse.GetNumItemSearchResults, FlipKey(e) or key)
        if ok and (count or 0) > 0 then return FlipResults() end
        if again then
            SearchWhenReady(FlipKey(e) or key, function() C_Timer.After(FLIP_LOAD_SECONDS, function() Waited(false) end) end)
            return
        end
        flipBuy = nil
        FlipWarn("%s didn't load: the AH may be busy after a scan. Click to try again", FlipName(e))
        ShowFlips()
    end
    C_Timer.After(FLIP_LOAD_SECONDS, function() Waited(true) end)
end

-- Cut a row to what this character's gold buys, cheapest first (user,
-- 2026-12-28: "make sure that these buy to under value recommendations are
-- affordable to the character at the AH"): 5 axes at 2g counted for someone
-- with 3g, and pushed the vendor rows they could buy off the list. A
-- listing is bought whole, except a commodity's. False when it buys none.
local function FitGold(e, money, same)
    if (e.cost or 0) <= money then return true end
    local lots = e.lots or { { e.low, e.count } }
    table.sort(lots, function(a, b) return a[1] < b[1] end)
    local partial = not e.lots or FlipIsCommodity(e.itemID)
    local count, cost, gain = 0, 0, 0
    for _, lot in ipairs(lots) do
        local n = lot[2]
        if lot[1] * n > money - cost then
            -- Whole listings: all the ones at this price are one lot here
            local size = partial and 1 or n / (same and same[lot[1]] or 1)
            n = math.min(n, math.max(0, math.floor((money - cost) / (lot[1] * size))) * size)
        end
        if n > 0 then
            count, cost, gain = count + n, cost + lot[1] * n, gain + (e.sell - lot[1]) * n
        end
    end
    if count == 0 then return false end
    e.count, e.cost, e.gain = count, math.floor(cost + 0.5), math.floor(gain + 0.5)
    return true
end

-- What money makes spent on the best returns first: whole items while
-- they fit, then a share of the next. An estimate, as each buy is one
-- listing
FlipGainFor = function(money, list)
    local best = {}
    for _, e in ipairs(list or flipList) do
        if (e.cost or 0) > 0 and (e.low or 0) <= money then table.insert(best, e) end
    end
    table.sort(best, function(a, b) return a.gain / a.cost > b.gain / b.cost end)
    local gain = 0
    for _, e in ipairs(best) do
        if money <= 0 then break end
        local spend = math.min(money, e.cost)
        gain = gain + e.gain * spend / e.cost
        money = money - spend
    end
    return math.floor(gain + 0.5)
end

-- For the bench
function addon:GetFlips() return flipList end
function addon:FlipGainFor(money) return FlipGainFor(money) end
function addon:ClickFlip(e) ClickFlip(e) end

-- "Loading" with moving dots under the title (the frame's OnUpdate)
local DOT_SECONDS = 0.35
local function DrawLoading(self, delta)
    self.elapsed = (self.elapsed or 0) + (delta or 0)
    if delta and self.elapsed < DOT_SECONDS then return end
    self.elapsed, self.dots = 0, (self.dots or 0) % 3 + 1
    self.note:SetText("Loading" .. string.rep(".", self.dots))
end

ShowFlips = function()
    if not flipRun and flipTime and time() - flipTime > FLIP_FRESH then
        flipTime, flipListings, flipBuy = nil, nil, nil
        wipe(flipList)
        if flipFrame then flipFrame:Hide() end
        return
    end
    if not panel or not panel:IsShown() then return end
    if not ListWanted() then
        if flipFrame then flipFrame:Hide() end
        return
    end
    if not flipFrame then
        flipFrame = CreateFrame("Frame", nil, panel, "BackdropTemplate")
        UI.Style(flipFrame, "floating", "borderGold")
        UI.GameFrame(flipFrame)
        flipFrame:SetWidth(PANEL_WIDTH)
        flipFrame:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -4)
        flipFrame.title = UI.Text(flipFrame, "label", "gold")
        flipFrame.title:SetPoint("TOPLEFT", 10, flipFrame.titleY)
        -- "1-8 of 65", and the wheel for the rest (user, 2026-12-29: "is
        -- this the full list? the list doesn't scroll does it?")
        flipFrame.range = UI.Text(flipFrame, "small", "muted", "RIGHT")
        -- Its settings, where you think of them (user, 2026-12-29: "have
        -- settings where they take place or are relevant")
        local cog = CreateFrame("Button", nil, flipFrame)
        cog:SetSize(16, 16)
        cog:SetPoint("TOPRIGHT", -8, flipFrame.titleY + 2)
        cog:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
        cog:SetHighlightTexture("Interface\\Buttons\\UI-OptionsButton", "ADD")
        cog:SetScript("OnClick", function() addon:ShowSettings("buylist") end)
        UI.SetTooltip(cog, function(tooltip)
            tooltip:AddLine("Buy under value settings", 1, 1, 1)
            tooltip:AddLine("What it shows, or turn it off.", 0.8, 0.8, 0.8, true)
        end)
        flipFrame.cog = cog
        flipFrame.range:SetPoint("RIGHT", cog, "LEFT", -6, 0)
        flipFrame:EnableMouseWheel(true)
        flipFrame:SetScript("OnMouseWheel", function(self, delta)
            if flipRun then return end
            local was = flipTop
            flipTop = flipTop - delta * 3
            ShowFlips()
            if flipTop == was then return end
            -- The row under the mouse has another item now
            for _, row in ipairs(self.rows) do
                if row:IsShown() and row:IsMouseOver() then row:GetScript("OnEnter")(row) break end
            end
        end)
        flipFrame.note = UI.Text(flipFrame, "small", "muted")
        -- Several lines (cost, what your gold makes): UI.Text doesn't
        -- wrap, which cut it to "...to make..." (user, 2026-11-29)
        flipFrame.note:SetWordWrap(true)
        flipFrame.note:SetPoint("TOPLEFT", flipFrame.title, "BOTTOMLEFT", 0, -4)
        flipFrame.note:SetPoint("RIGHT", -10, 0)
        -- What clicks do, always there (user, 2026-12-29)
        flipFrame.legend = UI.Text(flipFrame, "small", "muted")
        flipFrame.legend:SetText(addon:ClickLegendText({ { "click", "twice: buy" }, { "shift", ": search" } }))
        flipFrame.kinds = {}
        for i, k in ipairs(FLIP_KINDS) do
            local chip = UI.Chip(flipFrame, "", function()
                flipKind, flipTop = k[1], 0
                ShowFlips()
            end)
            flipFrame.kinds[i] = chip
        end
        flipFrame.rows = {}
        for i = 1, FLIP_ROWS do
            local row = CreateFrame("Button", nil, flipFrame)
            row:SetHeight(FLIP_ROW_HEIGHT)
            row:SetPoint("TOPLEFT", 10, -44 - (i - 1) * FLIP_ROW_HEIGHT)
            row:SetPoint("RIGHT", -10, 0)
            row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
            row.name = UI.Text(row, "small", "text")
            row.name:SetPoint("LEFT", 0, 0)
            -- How many: its own column, as a long name cut it off (user,
            -- 2026-12-29: "qty is an important field")
            row.qty = UI.Text(row, "small", "text", "RIGHT")
            row.qty:SetPoint("RIGHT", -112, 0)
            row.name:SetPoint("RIGHT", row.qty, "LEFT", -6, 0)
            row.gain = UI.Text(row, "small", "profit", "RIGHT")
            row.gain:SetPoint("RIGHT", -38, 0)
            row.roi = UI.Text(row, "small", "muted", "RIGHT")
            row.roi:SetPoint("RIGHT", 0, 0)
            -- Shift-click: into the AH search, or chat, like a bag item
            -- (user, 2026-11-26: "shift click the item in the list here to
            -- bring it up in the AH search")
            row:SetScript("OnClick", function(self)
                if not self.entry then return end
                if IsShiftKeyDown() and addon:ShiftClickItem(self.entry.itemID) then return end
                ClickFlip(self.entry)
            end)
            local function DrawHover(self)
                if not self.entry then return end
                local e = self.entry
                GameTooltip:SetOwner(self, UI.TooltipSide(self))
                GameTooltip:SetItemByID(e.itemID)
                GameTooltip:AddLine(" ")
                if e.exit then
                    local search = e.exit == "ah" and FlipIsCommodity(e.itemID)
                    if e.exit == "ah" then
                        addon:AddNeutralFlipLines(GameTooltip, e)
                    else
                        addon:AddDisenchantFlipLines(GameTooltip, e, flipMethod == "pages" and not e.counted)
                    end
                    addon:ClickHint(GameTooltip, search and "Click to search it and buy" or "Click twice to buy the cheapest")
                    if not search then addon:ShiftClickHint(GameTooltip, "Shift-click to search the AH for it") end
                    GameTooltip:Show()
                    UI.KeepHover(self, DrawHover)
                    return
                end
                GameTooltip:AddLine(string.format("%s%d on the AH under vendor price", e.counted and "About " or flipMethod == "pages" and "At least " or "", e.count), 1, 0.82, 0)
                GameTooltip:AddDoubleLine("Cheapest", addon:FormatMoney(e.low) .. " each", 0.8, 0.8, 0.8, 1, 1, 1)
                GameTooltip:AddDoubleLine("Vendor pays", addon:FormatMoney(e.sell) .. " each", 0.8, 0.8, 0.8, 1, 1, 1)
                GameTooltip:AddDoubleLine("Buy them all", addon:FormatMoney(e.cost), 0.8, 0.8, 0.8, 1, 1, 1)
                GameTooltip:AddDoubleLine("You make", addon:FormatMoney(e.gain), 0.8, 0.8, 0.8, 0.2, 1, 0.2)
                addon:ClickHint(GameTooltip, "Click twice to buy the cheapest")
                addon:ShiftClickHint(GameTooltip, "Shift-click to search the AH for it")
                GameTooltip:Show()
                UI.KeepHover(self, DrawHover)
            end
            row:SetScript("OnEnter", DrawHover)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            flipFrame.rows[i] = row
        end
    end
    local both = DisenchantsToo()
    local flips = addon.isForever and addon:Setting("neutralFlips") and neutralAH
    flipFrame.title:SetText((both or flips) and "BUY UNDER VALUE" or "BUY TO VENDOR")
    if flipRun then
        flipFrame.range:SetText("")
        flipFrame.legend:Hide()
        for _, chip in ipairs(flipFrame.kinds) do chip:Hide() end
        for _, row in ipairs(flipFrame.rows) do row.entry = nil row:Hide() end
        DrawLoading(flipFrame)
        flipFrame:SetScript("OnUpdate", DrawLoading)
        flipFrame:SetHeight(36 + math.ceil(flipFrame.note:GetStringHeight()))
        flipFrame:Show()
        if not GoldsmithDB.ui2.scanPanel then PlacePanel() end
        return
    end
    flipFrame:SetScript("OnUpdate", nil)
    -- Not what your gold no longer buys, after buying a few
    local total, cost, list, counts, all = 0, 0, {}, { all = 0 }, {}
    for _, e in ipairs(flipList) do
        if (e.low or 0) <= GetMoney() or flipBuy and flipBuy.entry == e then
            local kind = e.exit or "vendor"
            table.insert(all, e)
            counts.all, counts[kind] = counts.all + 1, (counts[kind] or 0) + 1
        end
    end
    -- Vendor rows only: the title says so, and they need no tag of their own
    -- (user, 2026-12-29: "should say buy to vendor?")
    local vendorOnly = counts.all > 0 and counts.vendor == counts.all
    if vendorOnly then flipFrame.title:SetText("BUY TO VENDOR") end
    local kind = counts[flipKind] and flipKind or "all"
    for _, e in ipairs(all) do
        if kind == "all" or (e.exit or "vendor") == kind then
            table.insert(list, e)
            total, cost = total + e.gain, cost + (e.cost or 0)
        end
    end
    if #list == 0 then
        flipFrame.note:SetText((flipDear > 0 or #flipList > 0) and "Nothing under value you have the gold for."
            or flips and "Nothing under value in the last scan."
            or both and "Nothing under vendor or disenchant value in the last scan."
            or "Nothing under vendor price in the last scan.")
    else
        -- What it all costs, and what your gold makes when it's short
        -- (user, 2026-11-29: "how much would that even cost to buy all
        -- those 80 items. i only have 1g92s")
        -- With its ROI (user, 2026-12-20)
        local roi = cost > 0 and string.format(" (%d%% ROI)", math.floor(total / cost * 100 + 0.5)) or ""
        local text = string.format("%d item%s, about %s to make\nBuying all costs %s%s", #list, #list == 1 and "" or "s",
            addon:FormatMoney(total), addon:FormatMoney(cost), roi)
        local money = GetMoney()
        if money < cost then
            text = text .. string.format("\nYour %s makes about %s", addon:FormatMoney(money), addon:FormatMoney(FlipGainFor(money, list)))
        end
        flipFrame.note:SetText(text)
    end
    -- More may come: a first scan's items aren't all known yet
    if learning and learning.left > 0 then
        flipFrame.note:SetText(string.format("%s\nStill checking %s items", flipFrame.note:GetText(), BreakUpLargeNumbers(learning.left)))
    end
    -- How old, counting up (user, 2026-12-29)
    if #list > 0 and flipTime and time() - flipTime >= FLIP_OLD then
        flipFrame.note:SetText(string.format("%s\n%s", flipFrame.note:GetText(), addon:Colorize(
            string.format("Scanned %d min ago, some may be gone", math.floor((time() - flipTime) / 60)), "warning")))
    end
    local need = addon:NeutralFlipsNeed()
    if need then flipFrame.note:SetText(flipFrame.note:GetText() .. "\n" .. need) end
    local top = 30 + math.ceil(flipFrame.note:GetStringHeight())
    -- The ways out in the list, when there's more than one
    local before
    for i, k in ipairs(FLIP_KINDS) do
        local chip, n = flipFrame.kinds[i], counts[k[1]]
        local show = n ~= nil and counts.all > 0 and counts.all ~= (counts.vendor or counts.disenchant or counts.ah)
        chip:SetShown(show)
        if show then
            chip:SetText(k[2] .. " " .. n)
            chip:SetSize(chip.label:GetStringWidth() + 14, 18)
            chip:SetSelected(kind == k[1])
            chip:ClearAllPoints()
            if before then chip:SetPoint("LEFT", before, "RIGHT", 4, 0) else chip:SetPoint("TOPLEFT", 10, -top) end
            before = chip
        end
    end
    if before then top = top + 23 end
    local shown = math.min(#list, FLIP_ROWS)
    flipTop = math.max(0, math.min(flipTop, #list - shown))
    flipFrame.range:SetText(#list > shown and string.format("%d-%d of %d", flipTop + 1, flipTop + shown, #list) or "")
    for i, row in ipairs(flipFrame.rows) do
        local e = list[i + flipTop]
        row.entry, row.itemID = e, e and e.itemID
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 10, -top - (i - 1) * FLIP_ROW_HEIGHT)
        row:SetPoint("RIGHT", -10, 0)
        if e then
            row.name:SetText((FLIP_TAGS[e.exit] or not vendorOnly and "|cffc8a050V|r " or "") .. FlipName(e))
            row.qty:SetText((e.counted and "~x" or "x") .. e.count)
            row.gain:SetText(FlipRowText(e))
            local roi = FlipROI(e)
            row.roi:SetText(roi)
            -- "Buy 1g 15s" has no ROI beside it: use that room, clear of the quantity
            row.gain:SetPoint("RIGHT", roi == "" and 0 or -38, 0)
            row:Show()
        else
            row:Hide()
        end
    end
    flipFrame.legend:SetShown(shown > 0)
    flipFrame.legend:SetPoint("TOPLEFT", 10, -top - shown * FLIP_ROW_HEIGHT - 4)
    flipFrame:SetHeight(top + 6 + shown * FLIP_ROW_HEIGHT + (shown > 0 and 18 or 0))
    flipFrame:Show()
    if not GoldsmithDB.ui2.scanPanel then PlacePanel() end
end

-- flipMin: what an item must make each to be listed (Settings; user,
-- 2026-11-05). quiet: the list redrawn for a new minimum, nothing to announce
local AH_OVER_SURE = 1.25
local SetFlips
local flipLots
-- In the background after a scan, so nothing of the list changes until it's
-- all worked out: that's the function it returns
local function RankFlips(listings, quiet, lots)
    local flipList, dear = {}, 0
    local function DropFlip(e)
        for i, other in ipairs(flipList) do
            if other == e then table.remove(flipList, i) return end
        end
    end
    local money = GetMoney()
    local function Fits(e)
        if FitGold(e, money, lots and lots[e.itemID]) then return true end
        dear = dear + 1
        return false
    end
    local minimum = addon:Setting("flipMin") or 0
    for itemID, rows in pairs(addon:Setting("flipVendor") ~= false and listings or {}) do
        addon:Yield()
        local sell = SellPrice(itemID)
        if sell and sell > 0 then
            local e
            for _, r in ipairs(rows) do
                local bid = bidOnly[itemID] and math.floor(r[1] + 0.5) == math.floor(bidOnly[itemID] + 0.5)
                if r[1] < sell and sell - r[1] >= minimum and not bid then
                    e = e or { itemID = itemID, sell = sell, count = 0, cost = 0, gain = 0, low = r[1], key = r[3], lots = {} }
                    table.insert(e.lots, { r[1], r[2] })
                    e.count = e.count + r[2]
                    e.cost = e.cost + r[1] * r[2]
                    e.gain = e.gain + (sell - r[1]) * r[2]
                    if r[1] < e.low then e.low, e.key = r[1], r[3] end
                    if r[3] then e.variants = e.variants or {}; table.insert(e.variants, { r[3], r[1] }) end
                end
            end
            if e then
                e.cost, e.gain = math.floor(e.cost + 0.5), math.floor(e.gain + 0.5)
                if Fits(e) then table.insert(flipList, e) end
            end
        end
    end
    -- Gear under its disenchant value (DisenchantBuy.lua): one row an item,
    -- for whichever makes more
    local have = {}
    for _, e in ipairs(flipList) do have[e.itemID] = e end
    local rows, over = addon:DisenchantFlips(listings, bidOnly)
    dear = dear + (over or 0)
    for _, e in ipairs(rows) do
        local vendor = have[e.itemID]
        if Fits(e) and (not vendor or vendor.gain < e.gain) then
            if vendor then DropFlip(vendor) end
            table.insert(flipList, e)
        end
    end
    -- Worth more at your own AH (NeutralFlips.lua): only when that beats a
    -- vendor or disenchanting by a quarter, as those are surer
    have = {}
    for _, e in ipairs(flipList) do have[e.itemID] = e end
    rows, over = addon:NeutralFlips(listings, bidOnly)
    dear = dear + (over or 0)
    for _, e in ipairs(rows) do
        local sure = have[e.itemID]
        if Fits(e) and (not sure or e.gain >= sure.gain * AH_OVER_SURE) then
            if sure then DropFlip(sure) end
            table.insert(flipList, e)
        end
    end
    table.sort(flipList, function(a, b) return a.gain > b.gain end)
    -- A row's variants, cheapest first: the AH searches each on its own
    for _, e in ipairs(flipList) do
        if e.variants then
            table.sort(e.variants, function(a, b) return a[2] < b[2] end)
            e.keys, e.keyAt = {}, 1
            local seen = {}
            for _, v in ipairs(e.variants) do
                local id = (v[1].itemLevel or 0) .. ":" .. (v[1].itemSuffix or 0)
                if not seen[id] then seen[id] = true; table.insert(e.keys, v[1]) end
            end
            e.key, e.variants = e.keys[1], nil
        end
    end
    local total, counted = 0, flipCounted[listings]
    for _, e in ipairs(flipList) do
        total = total + e.gain
        e.counted = counted and counted[e.itemID]
    end
    return function() SetFlips(flipList, dear, listings, lots, quiet, total) end
end

SetFlips = function(list, dear, listings, lots, quiet, total)
    flipList, flipDear, flipListings, flipLots, flipBuy = list, dear, listings, lots, nil
    if not quiet then
        flipTop = 0
        flipTime = time()
        -- Its age, each minute. The first time adds a line and the last one
        -- takes the list away: not under your mouse, nor in a purchase.
        local mine, said = flipTime, false
        local function Redraw()
            if flipTime ~= mine then return end
            local old = time() - mine
            if flipRun or flipBuy or (not said or old > FLIP_FRESH) and flipFrame and flipFrame:IsShown() and flipFrame:IsMouseOver() then
                C_Timer.After(1, Redraw)
                return
            end
            said = true
            ShowFlips()
            if flipTime == mine then C_Timer.After(60 - old % 60, Redraw) end
        end
        C_Timer.After(FLIP_OLD, Redraw)
    end
    if #flipList > 0 and not quiet then
        addon:Notify("info", addon:Setting("neutralFlips") and neutralAH and "Goldsmith: %d item%s on the AH under value, about %s to make."
            or DisenchantsToo() and "Goldsmith: %d item%s on the AH under vendor or disenchant value, about %s to make."
            or "Goldsmith: %d item%s on the AH under vendor price, about %s to make.", #flipList, #flipList == 1 and "" or "s", addon:FormatMoney(total))
    end
    ShowFlips()
end

function addon:RefreshFlips()
    if not ListWanted() then ShowFlips() return end
    if flipListings and not flipRun then RankFlips(flipListings, true, flipLots)() end
end

-- The items' details, which the vendor prices come from. The game answers
-- about a hundred a second: 6,100 asked for at once lagged it, and 4,334
-- were still missing when the list was drawn, so good rows were left out (1
-- item listed, then 28; user, 2026-12-28). Now a few are out at a time,
-- gear first; the list shows after FIRST_WAIT with what's known, and the
-- rest comes in behind it. Seen once, an item is never asked for again
-- (SeenItem). One the game doesn't answer for in ASK_TRIES is left for the
-- next session.
local OUT_MOST, ASK_STEP, ASK_EACH = 40, 0.1, 10
local ASK_WAIT, ASK_TRIES = 6, 2
local FIRST_WAIT, RELIST = 4, 10
local flipTries = {}
local function LoadDetails(listings, mine, done, more)
    local ids, gear, rest, i = addon:Keys(listings), {}, {}, 0
    local learn = { at = 0, out = {}, asked = {}, left = 0, sent = 0, items = #ids, started = GetTime() }
    learning = learn
    local shown, lastList, got = false, GetTime(), 0
    local function Show()
        shown, lastList, got = true, GetTime(), 0
        done(learn)
    end
    local function Step()
        if learning ~= learn then return end
        local now = GetTime()
        local out = 0
        for id, when in pairs(learn.out) do
            if addon:SeenItem(id) then
                learn.out[id], got, learn.left = nil, got + 1, learn.left - 1
            elseif now - when > ASK_WAIT then
                learn.out[id] = nil
                if flipTries[id] < ASK_TRIES then
                    learn.ids[#learn.ids + 1] = id
                else
                    learn.left = learn.left - 1
                end
            else
                out = out + 1
            end
        end
        local asked = 0
        while not InCombatLockdown() and learn.at < #learn.ids and out < OUT_MOST and asked < ASK_EACH do
            learn.at = learn.at + 1
            local id = learn.ids[learn.at]
            if addon:SeenItem(id) then -- answered late, after ASK_WAIT
                got, learn.left = got + 1, learn.left - 1
            else
                flipTries[id] = (flipTries[id] or 0) + 1
                learn.out[id], learn.asked[id] = now, true
                out, asked, learn.sent = out + 1, asked + 1, learn.sent + 1
                if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
            end
        end
        if out == 0 and learn.at >= #learn.ids then
            learning, learn.left = nil, 0
            if shown then more(true) else Show() end
            return
        end
        if not shown then
            if now - learn.started >= FIRST_WAIT then Show() end
        elseif got > 0 and now - lastList >= RELIST then
            lastList, got = now, 0
            more()
        end
        C_Timer.After(ASK_STEP, Step)
    end
    -- What isn't known yet, a little a frame
    local function Sort()
        if learning ~= learn then return end
        local started = debugprofilestop()
        while i < #ids and debugprofilestop() - started < FRAME_MS do
            i = i + 1
            local id = ids[i]
            if (flipTries[id] or 0) < ASK_TRIES and not addon:SeenItem(id) then
                local list = addon:IsGear(id) and gear or rest
                list[#list + 1] = id
            end
        end
        if i < #ids then C_Timer.After(0, Sort) return end
        for _, id in ipairs(rest) do gear[#gear + 1] = id end
        learn.ids, learn.left = gear, #gear
        Step()
    end
    Sort()
end

-- True while the list is worked out
function addon:FlipsLoading() return flipRun ~= nil end
-- Asked for by the list: Buy next doesn't plan again for each of these
-- (Shop.lua), but once after
function addon:FlipsAskedFor(itemID) return learning ~= nil and learning.asked[itemID] == true end

-- Lists what a scan found, a little a frame, with "Loading" in the box
-- meanwhile (user, 2026-12-28). books, lots: what a full scan read already,
-- so its 290,000 auctions aren't read twice; for a page scan, its results.
function addon:FindVendorFlips(method, books, lots)
    if not ListWanted() then
        -- Nothing left of an older scan either
        flipRun, flipBuy, learning, flipTime, flipListings = nil, nil, nil, nil, nil
        wipe(flipList)
        ShowFlips()
        return
    end
    if method ~= "full" then lots = nil end -- a full scan that paged instead
    flipMethod = method
    local mine = {}
    flipRun, flipBuy, learning = mine, nil, nil
    if method == "full" then addon:WatchFrames("full scan") end
    ShowFlips()
    local listings = {}
    -- quiet: the same scan's list again, with the items that came in since
    local function List(quiet, learn, done)
        local finish
        addon:RunWork(function() finish = RankFlips(listings, quiet, lots) end, nil, function(work)
            if quiet then
                -- Not under your mouse, nor in the middle of a purchase
                if flipRun or flipListings ~= listings then return end
                local function Swap()
                    if flipRun or flipListings ~= listings or not finish then return end
                    if flipBuy or flipFrame and flipFrame:IsShown() and flipFrame:IsMouseOver() then
                        C_Timer.After(1, Swap)
                        return
                    end
                    finish()
                end
                Swap()
            else
                if flipRun ~= mine then return end
                flipRun = nil
                -- How long it took, to look at later
                GoldsmithDB.flipTiming = { time = time(), method = method, ms = math.floor(work.totalMs + 0.5),
                    longest = math.floor(work.longestMs + 0.5), frames = work.frames, items = learn.items,
                    asked = learn.sent, missing = learn.left, waited = math.floor(GetTime() - learn.started + 0.5) }
                if finish then finish() else ShowFlips() end
            end
            if done then done() end
        end, "buy list", true)
    end
    local function Rank()
        if flipRun ~= mine then return end
        if method == "full" then flipFull = { listings = listings, lots = lots, time = time(), neutral = neutralAH } end
        LoadDetails(listings, mine, function(learn)
            List(nil, learn, function() if not learning and addon.ShopItemsLoaded then addon:ShopItemsLoaded() end end)
        end, function(last)
            if last and GoldsmithDB.flipTiming then GoldsmithDB.flipTiming.allAt = time() end
            if last and addon.ShopItemsLoaded then addon:ShopItemsLoaded() end
            if flipListings == listings then List(true) end
        end)
    end
    -- A quick scan sees only each item's cheapest price: a second scan took
    -- the list from 82g to 8g (user's screen, 2026-12-29). So the
    -- full scan's listings stay, less those under the cheapest price now
    -- (sold), plus one at that price when it's new. One sold had dropped
    -- all 202 of Hillman's Shoulders (user's screen, 2026-12-29).
    local function KeepCounts()
        local full = flipFull
        if not full or full.neutral ~= neutralAH or time() - full.time > FLIP_FRESH then
            flipFull = nil
            Rank()
            return
        end
        local ids, i, counted, kept = addon:Keys(listings), 0, {}, {}
        local function Lowest(rows)
            local low = math.huge
            for _, r in ipairs(rows) do if r[1] < low then low = r[1] end end
            return math.floor(low + 0.5)
        end
        local function Step()
            if flipRun ~= mine then return end
            local started = debugprofilestop()
            while i < #ids and debugprofilestop() - started < FRAME_MS do
                i = i + 1
                local id = ids[i]
                local rows = full.listings[id]
                if rows then
                    local now, was, left = Lowest(listings[id]), Lowest(rows), rows
                    if now ~= was then
                        left = {}
                        for _, r in ipairs(rows) do
                            if math.floor(r[1] + 0.5) >= now then left[#left + 1] = r end
                        end
                        if #left > 0 and Lowest(left) > now then table.insert(left, 1, { now, 1 }) end
                    end
                    if #left > 0 then
                        listings[id], counted[id] = left, true
                        kept[id] = full.lots and full.lots[id]
                    end
                end
            end
            if i < #ids then C_Timer.After(0, Step) return end
            flipCounted[listings], lots = counted, kept
            Rank()
        end
        Step()
    end
    local api = C_AuctionHouse
    -- The box is drawn first: the game hands over 7,500 results in one go
    C_Timer.After(0, function()
        if flipRun ~= mine then return end
        if method == "full" and books then
            local ids, i = addon:Keys(books), 0
            local function Step()
                if flipRun ~= mine then return end
                local started = debugprofilestop()
                while i < #ids and debugprofilestop() - started < FRAME_MS do
                    i = i + 1
                    local rows = {}
                    for unit, qty in pairs(books[ids[i]]) do rows[#rows + 1] = { unit, qty } end
                    listings[ids[i]] = rows
                end
                if i < #ids then C_Timer.After(0, Step) else Rank() end
            end
            Step()
        elseif method == "full" then
            local ok, num = pcall(api.GetNumReplicateItems)
            if not ok or type(num) ~= "number" then flipRun = nil ShowFlips() return end
            local i = 0
            local function Step()
                if flipRun ~= mine then return end
                local started = debugprofilestop()
                while i < num do
                    local okI, _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID =
                        pcall(api.GetReplicateItemInfo, i)
                    i = i + 1
                    if okI and itemID and type(buyout) == "number" and buyout > 0 and type(count) == "number" and count > 0 then
                        listings[itemID] = listings[itemID] or {}
                        count = addon:ReplicateUnits(count, itemID)
                        table.insert(listings[itemID], { buyout / count, count })
                    end
                    if debugprofilestop() - started > 6 then break end
                end
                if i < num then C_Timer.After(0, Step) else Rank() end
            end
            Step()
        else
            local ok, results = books ~= nil, books
            if not results then ok, results = pcall(api.GetBrowseResults) end
            results = ok and type(results) == "table" and results or {}
            local i = 0
            local function Step()
                if flipRun ~= mine then return end
                local started = debugprofilestop()
                while i < #results and debugprofilestop() - started < FRAME_MS do
                    i = i + 1
                    local r = results[i]
                    local key = r.itemKey
                    if key and key.itemID and (key.battlePetSpeciesID or 0) == 0 and type(r.minPrice) == "number" and r.minPrice > 0 then
                        listings[key.itemID] = listings[key.itemID] or {}
                        table.insert(listings[key.itemID], { r.minPrice, 1, key })
                    end
                end
                if i < #results then C_Timer.After(0, Step) else KeepCounts() end
            end
            Step()
        end
    end)
end

local flipEvents = CreateFrame("Frame")
flipEvents:RegisterEvent("AUCTION_HOUSE_SHOW")
flipEvents:RegisterEvent("AUCTION_HOUSE_CLOSED")
flipEvents:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED")
flipEvents:RegisterEvent("ITEM_SEARCH_RESULTS_ADDED")
flipEvents:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
flipEvents:SetScript("OnEvent", function(_, event, key)
    if event == "AUCTION_HOUSE_CLOSED" then
        flipBuy = nil
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        -- A row's variants, looked up by name (LookUpVariants)
        if flipBuy and flipBuy.lookup then VariantsFound(flipBuy) end
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
        FlipResults(key)
    else
        C_Timer.After(0.2, function() if flipMethod then ShowFlips() end end)
    end
end)
