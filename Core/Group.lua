local _, KL = ...

local Group = {}
KL.Group = Group

local LOOT_METHODS = { [0] = "freeforall", [1] = "roundrobin", [2] = "master", [3] = "group", [4] = "needbeforegreed", [5] = "personalloot" }

local function Plain(value)
    if KL.Readable(value) then return value end
end

local function Flag(value)
    value = Plain(value)
    return value and true or false
end

function Group.InRaid()
    return IsInRaid and IsInRaid() or false
end

function Group.InGroup()
    return (IsInGroup and IsInGroup()) or Group.InRaid()
end

function Group.Channel()
    if Group.InRaid() then return "RAID" end
    if Group.InGroup() then return "PARTY" end
end

local function KeyFrom(api, ...)
    if not api then return nil end
    local ok, n = pcall(api, ...)
    return ok and KL.NameKey(n) or nil
end

local function Full(key)
    return key ~= nil and string.find(key, " ", 1, true) ~= nil
end

function Group.UnitKey(unit)
    if UnitIsUnit and Flag(UnitIsUnit(unit, "player")) then return KL.PlayerName() end
    local a = KeyFrom(GetUnitName, unit, true)
    if Full(a) then return a end
    local b = KeyFrom(UnitFullName, unit)
    if Full(b) then return b end
    local c = KeyFrom(UnitName, unit)
    if Full(c) then return c end
    return a or b or c
end

