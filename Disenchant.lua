local addon = _G.Goldsmith or {}

-- Your disenchants (Forever): a log of each, what it cost, and what
-- Goldsmith learns from them.
--
-- GoldsmithDB.disenchant = {
--   log = { { time, char, itemID, cost (copper, nil: looted), crafted, mats =
--     { [itemID] = qty } } }, the newest LOG_KEPT
--   used = { [ledger id] = how many of that purchase were disenchanted }
--   usedCrafts = { ["char:time"] = the same for a craft }
--   learned = { [itemID] = { level } or { odds, count } } see Learn
--   refused = { [itemID] = true }: the game won't disenchant it
--   weapons = { [level row] = { fit = { [itemID] = true }, odd = { same } } }
-- }
-- What you paid: the oldest purchase of that item (any character: they mail
-- them over) in the last COST_DAYS not used up yet, else the oldest craft of
-- it. Its cost is shared over the materials by AH value, like a box you
-- crafted (Gathered.lua box entries, marked salvage = "disenchant"), so
-- selling them counts it. Looted items are logged with no cost.

local DISENCHANT_SPELL = 13262
local LOG_KEPT = 3000
local COST_DAYS = 60
local LOOT_GRACE = 3
local CAST_LIMIT = 10 -- seconds a cast can take before its loot
-- A cast this young isn't the one a loot window or message belongs to: the
-- last one's can come just as the next starts
local MIN_CAST = 1
local CAST_KEPT = 20 -- seconds a cast is remembered, logged or not

function addon:DisenchantDB()
    local db = GoldsmithDB.disenchant
    if not db then
        db = {}
        GoldsmithDB.disenchant = db
    end
    db.log, db.used, db.usedCrafts = db.log or {}, db.used or {}, db.usedCrafts or {}
    db.learned, db.refused, db.weapons = db.learned or {}, db.refused or {}, db.weapons or {}
    -- The lab build's log, moved here
    local lab = GoldsmithDB.lab
    if lab and lab.deLog then
        for _, d in ipairs(lab.deLog) do table.insert(db.log, d) end
        table.sort(db.log, function(a, b) return (a.time or 0) < (b.time or 0) end)
        for id, n in pairs(lab.deUsed or {}) do db.used[id] = (db.used[id] or 0) + n end
        for key, n in pairs(lab.deUsedCrafts or {}) do db.usedCrafts[key] = (db.usedCrafts[key] or 0) + n end
        lab.deLog, lab.deUsed, lab.deUsedCrafts = nil, nil, nil
        -- And what you'd picked on its tab
        GoldsmithDB.settings = GoldsmithDB.settings or {}
        local s = GoldsmithDB.settings
        if s.salvager == nil then s.salvager = lab.salvager end
        -- The lab's Booty Bay list was used: on in the buy list too
        if s.neutralFlips == nil and lab.betweenAH then s.neutralFlips = true end
        for id in pairs(lab.deKeep or {}) do addon:SetKept(id, C_Item.GetItemNameByID(id) or ("item " .. id), true) end
        db.salvagerSaid = db.salvagerSaid or lab.salvagerSaid
        if lab.deHeld then
            db.held = db.held or {}
            for key, rec in pairs(lab.deHeld) do
                db.held[key] = db.held[key] or { bank = rec.bank, bankTime = rec.bankTime, mail = rec.mail,
                    mailTime = rec.mailTime, sent = rec.sent }
            end
        end
        if s.disenchantEverywhere == nil and lab.deBuyHere then s.disenchantEverywhere = false end
        if s.disenchantEach == nil then s.disenchantEach = lab.deMinEach end
        if s.disenchantReturn == nil then s.disenchantReturn = lab.deReturn or 5 end
        GoldsmithDB.dealBuys = GoldsmithDB.dealBuys or GoldsmithDB.labBoughtFor
        GoldsmithDB.labBoughtFor = nil
    end
    return db
end

