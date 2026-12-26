local _, KL = ...

local Style = KL.Style
local UI = {}
KL.UI = UI

local FONT_SETTLE = 0.3

function UI.CreateList(parent, name, rowHeight, createRow, updateRow)
    local list = CreateFrame("Frame", name, parent)
    list.rowHeight = rowHeight
    list.items = {}
    list.rows = {}

    local scroll = CreateFrame("ScrollFrame", name .. "Scroll", list, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", -22, 0)
    Style.ScrollBar(scroll)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    scroll:SetScrollChild(child)
    list.scroll = scroll

    function list:VisibleCount()
        return math.max(1, math.floor(scroll:GetHeight() / rowHeight))
    end

    function list:Redraw()
        local first = math.floor(scroll:GetVerticalScroll() / rowHeight + 0.5)
        local visible = self:VisibleCount()
        for i = 1, visible do
            local row = self.rows[i]
            if not row then
                row = createRow(self)
                row:SetHeight(rowHeight)
                row:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(i - 1) * rowHeight)
                row:SetPoint("RIGHT", scroll, "RIGHT", 0, 0)
                row.stripe = row:CreateTexture(nil, "BACKGROUND")
                row.stripe:SetAllPoints()
                row:EnableMouseWheel(true)
                row:SetScript("OnMouseWheel", function(_, delta) self:Scroll(delta) end)
                self.rows[i] = row
            end
            local index = first + i
            local item = self.items[index]
            if item then
                if index % 2 == 0 then
                    row.stripe:SetColorTexture(1, 1, 1, 0.03)
                else
                    row.stripe:SetColorTexture(0, 0, 0, 0.2)
                end
                updateRow(row, item, index)
                row:Show()
            else
                row:Hide()
            end
        end
        for i = visible + 1, #self.rows do
            self.rows[i]:Hide()
        end
    end

    function list:Layout()
        child:SetWidth(math.max(1, scroll:GetWidth()))
        local hidden = math.max(0, #self.items - self:VisibleCount())
        child:SetHeight(scroll:GetHeight() + hidden * rowHeight)
        if scroll:GetVerticalScroll() > hidden * rowHeight then
            scroll:SetVerticalScroll(hidden * rowHeight)
        end
        self:Redraw()
    end

    function list:SetItems(items)
        self.items = items
        self:Layout()
    end

    function list:Scroll(delta)
        local bar = scroll.ScrollBar or _G[scroll:GetName() .. "ScrollBar"]
        if bar then bar:SetValue(bar:GetValue() - delta * rowHeight * 3) end
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta) list:Scroll(delta) end)

    scroll:HookScript("OnVerticalScroll", function() list:Redraw() end)
    list:SetScript("OnSizeChanged", function() list:Layout() end)
    return list
end

function UI.MakePopup(frame)
    frame:SetToplevel(true)
    frame:HookScript("OnShow", function(self) self:Raise() end)
end

function UI.CreateWindow(name, width, height, title)
    local frame = CreateFrame("Frame", name, UIParent)
    frame:SetSize(width, height)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetFrameStrata("HIGH")
    frame:Hide()
    tinsert(UISpecialFrames, name)
    UI.MakePopup(frame)
    Style.Window(frame, title or "")
    return frame
end

