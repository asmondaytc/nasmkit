-- edit.lua - formatting (tools/nkfmt) and snippets for the nasmkit plugin
--
--   Ctrl+Alt+A  nasmkit:format          line up the selected lines (whole
--                                       lines) or, with no selection, the
--                                       whole file: one undo step
--   Tab         after a snippet word (proc, .if, mem_copy ...): expand it;
--               inside an expanded snippet: the next tab stop
--               (anywhere else Tab does what it always did: complete, indent)
--   Shift+Tab   the previous tab stop          Esc  leave the snippet
--   Ctrl+Alt+S  nasmkit:insert-snippet  pick a snippet from a list
--               nasmkit:edit-snippets   open your own snippets file
--
-- Settings (config.plugins.nasmkit.*):
--   format_args   = { }            extra nkfmt options, e.g. { "--comment-column", "32" }
--   snippets_file = USERDIR .. "/nasmkit_snippets.lua"   your own snippets
--   snippet_files = { "%.asm$", "%.inc$", "%.s$" }       where Tab expands
--
-- A snippet body is plain text with tab stops ${1:text} ${2:text} ... and
-- ${0} (the last one: where the caret ends); a $ not followed by { is just
-- a $ (so $ - msg works). Its lines after the first are indented like the
-- line the snippet word was on.
local core    = require "core"
local command = require "core.command"
local keymap  = require "core.keymap"
local config  = require "core.config"
local common  = require "core.common"
local Doc     = require "core.doc"
local DocView = require "core.docview"

return function(nk)
  local defaults = {
    format_args   = {},
    snippets_file = USERDIR .. PATHSEP .. "nasmkit_snippets.lua",
    snippet_files = { "%.asm$", "%.inc$", "%.s$" },
  }
  for k, v in pairs(defaults) do
    if config.plugins.nasmkit[k] == nil then config.plugins.nasmkit[k] = v end
  end
  local function cfg() return config.plugins.nasmkit end

  -- ---- one undo step ---------------------------------------------------------
  -- Lite XL merges undo entries whose times are less than undo_merge_timeout
  -- apart. Giving all the entries of one edit the same, far away time makes
  -- them one step, never merged with typing just before or after.
  local undo_serial = 0
  local function as_one_undo(doc, fn)
    local first = doc.undo_stack.idx
    local res = table.pack(fn())
    undo_serial = undo_serial + 1
    local t = -1000 * undo_serial
    for i = first, doc.undo_stack.idx - 1 do
      if doc.undo_stack[i] then doc.undo_stack[i].time = t end
    end
    return table.unpack(res, 1, res.n)
  end

  local function get_dv()
    local v = core.active_view
    if v and v:is(DocView) and v.doc and not v.doc.panel_readonly then return v end
  end

  -- an assembler file (config snippet_files), or a new one: format and Tab expand there
  local function snippet_file_ok(doc)
    local name = doc.abs_filename or doc.filename
    if not name then return true end                     -- a new, unsaved file
    for _, pat in ipairs(cfg().snippet_files or {}) do
      if name:match(pat) then return true end
    end
    return false
  end

  -- ---- formatting ------------------------------------------------------------
  local function split_lines(text)
    local lines = {}
    for l in (text .. (text:sub(-1) == "\n" and "" or "\n")):gmatch("([^\n]*)\n") do
      table.insert(lines, l)
    end
    return lines
  end

  -- format_doc(doc, l1, l2): run nkfmt over the whole text (it never adds or
  -- removes lines) and take its lines l1..l2 (default: all). Call from a
  -- thread. Returns the number of changed lines, or nil and a message.
  local function format_doc(doc, l1, l2)
    local text = table.concat(doc.lines)
    local cmd = { "python3", "-I", nk.root() .. PATHSEP .. "tools" .. PATHSEP .. "nkfmt" }
    for _, a in ipairs(cfg().format_args or {}) do table.insert(cmd, a) end
    table.insert(cmd, "-")
    local before = doc:get_change_id()
    local out, rc = nk.run_capture(cmd, { input = text, stdout_only = true })
    if rc ~= 0 then return nil, "nkfmt failed: " .. tostring(out) end
    if doc:get_change_id() ~= before then return nil, "the file changed while nkfmt ran" end
    local new = split_lines(out)
    if #new ~= #doc.lines then return nil, "nkfmt changed the number of lines" end
    l1, l2 = l1 or 1, l2 or #doc.lines
    local cl, cc = doc:get_selection()
    local cl2, cc2 = select(3, doc:get_selection())
    local changed = 0
    local old_caret_line = doc.lines[cl]
    as_one_undo(doc, function()
      for i = l1, l2 do
        local old = doc.lines[i]:gsub("\n$", "")
        if new[i] ~= old then
          doc:remove(i, 1, i, #old + 1)
          doc:insert(i, 1, new[i])
          changed = changed + 1
        end
      end
    end)
    -- the caret stays on its line, moved with the indentation
    local function moved(line, col)
      if line < l1 or line > l2 then return col end
      local old_ind = #(old_caret_line and line == cl and old_caret_line:match("^[ \t]*") or "")
      local new_ind = #(doc.lines[line]:match("^[ \t]*"))
      return math.max(1, math.min(col + new_ind - old_ind, #doc.lines[line]))
    end
    if cl == cl2 and cc == cc2 then
      doc:set_selection(cl, moved(cl, cc))
    else
      doc:set_selection(cl, math.min(cc, #doc.lines[cl]), cl2, math.min(cc2, #doc.lines[cl2]))
    end
    return changed
  end

  local formatting = false
  command.add(function()
    local dv = get_dv()
    return dv ~= nil and not formatting and snippet_file_ok(dv.doc)
  end, {
    ["nasmkit:format"] = function()
      local dv = get_dv()
      local doc = dv.doc
      local l1, c1, l2, c2 = doc:get_selection(true)
      local whole = (l1 == l2 and c1 == c2)
      if not whole and l2 > l1 and c2 == 1 then l2 = l2 - 1 end   -- (up to a line start)
      formatting = true
      core.add_thread(function()
        local ok, n, err = pcall(format_doc, doc, (not whole) and l1 or nil, (not whole) and l2 or nil)
        formatting = false
        if not ok then core.error("nasmkit: format: %s", tostring(n))
        elseif not n then core.error("nasmkit: format: %s", err)
        else core.log("nasmkit: format: %d line%s changed", n, n == 1 and "" or "s") end
      end)
    end,
  })

  -- ---- snippets ------------------------------------------------------------------
  local builtin = {
    { "proc", "a procedure: name, arguments, saved registers, body",
      "proc ${1:name}, ${2:arg}\n    uses ${3:rbx}\n    ${4}\nendproc" },
    { ".if", ".if ... .endif",
      ".if ${1:rax == 0}\n    ${2}\n.endif" },
    { ".ife", ".if ... .else ... .endif",
      ".if ${1:rax == 0}\n    ${2}\n.else\n    ${3}\n.endif" },
    { ".while", ".while ... .endw: test first, then the body",
      ".while ${1:rcx != 0}\n    ${2}\n.endw" },
    { ".repeat", ".repeat ... .until: the body at least once",
      ".repeat\n    ${1}\n.until ${2:rcx == 0}" },
    { "testcase", "a test (test.inc): a few instructions and an expect_eq",
      "testcase \"${1:what it checks}\"\n    ${2:mov rax, 2}\n    expect_eq ${3:rax}, ${4:2}\nendtest" },
    { "sections", "the .data, .bss and .text sections with _start",
      "section .data\n${1}\n\nsection .bss\n${2}\n\nsection .text\nglobal _start\n\n_start:\n    ${0}" },
    { "struc", "a structure: struc ... endstruc (Name_size is its size)",
      "struc ${1:Name}\n  .${2:field}: resq 1\nendstruc" },
    { "opts", "an option table (opts.inc) with one option",
      "opts_begin ${1:options}, \"${2:prog [options] FILE...}\", \"${3:What it does.}\"\n" ..
      "  opt_flag '${4:v}', \"${5:verbose}\", ${6:verbose}, \"${7:say more}\"\nopts_end" },
    { "_start", "the program's start: arguments, crash report, quit",
      "_start:\n    args_init\n    crash_report\n    ${1}\n    quit ${2:0}" },
  }
  local builtin_alias = { opts_begin = "opts", start = "_start" }

  -- your own snippets: a Lua file that returns a table, either a list of
  -- { trigger = "x", desc = "...", body = "..." } or { x = "body" } /
  -- { x = { desc = "...", body = "..." } }
  local user, user_mtime = {}, nil
  local function load_user()
    local file = cfg().snippets_file
    local info = file and system.get_file_info(file)
    if not info then user, user_mtime = {}, nil; return user end
    local stamp = tostring(info.modified) .. ":" .. tostring(info.size)
    if stamp == user_mtime then return user end
    user_mtime = stamp
    user = {}
    local ok, t = pcall(dofile, file)
    if not ok or type(t) ~= "table" then
      core.error("nasmkit: snippets file %s: %s", file, ok and "does not return a table" or tostring(t))
      return user
    end
    local function add(trigger, v)
      if type(v) == "string" then v = { body = v } end
      if type(trigger) == "string" and type(v) == "table" and type(v.body) == "string" then
        user[trigger] = { trigger = trigger, desc = v.desc or "your snippet", body = v.body, source = "user" }
      end
    end
    for k, v in pairs(t) do
      if type(k) == "number" and type(v) == "table" then add(v.trigger, v) else add(k, v) end
    end
    return user
  end

  -- a nasmkit macro's first syntax line -> a snippet: arguments as tab stops
  local function macro_body(name, syntax)
    local line
    for part in (syntax .. "   |   "):gmatch("(.-)   |   ") do
      local p = part:gsub("%s*;.*$", "")
      if p:sub(1, #name + 1) == name .. " " or p == name then line = p; break end
    end
    if not line then return name end
    local args = line:sub(#name + 1):gsub("^%s+", "")
    local cut = args:find("%[")
    if cut then args = args:sub(1, cut - 1) end
    local list, cur, q = {}, "", nil
    for ch in args:gmatch(".") do
      if q then
        cur = cur .. ch
        if ch == q then q = nil end
      elseif ch == '"' or ch == "'" or ch == "`" then
        q = ch; cur = cur .. ch
      elseif ch == "," then
        table.insert(list, cur); cur = ""
      else
        cur = cur .. ch
      end
    end
    table.insert(list, cur)
    local parts = {}
    for _, a in ipairs(list) do
      a = a:gsub("^%s+", ""):gsub("%s+$", "")
      if a ~= "" and a ~= "..." and not a:match("^%.%.%.") then
        table.insert(parts, "${" .. (#parts + 1) .. ":" .. a .. "}")
      end
    end
    if #parts == 0 then return name end
    return name .. " " .. table.concat(parts, ", ")
  end

  local macro_snippets
  local function load_macros()
    if macro_snippets then return macro_snippets end
    macro_snippets = {}
    local ok, idx = pcall(nk.docs)
    if not ok then return macro_snippets end
    for key, e in pairs(idx) do
      if e.rank == 1 and e.shown and key == e.shown:lower() then
        macro_snippets[e.shown] = { trigger = e.shown, desc = e.summary ~= "" and e.summary or "nasmkit macro",
                                    body = macro_body(e.shown, e.syntax or ""), source = "macro" }
      end
    end
    return macro_snippets
  end

  local builtin_map = {}
  for _, s in ipairs(builtin) do
    builtin_map[s[1]] = { trigger = s[1], desc = s[2], body = s[3], source = "built-in" }
  end

  local function find_snippet(trigger)
    local u = load_user()
    if u[trigger] then return u[trigger] end
    local b = builtin_map[trigger] or builtin_map[builtin_alias[trigger] or ""]
    if b then return b end
    return load_macros()[trigger]
  end

  local function all_snippets()
    local list, seen = {}, {}
    local function add(s)
      if not seen[s.trigger] then seen[s.trigger] = true; table.insert(list, s) end
    end
    local u = {}
    for _, s in pairs(load_user()) do table.insert(u, s) end
    table.sort(u, function(a, b) return a.trigger < b.trigger end)
    for _, s in ipairs(u) do add(s) end
    for _, s in ipairs(builtin) do add(builtin_map[s[1]]) end
    local m = {}
    for _, s in pairs(load_macros()) do table.insert(m, s) end
    table.sort(m, function(a, b) return a.trigger < b.trigger end)
    for _, s in ipairs(m) do add(s) end
    return list
  end

  -- body -> text (lines after the first get INDENT) and its tab stops,
  -- relative: { n, l (0 = first line), c, c2 } with columns counted from 0 on
  -- that line (the first line from where the snippet starts)
  local function expand_body(body, indent)
    local out, stops = {}, {}
    local l, c, i = 0, 0, 1
    while i <= #body do
      local num, def, j = body:match("^%${(%d+):?([^}]*)}()", i)
      if num then
        table.insert(stops, { n = tonumber(num), l = l, c = c, c2 = c + #def, order = #stops })
        table.insert(out, def)
        c = c + #def
        i = j
      else
        local ch = body:sub(i, i)
        if ch == "\n" then
          table.insert(out, "\n" .. indent)
          l, c = l + 1, #indent
        else
          table.insert(out, ch)
          c = c + 1
        end
        i = i + 1
      end
    end
    table.sort(stops, function(a, b)
      local an, bn = a.n == 0 and math.huge or a.n, b.n == 0 and math.huge or b.n
      if an ~= bn then return an < bn end
      return a.order < b.order
    end)
    return table.concat(out), stops
  end

  -- the active snippet: its doc, its tab stops (absolute positions that
  -- follow every insert and remove), the current one
  local session
  local function cmp(l1, c1, l2, c2)
    if l1 ~= l2 then return l1 < l2 and -1 or 1 end
    if c1 ~= c2 then return c1 < c2 and -1 or 1 end
    return 0
  end
  local function after_insert(pl, pc, line, col, text, inclusive)
    local c = cmp(pl, pc, line, col)
    if c < 0 or (c == 0 and not inclusive) then return pl, pc end
    local nl, last = 0, text
    for _ in text:gmatch("\n") do nl = nl + 1 end
    if nl > 0 then last = text:match("[^\n]*$") end
    if pl == line then
      if nl == 0 then return pl, pc + #text end
      return pl + nl, #last + 1 + (pc - col)
    end
    return pl + nl, pc
  end
  local function after_remove(pl, pc, l1, c1, l2, c2)
    if cmp(pl, pc, l1, c1) <= 0 then return pl, pc end
    if cmp(pl, pc, l2, c2) <= 0 then return l1, c1 end
    if pl == l2 then return l1, c1 + pc - c2 end
    return pl - (l2 - l1), pc
  end

  local raw_insert, raw_remove = Doc.raw_insert, Doc.raw_remove
  function Doc:raw_insert(line, col, text, ...)
    raw_insert(self, line, col, text, ...)
    if session and session.doc == self then
      for _, s in ipairs(session.stops) do
        s.l1, s.c1 = after_insert(s.l1, s.c1, line, col, text, false)
        s.l2, s.c2 = after_insert(s.l2, s.c2, line, col, text, true)
      end
    end
  end
  function Doc:raw_remove(l1, c1, l2, c2, ...)
    raw_remove(self, l1, c1, l2, c2, ...)
    if session and session.doc == self then
      for _, s in ipairs(session.stops) do
        s.l1, s.c1 = after_remove(s.l1, s.c1, l1, c1, l2, c2)
        s.l2, s.c2 = after_remove(s.l2, s.c2, l1, c1, l2, c2)
      end
    end
  end

  local function select_stop(i)
    local s = session.stops[i]
    session.idx = i
    session.doc:set_selection(s.l2, s.c2, s.l1, s.c1)   -- caret at the end
    if i == #session.stops then session = nil end        -- the last one: done
  end

  local function autocomplete_open()
    local ok, ac = pcall(require, "plugins.autocomplete")
    return ok and type(ac) == "table" and ac.is_open and ac.is_open()
  end
  local function close_autocomplete()
    local ok, ac = pcall(require, "plugins.autocomplete")
    if ok and type(ac) == "table" and ac.close then ac.close() end
  end

  -- insert snippet S in DOC at (line, col), replacing the text up to col2
  local function insert_snippet(doc, s, line, col, col2)
    local indent = doc.lines[line]:match("^[ \t]*")
    local text, rel = expand_body(s.body, indent)
    session = nil
    as_one_undo(doc, function()
      if col2 and col2 > col then doc:remove(line, col, line, col2) end
      doc:insert(line, col, text)
    end)
    local stops = {}
    for _, r in ipairs(rel) do
      local base = r.l == 0 and col or 1
      table.insert(stops, { l1 = line + r.l, c1 = base + r.c, l2 = line + r.l, c2 = base + r.c2 })
    end
    if #stops == 0 then
      local nl = select(2, text:gsub("\n", ""))
      local last = text:match("[^\n]*$")
      doc:set_selection(line + nl, (nl == 0 and col or 1) + #last)
      return
    end
    session = { doc = doc, stops = stops, idx = 0 }
    select_stop(1)
  end

  -- the snippet word right before the caret: snippet, line, start column
  local function trigger_at_caret(doc)
    if #doc.selections > 4 then return nil end
    local line, col, line2, col2 = doc:get_selection()
    if line ~= line2 or col ~= col2 then return nil end
    local text = doc.lines[line]
    if text:sub(col, col):match("[%w_%.]") then return nil end
    local before = text:sub(1, col - 1)
    local word = before:match("[%w_%.]+$")
    if not word then return nil end
    local start = col - #word
    if start > 1 and not before:sub(start - 1, start - 1):match("%s") then return nil end
    local s = find_snippet(word)
    if s and s.body ~= word then return s, line, start, col end   -- (rand: nothing to add)
  end

  local function in_session(dv)
    if not (session and dv and dv.doc == session.doc) then return false end
    local line = dv.doc:get_selection()
    local first, last = session.stops[1].l1, session.stops[#session.stops].l2
    for _, s in ipairs(session.stops) do
      first, last = math.min(first, s.l1), math.max(last, s.l2)
    end
    if line < first or line > last then session = nil; return false end
    return true
  end

  command.add(function()
    local dv = get_dv()
    if not (dv and snippet_file_ok(dv.doc)) then return false end
    local s, line, c1, c2 = trigger_at_caret(dv.doc)
    if not s then return false end
    return true, dv.doc, s, line, c1, c2
  end, {
    ["nasmkit:expand-snippet"] = function(doc, s, line, c1, c2)
      insert_snippet(doc, s, line, c1, c2)
      close_autocomplete()
    end,
  })

  -- Tab in a snippet with the completion list open: complete the word; if
  -- that changes nothing (the word was already whole), go on to the next stop
  command.add(function() return in_session(get_dv()) end, {
    ["nasmkit:next-tab-stop"] = function()
      if autocomplete_open() then
        local doc = session.doc
        local line = doc:get_selection()
        local before = doc.lines[line]
        command.perform("autocomplete:complete")
        if not session or doc.lines[line] ~= before then return end
      end
      if session.idx < #session.stops then select_stop(session.idx + 1) else session = nil end
    end,
    ["nasmkit:previous-tab-stop"] = function()
      close_autocomplete()
      if session.idx > 1 then select_stop(session.idx - 1) end
    end,
  })
  command.add(function() return in_session(get_dv()) and not autocomplete_open() end, {
    ["nasmkit:leave-snippet"] = function()
      session = nil
    end,
  })

  command.add(function() return get_dv() ~= nil end, {
    ["nasmkit:insert-snippet"] = function()
      local dv = get_dv()
      local doc = dv.doc
      local items = {}
      for _, s in ipairs(all_snippets()) do
        table.insert(items, { text = s.trigger, info = s.desc, snippet = s })
      end
      core.command_view:enter("Insert snippet", {
        suggest = function(text)
          if text == "" then return items end
          local res = {}
          for _, it in ipairs(items) do
            if it.text:lower():find(text:lower(), 1, true) then table.insert(res, it) end
          end
          return res
        end,
        validate = function(_, item) return item ~= nil end,
        submit = function(_, item)
          local l1, c1, l2, c2 = doc:get_selection(true)
          if l1 ~= l2 or c1 ~= c2 then doc:remove(l1, c1, l2, c2) end
          insert_snippet(doc, item.snippet, l1, c1)
        end,
      })
    end,
  })

  command.add(nil, {
    ["nasmkit:edit-snippets"] = function()
      local file = cfg().snippets_file
      if not system.get_file_info(file) then
        local f = io.open(file, "w")
        if not f then core.error("nasmkit: cannot create %s", file); return end
        f:write([[
-- Your own nasmkit snippets (Tab after the word expands it; Ctrl+Alt+S lists them).
-- ${1:text} ${2:text} ... are tab stops, ${0} is where the caret ends;
-- a $ not followed by { is an ordinary $. Saved changes count at once.
return {
  { trigger = "loop", desc = "a counted loop with rcx",
    body = "mov rcx, ${1:10}\n.again:\n    ${0}\n    dec rcx\n    jnz .again" },
  -- hello = 'print_lit "${1:Hello}", 10',
}
]])
        f:close()
      end
      core.root_view:open_doc(core.open_doc(file))
    end,
  })

  keymap.add {
    ["ctrl+alt+a"] = "nasmkit:format",
    ["ctrl+alt+s"] = "nasmkit:insert-snippet",
    ["tab"]        = { "nasmkit:expand-snippet", "nasmkit:next-tab-stop" },
    ["shift+tab"]  = "nasmkit:previous-tab-stop",
    ["escape"]     = "nasmkit:leave-snippet",
  }

  -- for tests and other feature files
  return {
    format_doc = format_doc,
    find_snippet = find_snippet,
    all_snippets = all_snippets,
    macro_body = macro_body,
    expand_body = expand_body,
    insert_snippet = insert_snippet,
    session = function() return session end,
    is_formatting = function() return formatting end,
  }
end
