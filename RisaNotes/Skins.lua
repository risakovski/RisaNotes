-- Risa Notes: optional skinning. The window is complete with Blizzard art; this
-- file only repaints it, and every call is protected so a failure changes looks
-- and nothing else.
--
-- Selection policy (exactly one skin is used):
--   1. ElvUI, when it is loaded.
--   2. EllesmereUI's public skinning API (EllesmereUI.RegisterSkin), otherwise.
--      It runs only if the player left third-party skinning enabled there.
--   3. Plain Blizzard styling.
local addonName, ns = ...

local Skins = { provider = "Blizzard" }
ns.Skins = Skins

local function try(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and not Skins.reported then
        Skins.reported = true -- report once, not once per widget
        geterrorhandler()(addonName .. " skin: " .. tostring(err))
    end
    return ok
end

local function each(list, fn)
    for _, widget in ipairs(list) do try(fn, widget) end
end

---------------------------------------------------------------------------
-- ElvUI
---------------------------------------------------------------------------
local function applyElvUI(ui)
    local E = unpack(ElvUI)
    local S = E:GetModule("Skins")
    local function panel(f)
        f:StripTextures()
        f:SetTemplate("Transparent")
    end
    try(function() S:HandlePortraitFrame(ui.frame) end)
    try(function() S:HandleCloseButton(ui.frame.CloseButton) end)
    each(ui.panels, panel)
    each(ui.buttons, function(b) S:HandleButton(b) end)
    each(ui.editBoxes, function(b) S:HandleEditBox(b) end)
    each(ui.scrollBars, function(b) S:HandleTrimScrollBar(b) end)
    try(function() S:HandleDropDownBox(ui.dropdown, ui.dropdown:GetWidth()) end)
    try(function()
        local c = E.media.rgbvaluecolor
        ui:SetHighlightColor(c[1] or c.r, c[2] or c.g, c[3] or c.b)
    end)
end

---------------------------------------------------------------------------
-- EllesmereUI (see EllesmereUI\SKINNING_API.md)
---------------------------------------------------------------------------
local function applyEllesmere(ui, S)
    try(function() S.Shell(ui.frame) end)
    if ui.frame.Inset then try(function() S.Inset(ui.frame.Inset) end) end
    try(function() S.CloseButton(ui.frame.CloseButton) end)
    each(ui.panels, function(f)
        S.Inset(f)
        S.Panel(f, { inset = true })
    end)
    if ui.dialog.box.Border then try(function() S.FadeRegions(ui.dialog.box.Border) end) end
    each(ui.buttons, function(b) S.Button(b, { "Icon" }) end)
    each(ui.editBoxes, function(b) S.EditBox(b) end)
    each(ui.scrollBars, function(b) S.ScrollBar(b) end)
    try(function() S.Dropdown(ui.dropdown) end)
    local function accent()
        try(function() ui:SetHighlightColor(S.GetAccentColor()) end)
    end
    accent()
    if S.OnLooksChanged then try(S.OnLooksChanged, accent) end
end

-- Called once the window exists, and again if EllesmereUI's callback is late.
function Skins:Apply(ui)
    if self.applied or not ui.frame then return end
    if self.provider == "ElvUI" then
        self.applied = true
        try(applyElvUI, ui)
    elseif self.ellesmere then
        self.applied = true
        try(applyEllesmere, ui, self.ellesmere)
    end
end

if type(ElvUI) == "table" then
    Skins.provider = "ElvUI"
elseif type(EllesmereUI) == "table" and type(EllesmereUI.RegisterSkin) == "function" then
    try(EllesmereUI.RegisterSkin, addonName, function(S)
        Skins.provider, Skins.ellesmere = "EllesmereUI", S
        if ns.UI then Skins:Apply(ns.UI) end
    end)
end
