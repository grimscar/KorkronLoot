local _, KL = ...

local AttendanceStats = {}
KL.AttendanceStats = AttendanceStats

local SAME_NIGHT = 6 * 3600
local MIN_SECONDS, MIN_GUILD = 600, 5

local HYJAL = { key = "HYJAL", name = "Mount Hyjal", first = 3337, last = 3346 }
local ONYXIA = { key = "ONYXIA", name = "Onyxia's Lair", first = 1084, last = 1084 }
local BARROW = { key = "BARROW", name = "Barrow Deeps", first = 3483, last = 3491 }
local RAIDS = { HYJAL, ONYXIA, BARROW }
local BY_ZONE = { mounthyjal = HYJAL, hyjalsummit = HYJAL, onyxiaslair = ONYXIA, barrowdeeps = BARROW }

AttendanceStats.RAIDS = RAIDS

local function RaidOf(boss)
    for _, raid in ipairs(RAIDS) do
        if boss.e and boss.e >= raid.first and boss.e <= raid.last then return raid end
    end
end

local function RaidsOf(rec)
    local raids, found = {}, {}
    for _, boss in ipairs(rec.bosses) do
        local raid = RaidOf(boss)
        if raid and not found[raid] then
            found[raid] = true
            raids[#raids + 1] = raid
        end
    end
    if #raids == 0 then raids[1] = BY_ZONE[KL.LooseKey(rec.zone)] end
    return raids
end

local function LeftOpen(rec)
    local last = rec.ended or rec.id
    for _, boss in ipairs(rec.bosses) do last = math.max(last, boss.t) end
    return last - rec.id > KL.Session.FORGOTTEN_AFTER
end

local function Crew(rec)
    local crew, size = {}, 0
    for name, p in pairs(rec.people) do
        if p.g and (p.s >= MIN_SECONDS or p.k > 0) then
            crew[name] = p.c or ""
            size = size + 1
        end
    end
    return crew, size
end

local function NightOf(nights, raid, start)
    for _, night in ipairs(nights) do
        if night.raid == raid and start - night.start < SAME_NIGHT then return night end
    end
    local night = { raid = raid, start = start, bosses = {}, killed = {}, people = {}, size = 0 }
    nights[#nights + 1] = night
    return night
end

local function AddRun(night, rec, crew)
    if rec.counts ~= nil then night.counts = night.counts or rec.counts end
    for _, boss in ipairs(rec.bosses) do
        if RaidOf(boss) == night.raid and not night.killed[boss.e] then
            night.killed[boss.e] = true
            night.bosses[#night.bosses + 1] = boss.n
        end
    end
    for name, class in pairs(crew) do
        if not night.people[name] then
            night.people[name] = class
            night.size = night.size + 1
        end
    end
end

local function Totals(nights)
    local raids = {}
    for _, raid in ipairs(RAIDS) do raids[raid.key] = { nights = 0, kills = 0, raiders = 0 } end
    for _, night in ipairs(nights) do
        local total = raids[night.raid.key]
        total.nights = total.nights + 1
        total.kills = total.kills + #night.bosses
        total.raiders = total.raiders + night.size
    end
    return raids
end

local function Raiders(nights)
    local byName, raiders = {}, {}
    for _, night in ipairs(nights) do
        local key = night.raid.key
        for name, class in pairs(night.people) do
            local r = byName[name]
            if not r then
                r = { name = name, class = class, total = 0 }
                byName[name] = r
                raiders[#raiders + 1] = r
            end
            r.total, r.last = r.total + 1, night.start
            r[key] = (r[key] or 0) + 1
        end
    end
    table.sort(raiders, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        return a.name < b.name
    end)
    return raiders
end

function AttendanceStats.Collect(runs, since, counts)
    local function Wanted(item) return counts == nil or (item.counts == true) == counts end
    local all, nights, left = {}, {}, 0
    for i = #runs, 1, -1 do
        local rec = runs[i]
        if not since or rec.id >= since then
            local crew, size = Crew(rec)
            local raids = size >= MIN_GUILD and not LeftOpen(rec) and RaidsOf(rec) or {}
            for _, raid in ipairs(raids) do AddRun(NightOf(all, raid, rec.id), rec, crew) end
            if #raids == 0 and Wanted(rec) then left = left + 1 end
        end
    end
    for _, night in ipairs(all) do
        if Wanted(night) then nights[#nights + 1] = night end
    end
    return { nights = nights, raids = Totals(nights), raiders = Raiders(nights), left = left }
end
