-- Kor'kron Loot: loot tables for the run, so the reserve picker can show exactly what the
-- dungeon or raid drops, boss by boss.
--
-- Where the tables come from:
--   1. AtlasLoot, if the loot master has it installed. We only read its data while the game
--      runs (AtlasLoot is GPL; nothing of it is copied into this addon).
--   2. What the guild has seen each boss drop (Drops.lua), merged on top. This fills in
--      Forever's new dungeons, which AtlasLoot only partly knows ("Loot will be updated asap").
--   3. With neither, the guild's drop notes and ledger awards for the zone on their own.
-- The loot master's addon sends the chosen table to the group, so raiders get it whether or
-- not they have AtlasLoot.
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

-- make sure AtlasLoot's dungeon and raid data is loaded, then callback(ok)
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
    KL:After(3, Finish) -- in case the loader never calls back
end

local function ContentName(key, content)
    local name = content.name
    if not name and content.GetName then
        local ok, n = pcall(content.GetName, content, true)
        if ok and n and n ~= "" then name = n end
    end
    -- AtlasLoot marks Forever content with an inline icon
    return KL.StripCodes(name or key)
end

-- AtlasLoot's stand-in boss for content it hasn't mapped yet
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

-- AtlasLoot's instances: { key, name, group, instanceID } sorted by name
function LootTables.List()
    local out = {}
    local st = Storage()
    if not st then return out end
    for key, content in pairs(st) do
        -- Forever's own instances have a content type but no instance or map ID
        if type(content) == "table" and type(content.items) == "table" and not content.ExtraList
            and not content.IgnoreAsSource and (content.InstanceID or content.MapID or content.ContentType) then
            out[#out + 1] = { key = key, name = ContentName(key, content), group = ContentGroup(content), instanceID = content.InstanceID }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- add what the guild has seen drop in this instance to a boss list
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

-- { name, bosses = { { name = "Lucifron", items = { itemID, ... } }, ... } }; a boss may have no
-- items yet (Forever content AtlasLoot hasn't mapped and nobody has seen drop)
function LootTables.Get(key)
    local st = Storage()
    local content = st and st[key]
    if type(content) ~= "table" or type(content.items) ~= "table" then return nil end
    local bosses = {}
    for i, boss in ipairs(content.items) do
        if type(boss) == "table" then
            local ids, seen = {}, {}
            -- every difficulty (normal, 20/40-man, faction variants) on one list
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

-- the AtlasLoot instance we are standing in, if any
function LootTables.Detect()
    if not GetInstanceInfo then return nil end
    local name, kind, _, _, _, _, _, instanceID = GetInstanceInfo()
    if not kind or kind == "none" then return nil end
    local list = LootTables.List()
    for _, entry in ipairs(list) do
        if instanceID and entry.instanceID == instanceID then return entry end
    end
    -- Forever's instances have no ID in AtlasLoot: match by name
    local keys = { KL.LooseKey(name), KL.LooseKey(GetRealZoneText and GetRealZoneText()) }
    for _, entry in ipairs(list) do
        local key = KL.LooseKey(entry.name)
        if key ~= "" and (key == keys[1] or key == keys[2]) then return entry end
    end
end

-- what we have seen drop in a zone, from our own records and the guild ledger
function LootTables.Seen(zone)
    if not zone or zone == "" then return nil end
    local bosses = MergeDrops(zone, {})
    -- items handed out there that nobody's drop notes have yet
    local known = {}
    for _, boss in ipairs(bosses) do
        for _, id in ipairs(boss.items) do known[id] = true end
    end
    -- (straight from the runs: the zone's key once, each run's zone key once per name)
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

-- the loot master's pick at Start: the AtlasLoot table for where we are, else what we've seen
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

-- item IDs in the session's table, as a set
function LootTables.SessionItems(s)
    local set = {}
    for _, boss in ipairs((s and s.lootTable) or {}) do
        for _, id in ipairs(boss.items) do set[id] = true end
    end
    return set
end

-- is this item in the session's loot table? (no table is built: this runs for every item the
-- game finishes loading, for any addon or window)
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

-- names arrive from the server after we ask; remember them for search and redraw the picker
KL:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(itemID)
    local s = KL.DB:Session()
    if LootTables.HasItem(s, itemID) then
        local name = KL.ItemInfo(itemID)
        if name then KL.db.items.names[itemID] = name end
        KL:Throttle("lootTableNames", 0.5, function() KL:Fire("ITEMS_UPDATED") end)
    end
end)
