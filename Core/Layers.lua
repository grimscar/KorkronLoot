local _, KL = ...

local Layers = {}
KL.Layers = Layers

local Comm, Group = KL.Comm, KL.Group

local mine = { moving = false, instance = false }
Layers.mine = mine
Layers.others = {}

Layers.STATUS = {
    split = { order = 1, label = "|cffff6060Other layer|r" },
    moving = { order = 2, label = "|cffffd100Moving soon|r" },
    unknown = { order = 3, label = "|cff9d9d9dUnknown|r" },
    together = { order = 4, label = "|cff40ff40Looks together|r" },
    zone = { order = 5, label = "|cff9d9d9dOther zone|r" },
    instance = { order = 6, label = "|cff9d9d9dIn an instance|r" },
    offline = { order = 7, label = "|cff9d9d9dOffline|r" },
}

local pending
local lastShared
local alerted
local wasGrouped = false

function Layers.ParseGUID(guid)
    guid = KL.Text(guid)
    if not guid then return nil end
    local kind, server, npc = string.match(guid, "^(%a+)%-%d+%-(%d+)%-%d+%-%d+%-(%d+)%-")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    server = tonumber(server)
    if server == 0 then return nil end
    return server, tonumber(npc)
end

local function Changed()
    KL:Debounce("layersShare", 2, Layers.Share)
    KL:Debounce("layersAlert", 10, Layers.Alert)
    KL:Fire("LAYERS_UPDATED")
end

local function Read(unit)
    if mine.instance then return end
    local server, npc = Layers.ParseGUID(UnitGUID(unit))
    if not server then return end
    if server == mine.server then
        pending = nil
    elseif not mine.server or (pending and pending.server == server and pending.npc ~= npc) then
        KL:Debug("Layers: now on server %s (NPC %s).", server, npc)
        mine.server, pending = server, nil
        Changed()
    else
        pending = { server = server, npc = npc }
    end
end

local function UpdatePlace()
    local inside = IsInInstance()
    inside = not KL.Readable(inside) or (inside and true or false)
    local zone = KL.Text(GetRealZoneText())
    if zone == "" then zone = nil end
    if zone == mine.zone and inside == mine.instance then return end
    mine.zone, mine.instance, mine.server, pending = zone, inside, nil, nil
    Changed()
end

function Layers.Share(force)
    local state = mine.moving and "m" or (mine.instance and "i" or "-")
    local msg = table.concat({ "L", mine.zone or "", mine.server or 0, state }, "^")
    if msg == lastShared and not force then return end
    if Comm:Send(msg, "BULK") then lastShared = msg end
end

Comm:RegisterHandler("L", function(name, f)
    local server = tonumber(f[3])
    if server == 0 then server = nil end
    Layers.others[name] = {
        zone = f[2] ~= "" and f[2] or nil,
        server = server,
        moving = f[4] == "m",
        instance = f[4] == "i",
    }
    KL:Debug("Layers: %s is in %s on server %s (%s).", name, f[2], f[3], f[4])
    KL:Debounce("layersAlert", 10, Layers.Alert)
    KL:Fire("LAYERS_UPDATED")
end)

Comm:RegisterHandler("Q", function()
    KL:Debounce("layersAnswer", 3 + math.random() * 3, function() Layers.Share(true) end)
end)

local function GroupChanged()
    local grouped = Group.InGroup()
    if grouped and not wasGrouped then
        Layers.Share(true)
    elseif not grouped then
        wipe(Layers.others)
        lastShared, alerted = nil, nil
    end
    wasGrouped = grouped
    KL:Debounce("layersAlert", 10, Layers.Alert)
    KL:Fire("LAYERS_UPDATED")
end

local function ReadingOf(name)
    if KL.IsMe(name) then return mine end
    local reading = Layers.others[name]
    if reading then return reading end
    for key, r in pairs(Layers.others) do
        if KL.SameName(key, name) then return r end
    end
end

local function Reference(members)
    for _, m in ipairs(members) do
        if m.rank == 2 then
            local r = ReadingOf(m.name)
            if r and r.server and r.zone == mine.zone then return r end
        end
    end
    return mine
