local _, KL = ...

local UI, Style = KL.UI, KL.Style
local Consumables = KL.Consumables
local View = {}
UI.Consumables = View

local ROW = 22
local HEAD_Y = -30
local LIST_Y = -46
local SHOWN_HOLDERS = 3
local Now = GetServerTime or time

local state = { view = "player", query = "", raid = false, selected = nil }
local playerList, detailList, itemList
local viewButtons = {}

local GROUP_LABEL, GROUP_ORDER = {}, {}
for i, g in ipairs(Consumables.GROUPS) do GROUP_LABEL[g.key], GROUP_ORDER[g.key] = g.label, i end

local function Refresh()
    UI.Main:Refresh()
end

local function Lower(s)
    return string.lower(s or "")
end

local function Ago(at)
    if not at then return "" end
    local s = math.max(0, Now() - at)
    if s < 90 then return "just now" end
    if s < 3600 then return math.floor(s / 60 + 0.5) .. "m ago" end
    if s < 86400 then return math.floor(s / 3600 + 0.5) .. "h ago" end
    return math.floor(s / 86400 + 0.5) .. "d ago"
end
View.Ago = Ago

local function ItemName(id)
    local name = KL.ItemInfo(id) or KL.db.items.names[id]
    if not name then KL.PrimeItem(id) end
    return name
end

local function Has(text)
    return text ~= nil and string.find(Lower(text), state.query, 1, true) ~= nil
end

