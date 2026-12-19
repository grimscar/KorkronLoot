local _, KL = ...

local UI = KL.UI
local Consumables, Kits, Data = KL.Consumables, KL.Kits, KL.KitData
local View = UI.Consumables
local RaidCheck = {}
UI.RaidCheck = RaidCheck

local ROW = 22
local GAPS_Y, HEAD_Y, LIST_Y = -30, -50, -66
local LEFT_WIDTH = 322
local SHOWN_GAPS = 5
local SITUATIONAL = "Situational (not counted)"

local STACKS = {
    flask = "One flask at a time: it lasts 2 hours and stays through death.",
    elixir = "Elixirs, scrolls and class buffs that raise the same stat don't add up: only the highest counts. Lost on death.",
    potion = "Every potion shares one cooldown.",
    rune = "Runes, mana gems, healthstones and Thistle Tea share their own cooldown, apart from potions.",
    food = "One Well Fed buff at a time, lost on death. Dragonbreath Chili and drinks stack on top.",
    enhancement = "One per weapon: 30 minutes, kept through death, and it works alongside Windfury and weapon imbues.",
    blasted = "One Blasted Lands buff at a time, and it stacks with everything else.",
    scroll = "Stat scrolls stack with neither class buffs nor elixirs. The Mage scrolls are their own kind and do.",
    explosive = "Explosives share a cooldown.",
}

local RULES = {
    "Flasks: one at a time. They last 2 hours and stay through death.",
    "Elixirs, scrolls and class buffs that raise the same stat don't add up: only the highest counts. Attack Power still adds to Blessing of Might.",
    "The 2% crit elixirs (Grizzly, Mongoose, Owl, Sages, Whale) give their crit once, however many you drink.",
    "Stat scrolls stack with neither class buffs nor elixirs. The Mage scrolls are their own kind and do.",
    "Blasted Lands buffs, drinks and Dragonbreath Chili stack with everything, but only one Blasted Lands buff at a time.",
    "Food: one Well Fed buff at a time.",
    "Every potion shares one cooldown. Protection potions outlast it, so drink them before the pull.",
    "Runes, mana gems, healthstones and Thistle Tea share their own cooldown, apart from potions.",
    "Explosives share a cooldown, and some need Engineering.",
    "Weapon stones, oils and poisons: one per weapon, 30 minutes, kept through death. They work alongside Windfury and weapon imbues.",
    "Elixirs and food buffs are lost on death; flasks and weapon oils aren't.",
}

local GROUP_LABEL, GROUP_ORDER = {}, {}
for i, g in ipairs(Consumables.GROUPS) do GROUP_LABEL[g.key], GROUP_ORDER[g.key] = g.label, i end

local raiderList, checkList
local picked

local function Refresh()
    UI.Main:Refresh()
end

function RaidCheck.AddStacking(group)
    if STACKS[group] then GameTooltip:AddLine(STACKS[group], 0.6, 0.8, 1, true) end
end

