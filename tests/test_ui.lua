-- UI smoke tests: load the whole addon against the stub API and drive it.
local chunks = ...
local stub = assert(loadfile and loadfile(STUB_PATH))()

local tests = {}
local function test(name, fn) tests[#tests + 1] = { name, fn } end

local function eq(actual, expected, msg)
    if actual ~= expected then
        error((msg or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

-- Loads a fresh copy of the addon. `before` can set up other addons' globals.
local function boot(db, before)
    stub.install()
    _G.RisaNotesDB, _G.RisaNotesFrame, _G.EllesmereUI, _G.ElvUI = db, nil, nil, nil
    _G.SLASH_NOTES1, _G.SLASH_NOTES2, _G.SLASH_RISANOTESALIAS1 = nil, nil, nil
    if before then before() end
    local ns = {}
    for i = 1, #chunks do chunks[i]("RisaNotes", ns) end
    stub.event("ADDON_LOADED", "RisaNotes")
    stub.event("PLAYER_LOGIN")
    local function slash(msg) SlashCmdList.RISANOTES(msg or "") end
    return ns, ns.UI, slash
end

local function open(db, before)
    local ns, ui, slash = boot(db, before)
    slash()
    return ui, slash, ns
end

local function makeNote(ui, title, content)
    ui.newButton:click()
    ui.titleBox:type(title)
    ui.editor:type(content or "")
    ui.saveButton:click()
end

local function notes() return RisaNotesDB.categories[1].notes end
local function dialogButton(ui, label)
    assert(ui.dialog:IsShown(), "no dialog open")
    for _, b in ipairs(ui.dialog.buttons) do
        if b:IsShown() and b:GetText() == label then return b:click() end
    end
    error("no dialog button " .. label)
end

test("nothing is created or shown at login; /risanotes toggles", function()
    local _, ui, slash = boot()
    eq(ui.frame, nil)
    slash(); eq(ui.frame:IsShown(), true)
    local frame = ui.frame
    eq(frame.title, "Risa Notes")
    slash(); eq(ui.frame:IsShown(), false)
    slash(); eq(ui.frame, frame, "frames are reused")
    eq(ui.saveButton:IsEnabled(), false)
    eq(ui.editor:IsEnabled(), false, "no note selected")
end)

test("create, save, cancel and delete a note", function()
    local ui = open()
    ui.newButton:click()
    eq(ui.editor:IsEnabled(), true)
    eq(ui.saveButton:IsEnabled(), true)
    eq(#notes(), 0)
    ui.titleBox:type("Boss")
    ui.editor:type("P1\nP2")
    ui.saveButton:click()
    eq(notes()[1].content, "P1\nP2")
    eq(ui.saveButton:IsEnabled(), false)
    ui.editor:type("changed")
    eq(ui.cancelButton:IsEnabled(), true)
    ui.cancelButton:click()
    eq(ui.editor:GetText(), "P1\nP2")
    ui.deleteButton:click()
    dialogButton(ui, "Cancel"); eq(#notes(), 1)
    ui.deleteButton:click()
    dialogButton(ui, "Delete"); eq(#notes(), 0)
    eq(ui.editor:GetText(), "")
end)

test("switching notes with unsaved changes prompts", function()
    local ui = open()
    makeNote(ui, "a", "one")
    makeNote(ui, "b", "two")
    ui.rows[1]:click()
    ui.editor:type("dirty")
    ui.rows[2]:click()
    dialogButton(ui, "Cancel")
    eq(ui.editor:GetText(), "dirty")
    ui.rows[2]:click()
    dialogButton(ui, "Discard")
    eq(ui.editor:GetText(), "two")
    eq(notes()[1].content, "one")
    ui.editor:type("two!")
    ui.rows[1]:click()
    dialogButton(ui, "Save")
    eq(notes()[2].content, "two!")
    eq(ui.editor:GetText(), "one")
end)

test("slash, close button and Escape all protect unsaved changes", function()
    local ui, slash = open()
    makeNote(ui, "a", "one")
    ui.editor:type("dirty")
    for _, close in ipairs({ slash, function() ui.frame.CloseButton:click() end, stub.escape }) do
        close()
        eq(ui.frame:IsShown(), true)
        dialogButton(ui, "Cancel")
        eq(ui.editor:GetText(), "dirty")
    end
    ui.editor:SetFocus()
    stub.escape()
    eq(ui.dialog:IsShown(), true, "escape from the editor prompts")
    stub.escape()
    eq(ui.dialog:IsShown(), false, "escape cancels the prompt")
    eq(ui.frame:IsShown(), true)
    stub.escape()
    dialogButton(ui, "Discard")
    eq(ui.frame:IsShown(), false)
    eq(notes()[1].content, "one")
end)

test("Escape closes a clean window, repeatedly", function()
    local ui, slash = open()
    for _ = 1, 3 do
        stub.escape()
        eq(ui.frame:IsShown(), false)
        slash()
        eq(ui.frame:IsShown(), true)
    end
end)

test("hiding the whole UI (Alt-Z) does not close the window", function()
    local ui = open()
    RisaNotesEscape:fire("OnHide") -- parent hidden: the proxy stays "shown"
    eq(ui.frame:IsShown(), true)
end)

test("categories: create, duplicate rejection, rename, delete", function()
    local ui = open()
    ui.addCategoryButton:click()
    ui.dialog.input:type("general")
    dialogButton(ui, "Create")
    eq(ui.dialog:IsShown(), true, "stays open on duplicate")
    ui.dialog.input:type("  ")
    dialogButton(ui, "Create")
    eq(ui.dialog:IsShown(), true, "stays open on blank")
    ui.dialog.input:type("团本")
    dialogButton(ui, "Create")
    eq(#RisaNotesDB.categories, 2)
    eq(RisaNotesDB.settings.selectedCategoryId, RisaNotesDB.categories[2].id)

    ui.categoryButton:click()
    stub.contextMenu[1].pick()
    ui.dialog.input:type("Raid")
    dialogButton(ui, "Rename")
    eq(RisaNotesDB.categories[2].name, "Raid")

    ui.categoryButton:click()
    stub.contextMenu[2].pick()
    dialogButton(ui, "Delete")
    eq(#RisaNotesDB.categories, 1)
    ui.categoryButton:click()
    eq(stub.contextMenu[2].enabled, false, "cannot delete the last category")
end)

test("switching category with unsaved changes prompts and can abort", function()
    local ui = open()
    ui.addCategoryButton:click()
    ui.dialog.input:type("Raid")
    dialogButton(ui, "Create")
    makeNote(ui, "a", "one")
    ui.editor:type("dirty")
    ui.dropdown.menu[1].pick()
    dialogButton(ui, "Cancel")
    eq(ui.editor:GetText(), "dirty")
    ui.dropdown:GenerateMenu()
    ui.dropdown.menu[1].pick()
    dialogButton(ui, "Discard")
    eq(RisaNotesDB.settings.selectedCategoryId, RisaNotesDB.categories[1].id)
end)

test("scale buttons, percentage reset, limits and slash scale/reset", function()
    local ui, slash = open()
    ui.scaleDown:click(); eq(ui.frame:GetScale(), 0.9); eq(ui.scaleText:GetText(), "90%")
    ui.scaleText:click(); eq(ui.frame:GetScale(), 1)
    slash("scale 0.6"); eq(ui.scaleDown:IsEnabled(), false); eq(ui.scaleUp:IsEnabled(), true)
    slash("scale 150%"); eq(ui.frame:GetScale(), 1.5); eq(ui.scaleUp:IsEnabled(), false)
    slash("scale 80"); eq(RisaNotesDB.settings.scale, 0.8)
    slash("scale banana"); eq(RisaNotesDB.settings.scale, 0.8)
    makeNote(ui, "keep")
    RisaNotesDB.settings.width, RisaNotesDB.settings.position = 900, { x = 100, y = 50 }
    slash("reset")
    eq(RisaNotesDB.settings.scale, 1)
    eq(RisaNotesDB.settings.width, 680)
    eq(RisaNotesDB.settings.position, nil)
    eq(#notes(), 1)
    slash("help")
    assert(#stub.printed > 3)
end)

test("drag and resize are saved; dropping the mouse stops them", function()
    local ui = open()
    ui.titleBar:fire("OnDragStart")
    ui.frame.cx, ui.frame.cy = 783, 434
    ui.titleBar:fire("OnDragStop")
    eq(RisaNotesDB.settings.position.x, 100)
    eq(RisaNotesDB.settings.position.y, 50)
    ui.grip:fire("OnMouseDown", "LeftButton")
    ui.frame:SetSize(800, 500)
    ui.grip:fire("OnMouseUp", "LeftButton")
    eq(RisaNotesDB.settings.width, 800)
    stub.event("DISPLAY_SIZE_CHANGED")
    stub.event("UI_SCALE_CHANGED")
end)

test("clicking outside the window releases keyboard focus", function()
    local ui = open()
    makeNote(ui, "a")
    ui.editor:SetFocus()
    ui.frame.mouseOver = true
    stub.event("GLOBAL_MOUSE_DOWN")
    eq(ui.editor:HasFocus(), true)
    ui.frame.mouseOver = false
    stub.event("GLOBAL_MOUSE_DOWN")
    eq(ui.editor:HasFocus(), false)
end)

test("unsaved text is restored after a reload", function()
    local ui = open()
    makeNote(ui, "a", "one")
    ui.editor:type("unsaved")
    stub.event("PLAYER_LOGOUT")
    local again = open(RisaNotesDB)
    eq(again.editor:GetText(), "unsaved")
    eq(again.saveButton:IsEnabled(), true)
    eq(notes()[1].content, "one")
end)

test("logging out without opening keeps a stored draft", function()
    local ui = open()
    makeNote(ui, "a", "one")
    ui.editor:type("unsaved")
    stub.event("PLAYER_LOGOUT")
    boot(RisaNotesDB)
    stub.event("PLAYER_LOGOUT")
    eq(RisaNotesDB.settings.draft.content, "unsaved")
end)

test("the command is /risanotes only; another addon's /notes is untouched", function()
    boot(nil, function()
        _G.SLASH_NOTES1, _G.SLASH_NOTES2 = "/note", "/notes"
    end)
    eq(SLASH_RISANOTES1, "/risanotes")
    eq(SLASH_RISANOTES2, nil)
    eq(SLASH_NOTES2, "/notes")
    eq(SLASH_RISANOTESALIAS1, nil, "/notes belongs to the other addon")
end)

test("EllesmereUI skin is applied through its public API", function()
    local callback, skinned = nil, {}
    local ui = open(nil, function()
        _G.EllesmereUI = { RegisterSkin = function(name, fn) eq(name, "RisaNotes"); callback = fn end }
    end)
    local S = setmetatable({ GetAccentColor = function() return 0, 1, 0 end }, {
        __index = function(_, method)
            return function(...) skinned[method] = (skinned[method] or 0) + 1 end
        end })
    callback(S)
    for _, method in ipairs({ "Shell", "Button", "CloseButton", "EditBox", "Dropdown", "ScrollBar", "Panel" }) do
        assert(skinned[method], method .. " was not called")
    end
    assert(ui.frame:IsShown())
end)

test("a failing skin never stops the notebook from opening", function()
    local ui = open(nil, function()
        _G.EllesmereUI = { RegisterSkin = function(_, fn)
            fn(setmetatable({}, { __index = function() return function() error("boom") end end }))
        end }
    end)
    eq(ui.frame:IsShown(), true)
    ui = open(nil, function() _G.ElvUI = { {} } end) -- broken ElvUI engine
    eq(ui.frame:IsShown(), true)
    ui = open(nil, function() _G.EllesmereUI = { RegisterSkin = function() error("boom") end } end)
    eq(ui.frame:IsShown(), true)
end)

test("ElvUI takes priority over EllesmereUI", function()
    local elvCalls, registered = 0, false
    local engine = setmetatable({}, { __index = function(_, k)
        if k == "GetModule" then
            return function() return setmetatable({}, { __index = function()
                return function() elvCalls = elvCalls + 1 end end }) end
        end
    end })
    open(nil, function()
        _G.ElvUI = { engine }
        _G.EllesmereUI = { RegisterSkin = function() registered = true end }
    end)
    assert(elvCalls > 0, "ElvUI handlers called")
    eq(registered, false)
end)

test("Delete on a typed but unsaved new note asks first", function()
    local ui = open()
    ui.newButton:click()
    ui.editor:type("important")
    ui.deleteButton:click()
    dialogButton(ui, "Cancel")
    eq(ui.editor:GetText(), "important")
    ui.deleteButton:click()
    dialogButton(ui, "Delete")
    eq(ui.editor:GetText(), "")
    eq(#notes(), 0)
end)

test("name box keeps the keyboard after discarding into an empty category", function()
    local ui = open()
    ui.newButton:click()
    ui.editor:type("x")
    ui.addCategoryButton:click()
    dialogButton(ui, "Discard")
    eq(ui.dialog.input:HasFocus(), true)
end)

test("with Details, /notes is taken over through Details' own hook", function()
    local calls = {}
    local ui = select(2, boot(nil, function()
        _G.SLASH_NOTES1 = "/notes" -- as Details! does
        _G.Details = { ReplaceNoteCommand = function(_, object, member, command)
            calls[#calls + 1] = { object[member], command }
            return true
        end }
    end))
    _G.Details = nil
    eq(SLASH_RISANOTESALIAS1, nil, "the hook is used, not a second /notes")
    eq(#calls, 1, "registered once (a second call would unregister)")
    eq(calls[1][2], "NOTES", "/note and /notepad stay with Details")
    calls[1][1](); eq(ui.frame:IsShown(), true)
    calls[1][1](); eq(ui.frame:IsShown(), false)
end)

test("a changed or broken Details hook does not break loading", function()
    local _, ui, slash = boot(nil, function()
        _G.Details = { ReplaceNoteCommand = function() error("boom") end }
    end)
    _G.Details = nil
    slash()
    eq(ui.frame:IsShown(), true)
end)

test("without Details, /notes works when no other addon uses it", function()
    local _, ui = boot()
    eq(SLASH_RISANOTESALIAS1, "/notes")
    SlashCmdList.RISANOTESALIAS(""); eq(ui.frame:IsShown(), true)
    SlashCmdList.RISANOTESALIAS(""); eq(ui.frame:IsShown(), false)
end)

return tests
