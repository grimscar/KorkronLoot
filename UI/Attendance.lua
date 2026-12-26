local _, KL = ...

local UI, Style = KL.UI, KL.Style
local Attendance = KL.Attendance
local View = {}
UI.Attendance = View

local ROW = 22
local DETAIL_X = 292
local BAR_X, BAR_W = 184, 200
local VIEWS = { { label = "Overall", value = "overall", width = 70 }, { label = "Raid by raid", value = "runs", width = 100 } }

local state = { view = "overall", selected = nil }
local runsView, runList, peopleList

local function Refresh()
    UI.Main:Refresh()
end

function View.Duration(secs)
    local minutes = math.floor((secs or 0) / 60 + 0.5)
    if minutes < 60 then return minutes .. "m" end
    return string.format("%dh %02dm", math.floor(minutes / 60), minutes % 60)
end

local function CountsMark(rec)
    if rec.counts == true then return "|cff40ff40Counts|r" end
    if rec.counts == false then return "|cff9d9d9dExtra|r" end
    return "|cffffd100Not decided|r"
end

local function CountsLine(rec)
    local by = rec.cby and (" |cff9d9d9d(set by " .. rec.cby .. ")|r") or ""
    if rec.counts == true then return "|cff40ff40Counts for raid attendance|r" .. by end
    if rec.counts == false then return "|cff9d9d9dDoesn't count: an extra run that counts against nobody|r" .. by end
    return "|cffffd100Not decided yet.|r It doesn't count until the loot master or the Guild Master decides."
end

local function Selected(runs)
    for _, rec in ipairs(runs) do
        if Attendance.Key(rec) == state.selected then return rec end
    end
    return runs[1]
end

local function CreateRunRow(list)
    local row = CreateFrame("Button", nil, list)
    row.when = UI.Text(row)
    row.when:SetPoint("LEFT", 6, 0)
    row.when:SetWidth(62)
    row.zone = UI.Text(row)
    row.zone:SetPoint("LEFT", 70, 0)
    row.zone:SetWidth(120)
    row.mark = UI.Text(row)
    row.mark:SetPoint("RIGHT", -6, 0)
    row.mark:SetJustifyH("RIGHT")
    row.hl = row:CreateTexture(nil, "HIGHLIGHT")
    row.hl:SetAllPoints()
    row.hl:SetColorTexture(1, 1, 1, 0.08)
    row:SetScript("OnClick", function(self)
        state.selected = Attendance.Key(self.data)
        Refresh()
    end)
    return row
end

local function UpdateRunRow(row, rec)
    row.data = rec
    local when = date("%b %d", rec.id)
    row.when:SetText(Attendance.Key(rec) == state.selected and ("|cffffffff> |r" .. when) or when)
    row.zone:SetText(rec.zone or "?")
    row.mark:SetText(CountsMark(rec))
end

local function CreatePersonRow(list)
    local row = CreateFrame("Frame", nil, list)
    row.name = UI.Text(row)
    row.name:SetPoint("LEFT", 6, 0)
    row.bar = row:CreateTexture(nil, "ARTWORK")
    row.bar:SetPoint("LEFT", BAR_X, 0)
    row.bar:SetHeight(8)
    row.time = UI.Text(row)
    row.note = UI.Text(row)
    row.note:SetPoint("LEFT", BAR_X + BAR_W + 74, 0)
    row.note:SetPoint("RIGHT", -4, 0)
    return row
end

local function UpdatePersonRow(row, r)
    row.name:SetWidth(r.heading and BAR_X + BAR_W or BAR_X - 10)
    row.bar:SetShown(r.heading == nil)
    if r.heading then
        row.name:SetText("|cffffd100" .. r.heading .. "|r")
        row.time:SetText("")
        row.note:SetText("")
        return
    end
    local width, color = math.max(1, BAR_W * r.share), r.bosses and Style.COLOR.gold or Style.COLOR.muted
    row.bar:SetWidth(width)
    row.bar:SetColorTexture(color[1], color[2], color[3], 1)
    row.name:SetText(KL.ColorName(r.name, r.class) .. (r.guest and " |cff9d9d9d(guest)|r" or ""))
    row.time:SetPoint("LEFT", BAR_X + width + 6, 0)
    row.time:SetText(View.Duration(r.secs))
    row.note:SetText(r.bosses and r.bosses > 0 and string.format("|cffaaaaaa%d of %d bosses|r", r.kills, r.bosses) or "")
end

local function BySecs(a, b)
    if a.secs ~= b.secs then return a.secs > b.secs end
    return a.name < b.name
end

