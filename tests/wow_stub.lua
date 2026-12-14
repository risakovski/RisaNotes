-- Minimal, strict stand-in for the parts of the WoW API that RisaNotes uses.
-- Calling a method that is not defined here is an error, which catches typos.
-- It cannot prove anything about layout or about the real client.
local stub = {}

local Widget = {}
Widget.__index = Widget

local function noop() end
for _, name in ipairs({
    "SetPoint", "ClearAllPoints", "SetAllPoints", "SetFrameStrata", "SetToplevel",
    "SetMovable", "SetResizable", "SetClampedToScreen", "SetResizeBounds", "RegisterForDrag",
    "StartMoving", "StartSizing", "StopMovingOrSizing", "EnableMouse", "SetAutoFocus",
    "SetMultiLine", "SetMaxLetters", "SetMaxBytes", "SetFontObject", "SetTextInsets",
    "SetAltArrowKeyMode", "SetCursorPosition", "SetVerticalScroll", "UpdateScrollChildRect",
    "SetWordWrap", "SetJustifyH", "SetJustifyV", "SetTexture", "SetBlendMode", "SetVertexColor",
    "SetColorTexture", "SetNormalTexture", "SetHighlightTexture", "SetPushedTexture",
    "SetHighlightFontObject", "SetNormalFontObject", "HighlightText", "Raise", "SetScrollChild",
    "SetBorder", "SetPortraitShown", "SetUserPlaced", "SetTextColor", "SetDefaultText", "CloseMenu",
}) do Widget[name] = noop end

local function new(kind, parent, name)
    local w = setmetatable({
        kind = kind, parent = parent, scripts = {}, events = {}, shown = true,
        enabled = true, text = "", width = 100, height = 20, level = 1, scale = 1,
    }, Widget)
    if name then _G[name] = w end
    return w
end

function Widget:fire(script, ...)
    local fn = self.scripts[script]
    if fn then fn(self, ...) end
end
function Widget:SetScript(script, fn) self.scripts[script] = fn end
function Widget:GetScript(script) return self.scripts[script] end
function Widget:HookScript(script, fn)
    local old = self.scripts[script]
    self.scripts[script] = old and function(...) old(...); fn(...) end or fn
end
function Widget:RegisterEvent(event) self.events[event] = true end
function Widget:UnregisterEvent(event) self.events[event] = nil end
function Widget:Show()
    if not self.shown then self.shown = true; self:fire("OnShow") end
end
function Widget:Hide()
    if self.shown then self.shown = false; self:fire("OnHide") end
end
function Widget:SetShown(v) if v then self:Show() else self:Hide() end end
function Widget:IsShown() return self.shown end
function Widget:SetEnabled(v) self.enabled = v and true or false end
function Widget:Enable() self.enabled = true end
function Widget:Disable() self.enabled = false end
function Widget:IsEnabled() return self.enabled end
function Widget:SetText(text)
    self.text = tostring(text or "")
    if self.kind == "EditBox" then self:fire("OnTextChanged", false) end
end
function Widget:GetText() return self.text end
function Widget:SetSize(w, h) self.width, self.height = w, h; self:fire("OnSizeChanged", w, h) end
function Widget:SetWidth(w) self.width = w end
function Widget:SetHeight(h) self.height = h end
function Widget:GetWidth() return self.width end
function Widget:GetHeight() return self.height end
function Widget:GetSize() return self.width, self.height end
function Widget:GetCenter() return self.cx or 683, self.cy or 384 end
function Widget:SetScale(s) self.scale = s end
function Widget:GetScale() return self.scale end
function Widget:SetFrameLevel(l) self.level = l end
function Widget:GetFrameLevel() return self.level end
function Widget:GetVerticalScroll() return 0 end
function Widget:IsMouseOver() return self.mouseOver or false end
function Widget:IsTruncated() return false end
function Widget:SetFocus()
    if stub.focus == self then return end
    if stub.focus then stub.focus:ClearFocus() end
    stub.focus = self
    self:fire("OnEditFocusGained")
end
function Widget:ClearFocus()
    if stub.focus == self then
        stub.focus = nil
        self:fire("OnEditFocusLost")
    end
end
function Widget:HasFocus() return stub.focus == self end
function Widget:CreateFontString() return new("FontString", self) end
function Widget:CreateTexture() return new("Texture", self) end
-- template-provided
function Widget:SetTitle(t) self.title = t end
function Widget:SetupMenu(generator) self.generator = generator; self:GenerateMenu() end
function Widget:GenerateMenu()
    if self.generator then self.menu = stub.menu(self.generator, self) end
end

-- Simulates the player.
function Widget:click()
    assert(self.shown, "clicking a hidden " .. self.kind)
    if self.enabled then self:fire("OnClick", "LeftButton") end
end
function Widget:type(text)
    assert(self.enabled, "typing into a disabled box")
    self.text = text
    self:fire("OnTextChanged", true)
end

function stub.menu(generator, owner)
    local entries = {}
    local root = {}
    function root:CreateRadio(text, isSelected, setSelected, data)
        entries[#entries + 1] = { text = text, pick = function() setSelected(data) end,
            selected = isSelected(data) }
        return entries[#entries]
    end
    function root:CreateButton(text, fn)
        local entry = { text = text, pick = fn, enabled = true }
        function entry:SetEnabled(v) self.enabled = v end
        entries[#entries + 1] = entry
        return entry
    end
    generator(owner, root)
    return entries
end

function stub.install()
    stub.focus, stub.contextMenu, stub.timers, stub.printed = nil, nil, {}, {}
    stub.UIParent = new("Frame", nil, "UIParent")
    stub.UIParent.width, stub.UIParent.height = 1366, 768
    stub.frames = {}
    _G.UISpecialFrames = {}
    _G.SlashCmdList = {}
    _G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    _G.tinsert = table.insert
    _G.print = function(...) stub.printed[#stub.printed + 1] = table.concat({ ... }, " ") end
    _G.C_Timer = { After = function(_, fn) stub.timers[#stub.timers + 1] = fn end }
    _G.C_AddOns = { IsAddOnLoaded = function() return false end }
    _G.MenuUtil = { CreateContextMenu = function(owner, generator)
        stub.contextMenu = stub.menu(generator, owner)
    end }
    _G.ButtonFrameTemplate_HidePortrait = noop
    _G.GameTooltip = { SetOwner = noop, SetText = noop, Show = noop, Hide = noop }
    _G.geterrorhandler = function() return function(err) stub.printed[#stub.printed + 1] = "error: " .. tostring(err) end end
    _G.CreateFrame = function(kind, name, parent, template)
        local w = new(kind, parent, name)
        template = template or ""
        if template == "ButtonFrameTemplate" then
            w.CloseButton = new("Button", w)
            w.CloseButton.level = 510
            w.Inset = new("Frame", w)
        elseif template == "ScrollFrameTemplate" then
            w.ScrollBar = new("Frame", w)
        end
        stub.frames[#stub.frames + 1] = w
        return w
    end
end

function stub.event(event, ...)
    for _, frame in ipairs(stub.frames) do
        if frame.events[event] then frame:fire("OnEvent", event, ...) end
    end
end

function stub.runTimers()
    local timers = stub.timers
    stub.timers = {}
    for _, fn in ipairs(timers) do fn() end
end

-- What Blizzard's CloseSpecialWindows does when Escape is pressed.
function stub.escape()
    if stub.focus then
        stub.focus:fire("OnEscapePressed")
    else
        for _, name in ipairs(UISpecialFrames) do
            local f = _G[name]
            if f and f:IsShown() then f:Hide() end
        end
    end
    stub.runTimers()
end

return stub
