local _, KL = ...

local Session = {}
KL.Session = Session

local Comm, Group, Rules, DB = KL.Comm, KL.Group, KL.Rules, KL.DB

local function S() return DB:Session() end

local NO_RESERVES = "No soft reserves this run: the loot master asks for rolls on each item."
Session.NO_RESERVES = NO_RESERVES
local LOCKED = "Soft reserves are locked. Ask the loot master if you need a change."
local KEEP_PICKS = "Soft reserves are locked: you can fill your empty reserves, but not change the ones you picked."

Session.MAX_EXTRA = 2

function Session.NoReserves()
    local s = S()
    return s ~= nil and s.max == 0
end

function Session.IsLootMaster()
    local s = S()
    return s ~= nil and KL.IsMe(s.ml)
end

local function RunsHere()
    return Session.IsLootMaster() and not Group.OtherMasterLooter()
end

function Session.Locked()
    local s = S()
    return s ~= nil and s.locked
end

function Session.Limit(name)
    local s = S()
    if not s then return KL.db.settings.maxReserves end
    return s.max + (s.extra[name] or 0)
end

local function ReserveText(list)
    local parts = {}
    for i, id in ipairs(list or {}) do parts[i] = id .. (Rules.IsOffSpec(list, id) and "o" or "") end
    return table.concat(parts, ",")
end
Session.ReserveText = ReserveText

