local _, KL = ...

local UI, Style, RollStats = KL.UI, KL.Style, KL.RollStats
local View = {}
UI.RollStats = View

local EVERYONE = ""
local RIGHT_X = 448
local HEAD_Y, LIST_Y, ROW = -30, -44, 22
local BARS_Y, BAR_X, BAR_WIDTH, BAR_ROW = -118, 56, 270, 15
local ITEMS_Y = -214

local LABELS = { SR = "SR Need", SROS = "SR OS", MS = "MS", OS = "OS", PASS = "Pass" }
local MEANS = {
    SR = "Rolled on an item they had soft reserved for Main Spec.",
    SROS = "Rolled on an item they had soft reserved for Off Spec, when nobody got it for Main Spec.",
    MS = "Rolled Main Spec (/roll) on an item nobody had reserved.",
    OS = "Rolled Off Spec (/roll 99) on an item nobody had reserved.",
    PASS = "Could have rolled and didn't: clicked Pass, or let the roll end.",
}
local ROLL_LUCK = "Counts only what the dice decided: two or more people rolled against each other and the highest roll got the item. With three people rolling, a fair share is a third of a win each."
local DROP_LUCK = "How often something they need drops: SR Need and MS rolls, and items that were theirs by a Main Spec reserve without a roll, out of every item they could have rolled on. The average is what a typical raider needed out of that many drops."
local COLUMNS = {
    { key = "SR", x = 142, width = 46, luck = "dropLuck" }, { key = "SROS", x = 190, width = 38 }, { key = "MS", x = 230, width = 30, luck = "dropLuck" },
    { key = "OS", x = 262, width = 30 }, { key = "PASS", x = 294, width = 34 },
    { key = "rolled", label = "Rolled", x = 330, width = 42 }, { key = "wins", label = "Won", x = 374, width = 38, luck = "rollLuck" },
}
local LUCK_COLORS = { poor = "|cffff6060", good = "|cff40ff40" }
local NO_ROLL = "|cff9d9d9dno roll|r"

local view, raiderList, itemList, picked

local function Colored(text, luck)
    return LUCK_COLORS[luck] and LUCK_COLORS[luck] .. text .. "|r" or text
end

local function Plural(n, word)
    return n .. " " .. word .. (n == 1 and "" or "s")
end

local function RollText(r)
    return r and r.kind ~= "PASS" and LABELS[r.kind] .. " " .. r.score or NO_ROLL
end

local function RollOf(item, name, NameOf)
    for _, r in ipairs(item.rolls) do
        if (NameOf and NameOf(r.name) or r.name) == name then return r end
    end
end

local function SplitRolls(item)
    local rolls, passed = {}, 0
    for _, r in ipairs(item.rolls) do
        if r.kind == "PASS" then passed = passed + 1 else rolls[#rolls + 1] = r end
    end
    table.sort(rolls, function(a, b)
        if (a.kind == "OS") ~= (b.kind == "OS") then return b.kind == "OS" end
        if a.score ~= b.score then return a.score > b.score end
        return a.name < b.name
    end)
    return rolls, passed
end

local function RollsTip(owner, item)
    local rolls, passed = SplitRolls(item)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(KL.ItemText(item.itemID))
    GameTooltip:AddLine(date("%b %d, %Y", item.time) .. (item.zone and ", " .. item.zone or ""), 0.7, 0.7, 0.7)
    for _, r in ipairs(rolls) do GameTooltip:AddDoubleLine(r.name, RollText(r), 1, 1, 1, 1, 1, 1) end
    if passed > 0 then GameTooltip:AddDoubleLine("Passed", passed, 0.7, 0.7, 0.7, 0.7, 0.7, 0.7) end
    if item.how == "AUTO" then GameTooltip:AddLine("Theirs by soft reserve, without a roll.", 0.7, 0.7, 0.7, true) end
    GameTooltip:Show()
end

local function Tip(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:AddLine(title)
    GameTooltip:AddLine(text, 1, 1, 1, true)
    GameTooltip:Show()
end

local function HideTip() GameTooltip:Hide() end

local function Cell(row, x, width, align)
    local text = UI.Text(row)
    text:SetPoint("LEFT", x, 0)
    text:SetWidth(width)
    text:SetJustifyH(align or "LEFT")
    return text
end

local function CreateRaiderRow(list)
    local row = CreateFrame("Button", nil, list)
    row.name = Cell(row, 6, 134)
    row.cells = {}
    for i, c in ipairs(COLUMNS) do row.cells[i] = Cell(row, c.x, c.width, "RIGHT") end
    row.hl = row:CreateTexture(nil, "HIGHLIGHT")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.08)
    row:SetScript("OnClick", function(self)
        picked = self.data.name or EVERYONE
        UI.Main:Refresh()
    end)
    return row
end

local function UpdateRaiderRow(row, p)
    row.data = p
    local name = p.name and p.name .. (p.you and " |cff40ff40(you)|r" or "") or "|cffffd100Everyone|r"
    row.name:SetText(p == view.shown and "|cffffffff> |r" .. name or name)
    for i, c in ipairs(COLUMNS) do row.cells[i]:SetText(Colored(p[c.key], p[c.luck])) end
end

local function CreateItemRow(list)
    local row = CreateFrame("Frame", nil, list)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self) RollsTip(self, self.data.item) end)
    row:SetScript("OnLeave", HideTip)
    row.item = UI.ItemCell(row, ROW)
    row.item:SetPoint("LEFT", 2, 0)
    row.item:SetWidth(194)
    row.roll = Cell(row, 200, 58)
    row.winner = Cell(row, 262, 110)
    row.with = Cell(row, 376, 58)
    return row
