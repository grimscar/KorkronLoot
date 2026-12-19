local _, KL = ...

local Consumables = {}
KL.Consumables = Consumables

local Comm = KL.Comm

local FIRST_SEND = 30
local SEND_EVERY = 120
local ASK_EVERY = 120
local ANSWER_WAIT, ANSWER_SPREAD = 1, 7
local BANK_SETTLE = 1
local MAX_PARTS = 20
local PARTS_FOR = 60
local MAX_KINDS = 120
local MAX_ID = 9999999
local MAX_COUNT = 100000
local MAX_CLASS = 12
local FUTURE = 3600
local OLDEST = 3 * 365 * 86400
local Now = GetServerTime or time

local IC = Enum and Enum.ItemClass or {}
local CONSUMABLE, REAGENT, TRADE_GOODS, MISC = IC.Consumable or 0, IC.Reagent or 5, IC.Tradegoods or 7, IC.Miscellaneous or 15
local PROJECTILE = IC.Projectile or 6
local EXPLOSIVES, MISC_REAGENT = 2, 1
local CONSUMABLE_GROUPS = { [1] = "potion", [2] = "elixir", [3] = "flask", [4] = "scroll", [5] = "food", [6] = "enhancement", [7] = "bandage" }

Consumables.GROUPS = {
    { key = "flask", label = "Flasks" },
    { key = "elixir", label = "Elixirs" },
    { key = "potion", label = "Potions" },
    { key = "rune", label = "Runes, mana gems & healthstones" },
    { key = "food", label = "Food & Drink" },
    { key = "enhancement", label = "Weapon & armor enhancements" },
    { key = "blasted", label = "Blasted Lands buffs" },
    { key = "scroll", label = "Scrolls" },
    { key = "explosive", label = "Explosives" },
    { key = "bandage", label = "First aid" },
    { key = "ammo", label = "Ammo" },
    { key = "reagent", label = "Class reagents" },
    { key = "other", label = "Other consumables" },
}

local GetItemInfoInstant = GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)

local started, bankOpen = false, false
local lastSentText, lastSentSpec, lastSentAt, lastAskAt, lastStamp = nil, nil, nil, nil, 0
local bagsCache
local Collect = Comm.Assembler(PARTS_FOR)

local function Number(v)
    return type(v) == "number" and KL.Readable(v) and v or nil
end

local function Whole(s, low, high)
    local n = tonumber(s)
    return n and n == math.floor(n) and n >= low and n <= high and n or nil
end

function Consumables.GroupOf(classID, subID)
    if classID == CONSUMABLE then return CONSUMABLE_GROUPS[subID] or "other" end
    if classID == REAGENT or (classID == MISC and subID == MISC_REAGENT) then return "reagent" end
    if classID == TRADE_GOODS and subID == EXPLOSIVES then return "explosive" end
    if classID == PROJECTILE then return "ammo" end
end

function Consumables.Group(itemID)
    local known = itemID and KL.KitData.items[itemID]
    if known then return known.group end
    if not (itemID and GetItemInfoInstant) then return nil end
    local _, _, _, _, _, classID, subID = GetItemInfoInstant(itemID)
    return Consumables.GroupOf(Number(classID), Number(subID))
end

local function Book(all)
    local key = KL.Ledger.GuildKey()
    all[key] = all[key] or {}
    return all[key]
end

local function CharKey()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "")
end

local function SlotItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if type(info) ~= "table" then return nil end
        return info.itemID, info.stackCount, info.quality
    end
    if GetContainerItemInfo then
        local _, count, _, quality, _, _, _, _, _, id = GetContainerItemInfo(bag, slot)
        return id, count, quality
    end
end

local function SlotCount(bag)
    local count = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    return count and Number(count(bag)) or 0
end

function Consumables.ReadContainers(ids)
    local items = {}
    for _, bag in ipairs(ids) do
        for slot = 1, SlotCount(bag) do
            local id, count, quality = SlotItem(bag, slot)
            id, count, quality = Number(id), Number(count), Number(quality)
            if id and count and count > 0 and quality ~= 0 and Consumables.Group(id) then
                items[id] = math.min(MAX_COUNT, (items[id] or 0) + count)
            end
        end
    end
    return items
end