---------------------------------------------------------------------------
-- What it cost
---------------------------------------------------------------------------

-- Copper for one, and true when you crafted it. Uses that one up.
local function PaidFor(itemID)
    local db = addon:DisenchantDB()
    local since = time() - COST_DAYS * 86400
    for _, e in ipairs(addon.ledger:getAll()) do
        if e.type == "COST" and e.kind == "PURCHASE" and e.itemID == itemID and (e.timestamp or 0) >= since
            and (e.quantity or 0) > 0 and (db.used[e.id] or 0) < e.quantity and addon:EntrySameSide(e) then
            db.used[e.id] = (db.used[e.id] or 0) + 1
            return e.totalCopper / e.quantity
        end
    end
    for _, lot in ipairs(GoldsmithDB.craftLots and GoldsmithDB.craftLots[itemID] or {}) do
        if lot.unitCost and (lot.qty or 0) > 0 and (lot.time or 0) >= since and (not lot.char or addon:SameSide(lot.char)) then
            local key = (lot.char or "") .. ":" .. lot.time
            local used = db.usedCrafts[key] or 0
            if used < lot.qty then
                db.usedCrafts[key] = used + 1
                return lot.unitCost, true
            end
        end
    end
end

-- Every material from one item's disenchants that day shares their cost by
-- value, so each carries the same margin. Otherwise a disenchant's cost goes
-- to what that one roll gave, and dust reads as a loss while the essences
-- from the same shoulders read as a big win (user, 2026-12-01). A gathered
-- entry is a day per character and source item, so that's the pool.
local function PoolCost(ref)
    local list, cost, value = {}, 0, 0
    for _, e in ipairs(GoldsmithDB.gathered or {}) do
        if e.box == ref.box and e.day == ref.day and e.character == ref.character and e.realm == ref.realm
            and e.salvage == "disenchant" and (e.costQty or 0) > 0 and (e.qty or 0) > 0 then
            -- Only the part from disenchants you paid for
            local v = (e.value or 0) * math.min(e.costQty, e.qty) / e.qty
            table.insert(list, { e = e, v = v })
            cost, value = cost + (e.cost or 0), value + v
        end
    end
    if value <= 0 then return end
    for _, x in ipairs(list) do x.e.cost = cost * x.v / value end
end

---------------------------------------------------------------------------
-- What it teaches (user, 2026-12-27). Only what the table can't give: one
-- result it says is impossible proves it wrong. Never the odds: a 5% shard
-- comes 0 to 3 times in 20, so a lucky roll would raise what to pay.
---------------------------------------------------------------------------

local function Gives(odds, mats)
    for id in pairs(mats) do
        local found = false
        for _, o in ipairs(odds or {}) do if o[1] == id then found = true end end
        if not found then return false end
    end
    return true
end

-- What this item has given, over every disenchant of it in the log
local function Seen(itemID)
    local mats, n = {}, 0
    for _, d in ipairs(addon:DisenchantDB().log) do
        if d.itemID == itemID and d.mats then
            n = n + 1
            for id, qty in pairs(d.mats) do
                local m = mats[id] or { times = 0, least = qty, most = qty }
                mats[id] = m
                m.times, m.least, m.most = m.times + 1, math.min(m.least, qty), math.max(m.most, qty)
            end
        end
    end
    return mats, n
end

-- Its results don't fit: the nearest level whose results do, for gear of its
-- quality and kind ({ level }), else just what it gave ({ odds, count })
local function Relearn(itemID)
    local db = addon:DisenchantDB()
    local mats, n = Seen(itemID)
    if n == 0 then return end
    local classID = select(6, C_Item.GetItemInfoInstant(itemID))
    local _, _, quality, itemLevel = C_Item.GetItemInfo(itemID)
    if quality and itemLevel and (classID == 2 or classID == 4) then
        for gap = 0, 90 do
            for _, level in ipairs({ itemLevel - gap, itemLevel + gap }) do
                local odds = level > 0 and addon:DisenchantOdds(level, quality, classID == 2)
                if odds and Gives(odds, mats) then
                    db.learned[itemID] = { level = level }
                    return
                end
            end
        end
    end
    local odds = {}
    for id, m in pairs(mats) do table.insert(odds, { id, m.times / n, m.least, m.most }) end
    table.sort(odds, function(a, b) return a[2] > b[2] end)
    db.learned[itemID] = { odds = odds, count = n }
