local _, KL = ...

local RollLog = {}
KL.RollLog = RollLog

local Comm, Ledger = KL.Comm, KL.Ledger
local Whole = Comm.Whole

local SHARE_AFTER = 30
local MAX_NAMES, MAX_ITEMS, MAX_SCORE = 100, 500, 999

local KINDS = { s = "SR", t = "SROS", m = "MS", o = "OS", p = "PASS" }
local CODES = { SR = "s", SROS = "t", MS = "m", OS = "o" }
local OFF_SPEC_RESERVE = "r"

RollLog.version = 0

local function Records()
    local book = Ledger.Book()
    book.rolls = book.rolls or {}
    return book.rolls
end

local function Changed()
    RollLog.version = RollLog.version + 1
    KL:Throttle("ledgerUpdated", 1, function() KL:Fire("LEDGER_UPDATED") end)
end

local function Encode(rec)
    local items = {}
    for n, codes in pairs(rec.items) do items[#items + 1] = n .. ":" .. codes end
    table.sort(items)
    return table.concat(rec.names, ",") .. "~" .. table.concat(items, ";")
end

local function EachCode(codes)
    return string.gmatch(codes .. ",", "([^,]*),")
end

local function CodesFit(codes, people)
    local count = 0
    for code in EachCode(codes) do
        local score = string.match(code, "^[stmo](%d+)$")
        count = count + 1
        if code ~= "" and code ~= "p" and code ~= OFF_SPEC_RESERVE and not Whole(score, 0, MAX_SCORE) then return false end
    end
    return count <= people
end

local function Decode(text)
    local names, items = string.match(text, "^([^~]+)~([^~]+)$")
    if not names then return nil end
    local rec, known = { names = {}, items = {} }, {}
    for raw in string.gmatch(names, "[^,]+") do
        local name = KL.NameKey(raw)
        if not name or known[name] or #rec.names >= MAX_NAMES then return nil end
        known[name] = true
        rec.names[#rec.names + 1] = name
    end
    for entry in string.gmatch(items, "[^;]+") do
        local n, codes = string.match(entry, "^(%d+):(.*)$")
        n = Whole(n, 1, MAX_ITEMS)
        if not n or rec.items[n] or not CodesFit(codes, #rec.names) then return nil end
        rec.items[n] = codes
    end
    return rec
end

local function Place(rec, name)
    for i, known in ipairs(rec.names) do
        if known == name then return i end
    end
    rec.names[#rec.names + 1] = name
    return #rec.names
end

local function RollCodes(rec, roll)
    local codes = {}
    for name in pairs(roll.here) do
        if not roll.eligible or roll.eligible[name] then codes[Place(rec, name)] = "p" end
    end
    for name, e in pairs(roll.entries) do
        codes[Place(rec, name)] = CODES[e.offSpec and "SROS" or e.tier] .. e.score
    end
    return codes
end

function RollLog.Record(n, drop)
    local s, roll = KL.DB:Session(), drop.roll
    while roll and roll.previous do roll = roll.previous end
    if roll and roll.cancelled then roll = nil end
    local unrolled = drop.giving.how == "AUTO" and drop.decision.offSpec
    if not KL.Session.IsLootMaster() or drop.green or not (roll or unrolled) then return end
    local records, key = Records(), Ledger.RunKey(s.ml, s.id)
    local rec = records[key] or { ml = KL.NameKey(s.ml), id = s.id, v = 0, names = {}, items = {} }
    records[key] = rec
    local codes = roll and RollCodes(rec, roll) or {}
    if unrolled then codes[Place(rec, drop.giving.name)] = OFF_SPEC_RESERVE end
    for i = 1, #rec.names do codes[i] = codes[i] or "" end
    rec.items[n] = table.concat(codes, ",")
    rec.v = math.max(time(), rec.v + 1)
    Changed()
    KL:Debounce("rollsShare", SHARE_AFTER, function() Ledger.SendRun("GRR", rec, Encode) end)
end

local function Rolls(rec, n)
    local list, i = {}, 0
    for code in EachCode(rec.items[n] or "") do
        i = i + 1
        local kind = KINDS[string.sub(code, 1, 1)]
        if kind then list[#list + 1] = { name = rec.names[i], kind = kind, score = tonumber(string.sub(code, 2)) } end
    end
    return list
end

function RollLog.Items(since)
    local records, items = Records(), {}
    for _, e in ipairs(Ledger.Entries(since)) do
        local rec = records[Ledger.RunKey(e.ml, e.runID)]
        if rec and (rec.items[e.n] or e.how == "AUTO") then
            e.rolls = Rolls(rec, e.n)
            e.offSpec = string.find(rec.items[e.n] or "", OFF_SPEC_RESERVE, 1, true) ~= nil
            items[#items + 1] = e
        end
    end
    return items
end

Ledger.ReceiveRuns("GRR", Decode, function(rec)
    local records, key = Records(), Ledger.RunKey(rec.ml, rec.id)
    if records[key] and records[key].v >= rec.v then return end
    records[key] = rec
    Changed()
end)

Ledger.ShareByMonth({
    list = "GRM", ask = "GRF",
    Version = function() return RollLog.version end,
    EachKey = function(add)
        for key, rec in pairs(Records()) do add(rec.id, key .. ":" .. rec.v) end
    end,
    SendMonth = function(month)
        for _, rec in pairs(Records()) do
            if Ledger.Month(rec.id) == month then Ledger.SendRun("GRR", rec, Encode) end
        end
    end,
})