end

local function UpdateItemRow(row, r)
    local item = r.item
    local nobody = item.how == "DE"
    row.data = r
    row.item:SetItem(item.itemID)
    row.roll:SetText(r.text)
    row.winner:SetText(nobody and "|cff9d9d9ddisenchanted|r" or Colored(item.winner, r.won and "good"))
    row.with:SetText(nobody and "" or RollText(RollOf(item, item.winner)))
end

local function Heading(text, x, y, width)
    local fs = UI.Text(view, "KorkronLootFontNormalSmall")
    fs:SetPoint("TOPLEFT", x, y)
    if width then
        fs:SetWidth(width)
        fs:SetJustifyH("RIGHT")
    end
    fs:SetText(text)
end

local function CreateBar(i, kind)
    local bar = CreateFrame("Frame", nil, view)
    bar:SetPoint("TOPLEFT", RIGHT_X, BARS_Y - (i - 1) * BAR_ROW)
    bar:SetSize(BAR_X + BAR_WIDTH + 96, BAR_ROW)
    bar:EnableMouse(true)
    bar:SetScript("OnEnter", function(self) Tip(self, LABELS[kind], MEANS[kind]) end)
    bar:SetScript("OnLeave", HideTip)
    Cell(bar, 0, BAR_X):SetText(LABELS[kind])
    bar.fill = bar:CreateTexture(nil, "ARTWORK")
    bar.fill:SetPoint("LEFT", BAR_X, 0)
    bar.fill:SetHeight(8)
    local color = kind == "PASS" and Style.COLOR.muted or Style.COLOR.gold
    bar.fill:SetColorTexture(color[1], color[2], color[3], 1)
    bar.count = UI.Text(bar)
    bar.won = Cell(bar, BAR_X + BAR_WIDTH + 46, 50, "RIGHT")
    return bar
end

local function CreateLuckLine(y, title, means)
    local line = CreateFrame("Frame", nil, view)
    line:SetPoint("TOPLEFT", RIGHT_X, y)
    line:SetSize(BAR_X + BAR_WIDTH + 96, 14)
    line:EnableMouse(true)
    line:SetScript("OnEnter", function(self) if view.shown.name then Tip(self, title, means) end end)
    line:SetScript("OnLeave", HideTip)
    line.text = UI.Text(line)
    line.text:SetAllPoints()
    return line.text
end

local function BuildDetails()
    view.who = UI.Text(view, "KorkronLootFontHighlightLarge")
    view.who:SetPoint("TOPLEFT", RIGHT_X, HEAD_Y)
    view.sentence = UI.Text(view, "KorkronLootFontHighlight")
    view.sentence:SetPoint("TOPLEFT", RIGHT_X, -50)
    view.rollLuck = CreateLuckLine(-70, "Roll luck", ROLL_LUCK)
    view.dropLuck = CreateLuckLine(-85, "Drop luck", DROP_LUCK)
    Heading("Times", RIGHT_X + BAR_X, BARS_Y + 13)
    Heading("Won", RIGHT_X + BAR_X + BAR_WIDTH + 46, BARS_Y + 13, 50)
    view.bars = {}
    for i, kind in ipairs(RollStats.KINDS) do view.bars[kind] = CreateBar(i, kind) end
    Heading("Item", RIGHT_X + 4, ITEMS_Y + 14)
    Heading("Roll", RIGHT_X + 200, ITEMS_Y + 14)
    Heading("Went to", RIGHT_X + 262, ITEMS_Y + 14)
    Heading("With", RIGHT_X + 376, ITEMS_Y + 14)
    itemList = UI.CreateList(view, "KorkronLootRollStatsItems", ROW, CreateItemRow, UpdateItemRow)
    itemList:SetPoint("TOPLEFT", RIGHT_X, ITEMS_Y)
    itemList:SetPoint("BOTTOMRIGHT", 0, 18)
end