local function PeopleRows(rec)
    local inRaid, online, anyGuild = {}, {}, false
    for _, p in pairs(rec.people) do
        if p.g then anyGuild = true end
    end
    for name, p in pairs(rec.people) do
        inRaid[#inRaid + 1] = { name = name, class = p.c, secs = p.s, kills = p.k, bosses = #rec.bosses, guest = anyGuild and not p.g }
    end
    for name, secs in pairs(rec.online) do online[#online + 1] = { name = name, secs = secs } end
    table.sort(inRaid, BySecs)
    table.sort(online, BySecs)
    local longest = math.max(1, inRaid[1] and inRaid[1].secs or 0, online[1] and online[1].secs or 0)
    local rows = { { heading = string.format("In the raid (%d)", #inRaid) } }
    for _, r in ipairs(inRaid) do rows[#rows + 1] = r end
    if #online > 0 then
        rows[#rows + 1] = { heading = string.format("Online in the guild, not in the raid (%d)", #online) }
        for _, r in ipairs(online) do rows[#rows + 1] = r end
    end
    for _, r in ipairs(rows) do r.share = (r.secs or 0) / longest end
    return rows
end

local function InfoLine(rec)
    local started = date("%b %d, %H:%M", rec.id)
    local length = rec.ended and (" - " .. date("%H:%M", rec.ended) .. " (" .. View.Duration(rec.ended - rec.id) .. ")") or ", still running"
    return started .. length .. "  |  Loot master: " .. rec.ml
end

local function BossLine(rec)
    if #rec.bosses == 0 then return "|cff9d9d9dNo boss kills recorded.|r" end
    local names = {}
    for i, b in ipairs(rec.bosses) do names[i] = b.n ~= "" and b.n or "a boss" end
    return "Bosses killed: " .. table.concat(names, ", ")
end

local function BuildRuns(panel)
    runList = UI.CreateList(panel, "KorkronLootAttendanceRuns", ROW, CreateRunRow, UpdateRunRow)
    runList:SetPoint("TOPLEFT", 0, 0)
    runList:SetPoint("BOTTOMLEFT", 0, 18)
    runList:SetWidth(DETAIL_X - 12)

    panel.title = UI.Text(panel, "KorkronLootFontNormal")
    panel.title:SetPoint("TOPLEFT", DETAIL_X, 0)
    panel.title:SetPoint("RIGHT", -230, 0)
    panel.info = UI.Text(panel)
    panel.info:SetPoint("TOPLEFT", DETAIL_X, -18)
    panel.info:SetPoint("RIGHT", -4, 0)
    panel.counts = UI.Text(panel)
    panel.counts:SetPoint("TOPLEFT", DETAIL_X, -34)
    panel.counts:SetPoint("RIGHT", -4, 0)
    panel.bosses = UI.Text(panel)
    panel.bosses:SetPoint("TOPLEFT", DETAIL_X, -50)
    panel.bosses:SetPoint("RIGHT", -4, 0)

    panel.extra = UI.Button(panel, "Doesn't count", 110, function()
        Attendance.SetCounts(Selected(Attendance.Runs()), false)
    end, "An extra run: it never counts for or against anyone's attendance.")
    panel.extra:SetPoint("TOPRIGHT", 0, 2)
    panel.counted = UI.Button(panel, "Counts", 110, function()
        Attendance.SetCounts(Selected(Attendance.Runs()), true)
    end, "A run the guild counts: it makes up the monthly raid attendance on Kor'kron Roster's Raider Cards.")
    panel.counted:SetPoint("RIGHT", panel.extra, "LEFT", -4, 0)

    peopleList = UI.CreateList(panel, "KorkronLootAttendancePeople", ROW, CreatePersonRow, UpdatePersonRow)
    peopleList:SetPoint("TOPLEFT", DETAIL_X, -72)
    peopleList:SetPoint("BOTTOMRIGHT", 0, 18)
end

function View.Build(panel)
    panel.views = UI.CreateSwitch(panel, VIEWS, state, "view")
    panel.views:SetPoint("TOPLEFT")
    UI.AttendanceCharts.Build(panel)
    runsView = CreateFrame("Frame", nil, panel)
    runsView:SetPoint("TOPLEFT", 0, -30)
    runsView:SetPoint("BOTTOMRIGHT")
    BuildRuns(runsView)

    panel.empty = UI.Text(panel, "KorkronLootFontDisable", true)
    panel.empty:SetPoint("CENTER")
    panel.empty:SetWidth(460)
    panel.empty:SetJustifyH("CENTER")
    panel.empty:SetText("No runs recorded yet.\nWhile soft reserves run in a raid group, the loot master's Kor'kron Loot records who's in the raid, for how long, and the bosses they were there for.")

    panel.caption = UI.Text(panel, "KorkronLootFontDisableSmall")
    panel.caption:SetPoint("BOTTOMLEFT", 4, 2)
end

local function RefreshRuns(panel, runs)
    local rec = Selected(runs)
    state.selected = Attendance.Key(rec)
    runList:SetItems(runs)
    local canChange = Attendance.CanChange(rec)
    panel.counted:SetShown(canChange)
    panel.extra:SetShown(canChange)
    Style.SetButtonKind(panel.counted, rec.counts == true)
    Style.SetButtonKind(panel.extra, rec.counts == false)
    panel.title:SetText(rec.zone or "Raid")
    panel.info:SetText(InfoLine(rec))
    panel.counts:SetText(CountsLine(rec))
    panel.bosses:SetText(BossLine(rec))
    peopleList:SetItems(PeopleRows(rec))
    return string.format("%d runs recorded%s", #runs, KL.db.settings.shareLedger and ", shared with the guild" or " (sharing is off in Settings)")
end

function View.Refresh(panel)
    local runs = Attendance.Runs()
    local any, overall = #runs > 0, state.view == "overall"
    panel.views:Refresh()
    panel.empty:SetShown(not any)
    UI.AttendanceCharts.SetShown(any and overall)
    runsView:SetShown(any and not overall)
    panel.caption:SetShown(any)
    if any then panel.caption:SetText(overall and UI.AttendanceCharts.Refresh(runs) or RefreshRuns(runsView, runs)) end
end

StaticPopupDialogs["KORKRON_LOOT_ATTENDANCE"] = {
    text = "Count this run for raid attendance?\n\nPick \"Doesn't count\" for an extra run, so it never counts against anyone. You can change it later on the Attendance tab.",
    button1 = "Counts", button2 = "Doesn't count",
    OnAccept = function(_, key) KL.Safe(Attendance.SetCounts, Attendance.Get(key), true) end,
    OnCancel = function(_, key, reason)
        if reason == "clicked" then KL.Safe(Attendance.SetCounts, Attendance.Get(key), false) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = false, preferredIndex = 3,
}

KL:On("ATTENDANCE_ASK", function(key)
    StaticPopup_Show("KORKRON_LOOT_ATTENDANCE", nil, nil, key)
end)
