-- Risa Notes: selection, the edit draft, the unsaved-change guard and window
-- geometry. Pure Lua, no WoW API.
local _, ns = ...
local Storage = ns.Storage

local State = {}
State.__index = State
ns.State = State

function State.New(db)
    local self = setmetatable({ db = db, draft = { title = "", content = "" }, isNew = false }, State)
    local settings = db.settings
    local category = Storage.FindCategory(db, settings.selectedCategoryId) or db.categories[1]
    local recovery = settings.draft
    if recovery then
        category = Storage.FindCategory(db, recovery.categoryId) or category
    end
    self.categoryId = category.id
    local wanted = recovery and recovery.noteId or settings.selectedNoteId
    local note = Storage.FindNote(category, wanted) or category.notes[1]
    self:Load(note and note.id)

    -- Restore text that was still unsaved at the last logout or /reload.
    if recovery and type(recovery.title) == "string" and type(recovery.content) == "string" then
        if not (note and note.id == recovery.noteId) then self:NewNote() end
        self:SetDraft(recovery.title, recovery.content)
    end
    return self
end

function State:Category()
    return Storage.FindCategory(self.db, self.categoryId)
end

function State:Note()
    return Storage.FindNote(self:Category(), self.noteId)
end

function State:Remember()
    self.db.settings.selectedCategoryId = self.categoryId
    self.db.settings.selectedNoteId = self.noteId
end

-- Shows a saved note (or nothing) and drops the current draft.
function State:Load(noteId)
    self.noteId = noteId
    self.isNew = false
    local note = self:Note()
    if not note then self.noteId = nil end
    self.draft.title = note and note.title or ""
    self.draft.content = note and note.content or ""
    self:Remember()
end

function State:SelectCategory(id)
    local category = Storage.FindCategory(self.db, id)
    if not category then return end
    self.categoryId = id
    self:Load(category.notes[1] and category.notes[1].id)
end

function State:SelectNote(id)
    self:Load(id)
end

function State:NewNote()
    self.returnNoteId = self.noteId or self.returnNoteId
    self.noteId = nil
    self.isNew = true
    self.draft.title, self.draft.content = "", ""
    self:Remember()
end

function State:SetDraft(title, content)
    if not (self.isNew or self.noteId) then return end
    self.draft.title, self.draft.content = title, content
end

-- True when leaving now would lose text.
function State:IsDirty()
    local note = self:Note()
    if self.isNew then
        return self.draft.title ~= "" or self.draft.content ~= ""
    end
    return note ~= nil and (self.draft.title ~= note.title or self.draft.content ~= note.content)
end

function State:CanSave()
    return self.isNew or self:IsDirty()
end

function State:Save()
    if not self:CanSave() then return false end
    local title = self.draft.title
    if Storage.Trim(title) == "" then title = "Untitled" end
    local note = self:Note()
    if self.isNew then
        note = Storage.CreateNote(self.db, self:Category(), title, self.draft.content)
    else
        note.title, note.content = title, self.draft.content
    end
    self:Load(note.id)
    return true
end

function State:Cancel()
    if self.isNew then
        local category = self:Category()
        local previous = Storage.FindNote(category, self.returnNoteId) or category.notes[1]
        self:Load(previous and previous.id)
    else
        self:Load(self.noteId)
    end
end

-- Runs action now if nothing would be lost; otherwise holds it and calls
-- self.onPrompt, which must answer with Resolve("save" | "discard" | "cancel").
function State:Guard(action)
    if self:IsDirty() then
        self.pending = action
        if self.onPrompt then self.onPrompt() end
        return false
    end
    if self.isNew then self:Cancel() end
    action()
    return true
end

function State:Resolve(choice)
    local action = self.pending
    self.pending = nil
    if not action or choice == "cancel" then return end
    if choice == "save" then
        self:Save()
    elseif choice == "discard" then
        self:Cancel()
    else
        return
    end
    action()
end

function State:DeleteNote()
    if self.isNew then
        self:Cancel()
        return true
    end
    local deleted, nextId = Storage.DeleteNote(self:Category(), self.noteId)
    if deleted then self:Load(nextId) end
    return deleted
end

function State:DeleteCategory()
    local deleted, nextId = Storage.DeleteCategory(self.db, self.categoryId)
    if deleted then self:SelectCategory(nextId) end
    return deleted
end

-- Called at logout: unsaved text is kept aside (not saved into the note).
function State:StoreRecovery()
    if self:IsDirty() then
        self.db.settings.draft = {
            categoryId = self.categoryId,
            noteId = self.noteId,
            title = self.draft.title,
            content = self.draft.content,
        }
    else
        self.db.settings.draft = nil
    end
end

local Geometry = {}
ns.Geometry = Geometry

local function fitAxis(size, minSize, scale, screen, centre, alignHigh)
    size = math.max(minSize, math.min(size, screen / scale))
    local slack = (screen - size * scale) / 2
    if slack < 0 then
        -- Still too big: keep the top edge / right edge (title bar, close) visible.
        return size, alignHigh and slack or -slack
    end
    return size, math.max(-slack, math.min(slack, centre))
end

-- Returns width and height (window units) and the centre offset from the screen
-- centre (screen units). Saved settings are not modified.
function Geometry.Fit(settings, screenWidth, screenHeight)
    local scale = settings.scale
    local position = settings.position
    local width, x = fitAxis(settings.width, Storage.MIN_WIDTH, scale, screenWidth, position and position.x or 0, true)
    local height, y = fitAxis(settings.height, Storage.MIN_HEIGHT, scale, screenHeight, position and position.y or 0, true)
    return width, height, x, y
end