end

-- A low green weapon's level row is proven once WEAPONS_NEEDED different
-- ones gave the essence the table says, and more fit than don't. Essence
-- only: rows next to each other share their dust.
local WEAPONS_NEEDED = 2
local function Count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end
function addon:DisenchantWeaponsProven(row)
    local w = addon:DisenchantDB().weapons[row]
    if not w then return false end
    local fit = Count(w.fit)
    return fit >= WEAPONS_NEEDED and fit > Count(w.odd)
end

-- Only from a disenchant whose loot window named the item
local function Learn(itemID, mats)
    local db = addon:DisenchantDB()
    db.refused[itemID] = nil
    local odds, waiting = addon:ItemDisenchantOdds(itemID)
    if not odds and waiting then return end -- the item isn't loaded
    local learned = db.learned[itemID]
    if learned and learned.odds then return Relearn(itemID) end -- more of them: better odds
    local fits = odds ~= nil and Gives(odds, mats)
    local row = not learned and addon:LowWeaponRow(itemID)
    if row then
        local w = db.weapons[row] or { fit = {}, odd = {} }
        db.weapons[row] = w
        if not fits then
            w.fit[itemID], w.odd[itemID] = nil, true
        elseif mats[odds[2][1]] then
            w.fit[itemID] = true
        end
    end
    if not fits then Relearn(itemID) end
end

function addon:DisenchantRefused(itemID)
    if itemID then addon:DisenchantDB().refused[itemID] = true end
end

---------------------------------------------------------------------------
-- The log
---------------------------------------------------------------------------

-- Disenchants not logged yet, oldest first, by the game's cast id:
-- { guid, start, done (GetTime), bags = { [itemID] = count } at the start,
--   item (the one locked for it), source (the loot window's), mats, chat,
--   logged }
local casts = {}

local function BagCounts()
    local counts = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1) end
        end
    end
    return counts
end

-- The item this loot came from: the loot's source
local function LootSourceItem()
    for slot = 1, GetNumLootItems() or 0 do
        local guid = GetLootSourceInfo and GetLootSourceInfo(slot)
        if type(guid) == "string" and not (issecretvalue and issecretvalue(guid)) and guid:find("^Item%-")
            and C_Item.GetItemIDByGUID then
            local ok, id = pcall(C_Item.GetItemIDByGUID, guid)
            if ok and type(id) == "number" then return id end
        end
    end
end

-- Else the one gone from your bags since the cast started
local function GoneFromBags(before)
    if not before then return nil end
    local now = BagCounts()
    for id, n in pairs(before) do
        if (now[id] or 0) < n and addon:ItemDisenchantOdds(id) then return id end
    end
end

-- The item a disenchant is cast on is locked in your bags while it casts:
-- that one, when it's the only locked item that disenchants
local function LockedItem()
    local found
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and info.isLocked and addon:ItemDisenchantOdds(info.itemID) then
                if found and found ~= info.itemID then return nil end
                found = info.itemID
            end
        end
    end
    return found
end

-- A session: from a disenchant's start until QUIET s after the last one.
-- What isn't needed to keep disenchanting (the window, stock, the plan
-- screen) waits until it's over, done once (user, 2026-11-29)
local QUIET = 8
local last, waiting, checking = nil, {}, false
function addon:Disenchanting()
    return last ~= nil and GetTime() - last < QUIET