function UI.Button(parent, text, width, onClick, tooltip)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(width or 100, 22)
    Style.Button(btn)
    btn:SetText(text)
    KL:After(FONT_SETTLE, function()
        local label = btn:GetText()
        btn:SetText("")
        btn:SetText(label)
    end)
    btn:SetScript("OnClick", function(...) KL.Safe(onClick, ...) end)
    if tooltip then
        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(text)
            GameTooltip:AddLine(tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return btn
end

function UI.CreateSwitch(parent, options, state, key)
    local switch, width = CreateFrame("Frame", nil, parent), -4
    switch.buttons = {}
    for i, option in ipairs(options) do
        local btn = UI.Button(switch, option.label, option.width, function()
            state[key] = option.value
            UI.Main:Refresh()
        end, option.tooltip)
        btn:SetPoint("LEFT", width + 4, 0)
        width = width + 4 + option.width
        switch.buttons[i] = btn
    end
    switch:SetSize(width, 22)
    function switch:Refresh()
        for i, option in ipairs(options) do Style.SetButtonKind(self.buttons[i], state[key] == option.value) end
    end
    return switch
end

local PERIODS = {
    { label = "Last 30 days", days = 30 },
    { label = "Last 90 days", days = 90 },
    { label = "All time" },
}

function UI.PeriodButton(parent, first)
    local period = first
    local btn = UI.Button(parent, PERIODS[period].label, 110, function(self)
        period = period % #PERIODS + 1
        self:SetText(PERIODS[period].label)
        UI.Main:Refresh()
    end)
    function btn:Since()
        local days = PERIODS[period].days
        return days and time() - days * 86400 or nil
    end
    return btn
end

function UI.Text(parent, font, wrap)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "KorkronLootFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(wrap and true or false) end
    return fs
end

function UI.CheckButton(parent)
    local cb = CreateFrame("CheckButton", nil, parent)
    cb:SetSize(24, 24)
    Style.CheckBox(cb)
    return cb
end

function UI.EditBox(parent, width, name)
    local box = CreateFrame("EditBox", name, parent, "BackdropTemplate")
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    Style.EditBox(box)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

function UI.ItemTooltip(owner, itemID)
    if not itemID then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local _, link = KL.ItemInfo(itemID)
    if link then
        GameTooltip:SetHyperlink(link)
    else
        GameTooltip:SetHyperlink("item:" .. itemID)
    end
    GameTooltip:Show()
end

function UI.LinkItem(itemID)
    local _, link = KL.ItemInfo(itemID)
    if link and ChatEdit_InsertLink then return ChatEdit_InsertLink(link) end
    return false
end

function UI.ItemCell(parent, height, onClick)
    local cell = CreateFrame("Button", nil, parent)
    cell:SetHeight(height)
    cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    cell.icon:SetSize(height - 4, height - 4)
    cell.icon:SetPoint("LEFT", 2, 0)
    cell.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    cell.text = UI.Text(cell)
    cell.text:SetPoint("LEFT", cell.icon, "RIGHT", 4, 0)
    cell.text:SetPoint("RIGHT", -2, 0)
    cell:SetScript("OnEnter", function(self) if self.itemID then UI.ItemTooltip(self, self.itemID) end end)
    cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cell:SetScript("OnClick", function(self, button)
        if IsModifiedClick and IsModifiedClick("CHATLINK") and self.itemID then
            UI.LinkItem(self.itemID)
        elseif onClick then
            KL.Safe(onClick, self, button)
        end
    end)
    function cell:SetItem(itemID, suffix, prefix)
        self.itemID = itemID
        if itemID then
            self.icon:SetTexture(KL.ItemIcon(itemID))
            self.icon:Show()
            self.text:SetText((prefix or "") .. KL.ItemText(itemID) .. (suffix or ""))
        else
            self.icon:Hide()
            self.text:SetText(suffix or "")
        end
    end
    return cell
end

local menu
local MENU_ROW = 18
local MENU_PAD = 6

local function BuildMenu()
    menu = CreateFrame("Frame", "KorkronLootDropDownMenu", UIParent, "BackdropTemplate")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    Style.Panel(menu)
    menu.buttons = {}
    menu:Hide()
    tinsert(UISpecialFrames, "KorkronLootDropDownMenu")
end

local function MenuButton(i)
    local btn = menu.buttons[i]
    if btn then return btn end
    btn = CreateFrame("Button", nil, menu)
    btn:SetHeight(MENU_ROW)
    btn:SetPoint("TOPLEFT", MENU_PAD, -MENU_PAD - (i - 1) * MENU_ROW)
    btn:SetPoint("RIGHT", menu, "RIGHT", -MENU_PAD, 0)
    local gold = Style.COLOR.gold
    btn.hl = btn:CreateTexture(nil, "HIGHLIGHT")
    btn.hl:SetAllPoints()
    btn.hl:SetColorTexture(gold[1], gold[2], gold[3], 0.12)
    btn.check = Style.Tick(btn, 14)
    btn.check:SetPoint("LEFT", 1, 0)
    btn.text = btn:CreateFontString(nil, "OVERLAY", "KorkronLootFontHighlightSmall")
    btn.text:SetPoint("RIGHT", 0, 0)
    btn.text:SetJustifyH("LEFT")
    btn:SetScript("OnClick", function(self)
        local opt, pick = self.option, menu.onPick
        menu:Hide()
        if opt and not opt.header and pick then KL.Safe(pick, opt) end
    end)
    menu.buttons[i] = btn
    return btn
end

function UI.ShowMenu(anchor, options, onPick, width)
    if not menu then BuildMenu() end
    if menu:IsShown() and menu.anchor == anchor then
        menu:Hide()
        return
    end
    menu.anchor, menu.onPick = anchor, onPick
    for i, opt in ipairs(options) do
        local btn = MenuButton(i)
        btn.option = opt
        btn.text:ClearAllPoints()
        btn.text:SetPoint("RIGHT", 0, 0)
        if opt.header then
            btn.text:SetFontObject("KorkronLootFontNormalSmall")
            btn.text:SetPoint("LEFT", 0, 0)
            btn.text:SetText(opt.header)
            btn.check:Hide()
            btn:EnableMouse(false)
        else
            btn.text:SetFontObject("KorkronLootFontHighlightSmall")
            btn.text:SetPoint("LEFT", 18, 0)
            btn.text:SetText(opt.label)
            btn.check:SetShown(opt.selected and true or false)
            btn:EnableMouse(true)
        end
        btn:Show()
    end
    for i = #options + 1, #menu.buttons do menu.buttons[i]:Hide() end
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    menu:SetSize((width or math.max(160, anchor:GetWidth())) + MENU_PAD * 2, #options * MENU_ROW + MENU_PAD * 2)
    menu:Show()
    menu:Raise()
end

function UI.ShowMemberMenu(anchor, title, selected, onPick)
    local options = { { header = title } }
    local members = KL.Group.Members()
    table.sort(members, function(a, b) return a.name < b.name end)
    for _, m in ipairs(members) do
        options[#options + 1] = { label = KL.ColorName(m.name, m.class), value = m.name, selected = selected and KL.SameName(selected, m.name) }
    end
    if #members == 0 then options[#options + 1] = { header = "|cff808080Not in a group|r" } end
    UI.ShowMenu(anchor, options, function(opt) onPick(opt.value) end, 180)
end
