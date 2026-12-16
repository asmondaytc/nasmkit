-- mod-version:3
-- edit_test.lua - formatting (nasmkit:format, tools/nkfmt) and snippets
-- (Tab, Shift+Tab, Esc, nasmkit:insert-snippet, your own snippets file).
-- Results go to $NK_TEST_RESULT, one "name ok|FAIL detail" line each; $NK_TMP
-- is scratch. Runs in its own headless Lite XL (tests/run.sh).
local core    = require "core"
local command = require "core.command"
local keymap  = require "core.keymap"

core.add_thread(function()
  coroutine.yield(0.5)
  local f = io.open(os.getenv("NK_TEST_RESULT"), "w")
  local function check(name, cond, detail)
    f:write(name, cond and " ok" or " FAIL", " ", tostring(detail or ""):gsub("\n", "\\n"), "\n"); f:flush()
  end
  local ok, err = pcall(function()
    local nk = require("plugins.nasmkit").nk
    local ed = nk.modules.edit
    check("loaded", type(ed) == "table" and type(ed.format_doc) == "function", type(ed))
    local root, tmp = os.getenv("NK_ROOT"), os.getenv("NK_TMP")
    os.execute("mkdir -p '" .. tmp .. "'")
    local function read(p) local h = io.open(p, "rb"); local s = h:read("a"); h:close(); return s end
    local function write(p, s) local h = io.open(p, "wb"); h:write(s); h:close() end
    local function text(doc) return table.concat(doc.lines) end
    local function wait_format()
      for _ = 1, 200 do
        if not ed.is_formatting() then return end
        coroutine.yield(0.05)
      end
    end
    local function open(path, content)
      write(path, content)
      local doc = core.open_doc(path)
      local dv = core.root_view:open_doc(doc)
      core.set_active_view(dv)
      coroutine.yield(0.1)
      return doc, dv
    end
    local function key(k, shift)
      if shift then keymap.on_key_pressed("left shift") end
      keymap.on_key_pressed(k)
      if shift then keymap.on_key_released("left shift") end
    end
    local function type_text(s)
      for ch in s:gmatch(".") do core.root_view:on_text_input(ch) end
    end
    local function selected(doc)
      local l1, c1, l2, c2 = doc:get_selection(true)
      return doc:get_text(l1, c1, l2, c2)
    end

    -- formatting: the whole file, exactly as tools/nkfmt does it -----------------
    local messy = read(root .. "/tests/nkfmt/messy.asm")
    local want = read(root .. "/tests/nkfmt/messy.out")
    local doc = open(tmp .. "/messy.asm", messy)
    doc:set_selection(36, 3)                       -- "   mov rax,   1"
    check("format-line-before", doc.lines[36] == "   mov rax,   1\n", doc.lines[36])
    command.perform("nasmkit:format")
    wait_format()
    check("format-whole-file", text(doc) == want, text(doc):sub(1, 300))
    local line, col = doc:get_selection()
    check("format-caret-same-line", line == 36 and col == 8, line .. ":" .. col)
    doc:undo()
    check("format-one-undo", text(doc) == messy, text(doc):sub(1, 200))
    doc:redo()
    check("format-redo", text(doc) == want, "")
    doc:undo()

    -- only the selected lines (the proc body, lines 34-40) change
    doc:set_selection(34, 3, 41, 1)
    command.perform("nasmkit:format")
    wait_format()
    local wl, ml = {}, {}
    for l in want:gmatch("([^\n]*)\n") do table.insert(wl, l .. "\n") end
    for l in messy:gmatch("([^\n]*)\n") do table.insert(ml, l .. "\n") end
    local good, bad = true, ""
    for i = 1, #doc.lines do
      local expect = (i >= 34 and i <= 40) and wl[i] or ml[i]
      if doc.lines[i] ~= expect then good = false; bad = i .. ": " .. doc.lines[i]; break end
    end
    check("format-selection-only", good, bad)
    check("format-selection-changed", doc.lines[35] == "    .if rax  ==  0                      ; zero?\n"
          and doc.lines[33] == "uses rbx\n", doc.lines[35])
    doc:undo()
    check("format-selection-one-undo", text(doc) == messy, "")

    -- a file nkfmt does not touch at all stays unmodified
    local tidy = open(tmp .. "/tidy.asm", want)
    command.perform("nasmkit:format")
    wait_format()
    check("format-nothing-to-do", not tidy:is_dirty() and text(tidy) == want, tostring(tidy:is_dirty()))

    -- snippets -----------------------------------------------------------------------
    local sdoc = open(tmp .. "/snip.asm", "\n")
    sdoc:set_selection(1, 1)
    type_text("proc")
    key("tab")
    check("snippet-proc", text(sdoc) == "proc name, arg\n    uses rbx\n    \nendproc\n", text(sdoc))
    check("snippet-proc-first-stop", selected(sdoc) == "name", selected(sdoc))
    type_text("add2")
    key("tab")
    check("snippet-next-stop", selected(sdoc) == "arg", selected(sdoc))
    type_text("a, b")
    key("tab", true)
    check("snippet-shift-tab-back", selected(sdoc) == "add2", selected(sdoc))
    key("tab"); key("tab")
    check("snippet-third-stop", selected(sdoc) == "rbx" and select(1, sdoc:get_selection()) == 2, selected(sdoc))
    key("tab")
    local l, c = sdoc:get_selection()
    check("snippet-last-stop", l == 3 and c == 5 and ed.session() == nil, l .. ":" .. c)
    check("snippet-proc-text", text(sdoc) == "proc add2, a, b\n    uses rbx\n    \nendproc\n", text(sdoc))
    -- one undo removes the whole expansion (and the typing after it is separate)
    type_text("nop")
    sdoc:undo()
    check("snippet-typing-own-undo", sdoc.lines[3] == "    \n", sdoc.lines[3])

    -- .if inside the body: indented like its line; Esc leaves, Tab then indents
    sdoc:set_selection(3, 5)
    type_text(".if")
    key("tab")
    check("snippet-if-indented", sdoc.lines[3] == "    .if rax == 0\n" and sdoc.lines[4] == "        \n"
          and sdoc.lines[5] == "    .endif\n", text(sdoc))
    check("snippet-if-stop", selected(sdoc) == "rax == 0", selected(sdoc))
    key("escape")
    check("snippet-esc-leaves", ed.session() == nil, "")
    sdoc:set_selection(4, 9)
    key("tab")
    check("tab-indents-without-snippet", sdoc.lines[4]:match("^%s+\n$") and #sdoc.lines[4] > 9, string.format("%q", sdoc.lines[4]))

    -- a nasmkit macro: its syntax from its note, the arguments as tab stops
    local mdoc = open(tmp .. "/macro.asm", "    \n")
    mdoc:set_selection(1, 5)
    type_text("mem_copy")
    key("tab")
    check("snippet-macro", mdoc.lines[1] == "    mem_copy DST, SRC, N\n", mdoc.lines[1])
    check("snippet-macro-first-arg", selected(mdoc) == "DST", selected(mdoc))
    type_text("rdi")
    key("tab")                                     -- (rdi is a whole word: on to SRC)
    check("snippet-macro-next-arg", selected(mdoc) == "SRC", selected(mdoc) .. " | " .. mdoc.lines[1])
    -- the completion list inside a tab stop: Tab completes the word first
    type_text("cvttsd2")
    coroutine.yield(0.1)
    key("tab")
    check("snippet-tab-completes-in-stop", mdoc.lines[1] == "    mem_copy rdi, cvttsd2si, N\n" and ed.session() ~= nil, mdoc.lines[1])
    key("tab")
    check("snippet-macro-last-arg", selected(mdoc) == "N" and ed.session() == nil, selected(mdoc))
    check("macro-body-optional", ed.macro_body("buf_hex", "buf_hex B, N [, W]") == "buf_hex ${1:B}, ${2:N}"
          and ed.macro_body("rand", "rand") == "rand", ed.macro_body("buf_hex", "buf_hex B, N [, W]"))

    -- no snippet: Tab completes with the autocomplete plugin as before
    local adoc = open(tmp .. "/ac.asm", "    \n")
    adoc:set_selection(1, 5)
    type_text("str_fi")
    local acok, ac = pcall(require, "plugins.autocomplete")
    coroutine.yield(0.1)
    check("autocomplete-open", acok and ac.is_open(), acok and tostring(ac.is_open()) or tostring(ac))
    key("tab")
    check("tab-completes", adoc.lines[1]:match("^    str_fi%w") ~= nil and not adoc.lines[1]:find(","), adoc.lines[1])
    -- and the completed word is a snippet word: Tab again expands it
    local word = adoc.lines[1]:match("^%s*(%S+)")
    adoc:set_selection(1, #adoc.lines[1])
    key("tab")
    local s = ed.find_snippet(word)
    check("complete-then-expand", s ~= nil and adoc.lines[1]:find(",") ~= nil, adoc.lines[1])

    -- a plain text file: Tab after "proc" is just Tab
    local tdoc = open(tmp .. "/notes.txt", "proc\n")
    tdoc:set_selection(1, 5)
    key("tab")
    check("no-snippet-in-text-files", tdoc.lines[1]:match("^proc%s+\n$") ~= nil, tdoc.lines[1])

    -- your own snippets: LITE_USERDIR/nasmkit_snippets.lua (here the test's)
    write(USERDIR .. "/nasmkit_snippets.lua", [[
return {
  { trigger = "hello", desc = "say hello", body = 'print_lit "${1:Hello}", 10${0}' },
  bye = "quit ${1:0}",
}]])
    local udoc = open(tmp .. "/user.asm", "\n")
    udoc:set_selection(1, 1)
    type_text("hello")
    key("tab")
    check("user-snippet", udoc.lines[1] == 'print_lit "Hello", 10\n' and selected(udoc) == "Hello", udoc.lines[1])
    key("tab")
    local ul, uc = udoc:get_selection()
    check("user-snippet-final-stop", ul == 1 and uc == #'print_lit "Hello", 10' + 1, ul .. ":" .. uc)
    check("user-snippet-short-form", ed.find_snippet("bye") and ed.find_snippet("bye").body == "quit ${1:0}", "")
    local names = {}
    for _, sn in ipairs(ed.all_snippets()) do names[sn.trigger] = sn.source end
    check("snippet-list", names.hello == "user" and names.proc == "built-in" and names.mem_copy == "macro"
          and names[".while"] and names.testcase and names.struc and names.opts and names._start and names.sections, "")

    -- Ctrl+Alt+S: pick one from the command view
    udoc:insert(1, #udoc.lines[1], "\n")
    udoc:set_selection(2, 1)
    command.perform("nasmkit:insert-snippet")
    check("insert-snippet-view", core.active_view == core.command_view, tostring(core.active_view))
    core.command_view:set_text("struc")
    core.command_view:update_suggestions()
    command.perform("command:submit")
    coroutine.yield(0.1)
    check("insert-snippet", text(udoc):find('^print_lit "Hello", 10\nstruc Name\n  %.field: resq 1\nendstruc\n$') ~= nil, text(udoc))
    check("insert-snippet-stop", selected(udoc) == "Name", selected(udoc))
    os.remove(USERDIR .. "/nasmkit_snippets.lua")
    -- nasmkit:edit-snippets makes the file with a working example
    command.perform("nasmkit:edit-snippets")
    coroutine.yield(0.1)
    local loop = ed.find_snippet("loop")
    check("edit-snippets-example", core.active_view.doc and core.active_view.doc.abs_filename == USERDIR .. "/nasmkit_snippets.lua"
          and loop and ed.expand_body(loop.body, "") == "mov rcx, 10\n.again:\n    \n    dec rcx\n    jnz .again"
          and ed.find_snippet("bye") == nil, loop and loop.body)
    os.remove(USERDIR .. "/nasmkit_snippets.lua")

    -- the other built-in snippets expand to text that assembles
    local bodies = {}
    for _, t in ipairs({ ".ife", ".while", ".repeat", "testcase", "sections", "opts", "_start" }) do
      local sn = ed.find_snippet(t)
      bodies[t] = sn and ed.expand_body(sn.body, "")
    end
    check("snippet-testcase", bodies.testcase == 'testcase "what it checks"\n    mov rax, 2\n    expect_eq rax, 2\nendtest', bodies.testcase)
    check("snippet-start", bodies._start == "_start:\n    args_init\n    crash_report\n    \n    quit 0", bodies._start)
    check("snippet-repeat", bodies[".repeat"] == ".repeat\n    \n.until rcx == 0", bodies[".repeat"])
    -- every key is ours only
    check("keys", keymap.get_binding("nasmkit:format") == "ctrl+alt+a"
          and keymap.get_binding("nasmkit:insert-snippet") == "ctrl+alt+s", keymap.get_binding("nasmkit:format"))
  end)
  if not ok then check("edit-error", false, err) end
  f:close()
  os.exit(0)
end)
