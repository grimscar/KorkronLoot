local _, KL = ...

local UI, Style, AttendanceStats = KL.UI, KL.Style, KL.AttendanceStats
local View = {}
UI.AttendanceCharts = View

local COLORS = { HYJAL = { 0.106, 0.686, 0.478 }, ONYXIA = { 0.922, 0.408, 0.204 }, BARROW = { 0.224, 0.529, 0.898 } }
local INK = { 0.07, 0.06, 0.055 }
local COUNTS = {
    { label = "All raids", width = 76, tooltip = "Every raid night, whether it counts for attendance or not." },
    { label = "Counts", value = true, width = 66, tooltip = "Only the raids that count for attendance." },
    { label = "Doesn't count", value = false, width = 104, tooltip = "Only the extra raids: marked Doesn't count, or not decided yet." },
}
local SWITCH_X, CHARTS_Y, ROW, MARK_H = 190, -30, 22, 14
local TILE_W, TILE_H, TILE_GAP = 208, 42, 8
local BAR_X, BAR_W, BAR_STEP, BAR_GAP, TOTAL_X = 156, 232, 24, 2, 394
local GRID_X, GRID_W, MAX_PITCH, MIN_PITCH, MAX_MARK = 448, 432, 40, 18, 24
local COLUMN_Y, COLUMN_H, COLUMN_FOOT, DATE_W = -46, 48, 14, 36
local HEAD_Y, LIST_Y = -128, -142

Style.Font(CreateFont("KorkronLootFontNumber"), "bold", 26, Style.COLOR.pale)

local state = {}
local view, raiderList

local function Plural(n, word)
    return n .. " " .. word .. (n == 1 and "" or "s")
end

local function HideTip() GameTooltip:Hide() end

local function Fill(parent, color)
    local tex = parent:CreateTexture(nil, "ARTWORK")
    tex:SetColorTexture(color[1], color[2], color[3], 1)
    return tex
end

local function Label(parent, x, y, font)
    local text = UI.Text(parent, font)
    text:SetPoint("TOPLEFT", x, y)
    return text
end

local function CreateTile(slot, color, title)
    local tile = CreateFrame("Frame", nil, view)
    tile:SetPoint("TOPLEFT", slot % 2 * (TILE_W + TILE_GAP), CHARTS_Y - math.floor(slot / 2) * (TILE_H + TILE_GAP))
    tile:SetSize(TILE_W, TILE_H)
    local back = tile:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.35)
    local strip = Fill(tile, color)
    strip:SetPoint("TOPLEFT")
    strip:SetPoint("BOTTOMLEFT")
    strip:SetWidth(5)
    tile.number = UI.Text(tile, "KorkronLootFontNumber")
    tile.number:SetPoint("LEFT", 7, 0)
    tile.number:SetWidth(46)
    tile.number:SetJustifyH("CENTER")
    Label(tile, 56, -5, "KorkronLootFontNormal"):SetText(title)
    tile.text = Label(tile, 56, -23)
    return tile
end

