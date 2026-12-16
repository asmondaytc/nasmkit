-- debug.lua - a debugger inside Lite XL, on gdb (GDB/MI)         (nasmkit)
--
--   Ctrl+F9     nasmkit:debug-start        build, start under gdb, run to the
--                                          first F8 breakpoint (or the first
--                                          line of main/_start)
--   F10         nasmkit:debug-step-over    one source line (a macro line is
--                                          one step: nk-next)
--   Shift+F10   nasmkit:debug-step-into    into a call / invoke'd proc
--   Ctrl+F10    nasmkit:debug-run-to-caret
--   Shift+F5    nasmkit:debug-continue     to the next breakpoint (or the end)
--   Ctrl+F2     nasmkit:debug-stop         kill the program and gdb
--   F8 during a session sets/removes the breakpoint in gdb too.
--
-- gdb runs with --interpreter=mi3 and tools/nkgdb.py; one thread reads its
-- records, so the editor never waits. The program's output goes to a file
-- that is shown in the panel "nasmkit debug output"; its stdin is /dev/null
-- (or a file: run_args may end with "< input.txt").
-- The registers, flags, the top of the stack and xmm0-xmm3 are shown in the
-- side panel "nasmkit registers"; the current line has a coloured bar.
--
--   config.plugins.nasmkit.gdb = "gdb"          the gdb program
--   config.plugins.nasmkit.debug_line_color = { 70, 130, 210, 80 }
--   config.plugins.nasmkit.run_args (if set: a string of shell words, or a
--   table of arguments) gives the program's arguments.
local core    = require "core"
local command = require "core.command"
local keymap  = require "core.keymap"
local config  = require "core.config"
local common  = require "core.common"
local style   = require "core.style"
local Doc     = require "core.doc"
local DocView = require "core.docview"

