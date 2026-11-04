-- Kor'kron Loot: namespace, utilities, event dispatch and timers.
local ADDON_NAME, KL = ...

KorkronLoot = KL -- global handle for debugging and other addons in the pack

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

-- all format arguments are tostring()'d, so only use %s in messages
function KL:Print(fmt, ...)
    DEFAULT_CHAT_FRAME:AddMessage(CHAT_TAG .. Format(fmt, ...))
end

function KL:Debug(fmt, ...)
    if not (self.db and self.db.settings and self.db.settings.debug) then return end
    if KL.IsOfficer and not KL.IsOfficer() then return end -- debug output is an officer tool
    DEFAULT_CHAT_FRAME:AddMessage("|cff888888[KL debug]|r " .. Format(fmt, ...))
end

-- hidden values and errors --------------------------------------------------
-- Forever's client (like the newest WoW clients) can hide values from addons inside
-- instances: chat text, unit names and more come back as "secret values", and any string
-- work on one throws an error. Check with Readable/Text before touching game-provided text.

function KL.Readable(value)
    return not (issecretvalue and issecretvalue(value))
end

-- the value if it is a string we may read, else nil
function KL.Text(value)
    if type(value) == "string" and KL.Readable(value) then return value end
    return nil
end

-- WoW hides addon errors by default, so a failure would silently stop a feature. Everything
-- event-, timer-, message- and click-driven runs through Safe: errors are kept for /kl errors
-- and announced once in chat (again after /kl errors clear).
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
        -- /kl errors is an officer tool; everyone else is pointed to an officer
        local ok, officer = pcall(function() return KL.IsOfficer and KL.IsOfficer() end)
        officer = ok and officer
        DEFAULT_CHAT_FRAME:AddMessage("|cffc41f3bKor'kron Loot:|r something went wrong. "
            .. (officer and "Type |cffffd100/kl errors|r to see what, and send it to the addon author."
                or "If something isn't working, let an officer know."))
    end
end

-- the error text plus where it happened (for /kl errors)
local function Traceback(e)
    local stack = debugstack and debugstack(2, 4, 0)
    return tostring(e) .. (stack and ("\n" .. stack) or "")
end

function KL.Safe(fn, ...)
    local n = select("#", ...)
    local ok, result
    if n == 0 then
        -- timers and most events: no arguments to carry, so no extra table or function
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

-- game events --------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

-- returns false if the client does not know the event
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

-- internal message bus (SESSION_UPDATED, ROLL_UPDATED, LOOT_UPDATED, ...) ---

local callbacks = {}

function KL:On(message, fn)
    callbacks[message] = callbacks[message] or {}
    table.insert(callbacks[message], fn)
end

-- each listener runs on its own: a broken window refresh can't stop the others, or the code that
-- fired the message
function KL:Fire(message, ...)
    local list = callbacks[message]
    if not list then return end
    for i = 1, #list do
        KL.Safe(list[i], ...)
    end
end

-- timers -------------------------------------------------------------------

function KL:After(delay, fn)
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, function() KL.Safe(fn) end)
    else
        KL.Safe(fn)
    end
end

-- run fn once things have been quiet for `delay` seconds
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

-- run fn at most once per `interval` seconds; the latest fn always runs eventually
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

-- names -------------------------------------------------------------------------
-- Forever characters have a first and last name. Depending on the API the pair comes
-- back as "First Last", "First-Last" or with "-Realm" appended, and UnitName("player")
-- only returns "First". Every record is keyed by NameKey(): realm removed, separator
-- normalised to a single space. Same rules as Kor'kron Roster.

-- "-Realm", worked out once the game knows the realm (NameKey runs for every message and name)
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

-- the same character, even when one side only knows the first name
function KL.SameName(a, b)
    a, b = KL.NameKey(a), KL.NameKey(b)
    if not a or not b then return false end
    if a == b then return true end
    if HasLastName(a) and HasLastName(b) then return false end
    return string.lower(KL.FirstName(a)) == string.lower(KL.FirstName(b))
end

local playerKey

-- your own full name; falls back to the first name until the raid roster tells us the rest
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

-- items ---------------------------------------------------------------------------

function KL.ItemID(link)
    if type(link) == "number" and KL.Readable(link) then return link end
    link = KL.Text(link)
    return link and tonumber(string.match(link, "item:(%d+)"))
end

-- name, link, quality, icon; nil until the client has the item cached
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

-- 1 = binds when picked up, 2 = when equipped, 3 = when used, 4 = quest item; nil if unknown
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

-- ask the client to load an item so its link is ready by the time we need it
function KL.PrimeItem(itemID)
    if not itemID then return end
    if C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(itemID)
    else
        KL.ItemInfo(itemID)
    end
end

-- a chat link when the item is cached, else "[item 12345]"
function KL.ItemText(itemID)
    local _, link = KL.ItemInfo(itemID)
    if link then return link end
    KL.PrimeItem(itemID)
    local name = KL.db and KL.db.items and KL.db.items.names[itemID]
    return "[" .. (name or ("item " .. tostring(itemID))) .. "]"
end

-- text without colour codes and inline icons ("|cff..", Forever's "|cnIQ4:", "|r", "|T...|t")
function KL.StripCodes(s)
    s = string.gsub(tostring(s or ""), "|T.-|t", "")
    s = string.gsub(s, "|c%x%x%x%x%x%x%x%x", "")
    s = string.gsub(s, "|cn[^:|]*:", "")
    s = string.gsub(s, "|r", "")
    return strtrim(s)
end

-- a loose key for matching place and boss names from different sources
-- ("The Hall of Thanes" and "Hall of Thanes" match)
function KL.LooseKey(s)
    s = string.lower(KL.StripCodes(s))
    s = string.gsub(s, "^the%s+", "")
    return (string.gsub(s, "[^%w]", ""))
end

-- -1 if a < b, 0 if equal, 1 if a > b ("1.2.10" > "1.2.9")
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
