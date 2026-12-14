-- Logic tests for Storage.lua and State.lua (run with tests/run.py, Lua 5.1).
local ns = ...
local Storage, State, Geometry = ns.Storage, ns.State, ns.Geometry

local tests = {}
local function test(name, fn) tests[#tests + 1] = { name, fn } end

local function eq(actual, expected, msg)
    if actual ~= expected then
        error((msg or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

local function fresh()
    local db = Storage.Initialize(nil)
    return db, State.New(db)
end

local function saved(state, title, content)
    state:NewNote()
    state:SetDraft(title, content or "")
    return state:Save()
end

-- Initialization ------------------------------------------------------------

test("first launch creates a General category and default settings", function()
    local db = Storage.Initialize(nil)
    eq(db.version, 1)
    eq(#db.categories, 1)
    eq(db.categories[1].name, "General")
    eq(#db.categories[1].notes, 0)
    eq(db.settings.scale, 1)
    eq(db.settings.width, 680)
    eq(db.settings.height, 480)
    eq(db.settings.position, nil)
end)

test("initialization keeps existing notes and is idempotent", function()
    local db = { version = 1, categories = { { id = 7, name = "Raid", notes = { { id = 3, title = "Boss", content = "a\nb" } } } } }
    Storage.Initialize(db)
    Storage.Initialize(db)
    eq(#db.categories, 1)
    eq(db.categories[1].id, 7)
    eq(db.categories[1].notes[1].content, "a\nb")
    eq(db.nextCategoryId, 8)
    eq(db.nextNoteId, 4)
end)

test("damaged data is repaired without dropping notes", function()
    local db = {
        settings = { scale = "big", width = -5, height = 0 / 0, position = { x = "a" } },
        categories = {
            [1] = { id = 1, name = "  ", notes = { [1] = { id = 1, title = 5, content = "one" }, [3] = { id = 1, title = "dup", content = "two" } } },
            [4] = { id = 1, notes = { "loose text" } },
        },
    }
    Storage.Initialize(db)
    eq(#db.categories, 2)
    eq(#db.categories[1].notes, 2)
    eq(db.categories[1].notes[1].title, "5")
    eq(db.categories[1].notes[2].content, "two")
    eq(db.categories[2].notes[1].content, "loose text")
    assert(db.categories[1].id ~= db.categories[2].id, "category ids unique")
    local n = db.categories[1].notes
    assert(n[1].id ~= n[2].id and n[2].id ~= db.categories[2].notes[1].id, "note ids unique")
    eq(db.settings.scale, 1)
    eq(db.settings.width, 680)
    eq(db.settings.height, 480)
    eq(db.settings.position, nil)
end)

test("a newer schema version is not downgraded", function()
    local db = Storage.Initialize({ version = 5 })
    eq(db.version, 5)
end)

test("unreadable categories value is set aside, not erased", function()
    local db = Storage.Initialize({ categories = "oops" })
    eq(db.recovered, "oops")
    eq(db.categories[1].name, "General")
end)

-- Categories ------------------------------------------------------------------

test("category names are trimmed, must be non-blank and unique", function()
    local db = Storage.Initialize(nil)
    local cat = Storage.CreateCategory(db, "  Raiding ")
    eq(cat.name, "Raiding")
    local none, why = Storage.CreateCategory(db, "raiding")
    eq(none, nil); eq(why, "duplicate")
    none, why = Storage.CreateCategory(db, "   ")
    eq(none, nil); eq(why, "blank")
    eq(Storage.RenameCategory(db, cat.id, "RAIDING"), true, "recasing own name")
    local ok
    ok, why = Storage.RenameCategory(db, cat.id, "general")
    eq(ok, false); eq(why, "duplicate")
    eq(Storage.FindCategory(db, cat.id).name, "RAIDING")
end)

test("the last category cannot be deleted", function()
    local db, state = fresh()
    eq(state:DeleteCategory(), false)
    eq(#db.categories, 1)
end)

test("deleting a category selects a neighbour and ids are not reused", function()
    local db, state = fresh()
    local raid = Storage.CreateCategory(db, "Raid")
    state:SelectCategory(raid.id)
    saved(state, "x")
    eq(state:DeleteCategory(), true)
    eq(state.categoryId, db.categories[1].id)
    eq(state.noteId, nil)
    assert(Storage.CreateCategory(db, "Raid").id > raid.id)
end)

-- Notes, save and cancel --------------------------------------------------------

test("a new note is not stored until saved", function()
    local db, state = fresh()
    state:NewNote()
    eq(state:CanSave(), true)
    eq(state:IsDirty(), false, "untouched new note has nothing to lose")
    eq(#db.categories[1].notes, 0)
    state:Cancel()
    eq(state.isNew, false)
    eq(state:CanSave(), false)
    eq(#db.categories[1].notes, 0)
end)

test("save commits title and content, including Chinese text", function()
    local db, state = fresh()
    saved(state, "团本笔记", "第一阶段：开减伤\nP2")
    local note = db.categories[1].notes[1]
    eq(note.title, "团本笔记")
    eq(note.content, "第一阶段：开减伤\nP2")
    eq(state.noteId, note.id)
    eq(db.settings.selectedNoteId, note.id)
    eq(state:IsDirty(), false)
end)

test("blank titles are saved as Untitled", function()
    local db, state = fresh()
    saved(state, "   ", "body")
    eq(db.categories[1].notes[1].title, "Untitled")
    eq(state.draft.title, "Untitled")
end)

test("cancel restores the saved text and dirty state tracks reverts", function()
    local db, state = fresh()
    saved(state, "a", "one")
    state:SetDraft("a", "two")
    eq(state:IsDirty(), true)
    state:SetDraft("a", "one")
    eq(state:IsDirty(), false)
    state:SetDraft("b", "two")
    state:Cancel()
    eq(state.draft.title, "a")
    eq(state.draft.content, "one")
    eq(db.categories[1].notes[1].content, "one")
end)

test("cancelling a new note returns to the previous note", function()
    local _, state = fresh()
    saved(state, "a")
    local first = state.noteId
    saved(state, "b")
    state:SelectNote(first)
    state:NewNote()
    state:Cancel()
    eq(state.noteId, first)
end)

test("deleting a note selects the next, then the previous, then nothing", function()
    local _, state = fresh()
    saved(state, "a"); local a = state.noteId
    saved(state, "b"); local b = state.noteId
    saved(state, "c"); local c = state.noteId
    state:SelectNote(b)
    state:DeleteNote(); eq(state.noteId, c)
    state:DeleteNote(); eq(state.noteId, a)
    state:DeleteNote(); eq(state.noteId, nil)
end)

-- Unsaved-change guard ----------------------------------------------------------

local function guardSetup()
    local db, state = fresh()
    saved(state, "a", "one"); local a = state.noteId
    saved(state, "b", "two"); local b = state.noteId
    state:SelectNote(a)
    state:SetDraft("a", "changed")
    local prompts, ran = 0, 0
    state.onPrompt = function() prompts = prompts + 1 end
    state:Guard(function() ran = ran + 1; state:SelectNote(b) end)
    eq(prompts, 1); eq(ran, 0); eq(state.noteId, a)
    return db, state, a, b, function() return ran end
end

test("guard: cancel aborts the navigation and keeps the draft", function()
    local _, state, a, _, ran = guardSetup()
    state:Resolve("cancel")
    eq(ran(), 0); eq(state.noteId, a); eq(state.draft.content, "changed")
    state:Resolve("discard")
    eq(ran(), 0, "a cancelled action must not run later")
end)

test("guard: save commits then continues", function()
    local db, state, _, b, ran = guardSetup()
    state:Resolve("save")
    eq(ran(), 1); eq(state.noteId, b)
    eq(db.categories[1].notes[1].content, "changed")
end)

test("guard: discard drops the draft then continues", function()
    local db, state, _, b, ran = guardSetup()
    state:Resolve("discard")
    eq(ran(), 1); eq(state.noteId, b)
    eq(db.categories[1].notes[1].content, "one")
end)

test("guard runs immediately when clean, dropping an untouched new note", function()
    local db, state = fresh()
    state:NewNote()
    local ran = false
    state:Guard(function() ran = true end)
    eq(ran, true); eq(state.isNew, false); eq(#db.categories[1].notes, 0)
end)

-- Persistence -------------------------------------------------------------------

test("selection survives a reload", function()
    local db, state = fresh()
    local raid = Storage.CreateCategory(db, "Raid")
    state:SelectCategory(raid.id)
    saved(state, "a"); local a = state.noteId
    saved(state, "b")
    state:SelectNote(a)
    local again = State.New(Storage.Initialize(db))
    eq(again.categoryId, raid.id)
    eq(again.noteId, a)
    eq(again.draft.title, "a")
end)

test("an unsaved edit survives a reload as an unsaved draft", function()
    local db, state = fresh()
    saved(state, "a", "one")
    state:SetDraft("a", "typing")
    state:StoreRecovery()
    local again = State.New(Storage.Initialize(db))
    eq(again.draft.content, "typing")
    eq(again:IsDirty(), true)
    eq(db.categories[1].notes[1].content, "one", "saved copy untouched")
    again:Cancel()
    again:StoreRecovery()
    eq(db.settings.draft, nil)
end)

test("an unsaved new note survives a reload", function()
    local db, state = fresh()
    state:NewNote()
    state:SetDraft("t", "body")
    state:StoreRecovery()
    local again = State.New(Storage.Initialize(db))
    eq(again.isNew, true)
    eq(again.draft.content, "body")
    eq(#db.categories[1].notes, 0)
end)

-- Scale and geometry --------------------------------------------------------------

test("scale is clamped to 60-150 percent", function()
    eq(Storage.ClampScale(0.1), 0.6)
    eq(Storage.ClampScale(9), 1.5)
    eq(Storage.ClampScale(0.8), 0.8)
    eq(Storage.ClampScale(0.7 + 0.1), 0.8)
    eq(Storage.ClampScale(nil), 1)
end)

test("window is centred on first launch", function()
    local w, h, x, y = Geometry.Fit({ width = 680, height = 480, scale = 1 }, 1366, 768)
    eq(w, 680); eq(h, 480); eq(x, 0); eq(y, 0)
end)

test("an off-screen position is pulled back inside the screen", function()
    local w, h, x, y = Geometry.Fit({ width = 600, height = 400, scale = 1.5, position = { x = 2000, y = -2000 } }, 1366, 768)
    eq(x + w * 1.5 / 2, 683, "right edge")
    eq(y - h * 1.5 / 2, -384, "bottom edge")
end)

test("a window too large for the screen shrinks to fit it", function()
    local w, h = Geometry.Fit({ width = 1200, height = 900, scale = 1.5 }, 1366, 768)
    assert(w * 1.5 <= 1366 + 0.001 and h * 1.5 <= 768 + 0.001)
end)

test("at minimum size on a tiny screen the title bar stays reachable", function()
    local w, h, x, y = Geometry.Fit({ width = 680, height = 480, scale = 1.5 }, 700, 400)
    eq(w, Storage.MIN_WIDTH); eq(h, Storage.MIN_HEIGHT)
    eq(x + w * 1.5 / 2, 350, "close button edge on screen")
    eq(y + h * 1.5 / 2, 200, "title bar on screen")
end)

return tests