return function(nk)
  local cfg = nk.cfg
  if cfg().gdb == nil then cfg().gdb = "gdb" end
  if cfg().debug_line_color == nil then cfg().debug_line_color = { 70, 130, 210, 80 } end

  local OUT_PANEL = "nasmkit debug output"
  local M = {}            -- returned: for the tests
  local S                 -- the session, or nil

  -- ---- GDB/MI values ----------------------------------------------------
  -- c-string "..." / tuple {a=..} / list [..]; returns value, next index
  local parse_value
  local function parse_cstring(s, i)            -- s:sub(i,i) == '"'
    local out, j = {}, i + 1
    while j <= #s do
      local c = s:sub(j, j)
      if c == '"' then return table.concat(out), j + 1 end
      if c == "\\" then
        local n = s:sub(j + 1, j + 1)
        local oct = s:match("^[0-7][0-7][0-7]", j + 1)
        if oct then table.insert(out, string.char(tonumber(oct, 8) % 256)); j = j + 4
        else
          table.insert(out, ({ n = "\n", t = "\t", r = "\r", e = "\27", a = "\a" })[n] or n)
          j = j + 2
        end
      else
        table.insert(out, c); j = j + 1
      end
    end
    return table.concat(out), j
  end
  local function parse_results(s, i, close)     -- name=value,... up to close
    local t = {}
    while i <= #s and s:sub(i, i) ~= close do
      local name, j = s:match("^([%w_%-]+)=()", i)
      if not name then break end
      local v
      v, i = parse_value(s, j)
      t[name] = v
      if s:sub(i, i) == "," then i = i + 1 end
    end
    return t, i
  end
  function parse_value(s, i)
    local c = s:sub(i, i)
    if c == '"' then return parse_cstring(s, i) end
    if c == "{" then
      local t, j = parse_results(s, i + 1, "}")
      return t, j + 1
    end
    if c == "[" then
      local t, j = {}, i + 1
      while j <= #s and s:sub(j, j) ~= "]" do
        local v
        if s:match("^[%w_%-]+=", j) then        -- [name=value,...]
          local name; name, j = s:match("^([%w_%-]+)=()", j)
          v, j = parse_value(s, j)
        else
          v, j = parse_value(s, j)
        end
        table.insert(t, v)
        if s:sub(j, j) == "," then j = j + 1 end
      end
      return t, j + 1
    end
    return nil, i + 1
  end
  M.parse_results = function(s) return (parse_results(s, 1, "\0")) end

  local function mi_quote(s)
    return '"' .. s:gsub("\\", "\\\\"):gsub('"', '\\"') .. '"'
  end

  local function find_exe(name)
    if name:find("/", 1, true) then
      local info = system.get_file_info(name)
      return info and info.type == "file" and name or nil
    end
    for dir in (os.getenv("PATH") or ""):gmatch("[^:]+") do
      local p = dir .. "/" .. name
      local info = system.get_file_info(p)
      if info and info.type == "file" then return p end
    end
  end

  -- ---- the session: gdb's records, read by one thread ---------------------
  local trace = os.getenv("NK_MI_TRACE")   -- a file: every MI line in and out
  local function tr(dir, text)
    if not trace then return end
    local h = io.open(trace, "a"); if h then h:write(dir, text, "\n"); h:close() end
  end
  local function handle_line(line)
    local kind = line:sub(1, 1)
    if kind == "~" or kind == "&" or kind == "@" then
      local text = parse_cstring(line, 2)
      table.insert(S.console, text)
      return
    end
    local token, cls, rest = line:match("^(%d*)%^([%w%-]+),?(.*)$")
    if cls then
      local rec = { class = cls, data = parse_results(rest, 1, "\0"),
                    console = table.concat(S.console) }
      S.console = {}
      if token ~= "" then S.results[tonumber(token)] = rec end
      if cls == "running" then S.running = true end
      if cls == "exit" then S.gdb_exited = true end
      return
    end
    local async, arest = line:match("^[%*=](%S-),(.*)$")
    if not async then async = line:match("^[%*=]([%w%-]+)$"); arest = "" end
    if not async then return end
    local data = parse_results(arest, 1, "\0")
    if line:sub(1, 1) == "*" then
      if async == "running" then S.running = true
      elseif async == "stopped" then
        S.running = false
        S.stop = data
        S.stop.console = table.concat(S.console); S.console = {}
        S.stop_count = S.stop_count + 1
        if data.reason == "exited-normally" then S.exit = { code = 0 }
        elseif data.reason == "exited" then S.exit = { code = tonumber(data["exit-code"] or "0", 8) }
        elseif data.reason == "exited-signalled" then S.exit = { signal = data["signal-name"] } end
      end
    else
      if async == "thread-group-started" then S.pid = tonumber(data.pid)
      elseif async == "thread-group-exited" then
        S.exited_seen = true
        if not S.exit then
          S.exit = data["exit-code"] and { code = tonumber(data["exit-code"], 8) } or { pending = true }
        end
      end
    end
  end

  local function poll_output(sess)
    if not (sess and sess.outfile) then return end
    local f = io.open(sess.outfile, "rb")
    if not f then return end
    f:seek("set", sess.outpos)
    local data = f:read("a") or ""
    f:close()
    if #data > 0 then
      sess.outpos = sess.outpos + #data
      M.output = (M.output or "") .. data
      nk.append_panel(OUT_PANEL, data)
    end
  end

  local function reader(sess)
    local buf, last_poll = "", 0
    while true do
      local chunk = sess.proc:read_stdout(65536)
      if chunk and #chunk > 0 then
        buf = buf .. chunk
        while true do
          local nl = buf:find("\n", 1, true)
          if not nl then break end
          local line = buf:sub(1, nl - 1):gsub("\r$", "")
          buf = buf:sub(nl + 1)
          tr("< ", line)
          if S == sess then handle_line(line) end
        end
      elseif not sess.proc:running() then
        sess.dead = true
        break
      else
        coroutine.yield(0.01)
      end
      if S == sess and system.get_time() - last_poll > 0.1 then
        last_poll = system.get_time(); poll_output(sess)
      end
    end
  end

  -- send an MI command; returns its token
  local function send(cmd)
    S.token = S.token + 1
    tr("> ", S.token .. cmd)
    S.proc:write(S.token .. cmd .. "\n")
    return S.token
  end
  -- wait for the result of TOKEN (yields); nil if gdb went away
  local function wait(sess, token, timeout)
    local t0 = system.get_time()
    while not sess.results[token] do
      if sess.dead or sess.stopping then return nil end
      if timeout and system.get_time() - t0 > timeout then return nil end
      coroutine.yield(0.01)
    end
    local r = sess.results[token]
    sess.results[token] = nil
    return r
  end
  local function cmd(sess, text, timeout)
    if S ~= sess then return nil end
    return wait(sess, send(text), timeout or 30)
  end
  local function console(sess, text)
    return cmd(sess, "-interpreter-exec console " .. mi_quote(text))
  end
  -- run an execution command (-exec-continue ...) and wait for the stop
  local function exec(sess, text)
    local n = sess.stop_count
    local r = cmd(sess, text)
    if not r then return nil end
    if r.class == "error" then return r end
    while sess.stop_count == n and not sess.exit do
      if sess.dead or sess.stopping or S ~= sess then return nil end
      coroutine.yield(0.01)
    end
    return r
  end

  -- ---- the current line in the editor -----------------------------------
  local draw_line_body = DocView.draw_line_body
  function DocView:draw_line_body(line, x, y)
    local res = draw_line_body(self, line, x, y)
    local cur = S and S.cur
    if cur and line == cur.line and self.doc and self.doc.abs_filename == cur.file then
      local lh = self:get_line_height()
      local gw = self:get_gutter_width()
      local left = self.position.x + gw
      renderer.draw_rect(left, y, self.size.x - gw, lh, cfg().debug_line_color)
      local c = cfg().debug_line_color
      renderer.draw_rect(left, y, math.max(3, math.floor(4 * SCALE)), lh, { c[1], c[2], c[3], 255 })
    end
    return res
  end

  local function show_line(file, line)
    local ok, doc = pcall(core.open_doc, file)
    if not ok then return end
    local dv = core.root_view:open_doc(doc)
    dv:scroll_to_line(line, true, true)
    core.redraw = true
  end

  -- ---- the registers panel (at the right of the editor) --------------------
  local RegsView = nk.PanelView:extend()
  function RegsView:new(doc)
    RegsView.super.new(self, doc)
    self.target_width = style.code_font:get_width(string.rep("0", 46)) + style.padding.x * 2
  end
  function RegsView:get_name() return "nasmkit registers" end
  function RegsView:get_gutter_width() return style.padding.x, style.padding.x end
  function RegsView:draw_line_gutter() return self:get_line_height() end
  function RegsView:set_target_size(axis, value)
    if axis == "x" then self.target_width = value; return true end
  end
  function RegsView:update(...)
    self.size.x = self.target_width
    return DocView.update(self, ...)
  end
  function RegsView:draw_line_body(line, x, y)
    if self.changed and self.changed[line] then
      renderer.draw_rect(self.position.x, y, self.size.x, self:get_line_height(), style.selection)
    end
    return DocView.draw_line_body(self, line, x, y)
  end
  local regs_view

  local function set_regs_text(text, changed)
    if not (regs_view and core.root_view.root_node:get_node_for_view(regs_view)) then
      regs_view = RegsView(Doc(nil, nil, true))
      local node = core.root_view:get_primary_node()
      node:split("right", regs_view, { x = true }, true)
    end
    local doc = regs_view.doc
    doc:remove(1, 1, #doc.lines, #doc.lines[#doc.lines])
    doc:insert(1, 1, text)
    doc.new_file = false
    doc:clean()
    doc.panel_readonly = true
    doc:set_selection(1, 1)
    regs_view.changed = changed or {}
    M.registers_text = text
    core.redraw = true
  end

  -- ---- after every stop: where, registers, stack, xmm ---------------------
  local GPR = { "rax", "rbx", "rcx", "rdx", "rsi", "rdi", "rbp", "rsp",
                "r8", "r9", "r10", "r11", "r12", "r13", "r14", "r15" }
  local FLAGS = { { "CF", 0 }, { "PF", 2 }, { "AF", 4 }, { "ZF", 6 }, { "SF", 7 },
                  { "TF", 8 }, { "IF", 9 }, { "DF", 10 }, { "OF", 11 } }

  local function hex64(n) return string.format("0x%016x", n) end
  local function short(path) return common.basename(path or "?") end

  local finish                               -- (forward)

  local function refresh(sess, why)
    if sess.exit then return finish(sess) end
    -- send them all, then collect (one round trip)
    local t_frame = send("-stack-info-frame")
    local t_regs = send("-data-list-register-values x " .. sess.reg_numbers)
    local t_stack = send("-data-read-memory-bytes $rsp 64")
    local t_xmm = {}
    for i = 0, 3 do t_xmm[i] = send("-data-evaluate-expression $xmm" .. i) end
    local t_prog = send("-interpreter-exec console \"info program\"")
    local fr = wait(sess, t_frame, 30)
    local rg = wait(sess, t_regs, 30)
    local st = wait(sess, t_stack, 30)
    local xm = {}
    for i = 0, 3 do xm[i] = wait(sess, t_xmm[i], 30) end
    local pg = wait(sess, t_prog, 30)
    if S ~= sess or not pg then return end
    if sess.exit then return finish(sess) end

    local frame = fr and fr.data.frame or {}
    local line = tonumber(frame.line or "")
    if frame.fullname and line and system.get_file_info(frame.fullname) then
      sess.cur = { file = frame.fullname, line = line }
      show_line(frame.fullname, line)
    else
      sess.cur = nil
    end
    local where = sess.cur and string.format("%s:%d", short(frame.fullname), line)
                  or string.format("%s in %s (no source line: Shift+F5 or F10 to go on)",
                                   frame.addr or "?", frame.func or "??")
    local signal = (pg.console or ""):match("signal (SIG%w+)")
    if sess.stop and sess.stop.reason == "signal-received" then
      signal = sess.stop["signal-name"] or signal
    end

    local lines, changed = {}, {}
    local function add(text, mark) table.insert(lines, text); if mark then changed[#lines] = true end end
    if signal then
      add(string.format("CRASH: %s at %s", signal, where), true)
      local expl = {}
      if sess.python then
        local r = console(sess, "nk-why")
        for l in ((r and r.console) or ""):gmatch("[^\n]+") do table.insert(expl, l) end
      else
        table.insert(expl, "(this gdb has no Python: no nk-why explanation)")
      end
      for _, l in ipairs(expl) do add(l) end
      M.why = table.concat(expl, "\n")
      nk.append_panel(OUT_PANEL, "\n[" .. signal .. " at " .. where .. "]\n" .. M.why .. "\n")
      core.error("nasmkit: the program crashed (%s) at %s", signal, where)
      add("")
    else
      add(string.format("stopped at %s%s", where, why and ("  (" .. why .. ")") or ""))
    end

    -- registers
    local vals = {}
    for _, rv in ipairs(rg and rg.data["register-values"] or {}) do
      vals[sess.reg_by_number[tonumber(rv.number)] or "?"] = rv.value
    end
    local prev = sess.prev or {}
    local now = {}
    local function regline(name)
      local v = vals[name]
      local n = v and math.tointeger(tonumber(v)) or 0
      now[name] = n
      local ch = sess.prev and prev[name] ~= n
      add(string.format("%-3s%s %s %20d", name, ch and "*" or " ", hex64(n), n), ch)
    end
    do
      local n = vals.rip and math.tointeger(tonumber(vals.rip)) or 0
      now.rip = n
      add(string.format("rip  %s  %s", hex64(n), frame.func or ""))
    end
    for _, r in ipairs(GPR) do regline(r) end
    local fl = vals.eflags and math.tointeger(tonumber(vals.eflags)) or 0
    local set = {}
    for _, f in ipairs(FLAGS) do
      if fl & (1 << f[2]) ~= 0 then table.insert(set, f[1]) end
    end
    local flch = sess.prev and prev.eflags ~= fl
    now.eflags = fl
    add(string.format("flags%s 0x%x  %s", flch and "*" or " ", fl, table.concat(set, " ")), flch)
    local function bit(b) return (fl >> b) & 1 end
    add(string.format("       CF=%d ZF=%d SF=%d OF=%d", bit(0), bit(6), bit(7), bit(11)), flch)

    -- the top of the stack: 8 qwords
    local mem = st and st.data.memory and st.data.memory[1]
    add(string.format("-- stack  (rsp = %s)", hex64(now.rsp or 0)))
    if mem and mem.contents then
      local hx = mem.contents
      for k = 0, 7 do
        local bytes = hx:sub(k * 16 + 1, k * 16 + 16)
        if #bytes < 16 then break end
        local be = {}
        for b = 7, 0, -1 do table.insert(be, bytes:sub(b * 2 + 1, b * 2 + 2)) end
        local v = table.concat(be)
        local key = "stack" .. k
        now[key] = v
        local ch = sess.prev and prev[key] ~= v
        add(string.format("%-7s 0x%s", "rsp+" .. k * 8 .. (ch and "*" or ""), v), ch)
      end
    else
      add("  (not readable)")
    end

    -- xmm0-xmm3: two doubles, and the two qwords in hex
    add("-- xmm0-xmm3  (2 doubles, low | high; hex)")
    for i = 0, 3 do
      local v = xm[i] and xm[i].data.value or ""
      local d = v:match("v2_double = {([^}]*)}") or "?"
      local q1, q2 = v:match("v2_int64 = {(%-?%d+), (%-?%d+)}")
      local hx = q1 and string.format("%016x | %016x", math.tointeger(tonumber(q1)) or 0,
                                      math.tointeger(tonumber(q2)) or 0) or "?"
      local key = "xmm" .. i
      now[key] = v
      local ch = sess.prev and prev[key] ~= v
      add(string.format("xmm%d%s %s", i, ch and "*" or " ", d:gsub(", ", " | ")), ch)
      add("      " .. hx, ch)
    end
    add("")
    add("* = changed since the last stop")
    sess.prev = now
    M.regs = now
    set_regs_text(table.concat(lines, "\n"), changed)
    sess.state = "stopped"
    core.redraw = true
  end

  -- ---- ending a session -----------------------------------------------------
  local function end_session(sess)
    if S == sess then S = nil end
    sess.cur = nil
    core.redraw = true
  end

  -- kill the program and gdb; only what this session started
  local function shutdown(sess)
    sess.stopping = true
    local pid = sess.pid
    pcall(function()
      if sess.running then sess.proc:write("-exec-interrupt\n") end
      sess.proc:write("-interpreter-exec console \"kill\"\n-gdb-exit\n")
    end)
    local t0 = system.get_time()
    while sess.proc:running() and system.get_time() - t0 < 2 do coroutine.yield(0.02) end
    if sess.proc:running() then
      sess.proc:kill()
      t0 = system.get_time()
      while sess.proc:running() and system.get_time() - t0 < 1 do coroutine.yield(0.02) end
    end
    -- the program itself (gdb normally killed it already)
    local function alive()
      local f = pid and io.open("/proc/" .. pid .. "/stat")
      if not f then return false end
      local stat = f:read("a") or ""
      f:close()
      return not stat:match("^%d+ %b() Z")     -- a zombie is dead
    end
    if alive() then
      pcall(process.start, { "kill", "-9", tostring(pid) })
      t0 = system.get_time()
      while alive() and system.get_time() - t0 < 1 do coroutine.yield(0.02) end
    end
    if sess.outfile then os.remove(sess.outfile) end
  end

  function finish(sess)
    if S ~= sess then return end
    poll_output(sess)
    local ex = sess.exit or {}
    if ex.pending then                       -- exit code not in the record
      local r = cmd(sess, "-data-evaluate-expression $_exitcode", 5)
      local v = r and r.data.value and math.tointeger(tonumber(r.data.value))
      ex = v and { code = v } or { code = 0 }
      if not v then
        r = cmd(sess, "-data-evaluate-expression $_exitsignal", 5)
        local sg = r and r.data.value and math.tointeger(tonumber(r.data.value))
        if sg then ex = { signal = "signal " .. sg } end
      end
    end
    local text = ex.signal and ("the program was killed by " .. ex.signal)
                 or string.format("the program exited with code %d", ex.code or 0)
    M.last_exit = ex.signal or ex.code
    nk.append_panel(OUT_PANEL, "\n[" .. text .. "]\n")
    set_regs_text(text .. "\n\n(the debug session has ended: Ctrl+F9 starts a new one)")
    core.log("nasmkit: %s; debug session ended", text)
    end_session(sess)
    core.add_thread(function() shutdown(sess) end)
  end

  -- ---- actions ---------------------------------------------------------------
  -- run fn(sess) in a thread, one action at a time
  local function action(fn)
    local sess = S
    if not sess then return end
    if sess.busy then
      core.log("nasmkit: the program is %s (Ctrl+F2 stops it)",
               sess.running and "running" or "busy")
      return
    end
    sess.busy = true
    sess.state = "running"
    core.add_thread(function()
      local ok, err = pcall(fn, sess)
      sess.busy = false
      if not ok then core.error("nasmkit: debugger: %s", tostring(err)) end
      if S == sess and sess.dead then
        core.error("nasmkit: gdb ended unexpectedly")
        end_session(sess)
      end
    end)
  end

  local function bp_location(file, line) return mi_quote(file .. ":" .. line) end

  local function insert_breakpoint(sess, file, line)
    local r = cmd(sess, "-break-insert " .. bp_location(file, line))
    if r and r.class == "done" and r.data.bkpt then
      sess.bps[file .. ":" .. line] = r.data.bkpt.number
      return true
    elseif r then
      core.warn("nasmkit: breakpoint %s:%d: %s", short(file), line, r.data.msg or "?")
    end
  end

  local function start_session(bin, dir)
    local gdb = find_exe(cfg().gdb)
    if not gdb then
      core.error("nasmkit: gdb is not installed (Debian: sudo apt install gdb): no debugger")
      return
    end
    local outfile = os.tmpname()
    local ok, proc = pcall(process.start, {
      gdb, "--interpreter=mi3", "-q", "-nx",
      "-iex", "set debuginfod enabled off", "-iex", "set pagination off",
      "-iex", "set confirm off", "-iex", "set disassembly-flavor intel",
      "-iex", "set width 0", bin }, { cwd = dir, stderr = process.REDIRECT_STDOUT })
    if not ok or not proc then
      core.error("nasmkit: cannot start %s: %s", gdb, tostring(proc))
      os.remove(outfile)
      return
    end
    local sess = { proc = proc, token = 0, results = {}, console = {}, stop_count = 0,
                   bps = {}, outfile = outfile, outpos = 0, bin = bin, state = "starting",
                   busy = true }
    S = sess
    M.output, M.why, M.last_exit = "", nil, nil
    core.add_thread(function() reader(sess) end)

    local args = cfg().run_args
    if type(args) == "table" then
      local q = {}
      for _, a in ipairs(args) do table.insert(q, nk.shell_quote(tostring(a))) end
      args = table.concat(q, " ")
    end
    args = args or ""
    nk.show_panel(OUT_PANEL, "$ " .. bin .. (args ~= "" and (" " .. args) or "") .. "\n")

    local ok2, err = pcall(function()
      cmd(sess, "-gdb-set mi-async on")
      local r = console(sess, "source " .. nk.root() .. "/tools/nkgdb.py")
      sess.python = r and r.class == "done"
      -- register numbers (once)
      r = cmd(sess, "-data-list-register-names")
      sess.reg_by_number, sess.reg_numbers = {}, ""
      local want = { rip = true, eflags = true }
      for _, n in ipairs(GPR) do want[n] = true end
      local nums = {}
      for i, name in ipairs(r and r.data["register-names"] or {}) do
        if want[name] then sess.reg_by_number[i - 1] = name; table.insert(nums, i - 1) end
      end
      sess.reg_numbers = table.concat(nums, " ")
      -- stdin /dev/null first, so a "< input.txt" in run_args wins
      console(sess, "set args < /dev/null " .. args .. " > " .. nk.shell_quote(outfile) .. " 2>&1")
      local n = 0
      for file, set in pairs(nk.breakpoints()) do
        for line in pairs(set) do
          if insert_breakpoint(sess, file, line) then n = n + 1 end
        end
      end
      if n == 0 then
        local t = cmd(sess, "-break-insert -t main")
        if not t or t.class ~= "done" then cmd(sess, "-break-insert -t _start") end
      end
      local x = exec(sess, "-exec-run")
      if x and x.class == "error" then error("gdb: " .. (x.data.msg or "?"), 0) end
      if S ~= sess then return end
      core.log("nasmkit: debugging %s (F10 step, Shift+F10 into, Shift+F5 continue, Ctrl+F2 stop)",
               short(bin))
      refresh(sess, n > 0 and "breakpoint" or "start")
    end)
    sess.busy = false
    if not ok2 then core.error("nasmkit: debugger: %s", tostring(err)) end
    if S == sess and (sess.dead or not ok2) then
      if sess.dead then core.error("nasmkit: gdb ended unexpectedly") end
      end_session(sess)
      core.add_thread(function() shutdown(sess) end)
    end
  end

  local function stop_session(quiet)
    local sess = S
    if not sess then
      if not quiet then core.log("nasmkit: no debug session") end
      return
    end
    end_session(sess)
    poll_output(sess)
    nk.append_panel(OUT_PANEL, "\n[stopped]\n")
    set_regs_text("the debug session was stopped (Ctrl+F9 starts a new one)")
    M.stopping = true
    core.add_thread(function()
      shutdown(sess)
      M.stopping = false
      core.log("nasmkit: debug session stopped")
    end)
  end

  local function start()
    if S then stop_session(true) end
    if not find_exe(cfg().gdb) then
      core.error("nasmkit: gdb is not installed (Debian: sudo apt install gdb): no debugger")
      return
    end
    nk.build(function(bin, dir)
      core.add_thread(function() start_session(bin, dir) end)
    end)
  end

  local function step_over()
    action(function(sess)
      if sess.python then
        -- nk-next gives no result record under MI: the next command's
        -- result comes when it has finished
        send("-interpreter-exec console \"nk-next\"")
        local r = cmd(sess, "-data-evaluate-expression 1", 600)
        if not r then return end
        if sess.exit then return finish(sess) end
        refresh(sess)
      else
        local r = exec(sess, "-exec-next")
        if r and r.class == "error" then core.error("nasmkit: gdb: %s", r.data.msg or "?") end
        refresh(sess)
      end
    end)
  end

  local function step_into()
    action(function(sess)
      local r = exec(sess, "-exec-step")
      if r and r.class == "error" then core.error("nasmkit: gdb: %s", r.data.msg or "?") end
      if S == sess then refresh(sess) end
    end)
  end

  local function continue()
    action(function(sess)
      sess.cur = nil; core.redraw = true
      local r = exec(sess, "-exec-continue")
      if r and r.class == "error" then core.error("nasmkit: gdb: %s", r.data.msg or "?") end
      if S == sess then refresh(sess, sess.stop and sess.stop.reason == "breakpoint-hit" and "breakpoint" or nil) end
    end)
  end

  local function run_to_caret()
    local view = core.active_view
    local doc = view and view.doc
    if not (doc and doc.abs_filename) or view == regs_view then
      core.error("nasmkit: put the caret on a line of a source file")
      return
    end
    local file, line = doc.abs_filename, (doc:get_selection())
    action(function(sess)
      local r = cmd(sess, "-break-insert -t " .. bp_location(file, line))
      if not r or r.class ~= "done" then
        core.error("nasmkit: cannot stop at %s:%d: %s", short(file), line,
                   r and r.data.msg or "?")
        sess.state = "stopped"
        return
      end
      local num = r.data.bkpt and r.data.bkpt.number
      sess.cur = nil; core.redraw = true
      exec(sess, "-exec-continue")
      if S ~= sess then return end
      if num and not sess.exit then cmd(sess, "-break-delete " .. num) end
      refresh(sess, "run to the caret")
    end)
  end

  -- ---- F8 during a session: the breakpoint in gdb too ------------------------
  local function sync_breakpoints()
    local sess = S
    if not sess then return end
    core.add_thread(function()
      while sess.busy and not sess.running and S == sess do coroutine.yield(0.02) end
      if S ~= sess then return end
      local want = {}
      for file, set in pairs(nk.breakpoints()) do
        for line in pairs(set) do want[file .. ":" .. line] = { file, line } end
      end
      for key, num in pairs(sess.bps) do
        if not want[key] then cmd(sess, "-break-delete " .. num); sess.bps[key] = nil end
      end
      for key, fl in pairs(want) do
        if not sess.bps[key] then insert_breakpoint(sess, fl[1], fl[2]) end
      end
      M.synced = (M.synced or 0) + 1
    end)
  end
  for _, name in ipairs({ "nasmkit:toggle-breakpoint", "nasmkit:clear-breakpoints" }) do
    local c = command.map[name]
    if c then
      local perform = c.perform
      c.perform = function(...)
        perform(...)
        sync_breakpoints()
      end
    end
  end

  -- ---- commands and keys -----------------------------------------------------
  command.add(nil, { ["nasmkit:debug-start"] = start })
  command.add(function() return S ~= nil end, {
    ["nasmkit:debug-step-over"]    = step_over,
    ["nasmkit:debug-step-into"]    = step_into,
    ["nasmkit:debug-run-to-caret"] = run_to_caret,
    ["nasmkit:debug-continue"]     = continue,
    ["nasmkit:debug-stop"]         = function() stop_session() end,
  })
  keymap.add {
    ["ctrl+f9"]   = "nasmkit:debug-start",
    ["f10"]       = "nasmkit:debug-step-over",
    ["shift+f10"] = "nasmkit:debug-step-into",
    ["ctrl+f10"]  = "nasmkit:debug-run-to-caret",
    ["shift+f5"]  = "nasmkit:debug-continue",
    ["ctrl+f2"]   = "nasmkit:debug-stop",
  }

  -- (leaving Lite XL closes gdb's input: gdb then quits and kills the program)

  M.session = function() return S end
  M.idle = function() return S == nil or (not S.busy and S.state == "stopped") end
  M.current = function() return S and S.cur end
  M.find_exe = find_exe
  M.regs_view = function() return regs_view end
  return M
end
