-- Kor'kron Loot: the session (a dungeon or raid run) and everyone's soft reserves.
--
-- The loot master owns the session. Raiders with the addon keep a mirror of it; raiders
-- without it whisper the loot master "!sr <item link>". Messages (prefix KRLOOT, "^"-separated):
--   S^id^ml^max^bonus^locked^zone^version   session state            (loot master)
--   A^id^name^class^itemID,itemID           one raider's reserves     (loot master)
--   W^id^n^itemID^winner^how^score          award number n            (loot master)
--   E^id                                     session ended            (loot master)
--   T^id^0^instance  /  T^id^n^boss^itemIDs   the run's loot table      (loot master)
--   Q                                        "send me the session"    (anyone)
--   V^id^itemID,itemID                       "set my reserves to..."  (raider)
--   N^name^text                              a message for one raider (loot master)
local _, KL = ...

local Session = {}
KL.Session = Session

local Comm, Group, Rules, DB = KL.Comm, KL.Group, KL.Rules, KL.DB

local function S() return DB:Session() end

function Session.Active()
    return S() ~= nil
end

function Session.IsLootMaster()
    local s = S()
    return s ~= nil and KL.IsMe(s.ml)
end

function Session.Locked()
    local s = S()
    return s ~= nil and s.locked
end

function Session.Max()
    local s = S()
    return s and s.max or KL.db.settings.maxReserves
end

local function IdList(items)
    local parts = {}
    for i, id in ipairs(items or {}) do parts[i] = tostring(id) end
    return table.concat(parts, ",")
end

