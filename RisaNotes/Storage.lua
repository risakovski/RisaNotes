-- Risa Notes: SavedVariables schema, validation and data operations.
-- Pure Lua (no WoW API), so it can be tested outside the game.
local _, ns = ...

local Storage = {}
ns.Storage = Storage

Storage.VERSION = 1
Storage.MIN_SCALE, Storage.MAX_SCALE = 0.6, 1.5
Storage.DEFAULT_WIDTH, Storage.DEFAULT_HEIGHT = 680, 480
Storage.MIN_WIDTH, Storage.MIN_HEIGHT = 540, 340

local function isNumber(v)
    -- excludes NaN and infinities
    return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

local function isId(v)
    return isNumber(v) and v >= 1 and v == math.floor(v)
end

local function trim(s)
    return (tostring(s or ""):match("^%s*(.-)%s*$"))
end
Storage.Trim = trim

local function text(v)
    if type(v) == "string" then return v end
    if type(v) == "number" then return tostring(v) end
    return ""
end

function Storage.ClampScale(v)
    if not isNumber(v) then return 1 end
    v = math.floor(v * 100 + 0.5) / 100
    return math.max(Storage.MIN_SCALE, math.min(Storage.MAX_SCALE, v))
end

-- Values of a possibly sparse or hand-edited array, numeric keys in order first.
local function values(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        local na, nb = type(a) == "number", type(b) == "number"
        if na and nb then return a < b end
        if na ~= nb then return na end
        return tostring(a) < tostring(b)
    end)
    local out = {}
    for i, k in ipairs(keys) do out[i] = t[k] end
    return out
end

-- Gives every item a unique positive integer id and returns the next free one.
local function assignIds(items, nextId)
    nextId = isId(nextId) and nextId or 1
    for _, item in ipairs(items) do
        if isId(item.id) and item.id >= nextId then nextId = item.id + 1 end
    end
    local seen = {}
    for _, item in ipairs(items) do
        if not isId(item.id) or seen[item.id] then
            item.id = nextId
            nextId = nextId + 1
        end
        seen[item.id] = true
    end
    return nextId
end

local function normaliseSettings(s)
    s.scale = Storage.ClampScale(s.scale)
    if not isNumber(s.width) or s.width < Storage.MIN_WIDTH then s.width = Storage.DEFAULT_WIDTH end
    if not isNumber(s.height) or s.height < Storage.MIN_HEIGHT then s.height = Storage.DEFAULT_HEIGHT end
    local p = s.position
    if type(p) ~= "table" or not isNumber(p.x) or not isNumber(p.y) then s.position = nil end
    if not isId(s.selectedCategoryId) then s.selectedCategoryId = nil end
    if not isId(s.selectedNoteId) then s.selectedNoteId = nil end
    if type(s.draft) ~= "table" then s.draft = nil end
end

-- Creates or repairs the database in place. Valid data is never overwritten.
function Storage.Initialize(db)
    if type(db) ~= "table" then db = {} end
    if not isNumber(db.version) or db.version < Storage.VERSION then db.version = Storage.VERSION end

    if type(db.settings) ~= "table" then db.settings = {} end
    normaliseSettings(db.settings)

    if db.categories ~= nil and type(db.categories) ~= "table" then
        db.recovered = db.categories
        db.categories = nil
    end

    local categories, allNotes = {}, {}
    for _, category in ipairs(values(db.categories or {})) do
        if type(category) == "table" then
            category.name = trim(text(category.name))
            if category.name == "" then category.name = "Unnamed" end
            local notes = {}
            local stored = category.notes
            if type(stored) == "string" then stored = { stored } end
            for _, note in ipairs(values(type(stored) == "table" and stored or {})) do
                if type(note) == "string" then note = { content = note } end
                if type(note) == "table" then
                    note.title, note.content = text(note.title), text(note.content)
                    if trim(note.title) == "" then note.title = "Untitled" end
                    notes[#notes + 1] = note
                    allNotes[#allNotes + 1] = note
                end
            end
            category.notes = notes
            categories[#categories + 1] = category
        end
    end
    db.categories = categories
    db.nextCategoryId = assignIds(categories, db.nextCategoryId)
    db.nextNoteId = assignIds(allNotes, db.nextNoteId)

    if #categories == 0 then
        categories[1] = { id = db.nextCategoryId, name = "General", notes = {} }
        db.nextCategoryId = db.nextCategoryId + 1
    end
    return db
end

local function findById(list, id)
    for index, item in ipairs(list) do
        if item.id == id then return item, index end
    end
end

function Storage.FindCategory(db, id)
    return findById(db.categories, id)
end

function Storage.FindNote(category, id)
    if category then return findById(category.notes, id) end
end

-- Returns the cleaned name, or nil plus "blank" / "duplicate".
function Storage.CheckCategoryName(db, name, ownId)
    name = trim(name)
    if name == "" then return nil, "blank" end
    local lower = name:lower()
    for _, category in ipairs(db.categories) do
        if category.id ~= ownId and category.name:lower() == lower then return nil, "duplicate" end
    end
    return name
end

function Storage.CreateCategory(db, name)
    local clean, why = Storage.CheckCategoryName(db, name)
    if not clean then return nil, why end
    local category = { id = db.nextCategoryId, name = clean, notes = {} }
    db.nextCategoryId = db.nextCategoryId + 1
    db.categories[#db.categories + 1] = category
    return category
end

function Storage.RenameCategory(db, id, name)
    local category = findById(db.categories, id)
    if not category then return false, "missing" end
    local clean, why = Storage.CheckCategoryName(db, name, id)
    if not clean then return false, why end
    category.name = clean
    return true
end

-- Removes list[index]; returns the id that should be selected afterwards.
local function removeAt(list, index)
    table.remove(list, index)
    local neighbour = list[index] or list[index - 1]
    return neighbour and neighbour.id
end

function Storage.DeleteCategory(db, id)
    local _, index = findById(db.categories, id)
    if not index or #db.categories <= 1 then return false end
    return true, removeAt(db.categories, index)
end

function Storage.CreateNote(db, category, title, content)
    local note = { id = db.nextNoteId, title = title, content = content }
    db.nextNoteId = db.nextNoteId + 1
    category.notes[#category.notes + 1] = note
    return note
end

function Storage.DeleteNote(category, id)
    local _, index = findById(category.notes, id)
    if not index then return false end
    return true, removeAt(category.notes, index)
end
