local _, KL = ...

local LootTables = {}
KL.LootTables = LootTables

local MODULE = "AtlasLootClassic_DungeonsAndRaids"

local function Storage()
    local AL = _G.AtlasLoot
    return AL and AL.ItemDB and AL.ItemDB.Storage and AL.ItemDB.Storage[MODULE]
end

function LootTables.HasAtlasLoot()
    local AL = _G.AtlasLoot
    return AL ~= nil and AL.ItemDB ~= nil
end

function LootTables.Load(callback)
    if Storage() then return callback(true) end
    if not LootTables.HasAtlasLoot() or InCombatLockdown() then return callback(false) end
    local done = false
    local function Finish()
        if done then return end
        done = true
        callback(Storage() ~= nil)
    end
    local AL = _G.AtlasLoot
    if AL.Loader and AL.Loader.LoadModule then
        pcall(AL.Loader.LoadModule, AL.Loader, MODULE, Finish)
    elseif C_AddOns and C_AddOns.LoadAddOn then
        pcall(C_AddOns.LoadAddOn, MODULE)
    end
    if Storage() then Finish() end
    KL:After(3, Finish)
end

local function ContentName(key, content)
    local name = content.name
    if not name and content.GetName then
        local ok, n = pcall(content.GetName, content, true)
        if ok and n and n ~= "" then name = n end
    end
    return KL.StripCodes(name or key)
end

local function IsPlaceholder(name)
    return name ~= nil and string.find(name, "updated asap", 1, true) ~= nil
end

local function ContentGroup(content)
    if content.GetContentType then
        local ok, group = pcall(content.GetContentType, content)
        if ok and group then return group end
    end
    return "Other"
end

function LootTables.List()
    local out = {}
    local st = Storage()
    if not st then return out end
    for key, content in pairs(st) do
        if type(content) == "table" and type(content.items) == "table" and not content.ExtraList
            and not content.IgnoreAsSource and (content.InstanceID or content.MapID or content.ContentType) then
            out[#out + 1] = { key = key, name = ContentName(key, content), group = ContentGroup(content), instanceID = content.InstanceID }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function MergeDrops(name, bosses)
    local learned = KL.Drops.ForZone(name)
    if not learned then return bosses end
    local byKey = {}
    for _, boss in ipairs(bosses) do byKey[KL.LooseKey(boss.name)] = boss end
    local names = {}
    for boss in pairs(learned) do names[#names + 1] = boss end
    table.sort(names, function(a, b)
        if (a == KL.Drops.OTHER) ~= (b == KL.Drops.OTHER) then return b == KL.Drops.OTHER end
        return a < b
    end)
    for _, bossName in ipairs(names) do
        local boss = byKey[KL.LooseKey(bossName)]
        if not boss then
            boss = { name = bossName == KL.Drops.OTHER and "Other drops" or bossName, items = {} }
            bosses[#bosses + 1] = boss
            byKey[KL.LooseKey(bossName)] = boss
        end
        local have = {}
        for _, id in ipairs(boss.items) do have[id] = true end
        for _, id in ipairs(learned[bossName]) do
            if not have[id] then
                have[id] = true
                boss.items[#boss.items + 1] = id
            end
        end
    end
    return bosses
end

function LootTables.Get(key)
    local st = Storage()
    local content = st and st[key]
    if type(content) ~= "table" or type(content.items) ~= "table" then return nil end
    local bosses = {}
    for i, boss in ipairs(content.items) do
        if type(boss) == "table" then
            local ids, seen = {}, {}
            for diff, list in pairs(boss) do
                if type(diff) == "number" and type(list) == "table" then
                    for _, entry in ipairs(list) do
                        local id = type(entry) == "table" and entry[2]
                        if type(id) == "number" and id > 0 and not seen[id] then
                            seen[id] = true
                            ids[#ids + 1] = id
                        end
                    end
                end
            end
            local name = boss.name
            if not name and content.GetNameForItemTable then
                local ok, n = pcall(content.GetNameForItemTable, content, i, true)
                if ok then name = n end
            end
            if not IsPlaceholder(name) then
                bosses[#bosses + 1] = { name = KL.StripCodes(name or ("Boss " .. i)), items = ids }
            end
        end
    end
    local name = ContentName(key, content)
    return { name = name, bosses = MergeDrops(name, bosses) }
end

local ATLAS_NAMES = { hyjalsummit = "mounthyjal" }

local function AtlasKey(name)
    local key = KL.LooseKey(name)
    return ATLAS_NAMES[key] or key
end

function LootTables.Detect()
    if not GetInstanceInfo then return nil end
    local name, kind, _, _, _, _, _, instanceID = GetInstanceInfo()
    if not kind or kind == "none" then return nil end
    local list = LootTables.List()
    for _, entry in ipairs(list) do
        if instanceID and entry.instanceID == instanceID then return entry end
    end
    local keys = { AtlasKey(name), AtlasKey(GetRealZoneText and GetRealZoneText()) }
    for _, entry in ipairs(list) do
        local key = KL.LooseKey(entry.name)
        if key ~= "" and (key == keys[1] or key == keys[2]) then return entry end
    end
end

function LootTables.Seen(zone)
    if not zone or zone == "" then return nil end
    local bosses = MergeDrops(zone, {})
    local known = {}
    for _, boss in ipairs(bosses) do
        for _, id in ipairs(boss.items) do known[id] = true end
    end
    local key, zoneKeys, extra = KL.LooseKey(zone), {}, {}
    for _, run in pairs(KL.Ledger.Book().runs) do
        local runZone = run.zone or ""
        local runKey = zoneKeys[runZone]
        if not runKey then
            runKey = KL.LooseKey(runZone)
            zoneKeys[runZone] = runKey
        end
        if runKey == key then
            for _, a in pairs(run.awards) do
                if a.i and not known[a.i] then
                    known[a.i] = true
                    extra[#extra + 1] = a.i
                end
            end
        end
    end
    if #extra > 0 then
        table.sort(extra)
        bosses[#bosses + 1] = { name = "Handed out here before", items = extra }
    end
    if #bosses == 0 then return nil end
    return { name = zone, bosses = bosses }
end

function LootTables.AutoPick(callback)
    LootTables.Load(function()
        local found = LootTables.Detect()
        local tbl = found and LootTables.Get(found.key)
        if not tbl then
            local zone = GetRealZoneText and GetRealZoneText()
            local inInstance = IsInInstance and IsInInstance()
            tbl = inInstance and LootTables.Seen(zone) or nil
        end
        callback(tbl)
    end)
end

function LootTables.SessionItems(s)
    local set = {}
    for _, boss in ipairs((s and s.lootTable) or {}) do
        for _, id in ipairs(boss.items) do set[id] = true end
    end
    return set
end

function LootTables.HasItem(s, itemID)
    local bosses = s and s.lootTable
    if not bosses or not itemID then return false end
    for _, boss in ipairs(bosses) do
        for _, id in ipairs(boss.items) do
            if id == itemID then return true end
        end
    end
    return false
end

KL:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(itemID)
    local s = KL.DB:Session()
    if LootTables.HasItem(s, itemID) then
        local name = KL.ItemInfo(itemID)
        if name then KL.db.items.names[itemID] = name end
        KL:Throttle("lootTableNames", 0.5, function() KL:Fire("ITEMS_UPDATED") end)
    end
end)