local function ParseIds(text)
    local out = {}
    for id in string.gmatch(text or "", "%d+") do out[#out + 1] = tonumber(id) end
    return out
end

-- broadcasting (loot master) -----------------------------------------------------------

local function SendState(prio)
    local s = S()
    Comm:Send(table.concat({ "S", s.id, s.ml, s.max, s.bonus, s.locked and 1 or 0, s.zone or "", KL.version }, "^"), prio or "ALERT")
end

local function SendReserves(name, prio)
    local s = S()
    Comm:Send(table.concat({ "A", s.id, name, s.classes[name] or "", IdList(s.reserves[name]) }, "^"), prio or "NORMAL")
end

local function SendTable(prio)
    local s = S()
    Comm:Send(table.concat({ "T", s.id, 0, s.instance or "" }, "^"), prio)
    for i, boss in ipairs(s.lootTable or {}) do
        local ids = {}
        for j, id in ipairs(boss.items) do ids[j] = tostring(id) end
        Comm:SendList(table.concat({ "T", s.id, i, (string.gsub(boss.name, "%^", "")) }, "^") .. "^", ids, ",", prio)
    end
end

local function SendAll()
    local s = S()
    if not s then return end
    SendState("NORMAL")
    if s.lootTable then SendTable("BULK") end
    for name in pairs(s.reserves) do SendReserves(name, "BULK") end
    for i, a in ipairs(s.awards) do
        Comm:Send(table.concat({ "W", s.id, i, a.itemID, a.winner, a.how, a.score or "" }, "^"), "BULK")
    end
end

local function Notify(name, text)
    if KL.IsMe(name) then
        KL:Print(text)
    else
        Comm:Send(table.concat({ "N", name, text }, "^"), "NORMAL")
    end
end

-- running a session (loot master) --------------------------------------------------------

function Session.Start()
    if S() then
        KL:Print("Soft reserves are already running. End them first.")
        return false
    end
    local me = KL.PlayerName()
    if Group.InGroup() and not Group.IsManager(me) then
        KL:Print("Only the group leader, a raid assistant or the master looter can start soft reserves.")
        return false
    end
    local s = DB.NewSession(time(), me)
    s.zone = GetRealZoneText and GetRealZoneText() or nil
    s.max = KL.db.settings.maxReserves
    s.bonus = KL.db.settings.doubleBonus
    KL.db.session = s
    SendState()
    Group.Announce(string.format("Soft reserves are open: pick %d items with Kor'kron Loot (/kl) or whisper me \"!sr [item]\". Reserving the same item twice gives +%d on that roll.", s.max, s.bonus), true)
    KL:Fire("SESSION_UPDATED")
    -- greens only reach the master looter if the game's loot threshold lets them through
    if KL.db.settings.greens == "ROLL" and Group.IsMasterLooting() then
        local current = Group.LootThreshold()
        if current and current > 2 then
            if Group.IAmLeader() then
                Group.SetLootThreshold(2)
                KL:Print("Set the loot threshold to Uncommon so greens come to you for Need/Greed and disenchanting.")
            else
                KL:Print("Ask the group leader to set the loot threshold to Uncommon, or greens won't reach you.")
            end
        end
    end
    -- give the picker this instance's loot table
    KL.LootTables.AutoPick(function(tbl)
        if S() ~= s then return end
        if tbl then
            Session.SetLootTable(tbl)
            KL:Print("Loot table for this run: %s. Use \"Loot table\" to change it.", tbl.name)
        else
            KL:Print("No loot table found for this zone. Pick one with \"Loot table\" so raiders can browse it.")
        end
    end)
    return true
end

function Session.SetLocked(locked)
    local s = S()
    if not s or not Session.IsLootMaster() then return end
    s.locked = locked and true or false
    SendState()
    if locked then
        local players, items = 0, 0
        for _, list in pairs(s.reserves) do
            if #list > 0 then players = players + 1 end
            items = items + #list
        end
        Group.Announce(string.format("Soft reserves are locked: %d raiders reserved %d items.", players, items))
    else
        Group.Announce("Soft reserves are open again.")
    end
    KL:Fire("SESSION_UPDATED")
end

-- tbl = { name, bosses = { { name, items } } } or nil for none (loot master)
function Session.SetLootTable(tbl)
    local s = S()
    if not s or not Session.IsLootMaster() then return end
    s.instance = tbl and tbl.name or nil
    s.lootTable = tbl and tbl.bosses or nil
    SendTable("NORMAL")
    KL:Fire("SESSION_UPDATED")
end

function Session.End()
    local s = S()
    if not s then return end
    if Session.IsLootMaster() then
        Comm:Send("E^" .. s.id, "ALERT")
        Group.Announce("Soft reserves are closed. Thanks for the run!")
    end
    DB:Archive()
    KL:Fire("SESSION_UPDATED")
    KL:After(10, function() KL.Ledger.SendManifest() end)
end

-- store a raider's reserves; the loot master can always edit, raiders only while unlocked.
-- Returns true or false and a reason.
function Session.SetReserves(name, items, byLootMaster)
    local s = S()
    if not s then return false, "No soft reserves are running." end
    if s.locked and not byLootMaster then return false, "Soft reserves are locked." end
    local list, reason = Rules.CheckReserves(items, s.max)
    if not list then return false, reason end
    name = KL.NameKey(name)
    local member = Group.Find(name)
    if member then
        name = member.name
        s.classes[name] = member.class
    end
    s.reserves[name] = (#list > 0) and list or nil
    SendReserves(name)
    KL:Fire("SESSION_UPDATED")
    return true
end

-- a raider (or the loot master for themselves) picks reserves
function Session.Request(items)
    local s = S()
    if not s then
        KL:Print("No soft reserves are running in your group.")
        return false
    end
    if Session.IsLootMaster() then
        local ok, reason = Session.SetReserves(KL.PlayerName(), items)
        if not ok then KL:Print(reason) end
        return ok
    end
    if s.locked then
        KL:Print("Soft reserves are locked. Ask the loot master if you need a change.")
        return false
    end
    local list, reason = Rules.CheckReserves(items, s.max)
    if not list then
        KL:Print(reason)
        return false
    end
    Comm:Send(table.concat({ "V", s.id, IdList(list) }, "^"), "ALERT")
    return true
end

-- index: where the loot master filed it (raiders), so a re-sent award replaces itself
function Session.RecordAward(itemID, winner, how, score, index)
    local s = S()
    if not s then return end
    local award = { itemID = itemID, winner = winner, how = how, score = score, time = time() }
    index = index or (#s.awards + 1)
    s.awards[index] = award
    if how == "SR" or how == "AUTO" then
        s.fulfilled[winner] = s.fulfilled[winner] or {}
        s.fulfilled[winner][itemID] = true
    end
    KL.Ledger.RecordSession(s, index)
    if Session.IsLootMaster() then
        Comm:Send(table.concat({ "W", s.id, index, itemID, winner, how, score or "" }, "^"), "NORMAL")
    end
    KL:Fire("SESSION_UPDATED")
end

-- group chat summaries ----------------------------------------------------------------------

-- { { itemID, names = { "A", "B (x2)" } } } sorted by item
function Session.ByItem()
    local s = S()
    local byItem, order = {}, {}
    if not s then return order end
    for name, list in pairs(s.reserves) do
        local counts = {}
        for _, id in ipairs(list) do counts[id] = (counts[id] or 0) + 1 end
        for id, n in pairs(counts) do
            if not byItem[id] then
                byItem[id] = { itemID = id, names = {} }
                order[#order + 1] = byItem[id]
            end
            table.insert(byItem[id].names, n > 1 and (name .. " (x2)") or name)
        end
    end
    for _, e in ipairs(order) do table.sort(e.names) end
    table.sort(order, function(a, b) return a.itemID < b.itemID end)
    return order
end

function Session.PostList()
    local order = Session.ByItem()
    if #order == 0 then
        Group.Announce("Nobody has soft reserved anything yet.")
        return
    end
    Group.Announce("Soft reserves:")
    for _, e in ipairs(order) do
        Group.Announce(KL.ItemText(e.itemID) .. ": " .. table.concat(e.names, ", "))
    end
end

function Session.Missing()
    local s = S()
    local out = {}
    if not s then return out end
    for _, m in ipairs(Group.Members()) do
        if not s.reserves[m.name] then out[#out + 1] = m.name end
    end
    table.sort(out)
    return out
end

function Session.PostMissing()
    local missing = Session.Missing()
    if #missing == 0 then
        Group.Announce("Everyone has picked their soft reserves.")
    else
        Group.Announce("Still need soft reserves from: " .. table.concat(missing, ", "))
    end
end

-- whisper commands (loot master) -------------------------------------------------------------

local function ReserveSummary(name)
    local s = S()
    local list = s and s.reserves[name]
    if not list or #list == 0 then return "You have no soft reserves." end
    local parts = {}
    for i, id in ipairs(list) do parts[i] = KL.ItemText(id) end
    return "Your soft reserves: " .. table.concat(parts, ", ")
end

function Session.HandleWhisper(text, sender)
    text, sender = KL.Text(text), KL.Text(sender)
    if not text or not sender then return end
    local s = S()
    local command = string.match(text or "", "^%s*![sS][rR]%s*(.*)$")
    if not command or not s or not Session.IsLootMaster() then return end
    local member = Group.Find(sender)
    if not member then
        Group.Whisper(sender, "You need to be in the group to soft reserve.")
        return
    end
    local name = member.name
    local lower = string.lower(strtrim(command))

    if lower == "" or lower == "list" then
        Group.Whisper(sender, ReserveSummary(name))
        return
    elseif lower == "help" then
        Group.Whisper(sender, string.format("Whisper \"!sr [item link]\" to reserve (up to %d, the same item twice gives +%d), \"!sr\" to see yours, \"!sr clear\" to start over.", s.max, s.bonus))
        return
    end

    local items
    if lower == "clear" then
        items = {}
    else
        local added = {}
        for id in string.gmatch(command, "|Hitem:(%d+)") do added[#added + 1] = tonumber(id) end
        if #added == 0 then
            for id in string.gmatch(command, "%d+") do added[#added + 1] = tonumber(id) end -- plain item IDs
        end
        if #added == 0 then
            Group.Whisper(sender, "Shift-click the item into your whisper: !sr [item]. Whisper \"!sr help\" for more.")
            return
        end
        items = {}
        for _, id in ipairs(s.reserves[name] or {}) do items[#items + 1] = id end
        for _, id in ipairs(added) do items[#items + 1] = id end
        if #items > s.max then
            Group.Whisper(sender, string.format("You can only reserve %d items. Whisper \"!sr clear\" to start over.", s.max))
            return
        end
    end

    local ok, reason = Session.SetReserves(name, items)
    Group.Whisper(sender, ok and ReserveSummary(name) or reason)
end

KL:RegisterEvent("CHAT_MSG_WHISPER", function(text, sender)
    Session.HandleWhisper(text, sender)
end)

-- receiving -----------------------------------------------------------------------------

local function FromLootMaster(name, id)
    local s = S()
    return s ~= nil and tostring(s.id) == tostring(id) and KL.SameName(s.ml, name)
end

Comm:RegisterHandler("S", function(name, f)
    local id = tonumber(f[2])
    local s = S()
    if not id then return end
    if not (s and tostring(s.id) == tostring(id)) then
        -- a new session: only from someone running the group, and never over our own
        if Session.IsLootMaster() or not Group.IsManager(name) then return end
        if s then DB:Archive() end
        s = DB.NewSession(id, KL.NameKey(f[3]) or name)
        KL.db.session = s
        KL:Print("%s opened soft reserves for this run. Type /kl sr to pick yours.", name)
        KL:Fire("SESSION_OPENED")
    elseif not FromLootMaster(name, id) then
        return
    end
    s.max = tonumber(f[4]) or s.max
    s.bonus = tonumber(f[5]) or s.bonus
    s.locked = f[6] == "1"
    s.zone = (f[7] ~= "" and f[7]) or s.zone
    if f[8] and KL.CompareVersions(f[8], KL.version) > 0 and not Session.newerNoticed then
        Session.newerNoticed = true
        KL:Print("A newer version (%s) is in use by the loot master.", f[8])
    end
    KL:Fire("SESSION_UPDATED")
end)

Comm:RegisterHandler("A", function(name, f)
    local s = S()
    if not FromLootMaster(name, f[2]) then return end
    local target = KL.NameKey(f[3])
    if not target then return end
    local list = ParseIds(f[5])
    s.reserves[target] = (#list > 0) and list or nil
    if f[4] ~= "" then s.classes[target] = f[4] end
    KL:Fire("SESSION_UPDATED")
end)

Comm:RegisterHandler("W", function(name, f)
    local s = S()
    if not FromLootMaster(name, f[2]) then return end
    local index, itemID, winner = tonumber(f[3]), tonumber(f[4]), KL.NameKey(f[5])
    if not index or not itemID or not winner or index > #s.awards + 50 then return end
    -- fill any gap from a missed message so the list stays a proper array
    for i = #s.awards + 1, index - 1 do s.awards[i] = { itemID = 0, how = "?", time = 0 } end
    Session.RecordAward(itemID, winner, f[6], tonumber(f[7]), index)
end)

Comm:RegisterHandler("E", function(name, f)
    if not FromLootMaster(name, f[2]) then return end
    KL:Print("The loot master closed soft reserves for this run.")
    DB:Archive()
    KL:Fire("SESSION_UPDATED")
    KL:After(10 + math.random() * 20, function() KL.Ledger.SendManifest() end)
end)

Comm:RegisterHandler("T", function(name, f)
    local s = S()
    if not FromLootMaster(name, f[2]) then return end
    local index = tonumber(f[3])
    if index == 0 then
        s.instance = (f[4] ~= "" and f[4]) or nil
        s.lootTable = s.instance and {} or nil
    elseif index and s.lootTable then
        local boss = s.lootTable[index]
        if not boss then
            boss = { name = f[4], items = {} }
            s.lootTable[index] = boss
        end
        local have = {}
        for _, id in ipairs(boss.items) do have[id] = true end
        for id in string.gmatch(f[5] or "", "%d+") do
            id = tonumber(id)
            if not have[id] then
                have[id] = true
                boss.items[#boss.items + 1] = id
            end
        end
    end
    KL:Throttle("lootTableArrived", 0.5, function() KL:Fire("SESSION_UPDATED") end)
end)

Comm:RegisterHandler("Q", function()
    if not Session.IsLootMaster() then return end
    KL:Debounce("sendAll", 2, SendAll)
end)

Comm:RegisterHandler("V", function(name, f)
    local s = S()
    if not s or not Session.IsLootMaster() or tostring(s.id) ~= f[2] then return end
    if not Group.IsMember(name) then return end
    local ok, reason = Session.SetReserves(name, ParseIds(f[3]))
    if not ok then
        Notify(name, reason)
        SendReserves(KL.NameKey(name)) -- put their picker back to what we have
    end
end)

Comm:RegisterHandler("N", function(name, f)
    local s = S()
    if not s or not KL.SameName(s.ml, name) or not KL.IsMe(f[2]) then return end
    KL:Print(f[3] or "")
end)

-- ask the loot master for the session after joining a group or reloading
function Session.Ask()
    if Group.InGroup() and not Session.IsLootMaster() then
        KL:Throttle("ask", 10, function() Comm:Send("Q", "NORMAL") end)
    end
end
