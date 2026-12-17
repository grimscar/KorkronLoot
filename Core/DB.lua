local _, KL = ...

local DB = {}
KL.DB = DB

DB.SCHEMA = 1
local MAX_HISTORY = 25

local DEFAULTS = {
    debug = false,
    minimap = { angle = 220, hide = false },
    tooltips = true,
    rollTime = 20,
    doubleBonus = 10,
    maxReserves = 2,
    softReserves = true,
    threshold = 3,
    greens = "GAME",
    greenRollTime = 60,
    autoGreenRolls = true,
    autoGiveGreens = true,
    announce = true,
    raidWarning = true,
    disenchanter = nil,
    shareLedger = true,
    shareConsumables = true,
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
    if not db.settings.greenRollsSideBySide then
        db.settings.greenRollsSideBySide = true
        if db.settings.greenRollTime == 10 then db.settings.greenRollTime = 60 end
    end
    if not db.settings.greensLeftToGame then
        db.settings.greensLeftToGame = true
        db.settings.greens = "GAME"
    end
    db.history = db.history or {}
    db.zoneLoot = db.zoneLoot or {}
    db.items = db.items or {}
    db.items.names = db.items.names or {}
    db.ledger = db.ledger or {}
    db.consumables = db.consumables or {}
    db.specs = db.specs or {}
    db.myBanks = db.myBanks or {}
    if not db.drops then
        db.drops = {}
        for zone, items in pairs(db.zoneLoot) do
            db.drops[zone] = { Other = {} }
            for id in pairs(items) do db.drops[zone].Other[id] = true end
        end
    end
    if db.session then DB.FixSession(db.session) end
    KL.db = db
end

function DB.FixSession(s)
    s.reserves = s.reserves or {}
    s.classes = s.classes or {}
    s.fulfilled = s.fulfilled or {}
    s.extra = s.extra or {}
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