end
local function SessionCheck()
    if addon:Disenchanting() then
        C_Timer.After(QUIET - (GetTime() - last) + 0.1, SessionCheck)
        return
    end
    checking = false
    local list = waiting
    waiting = {}
    for _, fn in pairs(list) do fn() end
end
local function SessionStart()
    last = GetTime()
    if not checking then
        checking = true
        C_Timer.After(QUIET + 0.1, SessionCheck)
    end
end
-- fn held until the session is over (once per key): true. False when none is on.
function addon:AfterDisenchanting(key, fn)
    if not addon:Disenchanting() then return false end
    waiting[key] = fn
    return true
end

-- What the loot window holds: mats, loot. Nil while a slot isn't readable
-- yet (LOOT_OPENED follows LOOT_READY: looked at again then) or it's empty
local function ReadLoot()
    local n = GetNumLootItems() or 0
    if n == 0 then return nil end
    local mats, loot = {}, {}
    for slot = 1, n do
        local link = GetLootSlotLink(slot)
        local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
        local qty = select(3, GetLootSlotInfo(slot))
        if not id or type(qty) ~= "number" or qty <= 0 then return nil end
        mats[id] = (mats[id] or 0) + qty
        table.insert(loot, { itemID = id, qty = qty, link = link })
    end
    return mats, loot
end

local function Log(itemID, mats, loot, sure)
    local cost, crafted
    if itemID then cost, crafted = PaidFor(itemID) end
    local log = addon:DisenchantDB().log
    table.insert(log, { time = time(), char = addon:CharKey(), itemID = itemID,
        cost = cost and math.floor(cost + 0.5), crafted = crafted or nil, mats = mats })
    while #log > LOG_KEPT do table.remove(log, 1) end
    if itemID and sure then Learn(itemID, mats) end
    -- Paid for: the materials carry its cost, shared by AH value
    if cost then
        local total, qtyAll, entries = 0, 0, {}
        for _, l in ipairs(loot) do
            local _, e = addon:RecordGathered(l.itemID, l.qty, l.link, itemID)
            if e then
                local value = (addon:GetMarketPrice(l.itemID) or 0) * l.qty
                total, qtyAll = total + value, qtyAll + l.qty
                table.insert(entries, { e = e, qty = l.qty, value = value })
            end
        end
        for _, x in ipairs(entries) do
            local share = total > 0 and x.value / total or x.qty / qtyAll
            x.e.salvage = "disenchant"
            x.e.cost = (x.e.cost or 0) + cost * share
            x.e.costQty = (x.e.costQty or 0) + x.qty
        end
        if entries[1] then PoolCost(entries[1].e) end
    end
    local function Refresh() if addon.RefreshWindow then addon.RefreshWindow() end end
    if not addon:AfterDisenchanting("window", Refresh) then Refresh() end
end

-- Logged once. Which item: the loot window's source, else the one locked for
-- the cast, else the one gone from your bags since it started. It may still
-- be in your bags while the window is open, so they're looked at again for
-- up to 3 s. Logged either way, an item never found with no cost.
local function Finish(cast, mats, loot)
    if cast.logged then return end
    cast.logged = true
    local itemID = cast.source or cast.item or GoneFromBags(cast.bags)
    if itemID then return Log(itemID, mats, loot, cast.source ~= nil) end
    local tries = 0
    local function Again()
        tries = tries + 1
        local id = GoneFromBags(cast.bags)
        if id or tries >= 6 then return Log(id, mats, loot) end
        C_Timer.After(0.5, Again)
    end
    C_Timer.After(0.5, Again)
end

-- Each cast is followed by its id. A click while one casts is turned down, a
-- failed cast of its own; the next can start before this one's loot window;
-- the window can open before the cast is said to finish, be half-readable at
-- LOOT_READY, or be emptied by auto loot before it's read (its "You receive
-- loot" messages instead) (all 2026-11-29: 9 of ~57 were logged)
local function FindCast(guid)
    for _, c in ipairs(casts) do if c.guid == guid then return c end end
