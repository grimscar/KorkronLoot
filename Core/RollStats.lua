local _, KL = ...

local RollStats = {}
KL.RollStats = RollStats

RollStats.KINDS = { "SR", "SROS", "MS", "OS", "PASS" }

local MIN_ROLLS, MIN_DROPS = 5, 10
local NEED = { SR = true, MS = true }

local function NewTotals(name)
    local p = { name = name, rolled = 0, wins = 0, given = 0, need = 0, drops = 0, tries = 0, tryWins = 0, fair = 0, spread = 0, won = {} }
    for _, kind in ipairs(RollStats.KINDS) do p[kind], p.won[kind] = 0, 0 end
    return p
end

local function Count(p, kind, won)
    p[kind] = p[kind] + 1
    p.drops = p.drops + 1
    if NEED[kind] then p.need = p.need + 1 end
    if kind ~= "PASS" then p.rolled = p.rolled + 1 end
    if won then p.wins, p.won[kind] = p.wins + 1, p.won[kind] + 1 end
end

local function CountGiven(p, item)
    p.given = p.given + 1
    if item.how ~= "AUTO" then return end
    p.drops = p.drops + 1
    if not item.offSpec then p.need = p.need + 1 end
end

local function Contenders(rolls)
    local main, off = {}, {}
    for _, r in ipairs(rolls) do
        if r.kind == "OS" then off[#off + 1] = r elseif r.kind ~= "PASS" then main[#main + 1] = r end
    end
    return #main > 0 and main or off
end

local function HighestWon(contenders, winner)
    local top, won = 0, nil
    for _, r in ipairs(contenders) do
        top = math.max(top, r.score)
        if r.name == winner then won = r.score end
    end
    return won == top
end

local function CountTry(p, share, won)
    p.tries, p.fair, p.spread = p.tries + 1, p.fair + share, p.spread + share * (1 - share)
    if won then p.tryWins = p.tryWins + 1 end
end

local function Verdict(got, fair, spread)
    local off = (got - fair) / math.sqrt(spread)
    return off <= -1 and "poor" or off >= 1 and "good" or "fair"
end

local function AddLuck(p, everyone)
    if p.tries >= MIN_ROLLS then p.rollLuck = Verdict(p.tryWins, p.fair, p.spread) end
    if p.drops >= MIN_DROPS then
        local rate = everyone.need / everyone.drops
        p.average = rate * p.drops
        p.dropLuck = Verdict(p.need, p.average, p.average * (1 - rate))
    end
end

function RollStats.Collect(items, NameOf)
    local everyone, byName, list = NewTotals(), {}, {}
    local function Of(name)
        name = NameOf(name)
        if not byName[name] then
            byName[name] = NewTotals(name)
            list[#list + 1] = byName[name]
        end
        return byName[name]
    end
    for _, item in ipairs(items) do
        local winner = item.how ~= "DE" and item.winner or nil
        local rolledForIt = false
        for _, r in ipairs(item.rolls) do
            local won = r.name == winner and r.kind ~= "PASS"
            rolledForIt = rolledForIt or won
            Count(everyone, r.kind, won)
            Count(Of(r.name), r.kind, won)
        end
        if winner and not rolledForIt then
            CountGiven(everyone, item)
            CountGiven(Of(winner), item)
        end
        local contenders = Contenders(item.rolls)
        if #contenders > 1 and HighestWon(contenders, winner) then
            for _, r in ipairs(contenders) do CountTry(Of(r.name), 1 / #contenders, r.name == winner) end
        end
    end
    for _, p in ipairs(list) do AddLuck(p, everyone) end
    table.sort(list, function(a, b)
        if a.rolled ~= b.rolled then return a.rolled > b.rolled end
        return a.name < b.name
    end)
    return everyone, list
end
