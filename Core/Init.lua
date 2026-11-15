local ADDON_NAME, KL = ...

KorkronLoot = KL

local GetMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata

KL.name = ADDON_NAME
KL.version = (GetMetadata and GetMetadata(ADDON_NAME, "Version")) or "dev"
KL.PROTOCOL = 1
KL.TITLE = "|cffc41f3bKor'kron|r Loot"

local CHAT_TAG = "|cffc41f3bKor'kron Loot:|r "

local function Format(fmt, ...)
    local n = select("#", ...)
    if n == 0 then return tostring(fmt) end
    local args = { ... }
    for i = 1, n do args[i] = tostring(args[i]) end
    return string.format(fmt, unpack(args, 1, n))
end

function KL:Print(fmt, ...)
    DEFAULT_CHAT_FRAME:AddMessage(CHAT_TAG .. Format(fmt, ...))
end

function KL:Debug(fmt, ...)
    if not (self.db and self.db.settings and self.db.settings.debug) then return end
    if KL.IsOfficer and not KL.IsOfficer() then return end
    DEFAULT_CHAT_FRAME:AddMessage("|cff888888[KL debug]|r " .. Format(fmt, ...))
end

function KL.Readable(value)
    return not (issecretvalue and issecretvalue(value))
end

function KL.Text(value)
    if type(value) == "string" and KL.Readable(value) then return value end
    return nil
end

KL.errors = {}

local function RecordError(err)
    err = tostring(err)
    for _, e in ipairs(KL.errors) do
        if e.message == err then
            e.count = e.count + 1
            return
        end
    end
    local first = #KL.errors == 0
    table.insert(KL.errors, { message = err, count = 1, time = time() })
    if #KL.errors > 20 then table.remove(KL.errors, 1) end
    if first and DEFAULT_CHAT_FRAME then
        local ok, officer = pcall(function() return KL.IsOfficer and KL.IsOfficer() end)
        officer = ok and officer
        DEFAULT_CHAT_FRAME:AddMessage("|cffc41f3bKor'kron Loot:|r something went wrong. "
            .. (officer and "Type |cffffd100/kl errors|r to see what, and send it to the addon author."
                or "If something isn't working, let an officer know."))
    end
end

local function Traceback(e)
    local stack = debugstack and debugstack(2, 4, 0)
    return tostring(e) .. (stack and ("\n" .. stack) or "")
end

function KL.Safe(fn, ...)
    local n = select("#", ...)
    local ok, result
    if n == 0 then
        ok, result = xpcall(fn, Traceback)
    else
        local args = { ... }
        ok, result = xpcall(function() return fn(unpack(args, 1, n)) end, Traceback)
    end
    if not ok then
        RecordError(result)
        return nil
    end
    return result
end

local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

function KL:RegisterEvent(event, handler)
    if not eventHandlers[event] then
        if not pcall(eventFrame.RegisterEvent, eventFrame, event) then return false end
        eventHandlers[event] = {}
    end
    table.insert(eventHandlers[event], handler)
    return true
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = eventHandlers[event]
    if not list then return end
    for i = 1, #list do
        KL.Safe(list[i], ...)
    end
end)

local callbacks = {}

function KL:On(message, fn)
    callbacks[message] = callbacks[message] or {}
    table.insert(callbacks[message], fn)
end

function KL:Fire(message, ...)
    local list = callbacks[message]
    if not list then return end
    for i = 1, #list do
        KL.Safe(list[i], ...)
    end
end

function KL:After(delay, fn)
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, function() KL.Safe(fn) end)
    else
        KL.Safe(fn)
    end
end

local debounceTokens = {}
function KL:Debounce(key, delay, fn)
    local token = (debounceTokens[key] or 0) + 1
    debounceTokens[key] = token
    self:After(delay, function()
        if debounceTokens[key] == token then fn() end
    end)
end

function KL:CancelDebounce(key)
    debounceTokens[key] = (debounceTokens[key] or 0) + 1
end

local throttleState = {}
function KL:Throttle(key, interval, fn)
    local st = throttleState[key]
    if not st then
        st = {}
        throttleState[key] = st
    end
    st.fn = fn
    if st.pending then return end
    st.pending = true
    local wait = math.max(0, (st.last or -interval) + interval - GetTime())
    self:After(wait, function()
        st.pending = false
        st.last = GetTime()
        st.fn()
    end)
end

local realmSuffix

local function RealmSuffix()
    if realmSuffix then return realmSuffix end
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if not realm or realm == "" then
        realm = string.gsub(GetRealmName() or "", "[%s%-']", "")
    end
    if realm == "" then return nil end
    realmSuffix = "-" .. realm
    return realmSuffix
