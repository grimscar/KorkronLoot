-- Kor'kron Loot: what can still be traded after the loot is handed out.
--
-- Where the game gives a trade window on looted items, the item's tooltip says "You may trade
-- this item with players that were also eligible to loot this item for the next 1 hour 23 min".
-- Every raider's addon reads that from their own bags and shares it with the group, so the
-- Trades tab lists every tradeable item in the run, who holds it and how long is left.
-- Binds-when-equipped items handed out this run are listed too (tradeable until equipped).
--   X^itemID:seconds,itemID:seconds,...     my items with a trade timer (empty = none)
local _, KL = ...

local Trades = {}
KL.Trades = Trades

local Comm = KL.Comm

Trades.mine = {}   -- { { itemID, link, expires } }
Trades.others = {} -- [name] = { { itemID, expires } }

-- "for the next %s." -> a pattern capturing the duration text
local function TradePattern()
    local fmt = BIND_TRADE_TIME_REMAINING
        or "You may trade this item with players that were also eligible to loot this item for the next %s."
    local pattern = string.gsub(fmt, "([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    pattern = string.gsub(pattern, "%%s", "(.+)")
    return pattern
end
local PATTERN = TradePattern()

-- "1 hour 23 min" -> seconds
function Trades.ParseDuration(text)
    text = KL.Text(text)
    if not text then return nil end
    local lower = string.lower(text)
    local seconds = 0
    seconds = seconds + (tonumber(string.match(lower, "(%d+)%s*hour")) or tonumber(string.match(lower, "(%d+)%s*hr")) or 0) * 3600
    seconds = seconds + (tonumber(string.match(lower, "(%d+)%s*min")) or 0) * 60
    seconds = seconds + (tonumber(string.match(lower, "(%d+)%s*sec")) or 0)
    return seconds > 0 and seconds or nil
end

-- the text lines of a bag item's tooltip
local scanTip
local function TooltipLines(bag, slot)
    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetBagItem then
        local data = C_TooltipInfo.GetBagItem(bag, slot)
        for _, line in ipairs((data and data.lines) or {}) do
            lines[#lines + 1] = line.leftText
        end
        return lines
    end
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "KorkronLootScanTooltip", UIParent, "GameTooltipTemplate")
    end
    scanTip:SetOwner(UIParent, "ANCHOR_NONE")
    scanTip:SetBagItem(bag, slot)
    for i = 1, scanTip:NumLines() do
        local left = _G["KorkronLootScanTooltipTextLeft" .. i]
        lines[#lines + 1] = left and left:GetText()
    end
    return lines
end

local function TradeSeconds(bag, slot)
    for _, text in ipairs(TooltipLines(bag, slot)) do
        text = KL.Text(text)
        local duration = text and string.match(text, PATTERN)
        if duration then return Trades.ParseDuration(duration) end
    end
end

local function Container()
    local C = C_Container or {}
    return C.GetContainerNumSlots or GetContainerNumSlots, C.GetContainerItemLink or GetContainerItemLink, C.GetContainerItemInfo
end

-- only items bound to you can have a loot-trade timer. When the game says an item isn't bound
-- (potions, reagents, BoE gear), its tooltip isn't built at all: a bag scan runs after every
-- loot, and reading every tooltip in the bags each time was most of its cost. Unknown = look.
local function MaybeTradeable(info)
    if type(info) ~= "table" then return true end
    local bound = info.isBound
    if not KL.Readable(bound) or bound == nil then return true end
    return bound and true or false
end

local lastShared = ""

function Trades.Scan()
    local numSlots, itemLink, itemInfo = Container()
    if not numSlots then return end
    local mine, now = {}, time()
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, (numSlots(bag) or 0) do
            local link = KL.Text(itemLink(bag, slot))
            local itemID = KL.ItemID(link)
            if itemID and MaybeTradeable(itemInfo and itemInfo(bag, slot)) then
                local seconds = TradeSeconds(bag, slot)
                if seconds then mine[#mine + 1] = { itemID = itemID, link = link, expires = now + seconds } end
            end
        end
    end
    Trades.mine = mine
    Trades.Share()
    KL:Fire("TRADES_UPDATED")
end

function Trades.Share(force)
    local entries, now = {}, time()
    for _, e in ipairs(Trades.mine) do
        if e.expires > now then entries[#entries + 1] = e.itemID .. ":" .. (e.expires - now) end
    end
    local key = table.concat(entries, ",")
    if key == lastShared and not force then return end
    lastShared = key
    -- minute precision is plenty; resharing only when the list changes keeps traffic tiny
    Comm:SendList("X^", entries, ",", "BULK")
end

Comm:RegisterHandler("X", function(name, f)
    local list, now = {}, time()
    for id, secs in string.gmatch(f[2] or "", "(%d+):(%d+)") do
        list[#list + 1] = { itemID = tonumber(id), expires = now + tonumber(secs) }
    end
    Trades.others[name] = list
    KL:Fire("TRADES_UPDATED")
end)

-- someone joined or reloaded and asked for the run: tell them what we can trade
Comm:RegisterHandler("Q", function()
    KL:Debounce("tradesShare", 3 + math.random() * 3, function() Trades.Share(true) end)
end)

-- everything tradeable in the group, soonest to expire first:
-- { itemID, holder, expires (trade timer) or bind = "BoE" }
function Trades.Rows()
    local rows, seen, now = {}, {}, time()
    local function Add(holder, itemID, expires)
        if expires <= now then return end
        rows[#rows + 1] = { itemID = itemID, holder = holder, expires = expires }
        seen[holder .. ":" .. itemID] = true
    end
    for _, e in ipairs(Trades.mine) do Add(KL.PlayerName(), e.itemID, e.expires) end
    for name, list in pairs(Trades.others) do
        for _, e in ipairs(list) do Add(name, e.itemID, e.expires) end
    end
    -- binds-when-equipped items handed out this run (no timer: tradeable until equipped)
    local s = KL.DB:Session()
    for _, a in ipairs((s and s.awards) or {}) do
        if a.winner and a.how ~= "DE" and KL.BindType(a.itemID) == 2 and not seen[a.winner .. ":" .. a.itemID] then
            rows[#rows + 1] = { itemID = a.itemID, holder = a.winner, bind = "BoE" }
        end
    end
    table.sort(rows, function(a, b)
        if (a.expires ~= nil) ~= (b.expires ~= nil) then return a.expires ~= nil end
        if a.expires and b.expires and a.expires ~= b.expires then return a.expires < b.expires end
        return a.holder < b.holder
    end)
    return rows
end

function Trades.FormatLeft(expires)
    local left = math.max(0, expires - time())
    local h, m = math.floor(left / 3600), math.floor((left % 3600) / 60)
    if h > 0 then return string.format("%dh %02dm", h, m) end
    return string.format("%dm", math.max(1, m))
end

KL:RegisterEvent("BAG_UPDATE_DELAYED", function()
    KL:Debounce("tradesScan", 2, Trades.Scan)
end)

KL:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    KL:After(6, Trades.Scan)
end)
