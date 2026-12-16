-- debug.lua - a debugger inside Lite XL, on gdb (GDB/MI)         (nasmkit)
--
--   Ctrl+Shift+F9  nasmkit:debug-start     build, start under gdb, run to the
--                                          first F8 breakpoint (or the first
--                                          line of main/_start)
--   Ctrl+Shift+F9  nasmkit:debug-pause     while the program runs: stop it
--                                          where it is (an endless loop ...)
--   during a session (outside one these keys do their normal work):
--   F5             nasmkit:debug-continue  to the next breakpoint (or the end)
--   Shift+F5       nasmkit:debug-stop      kill the program and gdb
--   F10            nasmkit:debug-step-over one source line (a macro line is
--                                          one step: nk-next)
--   Shift+F10      nasmkit:debug-step-into into a call / invoke'd proc
--   Ctrl+Shift+F10 nasmkit:debug-run-to-caret
--   (no key)       nasmkit:debug-step-out  to the caller (gdb's finish)
--   (no key)       nasmkit:debug-memory    256 bytes at an address, in the
--                                          panel "nasmkit memory"
--   (no key)       nasmkit:debug-memory-qwords   bytes <-> qwords there
--   (no key)       nasmkit:debug-breakpoint-condition  a condition (gdb
--                                          syntax: rcx == 5) for the F8
--                                          breakpoint on the caret line
--   F8 during a session sets/removes the breakpoint in gdb too.
--
-- gdb runs with --interpreter=mi3 and tools/nkgdb.py; one thread reads its
-- records, so the editor never waits. The program's output goes to a file
-- that is shown in the panel "nasmkit debug output"; its stdin is /dev/null
-- (or a file: run_args may end with "< input.txt").
-- The registers, flags, the top of the stack, xmm0-xmm3, the call stack and
-- the conditional breakpoints are shown in the side panel "nasmkit
-- registers"; the current line has a coloured bar.
--
--   config.plugins.nasmkit.gdb = "gdb"          the gdb program
--   config.plugins.nasmkit.debug_line_color = { 70, 130, 210, 80 }
--   config.plugins.nasmkit.debug_condition_color = { 240, 200, 60, 255 }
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
  if cfg().debug_condition_color == nil then cfg().debug_condition_color = { 240, 200, 60, 255 } end

  local OUT_PANEL = "nasmkit debug output"
  local MEM_PANEL = "nasmkit memory"
  local M = {}            -- returned: for the tests
  local S                 -- the session, or nil
  -- conditional breakpoints: ["abs_file:line"] = "gdb condition"; they
  -- belong to the F8 breakpoint on that line (nk.breakpoints())
  local conditions = {}
  M.conditions = conditions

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

  -- (caret: also put the caret there; the current line only scrolls)
  local function show_line(file, line, caret)
    local ok, doc = pcall(core.open_doc, file)
    if not ok then return end
    local dv = core.root_view:open_doc(doc)
    if caret then doc:set_selection(line, 1) end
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

  local function set_regs_text(text, changed, frames)
    if not (regs_view and core.root_view.root_node:get_node_for_view(regs_view)) then
      regs_view = RegsView(Doc(nil, nil, true))
      local node = core.root_view:get_primary_node()
      node:split("right", regs_view, { x = true }, true)
    end
    local doc = regs_view.doc
    doc.panel_writing = true               -- (panels refuse other edits)
    doc:remove(1, 1, #doc.lines, #doc.lines[#doc.lines])
    doc:insert(1, 1, text)
    doc.panel_writing = false
    doc.new_file = false
    doc:clean()
    doc.panel_readonly = true
    doc:set_selection(1, 1)
    regs_view.changed = changed or {}
    regs_view.frames = frames or {}
    -- double-click (or Enter) on a call stack line shows that line
    regs_view.on_line = function(line)
      local fr = regs_view.frames[line]
      if fr then show_line(fr.file, fr.line, true); M.shown_frame = fr end
    end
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

  -- ---- NASM-style words to gdb expressions ------------------------------------
  -- rcx -> $rcx; a label -> its address ((long)&msg, like NASM); [x] -> the
  -- memory at x (qword unless byte/word/dword says otherwise). In "address"
  -- mode (the memory view) the outer [ ] only groups: "[rbx+8]" and
  -- "qword [x]" give the address rbx+8 and x. Returns the expression and the
  -- size word used (if any).
  local REG = {}
  for _, r in ipairs(GPR) do REG[r] = true end
  for _, r in ipairs({ "rip", "eflags", "eip", "ip", "eax", "ebx", "ecx", "edx", "esi",
                       "edi", "ebp", "esp", "ax", "bx", "cx", "dx", "si", "di", "bp",
                       "sp", "al", "bl", "cl", "dl", "ah", "bh", "ch", "dh", "sil",
                       "dil", "bpl", "spl", "cs", "ds", "ss", "es", "fs", "gs" }) do
    REG[r] = true
  end
  for i = 8, 15 do
    for _, suf in ipairs({ "d", "w", "b", "l" }) do REG["r" .. i .. suf] = true end
  end
  for i = 0, 15 do REG["xmm" .. i] = true end
  local CTYPE = { byte = "unsigned char", word = "unsigned short",
                  dword = "unsigned int", qword = "long" }
  local function to_gdb(src, mode)
    local out, i, size, used, depth, kinds = {}, 1, nil, nil, 0, {}
    while i <= #src do
      local c = src:sub(i, i)
      local w = src:match("^%$[%w_]+", i)               -- $rax, $_exitcode ...
                or src:match("^0[xX]%x+", i)
      if w then
        table.insert(out, w); i = i + #w
      elseif src:match("^%d%x*[hH]%f[^%w]", i) then     -- NASM 0FFh
        w = src:match("^%d%x*[hH]", i)
        table.insert(out, "0x" .. w:sub(1, -2)); i = i + #w
      elseif src:match("^%d", i) then
        w = src:match("^%d+", i)
        table.insert(out, w); i = i + #w
      elseif src:match("^[%a_.]", i) then
        w = src:match("^[%a_.][%w_.@]*", i)
        local lw = w:lower()
        i = i + #w
        if CTYPE[lw] then size = lw; used = lw
        elseif REG[lw] then table.insert(out, "$" .. lw)
        elseif src:match("^%s*%(", i) then table.insert(out, w)     -- a gdb function
        else
          table.insert(out, "(long)&" .. (w:find("[.@]") and ("'" .. w .. "'") or w))
        end
      elseif c == "[" then
        depth = depth + 1
        if mode == "address" and depth == 1 then
          kinds[depth] = false; table.insert(out, "(")
        else
          kinds[depth] = true
          table.insert(out, "*(" .. CTYPE[size or "qword"] .. " *)(")
        end
        size = nil; i = i + 1
      elseif c == "]" then
        depth = math.max(0, depth - 1)
        table.insert(out, ")"); i = i + 1
      else
        table.insert(out, c); i = i + 1
      end
    end
    return (table.concat(out):match("^%s*(.-)%s*$")), used
  end
  M.to_gdb = to_gdb

  -- ---- the memory view: 256 bytes at an address, refreshed at every stop ------
  local MEM_BYTES = 256
  M.mem_qwords = false
  local function render_memory(sess)
    if not M.mem_expr or S ~= sess then return end
    local expr = to_gdb(M.mem_expr, "address")
    local r = cmd(sess, "-data-read-memory-bytes " .. mi_quote(expr) .. " " .. MEM_BYTES)
    if S ~= sess then return end
    local lines = {}
    local mem = r and r.class == "done" and r.data.memory and r.data.memory[1]
    if not (mem and mem.contents and mem.begin) then
      lines[1] = string.format("memory at %s: cannot read it (%s)", M.mem_expr,
                               r and r.data.msg or "no answer")
      lines[2] = "(nasmkit:debug-memory asks for another address)"
    else
      local base = math.tointeger(tonumber(mem.begin)) or 0
      if mem.offset then base = base + (math.tointeger(tonumber(mem.offset)) or 0) end
      local hx = mem.contents
      local bytes = {}
      for k = 1, #hx // 2 do bytes[k] = tonumber(hx:sub(k * 2 - 1, k * 2), 16) end
      local prev = M.mem_prev and M.mem_prev.base == base and M.mem_prev.bytes
      table.insert(lines, string.format("memory at %s = 0x%x  (%d bytes, %s; * = changed since the last stop)",
                   M.mem_expr, base, #bytes, M.mem_qwords and "qwords" or "bytes"))
      for row = 0, (#bytes - 1) // 16 do
        local first = row * 16 + 1
        local ch = false
        if prev then
          for k = first, math.min(first + 15, #bytes) do
            if prev[k] ~= bytes[k] then ch = true end
          end
        end
        local text
        if M.mem_qwords then
          local q = {}
          for k = 0, 1 do
            local v, ok = 0, true
            for b = 7, 0, -1 do
              local x = bytes[first + k * 8 + b]
              if not x then ok = false; break end
              v = (v << 8) | x
            end
            if ok then table.insert(q, string.format("0x%016x", v)) end
          end
          text = string.format("0x%016x  %s", base + row * 16, table.concat(q, "  "))
        else
          local h, a = {}, {}
          for k = first, first + 15 do
            local x = bytes[k]
            table.insert(h, x and string.format("%02x", x) or "  ")
            if k == first + 7 then table.insert(h, "") end
            a[#a + 1] = x and ((x >= 32 and x < 127) and string.char(x) or ".") or " "
          end
          text = string.format("0x%016x  %s  %s", base + row * 16, table.concat(h, " "),
                               table.concat(a))
        end
        table.insert(lines, text .. (ch and "  *" or ""))
      end
      M.mem_prev = { base = base, bytes = bytes }
    end
    M.memory_text = table.concat(lines, "\n")
    M.mem_renders = (M.mem_renders or 0) + 1
    nk.show_panel(MEM_PANEL, M.memory_text .. "\n")
  end

  local function refresh(sess, why)
    if sess.exit then return finish(sess) end
    local paused = sess.pausing
    sess.pausing = nil
    -- send them all, then collect (one round trip)
    local t_frame = send("-stack-info-frame")
    local t_regs = send("-data-list-register-values x " .. sess.reg_numbers)
    local t_stack = send("-data-read-memory-bytes $rsp 64")
    local t_xmm = {}
    for i = 0, 3 do t_xmm[i] = send("-data-evaluate-expression $xmm" .. i) end
    local t_frames = send("-stack-list-frames 0 15")
    local t_pc = send("-data-read-memory-bytes \"$pc-2\" 2")
    local t_prog = send("-interpreter-exec console \"info program\"")
    local fr = wait(sess, t_frame, 30)
    local rg = wait(sess, t_regs, 30)
    local st = wait(sess, t_stack, 30)
    local xm = {}
    for i = 0, 3 do xm[i] = wait(sess, t_xmm[i], 30) end
    local fs = wait(sess, t_frames, 30)
    local pc = wait(sess, t_pc, 30)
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
                  or string.format("%s in %s (no source line: F5 or F10 to go on)",
                                   frame.addr or "?", frame.func or "??")
    local signal = (pg.console or ""):match("signal (SIG%w+)")
    if sess.stop and sess.stop.reason == "signal-received" then
      signal = sess.stop["signal-name"] or signal
    end
    if paused and (signal == nil or signal == "SIGINT") then
      signal, why = nil, "paused"
    end

    -- where it stopped, if that is not your code
    local hint
    local pcm = pc and pc.data.memory and pc.data.memory[1]
    local in_syscall = paused and pcm and pcm.contents == "0f05"
    local in_lib = frame.fullname and frame.fullname:find("/lib/[^/]+%.asm$")
    if in_syscall or in_lib then
      hint = (in_syscall and "in a system call (waiting in the kernel)" or "")
             .. (in_syscall and in_lib and ", " or "")
             .. (in_lib and ("in library code (lib/" .. short(frame.fullname) .. ", "
                             .. (frame.func or "?") .. ")") or "")
      hint = hint .. ": Step out (nasmkit:debug-step-out) returns to the caller, F5 continues"
    end
    M.hint = hint

    local lines, changed, frames = {}, {}, {}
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
      if paused then
        core.log("nasmkit: paused at %s%s", where, hint and ("  " .. hint) or "")
      end
    end
    if hint then add(hint, true) end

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

    -- the call stack: double-click a frame to see its line
    add("-- call stack  (double-click: show the line)")
    M.frames = {}
    for _, f in ipairs(fs and fs.data.stack or {}) do
      local fl_ = tonumber(f.line or "")
      local loc = f.fullname and fl_ and string.format("%s:%d", short(f.fullname), fl_)
                  or (f.addr or "?")
      add(string.format("#%-2s %-14s %s", f.level or "?", f.func or "??", loc))
      table.insert(M.frames, { func = f.func, file = f.fullname, line = fl_ })
      if f.fullname and fl_ then frames[#lines] = { file = f.fullname, line = fl_ } end
    end
    if #M.frames == 0 then add("  (gdb gives none here)") end

    -- the conditional breakpoints
    local conds = {}
    for key, c in pairs(conditions) do table.insert(conds, { key, c }) end
    if #conds > 0 then
      table.sort(conds, function(a, b) return a[1] < b[1] end)
      add("-- conditional breakpoints")
      for _, kc in ipairs(conds) do
        local file, ln = kc[1]:match("^(.*):(%d+)$")
        add(string.format("%s:%s  if %s", short(file), ln, kc[2]))
        frames[#lines] = { file = file, line = tonumber(ln) }
      end
    end
    add("")
    add("* = changed since the last stop")
    sess.prev = now
    M.regs = now
    set_regs_text(table.concat(lines, "\n"), changed, frames)
    render_memory(sess)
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
    set_regs_text(text .. "\n\n(the debug session has ended: Ctrl+Shift+F9 starts a new one)")
    core.log("nasmkit: %s; debug session ended", text)
    end_session(sess)
    core.add_thread(function() shutdown(sess) end)
  end

  -- ---- breakpoints: F8's (nk.breakpoints()) plus their conditions, in gdb ------
  -- nk.breakpoints() is re-read every time: its lines follow your edits.
  -- sess.bps["file:line"] = { num = gdb's number, cond = condition or nil }
  local function bp_location(file, line) return mi_quote(file .. ":" .. line) end

  local function insert_breakpoint(sess, file, line, cond)
    local r = cmd(sess, "-break-insert "
                  .. (cond and ("-c " .. mi_quote((to_gdb(cond, "condition"))) .. " ") or "")
                  .. bp_location(file, line))
    if r and r.class == "done" and r.data.bkpt then
      sess.bps[file .. ":" .. line] = { num = r.data.bkpt.number, cond = cond }
      return true
    elseif r and cond then
      -- gdb did not understand the condition: a plain breakpoint, said so
      core.warn("nasmkit: breakpoint %s:%d: the condition %s: %s; it stops every time",
                short(file), line, cond, r.data.msg or "?")
      r = cmd(sess, "-break-insert " .. bp_location(file, line))
      if r and r.class == "done" and r.data.bkpt then
        sess.bps[file .. ":" .. line] = { num = r.data.bkpt.number, cond = cond }
        return true
      end
    elseif r then
      core.warn("nasmkit: breakpoint %s:%d%s: %s", short(file), line,
                cond and (" if " .. cond) or "", r.data.msg or "?")
    end
  end

  -- the conditions of breakpoints that are gone go too
  local function prune_conditions()
    local bps = nk.breakpoints()
    for key in pairs(conditions) do
      local file, line = key:match("^(.*):(%d+)$")
      if not (bps[file] and bps[file][tonumber(line)]) then conditions[key] = nil end
    end
  end

  -- make gdb's breakpoints what the editor has; returns how many there are
  local function sync_now(sess)
    while sess.syncing do coroutine.yield(0.02) end
    if S ~= sess then return 0 end
    sess.syncing = true
    local ok, n = pcall(function()
      prune_conditions()
      local want, n = {}, 0
      for file, set in pairs(nk.breakpoints()) do
        for line in pairs(set) do
          local key = file .. ":" .. line
          want[key] = { file, line, conditions[key] }
        end
      end
      for key, b in pairs(sess.bps) do
        if not want[key] or want[key][3] ~= b.cond then
          cmd(sess, "-break-delete " .. b.num); sess.bps[key] = nil
        end
      end
      for key, w in pairs(want) do
        if not sess.bps[key] then insert_breakpoint(sess, w[1], w[2], w[3]) end
        if sess.bps[key] then n = n + 1 end
      end
      return n
    end)
    sess.syncing = false
    if not ok then core.error("nasmkit: debugger: %s", tostring(n)); return 0 end
    M.synced = (M.synced or 0) + 1
    return n
  end

  -- ---- actions ---------------------------------------------------------------
  -- run fn(sess) in a thread, one action at a time; gdb's breakpoints are
  -- brought up to date first (lines may have moved while you edited)
  local function action(fn)
    local sess = S
    if not sess then return end
    if sess.busy then
      core.log("nasmkit: the program is %s (Ctrl+Shift+F9 pauses it, Shift+F5 stops it)",
               sess.running and "running" or "busy")
      return
    end
    sess.busy = true
    sess.state = "running"
    core.add_thread(function()
      local ok, err = pcall(function()
        sync_now(sess)
        fn(sess)
      end)
      sess.busy = false
      if not ok then core.error("nasmkit: debugger: %s", tostring(err)) end
      if S == sess and sess.dead then
        core.error("nasmkit: gdb ended unexpectedly")
        end_session(sess)
      end
    end)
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
    M.output, M.why, M.last_exit, M.hint, M.mem_prev = "", nil, nil, nil, nil
    M.keys_in_front()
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
      -- mi-async: the program runs while gdb still takes commands, so
      -- -exec-interrupt can pause it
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
      local n = sync_now(sess)
      if n == 0 then
        local t = cmd(sess, "-break-insert -t main")
        if not t or t.class ~= "done" then cmd(sess, "-break-insert -t _start") end
      end
      core.log("nasmkit: debugging %s (F10 step, Shift+F10 into, F5 continue, "
               .. "Ctrl+Shift+F9 pause, Shift+F5 stop)", short(bin))
      local x = exec(sess, "-exec-run")
      if x and x.class == "error" then error("gdb: " .. (x.data.msg or "?"), 0) end
      if S ~= sess then return end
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
    set_regs_text("the debug session was stopped (Ctrl+Shift+F9 starts a new one)")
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

  -- the program runs (continue, an endless loop ...): stop it where it is.
  -- The action that let it run sees the stop and shows it ("paused").
  local function pause()
    local sess = S
    if not (sess and sess.running) then
      core.log("nasmkit: the program is not running")
      return
    end
    if sess.pausing then return end
    sess.pausing = true
    core.add_thread(function()
      local r = cmd(sess, "-exec-interrupt", 5)
      if S == sess and sess.running and (not r or r.class == "error") and sess.pid then
        -- no answer (or mi-async off): interrupt the program itself
        pcall(process.start, { "kill", "-INT", tostring(sess.pid) })
      end
    end)
  end

  local function report(r)
    if r and r.class == "error" then core.error("nasmkit: gdb: %s", r.data.msg or "?") end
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
        report(exec(sess, "-exec-next"))
        refresh(sess)
      end
    end)
  end

  local function step_into()
    action(function(sess)
      report(exec(sess, "-exec-step"))
      if S == sess then refresh(sess) end
    end)
  end

  local function step_out()
    action(function(sess)
      local r = exec(sess, "-exec-finish")
      if r and r.class == "error" then
        core.warn("nasmkit: cannot step out here (%s): use F5 or a breakpoint after the call",
                  r.data.msg or "?")
        sess.state = "stopped"
        return
      end
      if S == sess then refresh(sess, "stepped out") end
    end)
  end

  local function continue()
    action(function(sess)
      sess.cur = nil; core.redraw = true
      report(exec(sess, "-exec-continue"))
      if S == sess then refresh(sess, sess.stop and sess.stop.reason == "breakpoint-hit" and "breakpoint" or nil) end
    end)
  end

  local function caret_line()
    local view = core.active_view
    local doc = view and view.doc
    if not (doc and doc.abs_filename) or view == regs_view or view:is(nk.PanelView) then
      return nil
    end
    return doc.abs_filename, (doc:get_selection()), doc
  end

  local function run_to_caret()
    local file, line = caret_line()
    if not file then
      core.error("nasmkit: put the caret on a line of a source file")
      return
    end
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
      sync_now(sess)
    end)
  end
  for _, name in ipairs({ "nasmkit:toggle-breakpoint", "nasmkit:clear-breakpoints" }) do
    local c = command.map[name]
    if c then
      local perform = c.perform
      c.perform = function(...)
        perform(...)
        prune_conditions()
        sync_breakpoints()
      end
    end
  end

  -- ---- conditional breakpoints ------------------------------------------------
  -- set_condition(file, line, cond): "" or nil removes the condition (the
  -- breakpoint stays); a line without a breakpoint gets one
  local function set_condition(file, line, cond)
    cond = cond and cond:match("^%s*(.-)%s*$") or ""
    local bps = nk.breakpoints()
    if not (bps[file] and bps[file][line]) then
      bps[file] = bps[file] or {}
      bps[file][line] = true
    end
    local key = file .. ":" .. line
    conditions[key] = cond ~= "" and cond or nil
    core.log("nasmkit: breakpoint at %s:%d%s", short(file), line,
             cond ~= "" and (" stops only if " .. cond) or " (no condition)")
    core.redraw = true
    sync_breakpoints()
  end
  M.set_condition = set_condition

  local function breakpoint_condition()
    local file, line, doc = caret_line()
    if not file then
      core.error("nasmkit: put the caret on a line of a source file")
      return
    end
    local bps = nk.breakpoints()
    if not (bps[file] and bps[file][line]) then
      command.perform("nasmkit:toggle-breakpoint")       -- F8: its marks, its saving
    end
    core.command_view:enter("Stop only if (gdb syntax: rcx == 5, $rax > 100; empty: always)", {
      text = conditions[file .. ":" .. line] or "",
      submit = function(text) set_condition(file, line, text) end,
    })
  end

  -- the lines move with your edits, like F8's breakpoints
  local function shift_conditions(file, fn)
    local moved = {}
    for key, c in pairs(conditions) do
      local f, l = key:match("^(.*):(%d+)$")
      if f == file then
        local nl = fn(tonumber(l))
        conditions[key] = nil
        if nl then moved[f .. ":" .. nl] = c end
      end
    end
    for k, c in pairs(moved) do conditions[k] = c end
  end
  local raw_insert = Doc.raw_insert
  function Doc:raw_insert(line, col, text, ...)
    if self.abs_filename and next(conditions) and not self.panel_readonly then
      local _, n = text:gsub("\n", "")
      if n > 0 then
        local lead = #((self.lines[line] or ""):match("^[ \t]*"))
        shift_conditions(self.abs_filename, function(l)
          if l > line or (l == line and col <= lead + 1) then return l + n end
          return l
        end)
      end
    end
    return raw_insert(self, line, col, text, ...)
  end
  local raw_remove = Doc.raw_remove
  function Doc:raw_remove(line1, col1, line2, col2, ...)
    if self.abs_filename and next(conditions) and line2 > line1 and not self.panel_readonly then
      local head_kept = (self.lines[line1] or ""):sub(1, col1 - 1):match("%S") ~= nil
      local tail_kept = (self.lines[line2] or ""):sub(col2):match("%S") ~= nil
      shift_conditions(self.abs_filename, function(l)
        if l > line2 then return l - (line2 - line1) end
        if l == line2 then return tail_kept and line1 or nil end
        if l == line1 then return head_kept and line1 or nil end
        if l < line1 then return l end
        return nil
      end)
    end
    return raw_remove(self, line1, col1, line2, col2, ...)
  end

  -- a conditional breakpoint: a small square of another colour in F8's mark
  local draw_line_gutter = DocView.draw_line_gutter
  function DocView:draw_line_gutter(line, x, y, width)
    local lh = draw_line_gutter(self, line, x, y, width)
    local file = self.doc and self.doc.abs_filename
    if file and conditions[file .. ":" .. line] then
      local bps = nk.breakpoints()
      if bps[file] and bps[file][line] then
        local size = math.floor(self:get_line_height() * 0.5)
        local inner = math.max(2, math.floor(size / 2))
        renderer.draw_rect(x + style.padding.x / 2 + (size - inner) / 2,
                           y + (self:get_line_height() - inner) / 2,
                           inner, inner, cfg().debug_condition_color)
      end
    end
    return lh
  end

  -- ---- the memory view's commands ----------------------------------------------
  -- (a size word chooses the view: "qword [x]" shows qwords, "byte [x]" bytes)
  local function show_memory(expr, keep_view)
    expr = expr and expr:match("^%s*(.-)%s*$") or ""
    if expr == "" then return end
    if expr ~= M.mem_expr then M.mem_prev = nil end
    M.mem_expr = expr
    local _, size = to_gdb(expr, "address")
    if size and not keep_view then M.mem_qwords = size == "qword" end
    local sess = S
    if sess and not sess.busy then
      action(function(s) render_memory(s); s.state = "stopped" end)
    else
      nk.show_panel(MEM_PANEL, "memory at " .. expr .. ": shown when the program stops\n")
    end
  end
  M.show_memory = show_memory

  -- ---- commands and keys -----------------------------------------------------
  command.add(nil, {
    ["nasmkit:debug-start"] = start,
    ["nasmkit:debug-breakpoint-condition"] = breakpoint_condition,
  })
  command.add(function() return S ~= nil and S.running == true end, {
    ["nasmkit:debug-pause"] = pause,
  })
  command.add(function() return S ~= nil end, {
    ["nasmkit:debug-step-over"]    = step_over,
    ["nasmkit:debug-step-into"]    = step_into,
    ["nasmkit:debug-step-out"]     = step_out,
    ["nasmkit:debug-run-to-caret"] = run_to_caret,
    ["nasmkit:debug-continue"]     = continue,
    ["nasmkit:debug-stop"]         = function() stop_session() end,
    ["nasmkit:debug-memory"]       = function()
      core.command_view:enter("Memory at (rsp, msg, [rbx+8], qword [x])", {
        text = M.mem_expr or "",
        submit = show_memory,
      })
    end,
    ["nasmkit:debug-memory-qwords"] = function()
      M.mem_qwords = not M.mem_qwords
      if M.mem_expr then show_memory(M.mem_expr, true) end
    end,
  })

  -- Xfce takes Ctrl+F1..F12: Ctrl+Shift+F9 starts (and pauses). The session's
  -- keys go in front of the normal ones (F5 run, Shift+F5 run in the panel,
  -- F10 ...): outside a session their commands are not valid, so Lite XL
  -- goes on to the next command bound to the key.
  local SESSION_KEYS = {
    { "ctrl+shift+f9",  { "nasmkit:debug-pause", "nasmkit:debug-start" } },
    { "f5",             { "nasmkit:debug-continue" } },
    { "shift+f5",       { "nasmkit:debug-stop" } },
    { "f10",            { "nasmkit:debug-step-over" } },
    { "shift+f10",      { "nasmkit:debug-step-into" } },
    { "ctrl+shift+f10", { "nasmkit:debug-run-to-caret" } },
  }
  do
    local map = {}
    for _, kc in ipairs(SESSION_KEYS) do map[kc[1]] = kc[2] end
    keymap.add(map)
  end
  -- the stroke as keymap.map spells it (modifiers in Lite XL's order)
  local function stroke_name(stroke)
    if keymap.map[stroke] then return stroke end
    for s in pairs(keymap.map) do
      local a, b = {}, {}
      for k in s:gmatch("[^+]+") do a[k] = true end
      for k in stroke:gmatch("[^+]+") do b[k] = true end
      local same = true
      for k in pairs(a) do if not b[k] then same = false end end
      for k in pairs(b) do if not a[k] then same = false end end
      if same then return s end
    end
    return stroke
  end
  -- feature files loaded later (run.lua) put their keys in front: this puts
  -- the session's back in front (at start-up, and at every session start)
  function M.keys_in_front()
    for _, kc in ipairs(SESSION_KEYS) do
      local s = stroke_name(kc[1])
      local list = keymap.map[s] or {}
      local mine = {}
      for _, c in ipairs(kc[2]) do mine[c] = true end
      for i = #list, 1, -1 do if mine[list[i]] then table.remove(list, i) end end
      for i = #kc[2], 1, -1 do table.insert(list, 1, kc[2][i]) end
      keymap.map[s] = list
    end
  end
  core.add_thread(function() M.keys_in_front() end)
  M.stroke_name = stroke_name

  -- (leaving Lite XL closes gdb's input: gdb then quits and kills the program)

  M.session = function() return S end
  M.idle = function() return S == nil or (not S.busy and S.state == "stopped") end
  M.running = function() return S ~= nil and S.running == true end
  M.current = function() return S and S.cur end
  M.find_exe = find_exe
  M.regs_view = function() return regs_view end
  return M
end
