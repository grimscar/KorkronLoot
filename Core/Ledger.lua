-- Kor'kron Loot: the guild loot ledger - every item ever handed out, kept forever and shared
-- with the guild so nobody's copy has gaps.
--
-- KorkronLootDB.ledger[guild].runs["Loot Master#runID"] = {
--     ml, id (= the run's start time), zone,
--     awards[n] = { t = time, i = itemID, w = winner, h = how, s = score } }
--
-- Every award is identified by its run and number, so the same award recorded by ten raiders
-- is still one entry. Sync over the guild channel (prefix KRLOOT):
--   GM^month:count:hash,...            what I have, per month
--   GF^name^month                      "name, please share that month"
--   GE^ml^runID^zone^n,t,i,w,h,s;...   ledger entries
-- An entry is never overwritten, except by the loot master who recorded it.
local _, KL = ...

local Ledger = {}
KL.Ledger = Ledger

local Comm = KL.Comm

local MANIFEST_INTERVAL = 120 -- seconds between our own manifest broadcasts
local RESEND_INTERVAL = 60    -- don't send the same month twice within this

-- goes up whenever the ledger changes, so work done on all of it is only redone then
Ledger.version = 0

local function Clean(s)
    return (string.gsub(tostring(s or ""), "[%^;,#]", ""))
end

function Ledger.GuildKey()
    local guild = IsInGuild() and GetGuildInfo("player")
    return guild or "-"
end

function Ledger.Book()
    local key = Ledger.GuildKey()
    local book = KL.db.ledger[key]
    if not book then
        book = { runs = {} }
        KL.db.ledger[key] = book
    end
    -- the first time we know our guild, fold in runs recorded before the ledger existed
    if not KL.db.ledgerImported and key ~= "-" then
        KL.db.ledgerImported = true
        Ledger.ImportHistory()
    end
    return book
end

function Ledger.RunKey(ml, id)
    return KL.NameKey(ml) .. "#" .. tostring(id)
end

-- the month a run belongs to, in UTC: the same answer on every guildmate's PC whatever their time
-- zone (local time put a run started late on the 31st in different months for different people,
-- and their ledgers then kept asking each other for it without ever agreeing)
local function Month(id)
    return date("!%Y-%m", tonumber(id) or 0)
end
Ledger.Month = Month

-- store one award; returns true if anything changed
function Ledger.Add(ml, id, zone, n, award, authoritative)
    ml, id, n = KL.NameKey(ml), tonumber(id), tonumber(n)
    if not ml or not id or not n or not award.i or not award.w then return false end
    local runs = Ledger.Book().runs
    local key = Ledger.RunKey(ml, id)
    local run = runs[key]
    if not run then
        run = { ml = ml, id = id, zone = zone, awards = {} }
        runs[key] = run
    end
    if (not run.zone or run.zone == "") and zone and zone ~= "" then
        run.zone = zone
        Ledger.version = Ledger.version + 1
    end
    local old = run.awards[n]
    if old and not authoritative then return false end
    if old and old.i == award.i and old.w == award.w and old.h == award.h then return false end
    run.awards[n] = { t = award.t, i = award.i, w = KL.NameKey(award.w), h = award.h, s = award.s }
    Ledger.version = Ledger.version + 1
    KL:Throttle("ledgerUpdated", 1, function() KL:Fire("LEDGER_UPDATED") end)
    return true
end

-- called for every award of the current session (loot master and raiders alike)
function Ledger.RecordSession(s, n)
    local a = s.awards[n]
    if not a or not a.winner then return end
    Ledger.Add(s.ml, s.id, s.instance or s.zone, n,
        { t = a.time, i = a.itemID, w = a.winner, h = a.how, s = a.score }, KL.IsMe(s.ml))
end

-- runs recorded before the ledger existed
function Ledger.ImportHistory()
    local sessions = {}
    for _, s in ipairs(KL.db.history) do sessions[#sessions + 1] = s end
    if KL.db.session then sessions[#sessions + 1] = KL.db.session end
    for _, s in ipairs(sessions) do
        for n in pairs(s.awards or {}) do Ledger.RecordSession(s, n) end
    end
end

-- reading -----------------------------------------------------------------------------------

-- every award as a flat list: { time, itemID, winner, how, score, zone, ml, runID }
function Ledger.Entries(since)
    local out = {}
    for _, run in pairs(Ledger.Book().runs) do
        for n, a in pairs(run.awards) do
            local t = a.t or run.id
            if not since or t >= since then
                out[#out + 1] = { time = t, itemID = a.i, winner = a.w, how = a.h, score = a.s, zone = run.zone, ml = run.ml, runID = run.id, n = n }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.time ~= b.time then return a.time > b.time end
        return a.n > b.n
    end)
    return out
end

function Ledger.RunCount()
    local n = 0
    for _ in pairs(Ledger.Book().runs) do n = n + 1 end
    return n
end

-- how many awards the ledger holds (without building the list)
function Ledger.Count()
    local n = 0
    for _, run in pairs(Ledger.Book().runs) do
        for _ in pairs(run.awards) do n = n + 1 end
    end
    return n
end

-- syncing -------------------------------------------------------------------------------------

local function Hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + string.byte(s, i)) % 4294967296 end
    return string.format("%08x", h)
end
Ledger.Hash = Hash

-- { [month] = { count, hash } }. Every guildmate's manifest is compared against it, so it's
-- remembered until the ledger changes (hashing a big ledger byte by byte isn't free).
local summaryCache = {}

function Ledger.Summary()
    local book = Ledger.Book()
    local c = summaryCache
    if c.book == book and c.version == Ledger.version then return c.summary end
    local keys = {}
    for key, run in pairs(book.runs) do
        local month = Month(run.id)
        keys[month] = keys[month] or {}
        for n in pairs(run.awards) do table.insert(keys[month], key .. ":" .. n) end
    end
    local summary = {}
    for month, list in pairs(keys) do
        table.sort(list)
        summary[month] = { count = #list, hash = Hash(table.concat(list, ",")) }
    end
    c.book, c.version, c.summary = book, Ledger.version, summary
    return summary
end

function Ledger.SendManifest()
    if not IsInGuild() or not KL.db.settings.shareLedger then return end
    KL:Throttle("ledgerManifest", MANIFEST_INTERVAL, function()
        local entries = {}
        for month, info in pairs(Ledger.Summary()) do
            entries[#entries + 1] = month .. ":" .. info.count .. ":" .. info.hash
        end
        table.sort(entries)
        if #entries == 0 then entries[1] = "-" end
        Comm:SendList("GM^", entries, ",", "BULK", "GUILD")
        -- what drops where travels with it (see Drops.lua)
        local drops = KL.Drops.ManifestEntries()
        if #drops > 0 then Comm:SendList("GDM^", drops, ";", "BULK", "GUILD") end
    end)
end

local wanted = {} -- month -> who to ask

Comm:RegisterHandler("GM", function(name, f)
    if not KL.db.settings.shareLedger then return end
    local mine = Ledger.Summary()
    local differs = false
    for entry in string.gmatch(f[2] or "", "[^,]+") do
        local month, count, hash = string.match(entry, "^([%d%-]+):(%d+):(%x+)$")
        if month then
            local m = mine[month]
            if not m or m.hash ~= hash then
                differs = true
                if tonumber(count) > 0 and not wanted[month] then wanted[month] = name end
            end
        end
    end
    if next(wanted) then
        KL:Debounce("ledgerFetch", 2 + math.random() * 3, function()
            for month, from in pairs(wanted) do
                Comm:Send("GF^" .. from .. "^" .. month, "NORMAL", "GUILD")
            end
            wipe(wanted)
        end)
    end
    -- they may lack what we have; let them compare against us too
    if differs then Ledger.SendManifest() end
end)

local lastSent = {}

function Ledger.SendMonth(month)
    if lastSent[month] and GetTime() - lastSent[month] < RESEND_INTERVAL then return end
    lastSent[month] = GetTime()
    for _, run in pairs(Ledger.Book().runs) do
        if Month(run.id) == month then
            local entries = {}
            for n, a in pairs(run.awards) do
                entries[#entries + 1] = table.concat({ n, a.t or "", a.i, Clean(a.w), Clean(a.h), a.s or "" }, ",")
            end
            table.sort(entries)
            if #entries > 0 then
                Comm:SendList(table.concat({ "GE", run.ml, run.id, Clean(run.zone) }, "^") .. "^", entries, ";", "BULK", "GUILD")
            end
        end
    end
end

Comm:RegisterHandler("GF", function(name, f)
    if not KL.db.settings.shareLedger or not KL.IsMe(f[2]) or not f[3] then return end
    Ledger.SendMonth(f[3])
end)

Comm:RegisterHandler("GE", function(name, f)
    if not KL.db.settings.shareLedger then return end
    local ml, id, zone = KL.NameKey(f[2]), tonumber(f[3]), f[4]
    if not ml or not id then return end
    -- the loot master who recorded a run is the authority on it
    local authoritative = KL.SameName(name, ml)
    for entry in string.gmatch(f[5] or "", "[^;]+") do
        local n, t, i, w, h, s = string.match(entry, "^(%d+),(%d*),(%d+),([^,]*),([^,]*),(%-?%d*)$")
        if n and w ~= "" then
            Ledger.Add(ml, id, zone, n, { t = tonumber(t), i = tonumber(i), w = w, h = h, s = tonumber(s) }, authoritative)
        end
    end
end)

-- stats for the tracker ---------------------------------------------------------------------

-- the main character when Kor'kron Roster knows one (so alts count towards their player).
-- cache (optional): a table that remembers the answers during one pass over many entries.
function Ledger.MainOf(name, cache)
    if cache and name and cache[name] then return cache[name] end
    local main = name
    local KR = _G.KorkronRoster
    if KR and KR.DB and KR.db and KR.NameKey then
        local ok, m = pcall(KR.DB.GetMember, KR.DB, KR.NameKey(name))
        main = (ok and m and m.main) or name
    end
    if cache and name then cache[name] = main end
    return main
end

-- { { name, total, SR, MS, OS, DE, last } } sorted by total (items kept, so DE doesn't count).
-- mains (optional): the MainOf cache to fill, so the caller can reuse it
function Ledger.Players(entries, byMain, mains)
    local byName, list = {}, {}
    mains = byMain and (mains or {}) or nil
    for _, e in ipairs(entries) do
        local name = byMain and Ledger.MainOf(e.winner, mains) or e.winner
        local p = byName[name]
        if not p then
            p = { name = name, total = 0, last = 0, SR = 0, MS = 0, OS = 0, DE = 0 }
            byName[name] = p
            list[#list + 1] = p
        end
        local kind = (e.how == "AUTO" and "SR") or e.how
        if p[kind] then p[kind] = p[kind] + 1 end
        if kind ~= "DE" then p.total = p.total + 1 end -- disenchanting isn't loot for yourself
        if e.time > p.last then p.last = e.time end
    end
    table.sort(list, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        return a.name < b.name
    end)
    return list
end
