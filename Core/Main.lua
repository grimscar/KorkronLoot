local ADDON_NAME, KL = ...

local wasInGroup = false

local function GroupChanged()
    local inGroup = KL.Group.InGroup()
    KL.Group.Members()
    if inGroup and not wasInGroup then
        KL.Session.Ask()
    elseif not inGroup and wasInGroup then
        if KL.DB:Session() and not KL.Session.IsLootMaster() then
            KL.DB:Archive()
            KL.Rolls.incoming = nil
            KL:Fire("INCOMING_ROLL")
        end
    end
    wasInGroup = inGroup
    KL:Fire("SESSION_UPDATED")
end

KL:RegisterEvent("ADDON_LOADED", function(name)
    if name ~= ADDON_NAME then return end
    KL.DB:Init()
    KL.Tooltip:Init()
end)

KL:RegisterEvent("PLAYER_LOGIN", function()
    KL.UI.MinimapButton:Update()
end)

local firstEntry = true
KL:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    wasInGroup = false
    KL:After(3, GroupChanged)
    if firstEntry then
        firstEntry = false
        KL:After(15 + math.random() * 15, function() KL.Ledger.SendManifest() end)
    end
end)

KL:RegisterEvent("GROUP_ROSTER_UPDATE", function()
    KL:Debounce("groupChanged", 1, GroupChanged)
end)

KL:RegisterEvent("PARTY_LOOT_METHOD_CHANGED", function()
    KL:Fire("LOOT_UPDATED")
end)

KL:On("SESSION_OPENED", function()
    KL:After(0.5, function()
        local s = KL.DB:Session()
        if s and not s.locked then KL.UI.Picker:Open() end
    end)
end)
