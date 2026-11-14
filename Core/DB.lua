-- Kor'kron Loot: saved data.
--
-- KorkronLootDB (account-wide)
--   settings                 options, see DEFAULTS
--   session                  the run in progress (the loot master's copy, or a raider's mirror)
--     id, ml, started, zone, max, bonus, locked
--     reserves[name]         { itemID, itemID }   (the same ID twice = double reserve)
--     classes[name]          class tag, for colouring
--     fulfilled[name][id]    true once they won a reserved item; it no longer counts
--     awards                 { { itemID, winner, how, score, time } }
--   history                  finished sessions, newest first
--   zoneLoot[zone][itemID]   last time that item dropped there (feeds the reserve picker)
--   drops[zone][boss][id]    what each boss drops, learned and shared by the guild (Drops.lua)
--   items.names[itemID]      item names for search (see Items.lua)
--   ledger[guild]            every award ever, shared with the guild (see Ledger.lua)
--   session.instance / lootTable   the run's loot table: { { name = boss, items = { ids } } }
local _, KL = ...

local DB = {}
KL.DB = DB

DB.SCHEMA = 1
local MAX_HISTORY = 25

local DEFAULTS = {
    debug = false,
    minimap = { angle = 220, hide = false },
    tooltips = true,
    rollTime = 20,       -- seconds a roll stays open
    doubleBonus = 10,    -- added to a soft reserve roll when both reserves are on that item
    maxReserves = 2,
    threshold = 3,       -- lowest item quality for soft reserve rules (3 = rare/blue, 4 = epic)
    greens = "ROLL",     -- greens below that: "ROLL" (BoE: Need/Greed roll, BoP: disenchanter) or "GAME"
    greenRollTime = 60,  -- seconds a Need/Greed roll on a green stays open (they run side by side)
    autoGreenRolls = true, -- start Need/Greed on greens as soon as the corpse is opened
    autoGiveGreens = true, -- hand greens to their winner (or the disenchanter) without a click
    announce = true,     -- post rolls and winners to group chat
    raidWarning = true,  -- start rolls with a raid warning when allowed
    disenchanter = nil,
    shareLedger = true,  -- sync the loot ledger with guildmates
    -- layerAutoMove (when grouped, take a layer move the game has waiting) is off until a player turns it on.
    -- It has no default yet: a saved false would keep it off for everyone if it later defaults to on.
    tab = "RESERVES",
}

local function ApplyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil then
            if type(v) == "table" then
                target[k] = {}
                ApplyDefaults(target[k], v)
            else
                target[k] = v
            end
        elseif type(v) == "table" and type(target[k]) == "table" then
            ApplyDefaults(target[k], v)
        end
    end
end

function DB:Init()
    KorkronLootDB = KorkronLootDB or {}
    local db = KorkronLootDB
    db.schema = db.schema or DB.SCHEMA
    db.settings = db.settings or {}
    ApplyDefaults(db.settings, DEFAULTS)
    -- 1.4.0 rolled greens one at a time for 10s; side by side they get a minute
    if not db.settings.greenRollsSideBySide then
        db.settings.greenRollsSideBySide = true
        if db.settings.greenRollTime == 10 then db.settings.greenRollTime = 60 end
    end
    db.history = db.history or {}
    db.zoneLoot = db.zoneLoot or {}
    db.items = db.items or {}
    db.items.names = db.items.names or {}
    db.ledger = db.ledger or {}
    if not db.drops then
        -- drops seen before bosses were recorded
        db.drops = {}
        for zone, items in pairs(db.zoneLoot) do
            db.drops[zone] = { Other = {} }
            for id in pairs(items) do db.drops[zone].Other[id] = true end
        end
    end
    if db.session then DB.FixSession(db.session) end
    KL.db = db
end

-- fill in missing tables so older or partial sessions never break lookups
function DB.FixSession(s)
    s.reserves = s.reserves or {}
    s.classes = s.classes or {}
    s.fulfilled = s.fulfilled or {}
    s.awards = s.awards or {}
    s.max = s.max or DEFAULTS.maxReserves
    s.bonus = s.bonus or DEFAULTS.doubleBonus
    return s
end

function DB.NewSession(id, ml)
    return DB.FixSession({ id = id, ml = ml, started = time(), locked = false })
end

function DB:Session()
    return KL.db and KL.db.session
end

-- move the current session into history
function DB:Archive()
    local s = KL.db.session
    if not s then return end
    KL.db.session = nil
    if next(s.reserves) or #s.awards > 0 then
        s.ended = time()
        table.insert(KL.db.history, 1, s)
        for i = #KL.db.history, MAX_HISTORY + 1, -1 do KL.db.history[i] = nil end
    end
end

function DB:RecordDrop(zone, itemID)
    if not zone or zone == "" or not itemID then return end
    KL.db.zoneLoot[zone] = KL.db.zoneLoot[zone] or {}
    KL.db.zoneLoot[zone][itemID] = time()
end