end

function KL.NameKey(name)
    if not KL.Text(name) then return nil end
    name = strtrim(name)
    local suffix = RealmSuffix()
    if suffix and #name > #suffix and string.sub(name, -#suffix) == suffix then
        name = string.sub(name, 1, -#suffix - 1)
    end
    name = string.gsub(name, "[%s%-]+", " ")
    return name ~= "" and name or nil
end

function KL.FirstName(name)
    return name and (string.match(name, "^([^%s%-]+)") or name)
end

local function HasLastName(key)
    return key ~= nil and string.find(key, " ", 1, true) ~= nil
end

function KL.SameName(a, b)
    a, b = KL.NameKey(a), KL.NameKey(b)
    if not a or not b then return false end
    if a == b then return true end
    if HasLastName(a) and HasLastName(b) then return false end
    return string.lower(KL.FirstName(a)) == string.lower(KL.FirstName(b))
end

local playerKey

function KL.PlayerName()
    if playerKey then return playerKey end
    local candidates = {}
    if GetUnitName then
        local ok, n = pcall(GetUnitName, "player", true)
        if ok then candidates[#candidates + 1] = n end
    end
    if UnitNameUnmodified then candidates[#candidates + 1] = UnitNameUnmodified("player") end
    if UnitFullName then candidates[#candidates + 1] = (UnitFullName("player")) end
    for _, n in ipairs(candidates) do
        local key = KL.NameKey(n)
        if HasLastName(key) then
            playerKey = key
            return key
        end
    end
    return KL.NameKey(UnitName("player"))
end

function KL.LearnPlayerName(key)
    if key and not playerKey and HasLastName(key) and KL.FirstName(key) == UnitName("player") then
        playerKey = key
        KL:Debug("Your full name is %s.", key)
        return true
    end
    return false
end

function KL.IsMe(name)
    return name ~= nil and KL.SameName(name, KL.PlayerName())
end

function KL.ItemID(link)
    if type(link) == "number" and KL.Readable(link) then return link end
    link = KL.Text(link)
    return link and tonumber(string.match(link, "item:(%d+)"))
end

function KL.ItemInfo(itemID)
    if not itemID then return nil end
    local name, link, quality, _, _, _, _, _, _, icon
    if C_Item and C_Item.GetItemInfo then
        name, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
    elseif GetItemInfo then
        name, link, quality, _, _, _, _, _, _, icon = GetItemInfo(itemID)
    end
    return name, link, quality, icon
end

function KL.BindType(itemID)
    if not itemID then return nil end
    local bind
    if C_Item and C_Item.GetItemInfo then
        bind = select(14, C_Item.GetItemInfo(itemID))
    elseif GetItemInfo then
        bind = select(14, GetItemInfo(itemID))
    end
    if type(bind) == "number" and KL.Readable(bind) then return bind end
end

function KL.ItemIcon(itemID)
    local icon = itemID and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID))
        or (GetItemIcon and GetItemIcon(itemID)))
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function KL.PrimeItem(itemID)
    if not itemID then return end
    if C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(itemID)
    else
        KL.ItemInfo(itemID)
    end
end

function KL.ItemText(itemID)
    local _, link = KL.ItemInfo(itemID)
    if link then return link end
    KL.PrimeItem(itemID)
    local name = KL.db and KL.db.items and KL.db.items.names[itemID]
    return "[" .. (name or ("item " .. tostring(itemID))) .. "]"
end

function KL.StripCodes(s)
    s = string.gsub(tostring(s or ""), "|T.-|t", "")
    s = string.gsub(s, "|c%x%x%x%x%x%x%x%x", "")
    s = string.gsub(s, "|cn[^:|]*:", "")
    s = string.gsub(s, "|r", "")
    return strtrim(s)
end

function KL.LooseKey(s)
    s = string.lower(KL.StripCodes(s))
    s = string.gsub(s, "^the%s+", "")
    return (string.gsub(s, "[^%w]", ""))
end

function KL.CompareVersions(a, b)
    local pa, pb = {}, {}
    for n in string.gmatch(tostring(a or ""), "%d+") do pa[#pa + 1] = tonumber(n) end
    for n in string.gmatch(tostring(b or ""), "%d+") do pb[#pb + 1] = tonumber(n) end
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x < y and -1 or 1 end
    end
    return 0
end

function KL.ClassColorHex(classTag)
    local c = classTag and ((CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[classTag]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[classTag]))
    if not c then return "ffffff" end
    return string.format("%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255)
end

function KL.ColorName(name, classTag)
    return "|cff" .. KL.ClassColorHex(classTag) .. tostring(name) .. "|r"
end
