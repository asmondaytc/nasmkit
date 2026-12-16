-- =============================================================================
--  listing.lua - machine code next to the source, macro expansions (nasmkit)
-- =============================================================================
--    Ctrl+Alt+M  nasmkit:toggle-machine-code  a column right of the code: for
--                each line its offset in its section and its bytes (a macro
--                line: "print: 31 bytes"); the status bar gives the size of
--                the proc at the caret
--    Ctrl+Alt+E  nasmkit:expand-macro  a panel with what the caret's line
--                becomes: every instruction of its macros (nested ones
--                flattened), with offsets and bytes
--  Both come from NASM's listing, through tools/nklist (the same facts as
--  `nklist FILE.asm` and `nklist -e LINE FILE.asm` on the command line).
--  The column is for the file as saved: it is worked out again after each
--  save (or build, which saves), and hidden while the file has changes that
--  are not saved yet. Bytes the linker fills in show as ??.
--  Settings:
--    config.plugins.nasmkit.machine_code = false        the column at start-up
--    config.plugins.nasmkit.machine_code_column = 48    where it starts (in
--                                                       characters; further
--                                                       right after long lines)
--    config.plugins.nasmkit.machine_code_bytes = 8      bytes shown per line
-- =============================================================================
local core    = require "core"
local command = require "core.command"
local keymap  = require "core.keymap"
local config  = require "core.config"
local common  = require "core.common"
local style   = require "core.style"
local Doc     = require "core.doc"
local DocView = require "core.docview"
local StatusView = require "core.statusview"