function RaidCheck.ShowRules(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine("Stacking rules on Forever")
    for _, rule in ipairs(RULES) do GameTooltip:AddLine("- " .. rule, 1, 1, 1, true) end
    GameTooltip:Show()
end

local function Matches(r, query)
    if query == "" then return true end
    local spec = r.check and string.lower(r.check.spec.name) or ""
    return string.find(string.lower(r.name), query, 1, true) ~= nil or string.find(spec, query, 1, true) ~= nil
end

local function Raiders(query)
    local holders = Consumables.Holders()
    local members = KL.Group.Members()
    if #members == 0 then members = { { name = KL.PlayerName() } } end
    local out = {}
    for _, m in ipairs(members) do
        local holder
        for _, h in ipairs(holders) do
            if KL.SameName(h.name, m.name) then
                holder = h
                break
            end
        end
        local r ={ name = m.name, class = holder and holder.class or m.class, holder = holder, you = holder and holder.you,
            check = holder and Kits.Check(holder) }
        if Matches(r, query) then out[#out + 1] = r end
    end
    local function Rank(r) return r.check and 0 or (r.holder and 1 or 2) end
    table.sort(out, function(a, b)
        if Rank(a) ~= Rank(b) then return Rank(a) < Rank(b) end
        if a.check and b.check then
            local short, other = a.check.counted - a.check.bags, b.check.counted - b.check.bags
            if short ~= other then return short > other end
        end
        return a.name < b.name
    end)
    return out
end

local function CheckRows(check)
    local sorted = {}
    for i, row in ipairs(check.lines) do sorted[i] = row end
    table.sort(sorted, function(a, b)
        if (a.line.why ~= nil) ~= (b.line.why ~= nil) then return b.line.why ~= nil end
        local ga, gb = GROUP_ORDER[a.line.group] or #Consumables.GROUPS, GROUP_ORDER[b.line.group] or #Consumables.GROUPS
        if ga ~= gb then return ga < gb end
        return a.index < b.index
    end)
    local rows, last = {}, nil
    for _, row in ipairs(sorted) do
        local head = row.line.why and SITUATIONAL or GROUP_LABEL[row.line.group]
        if head ~= last then
            rows[#rows + 1] = { header = head }
            last = head
        end
        rows[#rows + 1] = row
    end
    return rows
end

local function GapsText(checks)
    if #checks == 0 then return "" end
    local gaps = Kits.Gaps(checks)
    if #gaps == 0 then return "|cff40ff40Everyone here carries their whole list.|r" end
    local parts = {}
    for i = 1, math.min(SHOWN_GAPS, #gaps) do
        parts[i] = Data.items[gaps[i].id].name .. " |cffffffff" .. gaps[i].count .. "|r"
    end
    return "Gaps (raiders without it in their bags):  " .. table.concat(parts, ",  ")
end

local function Carries(check)
    local color = (check.bags == check.counted and "|cff40ff40") or (check.missing > 0 and "|cffff6060") or "|cffffd100"
    return color .. check.bags .. "/" .. check.counted .. "|r"
end

local function RaiderTip(owner, r)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(KL.ColorName(r.name, r.class) .. (r.you and " |cff40ff40(you)|r" or ""))
    local check = r.check
    if check then
        GameTooltip:AddLine(check.spec.name .. ", from the talents spent.", 0.7, 0.7, 0.7)
        GameTooltip:AddLine(string.format("Carries %d of the %d on the list.", check.bags, check.counted), 1, 1, 1)
        if check.bank > 0 then GameTooltip:AddLine(check.bank .. " only in the bank.", 1, 0.82, 0) end
        if check.missing > 0 then GameTooltip:AddLine(check.missing .. " missing.", 1, 0.38, 0.38) end
        GameTooltip:AddLine(r.you and "Your bags right now." or ("Bags as of " .. View.Ago(r.holder.at) .. "."), 0.7, 0.7, 0.7)
    elseif r.holder then
        GameTooltip:AddLine("No spec from them yet: they need a newer Kor'kron Loot, or haven't spent talent points.", 1, 1, 1, true)
    else
        GameTooltip:AddLine("No list from them: they don't run Kor'kron Loot, don't share (Settings), or aren't in the guild.", 1, 1, 1, true)
    end
    GameTooltip:Show()
end

local function LineTip(owner, r)
    UI.ItemTooltip(owner, r.item)
    if #r.line.items > 1 then
        local names = {}
        for i, id in ipairs(r.line.items) do names[i] = Data.items[id].name end
        GameTooltip:AddLine("Any one of: " .. table.concat(names, ", "), 1, 0.82, 0, true)
    end
    if r.line.why then GameTooltip:AddLine(r.line.why .. ", so it's never counted as missing.", 0.7, 0.7, 0.7, true) end
    RaidCheck.AddStacking(r.line.group)
    GameTooltip:Show()
end

local function StatusText(r)
    if r.status == "bags" then
        return "|cff40ff40" .. r.bags .. " in bags|r" .. (r.bank > 0 and ("  |cff9d9d9d+" .. r.bank .. " in the bank|r") or "")
    elseif r.status == "bank" then
        return "|cffffd100Only in the bank (" .. r.bank .. ")|r"
    end
    return r.line.why and "|cff9d9d9dNone|r" or "|cffff6060Missing|r"
end

local function CreateRaiderRow(list)
    local row = CreateFrame("Button", nil, list)
    row.name = UI.Text(row)
    row.name:SetPoint("LEFT", 6, 0)
    row.name:SetWidth(140)
    row.spec = UI.Text(row)
    row.spec:SetPoint("LEFT", 150, 0)
    row.spec:SetWidth(96)
    row.carries = UI.Text(row)
    row.carries:SetPoint("RIGHT", -6, 0)
    row.carries:SetJustifyH("RIGHT")
    row.hl = row:CreateTexture(nil, "HIGHLIGHT")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.08)
    row:SetScript("OnClick", function(self)
        picked = self.data.name
        Refresh()
    end)
    row:SetScript("OnEnter", function(self) RaiderTip(self, self.data) end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function UpdateRaiderRow(row, r)
    row.data = r
    local name = KL.ColorName(r.name, r.class) .. (r.you and " |cff40ff40(you)|r" or "")
    if picked and KL.SameName(picked, r.name) then name = "|cffffffff> |r" .. name end
    row.name:SetText(name)
    if r.check then
        row.spec:SetText(r.check.spec.name)
        row.carries:SetText(Carries(r.check))
    else
        row.spec:SetText(r.holder and "|cff9d9d9dSpec unknown|r" or "|cff9d9d9dNo list|r")
        row.carries:SetText("")
    end
end

local function CreateCheckRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.header = UI.Text(row, "KorkronLootFontNormalSmall")
    row.header:SetPoint("LEFT", 6, 0)
    row.item = UI.ItemCell(row, ROW)
    row.item:SetPoint("LEFT", 2, 0)
    row.item:SetWidth(336)
    row.item:SetScript("OnEnter", function(self) LineTip(self, row.data) end)
    row.status = UI.Text(row)
    row.status:SetPoint("LEFT", 346, 0)
    row.status:SetWidth(190)
    return row
end

local function UpdateCheckRow(row, r)
    row.data = r
    local header = r.header ~= nil
    row.header:SetShown(header)
    row.item:SetShown(not header)
    row.status:SetShown(not header)
    if header then
        row.header:SetText(r.header)
        return
    end
    local more = #r.line.items - 1
    local note = r.line.why or (more > 0 and ("or " .. more .. " more")) or nil
    row.item:SetItem(r.item, note and ("  |cff9d9d9d" .. note .. "|r") or "")
    row.status:SetText(StatusText(r))
end

local function Heading(panel, text, x, width, align)
    local fs = UI.Text(panel, "KorkronLootFontNormalSmall")
    fs:SetPoint("TOPLEFT", x, HEAD_Y)
    if width then
        fs:SetWidth(width)
        fs:SetJustifyH(align or "LEFT")
    end
    fs:SetText(text)
    return fs
end

function RaidCheck.Build(panel)
    local parts = {}
    local gaps = UI.Text(panel)
    gaps:SetPoint("TOPLEFT", 6, GAPS_Y)
    gaps:SetPoint("RIGHT", -6, 0)
    parts.gaps = gaps
    parts.heads = {
        Heading(panel, "Raider", 6), Heading(panel, "Spec", 150), Heading(panel, "In bags", 240, 60, "RIGHT"),
        Heading(panel, "Consumable", LEFT_WIDTH + 12 + 6), Heading(panel, "Status", LEFT_WIDTH + 12 + 346),
    }

    raiderList = UI.CreateList(panel, "KorkronLootRaidCheckRaiders", ROW, CreateRaiderRow, UpdateRaiderRow)
    raiderList:SetPoint("TOPLEFT", 0, LIST_Y)
    raiderList:SetPoint("BOTTOMLEFT", 0, 18)
    raiderList:SetWidth(LEFT_WIDTH)

    checkList = UI.CreateList(panel, "KorkronLootRaidCheckList", ROW, CreateCheckRow, UpdateCheckRow)
    checkList:SetPoint("TOPLEFT", LEFT_WIDTH + 12, LIST_Y)
    checkList:SetPoint("BOTTOMRIGHT", 0, 18)

    parts.empty = UI.Text(checkList, "KorkronLootFontDisable", true)
    parts.empty:SetPoint("CENTER", -11, 0)
    parts.empty:SetWidth(420)
    parts.empty:SetJustifyH("CENTER")
    panel.raidCheck = parts
end

function RaidCheck.Show(panel, shown)
    local parts = panel.raidCheck
    parts.gaps:SetShown(shown)
    for _, fs in ipairs(parts.heads) do fs:SetShown(shown) end
    raiderList:SetShown(shown)
    checkList:SetShown(shown)
end

local function EmptyText(r)
    if not r then return "Nobody matches." end
    if r.check then return nil end
    if r.holder then return "There's no spec from " .. r.name .. " yet, so there's no list to check." end
    return "There's no list from " .. r.name .. "."
end

function RaidCheck.Refresh(panel, query)
    local raiders, chosen, checks = Raiders(query), nil, {}
    for _, r in ipairs(raiders) do
        if r.check then checks[#checks + 1] = r.check end
        if picked and KL.SameName(picked, r.name) then chosen = r end
    end
    if not chosen then
        for _, r in ipairs(raiders) do
            if r.you then chosen = r end
        end
    end
    chosen = chosen or raiders[1]
    picked = chosen and chosen.name
    raiderList:SetItems(raiders)
    checkList:SetItems(chosen and chosen.check and CheckRows(chosen.check) or {})
    local parts = panel.raidCheck
    parts.gaps:SetText(GapsText(checks))
    local empty = EmptyText(chosen)
    parts.empty:SetText(empty or "")
    parts.empty:SetShown(empty ~= nil)
end