end

-- The oldest one a loot window or message can be for
local function LootingCast(now)
    for _, c in ipairs(casts) do
        if not c.logged and not c.mats and now - c.start >= MIN_CAST
            and ((c.done and now - c.done < LOOT_GRACE) or (not c.done and now - c.start < CAST_LIMIT)) then
            return c
        end
    end
end

local function NewCast(guid, now)
    for i = #casts, 1, -1 do
        if now - casts[i].start > CAST_KEPT then table.remove(casts, i) end
    end
    local c = { guid = guid, start = now, bags = BagCounts(), item = LockedItem() }
    table.insert(casts, c)
    SessionStart()
    return c
end

-- "You receive loot: [Soul Dust]x4."
local lootPatterns
local function ChatLoot(message)
    if type(message) ~= "string" or (issecretvalue and issecretvalue(message)) then return end
    if not lootPatterns then
        lootPatterns = {}
        for _, key in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF" }) do
            local s = _G[key]
            if type(s) == "string" then
                local p = s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
                table.insert(lootPatterns, "^" .. p .. "$")
            end
        end
    end
    for _, p in ipairs(lootPatterns) do
        local link, qty = message:match(p)
        local id = link and tonumber(link:match("item:(%d+)"))
        if id then return id, tonumber(qty) or 1, link end
    end
end

-- The item you point at when the game says it can't be disenchanted
local function PointedItem()
    if not (TooltipUtil and TooltipUtil.GetDisplayedItem and GameTooltip and GameTooltip:IsShown()) then return nil end
    local ok, _, _, id = pcall(TooltipUtil.GetDisplayedItem, GameTooltip)
    return ok and type(id) == "number" and id or nil
end

---------------------------------------------------------------------------
-- What they made
---------------------------------------------------------------------------

-- Since a time: { count, costed (ones you bought or crafted), cost, worth
-- (all materials at what they sell for today, after the cut), costedWorth,
-- mats = { [itemID] = qty } }
function addon:DisenchantResults(since)
    local r = { count = 0, costed = 0, cost = 0, worth = 0, costedWorth = 0, mats = {} }
    local each = {}
    for _, d in ipairs(addon:DisenchantDB().log) do
        if (d.time or 0) >= since then
            r.count = r.count + 1
            local worth = 0
            for id, qty in pairs(d.mats or {}) do
                r.mats[id] = (r.mats[id] or 0) + qty
                if not each[id] then
                    -- Slow sellers at full price: this is what you got, not
                    -- a bet on buying
                    local value, slow = addon:DisenchantMaterialValue(id)
                    each[id] = (value or 0) * (slow and 2 or 1)
                end
                worth = worth + each[id] * qty
            end
            r.worth = r.worth + worth
            if d.cost then
                r.costed, r.cost, r.costedWorth = r.costed + 1, r.cost + d.cost, r.costedWorth + worth
            end
        end
    end
    return r
end

