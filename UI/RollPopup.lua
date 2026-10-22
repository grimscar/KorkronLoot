-- Kor'kron Loot: roll windows. One small window per roll you can join, stacked down the screen:
-- the blue roll (soft reserve or Main Spec/Off Spec) and any number of green Need/Greed rolls.
-- Drag the top window to move the stack.
local _, KL = ...

local UI = KL.UI
local RollPopup = {}
UI.RollPopup = RollPopup

local Rolls = KL.Rolls

local MAX_WINDOWS = 6
local HEIGHT, GAP = 112, 4
local windows = {}
local anchor
local seen = {} -- roll IDs we already played the sound for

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
    local frame = CreateFrame("Frame", "KorkronLootRollPopup" .. i, UIParent, "BasicFrameTemplateWithInset")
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
    -- the template's close button passes on this roll
    local close = frame.CloseButton or _G[frame:GetName() .. "CloseButton"]
    if type(close) == "table" and close.SetScript then close:SetScript("OnClick", function() Rolls.Pass(frame.ask) end) end

    frame.title = UI.Text(frame, "GameFontHighlight")
    frame.title:SetPoint("TOP", frame.TitleBg or frame, "TOP", 0, -3)

    frame.item = UI.ItemCell(frame, 30)
    frame.item:SetPoint("TOPLEFT", 14, -30)
    frame.item:SetPoint("RIGHT", -60, 0)

    frame.timer = UI.Text(frame, "GameFontNormalLarge")
    frame.timer:SetPoint("TOPRIGHT", -18, -36)

    frame.kind = UI.Text(frame, "GameFontHighlightSmall")
    frame.kind:SetPoint("TOPLEFT", 18, -62)
    frame.kind:SetPoint("RIGHT", -16, 0)

    frame.ms = UI.Button(frame, "Main Spec", 96, function() Rolls.DoRoll("MS", frame.ask) end)
    frame.os = UI.Button(frame, "Off Spec", 96, function() Rolls.DoRoll("OS", frame.ask) end)
    frame.sr = UI.Button(frame, "Roll", 96, function() Rolls.DoRoll("MS", frame.ask) end)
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
        frame.title:SetText("Soft Reserve Roll")
        frame.kind:SetText(count >= 2 and ("You reserved this twice: |cffffd100+" .. s.bonus .. "|r on your roll.") or "You soft reserved this item.")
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
    frame.ms:SetShown(not isSR)
    frame.os:SetShown(not isSR)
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