function View.Build(panel)
    view = CreateFrame("Frame", nil, panel)
    view:SetAllPoints()
    Heading("Raider", 6, HEAD_Y)
    for _, c in ipairs(COLUMNS) do Heading(c.label or LABELS[c.key], c.x, HEAD_Y, c.width) end
    raiderList = UI.CreateList(view, "KorkronLootRollStatsRaiders", ROW, CreateRaiderRow, UpdateRaiderRow)
    raiderList:SetPoint("TOPLEFT", 0, LIST_Y)
    raiderList:SetPoint("BOTTOMLEFT", 0, 18)
    raiderList:SetWidth(440)
    BuildDetails()
end

function View.SetShown(shown)
    view:SetShown(shown)
end

local function RefreshBars(p)
    local most = 1
    for _, kind in ipairs(RollStats.KINDS) do most = math.max(most, p[kind]) end
    for kind, bar in pairs(view.bars) do
        local width = BAR_WIDTH * p[kind] / most
        bar.fill:SetWidth(math.max(1, width))
        bar.fill:SetShown(width > 0)
        bar.count:SetPoint("LEFT", BAR_X + width + (width > 0 and 5 or 0), 0)
        bar.count:SetText(p[kind])
        bar.won:SetText(kind == "PASS" and "" or p.won[kind])
    end
end

local function ShowEveryone(p, items)
    local main, off, rolledOn = p.SR + p.MS, p.SROS + p.OS, 0
    local percent = 100 / math.max(1, p.rolled)
    for _, item in ipairs(items) do
        if #SplitRolls(item) > 0 then rolledOn = rolledOn + 1 end
    end
    view.who:SetText("Everyone")
    view.sentence:SetText(Plural(p.rolled, "roll") .. " on " .. Plural(rolledOn, "item") .. ".")
    view.rollLuck:SetText(string.format("Main Spec: %s (%.0f%%)", Plural(main, "roll"), main * percent))
    view.dropLuck:SetText(string.format("Off Spec: %s (%.0f%%)", Plural(off, "roll"), off * percent))
end

local function ShowRaider(p)
    view.who:SetText(p.name)
    view.sentence:SetText((p.you and "You have rolled " or "Rolled ") .. Plural(p.rolled, "time") .. " and won " .. Plural(p.wins, "time")
        .. (p.given > 0 and ", and got " .. Plural(p.given, "item") .. " without a roll." or "."))
    view.rollLuck:SetText("Roll luck: " .. (p.rollLuck
        and string.format("%s (won %d of %d, a fair share is %.1f)", Colored(p.rollLuck, p.rollLuck), p.tryWins, p.tries, p.fair) or "too few rolls to say yet"))
    view.dropLuck:SetText("Drop luck: " .. (p.dropLuck
        and string.format("%s (needed %d of %d drops, the average is %.1f)", Colored(p.dropLuck, p.dropLuck), p.need, p.drops, p.average) or "too few drops to say yet"))
end

local function ItemRows(items, name, NameOf)
    local rows = {}
    for _, item in ipairs(items) do
        if not name then
            local count = #SplitRolls(item)
            rows[#rows + 1] = { item = item, text = count > 0 and Plural(count, "roll") or NO_ROLL }
        else
            local r = RollOf(item, name, NameOf)
            local won = item.how ~= "DE" and NameOf(item.winner) == name
            if won or r and r.kind ~= "PASS" then rows[#rows + 1] = { item = item, text = RollText(r), won = won } end
        end
    end
    return rows
end

local function Named(items, query)
    local found = {}
    for _, item in ipairs(items) do
        local name = KL.ItemInfo(item.itemID) or KL.db.items.names[item.itemID]
        if name and string.find(string.lower(name), query, 1, true) then found[#found + 1] = item end
    end
    return found
end

function View.Refresh(items, query, byMain)
    local mains = {}
    local function NameOf(name) return byMain and KL.Ledger.MainOf(name, mains) or name end
    local everyone, raiders = RollStats.Collect(items, NameOf)
    local found = query ~= "" and Named(items, query) or {}
    local me, wanted = NameOf(KL.PlayerName()), picked and NameOf(picked)
    local rows = { everyone }
    view.shown = everyone
    for _, p in ipairs(raiders) do
        p.you = KL.SameName(p.name, me)
        if p.name == wanted or p.you and not picked then view.shown = p end
        if string.find(string.lower(p.name), query, 1, true) or #ItemRows(found, p.name, NameOf) > 0 then rows[#rows + 1] = p end
    end
    raiderList:SetItems(rows)
    if view.shown == everyone then ShowEveryone(everyone, items) else ShowRaider(view.shown) end
    RefreshBars(view.shown)
    itemList:SetItems(ItemRows(#found > 0 and found or items, view.shown.name, NameOf))
    return #items == 0 and "No rolls to show. Every roll on a blue or better item handed out in a loot run is kept here."
        or "Won in red: poor roll luck, in green: good.  SR Need and MS in red: poor drop luck, in green: good."
end
