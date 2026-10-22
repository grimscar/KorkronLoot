-- Kor'kron Loot: who is in the group, who leads it and who is master looter.
local _, KL = ...

local Group = {}
KL.Group = Group

local LOOT_METHODS = { [0] = "freeforall", [1] = "roundrobin", [2] = "master", [3] = "group", [4] = "needbeforegreed", [5] = "personalloot" }

-- values the game hides inside instances read as unknown instead of breaking us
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

-- full name for a unit: the APIs disagree on Forever, so take whichever has a last name
function Group.UnitKey(unit)
    if UnitIsUnit and Flag(UnitIsUnit(unit, "player")) then return KL.PlayerName() end
    local first
    local tries = {
        function() return GetUnitName and GetUnitName(unit, true) end,
        function() return UnitFullName and (UnitFullName(unit)) end,
        function() return UnitName(unit) end,
    }
    for _, try in ipairs(tries) do
        local ok, n = pcall(try)
        local key = ok and KL.NameKey(n)
        if key then
            if string.find(key, " ", 1, true) then return key end
            first = first or key
        end
    end
    return first
end

-- { name, class, online, rank (2 leader, 1 assistant, 0), isML, unit }
function Group.Members()
    local list = {}
    if Group.InRaid() then
        for i = 1, (GetNumGroupMembers() or 0) do
            local raw, rank, _, _, _, class, _, online, _, _, isML = GetRaidRosterInfo(i)
            local name = KL.NameKey(raw)
            if name then
                local unit = "raid" .. i
                if Flag(UnitIsUnit and UnitIsUnit(unit, "player")) then KL.LearnPlayerName(name) end
                list[#list + 1] = { name = name, class = KL.Text(class), online = Flag(online), rank = Plain(rank) or 0, isML = Flag(isML), unit = unit }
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

-- the group member with this name: exact match first, then a unique first-name match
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
            if found then return nil end -- two people share that first name
            found = m
        end
    end
    return found
end

function Group.IsMember(name)
    return Group.Find(name) ~= nil
end

-- method name ("master", "group", ...) and the master looter's party index or raid index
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

function Group.MasterLooter()
    for _, m in ipairs(Group.Members()) do
        if m.isML then return m.name end
    end
end

function Group.IsMasterLooting()
    return Group.LootMethod() == "master"
end

function Group.IAmMasterLooter()
    local ml = Group.MasterLooter()
    return ml ~= nil and KL.IsMe(ml)
end

-- guild officers ------------------------------------------------------------------------
-- The addon's admin tools (/kl debug, /kl errors) are for the guild's in-game Officer rank and
-- up, the Guild Master included. Only the real guild rank counts, not Kor'kron titles.

local function OfficerRankIndex()
    local count = Plain(GuildControlGetNumRanks and GuildControlGetNumRanks()) or 0
    for i = 1, count do
        local name = KL.Text(GuildControlGetRankName(i))
        if name and string.lower(name) == "officer" then return i - 1 end
    end
    return 1 -- no rank named Officer: the rank right below the Guild Master
end

function KL.IsOfficer()
    if not (IsInGuild and IsInGuild()) then return false end
    local rankIndex = Plain((select(3, GetGuildInfo("player"))))
    return type(rankIndex) == "number" and rankIndex <= OfficerRankIndex()
end

-- the game's master loot threshold: items below it skip the master looter (2 = uncommon)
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

-- leader, assistant or master looter: allowed to run the loot session
function Group.IsManager(name)
    local m = Group.Find(name)
    return m ~= nil and (m.rank >= 1 or m.isML)
end

function Group.CanRaidWarn()
    if not Group.InRaid() then return false end
    return (UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) or false
end

-- chat announcements -----------------------------------------------------------------

function Group.Announce(text, warn)
    local channel = Group.Channel()
    if not channel or not KL.db.settings.announce then
        KL:Print(text)
        return
    end
    if warn and KL.db.settings.raidWarning and Group.CanRaidWarn() then channel = "RAID_WARNING" end
    SendChatMessage(text, channel)
end

function Group.Whisper(target, text)
    SendChatMessage(text, "WHISPER", nil, target)
end
