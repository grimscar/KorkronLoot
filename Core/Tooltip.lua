-- Kor'kron Loot: "Soft reserved by" lines on item tooltips during a run.
local _, KL = ...

local Tooltip = {}
KL.Tooltip = Tooltip

local function AddReserves(tooltip, itemID)
    if not itemID or not KL.db or not KL.db.settings.tooltips then return end
    local session = KL.DB:Session()
    if not session then return end
    local reservers = KL.Rules.Reservers(session, itemID)
    local won = {}
    for name, items in pairs(session.fulfilled) do
        if items[itemID] then won[#won + 1] = name end
    end
    if #reservers == 0 and #won == 0 then return end

    local names = {}
    for _, r in ipairs(reservers) do
        local text = KL.ColorName(r.name, session.classes[r.name])
        if r.count > 1 then text = text .. " |cffffd100(x2)|r" end
        if KL.IsMe(r.name) then text = text .. " |cff40ff40(you)|r" end
        names[#names + 1] = text
    end
    for _, name in ipairs(won) do names[#names + 1] = "|cff808080" .. name .. " (won)|r" end

    tooltip:AddLine(" ")
    tooltip:AddLine("|cffc41f3bSoft reserved by|r:", 1, 0.82, 0)
    tooltip:AddLine(table.concat(names, ", "), 1, 1, 1, true)
    tooltip:Show()
end

local function ItemIDFromTooltip(tooltip)
    if not tooltip.GetItem then return nil end
    local _, link = tooltip:GetItem()
    return KL.ItemID(link)
end

function Tooltip:Init()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
            AddReserves(tooltip, (data and data.id) or ItemIDFromTooltip(tooltip))
        end)
        return
    end
    for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tooltip and tooltip:HasScript("OnTooltipSetItem") then
            tooltip:HookScript("OnTooltipSetItem", function(self)
                AddReserves(self, ItemIDFromTooltip(self))
            end)
        end
    end
end