local function ParseReserves(text)
    local out = { offSpec = {} }
    for id, mark in string.gmatch(text or "", "(%d+)(o?)") do
        id = tonumber(id)
        out[#out + 1] = id
        if mark == "o" then out.offSpec[id] = true end
    end
    return out
end

local function State(s)
    local counts = (s.counts == true and "1") or (s.counts == false and "0") or ""
    return table.concat({ s.ml, s.max, s.bonus, s.locked and 1 or 0, s.zone or "", KL.version, counts }, "^")
end

local function SendState(prio)
    local s = S()
    Comm:SendLatest("S^" .. s.id .. "^", State(s), prio or "ALERT")
end
Session.SendState = SendState

local function AskByName(names)
    local s = S()
    Comm:SendList("S^" .. s.id .. "^" .. State(s) .. "^", names, ",", "NORMAL")
end

local function SendReserves(name, prio)
    local s = S()
    Comm:SendLatest(table.concat({ "A", s.id, name }, "^") .. "^", table.concat({ s.classes[name] or "", ReserveText(s.reserves[name]), s.extra[name] or "" }, "^"), prio or "NORMAL")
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

local askers = {}

local function SendAll()
    local s = S()
    if not s then return end
    SendState("NORMAL")
    for name in pairs(askers) do SendReserves(name) end
    wipe(askers)
    if s.lootTable then SendTable("BULK") end
    for name in pairs(s.reserves) do SendReserves(name, "BULK") end
    for name in pairs(s.extra) do
        if not s.reserves[name] then SendReserves(name, "BULK") end
    end
    for i, a in ipairs(s.awards) do
        Comm:Send(table.concat({ "W", s.id, i, a.itemID, a.winner, a.how, a.score or "", a.time }, "^"), "BULK")
    end
end

local function Notify(name, text)
    if KL.IsMe(name) then
        KL:Print(text)
    else
        Comm:Send(table.concat({ "N", name, text }, "^"), "NORMAL")
    end
end

local function MatchLootThreshold()
    if not Group.IsMasterLooting() then return end
    local current = Group.LootThreshold()
    local want, name = KL.Loot.WantedThreshold()
    if not current or current == want then return end
    local why = KL.db.settings.greens == "ROLL" and "greens come to you for Need/Greed and disenchanting"
        or string.format("the game handles lower items and only %s and better come to you", name)
    if Group.IAmLeader() then
        Group.SetLootThreshold(want)
        KL:Print("Set the loot threshold to %s so %s.", name, why)
    else
        KL:Print("Ask the group leader to set the loot threshold to %s so %s.", name, why)
    end
end

local function AnnounceStart(s)
    if s.max == 0 then
        Group.Announce("Master loot this run, no soft reserves: I'll ask for rolls on each item. /roll for Main Spec, /roll 99 for Off Spec.", true)
        return
    end
    local twice = s.max > 1 and string.format(" Reserving the same item twice gives +%d on that roll.", s.bonus) or ""
    Group.Announce(string.format("Soft reserves are open: pick %s with Kor'kron Loot (/kl) or whisper me \"!sr [item]\" (\"!sr os [item]\" for Off Spec).%s", Rules.ItemCount(s.max), twice), true)
end

local function HowToStart()
    if not Group.InGroup() then return "Form the party or raid first, then set its loot method to Master Looter." end
    local ml = Group.MasterLooter()
    if ml then return "In this group that's " .. ml .. "." end
    return "The group leader sets the loot method to Master Looter first."
end

function Session.Start()
    local me, s = KL.PlayerName(), S()
    if not Group.RunsLoot(me) then
        KL:Fire("START_REFUSED", HowToStart())
        return false
    end
    if s then
        KL:Print("%s's loot run is still open. If it's over, type /kl end, then start yours.", s.ml)
        return false
    end
    s = DB.NewSession(time(), me)
    s.zone = GetRealZoneText and GetRealZoneText() or nil
    s.max = KL.db.settings.softReserves and KL.db.settings.maxReserves or 0
    s.bonus = KL.db.settings.doubleBonus
    KL.db.session = s
    KL.Loot.ClearCarried()
    SendState()
    AnnounceStart(s)
    KL:Fire("SESSION_UPDATED")
    KL.Attendance.Sample()
    MatchLootThreshold()
    KL.LootTables.AutoPick(function(tbl)
        if S() ~= s then return end
        if tbl then Session.SetLootTable(tbl) end
        if s.max == 0 then return end
        if tbl then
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
    if s.max == 0 then
        KL:Print(NO_RESERVES)
        return
    end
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

function Session.SetLootTable(tbl)
    local s = S()
    if not s or not Session.IsLootMaster() then return end
    s.instance = tbl and tbl.name or nil
    s.lootTable = tbl and tbl.bosses or nil
    Comm:Unqueue("T^" .. s.id .. "^")
    SendTable("NORMAL")
    KL:Fire("SESSION_UPDATED")
end

function Session.End()
    local s = S()
    if not s then return end
    if Session.IsLootMaster() then
        Comm:Send("E^" .. s.id, "ALERT")
        Group.Announce(s.max == 0 and "Loot is closed for this run. Thanks for the run!" or "Soft reserves are closed. Thanks for the run!")
        KL.Attendance.Finish(s)
    end
    DB:Archive()
    KL.Loot.ClearCarried()
    KL:Fire("SESSION_UPDATED")
    KL:After(10, function() KL.Ledger.SendManifest() end)
end

Session.FORGOTTEN_AFTER = 12 * 3600
local GUILD_INFO_WAIT = 10

local function Close(s, ifMine)
    if KL.IsMe(s.ml) then
        KL:Print(ifMine, date("%b %d", s.started))
        KL:After(GUILD_INFO_WAIT, function() KL.Attendance.Finish(s) end)
    end
    DB:Archive()
end

function Session.CloseForgotten()
    local s = S()
    if not s or time() - s.started < Session.FORGOTTEN_AFTER then return false end
    Close(s, "You never ended your run from %s, so it's closed now.")
    KL.Loot.ClearCarried()
    return true
end

local function CheckChange(s, name, items, byLootMaster)
    local locked = s.locked and not byLootMaster
    if locked and not s.extra[name] then return nil, LOCKED end
    local list, reason = Rules.CheckReserves(items, s.max + (s.extra[name] or 0))
    if not list then return nil, reason end
    if locked and not Rules.Keeps(s.reserves[name], list) then return nil, KEEP_PICKS end
    return list
end

function Session.SetReserves(name, items, byLootMaster)
    local s = S()
    if not s then return false, "No soft reserves are running." end
    if s.max == 0 then return false, NO_RESERVES end
    name = KL.NameKey(name)
    local member = Group.Find(name)
    if member then name = member.name end
    local list, reason = CheckChange(s, name, items, byLootMaster)
    if not list then return false, reason end
    if member then s.classes[name] = member.class end
    s.reserves[name] = (#list > 0) and list or nil
    SendReserves(name)
    KL:Fire("SESSION_UPDATED")
    return true
end

function Session.Request(items)
    local s = S()
    if not s then
        KL:Print("No soft reserves are running in your group.")
        return false
    end
    if Session.IsLootMaster() then
        local ok, reason = Session.SetReserves(KL.PlayerName(), items, true)
        if not ok then KL:Print(reason) end
        return ok
    end
    if s.max == 0 then
        KL:Print(NO_RESERVES)
        return false
    end
    local list, reason = CheckChange(s, KL.PlayerName(), items)
    if not list then
        KL:Print(reason)
        return false
    end
    Comm:Send(table.concat({ "V", s.id, ReserveText(list) }, "^"), "ALERT")
    return true
end

local function TellExtra(name, limit)
    local text = string.format("an extra soft reserve, %d in all: pick it with Kor'kron Loot (/kl sr) or whisper me \"!sr [item]\".", limit)
    Group.Announce(name .. " gets " .. text)
    if KL.IsMe(name) then
        KL:Fire("PICK_RESERVES")
        return
    end
    local member = Group.Find(name)
    if member and member.online then Group.Whisper(name, "You get " .. text) end
end

function Session.GiveExtra(name, change)
    local s = S()
    if not s or not Session.IsLootMaster() or s.max == 0 then return false end
    local extra = (s.extra[name] or 0) + change
    if extra < 0 or extra > Session.MAX_EXTRA then return false end
    local limit = s.max + extra
    local reserved = #(s.reserves[name] or {})
    if reserved > limit then
        KL:Print("%s has already picked %d items. Right-click one of them to remove it first.", name, reserved)
        return false
    end
    s.extra[name] = extra > 0 and extra or nil
    SendReserves(name)
    if change > 0 then
        TellExtra(name, limit)
    else
        Group.Announce(string.format("%s's extra soft reserve is taken back: %d in all.", name, limit))
    end
    KL:Fire("SESSION_UPDATED")
    return true
end

function Session.RecordAward(itemID, winner, how, score, index, at)
    local s = S()
    if not s then return end
    local award = { itemID = itemID, winner = winner, how = how, score = score, time = at or time() }
    index = index or (#s.awards + 1)
    s.awards[index] = award
    if how == "SR" or how == "AUTO" then
        s.fulfilled[winner] = s.fulfilled[winner] or {}
        s.fulfilled[winner][itemID] = true
    end
    KL.Ledger.RecordSession(s, index)
    if Session.IsLootMaster() then
        Comm:Send(table.concat({ "W", s.id, index, itemID, winner, how, score or "", award.time }, "^"), "NORMAL")
    end
    KL:Fire("SESSION_UPDATED")
    return index
end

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
            table.insert(byItem[id].names, name .. (n > 1 and " (x2)" or "") .. (Rules.IsOffSpec(list, id) and " (OS)" or ""))
        end
    end
    for _, e in ipairs(order) do table.sort(e.names) end
    table.sort(order, function(a, b) return a.itemID < b.itemID end)
    return order
end

function Session.PostList()
    if Session.NoReserves() then
        KL:Print(NO_RESERVES)
        return
    end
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
    if Session.NoReserves() then
        KL:Print(NO_RESERVES)
        return
    end
    local missing = Session.Missing()
    if #missing == 0 then
        Group.Announce("Everyone has picked their soft reserves.")
    else
        Group.Announce("Still need soft reserves from: " .. table.concat(missing, ", "))
    end
end

local function ReserveSummary(name)
    local s = S()
    local list = s and s.reserves[name]
    if not list or #list == 0 then return "You have no soft reserves." end
    local parts = {}
    for i, id in ipairs(list) do parts[i] = KL.ItemText(id) .. (Rules.IsOffSpec(list, id) and " (Off Spec)" or "") end
    return "Your soft reserves: " .. table.concat(parts, ", ")
end

local function ReserveHelp(limit, bonus)
    local twice = limit > 1 and ", the same item twice gives +" .. bonus or ""
    return string.format("Whisper \"!sr [item link]\" to reserve (up to %d%s), \"!sr os [item link]\" for Off Spec (Main Spec reserves beat it), \"!sr\" to see yours, \"!sr clear\" to start over.", limit, twice)
end

local function LinkedItems(command)
    local ids = {}
    for id in string.gmatch(command, "|Hitem:(%d+)") do ids[#ids + 1] = tonumber(id) end
    if #ids == 0 then
        for id in string.gmatch(command, "%d+") do ids[#ids + 1] = tonumber(id) end
    end
    return ids
end

local function SaysOffSpec(command)
    local words = string.lower((string.gsub(command, "|H.-|h.-|h", "")))
    return string.find(words, "%f[%a]os%f[%A]") ~= nil or string.find(words, "%f[%a]off") ~= nil
end

local function WithAdded(list, ids, offSpec)
    local items = Rules.CopyReserves(list)
    for _, id in ipairs(ids) do
        items[#items + 1] = id
        items.offSpec[id] = offSpec or nil
    end
    return items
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
    if s.max == 0 then
        Group.Whisper(sender, NO_RESERVES)
        return
    end
    local name = member.name
    local lower = string.lower(strtrim(command))

    if lower == "" or lower == "list" then
        Group.Whisper(sender, ReserveSummary(name))
        return
    elseif lower == "help" then
        Group.Whisper(sender, ReserveHelp(Session.Limit(name), s.bonus))
        return
    end

    local items
    if lower == "clear" then
        items = {}
    else
        local added = LinkedItems(command)
        if #added == 0 then
            Group.Whisper(sender, "Shift-click the item into your whisper: !sr [item]. Whisper \"!sr help\" for more.")
            return
        end
        items = WithAdded(s.reserves[name], added, SaysOffSpec(command))
        local limit = Session.Limit(name)
        if #items > limit then
            Group.Whisper(sender, string.format("You can only reserve %s.%s", Rules.ItemCount(limit), s.locked and "" or " Whisper \"!sr clear\" to start over."))
            return
        end
    end

    local ok, reason = Session.SetReserves(name, items)
    Group.Whisper(sender, ok and ReserveSummary(name) or reason)
end

KL:RegisterEvent("CHAT_MSG_WHISPER", function(text, sender)
    Session.HandleWhisper(text, sender)
end)

local NEWCOMER_CHECK, ANSWER_TIME, ASKS = 3, 10, 2
local seen, seenRun = {}, nil
local otherRuns = {}

local function TellOtherRun(name)
    local id = S().id
    if otherRuns[name] == id then return end
    otherRuns[name] = id
    KL:Print("%s has Kor'kron Loot, but it isn't picking up your run. They probably still have a run of their own open, which can also pull raiders on 1.9.2 or older away from yours. Ask them to type /kl end, then /reload.", name)
end

local function OnlineNow()
    local names = {}
    for _, m in ipairs(Group.Members()) do
        if m.online then names[m.name] = true end
    end
    return names
end

local function WithoutAddon(s, name)
    if s.told[name] or s.reserves[name] then return false end
    if not Comm.heard[name] then return true end
    s.told[name] = true
    TellOtherRun(name)
    return false
end

local function CheckNewcomers(s, members)
    local now, here, silent, without = GetTime(), {}, {}, nil
    for _, m in ipairs(members) do
        if m.online and not KL.IsMe(m.name) then
            local n = seen[m.name] or { since = now, asked = 0, hello = seenRun ~= s.id and s.told[m.name] }
            here[m.name] = n
            local waited = not n.hello and now - n.since >= ANSWER_TIME * (n.asked + 1)
            if waited and n.asked < ASKS then
                n.asked = n.asked + 1
                silent[#silent + 1] = m.name
            elseif waited and WithoutAddon(s, m.name) then
                without = without or m.name
            end
        end
    end
    seen, seenRun = here, s.id
    if #silent > 0 then AskByName(silent) end
    return without
end

local function HowToReserve(limit)
    return string.format("Soft reserves are open, and I don't detect the Kor'kron Loot addon on you. Whisper me !sr and shift-click your %s in: !sr%s (for Off Spec: !sr os [item])",
        limit == 1 and "item" or limit .. " items", string.rep(" [item]", limit))
end

local function TellNewcomer()
    if not RunsHere() then return end
    local s, members = S(), Group.Members()
    if #members == 0 then return end
    s.told = s.told or OnlineNow()
    local name = CheckNewcomers(s, members)
    if not name or s.max == 0 or s.locked or not KL.db.settings.announce or Group.ChatLocked() then return end
    s.told[name] = true
    Group.Whisper(name, HowToReserve(Session.Limit(name)))
end

local function NewcomerTick()
    KL:After(NEWCOMER_CHECK, NewcomerTick)
    TellNewcomer()
end
KL:After(NEWCOMER_CHECK, NewcomerTick)

local function FromLootMaster(name, id)
    local s = S()
    return s ~= nil and tostring(s.id) == tostring(id) and KL.SameName(s.ml, name)
end

local function NamesMe(list)
    for name in string.gmatch(list or "", "[^,]+") do
        if KL.IsMe(name) then return true end
    end
    return false
end

Comm:RegisterHandler("S", function(name, f)
    local id = tonumber(f[2])
    local s = S()
    if not id then return end
    if not (s and tostring(s.id) == tostring(id)) then
        if not Group.RunsLoot(name) then
            if RunsHere() then TellOtherRun(name) end
            return
        end
        if s then Close(s, name .. " is the Master Looter here, so your own run from %s is closed.") end
        s = DB.NewSession(id, KL.NameKey(f[3]) or name)
        KL.db.session = s
        KL.Loot.ClearCarried()
        if tonumber(f[4]) == 0 then
            KL:Print("%s started a master loot run: no soft reserves. They'll ask for rolls on each item.", name)
        else
            KL:Print("%s opened soft reserves for this run. Type /kl sr to pick yours.", name)
        end
        KL:Fire("SESSION_OPENED")
    elseif not FromLootMaster(name, id) then
        return
    end
    local unlocked = s.locked and f[6] ~= "1"
    s.max = tonumber(f[4]) or s.max
    s.bonus = tonumber(f[5]) or s.bonus
    s.locked = f[6] == "1"
    s.zone = (f[7] ~= "" and f[7]) or s.zone
    if f[9] == "1" then s.counts = true elseif f[9] == "0" then s.counts = false else s.counts = nil end
    if f[8] and KL.CompareVersions(f[8], KL.version) > 0 and not Session.newerNoticed then
        Session.newerNoticed = true
        KL:Print("A newer version (%s) is in use by the loot master.", f[8])
    end
    KL:Fire("SESSION_UPDATED")
    if unlocked and not s.reserves[KL.PlayerName()] then KL:Fire("PICK_RESERVES") end
    if NamesMe(f[10]) then Session.Ask() end
end)

Comm:RegisterHandler("A", function(name, f)
    local s = S()
    if not FromLootMaster(name, f[2]) then return end
    local target = KL.NameKey(f[3])
    if not target then return end
    local list = ParseReserves(f[5])
    s.reserves[target] = (#list > 0) and list or nil
    if f[4] ~= "" then s.classes[target] = f[4] end
    local had, extra = s.extra[target] or 0, tonumber(f[6])
    s.extra[target] = (extra and extra >= 1) and math.min(math.floor(extra), Session.MAX_EXTRA) or nil
    KL:Fire("SESSION_UPDATED")
    local gained = (s.extra[target] or 0) > had
    if gained and KL.IsMe(target) and #list < Session.Limit(target) then KL:Fire("PICK_RESERVES") end
end)

Comm:RegisterHandler("W", function(name, f)
    local s = S()
    if not FromLootMaster(name, f[2]) then return end
    local index, itemID, winner = tonumber(f[3]), tonumber(f[4]), KL.NameKey(f[5])
    if not index or not itemID or not winner or index > #s.awards + 50 then return end
    for i = #s.awards + 1, index - 1 do s.awards[i] = { itemID = 0, how = "?", time = 0 } end
    Session.RecordAward(itemID, winner, f[6], tonumber(f[7]), index, tonumber(f[8]))
end)

Comm:RegisterHandler("E", function(name, f)
    if not FromLootMaster(name, f[2]) then return end
    KL:Print("The loot master closed soft reserves for this run.")
    DB:Archive()
    KL.Loot.ClearCarried()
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

Comm:RegisterHandler("Q", function(name)
    if not RunsHere() then return end
    local s = S()
    local member = Group.Find(name)
    if member then name = member.name end
    askers[name] = true
    seen[name] = { hello = true }
    if s.told then s.told[name] = true end
    KL:Debounce("sendAll", 2, SendAll)
end)

Comm:RegisterHandler("V", function(name, f)
    local s = S()
    if not s or not Session.IsLootMaster() or tostring(s.id) ~= f[2] then return end
    if not Group.IsMember(name) then return end
    local ok, reason = Session.SetReserves(name, ParseReserves(f[3]))
    if not ok then
        Notify(name, reason)
        SendReserves(KL.NameKey(name))
    end
end)

Comm:RegisterHandler("N", function(name, f)
    local s = S()
    if not s or not KL.SameName(s.ml, name) or not KL.IsMe(f[2]) then return end
    KL:Print(f[3] or "")
end)

local ANSWER_WAIT = 15

local function TellNotMasterLooter()
    local ml = Session.IsLootMaster() and Group.OtherMasterLooter()
    if ml then KL:Print("%s is the Master Looter now. People who join don't get your loot run until you're Master Looter again.", ml) end
end

function Session.Ask()
    if not Group.InGroup() or RunsHere() then return end
    KL:Throttle("ask", 10, function() Comm:Send("Q", "NORMAL") end)
    KL:Debounce("notMasterLooter", ANSWER_WAIT, TellNotMasterLooter)
end
