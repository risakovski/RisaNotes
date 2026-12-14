-- Risa Notes: the window. Built on first open; no OnUpdate handlers.
local _, ns = ...
local Storage, Geometry = ns.Storage, ns.Geometry

local UI = { rows = {}, buttons = {}, editBoxes = {}, scrollBars = {}, panels = {}, highlight = { 1, 0.82, 0 } }
ns.UI = UI

local ROW_HEIGHT = 20
local NAME_LETTERS = 48

-- Shortens text for dialogs without splitting a UTF-8 character.
local function shorten(text)
    if #text <= 60 then return text end
    local cut = 60
    while cut > 0 do
        local byte = text:byte(cut + 1)
        if byte < 128 or byte >= 192 then break end
        cut = cut - 1
    end
    return text:sub(1, cut) .. "..."
end

local function settings() return ns.state.db.settings end

local function tooltip(widget, text)
    widget:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(text)
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    UI.buttons[#UI.buttons + 1] = b
    return b
end

local function scrollFrame(parent, left, top, right, bottom)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", left, top)
    scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", right, bottom)
    if scroll.ScrollBar then UI.scrollBars[#UI.scrollBars + 1] = scroll.ScrollBar end
    return scroll
end

local function inset(parent)
    local panel = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
    UI.panels[#UI.panels + 1] = panel
    return panel
end

---------------------------------------------------------------------------
-- Keyboard focus: clicking anywhere outside the window gives keys back to the game.
---------------------------------------------------------------------------
function UI:ClearFocus()
    if not self.frame then return end
    self.titleBox:ClearFocus()
    self.editor:ClearFocus()
    self.dialog.input:ClearFocus()
end

local function watchFocus(box)
    box:SetAutoFocus(false)
    box:SetScript("OnEditFocusGained", function() UI.frame:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    box:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        UI.frame:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    end)
end

---------------------------------------------------------------------------
-- Modal prompt inside the window (confirmations and category names)
---------------------------------------------------------------------------
local Dialog = {}
Dialog.__index = Dialog

local function createDialog(frame)
    local self = setmetatable({ buttons = {}, serial = 0 }, Dialog)

    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -22)
    overlay:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    overlay:SetFrameLevel(frame:GetFrameLevel() + 600) -- above the window border
    overlay:EnableMouse(true)
    local dim = overlay:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0, 0, 0, 0.6)
    overlay:Hide()
    self.overlay = overlay

    local box = CreateFrame("Frame", nil, overlay)
    box:SetSize(360, 150)
    box:SetPoint("CENTER")
    box.Border = CreateFrame("Frame", nil, box, "DialogBorderDarkTemplate")
    box.Border:SetAllPoints()
    self.box = box
    UI.panels[#UI.panels + 1] = box

    self.text = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    self.text:SetPoint("TOPLEFT", 20, -20)
    self.text:SetPoint("TOPRIGHT", -20, -20)

    local input = CreateFrame("EditBox", nil, box, "InputBoxTemplate")
    input:SetSize(260, 20)
    input:SetPoint("TOP", 0, -64)
    input:SetMaxLetters(NAME_LETTERS)
    watchFocus(input)
    input:SetScript("OnEnterPressed", function() self:Press(1) end)
    input:SetScript("OnEscapePressed", function() self:Cancel() end)
    self.input = input
    UI.editBoxes[#UI.editBoxes + 1] = input

    self.error = box:CreateFontString(nil, "OVERLAY", "GameFontRedSmall")
    self.error:SetPoint("TOP", 0, -90)

    for i = 1, 3 do
        self.buttons[i] = button(box, "", 100, function() self:Press(i) end)
    end
    return self
end

-- options: text, input (initial string), choices = { { label, fn }, ... }.
-- The last choice is what Escape does. fn may return an error to stay open.
function Dialog:Show(options)
    self.serial = self.serial + 1
    self.choices = options.choices
    UI:ClearFocus()
    self.text:SetText(options.text)
    self.error:SetText("")
    self.input:SetShown(options.input ~= nil)
    local count = #options.choices
    for i, b in ipairs(self.buttons) do
        local choice = options.choices[i]
        b:SetShown(choice ~= nil)
        if choice then
            b:SetText(choice[1])
            b:ClearAllPoints()
            b:SetPoint("BOTTOM", self.box, "BOTTOM", (i - (count + 1) / 2) * 108, 18)
        end
    end
    self.overlay:Show()
    if options.input ~= nil then
        self.input:SetText(options.input)
        self.input:SetFocus()
        self.input:HighlightText()
    end
end

function Dialog:IsShown()
    return self.overlay:IsShown()
end

function Dialog:Press(index)
    local choice = self.choices and self.choices[index]
    if not choice then return end
    local serial = self.serial
    local problem = choice[2] and choice[2](self.input:GetText())
    if serial ~= self.serial then return end -- the action opened a new prompt
    if problem then
        self.error:SetText(problem)
    else
        self.input:ClearFocus()
        self.overlay:Hide()
    end
end

function Dialog:Cancel()
    if self:IsShown() then self:Press(#self.choices) end
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
-- Copies what is in the edit boxes into the draft.
function UI:Sync()
    if self.frame and not self.loading then
        ns.state:SetDraft(self.titleBox:GetText(), self.editor:GetText())
    end
end

local function guarded(action)
    UI:Sync()
    ns.state:Guard(function()
        action()
        UI:Refresh()
    end)
end

local function promptUnsaved()
    local function choose(choice)
        return function()
            ns.state:Resolve(choice)
            UI:Refresh()
        end
    end
    local title = Storage.Trim(ns.state.draft.title)
    UI.dialog:Show({
        text = "Save changes to \"" .. shorten(title ~= "" and title or "Untitled") .. "\"?",
        choices = { { "Save", choose("save") }, { "Discard", choose("discard") }, { "Cancel", choose("cancel") } },
    })
end

function UI:SelectNote(id)
    if not id or (id == ns.state.noteId and not ns.state.isNew) then return end
    guarded(function() ns.state:SelectNote(id) end)
end

function UI:SelectCategory(id)
    if id == ns.state.categoryId then return end
    guarded(function() ns.state:SelectCategory(id) end)
    self:Refresh()
end

function UI:NewNote()
    guarded(function()
        ns.state:NewNote()
        self:Refresh()
        self.titleBox:SetFocus()
    end)
end

function UI:Save()
    self:Sync()
    ns.state:Save()
    self:Refresh()
end

function UI:Revert()
    ns.state:Cancel()
    self:ClearFocus()
    self:Refresh()
end

function UI:ConfirmDeleteNote()
    self:Sync()
    local title = Storage.Trim(ns.state.draft.title)
    local note = ns.state:Note()
    if not note and not ns.state:IsDirty() then return self:Revert() end -- empty new note
    title = title ~= "" and title or (note and note.title) or "Untitled"
    self.dialog:Show({
        text = "Delete the note \"" .. shorten(title) .. "\"?",
        choices = {
            { "Delete", function() ns.state:DeleteNote(); self:Refresh() end },
            { "Cancel" },
        },
    })
end

local nameProblem = {
    blank = "Please enter a name.",
    duplicate = "A category with that name already exists.",
}

function UI:PromptNewCategory()
    guarded(function()
        self.dialog:Show({
            text = "New category name:",
            input = "",
            choices = {
                { "Create", function(name)
                    local category, why = Storage.CreateCategory(ns.state.db, name)
                    if not category then return nameProblem[why] end
                    ns.state:SelectCategory(category.id)
                    self:Refresh()
                end },
                { "Cancel" },
            },
        })
    end)
end

function UI:PromptRenameCategory()
    local category = ns.state:Category()
    self.dialog:Show({
        text = "Rename category:",
        input = category.name,
        choices = {
            { "Rename", function(name)
                local ok, why = Storage.RenameCategory(ns.state.db, category.id, name)
                if not ok then return nameProblem[why] end
                self:Refresh()
            end },
            { "Cancel" },
        },
    })
end

function UI:ConfirmDeleteCategory()
    self:Sync()
    local category = ns.state:Category()
    local count = #category.notes
    local detail = count == 1 and "its 1 note" or ("its " .. count .. " notes")
    if ns.state:IsDirty() then detail = detail .. " and your unsaved changes" end
    self.dialog:Show({
        text = "Delete the category \"" .. shorten(category.name) .. "\", " .. detail .. "?",
        choices = {
            { "Delete", function() ns.state:DeleteCategory(); self:Refresh() end },
            { "Cancel" },
        },
    })
end

local function categoryMenu(_, root)
    root:CreateButton("Rename Category", function() UI:PromptRenameCategory() end)
    local last = #ns.state.db.categories <= 1
    local entry = root:CreateButton(last and "Delete Category (last one)" or "Delete Category",
        function() UI:ConfirmDeleteCategory() end)
    entry:SetEnabled(not last)
end

---------------------------------------------------------------------------
-- Window size, position and scale
---------------------------------------------------------------------------
function UI:ApplyLayout()
    local frame = self.frame
    if not frame then return end
    local s = settings()
    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    local width, height, x, y = Geometry.Fit(s, screenWidth, screenHeight)
    frame:SetScale(s.scale)
    frame:SetResizeBounds(Storage.MIN_WIDTH, Storage.MIN_HEIGHT,
        math.max(Storage.MIN_WIDTH, screenWidth / s.scale), math.max(Storage.MIN_HEIGHT, screenHeight / s.scale))
    frame:SetSize(width, height)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x / s.scale, y / s.scale)

    self.scaleText:SetText(math.floor(s.scale * 100 + 0.5) .. "%")
    self.scaleDown:SetEnabled(s.scale > Storage.MIN_SCALE)
    self.scaleUp:SetEnabled(s.scale < Storage.MAX_SCALE)
end

function UI:SavePosition()
    local scale = self.frame:GetScale()
    local x, y = self.frame:GetCenter()
    local screenX, screenY = UIParent:GetCenter()
    if x and screenX then
        settings().position = { x = x * scale - screenX, y = y * scale - screenY }
    end
end

function UI:SetScale(value)
    local s = settings()
    local old = s.scale
    s.scale = Storage.ClampScale(value)
    -- Keep the top-right corner still so the scale buttons stay under the mouse.
    if self.frame and self.frame:IsShown() and s.scale ~= old then
        self:SavePosition()
        if s.position then
            local width, height = self.frame:GetSize()
            s.position.x = s.position.x + width * (old - s.scale) / 2
            s.position.y = s.position.y + height * (old - s.scale) / 2
        end
    end
    self:ApplyLayout()
end

function UI:ResetWindow()
    local s = settings()
    s.scale, s.position = 1, nil
    s.width, s.height = Storage.DEFAULT_WIDTH, Storage.DEFAULT_HEIGHT
    self:ApplyLayout()
end

-- Ends a drag or resize, if one is running.
function UI:StopInteraction()
    local mode = self.interaction
    if not mode then return end
    self.interaction = nil
    self.frame:StopMovingOrSizing()
    self.frame:SetUserPlaced(false) -- the position lives in RisaNotesDB only
    if mode == "size" then
        settings().width, settings().height = self.frame:GetSize()
    end
    self:SavePosition()
    self:ApplyLayout()
end

---------------------------------------------------------------------------
-- Drawing the current state
---------------------------------------------------------------------------
function UI:SetHighlightColor(r, g, b)
    self.highlight[1], self.highlight[2], self.highlight[3] = r, g, b
    for _, row in ipairs(self.rows) do row.selected:SetVertexColor(r, g, b) end
end

local function createRow(index)
    local row = CreateFrame("Button", nil, UI.listChild)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", UI.listChild, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
    row:SetPoint("RIGHT", UI.listChild, "RIGHT")

    row.selected = row:CreateTexture(nil, "BACKGROUND")
    row.selected:SetAllPoints()
    row.selected:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
    row.selected:SetBlendMode("ADD")
    row.selected:SetVertexColor(UI.highlight[1], UI.highlight[2], UI.highlight[3])

    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    row.label = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.label:SetPoint("LEFT", 6, 0)
    row.label:SetPoint("RIGHT", -4, 0)
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(false) -- long titles are cut off with "..."

    row:SetScript("OnClick", function(self) UI:SelectNote(self.noteId) end)
    row:SetScript("OnEnter", function(self)
        if self.label:IsTruncated() then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.label:GetText(), 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.rows[index] = row
    return row
end

local function newNoteLabel()
    local title = ns.state.draft.title
    return title ~= "" and title or "New Note"
end

function UI:RefreshList()
    local state = ns.state
    local notes = state:Category().notes
    local count = #notes + (state.isNew and 1 or 0)
    for i = 1, count do
        local row = self.rows[i] or createRow(i)
        local note = notes[i]
        row.noteId = note and note.id
        row.label:SetText(note and note.title or newNoteLabel())
        local selected
        if note then selected = not state.isNew and note.id == state.noteId else selected = true end
        row.selected:SetShown(selected)
        row:Show()
    end
    for i = count + 1, #self.rows do self.rows[i]:Hide() end
    self.listChild:SetHeight(math.max(1, count * ROW_HEIGHT))
    self.listChild:SetWidth(self.listScroll:GetWidth())
    self.emptyText:SetShown(count == 0)
end

function UI:UpdateButtons()
    local state = ns.state
    local canSave = state:CanSave()
    self.saveButton:SetEnabled(canSave)
    self.cancelButton:SetEnabled(canSave)
    self.deleteButton:SetEnabled(state.isNew or state.noteId ~= nil)
end

function UI:Refresh()
    if not self.frame then return end
    local state = ns.state
    local editable = state.isNew or state.noteId ~= nil
    local showing = state.categoryId .. ":" .. (state.isNew and "new" or tostring(state.noteId))

    self.loading = true -- SetText must not be read back half-updated
    if not editable then -- not the dialog's box: a prompt may be typing right now
        self.titleBox:ClearFocus()
        self.editor:ClearFocus()
    end
    self.titleBox:SetEnabled(editable)
    self.editor:SetEnabled(editable)
    if self.titleBox:GetText() ~= state.draft.title or self.showing ~= showing then
        self.titleBox:SetText(state.draft.title)
        self.titleBox:SetCursorPosition(0)
    end
    if self.editor:GetText() ~= state.draft.content or self.showing ~= showing then
        self.editor:SetText(state.draft.content)
        self.editor:SetCursorPosition(0)
        self.editorScroll:SetVerticalScroll(0)
    end
    self.showing = showing
    self.loading = false

    self.dropdown:GenerateMenu()
    self:RefreshList()
    self:UpdateButtons()
end

local function onTextChanged()
    if UI.loading then return end
    UI:Sync()
    UI:UpdateButtons()
    if ns.state.isNew then UI:RefreshList() end
    UI.editorScroll:UpdateScrollChildRect()
end

-- Scrolls so the text cursor stays visible.
local function followCursor(_, _, y, _, height)
    local scroll = UI.editorScroll
    local offset, view = scroll:GetVerticalScroll(), scroll:GetHeight()
    local top = -y
    scroll:UpdateScrollChildRect()
    if top < offset then
        scroll:SetVerticalScroll(top)
    elseif top + height > offset + view then
        scroll:SetVerticalScroll(top + height - view)
    end
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------
local function createTitleBar(frame)
    frame:SetTitle("Risa Notes")
    local level = frame.CloseButton:GetFrameLevel()
    frame.CloseButton:SetScript("OnClick", function() UI:RequestClose() end)

    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -130, 0)
    bar:SetHeight(22)
    bar:SetFrameLevel(level)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function()
        UI.interaction = "move"
        frame:StartMoving()
    end)
    bar:SetScript("OnDragStop", function() UI:StopInteraction() end)
    UI.titleBar = bar

    UI.scaleUp = button(frame, "+", 22, function() UI:SetScale(settings().scale + 0.1) end)
    UI.scaleUp:SetPoint("RIGHT", frame.CloseButton, "LEFT", -4, 0)
    UI.scaleText = button(frame, "100%", 50, function() UI:SetScale(1) end)
    UI.scaleText:SetPoint("RIGHT", UI.scaleUp, "LEFT", -1, 0)
    UI.scaleDown = button(frame, "-", 22, function() UI:SetScale(settings().scale - 0.1) end)
    UI.scaleDown:SetPoint("RIGHT", UI.scaleText, "LEFT", -1, 0)
    for _, b in ipairs({ UI.scaleUp, UI.scaleText, UI.scaleDown }) do
        b:SetHeight(18)
        b:SetFrameLevel(level)
    end
    tooltip(UI.scaleText, "Reset scale to 100%")
end

local function createCategoryBar(frame)
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", 14, -35)
    label:SetText("Category:")

    local dropdown = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("LEFT", label, "RIGHT", 12, 0)
    dropdown:SetWidth(220)
    dropdown:SetupMenu(function(_, root)
        for _, category in ipairs(ns.state.db.categories) do
            root:CreateRadio(category.name,
                function(id) return id == ns.state.categoryId end,
                function(id) UI:SelectCategory(id) end,
                category.id)
        end
        if root.SetScrollMode then root:SetScrollMode(400) end
    end)
    UI.dropdown = dropdown

    UI.addCategoryButton = button(frame, "+", 26, function() UI:PromptNewCategory() end)
    UI.addCategoryButton:SetPoint("LEFT", dropdown, "RIGHT", 12, 0)
    tooltip(UI.addCategoryButton, "New category")

    UI.categoryButton = button(frame, "", 26, function(self)
        MenuUtil.CreateContextMenu(self, categoryMenu)
    end)
    UI.categoryButton:SetPoint("LEFT", UI.addCategoryButton, "RIGHT", 4, 0)
    local gear = UI.categoryButton:CreateTexture(nil, "OVERLAY")
    gear:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    gear:SetSize(14, 14)
    gear:SetPoint("CENTER")
    UI.categoryButton.Icon = gear
    tooltip(UI.categoryButton, "Rename or delete this category")
end

local function createList(frame)
    local panel = inset(frame)
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -60)
    panel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 8, 32)
    panel:SetWidth(190)
    UI.listPanel = panel

    UI.listScroll = scrollFrame(panel, 4, -4, -22, 4)
    UI.listChild = CreateFrame("Frame", nil, UI.listScroll)
    UI.listChild:SetSize(160, 1)
    UI.listScroll:SetScrollChild(UI.listChild)
    UI.listScroll:HookScript("OnSizeChanged", function(_, width) UI.listChild:SetWidth(width) end)

    UI.emptyText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    UI.emptyText:SetPoint("TOPLEFT", 10, -12)
    UI.emptyText:SetPoint("TOPRIGHT", -10, -12)
    UI.emptyText:SetText("No notes yet.\nClick New Note.")