end

local function StatusOf(m, r, ref)
    if not m.online then return "offline" end
    if not r then return "unknown", "No Kor'kron Loot 1.6.0 or newer" end
    if r.moving then return "moving" end
    if r.instance then return "instance", r.zone end
    if r.zone ~= mine.zone then return "zone", r.zone end
    if not r.server then return "unknown", "Hasn't seen an NPC yet" end
    if not ref.server then return "unknown", "You haven't seen an NPC yet" end
    if r.server ~= ref.server then return "split" end
    return "together"
end

function Layers.Rows(members)
    members = members or Group.Members()
    local ref = Reference(members)
    local rows = {}
    for _, m in ipairs(members) do
        if m.name then
            local status, note = StatusOf(m, ReadingOf(m.name), ref)
            rows[#rows + 1] = { name = m.name, class = m.class, leader = m.rank == 2, status = status, note = note }
        end
    end
    table.sort(rows, function(a, b)
        local x, y = Layers.STATUS[a.status].order, Layers.STATUS[b.status].order
        if x ~= y then return x < y end
        return a.name < b.name
    end)
    return rows
end

function Layers.Alert()
    local split = {}
    for _, row in ipairs(Layers.Rows()) do
        if row.status == "split" then split[#split + 1] = row.name end
    end
    local text
    if Group.IAmLeader() then
        if #split > 0 then text = "On another layer from you: " .. table.concat(split, ", ") .. "." end
    else
        for _, name in ipairs(split) do
            if KL.IsMe(name) then
                text = "You're on a different layer from your group leader. If the game offers to refresh your world, accept it. If not, leaving and rejoining the group may help."
            end
        end
    end
    if text and text ~= alerted then KL:Print("%s", text) end
    alerted = text
end

local function MoveNow()
    if not (mine.moving and KL.db.settings.layerAutoMove and Group.InGroup()) then return end
    if mine.instance or InCombatLockdown() then return end
    KL:Debug("Layers: taking the move the game has waiting.")
    C_PlayerInteractionManager.ShardTransferConfirm()
end

local function SetMoving(moving)
    KL:Debug("Layers: the game says a move is %s.", moving and "coming" or "off")
    mine.moving = moving
    Changed()
end

local function OnBlocked(addon, action)
    action = KL.Text(action)
    if addon ~= KL.name or not action or not string.find(action, "ShardTransferConfirm", 1, true) then return end
    KL.db.settings.layerAutoMove = false
    KL:Print("The game blocked the automatic layer move, so that setting is now off. Use the game's own refresh prompt instead.")
    KL:Fire("LAYERS_UPDATED")
end

KL:RegisterEvent("ADDON_ACTION_BLOCKED", OnBlocked)
KL:RegisterEvent("ADDON_ACTION_FORBIDDEN", OnBlocked)

KL:RegisterEvent("SHARD_TRANSFER_IMMINENT", function()
    SetMoving(true)
    MoveNow()
end)
KL:RegisterEvent("SHARD_TRANSFER_CANCELLED", function() SetMoving(false) end)
KL:RegisterEvent("SHARD_TRANSFER", function()
    KL:Debug("Layers: the game moved us.")
    mine.moving, mine.server, pending = false, nil, nil
    Changed()
end)
KL:RegisterEvent("PLAYER_REGEN_ENABLED", MoveNow)

KL:RegisterEvent("PLAYER_TARGET_CHANGED", function() Read("target") end)
KL:RegisterEvent("UPDATE_MOUSEOVER_UNIT", function() Read("mouseover") end)
KL:RegisterEvent("NAME_PLATE_UNIT_ADDED", Read)
KL:RegisterEvent("ZONE_CHANGED_NEW_AREA", UpdatePlace)
KL:RegisterEvent("GROUP_ROSTER_UPDATE", function() KL:Debounce("layersGroup", 2, GroupChanged) end)
KL:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    UpdatePlace()
    wasGrouped = false
    KL:After(4, GroupChanged)
end)
