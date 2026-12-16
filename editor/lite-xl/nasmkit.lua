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
--    Ctrl+F7     nasmkit:show-log       open the last build's full output
--    Ctrl+Alt+N  nasmkit:new-program    new .asm file from a template
--    F1          nasmkit:help           the docs note for the word at the caret
--    F12         nasmkit:goto-definition  find where a label/proc/macro is defined
--    Ctrl+Alt+O  nasmkit:outline        jump to a proc/label/macro in this file
--    F8          nasmkit:toggle-breakpoint  (Shift+F9 starts gdb at them)
--    autocomplete: every nasmkit macro and x86 instruction, with a summary
--
--  On a failed build the cursor jumps to the first error line.
--  Settings (put in ~/.config/lite-xl/init.lua to override):
--    config.plugins.nasmkit.root     = "/path/to/nasmkit"   (found by itself:
--                                     $NASMKIT_HOME, ~/.local/share/nasmkit,
--                                     /usr/local/share/nasmkit, ~/development/nasmkit)
--    config.plugins.nasmkit.terminal = { "xfce4-terminal", "-x" }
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
local busy = false
local children = {}          -- keep detached processes referenced

local function current_asm()
  local view = core.active_view
  local doc = view and view.doc
  if not (doc and doc.abs_filename) then
    core.error("nasmkit: current view is not a saved file")
    return nil
  end
  if not doc.abs_filename:match("%.asm$") then
    core.error("nasmkit: %s is not a .asm file", common.basename(doc.abs_filename))
    return nil
  end
  return doc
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

local function jump_to_first_error(output)
  -- "file.asm:12: error: ..." or "...: fatal: ..." (warnings are skipped)
  for file, line, kind in output:gmatch("([^%s:]+%.%a+):(%d+): (%a+):") do
    if kind == "error" or kind == "fatal" then
      local ok, doc = pcall(core.open_doc, file)
      if ok then
        local dv = core.root_view:open_doc(doc)
        local l = tonumber(line)
        doc:set_selection(l, 1)
        dv:scroll_to_line(l, true, true)
        return
      end
    end
  end
end

-- Build the current file; calls on_ok(binary, dir) when it succeeds.
local function build(on_ok)
  if busy then core.warn("nasmkit: a build is already running"); return end
  local doc = current_asm()
  if not doc then return end
  save_all_dirty()

  local src = doc.abs_filename
  local dir = common.dirname(src)
  local nkbuild = cfg().root .. "/tools/nkbuild"
  busy = true
  core.log_quiet("nasmkit: building %s", common.basename(src))

  core.add_thread(function()
    local ok, proc = pcall(process.start, { nkbuild, src },
                           { cwd = dir, stderr = process.REDIRECT_STDOUT })
    if not ok then
      busy = false
      core.error("nasmkit: cannot run %s (%s)", nkbuild, tostring(proc))
      return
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
        coroutine.yield(0.05)
      end
    end
    local output = table.concat(chunks)
    local rc = proc:returncode()
    busy = false

    local f = io.open(log_path, "w")
    if f then f:write(output); f:close() end

    if rc == 0 then
      local bin = output:match("built: ([^\n]+)")
      core.log("nasmkit: built %s", bin or "?")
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
      core.error("nasmkit: build failed: %s  (Ctrl+F7 for full log)", first)
      jump_to_first_error(output)
    end
  end)
end


-- =============================================================================
--  Help (F1), go to definition (F12), outline (Ctrl+Alt+O), autocomplete,
--  breakpoints (F8)
-- =============================================================================
local DocView  = require "core.docview"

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
  if word:sub(1, 1) == "." then
    files = { cur_doc.abs_filename }             -- a local label: this file
  else
    files = source_files(project_root_of(cur_doc.abs_filename))
  end
  for _, path in ipairs(files) do
    local f = io.open(path, "r")
    if f then
      local n = 0
      for text in f:lines() do
        n = n + 1
        for i, pat in ipairs(pats) do
          if text:match(pat) then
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

local function toggle_breakpoint()
  local doc = core.active_view and core.active_view.doc
  if not (doc and doc.abs_filename) then return end
  local line = doc:get_selection()
  local set = breakpoints[doc.abs_filename] or {}
  breakpoints[doc.abs_filename] = set
  set[line] = (not set[line]) or nil
  core.log_quiet("nasmkit: breakpoint %s at %s:%d", set[line] and "set" or "removed",
                 common.basename(doc.abs_filename), line)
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
    core.log("nasmkit: all breakpoints removed")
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
  ["ctrl+f7"]  = "nasmkit:show-log",
  ["ctrl+alt+n"] = "nasmkit:new-program",
  ["f1"]         = "nasmkit:help",
  ["f12"]        = "nasmkit:goto-definition",
  ["ctrl+alt+o"] = "nasmkit:outline",
  ["f8"]         = "nasmkit:toggle-breakpoint",
}