local function NightTip(column)
    local night = column.night
    GameTooltip:SetOwner(column, "ANCHOR_TOP")
    GameTooltip:AddLine(night.raid.name)
    GameTooltip:AddLine(date("%b %d, %Y", night.start) .. ": " .. Plural(night.size, "raider") .. " from the guild", 1, 1, 1)
    GameTooltip:AddLine(#night.bosses > 0 and "Bosses killed: " .. table.concat(night.bosses, ", ") or "No boss kills recorded.", 1, 1, 1, true)
    GameTooltip:AddLine(night.counts and "Counts for attendance." or night.counts == false and "Doesn't count for attendance."
        or "Not decided yet whether it counts.", 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function CreateColumn()
    local column = CreateFrame("Frame", nil, view)
    column:SetHeight(COLUMN_Y - HEAD_Y - 4)
    column:EnableMouse(true)
    column:SetScript("OnEnter", NightTip)
    column:SetScript("OnLeave", HideTip)
    column.bar = column:CreateTexture(nil, "ARTWORK")
    column.bar:SetPoint("BOTTOMLEFT", 0, COLUMN_FOOT)
    column.count = UI.Text(column)
    column.count:SetPoint("BOTTOM", column.bar, "TOP", 0, 1)
    column.date = UI.Text(column, "KorkronLootFontDisableSmall")
    column.date:SetPoint("TOP", column.bar, "BOTTOM", 0, -2)
    return column
end

local function RaiderTip(row)
    local r = row.data
    GameTooltip:SetOwner(row, "ANCHOR_NONE")
    GameTooltip:SetPoint("BOTTOMLEFT", row.total, "TOPRIGHT", 8, 0)
    GameTooltip:AddLine(KL.ColorName(r.name, r.class))
    for _, raid in ipairs(AttendanceStats.RAIDS) do
        local held = view.raids[raid.key].nights
        if held > 0 then GameTooltip:AddDoubleLine(raid.name, (r[raid.key] or 0) .. " of " .. held, 1, 1, 1, 1, 1, 1) end
    end
    GameTooltip:AddLine("Last raid: " .. date("%b %d, %Y", r.last), 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

local function CreateRow(list)
    local row = CreateFrame("Frame", nil, list)
    row:EnableMouse(true)
    row:SetScript("OnEnter", RaiderTip)
    row:SetScript("OnLeave", HideTip)
    row.name = UI.Text(row)
    row.name:SetPoint("LEFT", 6, 0)
    row.name:SetWidth(BAR_X - 12)
    row.total = UI.Text(row, "KorkronLootFontNormal")
    row.total:SetPoint("LEFT", TOTAL_X, 0)
    row.total:SetWidth(28)
    row.total:SetJustifyH("RIGHT")
    row.parts, row.marks = {}, {}
    for i, raid in ipairs(AttendanceStats.RAIDS) do
        local part = Fill(row, COLORS[raid.key])
        part:SetHeight(MARK_H)
        part.count = UI.Text(row, "KorkronLootFontNormal")
        part.count:SetPoint("CENTER", part)
        part.count:SetTextColor(INK[1], INK[2], INK[3])
        row.parts[i] = part
    end
    return row
end

local function UpdateBar(row, r)
    local x, step = BAR_X, math.min(BAR_STEP, BAR_W / view.most)
    for i, raid in ipairs(AttendanceStats.RAIDS) do
        local part, count = row.parts[i], r[raid.key] or 0
        local width = math.max(1, count * step - BAR_GAP)
        part:SetShown(count > 0)
        part:SetPoint("LEFT", x, 0)
        part:SetWidth(width)
        part.count:SetText(count > 0 and width >= 8 * #tostring(count) and count or "")
        x = x + count * step
    end
end

local function UpdateRow(row, r)
    row.data = r
    row.name:SetText(KL.ColorName(r.name, r.class) .. (KL.IsMe(r.name) and " |cff40ff40(you)|r" or ""))
    row.total:SetText(r.total)
    UpdateBar(row, r)
    for i, night in ipairs(view.nights) do
        local mark, color = row.marks[i] or row:CreateTexture(nil, "ARTWORK"), COLORS[night.raid.key]
        row.marks[i] = mark
        mark:SetPoint("LEFT", GRID_X + (i - 1) * view.pitch, 0)
        mark:SetSize(view.mark, MARK_H)
        if night.people[r.name] then mark:SetColorTexture(color[1], color[2], color[3], 1) else mark:SetColorTexture(1, 1, 1, 0.05) end
        mark:Show()
    end
    for i = #view.nights + 1, #row.marks do row.marks[i]:Hide() end
end

function View.Build(panel)
    view = CreateFrame("Frame", nil, panel)
    view:SetAllPoints()
    view.switch = UI.CreateSwitch(view, COUNTS, state, "counts")
    view.switch:SetPoint("TOPLEFT", SWITCH_X, 0)
    view.period = UI.PeriodButton(view, 3)
    view.period:SetPoint("LEFT", view.switch, "RIGHT", 12, 0)

    view.you = CreateTile(0, Style.COLOR.gold, "You")
    view.tiles, view.columns = {}, {}
    for i, raid in ipairs(AttendanceStats.RAIDS) do view.tiles[raid.key] = CreateTile(i, COLORS[raid.key], raid.name) end
    view.chart = Label(view, GRID_X, CHARTS_Y, "KorkronLootFontNormal")

    Label(view, 6, HEAD_Y, "KorkronLootFontDisableSmall"):SetText("Raider")
    Label(view, BAR_X, HEAD_Y, "KorkronLootFontDisableSmall"):SetText("Raids they were part of")
    Label(view, TOTAL_X + 14, HEAD_Y, "KorkronLootFontDisableSmall"):SetText("All")
    raiderList = UI.CreateList(view, "KorkronLootAttendanceRaiders", ROW, CreateRow, UpdateRow)
    raiderList:SetPoint("TOPLEFT", 0, LIST_Y)
    raiderList:SetPoint("BOTTOMRIGHT", 0, 18)
    view.empty = UI.Text(view, "KorkronLootFontDisable")
    view.empty:SetPoint("CENTER", raiderList)
    view.empty:SetText("No raid nights here yet.")
end

function View.SetShown(shown)
    view:SetShown(shown)
end

local function RefreshTiles(stats)
    local you = 0
    for _, r in ipairs(stats.raiders) do
        if KL.IsMe(r.name) then you = r.total end
    end
    view.you.number:SetText(you)
    view.you.text:SetText("were at " .. you .. " of " .. Plural(#stats.nights, "raid"))
    for key, tile in pairs(view.tiles) do
        local raid = stats.raids[key]
        tile.number:SetText(raid.nights)
        tile.text:SetText(raid.nights > 0
            and string.format("about %.0f raiders, %s", raid.raiders / raid.nights, Plural(raid.kills, "boss kill")) or "no raids here yet")
    end
end

local function RefreshColumns(nights)
    local first = math.max(0, #nights - math.floor(GRID_W / MIN_PITCH))
    local highest = 1
    view.nights = {}
    for i = first + 1, #nights do
        view.nights[i - first] = nights[i]
        highest = math.max(highest, nights[i].size)
    end
    view.pitch = math.min(MAX_PITCH, GRID_W / math.max(1, #view.nights))
    view.mark = math.min(MAX_MARK, view.pitch - 4)
    view.chart:SetText(first > 0 and string.format("Guild raiders per raid night, the last %d", #view.nights) or "Guild raiders per raid night")
    local every = math.ceil(DATE_W / view.pitch)
    for i, night in ipairs(view.nights) do
        local column, color = view.columns[i] or CreateColumn(), COLORS[night.raid.key]
        view.columns[i], column.night = column, night
        column:SetPoint("TOPLEFT", GRID_X + (i - 1) * view.pitch, COLUMN_Y)
        column:SetWidth(view.pitch)
        column.bar:SetSize(view.mark, COLUMN_H * night.size / highest)
        column.bar:SetColorTexture(color[1], color[2], color[3], 1)
        column.count:SetText(night.size)
        column.date:SetText((#view.nights - i) % every > 0 and "" or (night.counts and "|cffe3c27a%s|r" or "%s"):format(date("%b %d", night.start)))
        column:Show()
    end
    for i = #view.nights + 1, #view.columns do view.columns[i]:Hide() end
end

function View.Refresh(runs)
    local stats = AttendanceStats.Collect(runs, view.period:Since(), state.counts)
    view.switch:Refresh()
    view.raids, view.most = stats.raids, stats.raiders[1] and stats.raiders[1].total or 1
    RefreshTiles(stats)
    RefreshColumns(stats.nights)
    raiderList:SetItems(stats.raiders)
    view.empty:SetShown(#stats.nights == 0)
    return string.format("%s, %s from the guild. A gold date counts for attendance.%s", Plural(#stats.nights, "raid night"), Plural(#stats.raiders, "raider"),
        stats.left > 0 and string.format(" Left out: %s (too few guild members, left open too long, or another raid).", Plural(stats.left, "run")) or "")
end