end

local function createEditor(frame)
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", UI.listPanel, "TOPRIGHT", 12, -8)
    label:SetText("Title:")

    local title = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    title:SetPoint("LEFT", label, "RIGHT", 12, 0)
    title:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    title:SetHeight(20)
    title:SetMaxLetters(0)
    watchFocus(title)
    title:SetScript("OnTextChanged", onTextChanged)
    title:SetScript("OnEnterPressed", function() UI.editor:SetFocus() end)
    title:SetScript("OnTabPressed", function() UI.editor:SetFocus() end)
    title:SetScript("OnEscapePressed", function() UI:Escape() end)
    UI.titleBox = title
    UI.editBoxes[#UI.editBoxes + 1] = title

    local panel = inset(frame)
    panel:SetPoint("TOPLEFT", UI.listPanel, "TOPRIGHT", 6, -30)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 32)

    local scroll = scrollFrame(panel, 8, -8, -24, 8)
    UI.editorScroll = scroll

    local editor = CreateFrame("EditBox", nil, scroll)
    editor:SetMultiLine(true)
    editor:SetMaxLetters(0)
    editor:SetMaxBytes(0)
    editor:SetFontObject("ChatFontNormal") -- font family with CJK glyphs
    editor:SetAltArrowKeyMode(false)
    editor:SetSize(420, 200)
    watchFocus(editor)
    editor:SetScript("OnTextChanged", onTextChanged)
    editor:SetScript("OnCursorChanged", followCursor)
    editor:SetScript("OnTabPressed", function() UI.titleBox:SetFocus() end)
    editor:SetScript("OnEscapePressed", function() UI:Escape() end)
    scroll:SetScrollChild(editor)
    scroll:HookScript("OnSizeChanged", function(_, width) editor:SetWidth(width) end)
    UI.editor = editor

    -- Clicking the empty part of the page puts the cursor in the text.
    local function focus()
        if editor:IsEnabled() then editor:SetFocus() end
    end
    for _, area in ipairs({ panel, scroll }) do
        area:EnableMouse(true)
        area:SetScript("OnMouseDown", focus)
    end
