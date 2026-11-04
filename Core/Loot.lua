-- Kor'kron Loot: the open loot window. For the master looter it lists every drop worth
-- handling, works out what the rules say for each, and hands items out with GiveMasterLoot
-- (allowed for addons, unlike guild promotions). Everyone records what dropped where, which
-- fills the "drops here" list in the reserve picker.
local _, KL = ...

local Loot = {}
KL.Loot = Loot

local Group, Rules, Session = KL.Group, KL.Rules, KL.Session

Loot.drops = {}   -- the open corpse: { slot, link, itemID, quality, decision, status, result }
Loot.open = false
local carried = {} -- decided but not handed out yet, kept across closing and reopening the corpse

-- the game may hide any of these from addons inside instances; treat hidden as unknown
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

-- rebuild the list of drops from the open loot window
function Loot.Scan()
    local drops = {}
    local threshold = KL.db.settings.threshold
    local greens = KL.db.settings.greens == "ROLL" and threshold > 2
    local session = KL.DB:Session()
    local zone = KL.Text(GetRealZoneText and GetRealZoneText())
    local inInstance = KL.Safe(function() return IsInInstance and IsInInstance() and true or false end)
    local boss = KL.Drops.CurrentBoss()
    -- the raid roster once for the whole corpse (each reserve check would read it again)
    local members = Group.Members()
    local function Present(name) return Group.Find(name, members) ~= nil end
    local masterLoot = Group.IsMasterLooting()
    local ml = masterLoot and Group.MasterLooter(members)
    local handling = masterLoot
        and ((ml ~= nil and KL.IsMe(ml)) or (ml == nil and Session.IsLootMaster()))
    local count, hidden = Number(GetNumLootItems and GetNumLootItems()) or 0, 0

    for slot = 1, count do
        local link = IsItemSlot(slot) and KL.Text(GetLootSlotLink(slot))
        local itemID = KL.ItemID(link)
        if not itemID then hidden = hidden + 1 end
        local quality = SlotQuality(slot) or (itemID and select(3, KL.ItemInfo(itemID)))
        -- side notes must never stop the loot list from being built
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
                    drop.decision = Rules.Decide(session, itemID, Present)
                    if drop.decision.kind == "AUTO" then
                        drop.status = "DECIDED"
                        drop.result = { winner = drop.decision.winner, how = "AUTO" }
                        Group.Announce(string.format("%s is soft reserved by %s only, so it's theirs.", link, drop.decision.winner))
                    end
                end
                drop.slot = slot
                drops[#drops + 1] = drop
            end
        end
    end
    Loot.drops = drops
    if handling then
        KL:After(0.3, Loot.AutoGive)
        -- greens start rolling right away; they run side by side while the raid moves on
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

-- greens below the soft reserve threshold: no reserves, just the guild's simple rule
--   binds on pickup  -> the disenchanter
--   anything else    -> a quick Need/Greed roll (Need = /roll, Greed = /roll 99)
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

-- hand out decided greens one at a time without the loot master clicking each
function Loot.AutoGive()
    if not Loot.open or not KL.db.settings.autoGiveGreens or Loot.autoGiving then return end
    for _, drop in ipairs(Loot.drops) do
        local r = drop.result
        if drop.green and r and drop.slot and not drop.giving and not drop.autoTried then
            local target = r.how == "DE" and KL.db.settings.disenchanter or r.winner
            if target then
                drop.autoTried = true -- one attempt; a failure leaves the Give button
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

-- hand a drop to someone; how = "AUTO", "SR", "MS", "OS", "DE" or "ML" (picked by hand)
function Loot.Give(drop, name, how, score)
    if not Loot.open then
        KL:Print("Open the loot window to hand out %s.", drop.link)
        return false
    end
    if not name then
        KL:Print("Choose who gets %s first.", drop.link)
        return false
    end
    -- the slot may have moved if something else was looted
    -- (read like Scan does: a hidden link or count must not throw here)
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

-- the decided winner, or the disenchanter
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
                Session.RecordAward(drop.itemID, g.name, g.how, g.score)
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
    -- keep anything already rolled for (or being rolled for) so reopening picks it up
    for _, drop in ipairs(Loot.drops) do
        if drop.status then
            drop.giving = nil
            carried[#carried + 1] = drop
        end
    end
    Loot.drops = {}
    KL:Fire("LOOT_UPDATED")
end)

-- drops waiting for the corpse to be reopened
function Loot.Carried()
    return carried
end

function Loot.ClearCarried()
    wipe(carried)
    KL:Fire("LOOT_UPDATED")
end
