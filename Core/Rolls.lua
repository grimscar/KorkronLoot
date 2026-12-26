local _, KL = ...

local Rolls = {}
KL.Rolls = Rolls

local Comm, Group, Rules = KL.Comm, KL.Group, KL.Rules

Rolls.current = nil
Rolls.greens = {}
Rolls.asks = {}
Rolls.incoming = nil
local counter = 0

local function RollPattern()
    local fmt = RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
    local pattern = string.gsub(fmt, "([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    pattern = string.gsub(pattern, "%%s", "(.+)")
    pattern = string.gsub(pattern, "%%d", "(%%d+)")
    return "^" .. pattern .. "$"
end
Rolls.PATTERN = RollPattern()

function Rolls.Parse(message)
    message = KL.Text(message)
    if not message then return nil end
    local name, value, low, high = string.match(message, Rolls.PATTERN)
    if not name then return nil end
    return name, tonumber(value), tonumber(low), tonumber(high)
end

local function Names(list)
    local out = {}
    for name in pairs(list or {}) do out[#out + 1] = name end
    table.sort(out)
    return out
end

function Rolls.GreenRange(tag, tier)
    if tier == "OS" then return 200 * tag + 1, 200 * tag + 100 end
    return 200 * tag - 99, 200 * tag
end

local function Mode()
    return Rolls.hiddenRolls and "A" or "G"
end

local function IsGreen(drop)
    return drop.decision and drop.decision.green
end

local function TierName(drop, tier, offSpec)
    if IsGreen(drop) then return tier == "OS" and "Greed" or "Need" end
    return offSpec and tier .. " OS" or tier
end
Rolls.TierName = TierName

function Rolls.Active(cur)
    return cur ~= nil and (Rolls.current == cur or Rolls.greens[cur.id] == cur)
end

function Rolls.ForDrop(drop)
    if Rolls.current and Rolls.current.drop == drop then return Rolls.current end
    for _, cur in pairs(Rolls.greens) do
        if cur.drop == drop then return cur end
    end
end

local function RollFor(drop)
    if not drop then return Rolls.current end
    local cur = Rolls.ForDrop(drop)
    if not cur then KL:Print("The roll on %s has ended.", drop.link) end
    return cur
end

local function Find(id)
    if Rolls.current and Rolls.current.id == id then return Rolls.current end
    return Rolls.greens[id]
end

local function FreeTag()
    local used = {}
    for _, cur in pairs(Rolls.greens) do used[cur.tag] = true end
    local n = 1
    while used[n] do n = n + 1 end
    return n
end

local function Broadcast(cur)
    local names = cur.roll.only and Names(cur.roll.only) or (cur.roll.kind == "SR" and Names(cur.roll.eligible)) or {}
    local kind = cur.green and "NG" or cur.roll.kind
    local tier = cur.roll.only and select(2, next(cur.roll.only))
    local head = table.concat({ "O", cur.id, cur.drop.itemID, kind, cur.seconds }, "^") .. "^"
    local tail = "^" .. Mode() .. "^" .. (cur.tag or "") .. "^" .. (tier or "")
    local first, rest, size = {}, {}, #head + #tail
    for _, name in ipairs(names) do
        local grown = size + #name + (#first > 0 and 1 or 0)
        if #first == 0 or (#rest == 0 and grown <= Comm.MAX_MESSAGE) then
            first[#first + 1], size = name, grown
        else
            rest[#rest + 1] = name
        end
    end
    Comm:Send(head .. table.concat(first, ",") .. tail, "ALERT")
    if #rest > 0 then Comm:SendList("ON^" .. cur.id .. "^", rest, ",", "ALERT") end
    Rolls.Receive(cur.id, cur.drop.itemID, kind, cur.seconds, names, Mode(), cur.tag, tier)
end

local function Online()
    local here = {}
    for _, m in ipairs(Group.Members()) do
        if m.online then here[m.name] = true end
    end
    return here
end

local function Open(drop, roll, seconds, id, tag)
    if not id then
        counter = counter + 1
        id = time() .. "." .. counter
    end
    local cur = { id = id, drop = drop, roll = roll, seconds = seconds, endsAt = GetTime() + seconds, green = tag ~= nil, tag = tag }
    if cur.green then
        Rolls.greens[id] = cur
    else
        Rolls.current = cur
    end
    drop.status = "ROLLING"
    drop.roll = roll
    roll.here = roll.here or Online()
    Broadcast(cur)
    if not cur.green and seconds > 6 then
        KL:After(seconds - 5, function()
            if Rolls.current == cur then Group.Announce("5 seconds left to roll on " .. drop.link .. ".") end
        end)
    end
    KL:After(seconds, function()
        if Rolls.Active(cur) then Rolls.Conclude(cur) end
    end)
    KL:Fire("ROLL_UPDATED")
    return cur
end

local function GreenAnnounce(drop, tag, seconds)
    local needLow, needHigh = Rolls.GreenRange(tag, "MS")
    local greedLow, greedHigh = Rolls.GreenRange(tag, "OS")
    if Rolls.hiddenRolls then
        Group.Announce(string.format("#%d %s: Need or Greed in the Kor'kron Loot window, or whisper me \"need %d\" / \"greed %d\" (%ds).",
            tag, drop.link, tag, tag, seconds))
    else
        Group.Announce(string.format("#%d %s: Need /roll %d %d, Greed /roll %d %d, or whisper me \"need %d\" / \"greed %d\" (%ds).",
            tag, drop.link, needLow, needHigh, greedLow, greedHigh, tag, tag, seconds))
    end
end

function Rolls.StartGreen(drop)
    if drop.result or drop.status == "ROLLING" then return false end
    local tag = FreeTag()
    local seconds = KL.db.settings.greenRollTime
    GreenAnnounce(drop, tag, seconds)
    Open(drop, Rules.NewRoll("MSOS"), seconds, nil, tag)
    return true
end

function Rolls.Start(drop)
    if IsGreen(drop) then return Rolls.StartGreen(drop) end
    if Rolls.current then
        KL:Print("Finish the roll on %s first.", Rolls.current.drop.link)
        return false
    end
    KL.Loot.Recheck(drop)
    if drop.result then
        KL:Fire("LOOT_UPDATED")
        return false
    end
    local s = KL.DB:Session()
    local seconds = KL.db.settings.rollTime
    local roll
    local decision = drop.decision
    if decision.kind == "SR" then
        roll = Rules.NewRoll("SR", decision.eligible, s and s.bonus or KL.db.settings.doubleBonus, decision.offSpec)
        local names = {}
        for _, n in ipairs(decision.names) do
            names[#names + 1] = decision.eligible[n] >= 2 and (n .. " (+" .. roll.bonus .. ")") or n
        end
        Group.Announce(string.format("%s roll for %s: %s. %s (%ds).", decision.spec and decision.spec .. " soft reserve" or "Soft reserve",
            drop.link, table.concat(names, ", "),
            Rolls.hiddenRolls and "Click Roll in the Kor'kron Loot window, or /roll and I'll enter it" or "/roll now", seconds), true)
    else
        roll = Rules.NewRoll("MSOS")
        Group.Announce(string.format("Roll for %s: %s (%ds).", drop.link,
            Rolls.hiddenRolls and "click Main Spec or Off Spec in the Kor'kron Loot window, or /roll (MS) or /roll 99 (OS) and I'll enter it"
            or "/roll for Main Spec, /roll 99 for Off Spec", seconds), true)
    end
    Open(drop, roll, seconds)
    return true
end

function Rolls.StartFree(drop)
    local busy = Rolls.current or Rolls.ForDrop(drop)
    if busy then
        KL:Print("Finish the roll on %s first.", busy.drop.link)
        return false
    end
    drop.result = nil
    drop.decision = { kind = "MSOS" }
    return Rolls.Start(drop)
end

function Rolls.Extend(seconds, drop)
    local cur = RollFor(drop)
    if not cur then return end
    local remaining = math.max(0, cur.endsAt - GetTime())
    if cur.green then Rolls.greens[cur.id] = nil else Rolls.current = nil end
    Open(cur.drop, cur.roll, math.floor(remaining + seconds), cur.id, cur.tag)
    Group.Announce(string.format("Rolling on %s extended by %d seconds.", cur.drop.link, seconds))
end

function Rolls.Cancel(drop, quiet)
    local cur = RollFor(drop)
    if not cur then return end
    if cur.green then
        Rolls.greens[cur.id] = nil
    else
        wipe(Rolls.queue)
        Rolls.current = nil
    end
    cur.drop.status = nil
    cur.roll.cancelled = true
    Comm:Send(table.concat({ "C", cur.id, "", "CANCEL", "" }, "^"), "ALERT")
    Rolls.ClosedRoll(cur.id)
    if not quiet then Group.Announce("Roll on " .. cur.drop.link .. " cancelled.") end
    KL:Fire("ROLL_UPDATED")
end

local function Settle(cur, winner, how, score)
    if cur.green then Rolls.greens[cur.id] = nil else Rolls.current = nil end
    local drop = cur.drop
    drop.status = "DECIDED"
    drop.result = { winner = winner, how = how, score = score }
    Comm:Send(table.concat({ "C", cur.id, winner or "", how, score or "" }, "^"), "ALERT")
    Rolls.ClosedRoll(cur.id)
    KL:Fire("ROLL_UPDATED")
    KL:Fire("LOOT_UPDATED")
    KL:After(0.3, KL.Loot.AutoGive)
    if not cur.green then KL:After(1.5, Rolls.Next) end
end

local function NoReserverRolled(cur)
    local drop = cur.drop
    KL.Loot.Recheck(drop, cur.roll.eligible)
    if drop.result then return Settle(cur, drop.result.winner, "AUTO") end
    Rolls.current = nil
    if drop.decision.kind == "SR" then return Rolls.Start(drop) end
    Group.Announce("No reserver rolled on " .. drop.link .. ", so it's a free roll.")
    Rolls.StartFree(drop)
end

function Rolls.Conclude(cur)
    if not Rolls.Active(cur) then return end
    local drop, roll = cur.drop, cur.roll
    local result = Rules.Resolve(roll)

    if result.winner then
        local e = result.winner
        local how = roll.kind == "SR" and "SR" or e.tier
        local tierText = how == "SR" and "soft reserve" or TierName(drop, how)
        if KL.Session.NoReserves() and not cur.green then
            Group.Announce(string.format("Highest roll on %s: %s (%s %s).", drop.link, e.name, tierText, Rules.Describe(e)), true)
        else
            Group.Announce(string.format("%s wins %s (%s %s).", e.name, drop.link, tierText, Rules.Describe(e)), not cur.green)
        end
        Settle(cur, e.name, how, e.score)
    elseif result.tie then
        local best = Rules.Ranked(roll)[1]
        Group.Announce(string.format("Tie on %s between %s at %s. Roll again!", drop.link, table.concat(result.tie, " and "), Rules.Describe(best)), not cur.green)
        if cur.green then Rolls.greens[cur.id] = nil else Rolls.current = nil end
        Open(drop, Rules.Reroll(roll, result.tie), cur.green and KL.db.settings.greenRollTime or KL.db.settings.rollTime, nil, cur.tag)
    elseif roll.kind == "SR" and not roll.only then
        NoReserverRolled(cur)
    else
        local de = KL.db.settings.disenchanter
        Group.Announce(string.format("Nobody rolled on %s, it goes to %s for disenchanting.", drop.link, de or "the disenchanter"))
        Settle(cur, de, "DE")
    end
end

function Rolls.Close()
    if Rolls.current then Rolls.Conclude(Rolls.current) end
end

function Rolls.CloseDrop(drop)
    local cur = Rolls.ForDrop(drop)
    if cur then Rolls.Conclude(cur) end
end

function Rolls.Remaining(cur)
    cur = cur or Rolls.current or Rolls.incoming
    if not cur then return 0 end
    return math.max(0, math.ceil(cur.endsAt - GetTime()))
end

Rolls.queue = {}

function Rolls.StartAll(drops)
    wipe(Rolls.queue)
    local greens = 0
    for _, drop in ipairs(drops) do
        if not drop.result and drop.status ~= "ROLLING" then
            if IsGreen(drop) then
                if Rolls.StartGreen(drop) then greens = greens + 1 end
            else
                table.insert(Rolls.queue, drop)
            end
        end
    end
    if greens == 0 and #Rolls.queue == 0 then
        KL:Print("Nothing left to roll for.")
        return
    end
    Rolls.Next()
end

function Rolls.Next()
    if Rolls.current then return end
    while Rolls.queue[1] do
        local drop = table.remove(Rolls.queue, 1)
        if not drop.result and drop.status ~= "ROLLING" and Rolls.Start(drop) then return end
    end
end

function Rolls.Queued()
    return #Rolls.queue
end

function Rolls.GreenCount()
    local n = 0
    for _ in pairs(Rolls.greens) do n = n + 1 end
    return n
end

local function AddRoll(cur, name, tier, value, how)
    local ok
    if cur.green then
        ok = Rules.AcceptTier(cur.roll, name, value, tier)
        if ok then Group.Announce(string.format("%s rolls %s %d on #%d %s %s.", name, TierName(cur.drop, tier), value, cur.tag, cur.drop.link, how)) end
    else
        local r = tier == "OS" and Rules.OS or Rules.MS
        ok = Rules.AcceptRoll(cur.roll, name, value, r.min, r.max)
        if ok then Group.Announce(string.format("%s rolls %d (%d-%d) %s.", name, value, r.min, r.max, how)) end
    end
    if ok then KL:Fire("ROLL_UPDATED") end
    return ok
end

local TIERS = { "MS", "OS" }

function Rolls.HandleRoll(roller, value, low, high)
    local member = Group.Find(roller)
    if not member then return end
    for _, cur in pairs(Rolls.greens) do
        for _, tier in ipairs(TIERS) do
            local rangeLow, rangeHigh = Rolls.GreenRange(cur.tag, tier)
            if low == rangeLow and high == rangeHigh then
                if Rules.AcceptTier(cur.roll, member.name, value - rangeLow + 1, tier) then KL:Fire("ROLL_UPDATED") end
                return
            end
        end
    end
    local cur = Rolls.current
    if not cur then return end
    local ok, why = Rules.AcceptRoll(cur.roll, member.name, value, low, high)
    if ok then
        KL:Fire("ROLL_UPDATED")
    else
        KL:Debug("Ignored roll from %s: %s", member.name, why)
    end
end

KL:RegisterEvent("CHAT_MSG_SYSTEM", function(message)
    if not Rolls.current and not next(Rolls.greens) then return end
    if not KL.Readable(message) then
        if not Rolls.hiddenRolls then
            Rolls.hiddenRolls = true
            KL:Print("The game is hiding /roll results from addons here. Raiders' roll buttons now roll through your addon; enter other rolls with the ... button > Enter a roll.")
        end
        return
    end
    local name, value, low, high = Rolls.Parse(message)
    if name then Rolls.HandleRoll(name, value, low, high) end
end)

function Rolls.HandleJoin(name, id, tier)
    local cur = Find(id)
    if not cur then return end
    local member = Group.Find(name)
    if not member then return end
    KL:After((cur.green or Rolls.hiddenRolls) and 0 or 3, function()
        if not Rolls.Active(cur) or cur.roll.entries[member.name] then return end
        local r = (cur.green or tier ~= "OS") and Rules.MS or Rules.OS
        AddRoll(cur, member.name, tier, math.random(r.min, r.max), "(rolled by the loot master's addon)")
    end)
end

function Rolls.HandleWhisper(text, sender)
    text, sender = KL.Text(text), KL.Text(sender)
    if not text or not sender or not next(Rolls.greens) then return end
    local word, num = string.match(string.lower(text), "^%s*(%a+)%s*#?(%d*)%s*$")
    local tier = (word == "need" or word == "n") and "MS" or ((word == "greed" or word == "g") and "OS") or nil
    if not tier then return end
    local cur
    if num ~= "" then
        for _, g in pairs(Rolls.greens) do
            if g.tag == tonumber(num) then cur = g end
        end
    elseif Rolls.GreenCount() == 1 then
        cur = select(2, next(Rolls.greens))
    end
    if not cur then
        Group.Whisper(sender, "Which item? Whisper its number from the roll announcement, e.g. \"need 1\" or \"greed 2\".")
        return
    end
    local member = Group.Find(sender)
    if not member then return end
    if cur.roll.entries[member.name] then
        Group.Whisper(sender, "You already rolled on #" .. cur.tag .. ".")
        return
    end
    AddRoll(cur, member.name, tier, math.random(1, 100), "(whispered)")
end

KL:RegisterEvent("CHAT_MSG_WHISPER", Rolls.HandleWhisper)

function Rolls.Enter(name, value, tier, drop)
    local cur = RollFor(drop)
    if not cur then
        if not drop then KL:Print("No roll is running.") end
        return false
    end
    local member = Group.Find(name)
    value = tonumber(value)
    if not member or not value then return false end
    local r = (cur.green or tier ~= "OS") and Rules.MS or Rules.OS
    if value < r.min or value > r.max then
        KL:Print("That roll is between %s and %s.", r.min, r.max)
        return false
    end
    local ok, why
    if cur.green then
        ok, why = Rules.AcceptTier(cur.roll, member.name, value, tier)
    else
        ok, why = Rules.AcceptRoll(cur.roll, member.name, value, r.min, r.max)
    end
    if ok then
        KL:Print("Entered %s's roll: %s.", member.name, value)
        KL:Fire("ROLL_UPDATED")
    else
        KL:Print("Couldn't enter that roll: %s.", why)
    end
    return ok
end

Comm:RegisterHandler("J", function(name, f)
    Rolls.HandleJoin(name, f[2], f[3] == "OS" and "OS" or "MS")
end)

function Rolls.CanRoll(ask)
    ask = ask or Rolls.incoming
    if not ask then return false end
    if #ask.names == 0 then return true end
    for _, n in ipairs(ask.names) do
        if KL.IsMe(n) then return true end
    end
    return false
end

function Rolls.Asks()
    local list = {}
    for _, ask in pairs(Rolls.asks) do
        if Rolls.CanRoll(ask) then list[#list + 1] = ask end
    end
    table.sort(list, function(a, b)
        if (a.kind == "NG") ~= (b.kind == "NG") then return b.kind == "NG" end
        return (a.tag or 0) < (b.tag or 0)
    end)
    return list
end

local function Changed()
    Rolls.incoming = Rolls.Asks()[1]
    KL:Fire("INCOMING_ROLL")
end

local answered = {}
local rollItems = {}

function Rolls.Pass(ask)
    ask = ask or Rolls.incoming
    if not ask then return end
    answered[ask.id] = true
    Rolls.asks[ask.id] = nil
    Changed()
end

function Rolls.DoRoll(tier, ask)
    ask = ask or Rolls.incoming
    if not ask then return end
    if ask.kind ~= "NG" and ask.mode ~= "A" then
        local r = tier == "OS" and Rules.OS or Rules.MS
        RandomRoll(r.min, r.max)
    end
    if Find(ask.id) then
        Rolls.HandleJoin(KL.PlayerName(), ask.id, tier)
    else
        Comm:Send(table.concat({ "J", ask.id, tier }, "^"), "ALERT")
    end
    Rolls.Pass(ask)
end

function Rolls.Receive(id, itemID, kind, seconds, names, mode, tag, tier)
    if answered[id] then return end
    local ask = { id = id, itemID = itemID, kind = kind, endsAt = GetTime() + (seconds or 20), names = names, mode = mode, tag = tonumber(tag), tier = tier }
    rollItems[id] = itemID
    if kind ~= "NG" then
        for key, other in pairs(Rolls.asks) do
            if other.kind ~= "NG" then Rolls.asks[key] = nil end
        end
    end
    Rolls.asks[id] = ask
    Changed()
end

function Rolls.ClosedRoll(id)
    if Rolls.asks[id] then
        Rolls.asks[id] = nil
        Changed()
    end
end

function Rolls.ForgetAsks()
    wipe(Rolls.asks)
    Changed()
end

local function FromLootMaster(name)
    local s = KL.DB:Session()
    local ml = s and s.ml or Group.MasterLooter()
    return ml ~= nil and KL.SameName(ml, name)
end

Comm:RegisterHandler("O", function(name, f)
    if not FromLootMaster(name) then return end
    local names = {}
    for n in string.gmatch(f[6] or "", "[^,]+") do names[#names + 1] = n end
    Rolls.Receive(f[2], tonumber(f[3]), f[4], tonumber(f[5]), names, f[7], f[8], f[9])
end)

Comm:RegisterHandler("ON", function(name, f)
    local ask = Rolls.asks[f[2]]
    if not ask or not FromLootMaster(name) then return end
    for n in string.gmatch(f[3] or "", "[^,]+") do ask.names[#ask.names + 1] = n end
    Changed()
end)

Comm:RegisterHandler("C", function(name, f)
    if not FromLootMaster(name) then return end
    Rolls.ClosedRoll(f[2])
    if f[3] ~= "" and KL.IsMe(f[3]) then
        KL:Print("You won %s!", rollItems[f[2]] and KL.ItemText(rollItems[f[2]]) or "the roll")
    end
end)
