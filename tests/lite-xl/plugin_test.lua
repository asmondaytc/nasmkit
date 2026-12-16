-- mod-version:3
-- plugin_test.lua - drives the nasmkit Lite XL plugin headless (run.sh):
-- build, go-to-definition, help, outline, autocomplete, breakpoints,
-- diagnostics (marks, F4, following edits) and build on save.
-- Results go to $NK_TEST_RESULT, one "name ok|FAIL detail" line each.
local core = require "core"
local command = require "core.command"
local keymap = require "core.keymap"
local common = require "core.common"
local function common_basename(p) return common.basename(p) end
local ROOT = os.getenv("NK_ROOT")
local OUT = os.getenv("NK_TEST_RESULT")

core.add_thread(function()
  coroutine.yield(0.5)
  local f = io.open(OUT, "w")
  local function check(name, cond, detail)
    f:write(name, cond and " ok" or " FAIL", " ", tostring(detail or ""), "\n"); f:flush()
  end
  local function line_with(doc, text)
    for n, t in ipairs(doc.lines) do if t:find(text, 1, true) then return n, t:find(text, 1, true) end end
  end
  local ok, err = pcall(function()
    local ui = ROOT .. "/apps/todo/src/ui.asm"
    local doc = core.open_doc(ui)
    core.root_view:open_doc(doc)
    coroutine.yield(0.2)
    -- go to definition in another file of the project
    local ln, col = line_with(doc, "invoke list_toggle")
    doc:set_selection(ln, col + 8)
    command.perform("nasmkit:goto-definition")
    coroutine.yield(0.2)
    local d = core.active_view.doc
    check("goto-definition", d.filename:find("list.asm$") and d.lines[(d:get_selection())]:find("proc list_toggle"), d.filename)
    -- a struct field goes to the struc
    core.root_view:open_doc(doc)
    ln, col = line_with(doc, "Item.done")
    doc:set_selection(ln, col + 6)
    command.perform("nasmkit:goto-definition")
    coroutine.yield(0.2)
    d = core.active_view.doc
    check("goto-struct", d.lines[(d:get_selection())]:find("struc Item"), d.filename)
    -- F1 help
    core.root_view:open_doc(doc)
    ln, col = line_with(doc, "    print ")
    doc:set_selection(ln, col + 5)
    command.perform("nasmkit:help")
    coroutine.yield(0.2)
    check("help", core.active_view.doc.filename:find("print%.md$"), core.active_view.doc.filename)
    -- outline
    core.root_view:open_doc(doc)
    command.perform("nasmkit:outline")
    coroutine.yield(0.2)
    local cv = core.command_view
    cv:update_suggestions()
    local found = false
    for _, s in ipairs(cv.suggestions) do if s.text == "ui_run" then found = true end end
    check("outline", found, #cv.suggestions .. " entries")
    cv:exit()
    -- theme and macro highlighting
    local style = require "core.style"
    local bg = style.background
    local want = os.getenv("NK_EXPECT_THEME") ~= "user"
    local is_green = bg[1] == 10 and bg[2] == 11 and bg[3] == 9
    check("theme", is_green == want, string.format("background %d,%d,%d", bg[1], bg[2], bg[3]))
    local syntax = require "core.syntax"
    local x86
    for _, sy in ipairs(syntax.items) do if sy.name == "x86 Assembly" then x86 = sy end end
    check("macro-highlighting", x86 and x86.symbols["proc"] == "keyword2" and x86.symbols["print"] == "keyword2"
          and x86.symbols["if"] == "keyword2" and x86.symbols["mov"] == "keyword")
    if os.getenv("NK_EXPECT_THEME") == "user" then f:close(); os.exit(0) end
    -- autocomplete
    local ac = require "plugins.autocomplete"
    local have = {}
    for _, it in ipairs(ac.map["nasmkit"] and ac.map["nasmkit"].items or {}) do have[it.text] = true end
    check("autocomplete", have["print"] and have[".while"] and have["imul"] and have["map_slot"])
    -- breakpoints
    local bpl = line_with(doc, "invoke list_toggle")       -- a line with code
    doc:set_selection(bpl, 1)
    command.perform("nasmkit:toggle-breakpoint")
    local logged = false
    for _, it in ipairs(core.log_items) do if it.text:find("breakpoint set at ui.asm:" .. bpl, 1, true) then logged = true end end
    check("breakpoint", logged)
    -- build (F7) of a project file
    command.perform("nasmkit:build")
    local t0 = system.get_time()
    local built = false
    while system.get_time() - t0 < 20 and not built do
      for _, it in ipairs(core.log_items) do if it.text:find("nasmkit: built ", 1, true) then built = true end end
      coroutine.yield(0.1)
    end
    check("build", built)
    -- F8 breakpoints as addresses for edb
    command.perform("nasmkit:copy-breakpoint-addresses")
    t0 = system.get_time()
    local addr = false
    while system.get_time() - t0 < 20 and not addr do
      for _, it in ipairs(core.log_items) do
        if it.text:find("edb breakpoint 0x%x+  ui%.asm:" .. bpl .. "  ") then addr = true end
      end
      coroutine.yield(0.1)
    end
    check("edb-addresses", addr and (system.get_clipboard() or ""):match("^0x%x+") ~= nil, system.get_clipboard())
    -- ---- diagnostics: marks from a failed build -------------------------------
    local nk = require "plugins.nasmkit"
    local config = require "core.config"
    local function wait_for(pred, secs)
      local t = system.get_time()
      while system.get_time() - t < (secs or 20) do
        if pred() then return true end
        coroutine.yield(0.05)
      end
      return pred()
    end
    local function logged_count(text)
      local n = 0
      for _, it in ipairs(core.log_items) do if it.text:find(text, 1, true) then n = n + 1 end end
      return n
    end
    local dir = OUT:match("^(.*)/[^/]*$") .. "/diag"
    system.mkdir(dir)
    local src = dir .. "/diag.asm"
    local w = io.open(src, "w")
    w:write("section .bss\nx: resq 1\nsection .text\nglobal _start\n_start:\n",
            "    mov [x], 5\n",            -- 6: no size: nksizecheck + nasm warnings
            "    movv rax, 1\n",           -- 7: error
            "    mov eax, 60\n    xor edi, edi\n    syscall\n")
    w:close()
    local ddoc = core.open_doc(src)
    local ddv = core.root_view:open_doc(ddoc)
    ddoc:set_selection(1, 1)
    local failed0 = logged_count("nasmkit: build failed")
    command.perform("nasmkit:build")
    wait_for(function() return logged_count("nasmkit: build failed") > failed0 end)
    coroutine.yield(0.2)
    local path = ddoc.abs_filename
    local function describe()
      local t = {}
      for _, d in ipairs(nk.diagnostics()) do
        table.insert(t, common_basename(d.file) .. ":" .. d.line .. ":" .. d.severity)
      end
      return table.concat(t, ",")
    end
    check("diag-jump-to-error", core.active_view.doc == ddoc and (ddoc:get_selection()) == 7, (ddoc:get_selection()))
    local l6, l7 = nk.line_diagnostics(path, 6), nk.line_diagnostics(path, 7)
    local warn6 = l6 and #l6 >= 2 and l6[1].severity == "warning" and l6[#l6].severity == "warning"
    local size6 = false
    for _, d in ipairs(l6 or {}) do if d.msg:find("memory operand has no size", 1, true) then size6 = true end end
    check("diag-warnings", warn6 and size6, describe())
    check("diag-error", l7 and #l7 == 1 and l7[1].severity == "error" and l7[1].msg:find("instruction expected", 1, true), describe())
    check("diag-only-those-lines", #nk.diagnostics() == #l6 + 1, describe())
    -- status bar text for the caret line
    local item = core.status_view:get_item("nasmkit:diagnostic")
    local st = item and item.predicate() and item.get_item() or {}
    check("diag-status-bar", tostring(st[2]):find("^error: instruction expected") ~= nil, tostring(st[2]))
    -- the drawing code runs without errors
    local dok, derr = pcall(function()
      ddv:draw_line_text(7, ddv.position.x, ddv.position.y)
      ddv:draw_line_gutter(6, ddv.position.x, ddv.position.y, 40)
    end)
    check("diag-draw", dok, derr)
    -- F4 / Shift+F4
    ddoc:set_selection(1, 1)
    local seq = {}
    for _, cmd in ipairs({ "next", "next", "next", "previous" }) do
      command.perform("nasmkit:" .. cmd .. "-diagnostic")
      table.insert(seq, (ddoc:get_selection()))
    end
    check("diag-next-previous", table.concat(seq, ",") == "6,7,6,7", table.concat(seq, ","))
    check("diag-keys", keymap.map["f4"] and keymap.map["f4"][1] == "nasmkit:next-diagnostic"
          and keymap.map["shift+f4"] and keymap.map["shift+f4"][1] == "nasmkit:previous-diagnostic")
    -- marks follow lines inserted and removed above them
    ddoc:insert(1, 1, "; one\n; two\n")
    local moved = nk.line_diagnostics(path, 9) and nk.line_diagnostics(path, 8) and not nk.line_diagnostics(path, 6)
    ddoc:remove(1, 1, 3, 1)
    local back = nk.line_diagnostics(path, 7) and nk.line_diagnostics(path, 6)
    ddoc:insert(7, 5, "\n")                 -- split the error line after its indent
    local split = nk.line_diagnostics(path, 8) and not nk.line_diagnostics(path, 7)
    ddoc:remove(7, 5, 8, 1)
    ddoc:remove(5, 1, 6, 1)                 -- delete line 5 ("_start:"): warning moves up
    local del = nk.line_diagnostics(path, 5) and nk.line_diagnostics(path, 6) and #nk.diagnostics() == #l6 + 1
    ddoc:remove(5, 1, 6, 1)                 -- delete the warned line itself: its marks go
    local gone = not nk.line_diagnostics(path, 6) and nk.line_diagnostics(path, 5)
                 and nk.line_diagnostics(path, 5)[1].severity == "error" and #nk.diagnostics() == 1
    check("diag-follow-edits", moved and back and split and del and gone,
          string.format("%s %s %s %s %s: %s", moved, back, split, del, gone, describe()))
    -- restore the file's text, then a link error (ld, undefined reference)
    ddoc:remove(1, 1, #ddoc.lines, #ddoc.lines[#ddoc.lines])
    ddoc:insert(1, 1, "section .text\nglobal _start\nextern nowhere\n_start:\n    mov eax, 60\n    call nowhere\n    syscall\n")
    failed0 = logged_count("nasmkit: build failed")
    command.perform("nasmkit:build")
    wait_for(function() return logged_count("nasmkit: build failed") > failed0 end)
    local l6b = nk.line_diagnostics(path, 6)
    check("diag-link-error", l6b and l6b[1].severity == "error" and l6b[1].msg:find("undefined reference to `nowhere'", 1, true)
          and (ddoc:get_selection()) == 6, describe())
    command.perform("nasmkit:clear-diagnostics")
    check("diag-clear", #nk.diagnostics() == 0, describe())
    -- the syntax of the macro on the caret's line, in the status bar
    ddoc:insert(#ddoc.lines, 1, "    str_eq rax, rbx\n")
    ddoc:set_selection(#ddoc.lines - 1, 5)
    coroutine.yield(0.05)
    local sitem = core.status_view:get_item("nasmkit:syntax")
    local shown = sitem and sitem.predicate() and sitem.get_item() or {}
    check("syntax-hint", tostring(shown[2]) == "str_eq A, B", tostring(shown[2]))
    ddoc:set_selection(1, 1)                    -- "section .text": no macro, no hint
    check("syntax-hint-none", not sitem.predicate(), "shown on a line without a macro")
    ddoc:remove(#ddoc.lines - 1, 1, #ddoc.lines, 1)
    -- ---- build on save ------------------------------------------------------------
    config.plugins.nasmkit.build_on_save = true
    ddoc:remove(1, 1, #ddoc.lines, #ddoc.lines[#ddoc.lines])
    ddoc:insert(1, 1, "section .bss\nx: resq 1\nsection .text\nglobal _start\n_start:\n    mov [x], 5\n    movv rax, 1\n    mov eax, 60\n    xor edi, edi\n    syscall\n")
    local bfail0 = logged_count("nasmkit: background build failed")
    ddoc:save()
    wait_for(function() return logged_count("nasmkit: background build failed") > bfail0 end)
    check("save-build-fails", nk.line_diagnostics(path, 7) and nk.line_diagnostics(path, 7)[1].severity == "error"
          and (ddoc:get_selection()) ~= 7, describe())
    -- fix it and save three times quickly: one build
    local ok0 = logged_count("nasmkit: background build ok")
    ddoc:remove(7, 1, 8, 1)
    ddoc:save(); coroutine.yield(0.05); ddoc:save(); coroutine.yield(0.05); ddoc:save()
    wait_for(function() return logged_count("nasmkit: background build ok") > ok0 end)
    coroutine.yield(1.5)
    check("save-build-ok", logged_count("nasmkit: background build ok") == ok0 + 1
          and not nk.line_diagnostics(path, 7) and nk.line_diagnostics(path, 6), describe())
    -- a lone .inc (no project) builds nothing; a non-asm file neither
    local inc = io.open(dir .. "/lone.inc", "w"); inc:write("; x\n"); inc:close()
    local idoc = core.open_doc(dir .. "/lone.inc")
    idoc:insert(1, 1, "; y\n"); idoc:save()
    coroutine.yield(1)
    check("save-build-lone-inc", logged_count("nasmkit: background build") == ok0 + 1 + (bfail0 + 1))
    config.plugins.nasmkit.build_on_save = false
    -- F7 when nothing changed: nkbuild says "up to date", the warnings stay
    command.perform("nasmkit:build")
    local built0 = logged_count("nasmkit: built ")
    wait_for(function() return logged_count("nasmkit: built ") > built0 end)
    check("diag-kept-when-up-to-date", nk.line_diagnostics(path, 6) and logged_count("warnings: F4 goes to them") > 0, describe())
    ddoc:save()
    coroutine.yield(0.6)
    check("save-build-off", logged_count("nasmkit: background build ok") == ok0 + 1)
  end)
  if not ok then f:write("error FAIL ", tostring(err), "\n") end
  f:close()
  os.exit(0)
end)
