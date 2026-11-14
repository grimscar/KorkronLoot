-- Kor'kron Loot: /kl commands.
local _, KL = ...

local HELP = {
    "/kl - open the loot window",
    "/kl sr - pick your soft reserves",
    "/kl start - open soft reserves for this dungeon or raid (leader, assistant or master looter)",
    "/kl lock | unlock - stop or allow reserve changes",
    "/kl post - post every reserve to group chat",
    "/kl missing - post who hasn't reserved yet",
    "/kl end - close soft reserves for this run",
    "/kl de <name> - set the disenchanter",
    "/kl layers - see who in your group is on your layer",
    "/kl items - build the item search list",
    "/kl minimap - show or hide the minimap button",
    "Raiders without the addon whisper the loot master: !sr [item]",
}

-- admin tools: guild officers only (KL.IsOfficer); everyone else doesn't see them at all
local ADMIN_HELP = {
    "|cffffd100Officer tools:|r",
    "/kl errors - show problems the addon ran into (for bug reports); /kl errors clear",
    "/kl debug - print what the addon sees when loot opens and rolls happen",
}
local ADMIN = { debug = true, errors = true }

local function Run(input)
    local cmd, rest = string.match(strtrim(input or ""), "^(%S*)%s*(.-)$")
    cmd = string.lower(cmd or "")
    local Session, UI = KL.Session, KL.UI

    -- to anyone but officers, admin commands don't exist
    if ADMIN[cmd] and not KL.IsOfficer() then cmd = "?unknown" end

    if cmd == "" or cmd == "show" then
        UI.Main:Toggle()
    elseif cmd == "help" or cmd == "?" then
        for _, line in ipairs(HELP) do KL:Print(line) end
        if KL.IsOfficer() then
            for _, line in ipairs(ADMIN_HELP) do KL:Print(line) end
        end
    elseif cmd == "sr" or cmd == "reserve" or cmd == "reserves" then
        UI.Picker:Open()
    elseif cmd == "start" then
        if Session.Start() then UI.Main:Show("RESERVES") end
    elseif cmd == "lock" or cmd == "unlock" then
        if not Session.IsLootMaster() then
            KL:Print("Only the loot master can do that.")
        else
            Session.SetLocked(cmd == "lock")
        end
    elseif cmd == "post" then
        if Session.IsLootMaster() then Session.PostList() else KL:Print("Only the loot master can do that.") end
    elseif cmd == "missing" then
        if Session.IsLootMaster() then Session.PostMissing() else KL:Print("Only the loot master can do that.") end
    elseif cmd == "end" or cmd == "stop" then
        Session.End()
    elseif cmd == "de" then
        KL.db.settings.disenchanter = rest ~= "" and KL.NameKey(rest) or nil
        KL:Print("Disenchanter: %s", KL.db.settings.disenchanter or "none")
        KL:Fire("LOOT_UPDATED")
    elseif cmd == "layers" then
        UI.Main:Show("LAYERS")
    elseif cmd == "items" then
        KL.Items.BuildIndex()
    elseif cmd == "minimap" then
        KL.db.settings.minimap.hide = not KL.db.settings.minimap.hide
        UI.MinimapButton:Update()
    elseif cmd == "debug" then
        KL.db.settings.debug = not KL.db.settings.debug
        KL:Print("Debug %s.", KL.db.settings.debug and "on" or "off")
    elseif cmd == "errors" then
        if rest == "clear" then
            wipe(KL.errors)
            KL:Print("Errors cleared.")
        elseif #KL.errors == 0 then
            KL:Print("No errors this session.")
        else
            KL:Print("%s problem(s) this session (screenshot this for the addon author):", #KL.errors)
            for i, e in ipairs(KL.errors) do
                KL:Print("|cffff6060%s.|r %s|cff808080 (x%s)|r", i, e.message, e.count)
            end
        end
    elseif cmd == "version" then
        KL:Print("Version %s.", KL.version)
    else
        KL:Print("Unknown command. Type /kl help.")
    end
end

SLASH_KORKRONLOOT1 = "/kl"
SLASH_KORKRONLOOT2 = "/kloot"
SlashCmdList.KORKRONLOOT = function(input) KL.Safe(Run, input) end
KL.RunSlash = Run

function KorkronLoot_OnAddonCompartmentClick()
    KL.UI.Main:Toggle()
end
