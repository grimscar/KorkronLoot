local _, KL = ...

local Attendance = {}
KL.Attendance = Attendance

local Comm, Group, DB = KL.Comm, KL.Group, KL.DB

local SAMPLE_EVERY = 60
local MAX_STEP = 120
local SHARE_EVERY = 600
local SAME_KILL = 120
local FUTURE, OLDEST = KL.Ledger.FUTURE, KL.Ledger.OLDEST
local MAX_PEOPLE, MAX_ONLINE, MAX_BOSSES = 80, 300, 50
local MAX_SECONDS, MAX_KILLS = 86400, 100

local RequestGuildRoster = (C_GuildInfo and C_GuildInfo.GuildRoster) or GuildRoster

Attendance.version = 0

local asked = {}

local function Plain(value)
    if KL.Readable(value) then return value end
end

local Whole = Comm.Whole

local function Clean(s)
    return (string.gsub(tostring(s or ""), "[~%^|:;,]", ""))
end

local function Records()
    local book = KL.Ledger.Book()
    book.att = book.att or {}
    return book.att
end

function Attendance.Key(rec)
    return KL.Ledger.RunKey(rec.ml, rec.id)
end

function Attendance.Get(key)
    return key and Records()[key]
end

function Attendance.Runs()
    local list = {}
    for _, rec in pairs(Records()) do list[#list + 1] = rec end
    table.sort(list, function(a, b)
        if a.id ~= b.id then return a.id > b.id end
        return a.ml < b.ml
    end)
    return list
end

local function Changed()
    Attendance.version = Attendance.version + 1
    KL:Throttle("attendanceUpdated", 1, function() KL:Fire("ATTENDANCE_UPDATED") end)
end

local function Recording()
    local s = DB:Session()
    if s and KL.Session.IsLootMaster() and Group.InRaid() then return s end
end

local function GuildOnline()
    local out = {}
    local total = Plain(GetNumGuildMembers and GetNumGuildMembers()) or 0
    for i = 1, total do
        local raw, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
        local name = KL.NameKey(raw)
        if name then out[name] = Plain(online) and true or false end
    end
    return out
end

local function Person(rec, m)
    local p = rec.people[m.name]
    if not p then
        p = { c = m.class, s = 0, k = 0 }
        rec.people[m.name] = p
    end
    return p
end

local function RecordFor(s)
    local key = KL.Ledger.RunKey(s.ml, s.id)
    local records = Records()
    local rec = records[key]
    if not rec then
        rec = { ml = KL.NameKey(s.ml), id = s.id, v = 0, cs = 0, bosses = {}, people = {}, online = {} }
        records[key] = rec
    end
    return rec, key
end

function Attendance.Sample()
    local s = Recording()
    if not s then return nil end
    local rec, key = RecordFor(s)
    local now = time()
    local step = rec.at and math.min(math.max(now - rec.at, 0), MAX_STEP) or 0
    rec.at = now
    rec.zone = s.instance or s.zone or rec.zone
    local guild, inRaid = GuildOnline(), {}
    for _, m in ipairs(Group.Members()) do
        inRaid[m.name] = true
        if m.online then
            local p = Person(rec, m)
            p.s = math.min(p.s + step, MAX_SECONDS)
            if guild[m.name] ~= nil then p.g = true end
        end
    end
    for name, online in pairs(guild) do
        if online and not inRaid[name] then
            rec.online[name] = math.min((rec.online[name] or 0) + step, MAX_SECONDS)
        end
    end
    Changed()
    if rec.counts == nil and not asked[key] then
        asked[key] = true
        KL:Fire("ATTENDANCE_ASK", key)
    end
    return rec
end

local function Kill(encounterID, encounterName)
    local rec = Attendance.Sample()
    if not rec then return end
    local now, id = time(), Plain(encounterID)
    local last = rec.bosses[#rec.bosses]
    if last and last.e == id and now - last.t < SAME_KILL then return end
    rec.bosses[#rec.bosses + 1] = { t = now, e = id, n = Clean(KL.Text(encounterName)) }
    local members = Group.Members()
    local me = Group.Find(KL.PlayerName(), members)
    local here = me and me.zone
    for _, m in ipairs(members) do
        if m.online and (not here or not m.zone or m.zone == here) then
            local p = Person(rec, m)
            p.k = math.min(p.k + 1, MAX_KILLS)
        end
    end
    Changed()
end

local function Encode(rec)
    local bosses, people, online = {}, {}, {}
    for _, b in ipairs(rec.bosses) do bosses[#bosses + 1] = table.concat({ b.t, b.e or "", Clean(b.n) }, ":") end
    for name, p in pairs(rec.people) do
        people[#people + 1] = table.concat({ Clean(name), p.c or "", p.s, p.k, p.g and 1 or 0 }, ":")
    end
    for name, secs in pairs(rec.online) do online[#online + 1] = Clean(name) .. ":" .. secs end
    table.sort(people)
    table.sort(online)
    local counts = (rec.counts == true and "1") or (rec.counts == false and "0") or ""
    return table.concat({ Clean(rec.zone), rec.ended or "", counts, rec.cs or 0, Clean(rec.cby),
        table.concat(bosses, ";"), table.concat(people, ";"), table.concat(online, ";") }, "~")
end

local function Decode(text, now)
    local zone, ended, counts, cs, cby, bosses, people, online =
        string.match(text, "^([^~]*)~(%d*)~([01]?)~(%d+)~([^~]*)~([^~]*)~([^~]*)~([^~]*)$")
    if not zone then return nil end
    local rec = { zone = zone ~= "" and zone or nil, cs = Whole(cs, 0, now + FUTURE), cby = KL.NameKey(cby), bosses = {}, people = {}, online = {} }
    if not rec.cs then return nil end
    if counts == "1" then rec.counts = true elseif counts == "0" then rec.counts = false end
    if ended ~= "" then
        rec.ended = Whole(ended, now - OLDEST, now + FUTURE)
        if not rec.ended then return nil end
    end
    for entry in string.gmatch(bosses, "[^;]+") do
        local t, e, n = string.match(entry, "^(%d+):(%d*):(.*)$")
        t = Whole(t, now - OLDEST, now + FUTURE)
        if not t or #rec.bosses >= MAX_BOSSES then return nil end
        rec.bosses[#rec.bosses + 1] = { t = t, e = tonumber(e), n = n }
    end
    local count = 0
    for entry in string.gmatch(people, "[^;]+") do
        local raw, class, s, k, g = string.match(entry, "^([^:]+):(%u*):(%d+):(%d+):([01])$")
        local name = KL.NameKey(raw)
        s, k, count = Whole(s, 0, MAX_SECONDS), Whole(k, 0, MAX_KILLS), count + 1
        if not (name and s and k) or rec.people[name] or count > MAX_PEOPLE or #class > 12 then return nil end
        rec.people[name] = { c = class ~= "" and class or nil, s = s, k = k, g = g == "1" or nil }
    end
    count = 0
    for entry in string.gmatch(online, "[^;]+") do
        local raw, s = string.match(entry, "^([^:]+):(%d+)$")
        local name = KL.NameKey(raw)
        s, count = Whole(s, 0, MAX_SECONDS), count + 1
        if not (name and s) or rec.online[name] or count > MAX_ONLINE then return nil end
        rec.online[name] = s
    end
    return rec
end

local function Send(rec)
    KL.Ledger.SendRun("GAR", rec, Encode)
end

function Attendance.Share(rec)
    rec.v = math.max(time(), (rec.v or 0) + 1)
    Changed()
    Send(rec)
end

function Attendance.Finish(s)
    local rec = Records()[KL.Ledger.RunKey(s.ml, s.id)]
    if not rec or rec.ended then return end
    Attendance.Sample()
    rec.ended = rec.at or time()
    Attendance.Share(rec)
end

local function AmGuildMaster()
    return IsInGuild() and Plain((select(3, GetGuildInfo("player")))) == 0
end

function Attendance.CanChange(rec)
    return rec ~= nil and (KL.IsMe(rec.ml) or AmGuildMaster())
end

function Attendance.SetCounts(rec, counts)
    if not Attendance.CanChange(rec) then return false end
    rec.counts = counts and true or false
    rec.cs = math.max(time(), (rec.cs or 0) + 1)
    rec.cby = KL.PlayerName()
    Changed()
    local s = DB:Session()
    if s and KL.Ledger.RunKey(s.ml, s.id) == Attendance.Key(rec) then
        s.counts = rec.counts
        if KL.Session.IsLootMaster() then KL.Session.SendState() end
        KL:Fire("SESSION_UPDATED")
    end
    if KL.IsMe(rec.ml) then Attendance.Share(rec) else Send(rec) end
    return true
end

local function Apply(new)
    local records = Records()
    local key = Attendance.Key(new)
    local old = records[key]
    if not old or new.v > old.v then
        if old and old.cs > new.cs then new.counts, new.cs, new.cby = old.counts, old.cs, old.cby end
        records[key] = new
    elseif new.cs > old.cs then
        old.counts, old.cs, old.cby = new.counts, new.cs, new.cby
    else
        return
    end
    Changed()
end

KL.Ledger.ReceiveRuns("GAR", Decode, Apply)

KL.Ledger.ShareByMonth({
    list = "GAM", ask = "GAF",
    Version = function() return Attendance.version end,
    EachKey = function(add)
        for key, rec in pairs(Records()) do
            if rec.v > 0 then add(rec.id, key .. ":" .. rec.v .. ":" .. rec.cs) end
        end
    end,
    SendMonth = function(month)
        for _, rec in pairs(Records()) do
            if rec.v > 0 and KL.Ledger.Month(rec.id) == month then Send(rec) end
        end
    end,
})

local function Tick()
    KL:After(SAMPLE_EVERY, Tick)
    if not Recording() then return end
    if RequestGuildRoster then RequestGuildRoster() end
    local rec = Attendance.Sample()
    if time() - rec.v >= SHARE_EVERY then Attendance.Share(rec) end
end

local ticking = false
KL:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    if ticking then return end
    ticking = true
    KL:After(SAMPLE_EVERY, Tick)
end)

KL:RegisterEvent("ENCOUNTER_END", function(id, name, _, _, success)
    if Plain(success) == 1 then Kill(id, name) end
end)

KL:RegisterEvent("BOSS_KILL", function(id, name)
    Kill(id, name)
end)
