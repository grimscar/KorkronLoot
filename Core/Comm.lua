-- Kor'kron Loot: addon messages with a bandwidth-limited send queue. Run traffic goes to the
-- raid or party; the guild loot ledger (commands starting with "G") goes to the guild.
local _, KL = ...

local Comm = {}
KL.Comm = Comm

Comm.PREFIX = "KRLOOT"

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(Comm.PREFIX)
elseif RegisterAddonMessagePrefix then
    RegisterAddonMessagePrefix(Comm.PREFIX)
end

-- token bucket, same budget ChatThrottleLib uses: ~800 bytes/s sustained
local CPS, BURST, OVERHEAD = 800, 2000, 25
local MAX_MESSAGE = 255
local PRIORITIES = { "ALERT", "NORMAL", "BULK" }
local queues = { ALERT = {}, NORMAL = {}, BULK = {} }
local bucket = BURST

-- Enum.SendAddonMessageResult values that mean "try again later"
local THROTTLED = { [3] = true, [8] = true }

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
            -- the group may have changed while this waited
            local channel = item.channel or KL.Group.Channel()
            if not channel or (channel == "GUILD" and not IsInGuild()) then
                table.remove(q, 1)
            else
                local result = RawSend(item.msg, channel)
                if type(result) == "number" and THROTTLED[result] then
                    bucket = 0 -- the server pushed back; retry once the bucket refills
                    return
                end
                table.remove(q, 1)
                bucket = bucket - cost
            end
        end
    end
    self:Hide()
end)

-- run messages go to the whole group (messages meant for one player carry their name);
-- channel "GUILD" is for the loot ledger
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

-- send "head" followed by as many entries as fit, splitting into several messages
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

-- receiving --------------------------------------------------------------------

local handlers = {}
local GROUP_CHANNELS = { RAID = true, PARTY = true, INSTANCE_CHAT = true }

-- fn(senderName, fields, rawSender); fields = the message split on "^"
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

function Comm.Dispatch(msg, sender, channel)
    local name = KL.NameKey(sender)
    if not name or not KL.db then return end
    if KL.IsMe(name) then
        KL.LearnPlayerName(name)
        return
    end
    -- ledger traffic only over the guild channel, run traffic only within the group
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
