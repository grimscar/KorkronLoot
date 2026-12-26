local _, KL = ...

local UI, Style = KL.UI, KL.Style
local Main = {}
UI.Main = Main

local Session, Group, Rolls, Loot, Rules = KL.Session, KL.Group, KL.Rolls, KL.Loot, KL.Rules

local WIDTH, HEIGHT = 930, 528
local TAB_WIDTH = 74
local TOP = Style.TOP
local frame, shownTab
local tabButtons = {}
local panels = {}

local function S() return KL.DB:Session() end

local roster

local function Roster()
    roster = roster or Group.Members()
    return roster
end

local function ClassOf(name)
    local s = S()
    local m = Group.Find(name, Roster())
    return (m and m.class) or (s and s.classes[name])
end

local function RequestRefresh()
    if frame and frame:IsShown() then
        KL:Throttle("mainRefresh", 0.2, function() Main:Refresh() end)
    end
end

local function Tip(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:AddLine(title)
    if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
end

local reserveList
local RESERVE_LEFT, RESERVE_ROOM = 190, WIDTH - 26 - 190
local reserveColumns, reserveStride = 2, 228

local function ReserveRows()
    local s = S()
    local rows, seen = {}, {}
    if not s then return rows end
    for name, list in pairs(s.reserves) do
        rows[#rows + 1] = { name = name, items = list }
        seen[name] = true
    end
    for _, m in ipairs(Roster()) do
        if not seen[m.name] then rows[#rows + 1] = { name = m.name, items = {}, missing = true } end
    end
    table.sort(rows, function(a, b)
        if (a.missing or false) ~= (b.missing or false) then return not a.missing end
        return a.name < b.name
    end)
    return rows
end

local function ReserveCell(row, i)
    local cell = row.cells[i]
    if cell then return cell end
    cell = UI.ItemCell(row, 22, function(self, button)
        local s = S()
        if button == "RightButton" and Session.IsLootMaster() and self.itemID and s then
            local items = Rules.CopyReserves(s.reserves[row.data.name])
            for j, id in ipairs(items) do
                if id == self.itemID then table.remove(items, j) break end
            end
            Session.SetReserves(row.data.name, items, true)
        elseif Session.IsLootMaster() then
            UI.Picker:Open(row.data.name)
        end
    end)
    row.cells[i] = cell
    return cell
end

local function ExtraMenu(row)
    local s = S()
    local name = row.data.name
    local extra = s.extra[name] or 0
    local options = { { header = name } }
    if extra < Session.MAX_EXTRA then options[#options + 1] = { label = "Give an extra reserve", value = 1 } end
    if extra > 0 then options[#options + 1] = { label = "Take back an extra reserve", value = -1 } end
    UI.ShowMenu(row, options, function(opt) Session.GiveExtra(name, opt.value) end, 180)
end

local function CreateReserveRow(list)
    local row = CreateFrame("Button", nil, list)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.name = UI.Text(row)
    row.name:SetPoint("LEFT", 6, 0)
    row.name:SetWidth(180)
    row.cells = {}
    row:SetScript("OnClick", function(self, button)
        if not Session.IsLootMaster() then return end
        if button == "RightButton" then
            ExtraMenu(self)
        else
            UI.Picker:Open(self.data.name)
        end
    end)
    row:SetScript("OnEnter", function(self)
        if not Session.IsLootMaster() then return end
        Tip(self, self.data.name, "Click to edit this raider's reserves. Right-click a reserve to remove it, or right-click here to give or take back an extra reserve.")
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function UpdateReserveRow(row, data)
    local s = S()
    row.data = data
    local name = KL.ColorName(data.name, ClassOf(data.name))
    if data.missing then name = "|cff808080" .. data.name .. "|r" end
    local extra = s and s.extra[data.name]
    if extra then name = name .. " |cffffd100+" .. extra .. "|r" end
    if KL.IsMe(data.name) then name = name .. " |cff40ff40(you)|r" end
    row.name:SetText(name)
    local limit = Session.Limit(data.name)
    for i = 1, math.max(reserveColumns, #row.cells) do
        local cell = ReserveCell(row, i)
        cell:SetShown(i <= reserveColumns)
        cell:SetPoint("LEFT", row, "LEFT", RESERVE_LEFT + (i - 1) * reserveStride, 0)
        cell:SetWidth(reserveStride - 8)
        local id = data.items[i]
        if id then
            local won = s and s.fulfilled[data.name] and s.fulfilled[data.name][id]
            local twice = Rules.IsSecondCopy(data.items, i) and (" |cffffd100(twice: +" .. (s and s.bonus or 0) .. ")|r")
            cell:SetItem(id, (won and " |cff40ff40(won)|r") or twice or "", Rules.IsOffSpec(data.items, id) and "|cffaaaaaaOS|r ")
        elseif data.missing then
            cell:SetItem(nil, i == 1 and "|cff808080no reserves yet|r" or "")
        else
            cell:SetItem(nil, i <= limit and "|cff808080-|r" or "")
        end
    end
end

local function BuildReserves(panel)
    local hdr = UI.Text(panel, "KorkronLootFontNormalSmall")
    hdr:SetPoint("TOPLEFT", 6, 0)
    hdr:SetText("Raider")
    panel.heads = {}

    reserveList = UI.CreateList(panel, "KorkronLootReserveList", 24, CreateReserveRow, UpdateReserveRow)
    reserveList:SetPoint("TOPLEFT", 0, -16)
    reserveList:SetPoint("BOTTOMRIGHT", 0, 0)

    panel.empty = UI.Text(panel, "KorkronLootFontDisable", true)
    panel.empty:SetPoint("CENTER")
    panel.empty:SetWidth(420)
    panel.empty:SetJustifyH("CENTER")
end

local function ReserveColumns(panel, rows)
    reserveColumns = math.max(1, Session.Limit())
    for _, row in ipairs(rows) do
        reserveColumns = math.max(reserveColumns, Session.Limit(row.name), #row.items)
    end
    reserveStride = math.min(228, math.floor(RESERVE_ROOM / reserveColumns))
    for i = 1, math.max(reserveColumns, #panel.heads) do
        local head = panel.heads[i]
        if not head then
            head = UI.Text(panel, "KorkronLootFontNormalSmall")
            head:SetText("Reserve " .. i)
            panel.heads[i] = head
        end
        head:SetPoint("TOPLEFT", RESERVE_LEFT + (i - 1) * reserveStride, 0)
        head:SetShown(i <= reserveColumns)
    end
end

local function RefreshReserves(panel)
    local noReserves = Session.NoReserves()
    local rows = noReserves and {} or ReserveRows()
    ReserveColumns(panel, rows)
    reserveList:SetItems(rows)
    if not S() then
        panel.empty:SetText(Group.InGroup() and "No soft reserves are running.\nOnce the loot method is Master Looter, the Master Looter starts them with \"Start\"."
            or "Join a party or raid to soft reserve.\nThe group's Master Looter starts the run.")
        panel.empty:Show()
    elseif noReserves then
        panel.empty:SetText(Session.NO_RESERVES)
        panel.empty:Show()
    else
        panel.empty:SetShown(#rows == 0)
        panel.empty:SetText("Nobody has reserved anything yet.")
    end
end

local lootList, rollList
local shownDrop, lastRolling

local function DecisionText(drop)
    local d = drop.decision
    if drop.result then
        local r = drop.result
        if r.how == "DE" then
            local why = drop.green and drop.decision.kind == "DE" and "Green BoP: disenchant" or "No rolls: disenchant"
            local de = r.winner or KL.db.settings.disenchanter
            return "|cffaaaaaa" .. why .. (de and (" (" .. de .. ")") or "") .. "|r"
        end
        local label = drop.green and Rolls.TierName(drop, r.how) or (Loot.HOW_TEXT[r.how] or r.how)
        local who = string.format("|cff40ff40%s|r", r.winner or "?")
        if Session.NoReserves() and not drop.green then who = "Highest: " .. who end
        return string.format("%s  %s%s", who, label, r.score and (" " .. r.score) or "")
    end
    if drop.status == "ROLLING" then
        local cur = Rolls.ForDrop(drop)
        if not cur then return "|cffffd100Rolling...|r" end
        local text = string.format("|cffffd100%sRolling, %ds|r", cur.tag and ("#" .. cur.tag .. " ") or "", Rolls.Remaining(cur))
        local best = Rules.Ranked(cur.roll)[1]
        if best then text = text .. "  " .. best.name .. " " .. Rolls.TierName(drop, best.tier, best.offSpec) .. " " .. Rules.Describe(best) end
        return text
    end
    if d.kind == "SR" then
        local names = {}
        for _, n in ipairs(d.names) do names[#names + 1] = n .. (d.eligible[n] >= 2 and " (x2)" or "") end
        return (d.offSpec and "Reserved for OS: " or "Reserved: ") .. table.concat(names, ", ")
    end
    if drop.green then return "|cff1eff00Green|r |cffaaaaaa(BoE): Need/Greed roll|r" end
    return Session.NoReserves() and "|cffaaaaaaMaster loot: MS > OS roll|r" or "|cffaaaaaaNot reserved: MS > OS roll|r"
end

local function Select(drop)
    shownDrop = drop
    Main:Refresh()
end

local function CreateLootRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.mark = row:CreateTexture(nil, "BORDER")
    row.mark:SetAllPoints()
    local gold = Style.COLOR.gold
    row.mark:SetColorTexture(gold[1], gold[2], gold[3], 0.15)
    row:EnableMouse(true)
    row:SetScript("OnMouseUp", function(self) KL.Safe(Select, self.data) end)
    row.item = UI.ItemCell(row, 24, function() Select(row.data) end)
    row.item:SetPoint("LEFT", 2, 0)
    row.item:SetWidth(230)
    row.info = UI.Text(row)
    row.info:SetPoint("LEFT", 240, 0)
    row.info:SetWidth(220)
    row.action = UI.Button(row, "", 110, function(self)
        local drop = row.data
        shownDrop = drop
        if drop.result then
            Loot.Award(drop)
        elseif drop.status == "ROLLING" then
            Rolls.CloseDrop(drop)
        else
            Rolls.Start(drop)
        end
    end)
    row.action:SetPoint("LEFT", 466, 0)
    row.more = UI.Button(row, "...", 34, function(self)
        local drop = row.data
        local options = {
            { header = "Hand out" },
            { label = "Give to...", value = "GIVE" },
            { label = "Disenchant", value = "DE" },
            { header = "Roll" },
            { label = "Free roll (MS > OS)", value = "FREE" },
        }
        if drop.status == "ROLLING" then
            options[#options + 1] = { label = "Enter a roll...", value = "ENTER" }
            options[#options + 1] = { label = "Add 10 seconds", value = "EXTEND" }
            options[#options + 1] = { label = "Cancel roll", value = "CANCEL" }
        end
        UI.ShowMenu(self, options, function(opt)
            if opt.value == "GIVE" then
                UI.ShowMemberMenu(self, "Give " .. (KL.ItemInfo(drop.itemID) or "item") .. " to", nil, function(name)
                    Loot.Give(drop, name, "ML")
                end)
            elseif opt.value == "DE" then
                Loot.Disenchant(drop)
            elseif opt.value == "FREE" then
                Rolls.StartFree(drop)
            elseif opt.value == "ENTER" then
                UI.ShowMemberMenu(self, "Whose roll?", nil, function(name)
                    KL:After(0, function() StaticPopup_Show("KORKRON_LOOT_ENTER_ROLL", name, nil, { name = name, drop = drop }) end)
                end)
            elseif opt.value == "EXTEND" then
                Rolls.Extend(10, drop)
            elseif opt.value == "CANCEL" then
                Rolls.Cancel(drop)
            end
        end, 150)
    end)
    row.more:SetPoint("LEFT", row.action, "RIGHT", 4, 0)
    return row
end

local function UpdateLootRow(row, drop)
    row.data = drop
    row.mark:SetShown(drop == shownDrop)
    row.item:SetItem(drop.itemID, drop.slot and "" or " |cff808080(corpse closed)|r")
    row.info:SetText(DecisionText(drop))
    local label
    if drop.result then
        label = drop.result.how == "DE" and "Disenchant" or "Give"
    elseif drop.status == "ROLLING" then
        label = "Stop roll"
    elseif drop.decision.kind == "SR" then
        label = "SR roll"
    elseif drop.green then
        label = "Need/Greed"
    else
        label = Session.NoReserves() and "Request rolls" or "Start roll"
    end
    row.action:SetText(label)
    local busy = not drop.green and Rolls.current and Rolls.current.drop ~= drop and not drop.result
    row.action:SetEnabled(not busy)
    local handling = Loot.open and drop.slot ~= nil
    row.more:SetEnabled(handling or drop.status == "ROLLING")
end

local function LootItems()
    local items = {}
    for _, d in ipairs(Loot.drops) do items[#items + 1] = d end
    if not Loot.open then
        for _, d in ipairs(Loot.Carried()) do items[#items + 1] = d end
    end
    return items
end

local function ShownDrop(items)
    local rolling = Rolls.current and Rolls.current.drop
    if rolling and rolling ~= lastRolling then shownDrop = rolling end
    lastRolling = rolling
    for _, d in ipairs(items) do
        if d == shownDrop then return d end
    end
    for _, d in ipairs(items) do
        if d.roll then return d end
    end
end

local function CreateRollRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.name = UI.Text(row)
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(86)
    row.roll = UI.Text(row)
    row.roll:SetPoint("LEFT", 92, 0)
    row.roll:SetWidth(92)
    row.give = UI.Button(row, "Give", 44, function()
        local e = row.data
        Loot.Give(rollList.drop, e.name, e.tier, e.score)
    end)
    row.give:SetPoint("LEFT", 184, 0)
    return row
end

local function UpdateRollRow(row, e)
    row.data = e
    row.name:SetText(KL.ColorName(e.name, ClassOf(e.name)))
    row.roll:SetText(Rolls.TierName(rollList.drop, e.tier, e.offSpec) .. " " .. Rules.Describe(e))
    row.give:SetEnabled(rollList.canGive)
end

local function RefreshRolls(panel, drop, handling)
    rollList.drop = drop
    rollList.canGive = handling and Loot.open and drop ~= nil and drop.slot ~= nil
    local standings = drop and Rules.Standings(drop.roll) or {}
    rollList:SetItems(standings)
    local cur = drop and Rolls.ForDrop(drop)
    if not drop then
        panel.rollHead:SetText("Rolls")
        panel.rollEmpty:SetText("Click an item to see its rolls here.")
    else
        local state = (cur and string.format(" |cffffd100(%ds)|r", Rolls.Remaining(cur)))
            or (drop.roll and drop.roll.only and " |cffaaaaaa(tie-break)|r") or ""
        panel.rollHead:SetText("Rolls on " .. drop.link .. state)
        panel.rollEmpty:SetText(cur and "Waiting for rolls..." or "No rolls on this item yet.")
    end
    panel.rollEmpty:SetShown(#standings == 0)
end

local function BuildLoot(panel)
    lootList = UI.CreateList(panel, "KorkronLootDropList", 28, CreateLootRow, UpdateLootRow)
    lootList:SetPoint("TOPLEFT", 0, 0)
    lootList:SetPoint("BOTTOMRIGHT", 0, 32)

    panel.rollPane = CreateFrame("Frame", nil, panel)
    panel.rollPane:SetPoint("TOPLEFT", lootList, "TOPRIGHT", 4, 0)
    panel.rollPane:SetPoint("BOTTOMRIGHT", 0, 32)
    panel.rollHead = UI.Text(panel.rollPane, "KorkronLootFontNormalSmall", true)
    panel.rollHead:SetPoint("TOPLEFT", 4, 0)
    panel.rollHead:SetPoint("RIGHT", -4, 0)
    panel.rollHead:SetHeight(28)
    panel.rollHead:SetJustifyV("TOP")
    rollList = UI.CreateList(panel.rollPane, "KorkronLootRollList", 24, CreateRollRow, UpdateRollRow)
    rollList:SetPoint("TOPLEFT", 0, -32)
    rollList:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.rollEmpty = UI.Text(panel.rollPane, "KorkronLootFontDisableSmall", true)
    panel.rollEmpty:SetPoint("TOPLEFT", 4, -40)
    panel.rollEmpty:SetPoint("RIGHT", -4, 0)

    panel.deLabel = UI.Text(panel, "KorkronLootFontNormalSmall")
    panel.deLabel:SetPoint("BOTTOMLEFT", 4, 6)
    panel.deLabel:SetText("Disenchanter:")
    panel.de = UI.Button(panel, "", 160, function(self)
        UI.ShowMemberMenu(self, "Disenchanter", KL.db.settings.disenchanter, function(name)
            KL.db.settings.disenchanter = name
            Main:Refresh()
        end)
    end, "Items nobody rolls on go to this player.")
    panel.de:SetPoint("LEFT", panel.deLabel, "RIGHT", 6, 0)

    panel.rollAll = UI.Button(panel, "Roll all", 100, function()
        Rolls.StartAll(LootItems())
    end, "Roll for every item on this corpse that isn't decided yet, one after another. Greens get a short Need/Greed roll and are handed out automatically.")
    panel.rollAll:SetPoint("BOTTOMRIGHT", -4, 2)

    panel.warn = UI.Text(panel, "KorkronLootFontHighlightSmall", true)
    panel.warn:SetPoint("BOTTOMLEFT", panel.de, "BOTTOMRIGHT", 12, 4)
    panel.warn:SetPoint("RIGHT", panel.rollAll, "LEFT", -110, 0)
    panel.fixThreshold = UI.Button(panel, "Fix threshold", 104, function()
        Group.SetLootThreshold((Loot.WantedThreshold()))
        KL:After(1, function() Main:Refresh() end)
    end, "Sets the game's loot threshold to match \"Greens below that\" in Settings: Uncommon when Kor'kron Loot rolls greens, otherwise the soft reserve quality, so the game handles everything below it. Needs the group leader.")
    panel.fixThreshold:SetPoint("RIGHT", panel.rollAll, "LEFT", -4, 0)

    panel.empty = UI.Text(panel, "KorkronLootFontDisable", true)
    panel.empty:SetPoint("CENTER", 0, 30)
    panel.empty:SetWidth(460)
    panel.empty:SetJustifyH("CENTER")
end

local function RefreshLoot(panel)
    local items = LootItems()
    local handling = Group.IsMasterLooting() and (Group.IAmMasterLooter(Roster()) or Session.IsLootMaster())
    local drop = ShownDrop(items)
    shownDrop = drop
    lootList:SetPoint("BOTTOMRIGHT", #items > 0 and -256 or 0, 32)
    lootList:SetItems(items)
    panel.rollPane:SetShown(#items > 0)
    if #items > 0 then RefreshRolls(panel, drop, handling) end
    panel.de:SetText(KL.db.settings.disenchanter or "|cff808080choose...|r")
    panel.rollAll:SetShown(handling and #items > 0)
    local threshold = Group.LootThreshold()
    local want, wantName = Loot.WantedThreshold()
    local blocked = handling and threshold and threshold ~= want
    panel.warn:SetShown(blocked and true or false)
    panel.fixThreshold:SetShown((blocked and Group.IAmLeader()) and true or false)
    if blocked then panel.warn:SetText("|cffff6060Loot threshold should be " .. wantName .. ".|r") end
    local greens = KL.db.settings.greens == "ROLL" and "greens get Need/Greed (BoE) or go to the disenchanter (BoP)"
        or "the game handles greens itself"
    if Rolls.Queued() > 0 then panel.rollAll:SetText("Rolling (" .. Rolls.Queued() .. " left)") else panel.rollAll:SetText("Roll all") end

    if #items > 0 then
        panel.empty:Hide()
    else
        if not Group.IsMasterLooting() then
            panel.empty:SetText("Master loot is off. Set the loot method to Master Looter to hand out drops here.")
        elseif not Group.IAmMasterLooter(Roster()) then
            local s, ml = S(), Group.MasterLooter(Roster())
            if s and ml and not KL.SameName(s.ml, ml) then
                panel.empty:SetText("Only the master looter hands out loot. Their rolls don't pop up for you while " .. s.ml .. " runs soft reserves.")
            else
                panel.empty:SetText("Only the master looter hands out loot. Rolls pop up for you, and winners are posted in group chat.")
            end
        elseif Session.NoReserves() then
            panel.empty:SetText("Open a corpse to see its loot here.\nClick Request rolls next to an item, then Give it to a player from its rolls; " .. greens .. ".")
        else
            panel.empty:SetText("Open a corpse to see its loot here.\nBlue and better use soft reserve rules; " .. greens .. ".")
        end
        panel.empty:Show()
    end
end

local historyList

local function CreateHistoryRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.when = UI.Text(row)
    row.when:SetPoint("LEFT", 6, 0)
    row.when:SetWidth(60)
    row.item = UI.ItemCell(row, 22)
    row.item:SetPoint("LEFT", 70, 0)
    row.item:SetWidth(260)
    row.winner = UI.Text(row)
    row.winner:SetPoint("LEFT", 340, 0)
    row.winner:SetWidth(170)
    row.how = UI.Text(row)
    row.how:SetPoint("LEFT", 516, 0)
    row.how:SetWidth(140)
    return row
end

local function UpdateHistoryRow(row, a)
    row.when:SetText(date("%H:%M", a.time or 0))
    row.item:SetItem(a.itemID)
    row.winner:SetText(a.winner and KL.ColorName(a.winner, ClassOf(a.winner)) or "|cff808080-|r")
    row.how:SetText((Loot.HOW_TEXT[a.how] or a.how or "") .. (a.score and (" (" .. a.score .. ")") or ""))
end

local function BuildHistory(panel)
    panel.caption = UI.Text(panel, "KorkronLootFontNormalSmall")
    panel.caption:SetPoint("TOPLEFT", 6, 0)
    historyList = UI.CreateList(panel, "KorkronLootHistoryList", 24, CreateHistoryRow, UpdateHistoryRow)
    historyList:SetPoint("TOPLEFT", 0, -16)
    historyList:SetPoint("BOTTOMRIGHT", 0, 0)
end

local function RefreshHistory(panel)
    local s = S() or KL.db.history[1]
    local items = {}
    if s then
        for i = #s.awards, 1, -1 do items[#items + 1] = s.awards[i] end
        panel.caption:SetText(string.format("%s%s, %s - %d items handed out", S() and "This run" or "Last run",
            s.zone and (" (" .. s.zone .. ")") or "", date("%b %d", s.started or 0), #s.awards))
    else
        panel.caption:SetText("No runs yet.")
    end
    historyList:SetItems(items)
end

local RARITY = { [2] = "|cff1eff00Uncommon|r", [3] = "|cff0070ddRare|r", [4] = "|cffa335eeEpic|r", [5] = "|cffff8000Legendary|r" }

local function Cycle(values, current)
    for i, v in ipairs(values) do
        if v == current then return values[i % #values + 1] end
    end
    return values[1]
end

local function BuildSettings(panel)
    panel.checks, panel.choices, panel.numbers = {}, {}, {}
    local LEFT, RIGHT = 10, 440
    local yLeft, yRight = -4, -4

    local function Header(x, y, text)
        local fs = UI.Text(panel, "KorkronLootFontNormal")
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetText(text)
    end

    local function Choice(label, render, onClick, tip)
        local text = UI.Text(panel, "KorkronLootFontHighlight")
        text:SetPoint("TOPLEFT", LEFT, yLeft - 4)
        text:SetText(label)
        local btn = UI.Button(panel, "", 180, function() onClick() Main:Refresh() end, tip)
        btn:SetPoint("TOPLEFT", LEFT + 190, yLeft)
        btn.render = render
        table.insert(panel.choices, btn)
        yLeft = yLeft - 30
    end

    local function Number(label, key, min, max, step, unit, tip)
        local text = UI.Text(panel, "KorkronLootFontHighlight")
        text:SetPoint("TOPLEFT", LEFT, yLeft - 4)
        text:SetText(label)
        local function Set(value)
            value = tonumber(value)
            if value then KL.db.settings[key] = math.max(min, math.min(max, math.floor(value))) end
            Main:Refresh()
        end
        local minus = UI.Button(panel, "-", 24, function() Set(KL.db.settings[key] - step) end)
        minus:SetPoint("TOPLEFT", LEFT + 190, yLeft)
        local box = UI.EditBox(panel, 40)
        box:SetPoint("LEFT", minus, "RIGHT", 4, 0)
        box:SetNumeric(true)
        box:SetMaxLetters(3)
        box:SetJustifyH("CENTER")
        box:SetScript("OnEnterPressed", function(self) Set(self:GetText()) self:ClearFocus() end)
        box:SetScript("OnEditFocusLost", function(self) Set(self:GetText()) end)
        box:SetScript("OnEnter", function(self) Tip(self, label, tip) end)
        box:SetScript("OnLeave", function() GameTooltip:Hide() end)
        local plus = UI.Button(panel, "+", 24, function() Set(KL.db.settings[key] + step) end)
        plus:SetPoint("LEFT", box, "RIGHT", 4, 0)
        local suffix = UI.Text(panel, "KorkronLootFontHighlightSmall")
        suffix:SetPoint("LEFT", plus, "RIGHT", 6, 0)
        suffix:SetText(unit)
        box.key = key
        table.insert(panel.numbers, box)
        yLeft = yLeft - 30
    end

    local function Check(label, key, tip, after)
        local cb = UI.CheckButton(panel)
        cb:SetPoint("TOPLEFT", RIGHT, yRight)
        cb.label = UI.Text(cb, "KorkronLootFontHighlight")
        cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
        cb.label:SetText(label)
        cb:SetScript("OnClick", function(self)
            KL.db.settings[key] = self:GetChecked() and true or false
            if after then after() end
        end)
        cb:SetScript("OnEnter", function(self) Tip(self, label, tip) end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cb.key = key
        table.insert(panel.checks, cb)
        yRight = yRight - 28
    end

    Header(LEFT, yLeft, "Loot rules")
    yLeft = yLeft - 22
    Choice("Soft reserves", function()
        return KL.db.settings.softReserves and string.format("On: %d per raider", KL.db.settings.maxReserves) or "Off: master loot"
    end, function()
        KL.db.settings.softReserves = not KL.db.settings.softReserves
    end, "Off: Start opens a run without reserves. You click Request rolls next to each item and Give it to the player you pick from its rolls. Attendance and Guild Loot work the same. Applies to runs started after the change.")
    Number("Reserves per raider", "maxReserves", 1, 5, 1, "from the next Start",
        "How many soft reserves everyone gets. During a run you can still give someone up to 2 extra: right-click them on the Reserves tab.")
    Choice("Soft reserve rules for", function() return (RARITY[KL.db.settings.threshold] or "?") .. " and up" end, function()
        KL.db.settings.threshold = Cycle({ 2, 3, 4 }, KL.db.settings.threshold)
    end, "Items of this quality and up use soft reserves and Main Spec/Off Spec rolls.")
    Choice("Greens below that", function()
        return KL.db.settings.greens == "ROLL" and "BoE roll, BoP disenchant" or "Leave to the game"
    end, function()
        KL.db.settings.greens = KL.db.settings.greens == "ROLL" and "GAME" or "ROLL"
    end, "Leave to the game: the game's loot threshold goes to the soft reserve quality, so the game handles greens and only better items come to you. BoE roll, BoP disenchant: the threshold goes to Uncommon, BoE greens get a Need/Greed roll and bind-on-pickup greens go to the disenchanter. Start sets the threshold when you lead.")
    Number("Double reserve bonus", "doubleBonus", 0, 50, 5, "added to the roll",
        "Added to a soft reserve roll when someone reserved that item twice. Applies to runs started after the change.")

    yLeft = yLeft - 8
    Header(LEFT, yLeft, "Roll timers")
    yLeft = yLeft - 22
    Number("Soft reserve / MS-OS rolls", "rollTime", 5, 300, 5, "seconds",
        "How long a roll on a blue or better item stays open. These run one at a time. Changes apply to the next roll.")
    Number("Need/Greed rolls on greens", "greenRollTime", 5, 600, 15, "seconds",
        "How long a green's Need/Greed roll stays open. Greens roll side by side, so they can run while the raid keeps killing. Changes apply to the next roll.")

    Header(RIGHT, yRight, "Options")
    yRight = yRight - 24
    Check("Start Need/Greed on greens when a corpse opens", "autoGreenRolls", "No click needed: open the corpse, close it, and the greens roll while you keep going.")
    Check("Hand out greens automatically", "autoGiveGreens", "Greens go to their winner, or to the disenchanter, as soon as that's decided and the corpse is open. Reopen corpses later to hand out what finished rolling.")
    Check("Post rolls and winners in party/raid chat", "announce", "Turn off to keep announcements in your own chat window. That also stops the whisper to people who join without the addon.")
    Check("Start rolls with a raid warning", "raidWarning", "Raids only; needs raid leader or assistant. Parties use party chat.")
    Check("Show soft reserves on item tooltips", "tooltips")
    Check("Share the loot ledger with the guild", "shareLedger", "Swap loot history with guildmates so everyone has every run, even ones they missed.")
    Check("Share my consumables with the guild", "shareConsumables",
        "Guildmates running Kor'kron Loot see the consumables, ammo and class reagents in your bags, and in your bank as of your last visit, on their Consumables tab, with your talent spec for the raid check. Turn off to stop, and guildmates forget yours.",
        function() KL.Consumables.SetSharing(KL.db.settings.shareConsumables) end)
    Check("Hide the minimap button", "minimapHidden", nil, function()
        KL.db.settings.minimap.hide = KL.db.settings.minimapHidden
        UI.MinimapButton:Update()
    end)

    local y = math.min(yLeft, yRight) - 14
    Header(LEFT, y, "Item search")
    y = y - 20
    panel.itemsText = UI.Text(panel, "KorkronLootFontHighlightSmall", true)
    panel.itemsText:SetPoint("TOPLEFT", LEFT, y)
    panel.itemsText:SetWidth(420)
    panel.itemsButton = UI.Button(panel, "", 150, function()
        if KL.Items.Scanning() then KL.Items.StopIndex() else KL.Items.BuildIndex() end
    end, "Looks up every classic item once so the reserve picker can search by name. Takes a few minutes; you can keep playing.")
    panel.itemsButton:SetPoint("TOPLEFT", RIGHT, y + 4)
end

local function RefreshSettings(panel)
    KL.db.settings.minimapHidden = KL.db.settings.minimap.hide
    for _, cb in ipairs(panel.checks) do cb:SetChecked(KL.db.settings[cb.key] and true or false) end
    for _, btn in ipairs(panel.choices) do btn:SetText(btn.render()) end
    for _, box in ipairs(panel.numbers) do
        if not box:HasFocus() then box:SetText(tostring(KL.db.settings[box.key])) end
    end
    local count = KL.Items.Count()
    if KL.Items.Scanning() then
        panel.itemsText:SetText(string.format("Building... %d%% (%d items so far)", KL.Items.Progress() * 100, count))
        panel.itemsButton:SetText("Stop")
    else
        panel.itemsText:SetText(string.format("%d items known%s.", count,
            KL.db.items.scanned and "" or " - items are added as you see them; build the full list to search everything"))
        panel.itemsButton:SetText(KL.db.items.scanned and "Rebuild item search" or "Build item search")
    end
end

local GUILD_VIEWS = { { label = "Items", value = "items", width = 60 }, { label = "Rolls", value = "rolls", width = 60 } }
local guildState = { view = "items", rarity = nil, selected = nil, query = "", mains = false }
local playerList, entryList

local function OfRarity(entries)
    if not guildState.rarity then return entries, 0 end
    local list, loading, asked = {}, 0, {}
    for _, e in ipairs(entries) do
        local _, _, rarity = KL.ItemInfo(e.itemID)
        if rarity == guildState.rarity then
            list[#list + 1] = e
        elseif not rarity and not asked[e.itemID] then
            asked[e.itemID] = true
            loading = loading + 1
            KL.PrimeItem(e.itemID)
        end
    end
    return list, loading
end

local function ShowRarityMenu(anchor)
    local options = { { label = "All rarities", selected = not guildState.rarity } }
    for rarity = 5, 2, -1 do
        options[#options + 1] = { label = RARITY[rarity], value = rarity, selected = rarity == guildState.rarity }
    end
    UI.ShowMenu(anchor, options, function(opt)
        guildState.rarity = opt.value
        Main:Refresh()
    end)
end

local function HowLabel(how)
    return Loot.HOW_TEXT[how] or how or ""
end

local function MatchesQuery(e, names)
    local q = guildState.query
    if q == "" then return true end
    if string.find(string.lower(e.winner or ""), q, 1, true) then return true end
    local id = e.itemID
    if not id then return false end
    local name = names[id]
    if name == nil then
        name = KL.ItemInfo(id) or KL.db.items.names[id]
        name = name and string.lower(name) or false
        names[id] = name
    end
    return name ~= false and string.find(name, q, 1, true) ~= nil
end

local function CreatePlayerRow(list)
    local row = CreateFrame("Button", nil, list)
    row.name = UI.Text(row)
    row.name:SetPoint("LEFT", 6, 0)
    row.name:SetWidth(150)
    row.count = UI.Text(row)
    row.count:SetPoint("RIGHT", -6, 0)
    row.count:SetJustifyH("RIGHT")
    row.hl = row:CreateTexture(nil, "HIGHLIGHT")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.08)
    row:SetScript("OnClick", function(self)
        guildState.selected = (not self.data.everyone) and self.data.name or nil
        Main:Refresh()
    end)
    row:SetScript("OnEnter", function(self)
        local d = self.data
        if d.everyone then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(d.name)
        GameTooltip:AddLine(string.format("%d items: %d soft reserve, %d main spec, %d off spec", d.total, d.SR, d.MS, d.OS), 1, 1, 1)
        if d.DE > 0 then GameTooltip:AddLine(d.DE .. " items disenchanted for the group", 0.7, 0.7, 0.7) end
        GameTooltip:AddLine("Last item: " .. date("%b %d, %Y", d.last), 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function UpdatePlayerRow(row, d)
    row.data = d
    local selected = (d.everyone and not guildState.selected) or guildState.selected == d.name
    local name = d.everyone and "|cffffd100Everyone|r" or (d.name .. (KL.IsMe(d.name) and " |cff40ff40(you)|r" or ""))
    row.name:SetText(selected and ("|cffffffff> |r" .. name) or name)
    row.count:SetText(d.total .. (d.total == 1 and " item" or " items"))
end

local function CreateEntryRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.when = UI.Text(row)
    row.when:SetPoint("LEFT", 4, 0)
    row.when:SetWidth(52)
    row.item = UI.ItemCell(row, 22)
    row.item:SetPoint("LEFT", 58, 0)
    row.item:SetWidth(200)
    row.winner = UI.Text(row)
    row.winner:SetPoint("LEFT", 262, 0)
    row.winner:SetWidth(120)
    row.how = UI.Text(row)
    row.how:SetPoint("LEFT", 386, 0)
    row.how:SetWidth(76)
    row.zone = UI.Text(row)
    row.zone:SetPoint("LEFT", 464, 0)
    row.zone:SetPoint("RIGHT", -4, 0)
    return row
end

local function UpdateEntryRow(row, e)
    row.when:SetText(date("%b %d", e.time or 0))
    row.item:SetItem(e.itemID)
    row.winner:SetText(e.winner)
    row.how:SetText(HowLabel(e.how))
    row.zone:SetText("|cff9d9d9d" .. (e.zone or "") .. "|r")
end

local function BuildGuild(panel)
    panel.views = UI.CreateSwitch(panel, GUILD_VIEWS, guildState, "view")
    panel.views:SetPoint("TOPLEFT")
    UI.RollStats.Build(panel)
    panel.period = UI.PeriodButton(panel, 1)
    panel.period:SetPoint("LEFT", panel.views, "RIGHT", 12, 0)
    panel.rarity = UI.Button(panel, "", 100, ShowRarityMenu)
    panel.rarity:SetPoint("LEFT", panel.period, "RIGHT", 4, 0)

    local search = UI.EditBox(panel, 170, "KorkronLootLedgerSearch")
    search:SetPoint("LEFT", panel.rarity, "RIGHT", 10, 0)
    search.placeholder = UI.Text(search, "KorkronLootFontDisableSmall")
    search.placeholder:SetPoint("LEFT", 6, 0)
    search.placeholder:SetText("Find a player or item")
    search:SetScript("OnTextChanged", function(self)
        guildState.query = string.lower(strtrim(self:GetText() or ""))
        self.placeholder:SetShown(self:GetText() == "" and not self:HasFocus())
        RequestRefresh()
    end)
    search:SetScript("OnEditFocusGained", function(self) self.placeholder:Hide() end)
    search:SetScript("OnEditFocusLost", function(self) self.placeholder:SetShown(self:GetText() == "") end)
    search:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    local mains = UI.CheckButton(panel)
    mains:SetPoint("LEFT", search, "RIGHT", 12, 0)
    mains.label = UI.Text(mains, "KorkronLootFontNormalSmall")
    mains.label:SetPoint("LEFT", mains, "RIGHT", 2, 0)
    mains.label:SetText("Count alts as their main")
    mains:SetScript("OnClick", function(self)
        guildState.mains = self:GetChecked() and true or false
        guildState.selected = nil
        Main:Refresh()
    end)
    mains:SetScript("OnEnter", function(self) Tip(self, "Count alts as their main", "Uses the mains set in Kor'kron Roster.") end)
    mains:SetScript("OnLeave", function() GameTooltip:Hide() end)
    panel.mains = mains

    panel.sync = UI.Button(panel, "Sync", 70, function()
        KL.Ledger.SendManifest()
        KL:Print("Comparing the loot ledger with online guildmates.")
    end, "Compare your loot ledger with guildmates who are online and swap anything missing. Also happens at login.")
    panel.sync:SetPoint("TOPRIGHT", 0, 0)

    playerList = UI.CreateList(panel, "KorkronLootLedgerPlayers", 22, CreatePlayerRow, UpdatePlayerRow)
    playerList:SetPoint("TOPLEFT", 0, -30)
    playerList:SetPoint("BOTTOMLEFT", 0, 18)
    playerList:SetWidth(232)

    entryList = UI.CreateList(panel, "KorkronLootLedgerEntries", 24, CreateEntryRow, UpdateEntryRow)
    entryList:SetPoint("TOPLEFT", 244, -30)
    entryList:SetPoint("BOTTOMRIGHT", 0, 18)

    panel.caption = UI.Text(panel, "KorkronLootFontDisableSmall")
    panel.caption:SetPoint("BOTTOMLEFT", 4, 2)
end

local function RefreshGuildItems(entries, byMain)
    local mains = byMain and {} or nil
    local filtered, names = {}, {}
    for _, e in ipairs(entries) do
        if MatchesQuery(e, names) then filtered[#filtered + 1] = e end
    end

    local rows = { { everyone = true, total = 0 } }
    for _, p in ipairs(KL.Ledger.Players(filtered, byMain, mains)) do
        rows[1].total = rows[1].total + p.total
        rows[#rows + 1] = p
    end
    playerList:SetItems(rows)

    local shown = filtered
    if guildState.selected then
        shown = {}
        for _, e in ipairs(filtered) do
            local who = byMain and KL.Ledger.MainOf(e.winner, mains) or e.winner
            if who == guildState.selected then shown[#shown + 1] = e end
        end
    end
    entryList:SetItems(shown)
    return string.format("%d items in the ledger from %d runs%s", KL.Ledger.Count(), KL.Ledger.RunCount(),
        KL.db.settings.shareLedger and ", shared with the guild" or " (sharing is off in Settings)")
end

local function RefreshGuild(panel)
    local hasRoster = _G.KorkronRoster ~= nil
    panel.mains:SetShown(hasRoster)
    panel.mains.label:SetShown(hasRoster)
    panel.mains:SetChecked(guildState.mains)
    panel.rarity:SetText(RARITY[guildState.rarity] or "All rarities")

    local byMain, rolls = hasRoster and guildState.mains, guildState.view == "rolls"
    panel.views:Refresh()
    playerList:SetShown(not rolls)
    entryList:SetShown(not rolls)
    UI.RollStats.SetShown(rolls)
    local entries, loading, caption
    if rolls then
        entries, loading = OfRarity(KL.RollLog.Items(panel.period:Since()))
        caption = UI.RollStats.Refresh(entries, guildState.query, byMain)
    else
        entries, loading = OfRarity(KL.Ledger.Entries(panel.period:Since()))
        caption = RefreshGuildItems(entries, byMain)
    end
    panel.caption:SetText(loading > 0 and string.format("%s (%s still loading)", caption, KL.Rules.ItemCount(loading)) or caption)
end

local tradeList

local function CreateTradeRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.left = UI.Text(row)
    row.left:SetPoint("LEFT", 6, 0)
    row.left:SetWidth(90)
    row.item = UI.ItemCell(row, 22)
    row.item:SetPoint("LEFT", 100, 0)
    row.item:SetWidth(280)
    row.holder = UI.Text(row)
    row.holder:SetPoint("LEFT", 390, 0)
    row.holder:SetWidth(170)
    row.note = UI.Text(row)
    row.note:SetPoint("LEFT", 566, 0)
    row.note:SetPoint("RIGHT", -4, 0)
    return row
end

local function UpdateTradeRow(row, r)
    if r.expires then
        local left = r.expires - time()
        local color = left < 600 and "ff6060" or (left < 1800 and "ffd100" or "40ff40")
        row.left:SetText("|cff" .. color .. KL.Trades.FormatLeft(r.expires) .. "|r")
        row.note:SetText("|cff9d9d9dtrade window|r")
    else
        row.left:SetText("|cff9d9d9dBoE|r")
        row.note:SetText("|cff9d9d9duntil equipped|r")
    end
    row.item:SetItem(r.itemID)
    local holder = KL.ColorName(r.holder, ClassOf(r.holder))
    if KL.IsMe(r.holder) then holder = holder .. " |cff40ff40(you)|r" end
    row.holder:SetText(holder)
end

local function BuildTrades(panel)
    panel.caption = UI.Text(panel, "KorkronLootFontHighlightSmall", true)
    panel.caption:SetPoint("TOPLEFT", 6, 0)
    panel.caption:SetPoint("RIGHT", -6, 0)
    panel.caption:SetText("Items that can still change hands. Trade timers come from each raider's own addon, so raiders without Kor'kron Loot aren't listed. "
        .. "A looted item with a trade window can only go to someone who was there when it dropped.")
    tradeList = UI.CreateList(panel, "KorkronLootTradeList", 24, CreateTradeRow, UpdateTradeRow)
    tradeList:SetPoint("TOPLEFT", 0, -34)
    tradeList:SetPoint("BOTTOMRIGHT", 0, 18)
    panel.empty = UI.Text(panel, "KorkronLootFontDisable", true)
    panel.empty:SetPoint("CENTER")
    panel.empty:SetWidth(460)
    panel.empty:SetJustifyH("CENTER")
    panel.empty:SetText("Nothing tradeable right now.\nItems with a trade timer, and BoE items handed out this run, show up here.")
    panel.status = UI.Text(panel, "KorkronLootFontDisableSmall")
    panel.status:SetPoint("BOTTOMLEFT", 4, 2)
end

local function RefreshTrades(panel)
    local rows = KL.Trades.Rows()
    tradeList:SetItems(rows)
    panel.empty:SetShown(#rows == 0)
    panel.status:SetText(string.format("You have %d item(s) with a trade timer.", #KL.Trades.mine))
end

function Main:ShowLootTableMenu(anchor)
    KL.LootTables.Load(function(hasAtlas)
        local options = { { header = "Loot table for this run" } }
        local here = hasAtlas and KL.LootTables.Detect()
        if here then options[#options + 1] = { label = "Here: " .. here.name, value = { key = here.key } } end
        local zone = GetRealZoneText and GetRealZoneText()
        if KL.LootTables.Seen(zone) then options[#options + 1] = { label = "Drops seen in " .. zone, value = { seen = zone } } end
        local groups, order = {}, {}
        for _, entry in ipairs(KL.LootTables.List()) do
            if not groups[entry.group] then
                groups[entry.group] = {}
                order[#order + 1] = entry.group
            end
            table.insert(groups[entry.group], entry)
        end
        table.sort(order)
        for _, g in ipairs(order) do options[#options + 1] = { label = g .. "  >", value = { group = g } } end
        options[#options + 1] = { label = "None (search only)", value = { none = true } }
        if not hasAtlas then
            options[#options + 1] = { header = "|cff808080Install AtlasLoot for every instance's loot|r" }
        end
        UI.ShowMenu(anchor, options, function(opt)
            local v = opt.value
            if v.group then
                local sub = { { header = v.group } }
                for _, entry in ipairs(groups[v.group]) do sub[#sub + 1] = { label = entry.name, value = entry.key } end
                KL:After(0, function()
                    UI.ShowMenu(anchor, sub, function(o) Session.SetLootTable(KL.LootTables.Get(o.value)) end, 220)
                end)
            elseif v.key then
                Session.SetLootTable(KL.LootTables.Get(v.key))
            elseif v.seen then
                Session.SetLootTable(KL.LootTables.Seen(v.seen))
            elseif v.none then
                Session.SetLootTable(nil)
            end
        end, 220)
    end)
end

local TABS = {
    { id = "RESERVES", label = "Reserves", build = BuildReserves, refresh = RefreshReserves },
    { id = "LOOT", label = "Loot", build = BuildLoot, refresh = RefreshLoot },
    { id = "HISTORY", label = "This Run", build = BuildHistory, refresh = RefreshHistory },
    { id = "TRADES", label = "Trades", build = BuildTrades, refresh = RefreshTrades },
    { id = "CONSUMABLES", label = "Consumables", width = 84, build = UI.Consumables.Build, refresh = UI.Consumables.Refresh, open = UI.Consumables.Open },
    { id = "GUILD", label = "Guild Loot", build = BuildGuild, refresh = RefreshGuild },
    { id = "ATTENDANCE", label = "Attendance", width = 84, build = UI.Attendance.Build, refresh = UI.Attendance.Refresh },
    { id = "SETTINGS", label = "Settings", build = BuildSettings, refresh = RefreshSettings },
}

local function CurrentTab()
    for _, t in ipairs(TABS) do
        if t.id == KL.db.settings.tab then return t end
    end
    return TABS[1]
end

local function StatusText()
    local s = S()
    if not s then
        return Group.InGroup() and "|cff808080No soft reserves running.|r" or "|cff808080Not in a group.|r"
    end
    local count = 0
    for _ in pairs(s.reserves) do count = count + 1 end
    local attendance = (s.counts == true and "  |  |cff40ff40Counts for attendance|r")
        or (s.counts == false and "  |  |cff9d9d9dDoesn't count for attendance|r") or ""
    local reserves = s.max == 0 and "|cffffd100Master loot, no reserves|r"
        or string.format("%d raiders reserved  |  %s", count, s.locked and "|cffff6060Reserves locked|r" or "|cff40ff40Reserves open|r")
    return string.format("%s  |  Loot master: %s  |  %s%s",
        s.instance or s.zone or "Group", KL.ColorName(s.ml, ClassOf(s.ml)), reserves, attendance)
end

function Main:Refresh()
    if not frame or not frame:IsShown() then return end
    roster = nil
    local tab = CurrentTab()
    for _, btn in ipairs(tabButtons) do
        Style.SetButtonKind(btn, btn.tabId == tab.id)
    end
    for id, panel in pairs(panels) do panel:SetShown(id == tab.id) end
    frame.status:SetText(StatusText())

    local s = S()
    local ml = Session.IsLootMaster()
    local reserving = s ~= nil and s.max > 0
    local canStart = Group.IAmMasterLooter(Roster()) or not s and Group.IsManager(KL.PlayerName(), Roster())
    frame.start:SetShown(canStart and not ml)
    frame.lock:SetShown(ml and reserving)
    frame.lootTable:SetShown(ml and reserving)
    frame.lock:SetText(s and s.locked and "Unlock" or "Lock")
    frame.finish:SetShown(ml)
    frame.mine:SetShown(reserving)
    frame.post:SetShown(ml and reserving and tab.id == "RESERVES")
    frame.missing:SetShown(ml and reserving and tab.id == "RESERVES")

    if tab.open and shownTab ~= tab.id then tab.open(panels[tab.id]) end
    shownTab = tab.id
    tab.refresh(panels[tab.id])
end

function Main:SelectTab(id)
    KL.db.settings.tab = id
    self:Refresh()
end

local function Build()
    frame = UI.CreateWindow("KorkronLootMainFrame", WIDTH, HEIGHT, KL.TITLE)

    local prev
    for _, tab in ipairs(TABS) do
        local btn = UI.Button(frame, tab.label, tab.width or TAB_WIDTH, function() Main:SelectTab(tab.id) end)
        if prev then
            btn:SetPoint("LEFT", prev, "RIGHT", 4, 0)
        else
            btn:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, TOP)
        end
        btn.tabId = tab.id
        tabButtons[#tabButtons + 1] = btn
        prev = btn
    end

    frame.start = UI.Button(frame, "Start", 100, function() Session.Start() end,
        "Start the run for this dungeon or raid. Only the group's Master Looter can: set the loot method first. With soft reserves on, everyone in your group with Kor'kron Loot gets the reserve picker and the rest are told to whisper you !sr [item]. With them off (Settings), it's a master loot run: you ask for rolls on each item.")
    frame.start:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, TOP)
    Style.SetButtonKind(frame.start, true)
    frame.finish = UI.Button(frame, "End", 80, function() StaticPopup_Show("KORKRON_LOOT_END") end,
        "Close soft reserves. The awards stay in History.")
    frame.finish:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, TOP)
    frame.lock = UI.Button(frame, "Lock", 80, function() Session.SetLocked(not Session.Locked()) end,
        "Locked reserves can't be changed by raiders. You can still edit them.")
    frame.lock:SetPoint("RIGHT", frame.finish, "LEFT", -4, 0)
    frame.lootTable = UI.Button(frame, "Loot table", 90, function(self) Main:ShowLootTableMenu(self) end,
        "Choose which dungeon or raid's loot raiders browse in their reserve picker. Picked automatically at Start when you're inside an instance.")
    frame.lootTable:SetPoint("RIGHT", frame.lock, "LEFT", -4, 0)

    frame.status = UI.Text(frame, "KorkronLootFontHighlightSmall")
    frame.status:SetPoint("TOPLEFT", 16, TOP - 30)
    frame.status:SetPoint("RIGHT", -16, 0)

    for _, tab in ipairs(TABS) do
        local panel = CreateFrame("Frame", nil, frame)
        panel:SetPoint("TOPLEFT", 14, TOP - 50)
        panel:SetPoint("BOTTOMRIGHT", -12, 36)
        tab.build(panel)
        panel:Hide()
        panels[tab.id] = panel
    end

    frame.mine = UI.Button(frame, "My reserves", 110, function() UI.Picker:Open() end, "Pick your soft reserves for this run.")
    frame.mine:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 8)
    frame.post = UI.Button(frame, "Post list", 90, function() Session.PostList() end, "Post every soft reserve to party/raid chat.")
    frame.post:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 8)
    frame.missing = UI.Button(frame, "Who's missing", 110, function() Session.PostMissing() end, "Post who hasn't reserved yet to party/raid chat.")
    frame.missing:SetPoint("LEFT", frame.post, "RIGHT", 4, 0)

    local version = UI.Text(frame, "KorkronLootFontDisableSmall")
    version:SetPoint("RIGHT", frame, "TOPRIGHT", -34, -Style.BAND / 2)
    version:SetText("v" .. KL.version)

    frame:SetScript("OnShow", function() Main:Refresh() end)
    frame:SetScript("OnHide", function() shownTab = nil end)
    local elapsed = 0
    frame:SetScript("OnUpdate", function(_, e)
        elapsed = elapsed + e
        if elapsed < 1 then return end
        elapsed = 0
        if ((Rolls.current or next(Rolls.greens)) and CurrentTab().id == "LOOT") or CurrentTab().id == "TRADES" then Main:Refresh() end
    end)

    local function EnterRoll(popup, data)
        local box = popup.editBox or popup.EditBox or (popup.GetEditBox and popup:GetEditBox())
        local text = string.lower(box and box:GetText() or "")
        local value = tonumber(string.match(text, "%d+"))
        local tier = (string.find(text, "os", 1, true) or string.find(text, "greed", 1, true)) and "OS" or "MS"
        if value then Rolls.Enter(data.name, value, tier, data.drop) end
    end
    StaticPopupDialogs["KORKRON_LOOT_ENTER_ROLL"] = {
        text = "Roll for %s:\n(type the number; add \"os\" or \"greed\" for Off Spec/Greed, e.g. 57 os)",
        button1 = OKAY or "OK", button2 = CANCEL or "Cancel",
        hasEditBox = true,
        OnAccept = function(self, name) KL.Safe(EnterRoll, self, name) end,
        EditBoxOnEnterPressed = function(box, name)
            local popup = box:GetParent()
            KL.Safe(EnterRoll, popup, name)
            popup:Hide()
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }

    StaticPopupDialogs["KORKRON_LOOT_END"] = {
        text = "End this run?\nEveryone's pickers close and the awards move to History.",
        button1 = YES, button2 = NO,
        OnAccept = function() Session.End() end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
end

function Main:Show(tabId)
    if not frame then Build() end
    if tabId then KL.db.settings.tab = tabId end
    if frame:IsShown() then self:Refresh() else frame:Show() end
end

function Main:Toggle(tabId)
    if frame and frame:IsShown() and not tabId then
        frame:Hide()
    else
        self:Show(tabId)
    end
end

StaticPopupDialogs["KORKRON_LOOT_NOT_MASTER_LOOTER"] = {
    text = "You aren't the Master Looter.\n\nOnly the Master Looter can start a loot run. %s",
    button1 = OKAY or "OK",
    timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true, preferredIndex = 3,
}

KL:On("START_REFUSED", function(howToStart)
    StaticPopup_Show("KORKRON_LOOT_NOT_MASTER_LOOTER", howToStart)
end)

KL:On("SESSION_UPDATED", RequestRefresh)
KL:On("ROLL_UPDATED", RequestRefresh)
KL:On("ITEMS_UPDATED", RequestRefresh)
KL:On("LEDGER_UPDATED", RequestRefresh)
KL:On("TRADES_UPDATED", RequestRefresh)
KL:On("CONSUMABLES_UPDATED", RequestRefresh)
KL:On("ATTENDANCE_UPDATED", RequestRefresh)
KL:RegisterEvent("GET_ITEM_INFO_RECEIVED", function(_, loaded)
    if loaded and KL.db and KL.db.settings.tab == "GUILD" then KL:Throttle("guildItemNames", 0.5, RequestRefresh) end
end)
KL:On("LOOT_UPDATED", function()
    if Loot.open and #Loot.drops > 0 then
        Main:Show("LOOT")
    end
    RequestRefresh()
end)