end

local function createBottomBar(frame)
    UI.newButton = button(frame, "New Note", 96, function() UI:NewNote() end)
    UI.newButton:SetPoint("BOTTOMLEFT", 8, 6)
    UI.deleteButton = button(frame, "Delete", 80, function() UI:ConfirmDeleteNote() end)
    UI.deleteButton:SetPoint("LEFT", UI.newButton, "RIGHT", 4, 0)
    UI.cancelButton = button(frame, "Cancel", 80, function() UI:Revert() end)
    UI.cancelButton:SetPoint("BOTTOMRIGHT", -24, 6)
    UI.saveButton = button(frame, "Save", 80, function() UI:Save() end)
    UI.saveButton:SetPoint("RIGHT", UI.cancelButton, "LEFT", -4, 0)

    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -4, 4)
    grip:SetFrameLevel(frame.CloseButton:GetFrameLevel())
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function(_, mouse)
        if mouse ~= "LeftButton" then return end
        UI.interaction = "size"
        frame:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function() UI:StopInteraction() end)
    UI.grip = grip
end

-- Escape is handled through a proxy in UISpecialFrames, so Blizzard closing
-- "special windows" asks us instead of hiding the notebook (and its draft).
local function createEscapeProxy()
    local proxy = CreateFrame("Frame", "RisaNotesEscape", UIParent)
    proxy:Hide()
    proxy:SetScript("OnHide", function(self)
        -- IsShown() stays true when only the whole UI is hidden (Alt-Z).
        if UI.closing or self:IsShown() then return end
        C_Timer.After(0, function()
            if UI.frame:IsShown() then self:Show() end
        end)
        UI:Escape()
    end)
    tinsert(UISpecialFrames, "RisaNotesEscape")
    return proxy
