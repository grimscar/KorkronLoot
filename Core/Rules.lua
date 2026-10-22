-- Kor'kron Loot: the guild's soft reserve rules. Pure logic, no game calls, so it can be tested.
--
-- When an item drops:
--   * one raider soft reserved it    -> it goes straight to them
--   * several raiders reserved it    -> only they roll (1-100); reserving it with both
--                                       picks adds the double-reserve bonus to the roll
--   * nobody reserved it             -> free roll, Main Spec (/roll) beats Off Spec (/roll 99)
--   * nobody rolls                   -> it goes to the disenchanter
-- A reserve someone has already won no longer counts. Ties re-roll between the tied players.
local _, KL = ...

local Rules = {}
KL.Rules = Rules

Rules.MS = { min = 1, max = 100 }
Rules.OS = { min = 1, max = 99 }
Rules.SR = { min = 1, max = 100 }

local TIER_ORDER = { SR = 1, MS = 1, OS = 2 }

-- how many of a player's reserves sit on this item (0, 1 or 2), ignoring ones already won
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

-- { { name, count }, ... } sorted by name; present(name) filters out people not in the raid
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

-- what happens to a drop:
--   { kind = "AUTO", winner = name }
--   { kind = "SR", eligible = { [name] = count }, names = { ... } }
--   { kind = "MSOS" }
function Rules.Decide(session, itemID, present)
    local reservers = Rules.Reservers(session, itemID, present)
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

-- validate a reserve list: returns the cleaned list or nil and a reason
function Rules.CheckReserves(items, max)
    local out = {}
    for _, id in ipairs(items or {}) do
        id = tonumber(id)
        if id and id > 0 then out[#out + 1] = math.floor(id) end
    end
    if #out > max then
        return nil, "You can only reserve " .. max .. " items."
    end
    return out
end

-- rolls ------------------------------------------------------------------------------
-- roll = { kind = "SR" | "MSOS", eligible = { [name] = count } (SR), only = { [name] = true }
--          (tie-break), bonus = n, entries = { [name] = { value, tier, score, min, max } } }

function Rules.NewRoll(kind, eligible, bonus)
    return { kind = kind, eligible = eligible, bonus = bonus or 0, entries = {}, round = 1 }
end

-- a tie-break round between some players of the same roll
function Rules.Reroll(roll, names)
    local only = {}
    for _, n in ipairs(names) do only[n] = true end
    return { kind = roll.kind, eligible = roll.eligible, bonus = roll.bonus, entries = {}, only = only, round = (roll.round or 1) + 1 }
end

-- returns true, entry  or  false, reason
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
    local entry = { name = name, value = value, tier = tier, score = score }
    roll.entries[name] = entry
    return true, entry
end

-- a roll whose range was already checked elsewhere (greens' numbered ranges, rolls drawn by
-- the addon or typed in by the loot master): tier "MS" (Need) or "OS" (Greed), score 1-100
function Rules.AcceptTier(roll, name, score, tier)
    if roll.entries[name] then return false, "already rolled" end
    if roll.only and not roll.only[name] then return false, "not in the tie-break" end
    local entry = { name = name, value = score, tier = tier == "OS" and "OS" or "MS", score = score }
    roll.entries[name] = entry
    return true, entry
end

-- entries best first: Main Spec before Off Spec, then highest score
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

-- { winner = entry }  or  { tie = { names } }  or  { none = true }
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

-- "57 (+10 = 67)" style text for an entry
function Rules.Describe(entry)
    if entry.tier == "SR" and entry.score ~= entry.value then
        return string.format("%d (+%d = %d)", entry.value, entry.score - entry.value, entry.score)
    end
    return tostring(entry.score)
end
