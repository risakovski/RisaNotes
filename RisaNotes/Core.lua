-- Risa Notes: load/logout events and the slash command.
local addonName, ns = ...

local function say(message)
    print("|cffffd100Risa Notes:|r " .. message)
end

local help = {
    "/risanotes - open or close the notebook",
    "/risanotes scale 0.8 - set the window scale, 0.6 to 1.5",
    "/risanotes reset - reset window size, scale and position (notes are kept)",
    "/risanotes help - this list",
}

local function command(input)
    local word, rest = ns.Storage.Trim(input):match("^(%S*)%s*(.-)$")
    word = word:lower()
    if word == "" then
        ns.UI:Toggle()
    elseif word == "scale" then
        local value = tonumber((rest:gsub("%%$", "")))
        if not value then
            say("Usage: /risanotes scale 0.8")
            return
        end
        if value > 5 then value = value / 100 end -- "80" or "80%"
        ns.UI:SetScale(value)
        say("Scale set to " .. math.floor(ns.state.db.settings.scale * 100 + 0.5) .. "%.")
    elseif word == "reset" then
        ns.UI:ResetWindow()
        say("Window size, scale and position reset.")
    else
        for _, line in ipairs(help) do say(line) end
    end
end

SLASH_RISANOTES1 = "/risanotes"
SlashCmdList.RISANOTES = command

-- Details! also has a /notes command and offers a hook for addons to take it
-- over. Its /note and /notepad still open the Details! note editor.
local detailsHook = { Toggle = function() ns.UI:Toggle() end }

local function replaceDetailsNotes()
    if type(Details) == "table" and type(Details.ReplaceNoteCommand) == "function" then
        -- Call only once: registering the same function again removes it.
        pcall(Details.ReplaceNoteCommand, Details, detailsHook, "Toggle", "NOTES")
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= addonName then return end
        self:UnregisterEvent("ADDON_LOADED")
        RisaNotesDB = ns.Storage.Initialize(RisaNotesDB)
        ns.state = ns.State.New(RisaNotesDB)
    elseif event == "PLAYER_LOGIN" then
        replaceDetailsNotes()
        -- Nobody else has /notes (Details! would have): take it as our own.
        -- Checked at login, when every addon has loaded.
        if SLASH_NOTES1 ~= "/notes" and SLASH_NOTES2 ~= "/notes" then
            SLASH_RISANOTESALIAS1 = "/notes"
            SlashCmdList.RISANOTESALIAS = command
        end
    elseif ns.state then -- PLAYER_LOGOUT (also fires on /reload)
        ns.UI:Sync()
        ns.state:StoreRecovery()
    end
end)