function Group.Members()
    local list = {}
    if Group.InRaid() then
        for i = 1, (GetNumGroupMembers() or 0) do
            local raw, rank, _, _, _, class, zone, online, _, _, isML = GetRaidRosterInfo(i)
            local name = KL.NameKey(raw)
            if name then
                local unit = "raid" .. i
                if Flag(UnitIsUnit and UnitIsUnit(unit, "player")) then KL.LearnPlayerName(name) end
                list[#list + 1] = { name = name, class = KL.Text(class), online = Flag(online), rank = Plain(rank) or 0, isML = Flag(isML), unit = unit, zone = KL.Text(zone) }
            end
        end
    elseif Group.InGroup() then
        local method, partyID = Group.LootMethod()
        local units = { "player" }
        for i = 1, 4 do units[#units + 1] = "party" .. i end
        for i, unit in ipairs(units) do
            if Flag(UnitExists(unit)) then
                local _, class = UnitClass(unit)
                list[#list + 1] = {
                    name = Group.UnitKey(unit),
                    class = KL.Text(class),
                    online = not UnitIsConnected or Flag(UnitIsConnected(unit)),
                    rank = Flag(UnitIsGroupLeader and UnitIsGroupLeader(unit)) and 2 or 0,
                    isML = method == "master" and partyID == i - 1,
                    unit = unit,
                }
            end
        end
    end
    return list
end

function Group.Find(name, members)
    members = members or Group.Members()
    local key = KL.NameKey(name)
    if not key then return nil end
    for _, m in ipairs(members) do
        if m.name == key then return m end
    end
    local found
    for _, m in ipairs(members) do
        if KL.SameName(m.name, key) then
            if found then return nil end
            found = m
        end
    end
    return found
end

function Group.IsMember(name, members)
    return Group.Find(name, members) ~= nil
end

function Group.LootMethod()
    local method, partyID, raidID
    if GetLootMethod then
        method, partyID, raidID = GetLootMethod()
    elseif C_PartyInfo and C_PartyInfo.GetLootMethod then
        method, partyID, raidID = C_PartyInfo.GetLootMethod()
        if type(method) == "number" and KL.Readable(method) then method = LOOT_METHODS[method] end
    end
    return KL.Text(method), Plain(partyID), Plain(raidID)
end

function Group.MasterLooter(members)
    local method, _, raidID = Group.LootMethod()
    if method ~= "master" then return nil end
    local indexed
    for _, m in ipairs(members or Group.Members()) do
        if m.isML then return m.name end
        if raidID and m.unit == "raid" .. raidID then indexed = m.name end
    end
    return indexed
end

function Group.IsMasterLooting()
    return Group.LootMethod() == "master"
end

function Group.IAmMasterLooter(members)
    local ml = Group.MasterLooter(members)
    return ml ~= nil and KL.IsMe(ml)
end

function Group.OtherMasterLooter()
    local ml = Group.MasterLooter()
    return ml and not KL.IsMe(ml) and ml or nil
end

function Group.RunsLoot(name)
    if not Group.IsMasterLooting() then return false end
    local members = Group.Members()
    local m, ml = Group.Find(name, members), Group.MasterLooter(members)
    return m ~= nil and (m.name == ml or not ml and m.rank == 2)
end

local LOWEST_OFFICER_RANK = "hearth-caller"

local function OfficerRankIndex()
    local count = Plain(GuildControlGetNumRanks and GuildControlGetNumRanks()) or 0
    for i = 1, count do
        local name = KL.Text(GuildControlGetRankName(i))
        if name and string.lower(name) == LOWEST_OFFICER_RANK then return i - 1 end
    end
    return 1
end

function KL.IsOfficer()
    if not (IsInGuild and IsInGuild()) then return false end
    local rankIndex = Plain((select(3, GetGuildInfo("player"))))
    return type(rankIndex) == "number" and rankIndex <= OfficerRankIndex()
end

function Group.LootThreshold()
    local value = GetLootThreshold and GetLootThreshold()
    return Plain(value)
end

function Group.SetLootThreshold(quality)
    local set = (C_PartyInfo and C_PartyInfo.SetLootThreshold) or SetLootThreshold
    if set then set(quality) end
end

function Group.IAmLeader()
    return Flag(UnitIsGroupLeader and UnitIsGroupLeader("player"))
end

function Group.IsManager(name, members)
    local m = Group.Find(name, members)
    return m ~= nil and (m.rank >= 1 or m.isML)
end

function Group.CanRaidWarn()
    if not Group.InRaid() then return false end
    return (UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) or false
end

Group.MAX_CHAT = 255

local function FindLink(text, pos)
    local from = pos
    while true do
        local h = string.find(text, "|H", from, true)
        if not h then return nil end
        local _, e = string.find(text, "^|H.-|h.-|h", h)
        if e then
            local lookFrom = math.max(pos, h - 40)
            local before = string.sub(text, lookFrom, h - 1)
            local c = string.find(before, "|c%x%x%x%x%x%x%x%x$") or string.find(before, "|cn[^:|]*:$")
            if string.sub(text, e + 1, e + 2) == "|r" then e = e + 2 end
            return c and (lookFrom + c - 1) or h, e
        end
        from = h + 2
    end
end
Group.FindLink = FindLink

function Group.SplitChat(text, limit)
    limit = limit or Group.MAX_CHAT
    text = tostring(text or "")
    if #text <= limit then return { text } end
    local pieces, pos = {}, 1
    while pos <= #text do
        local s, e = FindLink(text, pos)
        local plain = string.sub(text, pos, s and s - 1 or #text)
        for word in string.gmatch(plain, "%S*%s*") do
            if word ~= "" then pieces[#pieces + 1] = word end
        end
        if not s then break end
        pieces[#pieces + 1] = string.sub(text, s, e)
        pos = e + 1
    end
    local lines, line = {}, ""
    local function Flush()
        local trimmed = strtrim(line)
        if trimmed ~= "" then lines[#lines + 1] = trimmed end
        line = ""
    end
    for _, piece in ipairs(pieces) do
        if #line + #strtrim(piece) > limit then Flush() end
        while #piece > limit do
            lines[#lines + 1] = string.sub(piece, 1, limit)
            piece = string.sub(piece, limit + 1)
        end
        line = line .. piece
    end
    Flush()
    return lines
end

function Group.ChatLocked()
    return Flag(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown())
end

local LOCKED_RETRY = 5
local unsent = {}

local function SendChat()
    if Group.ChatLocked() then
        KL:After(LOCKED_RETRY, SendChat)
        return
    end
    local lines = unsent
    unsent = {}
    for _, l in ipairs(lines) do SendChatMessage(l.text, l.channel, nil, l.target) end
end

local function Say(text, channel, target)
    local waiting = #unsent > 0
    for _, line in ipairs(Group.SplitChat(text)) do unsent[#unsent + 1] = { text = line, channel = channel, target = target } end
    if not waiting then SendChat() end
end

function Group.Announce(text, warn)
    local channel = Group.Channel()
    if not channel or not KL.db.settings.announce then
        KL:Print(text)
        return
    end
    if warn and KL.db.settings.raidWarning and Group.CanRaidWarn() then channel = "RAID_WARNING" end
    Say(text, channel)
end

function Group.Whisper(target, text)
    Say(text, "WHISPER", target)
end