local function BagIDs()
    local last = NUM_BAG_SLOTS or 4
    local ids = {}
    for bag = 0, last do ids[#ids + 1] = bag end
    local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    if type(reagent) == "number" and reagent > last then ids[#ids + 1] = reagent end
    return ids
end

local function BankIDs()
    if C_Bank and C_Bank.FetchPurchasedBankTabIDs and Enum and Enum.BankType then
        local ids = C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)
        return type(ids) == "table" and ids or {}
    end
    local ids = { BANK_CONTAINER or -1 }
    local first = (NUM_BAG_SLOTS or 4) + 1
    for bag = first, first + (NUM_BANKBAGSLOTS or 6) - 1 do ids[#ids + 1] = bag end
    return ids
end

local function Cap(list)
    local ids = {}
    for id in pairs(list) do ids[#ids + 1] = id end
    if #ids <= MAX_KINDS then return list end
    table.sort(ids, function(a, b)
        if list[a] ~= list[b] then return list[a] > list[b] end
        return a < b
    end)
    local out = {}
    for i = 1, MAX_KINDS do out[ids[i]] = list[ids[i]] end
    return out
end

function Consumables.Mine()
    if not bagsCache then bagsCache = Consumables.ReadContainers(BagIDs()) end
    local bank = KL.db.myBanks[CharKey()]
    return {
        class = KL.Text((select(2, UnitClass("player")))),
        bags = Cap(bagsCache),
        bank = Cap(bank and bank.items or {}),
        bankAt = bank and bank.at,
    }
end

local function EncodeList(list)
    local ids = {}
    for id in pairs(list) do ids[#ids + 1] = id end
    table.sort(ids)
    for i, id in ipairs(ids) do ids[i] = id .. ":" .. list[id] end
    return table.concat(ids, ",")
end

function Consumables.Payload()
    local mine = Consumables.Mine()
    return table.concat({ mine.class or "", mine.bankAt or "", EncodeList(mine.bags), EncodeList(mine.bank) }, "~")
end

function Consumables.Sharing()
    return KL.db.settings.shareConsumables and IsInGuild() and true or false
end

function Consumables.Send()
    local text, spec = Consumables.Payload(), KL.Kits.MySpec() or 0
    lastStamp = math.max(Now(), lastStamp + 1)
    Comm:SendParts("GC^" .. lastStamp, text, "BULK", "GUILD")
    Comm:Send("GS^" .. lastStamp .. "^" .. spec, "BULK", "GUILD")
    lastSentText, lastSentSpec, lastSentAt = text, spec, GetTime()
end

local function SendIfChanged()
    if not Consumables.Sharing() then return end
    if Consumables.Payload() ~= lastSentText or (KL.Kits.MySpec() or 0) ~= lastSentSpec then Consumables.Send() end
end

function Consumables.Changed()
    KL:Fire("CONSUMABLES_UPDATED")
    if started then KL:Throttle("consumablesSend", SEND_EVERY, SendIfChanged) end
end

function Consumables.SetSharing(on)
    if on then
        if started then Consumables.Send() end
    else
        lastSentText, lastSentSpec = nil, nil
        Comm:Send("GCX", "BULK", "GUILD")
    end
end

function Consumables.AskWait()
    if not lastAskAt then return 0 end
    return math.max(0, ASK_EVERY - (GetTime() - lastAskAt))
end

function Consumables.Ask()
    if not IsInGuild() or Consumables.AskWait() > 0 then return false end
    lastAskAt = GetTime()
    Comm:Send("GCQ", "NORMAL", "GUILD")
    return true
end

function Consumables.ReadBank()
    if not bankOpen then return end
    KL.db.myBanks[CharKey()] = { at = Now(), items = Consumables.ReadContainers(BankIDs()) }
    Consumables.Changed()
end

local function ReadBankSoon()
    KL:Debounce("consumablesBank", BANK_SETTLE, Consumables.ReadBank)
end

local function OpenBank()
    bankOpen = true
    ReadBankSoon()
end

local function CloseBank()
    bankOpen = false
end

local function IsBanker(kind)
    local banker = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker
    return banker ~= nil and kind == banker
end

local function DecodeList(text)
    local list, kinds = {}, 0
    for pair in string.gmatch(text, "[^,]+") do
        local id, count = string.match(pair, "^(%d+):(%d+)$")
        id, count = Whole(id, 1, MAX_ID), Whole(count, 1, MAX_COUNT)
        kinds = kinds + 1
        if not (id and count) or list[id] or kinds > MAX_KINDS then return nil end
        list[id] = count
    end
    for id in pairs(list) do
        if not Consumables.Group(id) then list[id] = nil end
    end
    return list
end

local function Decode(text)
    local class, bankAt, bags, bank = string.match(text, "^(%u*)~(%d*)~([%d:,]*)~([%d:,]*)$")
    if not class or #class > MAX_CLASS then return nil end
    local entry = { class = class ~= "" and class or nil, bags = DecodeList(bags), bank = DecodeList(bank) }
    if not (entry.bags and entry.bank) then return nil end
    if bankAt ~= "" then
        entry.bankAt = Whole(bankAt, Now() - OLDEST, Now() + FUTURE)
        if not entry.bankAt then return nil end
    end
    return entry
end

Comm:RegisterHandler("GC", function(name, f)
    local now = Now()
    local stamp, i, n, chunk = Whole(f[2], now - OLDEST, now + FUTURE), Whole(f[3], 1, MAX_PARTS), Whole(f[4], 1, MAX_PARTS), f[5]
    if not (stamp and i and n and chunk) or i > n or f[6] then return end
    local book = Book(KL.db.consumables)
    local known = book[name]
    if known and known.at >= stamp then return end
    local text = Collect(name .. "^" .. stamp, i, n, chunk)
    if not text then return end
    local entry = Decode(text)
    if not entry then
        KL:Debug("Consumables: dropped a list from %s that doesn't make sense.", name)
        return
    end
    entry.at = stamp
    book[name] = entry
    KL:Fire("CONSUMABLES_UPDATED")
end)

Comm:RegisterHandler("GS", function(name, f)
    local now = Now()
    local stamp, spec = Whole(f[2], now - OLDEST, now + FUTURE), Whole(f[3], 0, MAX_ID)
    if not (stamp and spec) or (spec > 0 and not KL.Kits.Spec(spec)) then return end
    local book = Book(KL.db.specs)
    local known = book[name]
    if known and known.at >= stamp then return end
    book[name] = { at = stamp, id = spec > 0 and spec or nil }
    KL:Fire("CONSUMABLES_UPDATED")
end)

Comm:RegisterHandler("GCQ", function()
    if not Consumables.Sharing() then return end
    local asked = GetTime()
    KL:After(ANSWER_WAIT + math.random() * ANSWER_SPREAD, function()
        if Consumables.Sharing() and not (lastSentAt and lastSentAt >= asked) then Consumables.Send() end
    end)
end)

Comm:RegisterHandler("GCX", function(name)
    local book, specs = Book(KL.db.consumables), Book(KL.db.specs)
    if not (book[name] or specs[name]) then return end
    book[name], specs[name] = nil, nil
    KL:Fire("CONSUMABLES_UPDATED")
end)

function Consumables.Prune()
    local total = GetNumGuildMembers and Number(GetNumGuildMembers())
    if not total or total == 0 or (GetGuildRosterShowOffline and not GetGuildRosterShowOffline()) then return end
    local seen = {}
    for i = 1, total do
        local name = KL.NameKey((GetGuildRosterInfo(i)))
        if not name then return end
        seen[name] = true
    end
    local gone = false
    for _, book in ipairs({ Book(KL.db.consumables), Book(KL.db.specs) }) do
        for name in pairs(book) do
            if not seen[name] then
                book[name] = nil
                gone = true
            end
        end
    end
    if gone then KL:Fire("CONSUMABLES_UPDATED") end
end

function Consumables.Holders()
    local out, me, specs = {}, KL.PlayerName(), Book(KL.db.specs)
    for name, e in pairs(Book(KL.db.consumables)) do
        if not KL.SameName(name, me) then
            out[#out + 1] = { name = name, class = e.class, at = e.at, bags = e.bags, bank = e.bank, bankAt = e.bankAt,
                spec = specs[name] and specs[name].id }
        end
    end
    local mine = Consumables.Mine()
    out[#out + 1] = { name = me, class = mine.class, you = true, at = Now(), bags = mine.bags, bank = mine.bank,
        bankAt = mine.bankAt, spec = KL.Kits.MySpec() }
    return out
end

function Consumables.ByItem(holders)
    local byId, rows = {}, {}
    for _, h in ipairs(holders) do
        for _, where in ipairs({ "bags", "bank" }) do
            for id, n in pairs(h[where]) do
                local r = byId[id]
                if not r then
                    r = { id = id, group = Consumables.Group(id) or "other", bags = 0, bank = 0, holders = {}, byName = {} }
                    byId[id] = r
                    rows[#rows + 1] = r
                end
                r[where] = r[where] + n
                local hold = r.byName[h.name]
                if not hold then
                    hold = { name = h.name, class = h.class, you = h.you, at = h.at, bags = 0, bank = 0 }
                    r.byName[h.name] = hold
                    r.holders[#r.holders + 1] = hold
                end
                hold[where] = hold[where] + n
            end
        end
    end
    for _, r in ipairs(rows) do
        table.sort(r.holders, function(a, b)
            if a.bags ~= b.bags then return a.bags > b.bags end
            if a.bank ~= b.bank then return a.bank > b.bank end
            return a.name < b.name
        end)
    end
    return rows
end

KL:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind)
    if IsBanker(kind) then OpenBank() end
end)

KL:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind)
    if IsBanker(kind) then CloseBank() end
end)

KL:RegisterEvent("BANKFRAME_OPENED", OpenBank)
KL:RegisterEvent("BANKFRAME_CLOSED", CloseBank)

KL:RegisterEvent("PLAYERBANKSLOTS_CHANGED", function()
    if bankOpen then ReadBankSoon() end
end)

KL:RegisterEvent("BAG_UPDATE_DELAYED", function()
    bagsCache = nil
    if bankOpen then ReadBankSoon() end
    Consumables.Changed()
end)

for _, event in ipairs({ "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED" }) do
    KL:RegisterEvent(event, Consumables.Changed)
end

KL:RegisterEvent("GUILD_ROSTER_UPDATE", function()
    KL:Throttle("consumablesPrune", 10, Consumables.Prune)
end)

local firstEntry = true
KL:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    if not firstEntry then return end
    firstEntry = false
    KL:After(FIRST_SEND, function()
        started = true
        KL:Throttle("consumablesSend", SEND_EVERY, SendIfChanged)
        Consumables.Ask()
    end)
end)