-- How many of a sale's units came out of your disenchants: the lots its
-- cost came from (newest before the sale, the seller's own first, as
-- SellerCost picks them, else anyone's) that are disenchant materials
-- (gathered box entries marked salvage = "disenchant"). 0 when none.
-- The Items tab sells them as one "Disenchanting" row (Insights.lua).
-- Second value: units nothing you logged covers, from disenchants before
-- the log or missed by it (a disenchant material can't come from anywhere
-- else). Their cost is a guess: 11 Illusion Dust were costed at the 1g each
-- of the 2 logged from one bad roll, the sale counted as not disenchanted,
-- and the dust topped Losing money at -9g 25s (user, 2026-12-26).
local SELLER_DAYS = 7
function addon:DisenchantedUnits(e)
    if e.type ~= "REVENUE" or not e.item or (e.quantity or 0) <= 0 then return 0, 0 end
    local gathered = addon:GatheredIndex()[e.item]
    local any = false
    for _, g in ipairs(gathered or {}) do
        if g.salvage == "disenchant" then any = true break end
    end
    if not any then return 0, 0 end
    local before = e.timestamp or time()
    local realm = addon:RealmName()
    local seller = e.character and addon:CharKeyFor(e.character, e.realm or realm)
    local function Covered(own)
        local function Mine(x)
            return not own or (x.character ~= nil and addon:CharKeyFor(x.character, x.realm or realm) == seller)
        end
        local list = {}
        for _, p in ipairs(addon.ledger:index().purchases[e.item] or {}) do
            local t = p.timestamp or 0
            if (p.quantity or 0) > 0 and t <= before and (not own or t >= before - SELLER_DAYS * 86400)
                and (not e.itemID or p.itemID == e.itemID) and Mine(p) then
                list[#list + 1] = { time = t, qty = p.quantity }
            end
        end
        for _, g in ipairs(gathered) do
            if (g.qty or 0) > 0 and (g.time or 0) <= before and (not e.itemID or g.itemID == e.itemID) and Mine(g) then
                list[#list + 1] = { time = g.time or 0, qty = g.qty, de = g.salvage == "disenchant" }
            end
        end
        table.sort(list, function(a, b) return a.time > b.time end)
        local covered, de = 0, 0
        for _, a in ipairs(list) do
            local take = math.min(a.qty, e.quantity - covered)
            covered = covered + take
            if a.de then de = de + take end
            if covered >= e.quantity then return de, 0 end
        end
        if not own then return de, e.quantity - covered end
    end
    local de, unlogged = Covered(true)
    if not de then de, unlogged = Covered(false) end
    return de, unlogged
end

do
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "START", "SUCCEEDED", "INTERRUPTED", "FAILED" }) do
        events:RegisterUnitEvent("UNIT_SPELLCAST_" .. event, "player")
    end
    for _, event in ipairs({ "LOOT_READY", "LOOT_OPENED", "CHAT_MSG_LOOT", "UI_ERROR_MESSAGE" }) do
        events:RegisterEvent(event)
    end
    events:SetScript("OnEvent", function(_, event, a1, a2, spellID)
        if not addon.isForever or not GoldsmithDB then return end
        local now = GetTime()
        if event == "UNIT_SPELLCAST_START" then
            if spellID == DISENCHANT_SPELL and not FindCast(a2) then NewCast(a2, now) end
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            if spellID ~= DISENCHANT_SPELL then return end
            local c = FindCast(a2)
            if not c then
                -- Its start wasn't seen: it was casting for a while
                c = NewCast(a2, now)
                c.start = now - MIN_CAST
            end
            c.done = now
            c.item = c.item or LockedItem()
            C_Timer.After(LOOT_GRACE, function()
                if c.logged or not c.chat then return end
                local mats = {}
                for _, l in ipairs(c.chat) do mats[l.itemID] = (mats[l.itemID] or 0) + l.qty end
                Finish(c, mats, c.chat)
            end)
        elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
            local c = spellID == DISENCHANT_SPELL and FindCast(a2)
            if c and not c.done and not c.mats then c.logged = true end
        elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
            local c = LootingCast(now)
            if not c then return end
            local mats, loot = ReadLoot()
            if not mats then return end
            c.mats, c.source = mats, LootSourceItem()
            Finish(c, mats, loot)
        elseif event == "CHAT_MSG_LOOT" then
            local id, qty, link = ChatLoot(a1)
            local c = id and LootingCast(now)
            if not c then return end
            c.chat = c.chat or {}
            table.insert(c.chat, { itemID = id, qty = qty, link = link })
        elseif event == "UI_ERROR_MESSAGE" then
            local refused = SPELL_FAILED_CANT_BE_DISENCHANTED
            if refused and type(a2) == "string" and not (issecretvalue and issecretvalue(a2)) and a2 == refused then
                addon:DisenchantRefused(PointedItem())
            end
        end
    end)
end

_G.Goldsmith = addon
