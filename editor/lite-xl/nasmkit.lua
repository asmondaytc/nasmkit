-- mod-version:3
-- =============================================================================
--  nasmkit.lua - NASM build / run / debug workflow for Lite XL       (nasmkit)
-- =============================================================================
--  Install: symlink into ~/.config/lite-xl/plugins/  (see README)
--
--    F7          nasmkit:build          assemble + link the current .asm file
--    F5          nasmkit:run            build, then run it in a terminal
--    F9          nasmkit:debug-edb      build, then open it in edb (F8 breakpoints
--                                       copied to the clipboard as addresses)
--    Shift+F9    nasmkit:debug-gdb      build, then tools/nkgdb -t (gdb) in a terminal
--    Shift+F7    nasmkit:show-log       open the last build's full output
--    Ctrl+Alt+N  nasmkit:new-program    new .asm file from a template
--    F1          nasmkit:help           the docs note for the word at the caret
--    F12         nasmkit:goto-definition  find where a label/proc/macro is defined
--    Ctrl+Alt+O  nasmkit:outline        jump to a proc/label/macro in this file
--    F8          nasmkit:toggle-breakpoint  (Shift+F9 starts gdb at them)
--    F4          nasmkit:next-diagnostic      next error/warning of the last build
--    Shift+F4    nasmkit:previous-diagnostic  (also nasmkit:clear-diagnostics,
--                                         nasmkit:toggle-build-on-save)
--    (no key)    nasmkit:clear-breakpoints, nasmkit:copy-breakpoint-addresses
--                (F9's edb addresses to the clipboard), nasmkit:reload-docs
--    Enter in a panel  nasmkit:panel-open-line  (like a double-click)
--    autocomplete: every nasmkit macro and x86 instruction, with a summary
--    status bar: the syntax of the macro on the caret's line (str_eq A, B)
--
--  On a failed build the cursor jumps to the first error line.
--  Diagnostics: every error and warning of a build (nasm, nksizecheck, nklint, ld)
--  gets a wavy underline and a bar in the gutter (red error, yellow warning);
--  with the caret on that line the status bar shows the message, as does
--  hovering the line number.
--  Marks follow inserted/deleted lines and are replaced by the next build.
--  Settings (put in ~/.config/lite-xl/init.lua to override):
--    config.plugins.nasmkit.root     = "/path/to/nasmkit"   (found by itself:
--                                     $NASMKIT_HOME, ~/.local/share/nasmkit,
--                                     /usr/local/share/nasmkit, /usr/share/nasmkit,
--                                     ~/development/nasmkit)
--    config.plugins.nasmkit.terminal = { "xfce4-terminal", "-x" }
--    config.plugins.nasmkit.build_on_save = true   (default false): saving a
--                                     .asm/.inc builds it, or its project, in
--                                     the background and updates the marks
--    config.plugins.nasmkit.build_on_save_delay = 0.3   seconds of quiet
--                                     after a save before that build
--    config.plugins.nasmkit.theme = "energy-green"   (false: keep the colours)
--  The feature files in nasmkit/ (run, live, symbols, edit, listing, debug)
--  add their own keys and settings: see the top of each file, and the notes
--  docs/01 Getting Started/Lite XL*.md.
-- =============================================================================
local core    = require "core"
local command = require "core.command"
local keymap  = require "core.keymap"
local config  = require "core.config"
local common  = require "core.common"
local syntax  = require "core.syntax"
local style   = require "core.style"

-- where nasmkit lives: $NASMKIT_HOME, an installed kit (make install), or
-- the source checkout; the first one that has include/syscalls.inc
local function find_root()
  local home = os.getenv("HOME") or ""
  for _, dir in ipairs({ os.getenv("NASMKIT_HOME") or "",
                         home .. "/.local/share/nasmkit",
                         "/usr/local/share/nasmkit",
                         "/usr/share/nasmkit",
                         home .. "/development/nasmkit" }) do
    if dir ~= "" and system.get_file_info(dir .. "/include/syscalls.inc") then return dir end
  end
  return home .. "/development/nasmkit"
end

config.plugins.nasmkit = common.merge({
  -- colour theme applied while Lite XL still has its stock colours;
  -- false = leave the colours alone. Any file in the colors folder works.
  theme    = "energy-green",
  root     = find_root(),
  terminal = { "xfce4-terminal", "-x" },   -- command prefix; program follows
  build_on_save = false,  -- saving a .asm/.inc builds it in the background
  build_on_save_delay = 0.3,  -- seconds of quiet after a save before that build
}, config.plugins.nasmkit)

local function cfg() return config.plugins.nasmkit end

-- ---------------------------------------------------------------- syntax ---
-- Treat .inc files as x86 assembly too (the bundled plugin only knows .asm/.s)
core.add_thread(function()
  pcall(require, "plugins.language_assembly_x86")
  for _, s in ipairs(syntax.items) do
    if s.name == "x86 Assembly" then
      table.insert(s.files, "%.inc$")
      table.insert(s.files, "%.mac$")
    end
  end
end)

-- --------------------------------------------------------------- helpers ---
local log_path = USERDIR .. PATHSEP .. "nasmkit_last_build.log"
local children = {}          -- keep detached processes referenced

local function current_asm()
  local view = core.active_view
  local doc = view and view.doc
  if not (doc and doc.abs_filename) then
    core.error("nasmkit: current view is not a saved file")
    return nil
  end
  local f = doc.abs_filename
  if f:match("%.inc$") then
    -- an include file builds the project it belongs to
    local d = common.dirname(f)
    while d and d ~= "" do
      if system.get_file_info(d .. PATHSEP .. "nkproject") then return doc end
      local up = common.dirname(d)
      if not up or up == d then break end
      d = up
    end
    core.error("nasmkit: %s is an include file outside a project: build the .asm that includes it", common.basename(f))
    return nil
  end
  if not f:match("%.asm$") then
    core.error("nasmkit: %s is not a .asm file", common.basename(f))
    return nil
  end
  return doc
end

-- the project folder of a .inc file (current_asm has checked there is one)
local function inc_project(file)
  local d = common.dirname(file)
  while d and d ~= "" do
    if system.get_file_info(d .. PATHSEP .. "nkproject") then return d end
    local up = common.dirname(d)
    if not up or up == d then break end
    d = up
  end
end

-- ---- "a build finished": for the feature files ---------------------------------
-- on_build(fn): fn(info) after every build (F7, F5, build on save ...), with
-- info = { target =, dir =, ok = true/false, output =, binary = path or
-- nil, background = true for a build on save }
local build_hooks = {}
local function on_build(fn) table.insert(build_hooks, fn) end
local function build_finished(info)
  for _, fn in ipairs(build_hooks) do
    local ok, err = pcall(fn, info)
    if not ok then core.error("nasmkit: build hook: %s", tostring(err)) end
  end
end

local function save_all_dirty()
  for _, doc in ipairs(core.docs) do
    if doc.abs_filename and doc:is_dirty() then doc:save() end
  end
end

local function shell_quote(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

local function launch(cmd, cwd)
  local ok, proc = pcall(process.start, cmd, { cwd = cwd, detach = true })
  if not ok then
    core.error("nasmkit: could not start %s: %s", cmd[1], tostring(proc))
    return
  end
  table.insert(children, proc)
  -- forget finished ones
  for i = #children, 1, -1 do
    if not children[i]:running() then table.remove(children, i) end
  end
end

local function in_terminal(shell_cmd, cwd)
  local cmd = {}
  for _, a in ipairs(cfg().terminal) do table.insert(cmd, a) end
  table.insert(cmd, "sh")
  table.insert(cmd, "-c")
  table.insert(cmd, shell_cmd)
  launch(cmd, cwd)
end

-- =============================================================================
--  Diagnostics: every error and warning of the last build, marked in the code
-- =============================================================================
local Doc        = require "core.doc"
local DocView    = require "core.docview"
local StatusView = require "core.statusview"

-- diags[abs_path] = { { line =, severity = "error"|"warning", msg =,
--                       source = the .asm whose assembly printed it (or nil) }, ... }
local diags = {}
local diag_order = {}        -- the same entries, in the order of the build output

local function abs_path(path, dir)
  if path:sub(1, 1) ~= "/" then path = dir .. PATHSEP .. path end
  return system.absolute_path(path) or path
end

-- Parse nkbuild's output (nksizecheck, nasm, ld or gcc). Returns a list of
-- entries in output order and the set of sources that were assembled.
--   path:12: error: ...      path:12: fatal: ...      path:12: warning: ...
--   path:12:(.text+0x6): undefined reference to `x'   (ld, from the DWARF lines)
local function parse_diagnostics(output, dir)
  local list, assembled, seen = {}, {}, {}
  local source                                 -- the .asm being assembled
  for text in output:gmatch("[^\n]+") do
    if text:match("^%+ nasm ") then
      local src = text:match("^.*%.o (.+)$")
      if src then source = abs_path(src, dir); assembled[source] = true end
    elseif text:match("^%+ ") then
      source = nil                             -- ld / gcc from here on
    else
      local path, line, rest = text:match("^(.-):(%d+):(.*)$")
      if path and path ~= "" then
        local severity, msg
        local kind, m = rest:match("^%s*(%a+):%s*(.*)$")
        if kind == "error" or kind == "fatal" or kind == "panic" then
          severity, msg = "error", m
        elseif kind == "warning" then
          severity, msg = "warning", m
        else
          local m2 = rest:match("^%([^%)]*%):%s*(.*)$")    -- ld: (.text+0x6): msg
          if m2 then
            if m2:match("^warning:") then severity, msg = "warning", m2:gsub("^warning:%s*", "")
            else severity, msg = "error", m2 end
          end
        end
        if severity then
          local file = abs_path(path, dir)
          local own = text:match("%[nk%a+%]%s*$") and file or source   -- nksizecheck, nklint run before nasm
          local key = file .. ":" .. line .. ":" .. msg
          if not seen[key] then
            seen[key] = true
            table.insert(list, { file = file, line = tonumber(line), severity = severity,
                                 msg = msg, source = own })
          end
        end
      end
    end
  end
  return list, assembled
end

-- Replace the diagnostics with a build's. A warning from a source that this
-- (incremental) build did not assemble again is still true: it is kept.
local function set_diagnostics(list, assembled)
  local keep = {}
  for _, d in ipairs(diag_order) do
    if d.severity == "warning" and d.source and not assembled[d.source] then
      table.insert(keep, d)
    end
  end
  diags, diag_order = {}, {}
  local function add(d)
    diags[d.file] = diags[d.file] or {}
    table.insert(diags[d.file], d)
    table.insert(diag_order, d)
  end
  for _, d in ipairs(list) do add(d) end
  for _, d in ipairs(keep) do add(d) end
  core.redraw = true
end

local function clear_diagnostics()
  diags, diag_order = {}, {}
  core.redraw = true
end

local function count_diagnostics()
  local e, w = 0, 0
  for _, d in ipairs(diag_order) do
    if d.severity == "error" then e = e + 1 else w = w + 1 end
  end
  return e, w
end

-- the diagnostics on one line of a file (errors first), or nil
local function line_diagnostics(file, line)
  local list = file and diags[file]
  if not list then return nil end
  local res
  for _, d in ipairs(list) do
    if d.line == line then
      res = res or {}
      table.insert(res, d)
    end
  end
  if res then table.sort(res, function(a, b) return a.severity < b.severity end) end
  return res
end

local function severity_color(sev)
  return sev == "error" and style.error or style.warn
end

local function diagnostic_text(list)
  local parts = {}
  for _, d in ipairs(list) do table.insert(parts, d.severity .. ": " .. d.msg) end
  local s = table.concat(parts, "  |  ")
  if #s > 200 then s = s:sub(1, 197) .. "..." end
  return s
end

local function open_at(path, line)
  local ok, doc = pcall(core.open_doc, path)
  if not ok then return false end
  local dv = core.root_view:open_doc(doc)
  line = common.clamp(line, 1, #doc.lines)
  doc:set_selection(line, 1)
  dv:scroll_to_line(line, true, true)
  return true
end

local function jump_to_first_error()
  for _, d in ipairs(diag_order) do
    if d.severity == "error" and system.get_file_info(d.file) and open_at(d.file, d.line) then
      return
    end
  end
end

-- F4 / Shift+F4: the next / previous diagnostic, ordered by file and line,
-- starting from the caret; wraps around.
local function step_diagnostic(dir)
  local all = {}
  for _, d in ipairs(diag_order) do table.insert(all, d) end
  if #all == 0 then core.log("nasmkit: no diagnostics"); return end
  table.sort(all, function(a, b)
    if a.file ~= b.file then return a.file < b.file end
    return a.line < b.line
  end)
  local doc = core.active_view and core.active_view.doc
  local file = doc and doc.abs_filename or ""
  local line = doc and doc.abs_filename and (doc:get_selection()) or 0
  local function after(d) return d.file > file or (d.file == file and d.line > line) end
  local function before(d) return d.file < file or (d.file == file and d.line < line) end
  local pick
  if dir > 0 then
    for _, d in ipairs(all) do if after(d) then pick = d; break end end
    pick = pick or all[1]
  else
    for i = #all, 1, -1 do if before(all[i]) then pick = all[i]; break end end
    pick = pick or all[#all]
  end
  if open_at(pick.file, pick.line) then
    core.status_view:show_message("!", severity_color(pick.severity),
      string.format("%s:%d: %s", common.basename(pick.file), pick.line,
                    diagnostic_text(line_diagnostics(pick.file, pick.line) or { pick })))
  end
end

-- ---- keep the marks on their lines while you edit ----------------------------
-- Lines inserted or removed above a mark move it; a mark whose whole line is
-- deleted goes away. Editing the marked line itself keeps the mark (it may
-- still be wrong); the next build replaces all marks anyway.
local raw_insert = Doc.raw_insert
function Doc:raw_insert(line, col, text, ...)
  local list = self.abs_filename and diags[self.abs_filename]
  if list then
    local _, n = text:gsub("\n", "")
    if n > 0 then
      local lead = #((self.lines[line] or ""):match("^[ \t]*"))
      for _, d in ipairs(list) do
        -- inserting at or before the first character pushes the line down
        if d.line > line or (d.line == line and col <= lead + 1) then d.line = d.line + n end
      end
    end
  end
  return raw_insert(self, line, col, text, ...)
end

local raw_remove = Doc.raw_remove
function Doc:raw_remove(line1, col1, line2, col2, ...)
  local list = self.abs_filename and diags[self.abs_filename]
  if list and line2 > line1 then
    -- afterwards line1 = head of line1 .. tail of line2
    local head_kept = (self.lines[line1] or ""):sub(1, col1 - 1):match("%S") ~= nil
    local tail_kept = (self.lines[line2] or ""):sub(col2):match("%S") ~= nil
    local keep = {}
    for _, d in ipairs(list) do
      if d.line > line2 then
        d.line = d.line - (line2 - line1); table.insert(keep, d)
      elseif d.line == line2 then
        if tail_kept then d.line = line1; table.insert(keep, d) end
      elseif d.line == line1 then
        if head_kept then table.insert(keep, d) end      -- the rest of the line is gone
      elseif d.line < line1 then
        table.insert(keep, d)
      end
    end
    if #keep ~= #list then
      local gone = {}
      for _, d in ipairs(list) do gone[d] = true end
      for _, d in ipairs(keep) do gone[d] = nil end
      for i = #diag_order, 1, -1 do if gone[diag_order[i]] then table.remove(diag_order, i) end end
      diags[self.abs_filename] = keep
    end
  end
  return raw_remove(self, line1, col1, line2, col2, ...)
end

-- ---- drawing: a wavy underline under the code, a bar in the gutter ------------
local function squiggle(x1, x2, y, color)
  local w = math.max(2, math.floor(2 * SCALE))
  local h = math.max(1, math.floor(SCALE + 0.5))
  local i = 0
  while x1 < x2 do
    renderer.draw_rect(x1, y + (i % 2) * h, math.min(w, x2 - x1), h, color)
    x1, i = x1 + w, i + 1
  end
end

local draw_line_text = DocView.draw_line_text
function DocView:draw_line_text(line, x, y)
  local lh = draw_line_text(self, line, x, y)
  local list = line_diagnostics(self.doc.abs_filename, line)
  if list then
    local text = self.doc.lines[line] or ""
    local first = text:find("%S") or 1
    local last = #text:gsub("%s+$", "") + 1
    local x1 = x + self:get_col_x_offset(line, first)
    local x2 = x + self:get_col_x_offset(line, math.max(last, first))
    x2 = math.max(x2, x1 + self:get_font():get_width("    "))
    x2 = math.min(x2, self.position.x + self.size.x)
    local font_h = self:get_font():get_height()
    local uy = y + self:get_line_text_y_offset() + font_h - math.max(1, math.floor(SCALE))
    squiggle(x1, x2, uy, severity_color(list[1].severity))
  end
  return lh
end

-- the status bar shows the message of the line with the caret
if not core.status_view:get_item("nasmkit:diagnostic") then core.status_view:add_item({
  name = "nasmkit:diagnostic",
  alignment = StatusView.Item.LEFT,
  predicate = function()
    local dv = core.active_view
    if not (dv and dv:is(DocView) and dv.doc and dv.doc.abs_filename) then return false end
    return line_diagnostics(dv.doc.abs_filename, (dv.doc:get_selection())) ~= nil
  end,
  get_item = function()
    local dv = core.active_view
    local list = line_diagnostics(dv.doc.abs_filename, (dv.doc:get_selection()))
    if not list then return {} end
    return { severity_color(list[1].severity), diagnostic_text(list) }
  end,
  command = "nasmkit:next-diagnostic",
  tooltip = "F4: next diagnostic, Shift+F4: previous",
}) end

-- hovering the gutter marker shows the message too
local hover_tip = false
local on_mouse_moved = DocView.on_mouse_moved
function DocView:on_mouse_moved(x, y, ...)
  local r = on_mouse_moved(self, x, y, ...)
  local list
  if self.hovering_gutter and self.doc.abs_filename and diags[self.doc.abs_filename] then
    local line = self:resolve_screen_position(x, y)
    list = line_diagnostics(self.doc.abs_filename, line)
  end
  if list then
    core.status_view:show_tooltip({ severity_color(list[1].severity), diagnostic_text(list) })
    hover_tip = true
  elseif hover_tip then
    core.status_view:remove_tooltip()
    hover_tip = false
  end
  return r
end

local on_mouse_left = DocView.on_mouse_left
function DocView:on_mouse_left(...)
  if hover_tip then core.status_view:remove_tooltip(); hover_tip = false end
  return on_mouse_left(self, ...)
end

-- =============================================================================
--  Building (F7 and friends, and build on save)
-- =============================================================================
local busy_fg = false          -- an F7/F5/F9 build is running or waiting
local busy_bg = false          -- a build-on-save build is running
local saving_for_build = false -- F7 is saving the documents: no build on save

-- Run nkbuild on TARGET in DIR (call from a thread). Returns output, rc;
-- rc is nil if nkbuild could not be started.
local function run_nkbuild(target, dir)
  local nkbuild = cfg().root .. "/tools/nkbuild"
  local ok, proc = pcall(process.start, { nkbuild, target },
                         { cwd = dir, stderr = process.REDIRECT_STDOUT })
  if not ok then return string.format("cannot run %s (%s)", nkbuild, tostring(proc)), nil end
  local chunks = {}
  while true do
    local s = proc:read_stdout()
    if s and #s > 0 then
      table.insert(chunks, s)
    elseif not proc:running() then
      local rest = proc:read_stdout()
      if rest and #rest > 0 then table.insert(chunks, rest) else break end
    else
      coroutine.yield(0.05)
    end
  end
  local output = table.concat(chunks)
  local f = io.open(log_path, "w")
  if f then f:write(output); f:close() end
  local list, assembled = parse_diagnostics(output, dir)
  set_diagnostics(list, assembled)
  return output, proc:returncode()
end

local function count_text()
  local e, w = count_diagnostics()
  local parts = {}
  if e > 0 then table.insert(parts, e .. (e == 1 and " error" or " errors")) end
  if w > 0 then table.insert(parts, w .. (w == 1 and " warning" or " warnings")) end
  return table.concat(parts, ", ")
end

-- Build the current file; calls on_ok(binary, dir) when it succeeds.
local function build(on_ok)
  if busy_fg then core.warn("nasmkit: a build is already running"); return end
  local doc = current_asm()
  if not doc then return end
  saving_for_build = true
  local ok, err = pcall(save_all_dirty)
  saving_for_build = false
  if not ok then core.error("nasmkit: %s", tostring(err)); return end

  local src = doc.abs_filename
  local dir = common.dirname(src)
  if src:match("%.inc$") then src = inc_project(src) or src end
  busy_fg = true
  core.log_quiet("nasmkit: building %s", common.basename(src))

  core.add_thread(function()
    while busy_bg do coroutine.yield(0.05) end   -- let a build on save finish
    local output, rc = run_nkbuild(src, dir)
    busy_fg = false
    if rc == nil then core.error("nasmkit: %s", output); return end
    build_finished({ target = src, dir = dir, ok = rc == 0, output = output,
                     binary = rc == 0 and output:match("built: ([^\n]+)") or nil })

    if rc == 0 then
      local bin = output:match("built: ([^\n]+)")
      local counts = count_text()
      if counts ~= "" then
        core.log("nasmkit: built %s  (%s: F4 goes to them)", bin or "?", counts)
      else
        core.log("nasmkit: built %s", bin or "?")
      end
      if on_ok and bin then on_ok(bin, dir) end
    else
      local first = output:match("[^\n]*error:[^\n]*") or output:match("[^\n]*fatal:[^\n]*")
                 or output:match("[^\n]*undefined reference[^\n]*")
      if not first then             -- last line that is not an echoed command
        for line in output:gmatch("[^\n]+") do
          if not line:match("^%+ ") then first = line end
        end
      end
      first = first or ("exit code " .. tostring(rc))
      core.error("nasmkit: build failed: %s  (Shift+F7 for full log)", first)
      jump_to_first_error()
    end
  end)
end

-- ---- build on save ------------------------------------------------------------
-- Saving a .asm/.inc file builds it (or its project) in the background: no
-- terminal, no jump; the marks and the status bar show the result. Saves that
-- come quickly after each other give one build; a save during a build gives
-- one more build after it.
local bg_request             -- { target =, dir =, at = time } waiting to run
local bg_thread = false

local function find_project(dir)
  local d = dir
  while d and d ~= "" do
    if system.get_file_info(d .. PATHSEP .. "nkproject") then return d end
    local up = common.dirname(d)
    if not up or up == d then return nil end
    d = up
  end
end

-- what a save of FILE should build: the file, its project, or nothing
local function save_build_target(file)
  if not (file:match("%.asm$") or file:match("%.inc$")) then return nil end
  local root = cfg().root
  for _, kit in ipairs({ root .. "/lib/", root .. "/include/" }) do
    if file:sub(1, #kit) == kit then return nil end   -- the kit itself: use make
  end
  local dir = common.dirname(file)
  local project = find_project(dir)
  if project then return project, project end
  if file:match("%.asm$") then return file, dir end
  return nil                                          -- a lone .inc: nothing to build
end

local function request_background_build(target, dir)
  bg_request = { target = target, dir = dir, at = system.get_time() + (cfg().build_on_save_delay or 0.3) }
  if bg_thread then return end
  bg_thread = true
  core.add_thread(function()
    while bg_request do
      local r = bg_request
      if system.get_time() < r.at or busy_fg or busy_bg then
        coroutine.yield(0.05)
      else
        bg_request = nil
        busy_bg = true
        local output, rc = run_nkbuild(r.target, r.dir)
        busy_bg = false
        if rc ~= nil then
          build_finished({ target = r.target, dir = r.dir, ok = rc == 0, output = output, background = true,
                           binary = rc == 0 and output:match("built: ([^\n]+)") or nil })
        end
        local name = common.basename(r.target)
        if rc == nil then
          core.error("nasmkit: %s", output)
        elseif rc == 0 then
          local counts = count_text()
          core.log_quiet("nasmkit: background build ok: %s", name)
          core.status_view:show_message("i", style.good,
            "nasmkit: built " .. name .. (counts ~= "" and ("  (" .. counts .. ": F4)") or ""))
        else
          local counts = count_text()
          core.log_quiet("nasmkit: background build failed: %s", name)
          core.status_view:show_message("!", style.error, "nasmkit: build of " .. name .. " failed"
            .. (counts ~= "" and ("  (" .. counts .. ": F4 goes to them)") or "  (Shift+F7 for the log)"))
        end
      end
    end
    bg_thread = false
  end)
end

local doc_save = Doc.save
function Doc:save(...)
  local res = doc_save(self, ...)
  if cfg().build_on_save and not saving_for_build and self.abs_filename then
    local target, dir = save_build_target(self.abs_filename)
    if target then request_background_build(target, dir) end
  end
  return res
end

-- =============================================================================
--  Help (F1), go to definition (F12), outline (Ctrl+Alt+O), autocomplete,
--  breakpoints (F8)
-- =============================================================================

-- ---- the documentation vault: name -> { path, summary } --------------------
local docs_index        -- built on first use
local function note_summary(text)
  local body = text:gsub("^%-%-%-\n.-\n%-%-%-\n", "")
  local after = body:match("\n?# [^\n]*\n+(.-)\n\n") or ""
  after = after:gsub("\n", " ")
  if after:match("^%*%*") or after:match("^|") or after:match("^```") then return "" end
  return (after:match("^(.-[%.!?])%s") or after):sub(1, 200)
end

local function build_docs_index()
  docs_index = {}
  local root = cfg().root .. PATHSEP .. "docs"
  local files = {}
  local function walk(dir, depth)
    if depth > 6 then return end
    for _, name in ipairs(system.list_dir(dir) or {}) do
      if name:sub(1, 1) ~= "." then
        local path = dir .. PATHSEP .. name
        local info = system.get_file_info(path)
        if info and info.type == "dir" then walk(path, depth + 1)
        elseif name:match("%.md$") then table.insert(files, path) end
      end
    end
  end
  walk(root, 0)
  -- macro notes win over instruction notes, which win over the rest
  local function rank(path)
    if path:find("04 Macros", 1, true) then return 1 end
    if path:find("11 Instructions", 1, true) then return 2 end
    return 3
  end
  table.sort(files, function(a, b)
    if rank(a) ~= rank(b) then return rank(a) < rank(b) end
    return a < b
  end)
  for _, path in ipairs(files) do
    local f = io.open(path, "r")
    if f then
      local text = f:read(4096) or ""
      f:close()
      local stem = common.basename(path):sub(1, -4)
      local entry = { path = path, summary = note_summary(text), rank = rank(path),
                      shown = stem }
      -- a macro's syntax lines (for the hint in the status bar)
      local syn = text:match("\n## Syntax%s*\n```[%w]*\n(.-)\n```")
      if syn and rank(path) == 1 then
        local lines = {}
        for l in syn:gmatch("[^\n]+") do
          l = l:gsub("^%s+", ""):gsub("%s+$", "")
          if l ~= "" and not l:match("^;") and #lines < 3 then table.insert(lines, l) end
        end
        entry.syntax = table.concat(lines, "   |   ")
      end
      local names = { stem }
      local fm = text:match("^%-%-%-\n(.-)\n%-%-%-")
      if fm then
        local list = fm:match("aliases:%s*%[(.-)%]")
        if list then
          for a in list:gmatch("[^,]+") do
            a = a:gsub("^%s*[\"']?", ""):gsub("[\"']?%s*$", "")
            if a ~= "" then table.insert(names, a) end
          end
        end
        local m = fm:match("\nmacro:%s*\"?([^\"\n]+)\"?") or fm:match("^macro:%s*\"?([^\"\n]+)\"?")
        if m then entry.shown = m end
      end
      for _, n in ipairs(names) do
        local k = n:lower()
        if not docs_index[k] then docs_index[k] = entry end
      end
    end
  end
  return docs_index
end

local function docs() return docs_index or build_docs_index() end

-- the identifier under the caret (letters, digits, _ . @ $ ?)
local function word_at_caret()
  local view = core.active_view
  local doc = view and view.doc
  if not doc then return nil end
  local line, col = doc:get_selection()
  local text = doc.lines[line] or ""
  local s, e = col, col - 1
  while s > 1 and text:sub(s - 1, s - 1):match("[%w_%.@%$%?]") do s = s - 1 end
  while e < #text and text:sub(e + 1, e + 1):match("[%w_%.@%$%?]") do e = e + 1 end
  if e < s then return nil end
  return text:sub(s, e), doc
end

local function show_help(word)
  local idx = docs()
  local entry = idx[word:lower()] or idx[(word:gsub("^%.", "")):lower()]
                or idx[(word:gsub("%..*$", "")):lower()]
  if not entry then
    core.warn("nasmkit: no note for '%s' (docs: %s)", word, cfg().root .. "/docs")
    return
  end
  core.root_view:open_doc(core.open_doc(entry.path))
  if entry.summary ~= "" then core.log("%s: %s", entry.shown, entry.summary) end
end

-- ---- go to definition ----------------------------------------------------------
local function project_root_of(file)
  local dir = common.dirname(file)
  local d = dir
  while d and d ~= "" do
    if system.get_file_info(d .. PATHSEP .. "nkproject") then return d end
    local up = common.dirname(d)
    if not up or up == d then break end
    d = up
  end
  return dir
end

local function source_files(root)
  local out = {}
  local function walk(dir, depth)
    if depth > 8 then return end
    for _, name in ipairs(system.list_dir(dir) or {}) do
      if name:sub(1, 1) ~= "." and name ~= "build" then
        local path = dir .. PATHSEP .. name
        local info = system.get_file_info(path)
        if info and info.type == "dir" then walk(path, depth + 1)
        elseif name:match("%.asm$") or name:match("%.inc$") then table.insert(out, path) end
      end
    end
  end
  walk(root, 0)
  local inc = cfg().root .. PATHSEP .. "include"
  if root ~= inc then
    for _, name in ipairs(system.list_dir(inc) or {}) do
      if name:match("%.inc$") then table.insert(out, inc .. PATHSEP .. name) end
    end
  end
  return out
end

local function definition_patterns(word)
  local w = word:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
  return {
    "^%s*" .. w .. "%s*:",                       -- label:
    "^%s*proc%s+" .. w .. "%s*[,;]", "^%s*proc%s+" .. w .. "%s*$",
    "^%s*cfunc%s+" .. w .. "%s*$",
    "^%s*%%i?macro%s+" .. w .. "[%s%.]",         -- %macro name n
    "^%s*%%[ix]*define%s+" .. w .. "[%s%(]", "^%s*%%[ix]*define%s+" .. w .. "$",
    "^%s*%%assign%s+" .. w .. "%s",
    "^%s*" .. w .. "%s+equ%s",
    "^%s*" .. w .. "%s+d[bwdqtoy]%f[%W]",        -- msg db "hello" (no colon)
    "^%s*" .. w .. "%s+res[bwdqtoy]%f[%W]",
    "^%s*" .. w .. "%s+times%f[%W]",
    "^%s*" .. w .. "%s+incbin%f[%W]",
    "^%s*struc%s+" .. w .. "%s*$",
    "^%s*cstr%s+" .. w .. "%s*,",
    "^%s*extern%s+[^;]*%f[%w_]" .. w .. "%f[^%w_]", -- declared in a header
  }
end

local function jump_to(path, line)
  local doc = core.open_doc(path)
  local dv = core.root_view:open_doc(doc)
  doc:set_selection(line, 1)
  dv:scroll_to_line(line, true, true)
end

local goto_definition
function goto_definition(word, cur_doc)
  local hits = {}
  local pats = definition_patterns(word)
  local files
  local scope_from, scope_to
  if word:sub(1, 1) == "." then
    files = { cur_doc.abs_filename }             -- a local label: this file,
    -- between the label (or proc) above the caret and the next one
    local caret = cur_doc:get_selection()
    local function scope_line(t)
      return t:match("^%s*proc%s") or t:match("^%s*cfunc%s") or t:match('^%s*testcase%s')
          or t:match("^[%a_][%w_]*%s*:") ~= nil
    end
    scope_from, scope_to = 1, #cur_doc.lines
    for n = caret, 1, -1 do
      if scope_line(cur_doc.lines[n]) then scope_from = n; break end
    end
    for n = scope_from + 1, #cur_doc.lines do
      if scope_line(cur_doc.lines[n]) then scope_to = n - 1; break end
    end
  else
    files = source_files(project_root_of(cur_doc.abs_filename))
  end
  for _, path in ipairs(files) do
    local f = io.open(path, "r")
    if f then
      local n = 0
      for text in f:lines() do
        n = n + 1
        local inside = not scope_from or (n >= scope_from and n <= scope_to)
        for i, pat in ipairs(pats) do
          if inside and text:match(pat) then
            table.insert(hits, { path = path, line = n, text = text, weak = (i == #pats) })
            break
          end
        end
      end
      f:close()
    end
  end
  -- prefer real definitions over "extern" declarations
  local strong = {}
  for _, h in ipairs(hits) do if not h.weak then table.insert(strong, h) end end
  if #strong > 0 then hits = strong end
  if #hits == 0 and word:find(".", 2, true) then
    -- Struct.field: go to the struc (or label) before the dot
    return goto_definition(word:match("^([^%.]+)"), cur_doc)
  end
  if #hits == 0 then
    core.warn("nasmkit: no definition of '%s' found", word)
  elseif #hits == 1 then
    jump_to(hits[1].path, hits[1].line)
  else
    local items = {}
    for _, h in ipairs(hits) do
      table.insert(items, { text = common.basename(h.path) .. ":" .. h.line .. "  " .. h.text:gsub("^%s+", ""),
                            hit = h })
    end
    core.command_view:enter("Definitions of " .. word, {
      suggest = function(text)
        local res = {}
        for _, it in ipairs(items) do
          if it.text:lower():find(text:lower(), 1, true) then table.insert(res, it) end
        end
        return res
      end,
      validate = function(_, item) return item ~= nil end,
      submit = function(_, item) jump_to(item.hit.path, item.hit.line) end,
    })
  end
end

-- ---- outline of the current file ------------------------------------------------
local function outline(doc)
  local items = {}
  for n, text in ipairs(doc.lines) do
    local kind, name
    name = text:match("^%s*proc%s+([%w_%.]+)")
    if name then kind = "proc" end
    if not name then name = text:match("^%s*cfunc%s+([%w_%.]+)"); if name then kind = "cfunc" end end
    if not name then name = text:match("^([%a_][%w_]*):"); if name then kind = "label" end end
    if not name then name = text:match("^%s*%%i?macro%s+([%.%w_]+)"); if name then kind = "macro" end end
    if not name then name = text:match("^%s*struc%s+([%w_]+)"); if name then kind = "struc" end end
    if name then
      table.insert(items, { text = name, info = kind .. "  line " .. n, line = n })
    end
  end
  if #items == 0 then core.warn("nasmkit: nothing to list in this file"); return end
  core.command_view:enter("Go to symbol", {
    suggest = function(text)
      local res = {}
      for _, it in ipairs(items) do
        if text == "" or it.text:lower():find(text:lower(), 1, true) then table.insert(res, it) end
      end
      return res
    end,
    validate = function(_, item) return item ~= nil end,
    submit = function(_, item) jump_to(doc.abs_filename, item.line) end,
  })
end

-- ---- theme ----------------------------------------------------------------
-- Applied only while the colours are still Lite XL's stock theme, so a theme
-- you load yourself in init.lua (it runs before plugins) is never replaced.
do
  local theme = cfg().theme
  local stock = { common.color "#2e2e32" }
  local bg = style.background
  local untouched = bg and bg[1] == stock[1] and bg[2] == stock[2] and bg[3] == stock[3]
  if theme and untouched then
    local file = cfg().root .. "/editor/lite-xl/colors/" .. theme .. ".lua"
    local ok, err
    if system.get_file_info(file) then
      ok, err = pcall(dofile, file)
    else
      ok, err = pcall(core.reload_module, "colors." .. theme)
    end
    if not ok then core.warn("nasmkit: theme %s: %s", theme, tostring(err)) end
  end
end

-- ---- highlighting: nasmkit's macros as assembler words ------------------------
-- The x86 syntax knows instructions and registers; this adds every nasmkit
-- macro (print, proc, .if ...) with the "keyword2" colour used for db/equ.
core.add_thread(function()
  pcall(require, "plugins.language_assembly_x86")
  for _, s in ipairs(syntax.items) do
    if s.name == "x86 Assembly" and s.symbols then
      for name, entry in pairs(docs()) do
        if entry.rank == 1 then
          local word = entry.shown:gsub("^%.", "")
          if not s.symbols[word] and not s.symbols[word:lower()] then
            s.symbols[word] = "keyword2"
          end
        end
      end
      for _, word in ipairs({ "proc", "endproc", "uses", "local", "invoke", "return" }) do
        s.symbols[word] = s.symbols[word] or "keyword2"
      end
    end
  end
end)

-- ---- the syntax of the macro on the caret's line, in the status bar --------
-- (a line with a diagnostic shows that instead)
local function caret_macro_syntax()
  local dv = core.active_view
  if not (dv and dv:is(DocView) and dv.doc and dv.doc.abs_filename) then return nil end
  local f = dv.doc.abs_filename
  if not (f:match("%.asm$") or f:match("%.inc$")) then return nil end
  local line = dv.doc:get_selection()
  if line_diagnostics(f, line) then return nil end
  local text = dv.doc.lines[line] or ""
  local word = text:match("^%s*[%w_.]+:%s*([%.%w_]+)") or text:match("^%s*([%.%w_]+)")
  if not word then return nil end
  if not docs_index then build_docs_index() end
  local e = docs_index[word:lower()] or docs_index[word:gsub("^%.", ""):lower()]
  if e and e.syntax and e.syntax ~= "" then return e end
  return nil
end

if not core.status_view:get_item("nasmkit:syntax") then core.status_view:add_item({
  name = "nasmkit:syntax",
  alignment = StatusView.Item.LEFT,
  predicate = function() return caret_macro_syntax() ~= nil end,
  get_item = function()
    local e = caret_macro_syntax()
    if not e then return {} end
    return { style.accent, e.syntax, style.dim, "   F1: help" }
  end,
  command = "nasmkit:help",
  tooltip = "the syntax of this line's macro (F1: its note)",
}) end

-- ---- autocomplete: every macro and instruction, with its summary -------------
core.add_thread(function()
  local ok, autocomplete = pcall(require, "plugins.autocomplete")
  if not ok then return end
  local items = {}
  for name, entry in pairs(docs()) do
    if entry.rank == 1 then
      if name == entry.shown:lower() or name == entry.shown then
        items[entry.shown] = { info = "nasmkit", desc = entry.summary }
      end
    elseif entry.rank == 2 and name:match("^[%a][%w]*$") then
      items[name] = { info = "instruction", desc = entry.summary }
    end
  end
  autocomplete.add { name = "nasmkit", files = { "%.asm$", "%.inc$" }, items = items }
end)

-- ---- breakpoints: F8 toggles; Shift+F9 starts gdb stopped at them -------------
local breakpoints = {}           -- [abs_filename] = { [line] = true }

-- ---- breakpoints follow edits, and are kept between sessions -------------------
-- Same rules as the error marks: lines inserted or removed above a breakpoint
-- move it; deleting its whole line removes it. They are saved (with the
-- file's line numbers at that moment) in USERDIR/nasmkit_breakpoints.lua
-- when they change and when a file is saved, and read at start-up.
local bp_file = USERDIR .. PATHSEP .. "nasmkit_breakpoints.lua"

local function save_breakpoints()
  local out = { "-- nasmkit breakpoints (F8); written by the plugin\nreturn {\n" }
  local files = {}
  for file in pairs(breakpoints) do table.insert(files, file) end
  table.sort(files)
  for _, file in ipairs(files) do
    local lines = {}
    for l in pairs(breakpoints[file]) do table.insert(lines, l) end
    table.sort(lines)
    if #lines > 0 then
      table.insert(out, string.format("  [%q] = { %s },\n", file, table.concat(lines, ", ")))
    end
  end
  table.insert(out, "}\n")
  local f = io.open(bp_file, "w")
  if f then f:write(table.concat(out)); f:close() end
end

local function load_breakpoints()
  local chunk = loadfile(bp_file)
  if not chunk then return end
  local ok, t = pcall(chunk)
  if not ok or type(t) ~= "table" then return end
  for file, lines in pairs(t) do
    if type(file) == "string" and type(lines) == "table" and system.get_file_info(file) then
      local set = {}
      for _, l in ipairs(lines) do if type(l) == "number" then set[l] = true end end
      if next(set) then breakpoints[file] = set end
    end
  end
end
load_breakpoints()

local bp_raw_insert = Doc.raw_insert
function Doc:raw_insert(line, col, text, ...)
  local set = self.abs_filename and breakpoints[self.abs_filename]
  if set then
    local _, n = text:gsub("\n", "")
    if n > 0 then
      local lead = #((self.lines[line] or ""):match("^[ \t]*"))
      local moved = {}
      for b in pairs(set) do
        if b > line or (b == line and col <= lead + 1) then moved[b + n] = true else moved[b] = true end
      end
      breakpoints[self.abs_filename] = moved
    end
  end
  return bp_raw_insert(self, line, col, text, ...)
end

local bp_raw_remove = Doc.raw_remove
function Doc:raw_remove(line1, col1, line2, col2, ...)
  local set = self.abs_filename and breakpoints[self.abs_filename]
  if set and line2 > line1 then
    local head_kept = (self.lines[line1] or ""):sub(1, col1 - 1):match("%S") ~= nil
    local tail_kept = (self.lines[line2] or ""):sub(col2):match("%S") ~= nil
    local moved = {}
    for b in pairs(set) do
      if b > line2 then moved[b - (line2 - line1)] = true
      elseif b == line2 then if tail_kept then moved[line1] = true end
      elseif b == line1 then if head_kept then moved[b] = true end
      elseif b < line1 then moved[b] = true end
    end
    breakpoints[self.abs_filename] = moved
  end
  return bp_raw_remove(self, line1, col1, line2, col2, ...)
end

local bp_doc_save = Doc.save
function Doc:save(...)
  local res = bp_doc_save(self, ...)
  if self.abs_filename and breakpoints[self.abs_filename] then save_breakpoints() end
  return res
end

local function toggle_breakpoint()
  local doc = core.active_view and core.active_view.doc
  if not (doc and doc.abs_filename) then return end
  local line = doc:get_selection()
  local set = breakpoints[doc.abs_filename] or {}
  breakpoints[doc.abs_filename] = set
  set[line] = (not set[line]) or nil
  core.log_quiet("nasmkit: breakpoint %s at %s:%d", set[line] and "set" or "removed",
                 common.basename(doc.abs_filename), line)
  save_breakpoints()
end

local function gdb_breakpoint_args()
  local args, n = {}, 0
  for file, set in pairs(breakpoints) do
    for line in pairs(set) do
      table.insert(args, "-b " .. shell_quote(file .. ":" .. line))
      n = n + 1
    end
  end
  return table.concat(args, " "), n
end

-- { {addr = "0x401005", text = "0x401005  file.asm:12  _start+5"}, ... }
local function edb_breakpoint_addresses(bin)
  local locs = {}
  for file, set in pairs(breakpoints) do
    for line in pairs(set) do table.insert(locs, file .. ":" .. line) end
  end
  if #locs == 0 then return {} end
  local cmd = { cfg().root .. "/tools/nkaddr", bin }
  for _, l in ipairs(locs) do table.insert(cmd, l) end
  local ok, p = pcall(process.start, cmd)
  if not ok or not p then return {} end
  p:wait(5000)
  local out, res = p:read_stdout(65536) or "", {}
  for line in out:gmatch("[^\n]+") do
    local addr = line:match("^(0x%x+)")
    if addr then table.insert(res, { addr = addr, text = line }) end
  end
  for line in (p:read_stderr(65536) or ""):gmatch("[^\n]+") do core.warn("%s", line) end
  return res
end

local function copy_breakpoint_addresses(bin)
  local addrs = edb_breakpoint_addresses(bin)
  if #addrs == 0 then return end
  local list = {}
  for _, a in ipairs(addrs) do
    core.log("nasmkit: edb breakpoint %s", a.text)
    table.insert(list, a.addr)
  end
  system.set_clipboard(table.concat(list, "\n"))
  core.log("nasmkit: %d breakpoint address(es) copied: in edb press Ctrl+G, paste one, then F2", #list)
end

local breakpoint_color = { common.color "#e0524a" }
local draw_line_gutter = DocView.draw_line_gutter
function DocView:draw_line_gutter(line, x, y, width)
  local lh = draw_line_gutter(self, line, x, y, width)
  local set = self.doc and self.doc.abs_filename and breakpoints[self.doc.abs_filename]
  if set and set[line] then
    local size = math.floor(self:get_line_height() * 0.5)
    renderer.draw_rect(x + style.padding.x / 2, y + (self:get_line_height() - size) / 2,
                       size, size, breakpoint_color)
  end
  local list = line_diagnostics(self.doc and self.doc.abs_filename, line)
  if list then                 -- a bar at the left edge of the gutter
    renderer.draw_rect(x, y, math.max(2, math.floor(3 * SCALE)), self:get_line_height(),
                       severity_color(list[1].severity))
  end
  return lh
end

command.add(nil, {
  ["nasmkit:help"] = function()
    local word = word_at_caret()
    if word then show_help(word) end
  end,
  ["nasmkit:goto-definition"] = function()
    local word, doc = word_at_caret()
    if word and doc and doc.abs_filename then goto_definition(word, doc) end
  end,
  ["nasmkit:outline"] = function()
    local doc = core.active_view and core.active_view.doc
    if doc then outline(doc) end
  end,
  ["nasmkit:toggle-breakpoint"] = toggle_breakpoint,
  ["nasmkit:clear-breakpoints"] = function()
    breakpoints = {}
    save_breakpoints()
    core.log("nasmkit: all breakpoints removed")
  end,
  ["nasmkit:next-diagnostic"] = function() step_diagnostic(1) end,
  ["nasmkit:previous-diagnostic"] = function() step_diagnostic(-1) end,
  ["nasmkit:clear-diagnostics"] = function()
    clear_diagnostics()
    core.log("nasmkit: diagnostics cleared")
  end,
  ["nasmkit:toggle-build-on-save"] = function()
    cfg().build_on_save = not cfg().build_on_save
    core.log("nasmkit: build on save %s", cfg().build_on_save and "on" or "off")
  end,
  ["nasmkit:reload-docs"] = function()
    build_docs_index()
    core.log("nasmkit: documentation index rebuilt")
  end,
})

-- -------------------------------------------------------------- commands ---
command.add(nil, {
  ["nasmkit:build"] = function() build() end,

  ["nasmkit:run"] = function()
    build(function(bin, dir)
      in_terminal(shell_quote(bin) ..
        '; rc=$?; printf "\\n[exit code %d] press Enter to close " "$rc"; read _',
        dir)
    end)
  end,

  ["nasmkit:debug-edb"] = function()
    build(function(bin, dir)
      -- edb takes no "break file:line": turn the F8 breakpoints into code
      -- addresses (tools/nkaddr), log them and put them on the clipboard,
      -- to paste into edb's Goto (Ctrl+G) and set with F2
      copy_breakpoint_addresses(bin)
      launch({ "edb", "--run", bin }, dir)
    end)
  end,

  ["nasmkit:copy-breakpoint-addresses"] = function()
    build(function(bin) copy_breakpoint_addresses(bin) end)
  end,

  ["nasmkit:debug-gdb"] = function()
    build(function(bin, dir)
      -- tools/nkgdb: gdb with Intel syntax and the nk-* commands; with -b
      -- breakpoints it runs the program to the first one
      local bps = gdb_breakpoint_args()
      in_terminal(shell_quote(cfg().root .. "/tools/nkgdb") .. " -t " .. bps .. " "
                  .. shell_quote(bin), dir)
    end)
  end,

  ["nasmkit:new-program"] = function()
    local nknew = cfg().root .. "/tools/nknew"
    -- template list from "nknew --list":  name  description
    local templates = {}
    local p = process.start({ nknew, "--list" })
    p:wait(process.WAIT_INFINITE)
    for line in (p:read_stdout() or ""):gmatch("[^\n]+") do
      local name, info = line:match("^(%S+)%s+(.*)$")
      if name then table.insert(templates, { text = name, info = info }) end
    end

    core.command_view:enter("Template", {
      suggest = function(text)
        local res = {}
        for _, t in ipairs(templates) do
          if t.text:find(text, 1, true) then table.insert(res, t) end
        end
        return res
      end,
      validate = function(text, item) return item ~= nil end,
      submit = function(_, item)
        local base = (core.root_project and core.root_project().path) or core.project_dir
        core.command_view:enter("New " .. item.text .. " program (path)", {
          text = base .. PATHSEP,
          submit = function(path)
            if not path:match("^/") then path = base .. PATHSEP .. path end
            local is_project = item.text == "project"
            if is_project then
              path = path:gsub("/+$", "")
            elseif not path:match("%.asm$") then
              path = path .. ".asm"
            end
            local proc = process.start({ nknew, item.text, path },
                                       { stderr = process.REDIRECT_STDOUT })
            proc:wait(process.WAIT_INFINITE)
            local out = proc:read_stdout() or ""
            if proc:returncode() == 0 then
              local open = is_project and (path .. "/src/main.asm") or path
              core.root_view:open_doc(core.open_doc(open))
              core.log("nasmkit: created %s", path)
            else
              core.error("nasmkit: %s", (out:gsub("\n$", "")))
            end
          end,
        })
      end,
    })
  end,

  ["nasmkit:show-log"] = function()
    local ok, doc = pcall(core.open_doc, log_path)
    if ok then core.root_view:open_doc(doc)
    else core.error("nasmkit: no build log yet") end
  end,
})

keymap.add {
  ["f7"]       = "nasmkit:build",
  ["f5"]       = "nasmkit:run",
  ["f9"]       = "nasmkit:debug-edb",
  ["shift+f9"] = "nasmkit:debug-gdb",
  ["shift+f7"]  = "nasmkit:show-log",
  ["ctrl+alt+n"] = "nasmkit:new-program",
  ["f1"]         = "nasmkit:help",
  ["f12"]        = "nasmkit:goto-definition",
  ["ctrl+alt+o"] = "nasmkit:outline",
  ["f8"]         = "nasmkit:toggle-breakpoint",
  ["f4"]         = "nasmkit:next-diagnostic",
  ["shift+f4"]   = "nasmkit:previous-diagnostic",
}

-- ---- the toolbox for the feature files -------------------------------------
-- Each file editor/lite-xl/nasmkit/NAME.lua returns function(nk) ... end and
-- is called with this table once, at start-up. They are loaded from the kit
-- itself (cfg().root), so the plugin stays a single file to link or copy.

-- run_capture(cmd, opts) - run a program to its end (call from a thread):
-- returns its output (stdout and stderr together, or only stdout with
-- opts.stdout_only) and its exit code (nil if it could not be started; the
-- output is then the reason). opts.cwd: its directory; opts.input: text
-- for its stdin; opts.env: extra "NAME=value" settings.
local function run_capture(cmd, opts)
  opts = opts or {}
  local infile
  -- stdin always from a file (empty unless opts.input): no pipe to feed, and
  -- Lite XL's REDIRECT_DISCARD would give the program a closed stdin
  infile = os.tmpname()
  local f = io.open(infile, "wb"); f:write(opts.input or ""); f:close()
  local wrapped = { "sh", "-c", 'exec "$@" < "$0"', infile }
  for _, a in ipairs(cmd) do table.insert(wrapped, a) end
  cmd = wrapped
  local popts = { cwd = opts.cwd, stdin = process.REDIRECT_DISCARD }
  if not opts.stdout_only then popts.stderr = process.REDIRECT_STDOUT end
  if opts.env then popts.env = opts.env end
  local ok, proc = pcall(process.start, cmd, popts)
  if not ok then
    if infile then os.remove(infile) end
    return tostring(proc), nil
  end
  local chunks = {}
  while true do
    local s = proc:read_stdout()
    if s and #s > 0 then
      table.insert(chunks, s)
    elseif not proc:running() then
      local rest = proc:read_stdout()
      if rest and #rest > 0 then table.insert(chunks, rest) else break end
    else
      coroutine.yield(0.02)
    end
  end
  if infile then os.remove(infile) end
  return table.concat(chunks), proc:returncode()
end

-- ---- panels: read-only text views at the bottom ---------------------------------
-- show_panel(name, text, on_line) - open (or reuse) the panel called NAME
-- under the editor and put TEXT in it; double-clicking a line, or Enter on
-- it, calls on_line(line_number, line_text). Returns the panel's doc.
-- append_panel(name, text) adds to the end (for output that keeps coming).
local PanelView = DocView:extend()
function PanelView:new(doc)
  PanelView.super.new(self, doc)
  self.target_height = 240 * SCALE
end
function PanelView:get_name() return self.panel_name end
-- a fixed-height pane: Lite XL takes the height from the view and resizes
-- it (dragging the divider) through set_target_size
function PanelView:set_target_size(axis, value)
  if axis == "y" then self.target_height = value; return true end
end
function PanelView:update(...)
  self.size.y = self.target_height
  return PanelView.super.update(self, ...)
end
function PanelView:on_mouse_pressed(button, x, y, clicks)
  local r = PanelView.super.on_mouse_pressed(self, button, x, y, clicks)
  if clicks == 2 and self.on_line then
    local line = self.doc:get_selection()
    self.on_line(line, self.doc.lines[line]:gsub("\n$", ""))
    return true
  end
  return r
end
local panels = {}                        -- name -> view

local function set_text(doc, text)
  doc.panel_writing = true
  doc:remove(1, 1, #doc.lines, #doc.lines[#doc.lines])
  doc:insert(1, 1, text)
  doc.panel_writing = false
  doc.new_file = false                   -- (an unnamed doc with text counts
  doc:clean()                            --  as unsaved: a panel never is)
  doc.panel_readonly = true
end

local function show_panel(name, text, on_line)
  local view = panels[name]
  if not (view and core.root_view.root_node:get_node_for_view(view)) then
    local doc = Doc(nil, nil, true)
    view = PanelView(doc)
    view.panel_name = name
    panels[name] = view
    local node = core.root_view:get_primary_node()
    node:split("down", view, { y = true }, true)
  end
  view.on_line = on_line
  set_text(view.doc, text or "")
  view.doc:set_selection(1, 1)
  return view.doc, view
end

local function append_panel(name, text)
  local view = panels[name]
  if not (view and core.root_view.root_node:get_node_for_view(view)) then
    return show_panel(name, text)
  end
  local doc = view.doc
  doc.panel_writing = true
  doc:insert(#doc.lines, #doc.lines[#doc.lines] + 1, text)
  doc.panel_writing = false
  doc.new_file = false
  doc:clean()
  doc:set_selection(#doc.lines, 1)
  view:scroll_to_line(#doc.lines, true)
  return doc, view
end

local function close_panel(name)
  local view = panels[name]
  if view then
    local node = core.root_view.root_node:get_node_for_view(view)
    if node then node:close_view(core.root_view.root_node, view) end
    panels[name] = nil
  end
end

-- panels are output: no edit of any kind (typing, Enter, paste, delete,
-- undo) changes them; only the panel functions write (panel_writing)
local panel_text_input = DocView.on_text_input
function DocView:on_text_input(text, ...)
  if self.doc.panel_readonly then return end
  return panel_text_input(self, text, ...)
end
local panel_raw_insert, panel_raw_remove = Doc.raw_insert, Doc.raw_remove
function Doc:raw_insert(...)
  if self.panel_readonly and not self.panel_writing then return end
  return panel_raw_insert(self, ...)
end
function Doc:raw_remove(...)
  if self.panel_readonly and not self.panel_writing then return end
  return panel_raw_remove(self, ...)
end
local function panel_view_active()
  local v = core.active_view
  return v and v:is(PanelView) and v.on_line ~= nil, v
end
command.add(panel_view_active, {
  ["nasmkit:panel-open-line"] = function(v)
    local line = v.doc:get_selection()
    v.on_line(line, (v.doc.lines[line] or ""):gsub("\n$", ""))
  end,
})
keymap.add({ ["return"] = "nasmkit:panel-open-line", ["keypad enter"] = "nasmkit:panel-open-line" })

local nk = {
  cfg = cfg, root = function() return cfg().root end,
  current_asm = current_asm, save_all_dirty = save_all_dirty,
  launch = launch, in_terminal = in_terminal, shell_quote = shell_quote,
  abs_path = abs_path, open_at = open_at, jump_to = jump_to,
  build = build, run_nkbuild = run_nkbuild, run_capture = run_capture,
  find_project = find_project, project_root_of = project_root_of,
  source_files = source_files, definition_patterns = definition_patterns,
  goto_definition = goto_definition, word_at_caret = word_at_caret,
  docs = docs, show_help = show_help,
  parse_diagnostics = parse_diagnostics, set_diagnostics = set_diagnostics,
  clear_diagnostics = clear_diagnostics, line_diagnostics = line_diagnostics,
  diagnostics = function() return diag_order end,
  breakpoints = function() return breakpoints end,
  save_breakpoints = save_breakpoints,
  gdb_breakpoint_args = gdb_breakpoint_args,
  show_panel = show_panel, append_panel = append_panel, close_panel = close_panel,
  on_build = on_build,
  PanelView = PanelView,
  modules = {},                          -- name -> what its function returned
}

do
  local base = cfg().root .. PATHSEP .. "editor" .. PATHSEP .. "lite-xl" .. PATHSEP
  package.path = base .. "?.lua;" .. package.path
  local dir = base .. "nasmkit"
  local names = {}
  for _, f in ipairs(system.list_dir(dir) or {}) do
    local n = f:match("^(.+)%.lua$")
    if n then table.insert(names, n) end
  end
  table.sort(names)
  for _, n in ipairs(names) do
    local ok, mod = pcall(require, "nasmkit." .. n)
    if not ok then
      core.error("nasmkit: cannot load %s.lua: %s", n, tostring(mod))
    elseif type(mod) == "function" then
      local ok2, res = pcall(mod, nk)
      if ok2 then nk.modules[n] = res or true
      else core.error("nasmkit: %s.lua: %s", n, tostring(res)) end
    end
  end
end

-- for scripts and tests: require "plugins.nasmkit"
return {
  diagnostics      = function() return diag_order end,  -- { file, line, severity, msg }
  line_diagnostics = line_diagnostics,                    -- (abs_path, line) -> list or nil
  clear_diagnostics = clear_diagnostics,
  nk               = nk,                                  -- the toolbox (modules in nk.modules)
}