return function(nk)
  local cfg = nk.cfg
  for k, v in pairs({ machine_code = false, machine_code_column = 48, machine_code_bytes = 8 }) do
    if cfg()[k] == nil then cfg()[k] = v end
  end

  -- listings[doc] = { change_id =, gen =, lines = { [n] = summary },
  --                   rows = { [n] = { row, ... } }, failed = message or nil }
  local listings = setmetatable({}, { __mode = "k" })
  local running = setmetatable({}, { __mode = "k" })     -- doc -> true while nklist runs
  local gen = 0              -- goes up at every save of a .asm/.inc: macros may have changed

  local function is_asm(doc)
    return doc and doc.abs_filename and doc.abs_filename:match("%.asm$") ~= nil
  end

  -- ---- reading nklist --tsv ------------------------------------------------------
  local function split_tabs(s)
    local t = {}
    for field in (s .. "\t"):gmatch("([^\t]*)\t") do table.insert(t, field) end
    return t
  end

  local function parse_tsv(out)
    local lines, rows = {}, {}
    for text in out:gmatch("[^\n]+") do
      local f = split_tabs(text)
      if f[1] == "S" and #f >= 8 then
        lines[tonumber(f[2])] = { kind = f[3], section = f[4], offset = tonumber(f[5], 16),
                                  size = tonumber(f[6]), others = f[7] ~= "-" and f[7] or nil,
                                  bytes = f[8] ~= "-" and f[8] or "" }
      elseif f[1] == "R" and #f >= 8 then
        local n = tonumber(f[2])
        rows[n] = rows[n] or {}
        table.insert(rows[n], { depth = tonumber(f[3]), section = f[4],
                                offset = f[5] ~= "-" and tonumber(f[5], 16) or nil,
                                size = tonumber(f[6]), bytes = f[7] ~= "-" and f[7] or "",
                                text = table.concat(f, "\t", 8) })
      end
    end
    return lines, rows
  end

  -- run nklist on DOC (from a thread); with use_buffer the text in the
  -- editor, saved or not. Returns the listing table (failed = msg on error).
  local function run_nklist(doc, use_buffer)
    local cmd = { "python3", "-I", nk.root() .. "/tools/nklist", "--tsv" }
    local tmp
    if use_buffer then
      tmp = os.tmpname()
      local fh = io.open(tmp, "wb")
      for _, l in ipairs(doc.lines) do fh:write(l) end
      fh:close()
      table.insert(cmd, "--text"); table.insert(cmd, tmp)
    end
    table.insert(cmd, doc.abs_filename)
    local change_id = doc:get_change_id()
    local out, rc = nk.run_capture(cmd, { cwd = common.dirname(doc.abs_filename) })
    if tmp then os.remove(tmp) end
    local res = { change_id = change_id, gen = gen }
    if rc ~= 0 then
      local first = out:match("[^\n]*error:[^\n]*") or out:match("[^\n]+") or ("exit code " .. tostring(rc))
      res.failed = first:gsub("^[^:]*/([^/:]+:%d+:)", "%1")     -- just the file's name
      res.lines, res.rows = {}, {}
    else
      res.lines, res.rows = parse_tsv(out)
    end
    return res
  end

  -- the listing of DOC if it describes the text now in the editor
  local function fresh(doc)
    local l = listings[doc]
    if l and not l.failed and l.change_id == doc:get_change_id() then return l end
    return nil
  end

  local function refresh(doc)
    if running[doc] then return end
    running[doc] = true
    core.add_thread(function()
      local ok, res = pcall(run_nklist, doc, false)
      running[doc] = nil
      if not ok then res = { change_id = doc:get_change_id(), gen = gen, failed = tostring(res), lines = {}, rows = {} } end
      listings[doc] = res
      if res.failed and cfg().machine_code then
        core.status_view:show_message("!", style.error, "nasmkit: machine code: " .. res.failed)
      end
      core.redraw = true
    end)
  end

  -- with the column on: work it out again when the file was saved since
  -- (or a macro file was), and never for unsaved text
  local function want_refresh(doc)
    if running[doc] or doc:is_dirty() then return end
    local l = listings[doc]
    if not l or l.change_id ~= doc:get_change_id() or l.gen ~= gen then refresh(doc) end
  end

  local doc_save = Doc.save
  function Doc:save(...)
    local res = doc_save(self, ...)
    local f = self.abs_filename
    if f and (f:match("%.asm$") or f:match("%.inc$")) then gen = gen + 1 end
    return res
  end

  -- ---- the column -------------------------------------------------------------------
  local function spaced(hex, n)
    local out = {}
    for i = 1, math.min(#hex // 2, n) do table.insert(out, hex:sub(2 * i - 1, 2 * i)) end
    return table.concat(out, " ")
  end

  local function others_text(others)
    local parts = {}
    for sec, n in others:gmatch("([^,]+):(%d+)") do table.insert(parts, n .. " in " .. sec) end
    return table.concat(parts, ", ")
  end

  -- the text of the column for one line (s: its summary; source: the line)
  local function column_text(s, source)
    local where = string.format("%04X", s.offset or 0)
    if s.section ~= ".text" then where = s.section .. "+" .. where end
    local what
    if s.kind == "res" then
      what = s.size .. " bytes reserved"
    elseif s.kind == "macro" or s.kind == "include" or s.kind == "rep" then
      local word = s.kind == "include" and "%include" or s.kind == "rep" and "%rep"
                   or (source:match("^%s*[%w_.$@?]+:%s+(%S+)") or source:match("^%s*(%S+)") or "?")
      what = string.format("%s: %d bytes", word, s.size)
    else
      local n = cfg().machine_code_bytes or 8
      what = spaced(s.bytes, n)
      if s.size > n then what = what .. " \u{2026} (" .. s.size .. " bytes)" end
    end
    if s.others then what = what .. " (+" .. others_text(s.others) .. ")" end
    return where .. "  " .. what
  end

  local draw_line_text = DocView.draw_line_text
  function DocView:draw_line_text(line, x, y)
    local lh = draw_line_text(self, line, x, y)
    if not (cfg().machine_code and is_asm(self.doc)) then return lh end
    want_refresh(self.doc)
    local l = fresh(self.doc)
    local s = l and l.lines[line]
    if s then
      local font = self:get_font()
      local text = self.doc.lines[line] or ""
      local cw = font:get_width("0")
      local endx = self:get_col_x_offset(line, #text) + 3 * cw
      local colx = math.max(endx, (cfg().machine_code_column or 48) * cw)
      renderer.draw_text(font, column_text(s, text), x + colx, y + self:get_line_text_y_offset(),
                         style.comment)
    end
    return lh
  end

  -- ---- the proc at the caret, in the status bar ------------------------------------
  -- returns name, first line, last line of the proc around LINE (or nil)
  local function proc_around(doc, line)
    local first, name
    for n = line, 1, -1 do
      local t = doc.lines[n]
      local p = t:match("^%s*proc%s+([%w_.$@?]+)")
      if p then first, name = n, p; break end
      if n < line and t:match("^%s*endproc%f[^%w_]") then return nil end
    end
    if not first then return nil end
    for n = math.max(line, first + 1), #doc.lines do
      if doc.lines[n]:match("^%s*endproc%f[^%w_]") then return name, first, n end
      if doc.lines[n]:match("^%s*proc%s") then return nil end
    end
    return nil
  end

  -- the size of lines FIRST..LAST: bytes in their own sections, and elsewhere
  local function size_of(l, first, last)
    local own, other = 0, {}
    for n = first, last do
      local s = l.lines[n]
      if s then
        own = own + s.size
        if s.others then
          for sec, k in s.others:gmatch("([^,]+):(%d+)") do other[sec] = (other[sec] or 0) + tonumber(k) end
        end
      end
    end
    local parts = {}
    for sec, k in pairs(other) do table.insert(parts, k .. " in " .. sec) end
    table.sort(parts)
    return own, parts
  end

  -- the status bar text for the caret of DOC (nil: nothing to say)
  local function caret_note(doc)
    if not (cfg().machine_code and is_asm(doc)) then return nil end
    local l = fresh(doc)
    if not l then
      if listings[doc] and doc:is_dirty() then return "nasmkit: machine code: save to update" end
      return nil
    end
    local line = doc:get_selection()
    local name, first, last = proc_around(doc, line)
    local own, parts, what
    if name then
      own, parts = size_of(l, first, last)
      what = string.format("proc %s = %d bytes", name, own)
    elseif l.lines[line] then
      own, parts = size_of(l, line, line)
      what = string.format("line %d = %d bytes", line, own)
    else
      return nil
    end
    if #parts > 0 then what = what .. " (+" .. table.concat(parts, ", ") .. ")" end
    return "nasmkit: machine code: " .. what
  end

  local function active_doc()
    local dv = core.active_view
    if dv and dv:is(DocView) and is_asm(dv.doc) then return dv.doc end
  end

  if not core.status_view:get_item("nasmkit:machine-code") then core.status_view:add_item({
    name = "nasmkit:machine-code",
    alignment = StatusView.Item.RIGHT,
    predicate = function() return caret_note(active_doc()) ~= nil end,
    get_item = function()
      local t = caret_note(active_doc())
      if not t then return {} end
      return { style.text, t }
    end,
    command = "nasmkit:expand-macro",
    tooltip = "Ctrl+Alt+E: what this line becomes",
  }) end

  -- ---- Ctrl+Alt+E: the expansion panel -----------------------------------------------
  local function hex_bytes(hex, n)
    local s = spaced(hex, n)
    if #hex // 2 > n then s = s .. " \u{2026}" end
    return s
  end

  -- the panel's text for LINE of DOC from listing L
  local function expansion_text(doc, l, line)
    local source = (doc.lines[line] or ""):gsub("\n$", ""):gsub("^%s+", "")
    local s, rows = l.lines[line], l.rows[line] or {}
    local out = {}
    local head = string.format("%s:%d: %s", common.basename(doc.abs_filename), line, source)
    if s then
      head = head .. string.format("   (%s, %d byte%s in %s%s)", s.kind, s.size, s.size == 1 and "" or "s", s.section,
                                   s.others and (", " .. others_text(s.others)) or "")
    end
    table.insert(out, head)
    local any = false
    for _, r in ipairs(rows) do
      if r.size > 0 then
        any = true
        local b = r.bytes ~= "" and hex_bytes(r.bytes, 12) or (r.size .. " bytes")
        if r.bytes == "" or r.text:match("^[%w_.$@?]*:?%s*res[bwdqtoyz]") then b = "(" .. r.size .. " reserved)" end
        table.insert(out, string.format("  %-8s %08X  %-37s %s", r.section, r.offset or 0, b, r.text))
      elseif r.text:match(":$") or r.text:match("^%[?section") then
        table.insert(out, string.format("  %-8s %8s  %-37s %s", r.section, "", "", r.text))
      end
    end
    if not any then
      table.insert(out, "  (no machine code: " .. (#rows > 0 and "a directive or label" or "a comment, blank or directive line") .. ")")
    end
    return table.concat(out, "\n")
  end

  local function expand_macro()
    local doc = active_doc()
    if not doc then
      core.error("nasmkit: expand-macro works on a saved .asm file")
      return
    end
    local line = doc:get_selection()
    local function show(l)
      if l.failed then
        core.error("nasmkit: expand-macro: %s", l.failed)
        return
      end
      local file = doc.abs_filename
      nk.show_panel("nasmkit expansion", expansion_text(doc, l, line), function()
        nk.open_at(file, line)
      end)
    end
    local l = fresh(doc)
    if l and l.gen == gen then show(l); return end
    -- not saved, or a macro file changed: assemble the text in the editor
    core.add_thread(function()
      local res = run_nklist(doc, doc:is_dirty())
      if not res.failed then listings[doc] = res end
      show(res)
    end)
  end

  command.add(nil, {
    ["nasmkit:toggle-machine-code"] = function()
      cfg().machine_code = not cfg().machine_code
      local doc = active_doc()
      if cfg().machine_code and doc then
        if doc:is_dirty() then
          core.log("nasmkit: machine code on (shown once the file is saved)")
        else
          want_refresh(doc)
          core.log("nasmkit: machine code on")
        end
      else
        core.log("nasmkit: machine code %s", cfg().machine_code and "on" or "off")
      end
      core.redraw = true
    end,
    ["nasmkit:expand-macro"] = expand_macro,
  })

  keymap.add({
    ["ctrl+alt+m"] = "nasmkit:toggle-machine-code",
    ["ctrl+alt+e"] = "nasmkit:expand-macro",
  })

  -- for tests
  return {
    listing = function(doc) return listings[doc] end,
    fresh = fresh,
    column_text = column_text,
    caret_note = caret_note,
    expansion_text = expansion_text,
    busy = function(doc) return running[doc] == true end,
  }
end
