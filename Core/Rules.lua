local _, KL = ...

local Rules = {}
KL.Rules = Rules

Rules.MS = { min = 1, max = 100 }
Rules.OS = { min = 1, max = 99 }
Rules.SR = { min = 1, max = 100 }

local TIER_ORDER = { SR = 1, MS = 1, OS = 2 }

function Rules.ReserveCount(session, name, itemID)
    local list = session and session.reserves[name]
    if not list then return 0 end
    if session.fulfilled[name] and session.fulfilled[name][itemID] then return 0 end
    local n = 0
    for _, id in ipairs(list) do
        if id == itemID then n = n + 1 end
    end
    return n
end

function Rules.Reservers(session, itemID, present)
    local out = {}
    if not session or not itemID then return out end
    for name in pairs(session.reserves) do
        local count = Rules.ReserveCount(session, name, itemID)
        if count > 0 and (not present or present(name)) then
            out[#out + 1] = { name = name, count = count }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function Decision(reservers)
    if #reservers == 1 then
        return { kind = "AUTO", winner = reservers[1].name, count = reservers[1].count }
    elseif #reservers > 1 then
        local eligible, names = {}, {}
        for i, r in ipairs(reservers) do
            eligible[r.name] = r.count
            names[i] = r.name
        end
        return { kind = "SR", eligible = eligible, names = names }
    end
    return { kind = "MSOS" }
end

function Rules.Decide(session, itemID, present)
    return Decision(Rules.Reservers(session, itemID, present))
end

function Rules.Narrow(decision, taken)
    if decision.kind ~= "SR" then return decision end
    local left = {}
    for _, name in ipairs(decision.names) do
        if not taken[name] then left[#left + 1] = { name = name, count = decision.eligible[name] } end
    end
    return Decision(left)
end

function Rules.ItemCount(n)
    return n == 1 and "1 item" or n .. " items"
end

function Rules.CheckReserves(items, max)
    local out, copies = {}, {}
    for _, id in ipairs(items or {}) do
        id = tonumber(id)
        if id and id > 0 then
            id = math.floor(id)
            out[#out + 1] = id
            copies[id] = (copies[id] or 0) + 1
        end
    end
    if #out > max then
        return nil, "You can only reserve " .. Rules.ItemCount(max) .. "."
    end
    for _, n in pairs(copies) do
        if n > 2 then return nil, "You can reserve an item at most twice." end
    end
    return out
end

function Rules.IsSecondCopy(list, i)
    for j = 1, i - 1 do
        if list[j] == list[i] then return true end
    end
    return false
end

function Rules.Keeps(old, new)
    local left = {}
    for _, id in ipairs(new) do left[id] = (left[id] or 0) + 1 end
    for _, id in ipairs(old or {}) do
        if (left[id] or 0) == 0 then return false end
        left[id] = left[id] - 1
    end
    return true
end

function Rules.NewRoll(kind, eligible, bonus)
    return { kind = kind, eligible = eligible, bonus = bonus or 0, entries = {}, round = 1 }
end

function Rules.Reroll(roll, names)
    local only = {}
    for _, n in ipairs(names) do only[n] = roll.entries[n].tier end
    return { kind = roll.kind, eligible = roll.eligible, bonus = roll.bonus, entries = {}, only = only, round = (roll.round or 1) + 1, previous = roll }
end

local TIER_TEXT = { SR = "soft reserve", MS = "Main Spec", OS = "Off Spec" }

local function OtherTier(roll, name, tier)
    local tied = roll.only and roll.only[name]
    if tied and tied ~= tier then
        return "tied on " .. TIER_TEXT[tied] .. ", so the re-roll must be " .. TIER_TEXT[tied] .. " too"
    end
end

function Rules.AcceptRoll(roll, name, value, min, max)
    if roll.entries[name] then return false, "already rolled" end
    if roll.only and not roll.only[name] then return false, "not in the tie-break" end
    local tier, score
    if roll.kind == "SR" then
        local count = roll.eligible and roll.eligible[name]
        if not count then return false, "did not reserve this item" end
        if min ~= Rules.SR.min or max ~= Rules.SR.max then return false, "wrong roll range" end
        tier = "SR"
        score = value + ((count >= 2) and roll.bonus or 0)
    else
        if min == Rules.MS.min and max == Rules.MS.max then
            tier = "MS"
        elseif min == Rules.OS.min and max == Rules.OS.max then
            tier = "OS"
        else
            return false, "wrong roll range"
        end
        score = value
    end
    local why = OtherTier(roll, name, tier)
    if why then return false, why end
    local entry = { name = name, value = value, tier = tier, score = score }
    roll.entries[name] = entry
    return true, entry
end

function Rules.AcceptTier(roll, name, score, tier)
    if roll.entries[name] then return false, "already rolled" end
    if roll.only and not roll.only[name] then return false, "not in the tie-break" end
    tier = tier == "OS" and "OS" or "MS"
    local why = OtherTier(roll, name, tier)
    if why then return false, why end
    local entry = { name = name, value = score, tier = tier, score = score }
    roll.entries[name] = entry
    return true, entry
end

function Rules.Ranked(roll)
    local list = {}
    for _, e in pairs(roll.entries) do list[#list + 1] = e end
    table.sort(list, function(a, b)
        if TIER_ORDER[a.tier] ~= TIER_ORDER[b.tier] then return TIER_ORDER[a.tier] < TIER_ORDER[b.tier] end
        if a.score ~= b.score then return a.score > b.score end
        return a.name < b.name
    end)
    return list
end

function Rules.Standings(roll)
    local out, seen = {}, {}
    while roll do
        for _, e in ipairs(Rules.Ranked(roll)) do
            if not seen[e.name] then
                seen[e.name] = true
                out[#out + 1] = e
            end
        end
        roll = roll.previous
    end
    return out
end

function Rules.Resolve(roll)
    local ranked = Rules.Ranked(roll)
    local best = ranked[1]
    if not best then return { none = true } end
    local tied = { best.name }
    for i = 2, #ranked do
        local e = ranked[i]
        if TIER_ORDER[e.tier] == TIER_ORDER[best.tier] and e.score == best.score then
            tied[#tied + 1] = e.name
        end
    end
    if #tied > 1 then return { tie = tied } end
    return { winner = best }
end

function Rules.Describe(entry)
    if entry.tier == "SR" and entry.score ~= entry.value then
        return string.format("%d (+%d = %d)", entry.value, entry.score - entry.value, entry.score)
    end
    return tostring(entry.score)
end
