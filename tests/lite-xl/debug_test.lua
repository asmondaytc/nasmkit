-- mod-version:3
-- debug_test.lua - the debugger in Lite XL (editor/lite-xl/nasmkit/debug.lua):
-- a breakpoint hit, step over a print line, step into an invoke, a breakpoint
-- set with F8 during the session, run to the caret, continue to the exit, a
-- crash with nk-why's explanation, stop (gdb and the program gone), the
-- message when gdb is missing; the Xfce-safe keys (and F5/Shift+F5 doing the
-- normal runs outside a session), the call stack after stepping into a
-- proc, the memory view of a data label (bytes, ASCII, qwords), pause in an
-- endless loop (and in a sleep: library code / system call), a conditional
-- breakpoint stopping on the right iteration.
-- Results go to $NK_TEST_RESULT, one "name ok|FAIL detail" line each.
local core = require "core"
local command = require "core.command"
local OUT = os.getenv("NK_TEST_RESULT")
local TMP = os.getenv("NK_TMP")

core.add_thread(function()
  coroutine.yield(0.5)
  local f = io.open(OUT, "w")
  local function check(name, cond, detail)
    f:write(name, cond and " ok" or " FAIL", " ",
            (tostring(detail or ""):gsub("\n", "\\n")), "\n"); f:flush()
  end
  local ok, err = pcall(function()
    local nk = require("plugins.nasmkit").nk
    local dbg = nk.modules.debug
    check("debug-module", type(dbg) == "table", type(dbg))
    local keymap = require "core.keymap"
    local keys = {}
    for _, k in ipairs({ "ctrl+shift+f9", "f5", "shift+f5", "f10", "shift+f10", "ctrl+shift+f10" }) do
      table.insert(keys, (keymap.map[dbg.stroke_name(k)] or {})[1] or "-")
    end
    check("debug-keys", table.concat(keys, " ") == "nasmkit:debug-pause nasmkit:debug-continue "
          .. "nasmkit:debug-stop nasmkit:debug-step-over nasmkit:debug-step-into nasmkit:debug-run-to-caret",
          table.concat(keys, " "))
    local start_keys = keymap.map[dbg.stroke_name("ctrl+shift+f9")] or {}
    check("debug-key-start", start_keys[2] == "nasmkit:debug-start", table.concat(start_keys, " "))
    -- Xfce takes Ctrl+F1..F12: no debugger key there any more
    local taken = {}
    for _, k in ipairs({ "ctrl+f9", "ctrl+f10", "ctrl+f2" }) do
      for _, c in ipairs(keymap.map[k] or {}) do
        if c:find("^nasmkit:debug") then table.insert(taken, k .. "=" .. c) end
      end
    end
    check("debug-keys-not-ctrl-fn", #taken == 0, table.concat(taken, " "))
    -- press a key: the commands it tries, up to the one that runs (the
    -- non-debugger ones are only checked, not run: F5 would open a terminal)
    local function press(key, mods)
      local tried, perform = {}, command.perform
      command.perform = function(name, ...)
        table.insert(tried, name)
        if name:find("^nasmkit:debug") then return perform(name, ...) end
        return command.is_valid(name, ...)
      end
      for _, m in ipairs(mods or {}) do keymap.modkeys[m] = true end
      local ok_, e = pcall(keymap.on_key_pressed, key)
      for _, m in ipairs(mods or {}) do keymap.modkeys[m] = false end
      command.perform = perform
      if not ok_ then error(e, 0) end
      return table.concat(tried, " ")
    end
    -- outside a session F5 and Shift+F5 go on to the normal runs
    local t5, ts5 = press("f5"), press("f5", { "shift" })
    check("debug-f5-outside-a-session", t5:match("^nasmkit:debug%-continue .*nasmkit:run$"), t5)
    -- (Shift+F5 runs in the output panel once nasmkit.lua or run.lua binds it)
    check("debug-shift-f5-outside-a-session", ts5:match("^nasmkit:debug%-stop")
          and not ts5:find("debug-stop .*nasmkit:debug"), ts5)
    -- NASM words to gdb
    local function g(x, mode) return (dbg.to_gdb(x, mode)) end
    local conv = { g("rsp", "address"), g("[rbx+8]", "address"), g("qword [x]", "address"),
                   g("msg+0x10", "address"), g("rcx == 5", "condition"),
                   g("$rax > 100", "condition"), g("dword [count] > 2", "condition"),
                   g("[rsi+8] == 0FFh", "condition"), g("[[rbx]]", "address"),
                   g("402000h", "address") }
    check("debug-expressions", table.concat(conv, " | ") == "$rsp | ($rbx+8) | ((long)&x) | "
          .. "(long)&msg+0x10 | $rcx == 5 | $rax > 100 | *(unsigned int *)((long)&count) > 2 | "
          .. "*(long *)($rsi+8) == 0x0FF | (*(long *)($rbx)) | 0x402000", table.concat(conv, " | "))
    if not dbg.find_exe("gdb") then
      f:write("debug-no-gdb ok skipped\n")
      return
    end
    system.mkdir(TMP)
    local function write(name, text)
      local h = io.open(TMP .. "/" .. name, "w"); h:write(text); h:close()
      return TMP .. "/" .. name
    end
    local prog = write("prog.asm", table.concat({
      "; prog.asm - for debug_test.lua",          -- 1
      '%include "io.inc"',                        -- 2
      '%include "proc.inc"',                      -- 3
      "",                                         -- 4
      "section .text",                            -- 5
      "global _start",                            -- 6
      "",                                         -- 7
      "proc twice, n",                            -- 8
      "    mov rax, [n]",                         -- 9
      "    add rax, rax",                         -- 10
      "    return",                               -- 11
      "endproc",                                  -- 12
      "",                                         -- 13
      "_start:",                                  -- 14
      "    mov rbx, 21",                          -- 15
      '    print_lit "hello", 10',                -- 16
      "    invoke twice, rbx",                    -- 17
      "    mov r12, rax",                         -- 18
      '    print_lit "done", 10',                 -- 19
      "    mov rcx, 5",                           -- 20
      "    mov rdx, 7",                           -- 21
      "    sys_exit 3",                           -- 22
      "section .data",                            -- 23
      'greeting: db "Hi there!", 0, 1, 2, 255',   -- 24
      "counter:  dq 0x1122334455667788",          -- 25
      "" }, "\n"))
    local crash = write("crash.asm", table.concat({
      "; crash.asm - reads through a null pointer",  -- 1
      '%include "io.inc"',                           -- 2
      "",                                            -- 3
      "section .text",                               -- 4
      "global _start",                               -- 5
      "",                                            -- 6
      "_start:",                                     -- 7
      '    print_lit "before", 10',                  -- 8
      "    mov ebx, 6",                              -- 9
      "    cvtsi2sd xmm2, rbx",                      -- 10
      "    xor ebx, ebx",                            -- 11
      "    mov rax, [rbx]",                          -- 12
      "    sys_exit 0",                              -- 13
      "" }, "\n"))

    -- wait until the debugger is stopped (or has no session); false on timeout
    local function settle(secs)
      local t0 = system.get_time()
      coroutine.yield(0.05)
      while not dbg.idle() do
        if system.get_time() - t0 > (secs or 20) then return false end
        coroutine.yield(0.05)
      end
      coroutine.yield(0.15)          -- the output file is read every 0.1 s
      return true
    end
    local function cur() local c = dbg.current(); return c and c.line, c and c.file end
    local function focus(doc)
      core.root_view:open_doc(doc)
      coroutine.yield(0.05)
    end

    local doc = core.open_doc(prog)
    focus(doc)
    doc:set_selection(16, 1)
    command.perform("nasmkit:toggle-breakpoint")
    -- ---- start: build, run to the breakpoint --------------------------------
    nk.cfg().run_args = "one 'two words'"     -- argc = 3: the qword at rsp in _start
    command.perform("nasmkit:debug-start")
    local t0 = system.get_time()
    while not dbg.session() and system.get_time() - t0 < 30 do coroutine.yield(0.05) end
    settle(20)
    local line, file = cur()
    check("debug-breakpoint-hit", line == 16 and file == prog, tostring(line) .. " " .. tostring(file))
    check("debug-register-value", dbg.regs and dbg.regs.rbx == 21, dbg.regs and dbg.regs.rbx)
    local rt = dbg.registers_text or ""
    check("debug-registers-panel", rt:find("\nrbx%*?%s+0x0000000000000015%s+21\n")
          and rt:find("flags") and rt:find("ZF=") and rt:find("rsp%+0 ") and rt:find("xmm3"), rt)
    check("debug-run-args", rt:find("\nrsp+0   0x0000000000000003\n", 1, true), rt)
    nk.cfg().run_args = nil
    local rv = dbg.regs_view()
    check("debug-registers-view", rv and core.root_view.root_node:get_node_for_view(rv) ~= nil
          and rv.doc.lines[2]:find("^rip "), rv and rv.doc.lines[2])
    -- ---- F10 over a print line: one step, its output shown --------------------
    command.perform("nasmkit:debug-step-over")
    settle()
    line = cur()
    check("debug-step-over", line == 17, line)
    check("debug-output-panel", (dbg.output or ""):find("hello\n", 1, true), dbg.output)
    -- ---- Shift+F10 into the invoke'd proc -------------------------------------
    command.perform("nasmkit:debug-step-into")
    settle()
    line = cur()
    check("debug-step-into", line == 8 or line == 9, line)
    -- the change marks: rip changed, so did rsp (the call)
    rt = dbg.registers_text or ""
    check("debug-change-marks", rt:find("\nrsp%* ") and rt:find("\nrsp%+0%* ") and rt:find("\nrbx  "), rt)
    -- the call stack: twice, called from _start (line 17)
    local fr = dbg.frames or {}
    check("debug-call-stack", #fr == 2 and fr[1].func == "twice" and fr[2].func == "_start"
          and fr[2].line == 17 and fr[2].file == prog
          and rt:find("\n%-%- call stack[^\n]*\n#0  twice +prog%.asm:[89]\n#1  _start +prog%.asm:17\n"),
          rt:match("%-%- call stack.*") or rt)
    -- double-click (here: the panel's line function) on frame #1 shows line 17
    local rv2 = dbg.regs_view()
    local l1
    for i, l in ipairs(rv2.doc.lines) do if l:find("^#1 ") then l1 = i end end
    if l1 then rv2.on_line(l1, rv2.doc.lines[l1]) end
    coroutine.yield(0.05)
    local av = core.active_view
    check("debug-call-stack-click", l1 and dbg.shown_frame and dbg.shown_frame.line == 17
          and av.doc == doc and av.doc:get_selection() == 17,
          tostring(l1) .. " " .. tostring(av.doc and av.doc:get_selection()))
    -- the memory view: a data label, through the command's prompt
    focus(doc)
    command.perform("nasmkit:debug-memory")
    core.command_view:set_text("greeting")
    command.perform("command:submit")
    settle()
    local mt = dbg.memory_text or ""
    local row1 = mt:match("\n([^\n]*)") or ""
    check("debug-memory-bytes", mt:find("^memory at greeting = 0x%x+  %(256 bytes, bytes")
          and row1:find("^0x%x+  48 69 20 74 68 65 72 65  21 00 01 02 ff 88 77 66  Hi there!%.%.%.%.%.wf$")
          and select(2, mt:gsub("\n", "\n")) == 16, mt)
    local mdoc
    for _, v in ipairs(core.root_view.root_node:get_children()) do
      if v.get_name and v:get_name() == "nasmkit memory" then mdoc = v.doc end
    end
    check("debug-memory-panel", mdoc and table.concat(mdoc.lines):find("Hi there!", 1, true), "")
    dbg.show_memory("qword [counter]")
    settle()
    mt = dbg.memory_text or ""
    check("debug-memory-qwords", dbg.mem_qwords and (mt:match("\n([^\n]*)") or "")
          :find("^0x%x+  0x1122334455667788  0x%x+$"), mt)
    command.perform("nasmkit:debug-memory-qwords")
    settle()
    mt = dbg.memory_text or ""
    check("debug-memory-toggle", not dbg.mem_qwords and (mt:match("\n([^\n]*)") or "")
          :find("^0x%x+  88 77 66 55 44 33 22 11"), mt)
    -- ---- F8 during the session, then continue to it -------------------------------
    focus(doc)
    doc:set_selection(18, 1)
    local renders = dbg.mem_renders or 0
    local synced = dbg.synced or 0
    command.perform("nasmkit:toggle-breakpoint")
    t0 = system.get_time()
    while (dbg.synced or 0) == synced and system.get_time() - t0 < 5 do coroutine.yield(0.05) end
    command.perform("nasmkit:debug-continue")
    settle()
    line = cur()
    check("debug-live-breakpoint", line == 18, line)
    check("debug-memory-every-stop", (dbg.mem_renders or 0) > renders, tostring(dbg.mem_renders))
    -- ---- Ctrl+Shift+F10: run to the caret ------------------------------------
    focus(doc)
    doc:set_selection(21, 1)
    command.perform("nasmkit:debug-run-to-caret")
    settle()
    line = cur()
    check("debug-run-to-caret", line == 21 and dbg.regs.r12 == 42 and dbg.regs.rcx == 5,
          tostring(line) .. " r12=" .. tostring(dbg.regs.r12))
    check("debug-current-line-drawn", core.active_view.doc == doc, core.active_view:get_name())
    -- ---- F5: continue to the end --------------------------------------
    command.perform("nasmkit:debug-continue")
    settle()
    check("debug-exit-status", dbg.session() == nil and dbg.last_exit == 3
          and (dbg.output or ""):find("done\n", 1, true)
          and (dbg.registers_text or ""):find("exited with code 3", 1, true),
          tostring(dbg.last_exit) .. " " .. tostring(dbg.output))
    local out_doc
    for _, v in ipairs(core.root_view.root_node:get_children()) do
      if v.get_name and v:get_name() == "nasmkit debug output" then out_doc = v.doc end
    end
    local out_text = out_doc and table.concat(out_doc.lines) or ""
    check("debug-exit-in-panel", out_text:find("[the program exited with code 3]", 1, true), out_text)
    command.perform("nasmkit:clear-breakpoints")
    nk.close_panel("nasmkit memory")
    dbg.mem_expr = nil

    -- ---- a conditional breakpoint: stops when rcx == 3 -----------------------------
    local cond = write("cond.asm", table.concat({
      "; cond.asm - a loop for a conditional breakpoint",  -- 1
      '%include "io.inc"',                                 -- 2
      "",                                                  -- 3
      "section .text",                                     -- 4
      "global _start",                                     -- 5
      "",                                                  -- 6
      "_start:",                                           -- 7
      "    xor ecx, ecx",                                  -- 8
      ".next:",                                            -- 9
      "    inc rcx",                                       -- 10
      "    mov rbx, rcx",                                  -- 11
      "    cmp rcx, 5",                                    -- 12
      "    jb .next",                                      -- 13
      "    sys_exit 0",                                    -- 14
      "" }, "\n"))
    local kdoc = core.open_doc(cond)
    focus(kdoc)
    kdoc:set_selection(11, 1)
    command.perform("nasmkit:debug-breakpoint-condition")
    core.command_view:set_text("rcx == 3")
    command.perform("command:submit")
    local bps = nk.breakpoints()
    check("debug-condition-set", bps[cond] and bps[cond][11] and dbg.conditions[cond .. ":11"] == "rcx == 3",
          tostring(dbg.conditions[cond .. ":11"]))
    -- a condition gdb cannot work out: said so, the breakpoint stops always
    dbg.set_condition(cond, 14, "qword [cuont] == 1")
    focus(kdoc)
    command.perform("nasmkit:debug-start")
    t0 = system.get_time()
    while not dbg.session() and system.get_time() - t0 < 30 do coroutine.yield(0.05) end
    settle()
    line = cur()
    check("debug-condition-stops", line == 11 and dbg.regs and dbg.regs.rcx == 3,
          tostring(line) .. " rcx=" .. tostring(dbg.regs and dbg.regs.rcx))
    check("debug-condition-listed", (dbg.registers_text or ""):find("\ncond.asm:11  if rcx == 3\n", 1, true),
          dbg.registers_text)
    press("f5")                         -- F5 in a session: continue
    settle()
    local warned
    for _, it in ipairs(core.log_items) do
      if (it.text or ""):find("the condition qword [cuont] == 1: ", 1, true) then warned = it.text end
    end
    check("debug-condition-bad", cur() == 14 and dbg.regs.rcx == 5 and warned
          and warned:find("it stops every time", 1, true), tostring(warned))
    press("f5")                         -- to the end
    settle()
    check("debug-condition-once", dbg.session() == nil and dbg.last_exit == 0, tostring(dbg.last_exit))
    dbg.set_condition(cond, 14, "")
    command.perform("nasmkit:clear-breakpoints")
    focus(kdoc)
    kdoc:set_selection(11, 1)
    command.perform("nasmkit:debug-breakpoint-condition")
    core.command_view:set_text("rcx == 3")
    command.perform("command:submit")
    -- the condition follows the line while you edit
    focus(kdoc)
    kdoc:insert(1, 1, "; one more line\n")
    local moved = dbg.conditions[cond .. ":12"] == "rcx == 3" and dbg.conditions[cond .. ":11"] == nil
    kdoc:undo()
    check("debug-condition-follows-edits", moved and dbg.conditions[cond .. ":11"] == "rcx == 3", tostring(moved))
    dbg.set_condition(cond, 11, "")
    check("debug-condition-removed", dbg.conditions[cond .. ":11"] == nil and bps[cond][11], "")
    command.perform("nasmkit:clear-breakpoints")

    -- ---- pause: an endless loop -------------------------------------------------------
    local loop = write("loop.asm", table.concat({
      "; loop.asm - never ends",                    -- 1
      '%include "io.inc"',                          -- 2
      "",                                           -- 3
      "section .text",                              -- 4
      "global _start",                              -- 5
      "",                                           -- 6
      "_start:",                                    -- 7
      "    xor ecx, ecx",                           -- 8
      ".again:",                                    -- 9
      "    inc rcx",                                -- 10
      "    cmp rcx, 0",                             -- 11
      "    jne .again",                             -- 12
      "    sys_exit 0",                             -- 13
      "" }, "\n"))
    local ldoc = core.open_doc(loop)
    focus(ldoc)
    press("f9", { "ctrl", "shift" })    -- Ctrl+Shift+F9: start
    t0 = system.get_time()
    while not dbg.session() and system.get_time() - t0 < 30 do coroutine.yield(0.05) end
    settle()
    check("debug-key-starts", cur() == 8, tostring(cur()))
    press("f5")                         -- F5: continue; it runs forever
    t0 = system.get_time()
    while not dbg.running() and system.get_time() - t0 < 5 do coroutine.yield(0.05) end
    coroutine.yield(0.3)
    check("debug-running", dbg.running() and command.is_valid("nasmkit:debug-pause"), "")
    local tp = press("f9", { "ctrl", "shift" })   -- Ctrl+Shift+F9 while it runs: pause
    settle()
    line, file = cur()
    rt = dbg.registers_text or ""
    check("debug-pause", tp == "nasmkit:debug-pause" and file == loop and line >= 10 and line <= 12
          and rt:find("(paused)", 1, true) and dbg.regs.rcx > 0,
          tp .. " " .. tostring(line) .. " " .. rt:sub(1, 80))
    local rcx1 = dbg.regs.rcx
    press("f10")                        -- stepping works after a pause
    settle()
    local l2 = cur()
    check("debug-pause-step", l2 and l2 >= 10 and l2 <= 12 and dbg.regs.rcx >= rcx1, tostring(l2))
    press("f5")                         -- continue, pause again: further on
    t0 = system.get_time()
    while not dbg.running() and system.get_time() - t0 < 5 do coroutine.yield(0.05) end
    coroutine.yield(0.2)
    command.perform("nasmkit:debug-pause")
    settle()
    check("debug-pause-continue", dbg.regs.rcx > rcx1 and (cur() or 0) >= 10, tostring(dbg.regs.rcx))
    local lsess = dbg.session()
    local lpid = lsess and lsess.pid
    local ts = press("f5", { "shift" })     -- Shift+F5 in a session: stop
    t0 = system.get_time()
    coroutine.yield(0.1)
    while dbg.stopping and system.get_time() - t0 < 5 do coroutine.yield(0.05) end
    check("debug-pause-stop", ts == "nasmkit:debug-stop" and dbg.session() == nil
          and not (lpid and system.get_file_info("/proc/" .. lpid .. "/status")
                   and (io.open("/proc/" .. lpid .. "/stat"):read("a")):match("^%d+ %b() [^Z]")),
          ts)

    -- ---- pause in a sleep: library code / a system call, with a hint ---------------
    local slp = write("sleep.asm", table.concat({
      "; sleep.asm - sleeps forever",               -- 1
      '%include "time.inc"',                        -- 2
      "",                                           -- 3
      "section .text",                              -- 4
      "global _start",                              -- 5
      "",                                           -- 6
      "_start:",                                    -- 7
      ".again:",                                    -- 8
      "    sleep_ms 200",                           -- 9
      "    jmp .again",                             -- 10
      "" }, "\n"))
    local sdoc = core.open_doc(slp)
    focus(sdoc)
    command.perform("nasmkit:debug-start")
    t0 = system.get_time()
    while not dbg.session() and system.get_time() - t0 < 30 do coroutine.yield(0.05) end
    settle()
    command.perform("nasmkit:debug-continue")
    t0 = system.get_time()
    while not dbg.running() and system.get_time() - t0 < 5 do coroutine.yield(0.05) end
    coroutine.yield(0.3)
    command.perform("nasmkit:debug-pause")
    settle()
    local hint = dbg.hint or ""
    check("debug-pause-in-library", hint:find("system call", 1, true) and hint:find("library code", 1, true)
          and hint:find("Step out", 1, true)
          and (dbg.registers_text or ""):find(hint, 1, true), hint)
    command.perform("nasmkit:debug-step-out")
    settle()
    line, file = cur()
    check("debug-step-out", file == slp and (line == 9 or line == 10), tostring(file) .. ":" .. tostring(line))
    command.perform("nasmkit:debug-stop")
    t0 = system.get_time()
    coroutine.yield(0.1)
    while dbg.stopping and system.get_time() - t0 < 5 do coroutine.yield(0.05) end

    -- ---- a crash: the line and nk-why's explanation -----------------------------
    local cdoc = core.open_doc(crash)
    focus(cdoc)
    command.perform("nasmkit:debug-start")
    t0 = system.get_time()
    while not dbg.session() and system.get_time() - t0 < 30 do coroutine.yield(0.05) end
    settle()
    line = cur()
    check("debug-start-without-breakpoints", line == 8, line)   -- the first line of _start
    command.perform("nasmkit:debug-continue")
    settle()
    line, file = cur()
    check("debug-crash-line", line == 12 and file == crash, tostring(line))
    check("debug-crash-explained", (dbg.why or ""):find("NULL pointer", 1, true)
          and (dbg.why or ""):find("where:       crash.asm:12 in _start+", 1, true)
          and (dbg.registers_text or ""):find("CRASH: SIGSEGV", 1, true), dbg.why)
    check("debug-xmm", (dbg.registers_text or ""):find(
          "\nxmm2* 6 | 0\n      4018000000000000 | 0000000000000000\n", 1, true), dbg.registers_text)
    -- ---- Shift+F5: stop; gdb and the program are gone ------------------------------
    local sess = dbg.session()
    local gdb_proc, pid = sess and sess.proc, sess and sess.pid
    command.perform("nasmkit:debug-stop")
    t0 = system.get_time()
    coroutine.yield(0.1)
    while dbg.stopping and system.get_time() - t0 < 5 do coroutine.yield(0.05) end
    local alive = pid and system.get_file_info("/proc/" .. pid)
    if alive then                   -- a zombie until gdb's parent reaps it is gone too
      local h = io.open("/proc/" .. pid .. "/stat"); local st = h and h:read("a") or ""
      if h then h:close() end
      alive = not st:match("^%d+ %b() Z")
    end
    check("debug-stop", dbg.session() == nil and gdb_proc and not gdb_proc:running()
          and pid and not alive and dbg.current() == nil,
          string.format("session=%s gdb=%s pid=%s alive=%s", tostring(dbg.session()),
                        tostring(gdb_proc and gdb_proc:running()), tostring(pid), tostring(alive)))
    check("debug-commands-need-a-session", not command.is_valid("nasmkit:debug-step-over")
          and command.is_valid("nasmkit:debug-start"), "")

    -- ---- no gdb: a clear message ---------------------------------------------------
    local saved = nk.cfg().gdb
    nk.cfg().gdb = "/nonexistent/gdb"
    command.perform("nasmkit:debug-start")
    nk.cfg().gdb = saved
    local last = core.log_items[#core.log_items]
    check("debug-no-gdb-message", last and last.text:find("gdb is not installed", 1, true)
          and dbg.session() == nil, last and last.text)
    -- no Lua error from the feature file (drawing the line, the panel ...)
    local errs = {}
    for _, it in ipairs(core.log_items) do
      if (it.text or ""):find("debug%.lua:%d+:") then          -- a Lua error message
        table.insert(errs, it.text)
      end
    end
    check("debug-no-lua-errors", #errs == 0, table.concat(errs, " | "))
  end)
  if not ok then check("debug-error", false, err) end
  f:close()
  os.exit(0)
end)
