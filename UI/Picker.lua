local _, KL = ...

local UI, Style = KL.UI, KL.Style
local Picker = {}
UI.Picker = Picker

local TOP = Style.TOP
local SLOT = 34

local Session, Rules = KL.Session, KL.Rules

local frame, results
local target
local picks = {}
local query = ""
local reservedBy = {}

local function S() return KL.DB:Session() end

local function Limit() return Session.Limit(target or KL.PlayerName()) end

local function Add(itemID)
    itemID = KL.ItemID(itemID)
    if not itemID then return end
    if #picks >= Limit() then
        KL:Print("All reserves are taken. Right-click one to clear it first.")
        return
    end
    picks[#picks + 1] = itemID
    KL.Items.Remember(itemID)
    Picker:Refresh()
end

local function ItemName(id)
    return KL.ItemInfo(id) or KL.db.items.names[id]
end

local function ZoneItems()
    local zones = {}
    local current = GetRealZoneText and GetRealZoneText()
    local s = S()
    if current then zones[#zones + 1] = current end
    if s and s.zone and s.zone ~= current then zones[#zones + 1] = s.zone end
    for _, zone in ipairs(zones) do
        local seen = KL.db.zoneLoot[zone]
        if seen and next(seen) then
            local ids, names = {}, {}
            for id in pairs(seen) do
                ids[#ids + 1] = id
                names[id] = ItemName(id) or ""
            end
            table.sort(ids, function(a, b)
                if names[a] ~= names[b] then return names[a] < names[b] end
                return a < b
            end)
            return ids, zone
        end
    end
    return {}, current
end

local function TableRows(s, q)
    local rows = {}
    for _, boss in ipairs(s.lootTable or {}) do
        local matches = {}
        for _, id in ipairs(boss.items) do
            local name = ItemName(id)
            if q == "" or (name and string.find(string.lower(name), q, 1, true)) then matches[#matches + 1] = id end
        end
        if #matches > 0 then
            rows[#rows + 1] = { header = boss.name }
            for _, id in ipairs(matches) do rows[#rows + 1] = id end
        elseif q == "" and #boss.items == 0 then
            rows[#rows + 1] = { header = boss.name .. "  |cff808080(loot not known yet)|r" }
        end
    end
    return rows
end

local function ResultItems(byItem)
    local s = S()
    local hasTable = s and s.lootTable and #s.lootTable > 0
    if query ~= "" then
        local q = string.lower(query)
        local rows = hasTable and TableRows(s, q) or {}
        local inTable = hasTable and KL.LootTables.SessionItems(s) or {}
        local others = {}
        for _, id in ipairs(KL.Items.Search(query, 50)) do
            if not inTable[id] then others[#others + 1] = id end
        end
        if #others > 0 then
            if #rows > 0 then rows[#rows + 1] = { header = "Other items" } end
            for _, id in ipairs(others) do rows[#rows + 1] = id end
        end
        local caption = #rows > 0 and ("Search results for \"" .. query .. "\"") or
            (KL.db.items.scanned and "No items match." or "No items match. Build the full item search under Settings, or shift-click the item.")
        return rows, caption
    end
    if hasTable then
        return TableRows(s, ""), "Loot table: " .. (s.instance or "this run")
    end
    local ids, zone = ZoneItems()
    if #ids > 0 then return ids, "Seen dropping in " .. zone end
    local popular = {}
    for _, e in ipairs(byItem) do popular[#popular + 1] = e.itemID end
    if #popular > 0 then return popular, "Reserved by others this run" end
    return {}, "Search above, or shift-click an item from your bags, chat or AtlasLoot."
end

local function CreateResultRow(list)
    local row = UI.ItemCell(list, 22, function(self) if self.itemID then Add(self.itemID) end end)
    row.header = UI.Text(row, "KorkronLootFontNormalSmall")
    row.header:SetPoint("LEFT", 4, 0)
    row.header:SetPoint("RIGHT", -4, 0)
    return row
end

local function UpdateResultRow(row, entry)
    if type(entry) == "table" then
        row:SetItem(nil, "")
        row.header:SetText(entry.header)
        row.header:Show()
        return
    end
    row.header:Hide()
    local names = reservedBy[entry]
    row:SetItem(entry, names and ("  |cff808080" .. table.concat(names, ", ") .. "|r") or "")
end

local function SwitchSpec(itemID)
    picks.offSpec[itemID] = not picks.offSpec[itemID] or nil
    Picker:Refresh()
end

local function Slot(i)
    local slot = frame.slots[i]
    if slot then return slot end
    slot = UI.ItemCell(frame, 30, function(self, button)
        if button == "RightButton" and picks[i] then
            table.remove(picks, i)
            Picker:Refresh()
        end
    end)
    slot:SetPoint("TOPLEFT", 16, TOP - (i - 1) * SLOT)
    slot:SetPoint("RIGHT", -16, 0)
    slot.bg = slot:CreateTexture(nil, "BACKGROUND")
    slot.bg:SetAllPoints()
    slot.bg:SetColorTexture(0, 0, 0, 0.35)
    slot.spec = UI.Button(slot, "Main Spec or Off Spec", 78, function() SwitchSpec(picks[i]) end,
        "Whoever reserved an item for Main Spec gets it before anyone who reserved it for Off Spec, without a roll between them.")
    slot.spec:SetPoint("RIGHT", -4, 0)
    slot.text:SetPoint("RIGHT", slot.spec, "LEFT", -4, 0)
    slot:SetScript("OnReceiveDrag", function()
        local kind, itemID = GetCursorInfo()
        if kind == "item" then
            ClearCursor()
            if picks[i] then picks[i] = itemID; Picker:Refresh() else Add(itemID) end
        end
    end)
    slot:SetScript("OnMouseUp", function(self)
        if GetCursorInfo() then self:GetScript("OnReceiveDrag")(self) end
    end)
    frame.slots[i] = slot
    return slot
end

local function Layout(slots)
    for i = 1, math.max(slots, #frame.slots) do Slot(i):SetShown(i <= slots) end
    local below = TOP - slots * SLOT
    frame.hint:SetPoint("TOPLEFT", 18, below - 2)
    frame.search:SetPoint("TOPLEFT", 18, below - 30)
    frame.caption:SetPoint("TOPLEFT", 18, below - 58)
    results:SetPoint("TOPLEFT", 14, below - 74)
    frame:SetHeight(400 + slots * SLOT)
end

local function Build()
    frame = UI.CreateWindow("KorkronLootPicker", 420, 468, "Soft Reserves")
    frame:SetFrameStrata("DIALOG")
    frame.slots = {}

    frame.hint = UI.Text(frame, "KorkronLootFontDisableSmall", true)
    frame.hint:SetPoint("RIGHT", -16, 0)

    local search = UI.EditBox(frame, 240, "KorkronLootPickerSearch")
    search.placeholder = UI.Text(search, "KorkronLootFontDisableSmall")
    search.placeholder:SetPoint("LEFT", 6, 0)
    search.placeholder:SetText("Search items, or shift-click one")
    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        self.placeholder:SetShown(text == "" and not self:HasFocus())
        local id = string.match(text, "|Hitem:(%d+)")
        if id then
            self:SetText("")
            Add(tonumber(id))
            return
        end
        query = strtrim(text)
        Picker:Refresh()
    end)
    search:SetScript("OnEditFocusGained", function(self) self.placeholder:Hide() end)
    search:SetScript("OnEditFocusLost", function(self) self.placeholder:SetShown(self:GetText() == "") end)
    search:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    frame.search = search

    frame.caption = UI.Text(frame, "KorkronLootFontNormalSmall")
    frame.caption:SetPoint("RIGHT", -16, 0)

    results = UI.CreateList(frame, "KorkronLootPickerResults", 24, CreateResultRow, UpdateResultRow)
    results:SetPoint("BOTTOMRIGHT", -12, 40)

    frame.save = UI.Button(frame, "Save", 100, function() Picker:Save() end)
    Style.SetButtonKind(frame.save, true)
    frame.save:SetPoint("BOTTOMRIGHT", frame, "BOTTOM", -4, 12)
    frame.cancel = UI.Button(frame, CANCEL or "Cancel", 100, function() frame:Hide() end)
    frame.cancel:SetPoint("BOTTOMLEFT", frame, "BOTTOM", 4, 12)

    if hooksecurefunc and ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", function(link)
            if frame:IsShown() and search:HasFocus() and KL.ItemID(link) then
                search:SetText("")
                Add(link)
            end
        end)
    end
end

local loaded = ""

local function LoadPicks()
    local s = S()
    picks = Rules.CopyReserves(s and s.reserves[target or KL.PlayerName()])
    loaded = Session.ReserveText(picks)
end

local function OpenHint(limit, bonus)
    local twice = limit > 1 and string.format(" Picking the same item twice gives +%d on its roll.", bonus) or ""
    return "Pick " .. Rules.ItemCount(limit) .. "." .. twice .. " Main Spec reserves beat Off Spec ones. Right-click a reserve to clear it."
end

function Picker:Refresh()
    if not frame or not frame:IsShown() then return end
    if Session.ReserveText(picks) == loaded then LoadPicks() end
    local s = S()
    local key = target or KL.PlayerName()
    local limit = Session.Limit(key)
    Layout(limit)
    local editingOther = target and not KL.IsMe(target)
    frame.title:SetText(editingOther and ("Soft reserves: " .. target) or "Your soft reserves")
    for i = 1, limit do
        local id = picks[i]
        if id then
            local twice = Rules.IsSecondCopy(picks, i)
            frame.slots[i]:SetItem(id, twice and ("  |cffffd100(reserved twice: +" .. (s and s.bonus or 0) .. ")|r") or "")
            frame.slots[i].spec:SetText(picks.offSpec[id] and "Off Spec" or "Main Spec")
        else
            frame.slots[i]:SetItem(nil, "|cff808080Reserve " .. i .. ": pick an item below|r")
        end
        frame.slots[i].spec:SetShown(id ~= nil)
    end
    local locked = s and s.locked and not Session.IsLootMaster()
    local extra = s and s.extra[key]
    if not s then
        frame.hint:SetText("|cffff6060No soft reserves are running in your group.|r")
    elseif locked and extra then
        frame.hint:SetText("|cffff6060Reserves are locked,|r but you have an extra reserve: fill your empty slots. You can't change the ones you picked.")
    elseif locked then
        frame.hint:SetText("|cffff6060Reserves are locked.|r Ask the loot master if you need a change.")
    else
        frame.hint:SetText(OpenHint(limit, s.bonus))
    end
    frame.save:SetEnabled(s ~= nil and (not locked or extra ~= nil))
    local byItem = Session.ByItem()
    wipe(reservedBy)
    for _, e in ipairs(byItem) do reservedBy[e.itemID] = e.names end
    local ids, caption = ResultItems(byItem)
    frame.caption:SetText(caption)
    results:SetItems(ids)
end

function Picker:Save()
    local ok
    if target and not KL.IsMe(target) then
        local reason
        ok, reason = Session.SetReserves(target, picks, true)
        if not ok then KL:Print(reason) end
    else
        ok = Session.Request(picks)
    end
    if ok then frame:Hide() end
end

function Picker:Open(name)
    if Session.NoReserves() then
        KL:Print(Session.NO_RESERVES)
        return
    end
    if not frame then Build() end
    target = name and KL.NameKey(name) or nil
    if target and KL.IsMe(target) then target = nil end
    LoadPicks()
    frame.search:SetText("")
    query = ""
    local s = S()
    if s then
        for id in pairs(KL.LootTables.SessionItems(s)) do
            if not KL.ItemInfo(id) then KL.PrimeItem(id) end
        end
    end
    frame:Show()
    self:Refresh()
end

function Picker:OpenUnlessOpen()
    if not (frame and frame:IsShown()) then self:Open() end
end

function Picker:Hide()
    if frame then frame:Hide() end
end

local function RequestRefresh()
    if frame and frame:IsShown() then
        KL:Throttle("pickerRefresh", 0.2, function() Picker:Refresh() end)
    end
end

KL:On("SESSION_UPDATED", RequestRefresh)
KL:On("ITEMS_UPDATED", RequestRefresh)