local function InGroup(holders)
    if not state.raid then return holders end
    local members, out = KL.Group.Members(), {}
    for _, h in ipairs(holders) do
        if h.you or KL.Group.IsMember(h.name, members) then out[#out + 1] = h end
    end
    return out
end

local function Grouped(entries)
    table.sort(entries, function(a, b)
        local ga, gb = GROUP_ORDER[a.group] or #Consumables.GROUPS, GROUP_ORDER[b.group] or #Consumables.GROUPS
        if ga ~= gb then return ga < gb end
        if (a.name ~= nil) ~= (b.name ~= nil) then return a.name ~= nil end
        if a.name and a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    local rows, last = {}, nil
    for _, e in ipairs(entries) do
        if e.group ~= last then
            rows[#rows + 1] = { header = GROUP_LABEL[e.group] or GROUP_LABEL.other }
            last = e.group
        end
        rows[#rows + 1] = e
    end
    return rows
end

local function Carries(h)
    for _, where in ipairs({ "bags", "bank" }) do
        for id in pairs(h[where]) do
            if Has(ItemName(id)) then return true end
        end
    end
    return false
end

local function Players()
    local out = {}
    for _, h in ipairs(InGroup(Consumables.Holders())) do
        if state.query == "" or Has(h.name) or Carries(h) then out[#out + 1] = h end
    end
    table.sort(out, function(a, b)
        if (a.you or false) ~= (b.you or false) then return a.you or false end
        return a.name < b.name
    end)
    return out
end

local function PlayerRows(h)
    local all = state.query == "" or Has(h.name)
    local byId, entries = {}, {}
    for _, where in ipairs({ "bags", "bank" }) do
        for id, n in pairs(h[where]) do
            local e = byId[id]
            if not e then
                e = { id = id, group = Consumables.Group(id) or "other", name = ItemName(id), bags = 0, bank = 0 }
                byId[id] = e
            end
            e[where] = e[where] + n
        end
    end
    for _, e in pairs(byId) do
        if all or Has(e.name) then entries[#entries + 1] = e end
    end
    return Grouped(entries)
end

local function ItemRows()
    local entries = {}
    for _, r in ipairs(Consumables.ByItem(InGroup(Consumables.Holders()))) do
        r.name = ItemName(r.id)
        local keep = state.query == "" or Has(r.name)
        for _, h in ipairs(r.holders) do
            if keep then break end
            keep = Has(h.name)
        end
        if keep then entries[#entries + 1] = r end
    end
    return Grouped(entries)
end

local function Count(n)
    return n > 0 and ("|cffffffff" .. n .. "|r") or "|cff555555-|r"
end

local function HolderName(h)
    return KL.ColorName(h.name, h.class) .. (h.you and " |cff40ff40(you)|r" or "")
end

local function WhoText(r)
    local parts = {}
    for i, h in ipairs(r.holders) do
        if i > SHOWN_HOLDERS then
            parts[#parts + 1] = "|cffaaaaaa+" .. (#r.holders - SHOWN_HOLDERS) .. "|r"
            break
        end
        parts[#parts + 1] = KL.ColorName(h.name, h.class) .. " " .. h.bags .. (h.bank > 0 and ("|cff9d9d9d+" .. h.bank .. "|r") or "")
    end
    return table.concat(parts, "  ")
end

local function WhoTip(owner, r)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(r.name or ("Item " .. r.id), 1, 0.82, 0)
    for _, h in ipairs(r.holders) do
        local where = h.bags .. " in bags" .. (h.bank > 0 and (", " .. h.bank .. " in the bank") or "")
        GameTooltip:AddDoubleLine(HolderName(h), where .. (h.you and "" or ("  |cff9d9d9d" .. Ago(h.at) .. "|r")), 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:Show()
end

local function CreatePlayerRow(list)
    local row = CreateFrame("Button", nil, list)
    row.name = UI.Text(row)
    row.name:SetPoint("LEFT", 6, 0)
    row.name:SetWidth(160)
    row.when = UI.Text(row, "KorkronLootFontDisableSmall")
    row.when:SetPoint("RIGHT", -6, 0)
    row.when:SetJustifyH("RIGHT")
    row.hl = row:CreateTexture(nil, "HIGHLIGHT")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.08)
    row:SetScript("OnClick", function(self)
        state.selected = self.data.name
        Refresh()
    end)
    row:SetScript("OnEnter", function(self)
        local h = self.data
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(HolderName(h))
        GameTooltip:AddLine(h.you and "Your bags right now." or ("Bags as of " .. Ago(h.at) .. "."), 1, 1, 1)
        GameTooltip:AddLine(h.bankAt and ("Bank as of " .. Ago(h.bankAt) .. ".") or "No bank visit yet.", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function UpdatePlayerRow(row, h)
    row.data = h
    local name = HolderName(h)
    if state.selected and KL.SameName(state.selected, h.name) then name = "|cffffffff> |r" .. name end
    row.name:SetText(name)
    row.when:SetText(h.you and "now" or Ago(h.at))
end

local function Columns(row, itemWidth, bagsX, bankX)
    row.header = UI.Text(row, "KorkronLootFontNormalSmall")
    row.header:SetPoint("LEFT", 6, 0)
    row.item = UI.ItemCell(row, ROW)
    row.item:SetPoint("LEFT", 2, 0)
    row.item:SetWidth(itemWidth)
    row.item:SetScript("OnEnter", function(self)
        UI.ItemTooltip(self, self.itemID)
        UI.RaidCheck.AddStacking(Consumables.Group(self.itemID))
        GameTooltip:Show()
    end)
    row.bags = UI.Text(row)
    row.bags:SetPoint("LEFT", bagsX, 0)
    row.bags:SetWidth(70)
    row.bags:SetJustifyH("CENTER")
    row.bank = UI.Text(row)
    row.bank:SetPoint("LEFT", bankX, 0)
    row.bank:SetWidth(70)
    row.bank:SetJustifyH("CENTER")
end

local function Fill(row, r)
    local header = r.header ~= nil
    row.header:SetShown(header)
    row.item:SetShown(not header)
    row.bags:SetShown(not header)
    row.bank:SetShown(not header)
    if row.who then row.who:SetShown(not header) end
    if header then
        row.header:SetText(r.header)
        return false
    end
    row.item:SetItem(r.id)
    row.bags:SetText(Count(r.bags))
    row.bank:SetText(Count(r.bank))
    return true
end

local function CreateDetailRow(list)
    local row = CreateFrame("Frame", nil, list)
    Columns(row, 320, 330, 404)
    return row
end

local function UpdateDetailRow(row, r)
    row.data = r
    Fill(row, r)
end

local function CreateItemRow(list)
    local row = CreateFrame("Frame", nil, list)
    Columns(row, 270, 280, 354)
    row.who = CreateFrame("Button", nil, row)
    row.who:SetPoint("LEFT", 432, 0)
    row.who:SetPoint("RIGHT", -4, 0)
    row.who:SetHeight(ROW)
    row.who.text = UI.Text(row.who)
    row.who.text:SetAllPoints()
    row.who:SetScript("OnEnter", function(self) if row.data and not row.data.header then WhoTip(self, row.data) end end)
    row.who:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function UpdateItemRow(row, r)
    row.data = r
    if Fill(row, r) then row.who.text:SetText(WhoText(r)) end
end

local function Heading(panel, list, text, x, width, align)
    local fs = UI.Text(panel, "KorkronLootFontNormalSmall")
    fs:SetPoint("TOPLEFT", x, HEAD_Y)
    if width then
        fs:SetWidth(width)
        fs:SetJustifyH(align or "LEFT")
    end
    fs:SetText(text)
    list[#list + 1] = fs
end

function View.Build(panel)
    local prev
    for _, v in ipairs({ { key = "player", label = "By player" }, { key = "item", label = "By item" }, { key = "raid", label = "Raid check" } }) do
        local btn = UI.Button(panel, v.label, 84, function()
            state.view = v.key
            Refresh()
        end)
        if prev then btn:SetPoint("LEFT", prev, "RIGHT", 4, 0) else btn:SetPoint("TOPLEFT", 0, 0) end
        btn.view = v.key
        viewButtons[#viewButtons + 1] = btn
        prev = btn
    end

    local search = UI.EditBox(panel, 170, "KorkronLootConsumablesSearch")
    search:SetPoint("LEFT", prev, "RIGHT", 12, 0)
    search.placeholder = UI.Text(search, "KorkronLootFontDisableSmall")
    search.placeholder:SetPoint("LEFT", 6, 0)
    search.placeholder:SetText("Find a player or item")
    search:SetScript("OnTextChanged", function(self)
        state.query = Lower(strtrim(self:GetText() or ""))
        self.placeholder:SetShown(self:GetText() == "" and not self:HasFocus())
        KL:Throttle("consumablesSearch", 0.2, Refresh)
    end)
    search:SetScript("OnEditFocusGained", function(self) self.placeholder:Hide() end)
    search:SetScript("OnEditFocusLost", function(self) self.placeholder:SetShown(self:GetText() == "") end)
    search:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    local raid = UI.CheckButton(panel)
    raid:SetPoint("LEFT", search, "RIGHT", 12, 0)
    raid.label = UI.Text(raid, "KorkronLootFontNormalSmall")
    raid.label:SetPoint("LEFT", raid, "RIGHT", 2, 0)
    raid.label:SetText("This raid only")
    raid:SetScript("OnClick", function(self)
        state.raid = self:GetChecked() and true or false
        Refresh()
    end)
    raid:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("This raid only")
        GameTooltip:AddLine("Show only the people in your party or raid.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    raid:SetScript("OnLeave", function() GameTooltip:Hide() end)
    panel.raid = raid

    panel.ask = UI.Button(panel, "Refresh", 80, function()
        Consumables.Ask()
        Refresh()
    end, "Ask guildmates who are online for what they carry right now. You can ask once every 2 minutes.")
    panel.ask:SetPoint("TOPRIGHT", 0, 0)

    local rules = UI.Button(panel, "Stacking rules", 110, function(self) UI.RaidCheck.ShowRules(self) end)
    rules:SetPoint("RIGHT", panel.ask, "LEFT", -6, 0)
    rules:SetScript("OnEnter", function(self) UI.RaidCheck.ShowRules(self) end)
    rules:SetScript("OnLeave", function() GameTooltip:Hide() end)

    panel.playerHeads, panel.itemHeads = {}, {}
    Heading(panel, panel.playerHeads, "Player", 6)
    Heading(panel, panel.playerHeads, "Updated", 138, 66, "RIGHT")
    Heading(panel, panel.playerHeads, "Item", 250)
    Heading(panel, panel.playerHeads, "Bags", 574, 70, "CENTER")
    Heading(panel, panel.playerHeads, "Bank", 648, 70, "CENTER")
    Heading(panel, panel.itemHeads, "Item", 6)
    Heading(panel, panel.itemHeads, "In bags", 280, 70, "CENTER")
    Heading(panel, panel.itemHeads, "In banks", 354, 70, "CENTER")
    Heading(panel, panel.itemHeads, "Who has it", 436)

    playerList = UI.CreateList(panel, "KorkronLootConsumablesPlayers", ROW, CreatePlayerRow, UpdatePlayerRow)
    playerList:SetPoint("TOPLEFT", 0, LIST_Y)
    playerList:SetPoint("BOTTOMLEFT", 0, 18)
    playerList:SetWidth(232)

    detailList = UI.CreateList(panel, "KorkronLootConsumablesDetail", ROW, CreateDetailRow, UpdateDetailRow)
    detailList:SetPoint("TOPLEFT", 244, LIST_Y)
    detailList:SetPoint("BOTTOMRIGHT", 0, 18)

    itemList = UI.CreateList(panel, "KorkronLootConsumablesItems", ROW, CreateItemRow, UpdateItemRow)
    itemList:SetPoint("TOPLEFT", 0, LIST_Y)
    itemList:SetPoint("BOTTOMRIGHT", 0, 18)

    panel.empty = UI.Text(panel, "KorkronLootFontDisable", true)
    panel.empty:SetPoint("CENTER", 0, -20)
    panel.empty:SetWidth(460)
    panel.empty:SetJustifyH("CENTER")

    panel.caption = UI.Text(panel, "KorkronLootFontDisableSmall")
    panel.caption:SetPoint("BOTTOMLEFT", 4, 2)

    UI.RaidCheck.Build(panel)
end

function View.Open()
    Consumables.Ask()
end

local function Caption(sharing)
    local others = 0
    for _, h in ipairs(Consumables.Holders()) do
        if not h.you then others = others + 1 end
    end
    return string.format("%d %s sharing  |  consumables, ammo, class reagents and talent spec; banks as of each player's last visit%s",
        others, others == 1 and "guildmate" or "guildmates", sharing and "" or "  |  you're not sharing yours (Settings)")
end

function View.Refresh(panel)
    for _, btn in ipairs(viewButtons) do Style.SetButtonKind(btn, btn.view == state.view) end
    local inGuild = IsInGuild()
    local byPlayer, byItem, raidCheck = state.view == "player", state.view == "item", state.view == "raid" and inGuild
    playerList:SetShown(byPlayer)
    detailList:SetShown(byPlayer)
    itemList:SetShown(byItem)
    for _, fs in ipairs(panel.playerHeads) do fs:SetShown(byPlayer) end
    for _, fs in ipairs(panel.itemHeads) do fs:SetShown(byItem) end
    UI.RaidCheck.Show(panel, raidCheck)
    panel.raid:SetShown(state.view ~= "raid")
    panel.raid:SetChecked(state.raid)
    local wait = Consumables.AskWait()
    panel.ask:SetEnabled(inGuild and wait == 0)
    if wait > 0 then KL:Debounce("consumablesAskAgain", wait + 0.5, Refresh) end

    local empty
    if not inGuild then
        empty = "Join a guild to see what your guildmates carry."
        playerList:SetItems({})
        detailList:SetItems({})
        itemList:SetItems({})
    elseif raidCheck then
        UI.RaidCheck.Refresh(panel, state.query)
    elseif byPlayer then
        local players, picked = Players(), nil
        for _, h in ipairs(players) do
            if state.selected and KL.SameName(state.selected, h.name) then picked = h end
        end
        picked = picked or players[1]
        state.selected = picked and picked.name
        playerList:SetItems(players)
        local rows = picked and PlayerRows(picked) or {}
        detailList:SetItems(rows)
        if #players == 0 then
            empty = "Nobody matches."
        elseif #rows == 0 then
            empty = state.query == "" and (picked.you and "You aren't carrying any consumables." or (picked.name .. " isn't carrying any consumables."))
                or "Nothing matches your search."
        end
    elseif byItem then
        local rows = ItemRows()
        itemList:SetItems(rows)
        if #rows == 0 then empty = state.query == "" and "Nobody is carrying consumables yet." or "Nothing matches your search." end
    end
    panel.empty:SetText(empty or "")
    panel.empty:SetShown(empty ~= nil)
    panel.caption:SetText(Caption(Consumables.Sharing()))
end

KL:RegisterEvent("GET_ITEM_INFO_RECEIVED", function()
    if KL.db and KL.db.settings.tab == "CONSUMABLES" then KL:Throttle("consumablesNames", 0.5, Refresh) end
end)
