-- mod-version:3
-- debug_test.lua - the debugger in Lite XL (editor/lite-xl/nasmkit/debug.lua):
-- a breakpoint hit, step over a print line, step into an invoke, a breakpoint
-- set with F8 during the session, run to the caret, continue to the exit, a
-- crash with nk-why's explanation, stop (gdb and the program gone), and the
-- message when gdb is missing.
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
    for _, k in ipairs({ "ctrl+f9", "f10", "shift+f10", "ctrl+f10", "shift+f5", "ctrl+f2" }) do
      table.insert(keys, (keymap.map[k] or {})[1] or "-")
    end
    check("debug-keys", table.concat(keys, " ") == "nasmkit:debug-start nasmkit:debug-step-over "
          .. "nasmkit:debug-step-into nasmkit:debug-run-to-caret nasmkit:debug-continue nasmkit:debug-stop",
          table.concat(keys, " "))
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
    -- ---- F8 during the session, then continue to it -------------------------------
    focus(doc)
    doc:set_selection(18, 1)
    local synced = dbg.synced or 0
    command.perform("nasmkit:toggle-breakpoint")
    t0 = system.get_time()
    while (dbg.synced or 0) == synced and system.get_time() - t0 < 5 do coroutine.yield(0.05) end
    command.perform("nasmkit:debug-continue")
    settle()
    line = cur()
    check("debug-live-breakpoint", line == 18, line)
    -- ---- Ctrl+F10: run to the caret -------------------------------------------
    focus(doc)
    doc:set_selection(21, 1)
    command.perform("nasmkit:debug-run-to-caret")
    settle()
    line = cur()
    check("debug-run-to-caret", line == 21 and dbg.regs.r12 == 42 and dbg.regs.rcx == 5,
          tostring(line) .. " r12=" .. tostring(dbg.regs.r12))
    check("debug-current-line-drawn", core.active_view.doc == doc, core.active_view:get_name())
    -- ---- Shift+F5: continue to the end --------------------------------------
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
    -- ---- Ctrl+F2: stop; gdb and the program are gone ------------------------------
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
