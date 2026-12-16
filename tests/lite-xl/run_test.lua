-- mod-version:3
-- run_test.lua - the run.lua feature file: tests in the editor (F6,
-- Shift+F6), the output panel (Shift+F5), its time limit and run on save
-- (driven by nk.on_build, not by the log's wording).
-- Results go to $NK_TEST_RESULT, one "name ok|FAIL detail" line each; the
-- small programs are written into $NK_TMP.
local core    = require "core"
local command = require "core.command"
local config  = require "core.config"

local TMP = os.getenv("NK_TMP")

local function write(path, text)
  local f = assert(io.open(path, "w")); f:write(text); f:close()
end

core.add_thread(function()
  coroutine.yield(0.5)
  local f = io.open(os.getenv("NK_TEST_RESULT"), "w")
  local function check(name, cond, detail)
    f:write(name, cond and " ok" or " FAIL", " ", tostring(detail or ""):gsub("\n", "\\n"), "\n"); f:flush()
  end
  local function wait_for(pred, secs)
    local t = system.get_time()
    while not pred() and system.get_time() - t < secs do coroutine.yield(0.05) end
    return pred()
  end
  local function panel_text(name)
    for _, v in ipairs(core.root_view.root_node:get_children()) do
      if v.get_name and v:get_name() == name and v.doc then return table.concat(v.doc.lines), v end
    end
    return "", nil
  end
  local ok, err = pcall(function()
    local plugin = require "plugins.nasmkit"
    local nk = plugin.nk
    local run = nk.modules.run
    check("loaded", type(run) == "table", type(run))
    os.execute("mkdir -p '" .. TMP .. "'")

    -- ---- tests: passing, failing with values, crashing -------------------------
    write(TMP .. "/calc.asm", [[
%include "syscalls.inc"
%include "proc.inc"
section .text
global _start
proc add2, a, b
    mov rax, [a]
    add rax, [b]
    return
endproc
_start:
    sys_exit 0
]])
    write(TMP .. "/calc_test.asm", [[
%include "test.inc"
%include "calc.asm"

testcase "adds two numbers"
    invoke add2, 2, 3
    expect_eq rax, 5
endtest

testcase "adds wrong"
    invoke add2, 2, 2
    expect_eq rax, 5
    expect_true 0
endtest

testcase "crashes"
    xor eax, eax
    mov rax, [rax]
endtest

testcase "strings"
    lea rax, [s1]
    lea rbx, [s2]
    expect_str rax, rbx
endtest

section .data
s1: db "abc", 0
s2: db "abd", 0
]])
    local tf = TMP .. "/calc_test.asm"
    local doc = core.open_doc(tf)
    core.root_view:open_doc(doc)
    coroutine.yield(0.1)
    command.perform("nasmkit:run-tests")
    coroutine.yield(0.1)
    check("tests-busy", run.tests_busy(), "not started")
    wait_for(function() return not run.tests_busy() end, 60)
    local text, tview = panel_text("nasmkit tests")
    check("tests-panel", text:find("  PASS  adds two numbers", 1, true)
          and text:find("  FAIL  adds wrong", 1, true)
          and text:find("4 tests: 1 passed, 3 failed", 1, true)
          and text:find("$ nktest calc_test.asm", 1, true), text)
    local function at(line)
      local l = plugin.line_diagnostics(tf, line)
      return l and l[1].msg or nil
    end
    check("tests-diag-values", at(11) == "expect_eq rax, 5: left 4, right 5", tostring(at(11)))
    check("tests-diag-value", at(12) == "expect_true 0: value 0", tostring(at(12)))
    check("tests-diag-strings", at(23) == 'expect_str rax, rbx: left "abc", right "abd"', tostring(at(23)))
    check("tests-diag-crash", (at(15) or ""):find('^test "crashes" crashed: SIGSEGV'), tostring(at(15)))
    check("tests-diag-count", #plugin.diagnostics() == 4, #plugin.diagnostics())
    local msgs = {}
    for _, item in ipairs(core.log_items) do table.insert(msgs, item.text) end
    local last = msgs[#msgs] or ""
    check("tests-status", last:find("nasmkit: tests: 1 passed, 3 failed", 1, true), last)
    -- F4 walks them
    doc:set_selection(1, 1)
    command.perform("nasmkit:next-diagnostic")
    check("tests-f4", (core.active_view.doc:get_selection()) == 11, (core.active_view.doc:get_selection()))
    -- double-click a FAIL line: to its testcase
    local fail_line
    for n, l in ipairs(tview.doc.lines) do if l:find("FAIL  crashes", 1, true) then fail_line = n end end
    tview.doc:set_selection(fail_line, 1)
    tview:scroll_to_line(fail_line, false, true)
    coroutine.yield(0.1)
    local x, y = tview:get_line_screen_position(fail_line)
    tview:on_mouse_pressed("left", x + 2, y + 2, 2)
    coroutine.yield(0.1)
    local av = core.active_view
    check("tests-jump", av.doc == doc and (doc:get_selection()) == 15 and av ~= tview,
          tostring(av.doc and av.doc.filename) .. ":" .. tostring((av.doc:get_selection()))
          .. " clicked " .. tostring((tview.doc:get_selection())) .. " of " .. tostring(fail_line))

    -- ---- the parser alone: a timed-out test, expect_mem, a project's labels ------
    os.execute("mkdir -p '" .. TMP .. "/proj/tests'")
    write(TMP .. "/proj/tests/a_test.asm", '%include "test.inc"\n\ntestcase "slow"\n.l: jmp .l\nendtest\n')
    local list, passed, failed = run.parse_test_output(table.concat({
      "== tests/a_test.asm",
      "  FAIL  slow (timed out: it ran longer than NK_TEST_TIMEOUT seconds, default 10)",
      "tests/a_test.asm:9: failed: expect_mem rdi, rsi, 4",
      "    first difference at byte 2: left 0x41, right 0x42",
      "  FAIL  mem",
      "  PASS  other",
      "2 tests: 1 passed, 2 failed",
      "== 2 test programs, 1 failed", "" }, "\n"), TMP .. "/proj")
    check("parse-timeout", list[1] and list[1].file == TMP .. "/proj/tests/a_test.asm" and list[1].line == 3
          and list[1].msg:find('^test "slow" timed out'), list[1] and (list[1].line .. " " .. list[1].msg))
    check("parse-mem", list[2] and list[2].line == 9
          and list[2].msg == "expect_mem rdi, rsi, 4: first difference at byte 2: left 0x41, right 0x42"
          and passed == 1 and failed == 2 and #list == 2, list[2] and list[2].msg)

    -- ---- Shift+F6: the test the caret is in ------------------------------------
    core.root_view:open_doc(doc)
    doc:set_selection(21, 5)                 -- inside "strings"
    command.perform("nasmkit:run-test-at-caret")
    coroutine.yield(0.1)
    wait_for(function() return not run.tests_busy() end, 60)
    text = panel_text("nasmkit tests")
    check("test-at-caret", text:find("1 test: 0 passed, 1 failed", 1, true) and text:find("FAIL  strings", 1, true)
          and not text:find("adds two", 1, true) and text:find("-- 'strings'", 1, true), text)
    check("test-at-caret-diag", #plugin.diagnostics() == 1 and at(23) ~= nil, #plugin.diagnostics())

    -- ---- a test file that does not build: marks like F7 --------------------------
    write(TMP .. "/bad_test.asm", '%include "test.inc"\n\ntestcase "x"\n    mov rax, rbx, rcx\nendtest\n')
    local bad = core.open_doc(TMP .. "/bad_test.asm")
    core.root_view:open_doc(bad)
    command.perform("nasmkit:run-tests")
    coroutine.yield(0.1)
    wait_for(function() return not run.tests_busy() end, 60)
    local bd = plugin.line_diagnostics(TMP .. "/bad_test.asm", 4)
    check("tests-build-error", bd and bd[1].severity == "error", bd and bd[1].msg)
    local last2 = core.log_items[#core.log_items].text
    check("tests-build-status", last2:find("1 test program did not build", 1, true), last2)

    -- ---- Shift+F5: output and exit status ---------------------------------------
    write(TMP .. "/hello.asm", [[
%include "syscalls.inc"
section .text
global _start
_start:
    print_lit "out line", 10
    eprint_lit "err line", 10
    sys_exit 3
]])
    local hd = core.open_doc(TMP .. "/hello.asm")
    core.root_view:open_doc(hd)
    config.plugins.nasmkit.run_args = "a 'b c'"
    nk.show_panel("nasmkit output", "")
    command.perform("nasmkit:run-in-panel")
    local function out_has(s) return function() return panel_text("nasmkit output"):find(s, 1, true) end end
    wait_for(out_has("[exit"), 60)
    text = panel_text("nasmkit output")
    check("panel-output", text:find("out line\nerr line\n[exit status 3, ", 1, true)
          and text:find("stdin is /dev/null", 1, true) and text:find(" a 'b c'", 1, true), text)
    config.plugins.nasmkit.run_args = ""

    -- the arguments arrive, stdin is /dev/null (a read gives end of file)
    write(TMP .. "/args.asm", [[
%include "syscalls.inc"
%include "io.inc"
section .bss
buf: resb 16
section .text
global _start
_start:
    mov rbx, [rsp]
    print_lit "argc "
    print_udec rbx
    sys_read 0, buf, 16
    mov rbx, rax
    print_lit " read "
    print_sdec rbx
    print_lit 10
    sys_exit 0
]])
    local ad = core.open_doc(TMP .. "/args.asm")
    core.root_view:open_doc(ad)
    config.plugins.nasmkit.run_args = "x 'y z'"
    nk.show_panel("nasmkit output", "")
    command.perform("nasmkit:run-in-panel")
    wait_for(out_has("[exit"), 60)
    text = panel_text("nasmkit output")
    check("panel-args-stdin", text:find("argc 3 read 0\n[exit status 0,", 1, true), text)
    config.plugins.nasmkit.run_args = ""

    -- a crash is reported as a signal
    write(TMP .. "/crash.asm", "%include \"syscalls.inc\"\nsection .text\nglobal _start\n_start:\n    mov rax, [0]\n")
    local cd = core.open_doc(TMP .. "/crash.asm")
    core.root_view:open_doc(cd)
    nk.show_panel("nasmkit output", "")
    command.perform("nasmkit:run-in-panel")
    wait_for(out_has("[killed"), 60)
    text = panel_text("nasmkit output")
    check("panel-signal", text:find("[killed by signal 11 (SIGSEGV)", 1, true), text)

    -- ---- a program that never ends is stopped after panel_timeout ----------------
    write(TMP .. "/loop.asm", [[
%include "syscalls.inc"
section .text
global _start
_start:
    print_lit "looping", 10
.l: jmp .l
]])
    local ld = core.open_doc(TMP .. "/loop.asm")
    core.root_view:open_doc(ld)
    config.plugins.nasmkit.panel_timeout = 1
    local t0 = system.get_time()
    nk.show_panel("nasmkit output", "")
    command.perform("nasmkit:run-in-panel")
    wait_for(out_has("[stopped"), 60)
    text = panel_text("nasmkit output")
    check("panel-timeout", text:find("looping\n[stopped: still running after 1 s", 1, true)
          and not run.running(), text)
    local gone = io.popen("pgrep -f '^" .. TMP .. "/build/loop$' || true"):read("a")
    check("panel-timeout-killed", gone == "", gone)
    config.plugins.nasmkit.panel_timeout = 10

    -- ---- run on save ---------------------------------------------------------------
    core.root_view:open_doc(hd)
    config.plugins.nasmkit.build_on_save_delay = 0.05
    command.perform("nasmkit:toggle-run-on-save")
    check("run-on-save-on", config.plugins.nasmkit.run_on_save and config.plugins.nasmkit.build_on_save,
          core.log_items[#core.log_items].text)
    nk.show_panel("nasmkit output", "")
    local n = 0
    for i, l in ipairs(hd.lines) do if l:find("out line", 1, true) then n = i end end
    hd:remove(n, 1, n, #hd.lines[n])
    hd:insert(n, 1, '    print_lit "saved and run", 10\n')
    -- the log's messages do not matter (the run comes from nk.on_build):
    -- silence them while the save builds
    local log_quiet = core.log_quiet
    core.log_quiet = function() end
    hd:save()
    wait_for(out_has("[exit"), 60)
    core.log_quiet = log_quiet
    text = panel_text("nasmkit output")
    check("run-on-save", text:find("saved and run\nerr line\n[exit status 3,", 1, true), text)
    -- a save whose build fails runs nothing (and the next good one runs again)
    nk.show_panel("nasmkit output", "")
    hd:insert(1, 1, "    mov rax, rbx, rcx\n")
    hd:save()
    coroutine.yield(2)
    check("run-on-save-failed-build", not panel_text("nasmkit output"):find("[exit", 1, true), panel_text("nasmkit output"))
    hd:remove(1, 1, 2, 1)
    hd:save()
    wait_for(out_has("[exit"), 60)
    check("run-on-save-again", panel_text("nasmkit output"):find("saved and run\n", 1, true), panel_text("nasmkit output"))
    command.perform("nasmkit:toggle-run-on-save")
    check("run-on-save-off", not config.plugins.nasmkit.run_on_save and not config.plugins.nasmkit.build_on_save,
          core.log_items[#core.log_items].text)
    -- off: a save builds nothing and runs nothing
    nk.show_panel("nasmkit output", "")
    hd:insert(1, 1, "; edited\n")
    hd:save()
    coroutine.yield(1.5)
    check("run-on-save-stays-off", not panel_text("nasmkit output"):find("[exit", 1, true), panel_text("nasmkit output"))

    -- Shift+F5 runs in the panel when no debugging session claims the key
    -- (session-only bindings stay in front of it)
    nk.show_panel("nasmkit output", "")
    core.set_active_view(core.root_view:open_doc(hd))
    local keymap0 = require "core.keymap"
    keymap0.on_key_pressed("left shift"); keymap0.on_key_pressed("f5")
    keymap0.on_key_released("f5"); keymap0.on_key_released("left shift")
    wait_for(out_has("[exit"), 60)
    check("shift-f5", panel_text("nasmkit output"):find("[exit status 3,", 1, true), panel_text("nasmkit output"))

    -- the commands are in the palette and on their keys
    local keymap = require "core.keymap"
    check("keys", keymap.map["f6"][1] == "nasmkit:run-tests" and keymap.map["shift+f6"][1] == "nasmkit:run-test-at-caret"
          and keymap.map["shift+f5"][#keymap.map["shift+f5"]] == "nasmkit:run-in-panel"
          and (keymap.map["ctrl+f5"] == nil or keymap.map["ctrl+f5"][1] ~= "nasmkit:run-in-panel")
          and keymap.map["ctrl+shift+f5"][1] == "nasmkit:toggle-run-on-save"
          and command.map["nasmkit:set-run-arguments"] ~= nil)
  end)
  if not ok then check("run-error", false, err) end
  f:close()
  os.exit(0)
end)
