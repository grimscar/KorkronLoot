local _, KL = ...

local Comm = {}
KL.Comm = Comm

Comm.PREFIX = "KRLOOT"

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(Comm.PREFIX)
elseif RegisterAddonMessagePrefix then
    RegisterAddonMessagePrefix(Comm.PREFIX)
end

local CPS, BURST, OVERHEAD = 800, 2000, 25
local MAX_MESSAGE = 255
Comm.MAX_MESSAGE = MAX_MESSAGE
local PRIORITIES = { "ALERT", "NORMAL", "BULK" }
local queues = { ALERT = {}, NORMAL = {}, BULK = {} }
local bucket = BURST

local TRY_AGAIN = { [3] = true, [8] = true, [11] = true }

local function RawSend(msg, channel)
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        return C_ChatInfo.SendAddonMessage(Comm.PREFIX, msg, channel)
    elseif SendAddonMessage then
        return SendAddonMessage(Comm.PREFIX, msg, channel)
    end
end

local pump = CreateFrame("Frame")
pump:Hide()
pump:SetScript("OnUpdate", function(self, elapsed)
    bucket = math.min(BURST, bucket + CPS * elapsed)
    for _, prio in ipairs(PRIORITIES) do
        local q = queues[prio]
        while q[1] do
            local item = q[1]
            local cost = #item.msg + OVERHEAD
            if bucket < cost then return end
            local channel = item.channel or KL.Group.Channel()
            if not channel or (channel == "GUILD" and not IsInGuild()) then
                table.remove(q, 1)
            else
                local result = RawSend(item.msg, channel)
                if type(result) == "number" and TRY_AGAIN[result] then
                    bucket = 0
                    return
                end
                table.remove(q, 1)
                bucket = bucket - cost
            end
        end
    end
    self:Hide()
end)

function Comm:Send(msg, prio, channel)
    if channel == "GUILD" then
        if not IsInGuild() then return false end
    elseif not KL.Group.Channel() then
        return false
    end
    if #msg > MAX_MESSAGE then
        KL:Debug("Dropped oversized message (%s bytes).", #msg)
        return false
    end
    table.insert(queues[prio] or queues.NORMAL, { msg = msg, channel = channel })
    pump:Show()
    return true
end

local function StartsWith(item, head)
    return string.sub(item.msg, 1, #head) == head
end

local function IsWaiting(head)
    for _, q in pairs(queues) do
        for _, item in ipairs(q) do
            if StartsWith(item, head) then return true end
        end
    end
    return false
end

function Comm:Unqueue(head)
    for _, q in pairs(queues) do
        for i = #q, 1, -1 do
            if StartsWith(q[i], head) then table.remove(q, i) end
        end
    end
end

function Comm:SendLatest(head, rest, prio)
    if prio == "BULK" and IsWaiting(head) then return end
    self:Unqueue(head)
    self:Send(head .. rest, prio)
end

function Comm:SendList(head, entries, sep, prio, channel)
    local msg, sent = head, false
    for _, e in ipairs(entries) do
        if #msg + #e + #sep > MAX_MESSAGE and msg ~= head then
            self:Send(msg, prio, channel)
            sent = true
            msg = head
        end
        msg = msg .. (msg == head and "" or sep) .. e
    end
    if msg ~= head or not sent then self:Send(msg, prio, channel) end
end

function Comm.Whole(s, low, high)
    local n = tonumber(s)
    return n and n == math.floor(n) and n >= low and n <= high and n or nil
end

local PART = 180

function Comm:SendParts(head, text, prio, channel)
    local n = math.max(1, math.ceil(#text / PART))
    for i = 1, n do
        self:Send(table.concat({ head, i, n, string.sub(text, (i - 1) * PART + 1, i * PART) }, "^"), prio, channel)
    end
end

function Comm.Assembler(keepFor)
    local pending = {}
    return function(key, i, n, chunk)
        local clock = GetTime()
        for k, p in pairs(pending) do
            if clock - p.time > keepFor then pending[k] = nil end
        end
        local p = pending[key]
        if not p or p.n ~= n then
            p = { n = n, got = 0, chunks = {} }
            pending[key] = p
        end
        p.time = clock
        if p.chunks[i] then return nil end
        p.chunks[i], p.got = chunk, p.got + 1
        if p.got < n then return nil end
        pending[key] = nil
        return table.concat(p.chunks, "", 1, n)
    end
end

local handlers = {}
local GROUP_CHANNELS = { RAID = true, PARTY = true, INSTANCE_CHAT = true }

function Comm:RegisterHandler(cmd, fn)
    handlers[cmd] = handlers[cmd] or {}
    table.insert(handlers[cmd], fn)
end

function Comm.Split(msg)
    local fields, pos = {}, 1
    while true do
        local a = string.find(msg, "^", pos, true)
        if not a then
            fields[#fields + 1] = string.sub(msg, pos)
            return fields
        end
        fields[#fields + 1] = string.sub(msg, pos, a - 1)
        pos = a + 1
    end
end

Comm.heard = {}

function Comm.Dispatch(msg, sender, channel)
    local name = KL.NameKey(sender)
    if not name or not KL.db then return end
    if KL.IsMe(name) then
        KL.LearnPlayerName(name)
        return
    end
    Comm.heard[name] = true
    local guildCommand = string.sub(msg, 1, 1) == "G"
    if (channel == "GUILD") ~= guildCommand then return end
    local fields = Comm.Split(msg)
    local list = handlers[fields[1]]
    if not list then return end
    for i = 1, #list do
        KL.Safe(list[i], name, fields, sender)
    end
end

KL:RegisterEvent("CHAT_MSG_ADDON", function(prefix, msg, channel, sender)
    msg, sender = KL.Text(msg), KL.Text(sender)
    if prefix ~= Comm.PREFIX or not (GROUP_CHANNELS[channel] or channel == "GUILD") or not msg or not sender then return end
    Comm.Dispatch(msg, sender, channel)
end)
