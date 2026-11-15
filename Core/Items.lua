local _, KL = ...

local Items = {}
KL.Items = Items

Items.RANGES = { { 1, 25000 }, { 270000, 276000 } }
Items.MIN_QUALITY = 3
local PER_TICK = 40
local TICK = 0.1
local INFO_TIMEOUT = 20

local GetItemInfoInstant = GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)

local function Names()
    return KL.db.items.names
end

function Items.Count()
    local n = 0
    for _ in pairs(Names()) do n = n + 1 end
    return n
end

function Items.Remember(itemID, link)
    itemID = KL.ItemID(itemID)
    if not itemID then return false end
    local name, _, quality = KL.ItemInfo(itemID)
    if not name and link then name = string.match(link, "%[(.-)%]") end
    if not name then return false end
    if quality and quality < Items.MIN_QUALITY then return false end
    Names()[itemID] = name
    return true
end

function Items.Search(query, limit)
    limit = limit or 30
    query = string.lower(strtrim(query or ""))
    if #query < 2 then return {} end
    local id = tonumber(query)
    local found = {}
    for itemID, name in pairs(Names()) do
        local lower = string.lower(name)
        local pos = string.find(lower, query, 1, true)
        if pos or itemID == id then
            found[#found + 1] = { id = itemID, name = name, exact = lower == query, start = pos == 1 }
        end
    end
    table.sort(found, function(a, b)
        if a.exact ~= b.exact then return a.exact end
        if a.start ~= b.start then return a.start end
        if #a.name ~= #b.name then return #a.name < #b.name end
        return a.id < b.id
    end)
    local out = {}
    for i = 1, math.min(limit, #found) do out[i] = found[i].id end
    return out
end

local scan
local ticker = CreateFrame("Frame")
ticker:Hide()

function Items.Scanning()
    return scan ~= nil
end

function Items.Progress()
    if not scan then return KL.db.items.scanned and 1 or 0 end
    local total, done = 0, 0
    for i, r in ipairs(Items.RANGES) do
        local size = r[2] - r[1] + 1
        total = total + size
        if i < scan.range then
            done = done + size
        elseif i == scan.range then
            done = done + math.max(0, scan.nextID - r[1])
        end
    end
    return math.min(1, done / total)
end

local function Finish()
    scan = nil
    ticker:Hide()
    KL.db.items.scanned = time()
    KL:Print("Item search is ready: %s items.", Items.Count())
    KL:Fire("ITEMS_UPDATED")
end

local elapsedSinceTick = 0
ticker:SetScript("OnUpdate", function(self, elapsed)
    elapsedSinceTick = elapsedSinceTick + elapsed
    if elapsedSinceTick < TICK then return end
    elapsedSinceTick = 0
    if InCombatLockdown() then return end

    if scan.doneAsking then
        if not next(scan.waiting) or GetTime() - scan.doneAsking > INFO_TIMEOUT then Finish() end
        return
    end
    local range = Items.RANGES[scan.range]
    local last = math.min(range[2], scan.nextID + PER_TICK - 1)
    for id = scan.nextID, last do
        if not Names()[id] and (not GetItemInfoInstant or GetItemInfoInstant(id)) then
            if not Items.Remember(id) then
                local name = KL.ItemInfo(id)
                if not name then
                    scan.waiting[id] = true
                    KL.PrimeItem(id)
                end
            end
        end
    end
    scan.nextID = last + 1
    if scan.nextID > range[2] then
        scan.range = scan.range + 1
        if Items.RANGES[scan.range] then
            scan.nextID = Items.RANGES[scan.range][1]
        else
            scan.doneAsking = GetTime()
        end
    end
    KL:Throttle("itemsProgress", 1, function() KL:Fire("ITEMS_UPDATED") end)
end)

KL:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(itemID, success)
    if scan and scan.waiting[itemID] then
        scan.waiting[itemID] = nil
        if success ~= false then Items.Remember(itemID) end
    end
end)

function Items.BuildIndex()
    if scan then return end
    scan = { range = 1, nextID = Items.RANGES[1][1], waiting = {} }
    KL:Print("Building item search in the background. This takes a couple of minutes.")
    ticker:Show()
    KL:Fire("ITEMS_UPDATED")
end

function Items.StopIndex()
    if not scan then return end
    scan = nil
    ticker:Hide()
    KL:Fire("ITEMS_UPDATED")
end
