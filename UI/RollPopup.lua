local _, KL = ...

local UI, Style = KL.UI, KL.Style
local RollPopup = {}
UI.RollPopup = RollPopup

local Rolls = KL.Rolls

local MAX_WINDOWS = 6
local HEIGHT, GAP = 120, 4
local TOP = Style.TOP
local windows = {}
local anchor
local seen = {}

local function Anchor()
    if anchor then return anchor end
    anchor = CreateFrame("Frame", "KorkronLootRollAnchor", UIParent)
    anchor:SetSize(330, 1)
    anchor:SetPoint("TOP", 0, -140)
    anchor:SetMovable(true)
    anchor:SetClampedToScreen(true)
    return anchor
end

local function Build(i)
    local frame = CreateFrame("Frame", "KorkronLootRollPopup" .. i, UIParent)
    frame:SetSize(330, HEIGHT)
    frame:SetPoint("TOP", Anchor(), "TOP", 0, -(i - 1) * (HEIGHT + GAP))
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function() Anchor():StartMoving() end)
    frame:SetScript("OnDragStop", function() Anchor():StopMovingOrSizing() end)
    frame:Hide()
    UI.MakePopup(frame)
    Style.Window(frame, "")
    frame.closeButton:SetScript("OnClick", function() Rolls.Pass(frame.ask) end)

    frame.item = UI.ItemCell(frame, 30)
    frame.item:SetPoint("TOPLEFT", 14, TOP)
    frame.item:SetPoint("RIGHT", -60, 0)

    frame.timer = UI.Text(frame, "KorkronLootFontNormalLarge")
    frame.timer:SetPoint("TOPRIGHT", -18, TOP - 6)

    frame.kind = UI.Text(frame, "KorkronLootFontHighlightSmall")
    frame.kind:SetPoint("TOPLEFT", 18, TOP - 32)
    frame.kind:SetPoint("RIGHT", -16, 0)

    frame.ms = UI.Button(frame, "Main Spec", 96, function() Rolls.DoRoll("MS", frame.ask) end)
    frame.os = UI.Button(frame, "Off Spec", 96, function() Rolls.DoRoll("OS", frame.ask) end)
    frame.sr = UI.Button(frame, "Roll", 96, function() Rolls.DoRoll("MS", frame.ask) end)
    Style.SetButtonKind(frame.sr, true)
    frame.pass = UI.Button(frame, PASS or "Pass", 80, function() Rolls.Pass(frame.ask) end)
    frame.pass:SetPoint("BOTTOMRIGHT", -14, 10)
    frame.os:SetPoint("RIGHT", frame.pass, "LEFT", -4, 0)
    frame.ms:SetPoint("RIGHT", frame.os, "LEFT", -4, 0)
    frame.sr:SetPoint("RIGHT", frame.pass, "LEFT", -4, 0)

    local elapsed = 0
    frame:SetScript("OnUpdate", function(self, e)
        elapsed = elapsed + e
        if elapsed < 0.25 or not self.ask then return end
        elapsed = 0
        local left = Rolls.Remaining(self.ask)
        self.timer:SetText(left .. "s")
        if left <= 0 then Rolls.Pass(self.ask) end
    end)
    windows[i] = frame
    return frame
end

local function Fill(frame, ask)
    frame.ask = ask
    frame.item:SetItem(ask.itemID)
    local isSR = ask.kind == "SR"
    local green = ask.kind == "NG"
    local tieBreak = #ask.names > 0 and not isSR
    if isSR then
        local s = KL.DB:Session()
        local count = s and KL.Rules.ReserveCount(s, KL.PlayerName(), ask.itemID) or 0
        local spec = count > 0 and KL.Rules.IsOffSpec(s.reserves[KL.PlayerName()], ask.itemID) and " for Off Spec" or ""
        frame.title:SetText("Soft Reserve Roll")
        frame.kind:SetText(count >= 2 and string.format("You reserved this twice%s: |cffffd100+%d|r on your roll.", spec, s.bonus)
            or string.format("You soft reserved this item%s.", spec))
    else
        local title = green and ("Need or Greed" .. (ask.tag and (" #" .. ask.tag) or "")) or "Main Spec / Off Spec"
        frame.title:SetText(tieBreak and ("Tie-break: " .. title) or title)
        frame.kind:SetText(tieBreak and "You tied. Roll again with the same choice."
            or (green and "Need beats Greed. Pass if you don't want it." or "Main Spec beats Off Spec. Pass if you can't use it."))
    end
    frame.ms:SetText(green and "Need" or "Main Spec")
    frame.os:SetText(green and "Greed" or "Off Spec")
    if green or ask.mode == "A" then
        frame.kind:SetText(frame.kind:GetText() .. " |cff9d9d9d(the loot master's addon rolls for you)|r")
    end
    frame.sr:SetShown(isSR)
    frame.ms:SetShown(not isSR and ask.tier ~= "OS")
    frame.os:SetShown(not isSR and ask.tier ~= "MS")
    frame.timer:SetText(Rolls.Remaining(ask) .. "s")
    frame:Show()
end

function RollPopup:Update()
    local asks = Rolls.Asks()
    local fresh = false
    for i = 1, math.max(#windows, math.min(#asks, MAX_WINDOWS)) do
        local ask = asks[i]
        if ask and i <= MAX_WINDOWS then
            Fill(windows[i] or Build(i), ask)
            if not seen[ask.id] then
                seen[ask.id] = true
                fresh = true
            end
        elseif windows[i] then
            windows[i].ask = nil
            windows[i]:Hide()
        end
    end
    if fresh and PlaySound and SOUNDKIT and SOUNDKIT.READY_CHECK then PlaySound(SOUNDKIT.READY_CHECK) end
end

KL:On("INCOMING_ROLL", function() RollPopup:Update() end)
