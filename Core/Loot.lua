local _, KL = ...

local Loot = {}
KL.Loot = Loot

local Group, Rules, Session = KL.Group, KL.Rules, KL.Session

Loot.drops = {}
Loot.open = false
local carried = {}

local QUALITY_NAMES = { [2] = "Uncommon", [3] = "Rare", [4] = "Epic" }

function Loot.WantedThreshold()
    local quality = KL.db.settings.greens == "ROLL" and 2 or KL.db.settings.threshold
    return quality, QUALITY_NAMES[quality]
end

local function Number(value)
    if type(value) == "number" and KL.Readable(value) then return value end
end

local function SlotQuality(slot)
    if not GetLootSlotInfo then return nil end
    return Number((select(5, GetLootSlotInfo(slot))))
end

local function IsItemSlot(slot)
    if GetLootSlotType then
        local kind = Number(GetLootSlotType(slot))
        return kind == nil or kind == 1
    end
    return true
end

local function TakeCarried(link)
    for i, drop in ipairs(carried) do
        if drop.link == link then
            table.remove(carried, i)
            return drop
        end
    end
end

local function CarryDrops()
    for _, drop in ipairs(Loot.drops) do
        if drop.status then carried[#carried + 1] = drop end
    end
    Loot.drops = {}
end

local function Claimed(itemID, except)
    local names = {}
    for _, list in ipairs({ Loot.drops, carried }) do
        for _, drop in ipairs(list) do
            local r = drop.result
            if drop ~= except and drop.itemID == itemID and r and (r.how == "AUTO" or r.how == "SR") then names[r.winner] = true end
        end
    end
    return names
end

local function Decide(drop, decision)
    drop.decision = decision
    if decision.kind == "AUTO" then
        drop.status = "DECIDED"
        drop.result = { winner = decision.winner, how = "AUTO" }
        Group.Announce(string.format("%s is soft reserved%s by %s only, so it's theirs.", drop.link, decision.spec and " for " .. decision.spec or "", decision.winner))
    end
end

function Loot.Scan()
    local drops = {}
    local threshold = KL.db.settings.threshold
    local greens = KL.db.settings.greens == "ROLL" and threshold > 2
    local session = KL.DB:Session()
    local zone = KL.Text(GetRealZoneText and GetRealZoneText())
    local inInstance = KL.Safe(function() return IsInInstance and IsInInstance() and true or false end)
    local boss = KL.Drops.CurrentBoss()
    local members = Group.Members()
    local function Present(name) return Group.Find(name, members) ~= nil end
    local masterLoot = Group.IsMasterLooting()
    local ml = masterLoot and Group.MasterLooter(members)
    local handling = masterLoot
        and ((ml ~= nil and KL.IsMe(ml)) or (ml == nil and Session.IsLootMaster()))
    local count, hidden = Number(GetNumLootItems and GetNumLootItems()) or 0, 0
    CarryDrops()
    Loot.drops = drops

    for slot = 1, count do
        local link = IsItemSlot(slot) and KL.Text(GetLootSlotLink(slot))
        local itemID = KL.ItemID(link)
        if not itemID then hidden = hidden + 1 end
        local quality = SlotQuality(slot) or (itemID and select(3, KL.ItemInfo(itemID)))
        if itemID and inInstance and (quality or 0) >= KL.Drops.MIN_QUALITY then
            KL.Safe(KL.Drops.Record, zone, boss, itemID)
        end
        local isGreen = greens and quality == 2
        if itemID and ((quality or 0) >= threshold or isGreen) then
            if inInstance then KL.Safe(KL.DB.RecordDrop, KL.DB, zone, itemID) end
            KL.Safe(KL.Items.Remember, itemID, link)
            if handling then
                local drop = TakeCarried(link)
                if not drop and isGreen then
                    drop = Loot.NewGreen(link, itemID)
                elseif not drop then
                    drop = { link = link, itemID = itemID, quality = quality }
                    local claimed = Claimed(itemID)
                    Decide(drop, Rules.Decide(session, itemID, function(name) return Present(name) and not claimed[name] end))
                end
                drop.slot = slot
                drops[#drops + 1] = drop
            end
        end
    end
    if handling then
        KL:After(0.3, Loot.AutoGive)
        if KL.db.settings.autoGreenRolls then
            for _, drop in ipairs(drops) do
                if drop.green and not drop.result and drop.status ~= "ROLLING" then KL.Rolls.StartGreen(drop) end
            end
        end
    end
    KL:Debug("Loot window: %s slots (%s unreadable), master loot %s, handled by me %s, %s drops of quality %s+, boss %s.",
        count, hidden, tostring(masterLoot), tostring(handling), #drops, threshold, boss)
    KL:Fire("LOOT_UPDATED")
end

function Loot.Recheck(drop, passed)
    if drop.decision.kind ~= "SR" then return end
    local s = KL.DB:Session()
    local taken = Claimed(drop.itemID, drop)
    for name in pairs(passed or {}) do taken[name] = true end
    for name, items in pairs(s and s.fulfilled or {}) do
        if items[drop.itemID] then taken[name] = true end
    end
    Decide(drop, Rules.Narrow(drop.decision, taken))
end

function Loot.NewGreen(link, itemID)
    local drop = { link = link, itemID = itemID, quality = 2, green = true }
    if KL.BindType(itemID) == 1 then
        drop.decision = { kind = "DE" }
        drop.status = "DECIDED"
        drop.result = { winner = KL.db.settings.disenchanter, how = "DE" }
    else
        drop.decision = { kind = "MSOS", green = true }
    end
    return drop
end

function Loot.AutoGive()
    if not Loot.open or not KL.db.settings.autoGiveGreens or Loot.autoGiving then return end
    for _, drop in ipairs(Loot.drops) do
        local r = drop.result
        if drop.green and r and drop.slot and not drop.giving and not drop.autoTried then
            local target = r.how == "DE" and KL.db.settings.disenchanter or r.winner
            if target then
                drop.autoTried = true
                Loot.autoGiving = true
                Loot.Award(drop)
                KL:After(0.4, function()
                    Loot.autoGiving = false
                    Loot.AutoGive()
                end)
                return
            end
        end
    end
end

function Loot.Give(drop, name, how, score)
    if not Loot.open then
        KL:Print("Open the loot window to hand out %s.", drop.link)
        return false
    end
    if not name then
        KL:Print("Choose who gets %s first.", drop.link)
        return false
    end
    if not drop.slot or KL.Text(GetLootSlotLink(drop.slot)) ~= drop.link then
        drop.slot = nil
        for slot = 1, Number(GetNumLootItems()) or 0 do
            if KL.Text(GetLootSlotLink(slot)) == drop.link then drop.slot = slot break end
        end
        if not drop.slot then
            KL:Print("%s is no longer in the loot window.", drop.link)
            return false
        end
    end
    for i = 1, 40 do
        local candidate = KL.Text(GetMasterLootCandidate(drop.slot, i))
        if candidate and KL.SameName(candidate, name) then
            drop.giving = { name = KL.NameKey(name), how = how, score = score }
            GiveMasterLoot(drop.slot, i)
            return true
        end
    end
    KL:Print("%s can't receive %s (not in range, not eligible or not in the group).", name, drop.link)
    return false
end

function Loot.Award(drop)
    local r = drop.result
    if not r then return false end
    if r.how == "DE" then return Loot.Disenchant(drop) end
    return Loot.Give(drop, r.winner, r.how, r.score)
end

function Loot.Disenchant(drop)
    local de = KL.db.settings.disenchanter
    if not de then
        KL:Print("Choose a disenchanter first.")
        return false
    end
    return Loot.Give(drop, de, "DE")
end

local HOW_TEXT = { AUTO = "soft reserve", SR = "soft reserve roll", MS = "main spec", OS = "off spec", DE = "disenchant", ML = "loot master" }
Loot.HOW_TEXT = HOW_TEXT

KL:RegisterEvent("LOOT_SLOT_CLEARED", function(slot)
    for i, drop in ipairs(Loot.drops) do
        if drop.slot == slot then
            table.remove(Loot.drops, i)
            local g = drop.giving
            if g then
                local n = Session.RecordAward(drop.itemID, g.name, g.how, g.score)
                if n then KL.RollLog.Record(n, drop) end
                Group.Announce(string.format("%s goes to %s (%s).", drop.link, g.name, HOW_TEXT[g.how] or g.how))
            end
            if KL.Rolls.ForDrop(drop) then KL.Rolls.Cancel(drop, true) end
            KL:Fire("LOOT_UPDATED")
            return
        end
    end
end)

KL:RegisterEvent("LOOT_OPENED", function()
    Loot.open = true
    Loot.Scan()
end)

KL:RegisterEvent("LOOT_CLOSED", function()
    Loot.open = false
    CarryDrops()
    for _, drop in ipairs(carried) do
        drop.slot = nil
        drop.giving = nil
        drop.autoTried = nil
    end
    KL:Fire("LOOT_UPDATED")
end)

function Loot.Carried()
    return carried
end

function Loot.ClearCarried()
    wipe(carried)
    KL:Fire("LOOT_UPDATED")
end
