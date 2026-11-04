-- Kor'kron Loot: what drops where, learned by the guild. Whenever anyone running the addon
-- loots a corpse inside a dungeon or raid, the items are recorded under that zone and boss.
-- The guild shares these notes, so loot tables fill in by themselves - which matters for
-- Forever's new dungeons that AtlasLoot doesn't fully know yet.
--
-- KorkronLootDB.drops[zone][boss][itemID] = true      (boss "Other" = chests, trash, unknown)
--
-- Sync over the guild channel, piggybacking on the ledger's timing:
--   GDM^zone~count~hash;...          what I know, per zone
--   GDF^name^zone                    "name, please share that zone"
--   GDE^zone^boss^itemID,itemID,...  drops
local _, KL = ...

local Drops = {}
KL.Drops = Drops

local Comm = KL.Comm

Drops.OTHER = "Other"
Drops.MIN_QUALITY = 2 -- uncommon: dungeon greens are worth knowing about too

-- goes up whenever a drop note is added, so the sync summary is only rebuilt then
Drops.version = 0

local function Clean(s)
    return (string.gsub(KL.StripCodes(s), "[%^;,~]", ""))
end

local function Book()
    return KL.db.drops
end

-- returns true if this is new knowledge
function Drops.Record(zone, boss, itemID)
    zone, boss = Clean(zone), Clean(boss)
    if zone == "" or not itemID then return false end
    if boss == "" then boss = Drops.OTHER end
    local z = Book()[zone] or {}
    Book()[zone] = z
    local b = z[boss] or {}
    z[boss] = b
    if b[itemID] then return false end
    b[itemID] = true
    Drops.version = Drops.version + 1
    KL:Throttle("dropsUpdated", 1, function() KL:Fire("DROPS_UPDATED") end)
    return true
end

-- the dead creature we're looting, if we can tell
-- (the game may hide the target's name inside instances; then it's "Other")
function Drops.CurrentBoss()
    local ok, name = pcall(function()
        if UnitExists("target") and UnitIsDead("target") and not UnitIsPlayer("target") then
            return KL.Text(UnitName("target"))
        end
    end)
    return (ok and name) or Drops.OTHER
end

-- { [boss] = { itemIDs sorted } } for a zone, matched loosely by name
function Drops.ForZone(zone)
    local key = KL.LooseKey(zone)
    if key == "" then return nil end
    local out, found = {}, false
    for name, bosses in pairs(Book()) do
        if KL.LooseKey(name) == key then
            for boss, items in pairs(bosses) do
                out[boss] = out[boss] or {}
                for id in pairs(items) do
                    found = true
                    table.insert(out[boss], id)
                end
            end
        end
    end
    if not found then return nil end
    for _, ids in pairs(out) do table.sort(ids) end
    return out
end

-- syncing ------------------------------------------------------------------------------------

-- { [zone] = { count, hash } }, remembered until a drop note is added (every guildmate's
-- manifest is compared against it)
local summaryCache = {}

local function Summary()
    local book = Book()
    local c = summaryCache
    if c.book == book and c.version == Drops.version then return c.summary end
    local summary = {}
    for zone, bosses in pairs(book) do
        local keys = {}
        for boss, items in pairs(bosses) do
            for id in pairs(items) do keys[#keys + 1] = boss .. ":" .. id end
        end
        table.sort(keys)
        summary[zone] = { count = #keys, hash = KL.Ledger.Hash(table.concat(keys, ",")) }
    end
    c.book, c.version, c.summary = book, Drops.version, summary
    return summary
end

function Drops.ManifestEntries()
    local entries = {}
    for zone, info in pairs(Summary()) do
        entries[#entries + 1] = zone .. "~" .. info.count .. "~" .. info.hash
    end
    table.sort(entries)
    return entries
end

local wanted = {}

Comm:RegisterHandler("GDM", function(name, f)
    if not KL.db.settings.shareLedger then return end
    local mine = Summary()
    local differs = false
    for entry in string.gmatch(f[2] or "", "[^;]+") do
        local zone, count, hash = string.match(entry, "^(.-)~(%d+)~(%x+)$")
        if zone then
            local m = mine[zone]
            if not m or m.hash ~= hash then
                differs = true
                if tonumber(count) > 0 and not wanted[zone] then wanted[zone] = name end
            end
        end
    end
    if next(wanted) then
        KL:Debounce("dropsFetch", 2 + math.random() * 3, function()
            for zone, from in pairs(wanted) do
                Comm:Send("GDF^" .. from .. "^" .. zone, "NORMAL", "GUILD")
            end
            wipe(wanted)
        end)
    end
    if differs then KL.Ledger.SendManifest() end
end)

local lastSent = {}

Comm:RegisterHandler("GDF", function(name, f)
    local zone = f[3]
    if not KL.db.settings.shareLedger or not KL.IsMe(f[2]) or not zone or not Book()[zone] then return end
    if lastSent[zone] and GetTime() - lastSent[zone] < 60 then return end
    lastSent[zone] = GetTime()
    for boss, items in pairs(Book()[zone]) do
        local ids = {}
        for id in pairs(items) do ids[#ids + 1] = tostring(id) end
        table.sort(ids)
        Comm:SendList(table.concat({ "GDE", zone, boss }, "^") .. "^", ids, ",", "BULK", "GUILD")
    end
end)

Comm:RegisterHandler("GDE", function(name, f)
    if not KL.db.settings.shareLedger or not f[2] or not f[3] then return end
    for id in string.gmatch(f[4] or "", "%d+") do
        Drops.Record(f[2], f[3], tonumber(id))
    end
end)