end

function UI:Build()
    local frame = CreateFrame("Frame", "RisaNotesFrame", UIParent, "ButtonFrameTemplate")
    frame:Hide()
    ButtonFrameTemplate_HidePortrait(frame)
    if frame.Inset then frame.Inset:Hide() end
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    self.frame = frame

    createTitleBar(frame)
    createCategoryBar(frame)
    createList(frame)
    createEditor(frame)
    createBottomBar(frame)
    self.dialog = createDialog(frame)
    local proxy = createEscapeProxy()

    frame:SetScript("OnShow", function() proxy:Show() end)
    frame:SetScript("OnHide", function(f)
        if f:IsShown() then return end -- parent hidden, window still open
        UI:StopInteraction()
        UI:ClearFocus()
        UI.closing = true
        proxy:Hide()
        UI.closing = false
    end)
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:SetScript("OnEvent", function(f, event)
        if event == "GLOBAL_MOUSE_DOWN" then
            if not f:IsMouseOver() then UI:ClearFocus() end
        else
            UI:ApplyLayout()
        end
    end)

    ns.state.onPrompt = promptUnsaved
    ns.Skins:Apply(self)
end

---------------------------------------------------------------------------
-- Open / close
---------------------------------------------------------------------------
function UI:Open()
    if not self.frame then self:Build() end
    self:ApplyLayout()
    self.frame:Show()
    self.frame:Raise()
    self:Refresh()
end

function UI:RequestClose()
    self.dialog:Cancel()
    guarded(function() self.frame:Hide() end)
end

function UI:Escape()
    if self.dialog:IsShown() then
        self.dialog:Cancel()
    else
        self:RequestClose()
    end
end

function UI:Toggle()
    if self.frame and self.frame:IsShown() then
        self:RequestClose()
    else
        self:Open()
    end
end
