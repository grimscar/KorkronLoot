local _, KL = ...

local Ledger = {}
KL.Ledger = Ledger

local Comm = KL.Comm

local MANIFEST_INTERVAL = 120
local RESEND_INTERVAL = 60
local MANIFEST_PARTS_WAIT = 10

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
    if not KL.db.ledgerImported and key ~= "-" then
        KL.db.ledgerImported = true
        Ledger.ImportHistory()
    end
    return book
end

function Ledger.RunKey(ml, id)
    return KL.NameKey(ml) .. "#" .. tostring(id)
end

local function Month(id)
    return date("!%Y-%m", tonumber(id) or 0)
end
Ledger.Month = Month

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

function Ledger.RecordSession(s, n)
    local a = s.awards[n]
    if not a or not a.winner then return end
    Ledger.Add(s.ml, s.id, s.instance or s.zone, n,
        { t = a.time, i = a.itemID, w = a.winner, h = a.how, s = a.score }, KL.IsMe(s.ml))
end

function Ledger.ImportHistory()
    local sessions = {}
    for _, s in ipairs(KL.db.history) do sessions[#sessions + 1] = s end
    if KL.db.session then sessions[#sessions + 1] = KL.db.session end
    for _, s in ipairs(sessions) do
        for n in pairs(s.awards or {}) do Ledger.RecordSession(s, n) end
    end
end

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

function Ledger.Count()
    local n = 0
    for _, run in pairs(Ledger.Book().runs) do
        for _ in pairs(run.awards) do n = n + 1 end
    end
    return n
end

local function Hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + string.byte(s, i)) % 4294967296 end
    return string.format("%08x", h)
end
Ledger.Hash = Hash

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
        local drops = KL.Drops.ManifestEntries()
        if #drops > 0 then Comm:SendList("GDM^", drops, ";", "BULK", "GUILD") end
        Comm:SendList("GAM^", KL.Attendance.ManifestEntries(), ",", "BULK", "GUILD")
    end)
end

local wanted = {}
local listed = {}

Comm:RegisterHandler("GM", function(name, f)
    if not KL.db.settings.shareLedger then return end
    local mine = Ledger.Summary()
    local differs = false
    local theirs = listed[name] or {}
    listed[name] = theirs
    for entry in string.gmatch(f[2] or "", "[^,]+") do
        local month, count, hash = string.match(entry, "^([%d%-]+):(%d+):(%x+)$")
        if month then
            theirs[month] = true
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
    if differs then Ledger.SendManifest() end
    KL:Debounce("ledgerListed" .. name, MANIFEST_PARTS_WAIT, function()
        listed[name] = nil
        for month, info in pairs(Ledger.Summary()) do
            if info.count > 0 and not theirs[month] then
                Ledger.SendManifest()
                return
            end
        end
    end)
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
    local authoritative = KL.SameName(name, ml)
    for entry in string.gmatch(f[5] or "", "[^;]+") do
        local n, t, i, w, h, s = string.match(entry, "^(%d+),(%d*),(%d+),([^,]*),([^,]*),(%-?%d*)$")
        if n and w ~= "" then
            Ledger.Add(ml, id, zone, n, { t = tonumber(t), i = tonumber(i), w = w, h = h, s = tonumber(s) }, authoritative)
        end
    end
end)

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
        if kind ~= "DE" then p.total = p.total + 1 end
        if e.time > p.last then p.last = e.time end
    end
    table.sort(list, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        return a.name < b.name
    end)
    return list
end
