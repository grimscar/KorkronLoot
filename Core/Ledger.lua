local _, KL = ...

local Ledger = {}
KL.Ledger = Ledger

local Comm = KL.Comm

local MANIFEST_INTERVAL = 120
local RESEND_INTERVAL = 60
local MANIFEST_PARTS_WAIT = 10
local MAX_PARTS, PARTS_FOR = 60, 120

Ledger.FUTURE, Ledger.OLDEST = 3600, 3 * 365 * 86400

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

local shared = {}

local function Summary(data)
    local book, version = Ledger.Book(), data.Version()
    if data.book == book and data.version == version then return data.summary end
    local keys = {}
    data.EachKey(function(id, key)
        local month = Month(id)
        keys[month] = keys[month] or {}
        table.insert(keys[month], key)
    end)
    local summary = {}
    for month, list in pairs(keys) do
        table.sort(list)
        summary[month] = { count = #list, hash = Hash(table.concat(list, ",")) }
    end
    data.book, data.version, data.summary = book, version, summary
    return summary
end

function Ledger.SendManifest()
    if not IsInGuild() or not KL.db.settings.shareLedger then return end
    KL:Throttle("ledgerManifest", MANIFEST_INTERVAL, function()
        for _, data in ipairs(shared) do
            local entries = {}
            for month, info in pairs(Summary(data)) do
                entries[#entries + 1] = month .. ":" .. info.count .. ":" .. info.hash
            end
            table.sort(entries)
            if #entries == 0 then entries[1] = "-" end
            Comm:SendList(data.list .. "^", entries, ",", "BULK", "GUILD")
        end
        local drops = KL.Drops.ManifestEntries()
        if #drops > 0 then Comm:SendList("GDM^", drops, ";", "BULK", "GUILD") end
    end)
end

function Ledger.ShareByMonth(data)
    local wanted, listed, lastSent = {}, {}, {}
    shared[#shared + 1] = data

    Comm:RegisterHandler(data.list, function(name, f)
        if not KL.db.settings.shareLedger then return end
        local mine = Summary(data)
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
            KL:Debounce(data.ask, 2 + math.random() * 3, function()
                for month, from in pairs(wanted) do
                    Comm:Send(data.ask .. "^" .. from .. "^" .. month, "NORMAL", "GUILD")
                end
                wipe(wanted)
            end)
        end
        if differs then Ledger.SendManifest() end
        KL:Debounce(data.list .. name, MANIFEST_PARTS_WAIT, function()
            listed[name] = nil
            for month, info in pairs(Summary(data)) do
                if info.count > 0 and not theirs[month] then
                    Ledger.SendManifest()
                    return
                end
            end
        end)
    end)

    Comm:RegisterHandler(data.ask, function(_, f)
        local month = f[3]
        if not KL.db.settings.shareLedger or not KL.IsMe(f[2]) or not month then return end
        if lastSent[month] and GetTime() - lastSent[month] < RESEND_INTERVAL then return end
        lastSent[month] = GetTime()
        data.SendMonth(month)
    end)
end

function Ledger.SendRun(cmd, rec, Encode)
    if not (IsInGuild() and KL.db.settings.shareLedger) then return end
    Comm:SendParts(table.concat({ cmd, rec.ml, rec.id, rec.v }, "^"), Encode(rec), "BULK", "GUILD")
end

function Ledger.ReceiveRuns(cmd, Decode, Apply)
    local Whole, Collect = Comm.Whole, Comm.Assembler(PARTS_FOR)
    Comm:RegisterHandler(cmd, function(name, f)
        if not KL.db.settings.shareLedger then return end
        local now = time()
        local ml, id, v = KL.NameKey(f[2]), Whole(f[3], now - Ledger.OLDEST, now + Ledger.FUTURE), Whole(f[4], 1, now + Ledger.FUTURE)
        local i, n, chunk = Whole(f[5], 1, MAX_PARTS), Whole(f[6], 1, MAX_PARTS), f[7]
        if not (ml and id and v and i and n and chunk) or i > n or f[8] then return end
        local text = Collect(table.concat({ name, ml, id, v }, "^"), i, n, chunk)
        if not text then return end
        local rec = Decode(text, now)
        if not rec then
            KL:Debug("%s: dropped a run from %s that doesn't make sense.", cmd, name)
            return
        end
        rec.ml, rec.id, rec.v = ml, id, v
        Apply(rec)
    end)
end

Ledger.ShareByMonth({
    list = "GM", ask = "GF",
    Version = function() return Ledger.version end,
    EachKey = function(add)
        for key, run in pairs(Ledger.Book().runs) do
            for n in pairs(run.awards) do add(run.id, key .. ":" .. n) end
        end
    end,
    SendMonth = function(month)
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
    end,
})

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
